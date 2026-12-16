extends SceneTree
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var out:=OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if out.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var menu:Control=load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	var page:Control
	for child in root.get_children():
		if child.get("world_view") is SubViewport:
			page=child as Control
			break
	if page==null:
		quit(3)
		return
	var deadline:=Time.get_ticks_msec()+120000
	while page.controller==null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null:
		quit(4)
		return
	page.stream.ecosystem.speed=0.0
	page._show_species=false
	page.people_button.pressed.emit()
	if not is_instance_valid(page.people_preview) or page.people_preview.get_child_count()!=6:
		push_error("FAIL human preview creation")
		quit(5)
		return
	for view in [[18.0,0.0,65.0,"front"],[18.0,PI,65.0,"back"],[65.0,0.6,55.0,"strategy"]]:
		page.controller.set_pose(page.people_centre,float(view[0]),float(view[1]),deg_to_rad(float(view[2])))
		await create_timer(8.0).timeout
		await RenderingServer.frame_post_draw
		var image:Image=page.world_view.get_texture().get_image()
		if image==null or image.is_empty() or image.save_png(out.path_join("people-"+str(view[3])+".png"))!=OK:
			failures+=1
		for actor:MeshInstance3D in page.people_preview.get_children():
			var p:=actor.position
			if absf(p.y+actor.mesh.get_aabb().position.y-page.stream.ground_at_rendered(p.x,p.z))>0.015:
				failures+=1
		if view[3]=="front":
			# Hide only the preview while keeping the same settled camera and
			# paused ecosystem; check that its rendered pixels really change.
			page._menu_open=true
			page.stream.set_suspended(true)
			page.people_preview.hide()
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var background:Image=page.world_view.get_texture().get_image()
			var changed:=0
			if image!=null and background!=null and image.get_size()==background.get_size():
				for y in range(0,image.get_height(),2):
					for x in range(0,image.get_width(),2):
						var a:=image.get_pixel(x,y)
						var b:=background.get_pixel(x,y)
						if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.15:
							changed+=1
			if changed<30:
				failures+=1
				push_error("FAIL human preview produces no visible foreground")
			page.people_preview.show()
			page._menu_open=false
			page.stream.set_suspended(false)
			print("PEOPLE_FOREGROUND_PIXELS ",changed)
		print("PEOPLE_MAP ",view[3]," actors=",page.people_preview.get_child_count()," draw_calls=",page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	page.people_button.pressed.emit()
	if page.people_preview!=null:
		failures+=1
	page._return()
	await process_frame
	print("V0128_PEOPLE_MAP_RESULT failures=",failures)
	quit(failures)
