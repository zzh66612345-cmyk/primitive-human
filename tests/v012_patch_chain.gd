extends SceneTree
const Protocol := preload("res://src/update/protocol.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0]
	var base := args[2] if args.size() > 2 else "V0.12"
	var first_version := base+".1"
	var second_version := base+".2"
	var updater: Node = root.get_node("Updates")
	updater._public_key = FileAccess.get_file_as_string(dir.path_join("public.pem"))
	var patch1 := FileAccess.get_file_as_string(dir.path_join("feed1.json"))
	var patch2 := FileAccess.get_file_as_string(dir.path_join("feed2.json"))
	var first := Protocol.decode(patch1, updater._public_key)
	var second := Protocol.decode(patch2, updater._public_key)
	if first.size() != 1 or second.size() != 2:
		quit(3)
		return
	var initial: Dictionary = first[0]
	var cumulative := Protocol.select(second, base, base)
	var step := Protocol.select(second, base, first_version, true)
	if cumulative.get("from", "") != "" or step.get("from") != first_version or step.size >= cumulative.size:
		quit(4)
		return
	var good := {"version":first_version, "sha256":initial.sha256, "manifest":patch1}
	var candidate := {"version":second_version, "sha256":step.sha256, "manifest":patch2, "parent":good}
	if DirAccess.copy_absolute(dir.path_join("one.pck"), updater._path(initial)) != OK:
		quit(5)
		return
	var requested := "two.pck" if args[1] == "apply" else "corrupt.pck"
	if DirAccess.copy_absolute(dir.path_join(requested), updater._path(step)) != OK:
		quit(6)
		return
	if not updater._save({"base":base, "good":good, "pending":candidate}):
		quit(7)
		return
	updater._restore()
	if args[1] == "apply":
		var merged: bool = updater.current_version == second_version and updater._state.has("trial")
		merged = merged and FileAccess.get_file_as_string("res://assets/probe-old.txt") == "retained"
		merged = merged and FileAccess.get_file_as_string("res://assets/probe-new.txt") == "changed"
		if not merged:
			quit(8)
			return
		updater.confirm_boot()
		if updater._state.has("trial") or updater._state.good.version != second_version:
			quit(9)
			return
		print("PASS signed incremental layer reuses old bytes and mounts in order")
	else:
		if updater.current_version != first_version or updater._state.has("trial") or updater._state.good.version != first_version:
			quit(10)
			return
		print("PASS corrupt incremental layer rolls back to last verified version")
	quit()
