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
	var samples={}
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
	var counts={}
	var worst={}
	var deep={}
	for i in 2200:
		camp.tick(0.05)
		if i%2!=0:continue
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
			var k=a.state
			counts[k]=counts.get(k,0)+1
			worst[k]=minf(worst.get(k,INF),min_r)
			if min_r<0.043-0.002:
				deep[k]=deep.get(k,0)+1
				if deep[k]<6:print("CLIP ",a.sex," ",a.stage," ",a.state," action=",a.action," distance=",min_r," centre=",center)
	print("WOOD_CLIP_METRICS samples=",counts," closest radius=",worst," penetrating=",deep," deliveries=",camp.deliveries)
	var ok:bool=counts.get("pickup",0)>20 and counts.get("drop",0)>20 and counts.get("to_drop",0)>100
	ok=ok and deep.is_empty() and camp.deliveries==camp.jobs.size() and camp.grip_error_max<0.040
	print("WOOD_CLIP_RESULT failures=",0 if ok else 1)
	stream.queue_free()
	await process_frame
	quit(0 if ok else 1)
