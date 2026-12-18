extends Control

const VisualTheme := preload("res://src/ui/theme.gd")
const Modal := preload("res://src/ui/modal.gd")
const UpdateTransport := preload("res://src/ui/update_transport.gd")
const Catalog := preload("res://src/map/map_catalog.gd")
const MapSelection := preload("res://src/ui/map_selection.gd")
const MapPage := preload("res://src/map/map_page.gd")
const GOLD := VisualTheme.GOLD
const WARM_WHITE := VisualTheme.CREAM
const MUTED := VisualTheme.MUTED
const PANEL := VisualTheme.DARK

var boot_ready := false
var main_panel: VBoxContainer
const SettingsView := preload("res://src/ui/settings_view.gd")
const Runtime := preload("res://src/ui/services/runtime.gd")
const DisplayPrefs := preload("res://src/ui/display_settings.gd")
const MapSave := preload("res://src/map/map_save.gd")
var _fps_caption: Label
var _fps_age := 0.0
var settings_panel: VBoxContainer
var runtime: Node
var latest_label: Label
var version_label: Label
var details_label: RichTextLabel
var status_label: Label
var progress_bar: ProgressBar
var check_button: Button
var download_button: Button
var cancel_button: Button
var modal: Control
var _interactive_download := false
var map_setup: Control
var continue_button: Button

