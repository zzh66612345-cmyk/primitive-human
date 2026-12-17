extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, name: String) -> void:
	print("PASS " if ok else "FAIL ",name)
	if not ok:
		failures+=1

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		for path in args:
			check(ProjectSettings.load_resource_pack(path,true),"mount "+path.get_file())
		var metadata: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
		check(metadata.get("version")=="V0.13.2" and metadata.get("base")=="V0.13","mounted V0.13.2 metadata")
	# Load after the resource packs are mounted, just like the production menu.
	var flora: GDScript=load("res://src/map/flora_instances.gd")
	check(flora.get_script_constant_map().get("SHORT_GRASS_STEP",0.0)==0.72,"mounted flora script is the updated version")
	root.size=Vector2i(1280,720)
	var menu := load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	var page: Control
	for child in root.get_children():
		if child.get("seed_value")==128304:
			page=child as Control
			break
	if page==null:
		quit(2)
		return
	var deadline := Time.get_ticks_msec()+150000
	while page.controller==null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null or not is_instance_valid(page.people_preview):
		quit(3)
		return
	var cam: RefCounted=page.controller
	var world: RefCounted=page.stream.world
	var anchor: Vector2=page.people_centre
	check(anchor==world.adult_start and anchor==cam.initial_centre,"stable adult anchor")
	check(cam.desired_centre==anchor and is_equal_approx(cam.desired_distance,5.5),"fixed initial full-body view")
	check(not world.water_info(anchor.x,anchor.y).wet,"dry start")
	var clean:=true
	for chunk in world.populations:
		for kind in ["oak","pine","shrub","grass","herb","reed","rock"]:
			for p: Vector4 in chunk[kind]:
				if world.in_start_clearing(Vector2(p.x,p.z)):
					clean=false
	check(clean,"no natural plant or rock roots in permanent clearing")
	var coord:=Vector2i((anchor+Vector2.ONE*world.half)/float(world.config.chunk_metres))
	var eye:=Vector3(anchor.x,world.height_at(anchor.x,anchor.y)+1.0,anchor.y)
	var near: Dictionary=flora.prepare(world,coord,2,0.54,10,eye)
	var middle: Dictionary=flora.prepare(world,coord,1,0.54,10,eye)
	var grass: PackedFloat32Array=near.get("grass",PackedFloat32Array())
	var short_grass: PackedFloat32Array=near.get("grass:1",PackedFloat32Array())
	grass.append_array(short_grass)
	var middle_grass: PackedFloat32Array=middle.get("grass",PackedFloat32Array())
	var origin: Vector2=world.chunk_origin(coord)
	var grass_clean:=true
	var low_grass:=0
	for i in range(0,grass.size(),16):
		var p:=origin+Vector2(grass[i+3],grass[i+11])
		if world.in_start_clearing(p):
			grass_clean=false
		if grass[i+5]<0.30:
			low_grass+=1
	print("GRASS_COUNTS near=",grass.size()/16," short=",short_grass.size()/16," middle=",middle_grass.size()/16," low=",low_grass)
	check(grass_clean,"near grass satellites and new dense grass respect clearing")
	check(grass.size()>middle_grass.size() and low_grass>40 and short_grass.size()>0,"short dense near-field grass generated")
	for i in 35:
		cam.zoom(0.8)
	cam.update(1.0,720.0)
	check(cam.desired_distance<1.0 and page.camera.near<0.10,"close zoom below one metre")
	check(page.camera.position.y>=world.height_at(page.camera.position.x,page.camera.position.z),"close camera stays above terrain")
	cam.pan(Vector2(100,0))
	cam.reset_view()
	cam.update(1.0,720.0)
	check(cam.desired_centre==anchor and is_equal_approx(cam.desired_distance,5.5),"reset always returns to adult start")
	if DisplayServer.get_name()!="headless":
		page.stream.ecosystem.speed=0.0
		await create_timer(5.0).timeout
		await RenderingServer.frame_post_draw
		var out:=OS.get_environment("VALLEY_CAMERA_CAPTURE")
		var frame: Image=page.world_view.get_texture().get_image()
		check(not out.is_empty() and frame!=null and not frame.is_empty() and frame.save_png(out.path_join("fixed-start.png"))==OK,"actual start view screenshot")
		cam.set_pose(anchor,1.25,0.15,deg_to_rad(20.0))
		await create_timer(3.0).timeout
		await RenderingServer.frame_post_draw
		frame=page.world_view.get_texture().get_image()
		check(frame!=null and not frame.is_empty() and frame.save_png(out.path_join("close-view.png"))==OK,"actual close view screenshot")
	page._return()
	await process_frame
	print("VALLEY_CAMERA_GRASS_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
