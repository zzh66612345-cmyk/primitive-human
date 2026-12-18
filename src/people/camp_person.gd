extends RefCounted
## Rig the approved textured GLBs without replacing adult geometry or materials.
## The youth and elder are first-pass derivatives; their dimensions and silhouettes
## are age-specific. All vertex positions use the original model's coordinate space.
const MALE := "res://assets/people/valley_adult_male.glb"
const FEMALE := "res://assets/people/valley_adult_female.glb"
const HEIGHTS := {"male":{"youth":1.35,"adult":1.75,"elder":1.66},
	"female":{"youth":1.28,"adult":1.62,"elder":1.54}}
const BONES := ["pelvis","spine","chest","neck","head",
	"thigh_L","shin_L","foot_L","upper_arm_L","forearm_L","hand_L",
	"thigh_R","shin_R","foot_R","upper_arm_R","forearm_R","hand_R"]
static var _variants: Dictionary = {}

static func _shape(p:Vector3,stage:String)->Vector3:
	var q:=p
	if stage=="youth":
		# Keep the head proportionally larger and the chest/hips narrower.
		var head:=smoothstep(0.76,0.90,p.y)
		q.x*=lerpf(0.86,1.09,head)
		q.z*=lerpf(0.90,1.06,head)
		q.y=lerpf(0.95*p.y,p.y,smoothstep(0.76,1.0,p.y))
	elif stage=="elder":
		q.x*=lerpf(0.99,0.92,smoothstep(0.48,0.80,p.y))
		q.z+=0.100*smoothstep(0.48,0.98,p.y)
		q.y-=0.013*smoothstep(0.52,0.88,p.y)
	return q

static func _joint_positions(sex:String)->Array[Vector3]:
	var female:=sex=="female"
	var shoulder:=0.107 if female else 0.116
	var arm_x:=0.133 if female else 0.141
	var wrist_x:=0.151 if female else 0.158
	var hip:=0.065
	var z:=0.009 if female else 0.0
	var points:Array[Vector3]=[
		Vector3(0,0.505,0.018+z), Vector3(0,0.595,0.012+z),
		Vector3(0,0.713,0.006+z), Vector3(0,0.844,0.024+z),
		Vector3(0,0.899,0.037+z)]
	for side:float in [-1.0,1.0]:
		points.append_array([
			Vector3(side*hip,0.505,0.015+z),
			Vector3(side*0.067,0.277,0.013+z),
			Vector3(side*0.069,0.047,0.020+z),
			Vector3(side*shoulder,0.789,0.008+z),
			Vector3(side*arm_x,0.657,0.005+z),
			Vector3(side*wrist_x,0.549,0.048+z)])
	return points

static func _skeleton(body:MeshInstance3D,positions:Array[Vector3])->Skeleton3D:
	var ske:=Skeleton3D.new()
	ske.name="CampSkeleton"
	body.add_child(ske)
	var parents:=[-1,0,1,2,3,0,5,6,2,8,9,0,11,12,2,14,15]
	for i in BONES.size():
		ske.add_bone(BONES[i])
		ske.set_bone_parent(i,parents[i])
		var rest:Vector3=positions[i]-(positions[parents[i]] if parents[i]>=0 else Vector3.ZERO)
		ske.set_bone_rest(i,Transform3D(Basis.IDENTITY,rest))
	ske.reset_bone_poses()
	return ske

static func _blend_pair(a:int,b:int,t:float)->Vector4:
	return Vector4(a,b,1.0-t,t)

static func _weights(p:Vector3,surface:int,sex:String)->Vector4:
	var x:=absf(p.x)
	var left:=p.x<0.0
	var thigh:=5 if left else 11
	var arm:=8 if left else 14
	# Eyes and hair on the head stay attached to one rigid joint.
	if p.y>=0.855:
		return _blend_pair(3,4,smoothstep(0.855,0.886,p.y))
	# Hands and arms are distinctly lateral in the approved relaxed A pose.
	var shoulder:=0.107 if sex=="female" else 0.116
	if surface==0 and p.y>0.435 and p.y<0.835 and x>lerpf(0.117,shoulder+0.004,smoothstep(0.66,0.79,p.y)):
		if p.y<0.575:
			return _blend_pair(arm+1,arm+2,1.0-smoothstep(0.537,0.578,p.y))
		if p.y<0.695:
			return _blend_pair(arm,arm+1,1.0-smoothstep(0.625,0.690,p.y))
		return _blend_pair(2,arm,1.0-smoothstep(0.775,0.827,p.y))
	if p.y<0.495:
		if p.y<0.102:
			return _blend_pair(thigh+1,thigh+2,1.0-smoothstep(0.040,0.098,p.y))
		if p.y<0.355:
			return _blend_pair(thigh,thigh+1,1.0-smoothstep(0.240,0.315,p.y))
		# Hide skirts and upper thighs follow the hips and the nearest thigh.
		return _blend_pair(0,thigh,1.0-smoothstep(0.39,0.495,p.y))
	if p.y>=0.765:
		return _blend_pair(2,3,smoothstep(0.787,0.854,p.y))
	if p.y>=0.60:
		return _blend_pair(1,2,smoothstep(0.61,0.73,p.y))
	return _blend_pair(0,1,smoothstep(0.51,0.61,p.y))

