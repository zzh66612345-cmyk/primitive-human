extends RefCounted
const WorldScale := preload("res://src/map/world_scale.gd")

const Config := preload("res://src/map/map_config.gd")
const SAND := Color("#a99571")
const LOAM := Color("#786751")
const MEADOW := Color("#797c51")
const GRASS := Color("#526745")
const FOREST := Color("#3b4f3c")
const STONE := Color("#79796d")
const SUMMIT := Color("#a4a399")

var config: Resource
var map_seed: int
var half: float
var side: int
var axis_samples: int
var heights := PackedFloat32Array()
var populations: Array[Dictionary] = []
const START_CLEAR_RADIUS := 3.5
var adult_start := Vector2.INF
var cave := Vector3.ZERO
var cave_heading := 0.0
var _noise := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
var _wet := FastNoiseLite.new()
var _phase: float
var _lake_z: float

func _init(settings: Resource, seed_value: int) -> void:
	config = settings
	map_seed = seed_value
	half = settings.size_metres * 0.5
	side = settings.size_metres / settings.chunk_metres
	axis_samples = settings.size_metres / settings.sample_metres + 1
	heights.resize(axis_samples * axis_samples)
	for item in [[_noise, 8191, 0.0031, 4], [_fine, 2729, 0.012, 3], [_wet, 4241, 0.005, 3]]:
		var source := item[0] as FastNoiseLite
		source.seed = int((seed_value + item[1]) % 2147483647)
		source.frequency = item[2]
		source.fractal_octaves = item[3]
	_phase = float(posmod(seed_value, 983)) / 983.0 * TAU
	_lake_z = half * (0.30 + sin(_phase) * 0.10)

func generate(report: Callable, permitted := Callable()) -> bool:
	for row in axis_samples:
		if row % 12 == 0 and permitted.is_valid() and not permitted.call():
			return false
		var z: float = row * config.sample_metres - half
		for column in axis_samples:
			var x: float = column * config.sample_metres - half
			heights[row * axis_samples + column] = snappedf(_shape(x, z), 1.0 / 1024.0)
		if row % 12 == 0:
			report.call(0.62 * (row + 1) / axis_samples)
	_place_cave()
	_choose_adult_start()
	for z in side:
		if permitted.is_valid() and not permitted.call():
			return false
		for x in side:
			populations.append(_grow_chunk(Vector2i(x, z)))
		report.call(0.62 + 0.38 * (z + 1) / side)
	return true

func _choose_adult_start() -> void:
	if config.profile_id not in ["","valley"]:
		return
	var origin := Vector2(-161.7893,66.15) if map_seed == 128304 else Vector2(float(river(80.0).x)-65.0,80.0)
	for ring in range(16):
		for sector in (1 if ring == 0 else 16):
			var a := TAU*float(sector)/16.0
			var p := origin+Vector2(cos(a),sin(a))*float(ring)*3.0
			if absf(p.x)>half-15.0 or absf(p.y)>half-15.0 or bank_distance(p.x,p.y)<8.0:
				continue
			if water_info(p.x,p.y).wet or normal_at(p.x,p.y).y<0.997 or p.distance_to(Vector2(cave.x,cave.z))<30.0:
				continue
			adult_start=p
			return

func in_start_clearing(p: Vector2, margin: float = 0.0) -> bool:
	return adult_start.is_finite() and p.distance_squared_to(adult_start)<pow(START_CLEAR_RADIUS+margin,2)

func chunk_origin(index: Vector2i) -> Vector2:
	return Vector2(index) * config.chunk_metres - Vector2(half, half)

