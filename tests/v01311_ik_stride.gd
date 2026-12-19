extends SceneTree
## Flat-ground isolated study: one selected skinned heel vertex per foot.
## It simulates constant root movement and does not establish terrain IK,
## all-vertex contact, production navigation or visual acceptance.
const Grounding=preload("res://src/people/animation/study_grounding.gd")
const PATH:="res://assets/studies/v01311/adult_male_ik_walk_study.glb"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var path:=OS.get_environment("V01311_STUDY_PATH")
	if path.is_empty():path=PATH
	var scene:Node=(load(path) as PackedScene).instantiate()
	root.add_child(scene)
	var player:AnimationPlayer=scene.find_children("*","AnimationPlayer",true,false)[0]
	var skeleton:Skeleton3D=scene.find_children("*","Skeleton3D",true,false)[0]
	var body:MeshInstance3D=scene.find_children("*","MeshInstance3D",true,false)[0]
	var grounder=Grounding.new(body,skeleton)
	var a:Array=body.mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var bones:PackedInt32Array=a[Mesh.ARRAY_BONES]
	var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
	if bones.size()!=vertices.size()*4 or weights.size()!=vertices.size()*4:quit(2);return
	var heels:=PackedInt32Array()
	for side in ["L","R"]:
		var bone:=skeleton.find_bone("foot_"+side)
		if bone<0:quit(3);return
		var ankle:=skeleton.get_bone_global_rest(bone).origin
		var best:=INF
		var selected:=-1
		for i in vertices.size():
			var p:=vertices[i]
			if p.y>grounder.rest_low+0.01 or (p.x>0)!=(side=="R"):continue
			var distance:=Vector2(p.x-ankle.x,p.z-ankle.z).length_squared()
			if distance<best:best=distance;selected=i
		if selected<0:quit(4);return
		heels.append(selected)
	var bind_ids:=PackedInt32Array()
	for i in body.skin.get_bind_count():
		var bone:=body.skin.get_bind_bone(i)
		if bone<0:bone=skeleton.find_bone(str(body.skin.get_bind_name(i)))
		if bone<0:quit(5);return
		bind_ids.append(bone)
	var min_z:=[INF,INF]
	var max_z:=[-INF,-INF]
	var min_y:=[INF,INF]
	var max_y:=[-INF,-INF]
	var counts:=[0,0]
	player.play("walk_ik_study")
	for frame in 25:
		player.seek(float(frame+1)/24.0,true)
		skeleton.force_update_all_bone_transforms()
		var matrices:=[]
		for i in bind_ids.size():matrices.append(skeleton.get_bone_global_pose(bind_ids[i])*body.skin.get_bind_pose(i))
		var shift:float=grounder.root_offset()
		for side in 2:
			if not ((side==0 and frame>=2 and frame<=11) or (side==1 and frame>=15 and frame<=23)):continue
			var idx:int=heels[side]
			var q:=Vector3.ZERO
			for k in 4:
				if weights[idx*4+k]>0:q+=(matrices[bones[idx*4+k]]*vertices[idx])*weights[idx*4+k]
			q.y+=shift
			if OS.get_environment("V01311_DISABLE_SPEED_MATCH")!="1":q.z+=(0.36/0.62)*float(frame)/24.0
			min_z[side]=minf(min_z[side],q.z)
			max_z[side]=maxf(max_z[side],q.z)
			min_y[side]=minf(min_y[side],q.y)
			max_y[side]=maxf(max_y[side],q.y)
			counts[side]+=1
	var drift:=[max_z[0]-min_z[0],max_z[1]-min_z[1]]
	var ok:bool=counts==[10,9] and maxf(drift[0],drift[1])<0.005
	for side in 2:
		ok=ok and min_y[side]>=grounder.rest_low-0.002 and max_y[side]<=grounder.rest_low+0.010
	print("V01311_IK_STRIDE counts=",counts," heel_drift_m=",drift," heel_height_m=",min_y,"..",max_y," result=",ok)
	scene.queue_free()
	await process_frame
	quit(0 if ok else 1)
