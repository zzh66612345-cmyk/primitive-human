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
const FOLIAGE_SHADER := preload("res://src/map/shaders/foliage.gdshader")
const MACRO := preload("res://assets/terrain/v09/ground_variation.png")
const FLOW := preload("res://assets/terrain/v09/water_flow.png")
const OAK_SPRAY := preload("res://assets/terrain/v09/oak_spray.png")
const PINE_SPRAY := preload("res://assets/terrain/v09/pine_spray.png")
const SKY_SHADER := preload("res://src/map/shaders/sky.gdshader")
const Flora := preload("res://src/map/flora_instances.gd")
const Floor := preload("res://src/map/forest_floor.gd")
const FLOOR_DETAIL := preload("res://assets/terrain/v0124/forest_floor.png")
const FLORA_CELL_METRES := 24.0
const SourceArt := preload("res://src/map/source_art.gd")
const WorldScale := preload("res://src/map/world_scale.gd")
const SOURCE_ART_DEFAULT := true
const StreamCache := preload("res://src/map/stream_cache.gd")
const TYPES := Flora.TYPES
const UPLOAD_BUDGET_USEC := 1600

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
var _forest_mask: Image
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
var source_art: Dictionary = {}
var source_art_enabled := false
var terrain_casts_shadows := true
var terrain_cache := StreamCache.new()
var flora_cache := StreamCache.new()
var lod_build_count := 0
var flora_build_count := 0
var workload := 0
var suspended := false
var _terrain_updates: Array[int] = []
var _last_eye := Vector3.INF
var _last_aim := Vector3.ZERO
var _flora_job := -1
var _flora_lock := Mutex.new()
var _flora_result := {}
var _wake_worker := Semaphore.new()
var _water_arrays: Array = []
var _climate_values: Dictionary = {}
var _climate_tween: Tween

func set_suspended(value: bool) -> void:
	_lock.lock()
	suspended = value
	_lock.unlock()
	if value:
		if _climate_tween != null and _climate_tween.is_running():
			_climate_tween.pause()
	else:
		_wake_worker.post()
		if _climate_tween != null and _climate_tween.is_valid():
			_climate_tween.play()

func _work_permitted() -> bool:
	while true:
		_lock.lock()
		var running := not suspended
		var cancelled := _stop
		_lock.unlock()
		if cancelled:
			return false
		if running:
			return true
		_wake_worker.wait()
	return false

func set_workload(level: int) -> void:
	if workload == level:
		return
	# Thermal control changes simulation and effects only, not mesh/cache identity.
	workload = clampi(level, 0, 3)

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
	_terrain_material.set_shader_parameter("variation_map", MACRO)
	_load_surface_maps()
	_water_material.shader = WATER_SHADER
	_water_material.set_shader_parameter("flow_map", FLOW)
	_prop_material.vertex_color_use_as_albedo = true
	_prop_material.roughness = 0.92
	_prop_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for type in TYPES:
		if type in ["oak","pine","shrub"]:
			_prop_models[type] = [Nature.forest_lod(type, 0), Nature.forest_lod(type, 1), Nature.forest_lod(type, 2)]
			if type in Flora.TREES:
				for lod in 3:
					_prop_models[type][lod]=WorldScale.normalize_tree(_prop_models[type][lod],type)
			var leaves := ShaderMaterial.new()
			leaves.shader = FOLIAGE_SHADER
			leaves.set_shader_parameter("silhouette", PINE_SPRAY if type == "pine" else OAK_SPRAY)
			_flora_materials[type] = leaves
		else:
			var middle := Nature.prototype(type, false)
			_prop_models[type] = [middle, middle, Nature.prototype(type, true)]
			_flora_materials[type] = _prop_material.duplicate()
	# Reviewed Android candidate uses professional assets by default.
	if SOURCE_ART_DEFAULT or OS.get_environment("PRIMITIVE_ART_CANDIDATE")=="1":
		source_art=SourceArt.load_library()
		if source_art.is_empty():
			generation_failed.emit("专业模型候选资源不完整")
			return
		var variation:=load(SourceArt.ROOT+"ground_variation.png") as Texture2D
		if variation==null:
			generation_failed.emit("地表候选资源不完整")
			return
		_terrain_material.set_shader_parameter("variation_map",variation)
		source_art_enabled=true
		terrain_casts_shadows=false
	_add_environment()
	apply_quality(quality_value)
	GameRuntime.log_event("INFO", "地图生成", "开始生成 4×4 公里地形，生成器版本 %d" % Config.GENERATOR_VERSION)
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
	quality_index = Quality.FIXED
	_profile = Quality.get_profile(quality_index)
	_water_material.set_shader_parameter("quality", _profile.water)
	_terrain_material.set_shader_parameter("detail", 0.76)
	if _sun != null:
		_sun.directional_shadow_max_distance = _profile.shadow
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.shadow_blur = [0.9, 1.3, 1.75, 2.2][quality_index]
	if _environment != null:
		_environment.ambient_light_energy = _profile.ambient
		_environment.fog_density = _profile.fog
	if ecosystem != null:
		_apply_climate()
	for chunk in chunks:
		chunk.flora_refresh = true
	_last_eye = Vector3.INF
	_visible_delay = 0.0
	GameRuntime.log_event("INFO", "地图画质", "已应用%s档，运行负载级别 %d" % [Quality.NAMES[quality_index], workload])

