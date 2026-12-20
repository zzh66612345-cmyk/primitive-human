extends Node3D
## Settlement movement, shared seats, finite carrying jobs and weather-sensitive fire.
## Preserve the adult meshes, initial population, ecology and terrain generation.
const Person := preload("res://src/people/camp_person.gd")
const CC0Motion := preload("res://src/people/cc0_motion.gd")
const Navigation := preload("res://src/people/camp_navigation.gd")
var _cc0_trial_enabled:=OS.get_environment("PRIMITIVE_CC0_TRIAL")=="1"
var _cc0_idle_trial_enabled:=OS.get_environment("PRIMITIVE_CC0_IDLE_TRIAL")=="1"
var _cc0_carry_trial_enabled:=OS.get_environment("PRIMITIVE_CC0_CARRY_TRIAL")=="1"
var _cc0_seat_trial_enabled:=OS.get_environment("PRIMITIVE_CC0_SEAT_TRIAL")=="1"
const SLOT_RADIUS:=2.18
const MAX_RADIUS:=Navigation.RADIUS
const MIN_FIRE_DISTANCE:=Navigation.FIRE_CLEARANCE
const LABEL_FONT:=preload("res://assets/fonts/PrimitiveHumanUI.otf")
var stream:Node3D
var anchor:=Vector2.ZERO
var actors:Array[Dictionary]=[]
var slots:Array[Vector2]=[]
var fire:Node3D
var fire_light:OmniLight3D
var seats:Array[Node3D]=[]
var nav:=Navigation.new()
var jobs:Array[Dictionary]=[]
var fire_strength:=1.0
var deliveries:=0
var replans:=0
var grip_error_max:=0.0
var grip_samples:=0
var rejected_grasps:=0
var _label_age:=0.0
var demo:=false
var age:=0.0
var rng:=RandomNumberGenerator.new()

func setup(world_stream:Node3D,centre:Vector2,male:MeshInstance3D,female:MeshInstance3D)->void:
	stream=world_stream
	anchor=centre
	rng.seed=stream.world.map_seed+97135
	for i in 6:
		var a:=TAU*float(i)/6.0+0.18
		slots.append(anchor+Vector2(cos(a),sin(a))*SLOT_RADIUS)
	var obstacles:Array=[]
	var eco:Variant=stream.get("ecosystem")
	if is_instance_valid(eco):
		var cell:Vector2i=eco._collision_cell(anchor)
		for z in range(-5,6):
			for x in range(-5,6):
				obstacles.append_array(eco._solid_cells.get(cell+Vector2i(x,z),[]))
	nav.configure(stream.world,anchor,obstacles,slots)
	_make_fire()
	for i in [0,2,4]:
		_make_seat(i)
	_add_actor(male,"male","adult",1)
	if is_instance_valid(female):
		_add_actor(female,"female","adult",2)
	_make_jobs()
	var runtime:=get_tree().root.get_node_or_null("GameRuntime")
	if runtime!=null:
		runtime.log_event("INFO","营地","初始火堆和自主活动已启用")

func _material(color:Color,roughness:=0.9)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=roughness
	return m

func _mesh(parent:Node3D,geometry:Mesh,position:Vector3,material:Material)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=geometry
	node.material_override=material
	node.position=position
	parent.add_child(node)
	return node

func _log(parent:Node3D,position:Vector3,length:float,radius:float,yaw:float,color:Color)->MeshInstance3D:
	var cylinder:=CylinderMesh.new()
	cylinder.top_radius=radius*0.91
	cylinder.bottom_radius=radius
	cylinder.height=length
	cylinder.radial_segments=16
	cylinder.rings=2
	var log_mesh:=_mesh(parent,cylinder,position,_material(color))
	log_mesh.rotation=Vector3(0,yaw,PI*0.5)
	return log_mesh

func _make_seat(index:int)->void:
	var p:=slots[index]
	var seat:=Node3D.new()
	seat.name="LogSeat"+str(index)
	add_child(seat)
	seat.position=Vector3(p.x,stream.ground_at_rendered(p.x,p.y),p.y)
	var radial:Vector2=(p-anchor).normalized()
	var log:=_log(seat,Vector3(0,0.20,0),0.76,0.20,atan2(radial.x,radial.y),Color("#685037"))
	# Cylinders use local Y as their axis. Longitudinal bark and end grain
	# stay attached to the seat instead of adding world collision objects.
	for n in 10:
		var a:=float(n)*TAU/10.0
		var bark:=CylinderMesh.new()
		bark.top_radius=0.012
		bark.bottom_radius=0.016
		bark.height=0.71
		bark.radial_segments=5
		var q:=Vector3(cos(a)*0.187,0,sin(a)*0.187)
		_mesh(log,bark,q,_material(Color("#483827").lightened(rng.randf_range(0.0,0.12))))
	for sign_y:float in [-1.0,1.0]:
		for ring in 3:
			var cut:=CylinderMesh.new()
			cut.top_radius=0.164-float(ring)*0.045
			cut.bottom_radius=cut.top_radius
			cut.height=0.003
			cut.radial_segments=16
			_mesh(log,cut,Vector3(0,sign_y*(0.382+float(ring)*0.003),0),_material(Color("#b1895b").darkened(0.08*float(ring))))
	seats.append(seat)

