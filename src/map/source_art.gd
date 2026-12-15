extends RefCounted
## Development candidate import. Keep source surface materials and bake local transforms once,
## then reuse a single ArrayMesh per species/LOD across every streaming chunk.
const Nature := preload("res://src/map/nature_meshes.gd")
const ROOT := "res://assets/art/v011/candidates/"
const SPECIES := {"pine":"pine","oak":"broadleaf","rock":"rock"}
const BUDGETS := {"pine":[2800,800,220],"oak":[3000,900,240],"rock":[1200,400,120]}

static func load_library() -> Dictionary:
	var library := {}
	for kind in SPECIES:
		var modes: Array[ArrayMesh] = []
		var shared_materials: Dictionary = {}
		var crown_atlas: Dictionary = {}
		for mode in 3:
			var lod := 2-mode
			if kind!="rock":
				var solid: ArrayMesh=Nature.solid_tree(kind,mode)
				var faces := solid.get_faces().size()/3
				if solid.get_surface_count()!=2 or faces<20 or faces>[55,240,650][mode] or solid.get_aabb().size.z<3.0:
					push_error("Invalid volumetric tree "+kind)
					return {}
				# All LODs use the same bark and crown materials for consistent climate tint.
				for surface in solid.get_surface_count():
					var key := "solid_surface_%d" % surface
					if shared_materials.has(key):
						solid.surface_set_material(surface,shared_materials[key])
					else:
						shared_materials[key]=solid.surface_get_material(surface)
				modes.append(solid)
				print("V0122_SOLID_TREE ",kind," mode=",mode," faces=",faces)
				continue
			var path := ROOT+"%s_lod%d.glb" % [SPECIES[kind],lod]
			if not ResourceLoader.exists(path,"PackedScene"):
				return {}
			var scene := load(path) as PackedScene
			if scene == null:
				return {}
			var node := scene.instantiate()
			var mesh := ArrayMesh.new()
			_append(node,Transform3D.IDENTITY,mesh,shared_materials)
			node.free()
			if kind!="rock":
				mesh=_combine_crown_surfaces(mesh,kind,crown_atlas)
				if mesh==null:
					return {}
			var triangles := mesh.get_faces().size()/3
			if mesh.get_surface_count()==0 or triangles<12 or triangles>float(BUDGETS[kind][lod])*1.15 or mesh.get_aabb().size.y<0.1:
				push_error("Invalid source art "+path)
				return {}
			modes.append(mesh)
			print("V011_STREAM_ASSET ",kind," LOD",lod," faces=",triangles," surfaces=",mesh.get_surface_count())
		library[kind]=modes
	return library

static func _append(node: Node,parent: Transform3D,target: ArrayMesh,shared_materials: Dictionary) -> void:
	var transform := parent
	if node is Node3D:
		transform=parent*node.transform
	if node is MeshInstance3D and node.mesh!=null:
		var source := node.mesh as ArrayMesh
		if source==null:
			push_error("Imported source must be an ArrayMesh")
			return
		for i in source.get_surface_count():
			if source.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:
				continue
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.append_from(source,i,transform)
			var original:=node.get_active_material(i) as StandardMaterial3D
			if original!=null:
				var key: String = original.resource_name
				var material: StandardMaterial3D
				if not key.is_empty() and shared_materials.has(key):
					material=shared_materials[key]
				else:
					material=original.duplicate() as StandardMaterial3D
					material.vertex_color_use_as_albedo=false
					if material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
						material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						material.alpha_scissor_threshold=0.35 if "_crown_" in key else 0.45
					if not key.is_empty():
						shared_materials[key]=material
				st.set_material(material)
			else:
				st.set_material(node.get_active_material(i))
			st.commit(target)
	for child in node.get_children():
		_append(child,transform,target,shared_materials)

static func apply_climate(library: Dictionary,tint: Color,leaf_loss: float) -> void:
	var seen: Dictionary={}
	for kind in library:
		for mesh: ArrayMesh in library[kind]:
			for surface in mesh.get_surface_count():
				var material:=mesh.surface_get_material(surface) as StandardMaterial3D
				if material==null or seen.has(material.get_instance_id()):
					continue
				seen[material.get_instance_id()]=true
				if "_crown_" not in material.resource_name:
					continue
				var colour:=Color.WHITE.lerp(tint,0.2 if kind=="pine" else 0.8)
				if kind=="oak":
					colour.a=1.0 if leaf_loss<0.8 else maxf(0.0,1.0-(leaf_loss-0.8)*5.0)
				material.albedo_color=colour

## All three source views share a single alpha-cutout atlas and surface per LOD.
## This cuts per-chunk crown draw calls without changing baked coverage or geometry.
static func _combine_crown_surfaces(mesh: ArrayMesh,kind: String,cache: Dictionary) -> ArrayMesh:
	var views: Dictionary={}
	for i in mesh.get_surface_count():
		var mat:=mesh.surface_get_material(i) as StandardMaterial3D
		if mat!=null and "_crown_" in mat.resource_name:
			var id:=mat.resource_name.get_slice("_crown_",1)
			if not id.is_valid_int() or int(id)<0 or int(id)>2 or views.has(int(id)):
				push_error("Unexpected crown surface "+mat.resource_name)
				return null
			views[int(id)]=i
	if views.size()!=3:
		push_error("Expected three reviewed crown views for "+kind)
		return null
	var combined_material: StandardMaterial3D
	if cache.has("material"):
		combined_material=cache.material
	else:
		var image:=Image.create_empty(1024,1024,false,Image.FORMAT_RGBA8)
		image.fill(Color(0,0,0,0))
		for id in 3:
			var mat:=mesh.surface_get_material(views[id]) as StandardMaterial3D
			if mat.albedo_texture==null:
				return null
			var source:=mat.albedo_texture.get_image()
			if source==null or source.is_empty():
				return null
			if source.is_compressed() and source.decompress()!=OK:
				return null
			source.clear_mipmaps()
			source.convert(Image.FORMAT_RGBA8)
			if source.get_size()!=Vector2i(512,512):
				push_error("Reviewed crown texture must be 512x512")
				return null
			image.blit_rect(source,Rect2i(0,0,512,512),Vector2i((id%2)*512,(id/2)*512))
		image.generate_mipmaps()
		var first:=mesh.surface_get_material(views[0]) as StandardMaterial3D
		combined_material=first.duplicate() as StandardMaterial3D
		combined_material.resource_name=kind+"_crown_atlas"
		combined_material.albedo_texture=ImageTexture.create_from_image(image)
		combined_material.texture_repeat=false
		cache["material"]=combined_material
	var out:=ArrayMesh.new()
	var crown:=SurfaceTool.new()
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in mesh.get_surface_count():
		var arrays:=mesh.surface_get_arrays(i)
		var id: int=-1
		for key in views:
			if views[key]==i:
				id=key
				break
		if id<0:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			out.surface_set_material(out.get_surface_count()-1,mesh.surface_get_material(i))
			continue
		var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var offset:=Vector2(float(id%2)*0.5,float(id/2)*0.5)
		for u in uv.size():
			uv[u]=uv[u]*0.5+offset
		arrays[Mesh.ARRAY_TEX_UV]=uv
		var part:=ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		crown.append_from(part,0,Transform3D.IDENTITY)
	crown.set_material(combined_material)
	crown.commit(out)
	return out
