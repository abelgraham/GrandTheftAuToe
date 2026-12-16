class_name CharacterBuilder
extends RefCounted
## Procedural low-poly characters with jointed rigs. All models face -Z and stand on y=0.
##
## Humanoid rig (Node3D pivots stored in meta "parts"):
##   torso (waist) > head, armL/armR (shoulder) > elbowL/elbowR
##   legL/legR (hip) > kneeL/kneeR
## Dog rig: body > head > earL/earR/bandTail, leg0..3 (hips) > knee0..3, tail.
## Positive rotation.x swings a limb forward (toward -Z); knees/elbows bend with
## negative/positive x respectively.

const SILVER := Color(0.85, 0.87, 0.92)

# ------------------------------------------------------------------ materials
static func mat(c: Color, rough := 0.85, emissive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emissive:
		m.emission_enabled = true
		m.emission = c
	return m


static func plaid_texture(base: Color, line: Color, light: Color) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for y in 32:
		for x in 32:
			var c := base
			if x % 16 < 3:
				c = c.lerp(line, 0.7)
			if y % 16 < 3:
				c = c.lerp(line, 0.7)
			if x % 16 == 8 or y % 16 == 8:
				c = c.lerp(light, 0.5)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func plaid_mat(base := Color(0.1, 0.1, 0.11), line := Color(0.02, 0.02, 0.02), light := Color(0.45, 0.45, 0.48)) -> StandardMaterial3D:
	var m := mat(Color.WHITE)
	m.albedo_texture = plaid_texture(base, line, light)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_scale = Vector3(2, 2, 1)
	return m


static func bandana_mat() -> StandardMaterial3D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.05, 0.05, 0.06))
	for y in range(2, 32, 6):
		for x in range(2 + (y / 6 % 2) * 3, 32, 6):
			img.set_pixel(x, y, Color(0.75, 0.75, 0.78))
			img.set_pixel(mini(x + 1, 31), y, Color(0.6, 0.6, 0.64))
	var m := mat(Color.WHITE)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# --------------------------------------------------------------- mesh helpers
static func mesh(parent: Node3D, m: Mesh, pos: Vector3, material: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func sphere(r: float, _squash := Vector3.ONE) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 14
	s.rings = 8
	return s


static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0)
	c.radial_segments = 10
	c.rings = 4
	return c


static func cyl(r_top: float, r_bot: float, h: float, seg := 12, caps := true) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.cap_top = caps
	c.cap_bottom = caps
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	return c


static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 16
	t.ring_segments = 8
	return t


static func label(parent: Node3D, text: String, pos: Vector3, size: float, color: Color, face_back := false) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.pixel_size = size / 48.0
	l.modulate = color
	l.outline_size = 6
	l.position = pos
	if face_back:
		l.rotation.y = PI
	parent.add_child(l)
	return l


static func _pivot(parent: Node3D, pos: Vector3, pname := "") -> Node3D:
	var p := Node3D.new()
	p.position = pos
	if pname != "":
		p.name = pname
	parent.add_child(p)
	return p


