"""Create an editable Blender animation study from the existing adult male.

Run in Blender after export_v01311_reference_rig.gd. This is an unapproved
study: no gameplay scene is replaced and no animation is marked production.
"""
import math
import os
from pathlib import Path

import bpy
from mathutils import Quaternion, Vector

reference = Path(os.environ["V01311_REFERENCE_GLTF"])
out = Path(os.environ["V01311_STUDY_DIR"])
out.mkdir(parents=True, exist_ok=True)
skirt_study = os.environ.get("V01311_SKIRT_STUDY") == "1"
stem = "adult_male_skirt_study" if skirt_study else "adult_male_animation_study"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(reference))
rigs = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
if len(rigs) != 1 or not meshes:
    raise RuntimeError("Reference must contain exactly one armature and skinned mesh")
rig = rigs[0]
required = {"pelvis", "spine", "chest", "head", "thigh_L", "thigh_R", "shin_L", "shin_R", "foot_L", "foot_R", "upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R"}
missing = required - set(rig.pose.bones.keys())
if missing:
    raise RuntimeError(f"Missing bones: {sorted(missing)}")
bpy.context.scene.render.fps = 24
rig.animation_data_create()


def make_action(name, frames):
    if skirt_study and name == "walk_study":
        # Author independent guide motion in the Blender clip; this is still
        # a study and must pass mesh and visual review before game integration.
        for values in frames.values():
            for side in ("L", "R"):
                thigh = values.get("thigh_" + side, 0.0)
                values["skirt_front_" + side] = min(thigh, 0.0) * 0.9
                values["skirt_back_" + side] = max(thigh, 0.0) * 0.55
    action = bpy.data.actions.new(name)
    rig.animation_data.action = action
    keyed = sorted({bone for values in frames.values() for bone in values})
    for frame, values in frames.items():
        bpy.context.scene.frame_set(frame)
        for bone_name in keyed:
            bone = rig.pose.bones[bone_name]
            bone.rotation_mode = "QUATERNION"
            # The GLB importer orients bone local axes. Express the authored
            # side-view pitch in each bone's local rest frame.
            axis = bone.bone.matrix_local.to_3x3().inverted() @ Vector((1, 0, 0))
            bone.rotation_quaternion = Quaternion(axis.normalized(), math.radians(values.get(bone_name, 0.0)))
            bone.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=bone_name)
    for fcurve in action.fcurves:
        for key in fcurve.keyframe_points:
            key.interpolation = "BEZIER"
    return action


idle = make_action("idle_study", {
    1: {"spine": 0.0, "chest": -0.5, "head": 0.5},
    25: {"spine": 0.6, "chest": 0.7, "head": -0.4},
    49: {"spine": 0.0, "chest": -0.5, "head": 0.5},
})
walk = make_action("walk_study", {
    1:  {"thigh_L": -22, "shin_L": 3, "foot_L": 5, "thigh_R": 22, "shin_R": 14, "foot_R": -8, "upper_arm_L": 15, "upper_arm_R": -15, "forearm_L": -8, "forearm_R": -8},
    7:  {"thigh_L": -8, "shin_L": 3, "foot_L": 2, "thigh_R": 5, "shin_R": 28, "foot_R": -12, "upper_arm_L": 7, "upper_arm_R": -7, "forearm_L": -8, "forearm_R": -8},
    13: {"thigh_L": 22, "shin_L": 14, "foot_L": -8, "thigh_R": -22, "shin_R": 3, "foot_R": 5, "upper_arm_L": -15, "upper_arm_R": 15, "forearm_L": -8, "forearm_R": -8},
    19: {"thigh_L": 5, "shin_L": 28, "foot_L": -12, "thigh_R": -8, "shin_R": 3, "foot_R": 2, "upper_arm_L": -7, "upper_arm_R": 7, "forearm_L": -8, "forearm_R": -8},
    25: {"thigh_L": -22, "shin_L": 3, "foot_L": 5, "thigh_R": 22, "shin_R": 14, "foot_R": -8, "upper_arm_L": 15, "upper_arm_R": -15, "forearm_L": -8, "forearm_R": -8},
})
rig.animation_data.action = None
for action in (idle, walk):
    track = rig.animation_data.nla_tracks.new()
    track.name = action.name
    track.strips.new(action.name, 1, action)
bpy.context.scene.frame_set(1)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(out / (stem + ".blend")))
bpy.ops.export_scene.gltf(filepath=str(out / (stem + ".glb")), export_format="GLB", export_animations=True, export_animation_mode="NLA_TRACKS", export_skins=True, export_cameras=False, export_lights=False)
print("V01311_BLENDER_STUDY", "bones", len(rig.data.bones), "meshes", len(meshes), "actions", [idle.name, walk.name])
