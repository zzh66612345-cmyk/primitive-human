extends SceneTree
## Development-only sample in the actual valley; never a substitute for mobile profiling.
const Catalog := preload("res://src/map/map_catalog.gd")
const ASSET_DIR := "res://assets/art/v011/candidates/"
var output := ""
var failures := 0
var page: Control
var sample: Node3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	output = OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if output.is_empty() or DisplayServer.get_name() == "headless":
		quit(1)
		return
	root.size = Vector2i(1280,720)
	var menu: Control = load("res://src/ui/menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu.main_panel.get_child(1).pressed.emit()
	menu.map_setup.confirm_button.pressed.emit()
	for child in root.get_children():
		if child.get("world_view") is SubViewport:
			page = child
			break
	if page == null:
		quit(2)
		return
	var deadline := Time.get_ticks_msec()+60_000
	while page.controller == null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller == null or not page.stream.surface_maps_ready:
		quit(3)
		return
	page._show_species = false
	page.species_marker.hide()
	page.weather_overlay.hide()
	page.stream.ecosystem.speed=0.0
	page.stream.ecosystem.weather=0
	page.stream._apply_climate()
	var world: RefCounted = page.stream.world
	var reach: Dictionary = world.river(110.0)
	var center := Vector2(reach.x-65.0,110.0)
	page.controller.set_pose(center,60.0,-0.4,deg_to_rad(55.0))
	await _warm(6.0)
	_snap("01-v010-baseline")
	var mat: ShaderMaterial = page.stream._terrain_material
	var original: Texture2D = mat.get_shader_parameter("variation_map")
	var replacement := load(ASSET_DIR+"ground_variation.png") as Texture2D
	if replacement == null:
		quit(4)
		return
	mat.set_shader_parameter("variation_map",replacement)
	await _warm(1.0)
	_snap("02-isotropic-ground")
	page.stream.set_terrain_shadow_casting(false)
	await _warm(1.0)
	_snap("02b-terrain-caster-off")
	page.stream.set_terrain_shadow_casting(true)
	page.stream._sun.shadow_enabled=false
	await _warm(1.0)
	_snap("03-isotropic-no-shadow")
	mat.set_shader_parameter("variation_map",original)
	await _warm(1.0)
	_snap("04-original-no-shadow")
	mat.set_shader_parameter("use_surface_maps",false)
	await _warm(1.0)
	_snap("05-original-no-shadow-no-texture")
	mat.set_shader_parameter("use_surface_maps",true)
	mat.set_shader_parameter("variation_map",replacement)
	page.stream._sun.shadow_enabled=true
	# Replace props only in the 200m sample and keep actual landscape/water.
	sample=Node3D.new()
	page.stream.add_child(sample)
	for entry in page.stream.chunks:
		var p: Vector3=entry.centre
		if absf(p.x-center.x)<225.0 and absf(p.z-center.y)<225.0:
			for child in entry.flora.get_children():
				if child is MultiMeshInstance3D:
					for kind in ["pine","oak","rock"]:
						if child.multimesh.mesh in page.stream._prop_models[kind]:
							child.hide()
	# Stop prop streaming during the controlled sample to prevent recreating hidden old batches.
	page.stream.set_process(false)
	var positions := {"pine":[],"broadleaf":[],"rock":[]}
	var rng := RandomNumberGenerator.new()
	rng.seed=712341
	for z in range(-90,91,18):
		for x in range(-90,91,18):
			var p:=center+Vector2(x+rng.randf_range(-5.0,5.0),z+rng.randf_range(-5.0,5.0))
			if world.water_info(p.x,p.y).wet or world.normal_at(p.x,p.y).y<0.78:
				continue
			var kind: String = ["pine","broadleaf","rock"][rng.randi_range(0,2)]
			if positions[kind].size()>=22:
				continue
			var y: float=world.visual_height(p.x,p.y)
			var scale_f:=rng.randf_range(0.76,1.18)
			var tr:=Transform3D(Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3.ONE*scale_f),Vector3(p.x,y,p.y))
			positions[kind].append(tr)
	# Each mesh part uses a single MultiMesh batch. Sample near/middle uses actual exported LOD meshes.
	for kind in positions:
		if positions[kind].is_empty():
			push_error("No sample placements for "+kind)
			failures+=1
		_add_batch(kind,0,positions[kind])
	page.controller.set_pose(center,125.0,-0.4,deg_to_rad(50.0))
	await _warm(2.0)
	_snap("06-art-sample-overview")
	page.controller.set_pose(center,39.0,-0.6,deg_to_rad(40.0))
	await _warm(2.0)
	_snap("07-art-sample-close")
	for child in sample.get_children():
		child.queue_free()
	await process_frame
	for kind in positions:
		_add_batch(kind,1,positions[kind])
	page.controller.set_pose(center,125.0,-0.4,deg_to_rad(50.0))
	await _warm(2.0)
	_snap("08-art-sample-middle-lod")
	print("V011_SAMPLE_RESULT failures=",failures," pine=",positions.pine.size()," broadleaf=",positions.broadleaf.size()," rock=",positions.rock.size())
	quit(failures)

func _add_batch(kind: String,lod: int,placements: Array) -> void:
	var path:=ASSET_DIR+"%s_lod%d.glb"%[kind,lod]
	var packed:=load(path) as PackedScene
	if packed==null:
		failures+=1
		push_error("Missing imported model "+path)
		return
	var node:=packed.instantiate()
	var parts:=_collect(node,Transform3D.IDENTITY)
	node.free()
	if parts.is_empty():
		failures+=1
		push_error("Empty imported model "+path)
	for part in parts:
		var batch:=MultiMeshInstance3D.new()
		var multi:=MultiMesh.new()
		multi.transform_format=MultiMesh.TRANSFORM_3D
		multi.mesh=part.mesh
		multi.instance_count=placements.size()
		for i in placements.size():
			multi.set_instance_transform(i,placements[i]*part.transform)
		batch.multimesh=multi
		batch.material_override=part.material
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sample.add_child(batch)
	print("V011_IMPORTED_BATCH ",kind," LOD",lod," parts ",parts.size()," instances ",placements.size())

func _collect(node: Node,parent: Transform3D) -> Array:
	var result: Array=[]
	var current:=parent
	if node is Node3D:
		current=parent*node.transform
	if node is MeshInstance3D and node.mesh!=null:
		result.append({"mesh":node.mesh,"transform":current,"material":node.material_override})
	for child in node.get_children():
		result.append_array(_collect(child,current))
	return result

func _warm(seconds: float) -> void:
	var stop:=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<stop:
		await process_frame
	await RenderingServer.frame_post_draw

func _snap(name_text: String) -> void:
	var image: Image = page.world_view.get_texture().get_image()
	if image==null or image.is_empty() or image.save_png(output.path_join(name_text+".png"))!=OK:
		failures+=1
		push_error("Cannot capture "+name_text)
		return
	print("V011_REAL_RENDER ",name_text," ",image.get_size()," draw calls ",page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives ",page.world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
