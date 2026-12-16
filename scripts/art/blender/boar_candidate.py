"""First boar art candidate; Blender 4.x, metres, -Y forward and Z up.
Creates real editable mesh, baked albedo, three mesh LODs and GLB render evidence.
Not a finished or approved animal, no skeleton or animation in this stage.
"""
import bpy, math, os, json, random
from pathlib import Path
from mathutils import Vector
from mathutils.noise import noise_vector
from math import sin, cos, pi

OUT=Path(os.environ["ANIMAL_ART_OUT"])
OUT.mkdir(parents=True,exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)

def active(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active=o

def mesh(name,verts,faces):
    data=bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces)
    data.update()
    o=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(o)
    for p in data.polygons: p.use_smooth=True
    active(o)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    return o

def loft(name,rings,sides=32):
    # y, z centre, lateral width, vertical radius. Closed anatomical section.
    v=[(rx*cos(2*pi*i/sides),y,z+rz*sin(2*pi*i/sides))
       for y,z,rx,rz in rings for i in range(sides)]
    f=[]
    for j in range(len(rings)-1):
        for i in range(sides):
            a=j*sides+i; b=j*sides+(i+1)%sides
            f.append((a,b,b+sides,a+sides))
    f.extend([tuple(reversed(range(sides))),tuple(range((len(rings)-1)*sides,len(rings)*sides))])
    return mesh(name,v,f)

def oval(name,p,r,material=None,axis=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=16,location=p)
    o=bpy.context.object; o.name=name; o.scale=r
    if axis is not None:
        o.rotation_euler=Vector(axis).to_track_quat('Z','Y').to_euler()
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    for face in o.data.polygons: face.use_smooth=True
    if material: o.data.materials.append(material)
    return o

def limb(name,a,b,r1,r2):
    a,b=Vector(a),Vector(b)
    return oval(name,(a+b)/2,(r1,r2,(b-a).length/2+min(r1,r2)*0.55),axis=b-a)

def tapered(name,points,radii,material,sides=12):
    p=[Vector(x) for x in points]
    v=[]; f=[]
    for i,c in enumerate(p):
        tangent=(p[min(i+1,len(p)-1)]-p[max(0,i-1)]).normalized()
        basis=tangent.cross(Vector((1,0,0)))
        if basis.length<.01: basis=tangent.cross(Vector((0,1,0)))
        basis.normalize(); other=tangent.cross(basis).normalized()
        r=radii[i]
        for j in range(sides):
            a=2*pi*j/sides
            v.append(c+r*(basis*cos(a)+other*sin(a)))
    for i in range(len(p)-1):
        for j in range(sides):
            a=i*sides+j; b=i*sides+(j+1)%sides
            f.append((a,b,b+sides,a+sides))
    f.extend([tuple(reversed(range(sides))),tuple(range((len(p)-1)*sides,len(p)*sides))])
    o=mesh(name,v,f); o.data.materials.append(material)
    return o

def mat(name,color,rough=.8):
    m=bpy.data.materials.new(name); m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=(*color,1)
    bs.inputs['Roughness'].default_value=rough
    m.diffuse_color=(*color,1)
    return m

hide=mat('Snout leather',(.115,.065,.047),.72)
dark=mat('Nostrils',(.021,.015,.012),.81)
hoof=mat('Weathered hoof',(.048,.040,.034),.74)
ivory=mat('Warm tusk',(.57,.43,.26),.48)
eye=mat('Eye pupil',(.012,.009,.006),.29)
iris=mat('Amber iris',(.19,.098,.035),.43)
ear_mat=mat('Ear hide',(.115,.075,.049),.90)
mane=mat('Bristles',(.047,.031,.022),.94)

parts=[]
# Deep shoulder, sloping rump, shallow tucked belly, small tapered neck and wedge head.
parts.append(loft('Torso sculpt',[
    (-.58,.69,.08,.12),(-.48,.70,.20,.26),(-.32,.70,.29,.34),
    (-.12,.67,.32,.34),(.12,.63,.30,.30),(.35,.59,.25,.25),
    (.53,.56,.19,.20),(.63,.55,.08,.10),(.66,.55,.015,.02)]))
parts.append(loft('Head sculpt',[
    (-1.00,.43,.075,.060),(-.92,.46,.101,.084),(-.82,.50,.125,.107),
    (-.71,.56,.157,.154),(-.61,.62,.178,.202),(-.49,.65,.200,.24),(-.33,.67,.20,.22)]))
for side in [-1,1]:
    x=side*.19
    # Forelegs descend under the shoulder, hind hocks angle back then down.
    for tag,joints,radii in [
        ('fore',[(x,-.31,.72),(x,-.32,.37),(x,-.30,.16),(x,-.34,.065)],[(.12,.115),(.073,.073),(.043,.047)]),
        ('hind',[(x,.39,.62),(x,.28,.35),(x,.49,.17),(x,.43,.065)],[(.135,.14),(.073,.08),(.045,.047)])]:
        for k,(r1,r2) in enumerate(radii):
            parts.append(limb(tag+str(side)+str(k),joints[k],joints[k+1],r1,r2))
        px,py,_=joints[-1]
        for dx in [-.026,.026]:
            oval('Split hoof',(px+dx,py-.025,.045),(.027,.063,.043),hoof)
