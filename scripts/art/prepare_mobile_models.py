"""Run in Blender headless. Initial source-derived mesh candidates; visual approval required."""
import bpy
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
        bpy.ops.object.select_all(action="DESELECT")
        # Share a strict runtime budget across component meshes; fail closed on excessive results.
        for o in kept:
            bpy.context.view_layer.objects.active = o
            o.select_set(True)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            o.select_set(False)
            n = count(o)
            target = max(12, int(budget * n / total))
            if n > target:
                mod = o.modifiers.new("Mobile triangle budget", "DECIMATE")
                mod.ratio = min(1.0, target / n)
                bpy.context.view_layer.objects.active = o
                bpy.ops.object.modifier_apply(modifier=mod.name)
        final = sum(count(o) for o in kept)
        if final < 12 or final > budget * 1.15:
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
                                  export_animations=False,export_cameras=False,export_lights=False)
        report.append({"kind":kind,"lod":index,"source_lod":chosen,"source_triangles":total,
                       "triangles":final,"budget":budget,"file":path.name,"sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
        print("ART_MODEL",kind,index,final,path,flush=True)
(out/"model-report.json").write_text(json.dumps(report,indent=2)+"\n")
(out/"sources.json").write_bytes((root/"sources.json").read_bytes())
