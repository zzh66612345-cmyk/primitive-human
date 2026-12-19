extends RefCounted
## Minimal root-height correction for the isolated animation study.
## It keeps the lowest sampled sole at the rest-floor level. This is not
## two-foot IK, does not handle slopes, and is not wired into production.
var _body:MeshInstance3D
var _skeleton:Skeleton3D
var _samples:Array=[]
var _bone_ids:=PackedInt32Array()
var rest_low:=INF

func _init(body:MeshInstance3D,skeleton:Skeleton3D,dense:=false)->void:
	_body=body
	_skeleton=skeleton
	var surface:=body.mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
	var bones:PackedInt32Array=surface[Mesh.ARRAY_BONES]
	var weights:PackedFloat32Array=surface[Mesh.ARRAY_WEIGHTS]
	assert(bones.size()==vertices.size()*4 and weights.size()==vertices.size()*4)
	for i in body.skin.get_bind_count():
		var bone:=body.skin.get_bind_bone(i)
		if bone<0:bone=skeleton.find_bone(str(body.skin.get_bind_name(i)))
		assert(bone>=0)
		_bone_ids.append(bone)
	var bottom:=body.mesh.get_aabb().position.y
	var bins:Dictionary={}
	for i in vertices.size():
		if vertices[i].y<=bottom+0.035:
			var sample:Array=[vertices[i],bones.slice(i*4,i*4+4),weights.slice(i*4,i*4+4)]
			if dense:
				_samples.append(sample)
			else:
				var cell:=Vector2i(floori(vertices[i].x*100.0),floori(vertices[i].z*100.0))
				if not bins.has(cell) or vertices[i].y<(bins[cell][0] as Vector3).y:bins[cell]=sample
			rest_low=minf(rest_low,vertices[i].y)
	if not dense:_samples=bins.values()
	assert(not _samples.is_empty())

func sample_count()->int:return _samples.size()

func current_low()->float:
	_skeleton.force_update_all_bone_transforms()
	var transforms:Array=[]
	for i in _bone_ids.size():
		transforms.append(_skeleton.get_bone_global_pose(_bone_ids[i])*_body.skin.get_bind_pose(i))
	var low:=INF
	for sample in _samples:
		var q:=Vector3.ZERO
		for k in 4:
			if sample[2][k]>0:q+=(transforms[sample[1][k]]*sample[0])*sample[2][k]
		low=minf(low,q.y)
	return low

func root_offset()->float:
	return rest_low-current_low()
