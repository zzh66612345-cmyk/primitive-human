extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
	if before.version != "V0.8":
		push_error("Expected base V0.8 before patch")
		quit(2)
		return
	if not ProjectSettings.load_resource_pack(args[0], true):
		push_error("PCK mount failed")
		quit(3)
		return
	var after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
	var quality: Script = load("res://src/map/quality.gd")
	if after.version != "V0.8.1" or quality == null or quality.get_script_constant_map().get("DELTA_PROBE") != "v08-delta-real":
		push_error("New map script not loaded from delta")
		quit(4)
		return
	print("PASS actual exported base mounted changed map script and resource version")
	quit()
