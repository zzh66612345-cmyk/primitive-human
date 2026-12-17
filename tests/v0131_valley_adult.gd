extends SceneTree

var failures := 0
var page: Control
var capture_dir := OS.get_environment("PEOPLE_MAP_CAPTURE")

func _initialize()->void:
	call_deferred("_run")

func check(value: bool, label: String)->void:
	print("PASS " if value else "FAIL ",label)
	if not value:
		failures += 1

func _run()->void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or capture_dir.is_empty():
		quit(2)
		return
	if not args.is_empty():
		check(ProjectSettings.load_resource_pack(args[0],true),"changes mount over the official V0.13 APK")
		var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
		check(metadata.get("version") == "V0.13.1" and metadata.get("base") == "V0.13","mounted content version")
	root.size = Vector2i(1280,720)
	var menu := load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	for child in root.get_children():
		if child.get("seed_value") == 128304:
			page = child as Control
			break
	if page == null:
		quit(3)
		return
	var deadline := Time.get_ticks_msec() + 150000
	while page.controller == null and Time.get_ticks_msec() < deadline:
		await process_frame
	if page.controller == null or not is_instance_valid(page.people_preview):
		push_error("FAIL one adult male should load with the valley")
		quit(4)
		return
	var actor := page.people_preview as MeshInstance3D
	check(actor.name == "ValleyAdultMale" and actor.get_child_count() == 0,"one static model")
	check(actor.mesh.get_surface_count() == 5,"original five model materials")
	check(absf(actor.mesh.get_aabb().size.y-1.74) < 0.025,"metric adult height including hair")
	check(page.stream.source_art_enabled and page.stream.surface_maps_ready,"verified valley art and terrain textures")
	page.stream.ecosystem.speed = 0.0
	page.stream.ecosystem.weather = 0
	page.stream._apply_climate()

	var controller: RefCounted = page.controller
	var start: Vector2 = controller.desired_centre
	var zoom: float = controller.desired_distance
	controller.touch_start(0,Vector2(510,420))
	controller.touch_drag(0,Vector2(640,430))
	controller.touch_end(0)
	controller.zoom(1.65)
	check(controller.desired_centre.distance_to(start) > 0.2 and absf(controller.desired_distance-zoom) > 2.0,"map touch drag and zoom remain responsive")
	controller.set_pose(page.people_centre,18.0,0.15,deg_to_rad(22.0))
	await create_timer(4.0).timeout
	check(is_instance_valid(actor) and actor.is_visible_in_tree(),"static male survives camera movement")
	page.set_process(false)
	page._show_species = false
	page.world_view.msaa_3d = Viewport.MSAA_4X
	page.camera.near = 0.12
	page.camera.fov = 39.0
	var origin := actor.position
	for view in [["standing",Vector3(1.2,0.80,4.5),0.90],
			["face",Vector3(0.45,0.16,1.40),1.44],
			["side",Vector3(3.65,0.3,0.30),0.90],
			["map",Vector3(3,6,11),0.0]]:
		var target := Vector3(origin.x,actor.position.y+float(view[2]),origin.z)
		page.camera.position = target + Vector3(view[1])
		page.camera.look_at(target)
		await create_timer(2.0).timeout
		page._update_people_ground()
		await process_frame
		await RenderingServer.frame_post_draw
		var frame: Image = page.world_view.get_texture().get_image()
		check(frame != null and not frame.is_empty() and frame.save_png(capture_dir.path_join(str(view[0])+".png")) == OK,"render "+str(view[0]))
		var count: int = page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		print("FRAME ",view[0]," total_visible_primitives=",count)
		if view[0] == "standing":
			page.stream.set_suspended(true)
			var foot_y := actor.position.y+actor.mesh.get_aabb().position.y
			for offset: Vector2 in page.FOOT_CONTACTS:
				var point: Vector2 = page.people_centre+offset
				var ground: float = page.stream.ground_at_rendered(point.x,point.y)
				check(foot_y+0.001>=ground and foot_y-ground < .028,"rendered foot contact "+str(offset))
			actor.hide()
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var plain: Image = page.world_view.get_texture().get_image()
			var changed := 0
			if frame != null and plain != null:
				for y in range(ceili(frame.get_height()*0.18),floori(frame.get_height()*0.83),3):
					for x in range(ceili(frame.get_width()*0.32),floori(frame.get_width()*0.67),3):
						var a := frame.get_pixel(x,y)
						var b := plain.get_pixel(x,y)
						if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b) > 0.21:
							changed += 1
			check(changed > 280,"actor visibly renders in the valley")
			print("FOREGROUND_SAMPLES ",changed)
			var baseline: int = page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			print("ACTOR_PRIMITIVES ",count-baseline)
			check(count-baseline <= 140340,"visible actor budget within source geometry")
			actor.show()
			page.stream.set_suspended(false)

	page.people_button.pressed.emit()
	await process_frame
	check(not is_instance_valid(actor) and page.people_preview == null,"hide clears preview")
	page.people_button.pressed.emit()
	await process_frame
	check(is_instance_valid(page.people_preview) and page.people_preview.get_child_count()==0,"show restores one actor")
	page._return()
	for i in 4:
		await process_frame
	check(not is_instance_valid(page) and menu.visible,"return to menu cleans the valley")
	print("VALLEY_ADULT_RESULT failures=",failures)
	quit(0 if failures == 0 else 1)
