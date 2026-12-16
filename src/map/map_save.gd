extends RefCounted
## Explicit single-slot save, separate from the legacy map selection marker.
const PATH := "user://valley-game.save"
const Catalog := preload("res://src/map/map_catalog.gd")

static func read() -> Dictionary:
	for path in [PATH,PATH+".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var file:=FileAccess.open(path,FileAccess.READ)
		if file==null or file.get_length()>32*1024*1024:
			continue
		var data:Variant=file.get_var(false)
		if data is Dictionary and valid(data):
			return data
	return {}

static func valid(data:Dictionary)->bool:
	if data.get("format")!=1 or Catalog.find(str(data.get("map",""))).is_empty():
		return false
	if not data.get("seed") is int or not data.get("day") is float or not data.get("speed") is float:
		return false
	if not is_finite(data.day) or data.day<0.0 or data.day>1000000.0 or not data.speed in [0.0,1.0,5.0,20.0]:
		return false
	if not data.get("centre") is Vector2 or not data.centre.is_finite():
		return false
	for key in ["distance","yaw","pitch"]:
		if not data.get(key) is float or not is_finite(data[key]):
			return false
	if not data.get("records") is Dictionary or data.records.size()!=12:
		return false
	for kind in data.records:
		if not data.records[kind] is Array or data.records[kind].size()>10000:
			return false
		for item in data.records[kind]:
			if not item is Dictionary:
				return false
			for key in ["position","anchor"]:
				if not item.get(key) is Vector3 or not item[key].is_finite():
					return false
			for key in ["scale","heading","phase","motion"]:
				if not item.get(key) is float or not is_finite(item[key]):
					return false
			if item.scale<=0.0 or item.scale>3.0:
				return false
			if not item.get("id") is int or item.id<1 or not item.get("group") is int or item.group<1:
				return false
			if not item.get("born_day") is float or not is_finite(item.born_day) or not item.get("health_ratio") is float or not is_finite(item.health_ratio) or item.health_ratio<0.0 or item.health_ratio>1.0:
				return false
	return true

static func write(data:Dictionary)->Error:
	if not valid(data):
		return ERR_INVALID_DATA
	var temp:=PATH+".tmp"
	var file:=FileAccess.open(temp,FileAccess.WRITE)
	if file==null:
		return FileAccess.get_open_error()
	file.store_var(data,false)
	file.flush()
	var result:=file.get_error()
	file.close()
	if result!=OK:
		return result
	if FileAccess.file_exists(PATH):
		result=DirAccess.copy_absolute(PATH,PATH+".bak")
		if result!=OK:
			return result
	return DirAccess.rename_absolute(temp,PATH)
