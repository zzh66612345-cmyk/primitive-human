extends SceneTree
## Verify the separate anatomical rig imports without altering neutral geometry.
## This does not verify animation, skin deformation, or visual acceptance.
const REFERENCE:="res://assets/studies/v01311/adult_male_corrective_study.glb"
const TRIAL:="res://assets/studies/v01311/adult_male_anatomical_rig_study.glb"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var scenes:Array=[]
	for path in [REFERENCE,TRIAL]:
		var packed:=load(path) as PackedScene
		if packed==null:
			push_error("Cannot load "+path)
			quit(1)
			return
		var node:=packed.instantiate()
		root.add_child(node)
		scenes.append(node)
	var first:MeshInstance3D=scenes[0].find_children("*","MeshInstance3D",true,false)[0]
	var second:MeshInstance3D=scenes[1].find_children("*","MeshInstance3D",true,false)[0]
	var skeleton:Skeleton3D=scenes[1].find_children("*","Skeleton3D",true,false)[0]
	var ok:bool=skeleton.get_bone_count()==43 and first.mesh.get_surface_count()==second.mesh.get_surface_count()
	var differences:=0
	if ok:
		for i in first.mesh.get_surface_count():
			var a:PackedVector3Array=first.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var b:PackedVector3Array=second.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var bag:Dictionary={}
			for v in a:
				var key:=Vector3i((v*100000.0).round())
				bag[key]=bag.get(key,0)+1
			for v in b:
				var key:=Vector3i((v*100000.0).round())
				bag[key]=bag.get(key,0)-1
			for count in bag.values():differences+=absi(count)
			var ma:=first.mesh.surface_get_material(i)
			var mb:=second.mesh.surface_get_material(i)
			ok=ok and ma!=null and mb!=null and ma.resource_name==mb.resource_name
		for side in ["L","R"]:
			for pair in [["thigh_","shin_"],["shin_","foot_"]]:
				var parent:=skeleton.find_bone(pair[0]+side)
				var child:=skeleton.find_bone(pair[1]+side)
				ok=ok and parent>=0 and child>=0 and skeleton.get_bone_parent(child)==parent
	ok=ok and differences==0
	print("V01311_ANATOMICAL_RIG bones=",skeleton.get_bone_count()," surfaces=",second.mesh.get_surface_count()," mismatched_vertices=",differences," result=",ok)
	for node in scenes:node.queue_free()
	await process_frame
	quit(0 if ok else 1)
