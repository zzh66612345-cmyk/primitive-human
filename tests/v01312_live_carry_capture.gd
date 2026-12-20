extends SceneTree
## Visual experiment only; renders the real river-valley scene and actors.
const Person:=preload("res://src/people/camp_person.gd")
func _initialize()->void:call_deferred("_run")
func _skirt(skeleton:Skeleton3D)->void:
	var left:=skeleton.get_bone_pose_rotation(5).get_euler().x
	var right:=skeleton.get_bone_pose_rotation(11).get_euler().x
	var front:=minf(left,right)-deg_to_rad(8.0)
	var rear:=maxf(maxf(left,right),deg_to_rad(-25.0))+deg_to_rad(8.0)
	for side in 2:
		skeleton.set_bone_pose_rotation(17+side*2,Quaternion(Vector3.RIGHT,front))
		skeleton.set_bone_pose_rotation(18+side*2,Quaternion(Vector3.RIGHT,rear))
func _ground(skeleton:Skeleton3D)->void:
	skeleton.force_update_all_bone_transforms()
	var transforms:Dictionary={}
	for bone in [6,7,12,13]:
		transforms[bone]=skeleton.get_bone_global_pose(bone)*skeleton.get_bone_global_rest(bone).affine_inverse()
	var low:=INF
	for sample in skeleton.get_meta("soles",[]):
		var w:Vector4=sample.w
		var point:Vector3=sample.p
		var posed:Vector3=(transforms[int(w.x)]*point)*w.z+(transforms[int(w.y)]*point)*w.w
		low=minf(low,posed.y)
	if low<INF:
		var pelvis:Vector3=skeleton.get_bone_pose_position(0)
		pelvis.y+=float(skeleton.get_meta("sole_y",0.0))-low
		skeleton.set_bone_pose_position(0,pelvis)
func _run()->void:
	if OS.get_environment("PRIMITIVE_CC0_TRIAL")!="1" or OS.get_environment("PRIMITIVE_CC0_CARRY_TRIAL")!="1":push_error("Enable the experimental motion explicitly");quit(7);return
	var out:=OS.get_environment("RETARGET_CAPTURE")
	if out.is_empty() or DisplayServer.get_name()=="headless":quit(2);return
	DirAccess.make_dir_recursive_absolute(out)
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
	var actor:Dictionary={}
	for step in 10000:
		camp.tick(1.0/30.0)
		for candidate in camp.actors:
			if candidate.state=="to_drop" and candidate.job>=0 and camp.jobs[candidate.job].held and float(candidate.walk)>0.4:
				actor=candidate
				break
		if not actor.is_empty():break
	if actor.is_empty():
		print("CARRY_SEARCH deliveries=",camp.deliveries," jobs=",camp.jobs.size())
		for candidate in camp.actors:print("CARRY_SEARCH_ACTOR ",candidate.sex,"/",candidate.stage," state=",candidate.state," job=",candidate.job)
		push_error("No live carrying actor found")
		quit(5)
		return
	print("LIVE_CARRY_ACTOR ",actor.sex," ",actor.stage)
	for index in 48:
		camp.tick(1.0/30.0)
		var point:Vector2=actor.point
		page.controller.set_pose(point,6.0,0.65,deg_to_rad(30.0))
		page.controller.update(1.0/30.0,page.size.y)
		page.stream.focus=Vector3(point.x,page.controller.ground_elevation,point.y)
		await process_frame
		await RenderingServer.frame_post_draw
		var image:Image=page.world_view.get_texture().get_image()
		if image==null or image.save_png(out.path_join("walk-%03d.png"%index))!=OK:quit(6);return
		print("LIVE_CARRY_FRAME ",index)
	print("LIVE_CARRY_CAPTURE frames=48")
	page.queue_free()
	await process_frame
	quit(0)
