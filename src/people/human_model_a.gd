extends RefCounted
## Original metric human model prototype, +Z forward, Y up.
## A single shaded mesh per character, shaped silhouettes rather than billboards.
## Version A is a baseline, not the final approved art or a rigged character.
const STAGES := ["child","adult","elder"]
const SEXES := ["male","female"]
const HEIGHTS := {"male":[1.23,1.72,1.63],"female":[1.20,1.60,1.52]}

static func build(sex:String,stage:String)->MeshInstance3D:
	var age:int=STAGES.find(stage)
	assert(age>=0 and sex in SEXES)
	var female:=sex=="female"
	var child:=age==0
	var old:=age==2
	var height:float=HEIGHTS[sex][age]
	var skin:=Color("#ab7955") if not old else Color("#a57d61")
	var hair:=Color("#45352a") if not old else Color("#a5a19a")
	var hide:=Color("#796044")
	var fur:=Color("#a38b6c")
	var cord:=Color("#6e5035")
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Separate age-specific anatomy: head, torso length and limb proportions.
	var hip_y:=0.49 if child else 0.51
	var shoulder_y:=0.755 if child else 0.79
	var neck_y:=0.815 if child else 0.835
	var head_y:=0.895 if child else 0.916
	var head_rx:=0.090 if child else 0.067
	var head_ry:=0.101 if child else 0.081
	var head_rz:=0.080 if child else 0.066
	var shoulder:=0.118 if child else (0.119 if female else 0.141)
	if old:
		shoulder*=0.94
	var hip:=0.101 if child else (0.115 if female else 0.103)
	var waist:=hip*0.78
	var lean:=0.026 if old else 0.0
	# Contiguous torso cross-sections, with a modest natural forward posture.
	_rings(s,[Vector4(hip_y-0.04,hip*0.83,0.054,0),Vector4(hip_y+0.015,hip,0.068,0),Vector4(0.60,waist,0.056,0),Vector4(0.68,shoulder*0.87,0.073,lean*0.4),Vector4(shoulder_y-0.025,shoulder,0.064,lean),Vector4(shoulder_y,shoulder*0.80,0.047,lean)],skin,14)
	_oval(s,Vector3(0,neck_y-0.025,lean),Vector3(0.035 if child else 0.031,0.052,0.033),skin,10,6)
	# Feet are level at zero. Connected tapered leg and arm segments.
	for side:float in [-1.0,1.0]:
		var x:=side*hip*0.48
		var knee:=Vector3(x*1.03,0.265,0.015)
		var ankle:=Vector3(x*1.07,0.040,-0.004)
		var thigh:=0.044 if child else (0.050 if female else 0.049)
		if old:
			thigh*=0.84
		_limb(s,Vector3(x,hip_y+0.018,0),knee,thigh,0.026,skin,10)
		_limb(s,knee,ankle,0.030 if not old else 0.025,0.018,skin,10)
		_oval(s,Vector3(ankle.x,0.023,0.029),Vector3(0.025,0.023,0.055),skin,10,6)
		var top:=Vector3(side*shoulder,shoulder_y-0.025,lean)
		var elbow:=Vector3(side*(shoulder+0.035),shoulder_y-0.148,lean+0.004)
		var wrist:=Vector3(side*(shoulder+0.055),shoulder_y-0.263,lean+0.016)
		var upper:=0.032 if not child and not old else 0.025
		_oval(s,top,Vector3(upper,0.037,upper),skin,10,6)
		_limb(s,top,elbow,upper,0.019,skin,10)
		_limb(s,elbow,wrist,0.023 if not child else 0.018,0.013,skin,10)
		_oval(s,wrist+Vector3(0,-0.024,0),Vector3(0.017,0.036,0.013),skin,8,6)
		_oval(s,wrist+Vector3(-side*0.014,-0.018,0.011),Vector3(0.008,0.018,0.007),skin,8,4)
		if not child:
			_limb(s,ankle+Vector3.UP*0.016,ankle+Vector3.UP*0.085,0.023,0.027,hide,10)
			for k in 2:
				_oval(s,ankle+Vector3.UP*(0.030+0.038*k),Vector3(0.026,0.006,0.025),fur,10,4)
	# Layered practical hide garment: opaque wrap, irregular hem and rope belt.
	_rings(s,[Vector4(0.36 if child else 0.34,hip*1.16,0.091,0.0),Vector4(0.43,hip*1.14,0.084,0),Vector4(hip_y+0.02,hip*1.11,0.079,0),Vector4(0.60,waist*1.13,0.066,0)],hide,16,0.018)
	_rings(s,[Vector4(0.59,waist*1.14,0.070,0),Vector4(0.67,shoulder*0.91,0.082,lean*0.4),Vector4(shoulder_y-0.09,shoulder*0.89,0.077,lean)],hide,16)
	# Full shoulder coverage on one side; age silhouettes remain distinct.
	_oval(s,Vector3(-shoulder*0.43,shoulder_y-0.064,lean+0.032),Vector3(shoulder*0.65,0.091,0.068),fur,12,8)
	_rings(s,[Vector4(0.585,waist*1.17,0.074,0),Vector4(0.599,waist*1.17,0.074,0)],cord,16)
	if not child:
		_oval(s,Vector3(hip*0.67,0.545,0.078),Vector3(0.038,0.042,0.018),hide.darkened(0.17),10,6)
	# Face: shaped jaw, temples, cheeks, nose and ears, no exaggerated eyes.
	var head:=Vector3(0,head_y,lean)
	_oval(s,head,Vector3(head_rx,head_ry,head_rz),skin,18,12)
	_oval(s,head+Vector3(0,-head_ry*0.39,head_rz*0.24),Vector3(head_rx*0.74,head_ry*0.57,head_rz*0.78),skin,14,8)
	_oval(s,head+Vector3(0,-0.006,head_rz*0.96),Vector3(head_rx*0.16,head_ry*0.22,head_rz*0.35),skin.lightened(0.07),10,6)
	for side:float in [-1.0,1.0]:
		_oval(s,head+Vector3(side*head_rx*0.94,-0.008,0),Vector3(0.012,0.022,0.012),skin.darkened(0.05),8,6)
		var eye:=head+Vector3(side*head_rx*0.43,head_ry*0.11,head_rz*0.91)
		_oval(s,eye,Vector3(head_rx*0.20,0.0065,0.005),Color("#c2b09b"),10,5)
		_oval(s,eye+Vector3(0,0,0.0045),Vector3(0.0048,0.0050,0.0025),Color("#312a25"),8,4)
		_oval(s,eye+Vector3(0,0.012,-0.001),Vector3(head_rx*0.22,0.004,0.006),hair,10,4)
	_oval(s,head+Vector3(0,-head_ry*0.39,head_rz*0.95),Vector3(head_rx*0.23,0.003,0.004),skin.darkened(0.30),10,4)
	# Sculpted hair volumes, not a flat crossed card.
	_oval(s,head+Vector3(0,head_ry*0.49,-head_rz*0.20),Vector3(head_rx*1.04,head_ry*0.53,head_rz*1.05),hair,16,8)
	for i in 9:
		var a:=float(i)*TAU/9.0
		var p:=head+Vector3(cos(a)*head_rx*0.73,head_ry*0.58,sin(a)*head_rz*0.63)
		_oval(s,p,Vector3(head_rx*0.32,head_ry*0.47,head_rz*0.39),hair.lightened(0.025*float(i%3)),9,6)
	if female:
		var length:=0.13 if child else 0.18
		for i in 6:
			var p:=head+Vector3(-head_rx*0.65,-float(i)*length/6.0,-head_rz*0.70)
			_oval(s,p,Vector3(0.021,0.030,0.021),hair,8,5)
	elif not child:
		_oval(s,head+Vector3(0,-head_ry*0.63,head_rz*0.53),Vector3(head_rx*0.75,head_ry*(0.49 if old else 0.36),head_rz*0.61),hair,14,8)
	# Scale mesh from normalized anatomy to real metres, preserving the ground.
	var raw:=s.commit()
	var arrays:=raw.surface_get_arrays(0)
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i]*=height
	arrays[Mesh.ARRAY_VERTEX]=points
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.roughness=0.92
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,mat)
	var node:=MeshInstance3D.new()
	node.name=sex+"_"+stage
	node.mesh=mesh
	return node

