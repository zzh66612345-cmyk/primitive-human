extends SceneTree
## Exercise real GUI hit-testing. Never emit pressed or invoke pause/return handlers.
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func expect(value:bool,label:String)->void:
	print("PASS " if value else "FAIL ",label)
	if not value:
		failures+=1

func tap(button:Button,touch:bool=false)->void:
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		expect(false,"target button visible")
		return
	var p:=button.get_global_rect().get_center()
	if touch:
		# Send an actual ScreenTouch through Input, with the engine's touch-to-mouse
		# emulation enabled just as it is on Android. No direct signal calls.
		for down:bool in [true,false]:
			var event:=InputEventScreenTouch.new()
			event.index=0
			event.pressed=down
			event.position=root.get_final_transform()*p
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			await process_frame
	else:
		for down:bool in [true,false]:
			var event:=InputEventMouseButton.new()
			event.button_index=MOUSE_BUTTON_LEFT
			event.pressed=down
			event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
			event.position=p
			event.global_position=p
			root.push_input(event,true)
			await process_frame
	await create_timer(0.35).timeout
	await process_frame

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
	var mode:="source"
	if not args.is_empty():
		mode=args[0]
		for i in range(1,args.size()):
			if not ProjectSettings.load_resource_pack(args[i],true):
				quit(2)
				return
	var broken:=mode=="baseline"
	var touch:=mode=="step" or mode=="source"
	root.size=Vector2i(1280,720) if mode=="step" else Vector2i(960,540)
	Input.set_emulate_mouse_from_touch(true)
	Input.set_emulate_touch_from_mouse(false)
	var menu:Control=load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	var page:Control
	for child in root.get_children():
		if child.get("seed_value")==128304:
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
	await create_timer(0.5).timeout
	await tap(find_button(page.hud,"菜单"),touch)
	expect(page.pause_overlay.visible and page.stream.suspended,"GUI opens and pauses real map")
	await tap(find_button(page.pause_stack,"返回主界面"),touch)
	expect(page.dialog.visible and page.dialog.heading.text=="返回主界面","GUI opens return confirmation")
	if failures>0:
		quit(5)
		return
	var out:=OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if not out.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(mode+"-confirm.png"))
	if broken:
		await tap(page.dialog.accept_button,false)
		expect(is_instance_valid(page) and not menu.visible and page.dialog.visible,"reproduced V0.12.8 confirmation hit-test blockage")
		print("RETURN_MENU_BASELINE failures=",failures)
		quit(failures)
		return
	await tap(page.dialog.cancel_button,touch)
	expect(not page.dialog.visible and page.pause_overlay.visible and page.stream.suspended and not menu.visible,"cancel preserves paused map")
	await tap(find_button(page.pause_stack,"返回主界面"),touch)
	expect(page.dialog.visible,"return confirmation can reopen")
	await tap(page.dialog.accept_button,touch)
	await create_timer(0.4).timeout
	expect(not is_instance_valid(page) and menu.visible and menu.main_panel.visible,"confirm frees map and restores original main menu")
	if not out.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(mode+"-returned.png"))
	print("RETURN_MENU_FIXED ",mode," failures=",failures)
	quit(failures)
