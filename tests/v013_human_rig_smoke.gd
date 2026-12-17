extends SceneTree

const Rig = preload("res://src/people/human_rig_prototype.gd")
const Natural = preload("res://src/people/human_model_natural.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _check(ok:bool,description:String)->void:
	if not ok:
		failures+=1
		printerr("FAIL ",description)

func _run()->void:
	for sex in Natural.SEXES:
		for stage in Natural.STAGES:
			var label:String=sex+"_"+stage
			var character:Node3D=Rig.build(sex,stage)
			root.add_child(character)
			var skeleton:Skeleton3D=character.get_node("Skeleton3D")
			var body:MeshInstance3D=character.get_node("Body")
			var original:MeshInstance3D=Natural.build(sex,stage)
			var arrays:Array=body.mesh.surface_get_arrays(0)
			var source:Array=original.mesh.surface_get_arrays(0)
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
			_check(skeleton.get_bone_count()==17,label+" bone count")
			_check(body.skin!=null and body.skin.get_bind_count()==17,label+" skin")
			_check(vertices==source[Mesh.ARRAY_VERTEX],label+" vertices preserved")
			_check(arrays[Mesh.ARRAY_INDEX]==source[Mesh.ARRAY_INDEX],label+" indices preserved")
			_check(arrays[Mesh.ARRAY_TEX_UV]==source[Mesh.ARRAY_TEX_UV],label+" UV preserved")
			_check(arrays[Mesh.ARRAY_COLOR]==source[Mesh.ARRAY_COLOR],label+" color preserved")
			var material:StandardMaterial3D=body.mesh.surface_get_material(0)
			_check(material!=null and material.albedo_texture!=null,label+" texture")
			_check(bones.size()==vertices.size()*4 and weights.size()==bones.size(),label+" weight array sizes")
			var invalid:=0
			var max_weight_error:=0.0
			var bad_sums:=0
			var influenced:=0
			var target:=skeleton.find_bone("forearm_L")
			for i in vertices.size():
				var total:=0.0
				for k in 4:
					var offset:=i*4+k
					total+=weights[offset]
					if not is_finite(weights[offset]) or weights[offset]<0.0 or weights[offset]>1.0 or bones[offset]<0 or bones[offset]>=17:
						invalid+=1
					if bones[offset]==target and weights[offset]>0.1:
						influenced+=1
				var weight_error:=absf(total-1.0)
				max_weight_error=maxf(max_weight_error,weight_error)
				# Godot stores skin weights as 16-bit normalized integers.
				# Allow at most two quantization units across the two active weights.
				if weight_error>2.0/65535.0:
					bad_sums+=1
			print("WEIGHT_DIAGNOSTIC ",label," invalid_entries=",invalid," bad_sums=",bad_sums," max_error=",max_weight_error)
			_check(invalid==0 and bad_sums==0,label+" valid normalized weights")
			_check(influenced>0,label+" forearm has vertices")
			skeleton.force_update_all_bone_transforms()
			var before:=skeleton.get_bone_global_pose(skeleton.find_bone("hand_L")).origin
			skeleton.set_bone_pose_rotation(target,Quaternion(Vector3.RIGHT,deg_to_rad(40.0)))
			skeleton.force_update_all_bone_transforms()
			var after:=skeleton.get_bone_global_pose(skeleton.find_bone("hand_L")).origin
			_check(before.distance_to(after)>0.01,label+" articulated joint")
			skeleton.reset_bone_poses()
			print("RIG_CASE ",label," bones=",skeleton.get_bone_count()," weighted_vertices=",vertices.size()," forearm_influences=",influenced)
			original.free()
			character.free()
	print("HUMAN_RIG_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
