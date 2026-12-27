class_name PropKit
extends RefCounted
## Small multi-part street and farm props for Rockville (hydrant, mailboxes, trash cans, barrels, bales, fences,
## flagpole, gas pumps, truck scale, signs, tractor, grain truck, parked cars). Parts are rounded boxes,
## cylinders and spheres, 2-4 colours each, with snow caps. Every part goes into a shared batch keyed by
## mesh kind + colour, so a whole town of props costs one MultiMesh per colour and shape, not one node per part.
## Colliders stay as plain boxes through WorldBuilder._collider (server map export reads those).
## Usage: var kit := PropKit.new(wb); kit.hydrant(p); ...; kit.flush("Rockville_", true)

const SNOW := Color(0.93, 0.96, 1.0)
const STEEL := Color(0.3, 0.32, 0.38)
const WOOD := Color(0.42, 0.3, 0.2)
const DARK := Color(0.1, 0.1, 0.12)
const RED := Color(0.72, 0.13, 0.1)
const BLUE := Color(0.15, 0.25, 0.6)
const GREEN := Color(0.12, 0.33, 0.2)
const WHITE := Color(0.9, 0.9, 0.92)
const STRAW := Color(0.78, 0.68, 0.4)
const STRAW_D := Color(0.62, 0.52, 0.28)
const TWINE := Color(0.32, 0.26, 0.18)
const CONC := Color(0.55, 0.55, 0.58)
const GOLD := Color(0.9, 0.75, 0.2)
const YELLOW := Color(0.92, 0.78, 0.15)

static var _units := {}
static var _vmats := {}

var wb: Node3D
var _batches := {}


func _init(wb_: Node3D) -> void:
	wb = wb_


# ------------------------------------------------------------ batching
static func unit(kind: String) -> Mesh:
	if _units.has(kind):
		return _units[kind]
	var m: Mesh
	match kind:
		"box":
			var bx := BoxMesh.new()
			bx.size = Vector3.ONE
			m = bx
		"rbox":
			m = ShapeKit.rbox(1.0, 1.0, 1.0, 0.14, 1)
		"prism":
			var p := PrismMesh.new()
			p.size = Vector3.ONE
			m = p
		"cyl":
			var c := CylinderMesh.new()
			c.top_radius = 0.5
			c.bottom_radius = 0.5
			c.height = 1.0
			c.radial_segments = 10
			m = c
		"cone":
			var c2 := CylinderMesh.new()
			c2.top_radius = 0.0
			c2.bottom_radius = 0.5
			c2.height = 1.0
			c2.radial_segments = 7
			m = c2
		_:
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 8
			s.rings = 5
			m = s
	_units[kind] = m
	return m


func b(kind: String, c: Color, xf: Transform3D, rough := 0.9, emis := 0.0) -> void:
	rough = 1.0 if rough >= 0.95 else 0.9   # two roughness classes keep the batch count down
	# Plain colours share one vertex-colour material per shape: one draw per shape, not per colour.
	var key := "%s|%s|%s" % [kind, rough, "v"] if emis <= 0.0 else "%s|%s|%s|%s" % [kind, c.to_html(true), rough, emis]
	if not _batches.has(key):
		_batches[key] = {"kind": kind, "c": c, "r": rough, "e": emis, "xf": [], "col": []}
	(_batches[key]["xf"] as Array).append(xf)
	(_batches[key]["col"] as Array).append(c)


func box(c: Color, center: Vector3, size: Vector3, yaw := 0.0, rough := 0.9, emis := 0.0) -> void:
	b("box", c, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), center), rough, emis)


## Rounded box (centre, size, optional yaw and pitch).
func rbox(c: Color, center: Vector3, size: Vector3, yaw := 0.0, rough := 0.8, pitch := 0.0) -> void:
	b("rbox", c, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis.from_scale(size), center), rough)


## Upright cylinder from its base centre.
func cyl(c: Color, base: Vector3, diameter: float, height: float, rough := 0.8) -> void:
	b("cyl", c, Transform3D(Basis.from_scale(Vector3(diameter, height, diameter)), base + Vector3(0, height * 0.5, 0)), rough)


