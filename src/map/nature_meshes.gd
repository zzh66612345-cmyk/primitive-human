extends RefCounted

const PALETTES := {
	"oak": [Color("#657d3e"), Color("#43592e"), Color("#8d9b54")],
	"pine": [Color("#4f6944"), Color("#344b31"), Color("#71825a")],
	"shrub": [Color("#656f43"), Color("#75794b"), Color("#888354")],
	"rock": [Color("#7c7b71"), Color("#66685e"), Color("#92907f")],
	"grass": [Color("#708742"), Color("#98a65b"), Color("#4c6735")],
	"herb": [Color("#65784c"), Color("#9b955d"), Color("#556647")],
	"reed": [Color("#73794d"), Color("#a59461"), Color("#62633b")],
}

static func prototype(kind: String, detail: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 131 + ["oak", "pine", "shrub", "rock", "grass", "herb", "reed"].find(kind) * 127
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shades: Array = PALETTES[kind]
	match kind:
		"oak":
			_wood(mesh, [Vector3.ZERO, Vector3(0.15, 2.8, 0.2), Vector3(-0.26, 6.1, -0.1), Vector3(0.2, 9, 0.5)], [0.44, 0.29, 0.16, 0.035], 7 if detail else 5)
			var count := 7 if detail else 4
			for i in count:
				var angle := TAU * i / count + rng.randf_range(-0.41, 0.41)
				var horizontal := Vector3(cos(angle), 0, sin(angle))
				var peak := horizontal * rng.randf_range(1.46, 3.1) + Vector3.UP * rng.randf_range(7.0, 10.9)
				if detail:
					_wood(mesh, [Vector3(0, 4.0 + i * 0.28, 0), peak * 0.78 + horizontal * 0.50, peak], [0.145, 0.082, 0.018], 5)
				if detail:
					for j in 3:
						var scatter := Vector3(rng.randf_range(-1.35,1.35),rng.randf_range(-0.9,1.1),rng.randf_range(-1.35,1.35))
						_blob(mesh,peak+scatter,Vector3(1.20,1.12,1.18)*rng.randf_range(0.75,1.2),8,4,shades,rng,false)
					_leaf_sprays(mesh,peak,2.35,52,shades,rng)
				else:
					_blob(mesh,peak,Vector3(2.45,2.05,2.4)*rng.randf_range(0.78,1.12),6,3,shades,rng,true)
			_blob(mesh,Vector3(-0.2,10.0,0.4),Vector3(2.45,2.15,2.3),7 if detail else 6,3,shades,rng,true)
		"pine":
			_wood(mesh, [Vector3.ZERO, Vector3(0.14, 5.0, 0.2), Vector3(-0.16, 10.0, 0), Vector3(0.26, 14.2, 0.23)], [0.35, 0.21, 0.11, 0.024], 6 if detail else 5)
			var layers := 7 if detail else 4
			for i in layers:
				var t := float(i) / layers
				var width := lerpf(3.15, 0.69, t)
				var centre := Vector3(rng.randf_range(-0.27, 0.27), lerpf(4.2, 13.2, t), rng.randf_range(-0.34, 0.34))
				_bough(mesh,centre,width,3.45-t,10 if detail else 6,shades,rng)
				if detail:
					for j in 5:
						var angle := TAU*j/5.0 + t*3.1
						var tip := centre+Vector3(cos(angle)*width*0.72,0.18,sin(angle)*width*0.72)
						_bough(mesh,tip,width*0.43,1.25-t*0.50,5,shades,rng)
		"shrub":
			for i in (5 if detail else 3):
				var a := i * 2.399
				_blob(mesh, Vector3(cos(a) * 0.66, 0.67 + rng.randf_range(0, 0.43), sin(a) * 0.72),
					Vector3(1.0, 0.76, 0.88) * rng.randf_range(0.70, 1.15), 6, 3, shades, rng, false)
		"rock":
			_blob(mesh, Vector3(0, 0.48, 0), Vector3(1.25, 0.74, 0.98), 8 if detail else 6, 3, shades, rng, true)
			if detail:
				_blob(mesh, Vector3(0.68, 0.30, 0.33), Vector3(0.64, 0.43, 0.63), 6, 3, shades, rng, true)
		_:
			_blades(mesh, kind, 19 if detail else 5, shades, rng)
	return mesh.commit()

static func _leaf_sprays(s: SurfaceTool, centre: Vector3, radius: float, count: int, shades: Array, rng: RandomNumberGenerator) -> void:
	for i in count:
		var a := rng.randf_range(0,TAU)
		var out := Vector3(cos(a),rng.randf_range(-0.45,0.60),sin(a)).normalized()
		var p := centre + out * rng.randf_range(radius*0.55,radius)
		var side := out.cross(Vector3.UP).normalized()
		var length := rng.randf_range(0.35,0.78)
		var leaf: Color = shades[i % shades.size()]
		_quad(s,p-side*length*0.34,p+out*length*0.55+Vector3.UP*length*0.24,p+out*length,p+out*length*0.48+side*length*0.34,leaf)

static func cave_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := PALETTES.rock as Array
	var rng := RandomNumberGenerator.new()
	rng.seed = 407
	var inner_top: Array[Vector3] = []
	var outer_top: Array[Vector3] = []
	var inner_back: Array[Vector3] = []
	var outer_back: Array[Vector3] = []
	for i in 13:
		var a := PI * i / 12
		var rough := rng.randf_range(0.84, 1.14)
		inner_top.append(Vector3(cos(a) * 3.15 * rough, sin(a) * 4.1 * rough, 3.5 + sin(i * 2.2) * 0.37))
		outer_top.append(Vector3(cos(a) * 6.3 * rough, sin(a) * 8.4 * rough - 2.3, 2.2 + sin(i * 2.3) * 1.2))
		inner_back.append(Vector3(cos(a) * 1.95, sin(a) * 2.8 + 0.06, -9.0 + cos(i * 1.7) * 0.5))
		outer_back.append(Vector3(cos(a) * 5.9, sin(a) * 6.5 - 2.0, -11.9 + sin(i * 1.1) * 1.4))
	for i in 12:
		var colour: Color = stone[i % stone.size()]
		_quad(surface, inner_top[i], inner_top[i + 1], outer_top[i + 1], outer_top[i], colour * 0.87)
		_quad(surface, outer_top[i], outer_top[i + 1], outer_back[i + 1], outer_back[i], colour)
		_quad(surface, inner_top[i + 1], inner_top[i], inner_back[i], inner_back[i + 1], colour * 0.36)
		_tri(surface, Vector3(0, -0.18, -10.0), inner_back[i], inner_back[i + 1], colour * 0.27)
	_quad(surface, inner_top[0], inner_back[0], inner_back.back(), inner_top.back(), Color("#494039"))
	for i in [0, 12]:
		var front := outer_top[i] + Vector3(outer_top[i].x * 0.34, -3.6, 1.3)
		var back := outer_back[i] + Vector3(outer_back[i].x * 0.23, -3.0, 0.5)
		_quad(surface, outer_top[i], outer_back[i], back, front, stone[1])
	return surface.commit()

static func _wood(surface: SurfaceTool, path: Array, radii: Array, sides: int) -> void:
	var bark := [Color("#665246"), Color("#826956"), Color("#534938")]
	for s in path.size() - 1:
		var centre_a: Vector3 = path[s]
		var centre_b: Vector3 = path[s + 1]
		var direction := (centre_b - centre_a).normalized()
		var right := direction.cross(Vector3.FORWARD).normalized()
		if right.length() < 0.5:
			right = direction.cross(Vector3.RIGHT).normalized()
		var up := direction.cross(right).normalized()
		for i in sides:
			var t := TAU * i / sides
			var u := TAU * (i + 1) / sides
			var a := right * cos(t) + up * sin(t)
			var b := right * cos(u) + up * sin(u)
			_quad(surface, centre_a + a * radii[s], centre_b + a * radii[s+1],
				centre_b + b * radii[s+1], centre_a + b * radii[s], bark[i % bark.size()])

static func _blob(surface: SurfaceTool, centre: Vector3, scale_factor: Vector3, sides: int,
		layers: int, shades: Array, rng: RandomNumberGenerator, angular: bool) -> void:
	var rings: Array[PackedVector3Array] = []
	for j in layers + 1:
		var latitude := PI * j / layers
		var ring := PackedVector3Array()
		for i in sides:
			var angle := TAU * (i + j * 0.31) / sides
			var radius := sin(latitude) * rng.randf_range(0.71 if angular else 0.86, 1.15)
			var height := cos(latitude) * (rng.randf_range(0.79, 1.10) if angular else 1.0)
			ring.append(centre + Vector3(cos(angle) * radius, height, sin(angle) * radius) * scale_factor)
		rings.append(ring)
	for j in layers:
		for i in sides:
			var k := (i + 1) % sides
			var shade: Color = shades[(i + j * 2) % shades.size()]
			shade *= lerpf(1.03, 0.83, float(j) / layers)
			_quad(surface, rings[j][i], rings[j + 1][i], rings[j + 1][k], rings[j][k], shade)

static func _bough(surface: SurfaceTool, centre: Vector3, width: float, h: float,
		sides: int, shades: Array, rng: RandomNumberGenerator) -> void:
	var upper := centre + Vector3(0.15, h, 0.15)
	var vertices := PackedVector3Array()
	for i in sides:
		var angle := TAU * i / sides
		var radius := width * rng.randf_range(0.68, 1.13)
		vertices.append(centre + Vector3(cos(angle) * radius, rng.randf_range(-0.50, 0.3), sin(angle) * radius))
	for i in sides:
		var end := (i + 1) % sides
		_tri(surface, upper, vertices[i], vertices[end], shades[i % shades.size()])
		_tri(surface, centre + Vector3.DOWN * 0.39, vertices[end], vertices[i], shades[1])

static func _blades(surface: SurfaceTool, kind: String, count: int, shades: Array, rng: RandomNumberGenerator) -> void:
	var height := 1.40 if kind == "reed" else (0.52 if kind == "herb" else 0.32)
	for i in count:
		var angle := rng.randf_range(0.0, TAU)
		var along := Vector3(cos(angle), 0, sin(angle))
		var lateral := Vector3(-along.z, 0, along.x)
		var base := along * rng.randf_range(0.02, 0.54)
		var tall := height * rng.randf_range(0.58, 1.24)
		var half_width := rng.randf_range(0.025, 0.075)
		var midpoint := base + along * 0.11 + Vector3.UP * tall * 0.58
		var tip := base + along * rng.randf_range(0.21, 0.48) + Vector3.UP * tall
		_quad(surface, base - lateral * half_width, base + lateral * half_width,
			midpoint + lateral * half_width * 0.68, midpoint - lateral * half_width * 0.68, shades[i % shades.size()])
		_tri(surface, midpoint - lateral * half_width * 0.68, midpoint + lateral * half_width * 0.68, tip, shades[1])
		if kind == "herb" and i % 3 == 0:
			_tri(surface, tip, tip + lateral * 0.14 + Vector3.UP * 0.1, tip - lateral * 0.12 + Vector3.UP * 0.13, Color("#b9a271"))

static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, shade: Color) -> void:
	_tri(s, a, b, c, shade)
	_tri(s, a, c, d, shade)

static func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, shade: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 0.000001:
		return
	n = n.normalized()
	for p in [a, b, c]:
		s.set_normal(n)
		s.set_color(shade)
		s.add_vertex(p)
