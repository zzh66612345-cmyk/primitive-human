"""Generate lower-detail versions from the unchanged approved boar GLB."""
import bpy
from pathlib import Path

root = Path(__file__).resolve().parents[3]
source = root / "assets/studies/v0129/boar.glb"
output = root / "assets/studies/animal_lod"
output.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
objects = [item for item in bpy.context.scene.objects if item.type == "MESH"]
assert len(objects) == 1
obj = objects[0]
for level, ratio in ((1, 0.50), (2, 0.20)):
    duplicate = obj.copy()
    duplicate.data = obj.data.copy()
    bpy.context.collection.objects.link(duplicate)
    bpy.ops.object.select_all(action="DESELECT")
    duplicate.select_set(True)
    bpy.context.view_layer.objects.active = duplicate
    modifier = duplicate.modifiers.new("LOD decimation", "DECIMATE")
    modifier.ratio = ratio
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    duplicate.data.calc_loop_triangles()
    bpy.ops.export_scene.gltf(
        filepath=str(output / f"boar_lod{level}.glb"),
        export_format="GLB", use_selection=True, export_animations=False,
        export_vertex_color="ACTIVE",
    )
    print(f"BOAR_LOD level={level} triangles={len(duplicate.data.loop_triangles)}")
    bpy.data.objects.remove(duplicate, do_unlink=True)
