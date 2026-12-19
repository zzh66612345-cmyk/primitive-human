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
	"thigh_R","shin_R","foot_R","upper_arm_R","forearm_R","hand_R",
	"skirt_front_L","skirt_back_L","skirt_front_R","skirt_back_R","fingers_L","fingers_R",
	"finger_0_L","finger_0_tip_L","finger_1_L","finger_1_tip_L","finger_2_L","finger_2_tip_L","thumb_L","thumb_tip_L",
	"finger_0_R","finger_0_tip_R","finger_1_R","finger_1_tip_R","finger_2_R","finger_2_tip_R","thumb_R","thumb_tip_R"]
# The supplied mesh has three long digit regions and a shorter thumb region.
# Finger positions below are measured from the actual adult surface, in
# normalized model coordinates. The youth and elder use the same shape transform.
const DIGIT_Z := {"male":[0.042,0.061,0.084,0.108],"female":[0.016,0.034,0.054,0.075]}
static var _variants: Dictionary = {}
static var _hair_masks: Dictionary = {}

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
			Vector3(side*(0.060 if female else 0.066),0.277,((0.022 if side<0 else 0.039) if female else (-0.002 if side<0 else 0.015))),
			Vector3(side*(0.062 if female else 0.067),0.047,((0.004 if side<0 else 0.047) if female else (-0.006 if side<0 else 0.037))),
			Vector3(side*shoulder,0.789,0.008+z),
			Vector3(side*arm_x,0.657,0.005+z),
			Vector3(side*wrist_x,0.549,0.048+z)])
	# Four independent cloth guides keep the hem around the legs rather than
	# pulling opposite sides of the skirt through the body.
	points.append_array([points[5],points[5],points[11],points[11]])
	points.append_array([Vector3(-wrist_x,0.505,0.061+z),Vector3(wrist_x,0.505,0.061+z)])
	for side:float in [-1.0,1.0]:
		for digit in 4:
			var thumb:=digit==3
			var x:float=(0.143 if female else 0.154) if thumb else (0.152 if female else 0.163)
			var zc:float=DIGIT_Z[sex][digit]
			points.append(Vector3(side*x,0.518 if thumb else 0.505,zc))
			points.append(Vector3(side*x,0.500 if thumb else 0.482,zc))
	return points

static func _skeleton(body:MeshInstance3D,positions:Array[Vector3])->Skeleton3D:
	var ske:=Skeleton3D.new()
	ske.name="CampSkeleton"
	body.add_child(ske)
	var parents:=[-1,0,1,2,3,0,5,6,2,8,9,0,11,12,2,14,15,0,0,0,0,10,16]
	for side in 2:
		for digit in 4:
			parents.append(10 if side==0 else 16)
			parents.append(23+side*8+digit*2)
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
	if p.y>=0.86 or surface==1:
		return _blend_pair(3,4,smoothstep(0.846,0.884,p.y))
	# Follow the actual relaxed A-pose silhouette. The inner fingers extend
	# farther medially than the wrist; a rectangular x cutoff mixed them
	# into the skirt/pelvis. The shoulder cape uses the same arm weights.
	var arm_edge:=lerpf(0.115 if sex=="female" else 0.122,0.095 if sex=="female" else 0.103,smoothstep(0.51,0.74,p.y))
	var arm_region:=p.y>0.423 and p.y<0.834 and x>arm_edge
	if (surface==0 or surface==3) and arm_region:
		if p.y<0.516 and surface==0:
			var digit:=0
			var best:=INF
			for i in 4:
				var d:float=absf(p.z-DIGIT_Z[sex][i])
				if d<best:
					best=d
					digit=i
			var proximal:=23+(0 if left else 8)+digit*2
			var joint_y:=0.500 if digit==3 else 0.482
			if p.y<joint_y+0.008:
				return _blend_pair(proximal,proximal+1,1.0-smoothstep(joint_y-0.008,joint_y+0.008,p.y))
			return _blend_pair(arm+2,proximal,1.0-smoothstep(0.496,0.516,p.y))
		if p.y<0.586:
			return _blend_pair(arm+1,arm+2,1.0-smoothstep(0.53,0.57,p.y))
		if p.y<0.704:
			return _blend_pair(arm,arm+1,1.0-smoothstep(0.625,0.688,p.y))
		return _blend_pair(2,arm,(1.0-smoothstep(0.763,0.827,p.y))*smoothstep(arm_edge,arm_edge+0.027,x))
	if p.y<0.505:
		if p.y<0.115:
			return _blend_pair(thigh+1,thigh+2,1.0-smoothstep(0.04,0.095,p.y))
		if p.y<0.355:
			return _blend_pair(thigh,thigh+1,1.0-smoothstep(0.247,0.311,p.y))
		return _blend_pair(0,thigh,1.0-smoothstep(0.44,0.54,p.y))
	if p.y>=0.765:
		return _blend_pair(2,3,smoothstep(0.787,0.854,p.y))
	if p.y>=0.60:
		return _blend_pair(1,2,smoothstep(0.61,0.73,p.y))
	return _blend_pair(0,1,smoothstep(0.51,0.61,p.y))

