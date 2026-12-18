extends RefCounted
## Cheap procedural winter FX for menus: parallax snow (CPUParticles2D), vignette, hazard stripe.

static var _dot: Texture2D


static func dot() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 16
		t.height = 16
		_dot = t
	return _dot


## One snow layer over the 1280x720 design viewport.
static func snow(parent: Node, amount: int, size: float, speed: float, alpha: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = dot()
	p.amount = amount
	p.lifetime = 720.0 / speed + 1.0
	p.preprocess = p.lifetime
	p.position = Vector2(640, -20)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(1900, 4)   # wide: the window can be ultrawide
	p.direction = Vector2(-0.25, 1)
	p.spread = 12.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed * 0.8
	p.initial_velocity_max = speed * 1.2
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size
	p.angular_velocity_min = -20.0
	p.angular_velocity_max = 20.0
	p.color = Color(0.9, 0.96, 1.0, alpha)
	p.z_index = 0
	parent.add_child(p)
	return p


static func vignette(parent: Node, strength := 0.75) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.05, 0.09, 0.0))
	g.add_point(0.55, Color(0.02, 0.05, 0.09, 0.0))
	g.set_color(g.get_point_count() - 1, Color(0.02, 0.05, 0.09, strength))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.05, 0.95)
	t.width = 128
	t.height = 72
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r
