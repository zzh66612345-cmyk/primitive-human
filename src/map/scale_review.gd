extends Control
## Isolated metric comparison yard using the exact live models and tree library.
const Metric := preload("res://src/map/world_scale.gd")
const Animals := preload("res://src/map/animal_review.gd")
const FontUI := preload("res://assets/fonts/PrimitiveHumanUI.otf")
var viewport: SubViewport
var scene: Node3D
var camera: Camera3D
var page: Control
var samples: Dictionary = {}
var angle := 0.0
var distance := 32.0
var _wood := StandardMaterial3D.new()
var _ground := StandardMaterial3D.new()
var _water := StandardMaterial3D.new()

func setup(owner_page: Control) -> void:
	page=owner_page
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var container:=SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	container.stretch=true
	add_child(container)
	viewport=SubViewport.new()
	viewport.own_world_3d=true
	viewport.size=Vector2i(1280,720)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	scene=Node3D.new()
	viewport.add_child(scene)
	_ground.albedo_color=Color("#64754a")
	_ground.roughness=1.0
	_wood.albedo_color=Color("#8d6947")
	_wood.roughness=0.96
	_water.albedo_color=Color("#477c91")
	_water.roughness=0.42
	_box(Vector3(0,-0.10,0),Vector3(36,0.20,26),_ground)
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("#9bb4b8")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color("#e3e8e6")
	environment.environment.ambient_light_energy=0.7
	scene.add_child(environment)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-45,-35,0)
	sun.light_energy=0.95
	sun.shadow_enabled=true
	scene.add_child(sun)
	_add_person("男性",page.people_preview,Vector3(-0.9,0,2.4),Metric.MALE_HEIGHT)
	_add_person("女性",page.female_preview,Vector3(0.9,0,2.4),Metric.FEMALE_HEIGHT)
	var positions:=[Vector3(-5.1,0,2.2),Vector3(4.2,0,2.2),Vector3(-3.3,0,5.1),Vector3(-6.1,0,5.1),Vector3(-4.7,0,7.3),Vector3(-1.7,0,6.2),Vector3(2.2,0.08,6.1)]
	_box(Vector3(2.2,0.025,6.1),Vector3(1.1,0.05,1.0),_water)
	for i in Animals.KINDS.size():
		var kind: String=Animals.KINDS[i]
		_add_animal(kind,Animals.LABELS[i],positions[i])
	var heights:=[2.2,5.5,10.0,15.5]
	var tree_positions:=[Vector3(-12,0,-2),Vector3(-8,0,-5),Vector3(-1,0,-7),Vector3(9,0,-8)]
	for i in 4:
		var kind: String="pine" if i==3 else "oak"
		var tree:=MeshInstance3D.new()
		tree.mesh=page.stream.source_art[kind][2]
		tree.position=tree_positions[i]
		tree.scale=Vector3.ONE*float(heights[i])/Metric.TREE_REFERENCE_HEIGHT
		scene.add_child(tree)
		samples["tree"+str(i)]=tree
		_label(Metric.TREE_CLASS_NAMES[i]+" %.1f m"%heights[i],tree.position+Vector3(0,0.35,1.4))
	_add_house(Vector3(10.5,0,3.8))
	_add_ruler(Vector3(-0.15,0,4.1))
	camera=Camera3D.new()
	camera.fov=56.0
	camera.near=0.05
	camera.far=100.0
	scene.add_child(camera)
	camera.current=true
	_pose()
	var panel:=PanelContainer.new()
	panel.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	panel.offset_left=12
	panel.offset_top=12
	panel.offset_right=-12
	add_child(panel)
	var bar:=HBoxContainer.new()
	panel.add_child(bar)
	var title:=Label.new()
	title.text="比例测试场 · 1单位=1米"
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	_button(bar,"左转",func(): angle-=0.35; _pose())
	_button(bar,"右转",func(): angle+=0.35; _pose())
	_button(bar,"放大",func(): distance=maxf(16.0,distance-4.0); _pose())
	_button(bar,"缩小",func(): distance=minf(48.0,distance+4.0); _pose())
	_button(bar,"返回地图",func(): page._close_scale_review())

func _pose() -> void:
	var target:=Vector3(0,4.3,-0.4)
	camera.position=target+Vector3(sin(angle)*distance,distance*0.24,cos(angle)*distance)
	camera.look_at(target)

