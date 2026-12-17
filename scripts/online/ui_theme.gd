extends RefCounted
## Shared menu styling. Layout uses the project's 1280 x 720 design viewport.

const INK := Color("#0b1825")
const GOLD := Color("#ffdc73")
const FROST := Color("#b2d2e3")
const PANEL := Color("#142b40")
const ERROR := Color("#ffb2a1")
const COVER := "res://assets/cover.jpg"
const ICE := Color("#6fd3ff")
const STAGE := preload("res://scripts/ui/menu_stage.gd")
const COVER_FRAME := preload("res://scripts/ui/cover_frame.gd")
const SNOW := preload("res://scripts/ui/snow_fx.gd")


static func fill(node: Control, parent: Node) -> void:
	parent.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func backdrop(parent: Node) -> void:
	# Night sky + snow + hazard stripes, and the shared theme for every control below it.
	var stage := Control.new()
	stage.set_script(STAGE)
	fill(stage, parent)
	if parent is Control:
		(parent as Control).theme = make_theme()


## The cover, whole and uncropped, in an animated frame. Callers set position/size/modulate.
static func cover(parent: Node) -> Control:
	var art := Control.new()
	art.set_script(COVER_FRAME)
	parent.add_child(art)
	return art


## Snow + vignette drawn above everything added so far (call last when building a screen).
static func finish(parent: Node) -> void:
	var snow = SNOW.snow(parent, 14, 1.3, 95.0, 0.7)
	snow.z_index = 5
	var v := SNOW.vignette(parent, 0.7)
	v.z_index = 4


static func make_theme() -> Theme:
	var th := Theme.new()
	th.set_color("font_color", "Label", Color("#eaf4fb"))
	th.set_stylebox("normal", "LineEdit", field_style(false))
	th.set_stylebox("focus", "LineEdit", field_style(true))
	th.set_stylebox("read_only", "LineEdit", field_style(false))
	th.set_color("font_color", "LineEdit", Color("#f4fbff"))
	th.set_color("font_placeholder_color", "LineEdit", Color("#88a6ba"))
	th.set_color("caret_color", "LineEdit", GOLD)
	th.set_font_size("font_size", "LineEdit", 18)
	th.set_stylebox("normal", "OptionButton", field_style(false))
	th.set_stylebox("hover", "OptionButton", field_style(true))
	th.set_stylebox("pressed", "OptionButton", field_style(true))
	th.set_stylebox("focus", "OptionButton", field_style(true))
	th.set_color("font_color", "OptionButton", Color("#f4fbff"))
	th.set_color("font_hover_color", "OptionButton", Color.WHITE)
	th.set_font_size("font_size", "OptionButton", 18)
	th.set_stylebox("panel", "PopupMenu", style(Color("#0f2236"), 6))
	th.set_stylebox("hover", "PopupMenu", style(Color("#27506d"), 6))
	th.set_font_size("font_size", "PopupMenu", 18)
	return th


static func field_style(focused: bool) -> StyleBoxFlat:
	var box := style(Color("#0c1c2c"), 10)
	box.set_border_width_all(2)
	box.border_color = GOLD if focused else Color("#3a6486")
	return box


static func btn_style(fill: Color, border: Color, bw := 2, pad := 10) -> StyleBoxFlat:
	var box := style(fill, pad)
	box.set_border_width_all(bw)
	box.border_color = border
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 6
	box.shadow_offset = Vector2(0, 3)
	return box


static func style(color: Color, pad := 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(6)
	box.set_content_margin_all(pad)
	return box


static func label(parent: Node, caption: String, size := 16, color := Color.WHITE) -> Label:
	var field := Label.new()
	field.text = caption
	field.add_theme_font_size_override("font_size", size)
	field.add_theme_color_override("font_color", color)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size >= 30:
		field.add_theme_color_override("font_outline_color", Color("#04101c"))
		field.add_theme_constant_override("outline_size", maxi(6, size / 5))
		field.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		field.add_theme_constant_override("shadow_offset_y", 3)
	elif color == GOLD:
		field.add_theme_color_override("font_outline_color", Color("#04101c"))
		field.add_theme_constant_override("outline_size", 4)
	parent.add_child(field)
	return field


static func button(parent: Node, caption: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 50
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 22 if primary else 20)
	var n := Color("#ffdc73") if primary else PANEL
	var h := Color("#fff0b8") if primary else Color("#27506d")
	var p := Color("#b2d2e3") if primary else Color("#356281")
	b.add_theme_stylebox_override("normal", btn_style(n, Color("#fff6d0") if primary else Color("#2d5879")))
	b.add_theme_stylebox_override("hover", btn_style(h, ICE, 3))
	b.add_theme_stylebox_override("pressed", btn_style(p, Color.WHITE, 3))
	b.add_theme_stylebox_override("focus", btn_style(h, Color.WHITE, 3))
	var d := btn_style(Color("#0e1b29"), Color("#1d3347"), 2)
	d.shadow_size = 0
	b.add_theme_stylebox_override("disabled", d)
	var ink := INK if primary else Color("#eaf4fb")
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(state, ink)
	if not primary:
		b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("#7f9bb0"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b
