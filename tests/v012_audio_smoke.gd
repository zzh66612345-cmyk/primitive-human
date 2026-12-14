extends SceneTree
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	var audio: Node=load("res://src/ui/services/audio.gd").new()
	root.add_child(audio)
	await process_frame
	audio.start_world_audio()
	if audio._music.stream==null or audio._music.stream.get_length()<239.0 or not audio._music.stream.loop or audio._ambience.size()!=3:
		push_error("Missing original score or ambience")
		quit(1)
		return
	audio.update_world_audio(2,15.0)
	audio.suspend_world_audio(true)
	if not audio._music.stream_paused:
		quit(2)
		return
	audio.suspend_world_audio(false)
	audio.stop_world_audio()
	if audio._music.playing or not audio._ambience.is_empty():
		quit(3)
		return
	print("V012_AUDIO_RESULT failures=0")
	quit(0)
