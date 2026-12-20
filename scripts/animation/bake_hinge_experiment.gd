extends SceneTree
## Experimental offline retarget. In-place rotations only; not production ready.
## Inputs are CC0 KinemIQ clips and the reference mannequin's actual bind pose.
const BASE := "res://assets/animations/kinemiq/"
const CLIPS := ["Idle_relaxed", "Walk_forwards", "Run_jog_forwards", "Walk_carrying", "Idle_crouching", "Action_sit_down", "Idle_sitting", "Action_stand_up_from_sitting", "Action_pick_up_from_a_table"]
# [target bone, source bone, parent entry index]. Intermediate source spine
# and clavicle rotations are included by computing global pose deltas.
const MAP := [
	["pelvis", "pelvis", -1], ["spine", "spine_01", 0], ["chest", "spine_03", 1],
	["neck", "neck_01", 2], ["head", "Head", 3],
	["thigh_L", "thigh_l", 0], ["shin_L", "calf_l", 5], ["foot_L", "foot_l", 6],
	["upper_arm_L", "upperarm_l", 2], ["forearm_L", "lowerarm_l", 8], ["hand_L", "hand_l", 9],
	["thigh_R", "thigh_r", 0], ["shin_R", "calf_r", 11], ["foot_R", "foot_r", 12],
	["upper_arm_R", "upperarm_r", 2], ["forearm_R", "lowerarm_r", 14], ["hand_R", "hand_r", 15],
]
func _initialize() -> void:
	call_deferred("_run")
func _load_scene(path:String) -> Node:
	var document:=GLTFDocument.new()
	var state:=GLTFState.new()
	var err:=document.append_from_file(path,state)
	if err!=OK:
		push_error("Unable to read source animation: "+path)
		return null
	var scene:=document.generate_scene(state)
	if scene!=null:root.add_child(scene)
	return scene
func _run() -> void:
	var reference:=_load_scene(BASE+"KinemIQ_Mannequin.glb")
	if reference==null:quit(1);return
	var skeletons:=reference.find_children("*","Skeleton3D",true,false)
	if skeletons.size()!=1:push_error("Expected one reference skeleton");quit(1);return
	var skeleton:Skeleton3D=skeletons[0]
	var rests:Array[Quaternion]=[]
	for entry in MAP:
		var idx:=skeleton.find_bone(entry[1])
		if idx<0:push_error("Missing reference bone "+entry[1]);quit(1);return
		rests.append((skeleton.global_basis*skeleton.get_bone_global_rest(idx).basis).orthonormalized().get_rotation_quaternion())
	var library:=AnimationLibrary.new()
	var align:=Quaternion.IDENTITY
	for clip in CLIPS:
		var source:=_load_scene(BASE+clip+".glb")
		if source==null:quit(1);return
		var players:=source.find_children("*","AnimationPlayer",true,false)
		if players.size()!=1:push_error("Expected one animation player "+clip);quit(1);return
		var player:AnimationPlayer=players[0]
		var names:=player.get_animation_list()
		if names.size()!=1:push_error("Expected one clip "+clip);quit(1);return
		var original:=player.get_animation(names[0])
		var nodes:Array[Node3D]=[]
		for entry in MAP:
			var found:=source.find_children(entry[1],"Node3D",true,false)
			if found.size()!=1:push_error("Missing source node "+entry[1]);quit(1);return
			nodes.append(found[0])
		var animation:=Animation.new()
		animation.length=original.length
		animation.loop_mode=Animation.LOOP_LINEAR if clip.begins_with("Idle_") or clip.begins_with("Walk_") or clip.begins_with("Run_") else Animation.LOOP_NONE
		for entry in MAP:
			var track:=animation.add_track(Animation.TYPE_ROTATION_3D)
			animation.track_set_path(track,NodePath("CampSkeleton:"+entry[0]))
		player.play(names[0])
		var sample_count:=ceili(original.length*30.0)
		for frame in sample_count+1:
			var t:=minf(float(frame)/30.0,original.length)
			player.seek(t,true)
			var global_deltas:Array[Quaternion]=[]
			for i in MAP.size():
				var animated:=nodes[i].global_basis.orthonormalized().get_rotation_quaternion()
				var global_delta:Quaternion=(align*animated*rests[i].inverse()*align.inverse()).normalized()
				global_deltas.append(global_delta)
				var parent:int=MAP[i][2]
				var local:Quaternion=global_delta if parent<0 else (global_deltas[parent].inverse()*global_delta).normalized()
				if i in [5,6,7,11,12,13]:
					var pitch:=local.get_euler().x
					if i in [6,12]:pitch=clampf(pitch,0.0,deg_to_rad(110.0))
					local=Quaternion(Vector3.RIGHT,pitch)
				animation.rotation_track_insert_key(i,t,local)
		library.add_animation(clip,animation)
		print("BAKED ",clip," seconds=",animation.length," samples=",sample_count+1)
		source.free()
	var output:="res://assets/animations/kinemiq/retarget_hinge_experiment.tres"
	var error:=ResourceSaver.save(library,output)
	reference.free()
	if error!=OK:push_error("Could not save prototype "+str(error));quit(1);return
	print("RETARGET_BAKE_OK prototype_only=true")
	quit(0)
