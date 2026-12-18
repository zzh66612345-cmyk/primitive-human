extends Node3D

# Temperate test ecosystem. One simulation day = 60 seconds at normal speed.
# Animals persist throughout the year; only their activity changes.
const Nature := preload("res://src/map/nature_meshes.gd")
const SpeciesModels := preload("res://src/map/species_models.gd")
const WorldScale := preload("res://src/map/world_scale.gd")
const AnimalArt := preload("res://src/map/animal_world_art.gd")
const SPECIES := {
	"cow": ["牛（原牛）", 96, "meadow"], "sheep": ["羊（野羊）", 144, "slope"],
	"pig": ["猪（野猪）", 96, "forest"], "dog": ["狗", 48, "meadow"],
	"wolf": ["狼", 48, "forest"], "rabbit": ["兔", 160, "meadow"],
	"fish": ["鱼", 200, "water"], "wheat": ["野生小麦", 400, "meadow"],
	"barley": ["野生大麦", 360, "slope"], "berries": ["浆果", 280, "forest"],
	"apple": ["野生苹果树", 144, "forest"], "strawberry": ["草莓", 320, "meadow"],
}
const ANIMALS := ["cow", "sheep", "pig", "dog", "wolf", "rabbit", "fish"]
const GROUP_SIZE := {"cow":8,"sheep":12,"pig":8,"dog":4,"wolf":4,"rabbit":5,"fish":20}
const AGE_NAMES := ["幼年","成年","老年"]
const BASE_HP := {"cow":180,"sheep":85,"pig":120,"dog":70,"wolf":100,"rabbit":25,"fish":20}
const SEASONS := ["春季", "夏季", "秋季", "冬季"]
const WEATHERS := ["晴天", "多云", "下雨", "雾天", "下雪", "雷雨"]
const DAYS_PER_SEASON := 30
const DAY_SECONDS := 60.0
var world: RefCounted
var records := {}
var batches := {}
var _animal_metric_scale := {}
var animal_art:=AnimalArt.new()
var animal_batches:Dictionary={}
var rendered_instances:Dictionary={}
var camera_eye:=Vector3.INF
var visual_motion:Dictionary={}
var avoid_turn:Dictionary={}
var _visual_interval:=0.20
var _distant_interval:=1.25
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
var visible_ids := {}
var _solid_cells: Dictionary = {}
var _animal_cells: Dictionary = {}
const COLLISION_CELL := 4.0
const BODY_RADIUS := {"cow":0.78,"sheep":0.43,"pig":0.53,"dog":0.41,"wolf":0.52,"rabbit":0.18,"fish":0.12}
var rendered_ground: Callable

func start(data: RefCounted) -> void:
	world = data
	_build_solid_cells()
	_animal_cells.clear()
	visual_motion.clear()
	avoid_turn.clear()
	_rng.seed = int(world.map_seed) ^ 381721
	var river: Dictionary = world.river(80.0)
	_start = Vector2(river.x - 65.0, 80.0)
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for kind in SPECIES:
		var items: Array[Dictionary] = []
		# The new reviewed meshes are authored in metric coordinates. Keep
		# one record per animal; presentation does not generate a second herd.
		if kind in ANIMALS:
			_animal_metric_scale[kind]=1.0
		_group_anchor = Vector3.INF
		var group_size: int = int(GROUP_SIZE.get(kind,14))
		for i in int(SPECIES[kind][1]):
			if i % group_size == 0:
				_group_anchor = _spawn(str(kind), _start if i == 0 else Vector2.INF, 175.0)
			var centre := Vector2(_group_anchor.x, _group_anchor.z) if _group_anchor != Vector3.INF else Vector2.INF
			var position := _spawn(str(kind), centre, 12.0 if kind in ANIMALS else 9.0)
			if i % group_size == 0 and _group_anchor != Vector3.INF:
				position = _group_anchor
			if position == Vector3.INF:
				position = _spawn(str(kind), Vector2.INF, 0.0)
			if position == Vector3.INF:
				continue
			var angle := _rng.randf_range(0.0, TAU)
			var age_days:=float([18.0,180.0,650.0][i%3])+_rng.randf_range(0.0,10.0)
			var individual: Dictionary={"position":position,"heading":angle,"scale":_rng.randf_range(0.86,1.10),"phase":_rng.randf_range(0,TAU),"anchor":_group_anchor if _group_anchor!=Vector3.INF else position,"motion":0.0,"id":i+1,"group":i/group_size+1,"born_day":-age_days,"health_ratio":1.0}
			items.append(individual)
			if kind in ANIMALS:
				_insert_animal(str(kind),individual)
		records[kind] = items
		if kind in ANIMALS:
			animal_batches[kind]={}
			continue
		var species_mesh:=_model(str(kind),0)
		var bundle := MultiMesh.new()
		bundle.transform_format = MultiMesh.TRANSFORM_3D
		bundle.use_colors = false
		bundle.use_custom_data = false
		bundle.mesh = species_mesh
		bundle.instance_count = items.size()
		bundle.visible_instance_count = 0
		bundle.custom_aabb = AABB(Vector3(-world.half, -15, -world.half), Vector3(world.half * 2, 450, world.half * 2))
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = bundle
		batch.material_override = material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
		batches[kind] = bundle
	# Every new game opens on the first day of spring.
	day = 0.0
	_refresh_climate(true)
	_render()
	GameRuntime.log_event("INFO", "自然生态", "已生成12类物种，数量 %d；地形种子 %d" % [total_count(), world.map_seed])

