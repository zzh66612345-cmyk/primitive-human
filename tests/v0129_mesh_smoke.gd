extends SceneTree
const Models := preload("res://tests/v0129_models.gd")
var models := Models.new()
var failed := 0

func check(value: bool, message: String) -> void:
	if not value:
		push_error("FAIL "+message)
		failed += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for key in Models.KEYS:
		var mesh := models.prototype(key)
		if mesh == null:
			quit(2)
			return
		var bounds := mesh.get_aabb()
		var expected: float = {"male":1.72,"female":1.60,"boar":1.05}[key]
		check(absf(bounds.position.y)<.003 and absf(bounds.size.y-expected)<.045,key+" scale")
		check(mesh.get_surface_count()==(3 if key=="boar" else 5),key+" materials")
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			check(vertices.size()>0 and vertices.size()==normals.size() and uv.size()==vertices.size(),key+" attributes")
			check(not index.is_empty() and index.size()%3==0,key+" topology")
			for j in vertices.size():
				if not vertices[j].is_finite() or not normals[j].is_finite() or not uv[j].is_finite():
					check(false,key+" non-finite vertex")
					break
			for j in index:
				if j<0 or j>=vertices.size():
					check(false,key+" bad index")
					break
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			check(mat != null and mat.roughness>0 and mat.metallic<.1,key+" PBR")
			if mat.resource_name!="Polished keratin":
				check(mat.albedo_texture!=null and mat.albedo_texture.get_image().has_mipmaps(),key+" texture")
		var pair := models.batch(key,[Transform3D.IDENTITY,Transform3D(Basis.IDENTITY,Vector3.RIGHT*2)])
		check(pair.multimesh.mesh==mesh and pair.multimesh.instance_count==2,key+" instancing")
		pair.free()
	check(models.shared.size()==4,"shared material identities")
	print("STUDY_MESH failures=",failed)
	quit(failed)
