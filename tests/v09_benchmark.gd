extends SceneTree
## Run from either checkout with identical material assets, window size and software driver.

var page: Control
var output: String
var rows: Array[Dictionary] = []
var workload_usec := 4_000_000

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	output = OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if output.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.size = Vector2i(960, 540)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 120
	page = load("res://src/map/map_page.gd").new()
	page.seed_value = 128304
	root.add_child(page)
	var deadline := Time.get_ticks_msec() + 75_000
	while page.controller == null and Time.get_ticks_msec() < deadline:
		await process_frame
	if page.controller == null or not page.stream.surface_maps_ready:
		push_error("Benchmark could not load map or the reference ground textures")
		quit(1)
		return
	RenderingServer.viewport_set_measure_render_time(page.world_view.get_viewport_rid(), true)
	for tier in range(4):
		page._select_quality(tier, false)
		await _phase(tier, "close_idle")
		await _phase(tier, "close_route")
		await _phase(tier, "wide_route")
	var file := FileAccess.open(output.path_join("baseline.json"), FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify({"version": ProjectSettings.get_setting("application/config/version"), "seed": 128304,
		"renderer": RenderingServer.get_video_adapter_name(), "resolution": str(root.size), "generation_ms": page.stream.elapsed_ms,
		"rows": rows}, "  "))
	file.close()
	page._return()
	await process_frame
	quit()

func _phase(tier: int, phase: String) -> void:
	_pose(phase, 0.0)
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < 1_500_000:
		await process_frame
	start = Time.get_ticks_usec()
	var previous := start
	var frames := PackedFloat64Array()
	var cpu := 0.0
	var gpu := 0.0
	var gpu_samples := 0
	var draws := 0
	var triangles := 0
	var size: Vector2i = page.world_view.size
	var rid: RID = page.world_view.get_viewport_rid()
	while previous - start < workload_usec:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - previous) / 1000.0)
		cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if gpu_ms > 0.0:
			gpu += gpu_ms
			gpu_samples += 1
		draws += page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		triangles += page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		_pose(phase, clampf(float(now - start) / workload_usec, 0.0, 1.0))
		previous = now
	frames.sort()
	var count := frames.size()
	var record := {"tier":tier, "phase":phase, "pixels":str(size), "samples":count,
		"fps":snappedf(count * 1_000_000.0 / maxf(1, previous - start), 0.01),
		"p95_ms":snappedf(frames[ceili(count * 0.95) - 1], 0.01),
		"engine_process_ms":snappedf(cpu / count, 0.01),
		"gpu_ms":snappedf(gpu / maxi(1, gpu_samples), 0.01) if gpu_samples > 0 else null,
		"draws":roundi(float(draws) / count), "primitives":roundi(float(triangles) / count), "rss_kib":_rss()}
	rows.append(record)
	print("MAP_BENCH ", JSON.stringify(record))
	if phase == "close_idle" or phase == "wide_route":
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png(output.path_join("%d-%s.png" % [tier, phase]))

func _pose(phase: String, fraction: float) -> void:
	match phase:
		"close_idle":
			page.controller.set_pose(Vector2(-190, 142), 55.0, -0.67, deg_to_rad(39.0))
		"close_route":
			page.controller.set_pose(Vector2(-190, 142).lerp(Vector2(-18, 36), fraction),
				55.0 + sin(fraction * PI) * 55.0, -0.67 + 1.5 * fraction, deg_to_rad(39.0))
		_:
			page.controller.set_pose(Vector2(-190, 142).lerp(Vector2(60, 210), fraction),
				800.0 + sin(fraction * PI) * 620.0, -0.67 + 0.9 * fraction, deg_to_rad(68.0))

func _rss() -> int:
	if OS.get_name() != "Linux":
		return -1
	var lines := []
	if OS.execute("ps", ["-o", "rss=", "-p", str(OS.get_process_id())], lines) != OK or lines.is_empty():
		return -1
	return int(String(lines.front()).strip_edges())
