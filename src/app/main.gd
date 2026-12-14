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
		Updates.reject_trial()
		_show_recovery()
		return
	var menu := scene.instantiate()
	get_tree().root.add_child(menu)
	if menu.get("boot_ready") != true:
		menu.queue_free()
		Updates.reject_trial()
		_show_recovery()
		return
	hide()
	await get_tree().create_timer(1.5).timeout
	Updates.confirm_boot()
	queue_free()

func _show_recovery() -> void:
	modulate.a = 1.0
	var recovery := preload("res://src/ui/modal.gd").new()
	add_child(recovery)
	recovery.show_message("恢复更新", "新资源无法启动。重新打开游戏后将使用上一可运行版本。",
		"立即重启", Updates.restart, "退出并手动重启", func(): get_tree().quit())
