extends RefCounted

const PATH := "user://display.cfg"
const FPS := [30,60,90,120]
const SCALES := [1.0,0.85,0.70,0.50]
const SCALE_NAMES := ["原生分辨率（100%）","85% 渲染比例","70% 渲染比例","50% 渲染比例"]

static func read() -> Dictionary:
	var config := ConfigFile.new()
	config.load(PATH)
	var fps: int = int(config.get_value("display","fps",60))
	return {"fps":fps if fps in FPS else 60,"scale":clampi(int(config.get_value("display","scale",0)),0,3)}

static func save(values: Dictionary) -> Error:
	var config := ConfigFile.new()
	var fps: int = int(values.get("fps",60))
	config.set_value("display","fps",fps if fps in FPS else 60)
	config.set_value("display","scale",clampi(int(values.get("scale",0)),0,3))
	return config.save(PATH)

static func apply_cap(values: Dictionary) -> void:
	var fps: int = int(values.get("fps",60))
	Engine.max_fps = fps if fps in FPS else 60

static func window_pixels(fallback: Vector2i) -> Vector2i:
	var pixels := DisplayServer.window_get_size()
	if pixels.x < 2 or pixels.y < 2:
		pixels = fallback
	return Vector2i(maxi(2,pixels.x),maxi(2,pixels.y))

static func render_pixels(pixels: Vector2i, scale_index: int) -> Vector2i:
	var factor: float = SCALES[clampi(scale_index,0,3)]
	return Vector2i(maxi(2,roundi(pixels.x*factor)),maxi(2,roundi(pixels.y*factor)))

static func refresh_text() -> String:
	var hz := DisplayServer.screen_get_refresh_rate()
	return "%.0f Hz" % hz if hz > 0.0 else "系统未报告"
