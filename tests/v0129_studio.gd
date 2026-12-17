extends SceneTree
const Models := preload("res://tests/v0129_models.gd")
var models := Models.new()
var camera := Camera3D.new()
var output := OS.get_environment("PRIMITIVE_MAP_CAPTURE")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func light(world: Node3D, angles: Vector3, strength: float, tint: Color, shadows := false) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = angles
	lamp.light_color = tint
	lamp.light_energy = strength
	lamp.shadow_enabled = shadows
	lamp.directional_shadow_max_distance = 12
	lamp.shadow_bias = 0.035
	world.add_child(lamp)

func _run() -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.size = Vector2i(1280,720)
	root.msaa_3d = Viewport.MSAA_4X
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	var atmosphere := Environment.new()
	atmosphere.background_mode = Environment.BG_COLOR
	atmosphere.background_color = Color("414347")
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color = Color("e3e7ff")
	atmosphere.ambient_light_energy = .61
	env.environment = atmosphere
	stage.add_child(env)
	light(stage, Vector3(-37,-34,0), .72, Color("fff9ef"), true)
	light(stage, Vector3(-29,142,0), .78, Color("ffe2bf"))
	var floor_node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200,200)
	floor_node.mesh = plane
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("403e39")
	stone.roughness = 1
	floor_node.material_override = stone
	stage.add_child(floor_node)
	stage.add_child(camera)
	camera.make_current()
	camera.fov = 28
	camera.near = .02
	camera.far = 180
	for key in Models.KEYS:
		if not FileAccess.file_exists(Models.PATH + key + ".glb"):
			failures += 1
			continue
		var actor := models.batch(key,[Transform3D.IDENTITY])
		stage.add_child(actor)
		var box := actor.multimesh.mesh.get_aabb()
		var h := box.size.y
		var centre := Vector3(0,h*.51,0)
		var head := Vector3(0,h*.896,.06) if key!="boar" else Vector3(0,.575,.74)
		if key=="boar":
			centre.z=.15
		for v in [["front",0.,2.33],["side",PI/2,2.33],["back",PI,2.33],
				["near",.39,.65],["medium",.67,2.65],["far",.73,7.]]:
			var target := head if v[0]=="near" else centre
			var angle := float(v[1])
			var distance := h*float(v[2])
			if key=="boar":
				distance *= 2.45 if v[0]=="near" else 1.20
			camera.position = target + Vector3(sin(angle),.094 if v[0]!="far" else .42,cos(angle))*distance
			camera.look_at(target)
			await process_frame
			await RenderingServer.frame_post_draw
			var capture := root.get_texture().get_image()
			var name := str(key)+"-"+str(v[0])
			if capture.is_empty() or capture.save_png(output.path_join(name+".png")) != OK:
				failures += 1
			print("FRAME ",name," visible primitives=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		actor.free()
	print("STUDIO failures=",failures)
	quit(failures)
