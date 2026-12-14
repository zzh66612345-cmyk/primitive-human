extends Logger

const DIRECTORY := "user://diagnostics"
const CURRENT := DIRECTORY + "/current.jsonl"
const PREVIOUS := DIRECTORY + "/previous.jsonl"
const EXPORT := DIRECTORY + "/primitive-human-log.txt"
const LIMIT := 384 * 1024
const LEVELS := ["DEBUG", "INFO", "WARN", "ERROR", "FATAL"]

var _lock := Mutex.new()
var _redactions: Array[RegEx] = []
var _operations: Array[String] = []
var _version := ""
var _device := ""
var _scene := "启动"
var _debug := false

func start(version: String, verbose: bool) -> void:
	_version = version
	_device = "%s · %s %s" % [OS.get_model_name(), OS.get_name(), OS.get_version()]
	_debug = verbose
	for pattern in [
		"(?is)-----BEGIN [^-]*(?:PRIVATE KEY|OPENSSH)[^-]*-----.*?(?:-----END [^-]+-----|$)",
		"(?i)(?:github_pat_|gh[pousr]_)[A-Za-z0-9_]+",
		"(?i)(?:https?|content|file)://[^\\s]+",
		"(?i)(?:authorization|cookie|secret|password|passwd|token|api[_ -]?key|private[_ -]?key|keystore)(?:[a-z0-9_ -]*[:=]|\\s+)[^\\r\\n,;]+",
		"(?i)\\bbearer[ \\t]+[A-Za-z0-9._~+/=-]+",
		"(?i)\\beyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+",
	]:
		var filter := RegEx.create_from_string(pattern)
		if filter != null:
			_redactions.append(filter)
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	if FileAccess.file_exists(CURRENT):
		DirAccess.rename_absolute(CURRENT, PREVIOUS)

func set_context(scene: String, verbose: bool) -> void:
	_lock.lock()
	_scene = scene
	_debug = verbose
	_lock.unlock()

func record(level: String, module: String, message: String, frames: Array = [], occurred_at := -1.0) -> void:
	var source := ""
	var stack: Array[String] = []
	for frame in frames.slice(0, 8):
		var location := "%s:%s" % [frame.get("source", ""), frame.get("line", 0)]
		if source.is_empty():
			source = location
		stack.append("%s @ %s" % [frame.get("function", ""), location])
	_store(level, module, message, source, stack, occurred_at)

func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	var frames: Array[String] = []
	var source := "%s:%d" % [file, line]
	for trace in script_backtraces:
		for frame_index in mini(trace.get_frame_count(), 8 - frames.size()):
			var frame_source := "%s:%d" % [trace.get_frame_file(frame_index), trace.get_frame_line(frame_index)]
			if frames.is_empty():
				source = frame_source
			frames.append("%s @ %s" % [trace.get_frame_function(frame_index), frame_source])
	var description := rationale if not rationale.is_empty() else code
	_store("WARN" if error_type == 1 else "ERROR", "引擎", "%s · %s" % [function, description], source, frames)

func _log_message(_message: String, _error: bool) -> void:
	# Arbitrary stdout can contain user data. Modules send diagnostic events explicitly.
	pass

func _store(level: String, module: String, message: String, source: String, stack: Array[String], occurred_at := -1.0) -> void:
	if level not in LEVELS:
		return
	_lock.lock()
	if level == "DEBUG" and not _debug:
		_lock.unlock()
		return
	var ticks := occurred_at if occurred_at >= 0.0 else Time.get_unix_time_from_system()
	var stamp := Time.get_datetime_string_from_unix_time(int(ticks), true) + ".%03dZ" % int(fmod(ticks, 1.0) * 1000.0)
	var safe_message := _redact(message)
	var entry := {
		"time": stamp, "level": level, "module": _redact(module), "message": safe_message,
		"version": _version, "device": _redact(_device), "scene": _redact(_scene),
		"source": _redact(source), "stack": _redact("\n".join(stack)),
		"recent": _operations.duplicate() if level in ["WARN", "ERROR", "FATAL"] else [],
	}
	if level in ["INFO", "DEBUG"]:
		_operations.append("%s · %s" % [entry.module, safe_message.left(160)])
		if _operations.size() > 12:
			_operations.pop_front()
	var file := FileAccess.open(CURRENT, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(CURRENT, FileAccess.WRITE)
	if file != null:
		file.seek_end()
		var line := JSON.stringify(entry) + "\n"
		if file.get_length() + line.to_utf8_buffer().size() > LIMIT:
			file.seek(file.get_length() - mini(file.get_length(), LIMIT / 2))
			file.get_line()
			var keep := file.get_buffer(file.get_length() - file.get_position())
			file.close()
			file = FileAccess.open(CURRENT, FileAccess.WRITE)
			if file != null:
				file.store_buffer(keep)
		if file != null:
			file.store_string(line)
			file.flush()
			file.close()
	_lock.unlock()

func _redact(text: String) -> String:
	for regex in _redactions:
		text = regex.sub(text, "[已隐藏]", true)
	return text.left(1400)

func entries(previous: bool) -> Array[Dictionary]:
	_lock.lock()
	var path := PREVIOUS if previous else CURRENT
	var content := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	_lock.unlock()
	var result: Array[Dictionary] = []
	var parser := JSON.new()
	for line in content.split("\n", false):
		if parser.parse(line) == OK and parser.data is Dictionary:
			result.append(parser.data)
	return result

func formatted(entry: Dictionary) -> String:
	var result := "[%s] %s %s · %s · %s\n%s · %s" % [entry.time, entry.level, entry.module,
		entry.scene, entry.version, entry.device, entry.message]
	if not str(entry.source).is_empty():
		result += "\n位置 " + entry.source
	if not str(entry.stack).is_empty():
		result += "\n" + entry.stack
	if not entry.recent.is_empty():
		result += "\n此前操作 " + " → ".join(entry.recent)
	return result

func export_text(content: String) -> bool:
	var file := FileAccess.open(EXPORT, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(content)
	file.flush()
	return file.get_error() == OK

func clear() -> bool:
	_lock.lock()
	var ok := true
	for path in [CURRENT, PREVIOUS, EXPORT]:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			ok = false
	_operations.clear()
	_lock.unlock()
	return ok
