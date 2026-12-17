extends SceneTree
## Isolated static study in the existing valley; no edits to the six-age preview or ecosystem.
const Catalog := preload("res://src/map/map_catalog.gd")
const Models := preload("res://tests/v0129_models.gd")
var models := Models.new()
var page: Control
var output := OS.get_environment("PRIMITIVE_MAP_CAPTURE")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if output.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size = Vector2i(1280,720)
	page = load("res://src/map/map_page.gd").new()
	page.map_id = "valley"
	page.seed_value = Catalog.find("valley").seed
	page.map_settings = Catalog.settings("valley")
	root.add_child(page)
	var until := Time.get_ticks_msec()+150000
	while page.controller == null and Time.get_ticks_msec()<until:
		await process_frame
	if page.controller == null or not page.stream.source_art_enabled or not page.stream.surface_maps_ready:
		quit(3)
		return
	page.set_process(false)
	page._show_species = false
	page.stream.ecosystem.speed = 0
	page.stream.ecosystem.weather = 0
	page.stream._apply_climate()
	page.people_button.pressed.emit()
	if page.people_preview == null or page.people_preview.get_child_count()!=6:
		quit(4)
		return
	var centre: Vector2 = page.people_centre
	# Keep the full-size models on a level patch near the river.
	var world: RefCounted = page.stream.world
	var best := INF
	var anchor := centre
	for x in range(-12,13,2):
		for z in range(-14,15,2):
			var q := anchor+Vector2(x,z)
			var score := 0.
			for offset in [-2.,0.,2.]:
				var point := q+Vector2(offset,0)
				if world.bank_distance(point.x,point.y)<5 or world.water_info(point.x,point.y).wet or not page.stream.ecosystem._space_clear(point,1.15,"",false):
					score = INF
					break
				score += 1.0-world.normal_at(point.x,point.y).y
			if score<best:
				best = score
				centre = q
	page.people_button.pressed.emit()
	var town := Node3D.new()
	page.stream.add_child(town)
	var base := Vector3(centre.x,page.stream.world.height_at(centre.x,centre.y),centre.y)
	page.stream.focus = base
	page.camera.near = .15
	page.world_view.msaa_3d = Viewport.MSAA_4X
	page.camera.fov = 37.
	page.camera.position = base+Vector3(0,2.25,6.2)
	page.camera.look_at(base+Vector3.UP)
	await create_timer(5.0).timeout
	var targets := []
	for i in Models.KEYS.size():
		var key: String = Models.KEYS[i]
		var mesh := models.prototype(key)
		var p := base+Vector3([-1.25,0.,1.45][i],0,[.15,-.1,.25][i])
		p.y = page.stream.ground_at_rendered(p.x,p.z)-mesh.get_aabb().position.y
		var actor := models.batch(key,[Transform3D(Basis(Vector3.UP,[.26,-.23,-.94][i]),p)])
		town.add_child(actor)
		targets.append(p+Vector3.UP*mesh.get_aabb().size.y*.51)
		print("VALLEY ",key," seed=",page.seed_value," at ",p)
	for view in [["group",base+Vector3.UP*.86,Vector3(.32,1.05,4.5)],
			["male",targets[0],Vector3(-.17,.31,3.1)],["female",targets[1],Vector3(.25,.28,2.96)],
			["boar",targets[2],Vector3(.03,.28,2.23)],["strategy",base,Vector3(4,9,11)]]:
		page.camera.position = view[1]+view[2]
		page.camera.look_at(view[1])
		await create_timer(1.6).timeout
		for node: MultiMeshInstance3D in town.get_children():
			var transform := node.multimesh.get_instance_transform(0)
			var p := transform.origin
			var ground: float = page.stream.ground_at_rendered(p.x,p.z)
			transform.origin.y = ground-node.multimesh.mesh.get_aabb().position.y
			var dx: float = page.stream.ground_at_rendered(p.x+.24,p.z)-page.stream.ground_at_rendered(p.x-.24,p.z)
			var dz: float = page.stream.ground_at_rendered(p.x,p.z+.24)-page.stream.ground_at_rendered(p.x,p.z-.24)
			var up := Vector3(-dx,.48,-dz).normalized()
			var yaw := transform.basis.get_euler().y
			transform.basis = Basis(Quaternion(Vector3.UP,up)) * Basis(Vector3.UP,yaw)
			node.multimesh.set_instance_transform(0,transform)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame: Image = page.world_view.get_texture().get_image()
		if frame == null or frame.is_empty() or frame.save_png(output.path_join("valley-"+view[0]+".png")) != OK:
			failures+=1
		print("VALLEY FRAME ",view[0]," ",frame.get_size())
	page.queue_free()
	await process_frame
	await process_frame
	print("VALLEY failures=",failures)
	quit(failures)
