class_name PedPaint
extends RefCounted
## Paints the 512x512 pedestrian atlas (layout: PedAtlas). Hand-painted PS2-style faces + clothing detail.
## API: PedPaint.atlas(spec) -> ImageTexture (cached), PedPaint.image(spec) -> Image, preset(name), random_spec(rng, role).
## Only Image.fill_rect / blend_rect / set_pixel are used (web-safe); translucent shapes go through a scratch image.

const S := 512

static var _cache := {}
static var _im: Image
static var _scr: Image
static var _rng := RandomNumberGenerator.new()
static var _tiles := {}
static var _ready := false

const FONT := {
	"A": ".#.,#.#,###,#.#,#.#", "B": "##.,#.#,##.,#.#,##.", "C": ".##,#..,#..,#..,.##", "D": "##.,#.#,#.#,#.#,##.",
	"E": "###,#..,##.,#..,###", "F": "###,#..,##.,#..,#..", "G": ".##,#..,#.#,#.#,.##", "H": "#.#,#.#,###,#.#,#.#",
	"I": "###,.#.,.#.,.#.,###", "J": "..#,..#,..#,#.#,.#.", "K": "#.#,#.#,##.,#.#,#.#", "L": "#..,#..,#..,#..,###",
	"M": "#.#,###,###,#.#,#.#", "N": "##.,#.#,#.#,#.#,#.#", "O": ".#.,#.#,#.#,#.#,.#.", "P": "##.,#.#,##.,#..,#..",
	"Q": ".#.,#.#,#.#,###,.##", "R": "##.,#.#,##.,#.#,#.#", "S": ".##,#..,.#.,..#,##.", "T": "###,.#.,.#.,.#.,.#.",
	"U": "#.#,#.#,#.#,#.#,###", "V": "#.#,#.#,#.#,#.#,.#.", "W": "#.#,#.#,###,###,#.#", "X": "#.#,#.#,.#.,#.#,#.#",
	"Y": "#.#,#.#,.#.,.#.,.#.", "Z": "###,..#,.#.,#..,###", "0": "###,#.#,#.#,#.#,###", "1": ".#.,##.,.#.,.#.,###",
	"2": "##.,..#,.#.,#..,###", "3": "##.,..#,.#.,..#,##.", "4": "#.#,#.#,###,..#,..#", "5": "###,#..,##.,..#,##.",
	"6": ".##,#..,###,#.#,###", "7": "###,..#,.#.,.#.,.#.", "8": "###,#.#,###,#.#,###", "9": "###,#.#,###,..#,##.",
	"-": "...,...,###,...,...", ".": "...,...,...,...,.#."}

# ------------------------------------------------------------------ public API

static func atlas(spec: Dictionary) -> ImageTexture:
	var key := var_to_str(spec)
	if _cache.has(key):
		return _cache[key]
	var tex := ImageTexture.create_from_image(image(spec))
	_cache[key] = tex
	return tex


static func image(spec_in: Dictionary) -> Image:
	_setup()
	var sp := _norm(spec_in)
	_rng.seed = hash(var_to_str(spec_in))
	_im = Image.create(S, S, false, Image.FORMAT_RGBA8)
	_im.fill(Color(0.42, 0.42, 0.42))
	_paint_head(sp)
	_paint_torso(sp)
	_paint_arm(sp)
	_paint_leg(sp)
	_paint_hand(sp)
	_paint_shoe(sp)
	_paint_hair(sp)
	_paint_decals(sp)
	var out := _im
	_im = null
	return out


static func preset(name: String) -> Dictionary:
	match name:
		"aaron":
			return {"skin": Color(0.93, 0.76, 0.66),
				"face": {"eye_color": Color(0.32, 0.22, 0.14), "brow": Color(0.25, 0.16, 0.1), "brow_thick": 0.55, "nose": 0.5, "mouth": 0.55,
					"lip": Color(0.72, 0.42, 0.40), "age": 0.12, "stubble": 0.0, "freckles": 0.0, "blush": 0.3, "glasses": "square"},
				"hair": {"color": Color(0.35, 0.22, 0.13), "style": "sidepart"},
				"top": {"kind": "flannel", "color": Color(0.17, 0.17, 0.19), "color2": Color(0.92, 0.92, 0.9), "pattern": "plaid", "logo_text": "MN", "under": Color(0.05, 0.05, 0.06), "chain": true},
				"bottom": {"kind": "jeans", "color": Color(0.16, 0.2, 0.3)},
				"shoes": {"kind": "boots", "color": Color(0.16, 0.11, 0.09), "sole": Color(0.08, 0.07, 0.06)},
				"gloves": false, "scarf": null}
		"johnny":
			return {"skin": Color(0.96, 0.77, 0.69),
				"face": {"eye_color": Color(0.25, 0.38, 0.5), "brow": Color(0.12, 0.09, 0.07), "brow_thick": 0.5, "nose": 0.5, "mouth": 0.5,
					"lip": Color(0.75, 0.45, 0.43), "age": 0.2, "stubble": 0.25, "freckles": 0.0, "blush": 0.4, "glasses": ""},
				"hair": {"color": Color(0.08, 0.07, 0.07), "style": "short"},
				"top": {"kind": "tee", "color": Color(0.78, 0.2, 0.18), "color2": Color(0.95, 0.93, 0.9), "pattern": "plain"},
				"bottom": {"kind": "slacks", "color": Color(0.1, 0.1, 0.12)},
				"shoes": {"kind": "sneakers", "color": Color(0.1, 0.1, 0.11), "sole": Color(0.9, 0.9, 0.88)},
				"gloves": false, "scarf": null}
	return random_spec(RandomNumberGenerator.new(), "ped")


static func random_spec(rng: RandomNumberGenerator, role: String) -> Dictionary:
	var tones := [Color(0.96, 0.8, 0.7), Color(0.92, 0.74, 0.62), Color(0.85, 0.64, 0.5), Color(0.72, 0.5, 0.36), Color(0.55, 0.37, 0.26), Color(0.38, 0.25, 0.18), Color(0.97, 0.84, 0.76)]
	var hairs := [Color(0.08, 0.07, 0.06), Color(0.25, 0.16, 0.1), Color(0.4, 0.27, 0.15), Color(0.72, 0.58, 0.3), Color(0.55, 0.55, 0.55), Color(0.82, 0.82, 0.8), Color(0.5, 0.2, 0.1)]
	var eyes := [Color(0.3, 0.2, 0.12), Color(0.25, 0.38, 0.55), Color(0.3, 0.45, 0.3), Color(0.15, 0.12, 0.1), Color(0.4, 0.33, 0.2)]
	var styles := ["short", "long", "ponytail", "buzz", "sidepart", "shag", "curly", "bald", "bun", "balding"]
	var skin: Color = tones[rng.randi() % tones.size()]
	var age := rng.randf()
	var male := rng.randf() < 0.55
	var hc: Color = hairs[rng.randi() % hairs.size()]
	if age > 0.75 and rng.randf() < 0.7:
		hc = Color(0.7, 0.7, 0.7).lerp(hc, rng.randf() * 0.3)
	var gl: Array = ["", "", "", "", "round", "square", "aviator", "sun"]
	var spec := {"skin": skin,
		"face": {"eye_color": eyes[rng.randi() % eyes.size()], "brow": hc.darkened(0.3), "brow_thick": rng.randf(), "nose": rng.randf(), "mouth": rng.randf(),
			"lip": skin.darkened(0.25).lerp(Color(0.7, 0.28, 0.3), 0.5 if not male else 0.3), "age": age,
			"stubble": (rng.randf() * 0.9 if rng.randf() < 0.45 else 0.0) if male else 0.0,
			"freckles": rng.randf() * 0.8 if rng.randf() < 0.2 else 0.0, "blush": 0.2 + rng.randf() * 0.5,
			"glasses": gl[rng.randi() % gl.size()]},
		"hair": {"color": hc, "style": styles[rng.randi() % styles.size()]},
		"gloves": false, "scarf": null}
	var pal := [Color(0.55, 0.12, 0.1), Color(0.12, 0.25, 0.45), Color(0.15, 0.35, 0.2), Color(0.8, 0.45, 0.1), Color(0.2, 0.2, 0.22), Color(0.45, 0.45, 0.5),
		Color(0.7, 0.65, 0.5), Color(0.3, 0.15, 0.35), Color(0.75, 0.75, 0.72), Color(0.08, 0.35, 0.4), Color(0.6, 0.55, 0.15)]
	var c: Color = pal[rng.randi() % pal.size()]
	var c2: Color = pal[rng.randi() % pal.size()]
	var jeanc := [Color(0.16, 0.2, 0.3), Color(0.2, 0.26, 0.38), Color(0.1, 0.1, 0.12), Color(0.3, 0.27, 0.2)]
	var winter := rng.randf() < 0.8
	match role:
		"cop":
			spec["top"] = {"kind": "coat", "color": Color(0.1, 0.14, 0.26), "color2": Color(0.85, 0.75, 0.3), "pattern": "logo", "logo_text": "POLICE"}
			spec["bottom"] = {"kind": "slacks", "color": Color(0.08, 0.1, 0.18)}
			spec["shoes"] = {"kind": "dress", "color": Color(0.05, 0.05, 0.05), "sole": Color(0.04, 0.04, 0.04)}
			spec["gloves"] = Color(0.05, 0.05, 0.06) if rng.randf() < 0.6 else false
			spec["hair"]["style"] = ["short", "buzz", "sidepart", "balding"][rng.randi() % 4]
		"clerk":
			spec["top"] = {"kind": "sweater" if rng.randf() < 0.5 else "tee", "color": c, "color2": c2, "pattern": "stripes" if rng.randf() < 0.4 else "plain"}
			spec["bottom"] = {"kind": "slacks", "color": jeanc[rng.randi() % 4]}
			spec["shoes"] = {"kind": "sneakers", "color": Color(0.85, 0.85, 0.85), "sole": Color(0.9, 0.9, 0.9)}
		"worker":
			var k: String = ["coveralls", "hoodie", "puffer", "flannel"][rng.randi() % 4]
			spec["top"] = {"kind": k, "color": [Color(0.55, 0.38, 0.12), Color(0.14, 0.22, 0.4), Color(0.7, 0.35, 0.08), c][rng.randi() % 4], "color2": Color(0.9, 0.85, 0.3),
				"pattern": "plaid" if k == "flannel" else "plain"}
			spec["bottom"] = {"kind": ["cargo", "jeans"][rng.randi() % 2], "color": Color(0.35, 0.3, 0.2) if rng.randf() < 0.5 else jeanc[rng.randi() % 4]}
			spec["shoes"] = {"kind": "work", "color": Color(0.5, 0.36, 0.16), "sole": Color(0.15, 0.13, 0.1)}
			spec["gloves"] = Color(0.7, 0.55, 0.2) if rng.randf() < 0.5 else false
		_:
			var kinds: Array = ["parka", "puffer", "flannel", "hoodie", "coat", "sweater", "puffer", "parka", "tee"] if winter else ["tee", "jersey", "hoodie", "flannel", "sweater"]
			var k2: String = kinds[rng.randi() % kinds.size()]
			var pat := "plain"
			if k2 == "flannel":
				pat = "plaid"
			elif rng.randf() < 0.15:
				pat = "stripes"
			elif rng.randf() < 0.15:
				pat = "logo"
			spec["top"] = {"kind": k2, "color": c, "color2": c2, "pattern": pat, "logo_text": ["MN", "VIKES", "WILD", "NORTH", "GOPHER", "SKOL"][rng.randi() % 6]}
			spec["bottom"] = {"kind": ["jeans", "jeans", "cargo", "slacks", "sweats", "skirt" if not male else "jeans"][rng.randi() % 6], "color": jeanc[rng.randi() % 4] if rng.randf() < 0.7 else c2.darkened(0.4)}
			spec["shoes"] = {"kind": ["boots", "sneakers", "boots", "dress", "work"][rng.randi() % 5], "color": [Color(0.16, 0.11, 0.09), Color(0.85, 0.85, 0.85), Color(0.08, 0.08, 0.09), Color(0.45, 0.3, 0.15)][rng.randi() % 4], "sole": Color(0.1, 0.09, 0.08)}
			if winter and rng.randf() < 0.45:
				spec["gloves"] = pal[rng.randi() % pal.size()].darkened(0.3)
			if winter and rng.randf() < 0.4:
				spec["scarf"] = pal[rng.randi() % pal.size()]
	return spec


