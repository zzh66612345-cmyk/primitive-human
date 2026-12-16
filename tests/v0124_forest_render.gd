extends SceneTree
## Stable in-game 3D camera fixtures, shared by the released and development worktrees.

var page: Control
var model: RefCounted
var output := ""
var failures := 0
var metrics: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	output = OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if output.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	page = load("res://src/map/map_page.gd").new()
	page.seed_value = 128304
	root.add_child(page)
	var deadline := Time.get_ticks_msec() + 120_000
	while page.controller == null and Time.get_ticks_msec() < deadline:
		await process_frame
	if page.controller == null or not page.stream.source_art_enabled or not page.stream.surface_maps_ready:
		push_error("Forest comparison requires textured terrain and the live source-art library")
		quit(3)
		return
	model = page.stream.world
	page.set_process(false)
	page._show_species = false
	page.stream.ecosystem.speed = 0.0
	page.stream.ecosystem.weather = 0
	page.stream._apply_climate()
	await _wait(5_500)
	var anchor_path := OS.get_environment("PRIMITIVE_FOREST_ANCHORS")
	var pine := _nearest("pine", Vector2(-330,-307))
	var oak := _nearest("oak", Vector2(-274,-241))
	if not anchor_path.is_empty():
		if FileAccess.file_exists(anchor_path):
			var anchors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(anchor_path))
			pine = Vector2(anchors.pine[0], anchors.pine[1])
			oak = Vector2(anchors.oak[0], anchors.oak[1])
		else:
			var file := FileAccess.open(anchor_path, FileAccess.WRITE)
			file.store_string(JSON.stringify({"pine":[pine.x,pine.y],"oak":[oak.x,oak.y]}))
	var lake: float = model._lake_z
	var lake_river: Dictionary = model.river(lake)
	var bank: Dictionary = model.river(-355.0)
	var forest := Vector2(-220,-330)
	await _photo("01-pine-close", pine, Vector3(11.5, 5.5, 18.5), 7.7)
	await _photo("02-oak-close", oak, Vector3(-13.5, 5.3, 18.0), 7.0)
	await _photo("03-roots", oak, Vector3(1.75, 2.3, 2.75), 0.19)
	await _photo("04-forest-low-angle", forest, Vector3(-19, 5.5, -18), 4.8)
	await _photo("05-forest-overhead", forest, Vector3(19, 92, 13), 2.0)
	await _photo("06-river-woodland", Vector2(bank.x - 49.0, -355), Vector3(32, 31, 43), 0.0)
	await _photo("07-lake-woodland", Vector2(lake_river.x-lake_river.left-29, lake), Vector3(60, 57, 126), 0.0)
	await _photo("08-forest-overview", Vector2(-250, -105), Vector3(174, 290, 277), 0.0)
	await _photo("09-forest-meadow-edge", Vector2(-214,-129), Vector3(63, 16, 31), 1.8)
	for season in 4:
		page.stream.ecosystem.set_day([18.0,45.0,78.0,104.0][season])
		page.stream.ecosystem.weather = 0
		page.stream._apply_climate()
		# Evaluate the real climate transition to its endpoint. On software
		# renderers, five seconds of scene time can take longer than wall time.
		var transition: Tween = page.stream._climate_tween
		if transition != null and transition.is_running():
			transition.custom_step(5.2)
		var snow: float = page.stream._terrain_material.get_shader_parameter("snow")
		var expected: Dictionary=page.stream.ecosystem.seasonal_visual(page.stream.ecosystem.day,float(model.config.winter_days))
		if page.stream.ecosystem.season != season or not is_equal_approx(snow,float(expected.snow)):
			push_error("The rendered climate did not reach the intended season")
			failures += 1
		await _photo("10-season-" + ["spring","summer","autumn","winter"][season], oak, Vector3(-21, 5.6, 23.0), 5.4)
	var summary := FileAccess.open(output.path_join("scene-metrics.json"), FileAccess.WRITE)
	summary.store_string(JSON.stringify(metrics, "  "))
	summary.close()
	page.queue_free()
	page = null
	model = null
	await process_frame
	await process_frame
	print("V0124_FOREST_RENDER failures=", failures)
	quit(failures)

func _nearest(kind: String, p: Vector2) -> Vector2:
	var chosen := Vector2.INF
	var best := INF
	for chunk in model.populations:
		for item: Vector4 in chunk[kind]:
			var position := Vector2(item.x,item.z)
			var d := position.distance_squared_to(p)
			if d < best and item.w > 0.82 and item.w < 1.25:
				best = d
				chosen = position
	return chosen

func _photo(name: String, target: Vector2, offset: Vector3, target_y: float) -> void:
	var x := target.x + offset.x
	var z := target.y + offset.z
	var eye_ground: float = model.height_at(x,z)
	var target_ground: float = model.height_at(target.x,target.y)
	page.stream.focus = Vector3(target.x,target_ground,target.y)
	page.camera.position = Vector3(x,eye_ground+offset.y,z)
	page.camera.look_at(Vector3(target.x,target_ground+target_y,target.y))
	await _wait(3_000)
	await RenderingServer.frame_post_draw
	var image: Image = page.world_view.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(output.path_join(name+".png")) != OK:
		push_error("Missing 3D frame "+name)
		failures += 1
	var viewport: SubViewport = page.world_view
	var calls := viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var primitives := viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	metrics.append({"shot":name, "draw_calls":calls, "primitives":primitives, "viewport":str(viewport.size)})
	print("V0124_FOREST_SCENE ", name, " calls=", calls, " primitives=", primitives)

func _wait(milliseconds: int) -> void:
	var deadline := Time.get_ticks_msec() + milliseconds
	while Time.get_ticks_msec() < deadline:
		await process_frame
