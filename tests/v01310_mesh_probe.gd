extends SceneTree
var P:Script
func _initialize():
	call_deferred("_run")
func _run():
	var args=OS.get_cmdline_user_args()
	for path in args:
		if not ProjectSettings.load_resource_pack(path,true):
			push_error("Could not mount "+path)
			quit(1)
			return
	P=load("res://src/people/camp_person.gd")
	var dir=OS.get_environment("MESH_PROBE_OUTPUT")
	if dir.is_empty():
		push_error("MESH_PROBE_OUTPUT must be supplied")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	for sex in ["male","female"]:
		for stage in ["adult","youth","elder"]:
			var body:MeshInstance3D=P.create(sex,stage)
			if body==null:
				push_error("Missing original character "+sex+"/"+stage)
				quit(1)
				return
			root.add_child(body)
			var s:Skeleton3D=body.get_node("CampSkeleton")
			var h=body.mesh.get_aabb().size.y
			var y0=body.mesh.get_aabb().position.y
			var arrs=[]
			var indices=[]
			for surf in [0,2]:
				var a=body.mesh.surface_get_arrays(surf)
				var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
				var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
				var keep=PackedInt32Array()
				for i in range(0,ix.size(),3):
					var y=((vs[ix[i]].y+vs[ix[i+1]].y+vs[ix[i+2]].y)/3-y0)/h
					if (surf==0 and y<0.44) or (surf==2 and y>0.20 and y<0.57):
						keep.append(ix[i])
						keep.append(ix[i+1])
						keep.append(ix[i+2])
				arrs.append(a)
				indices.append(keep)
				var stem="%s/%s-%s-%s"%( [dir,sex,stage,surf])
				var fi=FileAccess.open(stem+".ix",FileAccess.WRITE)
				fi.store_buffer(keep.to_byte_array())
			var states=[Vector3.ZERO]
			for k in range(24):states.append(Vector3(k*TAU/24,1,0))
			for k in range(1,13):states.append(Vector3(0,0,float(k)/12.0))
			for k in range(1,13):states.append(Vector3(1,0,float(k)/12.0))
			for i in states.size():
				var st:Vector3=states[i]
				P.pose(s,st.x,st.y,st.z if st.x==0 else 0.0,stage,0.0,st.z if st.x==1 else 0.0)
				s.force_update_all_bone_transforms()
				var mats=[]
				for j in s.get_bone_count():mats.append(s.get_bone_global_pose(j)*s.get_bone_global_rest(j).affine_inverse())
				for sui in 2:
					var ar=arrs[sui]
					var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
					var b:PackedInt32Array=ar[Mesh.ARRAY_BONES]
					var w:PackedFloat32Array=ar[Mesh.ARRAY_WEIGHTS]
					var result=PackedVector3Array()
					result.resize(v.size())
					for j in v.size():
						var q=Vector3.ZERO
						for k in 4:
							if w[j*4+k]>0:q+=(mats[b[j*4+k]]*v[j])*w[j*4+k]
						result[j]=q*body.scale.x
					var f=FileAccess.open("%s/%s-%s-%s-%02d.v"%( [dir,sex,stage,[0,2][sui],i]),FileAccess.WRITE)
					f.store_buffer(result.to_byte_array())
			print("MESH_PROBE ",sex," ",stage," poses=",states.size())
			body.free()
	print("MESH_PROBE_DONE poses=294")
	quit(0)
