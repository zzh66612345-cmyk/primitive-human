extends Control

signal returned

const Catalog := preload("res://src/map/map_catalog.gd")
const Stream := preload("res://src/map/world_stream.gd")
const CameraInput := preload("res://src/map/strategy_camera.gd")
const Quality := preload("res://src/map/quality.gd")
const DisplayPrefs := preload("res://src/ui/display_settings.gd")
const Policy := preload("res://src/map/performance_policy.gd")
const FrameStats := preload("res://src/map/frame_stats.gd")
const VisualTheme := preload("res://src/ui/theme.gd")
const Modal := preload("res://src/ui/modal.gd")
const MapSave := preload("res://src/map/map_save.gd")
const AnimalReview := preload("res://src/map/animal_review.gd")
const WorldScale := preload("res://src/map/world_scale.gd")
const ScaleReview := preload("res://src/map/scale_review.gd")
const CampLife := preload("res://src/people/camp_life.gd")
const ADULT_MALE := "res://assets/people/valley_adult_male.glb"
const ADULT_FEMALE := "res://assets/people/valley_adult_female.glb"
const ADULT_MALE_START := Vector2(-161.7893, 66.15)
const FOOT_CONTACTS := [Vector2(-0.118, 0.097), Vector2(0.118, 0.172)]


var seed_value := 0
var resume_data: Dictionary = {}
var debug_panel: PanelContainer
var debug_scroll: ScrollContainer
var pause_center: CenterContainer
var pause_scroll: ScrollContainer
var assist_panel: PanelContainer
var assist_grid: GridContainer
var assist_toggle: Button
var touch_prefs: Dictionary
var _assist_hold: Callable
var _assist_elapsed:=0.0
var _assist_repeat:=0.0
var _touch_sliders: Dictionary={}
var _assist_checkbox: CheckButton
var _tap_started:=0
var _hold_selected:=false
var _last_ground_tap:=-1000
var _last_ground_point:=Vector2.ZERO
var _tracked_touches: Dictionary={}
var pause_overlay: ColorRect
var pause_stack: VBoxContainer
var settings_stack: VBoxContainer
var _menu_open := false
var people_preview: MeshInstance3D
var female_preview: MeshInstance3D
var female_centre := Vector2.ZERO
var female_foot_contacts: Array[Vector2] = []
var people_button: Button
var camp_life: Node3D
var age_demo_button: Button
var animal_review: Node3D
var scale_review: Control
var animal_review_button: Button
var animal_review_select: OptionButton
var people_centre:=Vector2.ZERO
var map_id := ""
var map_settings: Resource
var quality_index := 1
var world_view: SubViewport
var stream: Node3D
var camera: Camera3D
var controller: RefCounted
var load_screen: ColorRect
var hud: HBoxContainer
var top: MarginContainer
var diagnostics: Label
var progress: ProgressBar
var progress_caption: Label
var dialog: Control
var _hud_age := 0.0
var _blocked_touches := {}
var _returning := false
var climate_label: Label
var weather_overlay: Control
var _precip_time := 0.0
var species_select: OptionButton
var species_marker: Control
var species_info: Label
var _selected_species := "cow"
var _picked_kind := ""
var _picked_index := -1
var _tap_index := -1
var _tap_start := Vector2.ZERO
var _mouse_pick := false
var individual_panel: PanelContainer
var individual_name: Label
var individual_details: Label
var individual_health: ProgressBar
var _show_species := true
var species_toggle: CheckButton
var display_prefs: Dictionary
var frame_stats := FrameStats.new()
var _performance_details := false
var _status_age := 0.0
var _overlay_age := 0.0
var _suspended := false
var _precip_visible := false
var _rain_alpha := 0.0
var _snow_alpha := 0.0
var _lightning := 0.0
var _particles := PackedVector3Array()
var _policy := Policy.new()
var _policy_age := 0.0
var _thermal_age := 0.0
var _perf_log_age := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = VisualTheme.shared()
	mouse_filter = MOUSE_FILTER_IGNORE
	quality_index = Quality.FIXED
	display_prefs = DisplayPrefs.read()
	touch_prefs = CameraInput.read_preferences()
	_policy.poll_native()
	_policy.update(display_prefs, -1.0)
	_policy.apply_cap()
	GameRuntime.set_scene("3D 自然地图")
	_make_view()
	var rng := RandomNumberGenerator.new()
	rng.seed = 45673
	for i in 112:
		_particles.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.50, 1.35)))
	_make_hud()
	_make_individual_panel()
	_make_assist()
	_make_loading()
	_make_pause_menu()
	# Modal must be the last Control sibling for GUI input, not just drawing.
	# CanvasItem.z_index does not change Control hit-test order.
	move_child(dialog, get_child_count() - 1)
	top.resized.connect(func(): _layout_ui.call_deferred())
	_layout_ui.call_deferred()
	stream.generation_progress.connect(_progress)
	stream.ready_to_explore.connect(_world_ready)
	stream.generation_failed.connect(_generation_error)
	resized.connect(_view_size)
	get_window().size_changed.connect(_view_size)
	_select_quality(quality_index, false)
	_view_size()
	stream.begin.call_deferred(seed_value, quality_index, map_settings)

func _make_view() -> void:
	world_view = SubViewport.new()
	world_view.own_world_3d = true
	world_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(world_view)
	var canvas := TextureRect.new()
	canvas.texture = world_view.get_texture()
	canvas.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	canvas.mouse_filter = MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(canvas)
	weather_overlay = Control.new()
	weather_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	weather_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	weather_overlay.draw.connect(_draw_precipitation)
	add_child(weather_overlay)
	species_marker = Control.new()
	species_marker.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	species_marker.mouse_filter = MOUSE_FILTER_IGNORE
	species_marker.draw.connect(_draw_species)
	add_child(species_marker)
	stream = Stream.new()
	stream.workload = _policy.workload
	world_view.add_child(stream)
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 54.0
	camera.near = 0.9
	camera.far = 5700.0
	camera.position = Vector3(0, 340, 280)
	world_view.add_child(camera)
	camera.look_at(Vector3.ZERO)

