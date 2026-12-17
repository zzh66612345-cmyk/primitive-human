extends RefCounted

enum Gesture { NONE, TRANSFORM, TILT }
const DEFAULT_TOUCH := {"pan":1.0,"zoom":1.0,"turn":1.0,"tilt":1.0,"assist":true}
const TOUCH_PATH := "user://touch.cfg"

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
var minimum_zoom := 0.65
var initial_distance := 180.0
var initial_yaw := -0.60
var initial_pitch := deg_to_rad(55.0)
var maximum_zoom := 2850.0
var _touch := {}
var _gesture := Gesture.NONE
var _start_pair := Vector2.ZERO
var _start_midpoint := Vector2.ZERO
var _viewport_height := 540.0
var viewport_size := Vector2(960,540)
var preferences := DEFAULT_TOUCH.duplicate()
var initial_centre := Vector2.ZERO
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
	initial_centre = centre

static func read_preferences()->Dictionary:
	var result:=DEFAULT_TOUCH.duplicate()
	var cfg:=ConfigFile.new()
	if cfg.load(TOUCH_PATH)==OK:
		for key in ["pan","zoom","turn","tilt"]:
			result[key]=clampf(float(cfg.get_value("touch",key,1.0)),0.5,2.0)
		result.assist=bool(cfg.get_value("touch","assist",true))
	return result

static func save_preferences(values:Dictionary)->Error:
	var cfg:=ConfigFile.new()
	for key in DEFAULT_TOUCH:
		cfg.set_value("touch",key,values.get(key,DEFAULT_TOUCH[key]))
	return cfg.save(TOUCH_PATH)

func reset_view()->void:
	set_pose(initial_centre,initial_distance,initial_yaw,initial_pitch)

func set_initial_view(target: Vector2, zoom_value: float, bearing: float, angle: float) -> void:
	initial_centre = target
	initial_distance = zoom_value
	initial_yaw = bearing
	initial_pitch = angle
	reset_view()
	centre = desired_centre
	distance = desired_distance
	yaw = desired_yaw
	pitch = desired_pitch
	_pose_applied = false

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
	var ease := 1.0 - exp(-delta * (18.0 if not _touch.is_empty() else 13.0))
	centre = centre.lerp(desired_centre, ease)
	distance = lerpf(distance, desired_distance, ease)
	yaw = lerp_angle(yaw, desired_yaw, ease)
	pitch = lerpf(pitch, desired_pitch, ease)
	ground_elevation = world.height_at(centre.x, centre.y)
	var base_height := ground_elevation
	var water: Dictionary = world.water_info(centre.x, centre.y)
	if water.wet:
		base_height = maxf(base_height, water.level)
	var focus_height := 1.0
	# When zooming directly into the adult's anchor, ease toward the face.
	# Ordinary map pan/zoom remains unconstrained by the character.
	if world.adult_start.is_finite():
		var anchor_weight := 1.0-smoothstep(0.25,1.25,centre.distance_to(world.adult_start))
		focus_height += 0.44*anchor_weight*(1.0-smoothstep(1.5,3.5,distance))
	var focus := Vector3(centre.x, base_height + focus_height, centre.y)
	var horizontal := Vector2(sin(yaw), cos(yaw)) * (distance * cos(pitch))
	var coord := _limit(centre + horizontal, 2.5)
	var ground: float = world.height_at(coord.x, coord.y)
	var desired_elevation := focus.y + distance * sin(pitch)
	var close_weight := smoothstep(3.0,18.0,distance)
	var clearance: float = ground+lerpf(0.20,8.0,close_weight)
	# Blend the obstacle envelope instead of dropping it at a zoom threshold.
	var clearance_weight:=1.0-smoothstep(28.0,64.0,desired_elevation-ground)
	if clearance_weight>0.0:
		clearance=lerpf(clearance,maxf(clearance,world.camera_clearance(coord.x,coord.y)-3.7+lerpf(0.20,3.7,close_weight)),clearance_weight)
	var elevation := maxf(desired_elevation, clearance)
	# Raise the camera above intervening terrain along the view ray, including ridges.
	for i in range(1, 11):
		var t := float(i) / 11.0
		var sample := centre.lerp(coord, t)
		var obstacle: float = world.height_at(sample.x, sample.y) + lerpf(0.06,0.95,close_weight)
		elevation = maxf(elevation, focus.y + (obstacle - focus.y) / t)
	# Keep depth precision at strategic zoom without cutting off nearby geometry.
	camera.near=clampf(distance*0.006,0.025,5.0)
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
		var scale_delta := absf(log(maxf(1.0, separation.length()) / maxf(1.0, _start_pair.length())))
		var turn_delta := absf(wrapf(separation.angle() - _start_pair.angle(), -PI, PI))
		var displacement := midpoint - _start_midpoint
		# Vertical parallel motion is tilt; pinch, rotation and translation
		# share a transform so they can be combined without lifting fingers.
		if absf(displacement.y)>12.0 and absf(displacement.y)>absf(displacement.x)*1.6 and scale_delta<0.075 and turn_delta<0.13:
			_gesture=Gesture.TILT
		elif scale_delta>0.055 or turn_delta>0.122 or absf(displacement.x)>10.0 or displacement.length()>24.0:
			_gesture=Gesture.TRANSFORM
		else:
			return true
	var old_pair := b0 - a0
	var old_mid := (a0+b0)*0.5
	if _gesture==Gesture.TILT:
		tilt((midpoint.y-old_mid.y)/_viewport_height*2.1)
	else:
		var anchor:=desired_centre+_ground_offset(old_mid)
		zoom(old_pair.length()/maxf(1.0,separation.length()))
		rotate(wrapf(separation.angle()-old_pair.angle(),-PI,PI))
		var target:=anchor-_ground_offset(midpoint)
		desired_centre=_limit(desired_centre+(target-desired_centre)*float(preferences.pan))
	return true

