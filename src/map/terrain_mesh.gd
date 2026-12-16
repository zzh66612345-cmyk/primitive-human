extends RefCounted

## Keep every chunk perimeter on the canonical sample grid at every LOD.
static func build(world: RefCounted, chunk: Vector2i, step: int) -> Array:
	var span: int = world.config.chunk_metres
	var detail: int = world.config.sample_metres
	var origin: Vector2 = world.chunk_origin(chunk)
	step = effective_step(world, chunk, step)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var cells := span / step
	for j in cells + 1:
		for i in cells + 1:
			_vertex(world, origin, Vector2(i * step, j * step), vertices, normals, colours)
	var stride := cells + 1
	for j in cells:
		for i in cells:
			var a := j * stride + i
			var b := a + 1
			var c := a + stride + 1
			var d := a + stride
			if step == detail or (i > 0 and i < cells - 1 and j > 0 and j < cells - 1):
				indices.append_array(PackedInt32Array([a, b, c, a, c, d]))
				continue
			var points := PackedInt32Array([a])
			var x := i * step
			var z := j * step
			if j == 0:
				for k in range(detail, step, detail):
					points.append(_vertex(world, origin, Vector2(x + k, z), vertices, normals, colours))
			points.append(b)
			if i == cells - 1:
				for k in range(detail, step, detail):
					points.append(_vertex(world, origin, Vector2(x + step, z + k), vertices, normals, colours))
			points.append(c)
			if j == cells - 1:
				for k in range(detail, step, detail):
					points.append(_vertex(world, origin, Vector2(x + step - k, z + step), vertices, normals, colours))
			points.append(d)
			if i == 0:
				for k in range(detail, step, detail):
					points.append(_vertex(world, origin, Vector2(x, z + step - k), vertices, normals, colours))
			var centre := _vertex(world, origin, Vector2(x + step * 0.5, z + step * 0.5), vertices, normals, colours)
			for m in points.size():
				indices.append_array(PackedInt32Array([centre, points[m], points[(m + 1) % points.size()]]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	var surface_uv := PackedVector2Array()
	for point in vertices:
		var gx: float = point.x + origin.x
		var gz: float = point.z + origin.y
		surface_uv.append(Vector2(world.bank_distance(gx,gz),world.moisture(gx,gz)))
	arrays[Mesh.ARRAY_TEX_UV] = surface_uv
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays

## Match the rendered mesh triangles, including the fans on chunk boundaries.
static func ground_at(world: RefCounted, origin: Vector2, step: int, p: Vector2) -> float:
	var span: int = world.config.chunk_metres
	var sample: int = world.config.sample_metres
	var within := (p - origin).clamp(Vector2.ZERO, Vector2.ONE * span)
	var edge := span / step
	var col := mini(edge-1, floori(within.x / step))
	var row := mini(edge-1, floori(within.y / step))
	var a := origin + Vector2(col*step,row*step)
	var relative := (origin+within-a)/step
	if step == sample or (col>0 and row>0 and col<edge-1 and row<edge-1):
		var b := a+Vector2(step,0) if relative.x >= relative.y else a+Vector2(0,step)
		return _triangle_height(world, origin+within, a, b, a+Vector2.ONE*step)
	var half_step := step * 0.5
	var fraction := relative - Vector2(0.5,0.5)
	var seam := false
	var start := a
	var direction := Vector2.RIGHT
	if fraction.y < -absf(fraction.x):
		seam = row == 0
	elif fraction.x > absf(fraction.y):
		seam = col == edge-1
		start += Vector2(step,0)
		direction = Vector2.DOWN
	elif fraction.y > absf(fraction.x):
		seam = row == edge-1
		start += Vector2(step,step)
		direction = Vector2.LEFT
	else:
		seam = col == 0
		start += Vector2(0,step)
		direction = Vector2.UP
	var world_p := origin + within
	var centre := a + Vector2.ONE*half_step
	var size := sample if seam else step
	# Intersect the ray from the centre through the point with the selected edge.
	var ray := world_p-centre
	var reach := maxf(absf(ray.x),absf(ray.y))
	var at := half_step if reach < 0.001 else (centre+ray*half_step/reach-start).dot(direction)
	var segment := clampi(floori(at/size),0,step/size-1)
	var one := start+direction*segment*size
	return _triangle_height(world,world_p,centre,one,one+direction*size)

static func _triangle_height(world: RefCounted,p: Vector2,a: Vector2,b: Vector2,c: Vector2) -> float:
	var ab := b-a
	var ac := c-a
	var delta := p-a
	var cross := ab.cross(ac)
	var weight_b := delta.cross(ac)/cross
	var weight_c := ab.cross(delta)/cross
	return world.visual_height(a.x,a.y)*(1.0-weight_b-weight_c)+world.visual_height(b.x,b.y)*weight_b+world.visual_height(c.x,c.y)*weight_c

static func effective_step(world: RefCounted, chunk: Vector2i, step: int) -> int:
	if step <= 10:
		return step
	var origin: Vector2 = world.chunk_origin(chunk)
	var span: int = world.config.chunk_metres
	for z in range(0, span + 1, 25):
		var reach: Dictionary = world.river(origin.y + z)
		var branch: Dictionary = world.tributary(origin.y + z, reach)
		for channel: Dictionary in [reach, branch]:
			if not channel.is_empty() and channel.x + channel.right + 12.0 >= origin.x and channel.x - channel.left - 12.0 <= origin.x + span:
				return 10
	return step

static func _vertex(world: RefCounted, origin: Vector2, point: Vector2, vertices: PackedVector3Array,
		normals: PackedVector3Array, colours: PackedColorArray) -> int:
	var x := origin.x + point.x
	var z := origin.y + point.y
	var h: float = world.visual_height(x, z)
	var normal: Vector3 = world.normal_at(x, z)
	var index := vertices.size()
	vertices.append(Vector3(point.x, h, point.y))
	normals.append(normal)
	colours.append(world.ground_colour(x, z, h, normal.y))
	return index

static func water(world: RefCounted) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water_arrays(world))
	return mesh

static func water_arrays(world: RefCounted) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var count: int = world.config.size_metres / world.config.sample_metres
	var extra: int = world.config.chunk_metres / world.config.sample_metres * 3
	# Reallocate the original eight strips: six interior, one skirt per shore.
	# Terrain hides the skirts above water level without adding triangles.
	var strips := 8
	var stride := strips + 1
	var reaches := [false, true] if world.config.has_tributary else [false]
	for branch: bool in reaches:
		var previous := -1
		for row in range(-extra, count + extra + 1):
			var z: float = row * world.config.sample_metres - world.half
			var reach: Dictionary = world.tributary(z) if branch else world.river(z)
			if reach.is_empty():
				break
			var base := vertices.size()
			for i in stride:
				var u := clampf(float(i - 1) / 6.0, 0.0, 1.0)
				var x := lerpf(reach.x - reach.left, reach.x + reach.right, u)
				if i == 0:
					x -= 17.0
				elif i == strips:
					x += 17.0
				var depth := maxf(0.0, reach.level - float(world.visual_height(x, z)))
				vertices.append(Vector3(x, reach.level - (0.045 if branch else 0.0), z))
				normals.append(Vector3.UP)
				colors.append(Color(clampf(depth / 12.0, 0.0, 1.0), smoothstep(20.0, 110.0, float(reach.lake)), 0.0))
				uv.append(Vector2(u, z * 0.01))
				if previous >= 0 and i < strips:
					var top := previous + i
					var bottom := base + i
					indices.append_array(PackedInt32Array([top, top + 1, bottom + 1, top, bottom + 1, bottom]))
			previous = base
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays

## The first ring matches every playable perimeter sample. Outer rings become rounded ridges.
static func backdrop(world: RefCounted) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var uv := PackedVector2Array()
	var edge: int = world.config.size_metres / world.config.sample_metres
	var count := edge * 4
	var rings := [0.0, 85.0, 160.0, 230.0, 350.0, 490.0, 640.0, 790.0, 1020.0, 1250.0, 1580.0, 1940.0, 2400.0, 2900.0, 3650.0, 4400.0]
	var corners := [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]
	var starts := PackedInt32Array()
	var counts := PackedInt32Array()
	for row in rings.size():
		var distance: float = rings[row]
		# Keep the canonical playable perimeter. Halve outer angular density,
		# then halve again only if the exact sample grid allows it.
		var stride: int = 1
		if row >= 2 and edge % 2 == 0:
			stride = 2
		if row >= 5 and edge % 4 == 0:
			stride = 4
		if row >= 9 and edge % 8 == 0:
			stride = 8
		var ring_count: int = count / stride
		starts.append(vertices.size())
		counts.append(ring_count)
		for j in ring_count:
			var i: int = j * stride
			var side: int = i / edge
			var boundary: Vector2 = corners[side].lerp(corners[(side + 1) % 4], float(i % edge) / edge) * world.half
			var angle := boundary.angle()
			var direction := boundary.normalized()
			var irregular := 1.0 + 0.16 * sin(angle * 5.0 + 1.2) + 0.08 * cos(angle * 9.0 - 1.1)
			var p := boundary + direction * distance * irregular
			var h: float = world.visual_height(p.x, p.y)
			if row > 0:
				# Filter the off-map terrain along its contour before bridging to the horizon.
				# The playable seam stays byte-identical; distant narrow triangles no longer
				# inherit every high-frequency ridge from the boundary sample grid.
				var tangent := Vector2(-direction.y,direction.x) * clampf(distance*0.7,22.0,105.0)
				h = h*0.30 + (world.visual_height(p.x+tangent.x,p.y+tangent.y)+world.visual_height(p.x-tangent.x,p.y-tangent.y))*0.35
			if distance > 85.0:
				var skyline := 68.0 + (sin(angle * 4.0 + 1.1) + sin(angle * 9.0 - 0.8) * 0.46) * 54.0
				h = lerpf(h, skyline, smoothstep(85.0, 820.0, distance))
			vertices.append(Vector3(p.x, h, p.y))
			normals.append(world.normal_at(p.x,p.y) if row == 0 else Vector3.UP)
			colours.append(Color.WHITE)
			uv.append(Vector2(world.bank_distance(p.x, p.y), world.moisture(p.x, p.y)))
	# Stitch rings with matching angles; at a 2:1 transition use three
	# triangles for each coarse segment rather than leaving a T-junction.
	for row in rings.size()-1:
		var inner: int = counts[row]
		var outer: int = counts[row+1]
		var ratio: int = inner / outer
		for j in outer:
			var a: int = starts[row] + j * ratio
			var b: int = starts[row] + ((j+1)*ratio)%inner
			var c: int = starts[row+1]+j
			var d: int = starts[row+1]+(j+1)%outer
			if ratio == 2:
				var m: int = a+1
				indices.append_array(PackedInt32Array([a,c,m,m,c,d,m,d,b]))
			else:
				indices.append_array(PackedInt32Array([a,c,d,a,d,b]))
	# Accumulate actual face normals. Preserve the exact inner seam normals.
	for i in range(count,vertices.size()):
		normals[i]=Vector3.ZERO
	for k in range(0,indices.size(),3):
		var a: int=indices[k]
		var b: int=indices[k+1]
		var c: int=indices[k+2]
		var n: Vector3=(vertices[c]-vertices[a]).cross(vertices[b]-vertices[a])
		if n.y<0.0:
			n=-n
		for index in [a,b,c]:
			if index>=count:
				normals[index]+=n
	for i in vertices.size():
		if i>=count:
			normals[i]=normals[i].normalized() if normals[i].length_squared()>0.00001 else Vector3.UP
		var p: Vector3=vertices[i]
		colours[i]=world.ground_colour(p.x,p.z,p.y,normals[i].y)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
