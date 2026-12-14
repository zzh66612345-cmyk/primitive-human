extends Node

const VisualTheme := preload("res://src/ui/theme.gd")
const Settings := preload("res://src/ui/services/settings.gd")
const Audio := preload("res://src/ui/services/audio.gd")
const Logs := preload("res://src/ui/services/logs.gd")

var settings := Settings.new()
var audio := Audio.new()
var logs := Logs.new()
var scene := "启动"
var _last_update := ""
var _save_timer: Timer

static func ensure(host: Node) -> Node:
	var root := host.get_tree().root
	var existing := root.get_node_or_null("GameRuntime")
	if existing != null:
		return existing
	var runtime := load("res://src/ui/services/runtime.gd").new() as Node
	runtime.name = "GameRuntime"
	root.add_child(runtime)
	return runtime

func _ready() -> void:
	get_tree().root.theme = VisualTheme.shared()
	settings.reload()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.35
	_save_timer.timeout.connect(apply_settings)
	add_child(_save_timer)
	add_child(audio)
	audio.apply(settings.values)
	var updater := get_node_or_null("/root/Updates")
	var version := str(ProjectSettings.get_setting("application/config/version"))
	if updater != null:
		version = updater.current_version
	logs.start(version, settings.values.debug_logs)
	OS.add_logger(logs)
	if updater != null and updater.has_signal("diagnostic"):
		for event in updater.take_diagnostics():
			_update_diagnostic(event)
		updater.diagnostic.connect(_update_diagnostic)
	elif updater != null:
		updater.changed.connect(_update_event.bind(updater))
	log_event("INFO", "启动", "运行服务已启动")

func _exit_tree() -> void:
	settings.save()
	OS.remove_logger(logs)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_node_ready():
		settings.save()

func set_scene(next: String) -> void:
	scene = next
	logs.set_context(scene, settings.values.debug_logs)

func adjust_audio() -> void:
	audio.apply(settings.values)
	_save_timer.start()

func apply_settings() -> bool:
	audio.apply(settings.values)
	logs.set_context(scene, settings.values.debug_logs)
	var result := settings.save()
	if result != OK:
		log_event("ERROR", "设置", "本地设置写入失败（错误码 %s）" % result)
	return result == OK

func log_event(level: String, module: String, message: String) -> void:
	logs.record(level, module, message, get_stack().slice(1, 9))

func report_native_fault(description: String) -> void:
	# Platform diagnostics adapters can report a sanitized summary after launch.
	log_event("FATAL", "安卓平台", description)

func _update_event(updater: Node) -> void:
	if updater.phase == updater.Phase.DOWNLOADING:
		return
	if updater.message == _last_update:
		return
	_last_update = updater.message
	var warning: bool = ["无法", "不兼容", "签名无效", "失败", "中断"].any(func(word): return _last_update.contains(word))
	log_event("WARN" if warning else "INFO", "在线更新", _last_update)

func _update_diagnostic(event: Dictionary) -> void:
	logs.record(event.level, "在线更新", event.message, event.frames, event.time)
