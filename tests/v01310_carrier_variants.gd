extends SceneTree
## Exercise the real job scheduler separately for each non-elder character.
const Camp=preload("res://src/people/camp_life.gd")
const Person=preload("res://src/people/camp_person.gd")
class DryWorld:
	extends RefCounted
	var map_seed:=128304
	func water_info(_x:float,_z:float)->Dictionary:return {"wet":false}
	func normal_at(_x:float,_z:float)->Vector3:return Vector3.UP
class DryStream:
	extends Node3D
	var world:=DryWorld.new()
	var ecosystem:Node3D
	func ground_at_rendered(_x:float,_z:float)->float:return 0.0
class Climate:
	extends Node3D
	var weather:=0
	var _solid_cells:Dictionary={}
	func _collision_cell(_p:Vector2)->Vector2i:return Vector2i.ZERO
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var failures:=0
	for sex in ["male","female"]:
		for stage in ["adult","youth"]:
			var stream=DryStream.new()
			root.add_child(stream)
			stream.ecosystem=Climate.new()
			stream.add_child(stream.ecosystem)
			var camp=Camp.new()
			stream.add_child(camp)
			var male=Person.create("male","adult")
			var female=Person.create("female","adult")
			stream.add_child(male)
			stream.add_child(female)
			camp.setup(stream,Vector2.ZERO,male,female)
			camp.set_demo(true)
			var selected:=-1
			for i in camp.actors.size():
				var actor:Dictionary=camp.actors[i]
				actor.state="stand"
				actor.timer=10000.0
				if actor.sex==sex and actor.stage==stage:selected=i
			if selected<0 or not camp._assign_work(selected):
				print("CARRIER_VARIANT_FAIL ",sex,"/",stage," could not assign work")
				failures+=1
			else:
				var seen:Dictionary={}
				for frame in 3600:
					camp.tick(1.0/24.0)
					var a:Dictionary=camp.actors[selected]
					if a.job>=0 and camp.jobs[a.job].held:
						seen[a.state]=seen.get(a.state,0)+1
					if camp.deliveries>0:break
				var ok:bool=camp.deliveries>0 and seen.get("pickup",0)>0 and seen.get("to_drop",0)>0 and seen.get("drop",0)>0 and camp.grip_error_max<0.040
				print("CARRIER_VARIANT ",sex,"/",stage," held=",seen," deliveries=",camp.deliveries," max_grip_error_m=",camp.grip_error_max," result=",ok)
				if not ok:failures+=1
			stream.queue_free()
			await process_frame
	print("CARRIER_VARIANTS_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
