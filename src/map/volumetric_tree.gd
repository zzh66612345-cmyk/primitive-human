extends RefCounted
## A shared branch layout at every LOD. Stems and roots are swept tapers,
## and each crown is built from folded leaves or spatial needle clusters.

static func create(kind: String, lod: int, bark: Material, foliage: Material) -> ArrayMesh:
	var pine := kind == "pine"
	var height := 15.1 if pine else 12.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 71043 if pine else 93017
	var wood := SurfaceTool.new()
	var leaves := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem: Array[Vector3] = [
		Vector3(0,-0.38,0), Vector3(0,-0.06,0), Vector3(-0.08,0.53,0.025),
		Vector3(0.03,height*0.25,-0.19), Vector3(0.20,height*0.51,-0.13),
		Vector3(-0.16,height*0.76,0.14), Vector3(-0.18,height,0.03),
	]
	var radii := [0.63,0.61,0.39,0.27,0.17,0.09,0.013] if pine else [0.77,0.75,0.48,0.34,0.22,0.12,0.014]
	if lod == 0:
		# At distant LOD the stem is sub-pixel. Keep its height, base and
		# central bend while halving trunk triangles (24 -> 12).
		_taper(wood, [stem[0], stem[3], stem[6]], [radii[0],radii[3],radii[6]], 3, 0.0)
	else:
		_taper(wood, stem, radii, 9 if lod == 2 else 6, 0.0)
	if lod > 0:
		var root_rng := RandomNumberGenerator.new()
		root_rng.seed = rng.seed ^ 43391
		_roots(wood, pine, lod, root_rng)
	var tiers := 8 if pine else 7
	var whorl := 4 if pine else 3
	var clips: Array[Dictionary] = []
	for level in tiers:
		var t := float(level) / (tiers - 1)
		var upper := lerpf(0.28 if pine else 0.39, 0.94, t)
		var centre := Vector3(sin(t*8.4)*0.13, height*upper, cos(t*5.1)*0.14)
		var ring_angle := rng.randf_range(-0.40,0.40) + level * 2.399963
		var radius := lerpf(4.3,0.62,pow(t,0.88)) if pine else (2.15 + 3.36 * sin(pow(t,0.84)*PI)) * (1.0 - t*0.30)
		for spoke in whorl:
			var bearing := ring_angle + TAU * spoke / whorl + rng.randf_range(-0.35,0.35)
			var forward := Vector3(cos(bearing),0,sin(bearing))
			var side := Vector3(-forward.z,0,forward.x)
			var size := radius * rng.randf_range(0.73,1.17)
			var start := centre + Vector3.UP*rng.randf_range(-0.26,0.33)
			var elbow := start + forward*size*0.44 + Vector3.UP*size*(0.04 if pine else 0.33)
			var end := start + forward*size + Vector3.UP*size*(rng.randf_range(-0.11,0.14) if pine else rng.randf_range(0.46,0.73))
			clips.append({"start":start,"elbow":elbow,"end":end,"forward":forward,"side":side,
				"length":size,"layer":level,"spoke":spoke,"seed":rng.randi()})
	for clip in clips:
		_crown_branch(wood, leaves, clip, pine, lod)
	if lod > 0:
		var tip := stem[-1] - Vector3.UP * (0.39 if pine else 0.12)
		_spray(leaves, tip, Vector3(0.2,0.7,0.4).normalized(), Vector3.RIGHT, 0.44 if pine else 0.70, pine, rng)
	wood.index()
	wood.set_material(bark)
	var mesh := wood.commit()
	leaves.index()
	leaves.set_material(foliage)
	return leaves.commit(mesh)

static func _roots(mesh: SurfaceTool, pine: bool, lod: int, rng: RandomNumberGenerator) -> void:
	var count := 7 if lod == 2 else 4
	for i in count:
		var a := i * TAU / count + rng.randf_range(-0.37,0.37)
		var dir := Vector3(cos(a),0,sin(a))
		var side := Vector3(-dir.z,0,dir.x)
		var reach := rng.randf_range(0.85,1.76) * (0.84 if pine else 1.0)
		var tip := dir*reach+side*rng.randf_range(-0.21,0.25)-Vector3.UP*0.12
		var root := dir*0.29 + Vector3.UP*rng.randf_range(0.17,0.32)
		var bend := dir*reach*0.58 + side*rng.randf_range(-0.13,0.11)+Vector3.UP*0.018
		_taper(mesh, [root,bend,tip], [0.19,0.108,0.020], 5 if lod == 2 else 4, a)
		if lod == 2 and i % 2 == 0:
			var fork := bend + dir*0.31 + side*0.38 - Vector3.UP*0.10
			_taper(mesh, [bend,fork], [0.064,0.012], 4, a+0.31)

