"""Blender 4.3 background workshop. Coordinates in metres, Y up, +Z forward."""
import argparse
import bpy, bmesh, math, sys, random
from math import sin,cos,pi,sqrt,exp,atan2
from pathlib import Path
from mathutils import Vector as V
import numpy as np

here=Path(__file__).resolve().parent
sys.path.insert(0,str(here))
from anatomy import shape
parser = argparse.ArgumentParser(description="Build the three adult modelling studies in Blender")
parser.add_argument("inputs", type=Path)
parser.add_argument("subjects", nargs="*", choices=("male", "female", "boar"))
output = parser.add_mutually_exclusive_group()
output.add_argument("--blend-dir", type=Path, help="Save separate editable Blender projects")
output.add_argument("--glb-dir", type=Path, help="Write GLBs to a separate directory for comparison")
options = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
inputs = options.inputs
out = options.glb_dir or here.parents[2] / 'assets/studies/v0129'
tau=2*pi
rng=random.Random(129)
def clip(x):
    return min(1,max(0,x))

def dye(hexcode,light=1):
    return tuple((int(hexcode[i:i+2],16)/255)**2.2 *light for i in (0,2,4))+(1.,)

def material(name,texture=None,rough=.8):
    if name in bpy.data.materials: return bpy.data.materials[name]
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    bs=nodes['Principled BSDF']
    bs.inputs['Roughness'].default_value=rough
    bs.inputs['Metallic'].default_value=0.
    if texture:
        img=nodes.new('ShaderNodeTexImage')
        img.image=bpy.data.images.load(str(inputs/(texture+'.jpg')),check_existing=True)
        link(img.outputs['Color'],bs.inputs['Base Color'])
    return mat

def mesh(name,verts,faces,uv,colors,mat):
    data=bpy.data.meshes.new(name)
    data.from_pydata([(x,-z,y) for x,y,z in verts],[],faces)
    data.update()
    lay=data.uv_layers.new()
    lay.data.foreach_set('uv',np.array(uv,dtype='f').ravel())
    attr=data.color_attributes.new(name='Pigment',type='FLOAT_COLOR',domain='POINT')
    attr.data.foreach_set('color',np.array(colors,dtype='f').ravel())
    data.materials.append(mat)
    data.polygons.foreach_set('use_smooth',np.ones(len(faces),dtype=bool))
    obj=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(obj)
    return obj

def apply(obj,kind,**options):
    bpy.context.view_layer.objects.active=obj
    mod=obj.modifiers.new(kind,kind)
    for k,v in options.items():setattr(mod,k,v)
    bpy.ops.object.modifier_apply(modifier=mod.name)

