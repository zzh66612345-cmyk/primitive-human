extends SceneTree
const Person:=preload("res://src/people/camp_person.gd")
const Camp:=preload("res://src/people/camp_life.gd")
const Navigation:=preload("res://src/people/camp_navigation.gd")
class DryWorld:
	extends RefCounted
	var map_seed:=128304
	func water_info(_x:float,_z:float)->Dictionary:
		return {"wet":false}
	func normal_at(_x:float,_z:float)->Vector3:
		return Vector3.UP
class DryStream:
	extends Node3D
	var world:=DryWorld.new()
	var ecosystem:Node3D
	func ground_at_rendered(_x:float,_z:float)->float:
		return 0.0
class Climate:
	extends Node3D
	var weather:=0
	var _solid_cells:Dictionary={}
	func _collision_cell(_p:Vector2)->Vector2i:
		return Vector2i.ZERO
var failures:=0
func _initialize()->void:
	call_deferred("_run")
func check(condition:bool,label:String)->void:
	print("PASS " if condition else "FAIL ",label)
	if not condition:
		failures+=1
func _run()->void:
	var stream:=DryStream.new()
	root.add_child(stream)
	stream.ecosystem=Climate.new()
	stream.add_child(stream.ecosystem)
	var male:=MeshInstance3D.new()
	male.mesh=Person._source("male")
	stream.add_child(male)
	var female:=MeshInstance3D.new()
	female.mesh=Person._source("female")
	stream.add_child(female)
	var camp:=Camp.new()
	stream.add_child(camp)
	camp.setup(stream,Vector2.ZERO,male,female)
	var nav:=Navigation.new()
	var obstacle:=Vector3(5.2,0.0,0.85)
	var no_seats:Array[Vector2]=[]
	nav.configure(stream.world,Vector2.ZERO,[obstacle],no_seats)
	var start:=Vector2(3.0,0.0)
	var goal:=Vector2(8.0,0.0)
	check(not nav.segment_clear(start,goal,[]),"straight route blocked by real obstacle")
	var detour:=nav.route(start,goal,[])
	check(detour.size()>1,"A-star avoids obstacle rather than stopping")
	var safe_detour:=true
	var last:=start
	for point in detour:
		safe_detour=safe_detour and nav.segment_clear(last,point,[])
		last=point
	check(safe_detour and last.distance_to(goal)<0.01,"all detour segments clear and reach target")
	var blocking:Array[Vector2]=[Vector2(5.0,2.0)]
	check(not nav.segment_clear(Vector2(3.0,2.0),Vector2(8.0,2.0),blocking),"moving human blocks direct route")
	check(not nav.route(Vector2(3.0,2.0),Vector2(8.0,2.0),blocking).is_empty(),"route around another human")
	check(camp.actors.size()==2,"two default adults")
	var initial_sitter:Dictionary=camp.actors[1]
	var hip:int=initial_sitter.skeleton.find_bone("thigh_L")
	check(initial_sitter.state=="sit" and float(initial_sitter.sit)>0.99 and hip>=0 and absf(initial_sitter.skeleton.get_bone_pose_rotation(hip).dot(Quaternion.IDENTITY))<0.99,"initial seat occupant starts in seated pose")
	var seat:Node3D=camp.seats[1]
	var seat_pos:=Vector2(seat.position.x,seat.position.z)
	check(seat_pos.distance_to(camp.slots[2])>0.20,"seat offset leaves space for feet while rising")
	for a in camp.actors:
		var orig:=Person._source(a.sex)
		var body:MeshInstance3D=a.body
		check(orig.get_surface_count()==body.mesh.get_surface_count(),"adult five surfaces "+a.sex)
		var source_surfaces:Variant=orig.get("_surfaces")
		var rig_surfaces:Variant=body.mesh.get("_surfaces")
		if source_surfaces is Array and rig_surfaces is Array:
			for i in source_surfaces.size():
				check(source_surfaces[i].get("lods",[]).size()==rig_surfaces[i].get("lods",[]).size(),"source LOD count "+str(i))
		for s in orig.get_surface_count():
			check(orig.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]==body.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX],"original vertices "+a.sex+" "+str(s))
			check(orig.surface_get_material(s)==body.mesh.surface_get_material(s),"original material "+a.sex+" "+str(s))
		check(a.skeleton.get_bone_count()==39,"39 bones including cloth and separate digit joints "+a.sex)
		check(body.skin!=null and body.get_node_or_null(body.skeleton)!=null,"skin and skeleton resolve "+a.sex)
	for i in 30:
		camp.tick(0.05)
	check(camp.actors[1].sit>0.95,"sitting responds")
	camp.set_demo(true)
	check(camp.actors.size()==6,"six test actors")
	var starts:={}
	var max_move:={}
	for a in camp.actors:
		var body:MeshInstance3D=a.body
		var id:int=body.get_instance_id()
		starts[id]=a.point
		max_move[id]=0.0
		var height:=body.mesh.get_aabb().size.y*body.scale.y
		print("AGE ",a.sex,"/",a.stage," ",height)
		check(absf(height-float(Person.HEIGHTS[a.sex][a.stage]))<0.005,"age stature")
	var seen:={}
	var min_sep:=INF
	var safe:=true
	for step in 2200:
		camp.tick(0.05)
		for i in camp.actors.size():
			var a:Dictionary=camp.actors[i]
			var p:Vector2=a.point
			var id:int=a.body.get_instance_id()
			max_move[id]=maxf(max_move[id],p.distance_to(starts[id]))
			seen[a.state]=true
			safe=safe and p.length()>=Camp.MIN_FIRE_DISTANCE-0.002 and p.length()<=Camp.MAX_RADIUS+0.002
			for j in range(i):
				min_sep=minf(min_sep,p.distance_to(camp.actors[j].point))
	print("STATES ",seen," min=",min_sep," max_moves=",max_move)
	check(safe,"no fire crossing or outside navigation radius")
	check(camp.deliveries>0 and seen.has("pickup") and seen.has("to_drop") and seen.has("drop"),"real finite pickup carry delivery cycle")
	check(camp.deliveries<=camp.jobs.size(),"no duplicate or infinite spawned logs")
	print("GRIP_METRICS samples=",camp.grip_samples," max_error_m=",camp.grip_error_max," rejected=",camp.rejected_grasps," deliveries=",camp.deliveries)
	check(camp.grip_samples>100,"many held wood contact frames")
	check(camp.grip_error_max<0.040,"both hands remain within 4cm of wood grip surface")

	var fire_before:float=camp.fire_strength
	stream.ecosystem.weather=2
	for j in 120: camp.tick(0.05)
	check(camp.fire_strength<fire_before*0.60,"rain reduces flames")
	stream.ecosystem.weather=0
	for j in 120: camp.tick(0.05)
	check(camp.fire_strength>0.95,"dry weather restores fire strength")
	check(min_sep>=Navigation.BODY_GAP-0.01,"actor separation")
	check(seen.has("walk") and seen.has("sit") and seen.has("stand") and seen.has("gather") and seen.has("rise"),"all life behaviors")
	for id in max_move:
		check(max_move[id]>0.55,"character moves independently")
	camp.set_demo(false)
	await process_frame
	check(camp.actors.size()==2,"unload four temporary age variants")
	stream.queue_free()
	await process_frame
	print("CAMP_UNIT_RESULT failures=",failures)
	quit(1 if failures else 0)
