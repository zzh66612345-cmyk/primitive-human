extends RefCounted
## Original metric human model prototype, +Z forward, Y up.
## A single shaded mesh per character, shaped silhouettes rather than billboards.
## Natural style concept approved by owner on 2026-12-16. Mesh fidelity still requires review; no rig yet.
# Four neutral detail bands are multiplied by the local vertex colour.
# StandardMaterial3D keeps the texture in ordinary GLB exports.
static var _atlas_cache: Texture2D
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
	var skin:=Color("#8d6b55") if not old else Color("#88715e")
	var hair:=Color("#493c32") if not old else Color("#918d85")
	var hide:=Color("#73543b") if not old else Color("#776958")
	var fur:=Color("#9c886b") if not old else Color("#9a9283")
	var cord:=Color("#806b49")
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Separate age-specific anatomy: head, torso length and limb proportions.
	var hip_y:=0.49 if child else 0.51
	var shoulder_y:=0.768 if child else 0.803
	var neck_y:=0.823 if child else 0.843
	var head_y:=0.905 if child else (0.909 if old else 0.916)
	var head_rx:=0.064 if child else (0.053 if female else 0.057)
	var head_ry:=0.091 if child else 0.080
	var head_rz:=0.065 if child else (0.060 if female else 0.063)
	var shoulder:=0.109 if child else (0.113 if female else 0.127)
	if old:
		shoulder*=0.94
	var hip:=0.095 if child else (0.110 if female else 0.105)
	var waist:=hip*(0.89 if child else 0.87)
	var lean:=0.017 if old else 0.0
	# Contiguous torso cross-sections, with a modest natural forward posture.
	_rings(s,[Vector4(hip_y-0.04,hip*0.83,0.054,0),Vector4(hip_y+0.015,hip,0.068,0),Vector4(0.60,waist,0.056,0),Vector4(0.68,shoulder*0.87,0.073,lean*0.4),Vector4(shoulder_y-0.025,shoulder,0.064,lean),Vector4(shoulder_y,shoulder*0.79,0.047,lean),Vector4(shoulder_y+0.014,0.044,0.039,lean)],skin,20)
	# A continuous neck with a sloping trapezius and broad connection to the jaw.
	_rings(s,[Vector4(shoulder_y-0.020,0.067,0.048,lean),Vector4(shoulder_y+0.010,0.043,0.037,lean),Vector4(neck_y-0.013,0.029 if child else 0.028,0.030,lean),Vector4(head_y-head_ry*0.71,0.033,0.031,lean-0.003)],skin,24)
	# Feet are level at zero. Connected tapered leg and arm segments.
	for side:float in [-1.0,1.0]:
		var x:=side*hip*0.48
		var knee:=Vector3(x*1.03,0.265,0.024 if old else 0.012)
		var ankle:=Vector3(x*1.07,0.040,-0.004)
		var thigh:=0.040 if child else (0.045 if female else 0.044)
		if old:
			thigh*=0.91
		var leg: Array[Vector3]=[Vector3(x,hip_y+0.018,0),Vector3(x,0.43,0.004),Vector3(x,0.35,0.009),knee,Vector3(x*1.06,0.205,-0.006),Vector3(x*1.07,0.145,-0.009),Vector3(x*1.07,0.085,-0.005),ankle]
		_swept(s,leg,[thigh,thigh*0.93,thigh*0.74,0.026,0.030 if not old else 0.026,0.027,0.020,0.017],skin,20)
		_foot(s,ankle,side,skin,child)
		var top:=Vector3(side*(shoulder-0.010),shoulder_y-0.030,lean)
		var elbow:=Vector3(side*(shoulder+0.022),shoulder_y-0.145,lean+0.015)
		var wrist:=Vector3(side*(shoulder+0.029),shoulder_y-0.263,lean+(0.045 if old else 0.028))
		var upper:=0.027 if not child and not old else 0.023
		var arm: Array[Vector3]=[top-Vector3(side*0.032,-0.016,0),top-Vector3(side*0.016,-0.009,0),top,top.lerp(elbow,0.32),top.lerp(elbow,0.75),elbow,elbow.lerp(wrist,0.30),elbow.lerp(wrist,0.72),wrist,wrist+Vector3(0,-0.011,0)]
		_swept(s,arm,[upper*0.63,upper*0.91,upper*1.04,upper*0.94,0.022,0.020,0.024 if not child else 0.019,0.017,0.013,0.014],skin,20)
		_hand(s,wrist,side,skin,child)
		if not child:
			for wrap in 3:
				_oval(s,wrist+Vector3.UP*(0.017+wrap*0.007),Vector3(0.016,0.004,0.016),cord,14,5)
		if not child:
			_limb(s,ankle+Vector3.UP*0.016,ankle+Vector3.UP*0.085,0.023,0.027,hide,10)
			for k in 2:
				_oval(s,ankle+Vector3.UP*(0.030+0.038*k),Vector3(0.026,0.006,0.025),fur,10,4)
	# One continuous garment, fitted to the body with an asymmetric shoulder line.
	# Fur follows the cloth surface; no sphere attached to the chest.
	_garment(s,hip,waist,shoulder,shoulder_y,lean,child,hide,fur,female,old)
	_belt(s,waist*1.195,0.079,cord)
	# Knotted cord, tied ends and a modest bone pendant.
	var knot:=Vector3(waist*0.57,0.59,0.071)
	_oval(s,knot,Vector3(0.014,0.011,0.012),cord,12,8)
	_swept(s,[knot,knot+Vector3(0.006,-0.029,0.006),knot+Vector3(0.003,-0.056,0.009)],[0.0048,0.004,0.003],cord,8)
	var pendant_path:Array[Vector3]=[]
	for i in 19:
		var a:=TAU*float(i)/18.0
		pendant_path.append(Vector3(cos(a)*0.037,neck_y-0.017-0.042*maxf(0.0,sin(a)),lean+sin(a)*(0.038+0.035*maxf(0.0,sin(a)))))
	var pendant_radii:Array=[]
	pendant_radii.resize(pendant_path.size())
	pendant_radii.fill(0.002)
	_swept(s,pendant_path,pendant_radii,cord,6)
	_oval(s,Vector3(0,neck_y-0.073,lean+0.078),Vector3(0.006,0.012,0.004),Color("#c1af8d"),10,7)
	if not child:
		_oval(s,Vector3(hip*0.68,0.551,0.069),Vector3(0.031,0.038,0.017),hide.darkened(0.17),16,10,1)
	# Face: shaped jaw, temples, cheeks, nose and ears, no exaggerated eyes.
	var head:=Vector3(0,head_y,lean)
	var head_r:=Vector3(head_rx,head_ry,head_rz)
	_head(s,head,head_r,skin,old,child)
	_face_details(s,head,head_r,skin,hair,old,child)
	# Hair cap with irregular hairline, shallow sculpted locks and taper at the neck.
	_hair_cap(s,head,Vector3(head_rx,head_ry,head_rz),hair,female,old)
	_hair_locks(s,head,head_r,hair,female,old,child)
	if female:
		var length:=0.145 if child else (0.23 if old else 0.205)
		_braid(s,head+Vector3(-head_rx*0.52,-0.030,-head_rz*0.66),length,0.014 if child else 0.018,hair,cord)
		if child:
			_braid(s,head+Vector3(head_rx*0.52,-0.030,-head_rz*0.66),length,0.012,hair,cord)
	elif not child:
		_beard(s,head,Vector3(head_rx,head_ry,head_rz),hair,old)
	# Scale mesh from normalized anatomy to real metres, preserving the ground.
	var raw:=s.commit()
	var arrays:=raw.surface_get_arrays(0)
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var pose_normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	for i in points.size():
		var p:Vector3=points[i]
		# Continuous forward flexion above the pelvis, applied equally to
		# clothes, hair and skin. Feet stay planted; normals follow the bend.
		if old:
			var u:=maxf(0.0,p.y-0.50)
			var derivative:=0.48*u
			p.z+=0.24*u*u
			pose_normals[i]=Vector3(pose_normals[i].x,pose_normals[i].y-derivative*pose_normals[i].z,pose_normals[i].z).normalized()
		points[i]=p*height
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=pose_normals
	# Godot uses clockwise front faces. Several parametric ring surfaces were
	# wound oppositely, so double-sided lighting inverted their outward normals.
	# Repair the winding without changing the positions or the UV attributes.
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var indices:=PackedInt32Array()
	for i in range(0,points.size(),3):
		var geometric:Vector3=(points[i+1]-points[i]).cross(points[i+2]-points[i])
		var outward:Vector3=normals[i]+normals[i+1]+normals[i+2]
		indices.append(i)
		if geometric.dot(outward)>0.0:
			indices.append(i+2)
			indices.append(i+1)
		else:
			indices.append(i+1)
			indices.append(i+2)
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.albedo_texture=_surface_atlas()
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness=0.92
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,mat)
	var node:=MeshInstance3D.new()
	node.name=sex+"_"+stage
	node.mesh=mesh
	return node

