extends SceneTree
## Normal-view footage from actual camp simulation. Not an acceptance verdict.
var output:=OS.get_environment("V01311_CAPTURE_DIR")
func _initialize()->void:call_deferred("_run")
func _run()->void:
	if output.is_empty() or DisplayServer.get_name()=="headless":quit(2);return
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
	for frame in 48:
		camp.tick(1.0/24.0)
		await process_frame
		await RenderingServer.frame_post_draw
		if not _save(page,index):quit(6);return
		index+=1
	if OS.get_environment("V01311_WIDE_ONLY")=="1":
		print("PRACTICAL_WIDE_CAPTURE frames=",index)
		page.queue_free()
		await process_frame
		quit(0)
		return
	var found:Dictionary={}
	var active:=""
	var selected:=-1
	var remaining:=0
	for step in 5000:
		camp.tick(1.0/24.0)
		if remaining==0:
			for i in camp.actors.size():
				var candidate:Dictionary=camp.actors[i]
				var event:=""
				if candidate.job>=0:
					var job:Dictionary=camp.jobs[candidate.job]
					if candidate.state=="pickup" and not found.has("pickup"):event="pickup"
					elif candidate.state=="to_drop" and job.held and not found.has("carry"):event="carry"
					elif candidate.state=="drop" and job.held and not found.has("drop"):event="drop"
				if not event.is_empty():
					active=event
					selected=i
					remaining=48 if event=="carry" else 72
					found[event]=true
					print("PRACTICAL_EVENT ",event," ",candidate.sex," ",candidate.stage)
					break
		if remaining==0:continue
		var person:Dictionary=camp.actors[selected]
		var point:Vector2=person.point
		page.controller.set_pose(point,6.0,0.65,deg_to_rad(30.0))
		page.controller.update(1.0/24.0,page.size.y)
		page.stream.focus=Vector3(point.x,page.controller.ground_elevation,point.y)
		await process_frame
		await RenderingServer.frame_post_draw
		if not _save(page,index):quit(7);return
		index+=1
		remaining-=1
		if found.size()==3 and remaining==0:break
	if found.size()!=3:
		push_error("Missing real camp events: "+str(found))
		quit(8)
		return
	print("PRACTICAL_CAPTURE frames=",index," events=",found.keys())
	page.queue_free()
	await process_frame
	quit(0)
func _save(page:Control,index:int)->bool:
	var image:Image=page.world_view.get_texture().get_image()
	return image!=null and not image.is_empty() and image.save_png(output.path_join("%04d.png"%index))==OK
