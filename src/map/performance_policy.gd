extends RefCounted

const DISPLAY := preload("res://src/ui/display_settings.gd")
const THERMAL_NAMES := ["正常", "轻度", "中度", "严重", "危急", "紧急", "关机级"]
const RESOURCE_CAPS := [120, 60, 45, 30]
var bridge: Variant
var activity: Variant
var thermal_status := -1
var memory_kib := -1
var workload := 0
var scale_index := 0
var cap := 60
var _cool_samples := 0
var _slow_samples := 0
var _fast_samples := 0

func _init() -> void:
	if OS.get_name() == "Android" and Engine.has_singleton("AndroidRuntime"):
		var runtime := Engine.get_singleton("AndroidRuntime")
		bridge = JavaClassWrapper.wrap("com.zzh66612345.primitivehuman.PerformanceBridge")
		activity = runtime.getActivity()

func poll_native() -> void:
	if bridge == null or activity == null:
		return
	thermal_status = bridge.thermalStatus(activity)
	memory_kib = bridge.processPssKiB()

func thermal_text() -> String:
	return THERMAL_NAMES[thermal_status] if thermal_status >= 0 and thermal_status < THERMAL_NAMES.size() else "不可用"

func update(prefs: Dictionary, measured_fps: float) -> bool:
	var old := Vector3i(workload, scale_index, cap)
	var mode: int = prefs.mode
	var target_workload := [2, 0, 0, 0][mode] as int
	var heat := 3 if thermal_status >= 3 else (2 if thermal_status >= 2 else (1 if thermal_status == 1 else 0))
	target_workload = maxi(target_workload, heat)
	if target_workload >= workload:
		workload = target_workload
		_cool_samples = 0
	elif thermal_status >= 0:
		_cool_samples += 1
		if _cool_samples >= 8:
			workload = maxi(target_workload, workload - 1)
			_cool_samples = 0
	cap = mini(prefs.fps, RESOURCE_CAPS[workload])
	var requested: int = prefs.scale
	scale_index = maxi(requested, scale_index)
	if not prefs.dynamic:
		scale_index = requested
		_slow_samples = 0
		_fast_samples = 0
	elif measured_fps > 0.0:
		var refresh := DisplayServer.screen_get_refresh_rate()
		var target := minf(float(cap), refresh) if refresh > 0.0 else float(cap)
		_slow_samples = _slow_samples + 1 if measured_fps < target * 0.82 or heat >= 2 else 0
		_fast_samples = _fast_samples + 1 if measured_fps >= target * 0.96 and heat == 0 else 0
		if _slow_samples >= 2:
			scale_index = mini(3, scale_index + 1)
			_slow_samples = 0
		elif _fast_samples >= 4:
			scale_index = maxi(requested, scale_index - 1)
			_fast_samples = 0
	return old != Vector3i(workload, scale_index, cap)

func apply_cap() -> void:
	Engine.max_fps = cap
	if bridge != null and activity != null:
		bridge.requestRefreshRate(activity, cap)
