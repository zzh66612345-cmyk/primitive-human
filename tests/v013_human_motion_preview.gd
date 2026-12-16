extends SceneTree
const Rig=preload("res://src/people/human_rig_prototype.gd")
const Motion=preload("res://src/people/human_motion_prototype.gd")
const Natural=preload("res://src/people/human_model_natural.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _check(ok:bool,label:String)->void:
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _run()->void:
	var output:=OS.get_environment("RIG_CAPTURE")
	if output.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var scene:=Node3D.new()
	root.add_child(scene)
	var world:=WorldEnvironment.new()
	world.environment=Environment.new()
	world.environment.background_mode=Environment.BG_COLOR
	world.environment.background_color=Color("#b5a79a")
	world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color=Color("#f0e6db")
	world.environment.ambient_light_energy=0.65
	scene.add_child(world)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-45,-30,0)
	sun.light_energy=0.8
	sun.shadow_enabled=true
	scene.add_child(sun)
	var floor_node:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(40,40)
	floor_node.mesh=plane
	var floor_material:=StandardMaterial3D.new()
	floor_material.albedo_color=Color("#716657")
	floor_node.material_override=floor_material
	scene.add_child(floor_node)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.15
	scene.add_child(camera)
	camera.make_current()
	camera.position=Vector3(0,1.12,5)
	camera.look_at(Vector3(0,0.88,0))
	for sex in Natural.SEXES:
		var lineup:=Node3D.new()
		scene.add_child(lineup)
		var actors:Array[Node3D]=[]
		for i in Natural.STAGES.size():
			var stage:String=Natural.STAGES[i]
			var actor:=Rig.build(sex,stage)
			lineup.add_child(actor)
			actor.position.x=(i-1)*1.05
			actors.append(actor)
			var player:=Motion.attach(actor)
			var sk:Skeleton3D=actor.get_node("Skeleton3D")
			for clip:String in Motion.CLIPS:
				_check(player.has_animation(clip),actor.name+" "+clip+" exists")
				var animation:=player.get_animation(clip)
				_check(animation.get_track_count()==18,actor.name+" "+clip+" tracks")
				player.play(clip)
				player.pause()
				player.seek(animation.length*(0.5 if clip=="crouch" else 0.25),true)
				sk.force_update_all_bone_transforms()
				var joint:=sk.find_bone("chest" if clip=="idle" else "thigh_L")
				var rotation:=sk.get_bone_pose_rotation(joint)
				_check(absf(rotation.angle_to(Quaternion.IDENTITY))>0.005,actor.name+" "+clip+" joint responds")
				player.stop()
				sk.reset_bone_poses()
			print("MOTION_CASE ",sex,"_",stage," clips=4")
		for clip:String in Motion.CLIPS:
			for actor in actors:
				var player:AnimationPlayer=actor.get_node("MotionPlayer")
				player.play(clip)
				player.pause()
				player.seek(Motion.CLIPS[clip]*(0.5 if clip=="crouch" else 0.25),true)
			for angle:float in [0.0,90.0]:
				for actor in actors:
					actor.rotation_degrees.y=angle
				for i in 4:
					await process_frame
				await RenderingServer.frame_post_draw
				var img:=root.get_texture().get_image()
				var label:String="%s-%s-%03d"%[sex,clip,int(angle)]
				_check(img!=null and not img.is_empty(),label+" capture")
				if img!=null and not img.is_empty():
					var colors:Dictionary={}
					for y in range(0,img.get_height(),20):
						for x in range(0,img.get_width(),20):
							colors[img.get_pixel(x,y).to_html(false)]=true
					_check(colors.size()>40,label+" nonblank")
					_check(img.save_png(output.path_join(label+".png"))==OK,label+" png")
		lineup.queue_free()
		await process_frame
	print("HUMAN_MOTION_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
