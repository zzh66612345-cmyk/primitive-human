extends RefCounted

var groups := {}
var _last_usec := -1
var _previous: Array[String] = []

func record(now_usec: int, keys: Array[String]) -> void:
	if _last_usec >= 0:
		var seconds := float(now_usec-_last_usec)/1000000.0
		# Count frame stalls, except long background/resume gaps.
		if seconds > 0.0 and seconds <= 5.0:
			for key in _previous:
				var item: Dictionary = groups.get(key,{"frames":0,"seconds":0.0})
				item.frames += 1
				item.seconds += seconds
				groups[key] = item
	_last_usec = now_usec
	_previous = keys.duplicate()

func mean(key: String) -> float:
	var item: Dictionary = groups.get(key,{})
	if item.is_empty() or float(item.seconds)<0.5:
		return -1.0
	return float(item.frames)/float(item.seconds)

func caption(key: String) -> String:
	var value := mean(key)
	return "%.1f" % value if value >= 0.0 else "未测"

func line(prefix: String,names: Array) -> String:
	var parts: PackedStringArray = []
	for name in names:
		parts.append(str(name)+" "+caption(prefix+str(name)))
	return " / ".join(parts)