# ------------------------------------------------------------- humanoid rig
## Shared jointed body. Returns {root, parts, head, torso}. Caller adds a face/hair/outfit.
static func _humanoid(shirt: Material, pants: Material, shoes: Material, skin: Material, sleeve_len := 1.0) -> Dictionary:
	var root := Node3D.new()
	var parts := {}
	var torso := _pivot(root, Vector3(0, 0.94, 0), "torso")
	parts["torso"] = torso
	# pelvis stays with the torso so the hips twist with the chest
	mesh(torso, capsule(0.17, 0.4), Vector3(0, 0.02, 0), pants, Vector3(0, 0, PI / 2.0), Vector3(1, 1, 0.78))
	# chest, tapered with shoulders
	mesh(torso, box(Vector3(0.5, 0.5, 0.29)), Vector3(0, 0.34, 0), shirt)
	mesh(torso, box(Vector3(0.56, 0.12, 0.3)), Vector3(0, 0.54, 0), shirt)  # shoulder line
	mesh(torso, box(Vector3(0.52, 0.12, 0.31)), Vector3(0, 0.06, 0), shirt)  # shirt hem over the belt
	mesh(torso, cyl(0.075, 0.09, 0.12), Vector3(0, 0.66, 0), skin)  # neck
	for side in [-1, 1]:
		var s := float(side)
		var tag := "L" if side < 0 else "R"
		var arm := _pivot(torso, Vector3(s * 0.32, 0.56, 0), "arm" + tag)
		mesh(arm, sphere(0.085), Vector3.ZERO, shirt)
		mesh(arm, capsule(0.068, 0.34), Vector3(0, -0.15, 0), shirt)
		var elbow := _pivot(arm, Vector3(0, -0.3, 0), "elbow" + tag)
		mesh(elbow, capsule(0.058, 0.32 * sleeve_len), Vector3(0, -0.14, 0), shirt)
		mesh(elbow, cyl(0.062, 0.062, 0.05), Vector3(0, -0.27, 0), shirt)  # cuff
		var hand := mesh(elbow, sphere(0.065), Vector3(0, -0.34, 0), skin)
		hand.scale = Vector3(0.9, 1.1, 0.7)
		mesh(elbow, sphere(0.03), Vector3(s * -0.03, -0.36, -0.04), skin)  # thumb
		parts["arm" + tag] = arm
		parts["elbow" + tag] = elbow
		var leg := _pivot(root, Vector3(s * 0.115, 0.94, 0), "leg" + tag)
		mesh(leg, capsule(0.095, 0.5), Vector3(0, -0.2, 0), pants)
		var knee := _pivot(leg, Vector3(0, -0.44, 0), "knee" + tag)
		mesh(knee, capsule(0.08, 0.46), Vector3(0, -0.2, 0), pants)
		mesh(knee, box(Vector3(0.17, 0.09, 0.3)), Vector3(0, -0.44, -0.05), shoes)
		mesh(knee, sphere(0.085), Vector3(0, -0.4, -0.13), shoes, Vector3.ZERO, Vector3(1.0, 0.7, 0.8))
		parts["leg" + tag] = leg
		parts["knee" + tag] = knee
	var head := _pivot(torso, Vector3(0, 0.84, 0), "head")
	head.scale = Vector3.ONE * 1.22
	parts["head"] = head
	return {"root": root, "parts": parts, "head": head, "torso": torso}


static func _face(head: Node3D, skin: Material, eye_y := 0.02) -> void:
	var hm := mesh(head, sphere(0.2), Vector3.ZERO, skin)
	hm.scale = Vector3(0.93, 1.1, 0.95)
	mesh(head, sphere(0.15), Vector3(0, -0.1, -0.03), skin, Vector3.ZERO, Vector3(1.0, 0.85, 0.95))  # jaw
	mesh(head, sphere(0.04), Vector3(0, eye_y - 0.05, -0.19), skin, Vector3.ZERO, Vector3(0.9, 1.0, 1.1))  # nose
	for side in [-1, 1]:
		var s := float(side)
		mesh(head, sphere(0.035), Vector3(s * 0.19, -0.02, 0.0), skin, Vector3.ZERO, Vector3(0.5, 1.0, 0.8))  # ear
		mesh(head, sphere(0.027), Vector3(s * 0.075, eye_y, -0.175), mat(Color(0.97, 0.97, 0.95), 0.4))  # eye white
		mesh(head, sphere(0.014), Vector3(s * 0.075, eye_y, -0.198), mat(Color(0.25, 0.3, 0.2), 0.2))  # iris


