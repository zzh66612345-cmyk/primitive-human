extends RefCounted
## Metric, original species geometry. +Z is forward, Y is height in metres.
## Smooth analytic normals and small anatomical volumes, no common animal body
## scaled into every species. Shared vertex-colour material keeps batches cheap.
const Nature := preload("res://src/map/nature_meshes.gd")

static func animal(kind: String) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fur := Color("#79614b")
	var dark := Color("#40382e")
	var ivory := Color("#c8bca0")
	match kind:
		"cow":
			fur=Color("#634735")
			_oval(s,Vector3(0,1.28,0),Vector3(0.43,0.48,0.91),fur)
			_oval(s,Vector3(0,1.39,0.55),Vector3(0.48,0.47,0.46),fur.darkened(0.12))
			_oval(s,Vector3(0,1.23,-0.61),Vector3(0.40,0.43,0.43),fur)
			_limb(s,Vector3(0,1.38,0.55),Vector3(0,1.48,1.04),0.31,0.22,fur)
			_oval(s,Vector3(0,1.48,1.04),Vector3(0.24,0.31,0.33),fur)
			_oval(s,Vector3(0,1.34,1.30),Vector3(0.20,0.16,0.20),dark)
			for side: float in [-1.0,1.0]:
				_leg(s,side*0.28,0.55,1.22,0.11,0.12,fur,true)
				_leg(s,side*0.28,-0.59,1.15,0.14,0.10,fur,true)
				_tube(s,[Vector3(side*0.17,1.67,1.00),Vector3(side*0.47,1.78,1.04),Vector3(side*0.62,1.89,1.18),Vector3(side*0.65,2.00,1.30)],[0.083,0.061,0.030,0.004],ivory,7)
				_oval(s,Vector3(side*0.25,1.58,0.91),Vector3(0.19,0.06,0.10),fur)
				_eye(s,Vector3(side*0.212,1.53,1.16))
			_tube(s,[Vector3(0,1.44,-0.88),Vector3(0.08,1.03,-1.02),Vector3(0.13,0.61,-1.04)],[0.045,0.030,0.013],fur,5)
			_oval(s,Vector3(0.13,0.57,-1.04),Vector3(0.056,0.11,0.049),dark,6,4)
		"sheep":
			fur=Color("#a79b7f")
			_oval(s,Vector3(0,0.64,-0.03),Vector3(0.28,0.30,0.57),fur)
			_oval(s,Vector3(0,0.72,0.32),Vector3(0.24,0.27,0.30),fur.darkened(0.08))
			_oval(s,Vector3(0,0.84,0.57),Vector3(0.13,0.19,0.22),dark)
			_oval(s,Vector3(0,0.76,0.73),Vector3(0.10,0.11,0.14),dark)
			for side: float in [-1.0,1.0]:
				_leg(s,side*0.16,0.31,0.58,0.065,0.055,dark,true)
				_leg(s,side*0.16,-0.40,0.59,0.078,0.052,dark,true)
				var path: Array[Vector3]=[]
				var radii: Array[float]=[]
				for i in 9:
					var t:=float(i)/8.0
					var a:=t*TAU*0.87
					path.append(Vector3(side*(0.12+0.19*t),0.86+0.16*cos(a),0.54-0.18*sin(a)))
					radii.append(lerpf(0.078,0.009,t))
				_tube(s,path,radii,ivory,7)
				_oval(s,Vector3(side*0.15,0.87,0.57),Vector3(0.11,0.033,0.065),fur,6,4)
				_eye(s,Vector3(side*0.121,0.86,0.65))
			_oval(s,Vector3(0,0.63,-0.59),Vector3(0.055,0.075,0.10),fur,6,4)
		"pig":
			fur=Color("#554438")
			_oval(s,Vector3(0,0.59,-0.05),Vector3(0.30,0.34,0.63),fur)
			_oval(s,Vector3(0,0.69,0.36),Vector3(0.32,0.34,0.34),fur.darkened(0.14))
			_oval(s,Vector3(0,0.55,0.63),Vector3(0.19,0.23,0.30),fur)
			_limb(s,Vector3(0,0.55,0.65),Vector3(0,0.43,1.00),0.145,0.10,fur.darkened(0.07))
			_oval(s,Vector3(0,0.43,1.04),Vector3(0.11,0.093,0.052),Color("#8b6e61"))
			for side: float in [-1.0,1.0]:
				_leg(s,side*0.18,0.35,0.49,0.081,0.061,fur,true)
				_leg(s,side*0.18,-0.42,0.48,0.10,0.056,fur,true)
				_ear(s,Vector3(side*0.13,0.73,0.57),Vector3(side*0.21,0.96,0.47),0.092,fur)
				_tube(s,[Vector3(side*0.11,0.42,0.88),Vector3(side*0.18,0.43,0.92),Vector3(side*0.20,0.55,0.96)],[0.026,0.020,0.003],ivory,5)
				_eye(s,Vector3(side*0.164,0.65,0.77))
			for i in 9:
				var z:=lerpf(-0.42,0.48,float(i)/8.0)
				var y:=0.89+0.10*sin(float(i)/8.0*PI)
				_tube(s,[Vector3(0,y,z),Vector3(0,y+0.095,z-0.07)],[0.023,0.002],dark,4)
			_tube(s,[Vector3(0,0.68,-0.65),Vector3(0,0.51,-0.77),Vector3(0.05,0.45,-0.83)],[0.024,0.015,0.006],fur,5)
		"wolf","dog":
			var wolf:=kind=="wolf"
			fur=Color("#77776b") if wolf else Color("#a47a4e")
			var scale_f:=1.0 if wolf else 0.79
			_canid(s,wolf,scale_f,fur)
		"rabbit":
			fur=Color("#92795e")
			_oval(s,Vector3(0,0.205,-0.045),Vector3(0.115,0.15,0.22),fur)
			_oval(s,Vector3(0,0.28,0.13),Vector3(0.086,0.105,0.11),fur)
			_oval(s,Vector3(0,0.245,0.22),Vector3(0.055,0.049,0.061),fur.lightened(0.18),7,5)
			for side: float in [-1.0,1.0]:
				_limb(s,Vector3(side*0.055,0.36,0.12),Vector3(side*0.077,0.57,0.07),0.041,0.012,fur)
				_oval(s,Vector3(side*0.06,0.465,0.112),Vector3(0.018,0.087,0.012),Color("#bc9986"),6,4)
				_oval(s,Vector3(side*0.088,0.135,-0.115),Vector3(0.075,0.095,0.123),fur)
				_oval(s,Vector3(side*0.075,0.035,-0.04),Vector3(0.042,0.033,0.14),fur,7,4)
				_limb(s,Vector3(side*0.055,0.16,0.12),Vector3(side*0.06,0.025,0.15),0.029,0.021,fur)
				_oval(s,Vector3(side*0.078,0.30,0.174),Vector3.ONE*0.014,Color("#201d19"),6,4)
			_oval(s,Vector3(0,0.18,-0.25),Vector3(0.055,0.066,0.061),Color("#c4b59d"),7,5)
		"fish":
			fur=Color("#70877e")
			_oval(s,Vector3.ZERO,Vector3(0.074,0.12,0.27),fur)
			_oval(s,Vector3(0,-0.045,0.035),Vector3(0.057,0.07,0.19),Color("#a5afa0"))
			_limb(s,Vector3(0,0,-0.21),Vector3(0,0,-0.34),0.037,0.017,fur)
			Nature._tri(s,Vector3(0,0,-0.31),Vector3(0,0.14,-0.49),Vector3(0,0,-0.43),fur)
			Nature._tri(s,Vector3(0,0,-0.31),Vector3(0,0,-0.43),Vector3(0,-0.13,-0.49),fur)
			Nature._tri(s,Vector3(0,0.11,0.09),Vector3(0,0.23,-0.04),Vector3(0,0.09,-0.16),fur.darkened(0.16))
			for side: float in [-1.0,1.0]:
				Nature._tri(s,Vector3(side*0.055,-0.015,0.12),Vector3(side*0.15,-0.055,-0.07),Vector3(side*0.06,-0.06,-0.10),fur)
				_oval(s,Vector3(side*0.064,0.027,0.19),Vector3.ONE*0.013,dark,6,4)
	return s.commit()

