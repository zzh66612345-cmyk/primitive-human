extends SceneTree

const Logs := preload("res://src/ui/services/logs.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, caption: String) -> void:
	print("PASS " if condition else "FAIL ", caption)
	if not condition:
		failures += 1

func _run() -> void:
	var runtime := root.get_node_or_null("GameRuntime")
	if runtime == null:
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if "reload" in args:
		_check(runtime.settings.values.quality == 3 and runtime.settings.values.music_volume == 32, "settings restored in new process")
		_check(runtime.settings.values.sfx_volume == 0 and not runtime.settings.values.debug_logs, "sound and diagnostics settings persisted")
		_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "saved muted SFX applied on boot")
		_check(not runtime.logs.entries(true).is_empty(), "previous run rotated and readable")
		quit(failures)
		return

	var menu := load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	_check(menu.get("boot_ready") == true, "main menu boots")
	menu._open_settings()
	var view: Control = menu.settings_panel
	var actual: Array[String] = []
	for child in view.category.get_children():
		if child is Button:
			actual.append(child.text)
	_check(actual == ["画质", "音乐与音效", "在线更新", "运行日志", "返回主界面"], "ordered settings categories")
	view._quality_page()
	var quality: OptionButton = view.detail.get_child(1)
	_check(quality.item_count == 4, "four quality profiles")
	quality.select(3)
	quality.item_selected.emit(3)
	_check(runtime.settings.values.quality == 3, "quality setting saved without renderer changes")
	view._audio_page()
	var music: HSlider = view.detail.get_child(2)
	var sfx: HSlider = view.detail.get_child(4)
	music.value = 32
	sfx.value = 0
	_check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.32)), "music gain applies immediately")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "SFX at zero is muted")
	var mute: CheckButton = view.detail.get_child(5)
	mute.button_pressed = true
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "global mute affects audio")
	mute.button_pressed = false
	_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "unmute restores the chosen gain")
	view.detail.get_child(6).pressed.emit()
	_check(runtime.settings.values.music_volume == 100 and runtime.settings.values.sfx_volume == 100, "defaults restored")
	music.value = 32
	sfx.value = 0

	view._logs_page()
	runtime.log_event("INFO", "验收", "操作标记")
	runtime.log_event("DEBUG", "验收", "不应保存的调试标记")
	runtime.log_event("WARN", "验收", "脱敏样例 password= TEST_SECRET_875")
	push_error("可定位的测试异常")
	runtime.log_event("FATAL", "验收", "可定位的严重测试标记")
	var content := FileAccess.get_file_as_string(Logs.CURRENT)
	_check(not content.contains("TEST_SECRET_875") and not content.contains("不应保存的调试标记"), "secret redaction and debug level disabled")
	var engine_error := false
	for item in runtime.logs.entries(false):
		if item.level == "ERROR" and str(item.message).contains("可定位的测试异常"):
			engine_error = str(item.source).contains("settings_smoke.gd") and not item.recent.is_empty()
	_check(engine_error, "engine error captures script location and recent operations")
	view._refresh_logs(true)
	view.log_search.text = "严重测试标记"
	view._refresh_logs()
	_check(view.log_text.text.contains("FATAL") and not view.log_text.text.contains("可定位的测试异常"), "keyword filter shows only matching logs")
	_check(runtime.logs.export_text(view.log_text.text), "TXT export written")
	_check(FileAccess.get_file_as_string(Logs.EXPORT) == view.log_text.text, "export matches the visible filter")
	runtime.settings.values.debug_logs = true
	runtime.apply_settings()
	runtime.log_event("DEBUG", "验收", "详细调试已记录")
	_check(FileAccess.get_file_as_string(Logs.CURRENT).contains("详细调试已记录"), "debug toggle enables DEBUG")
	for i in 400:
		runtime.log_event("ERROR", "验收", "%d %s" % [i, "bounded ".repeat(160)])
	var file := FileAccess.open(Logs.CURRENT, FileAccess.READ)
	_check(file != null and file.get_length() <= Logs.LIMIT, "log storage bounded by rotation limit")
	if file != null:
		file.close()
	runtime.settings.values.debug_logs = false
	runtime.apply_settings()
	quit(failures)
