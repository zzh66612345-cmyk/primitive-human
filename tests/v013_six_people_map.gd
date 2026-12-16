extends SceneTree
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func _run()->void:
	var output:=OS.get_environment("PEOPLE_MAP_CAPTURE")
	if output.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var menu:Control=load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 4: await process_frame
	menu._create_map("valley")
	var page:Control
	for child in root.get_children():
		if child.get("seed_value")==128304:
			page=child as Control
			break
	if page==null:
		quit(2)
		return
	var deadline:=Time.get_ticks_msec()+120000
	while page.controller==null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null:
		quit(3)
		return
	page.stream.ecosystem.speed=0.0
	page.people_button.pressed.emit()
	await process_frame
	check(is_instance_valid(page.people_preview),"preview opens using actual button")
	if not is_instance_valid(page.people_preview):
		quit(4)
		return
	var preview:Node3D=page.people_preview
	check(preview.get_child_count()==6,"exactly six actors")
	var seen:Dictionary={}
	for actor in preview.get_children():
		seen[actor.name]=true
		var sk:Skeleton3D=actor.get_node("Skeleton3D")
		var player:AnimationPlayer=actor.get_node("MotionPlayer")
		check(sk.get_bone_count()==17 and player.get_animation_list().size()==4,str(actor.name)+" rig and clips")
		var position:Vector3=actor.position
		var world:RefCounted=page.stream.world
		check(not world.water_info(position.x,position.z).wet,str(actor.name)+" dry ground")
	check(seen.size()==6,"six distinct categories")
	await create_timer(2.5).timeout
	page.controller.set_pose(page.people_centre,18.0,0.0,deg_to_rad(66.0))
	for i in 60: await process_frame
	page._update_people_motion(0.05,true)
	var before:float=page._people_time
	await create_timer(0.3).timeout
	check(page._people_time>before,"motion advances in game")
	var clips:Dictionary={}
	for k in 4:
		page._people_time=float(k)*4.0+0.5
		page._update_people_motion(0.05,true)
		for actor in preview.get_children():
			var player:AnimationPlayer=actor.get_node("MotionPlayer")
			clips[player.current_animation]=true
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		check(image!=null and not image.is_empty(),"map pose capture "+str(k))
		if image!=null and not image.is_empty():
			check(image.save_png(output.path_join("six-people-%d.png"%k))==OK,"map pose PNG "+str(k))
	check(clips.size()==4,"all four motions exercised")
	page._open_pause()
	var paused:float=page._people_time
	await create_timer(0.3).timeout
	check(is_equal_approx(paused,float(page._people_time)),"animation pauses with map menu")
	page._close_pause()
	page.people_button.pressed.emit()
	await process_frame
	check(not is_instance_valid(preview) and page.people_preview==null,"preview removes all actors")
	page.people_button.pressed.emit()
	await process_frame
	check(is_instance_valid(page.people_preview) and page.people_preview.get_child_count()==6,"reopen still exactly six")
	page._return()
	for i in 4: await process_frame
	check(not is_instance_valid(page) and menu.visible,"return to menu cleans actors")
	print("SIX_PEOPLE_MAP_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
