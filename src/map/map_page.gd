extends Control

signal returned

const Stream := preload("res://src/map/world_stream.gd")
const CameraInput := preload("res://src/map/strategy_camera.gd")
const Quality := preload("res://src/map/quality.gd")
const DisplayPrefs := preload("res://src/ui/display_settings.gd")
const FrameStats := preload("res://src/map/frame_stats.gd")
const VisualTheme := preload("res://src/ui/theme.gd")
const Modal := preload("res://src/ui/modal.gd")

var seed_value := 0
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
var quality_select: OptionButton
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
var _show_species := true
var species_toggle: CheckButton
var display_prefs: Dictionary
var frame_stats := FrameStats.new()
var _performance_details := false
var _status_age := 0.0
var _overlay_age := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = VisualTheme.shared()
	mouse_filter = MOUSE_FILTER_IGNORE
	quality_index = GameRuntime.settings.values.quality
	display_prefs = DisplayPrefs.read()
	DisplayPrefs.apply_cap(display_prefs)
	GameRuntime.set_scene("3D 自然地图")
	_make_view()
	_make_hud()
	_make_loading()
	stream.generation_progress.connect(_progress)
	stream.ready_to_explore.connect(_world_ready)
	stream.generation_failed.connect(_generation_error)
	resized.connect(_view_size)
	get_window().size_changed.connect(_view_size)
	_select_quality(quality_index, false)
	_view_size()
	stream.begin.call_deferred(seed_value, quality_index)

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
	_button(hud, "返回主菜单", _return)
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
	quality_select = OptionButton.new()
	quality_select.custom_minimum_size = Vector2(112, 44)
	for name_label in Quality.NAMES:
		quality_select.add_item(name_label + "画质")
	quality_select.select(quality_index)
	quality_select.item_selected.connect(_select_quality)
	hud.add_child(quality_select)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VisualTheme.box(Color("#211a14df"), VisualTheme.BORDER, 8, 1, 12))
	panel.position = Vector2(15, 69)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	diagnostics = Label.new()
	diagnostics.add_theme_font_size_override("font_size", 15)
	diagnostics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var debug_stack := VBoxContainer.new()
	panel.add_child(debug_stack)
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
	species_info.custom_minimum_size.x = 300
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
	panel.hide()
	show_info.toggled.connect(func(on: bool): panel.visible = on)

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
	title.text = "正在创建自然地图"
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

func _button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _select_quality(index: int, persist := true) -> void:
	quality_index = index
	quality_select.select(index)
	var profile := Quality.get_profile(quality_index)
	world_view.msaa_3d = profile.msaa
	world_view.use_occlusion_culling = profile.occlusion
	RenderingServer.directional_shadow_atlas_set_size(profile.atlas, true)
	if stream.world != null:
		stream.apply_quality(index)
	if persist:
		GameRuntime.settings.values.quality = index
		if not GameRuntime.apply_settings():
			dialog.show_message("画质已应用", "当前画质已调整，但无法保存设置。", "确定")
	_view_size()

func _view_size() -> void:
	var pixels := DisplayPrefs.window_pixels(Vector2i(size))
	var render_size := DisplayPrefs.render_pixels(pixels,int(display_prefs.get("scale",0)))
	if world_view.size != render_size:
		world_view.size = render_size

func _progress(fraction: float, message: String) -> void:
	progress.value = fraction * 100.0
	progress_caption.text = message + " · %d FPS" % Engine.get_frames_per_second()

func _world_ready(_elapsed: int) -> void:
	controller = CameraInput.new(stream.world, camera)
	world_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stream.camera = camera
	load_screen.hide()
	GameRuntime.log_event("INFO", "地图摄像机", "战略摄像机与地图边界已启用")

func _generation_error(reason: String) -> void:
	GameRuntime.log_event("ERROR", "地图生成", reason)
	dialog.show_message("地图加载失败", reason, "返回主菜单", _return)

func _return() -> void:
	if _returning:
		return
	_returning = true
	GameRuntime.log_event("INFO", "性能", _performance_summary())
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	GameRuntime.set_scene("主菜单")
	returned.emit()
	queue_free()

