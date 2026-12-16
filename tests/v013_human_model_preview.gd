extends SceneTree
const Human := preload("res://src/people/human_model_a.gd")

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var output:=OS.get_environment("PEOPLE_CAPTURE")
	if output.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var scene:=Node3D.new()
	root.add_child(scene)
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("#b5a79a")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color("#f0e6db")
	environment.environment.ambient_light_energy=0.48
	scene.add_child(environment)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-45,-30,0)
	sun.light_energy=0.72
	sun.shadow_enabled=true
	scene.add_child(sun)
	var floor_node:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(40,40)
	floor_node.mesh=plane
	var floor_material:=StandardMaterial3D.new()
	floor_material.albedo_color=Color("#716657")
	floor_material.roughness=1.0
	floor_node.material_override=floor_material
	scene.add_child(floor_node)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	scene.add_child(camera)
	camera.make_current()
	var failures:=0
	var manifest:Array=[]
	for sex in Human.SEXES:
		var lineup:=Node3D.new()
		scene.add_child(lineup)
		for index in Human.STAGES.size():
			var stage:String=Human.STAGES[index]
			var actor:=Human.build(sex,stage)
			lineup.add_child(actor)
			var bounds:=actor.mesh.get_aabb()
			var name_id:String=sex+"_"+stage
			var faces:=int(actor.mesh.get_faces().size()/3)
			var expected:float=Human.HEIGHTS[sex][index]
			if absf(bounds.size.y-expected)>expected*0.12 or absf(bounds.position.y)>0.025 or faces<100:
				failures+=1
				push_error("FAIL human geometry "+name_id)
			var doc:=GLTFDocument.new()
			var state:=GLTFState.new()
			var result:=doc.append_from_scene(actor,state)
			if result==OK:
				result=doc.write_to_filesystem(state,output.path_join(name_id+".glb"))
			if result!=OK or not FileAccess.file_exists(output.path_join(name_id+".glb")):
				failures+=1
				push_error("FAIL human GLB export "+name_id)
			manifest.append({"model":name_id,"height_m":bounds.size.y,"triangles":faces,"export_error":result})
			print("HUMAN_MODEL ",name_id," height=",bounds.size.y," faces=",faces," export=",result)
			actor.position.x=float(index-1)*0.91
		var target:=Vector3(0,0.88,0)
		camera.size=1.96
		for angle in [0.0,45.0,90.0,180.0]:
			var theta:=deg_to_rad(float(angle))
			camera.position=target+Vector3(sin(theta)*5.0,0.15,cos(theta)*5.0)
			# Side/back poses are arranged across the camera, not overlapping.
			lineup.rotation.y=-theta
			camera.position=target+Vector3(0,0.15,5.0)
			# Keep spacing along screen X and rotate characters individually.
			lineup.rotation.y=0.0
			for actor in lineup.get_children():
				actor.rotation.y=theta
			camera.look_at(target)
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var img:=root.get_texture().get_image()
			if img==null or img.is_empty() or img.save_png(output.path_join("%s-%03d.png"%[sex,int(angle)]))!=OK:
				failures+=1
		lineup.queue_free()
		await process_frame
	var file:=FileAccess.open(output.path_join("manifest.json"),FileAccess.WRITE)
	if file==null:
		failures+=1
	else:
		file.store_string(JSON.stringify(manifest,"  "))
		file.close()
	print("HUMAN_MODEL_A_RESULT failures=",failures)
	quit(failures)
