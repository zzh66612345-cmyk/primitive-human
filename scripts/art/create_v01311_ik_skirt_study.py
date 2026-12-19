"""Author skirt guides against the baked leg deformation in an isolated study."""
import os
from pathlib import Path
import bpy
out=Path(os.environ["V01311_IK_SKIRT_DIR"])
out.mkdir(parents=True,exist_ok=True)
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
for track in rig.animation_data.nla_tracks:track.mute=True
action=bpy.data.actions['walk_ik_study']
rig.animation_data.action=action
for frame in range(1,26):
 bpy.context.scene.frame_set(frame)
 bpy.context.view_layer.update()
 transforms={}
 for side in ('L','R'):
  thigh=rig.pose.bones['thigh_'+side]
  delta=thigh.matrix@thigh.bone.matrix_local.inverted()
  for area in ('front','back'):
   guide=rig.pose.bones['skirt_'+area+'_'+side]
   transforms[guide.name]=delta@guide.bone.matrix_local
 for name,matrix in transforms.items():
  guide=rig.pose.bones[name]
  guide.rotation_mode='QUATERNION'
  guide.matrix=matrix
  guide.keyframe_insert(data_path='location',frame=frame,group=name)
  guide.keyframe_insert(data_path='rotation_quaternion',frame=frame,group=name)
  guide.keyframe_insert(data_path='scale',frame=frame,group=name)
 bpy.context.view_layer.update()
rig.animation_data.action=None
for old in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(old)
track=rig.animation_data.nla_tracks.new()
track.name='walk_ik_study'
track.strips.new('walk_ik_study',1,action)
bpy.context.scene.frame_set(1)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(out/'adult_male_ik_skirt_study.blend'))
bpy.ops.export_scene.gltf(filepath=str(out/'adult_male_ik_skirt_study.glb'),export_format='GLB',export_animations=True,export_animation_mode='NLA_TRACKS',export_skins=True,export_cameras=False,export_lights=False)
print('IK_SKIRT_GUIDES frames=25')
