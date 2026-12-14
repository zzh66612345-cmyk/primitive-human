extends Control

signal closed
const VisualTheme := preload("res://src/ui/theme.gd")
const FADE := 0.20

var heading: Label
var body: Label
var progress: ProgressBar
var accept_button: Button
var cancel_button: Button
var close_button: Button
var panel: PanelContainer
var _padding: MarginContainer
var _scroll: ScrollContainer
var _fade: Tween
var _on_accept: Callable
var _on_cancel: Callable
var _last_focus: Control
var _closing := false
var _dismissible := true

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	theme = VisualTheme.shared()
	z_index = 99
	var backdrop := ColorRect.new()
	backdrop.color = Color("#100b07aa")
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop.mouse_filter = MOUSE_FILTER_STOP
	add_child(backdrop)
	_padding = MarginContainer.new()
	_padding.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_padding.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_padding)
	var align := CenterContainer.new()
	align.mouse_filter = MOUSE_FILTER_IGNORE
	_padding.add_child(align)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VisualTheme.box(VisualTheme.INNER, VisualTheme.BORDER, 13, 2, 22))
	align.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	stack.add_child(header)
	heading = Label.new()
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 27)
	heading.add_theme_color_override("font_color", VisualTheme.GOLD)
	header.add_child(heading)
	close_button = _button(header, "关闭", _cancel)
	close_button.custom_minimum_size.x = 58
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(_scroll)
	body = Label.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 19)
	body.add_theme_color_override("font_color", VisualTheme.CREAM)
	_scroll.add_child(body)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 26
	progress.hide()
	stack.add_child(progress)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	stack.add_child(actions)
	cancel_button = _button(actions, "", _cancel)
	cancel_button.size_flags_horizontal = SIZE_EXPAND_FILL
	accept_button = _button(actions, "", _accept)
	accept_button.size_flags_horizontal = SIZE_EXPAND_FILL
	resized.connect(_fit)
	hide()

func show_message(title: String, text: String, accept_title: String, accept: Callable = Callable(),
		cancel_title: String = "", cancel: Callable = Callable(), allow_close := true) -> void:
	if not visible:
		_last_focus = get_viewport().gui_get_focus_owner()
		modulate.a = 0.0
		show()
	_closing = false
	_on_accept = accept
	_on_cancel = cancel
	_dismissible = allow_close
	heading.text = title
	body.text = text
	accept_button.text = accept_title
	accept_button.visible = not accept_title.is_empty()
	cancel_button.text = cancel_title
	cancel_button.visible = not cancel_title.is_empty()
	close_button.visible = allow_close
	progress.hide()
	_fit()
	_trap_focus()
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade.tween_property(self, "modulate:a", 1.0, FADE)

func show_progress(title: String, text: String, cancel: Callable) -> void:
	show_message(title, text, "", Callable(), "取消下载", cancel, false)
	progress.show()
	progress.value = 0
	_fit()

func set_progress(value: float, text: String) -> void:
	progress.value = value
	body.text = text
	_fit()

func dismiss() -> void:
	_close(Callable())

func _fit() -> void:
	if not is_instance_valid(panel):
		return
	var width := clampf(size.x - 52.0, 240.0, 540.0)
	panel.custom_minimum_size.x = width
	var rows := maxi(body.text.count("\n") + 1, ceili(body.text.length() / 26.0))
	_scroll.custom_minimum_size.y = clampf(26.0 * rows + 12.0, 44.0, maxf(44.0, size.y * 0.31))

func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 48
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _trap_focus() -> void:
	var buttons: Array[Button] = []
	for button in [close_button, cancel_button, accept_button]:
		if button.visible:
			buttons.append(button)
	for index in buttons.size():
		var button := buttons[index]
		button.focus_next = button.get_path_to(buttons[(index + 1) % buttons.size()])
		button.focus_previous = button.get_path_to(buttons[posmod(index - 1, buttons.size())])
	if not buttons.is_empty():
		var safe_default: Button = cancel_button if cancel_button.visible else buttons.back()
		safe_default.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _dismissible:
			_cancel()

func _accept() -> void:
	_close(_on_accept)

func _cancel() -> void:
	_close(_on_cancel)

func _close(callback: Callable) -> void:
	if not visible or _closing:
		return
	_closing = true
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_fade.tween_property(self, "modulate:a", 0.0, FADE)
	_fade.finished.connect(func():
		hide()
		_closing = false
		if is_instance_valid(_last_focus) and _last_focus.is_visible_in_tree():
			_last_focus.grab_focus()
		closed.emit()
		if callback.is_valid():
			callback.call()
	)