static func _point(s:SurfaceTool,p:Vector3,n:Vector3,c:Color,zone:int=0)->void:
	s.set_normal(n.normalized())
	var uv_x:=clampf(0.5+(p.x+p.z*0.43)*1.75,0.02,0.98)
	var uv_y:=(float(zone)+0.025+0.95*clampf(p.y,0.0,1.0))/4.0
	s.set_uv(Vector2(uv_x,uv_y))
	var grain:=sin(p.x*417.0+p.z*231.0)*sin(p.y*367.0-p.x*113.0)
	s.set_color(c.lightened(grain*0.028))
	s.add_vertex(p)

static func _oval(s:SurfaceTool,centre:Vector3,r:Vector3,c:Color,sides:int,rows:int,zone:int=0)->void:
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var lat:=PI*float(q.y)/rows
				var lon:=TAU*float(q.x)/sides
				var n:=Vector3(sin(lat)*cos(lon),cos(lat),sin(lat)*sin(lon))
				_point(s,centre+n*r,n/r,c.lightened(maxf(0.0,n.y)*0.055),zone)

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
static func _swept(s:SurfaceTool,path:Array[Vector3],radii:Array,c:Color,sides:int,zone:int=0)->void:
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
				_point(s,path[k]+n*float(radii[k]),n,c,zone)

