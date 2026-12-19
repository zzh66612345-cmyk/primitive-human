"""Reorient the adult-male study rig using actual joint heads.

Run against adult_male_corrective_study.blend with V01311_RIG_STUDY_DIR.
The output is an isolated study; animations and five-finger work remain.
"""
import math
import os
from pathlib import Path
import bpy
from mathutils import Vector
out=Path(os.environ["V01311_RIG_STUDY_DIR"])
out.mkdir(parents=True,exist_ok=True)
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
obj=next(o for o in bpy.context.scene.objects if o.type=='MESH' and any(m.type=='ARMATURE' for m in o.modifiers))
rig.data.pose_position='POSE'
if rig.animation_data:
 rig.animation_data.action=None
 for track in rig.animation_data.nla_tracks:track.mute=True
if obj.data.shape_keys and obj.data.shape_keys.animation_data:
 obj.data.shape_keys.animation_data.action=None
 for track in obj.data.shape_keys.animation_data.nla_tracks:track.mute=True
 for key in obj.data.shape_keys.key_blocks:key.value=0
for pose_bone in rig.pose.bones:pose_bone.matrix_basis.identity()
bpy.context.view_layer.update()
deps=bpy.context.evaluated_depsgraph_get(); evaluated=obj.evaluated_get(deps); mesh=evaluated.to_mesh(); before=[v.co.copy() for v in mesh.vertices]; evaluated.to_mesh_clear()
for ob in bpy.context.selected_objects:ob.select_set(False)
rig.select_set(True);bpy.context.view_layer.objects.active=rig
bpy.ops.object.mode_set(mode='EDIT')
eb=rig.data.edit_bones
pairs={'pelvis':'spine','spine':'chest','chest':'neck','neck':'head','thigh_L':'shin_L','shin_L':'foot_L','upper_arm_L':'forearm_L','forearm_L':'hand_L','thigh_R':'shin_R','shin_R':'foot_R','upper_arm_R':'forearm_R','forearm_R':'hand_R','finger_0_L':'finger_0_tip_L','finger_1_L':'finger_1_tip_L','finger_2_L':'finger_2_tip_L','thumb_L':'thumb_tip_L','finger_0_R':'finger_0_tip_R','finger_1_R':'finger_1_tip_R','finger_2_R':'finger_2_tip_R','thumb_R':'thumb_tip_R'}
for a,b in pairs.items():
 x,y=eb[a],eb[b];x.tail=y.head
 if (x.tail-x.head).length<0.001:raise RuntimeError('Zero length '+a)
for side in ('L','R'):
 foot=eb['foot_'+side];foot.tail=foot.head+Vector((0,-0.14,0))
 for name in ('finger_0_tip_','finger_1_tip_','finger_2_tip_','thumb_tip_'):
  x=eb[name+side];x.tail=x.head+Vector((0,0,-0.024))
 for part in ('foot','knee'):
  target=eb.new('control_'+part+'_'+side);target.use_deform=False
  src=eb['foot_'+side] if part=='foot' else eb['shin_'+side]
  target.head=src.head.copy()
  if part=='knee':target.head.y-=0.55
  target.tail=target.head+Vector((0,0,0.08))
bpy.ops.object.mode_set(mode='OBJECT')
for pose_bone in rig.pose.bones:pose_bone.matrix_basis.identity()
bpy.context.view_layer.update()
evaluated=obj.evaluated_get(bpy.context.evaluated_depsgraph_get());mesh=evaluated.to_mesh(); after=[v.co.copy() for v in mesh.vertices];evaluated.to_mesh_clear()
if len(before)!=len(after):raise RuntimeError('Topology changed')
delta=max((a-b).length for a,b in zip(before,after))
print('RIG_REORIENTATION rest_vertex_max_delta=',delta,'bone_count=',len(rig.data.bones))
if delta>1e-5:raise RuntimeError('Rest appearance changed')
# Keep experimental IK disabled at rest. A future animation author may enable
# it and bake keys after the bending plane and visual poses are validated.
for side in ('L','R'):
 shin=rig.pose.bones['shin_'+side]
 ik=shin.constraints.new('IK')
 ik.name='Study leg IK'
 ik.target=rig
 ik.subtarget='control_foot_'+side
 ik.pole_target=rig
 ik.pole_subtarget='control_knee_'+side
 ik.chain_count=2
 ik.use_tail=True
 ik.pole_angle=math.pi/2
 ik.mute=True
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(out/'adult_male_anatomical_rig_study.blend'))
bpy.ops.export_scene.gltf(filepath=str(out/'adult_male_anatomical_rig_study.glb'),export_format='GLB',export_animations=False,export_skins=True,export_cameras=False,export_lights=False)
