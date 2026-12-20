extends SceneTree
## Validate the licensed source clips before attempting retargeting.
const CLIPS := ["Idle_relaxed", "Walk_forwards", "Run_jog_forwards", "Walk_carrying", "Idle_crouching", "Action_sit_down", "Idle_sitting", "Action_stand_up_from_sitting", "Action_pick_up_from_a_table"]
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	for clip in CLIPS:
		var state := GLTFState.new()
		var document := GLTFDocument.new()
		var error := document.append_from_file("res://assets/animations/kinemiq/" + clip + ".glb", state)
		if error != OK:
			failures += 1
			print("FAIL glTF parse ", clip, " error=", error)
			continue
		var root_node := document.generate_scene(state)
		if root_node == null:
			failures += 1
			print("FAIL scene generation ", clip)
			continue
		var players := root_node.find_children("*", "AnimationPlayer", true, false)
		if players.size() != 1:
			failures += 1
			print("FAIL animation player ", clip, " count=", players.size())
		else:
			var player: AnimationPlayer = players[0]
			var names := player.get_animation_list()
			if names.size() == 0:
				failures += 1
				print("FAIL animation missing ", clip)
			else:
				var animation := player.get_animation(names[0])
				if animation.length <= 0 or animation.get_track_count() < 10:
					failures += 1
					print("FAIL empty motion ", clip)
				else:
					print("PASS ", clip, " duration=", animation.length, " tracks=", animation.get_track_count())
		root_node.free()
	print("ANIMATION_ASSETS_RESULT failures=", failures)
	quit(1 if failures else 0)
