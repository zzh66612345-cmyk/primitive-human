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
	if vertices.size()>=edge*8 or vertices.size()<=edge*3 or changed<edge:
		push_error("Backdrop geometry or normals missing")
		quit(3)
		return
	var indices: PackedInt32Array=apron[Mesh.ARRAY_INDEX]
	var edges: Dictionary={}
	for k in range(0,indices.size(),3):
		for pair in [[indices[k],indices[k+1]],[indices[k+1],indices[k+2]],[indices[k+2],indices[k]]]:
			var key:=Vector2i(mini(pair[0],pair[1]),maxi(pair[0],pair[1]))
			edges[key]=int(edges.get(key,0))+1
	var boundary:=0
	for key in edges:
		if edges[key]==1:
			boundary+=1
		elif edges[key]!=2:
			push_error("Nonmanifold backdrop edge")
			quit(4)
			return
	if boundary!=edge+edge/8:
		push_error("Unexpected open backdrop seam")
		quit(5)
		return
	print("V012_TERRAIN_RESULT vertices=",vertices.size()," triangles=",indices.size()/3," nonvertical_normals=",changed," failures=0")
	quit(0)
