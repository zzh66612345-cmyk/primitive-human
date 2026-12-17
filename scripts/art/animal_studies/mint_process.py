import bpy, math, sys
from pathlib import Path
from mathutils import Vector

slug, height = sys.argv[sys.argv.index("--")+1:]; height=float(height)
root=Path("/dev/shm/mint-work/project")
source=Path("/dev/shm/mint-work")/(slug+".glb")
out=root/"assets/studies/mint"/slug
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
assert meshes
bpy.context.view_layer.update()
corners=[o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
low=min(v.z for v in corners); high=max(v.z for v in corners)
size=height/(high-low)
for o in meshes:
 o.location*=size
 o.scale*=size
 o.location.z-=low*size
 for poly in o.data.polygons: poly.use_smooth=True
bpy.context.view_layer.update()
for o in meshes:
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
bpy.ops.file.pack_all()
bpy.context.scene.unit_settings.system="METRIC"
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/(slug+".blend")),compress=True)
def export(name):
 bpy.ops.object.select_all(action='DESELECT')
 for obj in meshes:obj.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(out/(name+".glb")),export_format='GLB',use_selection=True,export_animations=False,export_skins=False)
export(slug)
for level,ratio in [(1,.5),(2,.25)]:
 for o in meshes:
  bpy.context.view_layer.objects.active=o
  mod=o.modifiers.new("LOD","DECIMATE");mod.ratio=ratio
  bpy.ops.object.modifier_apply(modifier=mod.name)
 export(slug+"_lod"+str(level))
# Render full quality from the saved source scene.
bpy.ops.wm.open_mainfile(filepath=str(out/(slug+".blend")))
scene=bpy.context.scene
meshes=[o for o in scene.objects if o.type=="MESH"]
bpy.context.view_layer.update()
points=[o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
center=(Vector((min(p.x for p in points),min(p.y for p in points),min(p.z for p in points)))+Vector((max(p.x for p in points),max(p.y for p in points),max(p.z for p in points))))/2
size=max((max(p.x for p in points)-min(p.x for p in points)),(max(p.y for p in points)-min(p.y for p in points)),height)
bpy.ops.object.camera_add(location=center+Vector((size*2.0,-size*2.8,size*1.15)))
cam=bpy.context.object;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.type='ORTHO';cam.data.ortho_scale=size*1.65;scene.camera=cam
for loc,power,scale in [((4,-6,7),1100,5),((-4,2,5),850,4)]:
 bpy.ops.object.light_add(type='AREA',location=center+Vector(loc))
 obj=bpy.context.object;obj.data.energy=power;obj.data.shape='DISK';obj.data.size=scale;obj.rotation_euler=(center-obj.location).to_track_quat('-Z','Y').to_euler()
scene.world=bpy.data.worlds.new('Studio');scene.world.color=(.26,.26,.26)
scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False
scene.render.resolution_x=1000;scene.render.resolution_y=760;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.render.filepath=str(out/(slug+".png"))
bpy.ops.render.render(write_still=True)
print("COMPLETED",slug)
