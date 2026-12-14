extends RefCounted

## Keep every chunk perimeter on the canonical sample grid at every LOD.
static func build(world: RefCounted, chunk: Vector2i, step: int) -> Array:
	var span: int = world.config.chunk_metres
	var detail: int = world.config.sample_metres
	var origin: Vector2 = world.chunk_origin(chunk)
	if step > 10:
		# Sample across each reach so a distant LOD cannot bridge a narrow channel.
		for z in range(0, span + 1, 25):
			var reach: Dictionary = world.river(origin.y + z)
			if reach.x + reach.right + 12.0 >= origin.x and reach.x - reach.left - 12.0 <= origin.x + span:
				step = 10
				break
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
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sample_count: int = world.config.size_metres / world.config.sample_metres
	var extra: int = world.config.chunk_metres / world.config.sample_metres * 3
	var strips := 8
	for j in range(-extra, sample_count + extra):
		var z: float = j * world.config.sample_metres - world.half
		var next_z: float = z + world.config.sample_metres
		var current: Dictionary = world.river(z)
		var following: Dictionary = world.river(next_z)
		for i in strips:
			var u := float(i)/strips
			var v := float(i+1)/strips
			var a := Vector3(lerpf(current.x-current.left,current.x+current.right,u),current.level,z)
			var b := Vector3(lerpf(current.x-current.left,current.x+current.right,v),current.level,z)
			var c := Vector3(lerpf(following.x-following.left,following.x+following.right,v),following.level,next_z)
			var d := Vector3(lerpf(following.x-following.left,following.x+following.right,u),following.level,next_z)
			for point: Vector3 in [a,b,c,a,c,d]:
				var depth := maxf(0.0,point.y-float(world.visual_height(point.x,point.z)))
				var reach: Dictionary = current if point.z == z else following
				surface.set_color(Color(clampf(depth/12.0,0.0,1.0),smoothstep(20.0,110.0,float(reach.lake)),0.0))
				surface.set_normal(Vector3.UP)
				surface.set_uv(Vector2(u if point == a or point == d else v,point.z*0.01))
				surface.add_vertex(point)
	return surface.commit()

## An unplayable misted extension carries the landscape past the camera boundary.
static func backdrop(world: RefCounted) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var surface_uv := PackedVector2Array()
	for z in range(-3, world.side + 3):
		for x in range(-3, world.side + 3):
			if x >= 0 and z >= 0 and x < world.side and z < world.side:
				continue
			var coord := Vector2i(x, z)
			var tile := build(world, coord, 50)
			var offset: Vector2 = world.chunk_origin(coord)
			var count := vertices.size()
			for p: Vector3 in tile[Mesh.ARRAY_VERTEX]:
				vertices.append(p + Vector3(offset.x, 0.0, offset.y))
			normals.append_array(tile[Mesh.ARRAY_NORMAL])
			colours.append_array(tile[Mesh.ARRAY_COLOR])
			surface_uv.append_array(tile[Mesh.ARRAY_TEX_UV])
			for i: int in tile[Mesh.ARRAY_INDEX]:
				indices.append(count + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = surface_uv
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
