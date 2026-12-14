extends SceneTree
const World := preload("res://src/map/world_data.gd")
const Catalog := preload("res://src/map/map_catalog.gd")
const Ground := preload("res://src/map/terrain_mesh.gd")
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	var world:=World.new(Catalog.settings("valley"),128304)
	world.generate(func(_p: float): pass)
	var apron:=Ground.backdrop(world)
	var vertices: PackedVector3Array=apron[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=apron[Mesh.ARRAY_NORMAL]
	var edge: int=world.config.size_metres/world.config.sample_metres*4
	var changed:=0
	for i in vertices.size():
		var n:=normals[i]
		if not n.is_finite() or absf(n.length()-1.0)>0.001 or n.y<0.0:
			push_error("Invalid backdrop normal")
			quit(1)
			return
		if i<edge:
			var p:=vertices[i]
			if absf(p.y-world.visual_height(p.x,p.z))>0.001 or n.distance_to(world.normal_at(p.x,p.z))>0.001:
				push_error("Playable border mismatch")
				quit(2)
				return
		elif n.distance_to(Vector3.UP)>0.01:
			changed+=1
	if vertices.size()!=edge*16 or changed<edge:
		push_error("Backdrop geometry or normals missing")
		quit(3)
		return
	print("V012_TERRAIN_RESULT vertices=",vertices.size()," nonvertical_normals=",changed," failures=0")
	quit(0)
