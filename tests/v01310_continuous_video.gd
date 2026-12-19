extends SceneTree
## Capture actual game frames at a fixed simulation step for visual inspection.
const Person := preload("res://src/people/camp_person.gd")
var output := OS.get_environment("CAMP_VIDEO_DIR")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280,720)
	var menu := load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	var page: Control
	for child in root.get_children():
		if child.get("seed_value") == 128304:
			page = child as Control
			break
	if page == null:
		quit(3)
		return
	var deadline := Time.get_ticks_msec() + 180000
	while (page.controller == null or not is_instance_valid(page.camp_life)) and Time.get_ticks_msec() < deadline:
		await process_frame
	if page.controller == null or not is_instance_valid(page.camp_life):
		quit(4)
		return
	var camp: Node3D = page.camp_life
	page.stream.ecosystem.speed = 0.0
	page.stream.ecosystem.weather = 0
	page.stream._apply_climate()
	page.set_process(false)
	camp.set_demo(true)
	if camp.actors.size() != 6:
		quit(5)
		return
	# Exercise every age and sex at the existing camp location. All images are
	# unmodified game viewport frames at a fixed 24 fps simulation interval.
	var index := 0
	for actor in camp.actors:
		var body: MeshInstance3D = actor.body
		var skeleton: Skeleton3D = actor.skeleton
		var target: Vector2 = actor.point
		page.controller.set_pose(target,4.8,0.65,deg_to_rad(22.0))
		for warmup in 15:
			page.controller.update(0.12,page.size.y)
			page.stream.focus = Vector3(target.x,page.controller.ground_elevation,target.y)
			await process_frame
		for frame in 144:
			var time := float(frame)/24.0
			var walk := 1.0 if time < 2.0 else 0.0
			var seated := smoothstep(2.0,3.0,time)*(1.0-smoothstep(3.5,4.5,time))
			var bend := smoothstep(4.5,5.0,time)*(1.0-smoothstep(5.5,6.0,time))
			Person.pose(skeleton,time*TAU*0.9,walk,seated,actor.stage,time,bend,0.0)
			body.rotation.y = 0.65*smoothstep(1.5,2.0,time)
			await process_frame
			await RenderingServer.frame_post_draw
			var image: Image = page.world_view.get_texture().get_image()
			if image == null or image.is_empty() or image.save_png(output.path_join("%04d.png"%index)) != OK:
				quit(6)
				return
			index += 1
		print("VIDEO_SUBJECT ",actor.sex," ",actor.stage," frames=144")
	print("VIDEO_CAPTURE frames=",index)
	page.queue_free()
	await process_frame
	quit(0)