# ------------------------------------------------------------------ setup + tiles

static func _norm(sp: Dictionary) -> Dictionary:
	var d := {"skin": Color(0.9, 0.72, 0.6),
		"face": {"eye_color": Color(0.3, 0.2, 0.12), "brow": Color(0.2, 0.14, 0.1), "brow_thick": 0.5, "nose": 0.5, "mouth": 0.5, "lip": Color(0.7, 0.4, 0.38), "age": 0.3, "stubble": 0.0, "freckles": 0.0, "blush": 0.3, "glasses": ""},
		"hair": {"color": Color(0.2, 0.14, 0.1), "style": "short"},
		"top": {"kind": "tee", "color": Color(0.5, 0.5, 0.55), "color2": Color(0.9, 0.9, 0.9), "pattern": "plain", "logo_text": "", "under": null, "chain": false},
		"bottom": {"kind": "jeans", "color": Color(0.16, 0.2, 0.3)},
		"shoes": {"kind": "sneakers", "color": Color(0.8, 0.8, 0.8), "sole": Color(0.9, 0.9, 0.9)},
		"gloves": false, "scarf": null}
	for k in sp:
		if d.has(k) and d[k] is Dictionary and sp[k] is Dictionary:
			for k2 in sp[k]:
				d[k][k2] = sp[k][k2]
		else:
			d[k] = sp[k]
	return d