class Fabric:
    def __init__(self,mat):
        self.mat=mat
        self.verts,self.faces,self.uv,self.colors=[],[],[],[]
    def create(self,name):
        return mesh(name,self.verts,self.faces,self.uv,self.colors,self.mat)
    def sheet(self,cols,rows,fn,u=1,v=1,loop=True,reverse=False):
        start=len(self.verts)
        stride=cols if loop else cols+1
        for j in range(rows+1):
            for i in range(stride):
                p,col=fn(i/cols,j/rows)
                self.verts.append(tuple(p))
                self.colors.append(col)
                if not j or i==cols:continue
                a=start+(j-1)*stride+i
                b=start+(j-1)*stride+(i+1)%stride
                f=[a,b,b+stride,a+stride]
                t=[(i*u/cols,(j-1)*v/rows),((i+1)*u/cols,(j-1)*v/rows),
                   ((i+1)*u/cols,j*v/rows),(i*u/cols,j*v/rows)]
                self.faces.append(f[::-1] if reverse else f)
                self.uv.append(t[::-1] if reverse else t)
    def thread(self,points,radii,color,n=6,flat=1,twist=0,scale=.18):
        path=[V(p) for p in points]
        ref=V((1,0,0))
        frames=[]
        for j,p in enumerate(path):
            d=(path[min(j+1,len(path)-1)]-path[max(j-1,0)]).normalized()
            if abs(d.dot(ref))>.98:ref=V((0,0,1)) if abs(d.z)<.8 else V((0,1,0))
            b=d.cross(ref).normalized()
            ref=b.cross(d)
            frames.append((ref,b))
        def section(s,t):
            j=round(t*(len(path)-1))
            a=s*tau+t*twist
            x,z=frames[j]
            p=path[j]+radii[j]*(cos(a)*x+sin(a)*z*flat)
            return p,(color[j] if type(color)==list else color)
        self.sheet(n,len(path)-1,section,max(radii)*tau/scale,
                   sum((a-b).length for a,b in zip(path,path[1:]))/scale)
    def lens(self,p,r,shade,n=16):
        def disc(s,t):
            a=s*tau
            h=(t-.5)*(pi-.012)
            q=V((sin(a)*cos(h),sin(h),cos(a)*cos(h)))
            return V(p)+V([q[k]*r[k] for k in range(3)]),shade(q) if callable(shade) else shade
        self.sheet(n,n//2,disc)

def save_blender_project(name, landmarks):
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0
    scene.name = name.capitalize() + ' adult study'
    scene['design_status'] = 'Static art study, pending artistic approval'
    scene['axis'] = 'Z up, -Y forward; 1 unit = 1 metre'
    scene['rig_landmarks'] = 'Approximate modelling guides; unweighted and unanimated'
    parts = bpy.data.collections.new('Editable model parts')
    scene.collection.children.link(parts)
    for obj in list(scene.objects):
        parts.objects.link(obj)
        for collection in list(obj.users_collection):
            if collection != parts:
                collection.objects.unlink(obj)
    guides = bpy.data.collections.new('Rig landmarks')
    scene.collection.children.link(guides)
    for label, (x, y, z) in landmarks.items():
        guide = bpy.data.objects.new(label, None)
        guide.empty_display_type = 'SPHERE'
        guide.empty_display_size = .012 if name != 'boar' else .02
        guide.location = (x, -z, y)
        guides.objects.link(guide)
        guide.hide_set(True)
    # The runtime multiplies albedo by Pigment. Match the shader in Blender.
    for mat in bpy.data.materials:
        if not mat.use_nodes:
            continue
        tree = mat.node_tree
        base_color = tree.nodes['Principled BSDF'].inputs['Base Color']
        pigment = tree.nodes.new('ShaderNodeVertexColor')
        pigment.layer_name = 'Pigment'
        pigment.location = (-540, -80)
        if base_color.is_linked:
            albedo = base_color.links[0].from_socket
            blend = tree.nodes.new('ShaderNodeMixRGB')
            blend.blend_type = 'MULTIPLY'
            blend.inputs[0].default_value = 1.0
            blend.location = (-245, 100)
            tree.links.new(albedo, blend.inputs[1])
            tree.links.new(pigment.outputs['Color'], blend.inputs[2])
            tree.links.new(blend.outputs['Color'], base_color)
        else:
            tree.links.new(pigment.outputs['Color'], base_color)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                view = area.spaces.active
                view.region_3d.view_location = (0.0, 0.0, 0.6 if name == 'boar' else 0.9)
                view.region_3d.view_distance = 3.4
                view.region_3d.view_rotation = V((2, 4, 1.35)).to_track_quat('Z', 'Y')
                view.shading.color_type = 'VERTEX'
    bpy.ops.file.pack_all()
    options.blend_dir.mkdir(exist_ok=True, parents=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str((options.blend_dir / (name + '.blend')).resolve()), compress=True)


def finish(name, landmarks=None):
    if options.blend_dir is not None:
        save_blender_project(name, landmarks or {})
        return
    out.mkdir(exist_ok=True, parents=True)
    bpy.ops.object.select_all(action='SELECT')
    bpy.context.view_layer.objects.active=bpy.context.selected_objects[0]
    bpy.ops.object.join()
    obj=bpy.context.object
    obj.name=name
    obj.data.name=name+'-metric'
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),export_format='GLB',
        export_vertex_color='ACTIVE',export_active_vertex_color_when_no_material=True,
        export_image_format='AUTO',export_animations=False,export_yup=True)
    print(name,len(obj.data.vertices),len(obj.data.loop_triangles))
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()

