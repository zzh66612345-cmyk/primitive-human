extends RefCounted

const PALETTES := {
	"oak": [Color("#657d3e"), Color("#43592e"), Color("#8d9b54")],
	"pine": [Color("#4f6944"), Color("#344b31"), Color("#71825a")],
	"shrub": [Color("#656f43"), Color("#75794b"), Color("#888354")],
	"rock": [Color("#7c7b71"), Color("#66685e"), Color("#92907f")],
	"grass": [Color("#546d35"), Color("#84924f"), Color("#3b542f")],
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
		"oak", "pine", "shrub":
			return forest_lod(kind, 2 if detail else 1)
		"rock":
			_blob(mesh, Vector3(0, 0.48, 0), Vector3(1.25, 0.74, 0.98), 8 if detail else 6, 3, shades, rng, true)
			if detail:
				_blob(mesh, Vector3(0.68, 0.30, 0.33), Vector3(0.64, 0.43, 0.63), 6, 3, shades, rng, true)
		_:
			_blades(mesh, kind, (26 if detail else 8) if kind=="grass" else (19 if detail else 5), shades, rng)
	return mesh.commit()

static func forest_lod(kind: String, mode: int) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 701 if kind == "pine" else 517
	var pine := kind == "pine"
	var scale_f := 0.16 if kind == "shrub" else 1.0
	var height := (14.1 if pine else 10.9) * scale_f
	var tones: Array = PALETTES[kind]
	surface.set_uv(Vector2(-1.0, -1.0))
	var trunk := [Vector3.ZERO, Vector3(0.18, height * 0.35, -0.17), Vector3(-0.07, height * 0.68, 0.09), Vector3(0.14, height, 0.08)]
	_wood(surface, trunk, [0.39 * scale_f, 0.23 * scale_f, 0.11 * scale_f, 0.016 * scale_f], 7 if mode == 2 else 4)
	var levels := [3, 5, 6][mode] as int
	var limbs := [2, 3, 4][mode] as int
	var sprays: Array[Array] = []
	for layer in levels:
		var t := float(layer) / (levels - 1)
		var root := Vector3.UP * height * lerpf(0.25 if pine else 0.49, 0.94, t)
		var envelope := (lerpf(4.0, 0.65, t) if pine else (1.5 + 2.3 * sin(t * PI))) * scale_f
		for i in limbs:
			var angle := TAU * i / limbs + layer * 2.39996 + rng.randf_range(-0.30, 0.30)
			var outward := Vector3(cos(angle), 0.0, sin(angle))
			var extent := envelope * rng.randf_range(0.78, 1.24)
			var tip := root + outward * extent + Vector3.UP * extent * (0.34 if pine else 0.57)
			if mode == 2 and layer < levels - 1:
				_wood(surface, [root, root.lerp(tip, 0.53) - Vector3.UP * extent * 0.08, tip],
					[0.095 * scale_f, 0.053 * scale_f, 0.011 * scale_f], 3)
			var tint: Color = tones[1].lerp(tones[0], 0.46 + 0.45 * t)
			var across := Vector3(-outward.z, 0.0, outward.x)
			var clusters := 3 if mode == 2 else (2 if mode == 1 else 1)
			for k in clusters:
				var ratio := lerpf(0.52,0.95,float(k)/maxf(1.0,clusters-1.0))
				var tilt := rng.randf_range(-0.9,0.9)
				var axis := (outward + across * tilt).normalized()
				var vertical := (Vector3.UP * rng.randf_range(0.45,0.95) + across * rng.randf_range(-0.7,0.7)).normalized()
				var centre := root.lerp(tip,ratio)+across*extent*rng.randf_range(-0.16,0.16)
				var size_f := 0.58 if mode == 2 else (0.82 if mode == 1 else 1.1)
				sprays.append([centre,axis*extent*size_f,vertical*extent*size_f*(0.82 if pine else 1.18),tint.lightened(rng.randf_range(0.0,0.09))])
	for spray in sprays:
		_card(surface, spray[0], spray[1], spray[2], spray[3])
	return surface.commit()

## Opaque, genuinely three-dimensional tree crowns. Two shared surfaces per tree,
## with no camera-facing cards. The far meshes are deliberately cheaper than V0.12.
static func solid_tree(kind: String, mode: int) -> ArrayMesh:
	var pine := kind == "pine"
	var rng := RandomNumberGenerator.new()
	rng.seed = 9017 if pine else 2719
	var height := 14.0 if pine else 11.7
	var mesh := ArrayMesh.new()
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = [3,5,7][mode]
	_wood(wood,[Vector3.ZERO,Vector3(0.12,height*0.48,-0.12),Vector3(-0.13,height*0.93,0.08)],[0.43,0.23,0.025],sides)
	if mode > 0:
		var branch_count: int = [0,4,8][mode]
		for i in branch_count:
			var a := float(i)*2.399963
			var y := height*lerpf(0.36,0.74,float(i)/maxf(1.0,branch_count-1))
			var length_m := (3.4 if pine else 3.7)*(1.0-0.45*float(i)/branch_count)
			var root := Vector3(0,y,0)
			var tip := root+Vector3(cos(a)*length_m,length_m*0.43,sin(a)*length_m)
			_wood(wood,[root,tip],[0.12,0.025],3 if mode==1 else 4)
	var bark := StandardMaterial3D.new()
	bark.vertex_color_use_as_albedo=true
	bark.roughness=0.94
	wood.set_material(bark)
	wood.commit(mesh)
	var crown := SurfaceTool.new()
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shades: Array = [Color("#344b2e"),Color("#526b3a"),Color("#657e48"),Color("#455f35")] if pine else [Color("#42572c"),Color("#647d3c"),Color("#7c914b"),Color("#526b35")]
	if pine:
		var tiers: int = [3,5,7][mode]
		for i in tiers:
			var t := float(i)/maxf(1.0,tiers-1)
			var centre := Vector3(sin(i*2.4)*0.18,height*lerpf(0.38,0.89,t),cos(i*2.4)*0.18)
			var radius := lerpf(3.5,0.55,t)
			_bough(crown,centre,radius,lerpf(2.9,1.75,t),[5,7,9][mode],shades,rng)
			if mode==2 and i<tiers-1:
				for j in 3:
					var a := i*2.399963+j*TAU/3.0
					var tip := centre+Vector3(cos(a)*radius*0.63,0.2,sin(a)*radius*0.63)
					_bough(crown,tip,radius*0.47,1.0,5,shades,rng)
	else:
		var lobes: int = [2,5,9][mode]
		for i in lobes:
			var a := i*2.399963
			var radial := 0.0 if i==0 else (1.7 if mode==0 else 2.45)
			var y := height*(0.76 if i==0 else lerpf(0.61,0.84,float(i)/maxf(1.0,lobes-1)))
			var centre := Vector3(cos(a)*radial,y,sin(a)*radial)
			var radius := 3.15 if mode==0 else (2.55 if i==0 else 1.95)
			_blob(crown,centre,Vector3(radius,2.5 if i==0 else 1.85,radius*0.91),[5,7,8][mode],[2,3,4][mode],shades,rng,false)
	var leaves := StandardMaterial3D.new()
	leaves.resource_name=kind+"_crown_solid"
	leaves.vertex_color_use_as_albedo=true
	leaves.roughness=0.92
	# Deciduous crowns may lose leaves in winter without changing trunk geometry.
	if not pine:
		leaves.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		leaves.alpha_scissor_threshold=0.45
	crown.set_material(leaves)
	crown.commit(mesh)
	return mesh

## V0.12.3: spatial branch sprays with source-derived foliage texture and smooth,
## textured woody cylinders. No entire-tree billboard or opaque geometric crown.
static func textured_tree(kind: String, mode: int, bark: StandardMaterial3D, foliage: StandardMaterial3D) -> ArrayMesh:
	var pine := kind=="pine"
	var rng := RandomNumberGenerator.new()
	rng.seed=71043 if pine else 93017
	var height := 13.8 if pine else 11.9
	var output := ArrayMesh.new()
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var joints: Array[Vector3]=[Vector3.ZERO,Vector3(0.13,height*0.34,-0.11),Vector3(-0.18,height*0.67,0.16),Vector3(0.08,height*0.97,0.08)]
	var trunk_sides: int=[3,6,8][mode]
	_textured_wood(wood,joints,[0.43,0.29,0.13,0.025],trunk_sides)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels: int=[4,5,7][mode] if pine else [3,4,5][mode]
	var spokes: int=[3,5,6][mode]
	for layer in levels:
		var t := float(layer)/maxf(1.0,levels-1)
		var root := Vector3(0,height*lerpf(0.32 if pine else 0.44,0.88,t),0)
		var envelope := lerpf(3.7,0.60,t) if pine else (1.9+2.05*sin(t*PI))
		for j in spokes:
			var angle := float(j)*TAU/spokes+float(layer)*2.399963+rng.randf_range(-0.27,0.27)
			var outward := Vector3(cos(angle),0,sin(angle))
			var across := Vector3(-outward.z,0,outward.x)
			var length_m := envelope*rng.randf_range(0.77,1.19)
			var tip := root+outward*length_m+Vector3.UP*length_m*(0.22 if pine else 0.55)
			if mode>0 and (j%3==0 if mode==2 else j==0):
				_textured_wood(wood,[root,tip],[0.12 if pine else 0.15,0.012],3 if mode==1 else 4)
			var clusters: int=[1,2,3][mode]
			for k in clusters:
				var ratio := lerpf(0.54,0.98,float(k)/maxf(1.0,clusters-1))
				var centre := root.lerp(tip,ratio)+across*length_m*rng.randf_range(-0.19,0.19)
				var width := (1.65 if pine else 2.1)*rng.randf_range(0.82,1.22)*(0.65+0.35*length_m/3.0)
				width*=1.62 if mode==0 else (1.16 if mode==1 else 1.0)
				width=minf(width,3.20 if mode==0 else 3.25)
				var views: int=2 if mode==0 and j==0 else (1 if mode==0 else (2 if mode==1 else (2 if k==1 else 3)))
				for v in views:
					var yaw := angle+float(v)*2.094395+rng.randf_range(-0.23,0.23)
					var axis := Vector3(cos(yaw),rng.randf_range(-0.18,0.18),sin(yaw)).normalized()
					var normal := Vector3(-sin(yaw),0,cos(yaw))
					var up := (Vector3.UP*(0.67 if pine else 0.89)+normal*rng.randf_range(-0.95,0.95)).normalized()
					var tint := Color(0.79,0.82,0.72).lerp(Color(0.98,0.99,0.92),rng.randf())
					_leaf_patch(leaves,centre,axis*width,up*width*(0.76 if pine else 0.96),tint,(layer+j+k+v)%4,false)
	wood.set_material(bark)
	wood.commit(output)
	leaves.set_material(foliage)
	leaves.commit(output)
	return output

static func _textured_wood(s: SurfaceTool,path: Array[Vector3],radii: Array,sides: int) -> void:
	var length_m := 0.0
	for seg in path.size()-1:
		var a: Vector3=path[seg]
		var b: Vector3=path[seg+1]
		var direction := (b-a).normalized()
		var right := direction.cross(Vector3.FORWARD).normalized()
		if right.length()<0.5:
			right=direction.cross(Vector3.RIGHT).normalized()
		var up := direction.cross(right).normalized()
		var next_length := length_m+a.distance_to(b)
		for side in sides:
			var u0 := float(side)/sides
			var u1 := float(side+1)/sides
			var n0 := right*cos(u0*TAU)+up*sin(u0*TAU)
			var n1 := right*cos(u1*TAU)+up*sin(u1*TAU)
			var pts := [a+n0*float(radii[seg]),b+n0*float(radii[seg+1]),b+n1*float(radii[seg+1]),a+n1*float(radii[seg])]
			var ns := [n0,n0,n1,n1]
			var uv := [Vector2(u0,length_m*0.52),Vector2(u0,next_length*0.52),Vector2(u1,next_length*0.52),Vector2(u1,length_m*0.52)]
			for idx in [0,1,2,0,2,3]:
				s.set_normal(ns[idx])
				s.set_uv(uv[idx])
				s.set_color(Color.WHITE)
				s.add_vertex(pts[idx])
		length_m=next_length

static func _leaf_patch(s: SurfaceTool,center: Vector3,axis: Vector3,up: Vector3,tint: Color,tile: int,fold: bool) -> void:
	var normal := up.cross(axis).normalized()
	var offset := Vector2(float(tile%2)*0.5,float(tile/2)*0.5)
	var columns := 2 if fold else 1
	for col in columns:
		var u0 := float(col)/columns
		var u1 := float(col+1)/columns
		var bend0 := normal*sin(u0*PI)*axis.length()*0.13
		var bend1 := normal*sin(u1*PI)*axis.length()*0.13
		var a := center+axis*(u0-0.5)-up*0.5+bend0
		var b := center+axis*(u1-0.5)-up*0.5+bend1
		var c := center+axis*(u1-0.5)+up*0.5+bend1
		var d := center+axis*(u0-0.5)+up*0.5+bend0
		var pts := [a,b,c,d]
		var coords := [Vector2(u0,1),Vector2(u1,1),Vector2(u1,0),Vector2(u0,0)]
		for idx in [0,1,2,0,2,3]:
			s.set_uv(offset+Vector2(0.004,0.004)+coords[idx]*0.492)
			# Soft canopy lighting instead of high-contrast triangular faces.
			s.set_normal((normal*0.32+Vector3.UP*0.68+(pts[idx]-center).normalized()*0.22).normalized())
			s.set_color(tint)
			s.add_vertex(pts[idx])

static func _card(surface: SurfaceTool, centre: Vector3, along: Vector3, up: Vector3, shade: Color) -> void:
	var a := centre - along * 0.5 - up * 0.5
	var b := centre + along * 0.5 - up * 0.5
	var c := centre + along * 0.5 + up * 0.5
	var d := centre - along * 0.5 + up * 0.5
	var normal := up.cross(along).normalized()
	var points := [a, b, c, a, c, d]
	var coords := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, 0)]
	for i in points.size():
		surface.set_uv(coords[i])
		surface.set_normal(normal)
		surface.set_color(shade)
		surface.add_vertex(points[i])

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
		var half_width := rng.randf_range(0.012,0.029) if kind=="grass" else rng.randf_range(0.025,0.060)
		var midpoint := base + along * tall*0.23 + Vector3.UP * tall * 0.62
		var tip := base + along * tall*rng.randf_range(0.40,0.92) + Vector3.UP * tall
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
