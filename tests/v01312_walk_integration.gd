extends SceneTree
const Person:=preload("res://src/people/camp_person.gd")
const Motion:=preload("res://src/people/cc0_motion.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func _run()->void:
	for sex in ["male","female"]:
		for stage in ["youth","adult","elder"]:
			var body:=Person.create(sex,stage)
			root.add_child(body)
			var skeleton:Skeleton3D=body.get_node("CampSkeleton")
			var player:=Motion.attach(body)
			Person.pose(skeleton,1.1,1.0,0.0,stage,0.0)
			var before:=skeleton.get_bone_pose_rotation(5)
			Motion.apply_walk(skeleton,player,1.1,1.0,false)
			var after:=skeleton.get_bone_pose_rotation(5)
			var changed:=absf(before.dot(after))<0.99999
			if not changed:failures+=1
			print("PASS " if changed else "FAIL ",sex,"/",stage," imported walk applied")
			var prior:=skeleton.get_bone_pose_rotation(5)
			Motion.apply_run(skeleton,player,1.1,1.0)
			var running:=skeleton.get_bone_pose_rotation(5)
			var run_distinct:=absf(prior.dot(running))<0.99999
			if not run_distinct:failures+=1
			print("PASS " if run_distinct else "FAIL ",sex,"/",stage," run clip distinct")
			Motion.apply_walk(skeleton,player,1.1,1.0,true)
			var carry:=skeleton.get_bone_pose_rotation(5)
			var distinct:=absf(prior.dot(carry))<0.99999
			if not distinct:failures+=1
			print("PASS " if distinct else "FAIL ",sex,"/",stage," carry leg clip distinct")
			body.free()
	print("CC0_WALK_INTEGRATION_RESULT failures=",failures," visual_acceptance=not_evaluated")
	quit(1 if failures else 0)
