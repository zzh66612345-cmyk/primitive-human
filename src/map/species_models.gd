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
			_torso(s,[Vector4(-1.04,1.23,0.02,0.035),Vector4(-0.89,1.23,0.29,0.30),Vector4(-0.60,1.26,0.41,0.43),Vector4(-0.12,1.28,0.43,0.48),Vector4(0.34,1.36,0.45,0.47),Vector4(0.59,1.39,0.48,0.47),Vector4(0.84,1.39,0.30,0.33),Vector4(1.03,1.43,0.16,0.19)],fur)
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
			_torso(s,[Vector4(-0.60,0.64,0.02,0.02),Vector4(-0.48,0.64,0.20,0.22),Vector4(-0.22,0.64,0.28,0.30),Vector4(0.12,0.67,0.26,0.29),Vector4(0.35,0.72,0.24,0.27),Vector4(0.58,0.78,0.10,0.13)],fur)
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
			_torso(s,[Vector4(-0.68,0.59,0.02,0.03),Vector4(-0.53,0.59,0.21,0.23),Vector4(-0.25,0.59,0.29,0.31),Vector4(0.10,0.64,0.31,0.34),Vector4(0.38,0.69,0.32,0.34),Vector4(0.68,0.58,0.15,0.19)],fur)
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
	# Store the coat and gait channel in mesh UVs as well as vertex colour.
	# Compatibility MultiMesh colour modulation must not erase the coat.
	var original:=s.commit()
	var arrays:=original.surface_get_arrays(0)
	var colours:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var rg:=PackedVector2Array()
	var ba:=PackedVector2Array()
	for colour in colours:
		rg.append(Vector2(colour.r,colour.g))
		ba.append(Vector2(colour.b,colour.a))
	arrays[Mesh.ARRAY_TEX_UV]=rg
	arrays[Mesh.ARRAY_TEX_UV2]=ba
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result

static func _canid(s: SurfaceTool,wolf: bool,k: float,fur: Color)->void:
	var shape:Array[Vector4]=[Vector4(-0.47,0.60,0.04,0.06),Vector4(-0.35,0.60,0.15,0.18),Vector4(-0.10,0.62,0.14,0.18),Vector4(0.12,0.65,0.18,0.22),Vector4(0.30,0.67,0.20,0.24),Vector4(0.49,0.72,0.105,0.13)]
	for i in shape.size():
		shape[i]*=k
	_torso(s,shape,fur)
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
	# Alpha stores a gait group only; the animal shader renders opaque.
	var leg_colour:=c
	leg_colour.a=0.20 if x*z>0.0 else 0.40
	var lower:=c.darkened(0.08)
	lower.a=leg_colour.a
	var toes:=Color("#39342e") if hoof else c.darkened(0.2)
	toes.a=leg_colour.a
	_limb(s,top,knee,thigh,foot*0.72,leg_colour)
	_limb(s,knee,bottom,foot*0.72,foot*0.52,lower)
	_oval(s,Vector3(x,foot*0.52,z+foot*0.20),Vector3(foot*0.69,foot*0.52,foot),toes,6,4)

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


