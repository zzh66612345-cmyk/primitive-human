extends SceneTree

const Catalog := preload("res://src/map/map_catalog.gd")
const World := preload("res://src/map/world_data.gd")
const Ground := preload("res://src/map/terrain_mesh.gd")
const Nature := preload("res://src/map/nature_meshes.gd")
const Save := preload("res://src/map/map_save.gd")
var errors := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(value: bool, label: String) -> void:
	print("PASS " if value else "FAIL ", label)
	if not value:
		errors += 1

func _run() -> void:
	for kind in ["oak","pine","shrub"]:
		var low: ArrayMesh = Nature.prototype(kind,false)
		var high: ArrayMesh = Nature.prototype(kind,true)
		var low_count: int = low.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
		var high_count: int = high.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
		expect(low_count > 0 and high_count > low_count and high_count < 16000, "branch/leaf LOD vertex budget "+kind)
	var menu := load("res://src/ui/menu.tscn").instantiate() as Control
	root.add_child(menu)
	await process_frame
	menu.main_panel.get_child(1).pressed.emit()
	expect(menu.map_setup.visible and menu.map_setup.cards.size() == 1 and menu.map_setup.selected_id == "valley", "new game opens only the real valley preview")
	menu.map_setup.confirm_button.pressed.emit()
	var page: Control
	for child in root.get_children():
		if child.get("seed_value") == 128304:
			page = child as Control
			break
	if page == null:
		expect(false, "map loading screen created")
		quit(errors)
		return
	var deadline := Time.get_ticks_msec() + 120000
	var peak_progress := 0.0
	while page.controller == null and Time.get_ticks_msec() < deadline:
		await process_frame
		peak_progress = maxf(peak_progress, page.progress.value)
	expect(page.controller != null and peak_progress == 100.0 and not page.load_screen.visible, "actual chunk progress reaches 100 and enters 3D")
	if page.controller == null:
		quit(1)
		return
	var world: RefCounted = page.stream.world
	expect(world.config.size_metres == 4000 and page.stream.chunks.size() == 256, "4,000 × 4,000 m and 256 chunks")
	var adult := page.people_preview as MeshInstance3D
	expect(is_instance_valid(adult) and adult.mesh != null,"approved adult male is present when the map opens")
	if is_instance_valid(adult):
		expect(adult.has_node("CampSkeleton") and adult.name=="ValleyAdultMale","approved adult has an actual skeletal rig")
		expect(is_instance_valid(page.camp_life) and page.camp_life.actors.size()==2 and is_instance_valid(page.camp_life.fire),"only two adult citizens and their initial fire")
		var at:=adult.position
		expect(not world.water_info(at.x,at.z).wet,"adult stands on dry land")
		page.people_button.pressed.emit()
		expect(page.people_preview==null,"hide adult male")
		await process_frame
	var eco: Node3D = page.stream.ecosystem
	expect(eco != null and eco.records.size() == 12, "twelve natural species")
	if eco != null:
		expect(eco.season==0 and eco.day<1.0,"new map starts on spring day one")
		for kind in eco.records:
			expect(eco.records[kind].size() > 0, "species present " + kind)
			var correct_habitat := true
			for individual in eco.records[kind]:
				var p: Vector3 = individual.position
				correct_habitat = correct_habitat and (world.water_info(p.x,p.z).wet == (kind == "fish"))
			expect(correct_habitat, "land or water placement " + kind)
			if kind!="fish" and not eco.records[kind].is_empty():
				var p: Vector3=eco.records[kind][0].position
				var rendered: Vector3=eco.display_position(kind,p)
				var floor_y: float=page.stream.ground_at_rendered(p.x,p.z)
				expect(absf(rendered.y-floor_y-0.018)<0.002,"species follows current rendered ground "+kind)
		var original_count: int = eco.total_count()
		expect(original_count>=2000,"expanded population across twelve species")
		for kind in eco.ANIMALS:
			var ages:Dictionary={}
			var group_counts:Dictionary={}
			for item in eco.records[kind]:
				ages[eco.age_stage(item)]=true
				group_counts[item.group]=int(group_counts.get(item.group,0))+1
			expect(ages.size()==3 and group_counts.size()>1,"three age stages and multiple groups "+kind)
			var info:Dictionary=eco.individual_info(kind,0)
			expect(info.health>0 and info.health<=info.max_health,"individual health "+kind)
		# Verify swept movement cannot pass through an explicitly placed obstacle.
		eco._rebuild_animal_cells()
		var pig:Dictionary=eco.records["pig"][0]
		var p:Vector3=pig.position
		var cell:Vector2i=eco._collision_cell(Vector2(p.x,p.z))
		var obstacle_backup:Array=eco._solid_cells.get(cell,[]).duplicate()
		var inserted:Array=obstacle_backup.duplicate()
		inserted.append(Vector3(p.x,p.z,1.8))
		eco._solid_cells[cell]=inserted
		expect(eco._walk_candidate("pig",pig,0.0,0.8)==Vector3.INF,"swept animal path rejects solid obstacle")
		eco._solid_cells[cell]=obstacle_backup
		expect(not eco._space_clear(Vector2(p.x,p.z),0.4,"",false),"animal body occupies collision cell")
		var before_positions:Dictionary={}
		for kind in eco.ANIMALS:
			before_positions[kind]=[]
			for item in eco.records[kind]:
				before_positions[kind].append(item.position)
		for tick in 5:
			eco._move_animals(0.25,true)
			eco._move_animals(0.25,false)
		eco._rebuild_animal_cells()
		var moved:=0
		var clear:=true
		for kind in eco.ANIMALS:
			for i in eco.records[kind].size():
				var item:Dictionary=eco.records[kind][i]
				var q:Vector3=item.position
				if q.distance_squared_to(before_positions[kind][i])>0.0001:
					moved+=1
					var key:String="%s:%d"%[kind,int(item.id)]
					clear=clear and eco._space_clear(Vector2(q.x,q.z),float(eco.BODY_RADIUS[kind])*eco.individual_scale(kind,item),key,kind=="fish")
		expect(moved>0 and clear,"herds move without body overlap or solid obstacle penetration")
		page._select_individual("pig",0)
		expect(page.individual_panel.visible and page.individual_name.text.contains("猪") and page.individual_health.visible,"selected animal information panel")
		page._clear_individual()
		expect(not page.individual_panel.visible,"close individual information")
		eco.records["pig"][0].health_ratio=0.64
		for kind in eco.records:
			var target: Vector3 = eco.nearest(kind, Vector2.ZERO)
			expect(target != Vector3.INF, "species can be located " + kind)
			if target != Vector3.INF:
				eco.advance(0.2,target,3)
				expect(int(eco.visible_counts.get(kind,0)) > 0 and eco.visible_mesh_count(kind) > 0, "species has visible mesh instances " + kind)
		var lod_target:Vector3=eco.records["pig"][0].position
		var previous_pigs:Array=eco.records["pig"]
		var previous_age:float=previous_pigs[0].born_day
		var previous_heading:float=previous_pigs[0].heading
		eco.records["pig"]=[previous_pigs[0]]
		var previous_eye:Vector3=eco.camera_eye
		var previous_focus:Vector3=eco._focus
		var previous_quality:int=eco._quality
		eco._focus=lod_target
		eco._quality=3
		for stage_index in 3:
			eco.records["pig"][0].born_day=eco.day-[10.0,100.0,700.0][stage_index]
			for lod_index in 3:
				eco.camera_eye=lod_target+Vector3(0,[2.5,40.0,100.0][lod_index],0)
				eco._render_animals("pig",620.0)
				var found:=false
				for visual in eco.rendered_instances["pig"]:
					if int(visual.index)==0:
						found=int(visual.stage)==stage_index and int(visual.lod)==lod_index
				expect(found,"actual pig record selects age %d LOD %d"%[stage_index,lod_index])
		# Check the actual MultiMesh pose between simulation ticks, not only
		# the mathematical interpolation helper.
		eco.camera_eye=lod_target+Vector3(0,3,0)
		eco.visual_motion.erase("pig:%d"%int(eco.records["pig"][0].id))
		eco.records["pig"][0].position=lod_target
		eco.records["pig"][0].heading=0.0
		eco._render_animals("pig",620.0)
		var start_visual:Dictionary=eco.rendered_instances["pig"][0]
		var start_pose:Vector3=start_visual.pose.origin
		eco.records["pig"][0].position=lod_target+Vector3(0,0,0.20)
		eco._render_animals("pig",620.0)
		eco._animate_animals(0.04)
		var live_visual:Dictionary=eco.rendered_instances["pig"][0]
		var live_step:float=live_visual.pose.origin.z-start_pose.z
		expect(live_step>0.01 and live_step<0.15,"actual live pig renders intermediate positions instead of jumping")
		expect(live_visual.pose.basis.z.normalized().dot(Vector3.BACK)>0.95,"actual mesh faces forward along motion")
		eco.records["pig"][0].position=lod_target
		eco.reset_visuals()
		previous_pigs[0].born_day=previous_age
		previous_pigs[0].heading=previous_heading
		eco.records["pig"]=previous_pigs
		eco.camera_eye=previous_eye
		eco._focus=previous_focus
		eco._quality=previous_quality
		eco._render()
		eco.speed = 0.0
		for season in 4:
			eco.set_day(season * 30.0)
			expect(eco.season == season and eco.total_count() == original_count, "season advances without deleting species")
		expect(eco.stage("apple") == "落叶休眠" and eco.stage("wheat") == "种子休眠", "winter phenology")
		eco.set_day(120.0)
		expect(eco.season == 0 and eco.stage("apple") == "开花", "annual cycle and spring regrowth")
		eco.set_day(90.0)
		var winter_weather := true
		for slot in 12:
			eco.next_weather()
			winter_weather = winter_weather and eco.weather in [0,1,3,4]
		expect(winter_weather, "winter weather distribution")
		eco.set_day(0.0)
		eco.speed = 1.0
	var population: Array = world.populations.duplicate(true)
	var clone := World.new(Catalog.settings("valley"), 128304)
	clone.generate(func(_fraction: float): pass)
	expect(world.heights == clone.heights and world.populations == clone.populations, "same seed and generator reproduce terrain and ecology")
	var other := World.new(Catalog.settings("valley"), 128305)
	other.generate(func(_fraction: float): pass)
	expect(world.heights != other.heights, "different seeds generate different terrain")
	var last := INF
	var flooded := true
	var dry_shores := true
	for zi in range(-1995, 1996, 10):
		var water: Dictionary = world.river(float(zi))
		last = minf(last, water.level)
		flooded = flooded and is_equal_approx(last, water.level) and world.height_at(water.x, float(zi)) < water.level
		dry_shores = dry_shores and world.height_at(water.x + water.right + 17.0, float(zi)) > water.level
	expect(flooded and dry_shores, "river descends and has submerged bed with dry outer banks")
	var totals := {}
	for type in ["oak", "pine", "shrub", "grass", "herb", "reed", "rock"]:
		totals[type] = 0
		for chunk in world.populations:
			totals[type] += chunk[type].size()
		expect(totals[type] > 0, "natural species distributed " + type)
	print("Ecology counts ", totals)
	expect(totals.oak+totals.pine>28897 and totals.grass>1000,"expanded woodland and ground cover")
	var heights: PackedFloat32Array = world.heights
	print("Terrain extents metres ", Array(heights).min(), " to ", Array(heights).max(), "; initial build ", page.stream.elapsed_ms, " ms")
	var seam := func(geometry: Array, edge: float) -> Dictionary:
		var points := {}
		for point: Vector3 in geometry[Mesh.ARRAY_VERTEX]:
			if point.x == edge:
				points[point.z] = point.y
		return points
	var water_arrays: Array = Ground.water(world).surface_get_arrays(0)
	var water_colours: PackedColorArray = water_arrays[Mesh.ARRAY_COLOR]
	var shallow := false
	var deep := false
	for colour in water_colours:
		shallow = shallow or colour.r < 0.08
		deep = deep or colour.r > 0.28
	expect(shallow and deep, "water mesh carries shallow and deep bed data")
	var water_vertices: PackedVector3Array = water_arrays[Mesh.ARRAY_VERTEX]
	var skirts_ok := water_vertices.size() % 9 == 0
	var checked_river := false
	var checked_lake := false
	for row in range(0, water_vertices.size(), 9):
		var left: Vector3 = water_vertices[row]
		var right: Vector3 = water_vertices[row + 8]
		if absf(left.z) > world.half - 25.0:
			continue
		var reach: Dictionary = world.river(left.z)
		skirts_ok = skirts_ok and absf(left.x - (reach.x - reach.left - 17.0)) < 0.01
		skirts_ok = skirts_ok and absf(right.x - (reach.x + reach.right + 17.0)) < 0.01
		if reach.lake > 40.0:
			checked_lake = true
		else:
			checked_river = true
	expect(skirts_ok and checked_river and checked_lake, "river and lake water skirts cover both banks")
	var a: Array = Ground.build(world, Vector2i(2, 3), 5)
	expect(a[Mesh.ARRAY_TEX_UV].size() == a[Mesh.ARRAY_VERTEX].size(), "terrain mesh carries material habitat coordinates")
	var b: Array = Ground.build(world, Vector2i(3, 3), 50)
	expect(seam.call(a, 250.0) == seam.call(b, 0.0) and seam.call(a, 250.0).size() == 51, "LOD edge positions match all canonical vertices")
	for tier in 4:
		page._select_quality(tier, false)
		await process_frame
		expect(page.stream.quality_index == 1 and page.world_view.size.x >= 2 and world.heights == heights and world.populations == population,
			"legacy quality request %d preserves unified renderer and world data" % tier)
	var controls: RefCounted = page.controller
	controls.set_pose(Vector2(0, 0), 470, 0, deg_to_rad(60.0))
	var before: Vector2 = controls.desired_centre
	controls.touch_start(0, Vector2(80, 90))
	controls.touch_drag(0, Vector2(180, 142))
	controls.touch_end(0)
	expect(controls.desired_centre != before, "one-finger pan")
	var zoom: float = controls.desired_distance
	controls.touch_start(0, Vector2(100, 110))
	controls.touch_start(1, Vector2(220, 110))
	controls.touch_drag(1, Vector2(262, 110))
	expect(controls.desired_distance < zoom, "two-finger pinch")
	controls.cancel_touch()
	var angle: float = controls.desired_yaw
	controls.touch_start(0, Vector2(100, 110))
	controls.touch_start(1, Vector2(220, 110))
	controls.touch_drag(1, Vector2(209, 160))
	expect(not is_equal_approx(controls.desired_yaw, angle), "two-finger rotation")
	controls.cancel_touch()
	var pitch: float = controls.desired_pitch
	controls.touch_start(0, Vector2(100, 110))
	controls.touch_start(1, Vector2(220, 110))
	for i in 8:
		controls.touch_drag(0, Vector2(100, 110 + (i + 1) * 4))
		controls.touch_drag(1, Vector2(220, 110 + (i + 1) * 4))
	expect(not is_equal_approx(controls.desired_pitch, pitch), "aligned two-finger tilt")
	controls.cancel_touch()
	expect(page.hud.get_child(0).is_visible_in_tree(), "return to main available")
	controls.set_pose(Vector2(4000, -4000), 3, PI * 1.2, 0.0)
	controls.update(10.0, 540)
	var eye: Vector3 = page.camera.position
	expect(absf(eye.x) < world.half and absf(eye.z) < world.half and eye.y >= world.height_at(eye.x, eye.z), "camera clamps edges, distance and terrain")
	eco.set_day(37.25)
	eco.speed=5.0
	page._open_pause()
	expect(page.pause_overlay.visible and page.stream.suspended,"menu pauses world and exposes four actions")
	var held_day:float=eco.day
	await create_timer(0.3).timeout
	expect(eco.day==held_day,"simulation clock freezes in menu")
	var saved_position:Vector3=eco.records["pig"][0].position
	page._save_game()
	var saved:=Save.read()
	expect(not saved.is_empty() and saved.get("day")==held_day and saved.get("records",{}).get("pig",[])[0].position==saved_position,"real saved clock and animal positions")
	page._close_pause()
	expect(not page.pause_overlay.visible and not page.stream.suspended,"continue play resumes simulation")
	page._return()
	await process_frame
	expect(menu.visible and menu.main_panel.visible,"return opens original main menu")
	if not saved.is_empty():
		menu._continue_game()
		var resumed:Control
		for child in root.get_children():
			if child.get("seed_value")==128304:
				resumed=child as Control
				break
		if resumed==null:
			expect(false,"continue creates saved map")
		else:
			deadline=Time.get_ticks_msec()+120000
			while resumed.controller==null and Time.get_ticks_msec()<deadline:
				await process_frame
			expect(resumed.controller!=null,"saved map loads")
			if resumed.controller!=null:
				var restored:Node3D=resumed.stream.ecosystem
				expect(absf(restored.day-held_day)<0.1 and restored.speed==5.0,"saved simulation clock restored")
				expect(restored.records["pig"][0].position.distance_to(saved_position)<0.1,"saved animal position restored")
				expect(is_equal_approx(restored.records["pig"][0].health_ratio,0.64) and restored.records["pig"][0].group==saved.records["pig"][0].group and restored.records["pig"][0].born_day==saved.records["pig"][0].born_day,"saved individual health age and group restored")
				resumed._return()
				await process_frame
	quit(errors)
