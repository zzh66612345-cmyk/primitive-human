extends RefCounted
## World data stays immutable after generation. Workers only produce packed transforms.
const TERRAIN := preload("res://src/map/terrain_mesh.gd")
const TREES := ["oak","pine"]
const TYPES := ["oak", "pine", "shrub", "grass", "herb", "reed", "rock"]
const GROUND := ["grass", "herb", "reed"]
const NEAR_TREE_RADIUS := 29.0
const MIDDLE_TREE_RADIUS := 100.0
## Grass geometry disabled: retain terrain albedo and ecological vegetation.

static func tree_index(i: int, size: int, count: int) -> int:
	return mini(size-1,int(float(i)*size/count))

static func prepare(world: RefCounted, coordinate: Vector2i, mode: int, density: float, terrain_step := 10, eye := Vector3.INF) -> Dictionary:
	var objects: Dictionary = world.natural_objects(coordinate)
	var origin: Vector2 = world.chunk_origin(coordinate)
	var batches := {}
	for kind in TYPES:
		if kind == "grass":
			continue
		if mode == 0 and kind in GROUND:
			continue
		if mode == 0 and kind == "shrub":
			continue
		var locations: Array = objects[kind]
		var count := ceili(locations.size() * density)
		if count == 0:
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
			selected.append(centre)
			selected_looks.append(look)
		var data := PackedFloat32Array()
		data.resize(selected.size() * 16)
		for i in selected.size():
			var point: Vector4 = selected[i]
			var appearance: Vector2 = selected_looks[i]
			var scale_x := point.w
			var scale_y := point.w
			if kind in TREES:
				scale_x *= 1.0 + sin(appearance.x*2.7)*0.06
				# No extra random height multiplier: the record is authoritative.
				scale_y = point.w
			var c := cos(appearance.x) * scale_x
			var s := sin(appearance.x) * scale_x
			var k := i * 16
			data[k] = c
			data[k + 2] = s
			data[k + 3] = point.x - origin.x
			data[k + 5] = scale_y
			data[k + 7] = TERRAIN.ground_at(world,origin,terrain_step,Vector2(point.x,point.z))-0.08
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
				var distance := eye.distance_squared_to(Vector3(point.x,point.y+5.0*point.w,point.z))
				var lod := 0
				if distance < MIDDLE_TREE_RADIUS*MIDDLE_TREE_RADIUS:
					lod = 1
					if mode == 2 and distance < NEAR_TREE_RADIUS*NEAR_TREE_RADIUS:
						lod = 2
				levels[lod].append_array(data.slice(i*16,(i+1)*16))
			for lod in levels.size():
				if not levels[lod].is_empty():
					batches[kind+":"+str(lod)]=levels[lod]
		else:
			batches[kind] = data
	return batches

