"""Non-destructive art trials on existing textured meshes. Not anatomical certification."""
import bpy, math, sys, json, struct
from pathlib import Path
from mathutils import Vector
import numpy as np

root=Path.cwd()
out=Path(sys.argv[sys.argv.index("--")+1]); out.mkdir(parents=True,exist_ok=True)
def smooth(a,b,x):
    t=max(0.,min(1.,(x-a)/(b-a)))
    return t*t*(3.-2.*t)
def geometry(kind,p,lo,span):
    # GLTF front is +Z in Godot, hence -Y in Blender for these four assets.
    # Broad, smooth masks only: avoid creating new disconnected parts.
    x,y,z=p
    xc=(x-(lo.x+span.x*.5))/max(span.x,1e-6)
    front=(lo.y+span.y-y)/max(span.y,1e-6)
    h=(z-lo.z)/max(span.z,1e-6)
    if kind=="cow":
        # Longer trunk, leaner lower body, broader outward horn silhouette.
        y=lo.y+span.y*.5+(y-lo.y-span.y*.5)*1.12
        x-=xc*span.x*.10*smooth(.22,.42,h)*(1-smooth(.57,.76,h))
        x+=xc*span.x*.15*smooth(.76,.92,h)*smooth(.58,.80,front)
    elif kind=="wolf":
        # Soften over-large neck ruff, lengthen forward muzzle gently.
        ruff=smooth(.48,.64,front)*(1-smooth(.76,.88,front))*smooth(.39,.58,h)*(1-smooth(.80,.96,h))
        x-=xc*span.x*.18*ruff
        y-=span.y*.045*smooth(.72,.94,front)*smooth(.48,.57,h)*(1-smooth(.70,.85,h))
        # Lower the raised distal tail gradually without changing the hind leg base.
        z-=span.z*.11*(1-smooth(.05,.25,front))*smooth(.30,.50,h)
    elif kind=="dog":
        # More robust trunk and muzzle; do not claim an accurate prehistoric breed.
        trunk=smooth(.22,.38,front)*(1-smooth(.66,.81,front))*smooth(.30,.48,h)*(1-smooth(.67,.82,h))
        x+=xc*span.x*.22*trunk
        y-=span.y*.035*smooth(.75,.95,front)*smooth(.48,.59,h)*(1-smooth(.73,.90,h))
    elif kind=="sheep":
        # Reduce the exaggerated upper horn/head width only slightly.
        x-=xc*span.x*.10*smooth(.65,.87,h)*smooth(.55,.79,front)
    elif kind=="rabbit":
        # Slightly reduce exaggerated upper ear length, preserving the resting pose.
        z-=span.z*.045*smooth(.72,1.0,h)
    return Vector((x,y,z))

def meshes():
    return [o for o in bpy.context.scene.objects if o.type=="MESH"]
def bounds(objects):
    bpy.context.view_layer.update()
    pts=[o.matrix_world@v.co for o in objects for v in o.data.vertices]
    lo=Vector(tuple(min(p[i] for p in pts) for i in range(3)))
    hi=Vector(tuple(max(p[i] for p in pts) for i in range(3)))
    return lo,hi
