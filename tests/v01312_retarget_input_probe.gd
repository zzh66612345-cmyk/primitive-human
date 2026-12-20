extends SceneTree
func _initialize(): call_deferred("run")
func load_scene(path:String)->Node:
	var d:=GLTFDocument.new()
	var s:=GLTFState.new()
	var e:=d.append_from_file(path,s)
	if e!=OK: print("LOAD_FAILED ",path," ",e);return null
	var n:=d.generate_scene(s)
	root.add_child(n)
	return n
func run():
	var mannequin:=load_scene("res://assets/animations/kinemiq/KinemIQ_Mannequin.glb")
	var walk:=load_scene("res://assets/animations/kinemiq/Walk_forwards.glb")
	var skeletons:=mannequin.find_children("*","Skeleton3D",true,false)
	var players:=walk.find_children("*","AnimationPlayer",true,false)
	print("MANNEQUIN_SKELETONS ",skeletons.size()," PLAYERS ",players.size())
	if skeletons.size()!=1 or players.size()!=1:quit(1);return
	var s:Skeleton3D=skeletons[0]
	var player:AnimationPlayer=players[0]
	print("SOURCE_BONES ",s.get_bone_count()," ANIMATIONS ",player.get_animation_list())
	for name in ["pelvis","spine_01","spine_03","thigh_l","calf_l","foot_l","upperarm_l","lowerarm_l","hand_l"]:
		var i:=s.find_bone(name)
		var nodes:=walk.find_children(name,"Node3D",true,false)
		print("MAP ",name," bone=",i," nodes=",nodes.size())
		if i<0 or nodes.size()!=1:quit(2);return
	var name:String=player.get_animation_list()[0]
	player.play(name)
	player.seek(0.4,true)
	var node:Node3D=walk.find_children("thigh_l","Node3D",true,false)[0]
	print("SAMPLE_THIGH_ORIENTATION ",node.global_basis.get_rotation_quaternion())
	print("REFERENCE_THIGH_ORIENTATION ",(s.global_basis*s.get_bone_global_rest(s.find_bone("thigh_l")).basis).get_rotation_quaternion())
	print("SOURCE_ROOT ",walk.global_basis.get_rotation_quaternion()," REFERENCE_ROOT ",s.global_basis.get_rotation_quaternion())
	print("RETARGET_INPUT_PROBE_OK")
	mannequin.queue_free();walk.queue_free()
	quit(0)