func _make_hud() -> void:
	top = MarginContainer.new()
	top.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	top.mouse_filter = MOUSE_FILTER_IGNORE
	for margin in ["left", "right"]:
		top.add_theme_constant_override("margin_" + margin, 14)
	top.add_theme_constant_override("margin_top", 12)
	add_child(top)
	hud = HBoxContainer.new()
	hud.mouse_filter = MOUSE_FILTER_IGNORE
	hud.add_theme_constant_override("separation", 9)
	top.add_child(hud)
	_button(hud, "菜单", _open_pause)
	climate_label = Label.new()
	climate_label.text = "正在初始化环境"
	climate_label.add_theme_font_size_override("font_size", 15)
	climate_label.add_theme_color_override("font_color", Color("#fff1d4"))
	climate_label.add_theme_color_override("font_shadow_color", Color("#19130e"))
	climate_label.add_theme_constant_override("shadow_offset_x", 1)
	climate_label.add_theme_constant_override("shadow_offset_y", 2)
	hud.add_child(climate_label)
	species_select = OptionButton.new()
	species_select.custom_minimum_size = Vector2(130,44)
	species_select.add_item("物种定位")
	var catalogue: Dictionary = preload("res://src/map/ecosystem.gd").SPECIES
	for kind in catalogue:
		species_select.add_item(str(catalogue[kind][0]))
		species_select.set_item_metadata(species_select.item_count - 1, kind)
	species_select.item_selected.connect(_locate_species)
	hud.add_child(species_select)
	species_toggle = CheckButton.new()
	species_toggle.text = "标识"
	species_toggle.button_pressed = true
	species_toggle.toggled.connect(func(enabled: bool): _show_species = enabled)
	hud.add_child(species_toggle)
	var spacer := Control.new()
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	hud.add_child(spacer)
	var show_info := CheckButton.new()
	show_info.text = "测试信息"
	show_info.custom_minimum_size = Vector2(117, 44)
	hud.add_child(show_info)
	debug_panel = PanelContainer.new()
	debug_panel.add_theme_stylebox_override("panel", VisualTheme.box(Color("#211a14df"), VisualTheme.BORDER, 8, 1, 12))
	debug_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	debug_panel.clip_contents=true
	add_child(debug_panel)
	debug_scroll=ScrollContainer.new()
	debug_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	debug_scroll.scroll_deadzone=12
	debug_panel.add_child(debug_scroll)
	diagnostics = Label.new()
	diagnostics.add_theme_font_size_override("font_size", 15)
	diagnostics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diagnostics.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var debug_stack := VBoxContainer.new()
	debug_stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	debug_scroll.add_child(debug_stack)
	debug_stack.add_child(diagnostics)
	var details_mode := OptionButton.new()
	details_mode.add_item("地图与生态")
	details_mode.add_item("帧率与分辨率")
	details_mode.item_selected.connect(func(index: int):
		_performance_details = index == 1
		species_info.visible = not _performance_details
		_hud_age = 0.0
	)
	debug_stack.add_child(details_mode)
	species_info = Label.new()
	species_info.custom_minimum_size.x = 0
	species_info.add_theme_font_size_override("font_size", 13)
	species_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	debug_stack.add_child(species_info)
	var time_options := OptionButton.new()
	for entry in ["时间暂停", "正常速度", "5倍速度", "20倍速度"]:
		time_options.add_item(entry)
	time_options.select(1)
	time_options.item_selected.connect(func(index: int):
		if stream.ecosystem != null:
			stream.ecosystem.speed = [0.0,1.0,5.0,20.0][index]
	)
	debug_stack.add_child(time_options)
	_button(debug_stack, "测试：下一季", func():
		if stream.ecosystem != null:
			stream.advance_season_for_test()
	)
	_button(debug_stack, "测试：下一天气时段", func():
		if stream.ecosystem != null:
			stream.advance_weather_for_test()
	)
	animal_review_button=_button(debug_stack,"开启动物候选预览",_toggle_animal_review)
	animal_review_select=OptionButton.new()
	animal_review_select.add_item("动物候选定位")
	for i in AnimalReview.KINDS.size():
		animal_review_select.add_item(AnimalReview.LABELS[i])
	animal_review_select.disabled=true
	animal_review_select.item_selected.connect(_locate_review_animal)
	debug_stack.add_child(animal_review_select)
	_button(debug_stack,"比例测试场（树木与房屋）",_open_scale_review)
	age_demo_button=_button(debug_stack,"年龄阶段演示（六人）",_toggle_age_demo)
	age_demo_button.disabled=true
	people_button=_button(debug_stack,"显示营地人物",_toggle_people)
	debug_panel.hide()
	show_info.toggled.connect(func(on: bool):
		debug_panel.visible=on
		if on:
			_layout_ui()
			_hud_age=0.0
	)

func _open_scale_review() -> void:
	if controller==null or is_instance_valid(scale_review):
		return
	var panel:=ScaleReview.new()
	scale_review=panel
	add_child(panel)
	panel.setup(self)
	debug_panel.hide()
	stream.set_suspended(true)
	world_view.render_target_update_mode=SubViewport.UPDATE_DISABLED

func _close_scale_review() -> void:
	if is_instance_valid(scale_review):
		scale_review.queue_free()
	scale_review=null
	stream.set_suspended(_suspended or _menu_open)
	world_view.render_target_update_mode=SubViewport.UPDATE_DISABLED if _suspended else SubViewport.UPDATE_ALWAYS

func _toggle_animal_review() -> void:
	if is_instance_valid(animal_review):
		animal_review.queue_free()
		animal_review=null
		animal_review_button.text="开启动物候选预览"
		animal_review_select.disabled=true
		animal_review_select.select(0)
		return
	if controller==null or stream.ecosystem==null or not stream.world.adult_start.is_finite():
		return
	var study:=AnimalReview.new()
	study.name="StaticAnimalReview"
	stream.add_child(study)
	if not study.open_review(stream,stream.world.adult_start):
		study.queue_free()
		GameRuntime.log_event("WARN","动物评审","候选模型或展示点不完整")
		return
	animal_review=study
	animal_review.refresh(camera.global_position)
	animal_review_button.text="关闭动物候选预览"
	animal_review_select.disabled=false

func _locate_review_animal(index: int) -> void:
	if index<1 or not is_instance_valid(animal_review) or controller==null:
		return
	var kind: String=AnimalReview.KINDS[index-1]
	var point: Vector2=animal_review.focus_point(kind)
	if point.is_finite():
		controller.set_pose(point,4.0 if kind in ["cow","pig"] else 2.8,0.15,deg_to_rad(25.0))
	debug_panel.hide()

# Static adult study. The former six rigged actors remain in their source files.
func _toggle_age_demo()->void:
	if not is_instance_valid(camp_life):
		return
	camp_life.set_demo(not camp_life.demo)
	age_demo_button.text="结束年龄阶段演示" if camp_life.demo else "年龄阶段演示（六人）"

func _toggle_people()->void:
	if is_instance_valid(people_preview):
		if is_instance_valid(camp_life):
			camp_life.queue_free()
			camp_life=null
		age_demo_button.text="年龄阶段演示（六人）"
		age_demo_button.disabled=true
		people_preview.queue_free()
		people_preview = null
		if is_instance_valid(female_preview):
			female_preview.queue_free()
			female_preview = null
		people_button.text = "显示营地人物"
	elif _show_adult_male():
		controller.reset_view()

