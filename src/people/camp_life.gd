extends Node3D
## A self-contained first camp inside the existing dry start clearing.
## No terrain/forest generation changes, new citizens, or resource system.
const Person := preload("res://src/people/camp_person.gd")
const SLOT_RADIUS:=1.68
const MAX_RADIUS:=3.04
const MIN_FIRE_DISTANCE:=1.19
const LABEL_FONT:=preload("res://assets/fonts/PrimitiveHumanUI.otf")
var stream:Node3D
var anchor:=Vector2.ZERO
var actors:Array[Dictionary]=[]
var slots:Array[Vector2]=[]
var fire:Node3D
var fire_light:OmniLight3D
var seats:Array[Node3D]=[]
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
	_make_fire()
	for i in [0,2,4]:
		_make_seat(i)
	_add_actor(male,"male","adult",1)
	if is_instance_valid(female):
		_add_actor(female,"female","adult",2)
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
	cylinder.radial_segments=9
	cylinder.rings=1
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
	_log(seat,Vector3(0,0.20,0),0.70,0.20,atan2(radial.x,radial.y),Color("#685037"))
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
		"timer":rng.randf_range(3.3,7.3),"phase":0.0,"walk":0.0,"sit":0.0,"blocked":0.0}
	actors.append(a)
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
	label.font_size=32
	label.pixel_size=0.003
	label.outline_size=6
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test=false
	label.position.y=body.mesh.get_aabb().end.y+0.20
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
					var point:=anchor+Vector2(cos(a),sin(a))*2.70
					if _safe(point,-1,-1):
						_add_actor(Person.create(kind[0],kind[1]),kind[0],kind[1],-1,point)
						break
		for a in actors:
			_label(a)
	else:
		for i in range(actors.size()-1,-1,-1):
			var a:Dictionary=actors[i]
			if a.stage!="adult":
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

func _dry(point:Vector2)->bool:
	return point.distance_to(anchor)<MAX_RADIUS and point.distance_to(anchor)>MIN_FIRE_DISTANCE and not stream.world.water_info(point.x,point.y).wet and stream.world.normal_at(point.x,point.y).y>0.97

func _safe(point:Vector2,index:int,allowed_slot:int)->bool:
	if not _dry(point):
		return false
	for i in actors.size():
		if i==index:
			continue
		if point.distance_to(actors[i].point)<0.62:
			return false
	for s in [0,2,4]:
		if s!=allowed_slot and (index<0 or s!=int(actors[index].depart_slot)) and point.distance_to(slots[s])<0.40:
			return false
	return true

func _choose_walk(i:int)->void:
	var a:Dictionary=actors[i]
	var old_slot:int=a.slot
	if old_slot>=0:
		a.depart_slot=old_slot
	a.slot=-1
	var slot:=-1
	if rng.randf()<0.56:
		slot=_free_slot(i,old_slot)
	if slot>=0:
		a.goal_slot=slot
		a.target=slots[slot]
		a.state="gather"
		a.blocked=0.0
		return
	for attempt in 30:
		var angle:=rng.randf_range(0,TAU)
		var radius:=rng.randf_range(1.95,MAX_RADIUS-0.13)
		var target:=anchor+Vector2(cos(angle),sin(angle))*radius
		if _safe(target,i,-1) and target.distance_to(a.point)>0.80:
			a.goal_slot=-1
			a.target=target
			a.state="walk"
			a.blocked=0.0
			return
	a.state="idle"
	a.timer=1.1
	a.goal_slot=-1

func _ground_actor(a:Dictionary)->void:
	var body:MeshInstance3D=a.body
	var p:Vector2=a.point
	var ground:float=stream.ground_at_rendered(p.x,p.y)
	for off in [Vector2(-0.11,0.10),Vector2(0.11,0.10),Vector2(0,0.26)]:
		var sample:Vector2=p+(off as Vector2).rotated(-body.rotation.y)
		ground=maxf(ground,stream.ground_at_rendered(sample.x,sample.y))
	body.position=Vector3(p.x,ground-body.mesh.get_aabb().position.y*body.scale.y,p.y)

func snap_ground()->void:
	for a in actors:
		_ground_actor(a)
	if is_instance_valid(fire):
		fire.position.y=stream.ground_at_rendered(anchor.x,anchor.y)
	for s in seats:
		s.position.y=stream.ground_at_rendered(s.position.x,s.position.z)

func tick(delta:float)->void:
	var dt:=minf(delta,0.075)
	age+=dt
	fire_light.light_energy=1.2+0.11*sin(age*11.0)+0.07*sin(age*17.3)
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
		elif a.state in ["walk","gather"]:
			var current:Vector2=a.point
			var target:Vector2=a.target
			var vector:=target-current
			if vector.length()<0.07:
				a.point=target
				var s:int=a.goal_slot
				if s>=0:
					a.slot=s
					a.state="sit" if s%2==0 else "stand"
					a.timer=rng.randf_range(6.0,12.0)
				else:
					a.state="idle"
					a.timer=rng.randf_range(1.1,3.8)
				a.goal_slot=-1
			else:
				var speed:float=0.66 if a.stage=="elder" else (1.10 if a.stage=="youth" else 0.91)
				var direction:=vector.normalized()
				var potential:=current+direction*minf(vector.length(),speed*dt)
				# Follow a tangential route if a straight line would cross the fire/another inhabitant.
				var allowed:int=a.goal_slot
				if not _safe(potential,i,allowed):
					var radial:Vector2=(current-anchor).normalized()
					var tangent:=Vector2(-radial.y,radial.x)
					if tangent.dot(direction)<0.0:
						tangent=-tangent
					for alternative in [tangent,(tangent+radial*0.65).normalized(),-tangent,radial]:
						var step:Vector2=current+(alternative as Vector2)*speed*dt
						if _safe(step,i,allowed):
							potential=step
							break
				if _safe(potential,i,allowed):
					var moved:=potential-current
					a.point=potential
					if int(a.depart_slot)>=0 and potential.distance_to(slots[int(a.depart_slot)])>0.48:
						a.depart_slot=-1
					a.blocked=0.0
					heading=atan2(moved.x,moved.y)
					desired_walk=1.0
					a.phase=float(a.phase)+moved.length()*TAU/(0.85 if a.stage=="elder" else 1.12)
				else:
					a.blocked=float(a.blocked)+dt
					if float(a.blocked)>0.60:
						_choose_walk(i)
		a.walk=move_toward(float(a.walk),desired_walk,dt*4.0)
		a.sit=move_toward(float(a.sit),desired_sit,dt*1.9)
		body.rotation.y=lerp_angle(body.rotation.y,heading,1.0-exp(-dt*6.0))
		Person.pose(a.skeleton,float(a.phase),float(a.walk),float(a.sit),a.stage,age+float(i))
	snap_ground()

func _exit_tree()->void:
	actors.clear()
	Person.clear_cache()
