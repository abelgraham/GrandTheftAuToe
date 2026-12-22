class_name BankInterior
extends RefCounted
## Granite Valley Credit Union (story mode): the walk-in building that replaces the old solid "bank" box on
## the north side of the west bank. Seamless like Stoney's (no fade, no teleport) with a front door onto the
## street and a staff back door onto the alley. Everything the heist needs hangs off `refs` (stored as meta
## "bank_refs" on the WalkInBuilding and returned): the staff and customer models, drawers, vault, camera and
## alarm. The logic lives in BankRobbery.
##
## Local frame (see WalkInBuilding): +Z is the door and the street, -Z the back wall, X lateral.
##   lobby z  1..10   teller counter z -1 (glass, three windows)   staff area z -10..-1
##   manager's office x -9..-4, z -10..-6    vault x 2.5..9, z -10..-5.5    back door x -1.5

const CENTER := Vector3(-45.0, 0.0, -41.0)
const SIZE := Vector2(18.0, 20.0)
const WALL_H := 5.4
const COUNTER_Z := -1.0
const TELLER_X := [-6.3, -2.8, 0.7]
const TELLER_Z := -2.5
const BACK_DOOR_X := -1.5
const VAULT_DOOR_X := 5.7   # centre of the vault doorway on the vault's front wall
const VAULT_FRONT_Z := -5.5

const STONE := Color(0.5, 0.47, 0.42)
const WOOD := Color(0.34, 0.22, 0.14)
const TILE := Color(0.46, 0.44, 0.4)
const STEEL := Color(0.45, 0.48, 0.52)
const NAVY := Color(0.1, 0.16, 0.3)


static func build(wb: Node3D) -> WalkInBuilding:
	var b := WalkInBuilding.build(wb, {"id": "bank", "name": "Granite Valley Credit Union", "center": CENTER,
		"size": SIZE, "h": WALL_H, "out": Vector3(0, 0, 1), "door_w": 3.2, "color": Color(0.55, 0.45, 0.35),
		"back_door": Vector2(BACK_DOOR_X, 1.5)})
	var refs := {"tellers": [], "drawers": [], "civilians": [], "stacks": []}
	_floor_and_walls(b)
	_lobby(b, refs)
	_counter(b, refs)
	_staff_area(b, refs)
	_office(b, refs)
	_vault(b, refs)
	_security(b, refs)
	_people(b, refs)
	_exterior(b, refs)
	b.anchors["announce"] = Vector3(-2.2, 0, 2.4)
	b.anchors["door"] = Vector3(0, 0, SIZE.y * 0.5 + 1.0)
	b.anchors["back_door"] = Vector3(BACK_DOOR_X, 0, -SIZE.y * 0.5 - 1.2)
	b.set_meta("bank_refs", refs)
	wb._extra_nodes["bank"] = b
	return b