def person(sex):
    man=sex=='male'
    H=1.72 if man else 1.60
    raw,faces,uv,groups=shape(inputs,sex)
    eye=raw[list(groups['joint-l-eye'])].mean(axis=0)
    N=max(max(f) for f in faces)+1
    body=raw[:N].copy()
    # Relax the abducted arms using a blended shoulder pivot, slight elbow flexion.
    S=raw[list(groups['joint-l-shoulder'])].mean(axis=0)
    def resting_pose(p):
        x,y,z=p/H
        side=1 if x>0 else -1
        x=abs(x)
        arm=clip((x-.081+(.755-y)*.33)/.033)*clip((x-.112+(.79-y)*.12)/.041)
        if y>.455 and x>.087:
            arm*=clip((x-.105-(.66-y)*.48)/.035) if y<.68 else 1
            arm*=clip((.854-y)/.04)
            a=-arm*(.525 if man else .50)
            dx,dy=x-S[0]/H,y-S[1]/H
            x,y=S[0]/H+dx*cos(a)-dy*sin(a),S[1]/H+dx*sin(a)+dy*cos(a)
            z-=arm*max(0,.69-y)*.53
            # Resting fingers, rather than the splayed retargeting pose.
            bend=clip((.434-y)/.075)
            x-=bend*bend*.013
            z-=bend*.009
        if y<.47 and x<.15:
            x-=clip((.47-y)/.40)*(.049 if man else .044)
            z+=side*clip((.44-y)/.4)*.022
        return (x*H*side,y*H,z*H)

    for p in body:
        p[:] = resting_pose(p)
    # Cull internal torso faces completely occluded by the two-sided leather shell.
    mask=np.array([not (.426<y<.735 and abs(x)<(.115 if y<.53 else .103) and z<.116)
                   for x,y,z in body[np.array(faces)].mean(axis=1)/H])
    fs=np.array(faces)[mask]
    used,ix=np.unique(fs,return_inverse=True)
    skin=material(sex+'-complexion',sex,.64)
    def complexion(p):
        x,y,z=p
        eye_d=((abs(x)-eye[0])/.026)**2+((y-eye[1])/.012)**2
        occlusion=.46*exp(-eye_d)+.22*exp(-((y/H-.86)/.029)**2)
        if y/H>.865 and z>.075:
            occlusion+=.14*exp(-((y/H-.92)/.009)**2)
        return dye('c3cacf' if man else 'd8d5cf',1-occlusion)
    base=mesh('anatomy' ,body[used],ix.reshape(fs.shape).tolist(),uv[mask],
              [complexion(p) for p in body[used]],skin)
    apply(base,'SUBSURF',levels=1)
    apply(base,'DECIMATE',ratio=.44)
    from mathutils.bvhtree import BVHTree
    skin_tree=BVHTree.FromPolygons(body.tolist(),fs.tolist())
    eyes=Fabric(material("Amber iris","iris",.54))
    for sign in [-1,1]:
        # A tapered, slightly irregular brow follows the actual forehead surface.
        for j in range(8):
            pts=[]
            for n in range(15):
                t=n/14
                x=sign*(.011+.043*t+.00037*j)
                y=eye[1]+.013+.006*sin(pi*t*.93)-.006*t+(.00066 if man else .00048)*j*(1-t**2)+rng.uniform(-.00032,.00032)
                hit=skin_tree.ray_cast(V((x,y,.22)),V((0,0,-1)))[0]
                if hit: pts.append(hit+V((0,0,.0013)))
            if len(pts)>2:
                hair.thread(pts,[.00015+.00062*sin(pi*k/len(pts))**.43 for k in range(len(pts))],dye('78513a' if man else '926649',rng.uniform(.69,1.25)),5)
        centre=V(eye)
        centre.x*=sign
        centre.z+=.0012
        centre.y+=.00036
        start=len(eyes.faces)
        eyes.lens(centre,(.0156,.0153,.0159),dye('ffffff'),40)
        for j in range(start,len(eyes.faces)):
            eyes.uv[j]=[(.5+(eyes.verts[k][0]-centre.x)/.032,
                         .5+(eyes.verts[k][1]-centre.y)/.032) for k in eyes.faces[j]]
        gloss.lens(centre+V((-.002,.001,.016)),(.00062,)*3,dye('e5d4c3'),8)
    eyes.create('Warm brown cornea')
    clothes(H,man,skin_tree)
    locks(H,man)
    hair.create('Lank locks and hand-combed fleece')
    hide.create('Hide bindings')
    gloss.create('Horn and eyes')
    landmarks = {}
    if options.blend_dir is not None:
        landmarks = {name.removeprefix('joint-'): resting_pose(raw[list(indices)].mean(axis=0))
                     for name, indices in groups.items()
                     if name.startswith('joint-') and not name.endswith('eye-target')}
    finish(sex, landmarks)