static func _animal_material(kind:String)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://src/map/shaders/animal_motion.gdshader")
	mat.set_shader_parameter("gait",1 if kind=="rabbit" else (2 if kind=="fish" else 0))
	mat.set_shader_parameter("leg_height",float({"cow":1.22,"sheep":0.59,"pig":0.49,"wolf":0.53,"dog":0.42}.get(kind,0.2)))
	mat.set_shader_parameter("stride",float({"cow":0.95,"sheep":0.57,"pig":0.49,"wolf":0.85,"dog":0.66,"rabbit":0.43,"fish":0.26}.get(kind,0.6)))
	mat.set_shader_parameter("coat",0.0 if kind=="fish" else 1.0)
	return mat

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
			if water.wet and water.depth > 0.6 and _space_clear(Vector2(x,z),0.15,"",true):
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
		if kind in ANIMALS and not _space_clear(Vector2(x,z),float(BODY_RADIUS[kind])*1.12,"",false):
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
		return Vector3(point.x,water.level-0.035,point.z)
	var y: float=point.y
	if rendered_ground.is_valid():
		y=float(rendered_ground.call(point.x,point.z))
	return Vector3(point.x,y+0.018,point.z)

func age_stage(item:Dictionary)->int:
	var age:float=maxf(0.0,day-float(item.born_day))
	return 0 if age<60.0 else (1 if age<600.0 else 2)

func individual_scale(kind:String,item:Dictionary)->float:
	var age_factor:float=[0.56,1.0,0.91][age_stage(item)]
	return float(item.scale)*age_factor*float(_animal_metric_scale.get(kind,1.0)) if kind in ANIMALS else float(item.scale)

func individual_info(kind:String,index:int)->Dictionary:
	if not records.has(kind) or index<0 or index>=records[kind].size():
		return {}
	var item:Dictionary=records[kind][index]
	var age:=age_stage(item)
	var max_hp:=roundi(float(BASE_HP.get(kind,30))*float([0.55,1.0,0.76][age]))
	return {"name":"%s %03d"%[species_name(kind),int(item.id)],"stage":AGE_NAMES[age],"health":roundi(max_hp*float(item.health_ratio)),"max_health":max_hp,"group":int(item.group),"state":"活动中" if float(item.motion)>0.01 else "休息中","animal":kind in ANIMALS,"season_stage":stage(kind)}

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
		[0.0,Color("#d4e0bb"),0.45,0.06,9.0],
		[8.0,Color("#d9e7bf"),0.28,0.025,12.0],
		[18.0,Color("#e7eed2"),0.10,0.0,15.0],
		[30.0,Color("#f1f2de"),0.0,0.0,22.0],
		[45.0,Color("#f1f2de"),0.0,0.0,26.0],
		[60.0,Color("#e0e2b7"),0.04,0.0,19.0],
		[74.0,Color("#c8aa69"),0.30,0.0,12.0],
		[84.0,Color("#b99b6a"),0.72,0.015,6.0],
		[90.0,Color("#b0b4a5"),0.88,0.12,0.0],
		[102.0,Color("#b9c1b9"),0.97,0.74,-5.0],
		[112.0,Color("#b9c1b9"),0.96,0.66,-3.0],
		[120.0,Color("#d4e0bb"),0.45,0.06,9.0],
	]
	for i in range(keys.size()-1):
		var a: Array=keys[i]
		var b: Array=keys[i+1]
		if d<=float(b[0]):
			var t := smoothstep(float(a[0]),float(b[0]),d)
			var tint: Color=a[1]
			return {"tint":tint.lerp(b[1],t),"leaf_loss":lerpf(a[2],b[2],t),"snow":lerpf(a[3],b[3],t),"temperature":lerpf(a[4],b[4],t)}
	return {"tint":Color("#d4e0bb"),"leaf_loss":0.45,"snow":0.06,"temperature":9.0}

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
	# Simulation remains a bounded fixed-rate collision pass; presentation
	# interpolates every rendered frame, including between simulation ticks.
	_animate_animals(delta)
	_render_age += delta
	_distant_age += delta
	_simulation_reach = 425.0 - workload * 52.0
	_visual_interval=0.20+workload*0.06
	_distant_interval=1.25+workload*0.4
	if _distant_age>=_distant_interval:
		_move_animals(minf(floorf(_distant_age/_distant_interval)*_distant_interval,3.0)*speed,false)
		_distant_age=fposmod(_distant_age,_distant_interval)
	if _render_age>=_visual_interval:
		_move_animals(minf(floorf(_render_age/_visual_interval)*_visual_interval,1.0)*speed,true)
		_render_age=fposmod(_render_age,_visual_interval)
		_render()
	return changed

