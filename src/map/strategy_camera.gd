extends RefCounted

enum Gesture { NONE, ZOOM, TURN, TILT }

var world: RefCounted
var camera: Camera3D
var centre := Vector2(0, 55)
var desired_centre := centre
var distance := 180.0
var desired_distance := distance
var yaw := -0.60
var desired_yaw := yaw
var pitch := deg_to_rad(55.0)
var desired_pitch := pitch
var minimum_zoom := 14.0
var maximum_zoom := 2850.0
var _touch := {}
var _gesture := Gesture.NONE
var _start_pair := Vector2.ZERO
var _start_midpoint := Vector2.ZERO
var _viewport_height := 540.0
var _mouse_button := 0
var _log_timer := 0.0
var _input_dirty := false
var _pose_applied := false
var ground_elevation := 0.0

func _init(model: RefCounted, view: Camera3D) -> void:
	world = model
	camera = view
	maximum_zoom = world.half * 2.85
	camera.far = world.half * 5.8
	var stream: Dictionary = world.river(80.0)
	centre = Vector2(stream.x - 65.0, 80.0)
	desired_centre = centre

func set_pose(target: Vector2, zoom: float, bearing: float, angle: float) -> void:
	desired_centre = _limit(target)
	desired_distance = clampf(zoom, minimum_zoom, maximum_zoom)
	desired_yaw = wrapf(bearing, -PI, PI)
	desired_pitch = clampf(angle, deg_to_rad(15.0), deg_to_rad(87.0))

func update(delta: float, viewport_height: float) -> void:
	_viewport_height = maxf(200.0, viewport_height)
	_log_timer -= delta
	if _pose_applied and centre.distance_squared_to(desired_centre) <= 0.0004 \
			and absf(distance - desired_distance) <= 0.025 \
			and absf(angle_difference(yaw, desired_yaw)) <= 0.0002 and absf(pitch - desired_pitch) <= 0.0002:
		return
	var ease := 1.0 - exp(-minf(delta,0.05) * 9.3)
	centre = centre.lerp(desired_centre, ease)
	distance = lerpf(distance, desired_distance, ease)
	yaw = lerp_angle(yaw, desired_yaw, ease)
	pitch = lerpf(pitch, desired_pitch, ease)
	ground_elevation = world.height_at(centre.x, centre.y)
	var base_height := ground_elevation
	var water: Dictionary = world.water_info(centre.x, centre.y)
	if water.wet:
		base_height = maxf(base_height, water.level)
	var focus := Vector3(centre.x, base_height + 1.0, centre.y)
	var horizontal := Vector2(sin(yaw), cos(yaw)) * (distance * cos(pitch))
	var coord := _limit(centre + horizontal, 2.5)
	var ground: float = world.height_at(coord.x, coord.y)
	var desired_elevation := focus.y + distance * sin(pitch)
	var clearance: float = ground+8.0
	# Blend the obstacle envelope instead of dropping it at a zoom threshold.
	var clearance_weight:=1.0-smoothstep(28.0,64.0,desired_elevation-ground)
	if clearance_weight>0.0:
		clearance=lerpf(clearance,world.camera_clearance(coord.x,coord.y),clearance_weight)
	var elevation := maxf(desired_elevation, clearance)
	# Raise the camera above intervening terrain along the view ray, including ridges.
	for i in range(1, 11):
		var t := float(i) / 11.0
		var sample := centre.lerp(coord, t)
		var obstacle: float = world.height_at(sample.x, sample.y) + 0.95
		elevation = maxf(elevation, focus.y + (obstacle - focus.y) / t)
	# Keep depth precision at strategic zoom without cutting off nearby geometry.
	camera.near=clampf(distance*0.006,0.30,5.0)
	camera.position = Vector3(coord.x, elevation, coord.y)
	camera.look_at(focus, Vector3.UP)
	_pose_applied = true
	if _input_dirty and _log_timer < 0.0:
		_input_dirty = false
		_log_timer = 2.4
		GameRuntime.log_event("DEBUG", "地图摄像机", "移动或观察姿态变更，距离 %.0f 米，俯角 %d 度" % [distance, int(rad_to_deg(pitch))])

