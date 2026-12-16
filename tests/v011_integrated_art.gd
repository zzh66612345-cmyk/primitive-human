extends SceneTree
## Exercise the real map's streaming path with imported models, not separate sample nodes.
var page: Control
var out: String
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	out=OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if out.is_empty() or OS.get_environment("PRIMITIVE_ART_CANDIDATE")!="1":
		quit(1)
		return
	root.size=Vector2i(1280,720)
	var menu: Control=load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu.main_panel.get_child(1).pressed.emit()
	menu.map_setup.confirm_button.pressed.emit()
	for child in root.get_children():
		if child.get("world_view") is SubViewport:
			page=child
			break
	if page==null:
		quit(2)
		return
	var deadline:=Time.get_ticks_msec()+120_000
	while page.controller==null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null or not page.stream.source_art_enabled:
		quit(3)
		return
	if page.stream.terrain_casts_shadows or not page.stream._sun.shadow_enabled:
		push_error("Expected terrain-only shadow casting fix")
		failures+=1
	page._show_species=false
	page.stream.ecosystem.speed=0.0
	var world: RefCounted=page.stream.world
	var river: Dictionary=world.river(110.0)
	var center:=Vector2(river.x-65.0,110.0)
	var seen: Dictionary={}
	for pose in [[60.0,"near"],[310.0,"mid"],[950.0,"far"],[60.0,"return-near"]]:
		page.controller.set_pose(center,float(pose[0]),-0.4,deg_to_rad(55.0))
		var stop:=Time.get_ticks_msec()+9_000
		while Time.get_ticks_msec()<stop:
			await process_frame
		await RenderingServer.frame_post_draw
		var counts: Dictionary={}
		for entry in page.stream.chunks:
			for batch in entry.flora.get_children():
				if batch.get_meta("source_art",false):
					var kind: String=batch.get_meta("species")
					var mode: int=batch.get_meta("lod_mode")
					var key: String=kind+":"+str(mode)
					counts[key]=int(counts.get(key,0))+batch.multimesh.instance_count
					seen[key]=true
					if batch.multimesh.mesh!=page.stream.source_art[kind][mode] or batch.material_override!=null:
						failures+=1
		if counts.is_empty():
			failures+=1
			push_error("No imported map batches "+str(pose[1]))
		var image: Image = page.world_view.get_texture().get_image()
		if image==null or image.is_empty() or image.save_png(out.path_join("integrated-"+str(pose[1])+".png"))!=OK:
			failures+=1
		var calls: int=page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var primitives: int=page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		# Geometry and draw counts are telemetry, not fixed release ceilings.
		await _report_frame_timing(str(pose[1]),primitives,calls)
		print("V011_INTEGRATED ",pose[1]," counts=",counts," draw_calls=",page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives=",page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	# Capture the same close pose with clear and rain climate, verifying reduced shadow contrast.
	page.stream.ecosystem.weather=0
	page.stream._apply_climate()
	await create_timer(5.4).timeout
	var clear_shadow: float=page.stream._sun.shadow_opacity
	await RenderingServer.frame_post_draw
	var clear_image: Image=page.world_view.get_texture().get_image()
	if clear_image.save_png(out.path_join("v012-clear.png"))!=OK:
		failures+=1
	page.stream.ecosystem.weather=2
	page.stream._apply_climate()
	await create_timer(5.4).timeout
	var rain_shadow: float=page.stream._sun.shadow_opacity
	await RenderingServer.frame_post_draw
	var rain_image: Image=page.world_view.get_texture().get_image()
	if rain_image.save_png(out.path_join("v012-rain.png"))!=OK:
		failures+=1
	if clear_shadow<0.75 or rain_shadow>0.30 or rain_shadow>=clear_shadow:
		failures+=1
		push_error("Weather shadow contrast regression")
	print("V012_WEATHER clear_shadow=",clear_shadow," rain_shadow=",rain_shadow)
	# Explicit shoreline close-ups from the actual river and connected lake.
	page.stream.ecosystem.weather=0
	page.stream._apply_climate()
	var lake_z: float=0.0
	var lake_width: float=0.0
	for z in range(-int(world.half)+25,int(world.half)-25,10):
		var reach: Dictionary=world.river(float(z))
		if float(reach.lake)>lake_width:
			lake_width=float(reach.lake)
			lake_z=float(z)
	if lake_width<40.0:
		failures+=1
	for shore in [[-200.0,"river"],[lake_z,"lake"]]:
		var reach: Dictionary=world.river(float(shore[0]))
		var shore_center:=Vector2(float(reach.x)-float(reach.left),float(shore[0]))
		page.controller.set_pose(shore_center,60.0,-0.4,deg_to_rad(65.0))
		await create_timer(9.0).timeout
		await RenderingServer.frame_post_draw
		var shore_image: Image=page.world_view.get_texture().get_image()
		if shore_image==null or shore_image.is_empty() or shore_image.save_png(out.path_join("v013-shore-"+str(shore[1])+".png"))!=OK:
			failures+=1
	# Actual close and overview screenshots of the newly generated forest.
	for pose in [[Vector2(-320,-310),65.0,"woodland-near"],[Vector2(350,310),240.0,"woodland-overview"]]:
		page.controller.set_pose(pose[0],float(pose[1]),-0.4,deg_to_rad(60.0))
		await create_timer(9.0).timeout
		await RenderingServer.frame_post_draw
		var image:Image=page.world_view.get_texture().get_image()
		if image==null or image.is_empty() or image.save_png(out.path_join(str(pose[2])+".png"))!=OK:
			failures+=1
		var primitives:int=page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		var calls:int=page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		print("V0122_WOODLAND_RENDER ",pose[2]," triangles=",primitives," calls=",calls)
		await _report_frame_timing(str(pose[2]),primitives,calls)
	# Low-angle close views expose paper-thin or angular crown artifacts.
	for pose in [[Vector2(-320,-310),45.0,deg_to_rad(22.0),"v0123-low-angle"],[Vector2(-320,-310),45.0,deg_to_rad(70.0),"v0123-canopy"],[Vector2(350,310),100.0,deg_to_rad(30.0),"v0123-forest"]]:
		page.controller.set_pose(pose[0],float(pose[1]),0.35,float(pose[2]))
		await create_timer(8.0).timeout
		await RenderingServer.frame_post_draw
		var image:Image=page.world_view.get_texture().get_image()
		if image==null or image.is_empty() or image.save_png(out.path_join(str(pose[3])+".png"))!=OK:
			failures+=1
		var primitives:int=page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		var calls:int=page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		print("V0123_TREE_VIEW ",pose[3]," triangles=",primitives," calls=",calls)
		await _report_frame_timing(str(pose[3]),primitives,calls)
	# Expanded valley: sweep from strategic overview into the same forest,
	# then rotate and pan into the newly added terrain.
	for pose in [[Vector2(0,0),5000.0,0.0,85.0,"v0125-full-valley"],[Vector2(0,0),2200.0,0.9,62.0,"v0125-oblique"],[Vector2(-440,-1160),180.0,0.5,62.0,"v0125-new-forest"],[Vector2(-440,-1160),55.0,-0.9,35.0,"v0125-new-forest-near"],[Vector2(1250,850),350.0,1.2,35.0,"v0125-mountain"]]:
		page.controller.set_pose(pose[0],float(pose[1]),float(pose[2]),deg_to_rad(float(pose[3])))
		await create_timer(9.0).timeout
		await RenderingServer.frame_post_draw
		var image:Image=page.world_view.get_texture().get_image()
		if image==null or image.is_empty() or image.save_png(out.path_join(str(pose[4])+".png"))!=OK:
			failures+=1
		var primitives:int=page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		var calls:int=page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		print("V0125_VIEW ",pose[4]," triangles=",primitives," calls=",calls)
		await _report_frame_timing(str(pose[4]),primitives,calls)
	for kind in ["pine","oak","rock"]:
		var found:=false
		for key in seen:
			if key.begins_with(kind+":"):
				found=true
		if not found:
			failures+=1
			push_error("Missing integrated species "+kind)
	print("V011_INTEGRATED_RESULT failures=",failures)
	quit(failures)

# Software-runner measurements are comparative diagnostics, not Android FPS or thermal claims.
func _report_frame_timing(label:String,triangles:int,calls:int)->void:
	var intervals: Array[float]=[]
	await RenderingServer.frame_post_draw
	var previous:=Time.get_ticks_usec()
	for i in 12:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		intervals.append(float(now-previous)/1000.0)
		previous=now
	intervals.sort()
	var total:=0.0
	for duration in intervals:
		total+=duration
	print("V0126_PERF_TELEMETRY ",label," triangles=",triangles," calls=",calls," software_mean_ms=",total/intervals.size()," software_p95_ms=",intervals[ceili(intervals.size()*0.95)-1])
