extends SceneTree
var Person:GDScript
var failures:=0
var capture_dir:=OS.get_environment("CAMP_CAPTURE")
func _initialize()->void:
	call_deferred("_run")
func check(ok:bool,what:String)->void:
	print("PASS " if ok else "FAIL ",what)
	if not ok:
		failures+=1
func _capture(page:Control,name:String)->void:
	if DisplayServer.get_name()=="headless" or capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var img:Image=page.world_view.get_texture().get_image()
	check(img!=null and not img.is_empty() and img.save_png(capture_dir.path_join(name+".png"))==OK,"capture "+name)
func _focus_capture(page:Control,target:Vector2,name:String,zoom:float=4.5)->void:
	if DisplayServer.get_name()=="headless" or capture_dir.is_empty():return
	var yaw:=0.85
	var focus_height:=0.9
	var eye_height:=1.65
	for actor in page.camp_life.actors:
		if (actor.point as Vector2).distance_to(target)<0.15:
			yaw=float(actor.body.rotation.y)+0.70
			if name=="motion-pickup":
				focus_height=0.37
				eye_height=0.95
			else:
				focus_height=float(Person.HEIGHTS[actor.sex][actor.stage])*0.55
			zoom=2.65
			break
	if name=="motion-live-cow":
		zoom=4.6
		for item in page.stream.ecosystem.records["cow"]:
			if Vector2(item.position.x,item.position.z).distance_to(target)<0.1:
				yaw=float(item.heading)+0.95
				break
	var ground:float=page.stream.ground_at_rendered(target.x,target.y)
	var eye_2d:=target+Vector2(sin(yaw),cos(yaw))*zoom
	var eye_ground:float=page.stream.ground_at_rendered(eye_2d.x,eye_2d.y)
	page.stream.focus=Vector3(target.x,ground,target.y)
	page.camera.near=0.025
	page.camera.global_position=Vector3(eye_2d.x,maxf(ground+eye_height,eye_ground+0.20),eye_2d.y)
	page.camera.look_at(Vector3(target.x,ground+focus_height,target.y),Vector3.UP)
	for frame in 6:await process_frame
	await _capture(page,name)

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	check(args.size()>=1,"resource pack supplied")
	for path in args:
		check(ProjectSettings.load_resource_pack(path,true),"mount "+path.get_file())
	var metadata:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
	check(metadata.get("version")=="V0.13.11" and metadata.get("base")=="V0.13","mounted V0.13.11 metadata")
	Person=load("res://src/people/camp_person.gd") as GDScript
	if Person==null or failures>0:
		quit(5)
		return
	root.size=Vector2i(1536,698)
	var menu:=load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	var page:Control
	for child in root.get_children():
		if child.get("seed_value")==128304:
			page=child as Control
			break
	if page==null:
		quit(2)
		return
	var deadline:=Time.get_ticks_msec()+180000
	while page.controller==null or not is_instance_valid(page.camp_life):
		await process_frame
		if Time.get_ticks_msec()>deadline:
			quit(3)
			return
	var camp:Node3D=page.camp_life
	page.stream.ecosystem.speed=0.0
	page.stream.ecosystem.weather=0
	page.stream._apply_climate()
	page.set_process(false)
	check(camp.actors.size()==2,"two adults at start")
	check(is_instance_valid(camp.fire) and is_instance_valid(camp.fire_light),"visible campfire and fire light")
	check(camp.fire.has_node("Flames") and camp.fire.has_node("Smoke"),"fire and smoke particles")
	for a in camp.actors:
		var model:MeshInstance3D=a.body
		var original:Mesh=Person._source(a.sex)
		check(original.get_surface_count()==model.mesh.get_surface_count(),"adult preserves all source materials")
		for surface in original.get_surface_count():
			check(original.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]==model.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX],"adult exact vertices "+a.sex+" "+str(surface))
			check(original.surface_get_material(surface)==model.mesh.surface_get_material(surface),"adult source material "+str(surface))
		check(a.skeleton.get_bone_count()==39 and model.skin!=null,"actual rig "+a.sex)
		check(absf(model.mesh.get_aabb().size.y*model.scale.y-float(Person.HEIGHTS[a.sex][a.stage]))<0.005,"adult metric height "+a.sex)
	for i in 30:
		camp.tick(0.05)
	page.controller.set_pose(camp.anchor,7.5,0.15,deg_to_rad(25.0))
	for i in 10:
		page.controller.update(0.05,page.size.y)
		page.stream.focus=Vector3(camp.anchor.x,page.controller.ground_elevation,camp.anchor.y)
		await process_frame
	check(float(camp.actors[1].sit)>0.8,"seated adult bends hips and knees")
	await _capture(page,"camp-two-adults")
	camp.set_demo(true)
	check(camp.actors.size()==6,"six age/sex combinations in test")
	var seen:={}
	for a in camp.actors:
		var model:MeshInstance3D=a.body
		var id:String=a.sex+"/"+a.stage
		check(not seen.has(id),"unique "+id)
		seen[id]=true
		var h:=model.mesh.get_aabb().size.y*model.scale.y
		print("AGE_MODEL ",id," m=",h)
		check(absf(h-float(Person.HEIGHTS[a.sex][a.stage]))<0.005,"age height "+id)
		check(model.has_node("AgeLabel"),"test age label "+id)
	for i in 24:
		camp.tick(0.05)
	await _capture(page,"camp-six-ages")
	var starts:={}
	var max_move:={}
	for a in camp.actors:
		starts[a.body.get_instance_id()]=a.point
		max_move[a.body.get_instance_id()]=0.0
	var states:={}
	var safe:=true
	var min_separation:=INF
	var captures:Dictionary={}
	var peak_step:=0.0
	var peak_axis_error:=0.0
	var peak_surface_error:=0.0
	var samples:=0
	for job in camp.jobs:
		var wood:MeshInstance3D=job.node.get_child(0)
		var expected:=Vector3(cos(float(job.ground_yaw)),0,-sin(float(job.ground_yaw)))
		check(absf(wood.global_transform.basis.y.normalized().dot(expected))>0.9999,"visible wood axis correct")
	for step in 2200:
		var before:Array[Vector2]=[]
		for a in camp.actors:before.append(a.point)
		camp.tick(0.05)
		for i in camp.actors.size():
			var a:Dictionary=camp.actors[i]
			states[a.state]=true
			var speed_limit:=0.78 if a.stage=="elder" else (1.28 if a.stage=="youth" else 1.12)
			peak_step=maxf(peak_step,(a.point as Vector2).distance_to(before[i])/(0.05*speed_limit))
			if a.job>=0 and camp.jobs[a.job].held and a.state=="to_drop":
				var job:Dictionary=camp.jobs[a.job]
				var wood:MeshInstance3D=job.node.get_child(0)
				var axis:Vector3=wood.global_transform.basis.y.normalized()
				var expected:=Vector3(cos(float(job.node.rotation.y)),0,-sin(float(job.node.rotation.y)))
				peak_axis_error=maxf(peak_axis_error,1.0-absf(axis.dot(expected)))
				for side in 2:
					var offset:Vector3=Person.palm_world(a.skeleton,side)-wood.global_position
					peak_surface_error=maxf(peak_surface_error,absf((offset-axis*offset.dot(axis)).length()-(camp.LOG_RADIUS+camp.GRIP_PALM_CLEARANCE)))
					samples+=1
			if not captures.has("walk") and a.state=="walk" and float(a.walk)>0.8:
				captures.walk=true
				await _focus_capture(page,a.point,"motion-walk",3.8)
			if not captures.has("pickup") and a.state=="pickup" and float(a.bend)>0.95 and a.job>=0 and camp.jobs[a.job].held:
				captures.pickup=true
				await _focus_capture(page,a.point,"motion-pickup",3.8)
			if not captures.has("carry") and a.state=="to_drop" and a.job>=0 and camp.jobs[a.job].held and float(a.walk)>0.5:
				captures.carry=true
				await _focus_capture(page,a.point,"motion-carry",3.8)
			var p:Vector2=a.point
			var id:int=a.body.get_instance_id()
			max_move[id]=maxf(max_move[id],p.distance_to(starts[id]))
			safe=safe and p.distance_to(camp.anchor)>=camp.MIN_FIRE_DISTANCE-0.002 and p.distance_to(camp.anchor)<=camp.MAX_RADIUS+0.002 and not page.stream.world.water_info(p.x,p.y).wet
			for j in range(i):
				min_separation=minf(min_separation,p.distance_to(camp.actors[j].point))
	print("LIVE_CONTACT samples=",samples," max_step_ratio=",peak_step," actual_axis_error=",peak_axis_error," actual_surface_error_m=",peak_surface_error)
	check(peak_step<=1.025,"no real map end-of-route jump")
	check(samples>100 and peak_axis_error<0.0002 and peak_surface_error<0.032,"grip pivots reach the intended wood clearance in real map")
	check(safe,"110s navigating dry terrain outside fire")
	check(min_separation>0.83,"no actor overlaps")
	print("CAMP_STATES ",states," min_sep=",min_separation," movement=",max_move)
	check(states.has("walk") and states.has("sit") and states.has("stand") and states.has("rise") and states.has("gather"),"walk, stand, sit, rise, gather all occur")
	for id in max_move:
		check(float(max_move[id])>0.55,"individual autonomously moves "+str(id))
	check(camp.deliveries>0,"firewood actually transported to stockpile")
	check(camp.grip_samples>100 and camp.grip_error_max<0.055,"actual map two-hand contact remains within 5.5cm")
	check(captures.has("walk") and captures.has("pickup") and captures.has("carry"),"walk crouch and carry evidence")
	print("LIVE_GRIP samples=",camp.grip_samples," max_error_m=",camp.grip_error_max," rejected=",camp.rejected_grasps)
	page.controller.set_pose(camp.anchor,24.0,0.15,deg_to_rad(36.0))
	for i in 10:
		page.controller.update(0.05,page.size.y)
		await process_frame
	await _capture(page,"camp-activity")
	# Real ecosystem instances, not the static animal review field.
	var eco:Node3D=page.stream.ecosystem
	for kind in eco.ANIMALS:
		var target:Vector3=eco.nearest(kind,Vector2(camp.anchor.x,camp.anchor.y))
		check(target!=Vector3.INF,"live animal location "+kind)
		if target==Vector3.INF:
			continue
		eco.camera_eye=target+Vector3(0,3,0)
		eco.advance(0.2,target,3)
		var valid:=true
		for visual in eco.rendered_instances[kind]:
			valid=valid and int(visual.stage)==eco.age_stage(eco.records[kind][visual.index])
		check(valid and eco.visible_mesh_count(kind)>0,"live reviewed mesh and age binding "+kind)
	var cow_target:Vector3=eco.nearest("cow",camp.anchor)
	if cow_target.is_finite():
		eco.camera_eye=cow_target+Vector3(0,3,0)
		eco.advance(0.2,cow_target,3)
		await _focus_capture(page,Vector2(cow_target.x,cow_target.z),"motion-live-cow",6.0)
	camp.set_demo(false)
	await process_frame
	check(camp.actors.size()==2,"age preview removes only temporary four")
	page._toggle_people()
	await process_frame
	check(page.people_preview==null and page.female_preview==null and page.camp_life==null,"hide camp and actors")
	page._toggle_people()
	await process_frame
	check(is_instance_valid(page.camp_life) and page.camp_life.actors.size()==2,"restore camp default pair")
	page._return()
	await process_frame
	print("CAMP_LIFE_RESULT failures=",failures)
	quit(0 if failures==0 else 1)