static func _source(sex:String)->Mesh:
	var packed:=load(MALE if sex=="male" else FEMALE) as PackedScene
	if packed==null:
		return null
	var node:=packed.instantiate()
	var mesh_node:=node as MeshInstance3D
	if mesh_node==null:
		var children:=node.find_children("*","MeshInstance3D",true,false)
		if children.size()==1:
			mesh_node=children[0] as MeshInstance3D
	var original:Mesh=mesh_node.mesh if mesh_node!=null else null
	node.free()
	return original

static func _source_lods(raw:Variant,surface:int)->Dictionary:
	# ArrayMesh serializes original imported LOD index buffers as pairs of
	# distance and packed index bytes. Keep those buffers with the skinned
	# vertices so distant adults do not lose the original mobile optimisation.
	var result:Dictionary={}
	if not raw is Array or surface>=raw.size():
		return result
	var record:Dictionary=raw[surface]
	var lods:Variant=record.get("lods",[])
	if not lods is Array:
		return result
	var width:=2 if int(record.get("vertex_count",0))<65536 else 4
	for i in range(0,lods.size()-1,2):
		if not lods[i+1] is PackedByteArray:
			continue
		var data:PackedByteArray=lods[i+1]
		if data.size()%width!=0:
			continue
		var indices:=PackedInt32Array()
		indices.resize(data.size()/width)
		for j in indices.size():
			indices[j]=data.decode_u16(j*width) if width==2 else data.decode_u32(j*width)
		result[float(lods[i])]=indices
	return result

static func _add_surface(out:ArrayMesh,arrays:Array,material:Material,lods:Dictionary={})->void:
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and arrays[Mesh.ARRAY_INDEX].is_empty():
		return
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods)
	out.surface_set_material(out.get_surface_count()-1,material)

static func _make_variant(original:Mesh,sex:String,stage:String)->Dictionary:
	var key:=sex+"/"+stage
	if _variants.has(key):
		return _variants[key]
	var bounds:=original.get_aabb()
	var h:=bounds.size.y
	var origin:=Vector3(0,bounds.position.y,0)
	var positions:Array[Vector3]=[]
	for p in _joint_positions(sex):
		positions.append(_shape(p,stage)*h+origin)
	var out:=ArrayMesh.new()
	var soles:Dictionary={}
	var original_surfaces:Variant=original.get("_surfaces")
	for surface:int in original.get_surface_count():
		var arrays:Array=original.surface_get_arrays(surface)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var source_vertices:=vertices.duplicate()
		var bones:=PackedInt32Array()
		var weights:=PackedFloat32Array()
		bones.resize(vertices.size()*4)
		weights.resize(vertices.size()*4)
		for i in vertices.size():
			var p:Vector3=(source_vertices[i]-origin)/h
			var w:=_weights(p,surface,sex)
			bones[i*4]=int(w.x)
			bones[i*4+1]=int(w.y)
			weights[i*4]=w.z
			weights[i*4+1]=w.w
			if surface==2 and p.y>0.29 and p.y<0.495 and absf(p.x)<0.060:
				var leg:=1.0-smoothstep(0.39,0.495,p.y)
				var right:=smoothstep(-0.060,0.060,p.x)
				bones[i*4]=0
				bones[i*4+1]=5
				bones[i*4+2]=11
				weights[i*4]=1.0-leg
				weights[i*4+1]=leg*(1.0-right)
				weights[i*4+2]=leg*right
			if stage!="adult":
				vertices[i]=_shape(p,stage)*h+origin
			if surface==0 and p.y<0.075:
				# Lowest real sole vertices in small X/Z bins. Only a few dozen
				# samples are needed to ground the rig in each animation frame.
				var bin:=Vector2i(floori(p.x*42.0),floori(p.z*35.0))
				if not soles.has(bin) or vertices[i].y<float(soles[bin].p.y):
					soles[bin]={"p":vertices[i],"w":w}
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_BONES]=bones
		arrays[Mesh.ARRAY_WEIGHTS]=weights
		var mat:Material=original.surface_get_material(surface)
		# Separate only the head hair from the fur garment on age derivatives.
		# The adult's five surfaces, textures and vertices are left untouched.
		if stage!="adult" and surface==3 and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
			var old_indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			var garment:=PackedInt32Array()
			var hair:=PackedInt32Array()
			for j in range(0,old_indices.size(),3):
				var a:=old_indices[j]
				var b:=old_indices[j+1]
				var c:=old_indices[j+2]
				var p:Vector3=((source_vertices[a]+source_vertices[b]+source_vertices[c])/3.0-origin)/h
				var beard:=sex=="male" and p.y>0.804 and p.y<0.898 and absf(p.x)<0.067 and p.z>0.045
				if stage=="youth" and beard:
					continue
				if p.y>0.835 or beard:
					hair.append_array(PackedInt32Array([a,b,c]))
				else:
					garment.append_array(PackedInt32Array([a,b,c]))
			arrays[Mesh.ARRAY_INDEX]=garment
			_add_surface(out,arrays,mat)
			arrays=arrays.duplicate()
			arrays[Mesh.ARRAY_INDEX]=hair
			var hair_mat:=mat
			if stage=="elder" and mat is StandardMaterial3D:
				var grey:=mat.duplicate() as StandardMaterial3D
				grey.albedo_texture=null
				grey.albedo_color=Color(0.92,0.90,0.86)
				grey.resource_name=sex+" elder silver hair"
				if arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
					var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR].duplicate()
					for i in colors.size():
						var c:Color=colors[i]
						var natural:=0.2126*c.r+0.7152*c.g+0.0722*c.b
						var value:=clampf(0.54+natural*1.55,0.53,0.99)
						colors[i]=Color(value,value,value,c.a)
					arrays[Mesh.ARRAY_COLOR]=colors
				else:
					grey.vertex_color_use_as_albedo=false
				hair_mat=grey
			_add_surface(out,arrays,hair_mat)
		else:
			_add_surface(out,arrays,mat,_source_lods(original_surfaces,surface))
	var result:={"mesh":out,"positions":positions,"soles":soles.values(),"sole_y":out.get_aabb().position.y}
	_variants[key]=result
	return result

