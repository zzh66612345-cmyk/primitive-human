extends Node3D

signal generation_progress(fraction: float, message: String)
signal ready_to_explore(elapsed_ms: int)
signal generation_failed(message: String)

const Config := preload("res://src/map/map_config.gd")
const Data := preload("res://src/map/world_data.gd")
const Ground := preload("res://src/map/terrain_mesh.gd")
const Nature := preload("res://src/map/nature_meshes.gd")
const Quality := preload("res://src/map/quality.gd")
const Ecosystem := preload("res://src/map/ecosystem.gd")
const GROUND_SHADER := preload("res://src/map/shaders/ground.gdshader")
const WATER_SHADER := preload("res://src/map/shaders/water.gdshader")
const SKY_SHADER := preload("res://src/map/shaders/sky.gdshader")
const TYPES := ["oak", "pine", "shrub", "grass", "herb", "reed", "rock"]

var world: RefCounted
var chunks: Array[Dictionary] = []
var quality_index := 1
var elapsed_ms := 0
var built := false
var camera: Camera3D
var focus := Vector3.ZERO
var _clock := 0
var _thread := Thread.new()
var _lock := Mutex.new()
var _worker_chunks: Array[Dictionary] = []
var _worker_fraction := 0.0
var _worker_done := false
var _outer_arrays: Array = []
var _stop := false
var _terrain_material := ShaderMaterial.new()
var _water_material := ShaderMaterial.new()
var _prop_material := StandardMaterial3D.new()
var _prop_models: Dictionary = {}
var _profile: Dictionary
var _visible_delay := 0.0
var _visibility_queue: Array[int] = []
var _lod_jobs: Dictionary = {}
var _lod_lock := Mutex.new()
var _lod_results: Dictionary = {}
var _environment: Environment
var _sun: DirectionalLight3D
var ecosystem: Node3D
var _flora_materials := {}
var _sky_material: ShaderMaterial
var surface_maps_ready := false

func begin(seed_value: int, quality_value: int, settings: Resource = null) -> void:
	if settings == null:
		settings = Config.new()
	if not settings.valid():
		generation_failed.emit("地图尺寸或采样参数无效。")
		return
	_clock = Time.get_ticks_msec()
	world = Data.new(settings, seed_value)
	_terrain_material.shader = GROUND_SHADER
	_terrain_material.set_shader_parameter("map_half", world.half)
	_load_surface_maps()
	_water_material.shader = WATER_SHADER
	_prop_material.vertex_color_use_as_albedo = true
	_prop_material.roughness = 0.92
	_prop_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for type in TYPES:
		_prop_models[type] = [Nature.prototype(type, false), Nature.prototype(type, true)]
		_flora_materials[type] = _prop_material.duplicate()
	_add_environment()
	apply_quality(quality_value)
	GameRuntime.log_event("INFO", "地图生成", "开始生成 2×2 公里地形，生成器版本 %d" % Config.GENERATOR_VERSION)
	if _thread.start(_prepare) != OK:
		generation_failed.emit("无法启动地图生成线程。")

func _load_surface_maps() -> void:
	var names := {
		"grass_albedo":"grass_color", "soil_albedo":"soil_color", "rock_albedo":"rock_color",
		"grass_normal":"grass_normal", "soil_normal":"soil_normal"
	}
	for uniform in names:
		var path := "res://assets/terrain/v07/%s.jpg" % names[uniform]
		if not ResourceLoader.exists(path):
			GameRuntime.log_event("WARN","地图材质","缺少 "+path+"；使用兼容材质，不能作为美术验收")
			_terrain_material.set_shader_parameter("use_surface_maps",false)
			return
		var tex := load(path) as Texture2D
		if tex == null:
			GameRuntime.log_event("WARN","地图材质","无法导入 "+path)
			_terrain_material.set_shader_parameter("use_surface_maps",false)
			return
		_terrain_material.set_shader_parameter(uniform,tex)
	surface_maps_ready = true
	_terrain_material.set_shader_parameter("use_surface_maps",true)
	GameRuntime.log_event("INFO","地图材质","已加载真实来源的地表色彩与法线贴图")

