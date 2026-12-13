extends Control

func _enter_tree() -> void:
	TranslationServer.set_locale("zh_CN")

func _ready() -> void:
	Updates.check.call_deferred()
	await get_tree().create_timer(0.55).timeout
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "modulate:a", 0.0, 0.65)
	await tween.finished
	if Updates.reboot_required:
		_show_recovery()
		return
	var scene := load("res://src/ui/menu.tscn") as PackedScene
	if scene == null:
		_show_recovery()
		Updates.reject_trial()
		return
	var menu := scene.instantiate()
	get_tree().root.add_child(menu)
	if menu.get("boot_ready") != true:
		menu.queue_free()
		_show_recovery()
		Updates.reject_trial()
		return
	hide()
	await get_tree().create_timer(1.5).timeout
	Updates.confirm_boot()
	queue_free()

func _show_recovery() -> void:
	modulate.a = 1.0
	$Center/Title.text = "原始人"
	var retry := Button.new()
	retry.text = "重启以恢复更新"
	retry.add_theme_font_override("font", preload("res://assets/fonts/PrimitiveHumanUI.otf"))
	retry.custom_minimum_size = Vector2(240, 50)
	add_child(retry)
	retry.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	retry.position.y -= 75
	retry.pressed.connect(Updates.restart)

func _input(event: InputEvent) -> void:
	if Updates.reboot_required and event.is_action_pressed("ui_cancel"):
		get_tree().quit()