func _show_adult_male()->bool:
	if not map_id in ["", "valley"] or controller == null or stream.ecosystem == null:
		return false
	var position: Vector2 = stream.world.adult_start
	if position == Vector2.INF:
		GameRuntime.log_event("WARN","人物","河谷没有找到合适的成年男性站立位置")
		return false

	var model := load(ADULT_MALE) as PackedScene
	if model == null:
		GameRuntime.log_event("ERROR","人物","成年男性模型无法载入")
		return false
	var imported := model.instantiate()
	var mesh_node := imported as MeshInstance3D
	if mesh_node == null:
		var meshes := imported.find_children("*","MeshInstance3D",true,false)
		mesh_node = meshes[0] as MeshInstance3D if meshes.size() == 1 else null
	if mesh_node == null or mesh_node.mesh == null:
		imported.free()
		GameRuntime.log_event("ERROR","人物","成年男性模型缺少唯一的网格")
		return false

	people_preview = MeshInstance3D.new()
	people_preview.name = "ValleyAdultMale"
	people_preview.mesh = mesh_node.mesh
	people_preview.scale=Vector3.ONE*WorldScale.adult_scale(people_preview.mesh,WorldScale.MALE_HEIGHT)
	people_preview.lod_bias = 0.62
	imported.free()
	stream.add_child(people_preview)
	people_centre = position
	controller.initial_centre = position
	controller.initial_distance = 5.5
	controller.initial_yaw = 0.15
	controller.initial_pitch = deg_to_rad(20.0)
	people_preview.position = Vector3(position.x, 0.0, position.y)
	_show_adult_female(position)
	camp_life=CampLife.new()
	camp_life.name="CampLife"
	stream.add_child(camp_life)
	camp_life.setup(stream,position,people_preview,female_preview)
	people_centre=Vector2(people_preview.position.x,people_preview.position.z)
	if is_instance_valid(female_preview):
		female_centre=Vector2(female_preview.position.x,female_preview.position.z)
	controller.initial_centre=position
	controller.initial_distance=7.5
	_update_people_ground()
	age_demo_button.disabled=false
	people_button.text = "隐藏营地人物"
	return true

func _show_adult_female(anchor: Vector2) -> void:
	var model := load(ADULT_FEMALE) as PackedScene
	if model == null:
		GameRuntime.log_event("ERROR","人物","成年女性模型无法载入")
		return
	var imported := model.instantiate()
	var mesh_node := imported as MeshInstance3D
	if mesh_node == null:
		var meshes := imported.find_children("*","MeshInstance3D",true,false)
		mesh_node = meshes[0] as MeshInstance3D if meshes.size()==1 else null
	if mesh_node == null or mesh_node.mesh == null:
		imported.free()
		GameRuntime.log_event("ERROR","人物","成年女性模型缺少唯一网格")
		return
	var world: RefCounted = stream.world
	var selected := Vector2.INF
	for offset in [Vector2(1.45,0.0),Vector2(-1.45,0.0),Vector2(1.30,-0.60),Vector2(-1.30,-0.60)]:
		var p: Vector2 = anchor+offset
		if world.in_start_clearing(p) and not world.water_info(p.x,p.y).wet and world.normal_at(p.x,p.y).y>0.985:
			selected=p
			break
	if not selected.is_finite():
		imported.free()
		GameRuntime.log_event("WARN","人物","女性出生点缺少平坦空地")
		return
	female_preview=MeshInstance3D.new()
	female_preview.name="ValleyAdultFemale"
	female_preview.mesh=mesh_node.mesh
	female_preview.scale=Vector3.ONE*WorldScale.adult_scale(female_preview.mesh,WorldScale.FEMALE_HEIGHT)
	female_preview.lod_bias=0.62
	imported.free()
	female_centre=selected
	# Derive contact bounds from the actual lowest vertices of each foot once.
	female_foot_contacts.clear()
	var min_y: float = female_preview.mesh.get_aabb().position.y
	var left_sum := Vector2.ZERO
	var right_sum := Vector2.ZERO
	var left_count := 0
	var right_count := 0
	for surface in female_preview.mesh.get_surface_count():
		var vertices: PackedVector3Array=female_preview.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for v in vertices:
			if v.y>min_y+0.025:
				continue
			if v.x<0.0:
				left_sum+=Vector2(v.x,v.z)
				left_count+=1
			else:
				right_sum+=Vector2(v.x,v.z)
				right_count+=1
	if left_count>0:
		female_foot_contacts.append(left_sum/float(left_count))
	if right_count>0:
		female_foot_contacts.append(right_sum/float(right_count))
	if female_foot_contacts.is_empty():
		female_foot_contacts.append(Vector2.ZERO)
	stream.add_child(female_preview)
	female_preview.position=Vector3(selected.x,0.0,selected.y)

func _update_people_ground()->void:
	if is_instance_valid(camp_life):
		camp_life.snap_ground()
		return
	if not is_instance_valid(people_preview):
		return
	var left: Vector2 = people_centre + FOOT_CONTACTS[0]*people_preview.scale.x
	var right: Vector2 = people_centre + FOOT_CONTACTS[1]*people_preview.scale.x
	# Both feet stay above the streamed terrain when the chunk changes LOD.
	var ground := maxf(stream.ground_at_rendered(left.x,left.y),stream.ground_at_rendered(right.x,right.y))
	people_preview.position.y = ground - people_preview.mesh.get_aabb().position.y*people_preview.scale.y
	if is_instance_valid(female_preview):
		var female_ground := -INF
		for offset in female_foot_contacts:
			var p := female_centre+offset*female_preview.scale.x
			female_ground=maxf(female_ground,stream.ground_at_rendered(p.x,p.y))
		female_preview.position.y=female_ground-female_preview.mesh.get_aabb().position.y*female_preview.scale.y

# Work in logical viewport units, not physical Android pixels.
func _safe_rect()->Rect2:
	var result:=Rect2(Vector2.ZERO,size)
	if OS.get_name()=="Android":
		var physical:=Vector2(DisplayServer.window_get_size())
		var safe:=DisplayServer.get_display_safe_area()
		if physical.x>0.0 and physical.y>0.0 and safe.size.x>0 and safe.size.y>0:
			var ratio:=size/physical
			var origin:=Vector2(safe.position-DisplayServer.window_get_position())*ratio
			result=result.intersection(Rect2(origin,Vector2(safe.size)*ratio))
	if result.size.x<300.0 or result.size.y<200.0:
		return Rect2(Vector2.ZERO,size)
	return result

