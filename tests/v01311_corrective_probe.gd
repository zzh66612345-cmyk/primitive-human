extends SceneTree
## Export actual Godot animation/morph and CPU-skin samples for triangle tests.
const PATH:="res://assets/studies/v01311/adult_male_corrective_study.glb"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var dir:=OS.get_environment("MESH_PROBE_OUTPUT")
	if dir.is_empty():
		push_error("MESH_PROBE_OUTPUT required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var scene:Node=(load(PATH) as PackedScene).instantiate()
	root.add_child(scene)
	var player:AnimationPlayer=scene.find_children("*","AnimationPlayer",true,false)[0]
	var skeleton:Skeleton3D=scene.find_children("*","Skeleton3D",true,false)[0]
	var body:MeshInstance3D=scene.find_children("*","MeshInstance3D",true,false)[0]
	if body.get_blend_shape_count()!=1 or body.mesh.get_surface_count()<3 or body.mesh.blend_shape_mode!=Mesh.BLEND_SHAPE_MODE_NORMALIZED:
		push_error("Expected skin and one corrective shape")
		quit(2)
		return
	var arrays:=[]
	var blend:=[]
	var bounds:=body.mesh.get_aabb()
	for surface in [0,2]:
		var a:=body.mesh.surface_get_arrays(surface)
		var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		if a[Mesh.ARRAY_BONES].size()!=vs.size()*4 or a[Mesh.ARRAY_WEIGHTS].size()!=vs.size()*4:
			push_error("Expected four skin influences per vertex")
			quit(4)
			return
		var selected:=PackedInt32Array()
		for i in range(0,ix.size(),3):
			var y:=((vs[ix[i]].y+vs[ix[i+1]].y+vs[ix[i+2]].y)/3.0-bounds.position.y)/bounds.size.y
			if (surface==0 and y<0.44) or (surface==2 and y>0.20 and y<0.57):
				selected.append_array(PackedInt32Array([ix[i],ix[i+1],ix[i+2]]))
		var file:=FileAccess.open("%s/%d.ix"%[dir,surface],FileAccess.WRITE)
		file.store_buffer(selected.to_byte_array())
		arrays.append(a)
		blend.append(body.mesh.surface_get_blend_shape_arrays(surface)[0][Mesh.ARRAY_VERTEX])
	var skin:=body.skin
	var ids:=PackedInt32Array()
	for i in skin.get_bind_count():
		var idx:=skin.get_bind_bone(i)
		if idx<0:idx=skeleton.find_bone(str(skin.get_bind_name(i)))
		if idx<0:
			push_error("Missing skin bone "+str(i))
			quit(3)
			return
		ids.append(idx)
	player.play("walk_study")
	for sample in 97:
		# The GLB export starts both skeletal and morph tracks at frame 1.
		player.seek((1.0+float(sample)/4.0)/24.0,true)
		skeleton.force_update_all_bone_transforms()
		var weight:=body.get_blend_shape_value(0)
		if OS.get_environment("V01311_DISABLE_CORRECTIVE")=="1":weight=0.0
		var matrices:=[]
		for i in skin.get_bind_count():matrices.append(skeleton.get_bone_global_pose(ids[i])*skin.get_bind_pose(i))
		for sui in 2:
			var ar:Array=arrays[sui]
			var vs:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
			var sh:PackedVector3Array=blend[sui]
			var bones:PackedInt32Array=ar[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=ar[Mesh.ARRAY_WEIGHTS]
			var result:=PackedVector3Array()
			result.resize(vs.size())
			for i in vs.size():
				var p:=vs[i].lerp(sh[i],weight)
				var q:=Vector3.ZERO
				for k in 4:
					if weights[i*4+k]>0:q+=(matrices[bones[i*4+k]]*p)*weights[i*4+k]
				result[i]=q
			var f:=FileAccess.open("%s/%d-%03d.v"%[dir,[0,2][sui],sample],FileAccess.WRITE)
			f.store_buffer(result.to_byte_array())
	print("V01311_GODOT_PROBE samples=97")
	scene.queue_free()
	await process_frame
	quit(0)