func _button(parent: Control, title: String, action: Callable) -> void:
	var button:=Button.new()
	button.text=title
	button.custom_minimum_size=Vector2(70,42)
	button.pressed.connect(action)
	parent.add_child(button)

func _box(position: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var instance:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=dimensions
	instance.mesh=mesh
	instance.material_override=material
	instance.position=position
	scene.add_child(instance)
	return instance

func _beam(a: Vector3,b: Vector3,width: float) -> void:
	var delta:=b-a
	var instance:=_box((a+b)*0.5,Vector3(width,delta.length(),width),_wood)
	instance.basis=Basis(Quaternion(Vector3.UP,delta.normalized()))

func _label(text: String,p: Vector3) -> void:
	var label:=Label3D.new()
	label.text=text
	label.font=FontUI
	label.font_size=44
	label.pixel_size=0.006
	label.outline_size=7
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.position=p
	scene.add_child(label)

func _add_person(name: String, original: MeshInstance3D, p: Vector3, height: float) -> void:
	if not is_instance_valid(original):
		return
	var model:=MeshInstance3D.new()
	model.mesh=original.mesh
	model.scale=Vector3.ONE*Metric.adult_scale(model.mesh,height)
	model.position=p-Vector3.UP*model.mesh.get_aabb().position.y*model.scale.y
	scene.add_child(model)
	samples[name]=model
	_label(name+" %.2f m"%height,p+Vector3.UP*(height+0.25))

func _add_animal(kind: String,name: String,p: Vector3) -> void:
	var packed:=load(Animals.path_for(kind,0)) as PackedScene
	if packed==null:
		return
	var model:=packed.instantiate() as Node3D
	var bounds:=Animals.scene_bounds(model)
	var factor:=Animals.scale_for(kind,bounds)
	var centre:=bounds.get_center()
	var pivot:=Node3D.new()
	pivot.position=p-Vector3(centre.x,bounds.position.y,centre.z)*factor
	pivot.scale=Vector3.ONE*factor
	pivot.add_child(model)
	Animals.configure_meshes(model,0,kind)
	scene.add_child(pivot)
	samples[kind]=pivot
	_label(name+" %.2f m"%float(Metric.ANIMAL_LENGTH[kind]),p+Vector3.UP*(bounds.size.y*factor+0.27))

func _add_house(origin: Vector3) -> void:
	var w:=Metric.HOUSE_SIZE.x*0.5
	var d:=Metric.HOUSE_SIZE.z*0.5
	var h:=Metric.HOUSE_EAVE
	var ridge:=Metric.HOUSE_SIZE.y
	for x in [-w,w]:
		for z in [-d,d]:
			_beam(origin+Vector3(x,0,z),origin+Vector3(x,h,z),0.16)
		_beam(origin+Vector3(x,h,-d),origin+Vector3(x,h,d),0.14)
	for z in [-d,0.0,d]:
		_beam(origin+Vector3(-w,h,z),origin+Vector3(w,h,z),0.13)
		_beam(origin+Vector3(-w,h,z),origin+Vector3(0,ridge,z),0.13)
		_beam(origin+Vector3(w,h,z),origin+Vector3(0,ridge,z),0.13)
	_beam(origin+Vector3(0,ridge,-d),origin+Vector3(0,ridge,d),0.15)
	for x in [-0.55,0.55]:
		_beam(origin+Vector3(x,0,d),origin+Vector3(x,Metric.HOUSE_DOOR_HEIGHT,d),0.12)
	_beam(origin+Vector3(-0.55,Metric.HOUSE_DOOR_HEIGHT,d),origin+Vector3(0.55,Metric.HOUSE_DOOR_HEIGHT,d),0.12)
	_label("木屋尺度样架 4×5×3 m\n门高 1.9 m",origin+Vector3(0,ridge+0.4,d))

func _add_ruler(p: Vector3) -> void:
	var dark:=StandardMaterial3D.new()
	dark.albedo_color=Color("#3d3429")
	var light:=StandardMaterial3D.new()
	light.albedo_color=Color("#d5c6a4")
	for i in 4:
		_box(p+Vector3(0,0.25+i*0.5,0),Vector3(0.09,0.5,0.09),light if i%2==0 else dark)
	_label("2 m",p+Vector3.UP*2.2)
