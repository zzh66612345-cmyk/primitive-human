extends Node3D

# Temperate test ecosystem. One simulation day = 60 seconds at normal speed.
# Animals persist throughout the year; only their activity changes.
const Nature := preload("res://src/map/nature_meshes.gd")
const SPECIES := {
	"cow": ["牛（原牛）", 20, "meadow"], "sheep": ["羊（野羊）", 26, "slope"],
	"pig": ["猪（野猪）", 20, "forest"], "dog": ["狗", 8, "meadow"],
	"wolf": ["狼", 12, "forest"], "rabbit": ["兔", 38, "meadow"],
	"fish": ["鱼", 44, "water"], "wheat": ["野生小麦", 90, "meadow"],
	"barley": ["野生大麦", 85, "slope"], "berries": ["浆果", 70, "forest"],
	"apple": ["野生苹果树", 36, "forest"], "strawberry": ["草莓", 75, "meadow"],
}
const ANIMALS := ["cow", "sheep", "pig", "dog", "wolf", "rabbit", "fish"]
const SEASONS := ["春季", "夏季", "秋季", "冬季"]
const WEATHERS := ["晴天", "多云", "下雨", "雾天", "下雪", "雷雨"]
const DAYS_PER_SEASON := 30
const DAY_SECONDS := 60.0
var world: RefCounted
var records := {}
var batches := {}
var material := StandardMaterial3D.new()
var day := 0.0
var speed := 1.0
var season := 0
var weather := 0
var temperature := 12
var _weather_slot := -1
var _render_age := 0.0
var _focus := Vector3.ZERO
var _quality := 1
var _rng := RandomNumberGenerator.new()

func start(data: RefCounted) -> void:
	world = data
	_rng.seed = int(world.map_seed) ^ 381721
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for kind in SPECIES:
		var items: Array[Dictionary] = []
		for i in int(SPECIES[kind][1]):
			var position := _spawn(str(kind), i)
			if position == Vector3.INF:
				continue
			var angle := _rng.randf_range(0.0, TAU)
			items.append({"position":position, "heading":angle, "scale":_rng.randf_range(0.82, 1.16), "phase":_rng.randf_range(0, TAU)})
		records[kind] = items
		var bundle := MultiMesh.new()
		bundle.transform_format = MultiMesh.TRANSFORM_3D
		bundle.mesh = _model(str(kind), 0)
		bundle.instance_count = items.size()
		bundle.visible_instance_count = 0
		bundle.custom_aabb = AABB(Vector3(-world.half, -15, -world.half), Vector3(world.half * 2, 450, world.half * 2))
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = bundle
		batch.material_override = material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
		batches[kind] = bundle
	_refresh_climate(true)
	_render()
	GameRuntime.log_event("INFO", "自然生态", "已生成12类物种，数量 %d；地形种子 %d" % [total_count(), world.map_seed])

func total_count() -> int:
	var total := 0
	for kind in records:
		total += records[kind].size()
	return total

func _spawn(kind: String, index: int) -> Vector3:
	if kind == "fish":
		for attempt in 70:
			var z: float = _rng.randf_range(-world.half + 15.0, world.half - 15.0)
			var river: Dictionary = world.river(z)
			var x: float = river.x + _rng.randf_range(-river.left * 0.65, river.right * 0.65)
			var water: Dictionary = world.water_info(x, z)
			if water.wet and water.depth > 0.6:
				return Vector3(x, water.level - 0.10, z)
		return Vector3.INF
	var habitat: String = SPECIES[kind][2]
	for attempt in 140:
		var x: float = _rng.randf_range(-world.half + 12, world.half - 12)
		var z: float = _rng.randf_range(-world.half + 12, world.half - 12)
		var h: float = world.height_at(x, z)
		var slope: float = world.normal_at(x, z).y
		var wet: float = world.moisture(x, z)
		var bank: float = world.bank_distance(x, z)
		if bank < 12.0 or h > 192.0 or slope < 0.78:
			continue
		if habitat == "forest" and (wet < 0.46 or slope < 0.84):
			continue
		if habitat == "meadow" and (slope < 0.92 or wet > 0.77):
			continue
		if habitat == "slope" and slope > 0.985:
			continue
		return Vector3(x, h, z)
	return Vector3.INF

func clock_text() -> String:
	return "第%d年 · %s 第%d天" % [floori(day / 120.0) + 1, SEASONS[season], posmod(floori(day), DAYS_PER_SEASON) + 1]

func weather_text() -> String:
	return "%s · %d°C" % [WEATHERS[weather], temperature]

func stage(kind: String) -> String:
	match kind:
		"wheat", "barley":
			return ["发芽", "成熟", "枯萎", "种子休眠"][season]
		"berries":
			return ["萌芽", "结果", "少量果实", "休眠"][season]
		"apple":
			return ["开花", "生长", "成熟", "落叶休眠"][season]
		"strawberry":
			return ["开花", "结果", "生长", "休眠"][season]
		_:
			return "活动减少" if season == 3 else "正常活动"

