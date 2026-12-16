extends PanelContainer

signal confirmed(id: String)
signal cancelled

const Catalog := preload("res://src/map/map_catalog.gd")
const Thumbnail := preload("res://src/map/map_thumbnail.gd")
const Visual := preload("res://src/ui/theme.gd")

var cards: Array[Button] = []
var selected_id := ""
var confirm_button: Button
var heading: Label
var info: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Visual.shared()
	add_theme_stylebox_override("panel", Visual.box(Color("#211a13"), Visual.BORDER, 0, 0, 22))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	add_child(stack)
	var title := Label.new()
	title.text = "选择地图"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Visual.GOLD)
	stack.add_child(title)
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	stack.add_child(body)
	var maps_scroll := ScrollContainer.new()
	maps_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	maps_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(maps_scroll)
	var grid := GridContainer.new()
	grid.columns = 1
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	maps_scroll.add_child(grid)
	var group := ButtonGroup.new()
	for item in Catalog.MAPS:
		var card := Button.new()
		card.toggle_mode = true
		card.button_group = group
		card.custom_minimum_size = Vector2(310, 320)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("pressed", Visual.box(Visual.BUTTON_PRESSED, Visual.GOLD, 8, 2))
		card.tooltip_text = item.name
		card.pressed.connect(select.bind(item.id))
		grid.add_child(card)
		cards.append(card)
		var content := VBoxContainer.new()
		content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		content.offset_left = 6.0
		content.offset_right = -6.0
		content.offset_top = 6.0
		content.offset_bottom = -5.0
		content.mouse_filter = MOUSE_FILTER_IGNORE
		card.add_child(content)
		var picture := TextureRect.new()
		var path := Thumbnail.path_for(item.id)
		if ResourceLoader.exists(path):
			picture.texture = load(path)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size_flags_vertical = SIZE_EXPAND_FILL
		picture.mouse_filter = MOUSE_FILTER_IGNORE
		content.add_child(picture)
		var caption := Label.new()
		caption.text = item.name
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 17)
		caption.mouse_filter = MOUSE_FILTER_IGNORE
		content.add_child(caption)
	var information := PanelContainer.new()
	information.custom_minimum_size.x = 257
	information.add_theme_stylebox_override("panel", Visual.box(Visual.INNER, Visual.BORDER, 8, 1, 12))
	body.add_child(information)
	var details_scroll := ScrollContainer.new()
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	information.add_child(details_scroll)
	var text_stack := VBoxContainer.new()
	text_stack.size_flags_horizontal = SIZE_EXPAND_FILL
	details_scroll.add_child(text_stack)
	heading = Label.new()
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", Visual.GOLD)
	text_stack.add_child(heading)
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 16)
	text_stack.add_child(info)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 12)
	stack.add_child(actions)
	var back := Button.new()
	back.text = "返回"
	back.custom_minimum_size = Vector2(130, 46)
	back.pressed.connect(func(): cancelled.emit())
	actions.add_child(back)
	confirm_button = Button.new()
	confirm_button.text = "确定进入游戏"
	confirm_button.custom_minimum_size = Vector2(180, 46)
	confirm_button.pressed.connect(func(): confirmed.emit(selected_id))
	actions.add_child(confirm_button)
	select(Catalog.MAPS[0].id)

func select(id: String) -> void:
	var item := Catalog.find(id)
	if item.is_empty():
		return
	selected_id = id
	cards[Catalog.MAPS.find(item)].set_pressed_no_signal(true)
	heading.text = item.name
	info.text = "面积  4 × 4 公里\n地形  %s\n气候  %s\n水源  %s\n森林  %s\n资源  %s\n建设空间  %s\n生存难度  %s" % [
		item.terrain, item.climate, item.water, item.forest, item.resources, item.building, item.difficulty]
