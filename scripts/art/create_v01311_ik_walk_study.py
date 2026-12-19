"""Build an isolated visual-IK-baked adult walk study; not production-ready."""
import os
from pathlib import Path
import bpy, math
from mathutils import Vector
from bpy_extras.anim_utils import bake_action, BakeOptions
out=Path(os.environ["V01311_IK_WALK_DIR"])
out.mkdir(parents=True,exist_ok=True)
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
rig.data.pose_position='POSE'
for p in rig.pose.bones:p.matrix_basis.identity()
for track in rig.animation_data.nla_tracks:track.mute=True
rig.animation_data.action=bpy.data.actions.new('walk_ik_controls_study')
for side in ('L','R'):rig.pose.bones['shin_'+side].constraints['Study leg IK'].mute=False
pelvis=rig.pose.bones['pelvis']
bpy.context.scene.frame_set(1)
bpy.context.view_layer.update()
base={side:rig.pose.bones['control_foot_'+side].matrix.copy() for side in ('L','R')}
for frame in range(25):
 bpy.context.scene.frame_set(frame+1)
 pelvis.location.y=-0.045
 pelvis.keyframe_insert(data_path='location',frame=frame+1)
 for side,offset in (('L',0.0),('R',0.5)):
  phase=(frame/24.0+offset)%1.0; stance=0.62
  if phase<stance: horizontal=-0.18+0.36*phase/stance; lift=0.0
  else:
   u=(phase-stance)/(1.0-stance);smooth=u*u*(3-2*u)
   horizontal=0.18-0.36*smooth;lift=0.055*math.sin(math.pi*u)
  p=rig.pose.bones['control_foot_'+side];m=base[side].copy();m.translation+=Vector((0,horizontal,lift));p.matrix=m
  p.keyframe_insert(data_path='location',frame=frame+1)
 bpy.context.view_layer.update()
 # Author a level ankle orientation in armature space so the planted sole
 # does not inherit the shin's rotation. This is not terrain-aware IK.
 for side in ('L','R'):
  foot=rig.pose.bones['foot_'+side]
  foot.rotation_mode='QUATERNION'
  transform=foot.bone.matrix_local.copy()
  transform.translation=foot.head.copy()
  foot.matrix=transform
  foot.keyframe_insert(data_path='rotation_quaternion',frame=frame+1)
 bpy.context.view_layer.update()
names=['pelvis','thigh_L','shin_L','foot_L','thigh_R','shin_R','foot_R']
expected=[];max_target_error=0.0
for frame in range(1,26):
 bpy.context.scene.frame_set(frame);bpy.context.view_layer.update()
 expected.append({n:rig.pose.bones[n].matrix.copy() for n in names})
 for side in ('L','R'):
  max_target_error=max(max_target_error,(rig.pose.bones['shin_'+side].tail-rig.pose.bones['control_foot_'+side].head).length)
options=BakeOptions(only_selected=False,do_pose=True,do_object=False,do_visual_keying=True,do_constraint_clear=True,do_parents_clear=False,do_clean=False,do_location=True,do_rotation=True,do_scale=True,do_bbone=False,do_custom_props=False)
baked=bake_action(rig,action=None,frames=range(1,26),bake_options=options)
if baked is None:raise RuntimeError('No baked action')
baked.name='walk_ik_study';rig.animation_data.action=baked
max_translation=0.0;max_angle=0.0
for frame,poses in enumerate(expected,1):
 bpy.context.scene.frame_set(frame);bpy.context.view_layer.update()
 for name,m in poses.items():
  actual=rig.pose.bones[name].matrix
  max_translation=max(max_translation,(m.translation-actual.translation).length)
  max_angle=max(max_angle,m.to_quaternion().rotation_difference(actual.to_quaternion()).angle)
print('V01311_VISUAL_BAKE frames=25 max_target_error_m=',max_target_error,'max_translation_error_m=',max_translation,'max_rotation_error_rad=',max_angle)
if max_target_error>0.001 or max_translation>0.0001 or max_angle>0.001:
 raise RuntimeError('Visual IK bake did not preserve the sampled poses')
rig.animation_data.action=None
# Old clips and the old corrective belonged to a differently oriented rig.
# Muted NLA tracks are still exported by some Blender versions, so remove
# them only from this isolated generated copy.
for old in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(old)
for mesh in [o for o in bpy.context.scene.objects if o.type=='MESH' and any(m.type=='ARMATURE' for m in o.modifiers)]:
 if mesh.data.shape_keys:mesh.shape_key_clear()
track=rig.animation_data.nla_tracks.new()
track.name='walk_ik_study'
track.strips.new('walk_ik_study',1,baked)
bpy.context.scene.frame_set(1)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(out/'adult_male_ik_walk_study.blend'))
bpy.ops.export_scene.gltf(filepath=str(out/'adult_male_ik_walk_study.glb'),export_format='GLB',export_animations=True,export_animation_mode='NLA_TRACKS',export_skins=True,export_morph_animation=True,export_cameras=False,export_lights=False)
