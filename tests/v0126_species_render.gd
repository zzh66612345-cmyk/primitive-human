extends SceneTree
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var Eco: GDScript=load("res://src/map/ecosystem.gd")
	if Eco==null or not Eco.can_instantiate():
		push_error("FAIL ecology script did not load")
		quit(1)
		return
	var output:=OS.get_environment("PRIMITIVE_MAP_CAPTURE")
	if output.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size=Vector2i(960,540)
	var scene:=Node3D.new()
	root.add_child(scene)
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("#75877e")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("#e4e9f0")
	env.environment.ambient_light_energy=0.70
	scene.add_child(env)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-45,-35,0)
	sun.light_energy=0.95
	scene.add_child(sun)
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	material.roughness=0.92
	var floor_mat:=StandardMaterial3D.new()
	floor_mat.albedo_color=Color("#677053")
	floor_mat.roughness=0.98
	var floor_node:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(40,40)
	floor_node.mesh=plane
	floor_node.material_override=floor_mat
	scene.add_child(floor_node)
	var specimen:=MeshInstance3D.new()
	specimen.material_override=material
	scene.add_child(specimen)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	scene.add_child(camera)
	camera.make_current()
	for kind in Eco.SPECIES:
		for phase in ([0,1,2,3] if kind not in Eco.ANIMALS else [1]):
			specimen.mesh=Eco._model(kind,phase)
			var bounds: AABB=specimen.mesh.get_aabb()
			var centre:=bounds.get_center()
			specimen.position=Vector3.UP*(0.40 if kind=="fish" else 0.0)
			centre+=specimen.position
			var size:=maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
			camera.size=size*1.52
			for shot in 2:
				var eye:=Vector3(3.0,1.35,2.1) if shot==0 else Vector3(-3.0,0.80,-0.8)
				camera.position=centre+eye.normalized()*maxf(2.0,size*3.0)
				camera.look_at(centre)
				for i in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				var img:=root.get_texture().get_image()
				if img==null or img.is_empty() or img.save_png(output.path_join("%s-%d-%d.png"%[kind,phase,shot]))!=OK:
					failures+=1
	print("V0126_SPECIES_RENDER failures=",failures)
	quit(failures)