static func _skirt_weights(p:Vector3,sex:String)->Array:
	var drape:=1.0-smoothstep(0.405,0.56,p.y)
	var right:=smoothstep(-0.045,0.045,p.x)
	var centre:=0.020 if sex=="female" else 0.011
	var front:=smoothstep(centre-0.022,centre+0.022,p.z)
	var blend:Array=[Vector2(17,drape*(1.0-right)*front),Vector2(18,drape*(1.0-right)*(1.0-front)),Vector2(19,drape*right*front),Vector2(20,drape*right*(1.0-front)),Vector2(0,1.0-drape)]
	blend.sort_custom(func(a:Vector2,b:Vector2)->bool:return a.y>b.y)
	blend.resize(4)
	var total:=0.0
	for v:Vector2 in blend:total+=v.y
	for i in blend.size():blend[i].y/=maxf(total,0.0001)
	return blend

# Imported fur, beard and long hair share one material. Assign connected
# strands by their actual roots, not the height of each individual vertex:
# otherwise the lower ends are mistaken for elbow/cape geometry.
static func _root_of(parent:PackedInt32Array,i:int)->int:
	while parent[i]!=i:
		parent[i]=parent[parent[i]]
		i=parent[i]
	return i

static func _join(parent:PackedInt32Array,a:int,b:int)->void:
	var ra:=_root_of(parent,a)
	var rb:=_root_of(parent,b)
	if ra!=rb:parent[ra]=rb

static func _hair_mask(vertices:PackedVector3Array,indices:PackedInt32Array,origin:Vector3,h:float,sex:String)->PackedByteArray:
	if _hair_masks.has(sex):return _hair_masks[sex]
	var parent:=PackedInt32Array()
	parent.resize(vertices.size())
	var welded:Dictionary={}
	for i in vertices.size():
		parent[i]=i
		var key:=Vector3i(((vertices[i]-origin)/h*100000.0).round())
		if welded.has(key):_join(parent,i,int(welded[key]))
		else:welded[key]=i
	for i in range(0,indices.size(),3):
		_join(parent,indices[i],indices[i+1])
		_join(parent,indices[i],indices[i+2])
	var roots:Dictionary={}
	for i in vertices.size():
		var r:=_root_of(parent,i)
		var y:float=(vertices[i].y-origin.y)/h
		if y>=0.860:roots[r]=true
	var mask:=PackedByteArray()
	mask.resize(vertices.size())
	for i in vertices.size():
		mask[i]=1 if roots.has(_root_of(parent,i)) else 0
	_hair_masks[sex]=mask
	return mask

