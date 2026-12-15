extends SceneTree
const Art := preload("res://src/map/source_art.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var library:=Art.load_library()
	if library.size()!=3:
		quit(1)
		return
	for kind in ["oak","pine"]:
		for mode in 3:
			var mesh: ArrayMesh=library[kind][mode]
			var bark:=mesh.surface_get_material(0) as StandardMaterial3D
			var foliage:=mesh.surface_get_material(1) as StandardMaterial3D
			if bark==null or bark.albedo_texture==null or foliage==null or foliage.albedo_texture==null:
				failures+=1
				continue
			var arrays:=mesh.surface_get_arrays(1)
			var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var spread:=mesh.get_aabb().size
			var groups:Dictionary={}
			var max_edge:=0.0
			for i in range(0,points.size(),3):
				var center:Vector3=(points[i]+points[i+1]+points[i+2])/3.0
				groups[Vector3i(center/1.5)]=true
				max_edge=maxf(max_edge,maxf(points[i].distance_to(points[i+1]),maxf(points[i].distance_to(points[i+2]),points[i+1].distance_to(points[i+2]))))
			var img:=foliage.albedo_texture.get_image()
			if spread.x<3.0 or spread.z<3.0 or groups.size()<7 or max_edge>5.0 or img.get_width()!=512:
				failures+=1
			print("V0123_BRANCH_TEXTURE ",kind," mode=",mode," spatial_cells=",groups.size()," max_patch_edge=",max_edge," faces=",mesh.get_faces().size()/3)
	print("V0123_TREE_RESULT failures=",failures)
	quit(failures)