func _layout_ui()->void:
	if not is_instance_valid(assist_panel) or not is_instance_valid(pause_scroll):
		return
	var safe:=_safe_rect()
	top.offset_left=safe.position.x
	top.offset_right=safe.end.x-size.x
	top.offset_top=safe.position.y
	var upper:=maxf(safe.position.y+72.0,top.position.y+top.size.y+8.0)
	var bottom:=safe.end.y-12.0
	debug_panel.position=Vector2(safe.position.x+12.0,upper)
	debug_panel.size=Vector2(minf(390.0,safe.size.x*0.40),maxf(80.0,bottom-upper))
	assist_panel.position=Vector2(safe.end.x-assist_panel.size.x-12.0,upper)
	individual_panel.offset_right=safe.end.x-size.x-(assist_panel.size.x+24.0 if assist_panel.visible else 12.0)
	individual_panel.offset_left=individual_panel.offset_right-270.0
	individual_panel.offset_bottom=safe.end.y-size.y-12.0
	individual_panel.offset_top=individual_panel.offset_bottom-maxf(166.0,individual_panel.get_combined_minimum_size().y)
	if is_instance_valid(dialog):
		dialog._padding.offset_left=safe.position.x
		dialog._padding.offset_top=safe.position.y
		dialog._padding.offset_right=safe.end.x-size.x
		dialog._padding.offset_bottom=safe.end.y-size.y
	pause_center.offset_left=safe.position.x+12.0
	pause_center.offset_top=safe.position.y+12.0
	pause_center.offset_right=safe.end.x-size.x-12.0
	pause_center.offset_bottom=safe.end.y-size.y-12.0
	pause_scroll.custom_minimum_size=Vector2(minf(360.0,safe.size.x-80.0),minf(410.0,maxf(120.0,safe.size.y-70.0)))

func _make_assist()->void:
	assist_panel=PanelContainer.new()
	assist_panel.add_theme_stylebox_override("panel",VisualTheme.box(Color("#211a14df"),VisualTheme.BORDER,8,1,5))
	assist_panel.mouse_filter=MOUSE_FILTER_STOP
	add_child(assist_panel)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",4)
	assist_panel.add_child(stack)
	assist_toggle=_button(stack,"镜头 ▾",func():
		assist_grid.visible=not assist_grid.visible
		assist_toggle.text="镜头 ▴" if assist_grid.visible else "镜头 ▾"
		_assist_hold=Callable()
		assist_panel.reset_size()
		_layout_ui.call_deferred()
	)
	assist_grid=GridContainer.new()
	assist_grid.columns=2
	assist_grid.add_theme_constant_override("h_separation",4)
	assist_grid.add_theme_constant_override("v_separation",4)
	stack.add_child(assist_grid)
	_assist_button("+",func(): controller.zoom(0.90),true)
	_assist_button("−",func(): controller.zoom(1.11),true)
	_assist_button("左转",func(): controller.rotate(-0.09),true)
	_assist_button("右转",func(): controller.rotate(0.09),true)
	_assist_button("俯视",func(): controller.tilt(0.08),true)
	_assist_button("平视",func(): controller.tilt(-0.08),true)
	_assist_button("正北",func(): controller.desired_yaw=0.0,false)
	_assist_button("复位",func(): controller.reset_view(),false)
	assist_grid.hide()
	assist_panel.visible=bool(touch_prefs.assist)
	assist_panel.resized.connect(func(): _layout_ui.call_deferred())

func _assist_button(caption:String,action:Callable,repeats:bool)->void:
	var button:=Button.new()
	button.text=caption
	button.custom_minimum_size=Vector2(48,44)
	assist_grid.add_child(button)
	button.button_down.connect(func():
		if controller==null or _menu_open or dialog.visible:
			return
		action.call()
		if repeats:
			_assist_hold=action
			_assist_elapsed=0.0
			_assist_repeat=0.32
	)
	button.button_up.connect(func(): _assist_hold=Callable())

func _tick_assist(delta:float)->void:
	if not _assist_hold.is_valid():
		return
	if controller==null or not assist_panel.visible or not assist_grid.visible or dialog.visible or _menu_open or _suspended:
		_assist_hold=Callable()
		return
	_assist_elapsed+=delta
	if _assist_elapsed>=_assist_repeat:
		_assist_elapsed=0.0
		_assist_repeat=0.10
		_assist_hold.call()

func _make_touch_settings(parent:Control)->void:
	_menu_label(parent,"触屏操作",20)
	for pair in [["pan","移动灵敏度"],["zoom","缩放灵敏度"],["turn","旋转灵敏度"],["tilt","俯仰灵敏度"]]:
		var key:String=pair[0]
		var title:String=pair[1]
		var label:=_menu_label(parent,"%s %d%%"%[title,roundi(float(touch_prefs[key])*100.0)],16)
		var slider:=HSlider.new()
		slider.min_value=0.5
		slider.max_value=2.0
		slider.step=0.05
		slider.value=touch_prefs[key]
		slider.custom_minimum_size.y=36
		parent.add_child(slider)
		_touch_sliders[key]=slider
		slider.value_changed.connect(func(value:float):
			touch_prefs[key]=value
			label.text="%s %d%%"%[title,roundi(value*100.0)]
			CameraInput.save_preferences(touch_prefs)
		)
	_assist_checkbox=CheckButton.new()
	_assist_checkbox.text="显示镜头辅助按钮"
	_assist_checkbox.button_pressed=touch_prefs.assist
	parent.add_child(_assist_checkbox)
	_assist_checkbox.toggled.connect(func(enabled:bool):
		touch_prefs.assist=enabled
		assist_panel.visible=enabled
		_layout_ui()
		CameraInput.save_preferences(touch_prefs)
	)
	_button(parent,"恢复默认触屏设置",func():
		for key in _touch_sliders:
			_touch_sliders[key].value=CameraInput.DEFAULT_TOUCH[key]
		_assist_checkbox.button_pressed=true
		CameraInput.save_preferences(touch_prefs)
	)

func _make_individual_panel()->void:
	individual_panel=PanelContainer.new()
	individual_panel.add_theme_stylebox_override("panel",VisualTheme.box(VisualTheme.INNER,VisualTheme.BORDER,9,1,12))
	individual_panel.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	individual_panel.offset_left=-270
	individual_panel.offset_top=-166
	individual_panel.offset_right=-14
	individual_panel.offset_bottom=-14
	add_child(individual_panel)
	var stack:=VBoxContainer.new()
	individual_panel.add_child(stack)
	var header:=HBoxContainer.new()
	stack.add_child(header)
	individual_name=_menu_label(header,"",19)
	individual_name.size_flags_horizontal=SIZE_EXPAND_FILL
	_button(header,"关闭",_clear_individual)
	individual_details=_menu_label(stack,"",15)
	individual_health=ProgressBar.new()
	individual_health.custom_minimum_size.y=18
	stack.add_child(individual_health)
	individual_panel.hide()

func _clear_individual()->void:
	_picked_kind=""
	_picked_index=-1
	individual_panel.hide()

func _select_individual(kind:String,index:int)->void:
	_picked_kind=kind
	_picked_index=index
	_refresh_individual()

