extends RefCounted
## Isolated adult-male animation study. Not wired into the production camp.
## The caller owns the returned AnimationTree and controls its process mode.
static func create(player:AnimationPlayer)->AnimationTree:
	# The imported GLB clips do not carry loop metadata. Duplicate them so
	# setting loop mode cannot mutate the shared imported resources.
	var library:AnimationLibrary=player.get_animation_library("").duplicate(true)
	player.remove_animation_library("")
	player.add_animation_library("",library)
	for clip in ["idle_study","walk_study"]:
		var animation:Animation=library.get_animation(clip).duplicate(true)
		animation.loop_mode=Animation.LOOP_LINEAR
		library.remove_animation(clip)
		library.add_animation(clip,animation)
	var tree:=AnimationTree.new()
	tree.name="AnimationStudyTree"
	player.get_parent().add_child(tree)
	tree.anim_player=tree.get_path_to(player)
	var machine:=AnimationNodeStateMachine.new()
	var idle:=AnimationNodeAnimation.new()
	idle.animation="idle_study"
	var walk:=AnimationNodeAnimation.new()
	walk.animation="walk_study"
	machine.add_node("idle",idle,Vector2(120,100))
	machine.add_node("walk",walk,Vector2(350,100))
	var to_walk:=AnimationNodeStateMachineTransition.new()
	to_walk.xfade_time=0.20
	machine.add_transition("idle","walk",to_walk)
	var to_idle:=AnimationNodeStateMachineTransition.new()
	to_idle.xfade_time=0.20
	machine.add_transition("walk","idle",to_idle)
	tree.tree_root=machine
	tree.active=true
	return tree
