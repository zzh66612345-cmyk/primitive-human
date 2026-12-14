extends VBoxContainer

const Settings := preload("res://src/ui/services/settings.gd")
const DisplayPrefs := preload("res://src/ui/display_settings.gd")
const Logs := preload("res://src/ui/services/logs.gd")

var menu: Control
var runtime: Node
var category: VBoxContainer
var detail: VBoxContainer
var log_run: OptionButton
var log_level: OptionButton
var log_module: OptionButton
var log_search: LineEdit
var log_text: TextEdit
var log_actions: HBoxContainer
var _selected_module := ""
var _scroll: ScrollContainer

func build(owner_menu: Control, game_runtime: Node) -> void:
	menu = owner_menu
	runtime = game_runtime
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 8)
	category = VBoxContainer.new()
	category.add_theme_constant_override("separation", 9)
	add_child(category)
	menu._label_add(category, "设置", 31)
	_button(category, "画质", _quality_page)
	_button(category, "音乐与音效", _audio_page)
	_button(category, "在线更新", _update_page)
	_button(category, "运行日志", _logs_page)
	_button(category, "返回主界面", menu._open_main)

func show_categories() -> void:
	if is_instance_valid(_scroll):
		remove_child(_scroll)
		_scroll.queue_free()
		_scroll = null
	category.show()
	runtime.set_scene("设置")
	runtime.log_event("INFO", "设置", "打开分类菜单")

func _page(title: String) -> void:
	show_categories()
	category.hide()
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	detail = VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 8)
	_scroll.add_child(detail)
	menu._label_add(detail, title, 28)
	runtime.set_scene("设置 / " + title)

func _button(parent: Control, label: String, operation: Callable) -> Button:
	var button: Button = menu._button(parent, label, operation)
	button.custom_minimum_size.y = 42
	return button

func _body(parent: Control, text: String) -> Label:
	var label: Label = menu._label_add(parent, text, 16)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _quality_page() -> void:
	_page("画质")
	var select := OptionButton.new()
	select.custom_minimum_size.y = 44
	for quality in Settings.QUALITY:
		select.add_item(quality)
	select.select(runtime.settings.values.quality)
	detail.add_child(select)
	_body(detail, "画质档位控制细节、植被、阴影、水面及抗锯齿；分辨率和帧率上限独立设置，地图数据保持一致。")
	var result := _body(detail, "")
	select.item_selected.connect(func(index: int):
		runtime.settings.values.quality = index
		var saved: bool = runtime.apply_settings()
		result.text = "已保存档位 %s" % Settings.QUALITY[index] if saved else "档位保存失败。"
		runtime.log_event("INFO", "画质", "选择档位 " + Settings.QUALITY[index])
	)
	var prefs := DisplayPrefs.read()
	_body(detail,"帧率上限（实际帧率取决于设备性能和系统刷新率）")
	var caps := OptionButton.new()
	for fps in DisplayPrefs.FPS:
		caps.add_item("%d FPS" % fps)
	caps.select(DisplayPrefs.FPS.find(prefs.fps))
	detail.add_child(caps)
	_body(detail, "运行模式")
	var modes := OptionButton.new()
	for name in DisplayPrefs.MODES:
		modes.add_item(name)
	modes.select(prefs.mode)
	detail.add_child(modes)
	var apply_mode := func(index: int):
		prefs.mode = index
		prefs.fps = DisplayPrefs.FPS[index]
		caps.select(index)
		modes.select(index)
		DisplayPrefs.apply_cap(prefs)
		result.text = "帧率上限已保存" if DisplayPrefs.save(prefs)==OK else "帧率已应用，保存失败"
	caps.item_selected.connect(apply_mode)
	modes.item_selected.connect(apply_mode)
	_body(detail,"地图渲染分辨率（默认原生像素）")
	var resolution := OptionButton.new()
	for caption in DisplayPrefs.SCALE_NAMES:
		resolution.add_item(caption)
	resolution.select(prefs.scale)
	detail.add_child(resolution)
	var pixels := DisplayPrefs.window_pixels(Vector2i(menu.size))
	var screen_info := _body(detail,"")
	var show_resolution := func():
		var render := DisplayPrefs.render_pixels(pixels,int(prefs.scale))
		screen_info.text = "当前窗口 %d×%d · 地图 %d×%d · 刷新率 %s" % [pixels.x,pixels.y,render.x,render.y,DisplayPrefs.refresh_text()]
	show_resolution.call()
	resolution.item_selected.connect(func(index: int):
		prefs.scale = index
		result.text = "分辨率已保存" if DisplayPrefs.save(prefs)==OK else "分辨率保存失败"
		show_resolution.call()
	)
	var dynamic := CheckButton.new()
	dynamic.text = "自动调节渲染分辨率"
	dynamic.button_pressed = prefs.dynamic
	detail.add_child(dynamic)
	dynamic.toggled.connect(func(enabled: bool):
		prefs.dynamic = enabled
		result.text = "动态分辨率设置已保存" if DisplayPrefs.save(prefs) == OK else "设置保存失败。"
	)
	_body(detail, "开启后允许在所选分辨率与 50% 之间自动调节。高温时游戏会限制帧率及渲染负载。")
	_button(detail, "返回设置", show_categories)

