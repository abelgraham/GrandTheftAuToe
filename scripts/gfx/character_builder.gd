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
const Contours := preload("res://scripts/gfx/character_contours.gd")
const HEAD_SIZE := .96

# ------------------------------------------------------------------ materials
static func mat(c: Color, rough := 0.85, emissive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.vertex_color_use_as_albedo = true  # contour lofts carry baked shading in COLOR
	if emissive:
		m.emission_enabled = true
		m.emission = c
	return m


const TILES := {
	"face": preload("res://assets/materials/wardrobe/face.res"),
	"canvas": preload("res://assets/materials/wardrobe/canvas.res"),
	"denim": preload("res://assets/materials/wardrobe/denim.res"),
	"leather": preload("res://assets/materials/wardrobe/leather.res"),
	"plaid": preload("res://assets/materials/wardrobe/plaid.res"),
	"tartan": preload("res://assets/materials/wardrobe/tartan.res"),
	"bandana": preload("res://assets/materials/wardrobe/bandana.res"),
	"hair": preload("res://assets/materials/wardrobe/hair.res"),
	"fur": preload("res://assets/materials/wardrobe/fur.res"),
	"knit": preload("res://assets/materials/wardrobe/knit.res"),
	"cap": preload("res://assets/materials/wardrobe/cap.res"),
}

static var _fabric_cache := {}


static func _fabric(id: String, tint: Color, u := 1.0, v := 1.0, roughness := .86) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s:%s" % [id, tint.to_html(), u, v, roughness]
	if not _fabric_cache.has(key):
		var m := mat(tint, roughness)
		m.albedo_texture = TILES[id]
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.uv1_scale = Vector3(u, v, 1)
		if id == "bandana":
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		# New pedestrians can have arbitrary colours. Live meshes retain their references.
		if _fabric_cache.size() >= 256:
			_fabric_cache.erase(_fabric_cache.keys()[0])
		_fabric_cache[key] = m
	return _fabric_cache[key]


static func plaid_mat() -> StandardMaterial3D:
	return _fabric("tartan", Color.WHITE, 5, 2.5)


static func bandana_mat() -> StandardMaterial3D:
	return _fabric("bandana", Color.WHITE, 6, 1)


static func _sleeve(material: Material) -> Material:
	var m := material as StandardMaterial3D
	if m and m.albedo_texture in [TILES.tartan, TILES.plaid]:
		return _fabric("tartan" if m.albedo_texture == TILES.tartan else "plaid", m.albedo_color, 2, 1.5)
	return material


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
	l.visibility_range_end = clampf(size * 180.0, 30.0, 220.0)   # beyond this the lettering is a couple of pixels tall
	if face_back:
		l.rotation.y = PI
	parent.add_child(l)
	return l


# Shared, cached resources for the detail passes (a crowd reuses them).
static var _mat_cache := {}
static var _mesh_cache := {}


static func _cm(c: Color, rough := 0.85) -> StandardMaterial3D:
	var k := "%s|%s" % [c.to_html(true), rough]
	if not _mat_cache.has(k):
		if _mat_cache.size() >= 512:
			_mat_cache.erase(_mat_cache.keys()[0])
		_mat_cache[k] = mat(c, rough)
	return _mat_cache[k]


static func _bx(x: float, y: float, z: float) -> BoxMesh:
	var k := "b%s,%s,%s" % [x, y, z]
	if not _mesh_cache.has(k):
		_mesh_cache[k] = box(Vector3(x, y, z))
	return _mesh_cache[k]


static func _sp(r: float) -> SphereMesh:
	var k := "s%s" % r
	if not _mesh_cache.has(k):
		var m := sphere(r)
		m.radial_segments = 10
		m.rings = 6
		_mesh_cache[k] = m
	return _mesh_cache[k]


static func _cy(rt: float, rb: float, h: float, seg := 12, caps := true) -> CylinderMesh:
	var k := "c%s,%s,%s,%s,%s" % [rt, rb, h, seg, caps]
	if not _mesh_cache.has(k):
		_mesh_cache[k] = cyl(rt, rb, h, seg, caps)
	return _mesh_cache[k]


static func _lens_cm() -> StandardMaterial3D:
	if not _mat_cache.has("lens"):
		var m := mat(Color(0.75, 0.88, 0.95, 0.28), 0.1)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_cache["lens"] = m
	return _mat_cache["lens"]


static func _pivot(parent: Node3D, pos: Vector3, pname := "") -> Node3D:
	var p := Node3D.new()
	p.position = pos
	if pname != "":
		p.name = pname
	parent.add_child(p)
	return p


# ------------------------------------------------------------- skinned body (PedMesh / PedPaint)
## Master switch: false keeps the old rigid-part dolls (also the automatic fallback if PedMesh/PedPaint fail).
static var use_skinned := true  # skinned PS2 peds (PedMesh/PedPaint/SkeletonDriver)
const HEAD_FIT := 0.56
static var _skin_mats := {}


static func _meshes_of(n: Node, out: Array = []) -> Array:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes_of(c, out)
	return out


## Marks every mesh under `root` that is not in `before` as old rigid body (hidden; freed once the skinned body is in).
static func _kill_since(root: Node3D, before: Array) -> void:
	for m in _meshes_of(root):
		if not before.has(m):
			(m as Node3D).visible = false
			(m as Node).set_meta("old_body", true)


## Skins the model; on success frees the marked old body meshes, on failure shows them again (old rigid doll).
static func _finish_skin(root: Node3D, parts: Dictionary, traits: Dictionary, spec: Dictionary, preset := "") -> bool:
	var ok := _skin_model(root, parts, traits, spec, preset)
	for m in _meshes_of(root):
		if (m as Node).has_meta("old_body"):
			if ok:
				(m as Node).get_parent().remove_child(m)
				(m as Node).free()
			else:
				(m as Node3D).visible = true
	return ok


static func _script(path: String) -> Variant:
	if not ResourceLoader.exists(path):
		return null
	return load(path)


## Pivot transform in model space (rest pose; the model root itself excluded).
static func _rest_xf(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur := n
	while cur != null and cur != root:
		xf = cur.transform * xf
		cur = cur.get_parent() as Node3D
	return xf


## Replaces the rigid body with a skinned one. `traits` for PedMesh, `spec` for PedPaint, `preset` for heroes.
## Returns true on success. The pivot tree stays (invisible, mesh-less) as the animation source; remaining
## visible meshes (hair, hats, glasses, pendant, backpack...) move to BoneAttachment3D nodes.
## On any failure returns false and the caller keeps the old rigid model (nothing was freed in that case).
static func _skin_model(root: Node3D, parts: Dictionary, traits: Dictionary, spec: Dictionary, preset := "") -> bool:
	if not use_skinned:
		return false
	if _skin_ubc(root, parts, traits, spec, preset):
		return true
	var pm: Variant = _script("res://scripts/gfx/ped_mesh.gd")
	var pp: Variant = _script("res://scripts/gfx/ped_paint.gd")
	var drv: Variant = _script("res://scripts/gfx/skeleton_driver.gd")
	if pm == null or pp == null or drv == null:
		return false
	var built: Variant = pm.build(traits)
	if not (built is Dictionary) or not built.has("skeleton") or not built.has("instance"):
		return false
	var skel: Skeleton3D = built["skeleton"]
	var inst: MeshInstance3D = built["instance"]
	var key := ("preset:" + preset) if preset != "" else ("spec:" + var_to_str(spec))
	if not _skin_mats.has(key):
		var atlas: Variant = pp.atlas(pp.preset(preset) if preset != "" else spec)
		if atlas == null:
			return false
		var m := StandardMaterial3D.new()
		m.albedo_texture = atlas
		m.vertex_color_use_as_albedo = true
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.roughness = 0.9
		_skin_mats[key] = m
	inst.material_override = _skin_mats[key]
	if skel.get_parent() == null:
		root.add_child(skel)
	if inst.get_parent() == null:
		skel.add_child(inst)
	skel.name = "Skeleton"
	# part -> [bone, anchor in model space, scale]: the old dolls are ~15% taller with a cartoon head (0.41 m vs 0.23 m),
	# so hair/hats/glasses are fitted onto the realistic head by this transform (tune here after looking at shots).
	var hk := float(root.get_meta("head_scale", HEAD_SIZE)) / HEAD_SIZE
	var attach := {"head": ["Head", Vector3(0, 1.652, 0.0), Vector3(0.44, 0.52, 0.5) * hk],
		"torso": ["Chest", Vector3(0, 0.95, 0), Vector3(0.7, 0.95, 0.78)],
		"elbowR": ["LowerArm_R", Vector3.ZERO, Vector3.ONE], "elbowL": ["LowerArm_L", Vector3.ZERO, Vector3.ONE]}
	for k in attach:
		if not parts.has(k):
			continue
		var piv: Node3D = parts[k]
		var bi := skel.find_bone(attach[k][0])
		if bi < 0:
			continue
		var movers: Array = []
		for c in piv.get_children():
			if c is MeshInstance3D or c.name in ["bandTail", "pendant"]:
				movers.append(c)
		if movers.is_empty():
			continue
		var ba := BoneAttachment3D.new()
		ba.name = "Att_" + k
		ba.bone_name = attach[k][0]
		skel.add_child(ba)
		var holder := Node3D.new()
		holder.name = "Holder"
		var anchor: Vector3 = attach[k][1]
		if k.begins_with("elbow"):
			anchor = skel.get_bone_global_rest(bi).origin
		holder.transform = skel.get_bone_global_rest(bi).affine_inverse() * Transform3D(Basis.from_scale(attach[k][2]), anchor)
		ba.add_child(holder)
		for c in movers:
			piv.remove_child(c)
			holder.add_child(c)
	var d: Node = drv.new()
	d.name = "SkeletonDriver"
	root.add_child(d)
	d.setup(root, skel, parts)
	root.set_meta("skeleton", skel)
	root.set_meta("skinned", true)
	root.set_meta("tris", int(built.get("tris", 0)))
	return true


## Preferred body: CC0 Quaternius universal characters, dressed by shader. Hats, hair, glasses and jewellery built by
## the old builder ride on bone attachments.
static func _skin_ubc(root: Node3D, parts: Dictionary, traits: Dictionary, spec: Dictionary, preset: String) -> bool:
	var look := spec
	if preset != "":
		var pp: Variant = _script("res://scripts/gfx/ped_paint.gd")
		if pp != null:
			look = pp.preset(preset)
	if preset == "aaron":
		look = look.duplicate(true)
		look["top"]["color"] = Color(0.05, 0.05, 0.055)
		look["top"]["color2"] = Color(0.42, 0.42, 0.43)
		look["skin"] = Color(0.86, 0.64, 0.54)
		look["bottom"]["color"] = Color(0.085, 0.11, 0.17)   # dark jeans, black boots
		look["shoes"]["color"] = Color(0.045, 0.04, 0.042)
		look["shoes"]["sole"] = Color(0.02, 0.018, 0.018)
		look["stubble"] = 0.55
		look["hair"] = {"color": Color(0.085, 0.055, 0.04), "style": "buzz"}
		look["top"]["pattern"] = "plaid"
	var skel := UbcBody.apply(root, parts, bool(traits.get("female", false)), look, String(traits.get("build", "average")), preset == "aaron")
	if skel == null:
		return false
	if traits.get("rotund", false):
		var body_root: Node3D = skel
		while body_root.get_parent() != root:
			body_root = body_root.get_parent()
		(body_root as Node3D).scale *= Vector3(1.22, 0.97, 1.3)
	_dress_head(root, skel, parts, bool(traits.get("female", false)), look, preset, int(traits.get("seed", 1)))
	var to_model := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var attach := {"torso": ["spine_03", Vector3(0, 0.95, -0.01), Vector3(0.7, 0.95, 0.85)]}
	for k in attach:
		var piv: Node3D = parts.get(k)
		var bi := skel.find_bone(attach[k][0])
		if piv == null or bi < 0:
			continue
		var movers: Array = []
		for c in piv.get_children():
			if c.name == "pendant" and preset == "aaron":
				(c as Node3D).scale *= 0.72
			if not (c as Node3D).visible:
				continue
			if c.name == "pendant":
				movers.append(c)
			elif c is MeshInstance3D:
				c.visible = false  # old scarf / tie / strap blocks were sized for the doll torso
		var ba := BoneAttachment3D.new()
		ba.name = "Att_" + k
		ba.bone_name = attach[k][0]
		skel.add_child(ba)
		var holder := Node3D.new()
		holder.name = "Holder"
		holder.transform = skel.get_bone_global_rest(bi).affine_inverse() * to_model.affine_inverse() \
			* Transform3D(Basis.from_scale(attach[k][2]), attach[k][1])
		ba.add_child(holder)
		for c in movers:
			piv.remove_child(c)
			holder.add_child(c)
	var prints := Footprints.new()
	prints.name = "Footprints"
	prints.model = root
	root.add_child(prints)
	var d := UbcDriver.new()
	d.name = "SkeletonDriver"
	root.add_child(d)
	d.setup(root, skel, parts)
	root.set_meta("skeleton", skel)
	root.set_meta("skinned", true)
	_lighten(skel)
	if preset == "aaron":
		root.name = "AaronModel"
		_weigh_skeleton(root, 0.0)   # his everyday size, before a single basket of curds
	return true


## Hair, hat and glasses of a dressed body. Everything comes from tools/blender/build_headwear.py, fitted to the real
## head: under a hat the hair is the flattened "under_" twin, so neither can poke through the other.
static func _dress_head(root: Node3D, skel: Skeleton3D, parts: Dictionary, female: bool, look: Dictionary,
		preset: String, seed_value: int) -> void:
	# the doll tree's blocky face, hair and hat are only the fallback for a missing body
	for c in (parts["head"] as Node3D).get_children():
		if c is MeshInstance3D or c.name == "bandTail":
			(c as Node3D).visible = false
	var sex := "Female" if female else "Male"
	var hair: Dictionary = look.get("hair", {})
	var hair_col: Color = hair.get("color", Color(0.3, 0.19, 0.1))
	if preset == "aaron":
		for c in (parts["torso"] as Node3D).get_children():
			if c is MeshInstance3D or c.name == "pendant":
				(c as Node3D).visible = false
		UbcBody.wear_headwear(skel, sex, "bandana", {"bandana": UbcBody._piece_material("bandana", sex, look)})
		for piece in ["hair_short", "glasses", "chain"]:
			UbcBody.wear_piece(skel, piece, look)
		return
	var t: Dictionary = root.get_meta("look", {})
	var hat: Color = root.get_meta("hat_col", Color(0, 0, 0, 0))
	var style := String(t.get("hat_style", "")) if hat.a > 0.0 and bool(t.get("hat_on", true)) else ""
	if style == "cap" and t.get("role", "") == "cheeto":
		style = "stoneys"
	var cut := String(hair.get("style", "short"))
	if preset == "johnny":
		cut = "buzz"
		hair_col = Color(0.22, 0.13, 0.07)
	if cut != "bald":
		# a bare "balding" head wears the flattened hair too: that leaves the horseshoe round the sides
		var flat := style != "" or cut == "balding"
		if cut == "mohawk" and not flat:
			cut = "buzz"
			UbcBody.wear_headwear(skel, sex, "mohawk", {"hair": _cm(Color(0.8, 0.15, 0.45) if seed_value % 2 == 0 else hair_col)})
		UbcBody.add_hair(skel, female, hair_col, cut, seed_value, flat)
	if style != "":
		var text := Appearance.CHEETO_ORANGE if style == "stoneys" else Color(0.95, 0.16, 0.1)
		var cloth := _fabric("knit" if style in ["beanie", "toque"] else "cap", hat)
		UbcBody.wear_headwear(skel, sex, style, {"main": cloth, "dark": _cm(hat.darkened(0.25)),
			"light": _cm(hat.lightened(0.35)), "text": _cm(text, 0.7), "metal": _cm(SILVER, 0.2)})
	var glasses := String(t.get("glasses", "none"))
	if glasses != "none":
		var shades := glasses == "shades"
		UbcBody.wear_headwear(skel, sex, "glasses_sun" if shades else "glasses_" + glasses,
			{"dark": _cm(Color(0.08, 0.08, 0.09) if shades else Color(0.3, 0.2, 0.13), 0.3), "lens": _cm(Color(0.05, 0.06, 0.08), 0.15)})


## Draw-call budget for a dressed body: eyes, brows, trims and trinkets cast no visible shadow of their own
## (each caster is one more draw per shadow split) and are too small to see across the street.
static func _lighten(skel: Skeleton3D) -> void:
	for n in skel.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var nm := String(mi.name)
		var tiny := nm.begins_with("Eye") or nm.contains("_trim") or nm.contains("_cuffs") \
			or nm.begins_with("glasses") or nm in ["chain", "parka_extra"]
		if not tiny and mi.skin == null and not nm.begins_with("Shoe"):
			tiny = mi.mesh.get_aabb().size.length() * mi.scale.x < 0.3
		if tiny:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 28.0


# ------------------------------------------------------------- humanoid rig
## Shared jointed body. Returns {root, parts, head, torso}. Caller adds a face/hair/outfit.
static func _humanoid(shirt: Material, pants: Material, shoes: Material, skin: Material, sleeve_len := 1.0, opt := {}) -> Dictionary:
	var hand_mat: Material = opt.get("hand", skin)
	var fore_mat: Material = opt.get("forearm", _sleeve(shirt))
	var sole_mat: Material = opt.get("sole", _cm(Color(0.8, 0.8, 0.78), 0.9))
	var upper_mat: Material = opt.get("upper", _sleeve(shirt))
	var bulk: float = opt.get("bulk", 1.0)  # puffy sleeves
	var mitten: bool = opt.get("mitten", false)
	var root := Node3D.new()
	var parts := {}
	var torso := _pivot(root, Vector3(0, 0.94, 0), "torso")
	parts["torso"] = torso
	# pelvis stays with the torso so the hips twist with the chest
	mesh(torso, Contours.shape("hip"), Vector3.ZERO, pants)
	mesh(torso, Contours.shape("shirt"), Vector3.ZERO, shirt)
	mesh(torso, _cy(0.077, 0.094, 0.148), Vector3(0, 0.652, 0), skin)
	if opt.get("belt", false):
		var bm: Material = opt.get("belt_mat", _cm(Color(0.12, 0.09, 0.07), 0.6))
		mesh(torso, _cy(.25, .241, .05, 18), Vector3(0, -.005, 0), bm, Vector3.ZERO, Vector3(1, 1, .67))
		mesh(torso, _bx(0.07, 0.055, 0.02), Vector3(0, -0.005, -0.165), _cm(SILVER, 0.25))  # buckle
	for side in [-1, 1]:
		var s := float(side)
		var tag := "L" if side < 0 else "R"
		var arm := _pivot(torso, Vector3(s * 0.32, 0.56, 0), "arm" + tag)
		mesh(arm, Contours.shape("arm"), Vector3(-s * .03, -.026, 0), upper_mat, Vector3(0, 0, .064 * s), Vector3(bulk, 1, bulk))
		var elbow := _pivot(arm, Vector3(0, -0.3, 0), "elbow" + tag)
		mesh(elbow, Contours.shape("forearm"), Vector3.ZERO, fore_mat, Vector3.ZERO, Vector3(bulk, sleeve_len, bulk))
		if fore_mat != skin:
			mesh(elbow, _cy(.059, .055, .043), Vector3(0, -.264, 0), opt.get("cuff", fore_mat), Vector3.ZERO, Vector3(bulk, 1, bulk))
		var hand := mesh(elbow, Contours.shape("palm"), Vector3.ZERO, hand_mat)
		if mitten:
			hand.scale = Vector3(1.42, 1.025, 1.22)
		if mitten:
			mesh(elbow, sphere(0.04), Vector3(s * -0.07, -0.33, -0.035), hand_mat, Vector3.ZERO, Vector3(0.8, 1.2, 0.9))  # thumb pocket
		else:
			mesh(elbow, _sp(.028), Vector3(s * -.036, -.351, -.044), hand_mat, Vector3(.4, 0, 0), Vector3(.75, 1.5, .88))
			mesh(elbow, _sp(.03), Vector3(s * .004, -.4, -.004), hand_mat, Vector3(.08, 0, 0), Vector3(.82, 1.42, .66))  # finger block
		parts["arm" + tag] = arm
		parts["elbow" + tag] = elbow
		var leg := _pivot(root, Vector3(s * 0.115, 0.94, 0), "leg" + tag)
		mesh(leg, Contours.shape("thigh"), Vector3.ZERO, pants)
		var knee := _pivot(leg, Vector3(0, -0.44, 0), "knee" + tag)
		mesh(knee, Contours.shape("calf"), Vector3.ZERO, pants)
		var toe_out := Vector3(0, -.08 * s, 0)
		mesh(knee, Contours.shape("shoe"), Vector3.ZERO, shoes, toe_out)
		mesh(knee, Contours.shape("sole"), Vector3.ZERO, sole_mat, toe_out)
		mesh(knee, _sp(.05), Vector3(s * .0, -.44, -.165), shoes, Vector3(0, -.08 * s, 0), Vector3(1.4, .62, 1.0))  # toe cap
		if opt.get("boots", false):
			mesh(knee, _cy(0.092, 0.1, 0.2, 8), Vector3(0, -0.36, 0.0), shoes)  # boot shaft
		parts["leg" + tag] = leg
		parts["knee" + tag] = knee
	var head := _pivot(torso, Vector3(0, .874, -.026), "head")
	head.scale = Vector3.ONE * float(opt.get("head", HEAD_SIZE))
	parts["head"] = head
	return {"root": root, "parts": parts, "head": head, "torso": torso}


static var _paint_cache := {}


## Painted face decal (brows/eye sockets/nasolabial lines/lips/cheeks/stubble) on a thin curved quad.
static func _paint_tex(skin: Color, lip: Color, stubble: float, age: float, rosy: float) -> ImageTexture:
	var key := "%s|%s|%s|%s|%s" % [skin.to_html(), lip.to_html(), stubble, age, rosy]
	if _paint_cache.has(key):
		return _paint_cache[key]
	var W := 128
	var H := 128
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var dark := skin.darkened(.45)
	var blush := skin.lerp(Color(.85, .3, .3), .5)
	for y in H:
		for x in W:
			var u := (x + .5) / W * 2.0 - 1.0  # -1..1 across
			var v := (y + .5) / H * 2.0 - 1.0  # -1..1 down
			var c := Color(0, 0, 0, 0)
			var au := absf(u)
			# eye sockets / upper-lid shadow
			var e := Vector2(au - .38, v + .12)
			var sock := clampf(1.0 - (e.x * e.x / .06 + e.y * e.y / .018), 0, 1)
			c = _over(c, Color(dark.r, dark.g, dark.b, sock * .55))
			# nose-side shadow and nostril area
			var ns := clampf(1.0 - (pow(au - .17, 2) / .008 + pow(v - .18, 2) / .03), 0, 1)
			c = _over(c, Color(dark.r, dark.g, dark.b, ns * .35))
			# nasolabial lines
			var line_x := .22 + (v - .15) * .55
			var nl := clampf(1.0 - absf(au - line_x) / .035, 0, 1) * clampf(1.0 - absf(v - .3) / .22, 0, 1)
			c = _over(c, Color(dark.r, dark.g, dark.b, nl * (.3 + age * .4)))
			# cheeks
			var ch := clampf(1.0 - (pow(au - .52, 2) / .04 + pow(v - .22, 2) / .035), 0, 1)
			c = _over(c, Color(blush.r, blush.g, blush.b, ch * (.18 + rosy * .35)))
			# lips
			var lp := clampf(1.0 - (u * u / .045 + pow(v - .52, 2) / .0035), 0, 1)
			c = _over(c, Color(lip.r, lip.g, lip.b, lp * .85))
			var lu := clampf(1.0 - (u * u / .03 + pow(v - .6, 2) / .003), 0, 1)
			c = _over(c, Color(lip.r, lip.g, lip.b, lu * .6))
			# lip crease + chin shadow
			c = _over(c, Color(dark.r, dark.g, dark.b, clampf(1.0 - absf(v - .555) / .02, 0, 1) * clampf(1.0 - au / .3, 0, 1) * .7))
			c = _over(c, Color(dark.r, dark.g, dark.b, clampf(1.0 - pow(v - .98, 2) / .02, 0, 1) * .35))
			# brow-furrow / forehead age lines
			if age > 0.0 and v < -.55 and v > -.85 and int((v + 1) * 40) % 3 == 0:
				c = _over(c, Color(dark.r, dark.g, dark.b, age * .22 * clampf(1.0 - au, 0, 1)))
			# stubble / shadow around mouth and jaw
			if stubble > 0.0:
				var reg := clampf((v - .25) / .2, 0, 1) * clampf(1.0 - maxf(v - .95, 0.0) / .1, 0, 1) * clampf(1.4 - au * .9, 0, 1)
				var nz := fposmod(sin(x * 12.9898 + y * 78.233) * 43758.5453, 1.0)
				if nz < .55:
					c = _over(c, Color(.12, .1, .1, reg * stubble * .35))
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_paint_cache[key] = tex
	return tex


static func _over(a: Color, b: Color) -> Color:
	var ao := b.a + a.a * (1.0 - b.a)
	if ao <= 0.0:
		return Color(0, 0, 0, 0)
	var ca := Vector3(a.r, a.g, a.b) * a.a * (1.0 - b.a) + Vector3(b.r, b.g, b.b) * b.a
	ca /= ao
	return Color(ca.x, ca.y, ca.z, ao)


static var _paint_mats := {}


static func _face_paint(head: Node3D, skin: Color, lip: Color, stubble := 0.0, age := 0.0, rosy := 0.4) -> void:
	if use_skinned:
		return   # skinning frees this shell, and painting its texture per pixel cost ~110 ms per person
	var tex := _paint_tex(skin, lip, stubble, age, rosy)
	if not _paint_mats.has(tex):
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = .9
		m.vertex_color_use_as_albedo = false
		_paint_mats[tex] = m
	# a face-wrapping shell: reuse the face loft scaled out a hair, UV-mapped from front
	var mi := mesh(head, _face_shell(), Vector3(0, 0, 0), _paint_mats[tex], Vector3.ZERO, Vector3(1.012, 1.0, 1.02))
	mi.name = "FacePaint"


static func _face_shell() -> ArrayMesh:
	if _mesh_cache.has("faceshell"):
		return _mesh_cache["faceshell"]
	# front-projected patch on the face loft: x in [-.17,.17], y in [-.2,.17]
	var rows := Contours.SHAPES["face"] as Array
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 20
	var ny := 24
	for j in ny + 1:
		var v := float(j) / ny
		var y := lerpf(.04, -.2, v)  # up to down
		var row := _face_row(rows, y)
		for i in nx + 1:
			var u := float(i) / nx
			var x := lerpf(-1.0, 1.0, u) * row.y * .86
			var k := clampf(absf(x) / row.y, 0, .999)
			var z := row.w - row.z * pow(1.0 - pow(k, 2.0 / .84), .84 / 2.0) - .0015
			# uv: v 0 at brow row (-.12 -> eyes at v=.38) ; map y .06..-.2 to -1..1
			st.set_uv(Vector2(u, inverse_lerp(.06, -.2, y)))
			st.add_vertex(Vector3(x, y, z))
			if j > 0 and i > 0:
				var q := j * (nx + 1) + i
				for idx in [q - nx - 2, q - nx - 1, q, q, q - 1, q - nx - 2]:
					st.add_index(idx)
	st.generate_normals()
	var m := st.commit()
	_mesh_cache["faceshell"] = m
	return m


static func _face_row(rows: Array, y: float) -> Vector4:
	var best: Vector4 = rows[0]
	for r in range(rows.size() - 1):
		var a: Vector4 = rows[r]
		var b: Vector4 = rows[r + 1]
		if y >= a.x and y <= b.x:
			return a.lerp(b, inverse_lerp(a.x, b.x, y))
	return best


static func _face(head: Node3D, skin: StandardMaterial3D, eye_y := 0.02) -> void:
	mesh(head, Contours.shape("face"), Vector3.ZERO, _fabric("face", skin.albedo_color))
	_face_paint(head, skin.albedo_color, skin.albedo_color.darkened(.3).lerp(Color(.65, .25, .25), .45), 0.0, .15, .5)
	mesh(head, Contours.shape("nose"), Vector3.ZERO, skin)
	for s in [-1.0, 1.0]:
		mesh(head, _sp(.04), Vector3(s * .177, -.018, 0), skin, Vector3.ZERO, Vector3(.55, 1.16, .75))
		_eye(head, s, eye_y, _cm(Color(.2, .27, .19), .25))


static func _eye(head: Node3D, side: float, y: float, iris: Material) -> void:
	var tilt := Vector3(0, -side * .32, 0)
	mesh(head, _sp(.03), Vector3(side * .07, y, -.167), _cm(Color(.96, .94, .89), .4), tilt, Vector3(1.1, .57, .38))
	mesh(head, _sp(.017), Vector3(side * .068, y, -.179), iris, tilt, Vector3(.84, .92, .43))
	mesh(head, _sp(.01), Vector3(side * .07, y, -.186), _cm(Color(.05, .04, .03), .15), tilt, Vector3(.84, 1, .36))


## Aaron: glasses, swept brown hair, black paisley bandana, dark plaid flannel,
## chain with a big "MN" pendant, and an MN ring.
static func build_aaron() -> Node3D:
	var skin := _cm(Color(.93, .74, .62))
	var plaid := plaid_mat()
	var jeans := _fabric("denim", Color(.16, .198, .275))
	var boots := _fabric("leather", Color(.158, .111, .088), 2, 1, .55)
	var silver := mat(SILVER, 0.25)
	var h := _humanoid(plaid, jeans, boots, skin, 1.0, {"belt": true, "boots": true, "belt_mat": mat(Color(0.25, 0.15, 0.08), 0.5)})
	var root: Node3D = h["root"]
	root.name = "AaronModel"
	var parts: Dictionary = h["parts"]
	var head: Node3D = h["head"]
	var torso: Node3D = h["torso"]
	_kill_since(root, [])
	_face(head, skin, 0.02)
	_kill_since(root, [])
	var hair_mat := _fabric("hair", Color(.35, .219, .131), 2)
	var hair := mesh(head, sphere(0.19), Vector3(0, 0.065, 0.02), hair_mat)
	hair.scale = Vector3(1.0, 0.9, 1.0)  # covers the crown and the back of the head down to the nape
	mesh(head, _sp(.168), Vector3(0, -.012, .077), hair_mat, Vector3.ZERO, Vector3(1.01, .89, .81))
	mesh(head, _sp(.15), Vector3(-.018, .17, -.085), hair_mat, Vector3(-.3, 0, .12), Vector3(1.05, .38, .55))  # swept fringe
	for side in [-1, 1]:
		mesh(head, _sp(.06), Vector3(side * .17, .034, -.046), hair_mat, Vector3.ZERO, Vector3(.32, 1, .62))  # sideburns
		mesh(head, _sp(.05), Vector3(side * .071, .073, -.172), hair_mat, Vector3(0, -side * .28, side * .126), Vector3(1, .17, .24))  # brows
	# bandana: band, knot at his right (+X) and two trailing tails
	var bmat := bandana_mat()
	mesh(head, cyl(0.2, 0.214, 0.09, 14, false), Vector3(0, 0.1, 0.0), bmat, Vector3(0.18, 0, 0))
	mesh(head, _sp(.05), Vector3(0.2, 0.12, 0.04), bmat, Vector3(0, 0.3, 0.3))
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
		mesh(head, box(Vector3(0.012, 0.012, 0.3)), Vector3(s * .167, .04, -.054), frame, Vector3(0, s * .067, 0))  # temple arm
	mesh(head, box(Vector3(0.04, 0.01, 0.012)), Vector3(0, 0.04, -0.205), frame)  # bridge
	var b_sm := _meshes_of(root)
	mesh(head, _sp(.05), Vector3(.009, -.104, -.176), mat(Color(.51, .247, .212)), Vector3(0, 0, .082), Vector3(1, .115, .14))  # smirk
	_kill_since(root, b_sm)
	# clean-shaven (no beard, moustache or stubble)
	# black tee under the flannel, chest pocket, rolled cuffs, wrist band
	var b_cl := _meshes_of(root)
	var black := mat(Color(0.05, 0.05, 0.06))
	mesh(torso, _cy(.105, .134, .064, 16), Vector3(0, .634, .006), plaid)
	mesh(torso, Contours.panel("tee"), Vector3.ZERO, black)
	mesh(torso, Contours.panel("pocket"), Vector3.ZERO, plaid)
	for side in [-1, 1]:
		var el: Node3D = parts["elbowR" if side > 0 else "elbowL"]
		mesh(el, cyl(0.066, 0.066, 0.045), Vector3(0, -0.2, 0), plaid)  # rolled cuff
	mesh(parts["elbowL"], cyl(0.064, 0.064, 0.03), Vector3(0, -0.3, 0), black)  # wrist band
	# flannel collar + buttons
	for side in [-1, 1]:
		var s := float(side)
		mesh(torso, box(Vector3(0.14, 0.09, 0.03)), Vector3(s * 0.08, 0.62, -0.13), plaid, Vector3(0.3, 0, s * -0.5))
	for i in 3:
		mesh(torso, sphere(0.012), Vector3(0, 0.52 - i * 0.17, -0.148), silver)
	_kill_since(root, b_cl)  # tee, pocket, cuffs, collar, buttons: painted on the skinned body
	# chain + MN pendant on the chest
	var chain := mesh(torso, torus(.165, .18), Vector3(0, .591, -.043), silver, Vector3(-.57, 0, 0))
	chain.scale = Vector3(1.0, 1.0, 0.8)
	chain.visible = false  # skinned: halo ring floated around the neck; the pendant cord is enough
	var pend := _pivot(torso, Vector3(0, .412, -.161), "pendant")
	mesh(pend, box(Vector3(.023, .13, .015)), Vector3(0, .135, 0), silver)
	mesh(pend, box(Vector3(0.26, 0.22, 0.03)), Vector3(0, 0, 0.0), silver)
	mesh(pend, box(Vector3(0.28, 0.03, 0.035)), Vector3(0, 0.11, 0.0), mat(Color(0.95, 0.97, 1.0), 0.15))
	label(pend, "MN", Vector3(0, 0, -0.02), 0.2, Color(0.1, 0.1, 0.18), true)
	pend.scale = Vector3(.5, .5, .7) if use_skinned else Vector3(.64, .64, .85)
	parts["pendant"] = pend
	# MN ring on the right hand
	var elbow_r: Node3D = parts["elbowR"]
	var ring_m := mesh(elbow_r, torus(0.02, 0.036), Vector3(0.0, -0.33, -0.02), silver, Vector3(PI / 2.0, 0, 0))
	if use_skinned:
		ring_m.visible = false  # floated off the hand on the skinned rig
	root.set_meta("parts", parts)
	root.set_meta("rig", "human")
	_finish_skin(root, parts, {"build": "heavy", "shoulder": 0.75, "height": 1.0, "female": false, "age": 0.3, "role": "aaron"}, {}, "aaron")
	return root


## Traits for PedMesh derived from the Appearance roll. Body height/width scaling stays on the model root
## (see build_person), so PedMesh gets height 1.0 and only the build name and the gender/age hints.
static func _ped_traits(t: Dictionary, seed_value: int) -> Dictionary:
	var hs: String = t["hair"]
	var female: bool = t["facial"] == "none" and ((hash(seed_value) % 2 == 0 and t["role"] in ["ped", "patron", "clerk"]) or hs in ["bun", "ponytail"])
	return {"build": {"slim": "thin", "avg": "average", "stocky": "heavy", "big": "heavy", "tall": "athletic", "short": "average"}.get(t["build"], "average"), "height": 1.0, "female": female, "age": 0.7 if t["hair_col"].s < 0.2 else 0.3, "role": t["role"], "seed": seed_value}


static func _ped_spec(t: Dictionary, shirt: Color, pants: Color, hat: Color, shoe: Color, outfit: String, role: String, seed_value: int) -> Dictionary:
	var kind: String = {"shirt": "tee", "tee": "tee", "polo": "tee", "cheeto": "hoodie", "bartender": "tee", "vneck": "tee", "jacket": "coat",
		"vest": "puffer", "parka": "parka", "hoodie": "hoodie", "flannel": "flannel", "sweater": "sweater", "police": "coat"}.get(outfit, "tee")
	var pattern := "plaid" if kind == "flannel" else "plain"
	var logo := ""
	var c2 := shirt.lightened(0.5)
	if role == "police":
		pattern = "logo"
		logo = "POLICE"
		c2 = Color(0.85, 0.75, 0.3)
	var skin: Color = t["skin"]
	var mouth_i: float = {"flat": 0.5, "smile": 0.8, "frown": 0.2, "open": 0.5}.get(t["mouth"], 0.5)
	var gl: String = {"none": "", "round": "round", "square": "square", "shades": "sun"}.get(t["glasses"], "")
	var stub := 0.7 if t["facial"] in ["moustache", "beard", "trim", "goatee"] else 0.0
	var boots: bool = t["boots"] or role == "police"
	return {"skin": skin,
		"face": {"eye_color": t["iris"], "brow": (t["hair_col"] as Color).darkened(0.2), "brow_thick": clampf((float(t["brow"]) - 0.7) / 0.8, 0.0, 1.0),
			"nose": clampf((float(t["nose"]) - 0.8) / 0.5, 0.0, 1.0), "mouth": mouth_i,
			"lip": skin.darkened(0.3).lerp(Color(0.65, 0.25, 0.25), 0.45), "age": 0.8 if (t["hair_col"] as Color).s < 0.2 else 0.3,
			"stubble": stub, "freckles": 0.0, "blush": 0.3, "glasses": gl},
		"hair": {"color": t["hair_col"], "style": t["hair"]},
		"top": {"kind": kind, "color": shirt, "color2": c2, "pattern": pattern, "logo_text": logo},
		"bottom": {"kind": "slacks" if role == "police" else "jeans", "color": pants},
		"shoes": {"kind": "boots" if boots else "sneakers", "color": shoe, "sole": Color(0.1, 0.09, 0.08)},
		"gloves": (t["mitten_col"] if t["mitten"] else Color(0.08, 0.08, 0.09)) if t["gloves"] else false,
		"scarf": t["scarf_col"] if t["scarf"] else null}


const TAG_NAMES := ["ANNA", "BOB", "CARL", "DEE", "ED", "FAYE", "GUS", "HAL", "IVY", "JO", "KIM", "LEO"]


## Generic townsperson / cop / clerk. `hat` alpha 0 = no hat. Optional `seed_value` (>= 0) makes the
## whole look deterministic; with the default (-1) it is derived from the colours so existing call
## sites get stable variety. `role` overrides the guess ("ped", "police", "clerk", "cook", "bartender",
## "patron", "cheeto", "johnny"). Roles johnny and cheeto fix their own clothes and colours.
static func build_person(shirt: Color, pants: Color, hat: Color = Color(0, 0, 0, 0), skin_col := Color(0.9, 0.72, 0.6), seed_value := -1, role := "") -> Node3D:
	if role == "":
		role = Appearance.guess_role(shirt, pants, hat)
	if role == "johnny":  # owner's look, regardless of the colour arguments
		shirt = Color(0.78, 0.2, 0.18)
		pants = Color(0.1, 0.1, 0.12)
		hat = Color(0.04, 0.04, 0.05)
		skin_col = Color(0.96, 0.77, 0.69)
		seed_value = 1337
	elif role == "cheeto":  # Stoney's owner
		shirt = Appearance.CHEETO_ORANGE
		pants = Color(0.16, 0.2, 0.3)
		hat = Color(0.3, 0.17, 0.1)
		skin_col = Color(0.93, 0.68, 0.55)
		seed_value = 777
	if seed_value < 0:
		seed_value = Appearance.seed_from(shirt, pants, hat, skin_col)
	var t := Appearance.roll(seed_value, role, hat, skin_col)
	if role == "bartender":  # work shirt: white with a black vest, or a black tee
		shirt = Color(0.9, 0.9, 0.87) if int(t["bar_style"]) == 0 else Color(0.13, 0.13, 0.15)
		pants = Color(0.1, 0.1, 0.12)
	var skin := _cm(t["skin"], 0.85)
	var outfit: String = t["outfit"]
	var shirt_m: Material = _fabric("plaid", shirt, 5, 2.5) if outfit == "flannel" else _fabric("knit" if outfit in ["sweater", "hoodie"] else "canvas", shirt)
	var opt := {"belt": t["belt"] or role == "police", "boots": t["boots"], "head": HEAD_SIZE * float(t["head"])}
	match outfit:
		"tee", "polo", "cheeto":
			opt["forearm"] = skin
		"bartender":
			if int(t["bar_style"]) == 1:
				opt["forearm"] = skin
		"vneck":  # red short sleeve over a black long sleeve with black cuffs
			opt["forearm"] = _cm(Color(0.04, 0.04, 0.05))
			opt["cuff"] = _cm(Color(0.04, 0.04, 0.05))
		"parka":
			opt["bulk"] = 1.18
			opt["cuff"] = _cm(shirt.darkened(0.35))
		"vest":  # sleeved layer under a puffer vest
			var sl := _cm(Color.from_hsv(fposmod(shirt.h + 0.5, 1.0), 0.35, 0.55))
			opt["upper"] = sl
			opt["forearm"] = sl
			opt["cuff"] = sl
			opt["bulk"] = 1.06
		"sweater":
			opt["cuff"] = _cm(shirt.darkened(0.3))
	if outfit == "hoodie":
		opt["bulk"] = 1.08
	if t["gloves"]:
		var mit: bool = t["mitten"]
		opt["hand"] = _cm(t["mitten_col"] if mit else Color(0.08, 0.08, 0.09), 0.9 if mit else 0.6)
		opt["mitten"] = mit
	elif role == "police":
		opt["belt_mat"] = _cm(Color(0.05, 0.05, 0.06), 0.4)
	var shoe_col: Color = t["shoe"]
	var h := _humanoid(shirt_m, _fabric("denim", pants), _fabric("leather", shoe_col, 2, 1, .59), skin, 1.0, opt)
	var root: Node3D = h["root"]
	var head: Node3D = h["head"]
	var torso: Node3D = h["torso"]
	var parts: Dictionary = h["parts"]
	_kill_since(root, [])
	_face_person(head, t)
	_hair(head, t, hat)
	if hat.a > 0.0:
		_hat(head, t, hat)
	var b_out := _meshes_of(root)
	_outfit(torso, t, shirt, pants, hat)
	_kill_since(root, b_out)
	_accessories(torso, head, t)
	root.scale = Vector3(float(t["width"]) * float(t["height"]), float(t["height"]), float(t["width"]))
	root.set_meta("parts", parts)
	root.set_meta("rig", "human")
	root.set_meta("look", t)
	root.set_meta("head_scale", HEAD_SIZE * float(t["head"]))
	root.set_meta("hat_col", hat)
	var ped_traits := _ped_traits(t, seed_value)
	var ped_spec := _ped_spec(t, shirt, pants, hat, shoe_col, outfit, role, seed_value)
	if role == "digger":   # a rotund woman in a red hoodie
		ped_traits["female"] = true
		ped_traits["build"] = "heavy"
		ped_spec["hair"] = {"color": Color(1.0, 0.46, 0.08), "style": "long"}   # ginger (the hair texture darkens it)
		ped_traits["rotund"] = true
		ped_spec["top"] = {"kind": "hoodie", "color": shirt, "color2": Color(0.95, 0.95, 0.95), "pattern": "plain"}
	_finish_skin(root, parts, ped_traits, ped_spec, "johnny" if role == "johnny" else "")
	return root


static func _face_person(head: Node3D, t: Dictionary) -> void:
	var b0 := _meshes_of(head)
	var skin := _cm(t["skin"], 0.85)
	var eye_y := 0.02
	mesh(head, Contours.shape("face"), Vector3.ZERO, _fabric("face", skin.albedo_color))
	var plip := (t["skin"] as Color).darkened(0.3).lerp(Color(.65, .25, .25), .45)
	_face_paint(head, t["skin"], plip, 0.8 if t["facial"] in ["moustache", "beard", "trim", "goatee"] else 0.0, 0.7 if t["hair_col"].s < .2 else float(t["nose"]) - .8, .3 + float(t["brow"]) * .2)
	var nz: float = t["nose"]
	mesh(head, Contours.shape("nose"), Vector3(0, 0, .18 * (nz - 1)), skin, Vector3.ZERO, Vector3(nz, nz, nz))
	var iris := _cm(t["iris"], 0.2)
	var brow_m := _cm((t["hair_col"] as Color).darkened(0.1), 0.95)
	var ez: float = t["ear"]
	for side in [-1, 1]:
		var s := float(side)
		mesh(head, _sp(.04), Vector3(s * .177, -.018, 0), skin, Vector3.ZERO, Vector3(.55 * ez, 1.16 * ez, .75 * ez))
		_eye(head, s, eye_y, iris)
		mesh(head, _sp(.049), Vector3(s * .074, eye_y + .043, -.174), brow_m, Vector3(0, -s * .3, -s * float(t["brow_tilt"])), Vector3(1, .18 * float(t["brow"]), .24))
	# mouth
	var lip := _cm((t["skin"] as Color).darkened(0.35).lerp(Color(0.6, 0.2, 0.2), 0.4), 0.6)
	var mz := -.176
	match t["mouth"]:
		"smile", "frown":
			var sg := 1.0 if t["mouth"] == "smile" else -1.0
			for side in [-1, 1]:
				var s := float(side)
				mesh(head, _bx(0.05, 0.012, 0.012), Vector3(s * .023, -.105, mz), lip, Vector3(0, 0, s * 0.3 * sg))
		"open":
			mesh(head, _sp(.037), Vector3(0, -.108, mz), _cm(Color(.25, .08, .08), .6), Vector3.ZERO, Vector3(1, .37, .22))
		_:
			mesh(head, _bx(0.08, 0.012, 0.012), Vector3(0, -0.105, mz), lip)
	var hair_m := _fabric("hair", t["hair_col"], 2)
	match t["facial"]:
		"moustache":
			mesh(head, _sp(.072), Vector3(0, -.075, -.174), hair_m, Vector3.ZERO, Vector3(1, .24, .24))
		"beard":
			mesh(head, Contours.shape("beard"), Vector3.ZERO, hair_m)
			mesh(head, _sp(.072), Vector3(0, -.075, -.174), hair_m, Vector3.ZERO, Vector3(1, .24, .24))
		"trim":  # short trimmed jaw/chin beard
			mesh(head, Contours.shape("beard"), Vector3.ZERO, _cm(Color(.45, .32, .2), .95), Vector3.ZERO, Vector3(1, .94, 1))
			mesh(head, _sp(.055), Vector3(0, -.071, -.177), hair_m, Vector3.ZERO, Vector3(1, .23, .26))
		"goatee":
			mesh(head, _sp(0.04), Vector3(0, -0.155, -0.14), hair_m, Vector3.ZERO, Vector3(1.0, 1.0, 0.7))
			mesh(head, _sp(.072), Vector3(0, -.075, -.174), hair_m, Vector3.ZERO, Vector3(1, .24, .24))
	_kill_since(head, b0)  # painted face / beard replace these on the skinned body
	# glasses: see-through lenses so the eyes stay visible; shades are opaque
	var g: String = t["glasses"]
	if g != "none":
		var frame := _cm(Color(0.12, 0.12, 0.14) if g == "shades" else Color(0.4, 0.27, 0.18), 0.3)
		for side in [-1, 1]:
			var s := float(side)
			if g == "round":
				mesh(head, _cy(0.05, 0.05, 0.01, 12), Vector3(s * 0.082, eye_y, -0.2), _lens_cm(), Vector3(PI / 2.0, 0, 0))
				mesh(head, _tor(0.043, 0.052), Vector3(s * 0.082, eye_y, -0.2), frame, Vector3(PI / 2.0, 0, 0))
			elif g == "square":
				mesh(head, _bx(0.11, 0.075, 0.008), Vector3(s * 0.085, eye_y, -0.198), _lens_cm())
				mesh(head, _bx(0.12, 0.012, 0.014), Vector3(s * 0.085, eye_y + 0.04, -0.2), frame)  # top rim
			else:
				mesh(head, _bx(0.12, 0.065, 0.016), Vector3(s * 0.085, eye_y + 0.005, -0.196), frame)
		mesh(head, _bx(0.04, 0.01, 0.012), Vector3(0, eye_y + 0.02, -0.2), frame)


static func _tor(inner: float, outer: float) -> TorusMesh:
	var k := "t%s,%s" % [inner, outer]
	if not _mesh_cache.has(k):
		var m := torus(inner, outer)
		m.rings = 12
		m.ring_segments = 4
		_mesh_cache[k] = m
	return _mesh_cache[k]


static func _hair(head: Node3D, t: Dictionary, hat: Color) -> void:
	var hm := _fabric("hair", t["hair_col"], 2)
	var covered := hat.a > 0.0
	var st: String = t["hair"]
	# the crown cap is drawn under hats too, so the back of the head is never bare skin (Johnny keeps his reference look)
	var cap: bool = st in ["short", "long", "ponytail", "bun", "buzz", "sidepart", "shag"]
	if t["role"] == "johnny":
		mesh(head, _sp(.187), Vector3(0, .044, .043), hm, Vector3.ZERO, Vector3(1, .84, .92))
	elif cap:
		var cm := _cm((t["hair_col"] as Color).darkened(0.25), 0.95) if st == "buzz" else hm
		mesh(head, _sp(0.205 if st != "buzz" else 0.2), Vector3(0, 0.055, 0.03 if st != "buzz" else 0.015), cm, Vector3.ZERO, Vector3(1.0, 0.88, 1.0))  # covers crown and back of the head down to the nape (head top is y=0.22)
		if covered:
			pass
		elif st == "sidepart":
			mesh(head, _sp(.128), Vector3(-.05, .147, -.105), hm, Vector3(-.35, 0, .31), Vector3(1, .38, .52))  # swept across the forehead
		elif st != "buzz":
			mesh(head, _sp(.152), Vector3(0, .143, -.096), hm, Vector3(-.3, 0, .12), Vector3(1, .33, .56))  # fringe
	for side in [-1, 1]:
		if st not in ["bald", "curly", "mohawk", "balding"]:
			mesh(head, _sp(.061), Vector3(side * .17, .034, -.046), hm, Vector3.ZERO, Vector3(.31, 1, .62))  # sideburns
	match st:
		"long":
			mesh(head, _sp(0.2), Vector3(0, -0.1, 0.08), hm, Vector3.ZERO, Vector3(0.96, 1.5, 0.85))  # curtain of hair down the back
			for side in [-1, 1]:
				mesh(head, _sp(.125), Vector3(side * .171, -.051, .06), hm, Vector3.ZERO, Vector3(.27, 1, .68))
		"shag":  # collar-length, tufts over the ears
			mesh(head, _sp(0.2), Vector3(0, -0.04, 0.06), hm, Vector3.ZERO, Vector3(0.98, 0.9, 0.9))
			for side in [-1, 1]:
				mesh(head, _sp(.1), Vector3(side * .175, -.01, .06), hm, Vector3(.25, 0, 0), Vector3(.36, 1, .81))
		"ponytail":
			mesh(head, _sp(0.045), Vector3(0, 0.06, 0.21), _cm(Color(0.8, 0.2, 0.3)))
			mesh(head, capsule(0.05, 0.3), Vector3(0, -0.1, 0.26), hm, Vector3(-0.2, 0, 0))
		"bun":
			mesh(head, _sp(0.09), Vector3(0, 0.21, 0.09), hm)
		"curly":
			mesh(head, _sp(0.235), Vector3(0, 0.08, 0.03), hm, Vector3.ZERO, Vector3(1.0, 0.85, 1.0))
		"mohawk":
			mesh(head, _bx(0.05, 0.1, 0.3), Vector3(0, 0.2, 0.02), _cm(Color(0.8, 0.15, 0.45)) if int(t["hair_col"].r * 100) % 2 == 0 else hm)
		"balding":  # horseshoe of hair, bare crown
			mesh(head, _sp(0.2), Vector3(0, -0.02, 0.02), hm, Vector3.ZERO, Vector3(1.0, 0.4, 1.0))  # band of hair round the sides and back
		"bald":
			if not covered:
				for side in [-1, 1]:
					mesh(head, _sp(0.05), Vector3(side * 0.17, 0.0, 0.07), hm, Vector3.ZERO, Vector3(0.7, 1.4, 1.2))


static func _hat(head: Node3D, t: Dictionary, hat: Color) -> void:
	var hm := _fabric("knit" if t["hat_style"] == "beanie" else "cap", hat)
	var dark := _cm(hat.darkened(0.25))
	var light := _cm(hat.lightened(0.35))
	match t["hat_style"]:
		"beanie":
			mesh(head, _sp(0.215), Vector3(0, 0.12, 0.01), hm, Vector3.ZERO, Vector3(1.0, 0.75, 1.0))
			mesh(head, _cy(0.21, 0.21, 0.06, 12, false), Vector3(0, 0.11, 0.01), dark)  # folded cuff sits above the brows
			mesh(head, _sp(0.04), Vector3(0, 0.28, 0.01), dark)
		"toque":  # tall striped knit with a pompom
			mesh(head, _sp(0.215), Vector3(0, 0.14, 0.01), hm, Vector3.ZERO, Vector3(1.0, 0.95, 1.0))
			mesh(head, _cy(0.212, 0.212, 0.06, 12, false), Vector3(0, 0.11, 0.01), dark)
			mesh(head, _cy(0.213, 0.213, 0.03, 12, false), Vector3(0, 0.19, 0.01), light)
			mesh(head, _sp(0.06), Vector3(0, 0.36, 0.01), light)
		"earflap":  # trapper hat with fur-lined flaps over the ears
			mesh(head, _sp(0.215), Vector3(0, 0.12, 0.01), hm, Vector3.ZERO, Vector3(1.0, 0.75, 1.0))
			mesh(head, _cy(0.225, 0.225, 0.05, 12, false), Vector3(0, 0.105, 0.01), light)
			for side in [-1, 1]:
				var s := float(side)
				mesh(head, _bx(0.07, 0.2, 0.15), Vector3(s * 0.21, -0.03, 0.02), hm)
				mesh(head, _bx(0.074, 0.04, 0.154), Vector3(s * 0.21, -0.135, 0.02), light)
			mesh(head, _bx(0.26, 0.03, 0.09), Vector3(0, 0.09, -0.19), dark, Vector3(0.1, 0, 0))  # short brim
		"fedora":
			mesh(head, _cy(0.14, 0.17, 0.13), Vector3(0, 0.19, 0), hm)
			mesh(head, _cy(0.3, 0.3, 0.015), Vector3(0, 0.12, -0.01), hm)
			mesh(head, _cy(0.172, 0.172, 0.03, 12, false), Vector3(0, 0.145, 0), dark)
		"bucket":
			mesh(head, _cy(0.17, 0.2, 0.11), Vector3(0, 0.17, 0), hm)
			mesh(head, _cy(0.27, 0.27, 0.015), Vector3(0, 0.12, -0.01), dark)
		"police":
			mesh(head, _cy(0.215, 0.2, 0.1), Vector3(0, 0.17, 0), hm)
			mesh(head, _cy(0.24, 0.24, 0.02), Vector3(0, 0.23, -0.01), hm)
			mesh(head, _cy(0.205, 0.205, 0.03, 12, false), Vector3(0, 0.13, 0), _cm(Color(0.02, 0.02, 0.04), 0.5))
			mesh(head, _cy(.15, .15, .015, 20), Vector3(0, .11, -.16), _cm(Color(.02, .02, .03), .3), Vector3(-.13, 0, 0), Vector3(1, 1, .79))
			mesh(head, _bx(0.05, 0.055, 0.01), Vector3(0, 0.17, -0.215), _cm(SILVER, 0.2))  # cap badge
		"jcap":  # black baseball cap with tiny red lettering
			mesh(head, _cy(.193, .207, .067, 18), Vector3(0, .135, 0), hm)
			mesh(head, _cy(.155, .159, .019, 20), Vector3(0, .099, -.18), dark, Vector3(-.12, 0, 0), Vector3(1, 1, .81))
			mesh(head, sphere(.2), Vector3(0, .137, 0), hm, Vector3.ZERO, Vector3(1, .58, 1))
			mesh(head, _sp(0.02), Vector3(0, .253, 0), dark)
		"chef":
			mesh(head, _cy(0.19, 0.19, 0.08), Vector3(0, 0.12, 0), hm)
			mesh(head, _sp(0.2), Vector3(0, 0.27, 0), hm, Vector3.ZERO, Vector3(1.0, 0.85, 1.0))
		"trucker":  # ball cap with a pale foam front panel
			mesh(head, _cy(0.2, 0.21, 0.1), Vector3(0, 0.15, 0), dark)
			mesh(head, _bx(0.28, 0.02, 0.14), Vector3(0, 0.1, -0.2), hm, Vector3(0.1, 0, 0))
			mesh(head, _sp(0.2), Vector3(0, 0.13, 0.0), dark, Vector3.ZERO, Vector3(1.0, 0.5, 1.0))
			mesh(head, _bx(0.2, 0.1, 0.02), Vector3(0, 0.155, -0.206), light, Vector3(-0.05, 0, 0))
		_:  # baseball cap
			mesh(head, _cy(.193, .207, .067, 18), Vector3(0, .135, 0), hm)
			mesh(head, _bx(0.28, 0.02, 0.14), Vector3(0, 0.1, -0.2), dark, Vector3(0.1, 0, 0))
			mesh(head, sphere(.2), Vector3(0, .137, 0), hm, Vector3.ZERO, Vector3(1, .58, 1))
			mesh(head, _sp(0.02), Vector3(0, .253, 0), dark)


static func _outfit(torso: Node3D, t: Dictionary, shirt: Color, pants: Color, hat: Color) -> void:
	var sm := _fabric("canvas", shirt)
	var dk := _cm(shirt.darkened(0.25))
	var lt := _cm(shirt.lightened(0.25))
	var role: String = t["role"]
	match t["outfit"]:
		"shirt", "polo", "police", "flannel":
			for side in [-1, 1]:
				var s := float(side)
				mesh(torso, _bx(0.14, 0.09, 0.03), Vector3(s * 0.08, 0.62, -0.13), lt if role != "police" and t["outfit"] != "flannel" else sm, Vector3(0.3, 0, s * -0.5))  # collar
			if t["outfit"] != "flannel":
				mesh(torso, Contours.panel("zip"), Vector3.ZERO, dk)  # button placket
			mesh(torso, Contours.panel("pocket"), Vector3.ZERO, dk)  # chest pocket
		"tee":
			mesh(torso, _cy(0.1, 0.11, 0.04, 10, false), Vector3(0, 0.63, 0), dk)  # neckband
			mesh(torso, _bx(0.2, 0.2, 0.01), Vector3(0, 0.34, -0.148), lt if int(shirt.r * 10) % 2 == 0 else dk)  # print
		"hoodie":
			mesh(torso, _sp(0.13), Vector3(0, 0.62, 0.1), sm, Vector3.ZERO, Vector3(1.5, 0.9, 0.9))  # hood
			mesh(torso, _bx(0.3, 0.12, 0.012), Vector3(0, 0.14, -0.148), dk)  # kangaroo pocket
			for side in [-1, 1]:
				mesh(torso, _bx(0.012, 0.14, 0.01), Vector3(side * 0.04, 0.5, -0.15), lt)  # drawstrings
		"parka":  # hip-length puffy winter coat, fur-trimmed hood
			mesh(torso, Contours.shape("coat"), Vector3.ZERO, sm)  # coat skirt
			mesh(torso, _cy(0.13, 0.15, 0.09, 10), Vector3(0, 0.64, 0.01), lt)  # fur collar
			mesh(torso, _sp(0.13), Vector3(0, 0.6, 0.13), dk, Vector3.ZERO, Vector3(1.4, 0.95, 0.8))  # hood at the back
			mesh(torso, _bx(0.025, 0.56, 0.01), Vector3(0, 0.28, -0.186), dk)  # zip (proud of the skirt front)
			for side in [-1, 1]:
				mesh(torso, _bx(0.12, 0.05, 0.012), Vector3(side * 0.15, 0.05, -0.19), dk)  # pocket flaps
		"vest":  # quilted puffer vest
			mesh(torso, Contours.layer(.052, .575, .012), Vector3.ZERO, sm)
			mesh(torso, _cy(0.1, 0.115, 0.06, 10), Vector3(0, 0.63, 0.0), dk)  # collar
			for i in 2:
				mesh(torso, Contours.layer(.212 + i * .2, .228 + i * .2, .015), Vector3.ZERO, dk)  # quilting seams
		"sweater":  # knit with a roll neck and a pattern band
			mesh(torso, _cy(0.1, 0.12, 0.08, 10, false), Vector3(0, 0.64, 0.0), lt)
			mesh(torso, Contours.layer(.41, .47), Vector3.ZERO, lt)
			mesh(torso, Contours.layer(.348, .373), Vector3.ZERO, dk)
		"vneck":
			var blk2 := _cm(Color(0.04, 0.04, 0.05))
			mesh(torso, Contours.panel("vneck"), Vector3.ZERO, blk2)
			mesh(torso, _cy(.098, .116, .036, 16), Vector3(0, .631, 0), blk2)
		"jacket":
			var inner := _cm(Color(0.88, 0.88, 0.85) if shirt.v < 0.6 else Color(0.2, 0.2, 0.24))
			mesh(torso, Contours.panel("tee"), Vector3.ZERO, inner)  # tee showing
			for side in [-1, 1]:
				var s := float(side)
				mesh(torso, _bx(0.12, 0.09, 0.035), Vector3(s * 0.09, 0.62, -0.125), dk, Vector3(0.3, 0, s * -0.5))  # popped collar
				mesh(torso, _bx(0.015, 0.5, 0.012), Vector3(s * 0.075, 0.33, -0.15), dk)  # opening edge
		"bartender":
			var vest := _cm(Color(0.08, 0.08, 0.1), 0.6)
			var apron := _cm(Color(0.1, 0.1, 0.12) if int(t["bar_style"]) == 0 else Color(0.45, 0.12, 0.1), 0.8)
			if int(t["bar_style"]) == 0:  # black vest over the white shirt
				mesh(torso, Contours.layer(.13, .57), Vector3.ZERO, vest)
				mesh(torso, _bx(0.1, 0.44, 0.04), Vector3(0, 0.35, -0.14), sm)  # shirt placket showing between the panels (front only)
				mesh(torso, _bx(0.06, 0.05, 0.012), Vector3(0, 0.55, -0.168), _cm(Color(0.05, 0.05, 0.06)), Vector3(0, 0, PI / 4.0))  # bow tie
			else:
				mesh(torso, _cy(0.1, 0.11, 0.04, 10, false), Vector3(0, 0.63, 0), dk)
			for side in [-1, 1]:  # rolled sleeves: a band at each elbow
				var el: Node3D = torso.get_node_or_null("arm%s/elbow%s" % ["L" if side < 0 else "R", "L" if side < 0 else "R"])
				if el:
					mesh(el, _cy(0.07, 0.07, 0.05), Vector3(0, -0.01, 0), sm)
			mesh(torso, _bx(0.46, 0.22, 0.02), Vector3(0, -0.06, -0.185), apron)  # half apron
			mesh(torso, Contours.layer(.024, .064, .012), Vector3.ZERO, apron)  # apron tie
			mesh(torso, _bx(0.1, 0.22, 0.012), Vector3(0.2, -0.14, -0.2), _cm(Color(0.9, 0.9, 0.88)))  # bar towel on the hip
		"cheeto":
			var apron_c := _cm(Color(0.14, 0.12, 0.11), 0.85)
			mesh(torso, _sp(0.25), Vector3(0, 0.12, -0.08), sm, Vector3.ZERO, Vector3(0.92, 1.0, 0.78))  # belly under the tee
			mesh(torso, _sp(0.25), Vector3(0, -0.01, -0.085), apron_c, Vector3.ZERO, Vector3(0.97, 0.8, 0.8))  # bar apron wrapped round the lower belly
			mesh(torso, _cy(0.1, 0.11, 0.04, 10, false), Vector3(0, 0.63, 0), dk)  # neckband
			for side in [-1, 1]:  # apron straps up to the neck
				mesh(torso, _bx(0.04, 0.34, 0.012), Vector3(side * 0.09, 0.46, -0.153), apron_c, Vector3(0, 0, side * 0.12))
			mesh(torso, Contours.layer(.024, .064, .012), Vector3.ZERO, apron_c)  # apron ties
			mesh(torso, _bx(0.1, 0.24, 0.012), Vector3(0.22, -0.1, -0.16), _cm(Color(0.9, 0.9, 0.88)))  # bar towel at the hip
		"apron":
			var ac := Color(0.15, 0.4, 0.2) if role == "clerk" else Color(0.97, 0.97, 0.95)
			if hat.a > 0.0 and role == "clerk":
				ac = hat
			var am := _cm(ac)
			mesh(torso, Contours.panel("apron"), Vector3.ZERO, am)
			mesh(torso, _bx(0.05, 0.14, 0.012), Vector3(0, 0.6, -0.15), am)  # bib strap
			mesh(torso, Contours.layer(.024, .064, .012), Vector3.ZERO, _cm(ac.darkened(0.2)))  # waist tie
			mesh(torso, _bx(0.2, 0.1, 0.012), Vector3(0, 0.14, -0.16), _cm(ac.darkened(0.15)))  # pocket
			var tag := mesh(torso, _bx(0.11, 0.05, 0.01), Vector3(-0.1, 0.46, -0.16), _cm(Color(0.97, 0.97, 0.95), 0.5))
			label(tag, TAG_NAMES[int(absi(hash(str(shirt))) % TAG_NAMES.size())], Vector3(0, 0, -0.008), 0.045, Color(0.1, 0.1, 0.15), true)
			mesh(torso, _bx(0.1, 0.09, 0.03), Vector3(0, 0.62, -0.13), lt, Vector3(0.3, 0, 0))
	if role == "police":
		var gold := _cm(Color(0.85, 0.7, 0.25), 0.3)
		var blk := _cm(Color(0.04, 0.04, 0.05), 0.5)
		mesh(torso, _bx(0.05, 0.3, 0.012), Vector3(0, 0.45, -0.152), blk)  # tie
		mesh(torso, _bx(0.055, 0.065, 0.012), Vector3(0.14, 0.43, -0.152), gold)  # badge
		mesh(torso, _bx(0.12, 0.012, 0.012), Vector3(-0.14, 0.43, -0.152), _cm(SILVER, 0.3))  # name plate
		for side in [-1, 1]:
			mesh(torso, _bx(0.12, 0.02, 0.14), Vector3(side * 0.23, 0.6, 0), dk)  # epaulettes
		mesh(torso, _bx(0.07, 0.11, 0.045), Vector3(-0.2, 0.5, -0.13), blk)  # shoulder radio
		mesh(torso, _bx(0.012, 0.09, 0.012), Vector3(-0.22, 0.6, -0.13), blk)  # antenna
		mesh(torso, _bx(0.1, 0.12, 0.08), Vector3(0.28, -0.04, -0.08), blk)  # holster
		mesh(torso, _bx(0.08, 0.09, 0.06), Vector3(-0.24, -0.02, -0.12), blk)  # pouch


static func _accessories(torso: Node3D, head: Node3D, t: Dictionary) -> void:
	if t["backpack"]:
		var bc := Color.from_hsv(float(int(t["hair_col"].g * 255) % 10) / 10.0, 0.6, 0.55)
		mesh(torso, _bx(0.34, 0.42, 0.14), Vector3(0, 0.33, 0.22), _cm(bc, 0.8))
		mesh(torso, _bx(0.26, 0.14, 0.05), Vector3(0, 0.2, 0.3), _cm(bc.darkened(0.2), 0.8))
		for side in [-1, 1]:
			mesh(torso, _bx(0.04, 0.4, 0.012), Vector3(side * 0.14, 0.38, -0.15), _cm(bc.darkened(0.3), 0.8))  # strap
	if t["scarf"]:
		var sc := _cm(t["scarf_col"])
		mesh(torso, _cy(0.125, 0.14, 0.08, 10), Vector3(0, 0.64, 0), sc)  # wrap
		mesh(torso, _cy(0.128, 0.128, 0.025, 10, false), Vector3(0, 0.665, 0), _cm((t["scarf_col"] as Color).lightened(0.3)))  # stripe
		mesh(torso, _bx(0.08, 0.26, 0.02), Vector3(0.06, 0.48, -0.162), sc)  # hanging tail
	if t["tie"] and t["role"] != "police" and t["outfit"] in ["shirt", "polo", "jacket"]:
		mesh(torso, _bx(0.05, 0.3, 0.012), Vector3(0, 0.45, -0.158), _cm(Color(0.55, 0.1, 0.12)))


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
	# Smooth lofted fur (PugMesh) carries its colour gradient in vertex colours.
	var fur := _fabric("fur", Color.WHITE, 2, 2, .95)
	var fur_dark := _fabric("fur", Color(.64, .49, .32), 2, 2, .95)
	var mask := mat(Color(0.09, 0.08, 0.08), 0.9)
	var silver := mat(SILVER, 0.25)
	var bmat := bandana_mat()
	var parts := {}
	var body := _pivot(root, Vector3(0, 0.34, 0), "body")
	parts["body"] = body
	mesh(body, PugMesh.body(), Vector3.ZERO, fur)  # barrel chest, slung belly, tapered rump
	# flannel vest around the barrel
	mesh(body, Contours.shape("vest"), Vector3.ZERO, _fabric("tartan", Color.WHITE, 7, 2), Vector3(PI / 2.0, 0, 0))
	mesh(body, box(Vector3(0.1, 0.02, 0.12)), Vector3(0, 0.249, -0.18), plaid_mat(), Vector3(0.0, 0, 0))  # collar
	# red leather dog collar at the neck
	var collar := mesh(body, torus(0.155, 0.19), Vector3(0, -0.03, -0.36), mat(Color(.5, .08, .08), .5), Vector3(PI / 2.0, 0, 0), Vector3(.97, 1, 1.07))
	collar.name = "dogCollar"
	# head
	var head := _pivot(body, Vector3(0, 0.2, -0.36), "head")
	parts["head"] = head
	mesh(head, PugMesh.head(), Vector3.ZERO, fur)
	mesh(head, PugMesh.muzzle(), Vector3.ZERO, fur)  # squashed wrinkled snout, black mask
	mesh(head, sphere(0.045), Vector3(0, 0.0, -0.29), mat(Color(0.02, 0.02, 0.02), 0.25), Vector3.ZERO, Vector3(1.4, 0.9, 0.9))  # nose
	mesh(head, box(Vector3(0.012, 0.05, 0.012)), Vector3(0, -0.06, -0.295), mask)  # philtrum
	mesh(head, _sp(.067), Vector3(-.084, -.091, -.22), mask, Vector3.ZERO, Vector3(1, .91, .86))
	mesh(head, _sp(.067), Vector3(.084, -.091, -.22), mask, Vector3.ZERO, Vector3(1, .91, .86))
	# HUD speech drives a unit-scale pivot, independent of the lip profile.
	var mouth := _pivot(head, Vector3(0, -.125, -.27), "mouth")
	mesh(mouth, _sp(.074), Vector3.ZERO, mat(Color(.22, .12, .12)), Vector3.ZERO, Vector3(1, .095, .16))
	parts["mouth"] = mouth
	mesh(head, _sp(.03), Vector3(0, -.135, -.285), mat(Color(.85, .38, .45), .5), Vector3.ZERO, Vector3(1.0, .3, 1.5))  # tongue
	var eye_dark := mat(Color(.025, .02, .02), .08)
	var shine := mat(Color(1, 1, 1), .1, true)
	for side in [-1, 1]:
		var s := float(side)
		var tag := "L" if side < 0 else "R"
		mesh(head, sphere(0.052), Vector3(s * 0.105, 0.045, -0.185), eye_dark, Vector3.ZERO, Vector3(1.0, 1.05, 1.0))  # big glossy eye
		mesh(head, sphere(0.008), Vector3(s * 0.09, 0.066, -0.232), shine)  # catch-light
		var lid := mesh(head, sphere(0.062), Vector3(s * 0.105, 0.088, -0.19), fur_dark, Vector3(0, 0, s * -0.2), Vector3(1.0, 0.5, 0.9))  # heavy droopy lid
		lid.name = "lid" + tag
		var ear := _pivot(head, Vector3(s * 0.17, 0.12, 0.0), "ear" + tag)
		mesh(ear, PugMesh.ear(), Vector3(s * 0.04, -0.01, 0.0), fur, Vector3(0, 0, s * 0.45), Vector3(1, 1, 1))  # folded rose ear
		parts["ear" + tag] = ear
	# bandana on the head with a knot and flapping tails at the back
	mesh(head, cyl(0.2, 0.23, 0.08, 14, false), Vector3(0, .138, .034), bmat, Vector3(-.21, 0, 0), Vector3(1.05, 1, .95))
	mesh(head, sphere(0.2), Vector3(0, .149, .036), _fabric("bandana", Color.WHITE, 4, 3), Vector3(-.21, 0, 0), Vector3(1.068, .53, .995))  # cloth over the crown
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
			mesh(leg, PugMesh.leg_upper(z > 0.0), Vector3(0, -0.03, 0), fur)
			var knee := _pivot(leg, Vector3(0, -0.13, 0), "knee%d" % idx)
			mesh(knee, PugMesh.leg_lower(), Vector3(0, -0.04, 0), fur)
			mesh(knee, PugMesh.paw(), Vector3(0, -0.125, -0.02), fur)
			parts["leg%d" % idx] = leg
			parts["knee%d" % idx] = knee
			idx += 1
	# tightly curled tail
	var tail := _pivot(body, Vector3(0, 0.17, 0.4), "tail")
	mesh(tail, PugMesh.tail(), Vector3.ZERO, fur)
	parts["tail"] = tail
	# Blender-sculpted meshes (tools/blender/build_oz.py) replace the lofted ones above on the same pivots.
	if ResourceLoader.exists("res://assets/characters/oz/oz.glb"):
		var scene := load("res://assets/characters/oz/oz.glb") as PackedScene
		if scene:
			var src := scene.instantiate()
			var found := _meshes_of(src)
			if not found.is_empty():
				for old in _meshes_of(root):
					(old as Node).get_parent().remove_child(old)
					(old as Node).free()
				var gloss := _cm(Color.WHITE, .3)
				var mats := {"": _fabric("fur", Color(1.08, 1.08, 1.08), 2, 2, .95), "gloss": gloss, "eye": _cm(Color.WHITE, .12),
					"shine": mat(Color.WHITE, .1, true), "lid": _cm(Color.WHITE, .9), "vest": _fabric("tartan", Color.WHITE, 6, 3),
					"vest2": _fabric("tartan", Color(.8, .8, .85), 6, 3), "bandana": _fabric("bandana", Color.WHITE, 3, 2),
					"bandana2": _fabric("bandana", Color.WHITE, 3, 2), "silver": _cm(Color.WHITE, .25)}
				for m in found:
					var bits := String((m as Node).name).split("__")
					var at: Node3D = parts.get(bits[0])
					if at:
						mesh(at, (m as MeshInstance3D).mesh, Vector3.ZERO, mats[bits[1] if bits.size() > 1 else ""])
			src.free()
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
		var wheel := Node3D.new()   # spokes: what makes the rolling visible
		wheel.name = "WheelL" if side < 0 else "WheelR"
		wheel.position = Vector3(s * 0.31, 0.32, 0.05)
		root.add_child(wheel)
		for k in 4:
			mesh(wheel, box(Vector3(0.012, 0.55, 0.016)), Vector3.ZERO, metal, Vector3(k * PI / 4.0, 0, 0))
		mesh(root, cyl(0.03, 0.03, 0.06), Vector3(s * 0.3, 0.32, 0.05), metal, Vector3(0, 0, PI / 2.0))  # hub
		mesh(root, sphere(0.06), Vector3(s * 0.22, 0.08, -0.32), metal)
		mesh(root, box(Vector3(0.04, 0.4, 0.04)), Vector3(s * 0.24, 0.3, -0.25), metal)
		mesh(root, box(Vector3(0.04, 0.04, 0.32)), Vector3(s * 0.26, 0.6, 0.0), metal)  # armrest
		mesh(root, box(Vector3(0.12, 0.03, 0.14)), Vector3(s * 0.12, 0.16, -0.4), metal)  # footplate
	return root


## Puts a built person into build_wheelchair(): hips on the cushion, back against the rest, shoes on the footplates.
static func sit_in_wheelchair(body: Node3D) -> void:
	body.position = Vector3(0, -0.31, 0.06)   # hips 0.63 up: just on the 0.53 cushion
	seat_pose(body)


# ----------------------------------------------------------------- animation
## Procedural pose. `speed` horizontal m/s, `t` running clock, `airborne` for jumps.
## Idle / walk / run are blended from the smoothed speed, and the stride phase is
## advanced by distance travelled (phase += speed / stride length) so feet match
## the ground speed instead of sliding.
## Weight gag (0..1). Widens the torso and thickens the legs; the head and arms are counter-scaled so
## faces, hands, held weapons and clothing keep their shape and every animation still plays.
## Safe on any humanoid rig; the collision capsule is deliberately left alone.
static func apply_weight(model: Node3D, w: float) -> void:
	if model == null or not model.has_meta("parts"):
		return
	var p: Dictionary = model.get_meta("parts")
	if not (p.has("torso") and p.has("head") and p.has("armL") and p.has("legL")):
		return
	var k := clampf(w, 0.0, 1.0)
	var base: Dictionary = model.get_meta("weight_base", {})
	if base.is_empty():
		base = {"leg_x": {"legL": (p["legL"] as Node3D).position.x, "legR": (p["legR"] as Node3D).position.x}}
		model.set_meta("weight_base", base)
	var sx := 1.0 + GameConfig.WEIGHT_WIDTH * k
	var sz := 1.0 + GameConfig.WEIGHT_DEPTH * k
	(p["torso"] as Node3D).scale = Vector3(sx, 1.0, sz)
	var head := p["head"] as Node3D
	var hs: float = model.get_meta("head_scale", HEAD_SIZE)
	head.scale = Vector3(hs / sx, hs, hs / sz)
	for side in ["armL", "armR"]:
		(p[side] as Node3D).scale = Vector3(1.0 / sx, 1.0, 1.0 / sz)
	var lx := 1.0 + 0.3 * k
	for side in ["legL", "legR"]:
		var leg := p[side] as Node3D
		leg.scale = Vector3(lx, 1.0, lx)
		leg.position.x = float(base["leg_x"][side]) * (1.0 + 0.6 * k)
	model.set_meta("weight", k)
	_weigh_skeleton(model, k)


## The same gag on the skinned body: belly, hips, thighs and face fill out; chest, arms and shins keep their shape
## (each child bone is counter-scaled, since bone scale is inherited).
static func _weigh_skeleton(model: Node3D, k: float) -> void:
	var skel: Skeleton3D = model.get_meta("skeleton", null)
	if skel == null:
		return
	if model.name == "AaronModel":
		k = 0.55 + 1.45 * k
	model.set_meta("belly", k)
	var wide := {"pelvis": Vector3(1.0 + 0.28 * k, 1.0, 1.0 + 0.4 * k)}
	wide["spine_01"] = Vector3(1.0 + 0.12 * k, 1.0, 1.0 + 0.3 * k)
	wide["spine_02"] = Vector3(1.0, 1.0, 1.0 + 0.06 * k)
	wide["spine_03"] = Vector3(1.0 / (1.0 + 0.1 * k), 1.0, 1.0 / (1.0 + 0.22 * k))
	wide["Head"] = Vector3(1.0 + 0.1 * k, 1.0, 1.0 + 0.02 * k)
	for side in ["_l", "_r"]:
		wide["thigh" + side] = Vector3(1.04, 1.0, 1.0) if k > 0.0 else Vector3.ONE
		wide["calf" + side] = Vector3(1.0 / (1.0 + 0.12 * k), 1.0, 1.0 / (1.0 + 0.22 * k))
	for bone: String in wide:
		var i := skel.find_bone(bone)
		if i >= 0:
			skel.set_bone_pose_scale(i, wide[bone])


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
	var yaw := model.global_rotation.y if model.is_inside_tree() else model.rotation.y
	if dt > 0.0:
		var rate := clampf(angle_difference(float(st.get("yaw", yaw)), yaw) / dt, -8.0, 8.0)
		st["turn"] = lerpf(float(st.get("turn", 0.0)), rate, 1.0 - exp(-8.0 * dt))
		# out of breath for a while after a proper run
		st["puff"] = clampf(float(st.get("puff", 0.0)) + dt * (0.35 if s_smooth > 4.0 else -0.12), 0.0, 1.0)
	st["yaw"] = yaw
	model.set_meta("anim", st)
	var g := {
		"phase": st["phase"],
		"t": t,
		"gait": smoothstep(0.1, 1.2, s_smooth),
		"run": smoothstep(3.6, 6.5, s_smooth) if not dog else smoothstep(3.0, 6.0, s_smooth),
		"amp": asin(clampf(stride * 0.25 / leg_len, 0.0, 0.95)),
		"air": st["air"],
		"speed": s_smooth,
		"turn": float(st.get("turn", 0.0)),
		"puff": float(st.get("puff", 0.0)),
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
	# trot at a walk (diagonal pairs); flat out he bounds, front pair then hind pair, rocking nose to tail
	body.rotation.x = sin(ph * 2.0) * 0.03 * gait * (1.0 - run) + sin(ph + 0.9) * 0.13 * run
	var turn: float = g.get("turn", 0.0)
	body.rotation.y = clampf(turn * 0.035, -0.22, 0.22) * gait
	body.rotation.z = sin(ph) * 0.05 * gait
	body.scale = Vector3(1.0, 1.0 + breathe * 0.012, 1.0 - breathe * 0.01)
	var snort := maxf(0.0, sin(t * 0.9)) * maxf(0.0, sin(t * 11.0)) * 0.06
	head.rotation.z = sin(t * 0.6) * 0.07 * idle
	var pant := sin(t * 14.0) * 0.045 * float(g.get("puff", 0.0))
	head.rotation.x = 0.05 - sin(ph * 2.0) * 0.05 * gait * (1.0 - run) - body.rotation.x * 0.6 * run + snort * idle + pant
	head.rotation.y = clampf(turn * 0.08, -0.45, 0.45)   # the head goes round a corner first
	for i in 4:
		var trot := PI if i == 1 or i == 2 else 0.0
		var bound: float = [0.0, 0.5, PI, PI + 0.5][i]
		var off := lerp_angle(trot, bound, run)
		(p["leg%d" % i] as Node3D).rotation.x = sin(ph + off) * amp
		(p["knee%d" % i] as Node3D).rotation.x = -maxf(0.0, -cos(ph + off)) * (0.5 + run * 0.5) * gait
	(p["earL"] as Node3D).rotation.z = 0.1 + sin(ph * 2.0 + 1.0) * 0.18 * gait
	(p["earR"] as Node3D).rotation.z = -0.1 - sin(ph * 2.0) * 0.18 * gait
	(p["tail"] as Node3D).rotation.y = sin(t * 9.0) * 0.5 * clampf(gait + 0.25, 0.0, 1.0)
	(p["bandTail"] as Node3D).rotation.z = sin(ph + 1.0) * 0.2 * gait + 0.05
	(p["tag"] as Node3D).rotation.x = sin(ph * 2.0) * 0.15 * gait
