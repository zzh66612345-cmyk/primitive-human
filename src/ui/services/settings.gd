extends RefCounted

const PATH := "user://settings.cfg"
const QUALITY := ["低", "中", "高", "极高"]
const DEFAULTS := {"quality": 1, "music_volume": 100, "sfx_volume": 100, "muted": false, "debug_logs": false}

var values := DEFAULTS.duplicate()

func reload() -> void:
	var config := ConfigFile.new()
	var result := config.load(PATH)
	if result != OK:
		result = config.load(PATH + ".bak")
	if result != OK:
		return
	for key in DEFAULTS:
		var value: Variant = config.get_value("settings", key, DEFAULTS[key])
		if typeof(value) == typeof(DEFAULTS[key]):
			values[key] = value
	values.quality = clampi(values.quality, 0, QUALITY.size() - 1)
	values.music_volume = clampi(values.music_volume, 0, 100)
	values.sfx_volume = clampi(values.sfx_volume, 0, 100)

func save() -> Error:
	var config := ConfigFile.new()
	for key in values:
		config.set_value("settings", key, values[key])
	var result := config.save(PATH + ".tmp")
	if result != OK:
		return result
	if FileAccess.file_exists(PATH):
		result = DirAccess.copy_absolute(PATH, PATH + ".bak")
		if result != OK:
			return result
	return DirAccess.rename_absolute(PATH + ".tmp", PATH)