## Aaron: glasses, swept brown hair, black paisley bandana, dark plaid flannel,
## chain with a big "MN" pendant, and an MN ring.
static func build_aaron() -> Node3D:
	var skin := mat(Color(0.93, 0.74, 0.62))
	var plaid := plaid_mat()
	var jeans := mat(Color(0.1, 0.12, 0.18))
	var boots := mat(Color(0.08, 0.07, 0.06), 0.6)
	var silver := mat(SILVER, 0.25)
	var h := _humanoid(plaid, jeans, boots, skin)
	var root: Node3D = h["root"]
	root.name = "AaronModel"
	var parts: Dictionary = h["parts"]
	var head: Node3D = h["head"]
	var torso: Node3D = h["torso"]
	_face(head, skin, 0.02)
	var hair_mat := mat(Color(0.32, 0.2, 0.1), 0.95)
	var hair := mesh(head, sphere(0.205), Vector3(0, 0.07, 0.03), hair_mat)
	hair.scale = Vector3(1.0, 0.62, 1.0)
	mesh(head, box(Vector3(0.3, 0.07, 0.1)), Vector3(0.0, 0.15, -0.1), hair_mat, Vector3(-0.3, 0, 0.12))  # swept fringe
	for side in [-1, 1]:
		mesh(head, box(Vector3(0.025, 0.1, 0.06)), Vector3(side * 0.185, 0.02, 0.0), hair_mat)  # sideburns
		mesh(head, box(Vector3(0.1, 0.014, 0.02)), Vector3(side * 0.075, 0.062, -0.196), hair_mat, Vector3(0, 0, side * 0.12))  # brows
	# bandana: band, knot at his right (+X) and two trailing tails
	var bmat := bandana_mat()
	mesh(head, cyl(0.2, 0.214, 0.09, 14, false), Vector3(0, 0.1, 0.0), bmat, Vector3(0.18, 0, 0))
	mesh(head, box(Vector3(0.08, 0.08, 0.07)), Vector3(0.2, 0.12, 0.04), bmat, Vector3(0, 0.3, 0.3))
	var tail_a := _pivot(head, Vector3(0.22, 0.12, 0.06), "bandTail")
	mesh(tail_a, box(Vector3(0.05, 0.16, 0.012)), Vector3(0.03, -0.07, 0.03), bmat, Vector3(0, 0, -0.35))
	mesh(tail_a, box(Vector3(0.045, 0.13, 0.012)), Vector3(0.0, -0.06, 0.05), bmat, Vector3(0.2, 0, 0.1))
	parts["bandTail"] = tail_a
	# glasses
	var frame := mat(Color(0.35, 0.36, 0.4), 0.3)
	var lens := mat(Color(0.7, 0.85, 0.95, 0.35))
	lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for side in [-1, 1]:
		var s := float(side)
		mesh(head, box(Vector3(0.13, 0.085, 0.01)), Vector3(s * 0.085, 0.02, -0.2), lens)
		mesh(head, box(Vector3(0.145, 0.012, 0.016)), Vector3(s * 0.085, 0.064, -0.203), frame)
		mesh(head, box(Vector3(0.145, 0.012, 0.016)), Vector3(s * 0.085, -0.024, -0.203), frame)
		mesh(head, box(Vector3(0.012, 0.09, 0.016)), Vector3(s * 0.153, 0.02, -0.203), frame)
		mesh(head, box(Vector3(0.012, 0.09, 0.016)), Vector3(s * 0.017, 0.02, -0.203), frame)
		mesh(head, box(Vector3(0.012, 0.012, 0.3)), Vector3(s * 0.19, 0.04, -0.05), frame)  # temple arm
	mesh(head, box(Vector3(0.04, 0.01, 0.012)), Vector3(0, 0.04, -0.205), frame)  # bridge
	mesh(head, box(Vector3(0.1, 0.012, 0.016)), Vector3(0.012, -0.1, -0.175), mat(Color(0.55, 0.3, 0.28)), Vector3(0, 0, 0.08))  # smirk
	# flannel collar + buttons
	for side in [-1, 1]:
		var s := float(side)
		mesh(torso, box(Vector3(0.14, 0.09, 0.03)), Vector3(s * 0.08, 0.62, -0.13), plaid, Vector3(0.3, 0, s * -0.5))
	for i in 3:
		mesh(torso, sphere(0.012), Vector3(0, 0.52 - i * 0.17, -0.148), silver)
	# chain + MN pendant on the chest
	var chain := mesh(torso, torus(0.15, 0.17), Vector3(0, 0.55, -0.02), silver, Vector3(0.25, 0, 0))
	chain.scale = Vector3(1.0, 1.0, 0.8)
	var pend := _pivot(torso, Vector3(0, 0.36, -0.155), "pendant")
	mesh(pend, box(Vector3(0.03, 0.12, 0.015)), Vector3(0, 0.1, 0), silver)
	mesh(pend, box(Vector3(0.26, 0.22, 0.03)), Vector3(0, 0, 0.0), silver)
	mesh(pend, box(Vector3(0.28, 0.03, 0.035)), Vector3(0, 0.11, 0.0), mat(Color(0.95, 0.97, 1.0), 0.15))
	label(pend, "MN", Vector3(0, 0, -0.02), 0.2, Color(0.1, 0.1, 0.18), true)
	parts["pendant"] = pend
	# MN ring on the right hand
	var elbow_r: Node3D = parts["elbowR"]
	mesh(elbow_r, torus(0.02, 0.036), Vector3(0.0, -0.33, -0.02), silver, Vector3(PI / 2.0, 0, 0))
	root.set_meta("parts", parts)
	root.set_meta("rig", "human")
	return root


