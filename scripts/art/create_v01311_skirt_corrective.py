"""Build a *study* corrective from the measured adult male skirt collision.

Open adult_male_skirt_study.blend in Blender and set V01311_CORRECTIVE_DIR.
This only addresses the sampled walking pose, not other movements or persons.
"""
import math
import os
from pathlib import Path
import bpy

out = Path(os.environ["V01311_CORRECTIVE_DIR"])
out.mkdir(parents=True, exist_ok=True)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
if len(meshes) != 1:
    raise RuntimeError("Expected exactly one skinned study mesh")
obj = meshes[0]
if obj.data.shape_keys:
    raise RuntimeError("Input already contains shape keys")
obj.shape_key_add(name="Basis")
key = obj.shape_key_add(name="skirt_back_left_walk_corrective")
indices = {i for poly in obj.data.polygons if poly.material_index == 2 for i in poly.vertices}
if not indices:
    raise RuntimeError("Missing skirt material")
for i in indices:
    p = obj.data.vertices[i].co
    # Smooth local correction around the actual sampled rear-left intersection.
    radius = math.sqrt(((p.x + 0.11) / 0.085) ** 2 + ((p.z - 0.65) / 0.12) ** 2 + ((p.y - 0.09) / 0.085) ** 2)
    weight = max(0.0, 1.0 - radius)
    weight = weight * weight * (3.0 - 2.0 * weight)
    key.data[i].co.y += 0.040 * weight
for frame, value in [(1, 0), (11, 0), (12, 0.5), (13, 1), (15, 1), (16, 0.3), (17, 0), (25, 0)]:
    key.value = value
    key.keyframe_insert(data_path="value", frame=frame)
keys = obj.data.shape_keys
animation = keys.animation_data
action = animation.action
if action is None:
    raise RuntimeError("Corrective action was not created")
animation.action = None
track = animation.nla_tracks.new()
track.name = "walk_study"
track.strips.new("walk_study", 1, action)
bpy.context.scene.frame_set(1)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(out / "adult_male_corrective_study.blend"))
bpy.ops.export_scene.gltf(filepath=str(out / "adult_male_corrective_study.glb"), export_format="GLB", export_animations=True, export_animation_mode="NLA_TRACKS", export_skins=True, export_morph_animation=True, export_cameras=False, export_lights=False)
print("V01311_CORRECTIVE_STUDY", "skirt_vertices", len(indices), "shape", key.name)