static func _setup() -> void:
	if _ready:
		return
	_ready = true
	_scr = Image.create(S, S, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	var nd := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var nl := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var nh := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			nd.set_pixel(x, y, Color(0, 0, 0, r.randf() * 0.14))
			nl.set_pixel(x, y, Color(1, 1, 1, r.randf() * 0.12))
			nh.set_pixel(x, y, Color(0, 0, 0, 0.5 if r.randf() < 0.28 else 0.0))
	_tiles["nd"] = nd
	_tiles["nl"] = nl
	_tiles["nh"] = nh
	var tw := Image.create(16, 16, false, Image.FORMAT_RGBA8)  # denim twill (diagonal)
	var rib := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var weave := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var cord := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var on := (x + y) % 3 == 0
			tw.set_pixel(x, y, Color(1, 1, 1, 0.1) if on else Color(0, 0, 0, 0.07 if (x + y) % 3 == 1 else 0.0))
	for y in 8:
		for x in 8:
			rib.set_pixel(x, y, Color(0, 0, 0, 0.3) if x % 4 == 0 else (Color(1, 1, 1, 0.07) if x % 4 == 2 else Color(0, 0, 0, 0)))
			cord.set_pixel(x, y, Color(0, 0, 0, 0.33) if y % 4 == 0 else (Color(1, 1, 1, 0.06) if y % 4 == 2 else Color(0, 0, 0, 0)))
	for y in 4:
		for x in 4:
			weave.set_pixel(x, y, Color(0, 0, 0, 0.1) if (x + y) % 2 == 0 else Color(1, 1, 1, 0.05))
	_tiles["twill"] = tw
	_tiles["rib"] = rib
	_tiles["weave"] = weave
	_tiles["cord"] = cord


# ------------------------------------------------------------------ primitives

static func _fr(r: Rect2i, c: Color) -> void:
	_im.fill_rect(r.intersection(Rect2i(0, 0, S, S)), c)


static func _tint(r: Rect2i, c: Color) -> void:
	r = r.intersection(Rect2i(0, 0, S, S))
	if r.size.x <= 0 or r.size.y <= 0 or c.a <= 0.0:
		return
	var z := Rect2i(0, 0, r.size.x, r.size.y)
	_scr.fill_rect(z, c)
	_im.blend_rect(_scr, z, r.position)


static func _tint4(x: int, y: int, w: int, h: int, c: Color) -> void:
	_tint(Rect2i(x, y, w, h), c)


static func _px(x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= S or y >= S:
		return
	if c.a >= 0.99:
		_im.set_pixel(x, y, c)
	else:
		_im.set_pixel(x, y, _im.get_pixel(x, y).blend(c))


static func _line(x0: int, y0: int, x1: int, y1: int, c: Color, w := 1) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var n := 0
	while n < 600:
		n += 1
		if w == 1:
			_px(x0, y0, c)
		elif c.a >= 0.99:
			_fr(Rect2i(x0, y0, w, w), c)
		else:
			_tint(Rect2i(x0, y0, w, w), c)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


static func _dash(x0: int, y0: int, x1: int, y1: int, c: Color, on := 2, off := 2) -> void:
	# stitching: dashes along an axis-aligned line
	if y0 == y1:
		var x := x0
		while x < x1:
			_px(x, y0, c)
			if on > 1:
				_px(x + 1, y0, c)
			x += on + off
	else:
		var y := y0
		while y < y1:
			_px(x0, y, c)
			if on > 1:
				_px(x0, y + 1, c)
			y += on + off


static func _ell(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	var y0 := int(floor(cy - ry))
	var y1 := int(ceil(cy + ry))
	for y in range(y0, y1 + 1):
		var t := (float(y) + 0.5 - cy) / ry
		if absf(t) > 1.0:
			continue
		var hw := rx * sqrt(1.0 - t * t)
		var xa := int(round(cx - hw))
		var xb := int(round(cx + hw))
		if xb <= xa:
			xb = xa + 1
		if c.a >= 0.99:
			_fr(Rect2i(xa, y, xb - xa, 1), c)
		else:
			_tint(Rect2i(xa, y, xb - xa, 1), c)


static func _ring(cx: float, cy: float, rx: float, ry: float, c: Color, th := 1.0) -> void:
	var n := int((rx + ry) * 3.0) + 8
	for i in n:
		var a := TAU * float(i) / float(n)
		var x := int(round(cx + cos(a) * rx))
		var y := int(round(cy + sin(a) * ry))
		if th > 1.0:
			_fr(Rect2i(x, y, int(th), int(th)), c) if c.a >= 0.99 else _tint(Rect2i(x, y, int(th), int(th)), c)
		else:
			_px(x, y, c)


static func _gradv(r: Rect2i, ca: Color, cb: Color, step := 1) -> void:
	var y := 0
	while y < r.size.y:
		var t := float(y) / maxf(1.0, float(r.size.y - 1))
		_tint(Rect2i(r.position.x, r.position.y + y, r.size.x, step), ca.lerp(cb, t))
		y += step


static func _tile(r: Rect2i, key: String) -> void:
	var t: Image = _tiles[key]
	var tw := t.get_width()
	var th := t.get_height()
	var x := r.position.x
	var xe := r.position.x + r.size.x
	var ye := r.position.y + r.size.y
	while x < xe:
		var y := r.position.y
		while y < ye:
			var w := mini(tw, xe - x)
			var h := mini(th, ye - y)
			_im.blend_rect(t, Rect2i(0, 0, w, h), Vector2i(x, y))
			y += th
		x += tw


static func _text(x: int, y: int, s: String, sc: int, c: Color) -> void:
	var cx := x
	for ch in s.to_upper():
		if FONT.has(ch):
			var rows: PackedStringArray = (FONT[ch] as String).split(",")
			for ry in 5:
				for rx in 3:
					if rows[ry][rx] == "#":
						_fr(Rect2i(cx + rx * sc, y + ry * sc, sc, sc), c)
		cx += 4 * sc


static func _tw(s: String, sc: int) -> int:
	return s.length() * 4 * sc - sc


static func _dk(c: Color, a: float) -> Color:
	return c.darkened(a)


# ------------------------------------------------------------------ fabrics

static func _plaid(r: Rect2i, base: Color, c2: Color, accent: Color) -> void:
	_fr(r, base)
	var dark := Color(0, 0, 0, 0.42)
	var per := 28
	var x := r.position.x - (r.position.x % per)
	while x < r.end.x:
		_tint(Rect2i(x + 2, r.position.y, 11, r.size.y), dark)
		_tint(Rect2i(x + 17, r.position.y, 1, r.size.y), Color(c2.r, c2.g, c2.b, 0.85))
		_tint(Rect2i(x + 22, r.position.y, 2, r.size.y), Color(accent.r, accent.g, accent.b, 0.55))
		x += per
	var y := r.position.y - ((r.position.y - 128) % per) if r.position.y >= 128 else r.position.y
	while y < r.end.y:
		_tint(Rect2i(r.position.x, y + 2, r.size.x, 11), dark)
		_tint(Rect2i(r.position.x, y + 17, r.size.x, 1), Color(c2.r, c2.g, c2.b, 0.85))
		_tint(Rect2i(r.position.x, y + 22, r.size.x, 2), Color(accent.r, accent.g, accent.b, 0.55))
		y += per
	_tile(r, "weave")


static func _stripes(r: Rect2i, base: Color, c2: Color, horizontal := true, w := 5, gap := 11) -> void:
	_fr(r, base)
	if horizontal:
		var y := r.position.y
		while y < r.end.y:
			_tint(Rect2i(r.position.x, y + gap, r.size.x, w), Color(c2.r, c2.g, c2.b, 0.95))
			y += gap + w
	else:
		var x := r.position.x
		while x < r.end.x:
			_tint(Rect2i(x + gap, r.position.y, w, r.size.y), Color(c2.r, c2.g, c2.b, 0.95))
			x += gap + w


static func _cloth(r: Rect2i, c: Color, tex: String) -> void:
	_fr(r, c)
	match tex:
		"denim":
			_tile(r, "twill")
			_tile(r, "nd")
		"knit":
			_tile(r, "rib")
			_tile(r, "nd")
		"cord":
			_tile(r, "cord")
		"fleece":
			_tile(r, "nd")
			_tile(r, "nl")
		"wool":
			_tile(r, "weave")
			_tile(r, "nd")
			_tile(r, "nl")
		"weave":
			_tile(r, "weave")
			_tile(r, "nd")
		"nylon":
			_tile(r, "nd")
		"leather":
			_tile(r, "nd")
			_tile(r, "nd")
			_tile(r, "nl")
		_:
			_tile(r, "nd")


static func _tex_of(kind: String) -> String:
	match kind:
		"hoodie", "sweats":
			return "fleece"
		"sweater":
			return "knit"
		"coat", "suit", "slacks":
			return "wool"
		"coveralls", "jeans":
			return "denim"
		"cargo", "tee", "jersey", "flannel":
			return "weave"
	return "nylon"


# ------------------------------------------------------------------ head / face

static func _paint_head(sp: Dictionary) -> void:
	var skin: Color = sp["skin"]
	var f: Dictionary = sp["face"]
	var hair: Dictionary = sp["hair"]
	var hc: Color = hair["color"]
	var style: String = hair["style"]
	var age: float = f["age"]
	var sh := Color(skin.r * 0.55, skin.g * 0.4, skin.b * 0.38, 1.0)  # warm shadow
	# base skin + noise
	_fr(Rect2i(0, 0, 256, 128), skin)
	_fr(Rect2i(256, 0, 64, 64), skin)
	_fr(Rect2i(320, 0, 64, 64), skin)
	_tile(Rect2i(0, 0, 256, 128), "nd")
	_tile(Rect2i(0, 0, 256, 128), "nl")
	# form shading per panel: darker towards jaw/bottom, soft rims at panel edges
	for p in 4:
		var px := p * 64
		_gradv(Rect2i(px, 80, 64, 48), Color(sh.r, sh.g, sh.b, 0.0), Color(sh.r, sh.g, sh.b, 0.32), 2)
		_tint4(px, 0, 2, 128, Color(sh.r, sh.g, sh.b, 0.14))
		_tint4(px + 62, 0, 2, 128, Color(sh.r, sh.g, sh.b, 0.14))
	var cx := 96
	# forehead highlight + cheek highlights
	_ell(cx, 36, 22, 9, Color(1, 1, 1, 0.07))
	_ell(cx - 17, 75, 8, 7, Color(1, 1, 1, 0.05))
	_ell(cx + 17, 75, 8, 7, Color(1, 1, 1, 0.05))
	# blush
	var bl: float = f["blush"]
	var blc := skin.lerp(Color(0.9, 0.25, 0.25), 0.55)
	_ell(cx - 19, 82, 9, 7, Color(blc.r, blc.g, blc.b, 0.12 + bl * 0.2))
	_ell(cx + 19, 82, 9, 7, Color(blc.r, blc.g, blc.b, 0.12 + bl * 0.2))
	# eye sockets
	var ey := 58
	for s in [-1, 1]:
		var ex: int = cx + s * 15
		_ell(ex, ey + 1, 11, 7, Color(sh.r, sh.g, sh.b, 0.14 + age * 0.08))
		if age > 0.45:
			_ell(ex, ey + 8, 8, 2.5, Color(sh.r, sh.g, sh.b, (age - 0.4) * 0.35))
	# eyes
	var ec: Color = f["eye_color"]
	for s in [-1, 1]:
		var ex2: int = cx + s * 15
		_ell(ex2, ey, 7, 4, Color(0.94, 0.9, 0.87))
		_ell(ex2, ey, 7, 4, Color(0.3, 0.1, 0.1, 0.0))
		_tint4(ex2 - 6, ey - 3, 13, 2, Color(0.5, 0.35, 0.3, 0.28))  # lid shade on sclera
		_ell(ex2 + s * -1, ey, 3.4, 3.7, ec.darkened(0.35))
		_ell(ex2 + s * -1, ey + 0.5, 2.6, 2.9, ec)
		_ell(ex2 + s * -1, ey + 1.5, 2.0, 1.4, ec.lightened(0.25))
		_ell(ex2 + s * -1, ey, 1.4, 1.6, Color(0.03, 0.03, 0.04))
		_px(ex2 + s * -1 - 1, ey - 2, Color(1, 1, 1))
		_px(ex2 + s * -1 - 1, ey - 1, Color(1, 1, 1, 0.8))
		# upper lid / lashes, lower lid
		_line(ex2 - 7, ey, ex2 - 4, ey - 3, Color(0.07, 0.04, 0.04), 1)
		_line(ex2 - 4, ey - 3, ex2 + 4, ey - 3, Color(0.07, 0.04, 0.04), 1)
		_line(ex2 + 4, ey - 3, ex2 + 7, ey, Color(0.07, 0.04, 0.04), 1)
		_line(ex2 - 5, ey - 4, ex2 + 5, ey - 4, Color(sh.r, sh.g, sh.b, 0.35), 1)
		_line(ex2 - 5, ey + 4, ex2 + 5, ey + 4, Color(sh.r, sh.g, sh.b, 0.3), 1)
		_px(ex2 - s * 7, ey, Color(0.75, 0.35, 0.35, 0.8))  # tear duct
	# brows
	var bt: float = f["brow_thick"]
	var bc: Color = f["brow"]
	var th := 2 + int(round(bt * 2.0))
	for s in [-1, 1]:
		var xi: int = cx + s * 5
		var xo: int = cx + s * 22
		for i in th:
			_line(xi, 49 + i, cx + s * 14, 46 + i, bc, 1)
			_line(cx + s * 14, 46 + i, xo, 48 + i, Color(bc.r, bc.g, bc.b, 0.9 - float(i) * 0.1), 1)
		_tint4(mini(xi, xo) - 1, 44, 24, 3, Color(sh.r, sh.g, sh.b, 0.12))
	# nose
	var ns: float = f["nose"]
	var nw := 3 + int(ns * 3)
	_gradv(Rect2i(cx - nw - 2, 56, 2, 22), Color(sh.r, sh.g, sh.b, 0.0), Color(sh.r, sh.g, sh.b, 0.28), 2)
	_gradv(Rect2i(cx + nw, 56, 2, 22), Color(sh.r, sh.g, sh.b, 0.0), Color(sh.r, sh.g, sh.b, 0.34), 2)
	_ell(cx, 66, 2, 9, Color(1, 1, 1, 0.1))  # bridge highlight
	_ell(cx, 77, nw, 4, Color(1, 1, 1, 0.1))  # tip highlight
	_ell(cx - nw - 1, 80, 3, 3, Color(sh.r, sh.g, sh.b, 0.22))  # nose wing shading
	_ell(cx + nw + 1, 80, 3, 3, Color(sh.r, sh.g, sh.b, 0.28))
	_ell(cx - nw + 1, 82, 2, 1.5, Color(0.12, 0.05, 0.05, 0.75))  # nostrils
	_ell(cx + nw - 1, 82, 2, 1.5, Color(0.12, 0.05, 0.05, 0.75))
	_tint4(cx - nw, 84, nw * 2, 3, Color(sh.r, sh.g, sh.b, 0.28))  # under-nose shadow
	# philtrum
	_tint4(cx - 3, 88, 1, 6, Color(sh.r, sh.g, sh.b, 0.14))
	_tint4(cx + 2, 88, 1, 6, Color(sh.r, sh.g, sh.b, 0.14))
	# mouth
	var mw := 8 + int(float(f["mouth"]) * 4.0)
	var lip: Color = f["lip"]
	var my := 98
	_ell(cx, my - 2, mw * 0.8, 2.2, lip.darkened(0.08))  # upper lip
	_ell(cx, my + 2, mw * 0.72, 3.0, lip.lightened(0.1))  # lower lip
	_ell(cx, my + 1.5, mw * 0.4, 1.0, Color(1, 1, 1, 0.14))  # lower lip highlight
	_line(cx - mw, my, cx - 3, my + 1, lip.darkened(0.6), 1)
	_line(cx - 3, my + 1, cx, my, lip.darkened(0.6), 1)
	_line(cx, my, cx + 3, my + 1, lip.darkened(0.6), 1)
	_line(cx + 3, my + 1, cx + mw, my, lip.darkened(0.6), 1)
	_px(cx - mw - 1, my - 1, Color(sh.r, sh.g, sh.b, 0.5))
	_px(cx + mw + 1, my - 1, Color(sh.r, sh.g, sh.b, 0.5))
	_ell(cx, my + 7, mw * 0.7, 2, Color(sh.r, sh.g, sh.b, 0.2))  # under-lip shadow
	_ell(cx, 112, 12, 5, Color(sh.r, sh.g, sh.b, 0.12))  # chin shadow
	_ell(cx, 108, 5, 2, Color(1, 1, 1, 0.07))
	# age lines
	if age > 0.25:
		var a := (age - 0.2) * 0.5
		for s in [-1, 1]:
			_line(cx + s * 8, 80, cx + s * (12 + int(age * 3)), 95, Color(sh.r, sh.g, sh.b, a), 1)
			_line(cx + s * 9, 80, cx + s * (13 + int(age * 3)), 95, Color(sh.r, sh.g, sh.b, a * 0.4), 1)
			for i in 3:
				_line(cx + s * 23, ey - 2 + i * 3, cx + s * 28, ey - 5 + i * 5, Color(sh.r, sh.g, sh.b, a * 0.8), 1)
		if age > 0.5:
			for i in 3:
				_tint4(cx - 18, 34 + i * 4, 36, 1, Color(sh.r, sh.g, sh.b, (age - 0.4) * 0.3))
	# stubble
	var stb: float = f["stubble"]
	if stb > 0.02:
		var bcol: Color = hair["color"]
		var bcl := Color(bcol.r, bcol.g, bcol.b, 0.1 + stb * 0.28)
		for p in [0, 1, 2]:
			var bx: int = p * 64
			_gradv(Rect2i(bx + 2, 88, 60, 38), Color(bcl.r, bcl.g, bcl.b, bcl.a * 0.4), bcl, 2)
		_ell(cx, 93, mw + 1, 4, Color(bcl.r, bcl.g, bcl.b, bcl.a * 0.9))  # moustache zone
		# keep mouth readable: repaint lips on top
		_ell(cx, my + 2, mw * 0.7, 2.6, lip.lightened(0.06))
		_line(cx - mw, my, cx + mw, my, lip.darkened(0.6), 1)
		if stb > 0.35:
			_tile(Rect2i(66, 86, 60, 40), "nh")
			_tile(Rect2i(2, 86, 60, 40), "nh")
			_tile(Rect2i(130, 86, 60, 40), "nh")
	# freckles
	var fr: float = f["freckles"]
	if fr > 0.02:
		var fc := Color(0.55, 0.3, 0.15, 0.45)
		for i in int(fr * 50.0):
			var fx := cx + _rng.randi_range(-24, 24)
			var fy := 66 + _rng.randi_range(0, 16)
			if absi(fx - cx) < 4:
				continue
			_px(fx, fy, fc)
			if _rng.randf() < 0.4:
				_px(fx + 1, fy, Color(fc.r, fc.g, fc.b, 0.25))
	# ears (side panels): left centre x 32, right centre x 160
	for ex in [32, 160]:
		_ell(ex, 70, 8, 13, skin.darkened(0.12))
		_ell(ex, 70, 6.5, 11, skin)
		_ell(ex + 1, 71, 4, 8, Color(sh.r, sh.g, sh.b, 0.5))  # inner ear
		_ell(ex + 1, 72, 2.2, 5, Color(sh.r * 0.6, sh.g * 0.5, sh.b * 0.5, 0.6))
		_ell(ex, 82, 3, 3, skin.lightened(0.04))  # lobe
		_line(ex - 4, 62, ex - 4, 76, Color(1, 1, 1, 0.1), 1)
		_ell(ex - 8, 70, 4, 11, Color(sh.r, sh.g, sh.b, 0.12))  # head/ear join shadow
	# glasses
	_glasses(f["glasses"], cx, ey)
	# hair on head panels
	_hair_head(style, hc)
	# neck + crown
	_gradv(Rect2i(320, 0, 64, 40), Color(sh.r * 0.6, sh.g * 0.5, sh.b * 0.5, 0.55), Color(sh.r, sh.g, sh.b, 0.0), 2)
	_tint4(320, 0, 2, 64, Color(sh.r, sh.g, sh.b, 0.2))
	_tint4(382, 0, 2, 64, Color(sh.r, sh.g, sh.b, 0.2))
	_tile(Rect2i(320, 0, 64, 64), "nd")
	_ell(352, 52, 22, 3, Color(1, 1, 1, 0.06))  # collarbone highlight low
	_gradv(Rect2i(320, 52, 64, 12), Color(sh.r, sh.g, sh.b, 0.0), Color(sh.r, sh.g, sh.b, 0.25), 2)
	var sc: Variant = sp["scarf"]
	if sc is Color:
		_cloth(Rect2i(320, 14, 64, 50), sc, "knit")
		for i in 4:
			_tint4(320, 20 + i * 11, 64, 2, Color(0, 0, 0, 0.22))
			_tint4(320, 18 + i * 11, 64, 1, Color(1, 1, 1, 0.1))
	# crown
	if style == "bald":
		_gradv(Rect2i(256, 0, 64, 64), Color(1, 1, 1, 0.06), Color(sh.r, sh.g, sh.b, 0.1), 4)
	else:
		var cc := hc if style != "buzz" else hc.lerp(skin, 0.45)
		_fr(Rect2i(256, 0, 64, 64), cc)
		_tile(Rect2i(256, 0, 64, 64), "nd")
		for i in 28:
			var a2 := TAU * float(i) / 28.0 + _rng.randf() * 0.1
			var col := Color(0, 0, 0, 0.3) if i % 2 == 0 else Color(1, 1, 1, 0.14)
			_line(288 + int(cos(a2) * 3), 32 + int(sin(a2) * 3), 288 + int(cos(a2) * 30), 32 + int(sin(a2) * 30), col, 1)
		_ell(292, 28, 14, 10, Color(1, 1, 1, 0.07))


static func _hair_head(style: String, hc: Color) -> void:
	if style == "bald":
		return
	var buzz := style == "buzz"
	var col := hc
	var skin_col := _im.get_pixel(96, 40)
	if buzz:
		col = hc.lerp(skin_col, 0.5)
	var hl := 22
	var back_end := 84
	var side_end := 52
	match style:
		"long", "shag":
			back_end = 124
			side_end = 100 if style == "long" else 70
		"ponytail", "bun":
			back_end = 78
		"balding":
			hl = 8
		"mohawk":
			hl = 6
		"curly":
			back_end = 90
			side_end = 60
		"sidepart":
			hl = 26
	# front hairline with irregular edge
	for x in range(64, 128):
		var ed := hl + int(round(sin(float(x) * 0.5) * 2.0 + sin(float(x) * 1.7) * 1.2))
		if style == "sidepart" and x < 90:
			ed += 6 - (x - 64) / 5
		if style == "balding" and absi(x - 96) < 22:
			ed = 4 + absi(x - 96) / 6
		if style == "mohawk" and (x < 82 or x > 110):
			ed = 14
		if style == "shag" or style == "curly":
			ed += 4 + (x % 5)
		_fr(Rect2i(x, 0, 1, ed), col)
	# sides (above/behind ear) + sideburns
	for p in [0, 2]:
		var px: int = p * 64
		var edge_front := 52 if p == 0 else 0  # front-adjacent edge side
		_fr(Rect2i(px, 0, 64, 26), col) if style != "mohawk" else _fr(Rect2i(px, 0, 64, 10), col)
		if style != "mohawk" and not buzz:
			_fr(Rect2i(px + 14, 26, 50, side_end - 26) if p == 0 else Rect2i(px, 26, 50, side_end - 26), col) if side_end > 26 else null
		if style in ["long", "shag"]:
			_fr(Rect2i(px, 26, 64, side_end - 26), col) if p == 0 else _fr(Rect2i(px, 26, 64, side_end - 26), col)
		# sideburn strip next to the face
		if style != "mohawk" and style != "balding":
			_fr(Rect2i(px + edge_front + 2, 20, 10, 36), col)
			_fr(Rect2i(px + edge_front + 4, 54, 6, 6), col)
	# back
	_fr(Rect2i(192, 0, 64, back_end), col)
	if back_end < 100:
		for i in 12:
			var yy := back_end + i
			if yy < 128:
				_fr(Rect2i(192 + (i / 2), yy, 64 - i, 1), col) if i < 4 else null
	# strands + lighting on all hair regions: vertical streaks via thin tints
	for p in [0, 1, 2, 3]:
		var px2: int = p * 64
		var y1 := back_end if p == 3 else (side_end if p != 1 else hl + 6)
		for i in 14:
			var sx: int = px2 + _rng.randi_range(2, 62)
			var len := _rng.randi_range(10, maxi(12, y1))
			var ca := Color(0, 0, 0, 0.18) if i % 2 == 0 else Color(1, 1, 1, 0.1)
			if p == 1:
				len = mini(len, hl + 4)
			_tint(Rect2i(sx, 0, 1, mini(len, y1)), ca)
	_tint4(0, 0, 256, 6, Color(0, 0, 0, 0.12))
	_tint4(0, 12, 256, 3, Color(1, 1, 1, 0.07))
	# hair shadow onto forehead
	_gradv(Rect2i(64, hl + 2, 64, 6), Color(0.1, 0.05, 0.03, 0.25), Color(0.1, 0.05, 0.03, 0.0), 1)
	if style == "curly":
		for i in 50:
			var cx2 := _rng.randi_range(0, 255)
			var cy2 := _rng.randi_range(0, 60)
			_ring(cx2, cy2, 3, 3, Color(0, 0, 0, 0.3))
			_px(cx2 - 1, cy2 - 2, Color(1, 1, 1, 0.2))


static func _glasses(kind: String, cx: int, ey: int) -> void:
	if kind == "":
		return
	var fc := Color(0.12, 0.12, 0.14)
	if kind == "aviator":
		fc = Color(0.7, 0.6, 0.25)
	var lensc := Color(0.7, 0.85, 0.95, 0.12)
	if kind == "sun":
		lensc = Color(0.03, 0.03, 0.05, 0.93)
	elif kind == "aviator":
		lensc = Color(0.2, 0.3, 0.2, 0.35)
	for s in [-1, 1]:
		var ex: int = cx + s * 15
		match kind:
			"round":
				_ell(ex, ey + 1, 11, 9, lensc)
				_ring(ex, ey + 1, 11, 9, fc)
				_ring(ex, ey + 1, 10, 8, Color(fc.r, fc.g, fc.b, 0.5))
			"aviator":
				_ell(ex, ey + 2, 12, 9, lensc)
				_ring(ex, ey + 2, 12, 9, fc)
			_:
				_tint(Rect2i(ex - 11, ey - 7, 23, 16), lensc)
				_fr(Rect2i(ex - 11, ey - 7, 23, 2), fc)
				_fr(Rect2i(ex - 11, ey + 7, 23, 2), fc)
				_fr(Rect2i(ex - 11, ey - 7, 2, 16), fc)
				_fr(Rect2i(ex + 10, ey - 7, 2, 16), fc)
		_line(ex - 6, ey - 4, ex - 2, ey - 6, Color(1, 1, 1, 0.35), 1)  # lens glint
		_line(ex - 5, ey - 2, ex - 3, ey - 3, Color(1, 1, 1, 0.25), 1)
	_line(cx - 4, ey - 2, cx + 4, ey - 2, fc, 1)
	_line(cx - 3, ey - 1, cx + 3, ey - 1, fc, 1)
	# nose pad shadow + temple arms on side panels
	_tint4(cx - 12, ey + 10, 24, 2, Color(0, 0, 0, 0.1))
	_fr(Rect2i(36, ey - 2, 28, 1), fc)
	_fr(Rect2i(128, ey - 2, 28, 1), fc)
	_tint4(36, ey - 1, 28, 2, Color(0, 0, 0, 0.12))
	_tint4(128, ey - 1, 28, 2, Color(0, 0, 0, 0.12))


# ------------------------------------------------------------------ clothing

const TOP_DEF := {
	"tee": [120, 58], "jersey": [125, 62], "flannel": [122, 150], "hoodie": [126, 150], "parka": [144, 152], "puffer": [130, 152],
	"coat": [150, 150], "coveralls": [160, 152], "suit": [132, 150], "sweater": [124, 150]}


static func _top_fabric(r: Rect2i, t: Dictionary) -> void:
	var kind: String = t["kind"]
	var c: Color = t["color"]
	var c2: Color = t["color2"]
	var pat: String = t["pattern"]
	if pat == "plaid" or kind == "flannel":
		var acc := Color(0.75, 0.1, 0.1) if (c.get_luminance() < 0.3 and c2.get_luminance() > 0.7) else c2.lerp(c, 0.4)
		_plaid(r, c, c2, acc)
	elif pat == "stripes":
		_cloth(r, c, _tex_of(kind))
		_stripes(r, c, c2, true, 4, 9)
		_tile(r, "weave")
	else:
		_cloth(r, c, _tex_of(kind))


static func _paint_torso(sp: Dictionary) -> void:
	var t: Dictionary = sp["top"]
	var b: Dictionary = sp["bottom"]
	var kind: String = t["kind"]
	var c: Color = t["color"]
	var c2: Color = t["color2"]
	var skin: Color = sp["skin"]
	var oy := 128
	var hem: int = TOP_DEF.get(kind, [120, 58])[0]
	var R := Rect2i(0, oy, 256, 160)
	# --- pants part
	var bk: String = b["kind"]
	var bc: Color = b["color"]
	var pant_tex := {"jeans": "denim", "cargo": "weave", "slacks": "wool", "sweats": "fleece", "skirt": "wool"}[bk] as String
	if hem < 160:
		_cloth(Rect2i(0, oy + 90, 256, 70), bc, pant_tex)
	# belt at waist
	if bk != "sweats":
		var by := oy + 98
		_fr(Rect2i(0, by, 256, 7), Color(0.1, 0.07, 0.05))
		_tint4(0, by, 256, 1, Color(1, 1, 1, 0.12))
		for x in [8, 40, 60, 88]:
			_fr(Rect2i(x, by - 1, 3, 9), bc.darkened(0.35))  # belt loops
		_fr(Rect2i(42, by, 12, 7), Color(0.72, 0.68, 0.6))  # buckle
		_fr(Rect2i(44, by + 2, 8, 3), Color(0.15, 0.1, 0.08))
	else:
		_fr(Rect2i(0, oy + 98, 256, 8), bc.darkened(0.15))
		_tile(Rect2i(0, oy + 98, 256, 8), "rib")
		_fr(Rect2i(42, oy + 106, 1, 20), Color(0.9, 0.9, 0.88))
		_fr(Rect2i(54, oy + 106, 1, 22), Color(0.9, 0.9, 0.88))
	# fly + pockets (front 0..96), back pockets (128..224)
	_fr(Rect2i(48, oy + 106, 1, 26), bc.darkened(0.4))
	if bk == "jeans":
		_dash(50, oy + 106, 50, oy + 130, Color(0.85, 0.6, 0.25), 2, 1)
		_line(10, oy + 106, 22, oy + 128, bc.darkened(0.4), 1)
		_line(86, oy + 106, 74, oy + 128, bc.darkened(0.4), 1)
		_line(12, oy + 106, 24, oy + 128, Color(0.85, 0.6, 0.25, 0.8), 1)
		_fr(Rect2i(8, oy + 106, 2, 2), Color(0.8, 0.62, 0.35))
		_fr(Rect2i(86, oy + 106, 2, 2), Color(0.8, 0.62, 0.35))
		for bx in [152, 184]:  # back pockets with arcs
			_line(bx, oy + 108, bx, oy + 126, Color(0.85, 0.6, 0.25, 0.85), 1)
			_line(bx + 22, oy + 108, bx + 22, oy + 126, Color(0.85, 0.6, 0.25, 0.85), 1)
			_line(bx, oy + 126, bx + 11, oy + 134, Color(0.85, 0.6, 0.25, 0.85), 1)
			_line(bx + 11, oy + 134, bx + 22, oy + 126, Color(0.85, 0.6, 0.25, 0.85), 1)
			_tint4(bx + 1, oy + 108, 21, 18, Color(0, 0, 0, 0.1))
	elif bk == "cargo":
		for bx in [4, 62]:
			_tint4(bx, oy + 112, 26, 20, Color(0, 0, 0, 0.13))
			_fr(Rect2i(bx, oy + 112, 26, 1), bc.darkened(0.4))
			_dash(bx, oy + 114, bx + 26, oy + 114, bc.darkened(0.3), 2, 2)
	elif bk == "slacks":
		_line(14, oy + 106, 18, oy + 130, bc.darkened(0.35), 1)
		_line(82, oy + 106, 78, oy + 130, bc.darkened(0.35), 1)
		_fr(Rect2i(150, oy + 112, 24, 1), bc.darkened(0.5))
		_fr(Rect2i(186, oy + 112, 24, 1), bc.darkened(0.5))
	# zone shadows for waist crease
	_tint4(0, oy + 90, 256, 8, Color(0, 0, 0, 0.1))
	_fr(Rect2i(0, oy + 158, 256, 2), bc.darkened(0.3))
	# --- shirt/jacket body
	var TR := Rect2i(0, oy, 256, hem)
	_top_fabric(TR, t)
	_garment_details(t, oy, hem, sp)
	# side seams (panel boundaries) with stitch
	for x in [0, 96, 128, 224, 255]:
		_tint4(x, oy, 1, hem, Color(0, 0, 0, 0.3))
	for x in [95, 127, 223]:
		_tint4(x, oy, 1, hem, Color(0, 0, 0, 0.18))
	# shoulder highlight, chest roundness, waist fold creases
	_gradv(Rect2i(0, oy, 256, 22), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.0), 2)
	_ell(24, oy + 40, 18, 12, Color(1, 1, 1, 0.045))
	_ell(72, oy + 40, 18, 12, Color(1, 1, 1, 0.045))
	_tint4(0, oy + hem - 40, 256, 2, Color(0, 0, 0, 0.1))
	_line(10, oy + hem - 30, 40, oy + hem - 36, Color(0, 0, 0, 0.1), 1)
	_line(60, oy + hem - 34, 90, oy + hem - 28, Color(0, 0, 0, 0.1), 1)
	_line(140, oy + hem - 30, 190, oy + hem - 34, Color(0, 0, 0, 0.08), 1)
	# hem shadow + stitch
	_tint4(0, oy + hem - 2, 256, 2, Color(0, 0, 0, 0.3))
	_tint4(0, oy + hem, 256, 3, Color(0, 0, 0, 0.22))
	# collar ring at neck (all 4 panels): darker band; V opening on front
	_collar(t, sp, oy)
	if t["chain"]:
		_chain(oy)
	# scarf on shoulders
	var sc: Variant = sp["scarf"]
	if sc is Color:
		_cloth(Rect2i(0, oy, 256, 14), sc, "knit")
		_tint4(0, oy + 13, 256, 2, Color(0, 0, 0, 0.3))
		_cloth(Rect2i(54, oy + 10, 16, 52), sc, "knit")
		for i in 4:
			_tint4(54, oy + 30 + i * 8, 16, 1, Color(0, 0, 0, 0.18))
		for i in 8:
			_fr(Rect2i(54 + i * 2, oy + 62, 1, 5), (sc as Color).darkened(0.1))
		_tint4(54, oy + 10, 1, 52, Color(0, 0, 0, 0.3))


static func _collar(t: Dictionary, sp: Dictionary, oy: int) -> void:
	var kind: String = t["kind"]
	var c: Color = t["color"]
	var skin: Color = sp["skin"]
	var under: Variant = t["under"]
	var sh := Color(skin.r * 0.5, skin.g * 0.4, skin.b * 0.38, 1.0)
	# collar band all around
	match kind:
		"hoodie", "parka", "puffer":
			var bandc := c.darkened(0.15)
			if kind == "parka":
				bandc = Color(0.55, 0.5, 0.42).lerp(c, 0.2)
			_cloth(Rect2i(0, oy, 256, 16), bandc, "fleece")
			if kind == "parka":
				for i in 60:
					_px(_rng.randi_range(0, 255), oy + _rng.randi_range(0, 15), Color(1, 1, 1, 0.25))
			_tint4(0, oy + 15, 256, 2, Color(0, 0, 0, 0.35))
			_tint4(0, oy + 14, 256, 1, Color(1, 1, 1, 0.1))
			# front opening
			if kind == "hoodie":
				_fr(Rect2i(38, oy, 20, 4), skin.darkened(0.3))
		"coveralls", "coat", "suit", "flannel":
			# open collar: skin V (+ shirt underneath)
			var vcol: Color = skin.darkened(0.15)
			var inner: Color = vcol
			if under is Color:
				inner = under
			elif kind in ["coat", "suit"]:
				inner = Color(0.92, 0.92, 0.9)
			for i in 20:
				var w := 14 - (i * 7) / 10
				if w > 0:
					_fr(Rect2i(48 - w, oy + i, w * 2, 1), inner if i > 5 or under is Color else vcol)
			if inner != vcol:
				for i in 20:
					var w2 := 14 - (i * 7) / 10
					if w2 > 0 and i < 6:
						_fr(Rect2i(48 - w2 + 3, oy + i, maxi(1, w2 * 2 - 6), 1), vcol)
			# collar flaps
			for s in [-1, 1]:
				var cc := c.lightened(0.04)
				if kind == "suit":
					cc = c.darkened(0.1)
				for i in 18:
					var xo: int = 48 + s * (14 - (i * 7) / 10)
					_fr(Rect2i(xo - (0 if s > 0 else 8), oy + i, 9, 1), cc)
				_line(48 + s * 14, oy, 48 + s * 4, oy + 18, c.darkened(0.45), 1)
			if kind == "suit":
				var tc: Color = t["color2"]
				_fr(Rect2i(46, oy + 4, 4, 38), tc)
				_fr(Rect2i(45, oy + 3, 6, 5), tc.darkened(0.25))
				_tint4(46, oy + 8, 1, 34, Color(0, 0, 0, 0.3))
			# back collar band
			_tint4(128, oy, 96, 6, Color(0, 0, 0, 0.18))
			_fr(Rect2i(128, oy + 6, 96, 1), c.darkened(0.45))
		"sweater":
			_cloth(Rect2i(0, oy, 256, 12), c.darkened(0.12), "knit")
			_tint4(0, oy + 11, 256, 2, Color(0, 0, 0, 0.3))
		_:  # tee/jersey: crew or V with trim
			var tc2: Color = t["color2"] if kind == "jersey" else c.darkened(0.2)
			for i in 14:
				var w3 := 16 - i
				if w3 > 0:
					_fr(Rect2i(48 - w3, oy + i, w3 * 2, 1), skin.darkened(0.12))
			for i in 14:
				var w4 := 16 - i
				_fr(Rect2i(48 - w4 - 2, oy + i, 2, 1), tc2)
				_fr(Rect2i(48 + w4, oy + i, 2, 1), tc2)
			_fr(Rect2i(128, oy, 96, 5), tc2)
			_fr(Rect2i(0, oy, 6, 3), tc2)
			_fr(Rect2i(90, oy, 38, 3), tc2)
			_fr(Rect2i(224, oy, 32, 3), tc2)
			_tint4(128, oy + 5, 96, 1, Color(0, 0, 0, 0.3))
	# chest skin shadow in V
	if kind in ["tee", "jersey"]:
		_tint4(40, oy + 1, 16, 4, Color(sh.r, sh.g, sh.b, 0.3))


static func _chain(oy: int) -> void:
	var sil := Color(0.82, 0.84, 0.9)
	for i in 30:
		var t := float(i) / 29.0
		var x := 48.0 + (-1.0 if i < 15 else 1.0) * 0.0
		var xl := 30.0 + 18.0 * t
		var yl := 6.0 + 22.0 * t
		_px(int(xl), oy + int(yl), sil) if i % 2 == 0 else _px(int(xl), oy + int(yl), Color(0.5, 0.52, 0.56))
		var xr := 66.0 - 18.0 * t
		_px(int(xr), oy + int(yl), sil) if i % 2 == 0 else _px(int(xr), oy + int(yl), Color(0.5, 0.52, 0.56))
	# pendant plate
	_fr(Rect2i(38, oy + 30, 20, 18), Color(0.45, 0.46, 0.5))
	_fr(Rect2i(39, oy + 31, 18, 16), sil)
	_tint4(39, oy + 31, 18, 5, Color(1, 1, 1, 0.25))
	_tint4(39, oy + 44, 18, 3, Color(0, 0, 0, 0.18))
	_text(41, oy + 35, "MN", 3, Color(0.1, 0.1, 0.18))
	_fr(Rect2i(47, oy + 28, 2, 3), Color(0.5, 0.52, 0.56))


static func _garment_details(t: Dictionary, oy: int, hem: int, sp: Dictionary) -> void:
	var kind: String = t["kind"]
	var c: Color = t["color"]
	var c2: Color = t["color2"]
	var pat: String = t["pattern"]
	var dk := Color(0, 0, 0, 0.4)
	var st := c.lightened(0.28)
	st.a = 0.55
	match kind:
		"flannel":
			# placket + buttons, chest pockets with flaps, yoke seam on back
			_tint4(46, oy + 16, 4, hem - 16, Color(0, 0, 0, 0.18))
			_tint4(46, oy + 16, 1, hem - 16, dk)
			_tint4(49, oy + 16, 1, hem - 16, dk)
			for i in 7:
				var by := oy + 22 + i * 14
				_ell(48, by, 2, 2, Color(0.88, 0.86, 0.8))
				_px(47, by, Color(0.3, 0.3, 0.3))
				_px(48, by - 1, Color(0.4, 0.4, 0.4))
			for px in [14, 60]:
				_pocket(px, oy + 26, 22, 20, c, true)
			_tint4(128, oy + 20, 96, 1, dk)  # yoke seam
			_tint4(128, oy + 21, 96, 1, Color(1, 1, 1, 0.08))
			_tint4(160, oy + 21, 1, 60, Color(0, 0, 0, 0.18))  # back pleat
			_fr(Rect2i(0, oy + hem - 6, 256, 1), c.darkened(0.5))
		"tee":
			_dash(0, oy + hem - 5, 256, oy + hem - 5, Color(0, 0, 0, 0.3), 2, 1)
			if pat == "logo":
				_logo(t, oy)
		"jersey":
			_fr(Rect2i(0, oy + hem - 8, 256, 8), c2)
			_tint4(0, oy + hem - 8, 256, 1, dk)
			_stripes(Rect2i(0, oy + 96, 256, 4), c, c2, true, 4, 1)
			_logo(t, oy, true)
		"hoodie":
			# rib hem, kangaroo pocket, drawstrings, hood back bunch
			_cloth(Rect2i(0, oy + hem - 12, 256, 12), c.darkened(0.08), "knit")
			_tint4(0, oy + hem - 13, 256, 1, dk)
			_fr(Rect2i(14, oy + 66, 68, 1), dk)
			_line(14, oy + 66, 8, oy + hem - 12, dk, 1)
			_line(82, oy + 66, 88, oy + hem - 12, dk, 1)
			_tint4(15, oy + 67, 66, hem - 80, Color(0, 0, 0, 0.07))
			_dash(15, oy + 68, 81, oy + 68, Color(1, 1, 1, 0.2), 2, 2)
			for x in [41, 54]:
				_fr(Rect2i(x, oy + 12, 2, 36), Color(0.88, 0.88, 0.85))
				_fr(Rect2i(x, oy + 48, 2, 4), Color(0.3, 0.3, 0.3))
				_fr(Rect2i(x, oy + 12, 2, 1), Color(0, 0, 0, 0.4))
			_ell(36, oy + 14, 3, 2, Color(0.15, 0.15, 0.15))
			_ell(60, oy + 14, 3, 2, Color(0.15, 0.15, 0.15))
			_ell(176, oy + 22, 40, 14, Color(0, 0, 0, 0.18))  # hood bunched on back
			_ell(176, oy + 20, 36, 10, Color(1, 1, 1, 0.05))
			if pat == "logo":
				_logo(t, oy)
		"parka":
			# zip, storm flap, flap pockets, waist drawcord, patch
			_fr(Rect2i(47, oy + 14, 2, hem - 14), Color(0.12, 0.12, 0.12))
			for y in range(oy + 16, oy + hem, 3):
				_px(47, y, Color(0.7, 0.7, 0.72))
				_px(48, y + 1, Color(0.55, 0.55, 0.58))
			_tint4(52, oy + 14, 2, hem - 14, Color(0, 0, 0, 0.22))
			_tint4(54, oy + 14, 1, hem - 14, Color(1, 1, 1, 0.1))
			for px in [8, 58]:
				_pocket(px, oy + 94, 30, 24, c, true)
			_fr(Rect2i(0, oy + 78, 256, 2), dk)
			_tint4(0, oy + 80, 256, 1, Color(1, 1, 1, 0.1))
			_fr(Rect2i(0, oy + hem - 6, 256, 1), dk)
			_fr(Rect2i(62, oy + 36, 18, 12), c2.darkened(0.2))  # chest patch
			_fr(Rect2i(63, oy + 37, 16, 10), c2)
			_tint4(63, oy + 44, 16, 3, Color(0, 0, 0, 0.18))
			_ell(176, oy + 22, 44, 14, Color(0, 0, 0, 0.18))
			for i in 4:
				_line(130 + i * 24, oy + 30, 128 + i * 24 + 6, oy + 100, Color(0, 0, 0, 0.06), 3)
		"puffer":
			_puffer(oy, hem, c)
			_fr(Rect2i(47, oy + 14, 2, hem - 14), Color(0.1, 0.1, 0.1))
			for y in range(oy + 16, oy + hem, 3):
				_px(47, y, Color(0.75, 0.75, 0.78))
			_cloth(Rect2i(0, oy + hem - 8, 256, 8), c.darkened(0.2), "knit")
			if pat == "logo":
				_logo(t, oy)
		"coat":
			_tint4(0, oy + 10, 96, 1, Color(0, 0, 0, 0))
			# lapels / buttons / flap pockets / back vent
			for s in [-1, 1]:
				_line(48 + s * 4, oy + 18, 48 + s * 16, oy + 56, c.darkened(0.45), 1)
				_line(48 + s * 17, oy + 40, 48 + s * 22, oy + 36, c.darkened(0.5), 1)
			_fr(Rect2i(36, oy + 18, 24, 1), Color(0, 0, 0, 0))
			for i in 3:
				for x in [40, 56]:
					_ell(x, oy + 60 + i * 20, 2.5, 2.5, Color(0.06, 0.06, 0.07))
					_px(x - 1, oy + 59 + i * 20, Color(0.5, 0.5, 0.52))
			_pocket(8, oy + 92, 26, 20, c, true)
			_pocket(62, oy + 92, 26, 20, c, true)
			_fr(Rect2i(175, oy + 70, 1, hem - 70), Color(0, 0, 0, 0.5))
			_fr(Rect2i(177, oy + 70, 1, hem - 70), Color(1, 1, 1, 0.06))
			_fr(Rect2i(0, oy + hem - 4, 256, 1), c.darkened(0.4))
			if pat == "logo":
				_fr(Rect2i(66, oy + 30, 16, 14), c2.darkened(0.3))  # badge
				_fr(Rect2i(67, oy + 31, 14, 12), c2)
				_text(68, oy + 35, "PD", 2, c.darkened(0.5))
				_text(144, oy + 40, str(t["logo_text"]), 3, c2)
		"coveralls":
			_fr(Rect2i(47, oy + 14, 2, hem - 14 - 44), Color(0.1, 0.1, 0.1))
			for y in range(oy + 16, oy + 100, 3):
				_px(47, y, Color(0.75, 0.75, 0.78))
			_fr(Rect2i(0, oy + 98, 256, 1), Color(0, 0, 0, 0.3))
			for px in [10, 60]:
				_pocket(px, oy + 28, 24, 22, c, true)
			_stripes(Rect2i(0, oy + 56, 256, 7), c, c2, true, 3, 2)
			_tint4(0, oy + 56, 256, 7, Color(1, 1, 1, 0.1))
			for px in [4, 66]:
				_fr(Rect2i(px, oy + 112, 26, 1), Color(0, 0, 0, 0.4))  # hip pocket slits
			_fr(Rect2i(128, oy + 60, 96, 1), Color(0, 0, 0, 0.25))
			_ell(176, oy + 20, 40, 8, Color(0, 0, 0, 0.12))
			_tint4(0, oy + 98, 256, 3, Color(0, 0, 0, 0.12))
			_fr(Rect2i(8, oy + 38, 10, 5), Color(1, 1, 1, 0.8))  # name tag
			_fr(Rect2i(8, oy + 38, 10, 1), Color(0.2, 0.2, 0.7))
		"suit":
			for s in [-1, 1]:
				_line(48 + s * 6, oy + 30, 48 + s * 16, oy + 70, c.darkened(0.5), 1)
				_line(48 + s * 17, oy + 46, 48 + s * 24, oy + 40, c.darkened(0.5), 1)
			_ell(48 - 6, oy + 80, 2.5, 2.5, Color(0.04, 0.04, 0.05))
			_ell(48 - 6, oy + 100, 2.5, 2.5, Color(0.04, 0.04, 0.05))
			_fr(Rect2i(66, oy + 44, 12, 2), c.darkened(0.45))  # breast welt pocket
			_fr(Rect2i(66, oy + 42, 6, 2), Color(0.95, 0.95, 0.95))  # handkerchief
			_fr(Rect2i(10, oy + 100, 20, 2), c.darkened(0.5))
			_fr(Rect2i(62, oy + 100, 20, 2), c.darkened(0.5))
			_fr(Rect2i(176, oy + 60, 1, hem - 60), Color(0, 0, 0, 0.5))
			_tile(Rect2i(0, oy, 256, hem), "cord") if false else null
		"sweater":
			_cloth(Rect2i(0, oy + hem - 12, 256, 12), c.darkened(0.1), "knit")
			_tint4(0, oy + hem - 12, 256, 1, Color(0, 0, 0, 0.35))
			if pat == "plain":
				for x in range(10, 256, 40):
					_tint4(x, oy + 16, 6, hem - 30, Color(0, 0, 0, 0.1))  # cable knit
					_tint4(x + 7, oy + 16, 2, hem - 30, Color(1, 1, 1, 0.08))
			_stripes(Rect2i(0, oy + 22, 256, 18), c, c2, true, 4, 5) if pat == "logo" else null
		_:
			pass
	if pat == "logo" and kind in ["flannel", "sweater", "parka"]:
		_logo(t, oy)


static func _pocket(x: int, y: int, w: int, h: int, c: Color, flap: bool) -> void:
	var dk := c.darkened(0.55)
	_tint4(x, y, w, h, Color(0, 0, 0, 0.12))
	_fr(Rect2i(x, y, 1, h), dk)
	_fr(Rect2i(x + w - 1, y, 1, h), dk)
	_fr(Rect2i(x, y + h - 1, w, 1), dk)
	_tint4(x + 1, y + h, w - 1, 2, Color(0, 0, 0, 0.18))
	_tint4(x + 1, y, w - 2, 1, Color(1, 1, 1, 0.12))
	_dash(x + 2, y + h - 3, x + w - 2, y + h - 3, Color(1, 1, 1, 0.2), 2, 2)
	if flap:
		_tint4(x, y, w, int(h / 3) + 1, c.darkened(0.08))
		_fr(Rect2i(x, y + int(h / 3) + 1, w, 1), dk)
		_tint4(x, y + int(h / 3) + 2, w, 2, Color(0, 0, 0, 0.25))
		_ell(x + w / 2.0, y + int(h / 3) - 1, 1.6, 1.6, Color(0.85, 0.83, 0.78))


static func _puffer(oy: int, hem: int, c: Color) -> void:
	var y := oy + 14
	var n := 0
	while y < oy + hem - 8:
		var h := 20
		_tint4(0, y, 256, 3, Color(1, 1, 1, 0.12))
		_gradv(Rect2i(0, y + 8, 256, 10), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.2), 2)
		_fr(Rect2i(0, y + h - 1, 256, 1), c.darkened(0.55))
		_tint4(0, y + h, 256, 1, Color(1, 1, 1, 0.1))
		y += h + 2
		n += 1
	# vertical baffle seams on the back
	for x in range(150, 224, 36):
		_tint4(x, oy + 14, 1, hem - 22, Color(0, 0, 0, 0.3))


static func _logo(t: Dictionary, oy: int, big := false) -> void:
	var txt: String = t["logo_text"]
	if txt == "":
		txt = "MN"
	var c2: Color = t["color2"]
	if txt.length() > 6:
		txt = txt.substr(0, 6)
	var sc := 2 if txt.length() > 3 else 3
	# chest print (front, centred) + big back print
	_text(48 - _tw(txt, sc) / 2, oy + 44, txt, sc, c2)
	_tint4(48 - _tw(txt, sc) / 2, oy + 44 + sc * 5, _tw(txt, sc), 1, Color(0, 0, 0, 0.0))
	var bs := 4 if txt.length() < 5 else 3
	_text(176 - _tw(txt, bs) / 2, oy + 44, txt, bs, c2)
	_tile(Rect2i(48 - _tw(txt, sc) / 2, oy + 44, _tw(txt, sc), sc * 5), "nd")  # cracked print feel


static func _paint_arm(sp: Dictionary) -> void:
	var t: Dictionary = sp["top"]
	var kind: String = t["kind"]
	var c: Color = t["color"]
	var c2: Color = t["color2"]
	var skin: Color = sp["skin"]
	var sh := Color(skin.r * 0.55, skin.g * 0.4, skin.b * 0.38, 1.0)
	var ox := 256
	var oy := 128
	var send: int = TOP_DEF.get(kind, [120, 58])[1]
	var R := Rect2i(ox, oy, 128, 160)
	# skin arm
	_fr(R, skin)
	_tile(R, "nd")
	_gradv(Rect2i(ox, oy + 100, 128, 60), Color(sh.r, sh.g, sh.b, 0.0), Color(sh.r, sh.g, sh.b, 0.15), 3)
	# forearm hair/veins hint on back panel + elbow creases
	_ell(ox + 80, oy + 90, 8, 4, Color(sh.r, sh.g, sh.b, 0.1))
	# sleeve fabric
	var SR := Rect2i(ox, oy, 128, send)
	_top_fabric(SR, t)
	# jersey / tee sleeve trims
	if kind == "jersey":
		_stripes(Rect2i(ox, oy + send - 12, 128, 10), c, c2, true, 3, 2)
	if kind == "tee":
		_fr(Rect2i(ox, oy + send - 2, 128, 2), c.darkened(0.25))
		_dash(ox, oy + send - 6, ox + 128, oy + send - 6, Color(0, 0, 0, 0.28), 2, 1)
	if kind == "hoodie" or kind == "sweater" or kind == "puffer" or kind == "parka":
		if kind == "puffer":
			_puffer_arm(ox, oy, send, c)
		if kind == "parka":
			_tint4(ox, oy + 60, 128, 1, Color(0, 0, 0, 0.0))
	# shoulder highlight, elbow creases, cuff
	_gradv(Rect2i(ox, oy, 128, 18), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.0), 2)
	if send > 100:
		for p in 4:
			var px := ox + p * 32
			_line(px + 4, oy + 82, px + 16, oy + 86, Color(0, 0, 0, 0.14), 1)
			_line(px + 6, oy + 86, px + 20, oy + 90, Color(0, 0, 0, 0.1), 1)
			_line(px + 16, oy + 76, px + 28, oy + 80, Color(1, 1, 1, 0.07), 1)
			_line(px + 4, oy + 106, px + 24, oy + 110, Color(0, 0, 0, 0.07), 1)
		# cuff
		var ch := 12
		if kind in ["hoodie", "sweater", "puffer", "parka"]:
			_cloth(Rect2i(ox, oy + send - ch, 128, ch), c.darkened(0.12), "knit")
			_tint4(ox, oy + send - ch, 128, 1, Color(0, 0, 0, 0.4))
		elif kind in ["flannel", "coveralls", "suit", "coat"]:
			_tint4(ox, oy + send - ch, 128, ch, Color(0, 0, 0, 0.0))
			_fr(Rect2i(ox, oy + send - 10, 128, 1), c.darkened(0.5))
			_tint4(ox, oy + send - 9, 128, 9, Color(0, 0, 0, 0.12))
			_dash(ox, oy + send - 3, ox + 128, oy + send - 3, Color(1, 1, 1, 0.2), 2, 2)
			for p in 4:
				_ell(ox + p * 32 + 8, oy + send - 5, 1.5, 1.5, Color(0.88, 0.86, 0.8))
			if kind == "suit":
				_fr(Rect2i(ox, oy + send - 3, 128, 3), Color(0.95, 0.95, 0.95))
		_tint4(ox, oy + send, 128, 3, Color(0, 0, 0, 0.3))
		if kind == "coveralls":
			_stripes(Rect2i(ox, oy + 60, 128, 7), c, c2, true, 3, 2)
		# glove cuff
		var g: Variant = sp["gloves"]
		if g is Color:
			_cloth(Rect2i(ox, oy + send, 128, 160 - send), g, "leather")
			_tint4(ox, oy + send, 128, 3, Color(0, 0, 0, 0.3))
	else:
		_tint4(ox, oy + 36, 128, 2, Color(sh.r, sh.g, sh.b, 0.0))
		# short sleeve: arm shadow under sleeve
		_gradv(Rect2i(ox, oy + send, 128, 8), Color(0, 0, 0, 0.3), Color(0, 0, 0, 0.0), 1)
		# elbow + forearm
		_ell(ox + 48, oy + 92, 9, 5, Color(sh.r, sh.g, sh.b, 0.14))
		for p in 4:
			_line(ox + p * 32 + 6, oy + 92, ox + p * 32 + 20, oy + 96, Color(sh.r, sh.g, sh.b, 0.25), 1)
		var g2: Variant = sp["gloves"]
		if g2 is Color:
			_cloth(Rect2i(ox, oy + 140, 128, 20), g2, "leather")
	# seams: wrap seam + underarm seam with stitch
	_tint4(ox, oy, 1, send, Color(0, 0, 0, 0.3))
	_tint4(ox + 127, oy, 1, send, Color(0, 0, 0, 0.3))
	_tint4(ox + 112, oy, 1, send, Color(0, 0, 0, 0.28))
	_dash(ox + 114, oy, ox + 114, oy + send, Color(1, 1, 1, 0.1), 2, 2)
	_tint4(ox + 32, oy, 1, send, Color(0, 0, 0, 0.1))
	_tint4(ox + 64, oy, 1, send, Color(0, 0, 0, 0.1))
	# inner-arm shading
	_tint4(ox + 96, oy, 32, 160, Color(0, 0, 0, 0.1))
	_tint4(ox + 64, oy, 32, 160, Color(0, 0, 0, 0.05))