# ------------------------------------------------------------------ helpers
static func _collider(b: WalkInBuilding, center: Vector3, sz: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	b._wb.statics.add_child(sb)
	sb.global_transform = b.global_transform * Transform3D(Basis.IDENTITY, center)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	sb.add_child(cs)


static func _glass_mat(alpha := 0.22) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.82, 0.92, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _glass(b: WalkInBuilding, center: Vector3, sz: Vector3, collide := true, alpha := 0.22) -> void:
	CharacterBuilder.mesh(b, CharacterBuilder.box(sz), center, _glass_mat(alpha))
	if collide:
		_collider(b, center, sz)


static func _person(b: WalkInBuilding, node_name: String, pos: Vector3, yaw: float, shirt: Color, pants: Color, hat: Color, skin: Color, seed_v: int, role: String) -> Node3D:
	var p := CharacterBuilder.build_person(shirt, pants, hat, skin, seed_v, role)
	p.name = node_name
	p.position = pos
	p.rotation.y = yaw
	b.add_child(p)
	preload("res://scripts/gfx/anim_life.gd").give(p, "bank")
	return p


# ------------------------------------------------------------------ rooms
static func _floor_and_walls(b: WalkInBuilding) -> void:
	var d := SIZE.y
	var w := SIZE.x
	# marble lobby floor with a darker runner from the door to the counter, brass threshold
	b.deco(Vector3(0, 0.07, 0), Vector3(w - 0.2, 0.04, d - 0.2), TILE, 0.35)
	b.deco(Vector3(0, 0.1, 3.5), Vector3(3.0, 0.03, 11.0), Color(0.45, 0.12, 0.14), 0.95)
	for i in 5:
		b.deco(Vector3(-8.0 + i * 4.0, 0.095, 6.5), Vector3(0.05, 0.02, 7.0), Color(0.5, 0.48, 0.44), 0.4)
	# wainscot along the side walls and a stone dado behind the counter
	for s in [-1.0, 1.0]:
		b.deco(Vector3(s * (w * 0.5 - 0.06), 0.55, 0), Vector3(0.1, 1.1, d - 0.2), WOOD.lightened(0.05), 0.8)
	b.deco(Vector3(0, 0.55, -d * 0.5 + 0.06), Vector3(w - 0.2, 1.1, 0.1), WOOD.lightened(0.05), 0.8)


static func _lobby(b: WalkInBuilding, refs: Dictionary) -> void:
	var w := SIZE.x
	# queue stanchions (low rails the player simply walks around)
	for x in [-4.4, -1.6]:
		for z in [3.2, 5.6]:
			b.deco(Vector3(x, 0.5, z), Vector3(0.08, 1.0, 0.08), Color(0.85, 0.7, 0.3), 0.3)
			b.deco(Vector3(x, 0.05, z), Vector3(0.3, 0.1, 0.3), Color(0.8, 0.65, 0.28), 0.3)
	for x in [-4.4, -1.6]:
		b.deco(Vector3(x, 0.85, 4.4), Vector3(0.04, 0.04, 2.4), Color(0.6, 0.1, 0.12), 0.6)
	b.deco(Vector3(-3.0, 0.85, 3.2), Vector3(2.8, 0.04, 0.04), Color(0.6, 0.1, 0.12), 0.6)
	# deposit-slip desk on the west wall
	b.solid(Vector3(-w * 0.5 + 0.9, 0.55, 5.4), Vector3(1.0, 1.1, 2.6), WOOD)
	b.deco(Vector3(-w * 0.5 + 0.9, 1.13, 5.4), Vector3(1.1, 0.05, 2.7), Color(0.75, 0.7, 0.6), 0.5)
	CharacterBuilder.label(b, "DEPOSIT SLIPS\n(pens are not free)", Vector3(-w * 0.5 + 0.14, 1.9, 5.4), 0.18, Color(1, 0.95, 0.75)).rotation.y = PI / 2.0
	# bench and plants on the east side
	b.solid(Vector3(w * 0.5 - 0.7, 0.3, 4.0), Vector3(0.7, 0.6, 2.6), Color(0.28, 0.2, 0.14))
	for pos in [Vector3(w * 0.5 - 0.8, 0, 8.4), Vector3(-w * 0.5 + 0.8, 0, 8.4), Vector3(-w * 0.5 + 0.8, 0, 0.8)]:
		b.solid(pos + Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6), Color(0.5, 0.3, 0.2))
		var leaf := CharacterBuilder.mesh(b, CharacterBuilder.sphere(0.65), pos + Vector3(0, 1.2, 0), b._wb._mat(Color(0.18, 0.42, 0.2), 0.8))
		leaf.scale = Vector3(1.0, 1.3, 1.0)
	# posters and the rate board
	CharacterBuilder.label(b, "GRANITE VALLEY\nCREDIT UNION\nMember-owned since 1957", Vector3(0, 4.15, -SIZE.y * 0.5 + 0.1), 0.42, Color(0.95, 0.88, 0.6))
	CharacterBuilder.label(b, "SAVINGS 0.05%\n(No, really.)", Vector3(w * 0.5 - 0.14, 2.3, 1.4), 0.2, Color(1, 0.95, 0.7)).rotation.y = -PI / 2.0
	b.deco(Vector3(w * 0.5 - 0.12, 2.3, 1.4), Vector3(0.05, 1.0, 1.7), Color(0.05, 0.07, 0.1), 0.6)
	CharacterBuilder.label(b, "SNOWMOBILE LOANS\nask a teller", Vector3(-w * 0.5 + 0.14, 2.3, 2.0), 0.2, Color(1, 0.95, 0.7)).rotation.y = PI / 2.0
	b.deco(Vector3(-w * 0.5 + 0.12, 2.3, 2.0), Vector3(0.05, 1.0, 1.7), Color(0.05, 0.07, 0.1), 0.6)


