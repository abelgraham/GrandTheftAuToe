class_name SupercarKit
extends RefCounted
## Fictional supercars for VehicleBuilder: "gt" (STRATA Corsa, low mid-engine wedge) and "muscle"
## (BRAWLER Stallion, long-hood fastback). Faces -Z like every VehicleBuilder car.
## Lamp meshes are named HeadLamp / TailLamp / ReverseLamp / IndicatorLamp and each car owns its
## lamp materials (not the shared cache) so vehicle.gd can switch them per car.
## Wheels: front wheels sit in a "SteerPivot" (yaw), every tyre is a "Wheel" (spin about X).

const PAINTS := {
	"gt": [Color(1.0, 0.36, 0.02), Color(0.78, 0.02, 0.1), Color(0.0, 0.62, 0.95), Color(0.65, 0.95, 0.05), Color(0.62, 0.1, 0.9)],
	"muscle": [Color(0.95, 0.75, 0.02), Color(0.05, 0.3, 0.85), Color(0.85, 0.12, 0.05), Color(0.1, 0.6, 0.25)],
}
const PLATES := {"gt": "STRATA 1", "muscle": "BRAWLER"}


static func paint_for(style: String, i: int) -> Color:
	var l: Array = PAINTS.get(style, PAINTS["gt"])
	return l[absi(i) % l.size()]


static func is_super(style: String) -> bool:
	return style == "gt" or style == "muscle"


## Clear-coated metallic paint (shared per colour). Compatibility renderer ignores the clearcoat
## term, so the look comes from the low roughness + metallic base.
static func body_paint(c: Color) -> StandardMaterial3D:
	var m := TextureKit.tex("car_paint", c.lightened(0.08), 2.0, 0.22, 0.3)
	if not m.clearcoat_enabled:
		m.clearcoat_enabled = true
		m.clearcoat = 1.0
		m.clearcoat_roughness = 0.08
	return m