func _refresh_individual()->void:
	if _picked_index<0 or stream.ecosystem==null:
		return
	var info:Dictionary=stream.ecosystem.individual_info(_picked_kind,_picked_index)
	if info.is_empty():
		_clear_individual()
		return
	individual_name.text=info.name
	individual_details.text="生长阶段：%s\n所属种群：%03d\n当前状态：%s\n生命值：%d / %d"%[info.stage,info.group,info.state,info.health,info.max_health] if info.animal else "生长状态：%s\n所属植物群：%03d"%[info.season_stage,info.group]
	individual_health.visible=info.animal
	individual_health.max_value=info.max_health
	individual_health.value=info.health
	if not individual_panel.visible:
		individual_panel.show()
		_layout_ui.call_deferred()

# Test the actual visible instances, using their projected model bounds rather
# than arbitrary species labels. A single short tap selects; dragging never does.
func _pick_individual(screen:Vector2)->void:
	if stream.ecosystem==null or world_view.size.x<=0 or size.x<=0:
		return
	var eco:Node3D=stream.ecosystem
	var pixel:=screen*Vector2(world_view.size)/size
	var ray_origin:=camera.project_ray_origin(pixel)
	var ray_direction:=camera.project_ray_normal(pixel)
	var best:=INF
	var chosen_kind:=""
	var chosen_index:=-1
	for kind in eco.visible_ids:
		var mesh:MultiMesh=eco.batches[kind]
		var bounds:=mesh.mesh.get_aabb()
		var ids:Array=eco.visible_ids[kind]
		for n in ids.size():
			var pose:=mesh.get_instance_transform(n)
			var centre:Vector3=pose*bounds.get_center()
			if camera.is_position_behind(centre):
				continue
			var t:=ray_direction.dot(centre-ray_origin)
			if t<=0.0:
				continue
			var projected:=camera.unproject_position(centre)
			var top_point:=pose*(bounds.position+bounds.size*Vector3(0.5,1.0,0.5))
			var radius:=maxf(8.0,camera.unproject_position(top_point).distance_to(projected))
			radius=minf(radius+5.0,60.0)
			var d:=pixel.distance_to(projected)
			if d>radius:
				continue
			var score:=d/radius+t*0.0002
			if score<best:
				best=score
				chosen_kind=kind
				chosen_index=int(ids[n])
	if chosen_index>=0:
		_select_individual(chosen_kind,chosen_index)
	else:
		_clear_individual()

func _make_loading() -> void:
	load_screen = ColorRect.new()
	load_screen.color = Color("#18120d")
	load_screen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(load_screen)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	load_screen.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VisualTheme.box(VisualTheme.INNER, VisualTheme.BORDER, 13, 2, 24))
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 380.0
	stack.add_theme_constant_override("separation", 14)
	panel.add_child(stack)
	var title := Label.new()
	title.text = "正在加载地图"
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", VisualTheme.GOLD)
	stack.add_child(title)
	progress_caption = Label.new()
	progress_caption.text = "种子 %d · 正在初始化" % seed_value
	stack.add_child(progress_caption)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 22.0
	stack.add_child(progress)
	_button(stack, "返回主菜单", _return)
	dialog = Modal.new()
	add_child(dialog)

func _make_pause_menu() -> void:
	pause_overlay=ColorRect.new()
	pause_overlay.color=Color("#100b078c")
	pause_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pause_overlay.mouse_filter=MOUSE_FILTER_STOP
	pause_overlay.z_index=20
	add_child(pause_overlay)
	pause_center=CenterContainer.new()
	pause_center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pause_overlay.add_child(pause_center)
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",VisualTheme.box(VisualTheme.INNER,VisualTheme.BORDER,13,2,18))
	pause_center.add_child(panel)
	pause_scroll=ScrollContainer.new()
	pause_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	pause_scroll.scroll_deadzone=12
	panel.add_child(pause_scroll)
	var pages:=VBoxContainer.new()
	pages.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pause_scroll.add_child(pages)
	pause_stack=VBoxContainer.new()
	pause_stack.custom_minimum_size.x=280
	pause_stack.add_theme_constant_override("separation",10)
	pages.add_child(pause_stack)
	_menu_label(pause_stack,"游戏菜单",24)
	_button(pause_stack,"继续游玩",_close_pause)
	_button(pause_stack,"保存游戏",_save_game)
	_button(pause_stack,"设置",func():
		pause_stack.hide()
		settings_stack.show()
		pause_scroll.scroll_vertical=0
	)
	_button(pause_stack,"返回主界面",func():
		dialog.show_message("返回主界面","未保存的游戏进度将丢失。确定返回？","确认返回",_return,"继续游玩")
	)
	settings_stack=VBoxContainer.new()
	settings_stack.custom_minimum_size.x=320
	settings_stack.add_theme_constant_override("separation",5)
	pages.add_child(settings_stack)
	_menu_label(settings_stack,"设置",24)
	for pair in [["背景音乐","music_volume"],["游戏音效","sfx_volume"]]:
		var key: String=pair[1]
		var caption: String=pair[0]
		var label:=_menu_label(settings_stack,"%s %d%%"%[caption,GameRuntime.settings.values[key]],16)
		var slider:=HSlider.new()
		slider.min_value=0
		slider.max_value=100
		slider.step=1
		slider.value=GameRuntime.settings.values[key]
		slider.custom_minimum_size.y=30
		settings_stack.add_child(slider)
		slider.value_changed.connect(func(v:float):
			GameRuntime.settings.values[key]=int(v)
			label.text="%s %d%%"%[caption,int(v)]
			GameRuntime.adjust_audio()
			GameRuntime.settings.save()
		)
	_menu_label(settings_stack,"画质：地图渲染分辨率",16)
	var resolution:=OptionButton.new()
	for label in DisplayPrefs.SCALE_NAMES:
		resolution.add_item(label)
	resolution.select(display_prefs.scale)
	settings_stack.add_child(resolution)
	resolution.item_selected.connect(func(i:int):
		display_prefs.scale=i
		_apply_display_prefs()
	)
	_menu_label(settings_stack,"帧率上限",16)
	var fps:=OptionButton.new()
	for value in DisplayPrefs.FPS:
		fps.add_item("%d FPS"%value)
	fps.select(DisplayPrefs.FPS.find(display_prefs.fps))
	settings_stack.add_child(fps)
	fps.item_selected.connect(func(i:int):
		display_prefs.fps=DisplayPrefs.FPS[i]
		display_prefs.mode=i
		_apply_display_prefs()
	)
	_make_touch_settings(settings_stack)
	_button(settings_stack,"返回菜单",func():
		settings_stack.hide()
		pause_stack.show()
		pause_scroll.scroll_vertical=0
	)
	settings_stack.hide()
	pause_overlay.hide()

func _menu_label(parent:Control,caption:String,points:int)->Label:
	var label:=Label.new()
	label.text=caption
	label.add_theme_font_size_override("font_size",points)
	parent.add_child(label)
	return label

