extends SceneTree
const Art:=preload("res://src/map/animal_world_art.gd")
const Review:=preload("res://src/map/animal_review.gd")
var failures:=0
func _initialize()->void:
	call_deferred("_run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func _run()->void:
	var art:=Art.new()
	for kind:String in Review.KINDS:
		for lod in 3:
			var adult:=art.mesh_for(kind,1,lod)
			var young:=art.mesh_for(kind,0,lod)
			var elder:=art.mesh_for(kind,2,lod)
			check(adult!=null and young!=null and elder!=null,"%s LOD%d three age meshes"%[kind,lod])
			if adult==null or young==null or elder==null: continue
			for stage in 3:
				var mesh:=art.mesh_for(kind,stage,lod)
				var bounds:=mesh.get_aabb()
				check(absf(bounds.size.z-float(Review.TARGET[kind]))<0.005,"metric length %s %d %d"%[kind,lod,stage])
				check(kind=="fish" or absf(bounds.position.y)<0.005,"ground contact %s %d %d"%[kind,lod,stage])
				var texture_count:=0
				for surface in mesh.get_surface_count():
					var mat:=mesh.surface_get_material(surface) as ShaderMaterial
					if mat!=null and mat.get_shader_parameter("textured"):
						texture_count+=1
				check(texture_count>0,"retains original textures %s %d %d"%[kind,lod,stage])
			check(adult.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]!=young.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],"distinct juvenile silhouette %s %d"%[kind,lod])
			check(adult.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]!=elder.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],"distinct elder silhouette %s %d"%[kind,lod])
	art.clear()
	print("ANIMAL_ART_RESULT failures=",failures)
	quit(failures)
