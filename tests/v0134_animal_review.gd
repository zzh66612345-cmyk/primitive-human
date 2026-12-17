extends SceneTree
var failures := 0
var Review: GDScript
var output := OS.get_environment("ANIMAL_REVIEW_CAPTURE")
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:
		failures+=1
func metrics(node: Node) -> Dictionary:
	var result: Dictionary={"triangles":0,"surfaces":0,"textured":0}
	if node is MeshInstance3D and node.mesh!=null:
		var mesh: Mesh=node.mesh
		result.triangles=mesh.get_faces().size()/3
		result.surfaces=mesh.get_surface_count()
		for i in mesh.get_surface_count():
			var mat:=node.get_active_material(i) as StandardMaterial3D
			if mat!=null and mat.albedo_texture!=null:
				result.textured+=1
	for child in node.get_children():
		var nested:=metrics(child)
		for key in result:
			result[key]+=nested[key]
	return result

func colored_surfaces(node: Node) -> Vector2i:
	var counts:=Vector2i.ZERO
	if node is MeshInstance3D and node.mesh!=null:
		for i in node.mesh.get_surface_count():
			var colors: Variant=node.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
			if colors is PackedColorArray and not colors.is_empty():
				counts.x+=1
				var mat:=node.get_active_material(i) as StandardMaterial3D
				if mat!=null and mat.vertex_color_use_as_albedo:
					counts.y+=1
	for child in node.get_children():
		counts+=colored_surfaces(child)
	return counts

