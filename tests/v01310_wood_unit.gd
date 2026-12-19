extends SceneTree
const Camp=preload("res://src/people/camp_life.gd")
const Person=preload("res://src/people/camp_person.gd")
class DryWorld:
	extends RefCounted
	var map_seed:=128304
	func water_info(_x:float,_z:float)->Dictionary:return {"wet":false}
	func normal_at(_x:float,_z:float)->Vector3:return Vector3.UP
class DryStream:
	extends Node3D
	var world:=DryWorld.new()
	var ecosystem:Node3D
	func ground_at_rendered(_x:float,_z:float)->float:return 0.0
class Climate:
	extends Node3D
	var weather:=0
	var _solid_cells:Dictionary={}
	func _collision_cell(_p:Vector2)->Vector2i:return Vector2i.ZERO
func _initialize():
	call_deferred("_run")
func _run():
	var stream=DryStream.new()
	root.add_child(stream)
	stream.ecosystem=Climate.new()
	stream.add_child(stream.ecosystem)
	var camp=Camp.new()
	stream.add_child(camp)
	var male=Person.create("male","adult")
	var female=Person.create("female","adult")
	stream.add_child(male)
	stream.add_child(female)
	camp.setup(stream,Vector2.ZERO,male,female)
	camp.set_demo(true)
	# When the desired wrist is collinear with the preferred elbow pole,
	# the fallback must still produce a reachable two-segment arm.
	for actor in camp.actors:
		var skeleton:Skeleton3D=actor.skeleton
		for side in 2:
			Person.pose(skeleton,0.0,0.0,0.0,actor.stage,0.0)
			skeleton.force_update_all_bone_transforms()
			var shoulder:=8 if side==0 else 14
			var fore:=shoulder+1
			var hand:=shoulder+2
			var origin:Vector3=skeleton.get_bone_global_pose(shoulder).origin
			var direction:=Vector3(-1.0 if side==0 else 1.0,-0.34,-0.27).normalized()
			var length:float=skeleton.get_bone_rest(fore).origin.length()+skeleton.get_bone_rest(hand).origin.length()
			var wrist:=origin+direction*length*0.72
			var target:Vector3=skeleton.global_transform*(wrist+Person.grip_basis(side)*Person.palm_offset(skeleton))
			var distance:=Person.reach_hand(skeleton,side,target,1.0)
			if not is_finite(distance) or distance>0.005:
				push_error("Collinear wrist target could not be reached "+str(distance))
				quit(1)
				return
		Person.pose(skeleton,0.0,0.0,0.0,actor.stage,0.0)
	var samples={}
	var hand_samples={}
	for a in camp.actors:
		var h=a.body.mesh.get_aabb().size.y
		var y0=a.body.mesh.get_aabb().position.y
		var ss=[]
		for surf in [0,2]:
			var arr=a.body.mesh.surface_get_arrays(surf)
			var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var bone:PackedInt32Array=arr[Mesh.ARRAY_BONES]
			var w:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
			for i in range(0,vertices.size(),3):
				var p=vertices[i]
				var y=(p.y-y0)/h
				# Torso, legs, garments, exclude the hands and forearms.
				if (y>0.87 or (surf==0 and y>.43 and absf(p.x)/h>0.10)):continue
				ss.append([p,bone.slice(i*4,i*4+4),w.slice(i*4,i*4+4),surf])
		samples[a.body.get_instance_id()]=ss
		var hand_points=[]
		var arrays: Array = a.body.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for i in vertices.size():
			var hand_weight := 0.0
			for k in 4:
				if bones[i*4+k] in [10,16,21,22]:
					hand_weight += weights[i*4+k]
			if hand_weight >= 0.75:
				hand_points.append([vertices[i],bones.slice(i*4,i*4+4),weights.slice(i*4,i*4+4)])
		hand_samples[a.body.get_instance_id()] = hand_points
		print("WOOD_HAND_POINTS ",a.sex," ",a.stage," ",hand_points.size())
	var hand_frames := 0
	var hand_intruding := 0
	var deepest := 0.0
	var counts={}
	var worst={}
	var deep={}
	# Inspect every simulation frame over the same 110-second camp run.
	for i in 2640:
		camp.tick(1.0/24.0)
		for a in camp.actors:
			if a.job<0 or not camp.jobs[a.job].held:continue
			var job=camp.jobs[a.job]
			var wood=job.node.get_child(0)
			var axis:Vector3=wood.global_transform.basis.y.normalized()
			var center:Vector3=wood.global_position
			var s:Skeleton3D=a.skeleton
			s.force_update_all_bone_transforms()
			var mats=[]
			for j in s.get_bone_count():mats.append(s.global_transform*s.get_bone_global_pose(j)*s.get_bone_global_rest(j).affine_inverse())
			var min_r:=INF
			for sample in samples[a.body.get_instance_id()]:
				var q=Vector3.ZERO
				for k in 4:
					if sample[2][k]>0:q+=(mats[sample[1][k]]*sample[0])*sample[2][k]
				var d=q-center
				var u=d.dot(axis)
				if absf(u)<0.18:
					min_r=minf(min_r,(d-axis*u).length())
			# Contact occurs at the cylinder surface. Report hand vertices deeper
			# than 8 mm as a diagnostic; a pass here is not visual acceptance.
			var min_hand := INF
			for sample in hand_samples[a.body.get_instance_id()]:
				var q := Vector3.ZERO
				for k in 4:
					if sample[2][k] > 0:
						q += (mats[sample[1][k]]*sample[0])*sample[2][k]
				var d: Vector3 = q-center
				if absf(d.dot(axis)) < 0.18:
					min_hand = minf(min_hand,(d-axis*d.dot(axis)).length())
			hand_frames += 1
			if min_hand < 0.035:
				hand_intruding += 1
				deepest = maxf(deepest,0.043-min_hand)
			var k=a.state
			counts[k]=counts.get(k,0)+1
			worst[k]=minf(worst.get(k,INF),min_r)
			if min_r<0.043-0.002:
				deep[k]=deep.get(k,0)+1
				if deep[k]<6:print("CLIP ",a.sex," ",a.stage," ",a.state," action=",a.action," distance=",min_r," centre=",center)
	print("WOOD_HAND_DIAGNOSTIC frames=",hand_frames," frames_deeper_than_8mm=",hand_intruding," max_depth_m=",deepest)
	print("WOOD_CLIP_METRICS samples=",counts," closest radius=",worst," penetrating=",deep," deliveries=",camp.deliveries)
	var ok:bool=counts.get("pickup",0)>20 and counts.get("drop",0)>20 and counts.get("to_drop",0)>100
	ok=ok and deep.is_empty() and camp.deliveries==camp.jobs.size() and camp.grip_error_max<0.040
	print("WOOD_CLIP_RESULT failures=",0 if ok else 1)
	stream.queue_free()
	await process_frame
	quit(0 if ok else 1)