func _make_fire()->void:
	fire=Node3D.new()
	fire.name="Campfire"
	add_child(fire)
	fire.position=Vector3(anchor.x,stream.ground_at_rendered(anchor.x,anchor.y),anchor.y)
	var ash_material:=_material(Color("#493a2d"))
	var ash:=CylinderMesh.new()
	ash.top_radius=0.46
	ash.bottom_radius=0.49
	ash.height=0.025
	ash.radial_segments=18
	_mesh(fire,ash,Vector3(0,0.012,0),ash_material)
	for i in 9:
		var a:=float(i)*TAU/9.0+rng.randf_range(-0.07,0.07)
		var rock:=SphereMesh.new()
		rock.radius=0.14
		rock.height=0.20
		rock.radial_segments=7
		rock.rings=4
		var v:=Vector3(cos(a)*0.47,0.071,sin(a)*0.47)
		var stone:=_mesh(fire,rock,v,_material(Color("#6d6a59").lightened(rng.randf_range(-0.10,0.08))))
		stone.scale=Vector3(rng.randf_range(0.80,1.20),rng.randf_range(0.74,1.0),rng.randf_range(0.8,1.2))
		stone.rotation.y=a
	for i in 4:
		_log(fire,Vector3(0,0.075+0.065*float(i),0),0.65,0.055,float(i)*PI/2.6,Color("#644028"))
	var coal:=SphereMesh.new()
	coal.radius=0.17
	coal.height=0.085
	coal.radial_segments=10
	coal.rings=5
	var glow:=_material(Color("#ff701f"))
	glow.emission_enabled=true
	glow.emission=Color("#ff5b18")
	glow.emission_energy_multiplier=1.7
	_mesh(fire,coal,Vector3(0,0.19,0),glow)
	_particles(false)
	_particles(true)
	fire_light=OmniLight3D.new()
	fire_light.position=Vector3(0,0.55,0)
	fire_light.light_color=Color("#ffa45c")
	fire_light.light_energy=1.25
	fire_light.omni_range=4.1
	fire_light.omni_attenuation=1.8
	fire_light.shadow_enabled=false
	fire.add_child(fire_light)