static func _puffer_arm(ox: int, oy: int, send: int, c: Color) -> void:
	var y := oy + 6
	while y < oy + send - 14:
		_tint4(ox, y, 128, 2, Color(1, 1, 1, 0.1))
		_gradv(Rect2i(ox, y + 8, 128, 8), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.2), 2)
		_fr(Rect2i(ox, y + 17, 128, 1), c.darkened(0.55))
		y += 19


static func _paint_leg(sp: Dictionary) -> void:
	var b: Dictionary = sp["bottom"]
	var bk: String = b["kind"]
	var c: Color = b["color"]
	var ox := 384
	var oy := 128
	var skin: Color = sp["skin"]
	var R := Rect2i(ox, oy, 128, 160)
	var tex := {"jeans": "denim", "cargo": "weave", "slacks": "wool", "sweats": "fleece", "skirt": "knit"}[bk] as String
	if bk == "skirt":
		c = skin.lerp(c.darkened(0.3), 0.6)
	_cloth(R, c, tex)
	var dk := c.darkened(0.5)
	var shoe: Dictionary = sp["shoes"]
	# hem region + sock/boot top
	var hemy := 144
	if bk == "sweats":
		_cloth(Rect2i(ox, oy + 142, 128, 12), c.darkened(0.1), "knit")
		hemy = 142
	if bk != "skirt":
		_tint4(ox, oy + hemy - 6, 128, 6, Color(0, 0, 0, 0.0))
		_fr(Rect2i(ox, oy + hemy, 128, 1), dk)
		_tint4(ox, oy + hemy + 1, 128, 3, Color(0, 0, 0, 0.18))
		_dash(ox, oy + hemy - 3, ox + 128, oy + hemy - 3, Color(0.85, 0.6, 0.25, 0.8) if bk == "jeans" else Color(0, 0, 0, 0.25), 2, 1)
		if bk == "jeans":  # fold-up cuff line
			_fr(Rect2i(ox, oy + hemy - 9, 128, 1), c.lightened(0.18))
			_tint4(ox, oy + hemy - 8, 128, 5, Color(0, 0, 0, 0.08))
	var sockc := Color(0.85, 0.85, 0.82)
	if str(shoe["kind"]) in ["dress"]:
		sockc = Color(0.08, 0.08, 0.1)
	elif str(shoe["kind"]) in ["boots", "work"]:
		sockc = (shoe["color"] as Color).darkened(0.1)
	_fr(Rect2i(ox, oy + hemy + 5, 128, 160 - hemy - 5), sockc)
	if str(shoe["kind"]) in ["boots", "work"]:
		for x in range(ox + 4, ox + 128, 16):
			_fr(Rect2i(x, oy + hemy + 8, 2, 2), Color(0.7, 0.68, 0.6))  # lace eyelets/hooks
		_tint4(ox, oy + hemy + 5, 128, 1, Color(0, 0, 0, 0.5))
	# knee fade, thigh whiskers, creases
	var kneey := 82
	if bk == "jeans":
		_ell(ox + 16, oy + kneey, 13, 14, Color(1, 1, 1, 0.1))
		_ell(ox + 16, oy + kneey, 8, 9, Color(1, 1, 1, 0.07))
		for i in 4:
			_line(ox + 4 + i * 4, oy + 10 + i, ox + 18 + i * 3, oy + 22 + i * 2, Color(1, 1, 1, 0.1), 1)
		for i in 5:
			_line(ox + 4 + i * 4, oy + kneey + 14 + i * 2, ox + 28 - i * 2, oy + kneey + 10 + i, Color(1, 1, 1, 0.07), 1)
		# outer seam: orange double stitch + selvedge
		_fr(Rect2i(ox + 47, oy, 1, hemy), c.darkened(0.45))
		_dash(ox + 45, oy, ox + 45, oy + hemy, Color(0.85, 0.6, 0.25, 0.85), 2, 1)
		_dash(ox + 50, oy, ox + 50, oy + hemy, Color(0.85, 0.6, 0.25, 0.85), 2, 1)
	if bk == "cargo":
		_tint4(ox + 36, oy + 36, 26, 38, Color(0, 0, 0, 0.1))
		_fr(Rect2i(ox + 36, oy + 36, 26, 1), dk)
		_fr(Rect2i(ox + 36, oy + 36, 1, 38), dk)
		_fr(Rect2i(ox + 61, oy + 36, 1, 38), dk)
		_fr(Rect2i(ox + 36, oy + 73, 26, 1), dk)
		_tint4(ox + 36, oy + 36, 26, 12, c.darkened(0.08))
		_ell(ox + 49, oy + 46, 1.8, 1.8, Color(0.8, 0.78, 0.7))
		_dash(ox + 38, oy + 70, ox + 60, oy + 70, Color(1, 1, 1, 0.18), 2, 2)
	if bk == "slacks":
		_fr(Rect2i(ox + 16, oy + 6, 1, hemy - 6), c.darkened(0.3))
		_tint4(ox + 17, oy + 6, 1, hemy - 6, Color(1, 1, 1, 0.1))
	if bk == "sweats":
		_fr(Rect2i(ox + 46, oy, 3, 142), Color(0.85, 0.85, 0.85))
		_tint4(ox + 46, oy, 1, 142, Color(0, 0, 0, 0.3))
	if bk == "skirt":
		_gradv(Rect2i(ox, oy, 128, 160), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.1), 4)
	# knee/thigh creases (soft)
	for p in 4:
		var px := ox + p * 32
		_line(px + 4, oy + 76, px + 26, oy + 80, Color(0, 0, 0, 0.11), 1)
		_line(px + 6, oy + 80, px + 24, oy + 84, Color(0, 0, 0, 0.07), 1)
		_line(px + 6, oy + 68, px + 24, oy + 72, Color(1, 1, 1, 0.06), 1)
		_line(px + 2, oy + 8, px + 20, oy + 16, Color(0, 0, 0, 0.09), 1)
		_line(px + 4, oy + 118, px + 28, oy + 124, Color(0, 0, 0, 0.07), 1)
	# work/cargo knee pad (coveralls handled in top). Seams
	_tint4(ox, oy, 1, 160, Color(0, 0, 0, 0.3))
	_tint4(ox + 127, oy, 1, 160, Color(0, 0, 0, 0.3))
	_tint4(ox + 112, oy, 1, hemy, Color(0, 0, 0, 0.3))
	_tint4(ox + 96, oy, 32, hemy, Color(0, 0, 0, 0.12))
	_tint4(ox + 64, oy, 32, hemy, Color(0, 0, 0, 0.06))
	_gradv(Rect2i(ox, oy, 128, 18), Color(0, 0, 0, 0.12), Color(0, 0, 0, 0.0), 2)
	if str(sp["top"]["kind"]) == "coveralls":
		_ell(ox + 16, oy + 82, 12, 13, Color(0, 0, 0, 0.12))  # worn knee
		_fr(Rect2i(ox, oy + 120, 128, 5), Color(0.85, 0.85, 0.3, 0.0))
		_stripes(Rect2i(ox, oy + 120, 128, 8), c, sp["top"]["color2"], true, 3, 2)


