extends SceneTree
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var Eco: GDScript=load("res://src/map/ecosystem.gd")
	if Eco==null or not Eco.can_instantiate():
		push_error("FAIL ecology script did not load")
		quit(1)
		return
	var ranges:Dictionary={"cow":Vector2(1.75,2.2),"sheep":Vector2(0.85,1.15),"pig":Vector2(0.80,1.2),"wolf":Vector2(0.95,1.25),"dog":Vector2(0.65,0.95),"rabbit":Vector2(0.45,0.65),"fish":Vector2(0.20,0.4),"wheat":Vector2(0.70,1.20),"barley":Vector2(0.85,1.35),"strawberry":Vector2(0.12,0.28),"berries":Vector2(0.55,1.25)}
	for kind in ranges:
		var mesh: ArrayMesh=Eco._model(kind,1)
		var bounds:=mesh.get_aabb()
		var height_range:Vector2=ranges[kind]
		var faces:=mesh.get_faces().size()/3
		var ok: bool=bounds.size.y>=height_range.x and bounds.size.y<=height_range.y and faces>0 and faces<=6000
		if kind!="fish":
			ok=ok and bounds.position.y>=-0.035 and bounds.position.y<0.10
		if not ok:
			failures+=1
			print("FAIL metric species ",kind)
		print("V0126_SPECIES ",kind," bounds=",bounds.size," ground=",bounds.position.y," faces=",faces)
	print("V0126_SPECIES_RESULT failures=",failures)
	quit(failures)
