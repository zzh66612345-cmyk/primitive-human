extends RefCounted
## Experimental rig: preserve source geometry, UV, material and natural proportions.
## Automatic anatomical weights require visual review before gameplay use.
const Natural = preload("res://src/people/human_model_natural.gd")

static func _joint(p:Vector3,h:float,old:bool)->Vector3:
	if old:
		p.z+=0.24*pow(maxf(0.0,p.y-0.50),2.0)
	return p*h

static func _bone(s:Skeleton3D,n:String,parent:int,p:Vector3,positions:Array[Vector3])->int:
	var i:=s.get_bone_count()
	s.add_bone(n)
	s.set_bone_parent(i,parent)
	s.set_bone_rest(i,Transform3D(Basis.IDENTITY,p-(positions[parent] if parent>=0 else Vector3.ZERO)))
	positions.append(p)
	return i

static func build(sex:String,stage:String)->Node3D:
	var mesh_node:MeshInstance3D=Natural.build(sex,stage)
	var root:=Node3D.new()
	root.name=sex+"_"+stage+"_rig"
	var s:=Skeleton3D.new()
	s.name="Skeleton3D"
	root.add_child(s)
	var age:int=Natural.STAGES.find(stage)
	var h:float=Natural.HEIGHTS[sex][age]
	var child:=age==0
	var old:=age==2
	var female:=sex=="female"
	var hip:=0.095 if child else (0.110 if female else 0.105)
	var shoulder:=0.109 if child else (0.113 if female else 0.127)
	if old:
		shoulder*=0.94
	var sy:=0.768 if child else 0.803
	var hy:=0.49 if child else 0.51
	var ny:=0.823 if child else 0.843
	var lean:=0.017 if old else 0.0
	var positions:Array[Vector3]=[]
	var pelvis:=_bone(s,"pelvis",-1,_joint(Vector3(0,hy,0),h,old),positions)
	var spine:=_bone(s,"spine",pelvis,_joint(Vector3(0,0.60,0),h,old),positions)
	var chest:=_bone(s,"chest",spine,_joint(Vector3(0,0.70,lean),h,old),positions)
	var neck:=_bone(s,"neck",chest,_joint(Vector3(0,ny-0.013,lean),h,old),positions)
	_bone(s,"head",neck,_joint(Vector3(0,0.86,lean),h,old),positions)
	for side:float in [-1.0,1.0]:
		var suffix:="L" if side<0 else "R"
		var x:=side*hip*0.48
		var upper:=_bone(s,"thigh_"+suffix,pelvis,_joint(Vector3(x,hy+0.018,0),h,old),positions)
		var shin:=_bone(s,"shin_"+suffix,upper,_joint(Vector3(x*1.03,0.265,0.024 if old else 0.012),h,old),positions)
		_bone(s,"foot_"+suffix,shin,_joint(Vector3(x*1.07,0.040,-0.004),h,old),positions)
		var arm:=_bone(s,"upper_arm_"+suffix,chest,_joint(Vector3(side*(shoulder-0.010),sy-0.030,lean),h,old),positions)
		var fore:=_bone(s,"forearm_"+suffix,arm,_joint(Vector3(side*(shoulder+0.022),sy-0.145,lean+0.015),h,old),positions)
		_bone(s,"hand_"+suffix,fore,_joint(Vector3(side*(shoulder+0.029),sy-0.263,lean+(0.045 if old else 0.028)),h,old),positions)
	s.reset_bone_poses()
	var original:Mesh=mesh_node.mesh
	var arrays:Array=original.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var bones:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	bones.resize(vertices.size()*4)
	weights.resize(vertices.size()*4)
	for i in vertices.size():
		var p:=vertices[i]/h
		var side:="L" if p.x<0.0 else "R"
		var a:=pelvis
		var b:=spine
		var t:=0.0
		if p.y>=0.82:
			a=neck
			b=s.find_bone("head")
			t=smoothstep(0.82,0.86,p.y)
		elif p.y>=0.70:
			a=chest
			b=neck
			t=smoothstep(0.76,0.82,p.y)
		elif p.y>=0.58:
			a=spine
			b=chest
			t=smoothstep(0.61,0.70,p.y)
		else:
			t=smoothstep(0.51,0.60,p.y)
		# Outer arm envelope; the torso and garment remain on the axial chain.
		if p.y<sy+0.005 and p.y>sy-0.34 and absf(p.x)>shoulder+0.005:
			var elbow_y:=sy-0.145
			var wrist_y:=sy-0.263
			if p.y<wrist_y+0.035:
				a=s.find_bone("forearm_"+side)
				b=s.find_bone("hand_"+side)
				t=1.0-smoothstep(wrist_y-0.015,wrist_y+0.035,p.y)
			else:
				a=s.find_bone("upper_arm_"+side)
				b=s.find_bone("forearm_"+side)
				t=1.0-smoothstep(elbow_y-0.035,elbow_y+0.035,p.y)
		elif p.y<0.48:
			if p.y<0.10:
				a=s.find_bone("shin_"+side)
				b=s.find_bone("foot_"+side)
				t=1.0-smoothstep(0.035,0.085,p.y)
			elif p.y<0.35:
				a=s.find_bone("thigh_"+side)
				b=s.find_bone("shin_"+side)
				t=1.0-smoothstep(0.23,0.30,p.y)
			else:
				a=pelvis
				b=s.find_bone("thigh_"+side)
				t=1.0-smoothstep(0.41,0.48,p.y)
		bones[i*4]=a
		bones[i*4+1]=b
		weights[i*4]=1.0-t
		weights[i*4+1]=t
	arrays[Mesh.ARRAY_BONES]=bones
	arrays[Mesh.ARRAY_WEIGHTS]=weights
	var weighted:=ArrayMesh.new()
	weighted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	weighted.surface_set_material(0,original.surface_get_material(0))
	mesh_node.mesh=weighted
	mesh_node.name="Body"
	root.add_child(mesh_node)
	mesh_node.skeleton=NodePath("../Skeleton3D")
	mesh_node.skin=s.create_skin_from_rest_transforms()
	return root