func reset_visuals()->void:
	visual_motion.clear()
	avoid_turn.clear()
	rendered_instances.clear()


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

# Static obstacle buckets are generated once, dynamic buckets once per simulation
# tick. No per-animal physics bodies or global all-pairs search are required.
func _collision_cell(p:Vector2)->Vector2i:
	return Vector2i(floori(p.x/COLLISION_CELL),floori(p.y/COLLISION_CELL))

func _build_solid_cells()->void:
	_solid_cells.clear()
	for chunk in world.populations:
		for kind in ["oak","pine","rock"]:
			for item:Vector4 in chunk[kind]:
				var p:=Vector2(item.x,item.z)
				var cell:=_collision_cell(p)
				var radius:=item.w*(1.36 if kind=="rock" else 0.28)
				if not _solid_cells.has(cell):
					_solid_cells[cell]=[]
				_solid_cells[cell].append(Vector3(p.x,p.y,radius))

func _insert_animal(kind:String,item:Dictionary)->void:
	var p:Vector3=item.position
	var cell:=_collision_cell(Vector2(p.x,p.z))
	if not _animal_cells.has(cell):
		_animal_cells[cell]=[]
	_animal_cells[cell].append({"key":"%s:%d"%[kind,int(item.id)],"kind":kind,"item":item})

func _rebuild_animal_cells()->void:
	_animal_cells.clear()
	for kind in ANIMALS:
		for item in records[kind]:
			_insert_animal(kind,item)

func _space_clear(p:Vector2,radius:float,key:String,fish:bool)->bool:
	var cell:=_collision_cell(p)
	for dz in range(-2,3):
		for dx in range(-2,3):
			var neighbour:=cell+Vector2i(dx,dz)
			if not fish:
				for obstacle:Vector3 in _solid_cells.get(neighbour,[]):
					if p.distance_squared_to(Vector2(obstacle.x,obstacle.y))<pow(radius+obstacle.z,2):
						return false
			for entry:Dictionary in _animal_cells.get(neighbour,[]):
				if entry.key==key or (entry.kind=="fish")!=fish:
					continue
				var other:Dictionary=entry.item
				var other_p:Vector3=other.position
				var gap:=radius+float(BODY_RADIUS[entry.kind])*individual_scale(entry.kind,other)
				if p.distance_squared_to(Vector2(other_p.x,other_p.z))<gap*gap:
					return false
	return true