static func _point(s:SurfaceTool,p:Vector3,n:Vector3,c:Color)->void:
	s.set_normal(n.normalized())
	s.set_color(c)
	s.add_vertex(p)

static func _oval(s:SurfaceTool,centre:Vector3,r:Vector3,c:Color,sides:int,rows:int)->void:
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var lat:=PI*float(q.y)/rows
				var lon:=TAU*float(q.x)/sides
				var n:=Vector3(sin(lat)*cos(lon),cos(lat),sin(lat)*sin(lon))
				_point(s,centre+n*r,n/r,c.lightened(maxf(0.0,n.y)*0.055))

static func _rings(s:SurfaceTool,rows:Array,c:Color,sides:int,hem:float=0.0)->void:
	for j in range(rows.size()-1):
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var row:Vector4=rows[q.y]
				var a:=TAU*float(q.x)/sides
				var dy:=hem*sin(a*5.0+0.7) if q.y==0 else 0.0
				var p:=Vector3(row.y*cos(a),row.x+dy,row.w+row.z*sin(a))
				_point(s,p,Vector3(cos(a),0.10,sin(a)),c.lightened(0.045*sin(a*3.0)))

static func _limb(s:SurfaceTool,a:Vector3,b:Vector3,r1:float,r2:float,c:Color,sides:int)->void:
	var axis:Vector3=(b-a).normalized()
	var side:=axis.cross(Vector3.FORWARD).normalized()
	if side.length_squared()<0.1:
		side=axis.cross(Vector3.UP).normalized()
	var up:=axis.cross(side).normalized()
	for i in sides:
		for q in [Vector2i(i,0),Vector2i(i,1),Vector2i(i+1,1),Vector2i(i,0),Vector2i(i+1,1),Vector2i(i+1,0)]:
			var angle:=TAU*float(q.x)/sides
			var n:=side*cos(angle)+up*sin(angle)
			var p:=a.lerp(b,float(q.y))+n*lerpf(r1,r2,float(q.y))
			_point(s,p,n,c)