static func _counter(b: WalkInBuilding, refs: Dictionary) -> void:
	# long teller counter with a marble top; the right-hand 3.5 m is the open staff entrance
	var x0 := -SIZE.x * 0.5 + 0.15
	var x1 := 5.5
	var len := x1 - x0
	var cx := (x0 + x1) * 0.5
	b.solid(Vector3(cx, 0.55, COUNTER_Z), Vector3(len, 1.1, 0.9), WOOD)
	b.deco(Vector3(cx, 1.13, COUNTER_Z), Vector3(len + 0.1, 0.07, 1.1), Color(0.78, 0.76, 0.72), 0.3)
	b.deco(Vector3(cx, 0.15, COUNTER_Z + 0.5), Vector3(len, 0.1, 0.06), Color(0.85, 0.7, 0.3), 0.3)
	# armoured glass between the stations (the window openings stay open)
	for gx in [-8.4, -4.55, -1.05, 2.4]:
		_glass(b, Vector3(gx, 1.75, COUNTER_Z - 0.05), Vector3(1.0 if gx < -8.0 else 0.14, 1.3, 0.08), true)
	for i in TELLER_X.size():
		var x: float = TELLER_X[i]
		# a hanging glass panel above each window opening, and a sign
		_glass(b, Vector3(x, 2.65, COUNTER_Z - 0.05), Vector3(2.6, 0.6, 0.08), false, 0.18)
		b.deco(Vector3(x, 2.15, COUNTER_Z + 0.1), Vector3(0.9, 0.22, 0.05), Color(0.08, 0.1, 0.15), 0.5)
		CharacterBuilder.label(b, "WINDOW %d" % (i + 1), Vector3(x, 2.15, COUNTER_Z + 0.14), 0.16, Color(1.0, 0.9, 0.5))
	# cash drawers: one per window, in the back of the counter. `slide` pulls out when the teller opens it.
	for i in TELLER_X.size():
		var x: float = TELLER_X[i]
		var dr := Node3D.new()
		dr.name = "Drawer%d" % i
		dr.position = Vector3(x + 0.55, 1.0, COUNTER_Z - 0.2)
		b.add_child(dr)
		var slide := Node3D.new()
		slide.name = "Slide"
		dr.add_child(slide)
		CharacterBuilder.mesh(slide, CharacterBuilder.box(Vector3(0.7, 0.14, 0.5)), Vector3(0, 0, 0), b._wb._mat(Color(0.3, 0.3, 0.33), 0.5))
		var cash := Node3D.new()
		cash.name = "Cash"
		cash.visible = false
		slide.add_child(cash)
		for k in 3:
			CharacterBuilder.mesh(cash, CharacterBuilder.box(Vector3(0.18, 0.1, 0.4)), Vector3(-0.22 + k * 0.22, 0.1, 0), b._wb._mat(Color(0.35, 0.6, 0.3), 0.8))
			CharacterBuilder.mesh(cash, CharacterBuilder.box(Vector3(0.05, 0.11, 0.41)), Vector3(-0.22 + k * 0.22, 0.1, 0), b._wb._mat(Color(0.9, 0.85, 0.5), 0.8))
		(refs["drawers"] as Array).append(dr)
	# silent-alarm panic buttons under the counter lip: a light that stays dark until a teller presses it
	var lamps := []
	for x in TELLER_X:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.25, 0.05, 0.05)
		m.emission_enabled = true
		m.emission = Color(1, 0.1, 0.05)
		m.emission_energy_multiplier = 0.0
		var lamp := CharacterBuilder.mesh(b, CharacterBuilder.box(Vector3(0.12, 0.05, 0.05)), Vector3(x - 0.7, 0.95, COUNTER_Z + 0.5), m)
		lamp.name = "PanicLight"
		lamps.append(m)
	refs["panic_mats"] = lamps
	# staff gate sign on the open end of the counter
	b.deco(Vector3(5.9, 0.6, COUNTER_Z + 0.2), Vector3(0.06, 1.2, 0.06), Color(0.85, 0.7, 0.3), 0.3)
	CharacterBuilder.label(b, "STAFF ONLY", Vector3(5.9, 1.4, COUNTER_Z + 0.25), 0.16, Color(1, 0.6, 0.5))


