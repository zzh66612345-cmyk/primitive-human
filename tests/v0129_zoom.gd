extends SceneTree
## Measure the projected silhouette from actual rendered pixels, in both zoom directions.
const Models := preload("res://tests/v0129_models.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size = Vector2i(640,360)
	var models := Models.new()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 38
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0,1,0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	camera.environment = env
	camera.make_current()
	var failed := 0
	for key in Models.KEYS:
		var actor := models.batch(key,[Transform3D.IDENTITY])
		root.add_child(actor)
		var box := actor.multimesh.mesh.get_aabb()
		var normalized := []
		var coverage := {}
		for step in range(25):
			var i := 12-absi(12-step)
			var distance := box.size.y*1.95*pow(1.25,i)
			camera.position = box.get_center()+Vector3(.61,.2,1).normalized()*distance
			camera.look_at(box.get_center())
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var pixels := 0
			for y in image.get_height():
				for x in image.get_width():
					if image.get_pixel(x,y).g < .98:
						pixels += 1
			if pixels<8 or (i in coverage and coverage[i] != pixels):
				failed += 1
			coverage[i] = pixels
			normalized.append(pixels*distance*distance)
		var ratio: float = normalized.max()/maxf(normalized.min(),.01)
		print("ZOOM ",key," coverage=",coverage," normalized max/min=",ratio)
		if ratio>1.55:
			failed += 1
		actor.free()
	print("ZOOM failures=",failed)
	quit(failed)
