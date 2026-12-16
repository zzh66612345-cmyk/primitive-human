extends SceneTree

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var path:=OS.get_environment("ART_LAB_OUTPUT").path_join("toolchain-test.glb")
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(path,state)!=OK:
		push_error("FAIL GLB import")
		quit(1)
		return
	var scene:=doc.generate_scene(state)
	if scene==null:
		quit(2)
		return
	root.add_child(scene)
	var meshes:=scene.find_children("*","MeshInstance3D",true,false)
	var skeletons:=scene.find_children("*","Skeleton3D",true,false)
	var players:=scene.find_children("*","AnimationPlayer",true,false)
	if meshes.is_empty() or skeletons.is_empty() or players.is_empty():
		push_error("FAIL imported mesh skeleton or animation absent")
		quit(3)
		return
	print("ART_LAB_GODOT_PASS meshes=",meshes.size()," skeletons=",skeletons.size()," animation_players=",players.size())
	scene.queue_free()
	await process_frame
	quit(0)