def clothes(H,man,tree):
    # Tailoring stations: height, half width, front projection, back projection.
    stations=np.array([
        (.26,.151,.125,-.08),(.40,.135,.105,-.073),(.5,.122,.092,-.071),
        (.56,.107,.077,-.059),(.592,.093,.068,-.046),
        (.62,.098,.076,-.047),(.685,.105,.09,-.052),
        (.735,.115,.098,-.063),(.785,.118,.080,-.061),
        (.82,.113,.060,-.054),(.84,.091,.048,-.038),(.857,.055,.04,-.021)])
    if not man:
        stations[:,1]*=[1.04,1.02,1,.95,.92,.9,.91,.92,.9,.9,.9,1]
        stations[:,2]+=[.01,.012,.01,.004,.004,.008,.009,.017,.006,.003,0,0]
    leather='ae7749' if man else 'cca573'
    trim='65442e'
    def hem(a):
        return (.37 if man else .306)+.012*sin(3*a+1)+.007*sin(7*a)+.004*sin(a*14)+(.018 if man else -.03)*cos(a+.9)
    def neckline(a):
        return .775+.045*abs(sin(a))+.019*max(0,-cos(a))+.009*sin(a)
    def drape(a,y,lift=0):
        x,f,b=[np.interp(y,stations[:,0],c) for c in stations[:,1:].T]
        w=.47*sin(15*a+cos(20*y))+.36*sin(8*a+3*y)+.15*sin(27*a+17*y)
        pinch=exp(-((y-.593)/.02)**2)
        fold=w*(.004+.01*clip((.53-y)*6)+.004*exp(-((y-.63)/.05)**2))*(1-pinch)
        ripple=.0028*sin(y*134+sin(4*a)*1.9+cos(a)*5)*exp(-((y-.62)/.081)**2)
        d=lift+fold+ripple
        return V((sin(a)*(x+d),y,(f+b)*.5+cos(a)*((f-b)*.5+d)))*H,clip(.79+w*.19+ripple*41-pinch*.2)
    shell=Fabric(hide.mat)
    def skirt(s,t):
        a=tau*s
        y=hem(a)*(1-t)+t*.73
        p,c=drape(a,y)
        return p,dye(leather if t>.045 else trim,c*(.85+.15*t))
    shell.sheet(96,42,skirt,2.3,1.45)
    for back in [0,1]:
        def bib(s,t):
            a=(s-.5)*(pi-.98*sin(t*pi*.69))+pi*back
            y=.73*(1-t)+t*neckline(a)
            p,c=drape(a,y)
            return p,dye(leather if min(s,1-s)>.03 and t<.93 else trim,c)
        shell.sheet(48,16,bib,1.15,.54,False)
    garment=shell.create('Gathered tunic')
    apply(garment,'SOLIDIFY',thickness=.004,offset=-.6)
    # Lapped front panel and saddle stitches cut on a bias.
    def seam(t):
        return (.66-.42*t) if man else (-.19-.58*t)
    def flap(s,t):
        a=seam(t)+s*(.38 if man else -.75)
        y=hem(a)*(1-t)+.587*t-.012*(1-s)*(1-t)
        p,c=drape(a,y,.007*(1-s)+.001)
        return p,dye(('85523a' if man else 'ba8a5d') if s>.075 else '744e39',c)
    hide.sheet(15,32,flap,.39,1.14,False,not man)
    for t in np.linspace(.038,.96,24):
        a,b=flap(.0,t)[0],flap(.11,t+.012)[0]
        hide.thread([a,(a+b)*.5+V((0,0,.003)),b],[.0016]*3,dye('d2ae80'),5)
    def belt(s,t):
        a=s*tau
        p,c=drape(a,.58+t*.026+.003*sin(a),.008)
        return p,dye('68402a',1 if .1<t<.9 else .68)
    hide.sheet(80,8,belt,1.8,.18)
    for j in range(3):
        points=[]
        for i in range(81):
            a=tau*i/80
            points.append(drape(a,.586+.006*j+.002*sin(a*6+j*2)+.004*sin(a),.011)[0])
        hide.thread(points,[.0036]*81,dye('d0ac78' if j!=1 else 'ae8157'))
    for j in [-1,1]:
        pts=[drape(.33+j*(.105*t+.025*sin(t*8)),.6-t*(.105+.023*j),.013+.005*t)[0] for t in np.linspace(0,1,17)]
        hide.thread(pts,[.006]*17,dye('97603e'))
        gloss.thread([pts[-1],pts[-1]+V((.003,-.015,.004)),pts[-1]+V((.004,-.028,.008))],[.0075,.006,.002],dye('d0b689'))
    # One shoulder bears a pieced pelt. Follow the shoulder from chest to back.
    def stole(s,t):
        a=tau*s
        top=.865-.012*abs(sin(a))
        bottom=.74-.008*sin(a+.55)+.013*sin(a)+.019*sin(3*a)+.008*sin(14*a)
        y=bottom+(top-bottom)*t
        span=.162-.005*sin(a)
        width=span*(1-t**4.1)+.046*t**4.1
        depth=(.102+.004*cos(2*a))*(1-t**1.5)+.042*t**1.5
        p=V((sin(a)*width,y,.018+cos(a)*depth))*H
        # Shoulder clearance follows the posed model, including the turn of the arms.
        ray=V((p.x/H,(y-.732)*1.14,p.z/H-.016))
        origin=V((0,.732,.016))*H
        hit=tree.ray_cast(origin+ray*H*1.5,-ray,ray.length*H*1.4)[0]
        if hit and abs(sin(a))>.48 and hit.y<.848*H:
            delta=(hit-origin).length+.011-(p-origin).length
            p+=ray.normalized()*max(0,min(.039,delta))*clip((abs(sin(a))-.48)*4)*clip((.99-t)*5)
        col=dye('b7a184' if man else '846550',.72+.16*sin(a*9+3*t)+.2*t)
        return p,col
    hair.sheet(84,18,stole,2.4,.68)
    for i in range(570):
        s,t=rng.random(),rng.random()**2*.73
        if .19<s<.31 and t>.38:continue
        p,c=stole(s,t)
        a=s*tau
        outward=V((sin(a),0,cos(a)))
        length=rng.uniform(.014,.057)
        q=p+outward*.003
        hair.thread([p+V((0,.014,0))-outward*.013,q,q+V((.004,-length,.001))+outward*.003],
                    [.001,.0034,.0001],dye(rng.choice(['b29e7f','96836c','79624e'] if man else ['70553c','8d735a','a0876b'])),4,.5)
    pts=[stole(s,.62-abs(s)*.35)[0]+V((0,0,.016)) for s in np.linspace(-.15,.15,25)]
    for j,p in enumerate(pts):
        p.y-=(.093 if man else .076)*(1-abs(j-12)/12)
        p.z=H*(.119-.044*((j-12)/12)**2)
        if j==0 or j==24:p.z-=.034
    hide.thread(pts,[.003]*25,dye('523c2d'))
    for i in range(7,18):
        p=pts[i]
        if not man and i!=12:
            gloss.lens(p,(.006,.007,.006),dye('c09564' if i%2 else 'b8472e'),8)
            continue
        gloss.thread([p,p+V((0,-.011,.002)),p+V((.002,-.015-.032*exp(-((i-12)/1.5)**2),.006))],
                     [.005,.006,.0015],dye('d9bd86' if i%2==0 else '9f5234'),7)
    # Soft gaiters over the lower calf with crossed thongs.
    for side in [-1,1]:
        def gaiter(s,t):
            a=s*tau
            y=.029+.12*t+.007*t*sin(3*a)
            x=(.065 if man else .061)+.003*t
            z=(.005 if man else .018)+side*.013
            rad=.026+.006*cos(t*5)+.007*t
            return H*V((x*side+sin(a)*rad,y,z+cos(a)*(rad+.011))),dye('986f50' if t<.85 else '735435',.9+.14*sin(t*35+a))
        hide.sheet(32,18,gaiter,1,.77)
        for k in [-1,1]:
            line=[gaiter(t*2*k,t*.78+.058)[0] for t in np.linspace(0,1,45)]
            hide.thread(line,[.004]*len(line),dye('c99f71'),5)