func apply_quality(value: int) -> void:
	quality_index = clampi(value, 0, 3)
	_profile = Quality.get_profile(quality_index)
	_water_material.set_shader_parameter("quality", _profile.water)
	_terrain_material.set_shader_parameter("detail", _profile.water)
	if _sun != null:
		_sun.directional_shadow_max_distance = _profile.shadow
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality_index >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.shadow_blur = [0.9, 1.3, 1.75, 2.2][quality_index]
	if _environment != null:
		_environment.ambient_light_energy = _profile.ambient
		_environment.fog_density = _profile.fog
	if ecosystem != null:
		_apply_climate()
	for chunk in chunks:
		chunk.detail_wanted = -1
		chunk.flora_refresh = true
	_visible_delay = 0.0
	GameRuntime.log_event("INFO", "地图画质", "已应用%s档，缩放 %d%%，地形与生态种子保持一致" % [
		Quality.NAMES[quality_index], int(_profile.scale * 100)])

func _prepare() -> void:
	world.generate(_set_background_progress)
	var dimension: int = world.side
	for z in dimension:
		for x in dimension:
			_lock.lock()
			var stopping := _stop
			_lock.unlock()
			if stopping:
				return
			var coord := Vector2i(x, z)
			var data := Ground.build(world, coord, 50)
			_lock.lock()
			_worker_chunks.append({"coord": coord, "arrays": data})
			_lock.unlock()
	var apron := Ground.backdrop(world)
	_lock.lock()
	_outer_arrays = apron
	_worker_done = true
	_lock.unlock()

func _set_background_progress(value: float) -> void:
	_lock.lock()
	_worker_fraction = value
	_lock.unlock()

func _process(delta: float) -> void:
	if not built:
		if world == null:
			return
		for i in 2:
			_lock.lock()
			var entry: Dictionary = _worker_chunks.pop_front() if not _worker_chunks.is_empty() else {}
			_lock.unlock()
			if not entry.is_empty():
				_create_chunk(entry)
		_lock.lock()
		var fraction := _worker_fraction
		var done := _worker_done and _worker_chunks.is_empty()
		_lock.unlock()
		var total: int = world.side * world.side
		var graphs := float(chunks.size()) / total
		generation_progress.emit(fraction * 0.57 + graphs * 0.39,
			"正在生成起伏地形与生态数据" if fraction < 1.0 else "正在加载地形区块 %d / %d" % [chunks.size(), total])
		if done and chunks.size() == total:
			_thread.wait_to_finish()
			_finish_world()
		return
	if ecosystem != null and ecosystem.advance(delta, focus, quality_index):
		_apply_climate()
	_receive_mesh()
	_visible_delay -= delta
	if camera != null and _visible_delay <= 0.0:
		_visible_delay = 0.24
		_choose_visibility()
	_populate_one()
	_dispatch_lod()

func _make_mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _create_chunk(entry: Dictionary) -> void:
	var coordinate: Vector2i = entry.coord
	var origin: Vector2 = world.chunk_origin(coordinate)
	var group := Node3D.new()
	group.position = Vector3(origin.x, 0.0, origin.y)
	add_child(group)
	var ground := MeshInstance3D.new()
	ground.material_override = _terrain_material
	ground.mesh = _make_mesh(entry.arrays)
	group.add_child(ground)
	var batch := Node3D.new()
	group.add_child(batch)
	chunks.append({"coordinate": coordinate, "group": group, "ground": ground, "coarse": ground.mesh,
		"flora": batch, "detail": 50, "detail_wanted": 50, "flora_mode": -1, "flora_wanted": -1,
		"flora_refresh": false, "range": 0.0})

