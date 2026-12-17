extends SceneTree
const Metric := preload("res://src/map/world_scale.gd")
const Animals := preload("res://src/map/animal_review.gd")
const Flora := preload("res://src/map/flora_instances.gd")
var failures:=0
var output:=OS.get_environment("SCALE_REVIEW_CAPTURE")
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:
		failures+=1
func _run() -> void:
	root.size=Vector2i(1536,864)
	for i in 4:
		var bounds: Vector2=Metric.TREE_RANGES[i]
		var t: float=([0.075,0.30,0.675,0.95][i])
		check(Metric.tree_height(t)>=bounds.x and Metric.tree_height(t)<=bounds.y,"tree height band "+str(i))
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
		quit(2)
		return
	var deadline:=Time.get_ticks_msec()+150000
	while page.controller==null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null:
		quit(3)
		return
	check(is_instance_valid(page.people_preview) and is_instance_valid(page.female_preview),"two adult models")
	for info in [[page.people_preview,Metric.MALE_HEIGHT],[page.female_preview,Metric.FEMALE_HEIGHT]]:
		var person: MeshInstance3D=info[0]
		var actual:=person.mesh.get_aabb().size.y*person.scale.y
		print("PERSON_METRES ",person.name," ",actual)
		check(absf(actual-float(info[1]))<0.005,"actual adult stature")
	var counts:=[0,0,0,0]
	var low:=INF
	var high:=0.0
	for chunk in page.stream.world.populations:
		for kind in ["oak","pine"]:
			for item: Vector4 in chunk[kind]:
				var height:=item.w*Metric.TREE_REFERENCE_HEIGHT
				counts[Metric.tree_class(height)]+=1
				low=minf(low,height)
				high=maxf(high,height)
	var total:int=counts[0]+counts[1]+counts[2]+counts[3]
	print("TREE_DISTRIBUTION ",counts," total=",total," min=",low," max=",high)
	check(total>100 and low>=1.49 and high<=18.01,"all real valley tree heights in bounds")
	for i in 4:
		check(absf(float(counts[i])/float(total)-[0.15,0.30,0.45,0.10][i])<0.035,"tree class distribution "+str(i))
	for kind in ["oak","pine"]:
		for lod in 3:
			var mesh: Mesh=page.stream.source_art[kind][lod]
			var bounds: AABB=mesh.get_aabb()
			print("TREE_MESH ",kind," ",lod," top=",bounds.end.y," width=",bounds.size.x," depth=",bounds.size.z)
			check(absf(bounds.end.y-10.0)<0.005,"actual tree mesh top "+kind+" "+str(lod))
	for kind: String in Animals.KINDS:
		for lod in 3:
			var scene:=load(Animals.path_for(kind,lod)) as PackedScene
			var node:=scene.instantiate()
			var bounds:=Animals.scene_bounds(node)
			var factor:=Animals.scale_for(kind,bounds)
			var length:=maxf(bounds.size.x,bounds.size.z)*factor
			print("ANIMAL_LENGTH ",kind," ",lod," ",length)
			check(absf(length-float(Metric.ANIMAL_LENGTH[kind]))<0.005,"metric animal "+kind+" "+str(lod))
			node.free()
	page.stream.ecosystem.speed=0.0
	page.controller.set_pose(page.people_centre,22.0,0.15,deg_to_rad(30.0))
	await create_timer(3.5).timeout
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(page.world_view.get_texture().get_image().save_png(output.path_join("valley-scale.png"))==OK,"actual valley render")
	page._open_scale_review()
	var panel: Control=page.scale_review
	check(is_instance_valid(panel),"comparison yard opens")
	check(panel.samples.size()==13,"two adults, seven animals and four actual trees")
	check(page.stream.suspended and page.world_view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"yard isolated from normal game")
	await create_timer(1.5).timeout
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(panel.viewport.get_texture().get_image().save_png(output.path_join("scale-yard-front.png"))==OK,"actual comparison render")
		panel.angle=0.45
		panel._pose()
		await create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		check(panel.viewport.get_texture().get_image().save_png(output.path_join("scale-yard-angle.png"))==OK,"second comparison angle")
	page._close_scale_review()
	await process_frame
	check(page.scale_review==null and not page.stream.suspended,"return to real map")
	page._return()
	await process_frame
	print("SCALE_REVIEW_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