def locks(H,man):
    tint=['38291f','4b3425','513d2d','34221a'] if man else ['38241d','462e22','543628','2d211c']
    centre=V((0,.934,.031))*H
    def hairline(s,t):
        a=s*tau
        b=(1.73-.83*cos(a)+.04*sin(5*a)+(.047 if man else -.13)*sin(2*a))*(1-t)+.018
        puff=.001*sin(a*12+b*3)+.0015*cos(a*6-b)
        return centre+H*V(((.054+puff)*sin(b)*sin(a),(.072+puff)*cos(b),(.065+puff)*sin(b)*cos(a))),dye(tint[0])
    hair.sheet(58,18,hairline,2,1)
    # Overlapping tapered locks follow the occiput, stopping above the pelt.
    for j in range(53):
        a=1.57+pi*j/52
        length=(.099 if man else .147)*rng.uniform(.73,1.17)
        lock=[]
        for k in range(8):
            t=k/7
            lock.append((sin(a)*(.073+.008*t)+.002*sin(t*6+a*22),
                         H*.932-length*t,
                         .041+.095*cos(a)-t*(.051 if man else .063)))
        hair.thread(lock,[.004,.010,.011,.009,.008,.007,.004,.00023],
                    dye(tint[j%4]),6,.66)
    for i in range(232):
        s=(i+rng.random())/232
        a=s*tau
        pts=[]
        c=dye(rng.choice(tint),rng.uniform(.73,1.22))
        drift=(1 if sin(a)>0 else -1)*rng.uniform(.01,.06)
        for j in range(9):
            u=j/8
            p=hairline(s+drift*u,1-u)[0]
            p.y+=.009*sin(pi*u)
            p.x+=.010*sin(u*pi)*(1 if man else -1)
            pts.append(p)
        extra=clip((.76-cos(a))*1.65)
        length=(rng.uniform(.041,.110) if man else rng.uniform(.197,.313))*extra+rng.uniform(.003,.017)
        x=pts[-1]
        for k in range(1,6):
            f=k/5
            if cos(a)>.73:
                pts.append(x+V((.015*f,-length*f,.001*sin(f*pi))))
                continue
            pts.append(x+V((.004*sin(f*5+i)+sin(a)*.015*f,-length*f-.008*f,
                             -.065*f*extra-.012*sin(f*4)*extra+.006*sin(i)*f)))
        hair.thread(pts,[.003]+[.0065]*7+[.004,.003,.002,.001,.0006,.0002],c,5,.59,.65)
    if not man:
        # Three uneven plaits, swept over one shoulder.
        for k in range(3):
            strand=[]
            for j in range(55):
                t=j/54
                a=t*26+tau*k/3
                x=.065+.066*t+.009*cos(a)*(1-.64*t)+.021*sin(pi*t)
                y=H*.941-.355*t+.006*sin(a)
                z=.032+.165*(t*t*(3-2*t))+.006*cos(a*2)
                strand.append((x,y,z))
            hair.thread(strand,[.012-.007*(j/54) for j in range(55)],dye(tint[k+1],1.42),8)
        end=V(strand[-1])
        hide.thread([end+V((-.003,.016,0)),end+V((0,.004,0)),end],[.015,.014,.013],dye('ba7747'),10)
        for i in range(23):
            hair.thread([end,end+V((rng.uniform(-.009,.011),-.012,0)),end+V((rng.uniform(-.013,.02),-rng.uniform(.036,.057),.011))],
                        [.003,.004,.00012],dye(rng.choice(tint)),4)
    # Fine hairline, stray locks and feathered beard contours.
    for i in range(84):
        a=rng.uniform(-1.4,1.4)
        p=hairline(a/tau,.15)[0]
        q=hairline(a/tau,.0)[0]
        hair.thread([p,(p+q)*.5+V((.002,.002,.003)),q,q+V((.004*math.copysign(1,a),-rng.uniform(.002,.016),.002))],
                    [.001,.0012,.0009,.00008],dye(rng.choice(tint)),4)
    if man:
        for i in range(220):
            s=rng.uniform(-1,1)
            y=.891+.039*abs(s)**2+rng.uniform(-.012,.002)
            z=.087-.053*abs(s)**2
            p=V((s*.041,y,z))*H
            if abs(s)<.45:p.y-=.007
            p.z+=rng.uniform(-.003,.003)
            hair.thread([p+V((0,.004,-.007)),p,p+V((.002,-.022,.001)),p+V((-.008*s,-rng.uniform(.023,.057),-.009))],
                [.003,.005,.004,.0003],dye(rng.choice(tint)),5)
        for i in range(74):
            u=rng.uniform(-1,1)
            p=V((u*.032,H*(.905-.008*u*u),H*(.093-.004*u*u)))
            hair.thread([p,p+V((u*.004,-.006,.001)),p+V((u*.011,-rng.uniform(.009,.023),-.002))],
                        [.0011,.0015,.00015],dye(rng.choice(tint)),4)
        for side in [-1,1]:
            hair.thread([H*V((side*x,y,z)) for x,y,z in [(0,.903,.091),(.008,.902,.093),(.015,.899,.09),(.02,.891,.087),(.023,.884,.083)]],
                        [.003,.004,.005,.004,.001],dye('59402e'),8)

