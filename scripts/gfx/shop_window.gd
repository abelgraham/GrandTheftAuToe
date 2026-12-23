class_name ShopWindow
extends RefCounted
## Painted "warm room inside" art for lit door panes and display windows: one 256x256 atlas, one unshaded material,
## so every trade looks different for the same draw call. A pane picks its cell through the UVs of its quad.

enum { GOODS, RADIO, PAWN, FOOD, BANK, GUNS, TACKLE, HOME }

const CELL := Vector2i(128, 64)
const COLS := 2

static var _mat: StandardMaterial3D
static var _quads := {}
static var _img: Image
static var _at := Vector2i.ZERO   # the cell being painted
static var _rng := RandomNumberGenerator.new()


## Which art a shop sign asks for.
static func kind_for(sign_text: String) -> int:
	if sign_text == "":
		return HOME
	for pair: Array in [["ROCKIN", RADIO], ["PAWN", PAWN], ["HUT", FOOD], ["CURD", FOOD], ["DINER", FOOD], ["BINGO", FOOD],
			["BANK", BANK], ["GUNS", GUNS], ["TACKLE", TACKLE], ["HARDWARE", TACKLE]]:
		if sign_text.contains(pair[0]):
			return pair[1]
	return GOODS


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_texture = ImageTexture.create_from_image(_paint())
	return _mat


## Flat pane facing +Z showing the atlas cell for `kind`.
static func quad(size: Vector2, kind: int) -> ArrayMesh:
	var key := [size, kind]
	if not _quads.has(key):
		var atlas := Vector2(CELL.x * COLS, CELL.y * 4)
		var cell := Vector2(kind % COLS, kind / COLS) * Vector2(CELL)
		var u0 := (cell + Vector2(1.5, 1.5)) / atlas   # inset so mipmaps do not bleed the neighbour in
		var u1 := (cell + Vector2(CELL) - Vector2(1.5, 1.5)) / atlas
		var h := size * 0.5
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-h.x, h.y, 0), Vector3(h.x, h.y, 0), Vector3(h.x, -h.y, 0), Vector3(-h.x, -h.y, 0)])
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([u0, Vector2(u1.x, u0.y), u1, Vector2(u0.x, u1.y)])
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_quads[key] = m
	return _quads[key]


# ---------------------------------------------------------------- painting (cell-local coordinates)
static func _r(x: int, y: int, w: int, h: int, c: Color) -> void:
	var r := Rect2i(x, y, w, h).intersection(Rect2i(Vector2i.ZERO, CELL))
	if r.has_area():
		_img.fill_rect(Rect2i(r.position + _at, r.size), c)


static func _disc(cx: int, cy: int, rad: int, c: Color) -> void:
	for y in range(-rad, rad + 1):
		var half := int(sqrt(float(rad * rad - y * y)))
		_r(cx - half, cy + y, half * 2 + 1, 1, c)


static func _wall(top: Color, bottom: Color) -> void:
	for y in CELL.y:
		_r(0, y, CELL.x, 1, top.lerp(bottom, smoothstep(0.1, 1.0, float(y) / CELL.y)))


static func _lamp(lx: int) -> void:
	for y in range(0, 26):
		for x in range(lx - 18, lx + 19):
			var d := Vector2(x - lx, (y - 9) * 1.3).length() / 18.0
			if d < 1.0 and x >= 0 and x < CELL.x:
				var p := _at + Vector2i(x, y)
				_img.set_pixelv(p, _img.get_pixelv(p).lerp(Color(1.0, 0.95, 0.72), (1.0 - d) * (1.0 - d)))
	_r(lx, 0, 1, 6, Color(0.25, 0.14, 0.08))
	_r(lx - 3, 6, 7, 3, Color(0.3, 0.16, 0.09))
	_r(lx - 1, 9, 3, 2, Color(1.0, 0.97, 0.85))


static func _person(x: int, y: int, c: Color) -> void:
	_disc(x, y, 4, c)
	_r(x - 6, y + 5, 13, 14, c)


static func _paint() -> Image:
	_img = Image.create(CELL.x * COLS, CELL.y * 4, false, Image.FORMAT_RGB8)
	_rng.seed = 722
	var painters := [_goods, _radio, _pawn, _food, _bank, _guns, _tackle, _home]
	for i in painters.size():
		_at = Vector2i(i % COLS, i / COLS) * CELL
		(painters[i] as Callable).call()
		if i != HOME:
			_frost()
	_img.generate_mipmaps()
	var out := _img
	_img = null
	return out