## Cylinder lying with its axis along local x (yaw rotates the axis), centre given.
func cyl_x(c: Color, center: Vector3, diameter: float, length: float, yaw := 0.0, rough := 0.8) -> void:
	b("cyl", c, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), PI * 0.5) * Basis.from_scale(Vector3(diameter, length, diameter)), center), rough)


## Cylinder lying with its axis along local z.
func cyl_z(c: Color, center: Vector3, diameter: float, length: float, yaw := 0.0, rough := 0.8) -> void:
	b("cyl", c, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3(1, 0, 0), PI * 0.5) * Basis.from_scale(Vector3(diameter, length, diameter)), center), rough)


func sph(c: Color, center: Vector3, size: Vector3, rough := 0.8, emis := 0.0) -> void:
	b("sph", c, Transform3D(Basis.from_scale(size), center), rough, emis)


## Flat snow cap (squashed sphere) of the given width/depth sitting on a surface at y.
func snow_cap(center: Vector3, w: float, d: float, h := 0.1) -> void:
	sph(SNOW, center, Vector3(w, h * 2.0, d), 1.0)


static func _vmat(rough: float) -> StandardMaterial3D:
	var k := "v%s" % rough
	if not _vmats.has(k):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = rough
		_vmats[k] = m
	return _vmats[k]