static func _staff_area(b: WalkInBuilding, refs: Dictionary) -> void:
	var d := SIZE.y
	# filing cabinets, a copier and a coat rack along the back wall, clear of the back door
	for x in [-4.2, -3.4]:
		b.solid(Vector3(x, 0.7, -d * 0.5 + 0.4), Vector3(0.7, 1.4, 0.6), Color(0.4, 0.44, 0.46))
	b.solid(Vector3(0.8, 0.5, -d * 0.5 + 0.5), Vector3(1.0, 1.0, 0.7), Color(0.75, 0.75, 0.72))
	b.deco(Vector3(0.8, 1.02, -d * 0.5 + 0.5), Vector3(0.9, 0.05, 0.6), Color(0.2, 0.2, 0.25), 0.4)
	# teller stools
	for x in TELLER_X:
		b.deco(Vector3(x + 0.0, 0.35, TELLER_Z - 0.9), Vector3(0.4, 0.7, 0.4), Color(0.2, 0.2, 0.22), 0.5)
	# break-room microwave joke
	CharacterBuilder.label(b, "EMPLOYEES: wash your own mug", Vector3(2.8, 1.7, -d * 0.5 + 0.12), 0.16, Color(1, 0.95, 0.7))
	# back door: plain steel door leaf (open doorway for the player) with exit sign and a push bar
	b.deco(Vector3(BACK_DOOR_X, 3.0, -d * 0.5 + 0.12), Vector3(1.2, 0.3, 0.05), Color(0.1, 0.6, 0.2), 0.4, 1.0)
	CharacterBuilder.label(b, "EXIT", Vector3(BACK_DOOR_X, 3.0, -d * 0.5 + 0.17), 0.18, Color(0.85, 1, 0.85))
	CharacterBuilder.label(b, "STAFF DOOR", Vector3(BACK_DOOR_X, 2.55, -d * 0.5 + 0.12), 0.14, Color(1, 0.9, 0.6))


static func _office(b: WalkInBuilding, refs: Dictionary) -> void:
	var d := SIZE.y
	# partition: east wall solid, front wall glass with a doorway at x -6.3..-5.1
	b.solid(Vector3(-4.0, 1.5, -8.0), Vector3(0.15, 3.0, 4.0), Color(0.62, 0.58, 0.52))
	_glass(b, Vector3(-7.65, 1.6, -6.0), Vector3(2.7, 3.0, 0.08), true, 0.28)
	_glass(b, Vector3(-4.55, 1.6, -6.0), Vector3(1.1, 3.0, 0.08), true, 0.28)
	b.deco(Vector3(-5.7, 3.05, -6.0), Vector3(1.2, 0.4, 0.08), Color(0.62, 0.58, 0.52), 0.8)
	CharacterBuilder.label(b, "BRANCH MANAGER\nMr. Halvorsen", Vector3(-5.7, 3.05, -5.93), 0.14, Color(0.1, 0.1, 0.12))
	# rug, desk, chair, monitor, a hotdish trophy
	b.deco(Vector3(-6.5, 0.11, -8.0), Vector3(4.4, 0.03, 3.0), Color(0.3, 0.16, 0.18), 0.95)
	b.solid(Vector3(-7.2, 0.5, -7.2), Vector3(2.4, 1.0, 0.9), WOOD)
	b.deco(Vector3(-7.2, 1.03, -7.2), Vector3(2.5, 0.06, 1.0), Color(0.5, 0.35, 0.22), 0.5)
	b.deco(Vector3(-7.7, 1.35, -7.3), Vector3(0.5, 0.4, 0.06), Color(0.05, 0.06, 0.08), 0.4)
	b.deco(Vector3(-7.7, 1.35, -7.26), Vector3(0.42, 0.3, 0.02), Color(0.4, 0.7, 0.9), 0.3, 0.7)
	b.deco(Vector3(-6.5, 1.15, -7.1), Vector3(0.2, 0.25, 0.2), Color(0.85, 0.7, 0.25), 0.3)   # trophy
	b.deco(Vector3(-7.2, 0.4, -8.7), Vector3(0.6, 0.8, 0.6), Color(0.15, 0.15, 0.18), 0.6)   # chair
	CharacterBuilder.label(b, "2019 SOUTHERN MN\nHOTDISH BANKER OF THE YEAR", Vector3(-8.85, 2.3, -8.0), 0.15, Color(1, 0.95, 0.7)).rotation.y = PI / 2.0