# Perspective projection onto the horizontal focus plane, using desired pose
# rather than delayed rendered pose. Near the horizon bound the ray distance.
func _ground_offset(point:Vector2)->Vector2:
	var ndc:Vector2=(point/Vector2(maxf(1.0,viewport_size.x),maxf(1.0,viewport_size.y))-Vector2(0.5,0.5))*2.0
	var half_fov:=tan(deg_to_rad(camera.fov*0.5))
	var h:=Vector2(sin(desired_yaw),cos(desired_yaw))
	var right:=Vector2(cos(desired_yaw),-sin(desired_yaw))
	var down:=ndc.y*half_fov
	var horizontal:=ndc.x*half_fov*viewport_size.x/maxf(1.0,viewport_size.y)
	var t:=desired_distance*sin(desired_pitch)/maxf(0.18,sin(desired_pitch)+down*cos(desired_pitch))
	return h*(desired_distance*cos(desired_pitch)+t*(-cos(desired_pitch)+down*sin(desired_pitch)))+right*t*horizontal

func focus_at(point:Vector2)->void:
	desired_centre=_limit(desired_centre+_ground_offset(point))
	_input_dirty=true

func pan(screen_delta: Vector2) -> void:
	var amount := clampf(distance * 0.94 / _viewport_height, 0.001, 8.0)
	var rotation := Vector2(screen_delta.x, screen_delta.y / maxf(0.41, sin(pitch))).rotated(-yaw)
	desired_centre = _limit(desired_centre - rotation * amount * float(preferences.pan))
	_input_dirty = true

func zoom(ratio: float) -> void:
	desired_distance = clampf(desired_distance * pow(clampf(ratio, 0.80, 1.25),float(preferences.zoom)), minimum_zoom, maximum_zoom)
	_input_dirty = true

func rotate(radians: float) -> void:
	desired_yaw = wrapf(desired_yaw + clampf(radians * float(preferences.turn), -0.23, 0.23), -PI, PI)
	_input_dirty = true

func tilt(radians: float) -> void:
	desired_pitch = clampf(desired_pitch + radians * float(preferences.tilt), deg_to_rad(15.0), deg_to_rad(87.0))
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