## Generic townsperson / cop / lookout. `hat` alpha 0 = no hat.
static func build_person(shirt: Color, pants: Color, hat: Color = Color(0, 0, 0, 0), skin_col := Color(0.9, 0.72, 0.6)) -> Node3D:
	var skin := mat(skin_col)
	var h := _humanoid(mat(shirt), mat(pants), mat(Color(0.1, 0.09, 0.09), 0.6), skin)
	var root: Node3D = h["root"]
	var head: Node3D = h["head"]
	var parts: Dictionary = h["parts"]
	_face(head, skin, 0.02)
	var hair_col := Color.from_hsv(randf() * 0.12, 0.5 + randf() * 0.3, 0.15 + randf() * 0.45)
	if hat.a > 0.0:
		mesh(head, cyl(0.2, 0.21, 0.1), Vector3(0, 0.15, 0), mat(hat))
		mesh(head, box(Vector3(0.28, 0.02, 0.14)), Vector3(0, 0.1, -0.2), mat(hat.darkened(0.2)))  # brim
		mesh(head, sphere(0.2), Vector3(0, 0.13, 0.0), mat(hat), Vector3.ZERO, Vector3(1.0, 0.5, 1.0))
	else:
		mesh(head, sphere(0.205), Vector3(0, 0.07, 0.03), mat(hair_col, 0.95), Vector3.ZERO, Vector3(1.0, 0.62, 1.0))
	root.set_meta("parts", parts)
	root.set_meta("rig", "human")
	return root


## Pose a humanoid seated (Johnny in his chair).
static func seat_pose(model: Node3D) -> void:
	var p: Dictionary = model.get_meta("parts")
	for s in ["L", "R"]:
		(p["leg" + s] as Node3D).rotation.x = 1.5
		(p["knee" + s] as Node3D).rotation.x = -1.5
		(p["arm" + s] as Node3D).rotation.x = 0.45
		(p["elbow" + s] as Node3D).rotation.x = 0.7
	(p["torso"] as Node3D).rotation.x = -0.05