# The garment envelope is shared by its exterior and thickened hem.
static func _hide_point(a:float,t:float,hip:float,waist:float,shoulder:float,shoulder_y:float,lean:float,child:bool,female:bool,old:bool)->Vector3:
	var low:= (0.37 if child else (0.315 if female or old else 0.36))+0.007*sin(a*7.0)+0.019*sin(a*3.0+0.9)+0.005*sin(a*17.0)
	var high:=shoulder_y-0.074-0.048*cos(a)
	var y:=lerpf(low,high,t)
	var rx:=hip*(1.23 if female else 1.16)
	var rz:=0.088
	if y>0.48:
		rx=lerpf(hip*1.12,waist*1.17,smoothstep(0.48,0.60,y))
		rz=lerpf(0.087,0.074,smoothstep(0.48,0.60,y))
	if y>0.60:
		rx=lerpf(waist*1.17,shoulder*0.99,smoothstep(0.60,shoulder_y-0.04,y))
		rz=lerpf(0.074,0.084,smoothstep(0.60,0.72,y))
	var gather:=1.0-smoothstep(0.48,0.59,y)
	var fold:=0.003*sin(a*7.0+y*21.0)+0.0017*cos(a*19.0-y*13.0)+0.006*gather*sin(a*6.0+0.6)
	return Vector3((rx+fold)*cos(a),y,(rz+fold)*sin(a)+lean*smoothstep(0.59,shoulder_y,y))