func _ready() -> void:
	theme = VisualTheme.shared()
	_build_background()
	var frame := HBoxContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_constant_override("separation", 0)
	add_child(frame)
	var title_area := CenterContainer.new()
	title_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_child(title_area)
	var title := _label("原始人", 73, WARM_WHITE)
	title.add_theme_color_override("font_shadow_color", Color("#0e110de6"))
	title.add_theme_constant_override("shadow_offset_y", 5)
	title_area.add_child(title)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 412
	panel.add_theme_stylebox_override("panel", VisualTheme.box(PANEL, Color("#514536"), 0, 1))
	frame.add_child(panel)
	var margins := MarginContainer.new()
	for side in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 30)
	for side in ["top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(margins)

	main_panel = VBoxContainer.new()
	main_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	main_panel.add_theme_constant_override("separation", 12)
	margins.add_child(main_panel)
	continue_button = _button(main_panel, "继续游戏", _continue_game)
	continue_button.disabled = MapSave.read().is_empty() and not FileAccess.file_exists("user://savegame.json") and Catalog.resume_id().is_empty() and not Catalog.has_retired_session()
	var new_game := _button(main_panel, "新的游戏", _open_map_setup)
	new_game.add_theme_color_override("font_color", GOLD)
	_button(main_panel, "设置", _open_settings)
	_button(main_panel, "退出游戏", _confirm_exit)

	runtime = Runtime.ensure(self)
	Engine.max_fps = 30
	_fps_caption = _label("",14,MUTED)
	_fps_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_fps_caption.position += Vector2(12,-24)
	add_child(_fps_caption)
	settings_panel = SettingsView.new()
	margins.add_child(settings_panel)
	settings_panel.build(self, runtime)
	settings_panel.hide()
	_make_map_setup()
	runtime.set_scene("主菜单")
	runtime.log_event("INFO", "主菜单", "主界面就绪")

	modal = Modal.new()
	add_child(modal)
	Updates.changed.connect(_refresh_update)
	_install_update_transport()
	boot_ready = true

func _process(delta: float) -> void:
	if not visible or not is_instance_valid(_fps_caption):
		return
	_fps_age -= delta
	if _fps_age <= 0.0:
		_fps_age = 0.5
		var pixels := DisplayPrefs.window_pixels(Vector2i(size))
		_fps_caption.text = "%d FPS / %d · %d×%d" % [Engine.get_frames_per_second(),Engine.max_fps,pixels.x,pixels.y]

func _build_background() -> void:
	var color := ColorRect.new()
	color.color = Color("#2d2920")
	color.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(color)
	if ResourceLoader.exists("res://assets/menu-landscape.webp"):
		var art := TextureRect.new()
		art.texture = load("res://assets/menu-landscape.webp")
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)
	var shade := ColorRect.new()
	shade.color = Color("#17140f4d")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _label(caption: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _open_settings() -> void:
	main_panel.hide()
	settings_panel.show()
	settings_panel.show_categories()

func _open_main() -> void:
	Engine.max_fps = 30
	if is_instance_valid(map_setup):
		map_setup.hide()
	settings_panel.show_categories()
	settings_panel.hide()
	main_panel.show()
	continue_button.disabled = MapSave.read().is_empty() and not FileAccess.file_exists("user://savegame.json") and Catalog.resume_id().is_empty() and not Catalog.has_retired_session()
	runtime.set_scene("主菜单")

func _label_add(parent: Control, text: String, size: int) -> Label:
	var label := _label(text, size, GOLD if size >= 28 else WARM_WHITE)
	parent.add_child(label)
	return label

func build_update_page(detail: Control) -> void:
	version_label = _label_add(detail, "", 18)
	latest_label = _label_add(detail, "", 18)
	check_button = _button(detail, "检查更新", _check_updates)
	details_label = RichTextLabel.new()
	details_label.custom_minimum_size.y = 92
	details_label.add_theme_color_override("default_color", MUTED)
	detail.add_child(details_label)
	status_label = _label_add(detail, "", 16)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	progress_bar = ProgressBar.new()
	progress_bar.custom_minimum_size.y = 20
	detail.add_child(progress_bar)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	detail.add_child(actions)
	download_button = _button(actions, "下载更新", _update_action)
	cancel_button = _button(actions, "取消下载", _cancel_or_quit)
	_refresh_update()

func _continue_game() -> void:
	var saved:=MapSave.read()
	if not saved.is_empty():
		_create_map(str(saved.map),saved)
		return
	var id := Catalog.resume_id()
	if not id.is_empty():
		_create_map(id)
	elif Catalog.has_retired_session():
		_show_notice("继续游戏", "原地图暂未开放，存档已保留。请选择河谷平原开始新游戏。")
	elif FileAccess.file_exists("user://savegame.json"):
		_show_notice("继续游戏", "已检测到旧版存档。游戏内容将在后续版本开放。")

func _show_notice(title: String, message: String) -> void:
	modal.show_message(title, message, "确定")

func _confirm_exit() -> void:
	modal.show_message("退出游戏", "确定退出《原始人》？", "退出游戏",
		func(): get_tree().quit(), "继续停留")

func _check_updates() -> void:
	await Updates.check()
	var issue: Variant = Updates.get("last_issue")
	if (issue is String and not issue.is_empty()) or Updates.message.begins_with("暂时无法"):
		_show_notice("更新检查", Updates.message)

func _update_action() -> void:
	if Updates.phase == Updates.Phase.RESTART:
		Updates.restart()
	elif Updates.phase == Updates.Phase.INSTALL:
		Updates.install_apk()
		_show_notice("安卓安装", Updates.message)
	elif Updates.phase == Updates.Phase.IDLE and not Updates.offer.is_empty():
		_interactive_download = true
		modal.show_progress("下载 " + Updates.offer.version, "正在准备下载…", Updates.cancel_download)
		Updates.download_update()

func _install_update_transport() -> void:
	# Updates is an APK autoload, already alive before PCK mounting. Swap
	# its transport only when idle, leaving signature/state/rollback intact.
	if Updates.phase != Updates.Phase.IDLE or not is_instance_valid(Updates._transport):
		return
	if Updates._transport.get_script() == UpdateTransport:
		return
	var prior:Node=Updates._transport
	var replacement:=UpdateTransport.new()
	Updates.add_child(replacement)
	Updates._transport=replacement
	prior.queue_free()
	Updates._trace("INFO", "更新传输", "已启用自动重试与分段恢复")

func _refresh_update_modal() -> void:
	if not _interactive_download:
		if is_instance_valid(modal) and modal.visible and Updates.phase == Updates.Phase.RESTART and modal.heading.text == "资源更新已下载":
			modal.body.text = Updates.message
		return
	if Updates.phase == Updates.Phase.DOWNLOADING:
		var progress_text: String="%.1f%%\n%s" % [Updates.percent, Updates.message]
		var status:Variant=Updates._transport.get("retry_label")
		if status is String and not status.is_empty():progress_text+="\n"+status
		modal.set_progress(Updates.percent, progress_text)
		return
	_interactive_download = false
	match Updates.phase:
		Updates.Phase.RESTART:
			modal.show_message("资源更新已下载", Updates.message, "立即重启", Updates.restart,
				"退出并手动重启", func(): get_tree().quit())
		Updates.Phase.INSTALL:
			modal.show_message("APK 下载完成", Updates.message, "请求安装",
				func():
					Updates.install_apk()
					_show_notice("安卓安装", Updates.message),
				"返回")
		Updates.Phase.IDLE:
			_show_notice("下载状态", Updates.message)

func _refresh_update() -> void:
	_install_update_transport()
	_refresh_update_modal()
	if not is_instance_valid(version_label) or not version_label.is_inside_tree():
		return
	version_label.text = "当前游戏版本  %s" % Updates.current_version
	status_label.text = Updates.message
	var update: Dictionary = Updates.offer
	var latest: Variant = Updates.get("latest_version")
	if not latest is String or latest.is_empty():
		latest = str(update.get("version", "尚未获取"))
	latest_label.text = "最新版本  %s" % latest
	details_label.text = ""
	if not update.is_empty():
		var type_name := ("增量资源" if not str(update.get("from", "")).is_empty() else "累计资源") if update.kind == "pck" else "完整 APK"
		details_label.text = "%s · %s · %s\n%s" % [update.version, type_name, String.humanize_size(update.size), update.notes]
	check_button.disabled = Updates.phase in [Updates.Phase.CHECKING, Updates.Phase.DOWNLOADING, Updates.Phase.RESTART, Updates.Phase.INSTALL]
	download_button.visible = not update.is_empty() and Updates.phase != Updates.Phase.DOWNLOADING
	download_button.text = "重启游戏" if Updates.phase == Updates.Phase.RESTART else ("重试安装" if Updates.phase == Updates.Phase.INSTALL else (("下载增量资源" if not str(update.get("from", "")).is_empty() else "下载累计资源") if update.get("kind") == "pck" else "下载完整APK"))
	cancel_button.visible = Updates.phase in [Updates.Phase.DOWNLOADING, Updates.Phase.RESTART]
	cancel_button.text = "退出并手动重启" if Updates.phase == Updates.Phase.RESTART else "取消下载"
	progress_bar.visible = Updates.phase == Updates.Phase.DOWNLOADING
	progress_bar.value = Updates.percent

func _cancel_or_quit() -> void:
	if Updates.phase == Updates.Phase.RESTART:
		get_tree().quit()
	else:
		Updates.cancel_download()

func _make_map_setup() -> void:
	map_setup = MapSelection.new()
	map_setup.confirmed.connect(_create_map)
	map_setup.cancelled.connect(_open_main)
	add_child(map_setup)
	map_setup.hide()

func _open_map_setup() -> void:
	main_panel.hide()
	settings_panel.hide()
	map_setup.show()
	GameRuntime.set_scene("选择地图")

func _create_map(id: String, saved: Dictionary = {}) -> void:
	var item := Catalog.find(id)
	if item.is_empty():
		return
	var page := MapPage.new()
	page.map_id = id
	page.seed_value = int(saved.get("seed",item.seed))
	page.resume_data = saved
	page.map_settings = Catalog.settings(id)
	page.returned.connect(func():
		show()
		_open_main()
	)
	hide()
	get_tree().root.add_child(page)