func _prepare() -> void:
	if not world.generate(_set_background_progress, _work_permitted):
		return
	var dimension: int = world.side
	for z in dimension:
		for x in dimension:
			if not _work_permitted():
				return
			var coord := Vector2i(x, z)
			var natural_step: int = Ground.effective_step(world, coord, 50)
			var data := Ground.build(world, coord, natural_step)
			_lock.lock()
			_worker_chunks.append({"coord":coord, "arrays":data, "step":natural_step})
			_lock.unlock()
	var apron := Ground.backdrop(world)
	if not _work_permitted():
		return
	var water := Ground.water_arrays(world)
	var forest := Floor.bake(world, _work_permitted)
	if forest == null:
		return
	_lock.lock()
	_outer_arrays = apron
	_water_arrays = water
	_forest_mask = forest
	_worker_done = true
	_lock.unlock()

func _set_background_progress(value: float) -> void:
	_lock.lock()
	_worker_fraction = value
	_lock.unlock()

func _process(delta: float) -> void:
	if suspended:
		return
	var deadline := Time.get_ticks_usec() + UPLOAD_BUDGET_USEC
	if not built:
		if world == null:
			return
		for i in 2:
			if i > 0 and Time.get_ticks_usec() >= deadline:
				break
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
	if ecosystem != null:
		if camera!=null:
			ecosystem.camera_eye=camera.global_position
		if ecosystem.advance(delta, focus, quality_index, workload):
			_apply_climate()
	_visible_delay -= delta
	if camera != null and _visible_delay <= 0.0:
		_visible_delay = 0.16
		var eye := camera.global_position
		var direction := camera.global_basis.z
		if not _last_eye.is_finite() or eye.distance_squared_to(_last_eye) > 64.0 or direction.dot(_last_aim) < 0.998:
			_last_eye = eye
			_last_aim = direction
			_choose_visibility()
	_receive_mesh()
	if Time.get_ticks_usec() < deadline:
		_update_flora()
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
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if terrain_casts_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(ground)
	var batch := Node3D.new()
	group.add_child(batch)
	var middle: Vector2 = origin + Vector2.ONE * world.config.chunk_metres * 0.5
	chunks.append({"coordinate":coordinate, "group":group, "ground":ground, "coarse":ground.mesh,
		"coarse_step":entry.step, "centre":Vector3(middle.x, world.height_at(middle.x, middle.y), middle.y),
		"flora":batch, "detail":entry.step, "detail_wanted":entry.step, "flora_mode":-1, "flora_wanted":-1,
		"flora_refresh":false, "flora_key":Vector3i(-1,-1,-1), "range":0.0})

