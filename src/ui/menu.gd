extends Control

const GOLD := Color("#e9ce9d")
const WARM_WHITE := Color("#f4e8cf")
const MUTED := Color("#d2c3aa")
const PANEL := Color("#1c1913ef")

var boot_ready := false
var main_panel: VBoxContainer
var settings_panel: VBoxContainer
var version_label: Label
var details_label: RichTextLabel
var status_label: Label
var progress_bar: ProgressBar
var check_button: Button
var download_button: Button
var cancel_button: Button
var exit_dialog: ConfirmationDialog
var notice: AcceptDialog

func _ready() -> void:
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
	panel.add_theme_stylebox_override("panel", _box(PANEL, Color("#514536"), 0, 1))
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
	var continue_button := _button(main_panel, "继续游戏", _continue_game)
	continue_button.disabled = not FileAccess.file_exists("user://savegame.json")
	var new_game := _button(main_panel, "新的游戏", func(): _show_notice("新的游戏", "新的游戏入口已预留。"))
	new_game.add_theme_color_override("font_color", GOLD)
	_button(main_panel, "设置", _open_settings)
	_button(main_panel, "退出游戏", func(): exit_dialog.popup_centered(Vector2i(370, 155)))

	settings_panel = VBoxContainer.new()
	settings_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	settings_panel.add_theme_constant_override("separation", 8)
	margins.add_child(settings_panel)
	settings_panel.hide()
	settings_panel.add_child(_label("设置", 31, GOLD))
	version_label = _label("", 18, WARM_WHITE)
	settings_panel.add_child(version_label)
	check_button = _button(settings_panel, "在线更新", func(): Updates.check())
	details_label = RichTextLabel.new()
	details_label.fit_content = false
	details_label.custom_minimum_size.y = 110
	details_label.add_theme_color_override("default_color", MUTED)
	settings_panel.add_child(details_label)
	status_label = _label("", 16, WARM_WHITE)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	settings_panel.add_child(status_label)
	progress_bar = ProgressBar.new()
	progress_bar.custom_minimum_size.y = 20
	settings_panel.add_child(progress_bar)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	settings_panel.add_child(actions)
	download_button = _button(actions, "下载更新", _update_action)
	cancel_button = _button(actions, "取消下载", _cancel_or_quit)
	_button(settings_panel, "返回主界面", _open_main)

	exit_dialog = ConfirmationDialog.new()
	exit_dialog.theme = theme
	exit_dialog.title = "退出游戏"
	exit_dialog.dialog_text = "确定退出《原始人》？"
	exit_dialog.ok_button_text = "退出游戏"
	exit_dialog.cancel_button_text = "继续停留"
	exit_dialog.confirmed.connect(func(): get_tree().quit())
	add_child(exit_dialog)
	notice = AcceptDialog.new()
	notice.theme = theme
	notice.ok_button_text = "确定"
	add_child(notice)
	Updates.changed.connect(_refresh_update)
	_refresh_update()
	boot_ready = true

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

func _box(fill: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	return box

func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_color_override("font_color", WARM_WHITE)
	button.add_theme_color_override("font_disabled_color", Color("#968d7d"))
	button.add_theme_stylebox_override("normal", _box(Color("#362d21"), Color("#695638"), 7, 1))
	button.add_theme_stylebox_override("hover", _box(Color("#55412a"), GOLD, 7, 1))
	button.add_theme_stylebox_override("pressed", _box(Color("#665132"), GOLD, 7, 2))
	button.add_theme_stylebox_override("disabled", _box(Color("#27241e"), Color("#444039"), 7, 1))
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
	_refresh_update()
	check_button.grab_focus()

func _open_main() -> void:
	settings_panel.hide()
	main_panel.show()

func _continue_game() -> void:
	if FileAccess.file_exists("user://savegame.json"):
		_show_notice("继续游戏", "已检测到存档。游戏内容将在后续版本开放。")

func _show_notice(title: String, message: String) -> void:
	notice.title = title
	notice.dialog_text = message
	notice.popup_centered(Vector2i(370, 150))

func _update_action() -> void:
	if Updates.phase == Updates.Phase.RESTART:
		Updates.restart()
	elif Updates.phase == Updates.Phase.INSTALL:
		Updates.install_apk()
	else:
		Updates.download_update()

func _refresh_update() -> void:
	version_label.text = "当前版本  %s" % Updates.current_version
	status_label.text = Updates.message
	var update: Dictionary = Updates.offer
	details_label.text = ""
	if not update.is_empty():
		var type_name := "资源更新" if update.kind == "pck" else "完整 APK"
		details_label.text = "%s · %s · %s\n%s" % [update.version, type_name, String.humanize_size(update.size), update.notes]
	check_button.disabled = Updates.phase in [Updates.Phase.CHECKING, Updates.Phase.DOWNLOADING, Updates.Phase.RESTART, Updates.Phase.INSTALL]
	download_button.visible = not update.is_empty() and Updates.phase != Updates.Phase.DOWNLOADING
	download_button.text = "重启游戏" if Updates.phase == Updates.Phase.RESTART else ("打开安装界面" if Updates.phase == Updates.Phase.INSTALL else "下载更新")
	cancel_button.visible = Updates.phase in [Updates.Phase.DOWNLOADING, Updates.Phase.RESTART]
	cancel_button.text = "退出并手动重启" if Updates.phase == Updates.Phase.RESTART else "取消下载"
	progress_bar.visible = Updates.phase == Updates.Phase.DOWNLOADING
	progress_bar.value = Updates.percent

func _cancel_or_quit() -> void:
	if Updates.phase == Updates.Phase.RESTART:
		get_tree().quit()
	else:
		Updates.cancel_download()
