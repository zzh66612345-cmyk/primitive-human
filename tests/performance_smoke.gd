extends SceneTree

const Prefs := preload("res://src/ui/display_settings.gd")
const Stats := preload("res://src/map/frame_stats.gd")
var errors := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:
		errors += 1

func _run() -> void:
	expect(Prefs.FPS == [30,60,90,120],"four FPS caps")
	var pixels := Vector2i(3200,1440)
	expect(Prefs.render_pixels(pixels,0)==pixels,"native resolution not reduced by quality")
	expect(Prefs.render_pixels(pixels,2)==Vector2i(2240,1008),"explicit 70 percent option")
	expect(Prefs.save({"fps":120,"scale":0})==OK,"save display settings")
	var values := Prefs.read()
	Prefs.apply_cap(values)
	expect(values.fps==120 and Engine.max_fps==120,"120 FPS cap persists and applies")
	var stats := Stats.new()
	var a: Array[String] = ["阶段/静止","画质/低"]
	var b: Array[String] = ["阶段/移动","画质/高"]
	for i in 61:
		stats.record(i*16667,a)
	stats.record(61*16667,b)
	for i in range(1,31):
		stats.record(61*16667+i*33333,b)
	expect(absf(stats.mean("阶段/静止")-60.0)<0.1,"measured idle mean")
	expect(absf(stats.mean("阶段/移动")-30.0)<0.1,"measured moving mean")
	expect(stats.caption("天气/下雪")=="未测","unsampled states not invented")
	Prefs.save({"fps":60,"scale":0})
	Prefs.apply_cap(Prefs.read())
	quit(errors)
