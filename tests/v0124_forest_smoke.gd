extends SceneTree

const Art := preload("res://src/map/source_art.gd")
const Data := preload("res://src/map/world_data.gd")
const Catalog := preload("res://src/map/map_catalog.gd")
const Ground := preload("res://src/map/terrain_mesh.gd")
const Flora := preload("res://src/map/flora_instances.gd")
const Floor := preload("res://src/map/forest_floor.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var library := Art.load_library()
	for kind in ["pine","oak"]:
		var lods: Array = library.get(kind,[])
		_check(lods.size() == 3,"three shared tree LODs " + kind)
		if lods.size() != 3:
			continue
		var faces := []
		for mesh: ArrayMesh in lods:
			_check(mesh.get_surface_count() == 2 and mesh.get_aabb().size.z > 2.0,"volumetric bark and crowns " + kind)
			faces.append(mesh.get_faces().size()/3)
			_check(mesh.surface_get_material(0) == lods[0].surface_get_material(0)
				and mesh.surface_get_material(1) == lods[0].surface_get_material(1),"shared LOD materials " + kind)
		_check(faces[0] < faces[1] and faces[1] < faces[2],"real LOD complexity " + kind)
		_check(faces[0] <= 64,"bounded distant tree geometry " + kind)
		var crown: ShaderMaterial = lods[2].surface_get_material(1)
		_check(crown.get_shader_parameter("leaf_surface") != null and "ALPHA_SCISSOR_THRESHOLD" in crown.shader.code,"textured crown with depth writes")
		print("V0124_TREE ",kind," faces=",faces)
	if library.has("pine") and library.has("oak"):
		var oak: ShaderMaterial = library.oak[2].surface_get_material(1)
		var pine: ShaderMaterial = library.pine[2].surface_get_material(1)
		Art.apply_climate(library,Color("#bc793f"),1.0)
		_check(float(oak.get_shader_parameter("retention")) < float(oak.get_shader_parameter("cutoff")) and float(pine.get_shader_parameter("retention")) == 1.0,"oak sheds while pine stays green")
		Art.apply_climate(library,Color.WHITE,0.0)
		_check(float(oak.get_shader_parameter("retention")) > 0.90,"oak leaves return in spring")

	var world := Data.new(Catalog.settings("valley"),128304)
	world.generate(func(_p:float): pass)
	var replay := Data.new(Catalog.settings("valley"),128304)
	replay.generate(func(_p:float): pass)
	_check(world.populations == replay.populations,"deterministic population")
	var count_by_stage := Vector3i.ZERO
	var shore := 0
	for population in world.populations:
		for species in ["pine","oak"]:
			for item: Vector4 in population[species]:
				var bank: float = world.bank_distance(item.x,item.z)
				_check(not world.water_info(item.x,item.z).wet,"trees outside water")
				if bank < 48.0:
					shore += 1
				var position := Vector2(item.x,item.z)
				if position.distance_to(Vector2(-320,-310))<110.0:
					count_by_stage.x += 1
				if position.distance_to(Vector2(-326,-118))<110.0:
					count_by_stage.y += 1
				if position.distance_to(Vector2(-168,-68))<110.0:
					count_by_stage.z += 1
	_check(count_by_stage.x > count_by_stage.z*2 and shore>12,"dense core, open ground and shore groves")
	var coordinate := Vector2i(6,6)
	var origin: Vector2 = world.chunk_origin(coordinate)
	for step in [5,10,25,50]:
		var rendered := Ground.build(world,coordinate,step)
		for offset in [Vector2(0.8,3.5),Vector2(7.0,2.8),Vector2(94.2,111.3),Vector2(246.0,244.3)]:
			var expected := _mesh_height(rendered,offset)
			var ground := Ground.ground_at(world,origin,Ground.effective_step(world,coordinate,step),origin+offset)
			_check(is_finite(expected) and absf(ground-expected)<0.002,"root sampling matches actual LOD triangles")
	var batches := Flora.prepare(world,coordinate,2,0.54,10)
	for kind in ["oak","pine"]:
		var buffer: PackedFloat32Array = batches.get(kind,PackedFloat32Array())
		for offset in range(0,buffer.size(),16):
			var placement := origin+Vector2(buffer[offset+3],buffer[offset+11])
			var mesh_y := Ground.ground_at(world,origin,10,placement)
			_check(absf(mesh_y-buffer[offset+7])<0.095,"trunk base matches rendered terrain")
	var mask := Floor.bake(world,func(): return true)
	_check(mask!=null and mask.has_mipmaps() and mask.get_format()==Image.FORMAT_RG8,"bounded world-space floor and contact texture")
	print("V0124_FOREST_TEST forest/population=",count_by_stage," shore=",shore," failures=",failures)
	quit(failures)

func _check(ok: bool, label: String) -> void:
	if not ok:
		print("FAIL ",label)
		failures += 1

func _mesh_height(arrays: Array, point: Vector2) -> float:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var ray := Vector3(point.x,1000.0,point.y)
	for i in range(0,indices.size(),3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(ray,Vector3.DOWN,
			vertices[indices[i]],vertices[indices[i+1]],vertices[indices[i+2]])
		if hit is Vector3:
			return hit.y
	return INF
