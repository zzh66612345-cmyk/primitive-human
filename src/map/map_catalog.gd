extends RefCounted

const Config := preload("res://src/map/map_config.gd")
const MAPS := [
	{"id":"valley", "name":"河谷平原", "seed":128304, "terrain":"开阔河谷与冲积台地", "climate":"温和，四季均衡", "water":"蜿蜒主河与浅湖", "forest":"疏林与带状河岸林", "resources":"草地植物与河鱼较多", "building":"宽裕", "difficulty":"容易",
		"shape":[185.0, 32.0, 18.0, Vector2(166,210), 310, 0.0, 0.37, 0, 30]},
	{"id":"forest", "name":"森林河流", "seed":274011, "terrain":"起伏丘陵与林间谷地", "climate":"温润，多云时较湿", "water":"连续河道及林缘湿地", "forest":"茂密阔叶及混交林", "resources":"木材、浆果与林地动物", "building":"林间分散", "difficulty":"普通",
		"shape":[143.0, 48.0, 19.0, Vector2(60,94), 390, 0.15, 0.60, 1, 30]},
	{"id":"lake", "name":"山间湖泊", "seed":863521, "terrain":"两侧山脊环绕缓坡湖盆", "climate":"凉爽，湖边较湿", "water":"大湖与进出水道", "forest":"斜坡混交林", "resources":"淡水鱼与裸露岩石", "building":"集中在湖边台地", "difficulty":"普通",
		"shape":[249.0, 43.0, 15.0, Vector2(254,267), 255, 0.02, 0.86, -2, 33]},
	{"id":"confluence", "name":"双河交汇", "seed":519767, "terrain":"两河夹岸台地", "climate":"温湿，河漫滩明显", "water":"主河与西侧支流交汇", "forest":"河岸疏林与西部树林", "resources":"芦苇、淡水鱼与草场", "building":"宽裕，河岸低地易湿", "difficulty":"普通",
		"shape":[112.0, 24.0, 22.0, Vector2(72,112), 270, 0.04, 0.40, 1, 30]},
	{"id":"canyon", "name":"高山峡谷", "seed":747341, "terrain":"高山、裸岩和狭长峡谷", "climate":"山地区域偏凉", "water":"窄河与小型高差河段", "forest":"小片针叶与高山灌丛", "resources":"岩石多，平地与植物较少", "building":"有限", "difficulty":"困难",
		"shape":[355.0, 63.0, 13.0, Vector2(42,84), 201, -0.11, 0.80, -4, 34]},
	{"id":"north", "name":"寒冷北境", "seed":901421, "terrain":"冰蚀丘陵、北方台地与水湾", "climate":"寒冷，48 天冬季", "water":"细长水湾与河道", "forest":"针叶林为主", "resources":"针叶木材、岩石及冷水鱼", "building":"中等", "difficulty":"困难",
		"shape":[190.0, 37.0, 16.0, Vector2(127,224), 333, 0.05, 0.97, -9, 48]},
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

static func resume_id() -> String:
	if not FileAccess.file_exists(SESSION):
		return ""
	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(SESSION))
	if not entry is Dictionary or entry.get("format") != 1:
		return ""
	var id := str(entry.get("map", ""))
	return id if not find(id).is_empty() else ""

static func remember(id: String) -> Error:
	if find(id).is_empty():
		return ERR_INVALID_PARAMETER
	var temporary := SESSION + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"format":1, "map":id}))
	file.flush()
	var result := file.get_error()
	file.close()
	return DirAccess.rename_absolute(temporary, SESSION) if result == OK else result