static func _goods() -> void:
	_wall(Color(1.0, 0.76, 0.40), Color(0.46, 0.22, 0.12))
	for lx: int in [22, 64, 106]:
		_lamp(lx)
	var goods := [Color(0.62, 0.16, 0.12), Color(0.16, 0.34, 0.42), Color(0.82, 0.62, 0.18), Color(0.24, 0.40, 0.2), Color(0.86, 0.80, 0.68), Color(0.4, 0.2, 0.3)]
	for shelf: int in [29, 42]:
		var x := 3
		while x < CELL.x - 6:
			var gw := _rng.randi_range(3, 6)
			var gh := _rng.randi_range(4, 9)
			if _rng.randf() < 0.82:
				_r(x, shelf - gh, gw, gh, goods[_rng.randi() % goods.size()])
				_r(x, shelf - gh, 1, gh, Color(1.0, 0.86, 0.55))
			x += gw + _rng.randi_range(1, 2)
		_r(0, shelf, CELL.x, 2, Color(0.34, 0.17, 0.08))
	_r(0, 50, CELL.x, 2, Color(0.72, 0.45, 0.2))
	_r(0, 52, CELL.x, 12, Color(0.27, 0.13, 0.08))


## Studio booth: foam wall, ON AIR lamp, a host in headphones at a boom mic.
static func _radio() -> void:
	_wall(Color(0.30, 0.17, 0.36), Color(0.14, 0.08, 0.18))
	for y in range(2, 46, 8):
		for x in range(2, CELL.x, 8):
			_r(x, y, 6, 6, Color(0.36, 0.21, 0.42) if (x + y) % 16 < 8 else Color(0.20, 0.11, 0.26))
	_r(44, 4, 40, 13, Color(0.12, 0.03, 0.03))
	_r(46, 6, 36, 9, Color(1.0, 0.24, 0.18))
	for x: int in [50, 55, 63, 70, 75]:   # lettering suggested by light ticks
		_r(x, 8, 3, 5, Color(1.0, 0.92, 0.80))
	_person(34, 30, Color(0.95, 0.56, 0.30))
	_r(28, 25, 13, 2, Color(0.08, 0.06, 0.08))
	_r(27, 27, 4, 7, Color(0.08, 0.06, 0.08))
	_r(38, 27, 4, 7, Color(0.08, 0.06, 0.08))
	_r(50, 30, 22, 2, Color(0.75, 0.78, 0.85))
	_disc(50, 31, 4, Color(0.08, 0.08, 0.10))
	for i in 9:   # level meters
		var h := _rng.randi_range(4, 18)
		_r(84 + i * 4, 40 - h, 3, h, Color(0.35, 1.0, 0.55) if h < 13 else Color(1.0, 0.75, 0.2))
	_r(0, 44, CELL.x, 4, Color(0.62, 0.38, 0.18))
	_r(0, 48, CELL.x, 16, Color(0.20, 0.10, 0.07))


## Guitars on the wall, an old television, a case of gold.
static func _pawn() -> void:
	_wall(Color(0.56, 0.74, 0.55), Color(0.20, 0.30, 0.24))
	for g: Array in [[14, Color(0.80, 0.30, 0.10)], [36, Color(0.12, 0.14, 0.18)], [58, Color(0.90, 0.68, 0.22)]]:
		var x: int = g[0]
		_r(x - 1, 4, 3, 22, Color(0.28, 0.15, 0.07))
		_r(x - 2, 3, 5, 5, Color(0.16, 0.09, 0.05))
		_disc(x, 27, 6, g[1])
		_disc(x, 36, 9, g[1])
		_disc(x, 33, 2, Color(0.08, 0.05, 0.03))
	_r(76, 8, 46, 32, Color(0.30, 0.17, 0.09))
	_r(80, 12, 30, 24, Color(0.55, 0.82, 1.0))
	for y in range(13, 36, 3):
		_r(80, y, 30, 1, Color(0.36, 0.60, 0.84))
	_disc(116, 17, 3, Color(0.85, 0.80, 0.65))
	_disc(116, 27, 3, Color(0.85, 0.80, 0.65))
	_r(0, 46, CELL.x, 18, Color(0.16, 0.09, 0.06))
	_r(4, 48, 120, 9, Color(0.60, 0.80, 0.82))
	for i in 17:
		_disc(9 + i * 7, 54, 2, Color(1.0, 0.82, 0.20) if i % 3 else Color(0.95, 0.96, 1.0))


## Menu board, pie case, diners at gingham tables.
static func _food() -> void:
	_wall(Color(1.0, 0.84, 0.52), Color(0.72, 0.36, 0.20))
	for lx: int in [20, 108]:
		_lamp(lx)
	_r(42, 4, 44, 20, Color(0.45, 0.26, 0.12))
	_r(44, 6, 40, 16, Color(0.08, 0.16, 0.12))
	for y in range(9, 21, 4):
		_r(48, y, _rng.randi_range(14, 24), 1, Color(0.92, 0.94, 0.88))
		_r(76, y, 5, 1, Color(1.0, 0.85, 0.35))
	for x: int in [22, 92]:
		_person(x, 31, Color(0.30, 0.14, 0.16))
		_person(x + 20, 33, Color(0.22, 0.18, 0.32))
		_r(x - 8, 43, 38, 6, Color(0.95, 0.93, 0.88))
		for i in 10:
			_r(x - 8 + i * 4, 43 + (i % 2) * 3, 4, 3, Color(0.82, 0.14, 0.12))
		_r(x + 9, 49, 4, 15, Color(0.20, 0.10, 0.07))
		_r(x + 2, 40, 4, 3, Color(1.0, 0.98, 0.94))
	_r(57, 40, 16, 24, Color(0.30, 0.14, 0.08))