# ----------------------------------------------------------------------- dog
## Oz: stocky wrinkly pug, plaid flannel vest, black paisley bandana, chain and
## OZ bone tag. Heavy-lidded, permanently unimpressed.
static func build_oz() -> Node3D:
	var root := Node3D.new()
	root.name = "OzModel"
	var fur := mat(Color(0.8, 0.64, 0.43), 0.95)
	var fur_dark := mat(Color(0.62, 0.47, 0.3), 0.95)
	var mask := mat(Color(0.09, 0.08, 0.08), 0.9)
	var plaid := plaid_mat()
	var silver := mat(SILVER, 0.25)
	var bmat := bandana_mat()
	var parts := {}
	var body := _pivot(root, Vector3(0, 0.34, 0), "body")
	parts["body"] = body
	mesh(body, sphere(0.28), Vector3(0, 0, 0.05), fur, Vector3.ZERO, Vector3(1.0, 0.92, 1.3))
	mesh(body, sphere(0.2), Vector3(0, -0.02, -0.26), fur, Vector3.ZERO, Vector3(1.05, 1.05, 0.95))  # chest
	# flannel vest around the barrel
	mesh(body, capsule(0.275, 0.62), Vector3(0, 0.01, 0.0), plaid, Vector3(PI / 2.0, 0, 0), Vector3(1.0, 1.0, 0.94))
	mesh(body, box(Vector3(0.1, 0.02, 0.12)), Vector3(0, 0.255, -0.2), plaid, Vector3(0.0, 0, 0))  # collar
	# head
	var head := _pivot(body, Vector3(0, 0.2, -0.36), "head")
	parts["head"] = head
	mesh(head, sphere(0.23), Vector3.ZERO, fur, Vector3.ZERO, Vector3(1.1, 0.97, 1.0))
	mesh(head, sphere(0.14), Vector3(0, -0.06, -0.17), mask, Vector3.ZERO, Vector3(1.15, 0.8, 0.85))  # flat muzzle
	mesh(head, sphere(0.045), Vector3(0, 0.0, -0.28), mat(Color(0.02, 0.02, 0.02), 0.25), Vector3.ZERO, Vector3(1.4, 0.9, 0.9))  # nose
	mesh(head, box(Vector3(0.012, 0.05, 0.012)), Vector3(0, -0.06, -0.285), mask)  # philtrum
	mesh(head, sphere(0.04), Vector3(-0.1, -0.12, -0.2), mask)  # jowls
	mesh(head, sphere(0.04), Vector3(0.1, -0.12, -0.2), mask)
	parts["mouth"] = mesh(head, box(Vector3(0.14, 0.014, 0.02)), Vector3(0, -0.125, -0.27), mat(Color(0.22, 0.12, 0.12)))  # sour mouth
	var red := mat(Color(0.75, 0.3, 0.3), 0.6)
	var white := mat(Color(0.86, 0.8, 0.7), 0.4)
	for side in [-1, 1]:
		var s := float(side)
		var tag := "L" if side < 0 else "R"
		mesh(head, sphere(0.062), Vector3(s * 0.105, 0.045, -0.18), red)  # red-rimmed eye
		mesh(head, sphere(0.05), Vector3(s * 0.105, 0.045, -0.2), white)
		mesh(head, sphere(0.024), Vector3(s * 0.1, 0.04, -0.245), mat(Color(0.14, 0.09, 0.05), 0.15))
		var lid := mesh(head, sphere(0.062), Vector3(s * 0.105, 0.065, -0.195), fur, Vector3(0, 0, s * -0.2), Vector3(1.0, 0.55, 0.9))  # heavy droopy lid
		lid.name = "lid" + tag
		var ear := _pivot(head, Vector3(s * 0.17, 0.12, 0.0), "ear" + tag)
		mesh(ear, sphere(0.09), Vector3(s * 0.04, -0.03, 0.0), mask, Vector3(0, 0, s * 0.5), Vector3(0.35, 1.0, 0.9))
		parts["ear" + tag] = ear
	for i in 3:  # forehead wrinkles
		mesh(head, box(Vector3(0.17 - i * 0.025, 0.012, 0.012)), Vector3(0, 0.12 - i * 0.03, -0.215 + i * 0.012), fur_dark, Vector3(0.5 - i * 0.1, 0, 0))
	mesh(head, box(Vector3(0.012, 0.09, 0.012)), Vector3(0, 0.04, -0.235), fur_dark)  # brow furrow
	# bandana on the head with a knot and flapping tails at the back
	mesh(head, cyl(0.2, 0.23, 0.08, 14, false), Vector3(0, 0.12, 0.02), bmat, Vector3(-0.3, 0, 0), Vector3(1.1, 1.0, 1.0))
	mesh(head, sphere(0.2), Vector3(0, 0.15, 0.04), bmat, Vector3(-0.3, 0, 0), Vector3(1.08, 0.5, 1.0))  # cloth over the crown
	var btail := _pivot(head, Vector3(0.1, 0.17, 0.2), "bandTail")
	mesh(btail, box(Vector3(0.07, 0.14, 0.012)), Vector3(0.0, -0.06, 0.05), bmat, Vector3(0.35, 0, 0.2))
	mesh(btail, box(Vector3(0.06, 0.12, 0.012)), Vector3(0.05, -0.05, 0.03), bmat, Vector3(0.2, 0, -0.1))
	parts["bandTail"] = btail
	# chain + bone tag
	var chain := mesh(body, torus(0.17, 0.19), Vector3(0, 0.1, -0.31), silver, Vector3(1.05, 0, 0))
	chain.scale = Vector3(0.95, 0.95, 0.95)
	var tagp := _pivot(body, Vector3(0, -0.07, -0.43), "tag")
	mesh(tagp, box(Vector3(0.2, 0.07, 0.015)), Vector3.ZERO, silver)
	for side in [-1, 1]:
		var s := float(side)
		mesh(tagp, sphere(0.04), Vector3(s * 0.1, 0.02, 0.0), silver, Vector3.ZERO, Vector3(1.0, 1.0, 0.4))
		mesh(tagp, sphere(0.04), Vector3(s * 0.1, -0.02, 0.0), silver, Vector3.ZERO, Vector3(1.0, 1.0, 0.4))
	label(tagp, "OZ", Vector3(0, 0, -0.012), 0.09, Color(0.1, 0.1, 0.15), true)
	parts["tag"] = tagp
	# legs: 0 front-left, 1 front-right, 2 back-left, 3 back-right
	var idx := 0
	for z in [-0.22, 0.3]:
		for side in [-1, 1]:
			var s := float(side)
			var leg := _pivot(body, Vector3(s * 0.15, -0.1, z), "leg%d" % idx)
			mesh(leg, capsule(0.075, 0.2), Vector3(0, -0.06, 0), fur)
			var knee := _pivot(leg, Vector3(0, -0.13, 0), "knee%d" % idx)
			mesh(knee, capsule(0.058, 0.17), Vector3(0, -0.04, 0), fur)
			mesh(knee, sphere(0.07), Vector3(0, -0.12, -0.03), fur_dark, Vector3.ZERO, Vector3(1.0, 0.6, 1.2))
			parts["leg%d" % idx] = leg
			parts["knee%d" % idx] = knee
			idx += 1
	# tightly curled tail
	var tail := _pivot(body, Vector3(0, 0.17, 0.4), "tail")
	mesh(tail, torus(0.025, 0.075), Vector3(0, 0.06, 0.0), fur, Vector3(0, 0, PI / 2.0))
	mesh(tail, sphere(0.04), Vector3(0, 0.05, 0.0), fur_dark)
	parts["tail"] = tail
	root.set_meta("parts", parts)
	root.set_meta("rig", "dog")
	return root


