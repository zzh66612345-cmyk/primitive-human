extends RefCounted
## World data stays immutable after generation. Workers only produce packed transforms.
const TERRAIN := preload("res://src/map/terrain_mesh.gd")
const TREES := ["oak","pine"]
const TYPES := ["oak", "pine", "shrub", "grass", "herb", "reed", "rock"]
const GROUND := ["grass", "herb", "reed"]
const NEAR_TREE_RADIUS := 29.0
const MIDDLE_TREE_RADIUS := 100.0
const SHORT_GRASS_RADIUS := 24.0
const SHORT_GRASS_STEP := 0.72

static func tree_index(i: int, size: int, count: int) -> int:
	return mini(size-1,int(float(i)*size/count))

static func prepare(world: RefCounted, coordinate: Vector2i, mode: int, density: float, terrain_step := 10, eye := Vector3.INF) -> Dictionary:
	var objects: Dictionary = world.natural_objects(coordinate)
	var origin: Vector2 = world.chunk_origin(coordinate)
	var batches := {}
	var roots := {}
	if mode > 0:
		for tree_kind in TREES:
			var plants: Array = objects[tree_kind]
			var tree_count := ceili(plants.size()*density)
			for i in tree_count:
				var plant: Vector4 = plants[tree_index(i,plants.size(),tree_count)]
				var cell := _root_cell(plant.x,plant.z)
				if not roots.has(cell):
					roots[cell]=[]
				roots[cell].append(plant)
	for kind in TYPES:
		if mode == 0 and kind in GROUND:
			continue
		if mode == 0 and kind == "shrub":
			continue
		var locations: Array = objects[kind]
		var count := ceili(locations.size() * density)
		if count == 0 and not (kind == "grass" and mode == 2 and eye.is_finite()):
			continue
		var looks: Array = objects.get(kind + "_look",[])
		# Near-only satellite tufts form irregular grass patches without changing
		# the deterministic saved world population or adding far-view batches.
		var selected: Array[Vector4] = []
		var selected_looks: Array[Vector2] = []
		for i in count:
			# Sample the entire tree population, including appended woodland stands.
			var chosen := tree_index(i,locations.size(),count)
			var centre: Vector4=locations[chosen]
			var look: Vector2=looks[chosen]
			# At strategic distance the ground material represents small stones.
			# Keep larger landmarks and draw all rock sizes in the closer batches.
			if mode == 0 and kind == "rock" and centre.w < 0.85:
				continue
			if kind in GROUND and eye.is_finite() and Vector2(centre.x-eye.x,centre.z-eye.z).length_squared()>180.0*180.0:
				continue
			if kind == "grass" and _near_root(centre.x,centre.z,roots):
				continue
			selected.append(centre)
			selected_looks.append(look)
			if kind!="grass" or mode!=2:
				continue
			for j in 3:
				var angle: float=look.x+2.399963*float(j+1)
				var distance: float=0.95+float(j)*0.88
				var x: float=centre.x+cos(angle)*distance
				var z: float=centre.z+sin(angle)*distance
				if x<origin.x+0.3 or z<origin.y+0.3 or x>origin.x+world.config.chunk_metres-0.3 or z>origin.y+world.config.chunk_metres-0.3:
					continue
				if world.in_start_clearing(Vector2(x,z),0.7) or _near_root(x,z,roots) or world.bank_distance(x,z)<1.0 or world.normal_at(x,z).y<0.77 or Vector2(x-world.cave.x,z-world.cave.z).length_squared()<625.0:
					continue
				selected.append(Vector4(x,world.height_at(x,z)-0.12,z,centre.w*(0.67+0.12*j)))
				selected_looks.append(Vector2(angle,clampf(look.y+0.05*(j-1),0.78,1.16)))
		var regular_count := selected.size()
		# Small near-field ground cover, bounded to one local camera neighbourhood.
		if kind == "grass" and mode == 2 and eye.is_finite():
			var span: float = world.config.chunk_metres
			var low := Vector2(maxf(origin.x+0.5,eye.x-SHORT_GRASS_RADIUS),maxf(origin.y+0.5,eye.z-SHORT_GRASS_RADIUS))
			var high := Vector2(minf(origin.x+span-0.5,eye.x+SHORT_GRASS_RADIUS),minf(origin.y+span-0.5,eye.z+SHORT_GRASS_RADIUS))
			for iz in range(ceili(low.y/SHORT_GRASS_STEP),floori(high.y/SHORT_GRASS_STEP)+1):
				for ix in range(ceili(low.x/SHORT_GRASS_STEP),floori(high.x/SHORT_GRASS_STEP)+1):
					var p := Vector2(ix,iz)*SHORT_GRASS_STEP
					p += Vector2(sin(ix*12.73+iz*3.17),cos(iz*9.21+ix*2.41))*0.27
					if p.distance_squared_to(Vector2(eye.x,eye.z))>SHORT_GRASS_RADIUS*SHORT_GRASS_RADIUS or world.in_start_clearing(p,0.7):
						continue
					if p.x<origin.x+0.3 or p.y<origin.y+0.3 or p.x>origin.x+span-0.3 or p.y>origin.y+span-0.3:
						continue
					if _near_root(p.x,p.y,roots) or world.bank_distance(p.x,p.y)<2.0 or world.normal_at(p.x,p.y).y<0.82:
						continue
					if p.distance_squared_to(Vector2(world.cave.x,world.cave.z))<625.0:
						continue
					var variation := 0.5+0.5*sin(ix*5.23+iz*7.19)
					selected.append(Vector4(p.x,world.height_at(p.x,p.y),p.y,lerpf(0.35,0.58,variation)))
					selected_looks.append(Vector2(variation*TAU,lerpf(0.82,1.08,variation)))
		var data := PackedFloat32Array()
		data.resize(selected.size() * 16)
		for i in selected.size():
			var point: Vector4 = selected[i]
			var appearance: Vector2 = selected_looks[i]
			var scale_x := point.w
			var scale_y := point.w
			if kind == "grass":
				scale_x *= 2.15 if i >= regular_count else 1.35
				scale_y *= 0.48
			elif kind in TREES:
				scale_x *= 1.0 + sin(appearance.x*2.7)*0.10
				scale_y *= 1.0 + cos(appearance.x*1.8)*0.08
			var c := cos(appearance.x) * scale_x
			var s := sin(appearance.x) * scale_x
			var k := i * 16
			data[k] = c
			data[k + 2] = s
			data[k + 3] = point.x - origin.x
			data[k + 5] = scale_y
			data[k + 7] = TERRAIN.ground_at(world,origin,terrain_step,Vector2(point.x,point.z))-(0.012 if kind == "grass" else 0.08)
			if kind in TREES:
				var location := Vector2(point.x,point.z)
				var ground := TERRAIN.ground_at(world,origin,terrain_step,location)
				data[k + 7] = ground - 0.055 * point.w
				if mode > 0:
					var slope_x := (TERRAIN.ground_at(world,origin,terrain_step,location+Vector2.RIGHT*0.8)
						- TERRAIN.ground_at(world,origin,terrain_step,location-Vector2.RIGHT*0.8))/1.6
					var slope_z := (TERRAIN.ground_at(world,origin,terrain_step,location+Vector2.DOWN*0.8)
						- TERRAIN.ground_at(world,origin,terrain_step,location-Vector2.DOWN*0.8))/1.6
					data[k + 4] = slope_x*c - slope_z*s
					data[k + 6] = slope_x*s + slope_z*c
			data[k + 8] = -s
			data[k + 10] = c
			data[k + 11] = point.z - origin.y
			data[k + 12] = appearance.y
			data[k + 13] = appearance.y
			data[k + 14] = appearance.y
			data[k + 15] = 1.0
		if mode > 0 and kind in TREES and eye.is_finite():
			var levels := [PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
			for i in selected.size():
				var point: Vector4 = selected[i]
				var distance := eye.distance_squared_to(Vector3(point.x,point.y+6.4*point.w,point.z))
				var lod := 0
				if distance < MIDDLE_TREE_RADIUS*MIDDLE_TREE_RADIUS:
					lod = 1
					if mode == 2 and distance < NEAR_TREE_RADIUS*NEAR_TREE_RADIUS:
						lod = 2
				levels[lod].append_array(data.slice(i*16,(i+1)*16))
			for lod in levels.size():
				if not levels[lod].is_empty():
					batches[kind+":"+str(lod)]=levels[lod]
		elif kind == "grass" and selected.size()>regular_count:
			# Dense low grass uses the eight-blade middle mesh (24 triangles)
			# rather than the 26-blade near mesh, keeping the extra geometry bounded.
			if regular_count>0:
				batches[kind]=data.slice(0,regular_count*16)
			batches["grass:1"]=data.slice(regular_count*16)
		else:
			batches[kind] = data
	return batches


static func _root_cell(x: float,z: float) -> Vector2i:
	return Vector2i(floori(x/4.0),floori(z/4.0))

static func _near_root(x: float,z: float, roots: Dictionary) -> bool:
	var cell := _root_cell(x,z)
	var p := Vector2(x,z)
	for dy in range(-1,2):
		for dx in range(-1,2):
			for root: Vector4 in roots.get(cell+Vector2i(dx,dy),[]):
				if p.distance_squared_to(Vector2(root.x,root.z)) < pow(1.29*root.w+0.24,2):
					return true
	return false