## Original metric plant models, species-specific heads, awns and leaf forms.
static func plant(kind:String,phase:int)->ArrayMesh:
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng:=RandomNumberGenerator.new()
	rng.seed=8191+["wheat","barley","berries","strawberry"].find(kind)*213
	var green:=Color("#75864b")
	var dry:=Color("#a29160")
	var hue:=green if phase==0 else Color("#89964e") if phase==1 else dry
	if kind in ["wheat","barley"]:
		var barley:=kind=="barley"
		for i in 9:
			var base:=Vector3(rng.randf_range(-0.20,0.20),0.0,rng.randf_range(-0.20,0.20))
			var h:float=[0.38,0.86,0.70,0.13][phase]*rng.randf_range(0.77,1.12)
			var bend:=Vector3(rng.randf_range(-0.07,0.07),0,rng.randf_range(-0.07,0.07))
			var tip:=base+Vector3.UP*h+bend
			_tube(s,[base,base.lerp(tip,0.55),tip],[0.006,0.004,0.002],hue,4)
			if phase==3:
				continue
			for j in 3:
				var angle:=float(i)*2.399963+j*2.1
				var direction:=Vector3(cos(angle),0,sin(angle))
				var p:=base.lerp(tip,0.18+0.19*j)
				_leaf(s,p,p+direction*h*0.27+Vector3.UP*h*0.18,0.016 if barley else 0.022,hue)
			if phase==0:
				continue
			var head_colour:=Color("#b7a36a") if phase==1 else Color("#927b4b")
			for j in (8 if barley else 6):
				var level:=float(j)/7.0
				var p:=tip+Vector3.UP*level*0.13
				for sign_f:float in [-1.0,1.0]:
					var angle:=float(j)*1.15+float(i)
					var radial:=Vector3(cos(angle),0,sin(angle))*sign_f
					var grain:=p+radial*0.014
					_oval(s,grain,Vector3(0.013,0.024,0.013),head_colour,4,3)
					if barley:
						_leaf(s,grain,grain+radial*0.045+Vector3.UP*0.12,0.0025,dry)
	elif kind=="strawberry":
		for i in 6:
			var angle:=float(i)*TAU/6.0
			var radial:=Vector3(cos(angle),0,sin(angle))
			var top:=radial*0.10+Vector3.UP*(0.095 if phase==3 else 0.16)
			_tube(s,[Vector3.ZERO,top],[0.003,0.002],hue,4)
			for j in 3:
				var a:=angle+(j-1)*0.8
				var along:=Vector3(cos(a),0.16,sin(a))
				_leaf(s,top,top+along*0.095,0.032,hue)
			if phase==1 and i%2==0:
				var fruit:=top+radial*0.055+Vector3.DOWN*0.035
				_oval(s,fruit,Vector3(0.022,0.031,0.022),Color("#b84532"),7,5)
			elif phase==0 and i%2==0:
				_blossom(s,top+Vector3.UP*0.02,0.018)
	else:
		for i in 9:
			var angle:=i*2.399963
			var radial:=Vector3(cos(angle),0,sin(angle))
			var tip:=radial*rng.randf_range(0.28,0.54)+Vector3.UP*rng.randf_range(0.52,0.96)
			_tube(s,[Vector3.ZERO,tip*0.58,tip],[0.022,0.011,0.003],Color("#635444"),5)
			if phase==3:
				continue
			for j in 6:
				var a:=angle+float(j)*2.399963
				var start:=tip*(0.4+0.10*j)
				var end:=start+Vector3(cos(a),0.28,sin(a))*0.17
				_leaf(s,start,end,0.048,hue)
				if phase in [1,2] and j%2==0:
					for k in 3:
						var p:=start.lerp(end,0.6)+Vector3(float(k-1)*0.024,-0.04,0.0)
						_oval(s,p,Vector3.ONE*0.018,Color("#4b426f"),5,3)
	return s.commit()

static func _leaf(s:SurfaceTool,a:Vector3,b:Vector3,width:float,c:Color)->void:
	var axis:Vector3=(b-a).normalized()
	var side:=axis.cross(Vector3.UP).normalized()
	if side.length_squared()<0.1:
		side=Vector3.RIGHT
	var mid:=a.lerp(b,0.49)
	var ridge:=mid+Vector3.UP*width*0.18
	var l:=mid+side*width
	var r:=mid-side*width
	Nature._tri(s,a,l,ridge,c)
	Nature._tri(s,l,b,ridge,c)
	Nature._tri(s,a,ridge,r,c.darkened(0.08))
	Nature._tri(s,ridge,b,r,c.darkened(0.08))

static func _blossom(s:SurfaceTool,p:Vector3,radius:float)->void:
	for i in 5:
		var a:=float(i)*TAU/5.0
		var offset:=Vector3(cos(a),0,sin(a))*radius
		_oval(s,p+offset,Vector3(radius,0.004,radius),Color("#f1e5d5"),5,3)
	_oval(s,p+Vector3.UP*0.003,Vector3.ONE*radius*0.55,Color("#cfb55e"),5,3)

## A continuous anatomical torso: no intersecting spherical shoulder and rump
## seams. Ring radii and spine height are specific to each animal.
static func _torso(s: SurfaceTool, profile: Array, c: Color)->void:
	const sides:=14
	for i in range(profile.size()-1):
		for j in sides:
			for coord in [Vector2i(i,j),Vector2i(i+1,j),Vector2i(i+1,j+1),Vector2i(i,j),Vector2i(i+1,j+1),Vector2i(i,j+1)]:
				var row:Vector4=profile[coord.x]
				var a:=TAU*float(coord.y)/sides
				var p:=Vector3(cos(a)*row.z,row.y+sin(a)*row.w,row.x)
				var before:Vector4=profile[maxi(0,coord.x-1)]
				var after:Vector4=profile[mini(profile.size()-1,coord.x+1)]
				var dz:=maxf(0.01,after.x-before.x)
				var slope:=((after.z-before.z)*cos(a)*cos(a)+(after.w-before.w)*sin(a)*sin(a)+(after.y-before.y)*sin(a))/dz
				var n:=Vector3(cos(a)/maxf(row.z,0.02),sin(a)/maxf(row.w,0.02),-slope/maxf(row.z,row.w)).normalized()
				var belly:=smoothstep(-0.9,-0.1,sin(a))
				var spine:=smoothstep(0.55,1.0,sin(a))
				var tone:=c.lightened((1.0-belly)*0.11).darkened(spine*0.13)
				s.set_color(tone)
				s.set_normal(n)
				s.add_vertex(p)