static func _paint_hand(sp: Dictionary) -> void:
	var skin: Color = sp["skin"]
	var sh := Color(skin.r * 0.55, skin.g * 0.4, skin.b * 0.38, 1.0)
	var g: Variant = sp["gloves"]
	var R := Rect2i(0, 288, 64, 64)
	var base := skin
	if g is Color:
		base = g
	var glove := g is Color
	_cloth(R, base, "leather" if glove else "nylon")
	if not glove:
		_tile(R, "nl")
	var o := 288
	# wrist top (0..14): cuff or skin; palm; fingers (30..64) with separators; knuckles at y 30
	for p in 2:
		var px := p * 32
		_gradv(Rect2i(px, o, 32, 16), Color(sh.r, sh.g, sh.b, 0.2), Color(sh.r, sh.g, sh.b, 0.0), 2)
		var lc := Color(0, 0, 0, 0.35) if glove else Color(sh.r, sh.g, sh.b, 0.55)
		for i in 3:
			_line(px + 8 + i * 8, o + 34, px + 8 + i * 8, o + 62, lc, 1)  # finger gaps
		for i in 4:
			_fr(Rect2i(px + 4 + i * 8, o + 32, 5, 1), lc)  # knuckle lines
			if not glove:
				_ell(px + 6 + i * 8, o + 31, 2.5, 1.5, Color(1, 1, 1, 0.1))
				_fr(Rect2i(px + 5 + i * 8, o + 58, 3, 2), Color(1, 1, 1, 0.12))  # fingernails
		# thumb crease
		_line(px + 4, o + 22, px + 14, o + 30, lc, 1)
		_tint4(px, o + 62, 32, 2, Color(0, 0, 0, 0.18))
	if glove:
		_fr(Rect2i(0, o + 12, 64, 2), base.darkened(0.45))
		_dash(0, o + 15, 64, o + 15, Color(1, 1, 1, 0.2), 2, 2)
		_tint4(0, o + 2, 64, 6, Color(0, 0, 0, 0.12))
		for i in 4:
			_dash(4 + i * 8, o + 33, 4 + i * 8 + 8, o + 33, Color(1, 1, 1, 0.15), 1, 1)
	_tint4(0, o, 1, 64, Color(0, 0, 0, 0.3))
	_tint4(32, o, 1, 64, Color(0, 0, 0, 0.25))


