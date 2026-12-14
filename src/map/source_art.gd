extends RefCounted
## Development candidate import. Keep source surface materials and bake local transforms once,
## then reuse a single ArrayMesh per species/LOD across every streaming chunk.
const ROOT := "res://assets/art/v011/candidates/"
const SPECIES := {"pine":"pine","oak":"broadleaf","rock":"rock"}
const BUDGETS := {"pine":[2800,800,220],"oak":[3000,900,240],"rock":[1200,400,120]}

static func load_library() -> Dictionary:
	var library := {}
	for kind in SPECIES:
		var modes: Array[ArrayMesh] = []
		var shared_materials: Dictionary = {}
		for mode in 3:
			var lod := 2-mode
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
