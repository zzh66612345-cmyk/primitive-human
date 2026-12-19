extends SceneTree
## Functional import check only; it does not certify visual quality.
const PATH:="res://assets/studies/v01311/adult_male_animation_study.glb"
const StudyState=preload("res://src/people/animation/study_state_machine.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(ok:bool,message:String)->void:
	print("PASS " if ok else "FAIL ",message)
	if not ok:failures+=1
func _run()->void:
	var study_path:=OS.get_environment("V01311_STUDY_PATH")
	if study_path.is_empty():study_path=PATH
	var packed:=load(study_path) as PackedScene
	if packed==null:
		push_error("Study GLB is not imported")
		quit(1)
		return
	var scene:=packed.instantiate()
	root.add_child(scene)
	var players:=scene.find_children("*","AnimationPlayer",true,false)
	var skeletons:=scene.find_children("*","Skeleton3D",true,false)
	var meshes:=scene.find_children("*","MeshInstance3D",true,false)
	check(players.size()==1 and skeletons.size()==1 and meshes.size()==1,"one player, skeleton and skinned mesh")
	if players.size()==1 and skeletons.size()==1:
		var player:AnimationPlayer=players[0]
		var skeleton:Skeleton3D=skeletons[0]
		check(skeleton.get_bone_count()==39,"reference skeleton preserved")
		for clip in ["idle_study","walk_study"]:
			check(player.has_animation(clip),"imported "+clip)
		if player.has_animation("walk_study"):
			player.play("walk_study")
			player.seek(0.0,true)
			var bone:=skeleton.find_bone("thigh_L")
			check(bone>=0,"walk thigh bone exists")
			if bone>=0:
				var first:=skeleton.get_bone_pose_rotation(bone)
				player.seek(0.5,true)
				var middle:=skeleton.get_bone_pose_rotation(bone)
				check(absf(first.dot(middle))<0.999,"walk animation changes actual thigh pose")
				var length:=player.get_animation("walk_study").length
				player.seek(length,true)
				var last:=skeleton.get_bone_pose_rotation(bone)
				check(absf(first.dot(last))>0.999,"walk first and last poses match")
		if OS.get_environment("V01311_EXPECT_CORRECTIVE")=="1" and meshes.size()==1:
			var mesh:MeshInstance3D=meshes[0]
			check(mesh.get_blend_shape_count()==1,"corrective shape imported")
			if mesh.get_blend_shape_count()==1 and player.has_animation("walk_study"):
				check(mesh.mesh.get_blend_shape_name(0)=="skirt_back_left_walk_corrective","corrective shape name")
				player.play("walk_study")
				player.seek(1.0/24.0,true)
				check(absf(mesh.get_blend_shape_value(0))<0.01,"corrective inactive at start")
				player.seek(14.0/24.0,true)
				check(mesh.get_blend_shape_value(0)>0.95,"corrective active during contact")
				player.seek(18.0/24.0,true)
				check(absf(mesh.get_blend_shape_value(0))<0.01,"corrective fades out")
		if player.has_animation("idle_study") and player.has_animation("walk_study"):
			var tree:=StudyState.create(player)
			tree.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			var playback:AnimationNodeStateMachinePlayback=tree.get("parameters/playback")
			playback.start("idle")
			tree.advance(0.05)
			check(playback.get_current_node()=="idle","state machine starts in idle")
			playback.travel("walk")
			tree.advance(0.3)
			check(playback.get_current_node()=="walk","state machine transitions to walk")
			check(player.get_animation("walk_study").loop_mode==Animation.LOOP_LINEAR,"walk loops in state machine")
			check(player.get_animation("idle_study").loop_mode==Animation.LOOP_LINEAR,"idle loops in state machine")
			playback.travel("idle")
			tree.advance(0.3)
			check(playback.get_current_node()=="idle","state machine returns to idle")
			tree.queue_free()
	print("V01311_STUDY_IMPORT_RESULT failures=",failures)
	scene.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