static func _fur_weights(p:Vector3,hair:bool,sex:String)->Vector4:
	if hair:
		# Keep roots and facial hair fixed to the skull. The lowest long
		# locks move partially with the shoulders rather than the elbows.
		if p.y>=0.835 or (p.y>0.80 and absf(p.x)<0.067 and p.z>0.045):
			return _blend_pair(3,4,1.0)
		return _blend_pair(2,4,smoothstep(0.69,0.835,p.y))
	var arm:=8 if p.x<0.0 else 14
	var edge:=0.098 if sex=="female" else 0.104
	return _blend_pair(2,arm,0.80*smoothstep(edge,edge+0.046,absf(p.x)))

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
		var hair_mask:=_hair_mask(source_vertices,arrays[Mesh.ARRAY_INDEX],origin,h,sex) if surface==3 else PackedByteArray()
		var bones:=PackedInt32Array()
		var weights:=PackedFloat32Array()
		bones.resize(vertices.size()*4)
		weights.resize(vertices.size()*4)
		for i in vertices.size():
			var p:Vector3=(source_vertices[i]-origin)/h
			var w:=_fur_weights(p,hair_mask[i]!=0,sex) if surface==3 else _weights(p,surface,sex)
			bones[i*4]=int(w.x)
			bones[i*4+1]=int(w.y)
			weights[i*4]=w.z
			weights[i*4+1]=w.w
			if (surface==2 or surface==4) and p.y>0.20 and p.y<0.56:
				var cloth:=_skirt_weights(p,sex)
				for k in 4:
					bones[i*4+k]=int(cloth[k].x)
					weights[i*4+k]=cloth[k].y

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
				if hair_mask[a]!=0 or hair_mask[b]!=0 or hair_mask[c]!=0 or beard:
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
	ske.set_meta("height",body.mesh.get_aabb().size.y)
	ske.set_meta("sex",sex)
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
	_hair_masks.clear()

static func stride_length(stage:String)->float:
	# One full cycle in metres (not an arbitrary animation speed).
	return 0.60 if stage=="elder" else (0.68 if stage=="youth" else 0.82)

const STANCE:=0.64

static func gait_target(phase:float,cycle_distance:float,height:float)->Vector2:
	var t:=fposmod(phase,TAU)/TAU
	var span:=cycle_distance*STANCE
	if t<STANCE:
		# In stance the foot moves backward at exactly the root speed.
		return Vector2(lerpf(span*0.5,-span*0.5,t/STANCE),0.0)
	var u:float=(t-STANCE)/(1.0-STANCE)
	return Vector2(lerpf(-span*0.5,span*0.5,smoothstep(0.0,1.0,u)),sin(PI*u)*height*0.055)

static func _leg(ske:Skeleton3D,o:int,phase:float,walk:float,stage:String)->Vector3:
	var upper_rest:=ske.get_bone_rest(o+1).origin
	var lower_rest:=ske.get_bone_rest(o+2).origin
	var upper:=Vector2(upper_rest.y,upper_rest.z).length()
	var lower:=Vector2(lower_rest.y,lower_rest.z).length()
	var h:=upper+lower
	var scale_f:float=(ske.get_parent() as Node3D).scale.x
	var target:=gait_target(phase,stride_length(stage)/maxf(scale_f,0.001),float(ske.get_meta("height")))
	var rest_y:=upper_rest.y+lower_rest.y
	var rest_z:=upper_rest.z+lower_rest.z
	var z:=rest_z+target.x*walk
	var y:=rest_y+target.y*walk+h*0.035*walk
	var distance:=clampf(Vector2(z,y).length(),absf(upper-lower)+0.0001,h-0.0001)
	var knee:=acos(clampf((distance*distance-upper*upper-lower*lower)/(2.0*upper*lower),-1.0,1.0))
	var hip:=atan2(-z,-y)-atan2(lower*sin(knee),upper+lower*cos(knee))
	var rest_hip:=atan2(-upper_rest.z,-upper_rest.y)
	var rest_knee:=atan2(-lower_rest.z,-lower_rest.y)-rest_hip
	var hip_rotation:=hip-rest_hip
	var knee_rotation:=knee-rest_knee
	return Vector3(rad_to_deg(hip_rotation),rad_to_deg(knee_rotation),-rad_to_deg(hip_rotation+knee_rotation)) if walk>0.005 else Vector3.ZERO

static func _aim(ske:Skeleton3D,bone:int,next:int,direction:Vector3)->void:
	var parent:=ske.get_bone_parent(bone)
	var basis:=ske.get_bone_global_pose(parent).basis.orthonormalized()
	var rest_dir:=ske.get_bone_rest(next).origin.normalized()
	var local_dir:Vector3=(basis.inverse()*direction.normalized()).normalized()
	ske.set_bone_pose_rotation(bone,Quaternion(rest_dir,local_dir))
	ske.force_update_all_bone_transforms()