# Retain object shadows but prevent the terrain mesh from shadowing itself.
func set_terrain_shadow_casting(enabled: bool) -> void:
	terrain_casts_shadows=enabled
	for entry in chunks:
		entry.ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _finish_world() -> void:
	_terrain_material.set_shader_parameter("forest_cover_map",ImageTexture.create_from_image(_forest_mask))
	_terrain_material.set_shader_parameter("forest_floor_detail",FLOOR_DETAIL)
	_terrain_material.set_shader_parameter("use_forest_floor",true)
	_forest_mask=null
	var scenery := MeshInstance3D.new()
	scenery.mesh = _make_mesh(_outer_arrays)
	scenery.material_override = _terrain_material
	scenery.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scenery)
	_outer_arrays.clear()
	var water := MeshInstance3D.new()
	water.mesh = _make_mesh(_water_arrays)
	_water_arrays.clear()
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
	ecosystem.rendered_ground = ground_at_rendered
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
	sky.radiance_size = Sky.RADIANCE_SIZE_32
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
	_sun.shadow_bias = 0.16
	_sun.shadow_normal_bias = 1.10
	add_child(_sun)

func _apply_climate() -> void:
	if ecosystem == null:
		return
	var season: int = ecosystem.season
	var weather: int = ecosystem.weather
	var annual: Dictionary=ecosystem.seasonal_visual(ecosystem.day,float(world.config.winter_days))
	var snow_cover: float=annual.snow
	# Brief snowfall changes the envelope gently; a weather toggle must not
	# instantaneously paint an entire green valley white.
	if weather==4:
		snow_cover=minf(0.88,snow_cover+0.075)
	var next := {
		"tint": annual.tint,
		"leaf_loss": annual.leaf_loss,
		"snow": snow_cover,
		"wet": [0.0, 0.04, 0.82, 0.17, 0.14, 0.94][weather],
		"storm": [0.0, 0.11, 0.58, 0.05, 0.12, 0.92][weather],
		"water": Color("#80a4b8") if weather <= 1 else Color("#687d88"),
		"sun": [0.87, 0.97, 0.78, 0.66][season] * [1.0, 0.78, 0.56, 0.61, 0.64, 0.40][weather],
		"solar_color": Color("#e8f0fa") if season == 3 else Color("#fff0d5"),
		"ambient": _profile.ambient * [0.88, 0.95, 1.0, 0.99, 0.99, 0.86][weather],
		"shadow_opacity": [0.86, 0.59, 0.24, 0.30, 0.35, 0.16][weather],
		"fog": _profile.fog * [0.18, 0.30, 0.39, 1.60, 0.46, 0.58][weather],
		"fog_color": Color("#a7b9c4") if season == 3 else Color("#93a3a6"),
		"zenith": [Color("#3974a9"), Color("#597790"), Color("#657887"), Color("#708690"), Color("#637788"), Color("#354456")][weather],
		"horizon": Color("#a2bbcb") if weather <= 1 else Color("#87969e"),
		"cloud": [0.29, 0.66, 0.85, 0.74, 0.78, 0.94][weather],
		"cloud_dark": [0.03, 0.20, 0.52, 0.31, 0.25, 0.79][weather],
	}
	if _climate_tween != null and _climate_tween.is_valid():
		_climate_tween.kill()
	if _climate_values.is_empty():
		_blend_climate(1.0, next, next)
		return
	_climate_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_climate_tween.tween_method(_blend_climate.bind(_climate_values.duplicate(), next), 0.0, 1.0, 5.0)

