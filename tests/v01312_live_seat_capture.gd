extends SceneTree
## Normal-view footage from actual camp simulation. Not an acceptance verdict.
var output:=OS.get_environment("V01311_CAPTURE_DIR")
func _initialize()->void:call_deferred("_run")
func _run()->void:
	if output.is_empty() or DisplayServer.get_name()=="headless" or OS.get_environment("PRIMITIVE_CC0_SEAT_TRIAL")!="1":quit(2);return
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(1280,720)
	var menu:=load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	var page:Control
	for child in root.get_children():
		if child.get("seed_value")==128304:page=child as Control
	if page==null:quit(3);return
	var deadline:=Time.get_ticks_msec()+180000
	while (page.controller==null or not is_instance_valid(page.camp_life)) and Time.get_ticks_msec()<deadline:await process_frame
	if page.controller==null or not is_instance_valid(page.camp_life):quit(4);return
	var camp:Node3D=page.camp_life
	page.stream.ecosystem.speed=0.0
	page.stream.ecosystem.weather=0
	page.stream._apply_climate()
	page.set_process(false)
	camp.set_demo(true)
	if camp.actors.size()!=6:quit(5);return
	page.camera.fov=39.0
	page.controller.set_pose(camp.anchor,8.0,0.65,deg_to_rad(30.0))
	for i in 20:
		page.controller.update(0.12,page.size.y)
		await process_frame
	var index:=0
	if OS.get_environment("V01311_INITIAL_ONLY")=="1":
		await RenderingServer.frame_post_draw
		if not _save(page,index):quit(9);return
		print("PRACTICAL_INITIAL_CAPTURE actors=",camp.actors.size())
		page.queue_free()
		await process_frame
		quit(0)
		return
	var seated:Dictionary={}
	for step in 1000:
		camp.tick(1.0/24.0)
		for actor in camp.actors:
			if actor.state=="rise" and float(actor.sit)>0.9:
				seated=actor
				break
		if not seated.is_empty():break
	if seated.is_empty():quit(10);return
	print("SEAT_PROBE ",seated.sex," ",seated.stage)
	for frame in 48:
		camp.tick(1.0/24.0)
		await process_frame
		await RenderingServer.frame_post_draw
		if not _save(page,index):quit(6);return
		index+=1
	print("SEAT_PROBE_CAPTURE frames=",index)
	page.queue_free()
	await process_frame
	quit(0)

func _save(page:Control,index:int)->bool:
	var image:Image=page.world_view.get_texture().get_image()
	return image!=null and not image.is_empty() and image.save_png(output.path_join("%04d.png"%index))==OK
