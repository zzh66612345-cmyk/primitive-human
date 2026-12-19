extends SceneTree
## Functional import check; does not certify gait, clipping, or visuals.
const PATH:="res://assets/studies/v01311/adult_male_ik_walk_study.glb"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var path:=OS.get_environment("V01311_STUDY_PATH")
	if path.is_empty():path=PATH
	var packed:=load(path) as PackedScene
	if packed==null:quit(1);return
	var scene:=packed.instantiate()
	root.add_child(scene)
	var ps:=scene.find_children("*","AnimationPlayer",true,false)
	var ss:=scene.find_children("*","Skeleton3D",true,false)
	if ps.size()!=1 or ss.size()!=1:quit(2);return
	var player:AnimationPlayer=ps[0]
	var ske:Skeleton3D=ss[0]
	if not player.has_animation("walk_ik_study") or ske.get_bone_count()!=43:quit(3);return
	player.play("walk_ik_study")
	var foot:=ske.find_bone("foot_L")
	if foot<0:quit(4);return
	player.seek(0.0,true)
	ske.force_update_all_bone_transforms()
	var first:=ske.get_bone_global_pose(foot).origin
	player.seek(0.5,true)
	ske.force_update_all_bone_transforms()
	var middle:=ske.get_bone_global_pose(foot).origin
	player.seek(player.get_animation("walk_ik_study").length,true)
	ske.force_update_all_bone_transforms()
	var last:=ske.get_bone_global_pose(foot).origin
	var displacement:=first.distance_to(middle)
	var loop_gap:=first.distance_to(last)
	print("IK_ANIMATION_LENGTH ",player.get_animation("walk_ik_study").length," first=",first," last=",last)
	var ok:=displacement>0.10 and loop_gap<0.002
	print("V01311_IK_WALK_IMPORT bones=",ske.get_bone_count()," midpoint_displacement_m=",displacement," loop_gap_m=",loop_gap," result=",ok)
	scene.queue_free()
	await process_frame
	quit(0 if ok else 1)
