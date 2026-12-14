extends RefCounted
## Main-thread cache. Packed instance data and renderer resources remain owned by the map.
const MAX_BYTES := 20 * 1024 * 1024
const MAX_ENTRIES := 96
var bytes := 0
var hits := 0
var _entries := {}

func get_value(key: Vector3i) -> Variant:
	if not _entries.has(key):
		return null
	var entry: Dictionary = _entries[key]
	_entries.erase(key)
	_entries[key] = entry
	hits += 1
	return entry.value

func put(key: Vector3i, value: Variant, cost: int) -> void:
	if cost > MAX_BYTES:
		return
	if _entries.has(key):
		bytes -= int(_entries[key].cost)
		_entries.erase(key)
	_entries[key] = {"value":value, "cost":cost}
	bytes += cost
	while bytes > MAX_BYTES or _entries.size() > MAX_ENTRIES:
		var oldest: Vector3i = _entries.keys().front()
		bytes -= int(_entries[oldest].cost)
		_entries.erase(oldest)