static func _garment(s:SurfaceTool,hip:float,waist:float,shoulder:float,shoulder_y:float,lean:float,child:bool,hide:Color,fur:Color,female:bool,old:bool)->void:
	const sides:=64
	const rows:=20
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var a:=TAU*float(q.x)/sides
				var t:=float(q.y)/rows
				var p:=_hide_point(a,t,hip,waist,shoulder,shoulder_y,lean,child,female,old)
				var du:=_hide_point(a+0.005,t,hip,waist,shoulder,shoulder_y,lean,child,female,old)-_hide_point(a-0.005,t,hip,waist,shoulder,shoulder_y,lean,child,female,old)
				var dv:=_hide_point(a,minf(1.0,t+0.005),hip,waist,shoulder,shoulder_y,lean,child,female,old)-_hide_point(a,maxf(0.0,t-0.005),hip,waist,shoulder,shoulder_y,lean,child,female,old)
				var n:=dv.cross(du).normalized()
				var outward:=Vector3(cos(a),0,sin(a))
				if n.dot(outward)<0.0:
					n=-n
				if n.length_squared()<0.001:
					n=outward
				var grain:=sin(a*49.0+p.y*131.0)*sin(a*23.0-p.y*197.0)
				var tone:=hide.lightened(0.045*sin(a*7.0+p.y*21.0)+0.055*grain)
				var mottling:=sin(a*3.0+0.6)*sin(p.y*17.0+a)
				tone=tone.lightened(0.065*mottling)
				if t>0.94+0.017*sin(a*19.0) or t<0.075+0.017*sin(a*23.0):
					tone=fur.darkened(0.13+0.07*cos(a*33.0+p.y*120.0)+0.04*grain)
				_point(s,p,n,tone,1)
	# A return strip at each opening makes the hide a physical thickness,
	# not a single plane. Inside edge is darker and gently rolled upward.
	for edge:float in [0.0,1.0]:
		for i in sides:
			for q in [Vector2i(i,0),Vector2i(i,1),Vector2i(i+1,1),Vector2i(i,0),Vector2i(i+1,1),Vector2i(i+1,0)]:
				var a:=TAU*float(q.x)/sides
				var radial:=Vector3(cos(a),0,sin(a))
				var p:=_hide_point(a,edge,hip,waist,shoulder,shoulder_y,lean,child,female,old)
				if q.y==1:
					p-=radial*0.0038
					p.y+=0.006 if edge==0.0 else -0.006
				var normal:=Vector3(0,-1,0) if edge==0.0 else Vector3.UP
				_point(s,p,normal,hide.darkened(0.22 if q.y==1 else 0.08),1)
	# An irregular sewn join, mostly along the side, not a bright decorative stripe.
	for i in 16:
		var t:=lerpf(0.14,0.82,float(i)/15.0)
		var a:=0.18+0.045*sin(t*15.0)
		var p:=_hide_point(a,t,hip,waist,shoulder,shoulder_y,lean,child,female,old)
		var side:=Vector3(cos(a),0,sin(a))
		var p0:=p+side*0.0018+Vector3(0,-0.0025,-0.003)
		var p1:=p+side*0.0032
		var p2:=p+side*0.0018+Vector3(0,0.0025,0.003)
		_swept(s,[p0,p1,p2],[0.0008,0.0009,0.0008],hide.lightened(0.16),6,3)
	# A separate fur pelt overlaps the dress from left shoulder to opposite
	# waist. Sample the torso envelope instead of suspending a rigid strip.
	for front:float in [-1.0,1.0]:
		for j in 22:
			for i in 18:
				for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
					var t:=float(q.y)/22.0
					var u:=float(q.x)/18.0*2.0-1.0
					var y:=lerpf(shoulder_y+0.010,0.605,t)
					var cx:=lerpf(-shoulder*0.57,waist*0.69,t)
					var width:=lerpf(0.024,0.040,sin(t*PI*0.83))
					var x:=cx+width*u+0.002*sin(t*51.0+u*12.0)
					var rx:=lerpf(waist*1.19,shoulder*0.96,smoothstep(0.60,shoulder_y-0.026,y))
					var rz:=lerpf(0.076,0.087,smoothstep(0.60,0.72,y))
					var envelope:=sqrt(maxf(0.10,1.0-pow(x/rx,2)))*rz
					var fold:=0.003*sin(u*19.0+t*31.0)+0.0015*cos(t*63.0-u*13.0)
					var z:=lean*smoothstep(0.59,shoulder_y,y)+front*(envelope+0.005+fold)
					# Fold over the shoulder into the opposite side rather than
					# presenting a detached, flat upper edge.
					var over:=smoothstep(0.0,0.19,t)
					z=lerpf(lean,z,over)
					var normal:=Vector3(x/maxf(rx,0.001)*0.5,1.0-over,front*over).normalized()
					var tone:=fur.darkened(0.19+0.10*sin(u*29.0+t*55.0)+0.06*cos(t*87.0-u*19.0))
					_point(s,Vector3(x,y,z),normal,tone,1)

