extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		quit(1)
		return
	var archive := ZIPReader.new()
	var pack := PCKPacker.new()
	if archive.open(args[0]) != OK or pack.pck_start(args[1]) != OK:
		quit(2)
		return
	var names := archive.get_files()
	if not names.has("updates/content.json") or names.size() < 2:
		quit(3)
		return
	for path in names:
		if path.begins_with("/") or ".." in path.split("/") or path.ends_with("/") or path.contains("\\"):
			quit(4)
			return
		var allowed := path == "updates/content.json" or path == ".godot/uid_cache.bin" or path in ["src/people/human_model_natural.gdc", "src/people/human_model_natural.gd.remap", "src/people/camp_life.gdc", "src/people/camp_life.gd.remap", "src/people/camp_person.gdc", "src/people/camp_person.gd.remap", "src/people/camp_navigation.gdc", "src/people/camp_navigation.gd.remap"]
		for prefix in ["src/map/", "src/ui/", "assets/", ".godot/imported/", ".godot/exported/"]:
			allowed = allowed or path.begins_with(prefix)
		if path.begins_with("src/ui/services/") or path.begins_with("src/ui/theme.") or path.begins_with("src/ui/modal."):
			allowed = false
		if not allowed or pack.add_file_from_buffer("res://" + path, archive.read_file(path)) != OK:
			quit(5)
			return
	if pack.flush() != OK:
		quit(6)
		return
	print("DELTA_PCK_FILES ", names.size())
	archive.close()
	quit()