static func _crown_branch(wood: SurfaceTool, leaves: SurfaceTool, branch: Dictionary, pine: bool, lod: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = branch.seed
	var start: Vector3 = branch.start
	var elbow: Vector3 = branch.elbow
	var end: Vector3 = branch.end
	var forward: Vector3 = branch.forward
	var side: Vector3 = branch.side
	var length_m: float = branch.length
	var layer: int = branch.layer
	var spoke: int = branch.spoke
	if lod == 0:
		var spokes := 4 if pine else 3
		if spoke == layer%spokes or (layer%2 == 0 and spoke == (layer+1)%spokes):
			var pitch := rng.randf_range(0.29,0.83)
			var crown_axis := (forward+Vector3.UP*pitch).normalized()
			_foliage_arc(leaves,elbow.lerp(end,0.32),crown_axis,side,maxf(1.05,length_m*(0.94 if pine else 1.13)),pine,rng,1)
		return
	if lod == 2 or (spoke+layer)%4 == 0:
		var collar := (0.074 if pine else 0.14) * clampf(length_m/2.85,0.24,1.24)
		_taper(wood,[start,elbow,end],[collar,collar*0.53,maxf(0.009,collar*0.07)],5 if lod == 2 else 3,layer*0.37+spoke)
	var amount := (4 if pine else 5) if lod == 2 else 1
	for i in amount:
		var along := lerpf(0.06,0.97,(float(i)/(amount-1)) if amount>1 else 0.48)
		var knot := elbow.lerp(end,along)
		var lateral := side*(-1.0 if i%2==0 else 1.0)
		var spread := maxf(0.58,length_m*(0.64 if pine else 0.75)*(1.0-along*0.23))
		var direction := (forward*0.55+lateral*0.74+Vector3.UP*(0.30 if pine else rng.randf_range(0.25,0.75))).normalized()
		var twig := knot+direction*spread*rng.randf_range(0.55,0.88)
		var wing := direction.cross(Vector3.UP).normalized().rotated(direction,rng.randf_range(-1.10,1.10))
		if lod == 2:
			_taper(wood,[knot,knot.lerp(twig,0.61)-Vector3.UP*0.055,twig],[0.031,0.016,0.004],3,i*0.25)
			if i%2 == 0:
				_spray(leaves,knot.lerp(twig,0.65),direction,wing,spread*0.63,pine,rng)
			_foliage_arc(leaves,knot.lerp(twig,0.46),direction,wing,spread,pine,rng,3)
			_foliage_arc(leaves,twig+Vector3.UP*spread*0.19,(direction+Vector3.UP*0.38).normalized(),
				wing.rotated(direction,0.88),spread*0.77,pine,rng,2)
		else:
			_foliage_arc(leaves,knot+direction*spread*0.38,direction,wing,spread*1.27,pine,rng,2)
			if pine and (layer+spoke)%2 == 0:
				var spread_axis := (forward*0.67-lateral*0.58+Vector3.UP*0.16).normalized()
				var cross_shoot := knot+spread_axis*spread*0.47+Vector3.UP*spread*0.24
				_foliage_arc(leaves,cross_shoot,spread_axis,spread_axis.cross(Vector3.UP),spread*1.06,true,rng,1)

static func _spray(mesh: SurfaceTool, centre: Vector3, direction: Vector3, lateral: Vector3, size: float, pine: bool, rng: RandomNumberGenerator) -> void:
	var amount := 11 if pine else 8
	for i in amount:
		var path := rng.randf_range(-0.74,0.55)
		var sign_value := -1.0 if i%2 == 0 else 1.0
		var branch_width := size*(1.0-absf(path)*0.32)
		var lift := rng.randf_range(-0.28,0.37) if pine else rng.randf_range(-0.55,0.62)
		var start := centre + direction*size*path + lateral*branch_width*rng.randf_range(-0.70,0.70) + Vector3.UP*size*lift
		var tilt := rng.randf_range(-0.32,0.77)
		var axis := (direction*rng.randf_range(0.32,0.87)+lateral*sign_value*rng.randf_range(0.28,0.95)+Vector3.UP*tilt).normalized()
		var wing := axis.cross(Vector3.UP).normalized()
		var length_m := maxf(0.11,size*rng.randf_range(0.23,0.62) if pine else size*rng.randf_range(0.31,0.61))
		var colour := _colour(pine,rng,0.94+rng.randf_range(0.0,0.11))
		var tip := start+axis*length_m
		var ridge := start+axis*length_m*0.55+Vector3.UP*length_m*(0.039 if pine else 0.119)
		if pine:
			var side := start+axis*length_m*0.36+wing*length_m*0.101
			var opposite := start+axis*length_m*0.38-wing*length_m*0.092
			_tri(mesh,start,side,tip,colour)
			_tri(mesh,start,tip,opposite+Vector3.UP*length_m*0.081,colour.darkened(0.07))
		else:
			var left := start+axis*length_m*0.52-wing*length_m*0.29
			var right := start+axis*length_m*0.54+wing*length_m*0.31
			_tri(mesh,start,left,ridge,colour)
			_tri(mesh,left,tip,ridge,colour.lightened(0.035))
			_tri(mesh,start,ridge,right,colour.darkened(0.05))
			_tri(mesh,ridge,tip,right,colour)

## Each arc follows one small branchlet, with a curved profile and tilted
## wings. Different axes and depths keep the canopy from reading as a plane.
static func _foliage_arc(mesh: SurfaceTool, centre: Vector3, axis: Vector3, wing: Vector3, size: float, pine: bool, rng: RandomNumberGenerator, segments: int) -> void:
	var slot := rng.randi_range(1,2) if pine else rng.randi_range(3,5)
	var colour := _colour(pine,rng,1.0).lerp(Color.WHITE,0.72)
	colour.a = rng.randf_range(0.66,1.0) if not pine else 1.0
	var up := wing.cross(axis).normalized()
	if up.y < 0.0:
		up = -up
	var width := size*(0.54 if pine else 0.71)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	# The far arcs retain the ridge across the twig. Extra segments in closer
	# models also curve the twig length and vary its height through the crown.
	const columns := 2
	for j in segments+1:
		var t := float(j)/segments
		var profile := sin(t*PI)
		var ridge := centre+axis*size*(t-0.31)+up*size*(profile*0.29+t*0.32)
		for k in columns+1:
			var u := float(k)/columns
			var offset := u*2.0-1.0
			verts.append(ridge+wing*offset*width*(0.74+0.26*profile)-up*absf(offset)*size*(0.18+profile*0.29))
			uvs.append(_atlas_uv(slot,Vector2(t,u)))
	for j in segments:
		for k in columns:
			var a := j*(columns+1)+k
			var b := a+columns+1
			for vertex in [a,b,a+1,b,b+1,a+1]:
				var wing_position:=float(vertex%(columns+1))/columns*2.0-1.0
				mesh.set_normal((up+wing*wing_position*0.36).normalized().lerp(Vector3.UP,0.28).normalized())
				mesh.set_color(colour)
				mesh.set_uv(uvs[vertex])
				mesh.add_vertex(verts[vertex])

static func _atlas_uv(slot: int, uv: Vector2) -> Vector2:
	return (Vector2(float(slot%3),floorf(float(slot)/3.0))+(Vector2.ONE*6.0+uv*244.0)/256.0)/Vector2(3.0,2.0)

static func _colour(pine: bool, rng: RandomNumberGenerator, bright: float) -> Color:
	var dark := Color("#41543a") if pine else Color("#53623d")
	var lit := Color("#7f925f") if pine else Color("#91a961")
	var colour := dark.lerp(lit,rng.randf_range(0.28,0.92)) * bright
	colour.a = rng.randf_range(0.72,1.0) if not pine else 1.0
	return colour

static func _taper(mesh: SurfaceTool, path: Array[Vector3], radii: Array, sides: int, phase: float) -> void:
	var rings: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var distance := PackedFloat32Array()
	var along := 0.0
	for i in path.size():
		var normal := (path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)]).normalized()
		var right := normal.cross(Vector3.FORWARD).normalized()
		if right.length_squared() < 0.3:
			right = normal.cross(Vector3.RIGHT).normalized()
		var up := normal.cross(right)
		var ring := PackedVector3Array()
		var directions := PackedVector3Array()
		for j in sides:
			var a := TAU*j/sides
			var spoke := right*cos(a)+up*sin(a)
			var rough := 1.0 + sin(a*3+phase)*0.105 + cos(a*5-phase)*0.065
			ring.append(path[i]+spoke*float(radii[i])*rough)
			directions.append(spoke)
		rings.append(ring)
		normals.append(directions)
		if i > 0:
			along += path[i].distance_to(path[i-1])
		distance.append(along)
	for i in path.size()-1:
		for j in sides:
			var n := (j+1)%sides
			var coordinates := [Vector2i(i,j),Vector2i(i+1,j),Vector2i(i+1,n),Vector2i(i,j),Vector2i(i+1,n),Vector2i(i,n)]
			for coord in coordinates:
				var u := float(j+1 if coord.y == n else j)/sides
				mesh.set_normal(normals[coord.x][coord.y])
				mesh.set_uv(Vector2(u,distance[coord.x]*0.52))
				mesh.add_vertex(rings[coord.x][coord.y])

static func _tri(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	var normal := (c-a).cross(b-a)
	if normal.length_squared() < 0.000001:
		return
	normal = normal.normalized().lerp(Vector3.UP,0.42).normalized()
	var offsets := [Vector2(0.12,0.10),Vector2(0.89,0.28),Vector2(0.55,0.92)]
	var vertices := [a,b,c]
	for i in 3:
		mesh.set_normal(normal)
		mesh.set_uv(_atlas_uv(0,offsets[i]))
		mesh.set_color(colour)
		mesh.add_vertex(vertices[i])