func _capture(page: Control,name: String) -> void:
	if DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	var frame: Image=page.world_view.get_texture().get_image()
	check(not output.is_empty() and frame!=null and not frame.is_empty() and frame.save_png(output.path_join(name+".png"))==OK,"real render "+name)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		for path in args:
			check(ProjectSettings.load_resource_pack(path,true),"mount "+path.get_file())
		var metadata: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
		check(metadata.get("version")=="V0.13.4" and metadata.get("base")=="V0.13","mounted V0.13.4 metadata")
	Review=load("res://src/map/animal_review.gd") as GDScript
	check(Review!=null,"animal review script available after mount")
	if Review==null:
		quit(6)
		return
	root.size=Vector2i(1280,720)
	# Import every exact source model, rather than merely checking the file exists.
	for kind: String in Review.KINDS:
		var previous:=2147483647
		var reference:=AABB()
		for lod in 3:
			var packed:=load(Review.path_for(kind,lod)) as PackedScene
			check(packed!=null,kind+" import LOD"+str(lod))
			if packed==null:
				quit(2)
				return
			var model:=packed.instantiate()
			var bounds: AABB=Review.scene_bounds(model)
			var m:=metrics(model)
			if kind=="pig":
				Review.configure_meshes(model,lod,kind)
				var counts:=colored_surfaces(model)
				print("BOAR_COLOR_SURFACES LOD",lod," ",counts)
				check(counts.x>0 and counts.x==counts.y,"boar vertex paint enabled LOD"+str(lod))
			if lod==0:
				reference=bounds
			var factor: float=Review.scale_for(kind,reference)
			var dimensions:=bounds.size*factor
			print("ANIMAL_METRIC ",kind," LOD",lod," triangles=",m.triangles," surfaces=",m.surfaces," textured=",m.textured," bounds=",dimensions," min=",bounds.position)
			check(m.triangles>0 and m.triangles<previous and m.textured>0,kind+" textured and strictly reduced LOD"+str(lod))
			check(bounds.size.length_squared()>0.0001 and bounds.size.distance_to(reference.size)<reference.size.length()*0.20,kind+" stable LOD dimensions "+str(lod))
			previous=int(m.triangles)
			model.free()
	var menu:=load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	var page: Control
	for child in root.get_children():
		if child.get("seed_value")==128304:
			page=child as Control
			break
	if page==null:
		quit(3)
		return
	var deadline:=Time.get_ticks_msec()+150000
	while page.controller==null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null:
		quit(4)
		return
	check(page.animal_review==null and page.animal_review_select.disabled,"review disabled by default")
	check(is_instance_valid(page.people_preview) and is_instance_valid(page.female_preview),"unchanged adult pair")
	var population: int=page.stream.ecosystem.total_count()
	page.stream.ecosystem.speed=0.0
	page.stream.ecosystem.weather=0
	page.stream._apply_climate()
	page._toggle_animal_review()
	var study: Node3D=page.animal_review
	check(is_instance_valid(study),"actual river valley review opens")
	if not is_instance_valid(study):
		quit(5)
		return
	check(study.entries.size()==7,"seven candidates have review locations")
	var world: RefCounted=page.stream.world
	for kind: String in study.entries:
		var p: Vector2=study.focus_point(kind)
		check(world.water_info(p.x,p.y).wet==(kind=="fish"),"correct review habitat "+kind)
	var fish_point: Vector2=study.focus_point("fish")
	var fish_clear:=true
	for item in page.stream.ecosystem.records["fish"]:
		var p: Vector3=item.position
		if fish_point.distance_squared_to(Vector2(p.x,p.z))<16.0:
			fish_clear=false
	check(fish_clear,"review fish isolated from existing school at opening")
	check(page.stream.ecosystem.total_count()==population,"ecosystem population unchanged")
	var anchor: Vector2=page.people_centre
	study.refresh(Vector3(anchor.x+100.0,world.height_at(anchor.x,anchor.y)+100.0,anchor.y+100.0))
	var hidden:=true
	for entry in study.entries.values():
		hidden=hidden and entry.lod==-1
	check(hidden,"all review models hidden far away")
	page.set_process(false)
	page._show_species=false
	for kind: String in Review.KINDS:
		var entry: Dictionary=study.entries[kind]
		var actor: Node3D=entry.actor
		var bounds: AABB=entry.bounds
		var factor: float=entry.scale
		var dimension: Vector3=bounds.size*factor
		var p: Vector2=entry.point
		page._locate_review_animal(Review.KINDS.find(kind)+1)
		check(page.controller.desired_centre==p,"actual locator "+kind)
		page.stream.focus=Vector3(p.x,world.height_at(p.x,p.y),p.y)
		study.refresh(actor.global_position+Vector3(0,1,2))
		check(entry.lod==0,"close highest LOD "+kind)
		var high_count:=0
		for other in study.entries.values():
			if other.lod==0:
				high_count+=1
		check(high_count<=1,"bounded high-detail count "+kind)
		if DisplayServer.get_name()!="headless":
			for view in 2:
				var centre:=actor.global_position+Vector3.UP*dimension.y*0.5
				var dist:=maxf(1.1,maxf(dimension.x,maxf(dimension.y,dimension.z))*2.15)
				var direction:=Vector3(0.68,0.24,1.0) if view==0 else Vector3(-1.0,0.18,0.35)
				page.camera.near=0.025
				page.camera.position=centre+direction.normalized()*dist
				page.camera.look_at(centre)
				study.refresh(page.camera.global_position)
				if entry.lod!=0:
					check(study._set_lod(kind,0),"explicit inspection mesh "+kind)
				await create_timer(2.0).timeout
				study._update_ground(kind)
				await _capture(page,kind+("-three-quarter" if view==0 else "-side"))
			# Compare lower LODs from the same side camera and lighting.
			for lod in [1,2]:
				check(study._set_lod(kind,lod),"visual comparison LOD"+str(lod)+" "+kind)
				await create_timer(0.6).timeout
				await _capture(page,kind+"-lod"+str(lod))
		study.refresh(actor.global_position+Vector3(0,0,12))
		check(entry.lod==1,"middle LOD "+kind)
		study.refresh(actor.global_position+Vector3(0,0,30))
		check(entry.lod==2,"far LOD "+kind)
	page._toggle_animal_review()
	await process_frame
	check(page.animal_review==null and page.animal_review_select.disabled and not is_instance_valid(study),"review closes and releases nodes")
	check(page.stream.ecosystem.total_count()==population,"population still unchanged")
	page._return()
	await process_frame
	print("ANIMAL_REVIEW_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