# --------------------------------------------------------------- wheelchair
static func build_wheelchair() -> Node3D:
	var root := Node3D.new()
	var metal := mat(Color(0.25, 0.25, 0.3), 0.35)
	var cloth := mat(Color(0.12, 0.12, 0.14))
	mesh(root, box(Vector3(0.5, 0.06, 0.5)), Vector3(0, 0.5, 0), cloth)
	mesh(root, box(Vector3(0.5, 0.5, 0.06)), Vector3(0, 0.78, 0.25), cloth)
	for side in [-1, 1]:
		var s := float(side)
		mesh(root, torus(0.27, 0.3), Vector3(s * 0.3, 0.32, 0.05), metal, Vector3(0, 0, PI / 2.0))
		mesh(root, torus(0.2, 0.22), Vector3(s * 0.34, 0.32, 0.05), metal, Vector3(0, 0, PI / 2.0))  # push rim
		mesh(root, cyl(0.03, 0.03, 0.06), Vector3(s * 0.3, 0.32, 0.05), metal, Vector3(0, 0, PI / 2.0))  # hub
		mesh(root, sphere(0.06), Vector3(s * 0.22, 0.08, -0.32), metal)
		mesh(root, box(Vector3(0.04, 0.4, 0.04)), Vector3(s * 0.24, 0.3, -0.25), metal)
		mesh(root, box(Vector3(0.04, 0.04, 0.32)), Vector3(s * 0.26, 0.6, 0.0), metal)  # armrest
		mesh(root, box(Vector3(0.12, 0.03, 0.14)), Vector3(s * 0.12, 0.16, -0.4), metal)  # footplate
	return root