static func _vault(b: WalkInBuilding, refs: Dictionary) -> void:
	var d := SIZE.y
	var wall := Color(0.42, 0.45, 0.5)
	b.solid(Vector3(2.5, 1.8, -7.75), Vector3(0.4, 3.6, 4.5), wall)                       # west wall
	# front wall with the door opening x 4.9..6.5
	b.solid(Vector3(3.7, 1.8, VAULT_FRONT_Z), Vector3(2.4, 3.6, 0.4), wall)
	b.solid(Vector3(7.75, 1.8, VAULT_FRONT_Z), Vector3(2.5, 3.6, 0.4), wall)
	b.deco(Vector3(VAULT_DOOR_X, 3.15, VAULT_FRONT_Z), Vector3(1.6, 0.9, 0.4), wall, 0.5)
	b.deco(Vector3(5.75, 3.7, -7.75), Vector3(6.5, 0.2, 4.5), wall.darkened(0.15), 0.6)   # low vault ceiling lip
	CharacterBuilder.label(b, "VAULT", Vector3(VAULT_DOOR_X, 3.2, VAULT_FRONT_Z + 0.22), 0.3, Color(0.9, 0.85, 0.5))
	# door on a hinge pivot (swings into the vault when the manager opens it)
	var pivot := Node3D.new()
	pivot.name = "VaultDoor"
	pivot.position = Vector3(4.9, 0, VAULT_FRONT_Z + 0.02)
	b.add_child(pivot)
	CharacterBuilder.mesh(pivot, CharacterBuilder.box(Vector3(1.6, 2.7, 0.22)), Vector3(0.8, 1.35, 0), b._wb._mat(STEEL, 0.35))
	CharacterBuilder.mesh(pivot, CharacterBuilder.cyl(0.38, 0.38, 0.1, 18), Vector3(0.8, 1.35, 0.14), b._wb._mat(Color(0.7, 0.7, 0.74), 0.25), Vector3(PI / 2, 0, 0))
	for k in 3:
		CharacterBuilder.mesh(pivot, CharacterBuilder.box(Vector3(0.7, 0.07, 0.07)), Vector3(0.8, 1.35, 0.2), b._wb._mat(Color(0.8, 0.8, 0.82), 0.3), Vector3(0, 0, k * PI / 3.0))
	var door_body := StaticBody3D.new()
	door_body.collision_layer = 1
	door_body.collision_mask = 0
	pivot.add_child(door_body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.6, 2.7, 0.3)
	cs.shape = sh
	cs.position = Vector3(0.8, 1.35, 0)
	door_body.add_child(cs)
	refs["vault_door"] = pivot
	refs["vault_body"] = door_body
	# inside: shelving of deposit boxes along the back and three cash pallets
	b.deco(Vector3(5.75, 1.2, -d * 0.5 + 0.35), Vector3(6.0, 2.4, 0.5), Color(0.5, 0.52, 0.56), 0.4)
	for i in 14:
		b.deco(Vector3(3.2 + i * 0.4, 0.5 + (i % 3) * 0.7, -d * 0.5 + 0.62), Vector3(0.32, 0.5, 0.04), Color(0.7, 0.7, 0.74), 0.3)
	var spots := [Vector3(4.0, 0, -8.2), Vector3(6.0, 0, -8.9), Vector3(8.1, 0, -8.0)]
	for i in spots.size():
		var s: Vector3 = spots[i]
		var pile := Node3D.new()
		pile.name = "Stack%d" % i
		pile.position = s
		b.add_child(pile)
		CharacterBuilder.mesh(pile, CharacterBuilder.box(Vector3(1.0, 0.15, 0.8)), Vector3(0, 0.08, 0), b._wb._mat(Color(0.45, 0.32, 0.2), 0.9))
		for k in 6:
			CharacterBuilder.mesh(pile, CharacterBuilder.box(Vector3(0.28, 0.2, 0.55)), Vector3(-0.3 + (k % 3) * 0.3, 0.27 + (k / 3) * 0.21, 0), b._wb._mat(Color(0.35, 0.6, 0.3), 0.8))
			CharacterBuilder.mesh(pile, CharacterBuilder.box(Vector3(0.06, 0.21, 0.56)), Vector3(-0.3 + (k % 3) * 0.3, 0.27 + (k / 3) * 0.21, 0), b._wb._mat(Color(0.9, 0.85, 0.5), 0.8))
		(refs["stacks"] as Array).append(pile)
	var vlight := OmniLight3D.new()
	vlight.light_color = Color(0.9, 0.95, 1.0)
	vlight.light_energy = 0.8
	vlight.omni_range = 6.0
	vlight.position = Vector3(5.75, 3.3, -8.0)
	b.add_child(vlight)