func _apply_display_prefs()->void:
	DisplayPrefs.save(display_prefs)
	_policy.update(display_prefs,-1.0)
	_policy.apply_cap()
	stream.set_workload(_policy.workload)
	_view_size()

func _open_pause()->void:
	if controller==null or _menu_open:
		return
	_menu_open=true
	_tap_index=-1
	_mouse_pick=false
	controller.cancel_touch()
	_blocked_touches.clear()
	stream.set_suspended(true)
	GameRuntime.audio.suspend_world_audio(true)
	pause_stack.show()
	settings_stack.hide()
	pause_overlay.show()
	pause_scroll.scroll_vertical=0
	_assist_hold=Callable()
	_layout_ui()

func _close_pause()->void:
	_menu_open=false
	pause_overlay.hide()
	stream.set_suspended(_suspended)
	GameRuntime.audio.suspend_world_audio(_suspended)
	controller.cancel_touch()
	_blocked_touches.clear()
	_tracked_touches.clear()
	_tap_index=-1
	_assist_hold=Callable()
	frame_stats.reset_clock()

func _save_game()->void:
	if controller==null or stream.ecosystem==null:
		return
	var eco: Node3D=stream.ecosystem
	var data: Dictionary={"format":1,"map":map_id,"seed":seed_value,"day":float(eco.day),"speed":float(eco.speed),"centre":controller.centre,"distance":float(controller.distance),"yaw":float(controller.yaw),"pitch":float(controller.pitch),"records":eco.records}
	var result:=MapSave.write(data)
	dialog.show_message("保存游戏","游戏进度已保存。" if result==OK else "保存失败，错误代码：%d"%result,"确定")

func _restore_game()->void:
	if resume_data.is_empty():
		return
	var eco: Node3D=stream.ecosystem
	for kind in eco.records:
		if not resume_data.records.has(kind) or resume_data.records[kind].size()!=eco.records[kind].size():
			dialog.show_message("读取存档","存档生态数据与当前地图不匹配，已保留原存档。","确定")
			return
	eco.records=resume_data.records.duplicate(true)
	eco.set_day(float(resume_data.day))
	eco.speed=float(resume_data.speed)
	controller.set_pose(resume_data.centre,resume_data.distance,resume_data.yaw,resume_data.pitch)
	controller.update(10.0,size.y)
	stream.focus=Vector3(controller.centre.x,controller.ground_elevation,controller.centre.y)
	eco.advance(0.0,stream.focus,quality_index)
	eco._render()
	stream._apply_climate()

func _button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _select_quality(_index: int, _persist := true) -> void:
	quality_index = Quality.FIXED
	var profile := Quality.get_profile(quality_index)
	world_view.msaa_3d = profile.msaa
	world_view.use_occlusion_culling = profile.occlusion
	RenderingServer.directional_shadow_atlas_set_size(profile.atlas, true)
	if stream.world != null:
		stream.apply_quality(quality_index)
	_view_size()

func _view_size() -> void:
	if controller!=null:
		controller.viewport_size=size
	if is_instance_valid(assist_panel):
		_layout_ui()
	var pixels := DisplayPrefs.window_pixels(Vector2i(size))
	var render_size := DisplayPrefs.render_pixels(pixels, _policy.scale_index)
	if world_view.size != render_size:
		world_view.size = render_size

func _progress(fraction: float, message: String) -> void:
	progress.value = fraction * 100.0
	progress_caption.text = message + " · %d FPS" % Engine.get_frames_per_second()

func _world_ready(_elapsed: int) -> void:
	GameRuntime.audio.start_world_audio()
	GameRuntime.audio.suspend_world_audio(_suspended)
	controller = CameraInput.new(stream.world, camera)
	controller.preferences=touch_prefs
	controller.viewport_size=size
	world_view.render_target_update_mode = SubViewport.UPDATE_DISABLED if _suspended else SubViewport.UPDATE_ALWAYS
	stream.camera = camera
	_restore_game()
	if _show_adult_male() and resume_data.is_empty():
		controller.set_initial_view(camp_life.anchor,7.5,0.15,deg_to_rad(25.0))
		controller.update(1.0,size.y)
		stream.focus=Vector3(controller.centre.x,controller.ground_elevation,controller.centre.y)
	load_screen.hide()
	if not map_id.is_empty() and Catalog.remember(map_id) != OK:
		GameRuntime.log_event("WARN", "存档", "无法保存继续游戏的地图标记")
	GameRuntime.log_event("INFO", "地图摄像机", "战略摄像机与地图边界已启用")

func _generation_error(reason: String) -> void:
	GameRuntime.log_event("ERROR", "地图生成", reason)
	dialog.show_message("地图加载失败", reason, "返回主菜单", _return)

func _return() -> void:
	if _returning:
		return
	_returning = true
	GameRuntime.audio.stop_world_audio()
	GameRuntime.log_event("INFO", "性能", _performance_summary())
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	GameRuntime.set_scene("主菜单")
	returned.emit()
	queue_free()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_RESUMED:
		_set_suspended(what == NOTIFICATION_APPLICATION_PAUSED)

func _set_suspended(value: bool) -> void:
	_suspended = value
	if is_instance_valid(GameRuntime.audio):
		GameRuntime.audio.suspend_world_audio(value or _menu_open)
	if not is_instance_valid(stream):
		return
	stream.set_suspended(value or _menu_open)
	world_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if controller != null and not value else SubViewport.UPDATE_DISABLED
	if controller != null:
		controller.cancel_touch()
	_blocked_touches.clear()
	frame_stats.reset_clock()
	if not value:
		_thermal_age = 0.0

