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
		var data := PackedFloat32Array()
		data.resize(count * 16)
		for i in count:
			var point: Vector4 = locations[i]
			var appearance: Vector2 = looks[i]
			var scale_x := point.w
			var scale_y := point.w
			if kind == "grass":
				scale_x *= 1.65
				scale_y *= 0.78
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
