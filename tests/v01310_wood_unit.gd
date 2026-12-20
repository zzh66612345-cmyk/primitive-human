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
		var hand_points=[[],[]]
		var arrays: Array = a.body.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var digit_vertices: Dictionary = {}
		for i in vertices.size():
			for k in 4:
				var bone_id:=bones[i*4+k]
				if bone_id>=23 and bone_id<39 and weights[i*4+k]>0.01:
					digit_vertices[bone_id]=digit_vertices.get(bone_id,0)+1
		for bone_id in range(23,39):
			if digit_vertices.get(bone_id,0)<5:
				push_error("Digit bone has insufficient weighted vertices: %s %s %d" % [a.sex,a.stage,bone_id])
				quit(1)
				return
		print("DIGIT_WEIGHT_COVERAGE ",a.sex," ",a.stage," ",digit_vertices)
		for i in vertices.size():
			var hand_weights := [0.0,0.0]
			for k in 4:
				if (bones[i*4+k] in [10,21] or bones[i*4+k] in range(23,31)): hand_weights[0] += weights[i*4+k]
				if (bones[i*4+k] in [16,22] or bones[i*4+k] in range(31,39)): hand_weights[1] += weights[i*4+k]
			for side in 2:
				if hand_weights[side] >= 0.75:
					hand_points[side].append([vertices[i],bones.slice(i*4,i*4+4),weights.slice(i*4,i*4+4)])
		hand_samples[a.body.get_instance_id()] = hand_points
		print("WOOD_HAND_POINTS ",a.sex," ",a.stage," ",[hand_points[0].size(),hand_points[1].size()])
	var hand_frames := 0
	var hand_intruding := 0
	var deepest := -INF
	var largest_gap := -INF
	var missing_hand_samples := 0
	var hand_bad_by_state:Dictionary = {}
	var carry_separated := 0
	var held_by_character:Dictionary = {}
	var counts={}
	var worst={}
	var deep={}
	# Inspect every simulation frame over the same 110-second camp run.
	for i in 2640:
		camp.tick(1.0/24.0)
		for a in camp.actors:
			if a.job<0 or not camp.jobs[a.job].held:continue
			var job=camp.jobs[a.job]
			var character_key:="%s/%s" % [a.sex,a.stage]
			held_by_character[character_key]=held_by_character.get(character_key,0)+1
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
			# Measure each hand independently against the visible cylinder. A
			# positive signed depth is penetration; a negative one is separation.
			# This vertex metric alone cannot prove natural finger contact.
			for side in 2:
				var min_hand := INF
				for sample in hand_samples[a.body.get_instance_id()][side]:
					var q := Vector3.ZERO
					for k in 4:
						if sample[2][k] > 0:
							q += (mats[sample[1][k]]*sample[0])*sample[2][k]
					var d: Vector3 = q-center
					if absf(d.dot(axis)) < 0.18:
						min_hand = minf(min_hand,(d-axis*d.dot(axis)).length())
				if not is_finite(min_hand):
					missing_hand_samples += 1
					continue
				hand_frames += 1
				var depth:=0.043-min_hand
				deepest=maxf(deepest,depth)
				largest_gap=maxf(largest_gap,-depth)
				if a.state == "to_drop" and depth < -0.010:
					carry_separated += 1
				if depth>0.008:
					hand_intruding += 1
					var state_side:="%s/%s/%s/%s" % [a.sex,a.stage,a.state,"L" if side==0 else "R"]
					hand_bad_by_state[state_side]=hand_bad_by_state.get(state_side,0)+1
			var k=a.state
			counts[k]=counts.get(k,0)+1
			worst[k]=minf(worst.get(k,INF),min_r)
			if min_r<0.043-0.002:
				deep[k]=deep.get(k,0)+1
				if deep[k]<6:print("CLIP ",a.sex," ",a.stage," ",a.state," action=",a.action," distance=",min_r," centre=",center)
	print("WOOD_HAND_DIAGNOSTIC hand_frames=",hand_frames," frames_deeper_than_8mm=",hand_intruding," max_signed_depth_m=",deepest," largest_minimum_gap_m=",largest_gap," missing_hand_samples=",missing_hand_samples," deep_by_character_state_side=",hand_bad_by_state," carry_hand_frames_over_10mm_gap=",carry_separated)
	print("WOOD_CLIP_METRICS samples=",counts," closest radius=",worst," penetrating=",deep," deliveries=",camp.deliveries," max_grip_error_m=",camp.grip_error_max," rejected_grasps=",camp.rejected_grasps," held_frames_by_character=",held_by_character)
	var ok:bool=counts.get("pickup",0)>20 and counts.get("drop",0)>20 and counts.get("to_drop",0)>100
	ok=ok and deep.is_empty() and camp.deliveries==camp.jobs.size() and camp.grip_error_max<0.040
	ok=ok and hand_frames>200 and hand_intruding==0 and missing_hand_samples==0 and carry_separated==0
	print("WOOD_CLIP_RESULT failures=",0 if ok else 1)
	stream.queue_free()
	await process_frame
	quit(0 if ok else 1)
