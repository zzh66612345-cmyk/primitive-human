extends SceneTree

const VisualTheme := preload("res://src/ui/theme.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok:
		failures += 1

func _run() -> void:
	var menu := load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	await process_frame
	var modal: Control = menu.modal
	_check(root.theme == VisualTheme.shared() and menu.theme == root.theme, "common theme bound to root and menu")
	_check(menu.main_panel.get_child(2).get_theme_stylebox("normal") == modal.accept_button.get_theme_stylebox("normal"), "menu and dialog buttons share normal style")
	for state in ["hover", "pressed", "disabled", "focus"]:
		_check(menu.main_panel.get_child(2).get_theme_stylebox(state) == modal.accept_button.get_theme_stylebox(state), "shared button " + state)

	menu.main_panel.get_child(3).pressed.emit()
	_check(modal.visible and modal.heading.text == "退出游戏" and modal.cancel_button.visible, "styled exit confirmation opens")
	await create_timer(0.08).timeout
	_check(modal.modulate.a > 0.0 and modal.modulate.a < 1.0, "open fade has an intermediate opacity")
	await create_timer(0.17).timeout
	_check(modal.mouse_filter == Control.MOUSE_FILTER_STOP, "modal catches background input")
	var pressed := [false]
	var behind: Button = menu.main_panel.get_child(2)
	behind.pressed.connect(func(): pressed[0] = true)
	var bounds := behind.get_global_rect()
	var target := Vector2(bounds.end.x - 6, bounds.get_center().y)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = target
		click.global_position = target
		click.pressed = down
		root.push_input(click, true)
	await process_frame
	_check(not pressed[0] and not menu.settings_panel.visible, "real GUI click cannot activate the covered settings button")
	_check(modal.cancel_button.has_focus(), "confirmation focuses the safe action")
	_capture("exit")
	modal.cancel_button.pressed.emit()
	await create_timer(0.08).timeout
	_check(modal.visible and modal.modulate.a > 0.0 and modal.modulate.a < 1.0, "close fade retains the input overlay")
	await create_timer(0.18).timeout
	_check(not modal.visible and menu.main_panel.visible, "cancel returns to the menu")
	menu.main_panel.get_child(1).pressed.emit()
	await create_timer(0.24).timeout
	_check(modal.visible and modal.heading.text == "新的游戏" and not modal.cancel_button.visible, "new game notice uses themed modal")
	_capture("new-game")
	modal.accept_button.pressed.emit()
	await create_timer(0.24).timeout

	menu._open_settings()
	menu.settings_panel._logs_page()
	_check(menu.settings_panel.log_text.get_theme_stylebox("normal") == VisualTheme.shared().get_stylebox("normal", "TextEdit"), "diagnostics uses shared styles")
	menu.settings_panel._confirm_clear()
	_check(modal.heading.text == "清理日志" and modal.cancel_button.visible, "log deletion has themed confirmation")
	modal.cancel_button.pressed.emit()
	await create_timer(0.24).timeout

	modal.show_progress("下载测试", "正在下载", Callable())
	modal.set_progress(0.0, "等待连接")
	await create_timer(0.24).timeout
	_check(modal.progress.visible and is_zero_approx(modal.progress.value), "shared progress widget starts at zero")
	_capture("progress")
	for viewport in [Vector2i(960, 540), Vector2i(1240, 540), Vector2i(780, 600)]:
		root.size = viewport
		await process_frame
		await process_frame
		_check(root.get_visible_rect().encloses(modal.panel.get_global_rect()), "modal fits landscape viewport " + str(viewport))
	modal.dismiss()
	await create_timer(0.24).timeout
	quit(failures)

func _capture(name_text: String) -> void:
	var directory := OS.get_environment("PRIMITIVE_THEME_CAPTURE")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	var image := root.get_texture().get_image()
	if image != null and not image.is_empty():
		_check(image.save_png(directory.path_join(name_text + ".png")) == OK, "rendered capture " + name_text)
