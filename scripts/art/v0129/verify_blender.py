from pathlib import Path
import bpy

filename = Path(bpy.data.filepath)
subject = filename.stem
expected = {
    "male": (140340, 6, 4, 50),
    "female": (136153, 6, 4, 50),
    "boar": (64042, 4, 2, 18),
}
expected_triangles, expected_parts, expected_textures, min_guides = expected[subject]
parts = bpy.data.collections["Editable model parts"].objects
guides = bpy.data.collections["Rig landmarks"].objects
scene = bpy.context.scene
assert len(parts) == expected_parts, [o.name for o in parts]
assert len(guides) >= min_guides and all(o.type == "EMPTY" for o in guides)
assert scene.unit_settings.system == "METRIC" and scene.unit_settings.scale_length == 1
triangles = 0
for part in parts:
    assert part.type == "MESH" and part.data.uv_layers and "Pigment" in part.data.color_attributes
    part.data.calc_loop_triangles()
    triangles += len(part.data.loop_triangles)
assert triangles == expected_triangles, (filename, triangles)
images = [image for image in bpy.data.images if image.source == "FILE"]
assert len(images) == expected_textures and all(image.packed_file for image in images)
print(f"BLEND {subject} parts={len(parts)} triangles={triangles} packed_textures={len(images)} rig_guides={len(guides)}")