# Unified facial volume, with local orbital recesses, nose, cheeks and chin.
static func _face_surface(n:Vector3,r:Vector3,old:bool,child:bool)->Vector3:
	var p:=n*r
	var front:=smoothstep(0.12,0.88,n.z)
	var x:=absf(n.x)
	var y:=n.y
	var jaw:=smoothstep(-0.99,-0.28,y)
	var jaw_width:=0.80 if child else (0.83 if r.x/r.z<0.89 else 0.92)
	p.x*=lerpf(jaw_width,1.0,jaw)
	# Broaden the cranium behind the temples, and reduce the spherical muzzle.
	p.z-=r.z*front*0.09*smoothstep(0.45,0.95,x)
	p.y-=r.y*0.025*front*exp(-pow((y+0.75)*6.0,2))
	var orbital:=exp(-pow((x-0.39)*5.9,2)-pow((y-0.10)*7.0,2))
	var cheek:=exp(-pow((x-0.57)*4.1,2)-pow((y+0.07)*5.8,2))
	var brow:=exp(-pow((x-0.36)*4.7,2)-pow((y-0.25)*10.0,2))
	var nose:=exp(-pow(n.x*9.1,2)-pow((y+0.10)*6.3,2))
	var bridge:=exp(-pow(n.x*13.0,2)-pow((y-0.10)*4.8,2))
	var alar:=exp(-pow((x-0.095)*15.0,2)-pow((y+0.17)*13.0,2))
	var mouth:=exp(-pow(n.x*3.5,2)-pow((y+0.41)*7.5,2))
	var chin:=exp(-pow(n.x*3.0,2)-pow((y+0.66)*8.0,2))
	p.z+=front*r.z*(-0.115*orbital+0.083*cheek+0.043*brow+0.155*nose+0.135*bridge+0.052*alar+0.046*mouth+0.083*chin)
	if old:
		p.x*=1.0-0.07*front*exp(-pow((y+0.28)*4.0,2))
		p.z-=0.024*r.z*front*exp(-pow((x-0.37)*4.5,2)-pow((y+0.33)*5.0,2))
	return p

static func _sphere_dir(a:float,b:float)->Vector3:
	return Vector3(sin(b)*cos(a),cos(b),sin(b)*sin(a))

static func _head(s:SurfaceTool,centre:Vector3,r:Vector3,c:Color,old:bool,child:bool)->void:
	const sides:=80
	const rows:=54
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var a:=TAU*float(q.x)/sides
				var b:=PI*float(q.y)/rows
				var n:=_sphere_dir(a,b)
				var p:=_face_surface(n,r,old,child)
				var da:=_face_surface(_sphere_dir(a+0.003,b),r,old,child)-_face_surface(_sphere_dir(a-0.003,b),r,old,child)
				var db:=_face_surface(_sphere_dir(a,b+0.003),r,old,child)-_face_surface(_sphere_dir(a,b-0.003),r,old,child)
				var normal:=da.cross(db).normalized()
				if normal.dot(n)<0.0:
					normal=-normal
				if normal.length_squared()<0.01:
					normal=(n/r).normalized()
				var front:=smoothstep(0.30,0.90,n.z)
				var shadow:=exp(-pow((absf(n.x)-0.40)*5.2,2)-pow((n.y-0.11)*7.0,2))
				var weather:=0.025*sin(n.x*21.0+n.y*17.0)*sin(n.z*25.0-n.y*11.0)
				var wrinkles:=0.0
				if old:
					wrinkles=0.045*exp(-pow((n.y-0.46)*4.0,2))*pow(maxf(0.0,sin(n.y*38.0+n.x*2.0)),5.0)
				var tone:=c.darkened(front*(0.085*shadow+0.018*absf(sin(n.y*13.0))+wrinkles+weather))
				_point(s,centre+p,normal,tone)

static func _face_at(centre:Vector3,r:Vector3,x:float,y:float,old:bool,child:bool,lift:float=0.0005)->Vector3:
	var n:=Vector3(x,y,sqrt(maxf(0.0001,1.0-x*x-y*y)))
	return centre+_face_surface(n,r,old,child)+Vector3(0,0,lift)

