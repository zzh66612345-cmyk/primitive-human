extends SceneTree
const World := preload("res://src/map/world_data.gd")
const Catalog := preload("res://src/map/map_catalog.gd")
const Nature := preload("res://src/map/nature_meshes.gd")

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var world:=World.new(Catalog.settings("valley"),128304)
	world.generate(func(_p:float):pass)
	var inner:=0
	var outer:=0
	var first:=0
	var second:=0
	var trees:=0
	var failures:=0
	for chunk in world.populations:
		for kind in ["oak","pine"]:
			for p:Vector4 in chunk[kind]:
				trees+=1
				var strength:float=world.woodland_strength(p.x,p.z)
				if strength>0.65:
					inner+=1
					if p.x<0:
						first+=1
					else:
						second+=1
				elif strength<0.05:
					outer+=1
				if world.water_info(p.x,p.z).wet:
					failures+=1
	for kind in ["oak","pine"]:
		for mode in 3:
			var mesh:=Nature.solid_tree(kind,mode)
			var faces:=mesh.get_faces().size()/3
			var aabb:=mesh.get_aabb()
			if mesh.get_surface_count()!=2 or faces<20 or faces>[55,240,650][mode] or aabb.size.x<3.0 or aabb.size.z<3.0 or aabb.size.y<9.0:
				failures+=1
			print("V0122_TREE ",kind," mode=",mode," faces=",faces," size=",aabb.size)
	# Confirm both designed stands contain trees and the rest of the map stays populated.
	if first<65 or second<65 or outer<500:
		failures+=1
	print("V0122_WOODLAND_RESULT trees=",trees," dense=",inner," west=",first," east=",second," outside=",outer," failures=",failures)
	quit(failures)
