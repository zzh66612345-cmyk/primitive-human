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
	var skin:=Color("#946c50") if not old else Color("#92765e")
	var hair:=Color("#45352a") if not old else Color("#a5a19a")
	var hide:=Color("#796044")
	var fur:=Color("#82705a")
	var cord:=Color("#6e5035")
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Separate age-specific anatomy: head, torso length and limb proportions.
	var hip_y:=0.49 if child else 0.51
	var shoulder_y:=0.755 if child else 0.79
	var neck_y:=0.815 if child else 0.835
	var head_y:=0.904 if child else 0.916
	var head_rx:=0.078 if child else 0.063
	var head_ry:=0.090 if child else 0.079
	var head_rz:=0.080 if child else 0.066
	var shoulder:=0.118 if child else (0.119 if female else 0.141)
	if old:
		shoulder*=0.94
	var hip:=0.101 if child else (0.115 if female else 0.103)
	var waist:=hip*0.78
	var lean:=0.026 if old else 0.0
	# Contiguous torso cross-sections, with a modest natural forward posture.
	_rings(s,[Vector4(hip_y-0.04,hip*0.83,0.054,0),Vector4(hip_y+0.015,hip,0.068,0),Vector4(0.60,waist,0.056,0),Vector4(0.68,shoulder*0.87,0.073,lean*0.4),Vector4(shoulder_y-0.025,shoulder,0.064,lean),Vector4(shoulder_y,shoulder*0.80,0.047,lean),Vector4(shoulder_y+0.018,0.034,0.032,lean)],skin,20)
	_oval(s,Vector3(0,neck_y-0.025,lean),Vector3(0.035 if child else 0.031,0.052,0.033),skin,10,6)
	# Feet are level at zero. Connected tapered leg and arm segments.
	for side:float in [-1.0,1.0]:
		var x:=side*hip*0.48
		var knee:=Vector3(x*1.03,0.265,0.015)
		var ankle:=Vector3(x*1.07,0.040,-0.004)
		var thigh:=0.044 if child else (0.050 if female else 0.049)
		if old:
			thigh*=0.84
		var leg: Array[Vector3]=[Vector3(x,hip_y+0.018,0),Vector3(x,0.40,0.004),knee,Vector3(x*1.06,0.193,-0.009),Vector3(x*1.07,0.105,-0.005),ankle]
		_swept(s,leg,[thigh,thigh*0.86,0.026,0.030 if not old else 0.025,0.021,0.018],skin,14)
		_oval(s,Vector3(ankle.x,0.026,0.023),Vector3(0.025,0.026,0.052),skin,14,8)
		var top:=Vector3(side*shoulder,shoulder_y-0.025,lean)
		var elbow:=Vector3(side*(shoulder+0.035),shoulder_y-0.148,lean+0.004)
		var wrist:=Vector3(side*(shoulder+0.055),shoulder_y-0.263,lean+0.016)
		var upper:=0.032 if not child and not old else 0.025
		var arm: Array[Vector3]=[top-Vector3(side*0.025,-0.013,0),top.lerp(elbow,0.32),elbow,elbow.lerp(wrist,0.30),wrist,wrist+Vector3(0,-0.011,0)]
		_swept(s,arm,[upper*0.88,upper,0.020,0.024 if not child else 0.019,0.013,0.014],skin,14)
		_oval(s,wrist+Vector3(0,-0.024,0),Vector3(0.017,0.031,0.012),skin,12,8)
		_oval(s,wrist+Vector3(-side*0.014,-0.018,0.011),Vector3(0.008,0.018,0.007),skin,8,4)
		if not child:
			_limb(s,ankle+Vector3.UP*0.016,ankle+Vector3.UP*0.085,0.023,0.027,hide,10)
			for k in 2:
				_oval(s,ankle+Vector3.UP*(0.030+0.038*k),Vector3(0.026,0.006,0.025),fur,10,4)
	# One continuous garment, fitted to the body with an asymmetric shoulder line.
	# Fur follows the cloth surface; no sphere attached to the chest.
	_garment(s,hip,waist,shoulder,shoulder_y,lean,child,hide,fur)
	_rings(s,[Vector4(0.582,waist*1.31,0.091,0),Vector4(0.596,waist*1.31,0.091,0)],cord,24)
	if not child:
		_oval(s,Vector3(hip*0.67,0.545,0.078),Vector3(0.038,0.042,0.018),hide.darkened(0.17),10,6)
	# Face: shaped jaw, temples, cheeks, nose and ears, no exaggerated eyes.
	var head:=Vector3(0,head_y,lean)
	_head(s,head,Vector3(head_rx,head_ry,head_rz),skin,old,child)
	for side:float in [-1.0,1.0]:
		_oval(s,head+Vector3(side*head_rx*0.94,-0.008,0),Vector3(0.012,0.022,0.012),skin.darkened(0.05),8,6)
		var eye:=head+Vector3(side*head_rx*0.43,head_ry*0.11,head_rz*0.91)
		_oval(s,eye,Vector3(head_rx*0.155,0.0040,0.0027),Color("#a79b88"),10,5)
		_oval(s,eye+Vector3(0,0,0.0023),Vector3(0.0037,0.0038,0.0018),Color("#312a25"),8,4)
		_oval(s,eye+Vector3(0,0.012,-0.001),Vector3(head_rx*0.18,0.0026,0.003),hair,10,4)
	_oval(s,head+Vector3(0,-head_ry*0.39,head_rz*0.95),Vector3(head_rx*0.23,0.003,0.004),skin.darkened(0.30),10,4)
	# Hair cap with irregular hairline, shallow sculpted locks and taper at the neck.
	_hair_cap(s,head,Vector3(head_rx,head_ry,head_rz),hair,female,old)
	if female:
		var length:=0.13 if child else 0.18
		for i in 6:
			var p:=head+Vector3(-head_rx*0.65,-float(i)*length/6.0,-head_rz*0.70)
			_oval(s,p,Vector3(0.021,0.030,0.021),hair,8,5)
	elif not child:
		_beard(s,head,Vector3(head_rx,head_ry,head_rz),hair,old)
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