# Small sculpt-conforming eyes and lids, not free-floating white spheres.
static func _face_details(s:SurfaceTool,centre:Vector3,r:Vector3,skin:Color,hair:Color,old:bool,child:bool)->void:
	for side:float in [-1.0,1.0]:
		_oval(s,centre+Vector3(side*r.x*0.92,-0.006,-0.003),Vector3(0.008,0.017,0.009),skin.darkened(0.04),14,10)
		_oval(s,centre+Vector3(side*r.x*1.005,-0.005,0.002),Vector3(0.0025,0.009,0.005),skin.darkened(0.21),10,8)
		var xc:=side*0.38
		var yc:=0.115
		# A filled almond patch with a curved corneal surface and a circular iris.
		# The former two-row strip sampled the iris only at the eyelid edges.
		for j in 8:
			for i in 24:
				for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
					var t:=float(q.x)/24.0*2.0-1.0
					var v:=float(q.y)/8.0
					var arch:=sqrt(maxf(0.0,1.0-t*t))
					var xx:=xc+t*0.158
					var yy:=yc+arch*lerpf(-0.027,0.040,v)+side*t*0.008
					var bulge:=0.0008*arch*sin(v*PI)
					var p:=_face_at(centre,r,xx,yy,old,child,0.0014+bulge)
					var d:=Vector2((xx-xc)*r.x,(yy-yc-0.003)*r.y).length()/0.0033
					var color:=Color("#b4a99a").darkened(0.12*absf(t))
					if d<1.0:
						color=Color("#65513d").lerp(Color("#312923"),smoothstep(0.44,1.0,d))
						if d<0.45:
							color=Color("#211c19")
					var glint:=Vector2((xx-xc+0.016)*r.x,(yy-yc-0.020)*r.y).length()
					color=color.lerp(Color("#d7c9b1"),0.65*(1.0-smoothstep(0.00025,0.00065,glint)))
					_point(s,p,Vector3(side*0.13+t*0.10,0.05,1),color)

		for lid in 2:
			var path:Array[Vector3]=[]
			var radii:Array=[]
			for i in 17:
				var t:=float(i)/16.0*2.0-1.0
				var y:=yc+sqrt(maxf(0.0,1.0-t*t))*(0.043 if lid==0 else -0.031)+side*t*0.008
				path.append(_face_at(centre,r,xc+t*0.16,y,old,child,0.0016))
				radii.append((0.00065 if lid==0 else 0.00046)*sqrt(maxf(0.05,1.0-t*t)))
			_swept(s,path,radii,skin.darkened(0.30 if lid==0 else 0.15),7)
		var eyebrow:Array[Vector3]=[]
		var widths:Array=[]
		for i in 13:
			var t:=float(i)/12.0
			eyebrow.append(_face_at(centre,r,side*lerpf(0.20,0.59,t),0.247+0.027*sin(t*PI),old,child,0.001))
			widths.append(0.00055+0.0010*sin(t*PI))
		_swept(s,eyebrow,widths,hair.darkened(0.08),7)
		var nostril:=_face_at(centre,r,side*0.090,-0.215,old,child,0.00025)
		_oval(s,nostril,Vector3(0.0013,0.0007,0.00035),skin.darkened(0.28),10,5)
	# Mouth follows the curved muzzle with softly coloured lips and fine seam.
	for band in 2:
		for i in 24:
			for q in [Vector2i(i,0),Vector2i(i,1),Vector2i(i+1,1),Vector2i(i,0),Vector2i(i+1,1),Vector2i(i+1,0)]:
				var t:=float(q.x)/24.0*2.0-1.0
				var edge:=sqrt(maxf(0.0,1.0-t*t))
				var y:float=-0.415+0.008*cos(t*PI)+float(q.y)*edge*(0.033 if band==0 else -0.038)
				_point(s,_face_at(centre,r,t*0.245,y,old,child,0.0012),Vector3(0,0,1),skin.darkened(0.09 if q.y==1 else 0.25))
	if old:
		for side:float in [-1.0,1.0]:
			for fold in 2:
				var path:Array[Vector3]=[]
				var widths:Array=[]
				for i in 11:
					var t:=float(i)/10.0
					path.append(_face_at(centre,r,side*(0.18+0.16*t+0.025*fold),-0.23-0.25*t,old,child,0.00045))
					widths.append(0.00065*sin(t*PI)+0.00015)
				_swept(s,path,widths,skin.darkened(0.15),6)

static func _hair_cap(s:SurfaceTool,centre:Vector3,r:Vector3,c:Color,female:bool,old:bool)->void:
	const sides:=56
	const rows:=18
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var a:=TAU*float(q.x)/sides
				var front:=sin(a)
				var edge:=lerpf(2.26 if female else (1.99 if old else 1.79),1.16 if female else (1.06 if old else 0.99),smoothstep(-0.35,0.95,front))
				edge+=0.045*sin(a*9.0)+0.030*cos(a*13.0)+0.055*sin(a*3.0+0.9)
				var b:=edge*float(q.y)/rows
				var n:=Vector3(sin(b)*cos(a),cos(b),sin(b)*sin(a))
				var wave:=1.065+0.045*sin(a*7.0+b*4.6)*sin(b)+0.022*sin(a*17.0-b*9.0)*sin(b)
				var p:=centre+n*r*wave+Vector3.UP*0.004
				var tone:=c.lightened(0.10*sin(a*19.0+b*7.8)+0.04*sin(a*41.0-b*15.0))
				_point(s,p,n/r,tone,2)

