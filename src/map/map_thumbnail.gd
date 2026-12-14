extends RefCounted

const SIZE := 160

static func render(world: RefCounted) -> Image:
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var span: float = world.half * 2.0
	var light := Vector3(-0.42, 0.83, -0.36).normalized()
	for row in SIZE:
		var z: float = (row + 0.5) * span / SIZE - world.half
		for column in SIZE:
			var x: float = (column + 0.5) * span / SIZE - world.half
			var h: float = world.height_at(x, z)
			var water: Dictionary = world.water_info(x, z)
			var normal: Vector3 = world.normal_at(x, z)
			var color: Color = world.ground_colour(x, z, h, normal.y)
			if water.wet:
				color = Color("#6e9d91").lerp(Color("#26535c"), clampf(water.depth / 8.0, 0.0, 1.0))
			else:
				color *= 0.62 + 0.48 * clampf(light.dot(normal), 0.0, 1.0)
				if world.config.profile_id == "north":
					color = color.lerp(Color("#b9c5c6"), smoothstep(0.18, 0.88, normal.y) * (0.30 + smoothstep(56.0, 160.0, h) * 0.56))
			image.set_pixel(column, row, color)
	for chunk in world.populations:
		for kind in ["oak","pine"]:
			for tree: Vector4 in chunk[kind]:
				var x := clampi(int((tree.x + world.half) * SIZE / span), 0, SIZE - 1)
				var z := clampi(int((tree.z + world.half) * SIZE / span), 0, SIZE - 1)
				var color := image.get_pixel(x, z)
				image.set_pixel(x, z, color.lerp(Color("#354d39" if kind == "pine" else "#485739"), 0.40))
	return image

static func path_for(id: String) -> String:
	return "res://assets/terrain/v09/previews/%s.png" % id