static func _security(b: WalkInBuilding, refs: Dictionary) -> void:
	var d := SIZE.y
	var w := SIZE.x
	# ceiling-corner camera with a blinking record light; BankRobbery watches it and reacts if shot
	var cam := Node3D.new()
	cam.name = "SecurityCamera"
	cam.position = Vector3(-w * 0.5 + 0.5, 4.5, d * 0.5 - 0.5)
	cam.rotation.y = deg_to_rad(-35.0) + PI   # looks toward +x / -z across the lobby (local -Z after the flip)
	b.add_child(cam)
	CharacterBuilder.mesh(cam, CharacterBuilder.box(Vector3(0.18, 0.18, 0.5)), Vector3(0, 0, -0.1), b._wb._mat(Color(0.9, 0.9, 0.92), 0.4))
	CharacterBuilder.mesh(cam, CharacterBuilder.cyl(0.07, 0.09, 0.14, 10), Vector3(0, 0, -0.38), b._wb._mat(Color(0.05, 0.05, 0.07), 0.3), Vector3(PI / 2, 0, 0))
	CharacterBuilder.mesh(cam, CharacterBuilder.box(Vector3(0.05, 0.3, 0.05)), Vector3(0, 0.2, 0.1), b._wb._mat(Color(0.3, 0.3, 0.33), 0.5))
	var led_m := StandardMaterial3D.new()
	led_m.albedo_color = Color(1, 0.1, 0.1)
	led_m.emission_enabled = true
	led_m.emission = Color(1, 0.1, 0.1)
	led_m.emission_energy_multiplier = 2.0
	CharacterBuilder.mesh(cam, CharacterBuilder.sphere(0.03), Vector3(0.07, 0.07, -0.3), led_m)
	CharacterBuilder.label(cam, "REC", Vector3(0, -0.3, -0.1), 0.12, Color(1, 0.3, 0.3)).billboard = BaseMaterial3D.BILLBOARD_ENABLED
	refs["camera"] = cam
	refs["camera_led"] = led_m
	# the loud alarm: a red bell box and strobe over the door, wired to the guard's pull station
	var bell_m := StandardMaterial3D.new()
	bell_m.albedo_color = Color(0.5, 0.05, 0.05)
	bell_m.emission_enabled = true
	bell_m.emission = Color(1, 0.12, 0.08)
	bell_m.emission_energy_multiplier = 0.0
	var bell := CharacterBuilder.mesh(b, CharacterBuilder.cyl(0.32, 0.32, 0.22, 14), Vector3(3.4, 4.3, d * 0.5 - 0.2), bell_m, Vector3(PI / 2, 0, 0))
	bell.name = "AlarmBell"
	CharacterBuilder.label(b, "ALARM", Vector3(3.4, 3.75, d * 0.5 - 0.1), 0.16, Color(1, 0.35, 0.3)).rotation.y = PI
	refs["alarm_mat"] = bell_m
	var strobe := OmniLight3D.new()
	strobe.light_color = Color(1, 0.12, 0.08)
	strobe.light_energy = 0.0
	strobe.omni_range = 12.0
	strobe.position = Vector3(3.4, 4.0, d * 0.5 - 1.0)
	b.add_child(strobe)
	refs["strobe"] = strobe
	# guard's pull station (on the wall by the door)
	b.deco(Vector3(5.6, 1.3, d * 0.5 - 0.08), Vector3(0.22, 0.3, 0.06), Color(0.8, 0.08, 0.06), 0.4, 0.4)
	CharacterBuilder.label(b, "PULL", Vector3(5.6, 1.62, d * 0.5 - 0.12), 0.1, Color(1, 1, 1)).rotation.y = PI
	# a second, warmer ceiling light over the staff area
	var l2 := OmniLight3D.new()
	l2.light_color = Color(1.0, 0.92, 0.75)
	l2.light_energy = 1.1
	l2.omni_range = 10.0
	l2.position = Vector3(-2.0, WALL_H - 0.8, -4.5)
	b.add_child(l2)