## Marble columns, brass teller grilles and a clock.
static func _bank() -> void:
	_wall(Color(0.98, 0.90, 0.70), Color(0.56, 0.46, 0.34))
	_disc(64, 12, 9, Color(0.55, 0.38, 0.12))
	_disc(64, 12, 7, Color(0.98, 0.97, 0.92))
	_r(64, 6, 1, 7, Color(0.1, 0.1, 0.1))
	_r(64, 12, 5, 1, Color(0.1, 0.1, 0.1))
	for x: int in [2, 40, 82, 120]:
		_r(x, 0, 7, 50, Color(0.90, 0.88, 0.82))
		_r(x + 2, 0, 1, 50, Color(0.70, 0.68, 0.64))
		_r(x + 5, 0, 1, 50, Color(0.70, 0.68, 0.64))
	for x: int in [12, 52, 92]:
		_person(x + 12, 29, Color(0.28, 0.22, 0.30))
		for bar in range(x, x + 26, 4):
			_r(bar, 24, 1, 22, Color(0.72, 0.52, 0.16))
		_r(x, 24, 25, 2, Color(0.72, 0.52, 0.16))
	_r(0, 46, CELL.x, 3, Color(0.80, 0.60, 0.22))
	_r(0, 49, CELL.x, 15, Color(0.26, 0.14, 0.10))


## Long guns racked on pegboard over boxes of shells.
static func _guns() -> void:
	_wall(Color(0.86, 0.66, 0.42), Color(0.45, 0.30, 0.18))
	for y in range(4, 46, 6):
		for x in range(4, CELL.x, 6):
			_r(x, y, 1, 1, Color(0.30, 0.18, 0.08))
	for row in 3:
		var y := 8 + row * 13
		for x: int in [6, 68]:
			_r(x, y + 1, 15, 6, Color(0.40, 0.20, 0.08))
			_r(x + 3, y + 7, 6, 3, Color(0.40, 0.20, 0.08))
			_r(x + 15, y + 1, 12, 4, Color(0.12, 0.13, 0.15))
			_r(x + 27, y + 2, 25, 2, Color(0.12, 0.13, 0.15))
	_r(0, 48, CELL.x, 16, Color(0.22, 0.12, 0.07))
	for i in 12:
		_r(3 + i * 10, 50, 8, 7, Color(0.75, 0.14, 0.10) if i % 3 else Color(0.18, 0.34, 0.20))


## Rods, lures and a mounted walleye (also does for the hardware store's wall of handles).
static func _tackle() -> void:
	_wall(Color(0.70, 0.86, 0.90), Color(0.24, 0.36, 0.42))
	for i in 8:
		_r(6 + i * 7, 6 + (i % 3) * 3, 1, 40, Color(0.30, 0.18, 0.08))
		_r(5 + i * 7, 34, 3, 6, Color(0.10, 0.10, 0.12))
	_r(68, 8, 54, 22, Color(0.46, 0.27, 0.13))
	for x in range(-18, 19):
		var half := int(sqrt(maxf(0.0, 1.0 - pow(x / 18.0, 2.0))) * 7.0)
		_r(93 + x, 19 - half, 1, half * 2 + 1, Color(0.62, 0.60, 0.20))
		_r(93 + x, 20, 1, maxi(half - 1, 0), Color(0.90, 0.88, 0.62))
	for x in 8:
		_r(111 + x, 19 - x, 1, x * 2 + 1, Color(0.50, 0.46, 0.16))
	_disc(80, 17, 1, Color(0.05, 0.05, 0.05))
	for i in 14:
		_disc(70 + (i % 7) * 8, 37 + (i / 7) * 7, 2, [Color(1.0, 0.30, 0.12), Color(0.35, 0.95, 0.30), Color(1.0, 0.85, 0.15)][i % 3])
	_r(0, 50, CELL.x, 14, Color(0.20, 0.12, 0.09))


## Plain lamp-lit curtain for the small panes over house doors.
static func _home() -> void:
	_wall(Color(1.0, 0.78, 0.44), Color(0.70, 0.42, 0.22))
	for x in range(0, CELL.x, 12):
		_r(x, 0, 3, CELL.y, Color(0.86, 0.56, 0.30))


## Frost creeping in from the lower corners.
static func _frost() -> void:
	for y in CELL.y:
		for x in CELL.x:
			var edge := minf(x, CELL.x - 1 - x) * 0.7 + (CELL.y - 1 - y)
			var f := clampf(1.0 - edge / 17.0, 0.0, 1.0) * _rng.randf_range(0.5, 1.0)
			if f > 0.0:
				var p := _at + Vector2i(x, y)
				_img.set_pixelv(p, _img.get_pixelv(p).lerp(Color(0.80, 0.86, 1.0), f * 0.85))
