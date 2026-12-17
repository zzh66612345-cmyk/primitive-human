extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 and args.size() != 4:
		quit(1)
		return
	var base := args[1]
	var target := args[2]
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
	if before.version != base or not ProjectSettings.load_resource_pack(args[0],true):
		quit(2)
		return
	if args.size()==4:
		var interim: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
		if interim.version!="V0.12.9" or not ProjectSettings.load_resource_pack(args[3],true):
			quit(7)
			return
	var after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://updates/content.json"))
	var ground: Shader = load("res://src/map/shaders/ground.gdshader")
	var water: Shader = load("res://src/map/shaders/water.gdshader")
	var mesh: Script = load("res://src/map/terrain_mesh.gd")
	if ground == null or water == null or mesh == null or not ground.code.contains("shore_wet") or not ground.code.contains("forest_cover_map") or not water.code.contains("0.17,0.13,0.095"):
		quit(6)
		return
	var nature: Script=load("res://src/map/nature_meshes.gd")
	var world: Script=load("res://src/map/world_data.gd")
	if nature==null or world==null:
		quit(8)
		return
	var art: Script=load("res://src/map/source_art.gd")
	var library: Dictionary=art.load_library() if art!=null else {}
	if library.size()!=3:
		quit(9)
		return
	var tree: ArrayMesh=library["oak"][2]
	var crown:=tree.surface_get_material(1) as ShaderMaterial
	if tree.get_surface_count()!=2 or tree.get_aabb().size.z<3.0 or crown==null or crown.get_shader_parameter("leaf_surface")==null or crown.resource_name!="oak_crown_volumetric":
		quit(9)
		return
	var eco: GDScript=load("res://src/map/ecosystem.gd")
	if eco==null or not eco.can_instantiate() or not ResourceLoader.exists("res://src/map/species_models.gd"):
		quit(13)
		return
	var model: ArrayMesh=eco._model("cow",1)
	var mat: ShaderMaterial=eco._animal_material("cow")
	if model==null or mat==null or not mat.shader.code.contains("coat_colour") or model.get_aabb().size.y<1.7:
		quit(14)
		return
	var winter: Dictionary=eco.seasonal_visual(104.0,30.0)
	if float(winter.snow)<0.65:
		quit(15)
		return
	var catalog: Script=load("res://src/map/map_catalog.gd")
	var thumbnail: Script=load("res://src/map/map_thumbnail.gd")
	if catalog==null or thumbnail==null or catalog.settings("valley").size_metres!=4000 or thumbnail.SIZE!=640:
		quit(10)
		return
	var preview: Texture2D=load(thumbnail.path_for("valley"))
	if preview==null or preview.get_width()!=640:
		quit(11)
		return
	var prefs: Script = load("res://src/ui/display_settings.gd")
	var stats: Script = load("res://src/map/frame_stats.gd")
	var packed: PackedScene = load("res://src/ui/menu.tscn")
	if after.version != target or prefs==null or stats==null or packed==null or not ResourceLoader.exists("res://assets/terrain/v0124/forest_floor.png"):
		push_error("V0.12.10 valley content or protected settings missing")
		quit(3)
		return
	var menu := packed.instantiate()
	root.add_child(menu)
	await process_frame
	if menu.get("boot_ready")!=true or menu.get("_fps_caption")==null:
		quit(4)
		return
	menu.main_panel.get_child(1).pressed.emit()
	if not menu.map_setup.info.text.contains("4 × 4"):
		quit(12)
		return
	menu._open_settings()
	menu.settings_panel._quality_page()
	var caps_found := false
	for node in menu.settings_panel.detail.get_children():
		if node is OptionButton and node.item_count==4 and node.get_item_text(3)=="120 FPS":
			caps_found=true
			node.select(3)
			node.item_selected.emit(3)
	# V0.12 intentionally caps menus at 30 FPS even when the map is set to 120.
	# Verify both persistence of the user's gameplay setting and the menu cap.
	var saved := ConfigFile.new()
	var saved_ok := saved.load("user://display.cfg") == OK
	if not caps_found or not saved_ok or int(saved.get_value("display","fps",0)) != 120 or int(saved.get_value("display","mode",-1)) != 3 or Engine.max_fps != 30:
		push_error("V0.12 menu FPS cap or saved gameplay preference regression")
		quit(5)
		return
	print("PASS menu remains 30 FPS while gameplay preference saves 120 FPS")
	# Check the real updated map page and save API after mounting onto the APK.
	var save: GDScript=load("res://src/map/map_save.gd")
	var page_script: GDScript=load("res://src/map/map_page.gd")
	if save==null or not save.can_instantiate() or page_script==null or not page_script.can_instantiate():
		quit(16)
		return
	var spring: Dictionary=eco.seasonal_visual(0.0,30.0)
	if spring.snow>=0.10 or spring.temperature<8.0 or eco.SPECIES["pig"][1]!=96:
		quit(17)
		return
	menu._create_map("valley")
	var page: Control
	for child in root.get_children():
		if child.get("seed_value")==128304:
			page=child as Control
			break
	if page==null:
		quit(18)
		return
	var deadline:=Time.get_ticks_msec()+110000
	while page.controller==null and Time.get_ticks_msec()<deadline:
		await process_frame
	if page.controller==null:
		quit(19)
		return
	page.people_button.pressed.emit()
	if not is_instance_valid(page.people_preview) or page.people_preview.get_child_count()!=6:
		quit(22)
		return
	for actor:MeshInstance3D in page.people_preview.get_children():
		var p:=actor.position
		if absf(p.y+actor.mesh.get_aabb().position.y-page.stream.ground_at_rendered(p.x,p.z))>0.015:
			quit(23)
			return
	page.people_button.pressed.emit()
	if page.people_preview!=null:
		quit(24)
		return
	print("PASS mounted six human model preview")
	page._open_pause()
	var ecology: Node3D=page.stream.ecosystem
	page._select_individual("pig",0)
	if not page.pause_overlay.visible or not page.stream.suspended or not page.individual_panel.visible or ecology.total_count()<2000:
		quit(20)
		return
	page._save_game()
	var data: Dictionary=save.read()
	if data.is_empty() or data.records["pig"][0].id!=1 or not data.records["pig"][0].has("health_ratio"):
		quit(21)
		return
	print("PASS mounted map, menu, individual info and save")
	page._return()
	await process_frame
	print("PASS ", target, " published APK patch mount and menu")
	quit()