static func _paint_shoe(sp: Dictionary) -> void:
	var s: Dictionary = sp["shoes"]
	var kind: String = s["kind"]
	var c: Color = s["color"]
	var sole: Color = s["sole"]
	var ox := 64
	var oy := 288
	# right half 32..64: sole tread block, left half: upper
	_fr(Rect2i(ox + 32, oy, 32, 64), sole)
	_tile(Rect2i(ox + 32, oy, 32, 64), "nd")
	for i in range(0, 64, 5):
		_fr(Rect2i(ox + 34, oy + i, 28, 2), sole.darkened(0.45))
		_fr(Rect2i(ox + 34, oy + i + 2, 28, 1), sole.lightened(0.12))
	_fr(Rect2i(ox + 32, oy, 1, 64), sole.darkened(0.5))
	_fr(Rect2i(ox + 46, oy, 2, 64), sole.darkened(0.55))  # arch gap
	var mat := "leather"
	if kind == "sneakers":
		mat = "weave"
	elif kind == "work":
		mat = "leather"
	var U := Rect2i(ox, oy, 32, 64)
	_cloth(U, c, mat)
	var dk := c.darkened(0.55)
	var lc := Color(0.9, 0.9, 0.86) if (kind != "dress") else Color(0.0, 0.0, 0.0, 0.0)
	# top (y0..) = ankle opening; middle = laces/tongue; bottom = toe + sole band
	_gradv(Rect2i(ox, oy, 32, 12), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.0), 2)  # dark inside collar
	_fr(Rect2i(ox, oy + 12, 32, 1), dk)
	_tint4(ox, oy + 13, 32, 2, Color(1, 1, 1, 0.1))
	# tongue + laces
	if kind != "dress":
		_fr(Rect2i(ox + 10, oy + 14, 12, 28), c.lightened(0.1))
		_tint4(ox + 10, oy + 14, 1, 28, Color(0, 0, 0, 0.3))
		_tint4(ox + 21, oy + 14, 1, 28, Color(0, 0, 0, 0.3))
		for i in 5:
			var y := oy + 17 + i * 5
			_line(ox + 8, y, ox + 23, y + 3, lc, 1)
			_line(ox + 23, y, ox + 8, y + 3, lc, 1)
			_fr(Rect2i(ox + 6, y, 2, 2), Color(0.12, 0.12, 0.12))  # eyelets
			_fr(Rect2i(ox + 24, y, 2, 2), Color(0.12, 0.12, 0.12))
		_fr(Rect2i(ox + 14, oy + 42, 4, 5), lc)  # bow
	else:
		_fr(Rect2i(ox + 8, oy + 14, 16, 1), dk)
		for i in 4:
			_px(ox + 9 + i * 4, oy + 18, dk)  # brogue punch
		_ell(ox + 16, oy + 28, 10, 5, Color(1, 1, 1, 0.18))  # patent shine
	# toe cap seam
	_line(ox + 4, oy + 46, ox + 16, oy + 42, dk, 1)
	_line(ox + 16, oy + 42, ox + 28, oy + 46, dk, 1)
	_tint4(ox, oy + 47, 32, 7, Color(1, 1, 1, 0.06))
	if kind == "sneakers":
		# side swoosh + toe rubber cap
		_line(ox + 4, oy + 28, ox + 28, oy + 34, sole, 2)
		_ell(ox + 16, oy + 54, 14, 5, Color(0.92, 0.92, 0.9))
		_tint4(ox, oy + 50, 32, 1, Color(0, 0, 0, 0.3))
	if kind == "work":
		_fr(Rect2i(ox, oy + 6, 32, 1), dk)
		_ell(ox + 16, oy + 52, 13, 5, c.lightened(0.05))
		_dash(ox + 3, oy + 50, ox + 29, oy + 50, Color(0.9, 0.8, 0.5, 0.7), 1, 1)
	# welt + sole strip
	_fr(Rect2i(ox, oy + 56, 32, 2), dk)
	_fr(Rect2i(ox, oy + 58, 32, 6), sole)
	_tint4(ox, oy + 58, 32, 1, Color(1, 1, 1, 0.2))
	_dash(ox + 1, oy + 55, ox + 31, oy + 55, Color(0.9, 0.8, 0.5, 0.6), 2, 1)
	if kind == "boots":
		_fr(Rect2i(ox, oy + 56, 32, 1), Color(0.55, 0.4, 0.2))
	_tint4(ox, oy, 1, 64, Color(0, 0, 0, 0.3))
	_tint4(ox + 31, oy, 1, 64, Color(0, 0, 0, 0.3))
	_tile(Rect2i(ox, oy, 32, 64), "nd")


