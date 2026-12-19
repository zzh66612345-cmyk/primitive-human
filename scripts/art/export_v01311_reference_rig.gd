extends SceneTree
## Export the existing adult male and its current runtime skin as a Blender reference.
## This does not replace the game model or imply animation acceptance.
const Person = preload("res://src/people/camp_person.gd")
func _initialize()->void:
	var output:=OS.get_environment("V01311_REFERENCE_GLTF")
	if output.is_empty():
		push_error("Set V01311_REFERENCE_GLTF to an output path")
		quit(2)
		return
	var container:=Node3D.new()
	container.name="AdultMale"
	var body:=Person.create("male","adult")
	if body==null:
		push_error("Could not load existing adult male")
		quit(3)
		return
	container.add_child(body)
	body.owner=container
	body.get_node("CampSkeleton").owner=container
	var state:=GLTFState.new()
	var document:=GLTFDocument.new()
	var result:=document.append_from_scene(container,state)
	if result==OK:result=document.write_to_filesystem(state,output)
	print("V01311_REFERENCE_EXPORT error=",result," bones=",body.get_node("CampSkeleton").get_bone_count())
	container.free()
	quit(result)