static func _people(b: WalkInBuilding, refs: Dictionary) -> void:
	var skin := [Color(0.9, 0.72, 0.6), Color(0.78, 0.58, 0.45), Color(0.94, 0.78, 0.68)]
	# tellers: Brenda (veteran, teal cardigan), Kayla (new, pink), Gordy (retiring, grey vest). Facing +Z.
	var specs := [
		["Brenda", "brenda", Color(0.2, 0.5, 0.5), Color(0.2, 0.2, 0.28), Color(0, 0, 0, 0), 4101],
		["Kayla", "kayla", Color(0.85, 0.45, 0.6), Color(0.15, 0.15, 0.2), Color(0, 0, 0, 0), 4102],
		["Gordy", "gordy", Color(0.55, 0.57, 0.6), Color(0.25, 0.22, 0.2), Color(0, 0, 0, 0), 4103],
	]
	for i in specs.size():
		var sp: Array = specs[i]
		var t := _person(b, "Teller_" + str(sp[0]), Vector3(TELLER_X[i], 0, TELLER_Z), 0.0, sp[2], sp[3], sp[4], skin[i % 3], sp[5], "teller")
		t.set_meta("who", sp[1])
		t.set_meta("display", sp[0])
		(refs["tellers"] as Array).append(t)
	var guard := _person(b, "Guard_Randy", Vector3(6.6, 0, 7.8), PI * 0.85, Color(0.2, 0.22, 0.3), Color(0.12, 0.14, 0.22), Color(0.1, 0.12, 0.2), skin[1], 4110, "police")
	guard.set_meta("who", "randy")
	guard.set_meta("display", "Randy")
	refs["guard"] = guard
	var mgr := _person(b, "Manager_Halvorsen", Vector3(-7.2, 0, -8.4), 0.0, Color(0.92, 0.92, 0.94), Color(0.14, 0.14, 0.2), Color(0, 0, 0, 0), skin[0], 4120, "manager")
	mgr.set_meta("who", "halvorsen")
	mgr.set_meta("display", "Halvorsen")
	refs["manager"] = mgr
	# customers: two in the queue, one writing at the slip desk, one on the bench, one by the plant
	var cust := [
		["Customer_Queue1", Vector3(-3.0, 0, 4.6), PI, Color(0.6, 0.2, 0.2), Color(0.2, 0.25, 0.35), Color(0.15, 0.3, 0.2), 4201, "lie"],
		["Customer_Queue2", Vector3(-3.0, 0, 6.0), PI, Color(0.25, 0.4, 0.55), Color(0.3, 0.25, 0.2), Color(0, 0, 0, 0), 4202, "flee"],
		["Customer_Desk", Vector3(-7.7, 0, 5.4), -PI / 2.0, Color(0.8, 0.65, 0.2), Color(0.25, 0.25, 0.3), Color(0.35, 0.2, 0.1), 4203, "freeze"],
		["Customer_Bench", Vector3(7.5, 0, 3.0), -PI / 2.0, Color(0.35, 0.5, 0.3), Color(0.2, 0.2, 0.25), Color(0.5, 0.4, 0.2), 4204, "lie"],
		["Customer_Plant", Vector3(5.3, 0, 8.3), PI * 0.9, Color(0.55, 0.3, 0.55), Color(0.15, 0.2, 0.3), Color(0.85, 0.85, 0.9), 4205, "flee"],
	]
	for c in cust:
		var p := _person(b, c[0], c[1], c[2], c[3], c[4], c[5], skin[int(c[6]) % 3], c[6], "patron")
		p.set_meta("who", "customer")
		p.set_meta("style", c[7])
		(refs["civilians"] as Array).append(p)