static func _paint_hair(sp: Dictionary) -> void:
	var h: Dictionary = sp["hair"]
	var c: Color = h["color"]
	var style: String = h["style"]
	var R := Rect2i(128, 288, 128, 64)
	var skin: Color = sp["skin"]
	if style == "buzz":
		c = c.lerp(skin, 0.4)
	_fr(R, c)
	_tile(R, "nd")
	# strand streaks following the length (vertical), light + dark
	for i in 70:
		var x := 128 + _rng.randi_range(0, 127)
		var y := 288 + _rng.randi_range(0, 40)
		var l := _rng.randi_range(14, 40)
		_tint(Rect2i(x, y, 1, l), Color(0, 0, 0, 0.2) if i % 3 != 0 else Color(1, 1, 1, 0.14))
	# roots darker at top, highlight band, tips slightly lighter
	_gradv(Rect2i(128, 288, 128, 16), Color(0, 0, 0, 0.3), Color(0, 0, 0, 0.0), 2)
	_ell(192, 306, 54, 5, Color(1, 1, 1, 0.12))
	_ell(192, 306, 36, 2.5, Color(1, 1, 1, 0.1))
	_gradv(Rect2i(128, 332, 128, 20), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.18), 2)
	if style == "curly":
		for i in 60:
			_ring(128 + _rng.randi_range(0, 127), 288 + _rng.randi_range(0, 60), 3, 3, Color(0, 0, 0, 0.3))
	for x in [128, 192]:
		_tint4(x, 288, 1, 64, Color(0, 0, 0, 0.25))


