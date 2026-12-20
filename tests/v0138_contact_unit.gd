extends SceneTree
## Test visible prop geometry, not only the mathematical grip target.
const Camp = preload("res://src/people/camp_life.gd")
const Person = preload("res://src/people/camp_person.gd")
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
var fails:=0
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:fails+=1
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var stream:=DryStream.new()
	root.add_child(stream)
	stream.ecosystem=Climate.new()
	stream.add_child(stream.ecosystem)
	var camp:=Camp.new()
	stream.add_child(camp)
	var male:=Person.create("male","adult")
	var female:=Person.create("female","adult")
	stream.add_child(male)
	stream.add_child(female)
	camp.setup(stream,Vector2.ZERO,male,female)
	camp.set_demo(true)
	for job in camp.jobs:
		var m:MeshInstance3D=job.node.get_child(0)
		var axis:=m.global_transform.basis.y.normalized()
		var expected:=Vector3(cos(float(job.ground_yaw)),0,-sin(float(job.ground_yaw)))
		check(absf(axis.dot(expected))>0.9999,"visible wood axes match actual intended grasp axis: "+str(job.node.name))
	var ids:={}
	var max_step_ratio:=0.0
	var max_axis_error:=0.0
	var max_surface_error:=0.0
	var min_body_gap:=INF
	var samples:=0
	var total:=0.0
	var steps:=0
	while total<150.0:
		# Mixed rates, including 120 FPS, 60 FPS, 30 FPS and short drops.
		var dt:float=[1.0/120,1.0/60,1.0/30,0.05][int(steps/200)%4]
		var before:Array[Vector2]=[]
		for a in camp.actors:before.append(a.point)
		camp.tick(dt)
		for i in camp.actors.size():
			var a:Dictionary=camp.actors[i]
			var p:Vector2=a.point
			var limit:=0.78 if a.stage=="elder" else (1.28 if a.stage=="youth" else 1.12)
			max_step_ratio=maxf(max_step_ratio,p.distance_to(before[i])/(limit*dt))
			for j in range(i):min_body_gap=minf(min_body_gap,p.distance_to(camp.actors[j].point))
			if a.job<0 or not camp.jobs[a.job].held or a.state in ["pickup","drop"]:continue
			var job:Dictionary=camp.jobs[a.job]
			var m:MeshInstance3D=job.node.get_child(0)
			var axis:=m.global_transform.basis.y.normalized()
			var expected:=Vector3(cos(float(job.node.rotation.y)),0,-sin(float(job.node.rotation.y)))
			max_axis_error=maxf(max_axis_error,1.0-absf(axis.dot(expected)))
			var centre:=m.global_position
			for side in 2:
				var palm:=Person.palm_world(a.skeleton,side)
				var along:float=(palm-centre).dot(axis)
				var radial:float=(palm-centre-axis*along).length()
				max_surface_error=maxf(max_surface_error,absf(radial-(Camp.LOG_RADIUS+Camp.GRIP_PALM_CLEARANCE)))
				ids[job.node.get_instance_id()]=true
				samples+=1
		total+=dt
		steps+=1
	print("CONTACT_METRICS ",{"steps":steps,"max_step_ratio":max_step_ratio,"axis_error":max_axis_error,"surface_error":max_surface_error,"samples":samples,"distinct_logs":ids.size(),"min_body_gap":min_body_gap,"deliveries":camp.deliveries})
	check(max_step_ratio<=1.025,"no final-position teleport across mixed frame rates")
	check(max_axis_error<0.0002,"moving logs keep actual visual axis aligned")
	check(max_surface_error<0.032,"hand pivots reach the intended clearance above the log")
	check(samples>100 and ids.size()==camp.jobs.size(),"all distinct logs actually carried")
	check(min_body_gap>=Camp.Navigation.BODY_GAP-0.01,"body clearance holds across frame rates")
	check(camp.deliveries==camp.jobs.size(),"all four logs genuinely delivered")
	# Deliberately make a live target unavailable: retry rate is bounded
	# instead of hundreds of path searches in a brief traffic jam.
	camp.set_demo(false)
	var a:Dictionary=camp.actors[0]
	var b:Dictionary=camp.actors[1]
	a.point=Vector2(5.0,0.0)
	b.point=Vector2(5.84,0.0)
	a.body.rotation.y=PI*0.5
	a.depart_slot=-1
	a.goal_slot=-1
	a.slot=-1
	a.path=PackedVector2Array([b.point])
	a.target=b.point
	a.waypoint=0
	a.blocked=0.0
	a.replan_wait=0.0
	a.velocity=Vector2.ZERO
	a.state="walk"
	var start_replans:int=camp.replans
	for frame in 192:camp._move_actor(0,1.0/120.0)
	var retries:int=camp.replans-start_replans
	print("BLOCKED_REPLAN_COUNT ",retries)
	check(retries>=2 and retries<=5,"temporarily blocked actor still retries but not each render frame")
	check((a.point as Vector2).distance_to(b.point)>=Camp.Navigation.BODY_GAP-0.001,"blocked actor never moves through another body")
	var ClockProbe:GDScript=load("res://tests/v0138_clock_probe.gd")
	if not ClockProbe.can_instantiate():
		quit(1)
		return
	for rate in [29.0,60.0,120.0]:
		var probe:Node3D=ClockProbe.new()
		var dt:float=1.0/rate
		var elapsed:=0.0
		for frame in int(rate*90):
			probe.advance(dt,Vector3.ZERO,1,0)
			elapsed+=dt
		var far_residual:float=probe.far_time+probe._distant_age-elapsed
		var near_residual:float=probe.near_time+probe._render_age-elapsed
		print("SIM_CLOCK ",rate," far residual=",far_residual," near residual=",near_residual)
		check(absf(far_residual)<0.001 and absf(near_residual)<0.001,"animal clocks do not double count fractional ticks at %s FPS"%rate)
		probe.free()
	stream.queue_free()
	await process_frame
	print("CONTACT_RESULT failures=",fails)
	quit(1 if fails else 0)