func _walk_candidate(kind:String,item:Dictionary,heading:float,length:float)->Vector3:
	var p:Vector3=item.position
	var q:=p+Vector3(sin(heading),0.0,cos(heading))*length
	var anchor:Vector3=item.anchor
	if Vector2(q.x-anchor.x,q.z-anchor.z).length_squared()>55.0*55.0:
		return Vector3.INF
	var key: String="%s:%d"%[kind,int(item.id)]
	var radius:float=float(BODY_RADIUS[kind])*individual_scale(kind,item)
	for i in range(1,ceili(length/0.35)+1):
		var at:=p.lerp(q,minf(1.0,float(i)*0.35/maxf(length,0.001)))
		if absf(at.x)>world.half-8.0 or absf(at.z)>world.half-8.0:
			return Vector3.INF
		var water:Dictionary=world.water_info(at.x,at.z)
		if kind=="fish":
			if not water.wet or water.depth<0.5:
				return Vector3.INF
		elif water.wet or world.bank_distance(at.x,at.z)<4.0 or world.normal_at(at.x,at.z).y<0.76:
			return Vector3.INF
		if not _space_clear(Vector2(at.x,at.z),radius,key,kind=="fish"):
			return Vector3.INF
	if kind=="fish":
		var water:Dictionary=world.water_info(q.x,q.z)
		q.y=water.level-0.10+0.09*sin(day*90.0+float(item.phase))
	else:
		q.y=world.height_at(q.x,q.z)
	return q

func _move_animals(dt: float, nearby: bool) -> void:
	if dt <= 0.0:
		return
	_rebuild_animal_cells()
	var factor := 0.48 if season == 3 else 1.0
	if weather in [2, 4, 5]:
		factor *= 0.70
	for kind in ANIMALS:
		var pace: float = {"cow":0.55,"sheep":0.65,"pig":0.75,"dog":1.15,"wolf":1.25,"rabbit":0.9,"fish":0.55}[kind]
		var groups:Dictionary={}
		for item in records[kind]:
			var g:int=int(item.group)
			var aggregate:Vector4=groups.get(g,Vector4.ZERO)
			var p:Vector3=item.position
			groups[g]=aggregate+Vector4(p.x,p.y,p.z,1.0)
		for item in records[kind]:
			var p: Vector3 = item.position
			var close := Vector2(p.x - _focus.x, p.z - _focus.z).length_squared() <= _simulation_reach * _simulation_reach
			if close != nearby:
				continue
			item.motion=0.0
			# Stagger resting intervals by individual so whole herds do not stop together.
			if kind!="fish" and sin(day*TAU*3.0+float(item.phase))>0.82:
				continue
			var aggregate:Vector4=groups[int(item.group)]
			var centre:=Vector3(aggregate.x,aggregate.y,aggregate.z)/maxf(1.0,aggregate.w)
			var toward:=Vector2(centre.x-p.x,centre.z-p.z)
			var group_heading:=sin(day*0.8+float(item.group)*2.39996)*PI
			var heading:float=group_heading+sin(float(item.phase)+day*7.0)*0.35
			if toward.length()>8.0:
				heading=atan2(toward.x,toward.y)
			var old_heading:float=item.heading
			var turn_limit:=clampf(dt*1.8,0.04,0.48)
			var key:="%s:%d"%[kind,int(item.id)]
			var turn:Dictionary=avoid_turn.get(key,{})
			if not turn.is_empty():
				heading=float(turn.heading)
				turn.left=float(turn.left)-dt
				if turn.left<=0.0:avoid_turn.erase(key)
			heading=rotate_toward(old_heading,heading,turn_limit)
			var age_pace:float=[0.72,1.0,0.65][age_stage(item)]
			var length:=minf(dt*pace*factor*age_pace,4.0)
			var q:=Vector3.INF
			var chosen:=heading
			# No instantaneous 180-degree reversal. If the route is blocked,
			# turn gradually in place, then resume forward progress.
			for offset in [0.0,0.16,-0.16,0.32,-0.32]:
				chosen=rotate_toward(old_heading,heading+float(offset),turn_limit)
				q=_walk_candidate(kind,item,chosen,length)
				if q!=Vector3.INF:
					break
			if q==Vector3.INF:
				var side:float=1.0 if int(item.id)%2==0 else -1.0
				var detour:float=old_heading+side*1.65 if turn.is_empty() else float(turn.heading)
				avoid_turn[key]={"heading":detour,"left":0.9}
				item.heading=rotate_toward(old_heading,detour,turn_limit)
				continue

			var old_cell:=_collision_cell(Vector2(p.x,p.z))
			var new_cell:=_collision_cell(Vector2(q.x,q.z))
			if old_cell!=new_cell:
				var bucket:Array=_animal_cells.get(old_cell,[])
				for n in range(bucket.size()-1,-1,-1):
					if bucket[n].key==key:
						bucket.remove_at(n)
						break
			item.position=q
			item.heading=chosen
			item.motion=length/maxf(dt,0.001)
			if old_cell!=new_cell:
				_insert_animal(kind,item)

