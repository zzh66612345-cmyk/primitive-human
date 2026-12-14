extends SceneTree

var page: Control
var failed := false
var out := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	out = OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if out.is_empty() or DisplayServer.get_name() == "headless":
		quit(1)
		return
	root.size = Vector2i(960,540)
	page = load("res://src/map/map_page.gd").new()
	page.seed_value = 128304
	root.add_child(page)
	var deadline := Time.get_ticks_msec() + 60000
	while page.controller == null and Time.get_ticks_msec() < deadline:
		await process_frame
	if page.controller == null:
		push_error("map visual build timed out")
		quit(1)
		return
	if not page.stream.surface_maps_ready:
		push_error("Required terrain texture maps did not load; reject visual preview.")
		quit(1)
		return
	page._select_quality(2,false)
	page.stream.ecosystem.speed = 0.0
	page.stream.ecosystem.weather = 0
	page.stream._apply_climate()
	page._show_species = false
	var world: RefCounted = page.stream.world
	var reach: Dictionary = world.river(world._lake_z)
	await _capture("01-clear-valley",Vector2(0,80),610.0,-0.60,48.0)
	await _capture("02-lake",Vector2(reach.x,world._lake_z),260.0,-0.35,42.0)
	var forest := Vector2(-180,-80)
	var best := INF
	for chunk in world.populations:
		for oak: Vector4 in chunk.oak:
			var p := Vector2(oak.x,oak.z)
			var d := p.distance_squared_to(Vector2(-310,-80))
			if d < best:
				forest = p
				best = d
	await _capture("03-forest-ground",forest,50.0,1.1,34.0)
	await _capture("07-tree-close",forest,23.0,0.9,28.0)
	page.stream.ecosystem.set_day(90.0)
	page.stream.ecosystem.weather = 0
	page.stream._apply_climate()
	await _capture("04-winter-valley",Vector2(0,80),610.0,-0.60,48.0)
	page.stream.ecosystem.set_day(0.0)
	page.stream.ecosystem.weather = 0
	page.stream._apply_climate()
	page._select_quality(0,false)
	await _capture("05-low-quality",forest,50.0,1.1,34.0)
	page._select_quality(3,false)
	await _capture("06-ultra-quality",forest,50.0,1.1,34.0)
	quit(int(failed))

func _capture(name: String, target: Vector2, distance: float, yaw: float, pitch: float) -> void:
	page.controller.set_pose(target,distance,yaw,deg_to_rad(pitch))
	await create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		failed = true
		push_error("missing screenshot "+name)
		return
	var min_l := 1.0
	var max_l := 0.0
	for y in range(80,image.get_height()-20,24):
		for x in range(16,image.get_width()-16,24):
			var l := image.get_pixel(x,y).get_luminance()
			min_l = minf(min_l,l)
			max_l = maxf(max_l,l)
	if max_l-min_l < 0.08 or image.save_png(out.path_join(name+".png")) != OK:
		failed = true
		push_error("blank or unsaved screenshot "+name)
	print("MAP_VISUAL ",name," contrast ",max_l-min_l)