func flush(prefix: String, tag: bool, far := 0.0) -> void:
	for key: String in _batches:
		var d: Dictionary = _batches[key]
		var xf: Array = d["xf"]
		var vcol: bool = float(d["e"]) <= 0.0
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = vcol
		mm.mesh = unit(d["kind"])
		mm.instance_count = xf.size()
		var cols: Array = d["col"]
		for i in xf.size():
			mm.set_instance_transform(i, xf[i])
			if vcol:
				mm.set_instance_color(i, cols[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = prefix + str(d["kind"])
		if tag:
			mmi.set_meta("rockville", true)
		mmi.multimesh = mm
		mmi.material_override = _vmat(d["r"]) if vcol else wb._mat(d["c"], d["r"], d["e"])
		if not vcol or far > 0.0:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if not vcol else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if far > 0.0:
			mmi.visibility_range_end = far
		wb.add_child(mmi)
	_batches.clear()


func collide(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var body: StaticBody3D = wb._collider(center, size)
	body.rotation.y = yaw


# ------------------------------------------------------------ street furniture
func hydrant(p: Vector3, solid := true) -> void:
	cyl(RED, p, 0.36, 0.1)                                  # flange
	cyl(RED, p + Vector3(0, 0.1, 0), 0.26, 0.52)           # barrel
	cyl(STEEL, p + Vector3(0, 0.3, 0), 0.3, 0.05)          # collar
	sph(RED, p + Vector3(0, 0.66, 0), Vector3(0.3, 0.2, 0.3))   # bonnet
	cyl(STEEL, p + Vector3(0, 0.72, 0), 0.08, 0.08)        # operating nut
	cyl_x(RED, p + Vector3(0, 0.4, 0), 0.12, 0.5)          # side nozzles
	cyl_z(RED, p + Vector3(0, 0.4, 0), 0.14, 0.3)          # pumper port
	snow_cap(p + Vector3(0, 0.74, 0), 0.22, 0.22, 0.05)
	if solid:
		collide(p + Vector3(0, 0.4, 0), Vector3(0.45, 0.8, 0.45))


## Curbside collection or rural mailbox. `big`: USPS-style blue collection box on legs.
func mailbox(p: Vector3, yaw := 0.0, big := false, solid := true) -> void:
	var rot := Basis(Vector3.UP, yaw)
	if big:
		for s in [-1.0, 1.0]:
			rbox(STEEL, p + rot * Vector3(s * 0.26, 0.2, 0), Vector3(0.1, 0.4, 0.5), yaw)
		rbox(BLUE, p + rot * Vector3(0, 0.85, 0), Vector3(0.7, 0.9, 0.62), yaw)
		cyl_z(BLUE, p + rot * Vector3(0, 1.3, 0), 0.62, 0.7, yaw + PI * 0.5)
		box(WHITE, p + rot * Vector3(0, 1.0, 0.32), Vector3(0.44, 0.1, 0.02), yaw)    # mail slot plate
		box(DARK, p + rot * Vector3(0, 1.0, 0.335), Vector3(0.36, 0.04, 0.02), yaw)
		rbox(RED, p + rot * Vector3(0, 0.6, 0.32), Vector3(0.3, 0.2, 0.03), yaw)     # drop door
		snow_cap(p + rot * Vector3(0, 1.62, 0), 0.5, 0.5, 0.06)
		if solid:
			collide(p + Vector3(0, 0.75, 0), Vector3(0.8, 1.5, 0.7), yaw)
		return
	rbox(WOOD, p + Vector3(0, 0.55, 0), Vector3(0.1, 1.1, 0.1), yaw)               # post
	rbox(WOOD, p + rot * Vector3(0, 1.0, 0.18), Vector3(0.08, 0.08, 0.36), yaw)    # arm
	rbox(BLUE, p + rot * Vector3(0, 1.2, 0.3), Vector3(0.24, 0.2, 0.5), yaw)       # body
	cyl_z(BLUE, p + rot * Vector3(0, 1.3, 0.3), 0.24, 0.5, yaw)                    # rounded top
	rbox(RED, p + rot * Vector3(0.15, 1.3, 0.2), Vector3(0.02, 0.18, 0.05), yaw)   # flag
	snow_cap(p + rot * Vector3(0, 1.42, 0.3), 0.22, 0.46, 0.04)
	if solid:
		collide(p + Vector3(0, 0.7, 0), Vector3(0.4, 1.4, 0.4))


func newspaper_box(p: Vector3, yaw := 0.0, solid := true) -> void:
	var rot := Basis(Vector3.UP, yaw)
	cyl(STEEL, p, 0.12, 0.55)
	rbox(RED, p + Vector3(0, 0.82, 0), Vector3(0.5, 0.5, 0.42), yaw)
	box(DARK, p + rot * Vector3(0, 0.88, 0.215), Vector3(0.36, 0.22, 0.02), yaw)    # window
	box(STEEL, p + rot * Vector3(0.14, 0.7, 0.215), Vector3(0.1, 0.06, 0.02), yaw)  # coin slot
	snow_cap(p + Vector3(0, 1.08, 0), 0.46, 0.38, 0.05)
	if solid:
		collide(p + Vector3(0, 0.55, 0), Vector3(0.5, 1.1, 0.45), yaw)


func trash_can(p: Vector3, solid := true) -> void:
	cyl(GREEN, p + Vector3(0, 0.04, 0), 0.5, 0.78)
	cyl(STEEL, p, 0.4, 0.06)                                 # base
	cyl(STEEL, p + Vector3(0, 0.78, 0), 0.56, 0.06)          # rim
	sph(STEEL, p + Vector3(0, 0.88, 0), Vector3(0.52, 0.2, 0.52))   # domed lid
	snow_cap(p + Vector3(0, 0.96, 0), 0.4, 0.4, 0.05)
	if solid:
		collide(p + Vector3(0, 0.5, 0), Vector3(0.58, 1.0, 0.58))


func barrel(p: Vector3, color := BLUE, solid := true) -> void:
	cyl(color, p, 0.58, 0.9)
	for h in [0.1, 0.45, 0.8]:
		cyl(STEEL, p + Vector3(0, h, 0), 0.62, 0.05)         # rolled hoops
	cyl(STEEL, p + Vector3(0, 0.89, 0), 0.5, 0.02)
	snow_cap(p + Vector3(0, 0.93, 0), 0.5, 0.5, 0.05)
	if solid:
		collide(p + Vector3(0, 0.45, 0), Vector3(0.62, 0.9, 0.62))


func bollard(p: Vector3, color := YELLOW) -> void:
	cyl(color, p, 0.2, 0.9)
	cyl(DARK, p + Vector3(0, 0.55, 0), 0.21, 0.06)
	sph(color, p + Vector3(0, 0.9, 0), Vector3(0.2, 0.12, 0.2))
	snow_cap(p + Vector3(0, 0.95, 0), 0.16, 0.16, 0.03)
	collide(p + Vector3(0, 0.45, 0), Vector3(0.25, 0.9, 0.25))


## Road sign on a round post: board, rim, snow on the top edge. Labels are added by the caller.
## `board_c` colours the sign face; yaw turns the board about the post.
func sign_post(p: Vector3, yaw: float, board_c: Color, w: float, h: float, solid := true) -> void:
	cyl(STEEL, p, 0.12, 3.0)
	sph(STEEL, p + Vector3(0, 3.0, 0), Vector3(0.16, 0.12, 0.16))
	rbox(board_c, p + Vector3(0, 3.0, 0), Vector3(w, h, 0.14), yaw, 0.6)
	rbox(WHITE, p + Vector3(0, 3.0, 0), Vector3(w + 0.1, h + 0.1, 0.1), yaw, 0.6)     # white rim behind
	snow_cap(p + Vector3(0, 3.0 + h * 0.5 + 0.03, 0), w * 0.9, 0.2, 0.05)
	# hardware: a bolted base plate, two braces behind the board and the bolts through its face
	cyl(STEEL.darkened(0.25), p, 0.34, 0.05)
	cyl(STEEL, p + Vector3(0, 0.05, 0), 0.2, 0.09)
	for k in 4:
		sph(STEEL, p + Vector3(cos(k * PI * 0.5 + 0.8) * 0.13, 0.06, sin(k * PI * 0.5 + 0.8) * 0.13), Vector3(0.05, 0.05, 0.05))
	var turn := Basis(Vector3.UP, yaw)
	for up: float in [-h * 0.28, h * 0.28]:
		rbox(STEEL.darkened(0.3), p + Vector3(0, 3.0 + up, 0) - turn.z * 0.09, Vector3(w * 0.82, 0.07, 0.04), yaw, 0.6)
	for bx: float in [-w * 0.42, w * 0.42]:
		for by: float in [-h * 0.34, h * 0.34]:
			sph(STEEL, p + Vector3(0, 3.0 + by, 0) + turn * Vector3(bx, 0, 0.075), Vector3(0.05, 0.05, 0.03))
	if solid:
		collide(p + Vector3(0, 1.4, 0), Vector3(0.2, 2.8, 0.2))


func flagpole(p: Vector3, solid := true) -> void:
	cyl(CONC, p, 0.7, 0.25)                                  # base
	cyl(Color(0.82, 0.82, 0.85), p + Vector3(0, 0.25, 0), 0.16, 8.8, 0.35)
	cyl(GOLD, p + Vector3(0, 3.0, 0), 0.2, 0.08, 0.4)
	sph(GOLD, p + Vector3(0, 9.15, 0), Vector3(0.28, 0.28, 0.28), 0.3)
	# flag: red field, white stripes, blue canton; slightly waving
	var f := p + Vector3(0.95, 8.1, 0)
	var rot := Basis(Vector3.UP, 0.12)
	b("box", RED, Transform3D(rot * Basis.from_scale(Vector3(1.7, 1.0, 0.04)), f))
	for k in 2:
		b("box", WHITE, Transform3D(rot * Basis.from_scale(Vector3(1.7, 0.12, 0.05)), f + rot * Vector3(0, -0.22 + k * 0.3, 0)))
	b("box", BLUE, Transform3D(rot * Basis.from_scale(Vector3(0.7, 0.5, 0.05)), f + rot * Vector3(-0.5, 0.25, 0)))
	snow_cap(p + Vector3(0, 0.3, 0), 0.5, 0.5, 0.05)
	if solid:
		collide(p + Vector3(0, 4.5, 0), Vector3(0.25, 9.0, 0.25))


## Town stone / monument: stepped granite with a plaque face on local +x. Label added by the caller.
func monument(p: Vector3, solid := true) -> void:
	var stone := Color(0.45, 0.45, 0.48)
	rbox(stone.darkened(0.15), p + Vector3(0, 0.2, 0), Vector3(0.95, 0.4, 2.5), 0.0, 0.95)
	rbox(stone, p + Vector3(0, 0.85, 0), Vector3(0.7, 0.9, 2.2), 0.0, 0.95)
	sph(stone, p + Vector3(0, 1.3, 0), Vector3(0.7, 0.4, 2.2), 0.95)
	snow_cap(p + Vector3(0, 1.45, 0), 0.55, 1.9, 0.08)
	if solid:
		collide(p + Vector3(0, 0.7, 0), Vector3(0.95, 1.4, 2.5))


func sandwich_board(p: Vector3, yaw: float, solid := true) -> void:
	var rot := Basis(Vector3.UP, yaw)
	for s in [-1.0, 1.0]:
		b("rbox", DARK, Transform3D(rot * Basis(Vector3.RIGHT, s * 0.22) * Basis.from_scale(Vector3(0.7, 0.95, 0.05)), p + rot * Vector3(0, 0.47, s * 0.12)), 0.7)
		for k in 3:   # chalk lines
			b("box", WHITE, Transform3D(rot * Basis(Vector3.RIGHT, s * 0.22) * Basis.from_scale(Vector3(0.5 - k * 0.08, 0.04, 0.02)), p + rot * Vector3(0, 0.7 - k * 0.14, s * 0.115 + s * 0.02)), 0.9)
	if solid:
		collide(p + Vector3(0, 0.5, 0), Vector3(0.8, 1.0, 0.5), yaw)


# ------------------------------------------------------------ farm
## Round bale lying with its axis along local x. p is the bale centre (y = radius).
func hay_round(p: Vector3, yaw := 0.0, snow := true) -> void:
	cyl_x(STRAW, p, 1.4, 1.5, yaw, 1.0)
	cyl_x(STRAW_D, p, 1.1, 1.56, yaw, 1.0)                    # inner spiral face shows at the ends
	var rot := Basis(Vector3.UP, yaw)
	for s in [-1.0, 1.0]:
		cyl_x(TWINE, p + rot * Vector3(s * 0.38, 0, 0), 1.43, 0.05, yaw, 1.0)
	if snow:
		snow_cap(p + Vector3(0, 0.66, 0), 1.2, 1.2, 0.1)


## Rectangular straw bale (long axis local x), with two twine bands.
func hay_square(p: Vector3, yaw := 0.0, snow := true) -> void:
	var rot := Basis(Vector3.UP, yaw)
	rbox(STRAW, p, Vector3(1.3, 0.8, 0.9), yaw, 1.0)
	for s in [-1.0, 1.0]:
		rbox(TWINE, p + rot * Vector3(s * 0.34, 0, 0), Vector3(0.05, 0.82, 0.92), yaw, 1.0)
	if snow:
		snow_cap(p + Vector3(0, 0.4, 0), 1.2, 0.8, 0.07)


## Wooden rail fence, visual only: round posts with snow caps, two round rails, snow along the top rail.
func fence(a: Vector2, c: Vector2, spacing := 3.0) -> void:
	var len := a.distance_to(c)
	var n := maxi(1, int(round(len / spacing)))
	for i in n + 1:
		var q := a.lerp(c, float(i) / float(n))
		cyl(WOOD, Vector3(q.x, 0, q.y), 0.16, 1.25)
		sph(SNOW, Vector3(q.x, 1.27, q.y), Vector3(0.22, 0.12, 0.22), 1.0)
	var mid := (a + c) * 0.5
	var along_x := absf(c.x - a.x) > absf(c.y - a.y)
	for h in [0.55, 1.0]:
		var ctr := Vector3(mid.x, h, mid.y)
		if along_x:
			cyl_x(WOOD.lightened(0.1), ctr, 0.09, len)
		else:
			cyl_z(WOOD.lightened(0.1), ctr, 0.09, len)
	var topc := Vector3(mid.x, 1.05, mid.y)
	b("box", SNOW, Transform3D(Basis.from_scale(Vector3(len, 0.04, 0.12) if along_x else Vector3(0.12, 0.04, len)), topc), 1.0)


func log_pile(p: Vector3, yaw := 0.0, solid := true) -> void:
	var rot := Basis(Vector3.UP, yaw)
	rbox(WOOD.darkened(0.4), p + rot * Vector3(0, 0.05, 0), Vector3(1.2, 0.1, 2.8), yaw)   # pallet
	var row := 0
	for cnt: int in [4, 3, 2]:
		for i in cnt:
			var lx: float = (float(i) - float(cnt - 1) * 0.5) * 0.27
			var col := WOOD if (i + row) % 2 == 0 else WOOD.darkened(0.18)
			cyl_z(col, p + rot * Vector3(lx, 0.23 + row * 0.23, 0), 0.25, 2.8, yaw, 0.95)
		row += 1
	snow_cap(p + rot * Vector3(0, 0.78, 0), 0.55, 2.4, 0.06)
	if solid:
		collide(p + Vector3(0, 0.5, 0), Vector3(1.2, 1.0, 3.0) if absf(sin(yaw)) < 0.5 else Vector3(3.0, 1.0, 1.2))


func propane_cage(p: Vector3, solid := true) -> void:
	box(STEEL, p + Vector3(0, 0.04, 0), Vector3(1.0, 0.08, 1.0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl(STEEL, p + Vector3(sx * 0.46, 0, sz * 0.46), 0.05, 1.3)
			cyl(WHITE, p + Vector3(sx * 0.22, 0.08, sz * 0.22), 0.34, 0.8)
			sph(WHITE, p + Vector3(sx * 0.22, 0.88, sz * 0.22), Vector3(0.34, 0.2, 0.34))
			cyl(STEEL, p + Vector3(sx * 0.22, 0.95, sz * 0.22), 0.06, 0.1)
	box(STEEL, p + Vector3(0, 1.3, 0), Vector3(1.0, 0.04, 1.0))
	snow_cap(p + Vector3(0, 1.36, 0), 0.9, 0.9, 0.05)
	if solid:
		collide(p + Vector3(0, 0.65, 0), Vector3(1.0, 1.3, 1.0))


func gas_pump(p: Vector3, yaw := 0.0) -> void:
	var rot := Basis(Vector3.UP, yaw)
	rbox(WHITE, p + Vector3(0, 0.75, 0), Vector3(0.62, 1.2, 0.42), yaw, 0.5)
	rbox(RED, p + Vector3(0, 1.45, 0), Vector3(0.66, 0.26, 0.46), yaw, 0.5)
	for s in [-1.0, 1.0]:
		box(DARK, p + rot * Vector3(0, 1.1, s * 0.215), Vector3(0.4, 0.22, 0.02), yaw, 0.4)       # display
		box(STEEL, p + rot * Vector3(0.22, 0.75, s * 0.215), Vector3(0.12, 0.32, 0.03), yaw)    # holster
		cyl_x(DARK, p + rot * Vector3(0.0, 0.5, s * 0.25), 0.05, 0.5, yaw)     # hose
	sph(Color(1.0, 0.85, 0.5), p + Vector3(0, 1.62, 0), Vector3(0.18, 0.1, 0.18), 0.4, 1.5)


func truck_scale(p: Vector3, yaw := 0.0) -> void:
	# flush steel deck with yellow edge strips, a small scale house beside it. Deck collider is low.
	var rot := Basis(Vector3.UP, yaw)
	rbox(STEEL, p + Vector3(0, 0.1, 0), Vector3(3.2, 0.2, 6.4), yaw, 0.6)
	for s in [-1.0, 1.0]:
		box(YELLOW, p + rot * Vector3(s * 1.52, 0.21, 0), Vector3(0.12, 0.02, 6.2), yaw)
		box(YELLOW, p + rot * Vector3(0, 0.21, s * 3.12), Vector3(3.0, 0.02, 0.12), yaw)
	for k in 5:
		box(DARK, p + rot * Vector3(0, 0.215, -2.4 + k * 1.2), Vector3(2.6, 0.01, 0.06), yaw)  # plate seams
	collide(p + Vector3(0, 0.15, 0), Vector3(3.2, 0.3, 6.4) if absf(sin(yaw)) < 0.5 else Vector3(6.4, 0.3, 3.2))


func scale_house(p: Vector3, yaw := 0.0) -> void:
	var rot := Basis(Vector3.UP, yaw)
	rbox(Color(0.55, 0.5, 0.42), p + Vector3(0, 1.1, 0), Vector3(1.8, 2.2, 1.8), yaw)
	rbox(Color(0.28, 0.26, 0.28), p + Vector3(0, 2.3, 0), Vector3(2.2, 0.2, 2.2), yaw)
	snow_cap(p + Vector3(0, 2.45, 0), 2.0, 2.0, 0.08)
	box(Color(1.0, 0.85, 0.5), p + rot * Vector3(0, 1.4, 0.91), Vector3(1.0, 0.6, 0.03), yaw, 0.3, 1.0)
	box(Color(0.3, 0.2, 0.15), p + rot * Vector3(0.6, 0.85, 0.91), Vector3(0.4, 1.4, 0.03), yaw)
	collide(p + Vector3(0, 1.1, 0), Vector3(1.8, 2.2, 1.8) if absf(sin(yaw)) < 0.5 else Vector3(1.8, 2.2, 1.8))


# ------------------------------------------------------------ vehicles
const PARKED_STYLES := ["buick", "pickup", "sedan", "wagon", "cutlass", "sedan"]


## A real (non-driving) VehicleBuilder car with a car-sized collider. yaw 0 parks it along x; PI/2 along z.
## Roof snow, plates and wheels come from VehicleBuilder. Returns the car node.
static func parked_car(wb_: Node3D, p: Vector3, yaw: float, color: Color, style: String, jitter := 0.0, nm := "ParkedCar") -> Node3D:
	var car: Node3D = VehicleBuilder.build(style, color, false, false)
	car.name = nm
	wb_.add_child(car)
	car.position = p
	car.rotation.y = PI / 2.0 + yaw + jitter       # VehicleBuilder faces -Z
	var sz := Vector3(4.7, 1.5, 1.95)
	if absf(sin(yaw)) > 0.5:
		sz = Vector3(sz.z, sz.y, sz.x)
	var body: StaticBody3D = wb_._collider(p + Vector3(0, 0.75, 0), sz)
	preload("res://scripts/world/scenery_cars.gd").tag(car, "car", style, color, body)
	return car


## Pickup with a slatted grain box on the bed. Faces -Z like every VehicleBuilder car.
static func grain_truck(color: Color) -> Node3D:
	var t: Node3D = VehicleBuilder.build("pickup", color, false)
	var wood := VehicleBuilder._mc("grainwood", Color(0.5, 0.36, 0.2), 0.8)
	var slat := VehicleBuilder._mc("grainslat", Color(0.36, 0.25, 0.14), 0.85)
	var snow := VehicleBuilder._mc("snow", SNOW, 0.95)
	var steel := VehicleBuilder._mc("grainsteel", Color(0.35, 0.37, 0.42), 0.5, 0.4)
	VehicleBuilder._add(t, 0, 1.38, 1.72, VehicleBuilder._rbox(1.82, 0.8, 1.4, 0.05), wood)
	for sx in [-1, 1]:
		VehicleBuilder._add(t, sx * 0.93, 1.38, 1.72, VehicleBuilder._box(0.04, 0.12, 1.42), slat)
		VehicleBuilder._add(t, sx * 0.93, 1.62, 1.72, VehicleBuilder._box(0.04, 0.1, 1.42), slat)
		VehicleBuilder._add(t, sx * 0.93, 1.16, 1.72, VehicleBuilder._box(0.04, 0.1, 1.42), slat)
	for z in [1.1, 2.34]:
		VehicleBuilder._add(t, 0, 1.4, z, VehicleBuilder._box(1.88, 0.84, 0.05), slat)
	VehicleBuilder._add(t, 0, 1.8, 1.72, VehicleBuilder._box(1.7, 0.06, 1.2), snow)
	VehicleBuilder._add(t, 0.0, 1.75, 2.46, VehicleBuilder._cyl(0.05, 0.9, 8), steel, Vector3(PI / 2.0, 0, 0))   # unloading auger
	VehicleBuilder._add(t, 0.0, 1.0, 2.5, VehicleBuilder._box(1.0, 0.1, 0.1), steel)   # rear bumper bar
	return t


## Small tractor (faces -Z): big rear tyres, hood, glass cab with roof, exhaust stack, lamps, snow on top.
static func tractor(color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Tractor"
	var body := VehicleBuilder._mc("tractorbody" + color.to_html(), color, 0.45, 0.2)
	var dark := VehicleBuilder._mc("dark", Color(0.03, 0.03, 0.035), 0.8)
	var rubber := VehicleBuilder._mc("rubber", Color(0.05, 0.05, 0.05), 0.9)
	var glass := VehicleBuilder._mc("glass", Color(0.1, 0.14, 0.2, 0.5), 0.1, 0.0, 0.0, true)
	var steel := VehicleBuilder._mc("grainsteel", Color(0.35, 0.37, 0.42), 0.5, 0.4)
	var hub := VehicleBuilder._mc("tractorhub", Color(0.85, 0.7, 0.15), 0.5)
	var snow := VehicleBuilder._mc("snow", SNOW, 0.95)
	var lens := VehicleBuilder._mc("headlens", Color(1.0, 0.95, 0.7), 0.15, 0.0, 0.6)
	var A := VehicleBuilder._add
	A.call(root, 0, 0.95, 0.2, VehicleBuilder._rbox(0.8, 0.45, 3.0, 0.1), dark)                 # chassis
	A.call(root, 0, 1.45, -1.05, VehicleBuilder._rbox(1.0, 0.85, 1.6, 0.18), body)              # hood
	A.call(root, 0, 1.92, -1.05, VehicleBuilder._box(0.9, 0.06, 1.4), snow)
	A.call(root, 0, 1.38, -1.88, VehicleBuilder._box(0.8, 0.6, 0.06), dark)                     # grille
	for sx in [-1, 1]:
		A.call(root, sx * 0.34, 1.62, -1.93, VehicleBuilder._cyl(0.1, 0.06, 10), lens, Vector3(PI / 2.0, 0, 0))
	A.call(root, 0.34, 2.35, -1.3, VehicleBuilder._cyl(0.06, 0.9, 8), steel)                    # exhaust
	A.call(root, 0.34, 2.82, -1.3, VehicleBuilder._cyl(0.08, 0.05, 8), dark)
	A.call(root, 0.0, 0.7, -1.95, VehicleBuilder._rbox(1.0, 0.2, 0.2, 0.06), steel)             # front weight
	# cab: glass walls, four corner posts, roof with snow
	A.call(root, 0, 2.05, 0.85, VehicleBuilder._box(1.3, 1.1, 1.3), glass)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			A.call(root, sx * 0.66, 2.05, 0.85 + sz * 0.66, VehicleBuilder._box(0.07, 1.2, 0.07), body)
	A.call(root, 0, 2.72, 0.85, VehicleBuilder._rbox(1.6, 0.1, 1.6, 0.04), body)
	A.call(root, 0, 2.8, 0.85, VehicleBuilder._box(1.4, 0.05, 1.4), snow)
	A.call(root, 0, 1.4, 0.85, VehicleBuilder._box(1.2, 0.1, 1.2), dark)                        # cab floor
	A.call(root, 0, 1.7, 1.05, VehicleBuilder._rbox(0.5, 0.5, 0.3, 0.08), dark)                 # seat
	# rear wheels with mudguards, front wheels
	for sx in [-1, 1]:
		var rw := Node3D.new()
		rw.position = Vector3(sx * 1.02, 0.85, 0.9)
		root.add_child(rw)
		A.call(rw, 0, 0, 0, ShapeKit.tyre(0.85, 0.5), rubber, Vector3(0, 0, PI / 2.0))
		A.call(rw, sx * 0.2, 0, 0, VehicleBuilder._cyl(0.45, 0.14, 14), hub, Vector3(0, 0, PI / 2.0))
		A.call(rw, sx * 0.28, 0, 0, VehicleBuilder._cyl(0.1, 0.1, 8), steel, Vector3(0, 0, PI / 2.0))
		A.call(root, sx * 1.02, 1.82, 0.9, VehicleBuilder._rbox(0.62, 0.08, 1.8, 0.03), body)
		A.call(root, sx * 1.02, 1.88, 0.9, VehicleBuilder._box(0.5, 0.04, 1.6), snow)
		var fw := Node3D.new()
		fw.position = Vector3(sx * 0.82, 0.5, -1.4)
		root.add_child(fw)
		A.call(fw, 0, 0, 0, ShapeKit.tyre(0.5, 0.3), rubber, Vector3(0, 0, PI / 2.0))
		A.call(fw, sx * 0.12, 0, 0, VehicleBuilder._cyl(0.24, 0.1, 12), hub, Vector3(0, 0, PI / 2.0))
	return root


func batch_count() -> int:
	return _batches.size()