static func grip_basis(side:int)->Basis:
	var sign_side:float=-1.0 if side==0 else 1.0
	return Basis(Vector3.UP,-sign_side*PI*0.5)*Basis(Vector3.BACK,sign_side*deg_to_rad(55.0))

static func palm_offset(ske:Skeleton3D)->Vector3:
	return Vector3(0,-float(ske.get_meta("height"))*0.037,float(ske.get_meta("height"))*0.008)

static func palm_world(ske:Skeleton3D,side:int)->Vector3:
	ske.force_update_all_bone_transforms()
	return ske.global_transform*(ske.get_bone_global_pose(10 if side==0 else 16)*palm_offset(ske))

static func reach_hand(ske:Skeleton3D,side:int,target_world:Vector3,amount:float)->float:
	if amount<=0.001:
		return palm_world(ske,side).distance_to(target_world)
	var arm:=8 if side==0 else 14
	var fore:=arm+1
	var hand:=arm+2
	var old_a:=ske.get_bone_pose_rotation(arm)
	var old_b:=ske.get_bone_pose_rotation(fore)
	var old_c:=ske.get_bone_pose_rotation(hand)
	ske.force_update_all_bone_transforms()
	var target:=ske.global_transform.affine_inverse()*target_world
	var shoulder:=ske.get_bone_global_pose(arm).origin
	var hand_basis:=grip_basis(side)
	var desired_wrist:=target-hand_basis*palm_offset(ske)
	var upper:=ske.get_bone_rest(fore).origin.length()
	var lower:=ske.get_bone_rest(hand).origin.length()
	var axis:Vector3=(desired_wrist-shoulder).normalized()
	if axis.length_squared()<0.001:axis=Vector3.DOWN
	var distance:=clampf(shoulder.distance_to(desired_wrist),absf(upper-lower)+0.002,upper+lower-0.002)
	var pole:=Vector3(-1.0 if side==0 else 1.0,-0.34,-0.27)
	pole-=axis*pole.dot(axis)
	if pole.length_squared()<0.000001:
		# A wrist target along the preferred elbow direction has no unique
		# bend plane. Pick a perpendicular reference to keep both arm
		# segments at their actual lengths through this alignment.
		var reference:=Vector3.UP if absf(axis.y)<0.9 else Vector3.RIGHT
		pole=reference-axis*reference.dot(axis)
	pole=pole.normalized()
	var along:float=(upper*upper-lower*lower+distance*distance)/(2.0*distance)
	var elbow:=shoulder+axis*along+pole*sqrt(maxf(0.0,upper*upper-along*along))
	_aim(ske,arm,fore,elbow-shoulder)
	var wrist:=shoulder+axis*distance
	_aim(ske,fore,hand,wrist-elbow)
	var parent_basis:=ske.get_bone_global_pose(fore).basis.orthonormalized()
	ske.set_bone_pose_rotation(hand,(parent_basis.inverse()*hand_basis).get_rotation_quaternion())
	ske.set_bone_pose_rotation(arm,old_a.slerp(ske.get_bone_pose_rotation(arm),amount))
	ske.set_bone_pose_rotation(fore,old_b.slerp(ske.get_bone_pose_rotation(fore),amount))
	ske.set_bone_pose_rotation(hand,old_c.slerp(ske.get_bone_pose_rotation(hand),amount))
	# The original mesh has three long digit regions and a thumb. Flex each
	# independently around two joints; thumb closes less than the fingers.
	for digit in 4:
		var sign_side:=1.0 if side==0 else -1.0
		var proximal:=23+side*8+digit*2
		var curl:float=[18.0,21.0,19.0,12.0][digit]
		ske.set_bone_pose_rotation(proximal,Quaternion(Vector3.BACK,deg_to_rad(sign_side*curl)*amount))
		ske.set_bone_pose_rotation(proximal+1,Quaternion(Vector3.BACK,deg_to_rad(sign_side*curl*0.75)*amount))
	return palm_world(ske,side).distance_to(target_world)

