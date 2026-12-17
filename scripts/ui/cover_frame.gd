extends Control
## The game's cover art (assets/cover.jpg), always shown whole at its true aspect
## inside a bordered frame, with a slow "breathing" zoom that never crops it.

const COVER := "res://assets/cover.jpg"
var _img: TextureRect
var _t := 0.0
var _border: Control
const MARGIN := 8.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_img = TextureRect.new()
	_img.texture = load(COVER)
	_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_img)
	_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_border = Control.new()
	_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_border)
	_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_border.draw.connect(_draw_border)
	resized.connect(_layout)
	_layout()


func fit_rect() -> Rect2:
	var tex: Texture2D = _img.texture
	var ts := tex.get_size()
	var avail := size - Vector2(MARGIN, MARGIN) * 2.0
	var k := minf(avail.x / ts.x, avail.y / ts.y)
	var s := ts * k
	return Rect2((size - s) * 0.5, s)


func _layout() -> void:
	_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	_img.pivot_offset = _img.size * 0.5
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	var k := 0.975 + 0.025 * (0.5 + 0.5 * sin(_t * 0.35))
	_img.scale = Vector2(k, k)
	_border.queue_redraw()


func _draw() -> void:
	draw_rect(fit_rect(), Color("#060d16"), true)


func _draw_border() -> void:
	var r := fit_rect()
	var pulse := 0.5 + 0.5 * sin(_t * 1.4)
	_border.draw_rect(r.grow(6), Color(0.55, 0.85, 1.0, 0.35 + 0.3 * pulse), false, 2.0)
	_border.draw_rect(r.grow(-1.5), Color("#ffdc73"), false, 3.0)