func _blend_climate(weight: float, old: Dictionary, next: Dictionary) -> void:
	for key in next:
		_climate_values[key] = lerp(old[key], next[key], weight)
	var c := _climate_values
	_terrain_material.set_shader_parameter("season_tint", c.tint)
	_terrain_material.set_shader_parameter("snow", c.snow)
	_terrain_material.set_shader_parameter("wetness", c.wet)
	_water_material.set_shader_parameter("storm", c.storm)
	_water_material.set_shader_parameter("reflection_tint", c.water)
	for type in _flora_materials:
		var mat: Material = _flora_materials[type]
		var tint: Color = c.tint if type != "pine" else Color.WHITE.lerp(c.tint, 0.25)
		if mat is ShaderMaterial:
			mat.set_shader_parameter("season_tint", tint)
			mat.set_shader_parameter("leaf_loss", c.leaf_loss * (0.11 if type == "pine" else 1.0))
		elif type != "rock":
			mat.albedo_color = tint
	if source_art_enabled:
		SourceArt.apply_climate(source_art,c.tint,c.leaf_loss,c.snow)
	_sun.light_energy = c.sun
	_sun.shadow_opacity = c.shadow_opacity
	_sun.light_color = c.solar_color
	_environment.ambient_light_energy = c.ambient
	_environment.fog_enabled = true
	_environment.fog_density = c.fog * _view_fog_scale()
	_environment.fog_sky_affect = 0.0
	_environment.fog_light_color = c.fog_color
	_sky_material.set_shader_parameter("zenith", c.zenith)
	_sky_material.set_shader_parameter("horizon", c.horizon)
	_sky_material.set_shader_parameter("cloud_cover", c.cloud)
	_sky_material.set_shader_parameter("cloud_dark", c.cloud_dark)

func _view_fog_scale() -> float:
	if camera == null:
		return 1.0
	var altitude := maxf(0.0,camera.global_position.y-focus.y)
	var overhead := smoothstep(0.38,0.88,absf(camera.global_basis.z.y))
	return lerpf(1.0,0.24,smoothstep(700.0,3000.0,altitude)*overhead)

func lightning(intensity: float) -> void:
	if not _climate_values.is_empty():
		_sun.light_energy = _climate_values.sun + 0.42 * intensity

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
	if not _climate_values.is_empty():
		_environment.fog_density = _climate_values.fog * _view_fog_scale()
	_visibility_queue.clear()
	_terrain_updates.clear()
	var span: float = world.config.chunk_metres
	var frustum := camera.get_frustum()
	var altitude := camera.global_position.y - focus.y
	var reach := 1.0
	for i in chunks.size():
		var entry: Dictionary = chunks[i]
		var center: Vector3 = entry.centre
		var distance := Vector2(center.x - focus.x, center.z - focus.z).length()
		var eye_delta := camera.global_position-center
		var horizontal_edge := Vector2(maxf(0.0,absf(eye_delta.x)-span*0.5),maxf(0.0,absf(eye_delta.z)-span*0.5))
		var eye_distance := Vector3(horizontal_edge.x,maxf(0.0,absf(eye_delta.y)-30.0),horizontal_edge.y).length()
		var visible := true
		for plane in frustum:
			if plane.distance_to(center) > span * 0.93 + 60.0:
				visible = false
				break
		entry.range = distance
		var step: int = entry.coarse_step
		var detail: float = _profile.detail * reach
		if visible and distance < detail * 1.45 + (35.0 if entry.detail_wanted <= 25 else 0.0) and altitude < 1000.0:
			step = mini(step, 25)
		if visible and distance < detail * 0.88 + (24.0 if entry.detail_wanted <= 10 else 0.0) and altitude < 550.0:
			step = mini(step, 10)
		if visible and distance < detail * 0.48 + (14.0 if entry.detail_wanted == 5 else 0.0) and altitude < 305.0:
			step = mini(step, _profile.near)
		entry.detail_wanted = step
		if entry.detail != step:
			_terrain_updates.append(i)
		var mode := -1
		if visible and eye_distance < _profile.trees * reach + (52.0 if entry.flora_wanted >= 0 else 0.0):
			mode = 0
			var middle_limit: float = minf(_profile.trees * 0.44, 112.0 if source_art_enabled else 490.0)
			if eye_distance < middle_limit * reach + (42.0 if entry.flora_wanted >= 1 else 0.0):
				mode = 1
			var near_limit: float = minf(_profile.grass, 86.0) if source_art_enabled else _profile.grass + span * 0.30
			if eye_distance < near_limit * reach + (30.0 if entry.flora_wanted == 2 else 0.0):
				mode = 2
		entry.flora_wanted = mode
		if entry.flora_key != _flora_key(i, mode) or entry.flora_refresh:
			_visibility_queue.append(i)
	_visibility_queue.sort_custom(func(a: int, b: int): return chunks[a].range < chunks[b].range)
	_terrain_updates.sort_custom(func(a: int, b: int): return chunks[a].range < chunks[b].range)

