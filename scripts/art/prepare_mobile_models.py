"""Run in Blender headless. Initial source-derived mesh candidates; visual approval required."""
import bpy
import bmesh
import random
import sys
import json
import pathlib
import math
import hashlib
import re
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--")+1:]
root, out = map(lambda p:pathlib.Path(p).resolve(), args)
out.mkdir(parents=True, exist_ok=True)
report = []
budgets = {"pine":(2800,800,220),"broadleaf":(3000,900,240),"rock":(1200,400,120)}
heights = {"pine":8.0,"broadleaf":8.0,"rock":1.6}
def count(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)
def mesh_lod(obj):
    current = obj
    while current is not None:
        match = re.search(r"(?:^|[_. -])lod[_ .-]*(\d+)(?:$|[_. -])", current.name, re.I)
        if match:
            return int(match.group(1))
        current = current.parent
    return None
for item in json.loads((root/"sources.json").read_text()):
    kind = item["kind"]
    for index, budget in enumerate(budgets[kind]):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(root/item["gltf"]))
        objects = [o for o in bpy.context.scene.objects if o.type=="MESH" and count(o)>0]
        if not objects:
            raise RuntimeError("No meshes in "+kind)
        lods = sorted({mesh_lod(o) for o in objects if mesh_lod(o) is not None})
        # Choose the lowest supplied LOD as a starting point to avoid decimating millions of leaf faces.
        if lods:
            chosen = max(lods)
            kept = [o for o in objects if mesh_lod(o)==chosen or mesh_lod(o) is None]
        else:
            chosen = None
            kept = objects
        for o in kept:
            world = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = world
        for o in list(bpy.context.scene.objects):
            if o not in kept:
                bpy.data.objects.remove(o, do_unlink=True)
        total = sum(count(o) for o in kept)
        # Join source parts to eliminate tiny per-object budget floors and excessive draw calls.
        # Materials and UVs survive the join. Keep wood and foliage as source material slots.
        if kind == "rock" and len(kept)>1:
            # The source is a set of separate rocks, not one scaled pile.
            chosen_rock=max(kept,key=lambda o:o.dimensions.x*o.dimensions.y*o.dimensions.z)
            for o in kept:
                if o != chosen_rock:
                    bpy.data.objects.remove(o,do_unlink=True)
            kept=[chosen_rock]
        bpy.ops.object.select_all(action="DESELECT")
        for o in kept:
            o.select_set(True)
        bpy.context.view_layer.objects.active=kept[0]
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        if len(kept)>1:
            bpy.ops.object.join()
        obj=bpy.context.view_layer.objects.active
        kept=[obj]
        total=count(obj)
        def decimate(target):
            n=count(obj)
            if n>target:
                mod=obj.modifiers.new("Mobile triangle budget","DECIMATE")
                mod.ratio=min(1.0,target/n)
                bpy.context.view_layer.objects.active=obj
                bpy.ops.object.modifier_apply(modifier=mod.name)
            return count(obj)
        first=decimate(budget)
        if first>budget*1.08:
            # Collapse cannot eliminate disconnected leaf islands. Keep the structural
            # components and a deterministic, distributed subset of small islands.
            bm=bmesh.new()
            bm.from_mesh(obj.data)
            bm.verts.ensure_lookup_table()
            unseen=set(bm.verts)
            islands=[]
            # Stable seed order: BMesh vertex indices, not address-dependent set order.
            for seed in bm.verts:
                if seed not in unseen:
                    continue
                unseen.remove(seed)
                component=[seed]
                stack=[seed]
                faces=set()
                while stack:
                    v=stack.pop()
                    faces.update(v.link_faces)
                    for e in v.link_edges:
                        other=e.other_vert(v)
                        if other in unseen:
                            unseen.remove(other)
                            component.append(other)
                            stack.append(other)
                tris=sum(max(0,len(face.verts)-2) for face in faces)
                islands.append((tris,component))
            # Preserve largest connected structure (typically trunk/branches); then
            # use stable random selection to avoid pruning an entire side of the crown.
            islands.sort(key=lambda item:-item[0])
            structural=[item for item in islands if item[0]>=max(24,budget//12)]
            small=[item for item in islands if item[0]<max(24,budget//12)]
            if not structural and small:
                structural=[small.pop(0)]
            used=sum(item[0] for item in structural)
            rng=random.Random(437+index*17)
            rng.shuffle(small)
            drop=[]
            for tris,verts in small:
                if used+tris<=budget:
                    used+=tris
                else:
                    drop.extend(verts)
            if drop:
                bmesh.ops.delete(bm,geom=drop,context="VERTS")
            bm.to_mesh(obj.data)
            bm.free()
            obj.data.update()
            after_prune=count(obj)
            final_decimated=decimate(budget)
            print("ART_ISLAND_REDUCTION",kind,index,"first",first,"islands",len(islands),
                  "after_prune",after_prune,"final",final_decimated,flush=True)
        final=count(obj)
        if final<12 or final>budget*1.15:
            raise RuntimeError(f"{kind} LOD{index}: {final} triangles vs {budget}")
        points = [o.matrix_world @ Vector(c) for o in kept for c in o.bound_box]
        lo = Vector(tuple(min(v[k] for v in points) for k in range(3)))
        hi = Vector(tuple(max(v[k] for v in points) for k in range(3)))
        if hi.z-lo.z < 0.01:
            raise RuntimeError("Degenerate model")
        scale = heights[kind]/(hi.z-lo.z)
        anchor = Vector(((lo.x+hi.x)/2,(lo.y+hi.y)/2,lo.z))
        transform = Matrix.Scale(scale,4) @ Matrix.Translation(-anchor)
        bpy.ops.object.select_all(action="DESELECT")
        for o in kept:
            o.matrix_world = transform @ o.matrix_world
            o.select_set(True)
        path = out/f"{kind}_lod{index}.glb"
        bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,
                                  export_animations=False,export_cameras=False,export_lights=False,
                                  export_draco_mesh_compression_enable=False)
        report.append({"kind":kind,"lod":index,"source_lod":chosen,"source_triangles":total,
                       "triangles":final,"budget":budget,"file":path.name,"sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
        print("ART_MODEL",kind,index,final,path,flush=True)
(out/"model-report.json").write_text(json.dumps(report,indent=2)+"\n")
(out/"sources.json").write_bytes((root/"sources.json").read_bytes())