func _animal_batch(kind:String,stage:int,lod:int)->MultiMesh:
	var key:=Vector2i(stage,lod)
	var existing:Dictionary=animal_batches[kind]
	if existing.has(key):
		return existing[key]
	var model:=animal_art.mesh_for(kind,stage,lod)
	if model==null:
		return null
	var bundle:=MultiMesh.new()
	bundle.transform_format=MultiMesh.TRANSFORM_3D
	bundle.use_custom_data=true
	bundle.mesh=model
	bundle.instance_count=records[kind].size()
	bundle.visible_instance_count=0
	bundle.custom_aabb=AABB(Vector3(-world.half,-15,-world.half),Vector3(world.half*2,450,world.half*2))
	var batch:=MultiMeshInstance3D.new()
	batch.name="%s_Age%d_LOD%d"%[kind,stage,lod]
	batch.multimesh=bundle
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod==0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	existing[key]=bundle
	return bundle

func _lod(distance:float,quality:int)->int:
	var high:float=[10.0,14.0,20.0,26.0][clampi(quality,0,3)]
	var mid:float=[30.0,45.0,65.0,85.0][clampi(quality,0,3)]
	return 0 if distance<high else (1 if distance<mid else 2)

func visible_mesh_count(kind:String)->int:
	if kind in ANIMALS:
		var count:=0
		for mesh:MultiMesh in animal_batches.get(kind,{}).values():
			count+=mesh.visible_instance_count
		return count
	return batches[kind].visible_instance_count if batches.has(kind) else 0

func _visual_state(kind:String,item:Dictionary,p:Vector3,scale_f:float)->Dictionary:
	var key:="%s:%d"%[kind,int(item.id)]
	var target:=display_position(kind,p)
	var heading:float=item.heading
	if not visual_motion.has(key):
		visual_motion[key]={"position":target,"from":target,"target":target,"heading":heading,"from_heading":heading,"target_heading":heading,"elapsed":0.0,"duration":_visual_interval,"phase":fposmod(float(item.phase)/TAU,1.0),"weight":0.0,"scale":scale_f,"pending":0.0}
	var state:Dictionary=visual_motion[key]
	state.scale=scale_f
	if state.target.distance_squared_to(target)>0.0000001 or absf(angle_difference(float(state.target_heading),heading))>0.0001:
		state.from=state.position
		state.from_heading=state.heading
		state.target=target
		state.target_heading=heading
		state.elapsed=0.0
		var close:=Vector2(p.x-_focus.x,p.z-_focus.z).length_squared()<=_simulation_reach*_simulation_reach
		state.duration=_visual_interval if close else _distant_interval
	return state


func _write_visual(visual:Dictionary)->void:
	var state:Dictionary=visual.state
	var bundle:MultiMesh=visual.batch
	var pose:=Transform3D(Basis(Vector3.UP,float(state.heading)).scaled(Vector3.ONE*float(state.scale)),state.position)
	visual.pose=pose
	bundle.set_instance_transform(int(visual.slot),pose)
	bundle.set_instance_custom_data(int(visual.slot),Color(float(state.phase),float(state.weight),0.0,1.0))

func _animate_animals(delta:float)->void:
	if delta<=0.0:return
	for kind in ANIMALS:
		for visual:Dictionary in rendered_instances.get(kind,[]):
			var state:Dictionary=visual.state
			if float(state.elapsed)>=float(state.duration) and float(state.weight)<=0.001:continue
			state.pending=float(state.get("pending",0.0))+delta
			# Far, low-detail instances only need 30 visual updates/sec. Near
			# and mid LODs track the actual display frame rate.
			if int(visual.lod)==2 and float(state.pending)<1.0/30.0:continue
			var elapsed:float=state.pending
			state.pending=0.0
			AnimalArt.step_presentation(state,elapsed,float(AnimalArt.STRIDES[kind]))
			_write_visual(visual)