def select(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
def export(path,objects):
    select(objects)
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,export_animations=False,export_skins=False)
def render(path,objects,tag=""):
    path.mkdir(parents=True,exist_ok=True)
    lo,hi=bounds(objects); center=(lo+hi)*.5; size=max(hi-lo)
    scene=bpy.context.scene
    scene.world=bpy.data.worlds.new("Review sky");scene.world.use_nodes=True
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value=(.42,.45,.48,1)
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value=.38
    bpy.ops.object.camera_add(location=center+Vector((size*2.2,-size*2.8,size*.95)))
    cam=bpy.context.object;cam.rotation_euler=(center-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.type="ORTHO";cam.data.ortho_scale=size*1.45;scene.camera=cam
    for off,power,spread in [((2,-3,4),110,3),((-3,2,3),80,4)]:
        bpy.ops.object.light_add(type="AREA",location=center+Vector(off)*size)
        lamp=bpy.context.object;lamp.data.energy=power*size*size;lamp.data.shape="DISK";lamp.data.size=spread*size
        lamp.rotation_euler=(center-lamp.location).to_track_quat("-Z","Y").to_euler()
    scene.render.engine="CYCLES";scene.cycles.samples=48;scene.cycles.use_denoising=False
    scene.render.resolution_x=960;scene.render.resolution_y=720;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    for name,offset in [("three-quarter",(2.2,-2.8,.95)),("side",(3.8,0,.5))]:
        cam.location=center+Vector(offset)*size;cam.rotation_euler=(center-cam.location).to_track_quat("-Z","Y").to_euler()
        scene.render.filepath=str(path/(tag+name+".png"));bpy.ops.render.render(write_still=True)

def tone_coat(kind,objects,folder):
    settings={"cow":(.94,.96,.91,.90),"wolf":(1.0,.90,.73,.70),"dog":(.88,.91,.79,.62),"sheep":(.96,.94,.88,.90),"rabbit":(.96,.93,.85,.92)}
    r,g,b,sat=settings[kind]
    processed={}
    for obj in objects:
        for mat in obj.data.materials:
            if not mat or not mat.use_nodes:continue
            for node in mat.node_tree.nodes:
                if node.type!="BSDF_PRINCIPLED":continue
                base=node.inputs["Base Color"]
                if not base.is_linked:continue
                tex=base.links[0].from_node
                if tex.type!="TEX_IMAGE" or not tex.image:continue
                img=tex.image
                if img.name not in processed:
                    values=np.empty(len(img.pixels),dtype=np.float32);img.pixels.foreach_get(values)
                    pixels=values.reshape(-1,4)
                    rgb=pixels[:,:3].copy()
                    luminance=rgb@np.array([.2126,.7152,.0722],dtype=np.float32)
                    rgb=luminance[:,None]+(rgb-luminance[:,None])*sat
                    pixels[:,:3]=np.clip(rgb*np.array([r,g,b],dtype=np.float32),0.,1.)
                    opaque=bool(np.min(pixels[:,3])>=.999)
                    # Original five animals have fully opaque coats. Keep 2K detail
                    # without storing an unnecessary alpha channel or lossless PNG.
                    adjusted=bpy.data.images.new("refined_"+kind,width=img.size[0],height=img.size[1],alpha=not opaque)
                    adjusted.colorspace_settings.name=img.colorspace_settings.name
                    adjusted.pixels.foreach_set(values);adjusted.update()
                    extension=".jpg" if opaque else ".png"
                    target=folder/("coat-"+str(len(processed))+extension)
                    bpy.context.scene.render.image_settings.quality=94
                    adjusted.filepath_raw=str(target);adjusted.file_format="JPEG" if opaque else "PNG";adjusted.save()
                    adjusted.pack()
                    processed[img.name]=adjusted
                tex.image=processed[img.name]

for kind in ["cow","sheep","wolf","dog","rabbit"]:
    folder=out/kind;folder.mkdir(exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(root/"assets/animals/review"/(kind+"_lod0.glb")))
    objects=meshes();assert objects
    # Identical studio settings for source and trial; save baseline before edits.
    render(folder,objects,"original-")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(root/"assets/animals/review"/(kind+"_lod0.glb")))
    objects=meshes();assert objects
    lo,hi=bounds(objects);span=hi-lo
    before=sum(len(o.data.polygons) for o in objects)
    for obj in objects:
        inv=obj.matrix_world.inverted()
        for vert in obj.data.vertices:
            vert.co=inv@geometry(kind,obj.matrix_world@vert.co,lo,span)
        obj.data.update()
    tone_coat(kind,objects,folder)
    bpy.ops.file.pack_all()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(folder/(kind+".blend")),compress=True)
    export(folder/(kind+"_lod0.glb"),objects)
    stats=[]
    for level,ratio in [(1,.5),(2,.125)]:
        duplicates=[]
        for obj in objects:
            copy=obj.copy();copy.data=obj.data.copy();bpy.context.collection.objects.link(copy);duplicates.append(copy)
        for obj in duplicates:
            select([obj]);mod=obj.modifiers.new("LOD","DECIMATE");mod.ratio=ratio
            bpy.ops.object.modifier_apply(modifier=mod.name)
        count=sum(len(o.data.polygons) for o in duplicates);stats.append(count)
        export(folder/(kind+"_lod"+str(level)+".glb"),duplicates)
        for obj in duplicates:bpy.data.objects.remove(obj,do_unlink=True)
    assert before>stats[0]>stats[1]>0
    render(folder,objects)
    size_report=[]
    for level in range(3):
        name=kind+"_lod"+str(level)+".glb"
        binary=(folder/name).read_bytes()
        length,=struct.unpack_from("<I",binary,12)
        gltf=json.loads(binary[20:20+length])
        source_size=(root/"assets/animals/review"/name).stat().st_size
        candidate_size=len(binary)
        images=[{"name":im.get("name",""),"mime":im.get("mimeType",""),"bytes":gltf["bufferViews"][im["bufferView"]]["byteLength"]} for im in gltf.get("images",[])]
        assert any("coat-" in im["name"] and im["mime"]=="image/jpeg" for im in images),images
        size_report.append({"lod":level,"original_bytes":source_size,"trial_bytes":candidate_size,"images":images})
        print("ART_SIZE",kind,level,source_size,candidate_size,flush=True)
    print("ART_TRIAL",kind,"faces",before,stats,flush=True)
    (folder/"metrics.json").write_text(json.dumps({"kind":kind,"faces":before,"lod_faces":stats,"size_report":size_report,"status":"unreviewed"}))
print("ANIMAL_ART_TRIAL_DONE",flush=True)
