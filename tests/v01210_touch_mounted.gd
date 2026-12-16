extends SceneTree
# Real GUI and gesture regression, using installed game scene.
var camera_script: GDScript
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func expect(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:
		failures+=1

func settle()->void:
	for i in 4:
		await process_frame

func inside(area:Rect2,control:Control)->bool:
	var r:=control.get_global_rect()
	return area.grow(1.0).encloses(r)

func touch(p:Vector2,down:bool,index:int=0)->void:
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.position=root.get_final_transform()*p
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame

func drag(p:Vector2,previous:Vector2,index:int=0)->void:
	var e:=InputEventScreenDrag.new()
	e.index=index
	e.position=root.get_final_transform()*p
	e.relative=root.get_final_transform().basis_xform(p-previous)
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame

func tap(button:Button)->void:
	var p:=button.get_global_rect().get_center()
	await touch(p,true)
	await touch(p,false)
	await create_timer(0.30).timeout
	await settle()

func find_button(node:Node,title:String)->Button:
	if node is Button and node.text==title:
		return node
	for child in node.get_children():
		var found:=find_button(child,title)
		if found!=null:
			return found
	return null

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2:
		quit(10)
		return
	for i in range(1,args.size()):
		if not ProjectSettings.load_resource_pack(args[i],true):
			quit(11)
			return
	var content:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
	if content.version!="V0.12.10":
		quit(12)
		return
	# Load only after SceneTree has registered project autoloads.
	camera_script=load("res://src/map/strategy_camera.gd")
	Input.set_emulate_mouse_from_touch(true)
	Input.set_emulate_touch_from_mouse(false)
	root.size=Vector2i(960,540)
	var menu:Control=load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	await settle()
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
	var cam:RefCounted=page.controller
	page.stream.ecosystem.speed=0.0
	var toggle:=find_button(page.hud,"测试信息")
	await tap(toggle)
	expect(page.debug_panel.visible,"test panel opens by touch")
	await create_timer(0.7).timeout
	for resolution in [Vector2i(960,540),Vector2i(1280,720),Vector2i(1536,698),Vector2i(1280,540)]:
		root.size=resolution
		await settle()
		await create_timer(0.2).timeout
		var safe:Rect2=page._safe_rect()
		expect(inside(safe,page.top) and inside(safe,page.debug_panel),"HUD and diagnostics within viewport "+str(resolution))
		expect(page.debug_panel.position.y>=page.top.position.y+page.top.size.y,"debug panel does not obscure HUD "+str(resolution))
		page.debug_scroll.scroll_vertical=99999
		await settle()
		expect(inside(page.debug_scroll.get_global_rect(),page.people_button),"bottom preview button reachable by scroll "+str(resolution))
		var out:=OS.get_environment("PRIMITIVE_MAP_CAPTURE")
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join(args[0]+"-ui-%dx%d.png"%[resolution.x,resolution.y]))
		page.debug_scroll.scroll_vertical=0
		await settle()
	var start:Vector2=cam.desired_centre
	var debug_p:Vector2=page.debug_scroll.get_global_rect().get_center()
	await touch(debug_p,true)
	await drag(debug_p-Vector2(0,100),debug_p)
	await touch(debug_p-Vector2(0,100),false)
	expect(cam.desired_centre==start,"scrolling UI never moves map")
	await tap(toggle)
	expect(not page.debug_panel.visible,"test panel collapses")
	await tap(page.assist_toggle)
	expect(page.assist_grid.visible and inside(page._safe_rect(),page.assist_panel),"expanded camera controls fit")
	var zoom_before:float=cam.desired_distance
	await tap(find_button(page.assist_grid,"+"))
	expect(cam.desired_distance<zoom_before,"camera helper zoom via touch")
	await tap(page.assist_toggle)
	var centre:Vector2=page.size*0.5
	start=cam.desired_centre
	await touch(centre,true)
	await drag(centre+Vector2(70,25),centre)
	await touch(centre+Vector2(70,25),false)
	expect(cam.desired_centre!=start,"map one-finger pan via touch")
	# Test combined transform and gesture transitions deterministically.
	cam.cancel_touch()
	cam.set_pose(Vector2.ZERO,180.0,0.0,deg_to_rad(55.0))
	cam.touch_start(0,centre-Vector2(80,0))
	cam.touch_start(1,centre+Vector2(80,0))
	cam.touch_drag(1,centre+Vector2(125,60))
	expect(cam.desired_distance<180.0 and absf(cam.desired_yaw)>0.01,"pinch and rotation combine in one gesture")
	var pose:Vector2=cam.desired_centre
	var dist:float=cam.desired_distance
	cam.touch_end(1)
	expect(cam.desired_centre==pose and cam.desired_distance==dist,"lifting second finger does not jump")
	cam.touch_start(1,centre+Vector2(80,0))
	cam.touch_start(2,centre+Vector2(10,30))
	expect(cam._touch.size()==2,"third finger ignored")
	cam.cancel_touch()
	cam.set_pose(Vector2.ZERO,180.0,0.0,deg_to_rad(55.0))
	cam.touch_start(0,centre-Vector2(80,0))
	cam.touch_start(1,centre+Vector2(80,0))
	for i in range(1,9):
		cam.touch_drag(0,centre-Vector2(80,0)+Vector2(i*4,0))
		cam.touch_drag(1,centre+Vector2(80,0)+Vector2(i*4,0))
	expect(absf(cam.desired_centre.x)>1.0,"parallel two-finger horizontal motion pans")
	cam.cancel_touch()
	cam.set_pose(Vector2.ZERO,180.0,0.0,deg_to_rad(55.0))
	cam.touch_start(0,centre-Vector2(80,0))
	cam.touch_start(1,centre+Vector2(80,0))
	for i in range(1,9):
		cam.touch_drag(0,centre-Vector2(80,0)+Vector2(0,i*4))
		cam.touch_drag(1,centre+Vector2(80,0)+Vector2(0,i*4))
	expect(absf(cam.desired_pitch-deg_to_rad(55.0))>0.01,"parallel vertical motion changes pitch")
	cam.cancel_touch()
	cam.set_pose(Vector2.ZERO,180.0,0.0,deg_to_rad(55.0))
	cam.focus_at(centre+Vector2(100,0))
	expect(cam.desired_centre.length()>1.0,"off-centre ground focus")
	var pref:Dictionary=camera_script.read_preferences()
	pref.pan=1.35
	expect(camera_script.save_preferences(pref)==OK and is_equal_approx(float(camera_script.read_preferences().pan),1.35),"persist sensitivity")
	await tap(find_button(page.hud,"菜单"))
	expect(page.pause_overlay.visible,"pause opens via touch")
	await tap(find_button(page.pause_stack,"设置"))
	expect(page.settings_stack.visible,"settings opens via touch")
	page.pause_scroll.scroll_vertical=99999
	await settle()
	var back:=find_button(page.settings_stack,"返回菜单")
	expect(inside(page.pause_scroll.get_global_rect(),back),"settings bottom return button fits scroll viewport")
	await tap(back)
	await tap(find_button(page.pause_stack,"返回主界面"))
	expect(page.dialog.visible,"return confirmation opens after settings")
	await tap(page.dialog.cancel_button)
	expect(not page.dialog.visible and page.pause_overlay.visible,"V0.12.9 cancel regression")
	await tap(find_button(page.pause_stack,"返回主界面"))
	await tap(page.dialog.accept_button)
	expect(not is_instance_valid(page) and menu.visible,"V0.12.9 return regression")
	print("TOUCH_UI_RESULT failures=",failures)
	quit(failures)