func _finish_world() -> void:
	var scenery := MeshInstance3D.new()
	scenery.mesh = _make_mesh(_outer_arrays)
	scenery.material_override = _terrain_material
	scenery.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scenery)
	_outer_arrays.clear()
	var water := MeshInstance3D.new()
	water.mesh = Ground.water(world)
	water.material_override = _water_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	var cave := MeshInstance3D.new()
	cave.mesh = Nature.cave_mesh()
	cave.material_override = _prop_material
	cave.position = world.cave
	cave.rotation.y = world.cave_heading
	add_child(cave)
	_add_occluder()
	ecosystem = Ecosystem.new()
	add_child(ecosystem)
	ecosystem.start(world)
	_apply_climate()
	elapsed_ms = Time.get_ticks_msec() - _clock
	built = true
	generation_progress.emit(1.0, "地形、水系与植被区块已就绪")
	GameRuntime.log_event("INFO", "地图生成", "完成 %d 个基础区块及生态分布，耗时 %d 毫秒" % [chunks.size(), elapsed_ms])
	ready_to_explore.emit(elapsed_ms)

func _add_environment() -> void:
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.sky_material = _sky_material
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color("#c4d0df")
	_environment.fog_enabled = false
	_environment.fog_light_color = Color("#a9afa2")
	_environment.fog_sun_scatter = 0.03
	_environment.fog_aerial_perspective = 0.08
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var env := WorldEnvironment.new()
	env.environment = _environment
	add_child(env)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-48, -35, 0)
	_sun.light_color = Color("#fff0cd")
	_sun.light_energy = 0.82
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.08
	_sun.shadow_normal_bias = 0.85
	add_child(_sun)

func _apply_climate() -> void:
	if ecosystem == null:
		return
	var season: int = ecosystem.season
	var weather: int = ecosystem.weather
	var tint: Color = [Color("#e5efcd"),Color("#f3f5d9"),Color("#dfbb83"),Color("#c0c4b8")][season]
	_terrain_material.set_shader_parameter("season_tint",tint)
	_terrain_material.set_shader_parameter("snow",0.88 if season==3 else 0.0)
	_terrain_material.set_shader_parameter("wetness",0.84 if weather in [2,5] else 0.15 if weather==3 else 0.0)
	_water_material.set_shader_parameter("storm",0.85 if weather==5 else 0.48 if weather==2 else 0.0)
	_water_material.set_shader_parameter("reflection_tint",Color("#879cae") if weather in [1,2,3,4,5] else Color("#8bb5cd"))
	for type in _flora_materials:
		var mat: StandardMaterial3D = _flora_materials[type]
		mat.albedo_color = Color.WHITE if type in ["rock","pine"] else tint
	var sun_factor: float = [1.0,0.76,0.52,0.66,0.66,0.40][weather]
	_sun.light_energy = [0.90,1.00,0.83,0.72][season] * sun_factor
	_sun.light_color = Color("#e9efff") if season==3 else Color("#fff2d8")
	_environment.ambient_light_energy = _profile.ambient * (0.78 if weather==5 else 0.85)
	# No global haze in clear or overcast conditions. Fog weather retains reduced fog.
	_environment.fog_enabled = weather in [2,3,4,5]
	_environment.fog_density = _profile.fog * [0.0,0.0,0.42,1.85,0.48,0.70][weather]
	_environment.fog_sky_affect = 0.0
	_environment.fog_light_color = Color("#b0c0ce") if season==3 else Color("#a6b5b4")
	_sky_material.set_shader_parameter("zenith",Color("#3d78b1") if weather==0 else Color("#637e96") if weather!=5 else Color("#3d4b60"))
	_sky_material.set_shader_parameter("horizon",Color("#bacfdb") if weather==0 else Color("#acb9c1"))
	_sky_material.set_shader_parameter("cloud_cover",[0.26,0.67,0.86,0.72,0.80,0.95][weather])
	_sky_material.set_shader_parameter("cloud_dark",[0.02,0.21,0.53,0.32,0.25,0.82][weather])

func advance_season_for_test() -> void:
	ecosystem.next_season()
	_apply_climate()