# Smooth cross sections along bent limbs; contiguous surfaces across knees/elbows.
static func _swept(s:SurfaceTool,path:Array[Vector3],radii:Array,c:Color,sides:int)->void:
	for j in range(path.size()-1):
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var k:int=q.y
				var axis:Vector3=(path[mini(k+1,path.size()-1)]-path[maxi(k-1,0)]).normalized()
				var side:=axis.cross(Vector3.FORWARD).normalized()
				if side.length_squared()<0.1:
					side=axis.cross(Vector3.UP).normalized()
				var up:=axis.cross(side).normalized()
				var a:=TAU*float(q.x)/sides
				var n:=side*cos(a)+up*sin(a)
				_point(s,path[k]+n*float(radii[k]),n,c)

static func _garment(s:SurfaceTool,hip:float,waist:float,shoulder:float,shoulder_y:float,lean:float,child:bool,hide:Color,fur:Color)->void:
	const sides:=32
	const rows:=9
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var a:=TAU*float(q.x)/sides
				var t:=float(q.y)/rows
				var low:= (0.37 if child else 0.34)+0.012*sin(a*7.0)+0.014*sin(a*3.0+0.9)
				var high:=shoulder_y-0.070-0.048*cos(a)
				var y:=lerpf(low,high,t)
				var rx:=hip*1.16
				var rz:=0.087
				if y>0.48:
					rx=lerpf(hip*1.12,waist*1.17,smoothstep(0.48,0.60,y))
					rz=lerpf(0.087,0.074,smoothstep(0.48,0.60,y))
				if y>0.60:
					rx=lerpf(waist*1.17,shoulder*0.99,smoothstep(0.60,shoulder_y-0.04,y))
					rz=lerpf(0.074,0.084,smoothstep(0.60,0.72,y))
				var fold:=0.004*sin(a*9.0+y*29.0)+0.002*cos(a*17.0-y*19.0)
				var p:=Vector3((rx+fold)*cos(a),y,(rz+fold)*sin(a)+lean*smoothstep(0.59,shoulder_y,y))
				var tone:=hide.lightened(0.09*sin(a*9.0+y*29.0)+0.035*cos(a*17.0-y*19.0))
				if t>0.88 or t<0.12:
					tone=fur.darkened(0.07+0.08*cos(a*13.0))
				_point(s,p,Vector3(cos(a),0.08,sin(a)),tone)
	# Volumetric shoulder strap, rather than overlapping flat surfaces.
	var strap: Array[Vector3]=[Vector3(-shoulder*0.40,shoulder_y-0.15,lean-0.092),Vector3(-shoulder*0.54,shoulder_y-0.060,lean-0.081),Vector3(-shoulder*0.55,shoulder_y+0.015,lean-0.032),Vector3(-shoulder*0.54,shoulder_y+0.018,lean+0.024),Vector3(-shoulder*0.43,shoulder_y-0.036,lean+0.079),Vector3(-shoulder*0.20,shoulder_y-0.15,lean+0.096)]
	_swept(s,strap,[0.017,0.021,0.023,0.023,0.022,0.018],fur,12)