func _audio_page() -> void:
	_page("音乐与音效")
	var controls := {}
	for description in [["背景音乐", "music_volume"], ["游戏音效", "sfx_volume"]]:
		var key: String = description[1]
		var name_text: String = description[0]
		var label := _body(detail, "%s %d%%" % [name_text, runtime.settings.values[key]])
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 1
		slider.custom_minimum_size.y = 42
		slider.value = runtime.settings.values[key]
		detail.add_child(slider)
		controls[key] = [slider, label, name_text]
		slider.value_changed.connect(func(value: float):
			runtime.settings.values[key] = int(value)
			label.text = "%s %d%%" % [name_text, int(value)]
			runtime.adjust_audio()
		)
		slider.drag_ended.connect(func(changed: bool):
			if changed:
				runtime.log_event("INFO", "音频", "调整 " + name_text)
		)
	var mute := CheckButton.new()
	mute.text = "静音"
	mute.custom_minimum_size.y = 40
	mute.button_pressed = runtime.settings.values.muted
	mute.toggled.connect(func(enabled: bool):
		runtime.settings.values.muted = enabled
		runtime.apply_settings()
		runtime.log_event("INFO", "音频", "开启静音" if enabled else "恢复音量")
	)
	detail.add_child(mute)
	_button(detail, "恢复默认音量", func():
		for key in controls:
			var entry: Array = controls[key]
			runtime.settings.values[key] = Settings.DEFAULTS[key]
			entry[0].set_value_no_signal(Settings.DEFAULTS[key])
			entry[1].text = "%s %d%%" % [entry[2], Settings.DEFAULTS[key]]
		runtime.settings.values.muted = Settings.DEFAULTS.muted
		mute.set_pressed_no_signal(Settings.DEFAULTS.muted)
		runtime.apply_settings()
		runtime.log_event("INFO", "音频", "恢复默认音量")
	)
	_body(detail, "音量实时应用到音乐和音效通道。当前版本尚无游戏配乐与音效资源。")
	_button(detail, "返回设置", show_categories)

func _update_page() -> void:
	_page("在线更新")
	menu.build_update_page(detail)
	_button(detail, "返回设置", show_categories)