func advance_weather_for_test() -> void:
	ecosystem.next_weather()
	_apply_climate()

func _add_occluder() -> void:
	# The lowered proxy gives conservative terrain occlusion without hiding silhouettes.
	var vertex := PackedVector3Array()
	var index := PackedInt32Array()
	var rate := maxi(10, int(world.config.size_metres / 50))
	var step: float = world.config.size_metres / float(rate)
	for z in rate + 1:
		for x in rate + 1:
			var gx: float = x * step - world.half
			var gz: float = z * step - world.half
			vertex.append(Vector3(gx, world.height_at(gx, gz) - 32.0, gz))
			if z < rate and x < rate:
				var a := z * (rate + 1) + x
				var d := a + rate + 1
				index.append_array(PackedInt32Array([a, a + 1, d, a + 1, d + 1, d]))
	var geometry := ArrayOccluder3D.new()
	geometry.set_arrays(vertex, index)
	var occluder := OccluderInstance3D.new()
	occluder.occluder = geometry
	add_child(occluder)

func _choose_visibility() -> void:
	_visibility_queue.clear()
	var span: float = world.config.chunk_metres
	var frm := camera.get_frustum()
	var altitude := camera.global_position.y - focus.y
	for i in chunks.size():
		var entry: Dictionary = chunks[i]
		var origin: Vector2 = world.chunk_origin(entry.coordinate) + Vector2.ONE * span * 0.5
		var center := Vector3(origin.x, world.height_at(origin.x, origin.y), origin.y)
		var distance := Vector2(center.x - focus.x, center.z - focus.z).length()
		var visible := true
		for plane in frm:
			if plane.distance_to(center) > span * 0.93 + 60.0:
				visible = false
				break
		entry.range = distance
		var new_step := 50
		if visible and distance < _profile.detail * 1.65 and altitude < 1050.0:
			new_step = 25
		if visible and distance < _profile.detail and altitude < 600.0:
			new_step = 10
		if visible and distance < _profile.detail * 0.58 and altitude < 380.0:
			new_step = _profile.near
		entry.detail_wanted = new_step
		if new_step == 50 and entry.detail != 50:
			entry.ground.mesh = entry.coarse
			entry.detail = 50
		var eye_distance := camera.global_position.distance_to(center)
		var vegetation := -1
		if visible and eye_distance < _profile.trees + span * 0.6:
			vegetation = 1 if eye_distance < _profile.grass + span * 0.60 else 0
		entry.flora_wanted = vegetation
		if entry.flora_mode != vegetation or entry.flora_refresh:
			_visibility_queue.append(i)
	_visibility_queue.sort_custom(func(a: int, b: int): return chunks[a].range < chunks[b].range)