static func _paint_decals(sp: Dictionary) -> void:
	# free area: swatch strips (plaid/knit/denim/leather samples) + logo + zip + flap sprites for the mesh to pick from
	var t: Dictionary = sp["top"]
	var b: Dictionary = sp["bottom"]
	var oy := 352
	_fr(Rect2i(0, oy, 512, 160), Color(0.3, 0.3, 0.32))
	_fr(Rect2i(8, oy + 8, 120, 60), t["color"])
	_fr(Rect2i(136, oy + 8, 120, 60), b["color"])
	_fr(Rect2i(264, oy + 8, 120, 60), sp["shoes"]["color"])
	_fr(Rect2i(392, oy + 8, 112, 60), t["color2"])
	# zipper strip
	_fr(Rect2i(8, oy + 80, 120, 14), Color(0.1, 0.1, 0.1))
	for x in range(10, 126, 4):
		_fr(Rect2i(x, oy + 84, 2, 2), Color(0.8, 0.8, 0.82))
		_fr(Rect2i(x + 2, oy + 88, 2, 2), Color(0.8, 0.8, 0.82))
	# logo sample
	var txt: String = t["logo_text"]
	if txt != "":
		_text(140, oy + 84, txt.substr(0, 6), 4, t["color2"])
	# buttons
	for i in 6:
		_ell(300 + i * 14, oy + 88, 4, 4, Color(0.85, 0.83, 0.78))
		_px(299 + i * 14, oy + 87, Color(0.3, 0.3, 0.3))
		_px(301 + i * 14, oy + 87, Color(0.3, 0.3, 0.3))
	# pocket flap
	_pocket(400, oy + 78, 40, 30, t["color"], true)