static func pose(ske:Skeleton3D,phase:float,walk:float,sit:float,stage:String,clock:float,bend:=0.0,carry:=0.0)->void:
	var w:=smoothstep(0.0,1.0,walk)
	var seated:=smoothstep(0.0,1.0,sit)
	var reach:=smoothstep(0.0,1.0,bend)
	var holding:=smoothstep(0.0,1.0,carry)
	var wave:=sin(phase)
	var still:=1.0-w
	var elder:=1.0 if stage=="elder" else 0.0
	var breath:=sin(clock*1.6)*0.75
	var spine:=2.0*w+3.5*elder+60.0*reach+7.0*seated
	var angles:={0:Vector3(0.0,-1.5*wave*w,0.6*cos(phase)*w),
		1:Vector3(spine,3.2*wave*w,-2.0*cos(phase)*w),
		2:Vector3(breath+30.0*reach+5.0*seated,-3.0*wave*w,0),
		3:Vector3(-4.0*elder-10.0*reach,0,0),
		4:Vector3(-2.0*seated-10.0*reach,still*4.5*sin(clock*0.48),1.4*sin(clock*0.72)*still)}
	for side_i in 2:
		var side:float=-1.0 if side_i==0 else 1.0
		var o:=5+side_i*6
		var swing:=sin(phase+PI*float(side_i))
		var leg:=_leg(ske,o,phase+PI*float(side_i),w,stage)
		angles[o]=Vector3(lerpf(lerpf(leg.x,-110.0,reach),-82.0,seated),0,side*0.45*w)
		angles[o+1]=Vector3(lerpf(lerpf(leg.y,143.0,reach),99.0,seated),0,0)
		angles[o+2]=Vector3(lerpf(lerpf(leg.z,-33.0,reach),-17.0,seated),0,0)
		# Arm swing opposes the legs, with soft elbow flex and wrist follow-through.
		var shoulder:=lerpf(-12.0*swing*w,-23.0,seated)
		var elbow:=lerpf(-4.0-10.0*maxf(0.0,swing)*w,-39.0,seated)
		if side_i==1:
			shoulder=lerpf(shoulder,-22.0,holding)
			elbow=lerpf(elbow,-78.0,holding)
			shoulder=lerpf(shoulder,-35.0,reach)
			elbow=lerpf(elbow,-8.0,reach)
		else:
			shoulder=lerpf(shoulder,-12.0,reach)
			elbow=lerpf(elbow,-17.0,reach)
		angles[o+3]=Vector3(shoulder,side*3.0*w,side*(4.5+1.1*cos(phase)*w))
		angles[o+4]=Vector3(elbow,0,side*2.0)
		angles[o+5]=Vector3(-5.0*swing*w-10.0*holding,0,side*2.0*holding)
	# A skirt is one continuous shell, not two pairs of trousers. Both front
	# guides follow the most forward thigh and both rear guides the rearward
	# envelope. In a deep squat the rear hangs from the pelvis, rather than
	# winding across the backs of the bent knees.
	var left_hip:Vector3=angles[5]
	var right_hip:Vector3=angles[11]
	var motion:=maxf(maxf(w,seated),reach)
	var front_pitch:=minf(left_hip.x,right_hip.x)-8.0*motion
	var rear_pitch:=maxf(maxf(left_hip.x,right_hip.x),-25.0)+8.0*motion
	var spread:=float(ske.get_meta("height"))*0.013*motion
	for side_i in 2:
		var side:float=-1.0 if side_i==0 else 1.0
		angles[17+side_i*2]=Vector3(front_pitch,0,0)
		angles[18+side_i*2]=Vector3(rear_pitch,0,0)
		for guide in [17+side_i*2,18+side_i*2]:
			var offset:=Vector3(side*spread,0,spread*(1.0 if guide%2==1 else -1.0))
			ske.set_bone_pose_position(guide,ske.get_bone_rest(guide).origin+offset)
	for i in BONES.size():
		var a:Vector3=angles.get(i,Vector3.ZERO)
		ske.set_bone_pose_rotation(i,Quaternion.from_euler(a*PI/180.0))
	var rest:=ske.get_bone_rest(0).origin
	var pelvis:=rest+Vector3.UP*(rest.y*(-0.41*seated-0.61*reach-0.035*w+0.011*w*(1.0-cos(phase*2.0))))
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
			pelvis.y+=clampf(float(ske.get_meta("sole_y",0.0))-low,-rest.y*0.60,rest.y*0.60)
			ske.set_bone_pose_position(0,pelvis)

