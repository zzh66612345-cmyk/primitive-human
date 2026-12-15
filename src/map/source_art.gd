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
				if not shared_materials.has("real_bark"):
					var materials := _tree_materials(kind)
					if materials.is_empty():
						push_error("Missing source-derived bark or leaf texture for "+kind)
						return {}
					shared_materials.merge(materials)
				var tree: ArrayMesh=Nature.textured_tree(kind,mode,shared_materials.real_bark,shared_materials.real_foliage)
				var faces := tree.get_faces().size()/3
				if tree.get_surface_count()!=2 or faces<20 or faces>[60,600,2700][mode] or tree.get_aabb().size.z<3.0:
					push_error("Invalid textured spatial tree "+kind)
					return {}
				modes.append(tree)
				print("V0123_TEXTURED_TREE ",kind," mode=",mode," faces=",faces)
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

## Reuse the locked, source-derived CC0 textures already present in V0.12.
## Extract local foliage patches rather than using whole-tree crown billboards.
static func _tree_materials(kind: String) -> Dictionary:
	var path := ROOT+"%s_lod0.glb" % SPECIES[kind]
	var scene := load(path) as PackedScene
	if scene==null:
		return {}
	var node := scene.instantiate()
	var source := ArrayMesh.new()
	_append(node,Transform3D.IDENTITY,source,{})
	node.free()
	var bark: StandardMaterial3D
	var candidates: Array[Dictionary]=[]
	var images: Array[Image]=[]
	for surface in source.get_surface_count():
		var mat := source.surface_get_material(surface) as StandardMaterial3D
		if mat==null or mat.albedo_texture==null:
			continue
		if "_crown_" not in mat.resource_name:
			if bark==null or "trunk" in mat.resource_name.to_lower() or "bark" in mat.resource_name.to_lower():
				bark=mat.duplicate() as StandardMaterial3D
			continue
		var img := mat.albedo_texture.get_image()
		if img==null or img.is_empty():
			continue
		if img.is_compressed() and img.decompress()!=OK:
			continue
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		if img.get_width()<256 or img.get_height()<256:
			continue
		var image_id := images.size()
		images.append(img)
		for y in range(0,img.get_height()-255,64):
			for x in range(0,img.get_width()-255,64):
				var filled := 0
				for sy in range(8,256,16):
					for sx in range(8,256,16):
						if img.get_pixel(x+sx,y+sy).a>0.35:
							filled+=1
				var coverage := float(filled)/256.0
				if coverage>0.12 and coverage<0.95:
					candidates.append({"id":image_id,"x":x,"y":y,"score":absf(coverage-0.55)})
	if bark==null or candidates.size()<4:
		return {}
	bark.resource_name=kind+"_textured_bark"
	bark.vertex_color_use_as_albedo=false
	bark.texture_repeat=true
	bark.roughness=0.94
	candidates.sort_custom(func(a:Dictionary,b:Dictionary):return a.score<b.score)
	var atlas := Image.create_empty(512,512,false,Image.FORMAT_RGBA8)
	atlas.fill(Color(0,0,0,0))
	var picked: Array[Dictionary]=[]
	for candidate in candidates:
		var separated := true
		for prior in picked:
			if candidate.id==prior.id and Vector2(candidate.x-prior.x,candidate.y-prior.y).length()<100.0:
				separated=false
				break
		if separated:
			picked.append(candidate)
		if picked.size()==4:
			break
	for candidate in candidates:
		if picked.size()==4:
			break
		if not picked.has(candidate):
			picked.append(candidate)
	for tile in 4:
		var entry:Dictionary=picked[tile]
		var img:Image=images[entry.id]
		var ox := (tile%2)*256
		var oy := (tile/2)*256
		for y in 256:
			for x in 256:
				var colour := img.get_pixel(entry.x+x,entry.y+y)
				var radial := Vector2((x-127.5)/127.5,(y-127.5)/127.5).length()
				colour.a*=1.0-smoothstep(0.76,0.99,radial)
				atlas.set_pixel(ox+x,oy+y,colour)
	atlas.generate_mipmaps()
	var leaves := StandardMaterial3D.new()
	leaves.resource_name=kind+"_crown_spatial"
	leaves.albedo_texture=ImageTexture.create_from_image(atlas)
	leaves.vertex_color_use_as_albedo=true
	leaves.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaves.alpha_scissor_threshold=0.30
	leaves.cull_mode=BaseMaterial3D.CULL_DISABLED
	leaves.texture_repeat=false
	leaves.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	leaves.roughness=0.92
	return {"real_bark":bark,"real_foliage":leaves}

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
