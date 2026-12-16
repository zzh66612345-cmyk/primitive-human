extends Node3D

# Temperate test ecosystem. One simulation day = 60 seconds at normal speed.
# Animals persist throughout the year; only their activity changes.
const Nature := preload("res://src/map/nature_meshes.gd")
const SPECIES := {
	"cow": ["牛（原牛）", 48, "meadow"], "sheep": ["羊（野羊）", 72, "slope"],
	"pig": ["猪（野猪）", 48, "forest"], "dog": ["狗", 24, "meadow"],
	"wolf": ["狼", 24, "forest"], "rabbit": ["兔", 80, "meadow"],
	"fish": ["鱼", 100, "water"], "wheat": ["野生小麦", 200, "meadow"],
	"barley": ["野生大麦", 180, "slope"], "berries": ["浆果", 140, "forest"],
	"apple": ["野生苹果树", 72, "forest"], "strawberry": ["草莓", 160, "meadow"],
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
var _distant_age := 0.0
var _simulation_reach := 400.0
var _focus := Vector3.ZERO
var _quality := 1
var _rng := RandomNumberGenerator.new()
var _start := Vector2.ZERO
var _group_anchor := Vector3.INF
var visible_counts := {}

func start(data: RefCounted) -> void:
	world = data
	_rng.seed = int(world.map_seed) ^ 381721
	var river: Dictionary = world.river(80.0)
	_start = Vector2(river.x - 65.0, 80.0)
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for kind in SPECIES:
		var items: Array[Dictionary] = []
		_group_anchor = Vector3.INF
		var group_size: int = 5 if kind in ANIMALS else 10
		for i in int(SPECIES[kind][1]):
			if i % group_size == 0:
				_group_anchor = _spawn(str(kind), _start if i == 0 else Vector2.INF, 175.0)
			var centre := Vector2(_group_anchor.x, _group_anchor.z) if _group_anchor != Vector3.INF else Vector2.INF
			var position := _spawn(str(kind), centre, 22.0 if kind in ANIMALS else 12.0)
			if i % group_size == 0 and _group_anchor != Vector3.INF:
				position = _group_anchor
			if position == Vector3.INF:
				position = _spawn(str(kind), Vector2.INF, 0.0)
			if position == Vector3.INF:
				continue
			var angle := _rng.randf_range(0.0, TAU)
			items.append({"position":position, "heading":angle, "scale":_rng.randf_range(0.82, 1.16), "phase":_rng.randf_range(0, TAU), "anchor":position})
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
	if world.config.profile_id == "north":
		day = 94.0
	_refresh_climate(true)
	_render()
	GameRuntime.log_event("INFO", "自然生态", "已生成12类物种，数量 %d；地形种子 %d" % [total_count(), world.map_seed])

func total_count() -> int:
	var total := 0
	for kind in records:
		total += records[kind].size()
	return total

func _spawn(kind: String, centre: Vector2, radius: float) -> Vector3:
	for attempt in 200:
		var local := centre != Vector2.INF
		var x: float
		var z: float
		if local:
			var angle := _rng.randf_range(0, TAU)
			var offset := Vector2(cos(angle), sin(angle)) * sqrt(_rng.randf()) * radius
			x = centre.x + offset.x
			z = centre.y + offset.y
		else:
			x = _rng.randf_range(-world.half + 12, world.half - 12)
			z = _rng.randf_range(-world.half + 12, world.half - 12)
		if absf(x) > world.half - 8.0 or absf(z) > world.half - 8.0:
			continue
		if kind == "fish":
			var river: Dictionary = world.river(z)
			if not local or radius > 50.0:
				x = river.x + _rng.randf_range(-river.left * 0.60, river.right * 0.60)
			var water: Dictionary = world.water_info(x,z)
			if water.wet and water.depth > 0.6:
				return Vector3(x,water.level-0.10,z)
			continue
		var habitat: String = SPECIES[kind][2]
		var h: float = world.height_at(x,z)
		var slope: float = world.normal_at(x,z).y
		var wet: float = world.moisture(x,z)
		var bank: float = world.bank_distance(x,z)
		if bank < 8.0 or h > 192.0 or slope < 0.78 or world.water_info(x,z).wet:
			continue
		if habitat == "forest" and (wet < 0.43 or slope < 0.83):
			continue
		if habitat == "meadow" and (slope < 0.90 or wet > 0.83):
			continue
		if habitat == "slope" and slope > 0.995:
			continue
		return Vector3(x,h,z)
	return Vector3.INF

func nearest(kind: String, origin: Vector2) -> Vector3:
	var result := Vector3.INF
	var best := INF
	for item in records.get(kind, []):
		var point: Vector3 = item.position
		var d := Vector2(point.x,point.z).distance_squared_to(origin)
		if d < best:
			best = d
			result = point
	return result

func display_position(kind: String, point: Vector3) -> Vector3:
	if kind == "fish":
		var water: Dictionary = world.water_info(point.x,point.z)
		return Vector3(point.x,water.level+0.12,point.z)
	return point + Vector3.UP * 0.22

func species_name(kind: String) -> String:
	return str(SPECIES[kind][0])

func summary_text() -> String:
	var rows: PackedStringArray = []
	for kind in SPECIES:
		rows.append("%s %d/%d" % [SPECIES[kind][0], int(visible_counts.get(kind,0)), records.get(kind,[]).size()])
	var lines: PackedStringArray = []
	for i in range(0, rows.size(), 3):
		lines.append(" / ".join(rows.slice(i,mini(i+3,rows.size()))))
	return "\n".join(lines)

func clock_text() -> String:
	var year_days := _year_days()
	var day_in_season := fposmod(day, year_days) - season * DAYS_PER_SEASON
	return "第%d年 · %s 第%d天" % [floori(day / year_days) + 1, SEASONS[season], floori(day_in_season) + 1]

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

func _year_days() -> float:
	return 3.0 * DAYS_PER_SEASON + world.config.winter_days

## A continuous annual climate envelope. Keyframes describe actual growth
## and snow cover, not calendar-boundary material swaps. The final key
## matches the first, so winter-to-spring is continuous.
static func seasonal_visual(absolute_day: float, winter_days: float = 30.0) -> Dictionary:
	var length_m := 90.0+maxf(1.0,winter_days)
	var d := fposmod(absolute_day,length_m)
	if d>90.0:
		d=90.0+(d-90.0)*30.0/maxf(1.0,winter_days)
	var keys := [
		[0.0,Color("#c8cfb5"),0.82,0.49,3.0],
		[8.0,Color("#d9e7bf"),0.48,0.16,9.0],
		[18.0,Color("#e7eed2"),0.10,0.0,15.0],
		[30.0,Color("#f1f2de"),0.0,0.0,22.0],
		[45.0,Color("#f1f2de"),0.0,0.0,26.0],
		[60.0,Color("#e0e2b7"),0.04,0.0,19.0],
		[74.0,Color("#c8aa69"),0.30,0.0,12.0],
		[84.0,Color("#b99b6a"),0.72,0.015,6.0],
		[90.0,Color("#b0b4a5"),0.88,0.12,0.0],
		[102.0,Color("#b9c1b9"),0.97,0.74,-5.0],
		[112.0,Color("#b9c1b9"),0.96,0.66,-3.0],
		[120.0,Color("#c8cfb5"),0.82,0.49,3.0],
	]
	for i in range(keys.size()-1):
		var a: Array=keys[i]
		var b: Array=keys[i+1]
		if d<=float(b[0]):
			var t := smoothstep(float(a[0]),float(b[0]),d)
			var tint: Color=a[1]
			return {"tint":tint.lerp(b[1],t),"leaf_loss":lerpf(a[2],b[2],t),"snow":lerpf(a[3],b[3],t),"temperature":lerpf(a[4],b[4],t)}
	return {"tint":Color("#c8cfb5"),"leaf_loss":0.82,"snow":0.49,"temperature":3.0}

func next_season() -> void:
	var year_days := _year_days()
	var first := floorf(day / year_days) * year_days
	set_day(first + (year_days if season == 3 else (season + 1) * DAYS_PER_SEASON))

func next_weather() -> void:
	# Move to the next deterministic weather interval (test control).
	set_day((floori(day * 4.0) + 1) / 4.0)

func advance(delta: float, focus_position: Vector3, tier: int, workload := 0) -> bool:
	_focus = focus_position
	_quality = tier
	day += delta * speed / DAY_SECONDS
	var changed := _refresh_climate()
	_render_age += delta
	_distant_age += delta
	_simulation_reach = 425.0 - workload * 52.0
	if _render_age >= 0.20 + workload * 0.06:
		_move_animals(minf(_render_age, 1.0) * speed, true)
		_render_age = 0.0
		_render()
	if _distant_age >= 1.25 + workload * 0.4:
		_move_animals(_distant_age * speed, false)
		_distant_age = 0.0
	return changed

func _refresh_climate(force := false) -> bool:
	var next := mini(3, floori(fposmod(day, _year_days()) / DAYS_PER_SEASON))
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
	var annual := seasonal_visual(day,float(world.config.winter_days))
	temperature = roundi(float(annual.temperature)) + r.randi_range(-3, 4) + world.config.temperature_offset
	if weather == 4:
		temperature = mini(0, temperature)
	if season_changed:
		for kind in batches:
			if kind not in ANIMALS:
				batches[kind].mesh = _model(str(kind), season)
	GameRuntime.log_event("INFO", "季节天气", clock_text() + " · " + weather_text())
	return true

func _move_animals(dt: float, nearby: bool) -> void:
	if dt <= 0.0:
		return
	var factor := 0.48 if season == 3 else 1.0
	if weather in [2, 4, 5]:
		factor *= 0.70
	for kind in ANIMALS:
		var pace: float = {"cow":0.55,"sheep":0.65,"pig":0.75,"dog":1.15,"wolf":1.25,"rabbit":0.9,"fish":0.55}[kind]
		for item in records[kind]:
			var p: Vector3 = item.position
			var close := Vector2(p.x - _focus.x, p.z - _focus.z).length_squared() <= _simulation_reach * _simulation_reach
			if close != nearby:
				continue
			var heading: float = item.heading + sin(day * 7.0 + float(item.phase)) * 0.21 * dt
			var step := Vector3(sin(heading), 0.0, cos(heading)) * minf(dt * pace * factor, 4.0)
			var q := p + step
			var anchor: Vector3 = item.anchor
			if Vector2(q.x-anchor.x,q.z-anchor.z).length_squared() > 55.0*55.0:
				item.heading = atan2(anchor.x-p.x,anchor.z-p.z)
				continue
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
	var reach: float = [220.0, 320.0, 480.0, 620.0][clampi(_quality, 0, 3)]
	for kind in records:
		var mesh: MultiMesh = batches[kind]
		var n := 0
		var limit := reach * (2.0 if kind == "apple" else 1.0)
		for item in records[kind]:
			var p: Vector3 = item.position
			if Vector2(p.x - _focus.x, p.z - _focus.z).length_squared() > limit * limit:
				continue
			var scale_f: float = float(item.scale)
			var proportions := Vector3(2.8,1.0,2.8) if kind in ["wheat","barley","berries","strawberry"] else Vector3.ONE
			var basis := Basis(Vector3.UP, float(item.heading)).scaled(proportions * scale_f)
			mesh.set_instance_transform(n, Transform3D(basis, display_position(str(kind), p)))
			n += 1
		mesh.visible_instance_count = n
		visible_counts[kind] = n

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
		var body: Vector3 = {"cow":Vector3(0.44,0.43,0.82),"sheep":Vector3(0.48,0.44,0.66),"pig":Vector3(0.43,0.39,0.75),"dog":Vector3(0.29,0.32,0.76),"wolf":Vector3(0.32,0.36,0.88),"rabbit":Vector3(0.49,0.56,0.75)}[kind]*scale_f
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
			var ear_h: float = {"rabbit":0.53,"wolf":0.26,"dog":0.19,"pig":0.22,"cow":0.13,"sheep":0.12}[kind]
			_part(s,rng,Vector3(x*scale_f*0.80,h+(0.28+ear_h)*scale_f,0.70*scale_f),Vector3(0.085,ear_h,0.11)*scale_f,fur.darkened(0.15))
			if kind=="cow":
				Nature._wood(s,[Vector3(x*scale_f,h+0.35*scale_f,0.66*scale_f),Vector3(x*scale_f*1.65,h+0.46*scale_f,0.66*scale_f),Vector3(x*scale_f*2.12,h+0.64*scale_f,0.73*scale_f)],[0.07*scale_f,0.045*scale_f,0.006*scale_f],5)
			elif kind=="sheep":
				Nature._wood(s,[Vector3(x*scale_f,h+0.34*scale_f,0.68*scale_f),Vector3(x*scale_f*1.58,h+0.38*scale_f,0.62*scale_f),Vector3(x*scale_f*1.52,h+0.11*scale_f,0.48*scale_f)],[0.085*scale_f,0.061*scale_f,0.01*scale_f],5)
			_part(s,rng,Vector3(x*scale_f*0.95,h+0.22*scale_f,0.89*scale_f),Vector3.ONE*0.034*scale_f,Color("#201a16"))
		_part(s,rng,Vector3(0,h+0.04*scale_f,-0.89*scale_f),Vector3(0.09,0.11,0.28)*scale_f,fur.darkened(0.16))
	elif kind == "fish":
		_part(s,rng,Vector3.ZERO,Vector3(0.13,0.17,0.48),Color("#879e92"))
		Nature._tri(s,Vector3(0,0,-0.25),Vector3(0,0.22,-0.52),Vector3(0,-0.22,-0.52),Color("#526f69"))
		Nature._tri(s,Vector3(0,0.12,0.14),Vector3(0,0.28,-0.07),Vector3(0,0.12,-0.22),Color("#627d75"))
		for side in [-1.0,1.0]:
			Nature._tri(s,Vector3(side*0.08,0,0.15),Vector3(side*0.29,-0.04,-0.08),Vector3(side*0.07,0,-0.17),Color("#627d75"))
	elif kind == "apple":
		# A broad, open wild-apple crown, with tapered forks and small leaf
		# clusters rather than six solid geometric balls. Winter retains wood.
		var trunk: Array = [Vector3.ZERO,Vector3(-0.09,1.4,0.06),Vector3(0.17,2.65,-0.12),Vector3(0.30,3.5,0.04)]
		Nature._wood(s,trunk,[0.23,0.17,0.105,0.022],7)
		var leaf := Color("#aa8546") if phase==2 else Color("#547a3e") if phase==1 else Color("#73954c")
		for i in 7:
			var angle: float=i*2.399963+rng.randf_range(-0.22,0.22)
			var radial:=Vector3(cos(angle),0,sin(angle))
			var root:=Vector3(0.06,1.35+float(i)*0.26,0.0)
			var elbow:=root+radial*rng.randf_range(0.65,0.95)+Vector3.UP*0.65
			var tip:=elbow+radial*rng.randf_range(0.55,0.95)+Vector3.UP*rng.randf_range(0.3,0.8)
			Nature._wood(s,[root,elbow,tip],[0.10,0.058,0.014],5)
			for j in 3:
				var angle2: float=angle+(float(j)-1.0)*0.84
				var fork:=Vector3(cos(angle2),0.0,sin(angle2))
				var twig:=elbow.lerp(tip,0.35+0.20*j)+fork*rng.randf_range(0.38,0.72)+Vector3.UP*rng.randf_range(0.25,0.62)
				Nature._wood(s,[elbow.lerp(tip,0.32+0.20*j),twig],[0.030,0.006],4)
				if phase==3:
					continue
				# Individual groups of tapered leaves use geometry and vertex
				# colour, retaining the existing shared ecosystem material.
				for k in 9:
					var az: float=rng.randf_range(0.0,TAU)
					var along:=Vector3(cos(az),rng.randf_range(-0.45,0.55),sin(az)).normalized()
					var side:=along.cross(Vector3.UP).normalized()
					var p:=twig+Vector3(rng.randf_range(-0.48,0.48),rng.randf_range(-0.25,0.35),rng.randf_range(-0.48,0.48))
					var length: float=rng.randf_range(0.20,0.43)
					var tone: Color=leaf.lightened(rng.randf_range(0.0,0.14)).darkened(rng.randf_range(0.0,0.20))
					Nature._tri(s,p,p+along*length*0.53+side*length*0.32,p+along*length,tone)
					Nature._tri(s,p,p+along*length,p+along*length*0.53-side*length*0.32,tone.darkened(0.10))
				if phase==0 or phase==2:
					var fruit:=twig+Vector3.DOWN*0.17
					var radius: float=0.07 if phase==0 else 0.11
					var hue:=Color("#f0d5d6") if phase==0 else Color("#ba4434")
					Nature._blob(s,fruit,Vector3.ONE*radius,5,3,[hue,hue.darkened(0.18),hue.lightened(0.1)],rng,false)
	elif kind in ["wheat","barley"]:
		for i in 7:
			var p := Vector3(rng.randf_range(-0.30,0.30),0,rng.randf_range(-0.30,0.30))
			var h: float = [0.45,0.95,0.38,0.12][phase]
			var leaf := Color("#718548") if phase==0 else Color("#b6a05a") if phase==1 else Color("#8a7650")
			Nature._wood(s,[p,p+Vector3(0.02,h,0.01)],[0.025,0.011],4)
			if phase!=3:
				for j in 2:
					var a: float=i*2.399963+j*PI
					var base:=p+Vector3.UP*h*(0.24+0.22*j)
					var tip:=base+Vector3(cos(a)*0.23,h*0.30,sin(a)*0.23)
					Nature._tri(s,base,tip,base+Vector3(-sin(a)*0.035,0.04,cos(a)*0.035),leaf)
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
				for j in 5:
					var theta: float=a+j*2.399963
					var u:=Vector3(cos(theta),0.15,sin(theta))*h*0.58
					var v:=Vector3(-sin(theta),0.27,cos(theta))*h*0.30
					var leaf: Color=Color("#758b4c") if phase!=2 else Color("#947d4c")
					Nature._tri(s,p-u,p+v,p+u,leaf)
					Nature._tri(s,p-u,p+u,p-v,leaf.darkened(0.13))
				if phase==1 or big and phase==2:
					_part(s,rng,p+Vector3(0,-h*0.28,h*0.42),Vector3.ONE*(0.065 if big else 0.043),Color("#493b83") if big else Color("#b83a32"))
				elif phase==0:
					_part(s,rng,p+Vector3.UP*h*0.32,Vector3.ONE*0.035,Color("#f0d8c9"))
	return s.commit()