# Merge continuous body volumes, then smooth and decimate into an editable sculpt draft.
bpy.ops.object.select_all(action='DESELECT')
for o in parts: o.select_set(True)
bpy.context.view_layer.objects.active=parts[0]
bpy.ops.object.join()
body=bpy.context.object; body.name='Boar_Body'
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
rem=body.modifiers.new('Sculpt volume union','REMESH')
rem.mode='VOXEL'; rem.voxel_size=.013; rem.use_smooth_shade=True
bpy.ops.object.modifier_apply(modifier=rem.name)
sm=body.modifiers.new('Surface smoothing','SMOOTH'); sm.factor=.55; sm.iterations=4
bpy.ops.object.modifier_apply(modifier=sm.name)
dec=body.modifiers.new('LOD0 triangle budget','DECIMATE')
dec.ratio=min(1.0,13500/max(1,len(body.data.polygons)*2))
bpy.ops.object.modifier_apply(modifier=dec.name)
for p in body.data.polygons: p.use_smooth=True
# Colour sculpt: lighter cheek/belly, dark saddle and lower limbs, subtle deterministic grain.
attr=body.data.color_attributes.new(name='Coat',type='FLOAT_COLOR',domain='POINT')
for v in body.data.vertices:
    x,y,z=v.co
    back=max(0,min(1,(z-.67)/.28)); belly=max(0,min(1,(.59-z)/.24))
    muzzle=max(0,min(1,(-y-.68)/.27)); leg=max(0,min(1,(.30-z)/.28))
    n=noise_vector(v.co*13.0)[0]*.026
    base=(.145,.087,.049)
    rgb=[max(.018,c*(1-.40*back-.32*leg+.20*belly+.10*muzzle)+n) for c in base]
    attr.data[v.index].color=(*rgb,1)
# Bake the body colour and fine directional coat noise into a portable UV albedo.
active(body)
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(66),island_margin=.02)
bpy.ops.object.mode_set(mode='OBJECT')
coat=mat('Baked boar coat',(.145,.087,.049),.88)
body.data.materials.append(coat)
nodes=coat.node_tree.nodes; links=coat.node_tree.links
bs=nodes.get('Principled BSDF'); output=nodes.get('Material Output')
vc=nodes.new('ShaderNodeVertexColor'); vc.layer_name='Coat'
coord=nodes.new('ShaderNodeTexCoord')
mapping=nodes.new('ShaderNodeVectorMath'); mapping.operation='MULTIPLY'
mapping.inputs[1].default_value=(95,38,160)
links.new(coord.outputs['Generated'],mapping.inputs[0])
noise=nodes.new('ShaderNodeTexNoise'); noise.inputs['Scale'].default_value=2.2
noise.inputs['Detail'].default_value=2.0
links.new(mapping.outputs['Vector'],noise.inputs['Vector'])
ramp=nodes.new('ShaderNodeValToRGB')
ramp.color_ramp.elements[0].color=(.72,.72,.72,1)
ramp.color_ramp.elements[1].color=(1.12,1.12,1.12,1)
links.new(noise.outputs['Fac'],ramp.inputs[0])
mix=nodes.new('ShaderNodeMixRGB'); mix.blend_type='MULTIPLY'; mix.inputs[0].default_value=1
links.new(vc.outputs['Color'],mix.inputs[1]); links.new(ramp.outputs['Color'],mix.inputs[2])
emit=nodes.new('ShaderNodeEmission'); links.new(mix.outputs[0],emit.inputs[0])
links.new(emit.outputs[0],output.inputs['Surface'])
image=bpy.data.images.new('Boar_Albedo',width=1024,height=1024,alpha=False)
tex=nodes.new('ShaderNodeTexImage'); tex.image=image
nodes.active=tex
bpy.context.scene.render.engine='CYCLES'; bpy.context.scene.cycles.samples=8
bpy.context.scene.render.bake.margin=12
bpy.ops.object.bake(type='EMIT')
image.filepath_raw=str(OUT/'boar-albedo.png'); image.file_format='PNG'; image.save()
image.pack()
links.new(tex.outputs['Color'],bs.inputs['Base Color'])
links.new(bs.outputs[0],output.inputs['Surface'])
# Preserve sculpt colour on the source mesh; do not export it on the baked material.
# Disable vertex colour at the GLB exporter instead of removing a bake-required attribute.
# Facial details and ears, tusks, hooves, tail, restrained short ridge.
oval('Snout disk',(0,-.993,.435),(.092,.043,.064),hide)
for side in [-1,1]:
    oval('Nostril',(side*.034,-1.030,.447),(.018,.008,.012),dark)
    oval('Eye socket',(side*.157,-.714,.643),(.019,.034,.026),ear_mat)
    oval('Eye iris',(side*.171,-.716,.646),(.013,.018,.017),iris)
    oval('Eye pupil',(side*.181,-.721,.646),(.006,.009,.012),eye)
    # Pointed triangular ear silhouette with real thickness.
    p=[(side*.124,-.56,.78),(side*.170,-.51,.88),(side*.215,-.46,1.025)]
    tapered('Ear',p,[.076,.073,.006],ear_mat,10)
    tapered('Tusk',[(side*.096,-.868,.401),(side*.133,-.898,.409),(side*.155,-.911,.45),(side*.152,-.902,.50)],[.025,.021,.012,.002],ivory)