func river(z: float) -> Dictionary:
	var bend := 145.0 * sin(z * 0.0031 + _phase) + 48.0 * sin(z * 0.0091 - _phase * 0.47) + z * 0.085
	# Independent, continuous left/right bank meanders. Keep a guaranteed wet
	# channel even at the narrowest reach and at the terrain LOD sample spacing.
	var bank := maxf(25.0, float(config.river_half_width) + 5.5 * sin(z * 0.013 + _phase) + 4.1 * cos(z * 0.027))
	var rough_left := _fine.get_noise_2d(z * 0.70, 41.0) * 7.0
	var rough_right := _fine.get_noise_2d(z * 0.70, -83.0) * 7.0
	var t := absf(z - _lake_z) / float(config.lake_radius.y)
	var lake: float = config.lake_radius.x * pow(maxf(0.0, 1.0 - t*t), 0.78)
	var transition := 1.0-smoothstep(0.72,1.20,t)
	var lake_left := lake*(0.91+0.17*sin(z*0.012)+0.06*cos(z*0.037))
	var lake_right := lake*(1.08+0.15*cos(z*0.010)+0.07*sin(z*0.031))
	var left := maxf(23.0,bank+rough_left)+lake_left*transition
	var right := maxf(23.0,bank+rough_right)+lake_right*transition
	var d := z - _lake_z
	var fall := maxf(0.0, d - config.lake_radius.y) - maxf(0.0, -d - config.lake_radius.y)
	return {"x":bend,"left":left,"right":right,"level":36.0-fall*0.009,"lake":lake}

func tributary(z: float, primary: Dictionary = {}) -> Dictionary:
	const MEET := -30.0
	if not config.has_tributary or z > MEET:
		return {}
	if primary.is_empty():
		primary = river(z)
	var distance := MEET - z
	var separation := 0.63 * distance + sin(distance * 0.010) * 32.0 * smoothstep(0.0, 115.0, distance)
	var width := 13.5 + 3.2 * sin(z * 0.018 + _phase) + 2.2 * cos(z * 0.008)
	width *= lerpf(0.62, 1.0, smoothstep(0.0, 180.0, separation))
	return {"x":primary.x - separation, "left":width * 0.88, "right":width * 1.12, "level":primary.level, "lake":0.0}

func shore_distance(x: float, reach: Dictionary) -> float:
	return maxf(reach.x - reach.left - x, x - reach.x - reach.right)

func bank_distance(x: float, z: float) -> float:
	var primary := river(z)
	var distance := shore_distance(x, primary)
	var tributary_reach := tributary(z, primary)
	return minf(distance, shore_distance(x, tributary_reach)) if not tributary_reach.is_empty() else distance

func water_info(x: float, z: float) -> Dictionary:
	var stream := river(z)
	var distance := shore_distance(x, stream)
	var branch := tributary(z, stream)
	if not branch.is_empty() and shore_distance(x, branch) < distance:
		distance = shore_distance(x, branch)
		stream = branch
	var ground := height_at(x, z)
	var submerged: bool = distance <= 0.0 and ground < stream.level
	return {"wet":submerged, "kind":("湖泊" if stream.lake > 30.0 else "河流") if submerged else ("湿地" if distance < 22.0 else "陆地"),
		"level":stream.level, "depth":maxf(0.0, stream.level - ground) if submerged else 0.0, "bank_distance":distance, "flow":Vector2(0.0, 1.0)}

func height_at(x: float, z: float) -> float:
	var stride := float(config.sample_metres)
	var fx := clampf((x + half) / stride, 0.0, axis_samples - 1.0)
	var fz := clampf((z + half) / stride, 0.0, axis_samples - 1.0)
	var ix := mini(int(fx), axis_samples - 2)
	var iz := mini(int(fz), axis_samples - 2)
	var offset := iz * axis_samples + ix
	return lerpf(lerpf(heights[offset], heights[offset + 1], fx - ix),
		lerpf(heights[offset + axis_samples], heights[offset + axis_samples + 1], fx - ix), fz - iz)

func visual_height(x: float, z: float) -> float:
	var outside := maxf(absf(x), absf(z)) - half
	if outside <= 0.0:
		return height_at(x, z)
	var edge_sample := height_at(x, z)
	return lerpf(edge_sample, _shape(x, z), smoothstep(0.0, 85.0, outside))

func normal_at(x: float, z: float) -> Vector3:
	var step := float(config.sample_metres)
	return Vector3(visual_height(x - step, z) - visual_height(x + step, z), 2.0 * step,
		visual_height(x, z - step) - visual_height(x, z + step)).normalized()