static func _lamp(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func _lampmesh(root: Node3D, nm: String, x: float, y: float, z: float, mesh: Mesh, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := VehicleBuilder._add(root, x, y, z, mesh, mat, rot)
	mi.name = "%s%d" % [nm, root.get_child_count()]   # unique: duplicate sibling names become unreadable "@..." names
	return mi


## One mesh: spokes + outer lip + centre cap. Axle along +X, outward face at x = 0.
static func spokes(radius: float, n: int, key: String) -> ArrayMesh:
	var k := "spk%s%.2f%d" % [key, radius, n]
	if CarKit._cache.has(k):
		return CarKit._cache[k]
	var st := SurfaceTool.new()
	var rot := Basis(Vector3(0, 0, 1), PI / 2.0)
	var tor := TorusMesh.new()
	tor.inner_radius = radius * 0.9
	tor.outer_radius = radius
	tor.rings = 20
	tor.ring_segments = 5
	st.append_from(tor, 0, Transform3D(rot, Vector3.ZERO))
	var sp := BoxMesh.new()
	sp.size = Vector3(0.025, radius * 0.9, 0.045)
	for i in n:
		var a := TAU * i / n
		st.append_from(sp, 0, Transform3D(Basis(Vector3(1, 0, 0), a), Vector3(0, cos(a) * radius * 0.45, sin(a) * radius * 0.45)))
	var cap := CylinderMesh.new()
	cap.top_radius = radius * 0.2
	cap.bottom_radius = radius * 0.2
	cap.height = 0.04
	cap.radial_segments = 8
	cap.rings = 1
	st.append_from(cap, 0, Transform3D(rot, Vector3(0.0, 0, 0)))
	CarKit._cache[k] = st.commit()
	return CarKit._cache[k]


static func _wheel(root: Node3D, m: Dictionary, sx: int, sz: float, front: bool, w: float, spoke_n: int, rim: Material, caliper: Material, wx := 0.86, lod := false) -> void:
	var host := Node3D.new()
	host.name = ("SteerPivot" if front else "RearPivot") + ("L" if sx < 0 else "R")
	host.position = Vector3(sx * wx, 0.34, sz)
	root.add_child(host)
	var wh := Node3D.new()
	wh.name = "Wheel"
	host.add_child(wh)
	var ax := Vector3(0, 0, PI / 2.0)
	VehicleBuilder._add(wh, 0, 0, 0, ShapeKit.tyre(0.335, w), m["rubber"], ax)
	VehicleBuilder._add(wh, 0, 0, 0, VehicleBuilder._cyl(0.34, w - 0.06, 18), ShapeKit.tmat("tyre", Color(0.1, 0.1, 0.11), ShapeKit.tread(), Vector3(6, 1, 1), 0.92), ax)
	VehicleBuilder._add(wh, sx * 0.0, 0, 0, VehicleBuilder._cyl(0.245, w * 0.55, 16), m["dark"], ax)  # dished barrel
	VehicleBuilder._add(wh, sx * (w * 0.5 - 0.035), 0, 0, spokes(0.258, spoke_n, "s%d" % spoke_n), rim, Vector3(0, 0 if sx > 0 else PI, 0))
	if lod:
		return
	# brake disc, visible between the spokes
	VehicleBuilder._add(wh, sx * (w * 0.5 - 0.1), 0, 0, VehicleBuilder._cyl(0.19, 0.022, 16), m["disc"], ax)
	# the caliper rides on the pivot, so it does not spin with the wheel
	VehicleBuilder._add(host, sx * (w * 0.5 - 0.1), 0.09, 0.15 if front else -0.15, VehicleBuilder._box(0.06, 0.12, 0.2), caliper)


static func _mats(m: Dictionary, color: Color, style: String) -> void:
	m["body"] = body_paint(color)
	m["carbon"] = VehicleBuilder._mc("carbon", Color(0.04, 0.04, 0.045), 0.35, 0.5)
	m["disc"] = VehicleBuilder._mc("brakedisc", Color(0.55, 0.55, 0.6), 0.35, 0.8)
	m["caliper_gt"] = VehicleBuilder._mc("caliper_y", Color(1.0, 0.82, 0.05), 0.35, 0.3)
	m["caliper_mu"] = VehicleBuilder._mc("caliper_r", Color(0.85, 0.05, 0.05), 0.35, 0.3)
	m["alloy"] = VehicleBuilder._mc("alloy", Color(0.62, 0.63, 0.68), 0.3, 0.45)
	m["head"] = _lamp(Color(0.85, 0.93, 1.0), 0.15)
	m["tailm"] = _lamp(Color(0.9, 0.03, 0.03), 0.7)
	m["revm"] = _lamp(Color(0.95, 0.95, 1.0), 0.05)
	m["indm"] = _lamp(Color(1.0, 0.5, 0.05), 0.1)


## Entry point from VehicleBuilder.build. `interior` adds the cabin fittings.
static func build(root: Node3D, m: Dictionary, style: String, color: Color, interior: bool) -> void:
	_mats(m, color, style)
	var spec := CarBody.spec(style)
	m["spec"] = spec
	m["ribbons"] = []
	if style == "gt":
		_gt(root, m, interior)
	else:
		_muscle(root, m, interior)
	CarBody.body(root, spec, m["body"], m["dark"], m["ribbons"], "body%s%s%s" % [style, color.to_html(), interior])
	var pl := CharacterBuilder.label(root, PLATES[style], Vector3(0, 0.56 if style == "gt" else 0.6, 2.315 if style == "gt" else 2.36), 0.1, Color(0.1, 0.1, 0.3))
	pl.outline_size = 0
	var pf := CharacterBuilder.label(root, PLATES[style], Vector3(0, 0.3 if style == "gt" else 0.47, -2.345 if style == "gt" else -2.475), 0.1, Color(0.1, 0.1, 0.3))
	pf.outline_size = 0
	pf.rotation.y = PI


static func _gt(root: Node3D, m: Dictionary, interior: bool) -> void:
	var A := VehicleBuilder
	var body: Material = m["body"]
	var carbon: Material = m["carbon"]
	var dark: Material = m["dark"]
	var chrome: Material = m["chrome"]
	m["roofmat"] = carbon
	m["pillar"] = carbon
	# --- the wedge itself is lofted by CarBody; these are the carbon rockers
	A._add(root, 0, 0.24, 0, A._box(1.3, 0.05, 3.4), carbon)
	CarKit.greenhouse(root, m, {"belt": 0.76, "roof": 1.34, "hb": 0.84, "hr": 0.56, "fz0": -0.6, "fz1": 0.0, "rz1": 0.9, "rz0": 1.5})
	A._side(m, -0.9, 0.9, 0.27, 0.4, carbon, 0.008)
	# --- intakes, splitter, diffuser
	A._add(root, 0, 0.2, -2.12, A._box(1.9, 0.03, 0.4), carbon)                      # front splitter
	A._add(root, 0, 0.36, -2.27, A._box(1.1, 0.12, 0.04), dark)                      # lower intake
	A._top(m, -1.45, -0.85, -0.26, 0.26, carbon, 0.012)                                 # bonnet vent
	for sx in [-1, 1]:
		A._side(m, 0.45, 0.93, 0.43, 0.6, dark, 0.012, [sx])             # side intakes feeding the engine
		A._side(m, 0.3, 0.95, 0.61, 0.64, carbon, 0.016, [sx])
		A._add(root, sx * 0.7, 0.4, -2.26, A._box(0.36, 0.14, 0.04), dark)            # front brake ducts
		if interior:   # close-inspection detail; the ambient LOD (interior=false) drops it
			A._top(m, 1.55, 1.95, sx * 0.14, sx * 0.55, carbon, 0.012)                 # engine louvres
			A._side(m, -0.21, -0.19, 0.34, 0.72, dark, 0.012, [sx])                    # door seam
			A._add(root, sx * (A._sx(m, 0.3, 0.64) + 0.01), 0.64, 0.3, A._box(0.02, 0.03, 0.16), chrome)     # handle
		A._add(root, sx * 0.97, 0.9, -0.45, A._rbox(0.13, 0.08, 0.17, 0.035), body)  # mirror
		if interior:
			A._add(root, sx * 0.97, 0.9, -0.362, A._box(0.1, 0.055, 0.008), chrome)  # mirror glass
		A._add(root, sx * 0.88, 0.84, -0.45, A._box(0.14, 0.04, 0.05), carbon)
	A._add(root, 0, 0.3, 2.12, A._box(1.5, 0.16, 0.5), carbon, Vector3(0.0, 0, 0))   # diffuser
	for i in range(-2, 3):
		if not interior:
			break
		A._add(root, i * 0.3, 0.26, 2.3, A._box(0.02, 0.16, 0.3), dark)               # diffuser fins
	for sx in [-1, 1]:
		for k in 2:
			A._add(root, sx * (0.22 + 0.2 * k), 0.42, 2.27, A._cyl(0.06, 0.16, 10), chrome, Vector3(PI / 2.0, 0, 0))  # quad exhausts
	# --- rear wing: two struts, blade, end plates
	for sx in [-1, 1]:
		A._add(root, sx * 0.5, 0.95, 2.0, A._box(0.05, 0.36, 0.12), carbon)
		A._add(root, sx * 0.82, 1.08, 2.05, A._box(0.025, 0.11, 0.34), carbon)
	var wing := A._add(root, 0, 1.13, 2.05, A._box(1.64, 0.03, 0.3), carbon, Vector3(0.1, 0, 0))
	wing.name = "Spoiler"
	# --- lamps (per-car materials; vehicle.gd switches them)
	for sx in [-1, 1]:
		A._add(root, sx * 0.58, 0.595, -2.17, A._rbox(0.46, 0.08, 0.12, 0.035), dark, Vector3(0, sx * 0.1, 0))
		_lampmesh(root, "HeadLamp", sx * 0.58, 0.595, -2.23, A._box(0.4, 0.05, 0.04), m["head"], Vector3(0, sx * 0.1, 0))
		_lampmesh(root, "HeadLamp", sx * 0.86, 0.5, -2.1, A._box(0.1, 0.05, 0.04), m["head"], Vector3(0, sx * 0.7, 0))  # DRL wrap
		_lampmesh(root, "IndicatorLamp", sx * 0.4, 0.5, -2.31, A._box(0.2, 0.03, 0.02), m["indm"])
		_lampmesh(root, "TailLamp", sx * 0.55, 0.7, 2.28, A._box(0.7, 0.06, 0.05), m["tailm"])
		_lampmesh(root, "ReverseLamp", sx * 0.2, 0.5, 2.3, A._box(0.1, 0.04, 0.02), m["revm"])
	_lampmesh(root, "TailLamp", 0, 0.74, 2.285, A._box(0.4, 0.03, 0.03), m["tailm"])
	# --- wheels: front 0.27 wide, rear 0.34
	for sx in [-1, 1]:
		for sz in [-1.38, 1.38]:
			var front: bool = sz < 0.0
			_wheel(root, m, sx, sz, front, 0.27 if front else 0.34, 10, m["alloy"], m["caliper_gt"], 0.86 if front else 0.88, not interior)
	if interior:
		_gt_interior(root, m)


static func _gt_interior(root: Node3D, m: Dictionary) -> void:
	var A := VehicleBuilder
	var seat := ShapeKit.tmat("seatgt", Color(0.12, 0.12, 0.13), ShapeKit.weave(), Vector3(6, 6, 6), 0.8)
	var trim := VehicleBuilder._mc("gtred", Color(0.7, 0.05, 0.05), 0.5)
	for sx in [-0.42, 0.42]:
		A._add(root, sx, 0.33, 0.42, A._box(0.46, 0.1, 0.55), seat)
		A._add(root, sx, 0.58, 0.72, A._box(0.46, 0.5, 0.1), seat, Vector3(0.22, 0, 0))
		A._add(root, sx, 0.9, 0.78, A._box(0.2, 0.14, 0.07), trim)
	A._add(root, 0, 0.27, 0.3, A._box(1.6, 0.04, 2.0), A._mc("floor", Color(0.08, 0.08, 0.09), 0.95))
	A._add(root, 0, 0.72, -0.5, A._box(1.7, 0.16, 0.5), A._mc("dashgt", Color(0.07, 0.07, 0.08), 0.6))
	A._add(root, 0, 0.45, 0.2, A._box(0.2, 0.14, 1.0), A._mc("dashgt", Color(0.07, 0.07, 0.08), 0.6))  # tunnel
	A._add(root, -0.42, 0.88, -0.44, A._box(0.34, 0.1, 0.04), A._mc("gauges", Color(0.9, 0.7, 0.3), 0.4, 0.0, 0.5))
	A._add(root, 0, 1.22, -0.18, A._box(0.2, 0.05, 0.04), A._mc("dashgt", Color(0.07, 0.07, 0.08), 0.6))   # mirror
	# bolsters, stitching, door cards, shifter, pedals, vents and lit needles, baked per material
	var bag := {}
	var dk := VehicleBuilder._mc("dashgt", Color(0.07, 0.07, 0.08), 0.6)
	var alu := VehicleBuilder._mc("intchrome", Color(0.7, 0.7, 0.74), 0.25, 0.8)
	var needle := VehicleBuilder._mc("needle", Color(1.0, 0.15, 0.05), 0.4, 0.0, 1.6)
	for sx in [-0.42, 0.42]:
		for e in [-1, 1]:
			A._part(bag, seat, Vector3(0.08, 0.15, 0.55), Vector3(sx + e * 0.22, 0.36, 0.42))
			A._part(bag, seat, Vector3(0.08, 0.46, 0.16), Vector3(sx + e * 0.22, 0.58, 0.69), Vector3(0.22, 0, 0))
			A._part(bag, trim, Vector3(0.014, 0.44, 0.012), Vector3(sx + e * 0.08, 0.59, 0.779), Vector3(0.22, 0, 0))
	for sx in [-1, 1]:
		A._part(bag, dk, Vector3(0.04, 0.3, 1.2), Vector3(sx * 0.77, 0.55, 0.15))  # door cards
		A._part(bag, trim, Vector3(0.07, 0.05, 0.5), Vector3(sx * 0.73, 0.6, 0.15))
	A._rod(bag, alu, 0.016, 0.16, Vector3(0, 0.59, 0.0), Vector3(-0.25, 0, 0))  # shifter
	A._part(bag, trim, Vector3(0.055, 0.05, 0.055), Vector3(0, 0.68, -0.022))
	for x in [-0.5, -0.36]:
		A._part(bag, alu, Vector3(0.07, 0.1, 0.02), Vector3(x, 0.36, -0.5), Vector3(-0.5, 0, 0))
	for x in [-0.7, -0.22, 0.22, 0.7]:
		A._rod(bag, alu, 0.033, 0.02, Vector3(x, 0.74, -0.245), Vector3(PI / 2.0, 0, 0))  # round vents
	for x in [-0.5, -0.34]:
		A._part(bag, needle, Vector3(0.008, 0.045, 0.006), Vector3(x, 0.885, -0.407), Vector3(0, 0, -0.7 if x < -0.42 else 0.5))
	A._part(bag, dk, Vector3(0.36, 0.1, 0.08), Vector3(-0.42, 0.84, -0.49))  # binnacle under the gauges
	A._bake(root, bag, "gt")
	var radio := A._add(root, 0.0, 0.8, -0.24, A._box(0.3, 0.07, 0.03), A._mc("radiogt", Color(0.2, 0.9, 0.5), 0.3))
	radio.name = "RadioDisplay"
	var lab := CharacterBuilder.label(root, "101.7", Vector3(0.0, 0.8, -0.222), 0.08, Color(0, 0.15, 0.05))
	lab.outline_size = 0
	lab.name = "RadioLabel"
	var pivot := Node3D.new()
	pivot.name = "SteeringWheel"
	pivot.position = Vector3(-0.42, 0.9, -0.2)
	pivot.rotation.x = -0.5
	root.add_child(pivot)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.11
	rim.outer_radius = 0.15
	CharacterBuilder.mesh(pivot, rim, Vector3.ZERO, A._m(Color(0.05, 0.05, 0.05), 0.55), Vector3(PI / 2.0, 0, 0))
	CharacterBuilder.mesh(pivot, CharacterBuilder.box(Vector3(0.24, 0.03, 0.03)), Vector3.ZERO, A._m(Color(0.5, 0.5, 0.55), 0.4))
	CharacterBuilder.mesh(pivot, CharacterBuilder.box(Vector3(0.04, 0.04, 0.04)), Vector3(0, 0.13, 0), A._m(Color(0.95, 0.8, 0.1), 0.4))


static func _muscle(root: Node3D, m: Dictionary, interior: bool) -> void:
	var A := VehicleBuilder
	var body: Material = m["body"]
	var dark: Material = m["dark"]
	var chrome: Material = m["chrome"]
	var stripe := A._mc("muscle_stripe", Color(0.04, 0.04, 0.05), 0.35, 0.2)
	A._base(root, m, "cutlass")
	CarKit.greenhouse(root, m, {"belt": 0.93, "roof": 1.46, "hr": 0.66,"hb": 0.84, "fz0": -0.62, "fz1": 0.0, "rz1": 1.1, "rz0": 2.0, "snow": [0.1, 1.0]})
	A._add(root, 0, 1.005, -1.35, A._rbox(0.46, 0.08, 0.7, 0.035), body)                     # hood scoop
	for sx in [-1, 1]:
		A._top(m, -2.25, -0.68, sx * 0.11, sx * 0.27, stripe, 0.016)                        # racing stripes
		A._add(root, sx * 0.91, 0.31, 0.05, A._cyl(0.035, 1.3, 8), chrome, Vector3(PI / 2.0, 0, 0))   # side pipes
		for off in [0.5, 0.82]:
			A._add(root, sx * off, 0.7, -2.3, A._cyl(0.115, 0.07, 14), chrome, Vector3(PI / 2.0, 0, 0))
			_lampmesh(root, "HeadLamp", sx * off, 0.7, -2.345, A._cyl(0.085, 0.04, 14), m["head"], Vector3(PI / 2.0, 0, 0))
		for k in 3:
			_lampmesh(root, "TailLamp", sx * (0.34 + 0.21 * k), 0.78, 2.32, A._box(0.19, 0.14, 0.05), m["tailm"])
		_lampmesh(root, "IndicatorLamp", sx * 0.8, 0.53, -2.325, A._box(0.12, 0.06, 0.02), m["indm"])
	A._add(root, 0, 0.62, -2.33, A._box(0.5, 0.2, 0.04), ShapeKit.tmat("grille", Color(0.06, 0.06, 0.07), ShapeKit.slats(), Vector3(1, 3, 1), 0.5, 0.4))
	var duck := A._add(root, 0, 1.04, 2.25, A._box(1.7, 0.05, 0.2), body, Vector3(0.25, 0, 0))   # ducktail spoiler
	duck.name = "Spoiler"
	for sx in [-1, 1]:
		for k in 2:
			A._add(root, sx * (0.5 + 0.2 * k), 0.3, 2.38, A._cyl(0.05, 0.14, 8), chrome, Vector3(PI / 2.0, 0, 0))
	for sx in [-1, 1]:
		for sz in [-1.4, 1.5]:
			var front: bool = sz < 0.0
			_wheel(root, m, sx, sz, front, 0.26 if front else 0.34, 5, m["alloy"], m["caliper_mu"], 0.93, not interior)
	A._add(root, 0, 0.28, -2.24, A._rbox(1.7, 0.07, 0.3, 0.03), dark)                              # chin spoiler
	for sx in [-1, 1]:
		_lampmesh(root, "ReverseLamp", sx * 0.35, 0.52, 2.34, A._box(0.1, 0.05, 0.02), m["revm"])
	if interior:
		A._interior(root, false, "muscle", absi(hash(m["body"].albedo_color.to_html())))
