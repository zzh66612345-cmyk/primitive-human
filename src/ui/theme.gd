extends RefCounted

const GOLD := Color("#e9ce9d")
const CREAM := Color("#f4e8cf")
const MUTED := Color("#d2c3aa")
const INNER := Color("#241b13")
const BORDER := Color("#695638")
const DARK := Color("#1c1913ef")
const BUTTON_NORMAL := Color("#362d21")
const BUTTON_HOVER := Color("#55412a")
const BUTTON_PRESSED := Color("#665132")
const DISABLED := Color("#968d7d")
static var _theme: Theme

static func box(fill: Color, border: Color, radius: int, width: int, padding := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	if padding > 0:
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			style.set_content_margin(side, padding)
	return style

static func _icon(fill: Color, outline: Color, w: int, h: int, radius: int) -> ImageTexture:
	var image := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var dx := maxi(radius - x, x - w + radius + 1)
			var dy := maxi(radius - y, y - h + radius + 1)
			if Vector2(maxi(dx, 0), maxi(dy, 0)).length() <= radius:
				var is_edge := x in [0, w - 1] or y in [0, h - 1]
				image.set_pixel(x, y, outline if is_edge else fill)
	return ImageTexture.create_from_image(image)

static func shared() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = preload("res://assets/fonts/PrimitiveHumanUI.otf")
	_theme.default_font_size = 19
	style_control(_theme, &"Button")
	style_control(_theme, &"OptionButton")
	style_control(_theme, &"CheckButton")

	_theme.set_color("font_color", "Label", CREAM)
	_theme.set_color("default_color", "RichTextLabel", CREAM)
	var field := box(INNER, BORDER, 7, 1, 8)
	var field_focus := box(Color.TRANSPARENT, GOLD, 7, 2)
	for type in ["LineEdit", "TextEdit"]:
		_theme.set_stylebox("normal", type, field)
		_theme.set_stylebox("read_only", type, field)
		_theme.set_stylebox("focus", type, field_focus)
		_theme.set_color("font_color", type, CREAM)
		_theme.set_color("font_readonly_color", type, CREAM)
		_theme.set_color("font_placeholder_color", type, MUTED)
		_theme.set_color("font_selected_color", type, CREAM)
		_theme.set_color("selection_color", type, BUTTON_HOVER)
		_theme.set_color("caret_color", type, GOLD)

	_theme.set_stylebox("panel", "PopupMenu", box(INNER, BORDER, 9, 2, 7))
	_theme.set_stylebox("hover", "PopupMenu", box(BUTTON_HOVER, GOLD, 6, 1))
	_theme.set_color("font_color", "PopupMenu", CREAM)
	_theme.set_color("font_hover_color", "PopupMenu", GOLD)
	_theme.set_color("font_disabled_color", "PopupMenu", DISABLED)
	_theme.set_constant("v_separation", "PopupMenu", 13)

	_theme.set_stylebox("background", "ProgressBar", box(INNER, BORDER, 7, 1))
	_theme.set_stylebox("fill", "ProgressBar", box(Color("#8c692f"), GOLD, 7, 1))
	_theme.set_color("font_color", "ProgressBar", CREAM)
	_theme.set_stylebox("slider", "HSlider", box(INNER, BORDER, 4, 1))
	_theme.set_stylebox("grabber_area", "HSlider", box(BUTTON_HOVER, BORDER, 4, 1))
	_theme.set_stylebox("grabber_area_highlight", "HSlider", box(BUTTON_PRESSED, GOLD, 4, 1))
	_theme.set_icon("grabber", "HSlider", _icon(GOLD, BORDER, 23, 23, 10))
	_theme.set_icon("grabber_highlight", "HSlider", _icon(CREAM, GOLD, 23, 23, 10))
	_theme.set_icon("grabber_disabled", "HSlider", _icon(DISABLED, BORDER, 23, 23, 10))
	for type in ["HScrollBar", "VScrollBar"]:
		_theme.set_stylebox("scroll", type, box(INNER, BORDER, 4, 1, 3))
		_theme.set_stylebox("grabber", type, box(BUTTON_HOVER, BORDER, 4, 1, 3))
		_theme.set_stylebox("grabber_highlight", type, box(BUTTON_PRESSED, GOLD, 4, 1, 3))
		_theme.set_stylebox("grabber_pressed", type, box(BUTTON_PRESSED, GOLD, 4, 1, 3))
	for state in ["checked", "unchecked", "checked_disabled", "unchecked_disabled"]:
		var enabled: bool = state == "checked"
		var icon := _icon(GOLD if enabled else INNER, BORDER, 22, 16, 5)
		_theme.set_icon(state, "CheckButton", icon)
	return _theme

static func style_control(target: Theme, type: StringName) -> void:
	for property in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		target.set_color(property, type, CREAM)
	target.set_color("font_disabled_color", type, DISABLED)
	target.set_stylebox("normal", type, box(BUTTON_NORMAL, BORDER, 7, 1))
	target.set_stylebox("hover", type, box(BUTTON_HOVER, GOLD, 7, 1))
	target.set_stylebox("pressed", type, box(BUTTON_PRESSED, GOLD, 7, 2))
	target.set_stylebox("hover_pressed", type, box(BUTTON_PRESSED, GOLD, 7, 2))
	target.set_stylebox("disabled", type, box(Color("#27241e"), Color("#444039"), 7, 1))
	target.set_stylebox("focus", type, box(Color.TRANSPARENT, GOLD, 7, 2))