func set_day(value: float) -> void:
	day = maxf(0.0, value)
	_refresh_climate(true)
	_render_age = 0.0

func next_season() -> void:
	set_day((floori(day / DAYS_PER_SEASON) + 1) * DAYS_PER_SEASON)

func next_weather() -> void:
	# Move to the next deterministic weather interval (test control).
	set_day((floori(day * 4.0) + 1) / 4.0)

func advance(delta: float, focus_position: Vector3, tier: int) -> bool:
	_focus = focus_position
	_quality = tier
	day += delta * speed / DAY_SECONDS
	var changed := _refresh_climate()
	_render_age += delta
	if _render_age >= 0.16:
		_move_animals(minf(_render_age, 0.5) * speed)
		_render_age = 0.0
		_render()
	return changed

func _refresh_climate(force := false) -> bool:
	var next := posmod(floori(day / DAYS_PER_SEASON), 4)
	var slot := floori(day * 4.0)
	if not force and slot == _weather_slot and season == next:
		return false
	var season_changed := season != next or _weather_slot < 0
	season = next
	_weather_slot = slot
	var r := RandomNumberGenerator.new()
	r.seed = int(world.map_seed) ^ (slot * 19349663) ^ 82671
	var choices: Array = [[0,0,1,1,2,2,3,5], [0,0,0,1,2,5,5], [0,1,1,2,2,3,5], [0,1,1,3,4,4,4]][season]
	weather = int(choices[r.randi_range(0, choices.size() - 1)])
	temperature = int([13, 25, 10, -4][season]) + r.randi_range(-3, 4)
	if weather == 4:
		temperature = mini(0, temperature)
	if season_changed:
		for kind in batches:
			if kind not in ANIMALS:
				batches[kind].mesh = _model(str(kind), season)
	GameRuntime.log_event("INFO", "季节天气", clock_text() + " · " + weather_text())
	return true

func _move_animals(dt: float) -> void:
	if dt <= 0.0:
		return
	var factor := 0.48 if season == 3 else 1.0
	if weather in [2, 4, 5]:
		factor *= 0.70
	for kind in ANIMALS:
		var pace: float = {"cow":0.55,"sheep":0.65,"pig":0.75,"dog":1.15,"wolf":1.25,"rabbit":0.9,"fish":0.55}[kind]
		for item in records[kind]:
			var p: Vector3 = item.position
			var heading: float = item.heading + sin(day * 7.0 + float(item.phase)) * 0.21 * dt
			var step := Vector3(sin(heading), 0.0, cos(heading)) * minf(dt * pace * factor, 4.0)
			var q := p + step
			if absf(q.x) > world.half - 8.0 or absf(q.z) > world.half - 8.0:
				item.heading = heading + PI * 0.75
				continue
			var water: Dictionary = world.water_info(q.x, q.z)
			if kind == "fish":
				if not water.wet or water.depth < 0.5:
					item.heading = heading + PI * 0.7
					continue
				q.y = water.level - 0.10 + 0.09 * sin(day * 90.0 + float(item.phase))
			else:
				if water.wet or world.bank_distance(q.x, q.z) < 4.0 or world.normal_at(q.x, q.z).y < 0.76:
					item.heading = heading + PI * 0.72
					continue
				q.y = world.height_at(q.x, q.z)
			item.position = q
			item.heading = heading

func _render() -> void:
	var reach: float = [180.0, 260.0, 380.0, 500.0][clampi(_quality, 0, 3)]
	for kind in records:
		var mesh: MultiMesh = batches[kind]
		var n := 0
		var limit := reach * (2.0 if kind == "apple" else 1.0)
		for item in records[kind]:
			var p: Vector3 = item.position
			if Vector2(p.x - _focus.x, p.z - _focus.z).length_squared() > limit * limit:
				continue
			var basis := Basis(Vector3.UP, float(item.heading)).scaled(Vector3.ONE * float(item.scale))
			mesh.set_instance_transform(n, Transform3D(basis, p))
			n += 1
		mesh.visible_instance_count = n

static func _part(s: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, radius: Vector3, colour: Color) -> void:
	Nature._blob(s, p, radius, 8, 5, [colour, colour.darkened(0.13), colour.lightened(0.10)], rng, false)

