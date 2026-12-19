extends SceneTree
## Tests an isolated root correction only, not actual terrain or two-foot IK.
const Grounding=preload("res://src/people/animation/study_grounding.gd")
const PATH:="res://assets/studies/v01311/adult_male_corrective_study.glb"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var scene:Node=(load(PATH) as PackedScene).instantiate()
	root.add_child(scene)
	var player:AnimationPlayer=scene.find_children("*","AnimationPlayer",true,false)[0]
	var skeleton:Skeleton3D=scene.find_children("*","Skeleton3D",true,false)[0]
	var body:MeshInstance3D=scene.find_children("*","MeshInstance3D",true,false)[0]
	var grounder=Grounding.new(body,skeleton)
	var dense=Grounding.new(body,skeleton,true)
	var min_offset:=INF
	var max_offset:=-INF
	var max_error:=0.0
	var max_sample_error:=0.0
	var sparse_time_us:=0
	player.play("walk_study")
	for i in 97:
		player.seek((1.0+float(i)/4.0)/24.0,true)
		var start_us:=Time.get_ticks_usec()
		var offset:float=grounder.root_offset()
		sparse_time_us+=Time.get_ticks_usec()-start_us
		var low:float=grounder.rest_low-offset
		var dense_low:float=dense.current_low()
		max_sample_error=maxf(max_sample_error,absf(low-dense_low))
		if OS.get_environment("V01311_PRINT_SOLES")=="1":print("SOLE_SAMPLE ",i," sparse=",low," dense=",dense_low)
		min_offset=minf(min_offset,offset)
		max_offset=maxf(max_offset,offset)
		max_error=maxf(max_error,absf(low+offset-grounder.rest_low))
	var ok:bool=grounder.sample_count()>10 and is_finite(min_offset) and max_error<0.0001 and max_sample_error<0.002 and maxf(absf(min_offset),absf(max_offset))<0.15
	print("V01311_GROUNDING samples=97 sole_vertices=",grounder.sample_count()," dense_vertices=",dense.sample_count()," max_sampling_error_m=",max_sample_error," cloud_mean_us=",float(sparse_time_us)/97.0," rest_y=",grounder.rest_low," offsets_m=",Vector2(min_offset,max_offset)," max_floor_error_m=",max_error," result=",ok)
	scene.queue_free()
	await process_frame
	quit(0 if ok else 1)
