"""Check the isolated adult male anatomical rig in Blender.

This is a mechanical reachability test, not gait, collision or visual acceptance.
"""
import bpy
from mathutils import Vector

rigs = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
if len(rigs) != 1:
    raise RuntimeError("Expected one armature")
rig = rigs[0]
rig.data.pose_position = "POSE"
for pose_bone in rig.pose.bones:
    pose_bone.matrix_basis.identity()
for side in ("L", "R"):
    for parent, child in (("thigh_", "shin_"), ("shin_", "foot_")):
        a, b = rig.data.bones[parent + side], rig.data.bones[child + side]
        if (a.tail_local - b.head_local).length > 0.00001:
            raise RuntimeError(f"Unaligned {parent}{side} and {child}{side}")
    bone = rig.pose.bones["shin_" + side]
    ik = bone.constraints.get("Study leg IK")
    if ik is None or not ik.mute:
        raise RuntimeError("Study IK must exist and be disabled by default")
    ik.mute = False
bpy.context.view_layer.update()
for side in ("L", "R"):
    target = rig.pose.bones["control_foot_" + side]
    matrix = target.matrix.copy()
    matrix.translation += Vector((0, -0.10, 0.06))
    target.matrix = matrix
bpy.context.view_layer.update()
for side in ("L", "R"):
    shin = rig.pose.bones["shin_" + side]
    target = rig.pose.bones["control_foot_" + side]
    err = (shin.tail - target.head).length
    lateral = abs(shin.head.x - rig.data.bones["shin_" + side].head_local.x)
    print("V01311_RIG_IK", side, "target_error_m=", err, "knee_lateral_m=", lateral)
    if err > 0.001 or lateral > 0.02:
        raise RuntimeError("IK target or knee plane exceeds study limit")
print("V01311_RIG_IK_RESULT failures=0")
