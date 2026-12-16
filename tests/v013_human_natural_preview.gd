extends SceneTree
const Human := preload("res://src/people/human_model_natural.gd")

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
			var arrays:Array=actor.mesh.surface_get_arrays(0)
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			var flipped:=0
			for j in range(0,indices.size(),3):
				var ia:=indices[j]
				var ib:=indices[j+1]
				var ic:=indices[j+2]
				var cross_normal:Vector3=(vertices[ib]-vertices[ia]).cross(vertices[ic]-vertices[ia])
				if cross_normal.dot(normals[ia]+normals[ib]+normals[ic])>0.000000001:
					flipped+=1
			if indices.is_empty() or flipped!=0:
				failures+=1
				push_error("FAIL outward winding "+name_id)
			print("HUMAN_WINDING ",name_id," incorrect=",flipped)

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
			# Re-import the exported GLB to catch invalid or non-portable assets.
			var loaded_state:=GLTFState.new()
			var loaded_doc:=GLTFDocument.new()
			if result==OK:
				var imported:=loaded_doc.append_from_file(output.path_join(name_id+".glb"),loaded_state)
				if imported!=OK:
					failures+=1
					push_error("FAIL GLB reimport "+name_id)
				else:
					var imported_node:=loaded_doc.generate_scene(loaded_state)
					if imported_node==null:
						failures+=1
					else:
						if not _has_textured_mesh(imported_node):
							failures+=1
							push_error("FAIL GLB material texture "+name_id)
						imported_node.free()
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
		# Close-up faces and normal gameplay-size comparison, using the same meshes.
		for actor in lineup.get_children():
			actor.rotation.y=0.0
		camera.size=0.47
		var adult:MeshInstance3D=lineup.get_child(1)
		var target_head:=adult.position+Vector3.UP*(adult.mesh.get_aabb().size.y-0.14)
		camera.position=target_head+Vector3(0,0.03,4.0)
		camera.look_at(target_head)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var detail:=root.get_texture().get_image()
		if detail.save_png(output.path_join(sex+"-face.png"))!=OK:
			failures+=1
		camera.size=8.0
		camera.position=Vector3(0,6.0,7.0)
		camera.look_at(Vector3.ZERO)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var strategic:=root.get_texture().get_image()
		if strategic.save_png(output.path_join(sex+"-strategy.png"))!=OK:
			failures+=1
		lineup.queue_free()
		await process_frame
	var file:=FileAccess.open(output.path_join("manifest.json"),FileAccess.WRITE)
	if file==null:
		failures+=1
	else:
		file.store_string(JSON.stringify(manifest,"  "))
		file.close()
	print("HUMAN_MODEL_NATURAL_RESULT failures=",failures)
	quit(failures)

func _has_textured_mesh(node:Node)->bool:
	if node is MeshInstance3D:
		var mesh:Mesh=node.mesh
		if mesh!=null and mesh.get_surface_count()>0:
			var material:=mesh.surface_get_material(0) as StandardMaterial3D
			if material!=null and material.albedo_texture!=null:
				var arrays:=mesh.surface_get_arrays(0)
				var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
				if not uv.is_empty():
					return true
	for child in node.get_children():
		if _has_textured_mesh(child):
			return true
	return false