static func _beard(s:SurfaceTool,centre:Vector3,r:Vector3,c:Color,old:bool)->void:
	const sides:=36
	const rows:=12
	for j in rows:
		for i in sides:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var a:=lerpf(-1.52,1.52,float(q.x)/sides)
				var t:=float(q.y)/rows
				var start:=(2.02 if old else 2.31)-0.55*pow(absf(sin(a)),1.8)+0.075*sin(a*13.0)+0.025*cos(a*31.0)
				var end:=2.88+0.13*cos(a)+(0.12 if old else 0.0)
				var b:=lerpf(start,end,t)
				var n:=Vector3(sin(a)*sin(b),cos(b),cos(a)*sin(b))
				var spread:=1.025+0.024*sin(a*19.0+t*8.0)
				var p:=centre+_face_surface(n,r,old,false)*spread
				p.y-=t*t*(0.018 if old else 0.003)*(0.75+0.25*cos(a*17.0))
				p.z+=0.002*t
				_point(s,p,n/r,c.lightened(0.065*sin(a*22.0+t*2.0)),2)
	for side:float in [-1.0,1.0]:
		var path:Array[Vector3]=[]
		var widths:Array=[]
		for i in 13:
			var t:=float(i)/12.0
			path.append(_face_at(centre,r,side*lerpf(0.035,0.30,t),-0.305-0.065*t,old,false,0.002))
			widths.append(0.0009+0.0011*sin(t*PI))
		_swept(s,path,widths,c,9,2)

static func _hand(s:SurfaceTool,wrist:Vector3,side:float,skin:Color,child:bool)->void:
	var k:=0.84 if child else 1.0
	var palm:=wrist+Vector3(0,-0.015*k,0)
	_oval(s,palm,Vector3(0.014,0.021,0.010)*k,skin,14,10)
	for i in 4:
		var x:=float(i-1.5)*0.0065*k
		var length:float=[0.022,0.026,0.025,0.020][i]*k
		var a:=palm+Vector3(x,-0.014*k,0.002)
		var b:=a+Vector3(-side*0.001,-length*0.54,0.0025)
		var d:=a+Vector3(-side*0.0015,-length,0.005)
		_swept(s,[a,b,d],[0.0036*k,0.0032*k,0.0023*k],skin,8)
		_oval(s,d,Vector3.ONE*0.0023*k,skin,8,4)
	var thumb:=palm+Vector3(-side*0.010,0.0,0.004)
	_swept(s,[thumb,thumb+Vector3(-side*0.008,-0.008,0.004)*k,thumb+Vector3(-side*0.009,-0.017,0.006)*k],[0.0055*k,0.004*k,0.003*k],skin,9)

static func _belt(s:SurfaceTool,rx:float,rz:float,c:Color)->void:
	for strand in 2:
		var path:Array[Vector3]=[]
		var radii:Array=[]
		for i in 73:
			var a:=TAU*float(i)/72.0
			var twist:=a*21.0+strand*PI
			path.append(Vector3((rx+0.003*cos(twist))*cos(a),0.59+0.004*sin(twist),(rz+0.003*cos(twist))*sin(a)))
			radii.append(0.0046)
		_swept(s,path,radii,c.lightened(0.025*strand),8,3)

static func _braid(s:SurfaceTool,start:Vector3,length:float,width:float,hair:Color,cord:Color)->void:
	for strand in 3:
		var path:Array[Vector3]=[]
		var radii:Array=[]
		for i in 25:
			var t:=float(i)/24.0
			var angle:=t*TAU*5.0+strand*TAU/3.0
			var w:=width*lerpf(1.0,0.38,t)
			path.append(start+Vector3(w*cos(angle)*0.62,-length*t,w*sin(angle)*0.62+0.016*sin(t*PI)))
			radii.append(w*0.64)
		_swept(s,path,radii,hair.lightened(0.028*strand),8,2)
	_oval(s,start+Vector3(0,-length*0.92,0.004),Vector3(width*0.55,0.006,width*0.55),cord,12,5)