static func _canid(s: SurfaceTool,wolf: bool,k: float,fur: Color)->void:
	_oval(s,Vector3(0,0.60,0)*k,Vector3(0.17,0.22,0.46)*k,fur)
	_oval(s,Vector3(0,0.67,0.28)*k,Vector3(0.20,0.24,0.27)*k,fur.darkened(0.09))
	_limb(s,Vector3(0,0.63,0.30)*k,Vector3(0,0.82,0.57)*k,0.14*k,0.10*k,fur)
	_oval(s,Vector3(0,0.82,0.57)*k,Vector3(0.12,0.145,0.17)*k,fur)
	_limb(s,Vector3(0,0.79,0.64)*k,Vector3(0,0.72,0.88 if wolf else 0.79)*k,0.093*k,0.053*k,fur.darkened(0.11))
	_oval(s,Vector3(0,0.72,0.88 if wolf else 0.79)*k,Vector3(0.056,0.041,0.038)*k,Color("#292722"),7,4)
	for side: float in [-1.0,1.0]:
		_leg(s,side*0.11*k,0.28*k,0.53*k,0.058*k,0.048*k,fur,false)
		_leg(s,side*0.12*k,-0.30*k,0.53*k,0.080*k,0.042*k,fur,false)
		_ear(s,Vector3(side*0.08,0.91,0.53)*k,Vector3(side*0.13,1.12 if wolf else 1.01,0.47)*k,0.075*k,fur)
		_eye(s,Vector3(side*0.107,0.85,0.67)*k)
	var tail: Array[Vector3]=[Vector3(0,0.69,-0.43)*k,Vector3(0,0.46 if wolf else 0.75,-0.67)*k,Vector3(0.05,0.26 if wolf else 0.97,-0.90)*k]
	_tube(s,tail,[0.088*k,0.072*k,0.012*k],fur.darkened(0.08),7)