func moisture(x: float, z: float) -> float:
	return clampf(0.49 + 0.69 * _wet.get_noise_2d(x, z) + 0.27 * exp(-maxf(0.0, bank_distance(x, z)) / 145.0), 0.0, 1.0)

func ground_colour(x: float, z: float, h: float, normal_y: float) -> Color:
	var bank := bank_distance(x, z)
	var wet := moisture(x, z)
	var variation := 0.5 + 0.75 * _fine.get_noise_2d(x, z)
	var shade := MEADOW.lerp(GRASS, smoothstep(0.29, 0.72, wet))
	shade = shade.lerp(FOREST, _tree_cover(x, z, wet) * 0.78)
	shade = shade.lerp(LOAM, smoothstep(0.57, 0.89, variation) * 0.40)
	shade = LOAM.lerp(SAND, smoothstep(-6.0, 6.0, bank)).lerp(shade, smoothstep(5.0, 51.0, bank))
	var exposed := maxf(smoothstep(0.15, 0.44, 1.0 - normal_y), smoothstep(104.0, 225.0, h) * 0.78)
	shade = shade.lerp(STONE.lerp(SUMMIT, smoothstep(158.0, 245.0, h) * 0.54), exposed)
	return shade * (0.92 + 0.15 * variation)

func _shape(x: float, z: float) -> float:
	var stream := river(z)
	var outside := shore_distance(x, stream)
	var branch := tributary(z, stream)
	if not branch.is_empty():
		outside = minf(outside, shore_distance(x, branch))
	var wave := _noise.get_noise_2d(x, z)
	var fine := _fine.get_noise_2d(x, z)
	var nx := x / half
	var nz := z / half
	var west := exp(-pow((nx + 0.66 + 0.10 * sin(nz * 5.3 + _phase)) / 0.37, 2.0)) * smoothstep(0.55, -1.03, nz)
	var east := exp(-pow((nx - 0.76 + 0.08 * cos(nz * 6.5 - _phase)) / 0.28, 2.0))
	var relief: float = config.mountain_height * (west * 1.04 + east * 0.77)
	if config.profile_id == "canyon":
		relief *= lerpf(1.32, 0.80, smoothstep(0.0, 0.9, absf(nz)))
	elif config.profile_id == "north":
		relief += config.mountain_height * 0.48 * exp(-pow((nz + 0.50 + 0.09 * sin(nx * 7.0)) / 0.27, 2.0))
	var ridges := 1.0 - absf(_fine.get_noise_2d(x * 0.44 + 73.0, z * 0.44))
	var rock_ribs := pow(1.0-absf(_noise.get_noise_2d(x*2.6+14.0,z*2.6-63.0)),3.0)
	var high: float = stream.level + 12.0 + relief * (0.55 + 0.40 * ridges + 0.40 * wave) + config.hill_height * maxf(-0.15, wave) + fine * (3.0 + relief * 0.035) + relief*0.075*(rock_ribs-0.46)
	if outside <= 0.0:
		var depth: float = 2.7 + 5.6 * smoothstep(27.0, 145.0, stream.lake)
		return stream.level - 0.15 - depth * smoothstep(0.0, 22.0, -outside)
	var shallow: float = stream.level - 0.15 + smoothstep(0.0, 48.0, outside) * (8.0 + 2.7 * wave)
	var land := lerpf(shallow, maxf(stream.level + 5.0, high), smoothstep(31.0, 218.0, outside))
	# Broad dry terraces leave room for later construction without imposing a grid.
	var terrace := exp(-pow((nx + 0.35) / 0.25, 2.0) - pow((nz - 0.58) / 0.32, 2.0))
	var base:=lerpf(land, stream.level + 15.0 + 1.7 * wave + fine, terrace * smoothstep(55.0, 125.0, outside) * 0.88)
	# Low rolling meadow hummocks, tapering out before the wet shore and construction terraces.
	var micro:=_fine.get_noise_2d(x*2.1+79.0,z*2.1-37.0)*0.85+sin(x*0.093+sin(z*0.063))*sin(z*0.071)*0.38
	return base+micro*smoothstep(70.0,145.0,outside)*(1.0-terrace*0.82)

