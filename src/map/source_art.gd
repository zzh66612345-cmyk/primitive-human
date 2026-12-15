extends RefCounted
## Development candidate import. Keep source surface materials and bake local transforms once,
## then reuse a single ArrayMesh per species/LOD across every streaming chunk.
const VolumetricTree := preload("res://src/map/volumetric_tree.gd")
const LEAF_SURFACE := preload("res://assets/terrain/v0124/leaf_surface.png")
const ROOT := "res://assets/art/v011/candidates/"
const SPECIES := {"pine":"pine","oak":"broadleaf","rock":"rock"}
const ROCK_BUDGETS := [1200,400,120]

static func load_library() -> Dictionary:
	var library := {}
	for kind in SPECIES:
		var modes: Array[ArrayMesh] = []
		var shared_materials: Dictionary = {}
		for mode in 3:
			var lod := 2-mode
			if kind != "rock":
				if shared_materials.is_empty():
					shared_materials = _tree_materials(kind)
					if shared_materials.is_empty():
						push_error("Missing reviewed bark for " + kind)
						return {}
				var tree := VolumetricTree.create(kind, mode, shared_materials.bark, shared_materials.foliage)
				if tree.get_surface_count() != 2 or tree.get_aabb().size.z < 2.0:
					push_error("Invalid volumetric tree " + kind)
					return {}
				modes.append(tree)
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
			var triangles := mesh.get_faces().size()/3
			if mesh.get_surface_count()==0 or triangles<12 or triangles>float(ROCK_BUDGETS[lod])*1.15 or mesh.get_aabb().size.y<0.1:
				push_error("Invalid source art "+path)
				return {}
			modes.append(mesh)
			print("V011_STREAM_ASSET ",kind," LOD",lod," faces=",triangles," surfaces=",mesh.get_surface_count())
		library[kind]=modes
	return library

## The bark remains sourced from the published, hash-locked CC0 assets.
static func _tree_materials(kind: String) -> Dictionary:
	var scene := load(ROOT + "%s_lod0.glb" % SPECIES[kind]) as PackedScene
	if scene == null:
		return {}
	var node := scene.instantiate()
	var bark := _find_bark(node)
	node.free()
	if bark == null:
		return {}
	bark = bark.duplicate() as StandardMaterial3D
	bark.resource_name = kind + "_textured_bark"
	bark.texture_repeat = true
	bark.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	bark.roughness = 0.89
	bark.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var leaves := StandardMaterial3D.new()
	leaves.resource_name = kind + "_crown_volumetric"
	leaves.albedo_texture = LEAF_SURFACE
	leaves.vertex_color_use_as_albedo = true
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	leaves.roughness = 0.87
	leaves.metallic_specular = 0.18
	# Discard empty pixels while retaining normal depth writes and object shadows.
	leaves.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaves.alpha_scissor_threshold = 0.29 if kind == "pine" else 0.37
	return {"bark":bark, "foliage":leaves}

static func _find_bark(node: Node) -> StandardMaterial3D:
	if node is MeshInstance3D and node.mesh != null:
		for surface in node.mesh.get_surface_count():
			var material := node.get_active_material(surface) as StandardMaterial3D
			if material != null and material.albedo_texture != null and "_crown_" not in material.resource_name:
				return material
	for child in node.get_children():
		var material := _find_bark(child)
		if material != null:
			return material
	return null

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
					var autumn := smoothstep(0.10,0.34,tint.r-tint.b)*smoothstep(0.03,0.12,tint.r-tint.g)
					colour = colour.lerp(Color(1.16,0.74,0.38),autumn*0.68)
					colour.a = 1.0 - smoothstep(0.34, 0.85, leaf_loss) * 0.69
				material.albedo_color=colour
