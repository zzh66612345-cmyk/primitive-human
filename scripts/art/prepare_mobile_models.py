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
        total=count(obj)
        # Anchor all LODs to the original source bounds, not their pruned leaf tips.
        points=[obj.matrix_world @ Vector(c) for c in obj.bound_box]
        lo=Vector(tuple(min(v[k] for v in points) for k in range(3)))
        hi=Vector(tuple(max(v[k] for v in points) for k in range(3)))
        # Do not let millions of leaf triangles consume the trunk's entire budget.
        if kind != "rock" and len(obj.data.materials)>1:
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.mesh.separate(type="MATERIAL")
            bpy.ops.object.mode_set(mode="OBJECT")
            kept=[o for o in bpy.context.scene.objects if o.type=="MESH" and count(o)>0]
        else:
            kept=[obj]
        def material_name(part):
            counts={}
            for poly in part.data.polygons:
                counts[poly.material_index]=counts.get(poly.material_index,0)+len(poly.vertices)-2
            slot=max(counts,key=counts.get)
            return part.data.materials[slot].name if slot<len(part.data.materials) and part.data.materials[slot] else part.name
        parts=[]
        for part in kept:
            name=material_name(part)
            lower=name.lower()
            role="leaf" if any(k in lower for k in ("leav","leaf","twig","needle","foliage")) else ("trunk" if any(k in lower for k in ("trunk","bark")) else "branch")
            parts.append((part,name,role,count(part)))
        weights={"leaf":0.65,"trunk":0.20,"branch":0.15} if kind=="broadleaf" else {"leaf":0.68,"trunk":0.24,"branch":0.08}
        groups={r:[x for x in parts if x[2]==r] for r in weights}
        active_weight=sum(weights[r] for r in groups if groups[r])
        quotas={}
        remaining=budget
        for i,(part,name,role,n) in enumerate(parts):
            group_total=sum(x[3] for x in groups[role])
            quota=remaining if i==len(parts)-1 else min(remaining,max(4,int(budget*weights[role]/active_weight*n/group_total)))
            quotas[part.name]=quota
            remaining-=quota
        def decimate(part,target):
            bpy.ops.object.select_all(action="DESELECT")
            part.select_set(True)
            bpy.context.view_layer.objects.active=part
            n=count(part)
            if n>target:
                mod=part.modifiers.new("Mobile triangle budget","DECIMATE")
                mod.ratio=min(1.0,target/n)
                bpy.ops.object.modifier_apply(modifier=mod.name)
            return count(part)
        def prune_islands(part,target):
            bm=bmesh.new()
            bm.from_mesh(part.data)
            bm.verts.ensure_lookup_table()
            unseen=set(bm.verts)
            islands=[]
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
            islands.sort(key=lambda item:-item[0])
            structural=[item for item in islands if item[0]>=max(24,target//12)]
            small=[item for item in islands if item[0]<max(24,target//12)]
            if not structural and small:
                structural=[small.pop(0)]
            used=sum(item[0] for item in structural)
            rng=random.Random(437+index*17)
            rng.shuffle(small)
            drop=[]
            for tris,verts in small:
                if used+tris<=target:
                    used+=tris
                else:
                    drop.extend(verts)
            if drop:
                bmesh.ops.delete(bm,geom=drop,context="VERTS")
            bm.to_mesh(part.data)
            bm.free()
            part.data.update()
        breakdown=[]
        for part,name,role,n in parts:
            target=quotas[part.name]
            first=decimate(part,target)
            if first>target*1.08:
                prune_islands(part,target)
                decimate(part,target)
            final_part=count(part)
            if final_part<1:
                raise RuntimeError("Empty material section "+name)
            # Near/middle trunks must retain actual geometry, not a single triangle.
            if kind!="rock" and role=="trunk" and final_part<min(n,max(12,int(target*0.40))):
                raise RuntimeError(f"Trunk geometry collapsed: {name} {final_part}/{target}")
            breakdown.append({"material":name,"role":role,"source":n,"budget":target,"triangles":final_part})
            print("ART_MATERIAL_BUDGET",kind,index,name,final_part,target,flush=True)
        final=sum(count(part) for part in kept)
        if final<12 or final>budget*1.15:
            raise RuntimeError(f"{kind} LOD{index}: {final} triangles vs {budget}")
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
                       "triangles":final,"budget":budget,"material_breakdown":breakdown,"file":path.name,"sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
        print("ART_MODEL",kind,index,final,path,flush=True)
(out/"model-report.json").write_text(json.dumps(report,indent=2)+"\n")
(out/"sources.json").write_bytes((root/"sources.json").read_bytes())