func _place_cave() -> void:
	var point := Vector2(-half * 0.58, -half * 0.21)
	var flat := normal_at(point.x, point.y)
	var downslope := Vector2(flat.x, flat.z)
	if downslope.length() < 0.04:
		downslope = Vector2.RIGHT
	downslope = downslope.normalized()
	cave_heading = atan2(downslope.x, downslope.y)
	var entry := point + downslope * 5.0
	var floor_height := height_at(entry.x, entry.y) - 0.35
	cave = Vector3(point.x, floor_height, point.y)
	var stride: float = config.sample_metres
	var centre := Vector2i((point + Vector2.ONE * half) / stride)
	for z in range(maxi(0, centre.y - 6), mini(axis_samples, centre.y + 7)):
		for x in range(maxi(0, centre.x - 6), mini(axis_samples, centre.x + 7)):
			var offset := Vector2(x * stride - half, z * stride - half) - point
			var across := absf(offset.cross(downslope))
			var depth := offset.dot(downslope)
			var core := (1.0 - smoothstep(4.0, 12.0, across)) * smoothstep(-11.0, -3.0, depth) * (1.0 - smoothstep(9.0, 25.0, depth))
			var index := z * axis_samples + x
			heights[index] = snappedf(lerpf(heights[index], floor_height - 0.08 * maxf(0, depth), core), 1.0 / 1024.0)

func _tree_cover(x: float, z: float, humidity: float) -> float:
	var grove := _fine.get_noise_2d(x * 0.41 + 113.0, z * 0.41 - 83.0)
	return smoothstep(0.36, 0.71, humidity * 0.79 + 0.15 + grove * 0.58 + config.canopy_bias)

