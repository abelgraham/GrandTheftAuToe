extends Control
## Title backdrop: the cover art cropped/aligned right (faces kept in frame), subtle mouse/idle parallax,
## faint plaid on the charcoal side, restrained falling snow. Never stretched; drawn, no child nodes.

const COVER := preload("res://assets/cover.jpg")
const AR := 1200.0 / 1097.0

var _t := 0.0
var _pan := Vector2.ZERO
var _flakes: Array[Vector4] = []   # x, y(0..1 phase), size, speed
var _grad: GradientTexture2D
var _vig: GradientTexture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 90:
		_flakes.append(Vector4(rng.randf(), rng.randf(), rng.randf_range(0.8, 2.4), rng.randf_range(0.5, 1.0)))
	_grad = _make_grad(Vector2(0, 0), Vector2(1, 0), [[0.0, Color(UiKit.STEEL_900, 1.0)], [0.3, Color(UiKit.STEEL_900, 0.55)], [1.0, Color(UiKit.STEEL_900, 0.0)]])
	_vig = _make_grad(Vector2(0, 0), Vector2(0, 1), [[0.0, Color(UiKit.BANDANA, 0.35)], [0.25, Color(UiKit.BANDANA, 0.0)], [0.7, Color(UiKit.BANDANA, 0.0)], [1.0, Color(UiKit.BANDANA, 0.75)]])


func _make_grad(from: Vector2, to: Vector2, stops: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s): return s[0]))
	g.colors = PackedColorArray(stops.map(func(s): return s[1]))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = from
	t.fill_to = to
	t.width = 256
	t.height = 256
	return t


## Rect (in this control's space) of the art before parallax: right-aligned, full height, slightly
## enlarged on ultrawide (never more than ~12% vertical crop; focal line keeps faces and the skyline).
func art_rect() -> Rect2:
	var w := size.x
	var h := size.y
	var aw := h * AR
	if w > h * 1.9:
		aw = minf(maxf(aw, w * 0.5), aw * 1.12)
	var ah := aw / AR
	var focus := 0.28
	var x := w - aw
	if w < h * 1.1:   # portrait/near square: centre it, menu overlays the lower third
		x = (w - aw) * 0.5
	return Rect2(x, -(ah - h) * focus, aw, ah)


func _process(delta: float) -> void:
	_t += delta
	var target := Vector2(sin(_t * 0.23) * 0.6, cos(_t * 0.17) * 0.4)
	var mp := get_local_mouse_position()
	if Rect2(Vector2.ZERO, size).has_point(mp):
		target += ((mp / size) - Vector2(0.5, 0.5)) * 1.4
	_pan = _pan.lerp(target, clampf(delta * 2.0, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), UiKit.STEEL_900)
	_draw_plaid(s)
	var r := art_rect()
	var pad := 14.0   # parallax slack
	var rr := Rect2(r.position - Vector2(pad, pad), r.size + Vector2(pad, pad) * 2.0)
	rr.position += _pan * pad
	# keep the art's right/bottom edges covering the viewport at the extremes
	draw_texture_rect(COVER, rr, false, Color(0.93, 0.95, 1.0))
	# cold grade
	draw_rect(rr, Color(0.05, 0.09, 0.16, 0.14))
	# charcoal fade from the left so menu text sits on dark steel
	var fx := maxf(0.0, rr.position.x)
	var fw := r.size.x * 0.42
	draw_texture_rect(_grad, Rect2(fx, 0, fw, s.y), false)
	if fx > 0.0:
		draw_rect(Rect2(0, 0, fx, s.y), Color(UiKit.STEEL_900, 1.0))
	draw_texture_rect(_vig, Rect2(Vector2.ZERO, s), false)
	_draw_snow(s)
	# gold hairline at the bottom
	draw_rect(Rect2(0, s.y - 3, s.x, 3), Color(UiKit.GOLD, 0.9))


func _draw_plaid(s: Vector2) -> void:
	var c := Color(UiKit.STEEL_300, 0.035)
	var x := 0.0
	var i := 0
	while x < s.x:
		draw_rect(Rect2(x, 0, 18 if i % 3 == 0 else 6, s.y), c)
		x += 62.0
		i += 1
	var y := 0.0
	i = 0
	while y < s.y:
		draw_rect(Rect2(0, y, s.x, 18 if i % 3 == 0 else 6), c)
		y += 62.0
		i += 1


func _draw_snow(s: Vector2) -> void:
	for f in _flakes:
		var depth := f.w
		var y := fposmod(f.y * s.y + _t * (22.0 + 40.0 * depth), s.y + 20.0) - 10.0
		var x := fposmod(f.x * s.x - _t * 8.0 * depth + sin(_t * 0.6 + f.x * 20.0) * 10.0 - _pan.x * 6.0 * depth, s.x + 20.0) - 10.0
		draw_circle(Vector2(x, y), f.z * (0.6 + 0.4 * depth), Color(0.93, 0.96, 1.0, 0.25 + 0.4 * depth))
