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
	# Exercise the exact runtime MultiMesh material, not just static specimens.
	specimen.visible=false
	var motion_node:=MultiMeshInstance3D.new()
	scene.add_child(motion_node)
	for kind in Eco.ANIMALS:
		var mesh: ArrayMesh=Eco._model(kind,1)
		var bundle:=MultiMesh.new()
		bundle.transform_format=MultiMesh.TRANSFORM_3D
		bundle.use_colors=true
		bundle.use_custom_data=true
		bundle.mesh=mesh
		bundle.instance_count=1
		bundle.set_instance_transform(0,Transform3D.IDENTITY)
		bundle.set_instance_color(0,Color.WHITE)
		bundle.set_instance_custom_data(0,Color(0.0,0.8,0.0,1.0))
		motion_node.multimesh=bundle
		motion_node.position=Vector3.UP*(0.4 if kind=="fish" else 0.0)
		var mat: ShaderMaterial=Eco._animal_material(kind)
		motion_node.material_override=mat
		var bounds:=mesh.get_aabb()
		var centre:=bounds.get_center()+motion_node.position
		var size:=maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
		camera.size=size*1.62
		camera.position=centre+Vector3(3.0,0.8,1.0).normalized()*maxf(2.0,size*3.0)
		camera.look_at(centre)
		motion_node.visible=false
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var background: Image=root.get_texture().get_image()
		motion_node.visible=true
		var first: PackedByteArray
		for pose in 2:
			mat.set_shader_parameter("preview_clock",0.0 if pose==0 else 0.17)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img: Image=root.get_texture().get_image()
			if img==null or img.is_empty() or img.save_png(output.path_join("%s-motion-%d.png"%[kind,pose]))!=OK:
				failures+=1
				continue
			var foreground:=0
			var black:=0
			for y in range(0,img.get_height(),3):
				for x in range(0,img.get_width(),3):
					var pixel:=img.get_pixel(x,y)
					var bg:=background.get_pixel(x,y)
					if absf(pixel.r-bg.r)+absf(pixel.g-bg.g)+absf(pixel.b-bg.b)>0.13:
						foreground+=1
						if maxf(pixel.r,maxf(pixel.g,pixel.b))<0.09:
							black+=1
			if foreground<30 or black>foreground*0.35:
				failures+=1
				push_error("FAIL missing or black animated animal "+kind)
			print("V0126_MOTION_COLOR ",kind," foreground=",foreground," black=",black)
			if pose==0:
				first=img.get_data()
			elif first==img.get_data():
				failures+=1
				push_error("FAIL motion did not change rendered pose "+kind)
		print("V0126_MOTION_CAPTURE ",kind)
	print("V0126_SPECIES_RENDER failures=",failures)
	quit(failures)