func _grow_chunk(index: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed ^ (index.x * 73856093) ^ (index.y * 19349663) ^ 5017
	var start := chunk_origin(index)
	var kinds := {"oak": [], "pine": [], "shrub": [], "grass": [], "herb": [], "reed": [], "rock": []}
	var span: float = config.chunk_metres
	for i in config.forest_density + config.ground_cover_density:
		var x := start.x + rng.randf_range(1.5, span - 1.5)
		var z := start.y + rng.randf_range(1.5, span - 1.5)
		var bank := bank_distance(x, z)
		var normal := normal_at(x, z)
		var height := height_at(x, z)
		var humidity := moisture(x, z)
		var roll := rng.randf()
		var scale_random := rng.randf()
		var heading := rng.randf_range(0.0, TAU)
		var tint := rng.randf_range(0.83, 1.13)
		if bank < -1.0 or Vector2(x - cave.x, z - cave.z).length_squared() < 25.0 * 25.0:
			continue
		var species := ""
		var size := 1.0
		if i < config.forest_density:
			if roll < (0.14 + (1.0 - normal.y) * 0.74) and bank > 1.5:
				species = "rock"
				size = lerpf(0.25, 2.15, pow(scale_random, 2.2))
			elif bank > 5.0 and normal.y > 0.73 and height < 224.0 and roll < _tree_cover(x, z, humidity) * 0.91:
				var pine_chance: float = config.pine_fraction
				species = "pine" if height > 91.0 or scale_random > 1.0 - pine_chance else "oak"
				size = lerpf(0.60, 1.56, scale_random)
			elif bank > 2.0 and normal.y > 0.77 and roll > 0.80 and humidity > 0.43:
				species = "shrub"
				size = lerpf(0.55, 1.5, scale_random)
		elif bank < 13.0 and height < 56.0:
			species = "reed" if humidity > 0.56 else "herb"
			size = lerpf(0.62, 1.65, scale_random)
		elif normal.y > 0.80 and height < 190.0 and roll < humidity + 0.12:
			species = "herb" if roll < 0.13 else "grass"
			size = lerpf(0.68, 1.42, scale_random)
		if not species.is_empty():
			kinds[species].append(Vector4(x, height - 0.17, z, size))
			var extra: String = species + "_look"
			if not kinds.has(extra):
				kinds[extra] = []
			kinds[extra].append(Vector2(heading, tint))
	_add_woodland(index,kinds)
	# Keep the fixed clearing independent of camera position and chunk LOD.
	for kind in ["oak","pine","shrub","grass","herb","reed","rock"]:
		var buffer: float = 7.0 if kind in ["oak","pine"] else (1.8 if kind in ["shrub","rock"] else 0.7)
		for i in range(kinds[kind].size()-1,-1,-1):
			var plant: Vector4 = kinds[kind][i]
			if in_start_clearing(Vector2(plant.x,plant.z),buffer*plant.w):
				kinds[kind].remove_at(i)
				kinds[kind+"_look"].remove_at(i)
	# Preserve coordinates, RNG order and clearing from the published world.
	# A stable independent heading sample assigns four size classes.
	for kind in ["oak","pine"]:
		for i in kinds[kind].size():
			var tree: Vector4 = kinds[kind][i]
			var look: Vector2 = kinds[kind+"_look"][i]
			tree.w=WorldScale.tree_scale(fposmod(look.x,TAU)/TAU)
			kinds[kind][i]=tree
	return kinds

## Continuous potential canopy cover, with sheltered shore groves and soft edges.
func woodland_strength(x: float,z: float) -> float:
	var first := Vector2((x+320.0)/205.0,(z+310.0)/245.0)
	var second := Vector2((x-350.0)/185.0,(z-310.0)/220.0)
	var distance := minf(first.length(),second.length())
	# Additional stands in the expanded north and south, leaving the central meadow intact.
	if half>=1800.0:
		for stand in [Vector2(-440,-1160),Vector2(460,-1160),Vector2(-490,1120),Vector2(490,1250),Vector2(-420,650),Vector2(490,-610),Vector2(-770,-440),Vector2(820,350),Vector2(-650,1530),Vector2(680,-1510)]:
			var local := Vector2((x-stand.x)/315.0,(z-stand.y)/375.0)
			distance=minf(distance,local.length())
	var irregularity := _fine.get_noise_2d(x*0.68+19.0,z*0.68-41.0)*0.32
	var main_canopy := 1.0-smoothstep(0.38,1.20,distance+irregularity)
	var reach := river(z)
	var bank := shore_distance(x,reach)
	var channel_grove := 1.0-smoothstep(0.30,1.12,absf(z+250.0)/158.0+irregularity)
	var lake_grove := 1.0-smoothstep(0.26,1.12,absf(z-_lake_z)/174.0+irregularity)
	var shore_grove := maxf(channel_grove*0.78,lake_grove*0.74)
	shore_grove *= smoothstep(14.0,34.0,bank)*(1.0-smoothstep(69.0,135.0,bank))
	return maxf(main_canopy,shore_grove)

func _add_woodland(index: Vector2i,kinds: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed=map_seed ^ (index.x*19349663) ^ (index.y*73856093) ^ 89231
	var origin := chunk_origin(index)
	var span: int=config.chunk_metres
	var occupied := {}
	for kind in ["oak","pine"]:
		for item: Vector4 in kinds[kind]:
			_occupy_woodland(occupied,Vector2(item.x,item.z))
	# The lattice supplies candidates only. Positions, occupancy, and ages vary.
	var stations: Array[Vector2] = []
	for z in range(5,span-4,7):
		for x in range(5,span-4,7):
			stations.append(Vector2(x,z))
	for i in range(stations.size()-1,0,-1):
		var swap_index := rng.randi_range(0,i)
		var saved := stations[i]
		stations[i]=stations[swap_index]
		stations[swap_index]=saved
	var added := 0
	for station in stations:
		var x := station.x
		var z := station.y
		# Retain broad meadows between stands while keeping the core dense.
		if woodland_strength(origin.x+x,origin.y+z)<0.05:
			continue
		if added>=295:
			return
		var p := origin+Vector2(x+rng.randf_range(-3.1,3.1),z+rng.randf_range(-3.1,3.1))
		var strength := woodland_strength(p.x,p.y)
		if strength<0.08 or rng.randf()>pow(strength,1.22)*0.96:
			continue
		if bank_distance(p.x,p.y)<19.0 or normal_at(p.x,p.y).y<0.75 or p.distance_squared_to(Vector2(cave.x,cave.z))<900.0:
			continue
		var height := height_at(p.x,p.y)
		if height>208.0 or water_info(p.x,p.y).wet:
			continue
		var age := rng.randf()
		var spacing := lerpf(3.45,6.05,age)
		if not _woodland_clear(occupied,p,spacing):
			continue
		var pine_fraction := clampf(config.pine_fraction + (height-54.0)*0.005,0.13,0.96)
		var kind := "pine" if height>119.0 or rng.randf()<pine_fraction else "oak"
		var size := lerpf(0.36,0.73,age/0.24) if age<0.24 else lerpf(0.83,1.58,(age-0.24)/0.76)
		_woodland_plant(kinds,kind,p,height,size,rng)
		_occupy_woodland(occupied,p)
		if strength > 0.38 and rng.randf()<0.46:
			var shrub := p+Vector2.from_angle(rng.randf_range(0.0,TAU))*rng.randf_range(2.6,5.4)
			if Rect2(origin+Vector2.ONE,Vector2.ONE*(span-2.0)).has_point(shrub) and bank_distance(shrub.x,shrub.y)>21.0:
				_woodland_plant(kinds,"shrub",shrub,height_at(shrub.x,shrub.y),rng.randf_range(0.57,1.30),rng)
		added+=1

func _woodland_plant(kinds: Dictionary, kind: String, point: Vector2, elevation: float, size: float, rng: RandomNumberGenerator) -> void:
	kinds[kind].append(Vector4(point.x,elevation-0.17,point.y,size))
	var key := kind+"_look"
	if not kinds.has(key):
		kinds[key]=[]
	kinds[key].append(Vector2(rng.randf_range(0.0,TAU),rng.randf_range(0.84,1.12)))

func _woodland_cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x/7.0),floori(point.y/7.0))