tapered('Tail',[(0,.60,.62),(.015,.70,.53),(.035,.76,.44),(.055,.77,.39)],[.028,.021,.013,.005],ear_mat)
# A sparse, short, continuous ridge of bristle clumps rather than individual hair simulation.
rng=random.Random(731)
for i in range(24):
    y=-.39+i*.032
    z=1.00-.19*max(0.0,(y+.34)/.85)**1.6
    x=rng.uniform(-.025,.025)
    tapered('Dorsal tuft',[(x,y,z-.021),(x*.8,y+.018,z+.018),(x*.7,y+.043,z+.036+rng.random()*.016)],[.014,.009,.0015],mane,5)
# Source and exact GLB exports, with standalone mesh LODs.
objects=[o for o in bpy.context.scene.objects if o.type=='MESH']
def triangles(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)
def export(name,obs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active=obs[0]
    bpy.ops.export_scene.gltf(filepath=str(OUT/name),export_format='GLB',use_selection=True,export_yup=True,export_colors=False)
    assert (OUT/name).stat().st_size>1000
    return sum(triangles(o) for o in obs)

bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'boar-source.blend'))
counts={'LOD0':export('boar-lod0.glb',objects)}
# Preserve the material atlas while reducing geometry; merge all parts per LOD.
for level,ratio in [(1,.42),(2,.15)]:
    clones=[]
    for o in objects:
        c=o.copy(); c.data=o.data.copy(); bpy.context.collection.objects.link(c); clones.append(c)
        if len(c.data.polygons)>12:
            active(c); mod=c.modifiers.new('LOD','DECIMATE'); mod.ratio=ratio
            bpy.ops.object.modifier_apply(modifier=mod.name)
    counts['LOD'+str(level)]=export('boar-lod%d.glb'%level,clones)
    for o in clones: bpy.data.objects.remove(o,do_unlink=True)
assert counts['LOD0']>counts['LOD1']>counts['LOD2']>0
# Render the exact reimported GLB, not the source scene or an AI reference picture.
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.gltf(filepath=str(OUT/'boar-lod0.glb'))
render_meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
assert render_meshes
coords=[o.matrix_world@Vector(c) for o in render_meshes for c in o.bound_box]
low=[min(p[i] for p in coords) for i in range(3)]
high=[max(p[i] for p in coords) for i in range(3)]
assert abs(low[2])<.08 and 1.5<high[1]-low[1]<2.2
floor=mat('Neutral ground',(.16,.19,.13),.93)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.005))
bpy.context.object.data.materials.append(floor)
scene=bpy.context.scene; scene.render.engine='CYCLES'
scene.cycles.samples=64; scene.cycles.use_denoising=False
scene.render.resolution_x=960; scene.render.resolution_y=720; scene.render.resolution_percentage=100
scene.world.color=(.22,.22,.22)
def light(name,position,power,size):
    data=bpy.data.lights.new(name,'AREA'); data.energy=power; data.shape='DISK'; data.size=size
    obj=bpy.data.objects.new(name,data); bpy.context.collection.objects.link(obj); obj.location=position
    obj.rotation_euler=(Vector((0,0,.55))-obj.location).to_track_quat('-Z','Y').to_euler()
light('Soft daylight',(3,-4,5),680,5)
light('Sky fill',(-3,1,4),350,4)
bpy.ops.object.camera_add(); camera=bpy.context.object; scene.camera=camera
camera.data.type='ORTHO'; camera.data.ortho_scale=2.8
for name,pos in [('three-quarter',(3,-4,1.8)),('side',(5,0,1.35)),('front',(0,-5,1.4)),('rear',(2,5,1.5))]:
    camera.location=pos
    camera.rotation_euler=(Vector((0,-.08,.55))-camera.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=str(OUT/('boar-'+name+'.png'))
    bpy.ops.render.render(write_still=True)
manifest={'status':'draft_pending_visual_review','species':'pig','mesh_triangles':counts,'bounds_metres':{'min':low,'max':high},'texture':'1024px baked albedo','rigged':False,'animated':False,'render_source':'reimported boar-lod0.glb'}
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2))
print('BOAR_ART_RESULT',json.dumps(manifest))