func _update_flora() -> void:
	if _flora_job != -1 and WorkerThreadPool.is_task_completed(_flora_job):
		WorkerThreadPool.wait_for_task_completion(_flora_job)
		_flora_job = -1
		_flora_lock.lock()
		var result := _flora_result
		_flora_result = {}
		_flora_lock.unlock()
		flora_cache.put(result.key, result.batches, result.bytes)
		var chunk: Dictionary = chunks[result.key.x]
		if result.key == _flora_key(result.key.x, chunk.flora_wanted):
			_apply_flora(chunk, result.key, result.batches)
			return
	if _visibility_queue.is_empty():
		return
	var index: int = _visibility_queue.front()
	var entry: Dictionary = chunks[index]
	var mode: int = entry.flora_wanted
	var key := _flora_key(index, mode)
	if key == entry.flora_key and not entry.flora_refresh:
		_visibility_queue.pop_front()
		return
	if mode < 0:
		_visibility_queue.pop_front()
		_apply_flora(entry, key, {})
		return
	var stored: Variant = flora_cache.get_value(key)
	if stored != null:
		_visibility_queue.pop_front()
		_apply_flora(entry, key, stored)
	elif _flora_job == -1:
		_flora_job = WorkerThreadPool.add_task(_prepare_flora.bind(key, entry.coordinate, _profile.flora, entry.detail, _flora_near_eye()))
		flora_build_count += 1

func _flora_key(index: int, mode: int) -> Vector3i:
	if mode < 0:
		return Vector3i(index, mode, 0)
	var sector := 0
	if mode > 0:
		var eye := _flora_near_eye()
		var centre: Vector3 = chunks[index].centre
		var edge: float = world.config.chunk_metres*0.5+maxf(Flora.MIDDLE_TREE_RADIUS,180.0)
		if absf(eye.x-centre.x)<edge and absf(eye.z-centre.z)<edge:
			var grid := Vector2i((Vector2(eye.x,eye.z)+Vector2.ONE*world.half)/FLORA_CELL_METRES)
			sector = (grid.x+8)*256+grid.y+8+clampi(floori(eye.y/16.0)+32,0,256)*65536
	return Vector3i(index, mode, chunks[index].detail+sector*64)

func _flora_near_eye() -> Vector3:
	return _last_eye.snapped(Vector3(FLORA_CELL_METRES,16.0,FLORA_CELL_METRES))

func _prepare_flora(key: Vector3i, coordinate: Vector2i, density: float, step: int, eye: Vector3) -> void:
	var batches := Flora.prepare(world, coordinate, key.y, density, step, eye)
	var bytes := 0
	for data: PackedFloat32Array in batches.values():
		bytes += data.size() * 4
	_flora_lock.lock()
	_flora_result = {"key":key, "batches":batches, "bytes":bytes}
	_flora_lock.unlock()

