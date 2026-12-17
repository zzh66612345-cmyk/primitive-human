extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:
		failures+=1
func _capture(viewport: Viewport, name: String) -> void:
	if DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	var image: Image=viewport.get_texture().get_image()
	var out:=OS.get_environment("PAIR_UI_CAPTURE")
	check(not out.is_empty() and image!=null and not image.is_empty() and image.save_png(out.path_join(name+".png"))==OK,"render "+name)
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		for path in args:
			check(ProjectSettings.load_resource_pack(path,true),"mount "+path.get_file())
		var metadata: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
		check(metadata.get("version")=="V0.13.3" and metadata.get("base")=="V0.13","mounted V0.13.3 metadata")
	root.size=Vector2i(1280,720)
	var menu:=load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu._open_map_setup()
	var setup: Control=menu.map_setup
	for dimensions in [Vector2i(960,540),Vector2i(1280,720),Vector2i(1536,698),Vector2i(1280,540)]:
		root.size=dimensions
		for i in 8:
			await process_frame
		var bounds:=setup.get_global_rect()
		var card: Button=setup.cards[0]
		check(bounds.encloses(card.get_global_rect()) and bounds.encloses(setup.information.get_global_rect()),"preview and info fit "+str(dimensions))
		check(bounds.encloses(setup.confirm_button.get_global_rect()) and bounds.encloses(setup.back_button.get_global_rect()),"both action buttons fit "+str(dimensions))
		check(card.size.x/card.size.y>0.55 and card.size.x/card.size.y<1.20,"compact map preview "+str(dimensions))
		check(setup.information.size.x>=card.size.x,"readable detail panel "+str(dimensions))
		await _capture(root,"selection-"+str(dimensions.x)+"x"+str(dimensions.y))
	root.size=Vector2i(1280,720)
	setup.confirm_button.pressed.emit()
	var page: Control
	for child in root.get_children():
		if child.get("seed_value")==128304:
			page=child as Control
			break
	if page==null:
		quit(2)
		return
	var deadline:=Time.get_ticks_msec()+150000
	while page.controller==null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null:
		quit(3)
		return
	var male: MeshInstance3D=page.people_preview
	var female: MeshInstance3D=page.female_preview
	check(is_instance_valid(male) and is_instance_valid(female),"both actual adult meshes are present")
	if not is_instance_valid(female) or not is_instance_valid(male):
		quit(4)
		return
	check(female.mesh.get_surface_count()==5 and absf(female.mesh.get_aabb().size.y-1.619265)<0.025,"original female geometry and five materials")
	check(absf(male.mesh.get_aabb().size.y-1.739677)<0.025,"male geometry unchanged")
	check(page.people_centre.distance_to(page.female_centre)>1.0 and page.stream.world.in_start_clearing(page.female_centre),"separate adult positions in clearing")
	check(not page.stream.world.water_info(page.female_centre.x,page.female_centre.y).wet,"female stands on dry land")
	var flora: GDScript=load("res://src/map/flora_instances.gd")
	var world: RefCounted=page.stream.world
	var anchor: Vector2=page.people_centre
	var coord:=Vector2i((anchor+Vector2.ONE*world.half)/float(world.config.chunk_metres))
	var eye:=Vector3(anchor.x,world.height_at(anchor.x,anchor.y)+1.0,anchor.y)
	for mode in [0,1,2]:
		var batches: Dictionary=flora.prepare(world,coord,mode,0.54,10,eye)
		var clean:=true
		for key in batches:
			if str(key).get_slice(":",0)=="grass":
				clean=false
		check(clean,"no grass geometry LOD "+str(mode))
	page.stream.ecosystem.speed=0.0
	page.stream.ecosystem.weather=0
	page.stream._apply_climate()
	await create_timer(5.0).timeout
	page._update_people_ground()
	for offset: Vector2 in page.female_foot_contacts:
		var p: Vector2=page.female_centre+offset
		var foot: float=female.position.y+female.mesh.get_aabb().position.y
		check(foot+0.001>=page.stream.ground_at_rendered(p.x,p.y),"female foot above rendered terrain")
	await _capture(page.world_view,"pair-start")
	var midpoint: Vector2=(page.people_centre+page.female_centre)*0.5
	page.controller.set_pose(midpoint,5.5,0.15,deg_to_rad(20.0))
	await create_timer(3.0).timeout
	await _capture(page.world_view,"pair-centered")
	page.controller.set_pose(page.female_centre,2.8,0.15,deg_to_rad(20.0))
	await create_timer(3.0).timeout
	await _capture(page.world_view,"female-close")
	page.people_button.pressed.emit()
	await process_frame
	check(page.people_preview==null and page.female_preview==null,"hide both adults")
	page.people_button.pressed.emit()
	await process_frame
	check(is_instance_valid(page.people_preview) and is_instance_valid(page.female_preview),"restore both adults")
	page._return()
	await process_frame
	print("PAIR_UI_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