static func _eye(s: SurfaceTool,p: Vector3)->void:
	_oval(s,p,Vector3.ONE*0.022,Color("#27251f"),6,4)

static func _ear(s: SurfaceTool,a:Vector3,b:Vector3,width:float,c:Color)->void:
	_limb(s,a,b,width,0.008,c)

static func _leg(s: SurfaceTool,x:float,z:float,h:float,thigh:float,foot:float,c:Color,hoof:bool)->void:
	var top:=Vector3(x,h,z)
	var knee:=Vector3(x,h*0.48,z+(0.07 if z<0.0 else -0.025))
	var bottom:=Vector3(x,foot*0.72,z)
	_limb(s,top,knee,thigh,foot*0.72,c)
	_limb(s,knee,bottom,foot*0.72,foot*0.52,c.darkened(0.08))
	_oval(s,Vector3(x,foot*0.52,z+foot*0.20),Vector3(foot*0.69,foot*0.52,foot),Color("#39342e") if hoof else c.darkened(0.2),6,4)

static func _limb(s: SurfaceTool,a:Vector3,b:Vector3,r1:float,r2:float,c:Color)->void:
	_tube(s,[a,b],[r1,r2],c,7)

static func _tube(s: SurfaceTool,path:Array,radii:Array,c:Color,sides:int)->void:
	for i in range(path.size()-1):
		var a:Vector3=path[i]
		var b:Vector3=path[i+1]
		var axis:Vector3=(b-a).normalized()
		var side:=axis.cross(Vector3.UP).normalized()
		if side.length_squared()<0.5:
			side=axis.cross(Vector3.RIGHT).normalized()
		var up:=axis.cross(side).normalized()
		for j in sides:
			var u:=float(j)*TAU/sides
			var v:=float(j+1)*TAU/sides
			var n0:=side*cos(u)+up*sin(u)
			var n1:=side*cos(v)+up*sin(v)
			var pts: Array[Vector3]=[a+n0*float(radii[i]),b+n0*float(radii[i+1]),b+n1*float(radii[i+1]),a+n1*float(radii[i])]
			var ns: Array[Vector3]=[n0,n0,n1,n1]
			for index in [0,1,2,0,2,3]:
				s.set_normal(ns[index])
				s.set_color(c)
				s.add_vertex(pts[index])

static func _oval(s:SurfaceTool,centre:Vector3,radius:Vector3,c:Color,sides:int=10,rows:int=6)->void:
	for j in rows:
		for i in sides:
			for coord in [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i+1,j)]:
				var lat:=PI*float(coord.y)/rows
				var lon:=TAU*float(coord.x)/sides
				var n:=Vector3(sin(lat)*cos(lon),cos(lat),sin(lat)*sin(lon))
				var p:=centre+n*radius
				var shade:=c.lerp(c.lightened(0.16),smoothstep(-0.3,0.9,n.y))
				s.set_normal((n/radius).normalized())
				s.set_color(shade)
				s.add_vertex(p)