func _populate_one() -> void:
	if _visibility_queue.is_empty():
		return
	var entry: Dictionary = chunks[_visibility_queue.pop_front()]
	var mode: int = entry.flora_wanted
	if entry.flora_mode == mode and not entry.flora_refresh:
		return
	entry.flora_refresh = false
	entry.flora_mode = mode
	for child in entry.flora.get_children():
		entry.flora.remove_child(child)
		child.queue_free()
	if mode < 0:
		return
	var objects: Dictionary = world.natural_objects(entry.coordinate)
	var origin: Vector2 = world.chunk_origin(entry.coordinate)
	for type in TYPES:
		if mode == 0 and type in ["grass", "herb", "reed"]:
			continue
		var locations: Array = objects[type]
		var count := ceili(locations.size() * float(_profile.flora))
		if count == 0:
			continue
		var look: Array = objects[type + "_look"]
		# Dense nearby ground-cover rendering only; world resource records remain unchanged.
		if mode == 1 and type == "grass":
			var extra_locations: Array = []
			var extra_looks: Array = []
			var rng := RandomNumberGenerator.new()
			rng.seed = int(world.map_seed) ^ (entry.coordinate.x*83492791) ^ (entry.coordinate.y*19349663) ^ 7291
			var copies: int = [1,2,4,6][quality_index]
			for i in count:
				var source: Vector4 = locations[i]
				extra_locations.append(source)
				extra_looks.append(look[i])
				for k in copies:
					var angle := rng.randf_range(0,TAU)
					var radius := sqrt(rng.randf())*4.5
					var x := source.x+cos(angle)*radius
					var z := source.z+sin(angle)*radius
					if x < origin.x+0.2 or z < origin.y+0.2 or x >= origin.x+world.config.chunk_metres-0.2 or z >= origin.y+world.config.chunk_metres-0.2:
						continue
					if world.water_info(x,z).wet or world.normal_at(x,z).y < 0.82:
						continue
					extra_locations.append(Vector4(x,world.height_at(x,z)-0.05,z,source.w*rng.randf_range(0.64,1.16)))
					extra_looks.append(Vector2(rng.randf_range(0,TAU),rng.randf_range(0.82,1.08)))
			locations = extra_locations
			look = extra_looks
			count = locations.size()
		var bundle := MultiMesh.new()
		bundle.transform_format = MultiMesh.TRANSFORM_3D
		bundle.use_colors = true
		bundle.mesh = _prop_models[type][mode]
		bundle.instance_count = count
		for i in count:
			var item: Vector4 = locations[i]
			var appearance: Vector2 = look[i]
			var basis := Basis(Vector3.UP, appearance.x).scaled(Vector3.ONE * item.w)
			bundle.set_instance_transform(i, Transform3D(basis, Vector3(item.x - origin.x, item.y, item.z - origin.y)))
			bundle.set_instance_color(i, Color(appearance.y, appearance.y, appearance.y))
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = bundle
		batch.material_override = _flora_materials[type]
		if mode == 0 or type in ["grass", "herb", "reed", "shrub"] or quality_index == 0 and type == "rock":
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_end = _profile.grass + world.config.chunk_metres if type in ["grass", "herb", "reed"] else _profile.trees + world.config.chunk_metres
		entry.flora.add_child(batch)

func _dispatch_lod() -> void:
	if _lod_jobs.size() >= 2:
		return
	var best := -1
	var distance := INF
	for i in chunks.size():
		var chunk: Dictionary = chunks[i]
		if chunk.detail_wanted < 50 and chunk.detail != chunk.detail_wanted and not _lod_jobs.has(i) and chunk.range < distance:
			best = i
			distance = chunk.range
	if best != -1:
		var step: int = chunks[best].detail_wanted
		var coordinate: Vector2i = chunks[best].coordinate
		_lod_jobs[best] = WorkerThreadPool.add_task(_generate_lod.bind(best, coordinate, step))

func _generate_lod(index: int, coordinate: Vector2i, step: int) -> void:
	var data := Ground.build(world, coordinate, step)
	_lod_lock.lock()
	_lod_results[index] = {"step": step, "arrays": data}
	_lod_lock.unlock()

func _receive_mesh() -> void:
	for index in _lod_jobs.keys():
		var job: int = _lod_jobs[index]
		if not WorkerThreadPool.is_task_completed(job):
			continue
		WorkerThreadPool.wait_for_task_completion(job)
		_lod_jobs.erase(index)
		_lod_lock.lock()
		var result: Dictionary = _lod_results[index]
		_lod_results.erase(index)
		_lod_lock.unlock()
		if chunks[index].detail_wanted == result.step:
			chunks[index].ground.mesh = _make_mesh(result.arrays)
			chunks[index].detail = result.step
		return

func visible_chunk_count() -> int:
	var result := 0
	for chunk in chunks:
		if chunk.flora_mode >= 0 or chunk.detail < 50:
			result += 1
	return result

func _exit_tree() -> void:
	_lock.lock()
	_stop = true
	_lock.unlock()
	if _thread.is_started():
		_thread.wait_to_finish()
	for job in _lod_jobs.values():
		WorkerThreadPool.wait_for_task_completion(job)