func _process(delta: float) -> void:
	if _suspended or _menu_open or is_instance_valid(scale_review):
		return
	_tick_assist(delta)
	_check_hold()
	var keys: Array[String] = []
	if controller == null:
		keys.append("阶段/加载")
		frame_stats.record(Time.get_ticks_usec(),keys)
		_step_policy(delta, false)
		return
	var moving: bool = controller.centre.distance_squared_to(controller.desired_centre)>0.04 or absf(controller.distance-controller.desired_distance)>0.2 or absf(angle_difference(controller.yaw,controller.desired_yaw))>0.005 or absf(controller.pitch-controller.desired_pitch)>0.005
	if absf(controller.distance - controller.desired_distance) > 0.35:
		keys.append("阶段/放大" if controller.desired_distance < controller.distance else "阶段/缩小")
	keys.append("阶段/移动" if moving else "阶段/静止")
	keys.append("运行")
	keys.append("画质/"+str(Quality.NAMES[quality_index]))
	if stream.ecosystem != null:
		keys.append("季节/"+str(stream.ecosystem.SEASONS[stream.ecosystem.season]))
		keys.append("天气/"+str(stream.ecosystem.WEATHERS[stream.ecosystem.weather]))
	frame_stats.record(Time.get_ticks_usec(),keys)
	_step_policy(delta, true)
	# A delayed frame must not consume a whole camera interpolation at once.
	controller.update(minf(delta,0.05),size.y)
	if stream.ecosystem != null:
		_status_age -= delta
		_overlay_age -= delta
		_precip_time += delta
		if _status_age <= 0.0:
			_status_age = 0.5
			_refresh_individual()
			var centre: Vector2=controller.centre
			GameRuntime.audio.update_world_audio(stream.ecosystem.weather,maxf(0.0,stream.world.bank_distance(centre.x,centre.y)))
			climate_label.text = stream.ecosystem.clock_text()+"\n"+stream.ecosystem.weather_text()+"\n%d FPS / %d" % [Engine.get_frames_per_second(),Engine.max_fps]
		if _overlay_age <= 0.0:
			_overlay_age = 1.0 / (20.0 if _policy.workload == 0 else 12.0)
			var weather: int = stream.ecosystem.weather
			_rain_alpha = move_toward(_rain_alpha, 1.0 if weather in [2, 5] else 0.0, 0.045)
			_snow_alpha = move_toward(_snow_alpha, 1.0 if weather == 4 else 0.0, 0.035)
			var strike := 0.0
			if weather == 5:
				var storm_clock := fposmod(_precip_time + posmod(seed_value, 100) * 0.08, 13.4)
				strike = maxf(0.0, 1.0 - absf(storm_clock - 2.14) * 6.5)
				strike = maxf(strike, 0.53 - absf(storm_clock - 2.73) * 4.0)
			if strike > 0.0 or _lightning > 0.0:
				stream.lightning(strike)
			_lightning = strike
			var precip := _rain_alpha > 0.0 or _snow_alpha > 0.0
			if precip or _precip_visible:
				weather_overlay.queue_redraw()
			_precip_visible = precip
			if _show_species:
				species_marker.queue_redraw()
	stream.focus = Vector3(controller.centre.x, controller.ground_elevation, controller.centre.y)
	if is_instance_valid(camp_life):
		camp_life.tick(delta)
		people_centre=Vector2(people_preview.position.x,people_preview.position.z)
		if is_instance_valid(female_preview):
			female_centre=Vector2(female_preview.position.x,female_preview.position.z)
	else:
		_update_people_ground()
	if is_instance_valid(animal_review):
		animal_review.refresh(camera.global_position,delta)
	_hud_age -= delta
	if diagnostics.is_visible_in_tree() and _hud_age <= 0.0:
		_hud_age = 0.5
		if _performance_details:
			diagnostics.text = _performance_summary()
			return
		species_info.text = "物种：显示/总数\n" + stream.ecosystem.summary_text()
		var memory := OS.get_static_memory_usage()
		var memory_text := String.humanize_size(memory) if memory > 0 else "系统未提供"
		diagnostics.text = ("%d FPS · %s画质\n坐标 %.0f, %.0f 米 · 相机海拔 %.0f 米\n种子 %d · 生成器 %d · 生成 %.2f 秒\n区块 %d / %d · 细节 %d\n引擎静态内存 %s") % [
			Engine.get_frames_per_second(), Quality.NAMES[quality_index], controller.centre.x, controller.centre.y,
			camera.position.y, seed_value, stream.world.config.GENERATOR_VERSION, stream.elapsed_ms / 1000.0,
			stream.chunks.size(), stream.world.side * stream.world.side, stream.visible_chunk_count(), memory_text]

func _step_policy(delta: float, running: bool) -> void:
	_thermal_age -= delta
	_policy_age -= delta
	_perf_log_age -= delta
	if _thermal_age <= 0.0:
		_thermal_age = 4.0
		var previous: int = _policy.thermal_status
		_policy.poll_native()
		if previous != _policy.thermal_status:
			GameRuntime.log_event("INFO", "性能", "安卓系统热状态 " + _policy.thermal_text())
	if _policy_age <= 0.0:
		_policy_age = 4.0
		if _policy.update(display_prefs, frame_stats.recent_mean() if running else -1.0):
			_policy.apply_cap()
			if stream.world != null:
				stream.set_workload(_policy.workload)
			else:
				stream.workload = _policy.workload
			_view_size()
			GameRuntime.log_event("INFO", "性能", "系统热状态 %s，帧率上限 %d，地图 %s" % [_policy.thermal_text(), _policy.cap, str(world_view.size)])
	if running and _perf_log_age <= 0.0:
		_perf_log_age = 60.0
		GameRuntime.log_event("INFO", "性能", _performance_summary())

func _performance_summary() -> String:
	var pixels := DisplayPrefs.window_pixels(Vector2i(size))
	var result := "实时 %d FPS · 上限 %d FPS · %s画质\n" % [Engine.get_frames_per_second(),Engine.max_fps,Quality.NAMES[quality_index]]
	result += "窗口 %d×%d · 渲染 %d×%d · %s\n" % [pixels.x,pixels.y,world_view.size.x,world_view.size.y,DisplayPrefs.refresh_text()]
	result += "阶段平均 FPS： "+frame_stats.line("阶段/",["加载","静止","移动","放大","缩小"])+"\n"
	result += "统一画质平均 FPS： "+frame_stats.caption("画质/统一")+"\n"
	result += "季节平均 FPS： "+frame_stats.line("季节/",["春季","夏季","秋季","冬季"])+"\n"
	result += "天气平均 FPS： "+frame_stats.line("天气/",["晴天","多云","下雨"])+"\n"
	result += "                 "+frame_stats.line("天气/",["雾天","下雪","雷雨"])+"\n"
	result += frame_stats.window_text() + "\n"
	var memory := String.humanize_size(_policy.memory_kib * 1024) if _policy.memory_kib > 0 else "不可用"
	result += "热状态 %s · 应用 PSS %s · 地图加载 %.2f 秒\n" % [_policy.thermal_text(), memory, stream.elapsed_ms / 1000.0]
	result += "地图绘制 %d · 图元 %d" % [
		world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		world_view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)]
	result += " · 区块缓存 %d 次命中" % [stream.terrain_cache.hits + stream.flora_cache.hits]
	return result

func _locate_species(index: int) -> void:
	if index <= 0 or controller == null or stream.ecosystem == null:
		return
	_selected_species = str(species_select.get_item_metadata(index))
	var point: Vector3 = stream.ecosystem.nearest(_selected_species,controller.centre)
	if point == Vector3.INF:
		GameRuntime.log_event("WARN","自然生态","未找到物种 "+_selected_species)
		species_select.select(0)
		return
	controller.set_pose(Vector2(point.x,point.z),18.0 if _selected_species in ["rabbit","fish","strawberry","wheat","barley"] else 26.0,controller.yaw,deg_to_rad(55.0))
	_show_species = true
	species_toggle.set_pressed_no_signal(true)
	GameRuntime.log_event("INFO","自然生态","定位 "+_selected_species)
	species_select.select(0)

