extends SceneTree

const Catalog := preload("res://src/map/map_catalog.gd")
var path: String
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	path = OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		quit(1)
		return
	root.size = Vector2i(960, 540)
	var menu: Control = load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu.main_panel.get_child(1).pressed.emit()
	await RenderingServer.frame_post_draw
	_snapshot("00-map-selection")
	for i in Catalog.MAPS.size():
		var item: Dictionary = Catalog.MAPS[i]
		menu.main_panel.get_child(1).pressed.emit()
		menu.map_setup.cards[i].pressed.emit()
		menu.map_setup.confirm_button.pressed.emit()
		var page: Control
		for child in root.get_children():
			if child.get("world_view") is SubViewport:
				page = child
				break
		if page == null:
			quit(1)
			return
		var deadline := Time.get_ticks_msec() + 60_000
		while page.controller == null and Time.get_ticks_msec() < deadline:
			await process_frame
		if page.controller == null or not page.stream.surface_maps_ready:
			push_error("Could not render catalog map " + item.id)
			quit(1)
			return
		page._select_quality(0, false)
		page._show_species = false
		var world: RefCounted = page.stream.world
		var z: float = world._lake_z if item.id == "lake" else (40.0 if item.id == "confluence" else 110.0)
		var reach: Dictionary = world.river(z)
		page.controller.set_pose(Vector2(reach.x - 80.0, z), 900.0 if i == 3 else 640.0, -0.38, deg_to_rad(57.0))
		await _warm()
		_snapshot(item.id)
		page.controller.set_pose(Vector2(reach.x - 80.0,z),60.0,-0.38,deg_to_rad(57.0))
		await _warm()
		_snapshot("near-default")
		page.stream._sun.shadow_enabled = false
		await _warm()
		_snapshot("near-no-shadow")
		page.stream._terrain_material.set_shader_parameter("use_surface_maps",false)
		await _warm()
		_snapshot("near-no-shadow-no-texture")
		page.stream._sun.shadow_enabled = true
		page.stream._terrain_material.set_shader_parameter("use_surface_maps",true)
		page.controller.set_pose(Vector2(reach.x - 80.0,z),640.0,-0.38,deg_to_rad(57.0))
		if i == 0:
			for condition in [2,3,4,5]:
				page.stream.ecosystem.speed = 0.0
				page.stream.ecosystem.weather = condition
				page.stream._apply_climate()
				await _warm(5_600_000)
				_snapshot("weather-%d" % condition)
		page._return()
		await process_frame
	quit(failures)

func _warm(usec := 2_500_000) -> void:
	var stop := Time.get_ticks_usec() + usec
	while Time.get_ticks_usec() < stop:
		await process_frame
	await RenderingServer.frame_post_draw

func _snapshot(name: String) -> void:
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path.path_join(name + ".png")) != OK:
		failures += 1
		push_error("Cannot save rendered screenshot " + name)
		return
	var minimum := 1.0
	var maximum := 0.0
	for y in range(80, image.get_height() - 32, 25):
		for x in range(20, image.get_width() - 20, 25):
			var brightness := image.get_pixel(x, y).get_luminance()
			minimum = minf(minimum, brightness)
			maximum = maxf(maximum, brightness)
	if maximum - minimum < 0.07:
		failures += 1
		push_error("Rendered frame has no visual contrast " + name)
	print("V09_RENDER ", name, " range ", snappedf(maximum - minimum, 0.01))
