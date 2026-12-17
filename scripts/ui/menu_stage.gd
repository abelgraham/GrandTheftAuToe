extends Control
## Animated night backdrop: gradient sky, slow neon sweep, far snow, hazard stripes.
## Purely decorative; never blocks input and never waits on anything.

const SNOW := preload("res://scripts/ui/snow_fx.gd")
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	SNOW.snow(self, 42, 0.45, 38.0, 0.45)
	SNOW.snow(self, 16, 0.9, 70.0, 0.6)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var s := size
	var top := Color("#060d16")
	var bot := Color("#1a3a55")
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(0, s.y)]),
		PackedColorArray([top, top, bot, bot]))
	# distant skyline glow
	var glow := 0.5 + 0.5 * sin(_t * 0.6)
	draw_circle(Vector2(s.x * 0.2, s.y * 1.05), s.y * 0.75, Color(0.2, 0.55, 0.9, 0.06 + 0.03 * glow))
	draw_circle(Vector2(s.x * 0.85, s.y * 0.15), s.y * 0.5, Color(0.3, 0.6, 1.0, 0.04))
	# diagonal neon streak drifting slowly
	var x := fposmod(_t * 18.0, s.x + 400.0) - 200.0
	draw_line(Vector2(x, s.y), Vector2(x + 260, 0), Color(0.4, 0.8, 1.0, 0.05), 40.0)
	_stripe(0.0)
	_stripe(s.y - 10.0)


func _stripe(y: float) -> void:
	# warning-sign yellow / ink hazard stripe, 10px tall
	var w := size.x
	var step := 28.0
	draw_rect(Rect2(0, y, w, 10), Color("#0b1825"))
	var x := -10.0
	while x < w:
		draw_polygon(PackedVector2Array([Vector2(x + 10, y), Vector2(x + 24, y), Vector2(x + 14, y + 10), Vector2(x, y + 10)]),
			PackedColorArray([Color("#ffc928")]))
		x += step
