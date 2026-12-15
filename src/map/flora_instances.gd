extends RefCounted
## World data stays immutable after generation. Workers only produce packed transforms.
const TYPES := ["oak", "pine", "shrub", "grass", "herb", "reed", "rock"]
const GROUND := ["grass", "herb", "reed"]

static func prepare(world: RefCounted, coordinate: Vector2i, mode: int, density: float) -> Dictionary:
	var objects: Dictionary = world.natural_objects(coordinate)
	var origin: Vector2 = world.chunk_origin(coordinate)
	var batches := {}
	for kind in TYPES:
		if mode < 2 and kind in GROUND:
			continue
		if mode == 0 and kind == "shrub":
			continue
		var locations: Array = objects[kind]
		var count := ceili(locations.size() * density)
		if count == 0:
			continue
		var looks: Array = objects[kind + "_look"]
		# Near-only satellite tufts form irregular grass patches without changing
		# the deterministic saved world population or adding far-view batches.
		var selected: Array[Vector4] = []
		var selected_looks: Array[Vector2] = []
		for i in count:
			# Sample the entire tree population, including appended woodland stands.
			var chosen := mini(locations.size()-1,int(float(i)*locations.size()/count)) if kind in ["oak","pine"] else i
			var centre: Vector4=locations[chosen]
			var look: Vector2=looks[chosen]
			selected.append(centre)
			selected_looks.append(look)
			if kind!="grass" or mode!=2:
				continue
			for j in 2:
				var angle: float=look.x+2.399963*float(j+1)
				var distance: float=1.8+float(j)*1.2
				var x: float=centre.x+cos(angle)*distance
				var z: float=centre.z+sin(angle)*distance
				if x<origin.x+0.3 or z<origin.y+0.3 or x>origin.x+world.config.chunk_metres-0.3 or z>origin.y+world.config.chunk_metres-0.3:
					continue
				if world.bank_distance(x,z)<1.0 or world.normal_at(x,z).y<0.77 or Vector2(x-world.cave.x,z-world.cave.z).length_squared()<625.0:
					continue
				selected.append(Vector4(x,world.height_at(x,z)-0.12,z,centre.w*(0.72+0.14*j)))
				selected_looks.append(Vector2(angle,clampf(look.y+0.05*(j-1),0.78,1.16)))
		var data := PackedFloat32Array()
		data.resize(selected.size() * 16)
		for i in selected.size():
			var point: Vector4 = selected[i]
			var appearance: Vector2 = selected_looks[i]
			var scale_x := point.w
			var scale_y := point.w
			if kind == "grass":
				scale_x *= 1.85
				scale_y *= 1.04
			var c := cos(appearance.x) * scale_x
			var s := sin(appearance.x) * scale_x
			var k := i * 16
			data[k] = c
			data[k + 2] = s
			data[k + 3] = point.x - origin.x
			data[k + 5] = scale_y
			data[k + 7] = point.y
			data[k + 8] = -s
			data[k + 10] = c
			data[k + 11] = point.z - origin.y
			data[k + 12] = appearance.y
			data[k + 13] = appearance.y
			data[k + 14] = appearance.y
			data[k + 15] = 1.0
		batches[kind] = data
	return batches