func touch_start(index: int, position: Vector2) -> void:
	if _touch.size() >= 2:
		return
	_touch[index] = position
	_reset_pair()

func touch_end(index: int) -> void:
	if _touch.erase(index):
		_reset_pair()

func cancel_touch() -> void:
	_touch.clear()
	_gesture = Gesture.NONE

func touch_drag(index: int, position: Vector2) -> bool:
	if not _touch.has(index):
		return false
	var previous: Vector2 = _touch[index]
	if _touch.size() == 1:
		_touch[index] = position
		pan(position - previous)
		return true
	var keys := _touch.keys()
	var a0: Vector2 = _touch[keys[0]]
	var b0: Vector2 = _touch[keys[1]]
	_touch[index] = position
	var a1: Vector2 = _touch[keys[0]]
	var b1: Vector2 = _touch[keys[1]]
	var separation := b1 - a1
	var midpoint := (a1 + b1) * 0.5
	if _gesture == Gesture.NONE:
		var scale_score := absf(log(maxf(1.0, separation.length()) / maxf(1.0, _start_pair.length()))) / 0.055
		var turn_score := absf(wrapf(separation.angle() - _start_pair.angle(), -PI, PI)) / 0.122
		var displacement := midpoint - _start_midpoint
		var tilt_score := maxf(0.0, absf(displacement.y) - absf(displacement.x)) / 12.0
		if maxf(scale_score, maxf(turn_score, tilt_score)) < 1.0:
			return true
		if scale_score >= turn_score and scale_score >= tilt_score:
			_gesture = Gesture.ZOOM
		elif turn_score >= tilt_score:
			_gesture = Gesture.TURN
		else:
			_gesture = Gesture.TILT
	var old_pair := b0 - a0
	match _gesture:
		Gesture.ZOOM:
			zoom(old_pair.length() / maxf(1.0, separation.length()))
		Gesture.TURN:
			rotate(wrapf(separation.angle() - old_pair.angle(), -PI, PI))
		Gesture.TILT:
			tilt((midpoint.y - (a0.y + b0.y) * 0.5) / _viewport_height * 2.1)
	return true

func pan(screen_delta: Vector2) -> void:
	var amount := clampf(distance * 0.94 / _viewport_height, 0.016, 8.0)
	var rotation := Vector2(screen_delta.x, screen_delta.y / maxf(0.41, sin(pitch))).rotated(-yaw)
	desired_centre = _limit(desired_centre - rotation * amount)
	_input_dirty = true

func zoom(ratio: float) -> void:
	desired_distance = clampf(desired_distance * clampf(ratio, 0.80, 1.25), minimum_zoom, maximum_zoom)
	_input_dirty = true

func rotate(radians: float) -> void:
	desired_yaw = wrapf(desired_yaw + clampf(radians, -0.23, 0.23), -PI, PI)
	_input_dirty = true

func tilt(radians: float) -> void:
	desired_pitch = clampf(desired_pitch + radians, deg_to_rad(15.0), deg_to_rad(87.0))
	_input_dirty = true

func mouse(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14)
			return true
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_mouse_button = event.button_index if event.pressed else 0
			return true
	if event is InputEventMouseMotion:
		if _mouse_button == MOUSE_BUTTON_LEFT:
			pan(event.relative)
			return true
		if _mouse_button == MOUSE_BUTTON_RIGHT or _mouse_button == MOUSE_BUTTON_MIDDLE:
			rotate(event.relative.x / _viewport_height * 2.2)
			tilt(event.relative.y / _viewport_height * 1.5)
			return true
	return false

func _limit(value: Vector2, edge := 7.0) -> Vector2:
	var bound: float = world.half - edge
	return value.clamp(Vector2(-bound, -bound), Vector2(bound, bound))

func _reset_pair() -> void:
	_gesture = Gesture.NONE
	if _touch.size() == 2:
		var keys := _touch.keys()
		var first: Vector2 = _touch[keys[0]]
		var last: Vector2 = _touch[keys[1]]
		_start_pair = last - first
		_start_midpoint = (last + first) * 0.5
