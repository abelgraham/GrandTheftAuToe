extends RefCounted
## Shared menu styling. Layout uses the project's 1280 x 720 design viewport.

const INK := Color("#0b1825")
const GOLD := Color("#ffdc73")
const FROST := Color("#b2d2e3")
const PANEL := Color("#142b40")
const ERROR := Color("#ffb2a1")
const COVER := "res://assets/cover.jpg"


static func fill(node: Control, parent: Node) -> void:
	parent.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


static func backdrop(parent: Node) -> void:
	var bg := ColorRect.new()
	bg.color = INK
	fill(bg, parent)


static func cover(parent: Node) -> TextureRect:
	var art := TextureRect.new()
	art.texture = load(COVER)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	return art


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
	parent.add_child(field)
	return field


static func button(parent: Node, caption: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 42
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", style(GOLD if primary else PANEL, 8))
	b.add_theme_stylebox_override("hover", style(Color("#ffebad") if primary else Color("#27506d"), 8))
	b.add_theme_stylebox_override("pressed", style(FROST if primary else Color("#356281"), 8))
	b.add_theme_stylebox_override("disabled", style(Color("#112335"), 8))
	if primary:
		for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			b.add_theme_color_override(state, INK)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