func _process(delta: float) -> void:
	var keys: Array[String] = []
	if controller == null:
		keys.append("阶段/加载")
		frame_stats.record(Time.get_ticks_usec(),keys)
		return
	var moving: bool = controller.centre.distance_squared_to(controller.desired_centre)>0.04 or absf(controller.distance-controller.desired_distance)>0.2 or absf(angle_difference(controller.yaw,controller.desired_yaw))>0.005 or absf(controller.pitch-controller.desired_pitch)>0.005
	keys.append("阶段/移动" if moving else "阶段/静止")
	keys.append("画质/"+str(Quality.NAMES[quality_index]))
	if stream.ecosystem != null:
		keys.append("季节/"+str(stream.ecosystem.SEASONS[stream.ecosystem.season]))
		keys.append("天气/"+str(stream.ecosystem.WEATHERS[stream.ecosystem.weather]))
	frame_stats.record(Time.get_ticks_usec(),keys)
	controller.update(delta,size.y)
	if stream.ecosystem != null:
		_status_age -= delta
		_overlay_age -= delta
		_precip_time += delta
		if _status_age <= 0.0:
			_status_age = 0.5
			climate_label.text = stream.ecosystem.clock_text()+"\n"+stream.ecosystem.weather_text()+"\n%d FPS / %d" % [Engine.get_frames_per_second(),Engine.max_fps]
		if _overlay_age <= 0.0:
			_overlay_age = 1.0/30.0
			weather_overlay.queue_redraw()
			species_marker.queue_redraw()
	stream.focus = Vector3(controller.centre.x, stream.world.height_at(controller.centre.x, controller.centre.y), controller.centre.y)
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

func _performance_summary() -> String:
	var pixels := DisplayPrefs.window_pixels(Vector2i(size))
	var result := "实时 %d FPS · 上限 %d FPS · %s画质\n" % [Engine.get_frames_per_second(),Engine.max_fps,Quality.NAMES[quality_index]]
	result += "窗口 %d×%d · 渲染 %d×%d · %s\n" % [pixels.x,pixels.y,world_view.size.x,world_view.size.y,DisplayPrefs.refresh_text()]
	result += "阶段平均 FPS： "+frame_stats.line("阶段/",["加载","静止","移动"])+"\n"
	result += "画质平均 FPS： "+frame_stats.line("画质/",Quality.NAMES)+"\n"
	result += "季节平均 FPS： "+frame_stats.line("季节/",["春季","夏季","秋季","冬季"])+"\n"
	result += "天气平均 FPS： "+frame_stats.line("天气/",["晴天","多云","下雨"])+"\n"
	result += "                 "+frame_stats.line("天气/",["雾天","下雪","雷雨"])+"\n"
	result += "绘制调用 %d · 图元 %d" % [int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))]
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
	var weather: int = stream.ecosystem.weather
	if weather not in [2,4,5]:
		return
	var snow := weather == 4
	var count: int = [32,56,86,120][quality_index]
	if weather==5:
		count += 22
	var area := weather_overlay.size
	if area.x <= 0 or area.y <= 0:
		return
	for i in count:
		var x := fposmod(i * 137.51 + _precip_time * (18.0 if snow else -96.0), area.x)
		var y := fposmod(i * 83.71 + _precip_time * (39.0 if snow else 480.0), area.y)
		if snow:
			weather_overlay.draw_circle(Vector2(x + sin(_precip_time+i)*8.0,y), 1.4 + fposmod(i,2.2), Color(0.91,0.95,1.0,0.72))
		else:
			weather_overlay.draw_line(Vector2(x,y), Vector2(x-5,y+19), Color(0.69,0.79,0.87,0.41),1.1,true)

func _input(event: InputEvent) -> void:
	if controller == null:
		return
	if event is InputEventScreenTouch:
		if not event.pressed:
			controller.touch_end(event.index)
			_blocked_touches.erase(event.index)
		elif Rect2(Vector2.ZERO, Vector2(size.x, maxf(60.0,top.size.y))).has_point(event.position):
			_blocked_touches[event.index] = true
			controller.cancel_touch()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and not event.pressed:
		controller.mouse(event)

func _unhandled_input(event: InputEvent) -> void:
	if controller == null or dialog.visible or not _blocked_touches.is_empty():
		return
	var handled := false
	if event is InputEventScreenTouch and event.pressed:
		controller.touch_start(event.index, event.position)
		handled = true
	elif event is InputEventScreenDrag:
		handled = controller.touch_drag(event.index, event.position)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		handled = controller.mouse(event)
	if handled:
		get_viewport().set_input_as_handled()
