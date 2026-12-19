extends SceneTree
## Export Godot-evaluated neutral skin positions for a symmetric spatial check.
const PATHS:=["res://assets/studies/v01311/adult_male_corrective_study.glb","res://assets/studies/v01311/adult_male_anatomical_rig_study.glb"]
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var dir:=OS.get_environment("MESH_PROBE_OUTPUT")
	if dir.is_empty():quit(2);return
	DirAccess.make_dir_recursive_absolute(dir)
	for trial in 2:
		var scene:Node=(load(PATHS[trial]) as PackedScene).instantiate()
		root.add_child(scene)
		var m:MeshInstance3D=scene.find_children("*","MeshInstance3D",true,false)[0]
		var s:Skeleton3D=scene.find_children("*","Skeleton3D",true,false)[0]
		s.force_update_all_bone_transforms()
		var matrices:=[]
		for i in m.skin.get_bind_count():
			var bone:=m.skin.get_bind_bone(i)
			if bone<0:bone=s.find_bone(str(m.skin.get_bind_name(i)))
			if bone<0:push_error("Missing bone");quit(3);return
			matrices.append(s.get_bone_global_pose(bone)*m.skin.get_bind_pose(i))
		for surface in m.mesh.get_surface_count():
			var arr:Array=m.mesh.surface_get_arrays(surface)
			var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var bones:PackedInt32Array=arr[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
			if bones.size()!=vertices.size()*4 or weights.size()!=vertices.size()*4:quit(4);return
			var result:=PackedVector3Array()
			result.resize(vertices.size())
			for i in vertices.size():
				var q:=Vector3.ZERO
				for k in 4:
					if weights[i*4+k]>0:q+=(matrices[bones[i*4+k]]*vertices[i])*weights[i*4+k]
				result[i]=q
			var f:=FileAccess.open("%s/%d-%d.v"%[dir,trial,surface],FileAccess.WRITE)
			f.store_buffer(result.to_byte_array())
		scene.queue_free()
		await process_frame
	print("V01311_ANATOMICAL_POSE_PROBE surfaces=5 trials=2")
	quit(0)