# Flattened sole, tapered heel, wider forefoot and differentiated toe silhouette.
static func _foot(s:SurfaceTool,ankle:Vector3,side:float,skin:Color,child:bool)->void:
	var scale_f:=0.91 if child else 1.0
	var sections: Array[Vector4]=[Vector4(-0.026,0.019,0.023,0.0),Vector4(-0.006,0.021,0.038,0.0),Vector4(0.016,0.022,0.031,0.0),Vector4(0.039,0.026,0.019,-side*0.002),Vector4(0.058,0.025,0.012,-side*0.004),Vector4(0.066,0.013,0.008,-side*0.006)]
	for j in range(sections.size()-1):
		for i in 20:
			for q in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var row:Vector4=sections[q.y]
				var a:=TAU*float(q.x)/20.0
				var y:=0.002+row.z*(0.5+0.5*sin(a))*scale_f
				var p:=Vector3(ankle.x+(row.w+row.y*cos(a))*scale_f,y,ankle.z+row.x*scale_f)
				_point(s,p,Vector3(cos(a),sin(a),0.13),skin)
	for i in 5:
		var x:=float(i-2)*0.0089*side*scale_f
		var z:=0.059-float(i)*0.0038
		var w:float=(0.007 if i==0 else 0.0055)*scale_f
		_oval(s,Vector3(ankle.x+x,0.010*scale_f,ankle.z+z*scale_f),Vector3(w,0.008*scale_f,0.012*scale_f),skin,10,7)

# Original procedural neutral albedo texture. No external artwork or game assets.
static func _surface_atlas()->Texture2D:
	if _atlas_cache!=null:
		return _atlas_cache
	var img:=Image.create_empty(256,1024,false,Image.FORMAT_RGB8)
	var noise:=FastNoiseLite.new()
	noise.seed=137291
	noise.frequency=0.09
	noise.fractal_octaves=3
	for zone in 4:
		for y in 256:
			for x in 256:
				var u:=float(x)
				var v:=float(y)
				var grain:=noise.get_noise_2d(u*3.1,v*3.1)
				var broad:=noise.get_noise_2d(u*0.38+73.0,v*0.38)
				var shade:=0.965+0.018*grain+0.016*broad
				if zone==1:
					shade=0.90+0.095*grain+0.055*broad+0.045*noise.get_noise_2d(u*3.4,v*0.85)
				elif zone==2:
					shade=0.90+0.065*noise.get_noise_2d(u*4.8,v*0.62)+0.035*broad
				elif zone==3:
					shade=0.88+0.08*sin(u*1.8+v*1.1)+0.035*grain
				img.set_pixel(x,zone*256+y,Color(clampf(shade,0.65,1.0),clampf(shade,0.65,1.0),clampf(shade,0.65,1.0)))
	img.generate_mipmaps()
	_atlas_cache=ImageTexture.create_from_image(img)
	return _atlas_cache

# Short tapering sculpted locks follow the scalp with asymmetric sweep.
# They are actual meshes rather than alpha cards; keep the underlying cap.
static func _hair_locks(s:SurfaceTool,centre:Vector3,r:Vector3,hair:Color,female:bool,old:bool,child:bool)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=1200+int(female)*137+int(old)*53+int(child)*81
	for i in 34:
		var a:=TAU*float(i)/34.0+rng.randf_range(-0.11,0.11)
		var front:=sin(a)
		var edge:=lerpf(2.24 if female else (1.97 if old else 1.77),1.14 if female else (1.04 if old else 0.97),smoothstep(-0.35,0.95,front))
		var start_b:=rng.randf_range(0.18,0.66)
		var end_b:=edge+rng.randf_range(-0.13,0.13)
		var sweep:=rng.randf_range(0.22,0.58)*(1.0 if i%5!=0 else -1.0)
		var path:Array[Vector3]=[]
		var widths:Array=[]
		for j in 11:
			var t:=float(j)/10.0
			var aa:=a+sweep*sin(t*PI*0.6)
			var b:=lerpf(start_b,end_b,t)
			var n:=_sphere_dir(aa,b)
			var lift:=0.003+0.004*sin(PI*t)
			path.append(centre+n*r*1.055+n*lift+Vector3.UP*0.004)
			widths.append(lerpf(0.0045,0.0010,t)*maxf(0.48,sin(b)))
		_swept(s,path,widths,hair.lightened(rng.randf_range(-0.055,0.06)),7,2)
