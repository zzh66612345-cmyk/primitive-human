extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not ProjectSettings.load_resource_pack(args[0], true):
		quit(1)
		return
	var packed := load("res://src/ui/menu.tscn") as PackedScene
	if packed == null:
		quit(2)
		return
	var menu := packed.instantiate()
	root.add_child(menu)
	if menu.get("boot_ready") != true or root.get_node_or_null("GameRuntime") == null:
		quit(3)
		return
	menu._open_settings()
	menu.settings_panel._logs_page()
	if not is_instance_valid(menu.settings_panel.log_text):
		quit(4)
		return
	print("V0.2 baseline opens the PCK settings and diagnostics.")
	quit()