static func _model(kind: String, phase: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + SPECIES.keys().find(kind) * 91
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind in ANIMALS and kind != "fish":
		var fur: Color = Color({"cow":"#755039","sheep":"#ddd2b9","pig":"#624635","dog":"#bd9360","wolf":"#777b75","rabbit":"#9a8062"}[kind])
		var scale_f: float = {"cow":1.4,"sheep":0.83,"pig":0.78,"dog":0.58,"wolf":0.78,"rabbit":0.24}[kind]
		var body := Vector3(0.39, 0.38, 0.78) * scale_f
		var h := scale_f * 0.72
		if kind == "rabbit":
			body = Vector3(0.49, 0.56, 0.75) * scale_f
			h = scale_f * 0.58
		_part(s, rng, Vector3(0,h,0), body, fur)
		_part(s, rng, Vector3(0,h+scale_f*0.17,scale_f*0.70), Vector3(0.27,0.29,0.34)*scale_f, fur.darkened(0.09))
		_part(s, rng, Vector3(0,h+scale_f*0.09,scale_f*0.97), Vector3(0.19,0.17,0.22)*scale_f, Color("#604c3d") if kind != "pig" else Color("#a17b65"))
		for x in [-0.26, 0.26]:
			for z in [-0.48, 0.45]:
				_part(s,rng,Vector3(x*scale_f,h*0.39,z*scale_f),Vector3(0.10,h/scale_f*0.50,0.11)*scale_f,fur.darkened(0.32))
			var ear_h := 0.53 if kind == "rabbit" else 0.18
			_part(s,rng,Vector3(x*scale_f*0.80,h+(0.28+ear_h)*scale_f,0.70*scale_f),Vector3(0.085,ear_h,0.11)*scale_f,fur.darkened(0.15))
			if kind in ["cow","sheep"]:
				_part(s,rng,Vector3(x*scale_f*1.32,h+0.40*scale_f,0.68*scale_f),Vector3(0.17,0.11,0.09)*scale_f,Color("#c0ad8c"))
			_part(s,rng,Vector3(x*scale_f*0.95,h+0.22*scale_f,0.89*scale_f),Vector3.ONE*0.034*scale_f,Color("#201a16"))
		_part(s,rng,Vector3(0,h+0.04*scale_f,-0.89*scale_f),Vector3(0.09,0.11,0.28)*scale_f,fur.darkened(0.16))
	elif kind == "fish":
		_part(s,rng,Vector3.ZERO,Vector3(0.10,0.12,0.38),Color("#728b82"))
		Nature._tri(s,Vector3(0,0,-0.25),Vector3(0,0.22,-0.52),Vector3(0,-0.22,-0.52),Color("#526f69"))
	elif kind == "apple":
		Nature._wood(s,[Vector3.ZERO,Vector3(0,2.0,0),Vector3(0.1,4.0,0)],[0.25,0.16,0.04],7)
		for i in 6:
			var a := i * TAU / 6.0
			var tip := Vector3(cos(a)*1.8,3.6+sin(i*2.0)*0.55,sin(a)*1.8)
			Nature._wood(s,[Vector3(0,1.7+i*0.18,0),tip],[0.12,0.025],5)
			if phase != 3:
				var leaf := Color("#b48b4d") if phase == 2 else Color("#60834b")
				_part(s,rng,tip,Vector3(1.05,0.9,1.1),leaf)
				if phase in [0,2]:
					for j in 4:
						_part(s,rng,tip+Vector3(rng.randf_range(-0.8,0.8),-0.65,rng.randf_range(-0.8,0.8)),Vector3.ONE*(0.06 if phase==0 else 0.10),Color("#efd6d1") if phase==0 else Color("#b33b2b"))
	elif kind in ["wheat","barley"]:
		for i in 7:
			var p := Vector3(rng.randf_range(-0.30,0.30),0,rng.randf_range(-0.30,0.30))
			var h: float = [0.45,0.95,0.38,0.12][phase]
			var leaf := Color("#718548") if phase==0 else Color("#b6a05a") if phase==1 else Color("#8a7650")
			Nature._wood(s,[p,p+Vector3(0.02,h,0.01)],[0.025,0.011],4)
			_part(s,rng,p+Vector3.UP*h,Vector3(0.04,0.12 if phase==1 else 0.06,0.04),leaf)
			if kind=="barley" and phase==1:
				for j in 3:
					Nature._tri(s,p+Vector3(0,h,0),p+Vector3(0.05*j-0.05,h+0.18,0),p+Vector3(0.05*j-0.04,h+0.08,0.01),leaf)
	else:
		var big := kind == "berries"
		var h := 0.65 if big else 0.15
		for i in 6:
			var a := i * TAU/6
			var p := Vector3(cos(a)*h*0.65,h,sin(a)*h*0.65)
			Nature._wood(s,[Vector3.ZERO,p],[0.035,0.014],5)
			if phase!=3:
				_part(s,rng,p,Vector3(h*0.58,h*0.46,h*0.61),Color("#758b4c") if phase!=2 else Color("#947d4c"))
				if phase==1 or big and phase==2:
					_part(s,rng,p+Vector3(0,-h*0.28,h*0.42),Vector3.ONE*(0.065 if big else 0.043),Color("#493b83") if big else Color("#b83a32"))
				elif phase==0:
					_part(s,rng,p+Vector3.UP*h*0.32,Vector3.ONE*0.035,Color("#f0d8c9"))
	return s.commit()