func _occupy_woodland(occupied: Dictionary, point: Vector2) -> void:
	var cell := _woodland_cell(point)
	if not occupied.has(cell):
		occupied[cell]=[]
	occupied[cell].append(point)

func _woodland_clear(occupied: Dictionary, point: Vector2, spacing: float) -> bool:
	var centre := _woodland_cell(point)
	for z in range(-1,2):
		for x in range(-1,2):
			for other: Vector2 in occupied.get(centre+Vector2i(x,z),[]):
				if point.distance_squared_to(other)<spacing*spacing:
					return false
	return true

func natural_objects(index: Vector2i) -> Dictionary:
	return populations[index.y * side + index.x]

func camera_clearance(x: float, z: float) -> float:
	var floor_height := height_at(x, z)
	var water := water_info(x, z)
	if water.wet:
		floor_height = maxf(floor_height, water.level)
	var world_point := Vector2(x, z)
	var cave_distance:=world_point.distance_to(Vector2(cave.x,cave.z))
	var cave_weight:=1.0-smoothstep(16.0,35.0,cave_distance)
	floor_height=maxf(floor_height,lerpf(floor_height,maxf(floor_height,cave.y+10.0),cave_weight))
	var grid := (world_point+Vector2.ONE*half)/float(config.chunk_metres)
	var margin: float = 20.0/config.chunk_metres
	for bz in range(maxi(0,floori(grid.y-margin)),mini(side,floori(grid.y+margin)+1)):
		for bx in range(maxi(0,floori(grid.x-margin)),mini(side,floori(grid.x+margin)+1)):
			var local := natural_objects(Vector2i(bx, bz))
			for species in ["oak", "pine", "rock"]:
				for item: Vector4 in local[species]:
					var radius := (4.3 if species == "oak" else (3.0 if species == "pine" else 3.6)) * item.w
					var d:=world_point.distance_to(Vector2(item.x,item.z))
					if d<radius*1.8:
						var weight:=1.0-smoothstep(radius*0.82,radius*1.8,d)
						var peak:=maxf(floor_height,item.y+item.w*(WorldScale.TREE_REFERENCE_HEIGHT if species!="rock" else 2.0))
						floor_height=maxf(floor_height,lerpf(floor_height,peak,weight))
	return floor_height + 3.7
