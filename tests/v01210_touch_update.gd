extends SceneTree
## Runs the updater from the installed APK against real signed release resources.

const Protocol := preload("res://src/update/protocol.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var work := args[0]
	var variant := args[1]
	var updater: Node = root.get_node("Updates")
	var envelope := FileAccess.get_file_as_string(work.path_join("candidate-update.json"))
	var candidate := Protocol.decode(envelope,updater._public_key)
	var previous := FileAccess.get_file_as_string(work.path_join("prior-update.json"))
	var prior := Protocol.select(Protocol.decode(previous,updater._public_key),"V0.12","V0.12")
	var selected := Protocol.select(candidate,"V0.12","V0.12" if variant=="base" else "V0.12.9",variant!="base")
	if updater.current_version!="V0.12" or prior.get("version")!="V0.12.9" or selected.get("version")!="V0.12.10":
		quit(1)
		return
	var staged := {"version":"V0.12.10","sha256":selected.sha256,"manifest":envelope}
	var state := {"base":"V0.12","pending":staged}
	var patch := "resources.pck"
	if variant!="base":
		if selected.get("from")!="V0.12.9" or DirAccess.copy_absolute(work.path_join("prior-resources.pck"),updater._path(prior))!=OK:
			quit(2)
			return
		var good := {"version":"V0.12.9","sha256":prior.sha256,"manifest":previous}
		staged.parent=good
		state.good=good
		patch="incremental.pck"
	elif selected.has("from"):
		quit(3)
		return
	var target: String = updater._path(selected)
	if DirAccess.copy_absolute(work.path_join(patch),target)!=OK or not updater._save(state):
		quit(4)
		return
	if variant=="corrupt":
		var file := FileAccess.open(target,FileAccess.READ_WRITE)
		file.seek(file.get_length()-1)
		var byte := file.get_8()
		file.seek(file.get_length()-1)
		file.store_8(byte ^ 0x01)
		file.close()
	updater._restore()
	if variant=="corrupt":
		var rollback_ok: bool = updater.current_version=="V0.12.9" and not updater._state.has("trial")
		rollback_ok = rollback_ok and updater._state.good.version=="V0.12.9" and updater.message.contains("已恢复")
		if not rollback_ok:
			quit(5)
			return
	else:
		if updater.current_version!="V0.12.10" or not updater._state.has("trial"):
			quit(6)
			return
		updater.confirm_boot()
		if updater._state.has("trial") or updater._state.good.version!="V0.12.10":
			quit(7)
			return
	print("V01210_SIGNED_STARTUP passed ",variant)
	quit()