def boar():
    # Sagittal stations run from rump across the withers into the nasal bridge.
    # Each station holds distance, half-width, dorsal height, ventral height.
    stations=np.array([
        (-.66,.011,.64,.56),(-.634,.11,.752,.437),(-.57,.183,.803,.362),
        (-.43,.24,.855,.328),(-.285,.266,.871,.33),(-.13,.272,.916,.302),
        (.012,.278,.975,.291),(.18,.277,1.01,.307),(.30,.265,.984,.34),
        (.438,.226,.893,.383),(.55,.20,.817,.382),(.66,.184,.767,.38),
        (.713,.159,.717,.365),(.78,.135,.633,.347),(.862,.109,.559,.329),
        (.966,.091,.514,.331),(1.023,.081,.505,.36),(1.042,.047,.476,.387)])
    surface=Fabric(hair.mat)
    def cross(s,t):
        a=s*tau
        z,w,top,belly=stations[round(t*(len(stations)-1))]
        y=(top+belly)*.5+cos(a)*(top-belly)*.5
        x=w*sin(a)*(1-.15*cos(a))
        return V((x,y,z)),dye('936c4f')
    surface.sheet(36,len(stations)-1,cross,reverse=True)
    feet=[]
    for side in [-1,1]:
        for front in [False,True]:
            if front:
                # Scapula, elbow, carpus, pastern and dewclaw.
                leg=[(.039,.359,.038,.04),(.097,.34,.044,.049),(.138,.322,.041,.044),
                     (.218,.332,.048,.061),(.269,.314,.054,.062),(.355,.28,.075,.084),
                     (.46,.257,.103,.137),(.62,.243,.112,.17),(.76,.211,.091,.156),(.869,.179,.034,.056)]
            else:
                # Haunch, stifle and folded hock of the hind limb.
                leg=[(.039,-.439,.036,.047),(.104,-.455,.047,.05),(.197,-.494,.043,.053),
                     (.24,-.50,.052,.06),(.29,-.456,.065,.076),(.357,-.385,.085,.119),
                     (.49,-.405,.101,.165),(.613,-.444,.093,.172),(.76,-.469,.06,.108)]
            shift=side*(.048 if front else -.041)
            foot=(.148 if front else .141)*side
            feet.append((foot,leg[0][1]+shift))
            def muscle(s,t):
                y,z,w,d=leg[round(t*(len(leg)-1))]
                x=foot+.016*side*sin(t*pi)
                return (x+w*sin(tau*s),y,z+d*cos(tau*s)+shift*(1-t)),dye('795238')
            surface.sheet(24,len(leg)-1,muscle)
    # Voxel union removes intersections. Relax and simplify the resulting continuous hide.
    obj=surface.create('Wild boar sculpt')
    bm=bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.holes_fill(bm,edges=[e for e in bm.edges if e.is_boundary])
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()
    apply(obj,'SUBSURF',levels=2)
    bpy.context.view_layer.objects.active=obj
    obj.data.remesh_voxel_size=.009
    bpy.ops.object.voxel_remesh()
    apply(obj,'SMOOTH',factor=.86,iterations=5)
    apply(obj,'DECIMATE',ratio=.31)
    data=obj.data
    for layer in list(data.uv_layers):data.uv_layers.remove(layer)
    for layer in list(data.color_attributes):data.color_attributes.remove(layer)
    coat=data.color_attributes.new(name='Pigment',type='FLOAT_COLOR',domain='POINT')
    uv=data.uv_layers.new()
    positions=[]
    for v in data.vertices:
        x,z,y=v.co
        z=-z
        # Brow and eye socket on both sides of the head.
        socket=exp(-((z-.697)/.045)**2-((y-.626)/.033)**2)
        brow=exp(-((z-.675)/.066)**2-((y-.661)/.019)**2)
        v.co.x+=math.copysign(1,x)*(.016*brow-.008*socket)
        y+=.002*sin(34*z+16*x)*cos(15*y)*clip((y-.47)*4)
        v.co.z=y
        band=.85+.14*sin(14*z+8*y)*cos(8*x-11*y)+.103*sin(22*x-12*z+12*y)
        band*=.46+.54*clip((y-.15)/.37)
        band*=1-.48*exp(-((x/.127)**2))*clip((y-.65)*4)
        band*=1-.38*exp(-((z-.56)/.12)**2)+.21*exp(-((z-.805)/.097)**2)
        band*=1-.83*socket+.25*brow
        band*=1-.32*clip((z-.85)/.17)
        coat.data[v.index].color=dye('99795f',band)
        positions.append(V((x,y,z)))
    for poly in data.polygons:
        poly.use_smooth=True
        # Lay fibres back along the flanks and down the legs.
        for idx in poly.loop_indices:
            x,y,z=positions[data.loops[idx].vertex_index]
            u=(y+.21*z-.62*abs(x)+.038*sin(6*z+3*y)) if y>.26 else (.26+.21*z-.62*abs(x)+.038*sin(6*z+.78)+(y-.26)*.37)
            blend=clip((z-.51)*4.6)
            uv.data[idx].uv=((u*(1-blend)+blend*(.32*y-.09*z-.83*abs(x)))*2.9,(z+.42*y+.26*abs(x))*1.82)
    for x,z in feet:
        for cloven in [-1,1]:
            def hoof(s,t):
                a=s*tau
                r=.78+.22*sin(pi*t)-.32*t**3
                return (x+.021*cloven+sin(a)*.021*r,.001+t*.087,z+.021-.027*t+.063*cos(a)*r),dye('392f27',.52+.48*t)
            gloss.sheet(16,7,hoof)
    # Shape the shell-like pinnae, recessing the centre and rolling the rim.
    for side in [-1,1]:
        def ear(s,t):
            a=s*tau
            w=.068*(1-t)**.67*(1+.46*sin(pi*t))+.002
            cupped=cos(a)*.039*(1-t)+.044*sin(a)**2*(1-t)
            p=V((side*(.116+.098*t+w*sin(a)),.721+.206*t-.037*sin(a)*sin(pi*t),.549-.086*t+cupped+.034*sin(a)+.028*t**4))
            return p,dye('735044' if cos(a)>0 and abs(sin(a))<.84 else '453328',.65+t*.55)
        hair.sheet(22,12,ear,reverse=side<0)
        for j in range(32):
            p=ear(rng.choice([.25,.75]),rng.uniform(.03,.98))[0]
            hair.thread([p,p+V((side*.009,.022,-.006))],[.002,.0001],dye('806049'),4)
        # Eyes sit in darker orbital hollows, partly under the brow ridge.
        gloss.lens((side*.135,.627,.698),(.015,.012,.018),dye('241810'),24)
        gloss.lens((side*.149,.631,.707),(.002,)*3,dye('eddbc3'),8)
        for sign in [1,-1]:
            rim=[]
            for i in range(11):
                q=(i-5)/5
                rim.append((side*(.149-.012*q-.01*q*q),.627+sign*(1-q*q)*.011,.698+.023*q))
            hair.thread(rim,[.003+.004*sin(i*pi/10) for i in range(11)],dye('74533c' if sign>0 else '614534'),7)
        pts=[(.094,.384,.859),(.116,.371,.896),(.133,.384,.922),(.146,.413,.932),(.153,.449,.927),(.155,.479,.915),(.153,.51,.893)]
        gloss.thread([(side*x,y,z) for x,y,z in pts],[.023,.022,.019,.015,.011,.006,.0006],
                     [dye(c) for c in ['7e5937','a08053','ccb080','dfceaa','efe1c0','efe4c2','c6a56d']],12)
        gloss.thread([(side*x,y,z) for x,y,z in [(.094,.419,.869),(.13,.398,.855),(.129,.383,.84)]],
                     [.018,.012,.001],dye('dbc698'),9)
        lip=[(.137,.403,.77),(.116,.393,.849),(.102,.38,.9),(.083,.372,.963),(.057,.371,1.),(.0,.372,1.01)]
        hide.thread([(side*x,y,z) for x,y,z in lip],[.002,.005,.005,.005,.005,.004],dye('38211b'))
    # Soft-edged snout disc, with depressed nostrils.
    def disc(s,t):
        a=tau*s
        r=sin(t*3.11)
        x=.089*r*sin(a)
        y=.431+.071*r*cos(a)
        pit=exp(-((abs(x)-.037)/.018)**2-((y-.441)/.021)**2)
        z=1.034+.034*cos(t*3.11)+.12*(y-.43)-.021*pit
        return (x,y,z),dye('926e62',(.75+.21*sin(11*a)*.18)*(1-.97*pit))
    hide.sheet(48,24,disc)
    for side in [-1,1]:
        hide.lens((side*.036,.441,1.046),(.012,.016,.004),dye('241712'),14)
    # Comb guide strands on the actual sculpt, favouring the shoulder ridge.
    for p in positions:
        x,y,z=p
        if y<.32 or z>.669:continue
        ridge=exp(-((x/.108)**2))*clip((y-.67)*6)
        if rng.random()>.026+.91*ridge:continue
        l=rng.uniform(.016,.05)+ridge*.067
        d=V((x*.07,-.65+ridge*1.45,-.8)).normalized()*l
        tip=p+d+V((rng.uniform(-.012,.012),-.006,0))
        normal=V((x,y-.65,0)).normalized()
        tone=rng.choice(['6b4d37','95765a','b19068','775b46'] if ridge<.33 else ['503b2e','473429','72553e'])
        hair.thread([p-normal*.012,p+d*.36+normal*.009,tip],[.0015,.0018,.0001],dye(tone),4)
    tail=[(.0,.664,-.599),(.024,.63,-.688),(.041,.527,-.728),(.05,.396,-.718),(.032,.351,-.698)]
    hair.thread(tail,[.022,.015,.012,.011,.008],dye('644633'),9)
    for i in range(35):
        hair.thread([tail[-2],V(tail[-1])+V((rng.uniform(-.012,.012),0,0)),(.019+rng.uniform(-.023,.023),rng.uniform(.246,.302),-.676)],
                    [.003,.005,.0001],dye('443326'),5)
    hide.create('Muzzle and lip')
    gloss.create('Hooves tusks and eyes')
    hair.create('Bristles and ears')
    landmarks = {
        'pelvis': (0, .64, -.43), 'withers': (0, .86, .19), 'neck': (0, .71, .50),
        'head': (0, .63, .67), 'jaw': (0, .44, .74), 'tail': tail[0]
    }
    for index, (x, z) in enumerate(feet):
        side = 'left' if x > 0 else 'right'
        limb = 'fore' if index % 2 else 'hind'
        landmarks[f'{side}-{limb}-hoof'] = (x, .057, z)
        landmarks[f'{side}-{limb}-first-joint'] = (x, .217, z + (.0 if limb == 'fore' else -.061))
        landmarks[f'{side}-{limb}-upper-joint'] = (x, .45, z + (-.099 if limb == 'fore' else .035))
    finish('boar', landmarks)

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    global hide,hair,gloss
    for subject in options.subjects or ['male','female','boar']:
        if options.blend_dir is not None:
            bpy.ops.wm.read_factory_settings(use_empty=True)
        rng.seed(129+len(subject))
        hide=Fabric(material('Oiled hide','buckskin',.85))
        hair=Fabric(material('Guard hairs','coat',.79))
        gloss=Fabric(material('Polished keratin',None,.34))
        if subject=='boar': boar()
        else: person(subject)

main()
