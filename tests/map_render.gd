extends SceneTree

const Quality := preload("res://src/map/quality.gd")

var page: Control
var output_directory := ""
var results: Array[Dictionary] = []
var failing := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	output_directory = OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if output_directory.is_empty() or DisplayServer.get_name() == "headless":
		push_error("This test requires a graphical renderer and an output directory.")
		quit(1)
		return
	root.size = Vector2i(960, 540)
	page = load("res://src/map/map_page.gd").new()
	page.seed_value = 128304
	root.add_child(page)
	var timeout_ms := Time.get_ticks_msec() + 50000
	while page.controller == null and Time.get_ticks_msec() < timeout_ms:
		await process_frame
	if page.controller == null:
		push_error("Map did not complete.")
		quit(1)
		return
	page._select_quality(2, false)
	var map: RefCounted = page.stream.world
	var lake_z: float = map._lake_z
	var river: Dictionary = map.river(lake_z)
	var forest := _forest_focus(map)
	var cave := Vector2(map.cave.x, map.cave.z)
	await _photo("01-overview", Vector2(0, 0), 2140.0, -0.31, 81.0)
	await _photo("02-river-and-lake", Vector2(river.x + 22.0, lake_z - 35.0), 685.0, -0.37, 52.0)
	await _photo("03-forest-and-ground", forest, 63.0, 1.18, 31.0)
	await _photo("04-cave", cave, 43.0, map.cave_heading, 24.0)
	for tier in 4:
		page._select_quality(tier, false)
		await _pose(Vector2(55.0, -135.0), 385.0, -0.62, 52.0, 1.3)
		_capture("quality-%d" % tier)
		await _measure(tier)
	var before := _rss_kb()
	for pass_index in 3:
		await _pose(Vector2(-400 + pass_index * 300, 260), 225.0 + pass_index * 240.0, pass_index * 1.5, 56.0, 2.4)
	var after := _rss_kb()
	var report := {
		"renderer": RenderingServer.get_video_adapter_name(),
		"window_px": str(root.size), "generation_ms": page.stream.elapsed_ms, "seed": page.seed_value,
		"qualities": results, "rss_before_repeat_kib": before, "rss_after_repeat_kib": after,
	}
	print("MAP_RENDER ", JSON.stringify(report))
	var file := FileAccess.open(output_directory.path_join("measurements.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
	page._return()
	await process_frame
	quit(int(failing))

func _forest_focus(map: RefCounted) -> Vector2:
	var best: Vector4 = Vector4(-180, 0, -120, 0)
	var distance := INF
	for chunk in map.populations:
		for oak: Vector4 in chunk.oak:
			var offset := Vector2(oak.x, oak.z).distance_squared_to(Vector2(-310, -80))
			if offset < distance:
				best = oak
				distance = offset
	return Vector2(best.x + 10, best.z)

func _pose(centre: Vector2, distance: float, bearing: float, degrees: float, wait: float) -> void:
	page.controller.set_pose(centre, distance, bearing, deg_to_rad(degrees))
	await create_timer(wait).timeout

func _photo(name: String, centre: Vector2, distance: float, bearing: float, degrees: float) -> void:
	await _pose(centre, distance, bearing, degrees, 2.15)
	_capture(name)

func _capture(name: String) -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(output_directory.path_join(name + ".png")) != OK:
		push_error("Failed to capture " + name)
		failing = true

func _measure(tier: int) -> void:
	var previous := Time.get_ticks_usec()
	var start := previous
	var durations: Array[float] = []
	while Time.get_ticks_usec() - start < 6_000_000:
		await process_frame
		var now := Time.get_ticks_usec()
		var fraction := clampf((now - start) / 6_000_000.0, 0.0, 1.0)
		page.controller.set_pose(Vector2(-225.0 + fraction * 510.0, 115.0 - fraction * 240.0),
			305.0 + sin(fraction * PI) * 500.0, -0.74 + fraction * 1.91,
			deg_to_rad(43.0 + fraction * 26.0))
		durations.append((now - previous) / 1000.0)
		previous = now
	if durations.is_empty():
		failing = true
		return
	var elapsed := (previous - start) / 1_000_000.0
	durations.sort()
	results.append({
		"quality": Quality.NAMES[tier],
		"render_px": str(page.world_view.size),
		"frames": durations.size(), "seconds": snappedf(elapsed, 0.01),
		"mean_fps": snappedf(durations.size() / elapsed, 0.1),
		"p95_frame_ms": snappedf(durations[mini(durations.size() - 1, int(durations.size() * 0.95))], 0.1),
		"rss_kib": _rss_kb(),
	})

func _rss_kb() -> int:
	if OS.get_name() != "Linux":
		return 0
	var result := []
	if OS.execute("ps", ["-o", "rss=", "-p", str(OS.get_process_id())], result) != 0 or result.is_empty():
		return 0
	return int(String(result.front()).strip_edges())