static func attach(body:MeshInstance3D,sex:String,stage:String)->Skeleton3D:
	var data:=_make_variant(body.mesh,sex,stage)
	body.mesh=data.mesh
	body.scale=Vector3.ONE*(float(HEIGHTS[sex][stage])/body.mesh.get_aabb().size.y)
	var ske:=_skeleton(body,data.positions)
	body.skeleton=NodePath("CampSkeleton")
	body.skin=ske.create_skin_from_rest_transforms()
	ske.set_meta("soles",data.soles)
	ske.set_meta("sole_y",data.sole_y)
	# Account for the legs/arms reaching outside their rest-pose bounds.
	body.extra_cull_margin=0.65
	return ske

static func create(sex:String,stage:String)->MeshInstance3D:
	var original:=_source(sex)
	if original==null:
		return null
	var body:=MeshInstance3D.new()
	body.name=sex.capitalize()+stage.capitalize()
	body.mesh=original
	body.lod_bias=0.62
	attach(body,sex,stage)
	return body

static func clear_cache()->void:
	_variants.clear()

static func stride_length(stage:String)->float:
	return 0.78 if stage=="elder" else (0.92 if stage=="youth" else 1.10)

## Two-bone sagittal leg solve: the stance foot travels backwards at ground
## height, and the swing foot follows an arcing forward trajectory.
static func _leg(ske:Skeleton3D,o:int,phase:float,walk:float,stage:String)->Vector3:
	var t:=fposmod(phase,TAU)/TAU
	const CONTACT:=0.61
	var upper:=ske.get_bone_rest(o+1).origin.length()
	var lower:=ske.get_bone_rest(o+2).origin.length()
	var h:=upper+lower
	var step:=h*(0.57 if stage=="elder" else (0.65 if stage=="youth" else 0.73))
	var lift:=0.0
	var forward:=0.0
	var ankle:=0.0
	if t<CONTACT:
		forward=lerpf(step*0.5,-step*0.5,t/CONTACT)
		ankle=lerpf(0.15,-0.12,t/CONTACT)
	else:
		var swing:float=(t-CONTACT)/(1.0-CONTACT)
		forward=lerpf(-step*0.5,step*0.5,smoothstep(0.0,1.0,swing))
		lift=sin(PI*swing)*h*(0.13 if stage=="elder" else 0.21)
		ankle=0.16*sin(PI*swing)
	var z:=forward*walk
	var y:float=-h*(1.0-0.055*walk)+lift*walk
	var distance:=clampf(Vector2(z,y).length(),absf(upper-lower)+0.0001,h-0.0001)
	var knee:=acos(clampf((distance*distance-upper*upper-lower*lower)/(2.0*upper*lower),-1.0,1.0))
	var hip:=atan2(-z,-y)-atan2(lower*sin(knee),upper+lower*cos(knee))
	return Vector3(rad_to_deg(hip)*walk,rad_to_deg(knee)*walk,rad_to_deg(ankle-hip-knee)*walk)

