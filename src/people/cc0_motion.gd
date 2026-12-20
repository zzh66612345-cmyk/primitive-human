extends RefCounted
## Experimental motion integration; the release build must pass visual and
## regression checks before this replaces the previously shipped gait.
const LIBRARY:AnimationLibrary=preload("res://assets/animations/kinemiq/retarget_hinge_experiment.tres")
const BONES:=17
static func attach(body:Node3D)->AnimationPlayer:
	var player:=AnimationPlayer.new()
	player.name="CC0MotionPlayer"
	body.add_child(player)
	player.add_animation_library("cc0",LIBRARY)
	return player
static func apply_walk(skeleton:Skeleton3D,player:AnimationPlayer,phase:float,weight:float,carrying:bool)->void:
	var clip:="Walk_carrying" if carrying else "Walk_forwards"
	var anim:Animation=LIBRARY.get_animation(clip)
	_apply_clip(skeleton,player,clip,fposmod(phase,TAU)/TAU*anim.length,weight)
static func apply_run(skeleton:Skeleton3D,player:AnimationPlayer,phase:float,weight:float)->void:
	var clip:="Run_jog_forwards"
	var anim:Animation=LIBRARY.get_animation(clip)
	_apply_clip(skeleton,player,clip,fposmod(phase,TAU)/TAU*anim.length,weight)
static func apply_idle(skeleton:Skeleton3D,player:AnimationPlayer,clock:float,weight:float)->void:
	var clip:="Idle_relaxed"
	var anim:Animation=LIBRARY.get_animation(clip)
	_apply_clip(skeleton,player,clip,fposmod(clock,anim.length),weight)
static func apply_seat(skeleton:Skeleton3D,player:AnimationPlayer,sit:float,rising:bool)->void:
	var clip:="Action_stand_up_from_sitting" if rising else "Action_sit_down"
	var anim:Animation=LIBRARY.get_animation(clip)
	var fraction:=1.0-clampf(sit,0.0,1.0) if rising else clampf(sit,0.0,1.0)
	_apply_clip(skeleton,player,clip,fraction*anim.length,smoothstep(0.0,0.3,sit))
static func _apply_clip(skeleton:Skeleton3D,player:AnimationPlayer,clip:String,time:float,weight:float)->void:
	var blend:=smoothstep(0.0,1.0,clampf(weight,0.0,1.0))
	if blend<=0.001:return
	var prior:Array[Quaternion]=[]
	for i in BONES:prior.append(skeleton.get_bone_pose_rotation(i))
	player.play("cc0/"+clip)
	player.pause()
	player.seek(time,true)
	var seat_clip:=clip in ["Action_sit_down","Action_stand_up_from_sitting"]
	for i in BONES:
		# Keep the existing relaxed arm pose until the source seat motion
		# is properly adapted to this character and seat.
		var preserve_seat_arm:=seat_clip and i in [8,9,10,14,15,16]
		var preserve_carry_upper:=clip=="Walk_carrying" and i not in [5,6,7,11,12,13]
		var influence:=0.0 if preserve_seat_arm or preserve_carry_upper else blend
		skeleton.set_bone_pose_rotation(i,prior[i].slerp(skeleton.get_bone_pose_rotation(i),influence).normalized())
	# Reuse the existing simple hem guides and sole correction; no cloth physics.
	var left:=skeleton.get_bone_pose_rotation(5).get_euler().x
	var right:=skeleton.get_bone_pose_rotation(11).get_euler().x
	var front:=minf(left,right)-deg_to_rad(8.0)*blend
	var rear:=maxf(maxf(left,right),deg_to_rad(-25.0))+deg_to_rad(8.0)*blend
	for side in 2:
		skeleton.set_bone_pose_rotation(17+side*2,Quaternion(Vector3.RIGHT,front))
		skeleton.set_bone_pose_rotation(18+side*2,Quaternion(Vector3.RIGHT,rear))
	skeleton.force_update_all_bone_transforms()
	var transforms:Dictionary={}
	for bone in [6,7,12,13]:transforms[bone]=skeleton.get_bone_global_pose(bone)*skeleton.get_bone_global_rest(bone).affine_inverse()
	var low:=INF
	for sample in skeleton.get_meta("soles",[]):
		var w:Vector4=sample.w
		var p:Vector3=sample.p
		var posed:Vector3=(transforms[int(w.x)]*p)*w.z+(transforms[int(w.y)]*p)*w.w
		low=minf(low,posed.y)
	if low<INF:
		var pelvis:=skeleton.get_bone_pose_position(0)
		var limit:=skeleton.get_bone_rest(0).origin.y*0.60
		pelvis.y+=clampf(float(skeleton.get_meta("sole_y",0.0))-low,-limit,limit)
		skeleton.set_bone_pose_position(0,pelvis)
