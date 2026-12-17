extends RefCounted
## Preview only. Read packed or loose GLB bytes, without editor-specific import paths.
const PATH := "res://assets/studies/v0129/"
const KEYS := ["male", "female", "boar"]
var meshes := {}
var shared := {}

func prototype(key: String) -> ArrayMesh:
	if key in meshes:
		return meshes[key]
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	var bytes := FileAccess.get_file_as_bytes(PATH + key + ".glb")
	if bytes.is_empty() or doc.append_from_buffer(bytes, "", state) != OK:
		push_error("模型读取失败 " + key)
		return null
	var source: ImporterMesh = state.get_meshes()[0].mesh
	source.generate_lods(60.0, 25.0, [])
	var mesh := ArrayMesh.new()
	var triangles := 0
	for i in source.get_surface_count():
		var mat := source.get_surface_material(i) as StandardMaterial3D
		assert(mat != null)
		mat.vertex_color_use_as_albedo = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var label := mat.resource_name
		if mat.albedo_texture and not shared.has(label):
			var img := mat.albedo_texture.get_image()
			if not img.has_mipmaps():
				img.generate_mipmaps()
				mat.albedo_texture = ImageTexture.create_from_image(img)
		if label in ["Oiled hide", "Guard hairs", "Polished keratin", "Amber iris"]:
			if shared.has(label):
				mat = shared[label]
			else:
				shared[label] = mat
		# Isolated locks have a much larger simplification error than the skin.
		# Switch their index buffers sooner, keeping the silhouette at long range.
		var lods := {}
		for j in source.get_surface_lod_count(i):
			var limit := source.get_surface_lod_size(i,j)
			var indices := source.get_surface_lod_indices(i,j)
			if label == "Guard hairs":
				if key == "boar":
					if indices.size()/3 < 1000:
						continue
					if j > 0:
						limit *= 0.14
				else:
					limit *= 0.15
			lods[limit] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,source.get_surface_arrays(i),[],lods)
		mesh.surface_set_material(i,mat)
		triangles += mesh.surface_get_array_index_len(i) / 3
		print("SURFACE ",key," ",label," lods=",lods.size())
	print("METRIC ",key," ",mesh.get_aabb()," triangles=",triangles)
	meshes[key] = mesh
	return mesh

func batch(key: String, poses: Array) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.mesh = prototype(key)
	data.instance_count = poses.size()
	for index in poses.size():
		data.set_instance_transform(index, poses[index])
	node.multimesh = data
	return node