func _render_animals(kind:String,reach:float)->void:
	var ids:Array[int]=[]
	var visuals:Array=[]
	var counts:Dictionary={}
	var choices:Array[Dictionary]=[]
	var eye:=camera_eye if camera_eye.is_finite() else _focus
	for index in records[kind].size():
		var item:Dictionary=records[kind][index]
		var p:Vector3=item.position
		if Vector2(p.x-_focus.x,p.z-_focus.z).length_squared()>reach*reach:
			continue
		choices.append({"index":index,"distance":eye.distance_to(p)})
	# Keep detailed boars and other heavy meshes near the camera. Distant
	# animals are still represented, rather than reducing herd populations.
	choices.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.distance<b.distance)
	var high_count:=0
	var mid_count:=0
	for choice in choices:
		var index:int=choice.index
		var item:Dictionary=records[kind][index]
		var p:Vector3=item.position
		var stage:=age_stage(item)
		var lod:=_lod(choice.distance,_quality)
		if lod==0 and high_count>=4:
			lod=1
		if lod==1 and mid_count>=12:
			lod=2
		high_count+=1 if lod==0 else 0
		mid_count+=1 if lod==1 else 0
		var mesh:=_animal_batch(kind,stage,lod)
		if mesh==null:
			continue
		var key:=Vector2i(stage,lod)
		var n:int=counts.get(key,0)
		var scale_f:=individual_scale(kind,item)
		var state:=_visual_state(kind,item,p,scale_f)
		var visual:Dictionary={"index":index,"pose":Transform3D.IDENTITY,"bounds":mesh.mesh.get_aabb(),"stage":stage,"lod":lod,"state":state,"batch":mesh,"slot":n}
		_write_visual(visual)
		counts[key]=n+1
		ids.append(index)
		visuals.append(visual)
	for key in animal_batches[kind]:
		animal_batches[kind][key].visible_instance_count=int(counts.get(key,0))
	visible_ids[kind]=ids
	rendered_instances[kind]=visuals
	visible_counts[kind]=ids.size()

func _render() -> void:
	var reach: float = [220.0, 320.0, 480.0, 620.0][clampi(_quality, 0, 3)]
	for kind in records:
		if kind in ANIMALS:
			_render_animals(kind,reach)
			continue
		var mesh: MultiMesh = batches[kind]
		var n := 0
		var limit := reach * (2.0 if kind == "apple" else 1.0)
		var ids: Array[int]=[]
		var visuals:Array=[]
		for index in records[kind].size():
			var item:Dictionary=records[kind][index]
			var p: Vector3 = item.position
			if world.in_start_clearing(Vector2(p.x,p.z),5.0 if kind=="apple" else 0.7):
				continue
			if Vector2(p.x - _focus.x, p.z - _focus.z).length_squared() > limit * limit:
				continue
			var scale_f: float = individual_scale(kind,item)
			var basis := Basis(Vector3.UP, float(item.heading)).scaled(Vector3.ONE * scale_f)
			var pose:=Transform3D(basis, display_position(str(kind), p))
			mesh.set_instance_transform(n,pose)
			ids.append(index)
			visuals.append({"index":index,"pose":pose,"bounds":mesh.mesh.get_aabb()})
			n += 1
		visible_ids[kind]=ids
		rendered_instances[kind]=visuals
		mesh.visible_instance_count = n
		visible_counts[kind] = n

static func _part(s: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, radius: Vector3, colour: Color) -> void:
	Nature._blob(s, p, radius, 8, 5, [colour, colour.darkened(0.13), colour.lightened(0.10)], rng, false)

static func _model(kind: String, phase: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + SPECIES.keys().find(kind) * 91
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind in ANIMALS:
		return SpeciesModels.animal(kind)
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
				for k in 22:
					var az: float=rng.randf_range(0.0,TAU)
					var along:=Vector3(cos(az),rng.randf_range(-0.45,0.55),sin(az)).normalized()
					var side:=along.cross(Vector3.UP).normalized()
					var p:=twig+Vector3(rng.randf_range(-0.42,0.42),rng.randf_range(-0.22,0.37),rng.randf_range(-0.42,0.42))
					var length: float=rng.randf_range(0.18,0.35)
					var tone: Color=leaf.lightened(rng.randf_range(0.0,0.14)).darkened(rng.randf_range(0.0,0.20))
					SpeciesModels._leaf(s,p,p+along*length,length*0.29,tone)
				if phase==0 or phase==2:
					var fruit:=twig+Vector3.DOWN*0.17
					var radius: float=0.07 if phase==0 else 0.11
					var hue:=Color("#f0d5d6") if phase==0 else Color("#ba4434")
					Nature._blob(s,fruit,Vector3.ONE*radius,5,3,[hue,hue.darkened(0.18),hue.lightened(0.1)],rng,false)
	else:
		return SpeciesModels.plant(kind,phase)
	return s.commit()