# ----------------------------------------------------------------- animation
## Procedural pose. `speed` horizontal m/s, `t` running clock, `airborne` for jumps.
## Idle / walk / run are blended from the smoothed speed, and the stride phase is
## advanced by distance travelled (phase += speed / stride length) so feet match
## the ground speed instead of sliding.
static func animate(model: Node3D, speed: float, t: float, airborne := false) -> void:
	if not model.has_meta("parts"):
		return
	var parts: Dictionary = model.get_meta("parts")
	var st: Dictionary = model.get_meta("anim", {"t": t, "phase": randf() * TAU, "speed": 0.0, "air": 0.0})
	var dt := clampf(t - float(st["t"]), 0.0, 0.1)
	st["t"] = t
	var s_smooth := lerpf(float(st["speed"]), speed, 1.0 - exp(-9.0 * dt))
	st["speed"] = s_smooth
	st["air"] = lerpf(float(st["air"]), 1.0 if airborne else 0.0, 1.0 - exp(-14.0 * dt))
	var dog: bool = model.get_meta("rig", "human") == "dog"
	var stride := (0.55 + s_smooth * 0.25) if dog else (0.9 + s_smooth * 0.35)
	var leg_len := 0.32 if dog else 0.9
	st["phase"] = fposmod(float(st["phase"]) + dt * TAU * s_smooth / maxf(stride, 0.3), TAU)
	model.set_meta("anim", st)
	var g := {
		"phase": st["phase"],
		"t": t,
		"gait": smoothstep(0.1, 1.2, s_smooth),
		"run": smoothstep(3.6, 6.5, s_smooth) if not dog else smoothstep(3.0, 6.0, s_smooth),
		"amp": asin(clampf(stride * 0.25 / leg_len, 0.0, 0.95)),
		"air": st["air"],
		"speed": s_smooth,
	}
	if dog:
		_animate_dog(parts, g)
	else:
		_animate_human(parts, g)


