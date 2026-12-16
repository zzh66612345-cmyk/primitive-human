extends RefCounted

const Config := preload("res://src/map/map_config.gd")
const MAPS := [
	{"id":"valley", "name":"河谷平原", "seed":128304, "terrain":"开阔河谷与冲积台地", "climate":"温和，四季均衡", "water":"蜿蜒主河与浅湖", "forest":"连片密林、河岸林与开阔草甸", "resources":"草地植物与河鱼较多", "building":"宽裕", "difficulty":"容易",
		"shape":[265.0, 38.0, 32.0, Vector2(250,340), 310, 0.0, 0.37, 0, 30]},

]
const SESSION := "user://map-session.json"

static func find(id: String) -> Dictionary:
	for item in MAPS:
		if item.id == id:
			return item
	return {}

static func settings(id: String) -> Resource:
	var result := Config.new()
	var item := find(id)
	if item.is_empty():
		return result
	var shape: Array = item.shape
	# Keep the V0.8.1 benchmark landscape reproducible for same-device comparisons.
	result.profile_id = "" if id == "valley" else id
	result.mountain_height = shape[0]
	result.hill_height = shape[1]
	result.river_half_width = shape[2]
	result.lake_radius = shape[3]
	result.forest_density = shape[4]
	result.canopy_bias = shape[5]
	result.pine_fraction = shape[6]
	result.temperature_offset = shape[7]
	result.winter_days = shape[8]
	result.has_tributary = id == "confluence"
	return result

static func stored_id() -> String:
	if not FileAccess.file_exists(SESSION):
		return ""
	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(SESSION))
	if not entry is Dictionary or entry.get("format") != 1:
		return ""
	var id := str(entry.get("map", ""))
	return id

static func resume_id() -> String:
	var id := stored_id()
	return id if not find(id).is_empty() else ""

static func has_retired_session() -> bool:
	return not stored_id().is_empty() and resume_id().is_empty()

static func remember(id: String) -> Error:
	if find(id).is_empty():
		return ERR_INVALID_PARAMETER
	if has_retired_session():
		var backup := SESSION + ".retired-" + stored_id().validate_filename() + ".bak"
		if not FileAccess.file_exists(backup):
			var copy_error := DirAccess.copy_absolute(SESSION, backup)
			if copy_error != OK:
				return copy_error
	var temporary := SESSION + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"format":1, "map":id}))
	file.flush()
	var result := file.get_error()
	file.close()
	return DirAccess.rename_absolute(temporary, SESSION) if result == OK else result
