extends RefCounted
## First motion library for the isolated natural rig. In-place clips; no root locomotion.
const CLIPS := {"idle":2.4,"walk":1.12,"run":0.72,"crouch":1.4}

static func _angle(bone:String,clip:String,u:float)->Vector3:
	var wave:=sin(TAU*u)
	var side:=1.0 if bone.ends_with("_L") else -1.0
	var swing:=wave*side
	var recovery:=maxf(0.0,-swing)
	if clip=="idle":
		if bone=="chest": return Vector3(1.4*wave,0,0)
		if bone=="head": return Vector3(-0.7*wave,0,0)
		return Vector3.ZERO
	if clip=="crouch":
		var bend:=sin(PI*u)
		if bone.begins_with("thigh_"): return Vector3(42.0*bend,0,0)
		if bone.begins_with("shin_"): return Vector3(-76.0*bend,0,0)
		if bone.begins_with("foot_"): return Vector3(34.0*bend,0,0)
		if bone.begins_with("upper_arm_"): return Vector3(20.0*bend,0,0)
		if bone.begins_with("forearm_"): return Vector3(32.0*bend,0,0)
		if bone=="spine": return Vector3(12.0*bend,0,0)
		return Vector3.ZERO
	var running:=clip=="run"
	if bone.begins_with("thigh_"): return Vector3((42.0 if running else 26.0)*swing,0,0)
	if bone.begins_with("shin_"): return Vector3(-(65.0 if running else 35.0)*recovery,0,0)
	if bone.begins_with("foot_"): return Vector3((12.0 if running else 7.0)*swing,0,0)
	if bone.begins_with("upper_arm_"): return Vector3(-(38.0 if running else 21.0)*swing,0,0)
	if bone.begins_with("forearm_"): return Vector3((48.0 if running else 8.0)+(12.0 if running else 6.0)*recovery,0,0)
	if bone=="spine": return Vector3(7.0 if running else 2.0,0,0)
	if bone=="chest": return Vector3(0,(7.0 if running else 4.0)*wave,0)
	return Vector3.ZERO

static func _rotation(bone:String,clip:String,u:float)->Quaternion:
	return Quaternion.from_euler(_angle(bone,clip,u)*PI/180.0)

static func _pelvis_offset(clip:String,u:float,height:float)->float:
	match clip:
		"crouch": return -height*0.12*sin(PI*u)
		"walk": return height*0.012*(1.0-cos(TAU*2.0*u))
		"run": return height*0.024*(1.0-cos(TAU*2.0*u))
		_: return 0.0

static func attach(actor:Node3D)->AnimationPlayer:
	var sk:Skeleton3D=actor.get_node("Skeleton3D")
	var height:float=actor.get_node("Body").mesh.get_aabb().size.y
	var player:=AnimationPlayer.new()
	player.name="MotionPlayer"
	actor.add_child(player)
	player.root_node=NodePath("..")
	var lib:=AnimationLibrary.new()
	for clip:String in CLIPS:
		var animation:=Animation.new()
		animation.length=CLIPS[clip]
		animation.loop_mode=Animation.LOOP_NONE if clip=="crouch" else Animation.LOOP_LINEAR
		for bone_index in sk.get_bone_count():
			var bone:=sk.get_bone_name(bone_index)
			var track:=animation.add_track(Animation.TYPE_ROTATION_3D)
			animation.track_set_path(track,NodePath("Skeleton3D:"+bone))
			for i in range(25):
				var u:=float(i)/24.0
				animation.rotation_track_insert_key(track,animation.length*u,_rotation(bone,clip,u))
		var pos_track:=animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(pos_track,NodePath("Skeleton3D:pelvis"))
		var rest:=sk.get_bone_rest(sk.find_bone("pelvis")).origin
		for i in range(25):
			var u:=float(i)/24.0
			animation.position_track_insert_key(pos_track,animation.length*u,rest+Vector3.UP*_pelvis_offset(clip,u,height))
		lib.add_animation(clip,animation)
	player.add_animation_library("",lib)
	return player
