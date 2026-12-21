extends RefCounted
## Shared menu styling. Layout uses the project's 1280 x 720 design viewport.

const INK := UiKit.STEEL_900   # menus share the UiKit palette (cover-derived identity)
const GOLD := UiKit.GOLD_HI
const FROST := UiKit.STEEL_200
const PANEL := UiKit.STEEL_700
const ERROR := Color("#ff8f82")
const COVER := "res://assets/cover.jpg"
const ICE := UiKit.GOLD
const STAGE := preload("res://scripts/ui/menu_stage.gd")
const COVER_FRAME := preload("res://scripts/ui/cover_frame.gd")
const SNOW := preload("res://scripts/ui/snow_fx.gd")


static func fill(node: Control, parent: Node) -> void:
	parent.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func backdrop(parent: Node) -> void:
	# Charcoal steel field (the cover frame supplies the colour) + the shared UiKit theme for every control below it.
	var bg := ColorRect.new()
	bg.color = UiKit.STEEL_900
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill(bg, parent)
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
	return UiKit.theme()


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
	var b := UiKit.button(parent, caption, action)
	if primary:
		b.add_theme_stylebox_override("normal", UiKit.button_box(UiKit.GOLD, UiKit.GOLD_HI, UiKit.GOLD_HI, 3, 2))
		b.add_theme_stylebox_override("hover", UiKit.button_box(UiKit.GOLD_HI, Color.WHITE, Color.WHITE, 3, 2))
		b.add_theme_stylebox_override("focus", UiKit.button_box(UiKit.GOLD_HI, Color.WHITE, Color.WHITE, 3, 2))
		for st in ["font_color", "font_hover_color", "font_focus_color"]:
			b.add_theme_color_override(st, UiKit.BANDANA)
	return b
