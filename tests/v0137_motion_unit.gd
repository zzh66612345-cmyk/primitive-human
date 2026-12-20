extends SceneTree
const Person = preload("res://src/people/camp_person.gd")
const Art = preload("res://src/map/animal_world_art.gd")
var failures:=0
func _initialize()->void:
	call_deferred("_run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures+=1

func _sole(ske:Skeleton3D)->float:
	var low:=INF
	var transforms:Dictionary={}
	for j in [6,7,12,13]:
		transforms[j]=ske.get_bone_global_pose(j)*ske.get_bone_global_rest(j).affine_inverse()
	for sample in ske.get_meta("soles"):
		var w:Vector4=sample.w
		var q:Vector3=ske.global_transform*((transforms[int(w.x)]*sample.p)*w.z+(transforms[int(w.y)]*sample.p)*w.w)
		low=minf(low,q.y)
	return low

func _character(sex:String,stage:String)->void:
	var body:=Person.create(sex,stage)
	root.add_child(body)
	var ske:Skeleton3D=body.get_node("CampSkeleton")
	var ident:=sex+"/"+stage
	var weights_ok:=true
	var garment_guides:=0
	var finger_guides:=0
	for surface in body.mesh.get_surface_count():
		var arr:=body.mesh.surface_get_arrays(surface)
		var ids:PackedInt32Array=arr[Mesh.ARRAY_BONES]
		var ws:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
		for i in range(0,ws.size(),4):
			var sum:=0.0
			for k in 4:
				sum+=ws[i+k]
				weights_ok=weights_ok and ws[i+k]>=0.0 and ws[i+k]<=1.0001 and ids[i+k]>=0 and ids[i+k]<ske.get_bone_count()
				if ws[i+k]>0.001 and ids[i+k] in [17,18,19,20] and surface==2:garment_guides+=1
				if ws[i+k]>0.001 and (ids[i+k] in [21,22] or ids[i+k]>=23) and surface==0:finger_guides+=1
			weights_ok=weights_ok and absf(sum-1.0)<0.001
	check(weights_ok,"all skin weights normalized "+ident)
	check(garment_guides>400 and finger_guides>100,"actual cloth and finger vertices separately rigged "+ident)
	var max_slide:=0.0
	var min_gap:=INF
	var min_sole:=INF
	var max_sole:=-INF
	var previous:=[Vector3.ZERO,Vector3.ZERO]
	for j in range(121):
		var t:=float(j)/120.0
		body.position.z=Person.stride_length(stage)*t
		Person.pose(ske,t*TAU,1,0,stage,0)
		ske.force_update_all_bone_transforms()
		for side in 2:
			var foot:=ske.global_transform*ske.get_bone_global_pose(7 if side==0 else 13).origin
			var phase:=fposmod(t+float(side)*0.5,1.0)
			if j>0 and phase>0.02 and phase<Person.STANCE-0.02:
				max_slide=maxf(max_slide,absf(foot.z-previous[side].z))
			previous[side]=foot
		min_gap=minf(min_gap,previous[0].distance_to(previous[1]))
		var low:=_sole(ske)
		min_sole=minf(min_sole,low)
		max_sole=maxf(max_sole,low)
	print("GAIT ",ident," stance slip per sample=",max_slide," min ankle gap=",min_gap," sole range=",min_sole,"..",max_sole)
	check(max_slide<0.003,"stance foot remains fixed as body advances "+ident)
	check(min_gap>0.13,"ankles never cross "+ident)
	check(min_sole>=-0.003 and max_sole<0.004,"real deformed foot soles contact ground "+ident)
	body.position=Vector3.ZERO
	var height:float=Person.HEIGHTS[sex][stage]
	for bend in [0.0,1.0]:
		Person.pose(ske,0,0,0,stage,0,bend,0)
		var centre:=Vector3(0,height*0.60+0.043,height*0.205) if bend==0.0 else Vector3(0,0.143,0.38)
		for side in 2:
			var target:=centre+Vector3(-0.105 if side==0 else 0.105,0,0)
			check(Person.reach_hand(ske,side,target,1.0)<0.025,"two-bone exact palm contact %s bend %.1f side %d"%[ident,bend,side])
	body.queue_free()

func _animal()->void:
	for kind:String in Art.STRIDES:
		var stride:float=Art.STRIDES[kind]
		var state:Dictionary={"position":Vector3.ZERO,"from":Vector3.ZERO,"target":Vector3(0,0,0.24),"heading":0.0,"from_heading":0.0,"target_heading":0.0,"elapsed":0.0,"duration":0.24,"phase":0.11,"weight":0.0,"scale":1.0}
		var distance:=0.0
		var max_step:=0.0
		for frame in 29:
			var moved:=Art.step_presentation(state,0.24/29.0,stride)
			distance+=moved
			max_step=maxf(moved,max_step)
		check(absf(distance-0.24)<0.0001 and max_step<0.009,"29 real interpolated frames rather than teleport "+kind)
		var expected:=fposmod(0.11+0.24/stride,1.0)
		check(absf(float(state.phase)-expected)<0.0001,"actual travel drives phase "+kind)
		var phase:float=state.phase
		state.from=state.position
		state.target=Vector3(0,0,0.32)
		state.elapsed=0.0
		state.duration=0.08
		check(is_equal_approx(float(state.phase),phase),"new velocity does not reset phase "+kind)
		for frame in 8:Art.step_presentation(state,0.01,stride)
		check(absf(float(state.phase)-fposmod(phase+0.08/stride,1.0))<0.0001,"2nd speed keeps phase continuous "+kind)
		var first:=Art.foot_cycle(0.10,stride,0.1)
		var later:=Art.foot_cycle(0.20,stride,0.1)
		check(first.y==0 and later.y==0 and absf(later.x-first.x+0.1*stride)<0.0001,"stance goes backward relative to forward body "+kind)
		check(Art.foot_cycle(0.8,stride,0.1).y>0.0 and Art.foot_cycle(0.95,stride,0.1).x>Art.foot_cycle(0.75,stride,0.1).x,"swing lifts and travels forward "+kind)

func _run()->void:
	for sex in ["male","female"]:
		for stage in ["adult","youth","elder"]:
			_character(sex,stage)
	await process_frame
	_animal()
	print("MOTION_UNIT_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