static func _exterior(b: WalkInBuilding, refs: Dictionary) -> void:
	var fz := SIZE.y * 0.5 + WalkInBuilding.T + 0.03
	var w := SIZE.x
	var h := WALL_H
	var stone := Color(0.55, 0.45, 0.35)
	# stone fascia, parapet and a tall name board above the door
	b.deco(Vector3(0, h + 0.3, fz - 0.1), Vector3(w + 0.8, 1.2, 0.5), stone.darkened(0.15), 0.9)
	b.deco(Vector3(0, h + 0.2, fz + 0.2), Vector3(11.0, 1.8, 0.2), Color(0.09, 0.12, 0.2), 0.5)
	var lab := CharacterBuilder.label(b, "GRANITE VALLEY\nCREDIT UNION", Vector3(0, h + 0.2, fz + 0.33), 0.55, Color(0.95, 0.85, 0.5))
	lab.outline_size = 8
	# pillars at the door and a flat canopy
	for s in [-1.0, 1.0]:
		b.deco(Vector3(s * 2.2, 1.9, fz + 0.5), Vector3(0.45, 3.8, 0.45), Color(0.72, 0.68, 0.6), 0.8)
	b.deco(Vector3(0, 3.95, fz + 0.5), Vector3(5.4, 0.3, 1.4), Color(0.72, 0.68, 0.6), 0.8)
	# tall windows with a warm glow either side of the entrance
	for s in [-1.0, 1.0]:
		for ox in [4.4, 7.0]:
			b.deco(Vector3(s * ox, 2.5, fz + 0.04), Vector3(1.9, 2.6, 0.06), Color(0.95, 0.85, 0.6), 0.3, 0.9)
			b.deco(Vector3(s * ox, 2.5, fz + 0.07), Vector3(2.0, 0.08, 0.04), Color(0.2, 0.2, 0.24), 0.5)
			b.deco(Vector3(s * ox, 1.2, fz + 0.1), Vector3(2.1, 0.12, 0.12), stone.darkened(0.2), 0.9)
	# side-wall windows so the long walls are not blank
	for s in [-1.0, 1.0]:
		var sx: float = s * (w * 0.5 + WalkInBuilding.T + 0.03)
		for z in [-7.0, -2.0, 3.0, 8.0]:
			b.deco(Vector3(sx, 2.7, z), Vector3(0.06, 1.8, 1.8), Color(0.82, 0.8, 0.68), 0.3, 0.5)
			b.deco(Vector3(sx + s * 0.03, 2.7, z), Vector3(0.04, 0.1, 1.9), Color(0.2, 0.2, 0.24), 0.5)
	# beacon and ATM by the door; a back-door lamp on the alley side
	var beacon_m := StandardMaterial3D.new()
	beacon_m.albedo_color = Color(0.5, 0.05, 0.05)
	beacon_m.emission_enabled = true
	beacon_m.emission = Color(1, 0.1, 0.05)
	beacon_m.emission_energy_multiplier = 0.0
	CharacterBuilder.mesh(b, CharacterBuilder.sphere(0.22), Vector3(-3.4, 4.0, fz + 0.3), beacon_m)
	refs["beacon_mat"] = beacon_m
	b.deco(Vector3(-4.0, 1.1, fz + 0.2), Vector3(0.9, 2.2, 0.5), Color(0.2, 0.25, 0.35), 0.5)
	b.deco(Vector3(-4.0, 1.7, fz + 0.46), Vector3(0.6, 0.5, 0.04), Color(0.4, 0.8, 0.9), 0.3, 0.8)
	CharacterBuilder.label(b, "ATM", Vector3(-4.0, 2.1, fz + 0.47), 0.14, Color(1, 1, 1))
	b.deco(Vector3(BACK_DOOR_X, 3.3, -SIZE.y * 0.5 - WalkInBuilding.T - 0.2), Vector3(0.3, 0.2, 0.2), Color(1.0, 0.85, 0.5), 0.3, 1.2)
	CharacterBuilder.label(b, "STAFF ONLY", Vector3(BACK_DOOR_X, 2.6, -SIZE.y * 0.5 - WalkInBuilding.T - 0.05), 0.2, Color(0.9, 0.9, 0.9)).rotation.y = PI


