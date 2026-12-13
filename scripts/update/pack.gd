extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		_fail("需要导出的 ZIP 和输出 PCK 路径。")
		return
	var archive := ZIPReader.new()
	var pack := PCKPacker.new()
	if archive.open(args[0]) != OK or pack.pck_start(args[1]) != OK:
		_fail("无法读取导出文件或创建 PCK。")
		return

	var has_content := false
	var has_menu := false
	for entry in archive.get_files():
		var path := entry.trim_prefix("res://")
		if path.ends_with("/") or ".." in path.split("/"):
			continue
		if path == "updates/content.json":
			has_content = true
		elif path.begins_with("src/ui/"):
			has_menu = true
		elif not path.begins_with("assets/") and not path.begins_with(".godot/imported/"):
			continue
		if pack.add_file_from_buffer("res://" + path, archive.read_file(entry)) != OK:
			_fail("无法打包资源 " + path)
			return

	if not has_content or not has_menu or pack.flush() != OK:
		_fail("资源包缺少菜单、版本标记或无法写入。")
		return
	archive.close()
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