static func _head(s:SurfaceTool,centre:Vector3,r:Vector3,c:Color,old:bool,child:bool)->void:
	const sides:=48
	const rows:=32
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var a:=TAU*float(q.x)/sides
				var b:=PI*float(q.y)/rows
				var n:=Vector3(sin(b)*cos(a),cos(b),sin(b)*sin(a))
				var p:=n*r
				var jaw:=smoothstep(-1.0,-0.25,n.y)
				p.x*=lerpf(0.76 if child else 0.87,1.0,jaw)
				var front:=smoothstep(0.30,0.90,n.z)
				var nose:=exp(-pow(n.x*8.0,2)-pow((n.y+0.06)*4.6,2))
				var bridge:=exp(-pow(n.x*10.0,2)-pow((n.y-0.18)*4.1,2))
				p.z+=front*r.z*(0.05*sin(n.y*8.0)-0.055*exp(-pow((n.y-0.11)*7.0,2))+0.27*nose+0.12*bridge)
				if old:
					p.x*=1.0-0.08*front*exp(-pow((n.y+0.28)*4.0,2))
				_point(s,centre+p,n/r,c.darkened(front*0.045*absf(sin(n.y*13.0))))

static func _hair_cap(s:SurfaceTool,centre:Vector3,r:Vector3,c:Color,female:bool,old:bool)->void:
	const sides:=32
	const rows:=10
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var a:=TAU*float(q.x)/sides
				var front:=sin(a)
				var edge:=lerpf(1.96 if female else 1.75,0.98,smoothstep(-0.35,0.95,front))
				edge+=0.10*sin(a*9.0)+0.055*cos(a*13.0)
				var b:=edge*float(q.y)/rows
				var n:=Vector3(sin(b)*cos(a),cos(b),sin(b)*sin(a))
				var wave:=1.045+0.045*sin(a*12.0+b*3.8)*sin(b)
				var p:=centre+n*r*wave+Vector3.UP*0.005
				var tone:=c.lightened(0.08*sin(a*12.0+b*3.8))
				_point(s,p,n/r,tone)

static func _beard(s:SurfaceTool,centre:Vector3,r:Vector3,c:Color,old:bool)->void:
	const sides:=36
	const rows:=12
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var a:=lerpf(-1.52,1.52,float(q.x)/sides)
				var t:=float(q.y)/rows
				var start:=1.94-0.62*pow(absf(sin(a)),1.8)
				var end:=2.94+0.13*cos(a)+(0.12 if old else 0.0)
				var b:=lerpf(start,end,t)
				var n:=Vector3(sin(a)*sin(b),cos(b),cos(a)*sin(b))
				var spread:=1.055+0.025*sin(a*19.0+t*8.0)
				var p:=centre+n*r*spread
				p.y-=t*t*(0.023 if old else 0.005)*(0.75+0.25*cos(a*17.0))
				p.z+=0.006*t
				_point(s,p,n/r,c.lightened(0.065*sin(a*22.0+t*2.0)))
	for side:float in [-1.0,1.0]:
		_oval(s,centre+Vector3(side*r.x*0.19,-r.y*0.27,r.z*0.98),Vector3(r.x*0.18,0.006,0.005),c,12,6)
