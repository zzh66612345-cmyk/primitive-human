extends SceneTree

const Catalog := preload("res://src/map/map_catalog.gd")
const Thumbnail := preload("res://src/map/map_thumbnail.gd")
const Cache := preload("res://src/map/stream_cache.gd")
const Policy := preload("res://src/map/performance_policy.gd")
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, label: String) -> void:
	print("PASS " if value else "FAIL ", label)
	if not value:
		failed += 1

func _run() -> void:
	var store := FileAccess.open("user://savegame.json", FileAccess.WRITE)
	store.store_string('{"seed":712450,"world":{"inventory":[3,4]}}')
	store.close()
	var legacy := FileAccess.get_file_as_bytes("user://savegame.json")
	var session := FileAccess.open(Catalog.SESSION,FileAccess.WRITE)
	session.store_string('{"format":1,"map":"north"}')
	session.close()
	check(Catalog.has_retired_session() and Catalog.resume_id().is_empty(),"retired map is not playable")
	var menu: Control = load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu.main_panel.get_child(1).pressed.emit()
	check(menu.map_setup.visible and menu.map_setup.cards.size() == 1, "map selector contains one valley card")
	var shapes := {}
	for i in Catalog.MAPS.size():
		var item: Dictionary = Catalog.MAPS[i]
		menu.main_panel.get_child(1).pressed.emit()
		menu.map_setup.cards[i].pressed.emit()
		check(menu.map_setup.selected_id == item.id and menu.map_setup.info.text.contains(item.climate), "details match " + item.id)
		check(_find_map() == null, "selection does not create a 3D map")
		menu.map_setup.confirm_button.pressed.emit()
		var page := _find_map()
		if page == null:
			check(false, "confirmed map creates viewport")
			break
		var deadline := Time.get_ticks_msec() + 120_000
		while page.controller == null and Time.get_ticks_msec() < deadline:
			await process_frame
		if page.controller == null:
			check(false, "map loaded after confirmation")
			break
		var world: RefCounted = page.stream.world
		check(page.progress.value == 100.0 and world.config.size_metres == 4000 and page.stream.chunks.size() == 256, "actual map rendered data available " + item.id)
		check(page.stream.ecosystem.records.size() == 12, "original twelve species remain " + item.id)
		var hash_key: int = hash(world.heights)
		check(not shapes.has(hash_key), "distinct elevations " + item.id)
		shapes[hash_key] = true
		var preview := Image.load_from_file(Thumbnail.path_for(item.id))
		check(preview.get_data() == Thumbnail.render(world).get_data(), "thumbnail exactly matches generated world " + item.id)
		if item.id == "confluence":
			var branch: Dictionary = world.tributary(-500)
			var main: Dictionary = world.river(-500)
			check(branch.x < main.x - 110 and world.water_info(branch.x, -500).wet and world.water_info(main.x, -500).wet, "two distinct wet channels merge")
			check(world.tributary(15).is_empty(), "tributary terminates downstream")
		if item.id == "north":
			var eco: Node = page.stream.ecosystem
			eco.set_day(136.0)
			check(eco.season == 3 and eco.temperature < 0, "northern profile retains a longer winter")
			eco.next_season()
			check(eco.season == 0, "northern year transitions to spring")
		var cache_key: Vector3i = page.stream._flora_key(0,2)
		page.stream.set_workload(3)
		check(page.stream._flora_key(0,2)==cache_key,"thermal state does not invalidate vegetation cache")
		page.stream.set_workload(0)
		page._set_suspended(true)
		check(page.stream.suspended and page.world_view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "background suspends rendering and streaming")
		page._set_suspended(false)
		check(not page.stream.suspended and page.world_view.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "foreground restores rendering")
		page._return()
		await process_frame
	check(Catalog.resume_id() == "valley", "continue remembers the last actual map")
	check(FileAccess.file_exists(Catalog.SESSION+".retired-north.bak"),"retired map session backed up")
	check(FileAccess.get_file_as_bytes("user://savegame.json") == legacy, "legacy saved data byte-for-byte preserved")
	var policy := Policy.new()
	var prefs := {"fps":120, "scale":0, "mode":3, "dynamic":false}
	policy.thermal_status = 4
	policy.update(prefs, 21.0)
	policy.update(prefs, 20.0)
	check(policy.cap == 30 and policy.workload == 3 and policy.scale_index == 0, "thermal policy respects explicit full resolution")
	prefs.dynamic = true
	policy.update(prefs, 21.0)
	policy.update(prefs, 20.0)
	check(policy.scale_index == 1, "opt-in enables resolution adjustment")
	policy.thermal_status = 0
	for i in 28:
		policy.update(prefs, 120.0)
	check(policy.workload == 0 and policy.cap == 120 and policy.scale_index == 0, "hysteresis restores 120 cap and native resolution")
	var cache := Cache.new()
	for i in range(120):
		cache.put(Vector3i(i, 0, 0), str(i), 512 * 1024)
	check(cache.bytes <= Cache.MAX_BYTES and cache.get_value(Vector3i(0, 0, 0)) == null, "stream cache enforces memory ceiling")
	check(cache.get_value(Vector3i(119, 0, 0)) == "119" and cache.hits == 1, "stream cache reuses existing result")
	quit(failed)

func _find_map() -> Control:
	for child in root.get_children():
		if child.get("world_view") is SubViewport:
			return child
	return null