func _draw_species() -> void:
	if not _show_species or controller == null or stream.ecosystem == null or world_view.size.x <= 0:
		return
	var eco: Node3D = stream.ecosystem
	var font: Font = get_theme_default_font()
	var used: Array[Vector2] = []
	var names: Array = eco.records.keys()
	names.erase(_selected_species)
	names.push_front(_selected_species)
	for kind in names:
		var p: Vector3 = eco.nearest(str(kind),controller.centre)
		if p == Vector3.INF or Vector2(p.x,p.z).distance_to(controller.centre) > 650.0:
			continue
		p = eco.display_position(str(kind),p) + Vector3.UP * (4.0 if kind=="apple" else 1.3)
		if camera.is_position_behind(p):
			continue
		var pos := camera.unproject_position(p) * species_marker.size / Vector2(world_view.size)
		if pos.x < 45 or pos.x > species_marker.size.x-45 or pos.y < 75 or pos.y > species_marker.size.y-25:
			continue
		var overlap := false
		for other in used:
			if absf(other.x-pos.x) < 90.0 and absf(other.y-pos.y) < 25.0:
				overlap = true
				break
		if overlap:
			continue
		used.append(pos)
		var colour := Color("#efc58b") if kind in eco.ANIMALS else Color("#bce8a1")
		var label: String = eco.species_name(str(kind))
		var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x + 12.0
		species_marker.draw_line(pos,pos-Vector2(0,12),colour,1.5,true)
		species_marker.draw_circle(pos,3.0,colour)
		species_marker.draw_rect(Rect2(pos-Vector2(width/2,30),Vector2(width,18)),Color(0.10,0.08,0.05,0.84))
		species_marker.draw_string(font,pos-Vector2(width/2-6,16),label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,colour)
		if used.size() >= 10:
			break

func _draw_precipitation() -> void:
	if stream == null or stream.ecosystem == null:
		return
	var area := weather_overlay.size
	if area.x <= 0.0 or area.y <= 0.0:
		return
	if _lightning > 0.0:
		weather_overlay.draw_rect(Rect2(Vector2.ZERO, area), Color(0.78, 0.85, 1.0, _lightning * 0.18))
	var snow := _snow_alpha > _rain_alpha
	var alpha := maxf(_snow_alpha, _rain_alpha)
	if alpha <= 0.0:
		return
	var count := int([24, 42, 65, 90][quality_index] / (1.0 + _policy.workload * 0.45))
	if stream.ecosystem.weather == 5:
		count += 16
	for i in mini(count, _particles.size()):
		var particle := _particles[i]
		var x := fposmod(particle.x * area.x + _precip_time * (11.0 if snow else -61.0) * particle.z, area.x)
		var y := fposmod(particle.y * area.y + _precip_time * (34.0 if snow else 475.0) * particle.z, area.y)
		if snow:
			weather_overlay.draw_circle(Vector2(x + sin(_precip_time + i) * 9.0, y), particle.z * 2.2, Color(0.89, 0.94, 1.0, alpha * 0.60))
		else:
			weather_overlay.draw_line(Vector2(x, y), Vector2(x - 4.0 * particle.z, y + 15.0 * particle.z),
				Color(0.69, 0.79, 0.87, 0.33 * alpha * particle.z), 1.0, true)

func _ui_hit(point:Vector2)->bool:
	for panel:Control in [top,debug_panel,individual_panel,assist_panel,pause_overlay,dialog,load_screen]:
		if is_instance_valid(panel) and panel.is_visible_in_tree() and panel.get_global_rect().has_point(point):
			return true
	return false

func _reset_tap()->void:
	_tap_index=-1
	_hold_selected=false
	_last_ground_tap=-1000

func _check_hold()->void:
	if controller==null or _tap_index<0 or _hold_selected or _menu_open or dialog.visible or not _blocked_touches.is_empty():
		return
	if Time.get_ticks_msec()-_tap_started>=500:
		_hold_selected=true
		_last_ground_tap=-1000
		_pick_individual(_tap_start)

func _finish_tap(point:Vector2)->void:
	_pick_individual(point)
	var now:=Time.get_ticks_msec()
	if _picked_index<0:
		if now-_last_ground_tap<=300 and point.distance_to(_last_ground_point)<28.0:
			controller.focus_at(point)
			_last_ground_tap=-1000
		else:
			_last_ground_tap=now
			_last_ground_point=point
	else:
		_last_ground_tap=-1000

func _input(event: InputEvent) -> void:
	if controller == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_tracked_touches[event.index]=true
			if _ui_hit(event.position) or _menu_open or _suspended or not _blocked_touches.is_empty():
				_blocked_touches[event.index]=true
				controller.cancel_touch()
				_reset_tap()
			elif _tracked_touches.size()>1:
				_reset_tap()
		else:
			var map_owned:bool=controller._touch.has(event.index)
			if _tap_index==event.index and map_owned and not _hold_selected and not _menu_open and not _suspended and not dialog.visible and event.position.distance_to(_tap_start)<12.0 and not _ui_hit(event.position):
				_finish_tap(event.position)
			if _tap_index==event.index:
				_tap_index=-1
				_hold_selected=false
			controller.touch_end(event.index)
			_blocked_touches.erase(event.index)
			_tracked_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		# A drag beginning on the map stays owned by the map across UI edges.
		# A drag beginning on a panel remains with that panel until release.
		if not _menu_open and not _suspended and not dialog.visible and _blocked_touches.is_empty() and controller._touch.has(event.index):
			if event.position.distance_to(_tap_start)>=12.0:
				_reset_tap()
			controller.touch_drag(event.index,event.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and not event.pressed:
		if _mouse_pick and event.button_index==MOUSE_BUTTON_LEFT and not _menu_open and not dialog.visible and event.position.distance_to(_tap_start)<12.0 and not _ui_hit(event.position):
			_finish_tap(event.position)
		_mouse_pick=false
		controller.mouse(event)

func _unhandled_input(event: InputEvent) -> void:
	if _suspended or _menu_open or controller == null or dialog.visible or not _blocked_touches.is_empty():
		return
	var handled := false
	if event is InputEventScreenTouch and event.pressed:
		if controller._touch.is_empty() and _tracked_touches.size()==1:
			_tap_index=event.index
			_tap_start=event.position
			_tap_started=Time.get_ticks_msec()
			_hold_selected=false
		else:
			_reset_tap()
		controller.touch_start(event.index, event.position)
		handled = true
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			_mouse_pick=true
			_tap_start=event.position
		elif event is InputEventMouseMotion and event.position.distance_to(_tap_start)>=12.0:
			_mouse_pick=false
			_last_ground_tap=-1000
		handled = controller.mouse(event)
	if handled:
		get_viewport().set_input_as_handled()
