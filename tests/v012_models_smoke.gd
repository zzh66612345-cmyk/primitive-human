extends SceneTree
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	var ecosystem: GDScript=load("res://src/map/ecosystem.gd")
	var failures:=0
	for kind in ecosystem.SPECIES:
		for phase in 4:
			var mesh: ArrayMesh=ecosystem._model(kind,phase)
			var faces:=mesh.get_faces().size()/3
			if faces<1 or faces>6000 or not mesh.get_aabb().size.is_finite():
				failures+=1
				push_error("Invalid model "+kind)
	print("V012_MODELS_RESULT failures=",failures)
	quit(failures)