static func _animate_human(p: Dictionary, g: Dictionary) -> void:
	var ph: float = g["phase"]
	var t: float = g["t"]
	var gait: float = g["gait"]
	var run: float = g["run"]
	var air: float = g["air"]
	var amp: float = float(g["amp"]) * gait
	var torso: Node3D = p["torso"]
	var head: Node3D = p["head"]
	var breathe := sin(t * 2.2)
	var idle := 1.0 - gait
	torso.position.y = 0.94 + absf(sin(ph)) * (0.025 + run * 0.03) * gait + breathe * 0.004 * idle - air * 0.0
	torso.rotation.x = -(0.03 + run * 0.2) * gait - air * 0.1
	torso.rotation.y = sin(ph) * (0.08 + run * 0.08) * gait
	head.rotation.y = -torso.rotation.y * 0.8 + sin(t * 0.7) * 0.05 * idle
	head.rotation.x = -torso.rotation.x * 0.7 + breathe * 0.01
	for side in [0, 1]:
		var s := "L" if side == 0 else "R"
		var off := 0.0 if side == 0 else PI
		var sw := sin(ph + off)
		var leg_x := sw * amp
		var knee_x := -maxf(0.0, -cos(ph + off)) * (0.35 + run * 1.0) * gait - 0.02
		var arm_x := -sw * amp * 0.95 + breathe * 0.02 * idle
		var arm_z := -0.06 if side == 0 else 0.06
		var elbow_x := 0.15 + gait * 0.2 + run * 0.9
		# jump pose blends over the gait pose
		leg_x = lerpf(leg_x, 0.5 if side == 0 else -0.3, air)
		knee_x = lerpf(knee_x, -0.7 if side == 0 else -0.2, air)
		arm_x = lerpf(arm_x, -1.6, air)
		arm_z = lerpf(arm_z, -0.5 if side == 0 else 0.5, air)
		elbow_x = lerpf(elbow_x, 0.4, air)
		(p["leg" + s] as Node3D).rotation.x = leg_x
		(p["knee" + s] as Node3D).rotation.x = knee_x
		(p["arm" + s] as Node3D).rotation.x = arm_x
		(p["arm" + s] as Node3D).rotation.z = arm_z
		(p["elbow" + s] as Node3D).rotation.x = elbow_x
	if p.has("bandTail"):
		(p["bandTail"] as Node3D).rotation.z = sin(t * 7.0) * 0.18 * gait + 0.05
		(p["bandTail"] as Node3D).rotation.x = 0.1 + run * 0.4
	if p.has("pendant"):
		(p["pendant"] as Node3D).rotation.x = sin(ph * 2.0) * 0.12 * gait


static func _animate_dog(p: Dictionary, g: Dictionary) -> void:
	var ph: float = g["phase"]
	var t: float = g["t"]
	var gait: float = g["gait"]
	var run: float = g["run"]
	var amp: float = float(g["amp"]) * gait
	var idle := 1.0 - gait
	var body: Node3D = p["body"]
	var head: Node3D = p["head"]
	var breathe := sin(t * 2.6)
	body.position.y = 0.34 + absf(sin(ph)) * (0.02 + run * 0.03) * gait + breathe * 0.006 * idle
	body.rotation.x = sin(ph * 2.0) * (0.03 + run * 0.05) * gait
	body.rotation.z = sin(ph) * 0.05 * gait
	body.scale = Vector3(1.0, 1.0 + breathe * 0.012, 1.0 - breathe * 0.01)
	var snort := maxf(0.0, sin(t * 0.9)) * maxf(0.0, sin(t * 11.0)) * 0.06
	head.rotation.z = sin(t * 0.6) * 0.07 * idle
	head.rotation.x = 0.05 - sin(ph * 2.0) * 0.05 * gait + snort * idle
	for i in 4:
		var off := PI if i == 1 or i == 2 else 0.0
		(p["leg%d" % i] as Node3D).rotation.x = sin(ph + off) * amp
		(p["knee%d" % i] as Node3D).rotation.x = -maxf(0.0, -cos(ph + off)) * (0.5 + run * 0.5) * gait
	(p["earL"] as Node3D).rotation.z = 0.1 + sin(ph * 2.0 + 1.0) * 0.18 * gait
	(p["earR"] as Node3D).rotation.z = -0.1 - sin(ph * 2.0) * 0.18 * gait
	(p["tail"] as Node3D).rotation.y = sin(t * 9.0) * 0.5 * clampf(gait + 0.25, 0.0, 1.0)
	(p["bandTail"] as Node3D).rotation.z = sin(ph + 1.0) * 0.2 * gait + 0.05
	(p["tag"] as Node3D).rotation.x = sin(ph * 2.0) * 0.15 * gait
