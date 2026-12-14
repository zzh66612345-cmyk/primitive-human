"""Source-derived foliage impostor experiment: preserve wood, bake full original crown.
Run in Blender 4.x. Output only candidate meshes; technical success is not art approval.
"""
import bpy
import bmesh
import json
import math
import pathlib
import shutil
import sys
import hashlib
from mathutils import Vector, Matrix

root,output=map(lambda p:pathlib.Path(p).resolve(),sys.argv[sys.argv.index("--")+1:])
bakes=output/"bakes"
bakes.mkdir(exist_ok=True)
records=json.loads((root/"sources.json").read_text())
report=[]
def foliage(name):
    return any(s in name.lower() for s in ("leaf","leaves","twig","needle","foliage"))
def bounds(objects):
    pts=[o.matrix_world@Vector(c) for o in objects for c in o.bound_box]
    return Vector(tuple(min(v[i] for v in pts) for i in range(3))),Vector(tuple(max(v[i] for v in pts) for i in range(3)))
def filter_geometry(objects,keep):
    valid=[]
    for o in objects:
        if o.type!="MESH":
            continue
        bm=bmesh.new()
        bm.from_mesh(o.data)
        remove=[p for p in bm.faces if not keep(o.data.materials[p.material_index].name if p.material_index<len(o.data.materials) and o.data.materials[p.material_index] else "")]
        if remove:
            bmesh.ops.delete(bm,geom=remove,context="FACES")
        loose=[v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm,geom=loose,context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
        if len(o.data.polygons):
            valid.append(o)
        else:
            bpy.data.objects.remove(o,do_unlink=True)
    return valid
def flat_material(mat):
    if not mat or not mat.use_nodes:
        return
    tree=mat.node_tree
    bsdf=next((n for n in tree.nodes if n.type=="BSDF_PRINCIPLED"),None)
    out=next((n for n in tree.nodes if n.type=="OUTPUT_MATERIAL"),None)
    if bsdf is None or out is None:
        return
    base=bsdf.inputs["Base Color"]
    alpha=bsdf.inputs["Alpha"]
    em=tree.nodes.new("ShaderNodeEmission")
    if base.is_linked:
        tree.links.new(base.links[0].from_socket,em.inputs["Color"])
    else:
        em.inputs["Color"].default_value=base.default_value
    if alpha.is_linked:
        transparent=tree.nodes.new("ShaderNodeBsdfTransparent")
        mix=tree.nodes.new("ShaderNodeMixShader")
        tree.links.new(alpha.links[0].from_socket,mix.inputs[0])
        tree.links.new(transparent.outputs[0],mix.inputs[1])
        tree.links.new(em.outputs[0],mix.inputs[2])
        tree.links.new(mix.outputs[0],out.inputs["Surface"])
    else:
        tree.links.new(em.outputs[0],out.inputs["Surface"])
def render_views(kind,source):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(root/source["gltf"]))
    objects=[o for o in bpy.context.scene.objects if o.type=="MESH" and len(o.data.polygons)]
    if not objects:
        raise RuntimeError("Empty source "+kind)
    # Select source LOD consistently with the model conversion script.
    import re
    def level(o):
        while o:
            m=re.search(r"(?:^|[_. -])lod[_ .-]*(\d+)(?:$|[_. -])",o.name,re.I)
            if m:return int(m.group(1))
            o=o.parent
        return None
    levels=[level(o) for o in objects if level(o) is not None]
    if levels:
        objects=[o for o in objects if level(o) in (None,max(levels))]
    for o in objects:
        world=o.matrix_world.copy()
        o.parent=None
        o.matrix_world=world
    for o in list(bpy.context.scene.objects):
        if o not in objects:bpy.data.objects.remove(o,do_unlink=True)
    lo,hi=bounds(objects)
    if hi.z-lo.z<=.01:raise RuntimeError("Invalid source bounds")
    transform=Matrix.Scale(8.0/(hi.z-lo.z),4)@Matrix.Translation(-Vector(((lo.x+hi.x)/2,(lo.y+hi.y)/2,lo.z)))
    for o in objects:o.matrix_world=transform@o.matrix_world
    objects=filter_geometry(objects,foliage)
    if not objects:raise RuntimeError("No foliage in "+kind)
    lo,hi=bounds(objects)
    center=(lo+hi)/2
    for mat in bpy.data.materials:flat_material(mat)
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.device="CPU"
    # Ubuntu Blender may be compiled without OpenImageDenoiser.
    # These emission/alpha bakes require no denoising; avoid filtering the cutout edge.
    scene.cycles.use_denoising=False
    if hasattr(scene.cycles,"use_preview_denoising"):
        scene.cycles.use_preview_denoising=False
    for layer in scene.view_layers:
        if hasattr(layer.cycles,"use_denoising"):
            layer.cycles.use_denoising=False
    scene.cycles.samples=24
    scene.cycles.max_bounces=3
    scene.cycles.transparent_max_bounces=12
    scene.render.film_transparent=True
    scene.render.resolution_x=512
    scene.render.resolution_y=512
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.image_settings.color_mode="RGBA"
    scene.view_settings.view_transform="Standard"
    cam=bpy.data.objects.new("Bake orthographic camera",bpy.data.cameras.new("Bake"))
    scene.collection.objects.link(cam)
    scene.camera=cam
    cam.data.type="ORTHO"
    cam.data.clip_end=100
    # Exact source projection basis is reused in the generated crown cards.
    corners=[Vector((x,y,z)) for x in (lo.x,hi.x) for y in (lo.y,hi.y) for z in (lo.z,hi.z)]
    result=[]
    for i,direction in enumerate((Vector((1,0,0)),Vector((0,1,0)),Vector((.45,.45,1)))):
        direction.normalize()
        cam.location=center+direction*25
        q=(-direction).to_track_quat("-Z","Y")
        cam.rotation_euler=q.to_euler()
        right=q@Vector((1,0,0));up=q@Vector((0,1,0))
        span=2.10*max(max(abs((v-center).dot(right)),abs((v-center).dot(up))) for v in corners)
        cam.data.ortho_scale=span
        name=f"{kind}_crown_{i}.png"
        path=bakes/name
        scene.render.filepath=str(path)
        bpy.ops.render.render(write_still=True)
        if not path.is_file() or path.stat().st_size<2048:raise RuntimeError("Missing foliage render "+name)
        img=bpy.data.images.load(str(path),check_existing=False)
        # Blender's bpy_prop_array does not implement stepped slicing.
        # Transfer the complete RGBA buffer to NumPy in one operation.
        import numpy as np
        pixels=np.empty(len(img.pixels),dtype=np.float32)
        img.pixels.foreach_get(pixels)
        if len(pixels)!=img.size[0]*img.size[1]*4:
            raise RuntimeError("Expected RGBA crown bake "+name)
        coverage=float(np.count_nonzero(pixels[3::4]>.35)/(len(pixels)//4))
        bpy.data.images.remove(img)
        if not .015<coverage<.93:raise RuntimeError(f"Foliage coverage {kind} {i} {coverage}")
        result.append({"file":name,"center":list(center),"right":list(right),"up":list(up),"span":span,"coverage":coverage})
        print("V011_CROWN_BAKE",kind,i,"coverage",round(coverage,4),flush=True)
    return result
def add_card(kind,i,view):
    center=Vector(view["center"]);r=Vector(view["right"])*view["span"]*.5;u=Vector(view["up"])*view["span"]*.5
    mesh=bpy.data.meshes.new(f"{kind}_crown_card_{i}")
    mesh.from_pydata([center-r-u,center+r-u,center+r+u,center-r+u],[],[(0,1,2),(0,2,3)])
    mesh.update()
    uv=mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        for j in poly.loop_indices:
            uv.data[j].uv=[(0,0),(1,0),(1,1),(0,1)][mesh.loops[j].vertex_index]
    mat=bpy.data.materials.new(f"{kind}_crown_{i}")
    mat.use_nodes=True
    mat.blend_method="CLIP"
    mat.alpha_threshold=.35
    mat.use_backface_culling=False
    bsdf=mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value=.93
    tex=mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image=bpy.data.images.load(str(bakes/view["file"]),check_existing=True)
    mat.node_tree.links.new(tex.outputs["Color"],bsdf.inputs["Base Color"])
    mat.node_tree.links.new(tex.outputs["Alpha"],bsdf.inputs["Alpha"])
    mesh.materials.append(mat)
    o=bpy.data.objects.new(f"{kind}_crown_card_{i}",mesh)
    bpy.context.scene.collection.objects.link(o)
for source in records:
    kind=source["kind"]
    if kind not in ("pine","broadleaf"):continue
    views=render_views(kind,source)
    for lod in range(3):
        path=output/f"{kind}_lod{lod}.glb"
        backup=output/f"{kind}_lod{lod}.original"
        shutil.copyfile(path,backup)
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(path))
        objects=[o for o in bpy.context.scene.objects if o.type=="MESH"]
        # Keep source-derived trunk and branches, replace the thinned leaf sections.
        objects=filter_geometry(objects,lambda name:not foliage(name))
        if not objects:raise RuntimeError("No woody geometry in "+kind)
        for i,view in enumerate(views):add_card(kind,i,view)
        total=0
        for o in bpy.context.scene.objects:
            if o.type=="MESH":
                o.data.calc_loop_triangles()
                total+=len(o.data.loop_triangles)
        bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_animations=False,
                                  export_cameras=False,export_lights=False,export_draco_mesh_compression_enable=False)
        report.append({"kind":kind,"lod":lod,"triangles":total,"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"views":views})
        print("V011_CROWN_MODEL",kind,lod,total,flush=True)
        backup.unlink()
(output/"crown-report.json").write_text(json.dumps(report,indent=2)+"\n")
