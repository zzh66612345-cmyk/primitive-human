extends RefCounted

var groups := {}
const WINDOW := 600
var _samples := PackedFloat64Array()
var _next := 0
var _last_usec := -1
var _previous: Array[String] = []

func record(now_usec: int, keys: Array[String]) -> void:
	if _last_usec >= 0:
		var seconds := float(now_usec-_last_usec)/1000000.0
		# The application resets the clock when pausing; foreground stalls remain measurable.
		if seconds > 0.0:
			if "运行" in _previous:
				if _samples.size() < WINDOW:
					_samples.append(seconds)
				else:
					_samples[_next] = seconds
					_next = (_next + 1) % WINDOW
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

func reset_clock() -> void:
	_last_usec = -1
	_previous.clear()
	_samples.clear()
	_next = 0


func recent_mean() -> float:
	if _samples.size() < 8:
		return -1.0
	var sum := 0.0
	for sample in _samples:
		sum += sample
	return _samples.size() / sum

func window_text() -> String:
	if _samples.is_empty():
		return "帧时间、最低、最高、1% Low：未测"
	var ordered := _samples.duplicate()
	ordered.sort()
	var tail := maxi(1, ceili(ordered.size() * 0.01))
	var worst_sum := 0.0
	for i in range(ordered.size() - tail, ordered.size()):
		worst_sum += ordered[i]
	var low := "%.1f" % (tail / worst_sum) if ordered.size() >= 100 else "未测"
	var measured := recent_mean()
	var average := "%.1f" % measured if measured > 0.0 else "未测"
	return "近 %d 帧 · 平均 %s · 最低 %.1f · 最高 %.1f FPS · 1%% Low %s · 最新 %.1f ms" % [
		ordered.size(), average, 1.0 / ordered[-1], 1.0 / ordered[0], low,
		_samples[(_next + WINDOW - 1) % WINDOW] * 1000.0 if _samples.size() == WINDOW else _samples[-1] * 1000.0]
