"""First boar art candidate; Blender 4.x, metres, -Y forward and Z up.
Creates real editable mesh, baked albedo, three mesh LODs and GLB render evidence.
Not a finished or approved animal, no skeleton or animation in this stage.
"""
import bpy, math, os, json, random
import numpy as np
from PIL import Image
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

def leg_loft(name,x,rings,sides=20):
    # Horizontal rings retain the tapered joint anatomy instead of stacked spheres.
    verts=[(x+rx*cos(2*pi*i/sides),y+ry*sin(2*pi*i/sides),z)
           for z,y,rx,ry in rings for i in range(sides)]
    faces=[]
    for j in range(len(rings)-1):
        for i in range(sides):
            a=j*sides+i; b=j*sides+(i+1)%sides
            faces.append((a,b,b+sides,a+sides))
    faces.extend([tuple(reversed(range(sides))),tuple(range((len(rings)-1)*sides,len(rings)*sides))])
    return mesh(name,verts,faces)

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
    for tag,rings in [
        ('fore',[(.045,-.33,.045,.044),(.105,-.32,.043,.046),(.19,-.31,.042,.05),(.29,-.32,.052,.06),(.38,-.35,.07,.078),(.49,-.32,.103,.11),(.62,-.30,.135,.15),(.76,-.29,.10,.12)]),
        ('hind',[(.045,.41,.045,.047),(.105,.43,.043,.046),(.19,.46,.047,.055),(.25,.46,.055,.063),(.36,.32,.085,.093),(.47,.32,.125,.14),(.61,.37,.145,.16),(.70,.39,.10,.10)])]:
        parts.append(leg_loft(tag+str(side),x,rings))
        py=rings[0][1]
        for dx in [-.023,.023]:
            o=leg_loft('Cloven hoof',x+dx,[(.005,py-.019,.022,.055),(.018,py-.019,.024,.056),(.046,py-.005,.023,.048),(.075,py+.006,.018,.032)],12)
            o.data.materials.append(hoof)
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
body.data.materials.clear()
body.data.materials.append(coat)
for face in body.data.polygons: face.material_index=0
nodes=coat.node_tree.nodes; links=coat.node_tree.links
bs=nodes.get('Principled BSDF'); output=nodes.get('Material Output')
vc=nodes.new('ShaderNodeRGB'); vc.outputs[0].default_value=(.18,.105,.059,1)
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
# Anatomical coat shading derived from the object's height; independent of fragile vertex-color attributes.
sep=nodes.new('ShaderNodeSeparateXYZ'); links.new(coord.outputs['Generated'],sep.inputs[0])
tones=nodes.new('ShaderNodeValToRGB')
tones.color_ramp.elements[0].color=(.055,.036,.023,1)
tones.color_ramp.elements[1].color=(.075,.042,.022,1)
for position,color in [(0.28,(.11,.065,.037,1)),(.55,(.24,.145,.080,1)),(.74,(.17,.093,.046,1))]:
    tones.color_ramp.elements.new(position).color=color
links.new(sep.outputs['Z'],tones.inputs[0])
links.new(tones.outputs['Color'],mix.inputs[1]); links.new(ramp.outputs['Color'],mix.inputs[2])
emit=nodes.new('ShaderNodeEmission'); links.new(mix.outputs[0],emit.inputs[0])
links.new(emit.outputs[0],output.inputs['Surface'])
image=bpy.data.images.new('Boar_Albedo',width=1024,height=1024,alpha=False)
tex=nodes.new('ShaderNodeTexImage'); tex.image=image
active(body)
for node in nodes: node.select=False
tex.select=True; nodes.active=tex
bpy.context.scene.render.engine='CYCLES'; bpy.context.scene.cycles.samples=8
bpy.context.scene.cycles.use_denoising=False
bpy.context.scene.render.bake.margin=12
bpy.context.scene.render.bake.use_selected_to_active=False
bpy.ops.object.bake(type='EMIT')
image.filepath_raw=str(OUT/'boar-albedo.png'); image.file_format='PNG'; image.save()
pixels=np.asarray(Image.open(OUT/'boar-albedo.png').convert('RGB'))
lit=np.max(pixels,axis=2)>24
assert lit.mean()>.20, 'Baked UV albedo is black or mostly empty'
assert np.std(pixels[lit].astype(float),axis=0).mean()>5, 'Baked coat lacks color variation'
image.pack()
links.new(tex.outputs['Color'],bs.inputs['Base Color'])
links.new(bs.outputs[0],output.inputs['Surface'])
# Preserve sculpt colour on the source mesh; do not export it on the baked material.
# Disable vertex colour at the GLB exporter instead of removing a bake-required attribute.
# Facial details and ears, tusks, hooves, tail, restrained short ridge.
oval('Snout disk',(0,-.993,.435),(.092,.043,.064),hide)
for side in [-1,1]:
    oval('Nostril',(side*.034,-1.030,.447),(.018,.008,.012),dark)
    # Fit eye components to the actual sculpt surface rather than floating spheres.
    hit,point,normal,_=body.ray_cast(Vector((side*.6,-.705,.65)),Vector((-side,0,0)))
    assert hit, 'Eye socket ray misses head'
    oval('Dark eyelid',point-normal*.004,(.012,.028,.017),mane)
    oval('Recessed iris',point+normal*.004,(.009,.016,.011),iris)
    oval('Pupil',point+normal*.011,(.004,.009,.008),eye)
    # Broad, flattened pointed pinna with shaded interior.
    ear=leg_loft('Outer ear',side*.16,[(.77,-.55,.060,.037),(.83,-.56,.079,.031),(.91,-.54,.057,.024),(.99,-.50,.025,.014),(1.015,-.48,.004,.006)],16)
    ear.data.materials.append(ear_mat)
    inner=leg_loft('Inner ear',side*.16,[(.82,-.586,.042,.006),(.88,-.572,.046,.006),(.96,-.533,.017,.004),(.99,-.51,.003,.003)],12)
    inner.data.materials.append(mane)
    tapered('Tusk',[(side*.096,-.868,.401),(side*.133,-.898,.409),(side*.155,-.911,.45),(side*.152,-.902,.50)],[.025,.021,.012,.002],ivory)
tapered('Tail',[(0,.60,.62),(.015,.70,.53),(.035,.76,.44),(.055,.77,.39)],[.028,.021,.013,.005],ear_mat)
# Short irregular bristles seated on the sculpt surface, combined into one mesh.
rng=random.Random(731)
verts=[]; faces=[]
for i in range(320):
    y=rng.uniform(-.45,.39); x=rng.uniform(-.075,.075)
    hit,p,n,_=body.ray_cast(Vector((x,y,1.4)),Vector((0,0,-1)))
    if not hit or p.z<.76: continue
    length=rng.uniform(.018,.047)*(1-.35*abs(x)/.075)
    width=rng.uniform(.0013,.0032)
    tip=p+Vector((rng.uniform(-.007,.007),length*.7,length*.75))
    start=p-n*.003
    k=len(verts)
    verts.extend([start+Vector((-width,0,0)),start+Vector((width,0,0)),tip,start+Vector((0,-width,0)),start+Vector((0,width,0))])
    faces.extend([(k,k+1,k+2),(k+3,k+4,k+2)])
bristles=mesh('Natural dorsal bristles',verts,faces)
bristles.data.materials.append(mane)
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
scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.48,.51,.55,1)
scene.world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.38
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