func _logs_page() -> void:
	_page("运行日志")
	var filters := HBoxContainer.new()
	detail.add_child(filters)
	log_run = OptionButton.new()
	log_run.add_item("本次运行")
	log_run.add_item("上次运行")
	log_run.item_selected.connect(func(_selected: int): _refresh_logs(true))
	filters.add_child(log_run)
	log_level = OptionButton.new()
	for level in ["全部等级"] + Logs.LEVELS:
		log_level.add_item(level)
	log_level.item_selected.connect(func(_selected: int): _refresh_logs())
	filters.add_child(log_level)
	log_module = OptionButton.new()
	log_module.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_module.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	log_module.item_selected.connect(func(index: int):
		_selected_module = log_module.get_item_text(index) if index > 0 else ""
		_refresh_logs()
	)
	filters.add_child(log_module)
	log_search = LineEdit.new()
	log_search.placeholder_text = "搜索日志关键词"
	log_search.custom_minimum_size.y = 42
	log_search.text_changed.connect(func(_query: String): _refresh_logs())
	detail.add_child(log_search)
	log_text = TextEdit.new()
	log_text.editable = false
	log_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	log_text.custom_minimum_size.y = 126
	log_text.add_theme_font_size_override("font_size", 14)
	detail.add_child(log_text)
	log_actions = HBoxContainer.new()
	detail.add_child(log_actions)
	_button(log_actions, "刷新", func(): _refresh_logs(true))
	_button(log_actions, "复制", func():
		DisplayServer.clipboard_set(log_text.text)
		menu._show_notice("复制日志", "已复制当前筛选结果。")
	)
	_button(log_actions, "导出 TXT", _export_logs)
	var actions := HBoxContainer.new()
	detail.add_child(actions)
	_button(actions, "清理日志", _confirm_clear)
	var verbose := CheckButton.new()
	verbose.text = "详细调试"
	verbose.button_pressed = runtime.settings.values.debug_logs
	verbose.toggled.connect(func(enabled: bool):
		runtime.settings.values.debug_logs = enabled
		runtime.apply_settings()
		runtime.log_event("INFO", "日志", "详细调试已开启" if enabled else "详细调试已关闭")
		_refresh_logs(true)
	)
	actions.add_child(verbose)
	_button(detail, "返回设置", show_categories)
	_refresh_logs(true)

func _refresh_logs(reload_modules := false) -> void:
	var entries: Array[Dictionary] = runtime.logs.entries(log_run.selected == 1)
	if reload_modules:
		var modules: Array[String] = []
		for entry in entries:
			if entry.module not in modules:
				modules.append(entry.module)
		modules.sort()
		log_module.clear()
		log_module.add_item("全部模块")
		for module in modules:
			log_module.add_item(module)
		if _selected_module not in modules:
			_selected_module = ""
		log_module.select(modules.find(_selected_module) + 1)
	var matches: Array[String] = []
	var query := log_search.text.strip_edges().to_lower()
	for entry in entries:
		if log_level.selected > 0 and log_level.get_item_text(log_level.selected) != entry.level:
			continue
		if not _selected_module.is_empty() and _selected_module != entry.module:
			continue
		var formatted: String = runtime.logs.formatted(entry)
		if query.is_empty() or formatted.to_lower().contains(query):
			matches.append(formatted)
	log_text.text = "\n\n".join(matches)
	log_text.placeholder_text = "没有符合条件的日志。"

func _confirm_clear() -> void:
	menu.modal.show_message("清理日志", "确定清理本次、上次运行日志及导出的副本？",
		"确认清理", _clear_logs, "保留日志")

func _clear_logs() -> void:
	var ok: bool = runtime.logs.clear()
	_refresh_logs(true)
	menu._show_notice("清理日志", "已清理日志。" if ok else "有日志文件未能清理。")

func _export_logs() -> void:
	if not runtime.logs.export_text(log_text.text):
		menu._show_notice("导出日志", "未能写入 TXT 文件。")
		return
	if OS.get_name() == "Android" and _share_export():
		return
	menu._show_notice("导出日志", "TXT 已保存至\n" + ProjectSettings.globalize_path(Logs.EXPORT))

func _share_export() -> bool:
	if not Engine.has_singleton("AndroidRuntime"):
		return false
	var activity: JavaObject = Engine.get_singleton("AndroidRuntime").getActivity()
	var file_class := JavaClassWrapper.wrap("java.io.File")
	var provider := JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	var file: JavaObject = file_class.File(ProjectSettings.globalize_path(Logs.EXPORT))
	var uri: JavaObject = provider.getUriForFile(activity, activity.getPackageName() + ".fileprovider", file)
	if uri == null or JavaClassWrapper.get_exception() != null:
		return false
	var intent_class := JavaClassWrapper.wrap("android.content.Intent")
	var intent: JavaObject = intent_class.Intent("android.intent.action.SEND")
	intent.setType("text/plain")
	intent.putExtra("android.intent.extra.STREAM", uri)
	intent.addFlags(1)
	activity.startActivity(intent_class.createChooser(intent, "导出运行日志"))
	return JavaClassWrapper.get_exception() == null