static func pose(ske:Skeleton3D,phase:float,walk:float,sit:float,stage:String,clock:float,bend:=0.0,carry:=0.0)->void:
	var w:=smoothstep(0.0,1.0,walk)
	var seated:=smoothstep(0.0,1.0,sit)
	var reach:=smoothstep(0.0,1.0,bend)
	var holding:=smoothstep(0.0,1.0,carry)
	var wave:=sin(phase)
	var still:=1.0-w
	var elder:=1.0 if stage=="elder" else 0.0
	var breath:=sin(clock*1.6)*0.75
	var spine:=3.2*w+4.0*elder+27.0*reach+7.0*seated
	var angles:={0:Vector3(0.0,-3.5*wave*w,2.0*cos(phase)*w),
		1:Vector3(spine,3.2*wave*w,-2.0*cos(phase)*w),
		2:Vector3(breath+12.0*reach+5.0*seated,-6.0*wave*w,0),
		3:Vector3(-4.0*elder-10.0*reach,0,0),
		4:Vector3(-2.0*seated-10.0*reach,still*4.5*sin(clock*0.48),1.4*sin(clock*0.72)*still)}
	for side_i in 2:
		var side:float=-1.0 if side_i==0 else 1.0
		var o:=5+side_i*6
		var swing:=sin(phase+PI*float(side_i))
		var leg:=_leg(ske,o,phase+PI*float(side_i),w,stage)
		angles[o]=Vector3(lerpf(lerpf(leg.x,-49.0,reach),-78.0,seated),0,side*1.8*w)
		angles[o+1]=Vector3(lerpf(lerpf(leg.y,82.0,reach),95.0,seated),0,0)
		angles[o+2]=Vector3(lerpf(lerpf(leg.z,-33.0,reach),-17.0,seated),0,0)
		# Arm swing opposes the legs, with soft elbow flex and wrist follow-through.
		var shoulder:=lerpf(-21.0*swing*w,-29.0,seated)
		var elbow:=lerpf(-7.0-15.0*maxf(0.0,swing)*w,-39.0,seated)
		if side_i==1:
			shoulder=lerpf(shoulder,-22.0,holding)
			elbow=lerpf(elbow,-78.0,holding)
			shoulder=lerpf(shoulder,-35.0,reach)
			elbow=lerpf(elbow,-8.0,reach)
		else:
			shoulder=lerpf(shoulder,-12.0,reach)
			elbow=lerpf(elbow,-17.0,reach)
		angles[o+3]=Vector3(shoulder,side*3.0*w,side*(2.0+1.1*cos(phase)*w))
		angles[o+4]=Vector3(elbow,0,side*2.0)
		angles[o+5]=Vector3(-5.0*swing*w-10.0*holding,0,side*2.0*holding)
	for i in BONES.size():
		var a:Vector3=angles.get(i,Vector3.ZERO)
		ske.set_bone_pose_rotation(i,Quaternion.from_euler(a*PI/180.0))
	var rest:=ske.get_bone_rest(0).origin
	var pelvis:=rest+Vector3.UP*(rest.y*(-0.37*seated-0.42*reach-0.025*w+0.019*w*(1.0-cos(phase*2.0))))
	ske.set_bone_pose_position(0,pelvis)
	if maxf(maxf(walk,sit),bend)>0.001:
		# Compute the lowest sole in the current pose, rather than grounding
		# the standing AABB while the legs are bent. Prevents floating/sinking.
		ske.force_update_all_bone_transforms()
		var foot_transforms:Dictionary={}
		for j in [6,7,12,13]:
			foot_transforms[j]=ske.get_bone_global_pose(j)*ske.get_bone_global_rest(j).affine_inverse()
		var low:=INF
		for sample in ske.get_meta("soles",[]):
			var weight:Vector4=sample.w
			var p:Vector3=sample.p
			var posed:Vector3=(foot_transforms[int(weight.x)]*p)*weight.z+(foot_transforms[int(weight.y)]*p)*weight.w
			low=minf(low,posed.y)
		if low<INF:
			pelvis.y+=clampf(float(ske.get_meta("sole_y",0.0))-low,-rest.y*0.25,rest.y*0.25)
			ske.set_bone_pose_position(0,pelvis)
