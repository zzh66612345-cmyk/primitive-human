extends SceneTree
const Person:=preload("res://src/people/camp_person.gd")
const LIBRARY:="res://assets/animations/kinemiq/retarget_prototype.tres"
var fails:=0
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var library:AnimationLibrary=load(LIBRARY)
	if library==null:push_error("Missing experimental library");quit(1);return
	for sex in ["male","female"]:
		for stage in ["youth","adult","elder"]:
			var body:=Person.create(sex,stage)
			root.add_child(body)
			var skeleton:Skeleton3D=body.get_node("CampSkeleton")
			var player:=AnimationPlayer.new()
			body.add_child(player)
			player.add_animation_library("study",library)
			for clip in library.get_animation_list():
				var animation:=library.get_animation(clip)
				if animation.get_track_count()!=17:
					fails+=1
					print("FAIL track count ",clip)
					continue
				for t in animation.get_track_count():
					var bone:=str(animation.track_get_path(t)).get_slice(":",1)
					if skeleton.find_bone(bone)<0:fails+=1;print("FAIL missing bone ",bone)
				player.play("study/"+clip)
				player.seek(animation.length*0.35,true)
				for bone in ["pelvis","thigh_L","shin_L","upper_arm_L"]:
					var q:=skeleton.get_bone_pose_rotation(skeleton.find_bone(bone))
					if not q.is_finite() or absf(q.length()-1.0)>0.01:fails+=1;print("FAIL rotation ",clip," ",bone)
			print("CHECKED ",sex,"/",stage," clips=",library.get_animation_list().size())
			body.free()
	print("RETARGET_LIBRARY_RESULT failures=",fails," visual_acceptance=not_evaluated")
	quit(1 if fails else 0)