func _particle_texture(smoke:bool)->ImageTexture:
	var img:=Image.create(48,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 48:
			var u:float=(float(x)-23.5)/23.5
			var v:float=float(y)/63.0
			var width:=0.84 if smoke else lerpf(0.24,0.94,v)
			var edge:=1.0-smoothstep(0.12,1.0,absf(u)/width)
			var vertical:=sin(PI*clampf(v,0.0,1.0))
			var alpha:=edge*pow(maxf(0.0,vertical),0.75)
			img.set_pixel(x,y,Color(1,1,1,alpha*(0.42 if smoke else 0.92)))
	return ImageTexture.create_from_image(img)

func _particles(smoke:bool)->void:
	var p:=CPUParticles3D.new()
	p.name="Smoke" if smoke else "Flames"
	p.amount=14 if smoke else 31
	p.lifetime=2.25 if smoke else 0.86
	p.preprocess=p.lifetime
	p.position=Vector3(0,0.47 if smoke else 0.22,0)
	p.direction=Vector3(0.06 if smoke else 0.0,1,0.03)
	p.spread=12.0 if smoke else 20.0
	p.gravity=Vector3(0.08,0.02,0.0) if smoke else Vector3(0,0.18,0)
	p.initial_velocity_min=0.42 if smoke else 0.32
	p.initial_velocity_max=0.68 if smoke else 0.87
	p.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius=0.105 if smoke else 0.13
	p.scale_amount_min=0.58
	p.scale_amount_max=1.15
	var ramp:=Gradient.new()
	ramp.offsets=PackedFloat32Array([0.0,0.24,0.68,1.0])
	ramp.colors=PackedColorArray([Color(0.42,0.39,0.36,0.05),Color(0.48,0.46,0.44,0.44),Color(0.62,0.60,0.56,0.28),Color(0.68,0.67,0.65,0.0)]) if smoke else PackedColorArray([Color(1,0.89,0.40,0.32),Color(1,0.64,0.15,0.98),Color(1,0.19,0.025,0.82),Color(0.65,0.045,0.01,0.0)])
	p.color_ramp=ramp
	var quad:=QuadMesh.new()
	quad.size=Vector2(0.58,0.66) if smoke else Vector2(0.28,0.53)
	var m:=StandardMaterial3D.new()
	m.albedo_texture=_particle_texture(smoke)
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo=true
	quad.material=m
	p.mesh=quad
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.add_child(p)

func _add_actor(body:MeshInstance3D,sex:String,stage:String,slot:int,spawn_point:=Vector2.INF)->bool:
	if body==null:
		return false
	var ske:=body.get_node_or_null("CampSkeleton") as Skeleton3D
	if ske==null:
		ske=Person.attach(body,sex,stage)
	if body.get_parent()==null:
		add_child(body)
	var point:Vector2=slots[slot] if slot>=0 else spawn_point
	body.position=Vector3(point.x,0.0,point.y)
	var dir:Vector2=anchor-point
	body.rotation.y=atan2(dir.x,dir.y)
	var a:={"body":body,"skeleton":ske,"sex":sex,"stage":stage,"point":point,
		"target":point,"slot":slot,"goal_slot":-1,"depart_slot":-1,"state":"idle" if slot<0 else ("sit" if slot%2==0 else "stand"),
		"timer":rng.randf_range(3.3,7.3),"phase":0.0,"walk":0.0,"sit":0.0,"blocked":0.0,"replan_wait":0.0,
		"path":PackedVector2Array(),"waypoint":0,"velocity":Vector2.ZERO,"action":0.0,"job":-1,"bend":0.0,"carry":0.0,"grip_wait":0.0,"face_goal":body.rotation.y,
		"look":rng.randf_range(-0.65,0.65),"id":body.get_instance_id()}
	if _cc0_trial_enabled:a.motion_player=CC0Motion.attach(body)
	actors.append(a)
	# Occupants of log seats start seated, avoiding a standing overlap.
	if a.state=="sit":
		a.sit=1.0
		Person.pose(ske,0.0,0.0,1.0,stage,age+float(actors.size()-1))
	_ground_actor(a)
	return true

func _label(a:Dictionary)->void:
	var body:MeshInstance3D=a.body
	if body.has_node("AgeLabel"):
		return
	var label:=Label3D.new()
	label.name="AgeLabel"
	label.font=LABEL_FONT
	var prefix:String={"youth":"少年","adult":"成年","elder":"老年"}[a.stage]
	label.text=prefix+("男" if a.sex=="male" else "女")
	label.font_size=28
	label.pixel_size=0.0025
	label.outline_size=6
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test=false
	label.position.y=body.mesh.get_aabb().end.y+0.13
	body.add_child(label)

func set_demo(on:bool)->void:
	if on==demo:
		return
	demo=on
	if on:
		for kind in [["male","youth"],["female","youth"],["male","elder"],["female","elder"]]:
			var choice:=_free_slot(-1)
			if choice>=0:
				_add_actor(Person.create(kind[0],kind[1]),kind[0],kind[1],choice)
			else:
				# When adults have left their seats, use a dry free point rather
				# than failing to show one of the age/sex combinations.
				for attempt in 36:
					var a:=TAU*float(attempt)/36.0
					var point:=anchor+Vector2(cos(a),sin(a))*3.3
					if _safe(point,-1,-1):
						_add_actor(Person.create(kind[0],kind[1]),kind[0],kind[1],-1,point)
						break
		for a in actors:
			_label(a)
	else:
		for i in range(actors.size()-1,-1,-1):
			var a:Dictionary=actors[i]
			if a.stage!="adult":
				_release_job(a)
				a.body.queue_free()
				actors.remove_at(i)
			else:
				var label:Node=a.body.get_node_or_null("AgeLabel")
				if label!=null:
					label.queue_free()

func _free_slot(ignore:int,exclude:int=-1)->int:
	var start:=rng.randi_range(0,5)
	for shift in 6:
		var i:=posmod(start+shift,6)
		if i==exclude:
			continue
		var occupied:=false
		for j in actors.size():
			if j==ignore:
				continue
			var a:Dictionary=actors[j]
			if int(a.slot)==i or int(a.goal_slot)==i or (a.point as Vector2).distance_to(slots[i])<0.64:
				occupied=true
				break
		if not occupied and _dry(slots[i]):
			return i
	return -1

func _others(index:int)->Array[Vector2]:
	var result:Array[Vector2]=[]
	for i in actors.size():
		if i!=index:
			result.append(actors[i].point)
	return result

func _dry(point:Vector2)->bool:
	return nav.terrain_clear(point)

func _safe(point:Vector2,index:int,allowed_slot:int)->bool:
	var depart:int=actors[index].depart_slot if index>=0 else -1
	return nav.clear(point,_others(index),allowed_slot,depart)

func _plan(i:int,target:Vector2,state:String,slot:=-1)->bool:
	var a:Dictionary=actors[i]
	var previous:int=a.slot
	var depart:int=previous if previous>=0 else int(a.depart_slot)
	var path:=nav.route(a.point,target,_others(i),slot,depart)
	if path.is_empty():
		return false
	a.depart_slot=depart
	a.slot=-1
	a.target=target
	a.goal_slot=slot
	a.path=path
	a.waypoint=0
	a.state=state
	a.blocked=0.0
	a.replan_wait=0.0
	return true

func _release_job(a:Dictionary)->void:
	var index:int=a.job
	if index<0 or index>=jobs.size():
		a.job=-1
		return
	var job:Dictionary=jobs[index]
	if job.owner==a.id and not job.done:
		job.owner=-1
		if job.held:
			job.held=false
			job.source=a.point
			_place_job(job,job.source)
	a.job=-1
	a.carry=0.0

func _make_jobs()->void:
	# A finite collection task: actual pieces of firewood are brought from
	# different safe outdoor locations to a stockpile. No endless spawning.
	for i in 4:
		var source:=Vector2.INF
		var dest:=Vector2.INF
		for j in 36:
			var angle:=float(j)*TAU/36.0+float(i)*0.8
			var p:=anchor+Vector2(cos(angle),sin(angle))*float(5+i)
			if nav.clear(p,[]):
				source=p
				break
		for j in 36:
			var angle:=float(j)*TAU/36.0+2.3+float(i)*0.45
			var p:=anchor+Vector2(cos(angle),sin(angle))*3.55
			if nav.clear(p,[]):
				dest=p
				break
		if not source.is_finite() or not dest.is_finite():
			continue
		var node:=Node3D.new()
		node.name="Firewood"+str(i)
		add_child(node)
		# Grip calculations and the visible cylinder must share the same axis.
		# Keep the local cylinder on X; only the parent controls its world yaw.
		_log(node,Vector3.ZERO,0.36,0.043,0.0,Color("#6e5137"))
		var direction:Vector2=source-anchor
		var job:={"node":node,"source":source,"dest":dest,"owner":-1,"held":false,"done":false,"ground_yaw":atan2(direction.x,direction.y)}
		jobs.append(job)
		_place_job(job,source)

func _place_job(job:Dictionary,p:Vector2)->void:
	var node:Node3D=job.node
	node.position=Vector3(p.x,stream.ground_at_rendered(p.x,p.y)+0.055,p.y)
	node.rotation=Vector3(0,float(job.ground_yaw),0)

func _approach(i:int,p:Vector2,state:String,ground_yaw:float=INF)->bool:
	var start:Vector2=actors[i].point
	var dir:Vector2=(start-p).normalized()
	if dir.length_squared()<0.001:
		dir=Vector2.RIGHT
	if is_finite(ground_yaw):
		var normal:=Vector2(sin(ground_yaw),cos(ground_yaw))
		if normal.dot(dir)<0.0:normal=-normal
		dir=normal
	var reach:=0.39 if actors[i].stage=="youth" else 0.43
	for offset:float in [0.0,0.30,-0.30,PI,PI+0.30,PI-0.30,0.75,-0.75]:
		var goal:=p+dir.rotated(offset)*reach
		if _plan(i,goal,state):
			return true
	return false

func _assign_work(i:int)->bool:
	var a:Dictionary=actors[i]
	if a.stage=="elder" or a.job>=0:
		return false
	for j in jobs.size():
		var job:Dictionary=jobs[j]
		if job.done or job.owner!=-1:
			continue
		if _approach(i,job.source,"to_pickup",float(job.ground_yaw)):
			job.owner=a.id
			a.job=j
			return true
	return false

func _choose_walk(i:int)->void:
	var a:Dictionary=actors[i]
	if a.job>=0:
		_release_job(a)
	# Adults may collect one of the available pieces; elders favour resting.
	if rng.randf()<0.43 and _assign_work(i):
		return
	var old_slot:int=a.slot
	var slot:=-1
	if rng.randf()<(0.74 if a.stage=="elder" else 0.36):
		slot=_free_slot(i,old_slot)
	if slot>=0 and _plan(i,slots[slot],"gather",slot):
		return
	for attempt in 24:
		var angle:=rng.randf_range(0,TAU)
		var radius:=rng.randf_range(3.4,MAX_RADIUS-0.8)
		var target:=anchor+Vector2(cos(angle),sin(angle))*radius
		if target.distance_to(a.point)>1.5 and _plan(i,target,"walk"):
			return
	a.state="idle"
	a.timer=1.3
	a.goal_slot=-1

func _ground_actor(a:Dictionary)->void:
	var body:MeshInstance3D=a.body
	var p:Vector2=a.point
	# Blend a short visual step in front of a seat when sitting or rising.
	# Keep navigation coordinates unchanged and fade the offset on approach
	# or departure, so the adjustment does not teleport the moving actor.
	var seat_index: int = int(a.slot)
	var offset_weight:=0.0
	if seat_index>=0 and seat_index%2==0 and a.state in ["sit","rise"]:
		offset_weight=1.0-clampf(float(a.sit),0.0,1.0)
	else:
		seat_index=int(a.depart_slot) if int(a.depart_slot)>=0 else int(a.goal_slot)
		if seat_index>=0 and seat_index%2==0:
			offset_weight=clampf(1.0-p.distance_to(slots[seat_index])/0.70,0.0,1.0)
	if offset_weight>0.0:
		p+=(anchor-slots[seat_index]).normalized()*0.32*offset_weight
	var ground:float=stream.ground_at_rendered(p.x,p.y)
	for off in [Vector2(-0.11,0.10),Vector2(0.11,0.10),Vector2(0,0.26)]:
		var sample:Vector2=p+(off as Vector2).rotated(-body.rotation.y)
		ground=maxf(ground,stream.ground_at_rendered(sample.x,sample.y))
	body.position=Vector3(p.x,ground-body.mesh.get_aabb().position.y*body.scale.y,p.y)
	# The smaller characters cannot use the adult pelvis height on the same
	# 40cm seat. Raise them to the seat top instead of embedding their hips.
	if float(a.sit)>0.001 and int(a.slot)>=0 and int(a.slot)%2==0:
		var ske:Skeleton3D=a.skeleton
		ske.force_update_all_bone_transforms()
		var hip_y:float=(ske.global_transform*ske.get_bone_global_pose(0).origin).y
		var seat_hip:float=ground+0.40+float(Person.HEIGHTS[a.sex][a.stage])*0.073
		body.position.y+=maxf(0.0,seat_hip-hip_y)*smoothstep(0.0,1.0,float(a.sit))

func snap_ground()->void:
	for a in actors:
		_ground_actor(a)
	if is_instance_valid(fire):
		fire.position.y=stream.ground_at_rendered(anchor.x,anchor.y)
	for s in seats:
		s.position.y=stream.ground_at_rendered(s.position.x,s.position.z)

func _arrive(i:int)->void:
	var a:Dictionary=actors[i]
	var next:String=a.state
	a.velocity=Vector2.ZERO
	a.path=PackedVector2Array()
	var slot:int=a.goal_slot
	a.goal_slot=-1
	if slot>=0:
		a.slot=slot
		a.state="sit" if slot%2==0 else "stand"
		a.timer=rng.randf_range(6.0,12.0)
	elif next=="to_pickup" or next=="to_drop":
		a.state="pickup" if next=="to_pickup" else "drop"
		a.action=0.0
		a.grip_wait=0.0
	else:
		a.state="idle"
		a.timer=rng.randf_range(1.0,3.3)

func _move_actor(i:int,dt:float)->Vector2:
	var a:Dictionary=actors[i]
	var current:Vector2=a.point
	var path:PackedVector2Array=a.path
	var n:int=a.waypoint
	if n>=path.size():
		_arrive(i)
		return Vector2.ZERO
	var vector:=path[n]-current
	if vector.length()<0.10 and n+1<path.size():
		n+=1
		a.waypoint=n
		vector=path[n]-current
	if n==path.size()-1 and vector.length_squared()<0.00000001:
		_arrive(i)
		return Vector2.ZERO
	a.face_goal=atan2(vector.x,vector.y)
	var body:MeshInstance3D=a.body
	if absf(angle_difference(body.rotation.y,float(a.face_goal)))>deg_to_rad(48.0):
		a.velocity=Vector2.ZERO
		return Vector2.ZERO
	var speed:float=0.78 if a.stage=="elder" else (1.28 if a.stage=="youth" else 1.12)
	if a.job>=0 and jobs[a.job].held:
		speed*=0.82
	var target_speed:=speed
	if n==path.size()-1:
		target_speed=minf(speed,sqrt(maxf(0.0,vector.length())*3.2))
	var velocity:Vector2=(a.velocity as Vector2).move_toward(vector.normalized()*target_speed,dt*2.9)
	var step:=velocity*dt
	if step.length()>vector.length():
		step=vector
	var others:=_others(i)
	var moved:=Vector2.ZERO
	if nav.segment_clear(current,current+step,others,a.goal_slot,a.depart_slot):
		moved=step
	else:
		# Prefer right-hand yielding to oncoming inhabitants; keep the
		# same travel target and persistent path instead of oscillating.
		for angle:float in [0.65,-0.65,1.15,-1.15,1.57,-1.57]:
			var alt:=step.rotated(angle)*0.8
			if alt.dot(vector)>0.0 and absf(angle_difference(body.rotation.y,atan2(alt.x,alt.y)))<deg_to_rad(58.0) and nav.segment_clear(current,current+alt,others,a.goal_slot,a.depart_slot):
				moved=alt
				break
	a.point=current+moved
	if moved.length_squared()>0.000001:a.face_goal=atan2(moved.x,moved.y)
	a.velocity=moved/maxf(dt,0.001)
	if int(a.depart_slot)>=0 and (a.point as Vector2).distance_to(slots[int(a.depart_slot)])>0.95:
		a.depart_slot=-1
	# Arrive only after the normal collision-checked velocity step, never
	# teleport the remaining centimetres (especially apparent at 120 FPS).
	if n==path.size()-1 and (a.point as Vector2).distance_squared_to(path[n])<0.00000001:
		_arrive(i)
		return moved
	if moved.length()<dt*0.16:
		a.blocked=float(a.blocked)+dt
	else:
		a.blocked=maxf(0.0,float(a.blocked)-dt*0.25)
	# Replan against the live positions if local steering cannot progress.
	a.replan_wait=maxf(0.0,float(a.replan_wait)-dt)
	if a.blocked>0.65 and a.replan_wait<=0.0:
		# During a deadlock do not run A* every display frame. A 250 ms
		# retry is fast enough to react to moving bodies at walking pace.
		a.replan_wait=0.25
		replans+=1
		var route:=nav.route(a.point,a.target,others,a.goal_slot,a.depart_slot)
		if not route.is_empty():
			a.path=route
			a.waypoint=0
			a.blocked=0.0
		elif a.blocked>2.6:
			_release_job(a)
			a.goal_slot=-1
			a.state="idle"
			a.timer=rng.randf_range(0.45,1.15)
			a.blocked=0.0
			a.velocity=Vector2.ZERO
	return moved

const WORK_SECONDS:=2.6
const LOG_RADIUS:=0.043
# The IK target is the hand pivot, not the skin surface. Clearance accounts
# for the volume between this pivot and the deepest palm/finger vertices.
const GRIP_PALM_CLEARANCE:=0.045
const GRIP_SPAN:=0.105

func _work_action(i:int,dt:float)->void:
	var a:Dictionary=actors[i]
	var j:int=a.job
	if j<0 or j>=jobs.size():
		a.state="idle"
		a.timer=1.0
		return
	var job:Dictionary=jobs[j]
	var waiting:bool=(a.state=="pickup" and not job.held) or (a.state=="drop" and job.held)
	a.action=minf(float(a.action)+dt,WORK_SECONDS*(0.50 if waiting else 1.0))
	if waiting and float(a.action)>=WORK_SECONDS*0.50:
		a.grip_wait=float(a.grip_wait)+dt
	var t:float=float(a.action)/WORK_SECONDS
	a.bend=smoothstep(0.02,0.45,t)*(1.0-smoothstep(0.55,0.98,t))

func _carry_centre(body:MeshInstance3D)->Vector3:
	var b:=body.mesh.get_aabb()
	return body.global_transform*Vector3(0,b.position.y+b.size.y*0.60,b.size.y*0.205)

func _ground_centre(p:Vector2)->Vector3:
	return Vector3(p.x,stream.ground_at_rendered(p.x,p.y)+0.055,p.y)

func _grip_axis(yaw:float,body_yaw:float)->Vector3:
	var axis:=Vector3(cos(yaw),0,-sin(yaw))
	if axis.dot(Vector3(cos(body_yaw),0,-sin(body_yaw)))<0.0:axis=-axis
	return axis

func _minimum_log_y(a:Dictionary,centre:Vector3,axis:Vector3)->float:
	var ske:Skeleton3D=a.skeleton
	ske.force_update_all_bone_transforms()
	var scale_f:float=(a.body as Node3D).scale.x
	var result:float=-INF
	for side in 2:
		var arm:=8 if side==0 else 14
		var shoulder:Vector3=ske.global_transform*ske.get_bone_global_pose(arm).origin
		var target:=centre+axis*GRIP_SPAN*(-1.0 if side==0 else 1.0)
		var offset:Vector3=ske.global_transform.basis*(Person.grip_basis(side)*Person.palm_offset(ske))
		var wrist:=target-offset
		var reach:float=(ske.get_bone_rest(arm+1).origin.length()+ske.get_bone_rest(arm+2).origin.length())*scale_f-0.009
		var flat:=Vector2(wrist.x-shoulder.x,wrist.z-shoulder.z).length()
		var minimum:=shoulder.y-sqrt(maxf(0.0001,reach*reach-flat*flat))+offset.y-LOG_RADIUS-GRIP_PALM_CLEARANCE
		result=maxf(result,minimum)
	return result

func _apply_grip(a:Dictionary,centre:Vector3,yaw:float,amount:float)->float:
	var body:MeshInstance3D=a.body
	var ske:Skeleton3D=a.skeleton
	var axis:=_grip_axis(yaw,body.rotation.y)
	var err:=0.0
	for side in 2:
		var target:=centre+axis*GRIP_SPAN*(-1.0 if side==0 else 1.0)+Vector3.UP*(LOG_RADIUS+GRIP_PALM_CLEARANCE)
		err=maxf(err,Person.reach_hand(ske,side,target,amount))
	return err

func _animate_job(i:int)->void:
	var a:Dictionary=actors[i]
	if int(a.job)<0:return
	var job:Dictionary=jobs[int(a.job)]
	var body:MeshInstance3D=a.body
	var node:Node3D=job.node
	var carry:=_carry_centre(body)
	var yaw:=body.rotation.y
	var centre:=carry
	var amount:=1.0
	var working:bool=a.state in ["pickup","drop"]
	var t:float=clampf(float(a.action)/WORK_SECONDS,0.0,1.0)
	if working:
		var pick:bool=a.state=="pickup"
		var location:Vector2=job.source if pick else job.dest
		var ground:=_ground_centre(location)
		var ground_yaw:float=float(job.ground_yaw) if pick else body.rotation.y
		var blend:float=smoothstep(0.50,0.98,t) if pick else (1.0-smoothstep(0.02,0.50,t))
		centre=ground.lerp(carry,blend)
		# Lift away from the knees and swinging skirt before drawing the
		# wood inward; reverse that arc when setting it down.
		var forward:=body.global_transform.basis.z.normalized()
		centre+=forward*(float(Person.HEIGHTS[a.sex][a.stage])*0.065*sin(PI*blend))
		yaw=lerp_angle(ground_yaw,body.rotation.y,blend)
		amount=smoothstep(0.16,0.43,t) if pick else (1.0-smoothstep(0.60,0.88,t))
		if pick and not job.held:
			centre=ground
			yaw=ground_yaw
		elif not pick and not job.held:
			centre=ground
			yaw=float(job.ground_yaw)
		elif job.held:
			# A continuous reachable lift trajectory: do not make the arms chase a
			# separately animated prop, and never move the log before contact.
			centre.y=maxf(centre.y,_minimum_log_y(a,centre,_grip_axis(yaw,body.rotation.y)))
		var err:=_apply_grip(a,centre,yaw,amount)
		if t>=0.49 and pick and not job.held and err<=0.042:
			job.held=true
		if t>=0.49 and not pick and job.held and centre.distance_to(ground)<=0.045 and err<=0.042:
			job.held=false
			job.done=true
			job.owner=-1
			job.ground_yaw=yaw
			_place_job(job,job.dest)
			deliveries+=1
		if float(a.grip_wait)>1.2:
			rejected_grasps+=1
			_release_job(a)
			a.state="idle"
			a.timer=1.0
			a.bend=0.0
			return
		if job.held:
			node.global_position=centre
			node.rotation=Vector3(0,yaw,0)
			if amount>0.98:
				grip_samples+=1
				grip_error_max=maxf(grip_error_max,err)
		if t>=1.0:
			a.bend=0.0
			if pick and job.held and _approach(i,job.dest,"to_drop"):
				return
			_release_job(a)
			a.state="idle"
			a.timer=1.5
	elif job.held:
		var err:=_apply_grip(a,carry,yaw,1.0)
		node.global_position=carry
		node.rotation=Vector3(0,yaw,0)
		grip_samples+=1
		grip_error_max=maxf(grip_error_max,err)

func _weather(dt:float)->void:
	var eco:Variant=stream.get("ecosystem")
	var target:=1.0
	if is_instance_valid(eco):
		target=0.34 if eco.weather in [2,5] else (0.72 if eco.weather==4 else 1.0)
	fire_strength=move_toward(fire_strength,target,dt*0.18)
	fire_light.light_energy=(1.2+0.11*sin(age*11.0)+0.07*sin(age*17.3))*fire_strength
	var flames:=fire.get_node("Flames") as CPUParticles3D
	var smoke:=fire.get_node("Smoke") as CPUParticles3D
	flames.scale_amount_min=0.27+0.30*fire_strength
	flames.scale_amount_max=0.65+0.50*fire_strength
	flames.initial_velocity_max=0.25+0.62*fire_strength
	smoke.scale_amount_max=1.15+(1.0-fire_strength)*0.35

func tick(delta:float)->void:
	var dt:=minf(delta,0.075)
	age+=dt
	_weather(dt)
	for i in actors.size():
		var a:Dictionary=actors[i]
		var body:MeshInstance3D=a.body
		var desired_walk:=0.0
		var desired_sit:=1.0 if a.state=="sit" else 0.0
		var heading:=body.rotation.y
		if a.state in ["stand","sit","idle"]:
			a.timer=float(a.timer)-dt
			if a.state!="idle":
				var d:Vector2=anchor-(a.point as Vector2)
				heading=atan2(d.x,d.y)
			if float(a.timer)<=0.0:
				if a.state=="sit":
					a.state="rise"
					desired_sit=0.0
				else:
					_choose_walk(i)
		elif a.state=="rise":
			if float(a.sit)<0.025:
				_choose_walk(i)
		elif a.state in ["walk","gather","to_pickup","to_drop"]:
			var moved:=_move_actor(i,dt)
			heading=float(a.face_goal)
			if moved.length()>0.001:
				heading=atan2(moved.x,moved.y)
				desired_walk=clampf(moved.length()/maxf(dt,0.001)/(0.78 if a.stage=="elder" else 1.12),0.0,1.0)
				a.phase=fposmod(float(a.phase)+moved.length()*TAU/Person.stride_length(a.stage),TAU)
		elif a.state in ["pickup","drop"]:
			var job:Dictionary=jobs[int(a.job)]
			var p:Vector2=job.source if a.state=="pickup" else job.dest
			var d:=p-(a.point as Vector2)
			heading=atan2(d.x,d.y)
			_work_action(i,dt)
		a.walk=move_toward(float(a.walk),desired_walk,dt*3.0)
		a.sit=move_toward(float(a.sit),desired_sit,dt*1.25)
		var carrying:bool=a.job>=0 and jobs[int(a.job)].held
		a.carry=move_toward(float(a.carry),1.0 if carrying else 0.0,dt*3.0)
		body.rotation.y=rotate_toward(body.rotation.y,heading,dt*3.7)
		Person.pose(a.skeleton,float(a.phase),float(a.walk),float(a.sit),a.stage,age+float(i),float(a.bend),float(a.carry))
		if _cc0_trial_enabled and (not carrying or _cc0_carry_trial_enabled) and a.state in ["walk","gather","to_pickup","to_drop"]:
			CC0Motion.apply_walk(a.skeleton,a.motion_player,float(a.phase),float(a.walk),carrying)
		elif _cc0_trial_enabled and _cc0_seat_trial_enabled and a.state in ["sit","rise"]:
			CC0Motion.apply_seat(a.skeleton,a.motion_player,float(a.sit),a.state=="rise")
		elif _cc0_trial_enabled and _cc0_idle_trial_enabled and a.state in ["stand","idle"]:
			CC0Motion.apply_idle(a.skeleton,a.motion_player,age+float(i),1.0-float(a.walk))
		_ground_actor(a)
		_animate_job(i)
		var label:=body.get_node_or_null("AgeLabel") as Label3D
		if label!=null:
			label.position.y=body.mesh.get_aabb().end.y+0.13-float(a.sit)*0.19+float(i%3)*0.045
	_label_age+=dt
	if _label_age>0.4:
		_label_age=0.0
		for s in seats:
			s.position.y=stream.ground_at_rendered(s.position.x,s.position.z)

func _exit_tree()->void:
	actors.clear()
	jobs.clear()
	Person.clear_cache()

