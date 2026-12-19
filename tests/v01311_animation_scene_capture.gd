extends SceneTree
## Render the Blender study on the existing valley map in an isolated test scene.
## This does not install the study in gameplay or mark it visually accepted.
const STUDY:="res://assets/studies/v01311/adult_male_animation_study.glb"
const Grounding=preload("res://src/people/animation/study_grounding.gd")
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var output:=OS.get_environment("V01311_CAPTURE_DIR")
	if output.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(1280,720)
	var menu:=load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu._create_map("valley")
	var page:Control
	for child in root.get_children():
		if child.get("seed_value")==128304:page=child as Control
	if page==null:
		quit(3)
		return
	var deadline:=Time.get_ticks_msec()+180000
	while (page.controller==null or not is_instance_valid(page.camp_life)) and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null or not is_instance_valid(page.camp_life):
		quit(4)
		return
	page.set_process(false)
	page.stream.ecosystem.speed=0.0
	page.stream.ecosystem.weather=0
	page.stream._apply_climate()
	var actor:Dictionary={}
	for a in page.camp_life.actors:
		if a.sex=="male" and a.stage=="adult":
			actor=a
			break
	if actor.is_empty():
		quit(5)
		return
	var body:MeshInstance3D=actor.body
	body.visible=false
	var study_path:=OS.get_environment("V01311_STUDY_PATH")
	if study_path.is_empty():study_path=STUDY
	var study:Node3D=(load(study_path) as PackedScene).instantiate()
	body.get_parent().add_child(study)
	study.position=body.position
	study.rotation=body.rotation
	var players:=study.find_children("*","AnimationPlayer",true,false)
	if players.size()!=1:
		quit(6)
		return
	var player:AnimationPlayer=players[0]
	# Keep each captured frame synchronized with the pose we explicitly seek.
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var grounder:Variant=null
	var study_base:=study.position
	var study_base_y:=study_base.y
	if OS.get_environment("V01311_GROUND_STUDY")=="1":
		var skels:=study.find_children("*","Skeleton3D",true,false)
		var mesh_nodes:=study.find_children("*","MeshInstance3D",true,false)
		if skels.size()!=1 or mesh_nodes.size()!=1:
			quit(8)
			return
		grounder=Grounding.new(mesh_nodes[0],skels[0])
	page.camera.fov=39.0
	var target:Vector2=actor.point
	page.controller.set_pose(target,3.2,0.65,deg_to_rad(22.0))
	for warmup in 20:
		page.controller.update(0.12,page.size.y)
		page.stream.focus=Vector3(target.x,page.controller.ground_elevation,target.y)
		await process_frame
	var index:=0
	var walk_only:=OS.get_environment("V01311_WALK_ONLY")=="1"
	var walk_clip:=OS.get_environment("V01311_WALK_CLIP")
	if walk_clip.is_empty():walk_clip="walk_study"
	var clips:=[walk_clip] if walk_only else ["idle_study",walk_clip]
	var move_speed:=float(OS.get_environment("V01311_ROOT_SPEED"))
	for clip in clips:
		player.play(clip)
		for frame in (25 if walk_only else 48):
			player.seek(float(frame)/24.0,true)
			if move_speed>0.0:
				study.position=study_base+study.basis.z.normalized()*move_speed*float(frame)/24.0
				var camera_target:=target+Vector2(study.position.x-study_base.x,study.position.z-study_base.z)
				page.controller.set_pose(camera_target,3.2,0.65,deg_to_rad(22.0))
				page.controller.update(1.0/24.0,page.size.y)
			if grounder!=null:study.position.y=study_base_y+grounder.root_offset()
			await process_frame
			await RenderingServer.frame_post_draw
			var image:Image=page.world_view.get_texture().get_image()
			if image==null or image.is_empty() or image.save_png(output.path_join("%04d.png"%index))!=OK:
				quit(7)
				return
			index+=1
	print("V01311_SCENE_CAPTURE frames=",index)
	page.queue_free()
	await process_frame
	quit(0)