func _apply_flora(entry: Dictionary, key: Vector3i, instances: Dictionary) -> void:
	var mode := key.y
	entry.flora_refresh = false
	entry.flora_mode = mode
	entry.flora_key = key
	for child in entry.flora.get_children():
		entry.flora.remove_child(child)
		child.queue_free()
	for group: String in instances:
		var type := group.get_slice(":",0)
		var lod := int(group.get_slice(":",1)) if type != group else mode
		var buffer: PackedFloat32Array = instances[group]
		var bundle := MultiMesh.new()
		bundle.transform_format = MultiMesh.TRANSFORM_3D
		bundle.use_colors = true
		var imported := source_art_enabled and source_art.has(type)
		bundle.mesh = source_art[type][lod] if imported else _prop_models[type][lod]
		bundle.instance_count = buffer.size() / 16
		bundle.buffer = buffer
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = bundle
		batch.material_override = null if imported else _flora_materials[type]
		batch.set_meta("source_art", imported)
		batch.set_meta("species",type)
		batch.set_meta("lod_mode",lod)
		if mode != 2 or lod == 0 or type in Flora.GROUND or type == "shrub" or quality_index == 0:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		entry.flora.add_child(batch)

func _dispatch_lod() -> void:
	if _lod_jobs.size() >= 2:
		return
	while not _terrain_updates.is_empty():
		var index: int = _terrain_updates.pop_front()
		var entry: Dictionary = chunks[index]
		var step: int = entry.detail_wanted
		if step == entry.detail or _lod_jobs.has(index):
			continue
		if step == entry.coarse_step:
			_set_terrain_detail(index,entry.coarse,step)
			return
		var mesh: Variant = terrain_cache.get_value(Vector3i(index, step, 0))
		if mesh != null:
			_set_terrain_detail(index,mesh,step)
			return
		_lod_jobs[index] = WorkerThreadPool.add_task(_generate_lod.bind(index, entry.coordinate, step))
		lod_build_count += 1
		return

func _generate_lod(index: int, coordinate: Vector2i, step: int) -> void:
	var data := Ground.build(world, coordinate, step)
	_lod_lock.lock()
	_lod_results[index] = {"step":step, "arrays":data}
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
		var arrays: Array = result.arrays
		var mesh := _make_mesh(arrays)
		var bytes: int = arrays[Mesh.ARRAY_VERTEX].size() * 48 + arrays[Mesh.ARRAY_INDEX].size() * 4
		terrain_cache.put(Vector3i(index, result.step, 0), mesh, bytes)
		if chunks[index].detail_wanted == result.step:
			_set_terrain_detail(index,mesh,result.step)
		elif chunks[index].detail != chunks[index].detail_wanted:
			_terrain_updates.push_front(index)
		return

# Ecosystem contact uses the exact current mesh rather than unsimplified heights.
func ground_at_rendered(x: float,z: float) -> float:
	var p:=Vector2(x,z)
	var grid:=Vector2i((p+Vector2.ONE*world.half)/float(world.config.chunk_metres))
	grid=grid.clamp(Vector2i.ZERO,Vector2i.ONE*(world.side-1))
	var index: int=grid.y*world.side+grid.x
	if index>=chunks.size():
		return world.height_at(x,z)
	var entry: Dictionary=chunks[index]
	return Ground.ground_at(world,world.chunk_origin(grid),int(entry.detail),p)

func _set_terrain_detail(index: int, mesh: Mesh, step: int) -> void:
	var entry: Dictionary = chunks[index]
	entry.ground.mesh = mesh
	entry.detail = step
	if entry.flora_wanted >= 0 and not _visibility_queue.has(index):
		_visibility_queue.push_back(index)

func visible_chunk_count() -> int:
	var result := 0
	for chunk in chunks:
		if chunk.flora_mode >= 0 or chunk.detail < chunk.coarse_step:
			result += 1
	return result

func _exit_tree() -> void:
	_lock.lock()
	_stop = true
	_lock.unlock()
	_wake_worker.post()
	if _thread.is_started():
		_thread.wait_to_finish()
	for job in _lod_jobs.values():
		WorkerThreadPool.wait_for_task_completion(job)
	if _flora_job != -1:
		WorkerThreadPool.wait_for_task_completion(_flora_job)
