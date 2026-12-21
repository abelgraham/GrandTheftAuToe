class_name PedMesh
extends RefCounted
## PS2-era skinned ped: ONE continuous mesh (single surface) + Skeleton3D (bones/parents from PedAtlas).
## Geometry is lofted from elliptical rings (torso, neck, head, arms+hands, legs, shoes) and skinned with
## 4 weights/vertex. All bones have an IDENTITY rest rotation (rest = translation only), so a bone's local
## rotation == "rotation relative to the A-pose", which is what the pivot-copying SkeletonDriver wants.
## Right side of the ped is +X, it faces -Z, origin at the soles.
## UV v-mapping notes for the painter (scale 1, y up):
##   HEAD   v = (1.778 - y) / 0.230  (crown 0 .. chin 1; eyes ~y1.652 => v .55, brow 1.68 => .43, nose base 1.625 => .66, mouth 1.598 => .78)
##   TORSO  v = (1.540 - y) / 0.680  (neck base 0 .. crotch 1; waist y1.12 => v .62)
##   ARM/LEG v runs top->bottom by ring distance; HAND v wrist 0 .. fingertips 1; SHOE v heel 0 .. toe 1, u 0..0.5 upper, 0.5..1 sole.

const BONE_POS := {
	"Hips": Vector3(0, 0.95, 0), "Spine": Vector3(0, 1.07, 0), "Chest": Vector3(0, 1.25, 0),
	"Neck": Vector3(0, 1.50, 0), "Head": Vector3(0, 1.60, 0),
}
const ARM_TILT := 20.0
const UPPER_ARM := 0.29
const FORE_ARM := 0.26

static var _cache := {}

# ---------------------------------------------------------------- public API
static func build(traits: Dictionary = {}) -> Dictionary:
	var p := _params(traits)
	var key: String = p["key"]
	if not _cache.has(key):
		_cache[key] = _generate(p)
	var data: Dictionary = _cache[key]
	var sk := _make_skeleton(p)
	var mi := MeshInstance3D.new()
	mi.name = "PedBody"
	mi.mesh = data["mesh"]
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	var skin := Skin.new()
	for i in sk.get_bone_count():
		skin.add_bind(i, _bone_global_rest(sk, i).affine_inverse())
	mi.skin = skin
	return {"skeleton": sk, "mesh": data["mesh"], "instance": mi, "tris": data["tris"]}

static func clear_cache() -> void:
	_cache.clear()

# ---------------------------------------------------------------- parameters
static func _params(t: Dictionary) -> Dictionary:
	var b := str(t.get("build", "average"))
	var p := {"sh": 1.0, "ch": 1.0, "wa": 1.0, "hi": 1.0, "d": 1.0, "limb": 1.0, "belly": 0.0, "bust": 0.0}
	match b:
		"thin": p.merge({"sh": 0.92, "ch": 0.88, "wa": 0.85, "hi": 0.88, "d": 0.85, "limb": 0.82}, true)
		"heavy": p.merge({"sh": 1.05, "ch": 1.15, "wa": 1.3, "hi": 1.2, "d": 1.25, "limb": 1.2, "belly": 0.035}, true)
		"athletic": p.merge({"sh": 1.1, "ch": 1.12, "wa": 0.94, "hi": 0.97, "d": 1.0, "limb": 1.08}, true)
		_: b = "average"
	var female: bool = bool(t.get("female", false))
	if female:
		p["sh"] *= 0.9
		p["ch"] *= 0.92
		p["wa"] *= 0.9
		p["hi"] *= 1.08
		p["limb"] *= 0.9
		p["bust"] = 0.022
	var shoulder := clampf(float(t.get("shoulder", 0.5)), 0.0, 1.0)
	p["sh"] *= 0.92 + 0.16 * shoulder
	var age := clampf(float(t.get("age", 0.3)), 0.0, 1.0)
	p["belly"] += maxf(0.0, age - 0.5) * 0.03
	var hs := clampf(float(t.get("height_scale", 1.0)), 0.9, 1.1)
	p["hs"] = hs
	p["female"] = female
	p["arm_x"] = 0.19 * (0.92 + 0.16 * shoulder) * (0.93 if female else 1.0)
	p["key"] = "%s|%d|%.2f|%.2f|%d" % [b, int(female), hs, shoulder, int(age * 10.0)]
	return p

static func _bone_positions(p: Dictionary) -> Dictionary:
	var pos := BONE_POS.duplicate()
	var s := sin(deg_to_rad(ARM_TILT))
	var c := cos(deg_to_rad(ARM_TILT))
	for side in [1, -1]:
		var sfx := "_R" if side == 1 else "_L"
		var sh := Vector3(side * float(p["arm_x"]), 1.46, 0)
		var d := Vector3(side * s, -c, 0)
		pos["UpperArm" + sfx] = sh
		pos["LowerArm" + sfx] = sh + d * UPPER_ARM
		pos["Hand" + sfx] = sh + d * (UPPER_ARM + FORE_ARM)
		pos["UpperLeg" + sfx] = Vector3(side * 0.082, 0.92, 0)
		pos["LowerLeg" + sfx] = Vector3(side * 0.082, 0.50, 0)
		pos["Foot" + sfx] = Vector3(side * 0.082, 0.08, 0)
	var hs: float = p["hs"]
	for k in pos:
		pos[k] = pos[k] * hs
	return pos

static func _make_skeleton(p: Dictionary) -> Skeleton3D:
	var sk := Skeleton3D.new()
	sk.name = "PedSkeleton"
	var pos := _bone_positions(p)
	for n in PedAtlas.BONES:
		sk.add_bone(n)
	for i in PedAtlas.BONES.size():
		var n: String = PedAtlas.BONES[i]
		var local: Vector3 = pos[n]
		if PedAtlas.PARENT.has(n):
			var pi := PedAtlas.BONES.find(PedAtlas.PARENT[n])
			sk.set_bone_parent(i, pi)
			local = pos[n] - pos[PedAtlas.PARENT[n]]
		sk.set_bone_rest(i, Transform3D(Basis(), local))
	sk.reset_bone_poses()
	return sk

static func _bone_global_rest(sk: Skeleton3D, i: int) -> Transform3D:
	var t := sk.get_bone_rest(i)
	var par := sk.get_bone_parent(i)
	while par >= 0:
		t = sk.get_bone_rest(par) * t
		par = sk.get_bone_parent(par)
	return t

# ---------------------------------------------------------------- builder
const ANG_TORSO := [-60, -40, -20, 0, 20, 40, 60, 90, 120, 150, 180, 210, 240, 270]
const ANG_LIMB := [-45, 0, 45, 90, 135, 180, 225, 270]
const ANG_HEAD := [-135, -90, -45, -22.5, 0, 22.5, 45, 90, 135, 157.5, 180, 202.5]
const ANG_SHOE := [-90, -45, 0, 45, 90, 135, 180, 225]
const ANG_ROUND6 := [0, 60, 120, 180, 240, 300]
const AN_TORSO := [[-60, 0.0], [60, 0.375], [120, 0.5], [240, 0.875], [300, 1.0]]
const AN_LIMB := [[-45, 0.0], [45, 0.25], [135, 0.5], [225, 0.75], [315, 1.0]]
const AN_HEAD := [[-135, 0.0], [-45, 0.25], [45, 0.5], [135, 0.75], [225, 1.0]]
const AN_SHOE := [[-90, 0.0], [270, 1.0]]
const AN_LIN6 := [[0, 0.0], [360, 1.0]]

class Acc extends RefCounted:
	var P := PackedVector3Array()
	var UV := PackedVector2Array()
	var COL := PackedColorArray()
	var BI := PackedInt32Array()
	var BW := PackedFloat32Array()
	var IDX := PackedInt32Array()
	var part_v0 := 0
	var part_i0 := 0
	var hs := 1.0

	func begin() -> void:
		part_v0 = P.size()
		part_i0 = IDX.size()

	func end() -> void:
		# make triangles wind clockwise seen from outside (Godot front face)
		var n := P.size() - part_v0
		if n <= 0:
			return
		var ctr := Vector3.ZERO
		for i in range(part_v0, P.size()):
			ctr += P[i]
		ctr /= n
		var sum := 0.0
		for i in range(part_i0, IDX.size(), 3):
			var a := P[IDX[i]]
			var b := P[IDX[i + 1]]
			var c := P[IDX[i + 2]]
			sum += (b - a).cross(c - a).dot((a + b + c) / 3.0 - ctr)
		if sum > 0.0:
			for i in range(part_i0, IDX.size(), 3):
				var t := IDX[i + 1]
				IDX[i + 1] = IDX[i + 2]
				IDX[i + 2] = t

	func vert(pos: Vector3, uv: Vector2, ao: float, w: Dictionary) -> int:
		P.append(pos * hs)
		UV.append(uv)
		COL.append(Color(ao, ao, ao, 1.0))
		var names: Array = w.keys()
		names.sort_custom(func(a, b): return w[a] > w[b])
		var tot := 0.0
		var k := mini(4, names.size())
		for i in k:
			tot += w[names[i]]
		for i in 4:
			if i < k:
				BI.append(PedAtlas.BONES.find(names[i]))
				BW.append(w[names[i]] / tot)
			else:
				BI.append(0)
				BW.append(0.0)
		return P.size() - 1

static func _pw(th: float, an: Array) -> float:
	for i in an.size() - 1:
		var a: Array = an[i]
		var b: Array = an[i + 1]
		if th <= b[0] + 0.0001:
			return lerpf(a[1], b[1], clampf((th - a[0]) / (b[0] - a[0]), 0.0, 1.0))
	return 1.0

static func _ring(c: Vector3, rx: float, rz: float, v: float, w: Dictionary, ao := 1.0, ax := Vector3.RIGHT, az := Vector3.BACK) -> Dictionary:
	return {"c": c, "rx": rx, "rz": rz, "v": v, "w": w, "ao": ao, "ax": ax, "az": az}

static func _loft(acc: Acc, rings: Array, angles: Array, anchors: Array, panel: Rect2i, mirror := 1.0, cap_first := false, cap_last := false, disc: Rect2i = Rect2i()) -> void:
	acc.begin()
	var rows: Array = []
	var cl: Array = angles.duplicate()
	cl.append(angles[0] + 360.0)
	for r in rings:
		var pn: Rect2i = r.get("panel", panel)
		var pw: float = r.get("pw", 1.0)
		var off: Callable = r.get("off", Callable())
		var aof: Callable = r.get("aof", Callable())
		var row: PackedInt32Array = []
		for th in cl:
			var g := deg_to_rad(mirror * float(th))
			var s := sin(g)
			var co := cos(g)
			if pw != 1.0:
				s = signf(s) * pow(absf(s), pw)
				co = signf(co) * pow(absf(co), pw)
			var pos: Vector3 = r["c"] + r["ax"] * (r["rx"] * s) + r["az"] * (-r["rz"] * co)
			if off.is_valid():
				var o: float = off.call(float(th))
				var dir: Vector3 = (r["ax"] * sin(g) + r["az"] * (-cos(g)))
				pos += dir * o
			var ao: float = r["ao"]
			if aof.is_valid():
				ao *= aof.call(float(th))
			var u := _pw(float(th), anchors)
			var uv := Vector2(pn.position.x + u * pn.size.x, pn.position.y + r["v"] * pn.size.y) / float(PedAtlas.SIZE)
			row.append(acc.vert(pos, uv, clampf(ao, 0.0, 1.0), r["w"]))
		rows.append(row)
	var K := angles.size()
	for i in rows.size() - 1:
		var r0: PackedInt32Array = rows[i]
		var r1: PackedInt32Array = rows[i + 1]
		for j in K:
			acc.IDX.append_array([r0[j], r0[j + 1], r1[j]])
			acc.IDX.append_array([r0[j + 1], r1[j + 1], r1[j]])
	for side in 2:
		if (side == 0 and not cap_first) or (side == 1 and not cap_last):
			continue
		var ri: int = 0 if side == 0 else rings.size() - 1
		var r: Dictionary = rings[ri]
		var ring_idx: PackedInt32Array = rows[ri]
		var verts: PackedInt32Array = ring_idx
		var cuv := Vector2(0.5, 0.5)
		if disc.size.x > 0 and side == 1:
			verts = PackedInt32Array()
			for th in cl:
				var g := deg_to_rad(float(th))
				var q := Vector2(0.5, 0.5) + Vector2(sin(g), -cos(g)) * 0.46
				var posv: Vector3 = acc.P[ring_idx[verts.size()]] / acc.hs
				verts.append(acc.vert(posv, (Vector2(disc.position) + q * Vector2(disc.size)) / float(PedAtlas.SIZE), r["ao"], r["w"]))
			cuv = (Vector2(disc.position) + Vector2(0.5, 0.5) * Vector2(disc.size)) / float(PedAtlas.SIZE)
		else:
			cuv = acc.UV[ring_idx[0]]
			cuv.x = acc.UV[ring_idx[K / 2]].x
		var center := acc.vert(r["c"], cuv, r["ao"] * 0.8, r["w"])
		for j in K:
			if side == 0:
				acc.IDX.append_array([center, verts[j + 1], verts[j]])
			else:
				acc.IDX.append_array([center, verts[j], verts[j + 1]])
	acc.end()

# ---------------------------------------------------------------- generation
static func _generate(p: Dictionary) -> Dictionary:
	var acc := Acc.new()
	acc.hs = p["hs"]
	_torso(acc, p)
	_neck_head(acc, p)
	for side in [1, -1]:
		_arm(acc, p, side)
		_leg(acc, p, side)
		_shoe(acc, side)
	var normals := _normals(acc)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = acc.P
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = acc.COL
	arrays[Mesh.ARRAY_TEX_UV] = acc.UV
	arrays[Mesh.ARRAY_BONES] = acc.BI
	arrays[Mesh.ARRAY_WEIGHTS] = acc.BW
	arrays[Mesh.ARRAY_INDEX] = acc.IDX
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# skinned meshes need a custom AABB that covers every pose
	var bb := mesh.get_aabb().grow(0.5)
	mesh.custom_aabb = bb
	return {"mesh": mesh, "tris": acc.IDX.size() / 3}

static func _normals(acc: Acc) -> PackedVector3Array:
	var sums := {}
	var keys := PackedInt64Array()
	keys.resize(acc.P.size())
	for i in acc.P.size():
		var q := acc.P[i] * 2000.0
		var k := (int(roundf(q.x)) + 100000) * 4000000000 + (int(roundf(q.y)) + 100000) * 20000 + (int(roundf(q.z)) + 10000)
		keys[i] = k
	for i in range(0, acc.IDX.size(), 3):
		var a := acc.IDX[i]
		var b := acc.IDX[i + 1]
		var c := acc.IDX[i + 2]
		var n := -(acc.P[b] - acc.P[a]).cross(acc.P[c] - acc.P[a])
		for v in [a, b, c]:
			sums[keys[v]] = sums.get(keys[v], Vector3.ZERO) + n
	var out := PackedVector3Array()
	out.resize(acc.P.size())
	for i in acc.P.size():
		var n: Vector3 = sums[keys[i]]
		out[i] = n.normalized() if n.length_squared() > 1e-12 else Vector3.UP
	return out

static func _torso(acc: Acc, p: Dictionary) -> void:
	var sh: float = p["sh"]
	var ch: float = p["ch"]
	var wa: float = p["wa"]
	var hi: float = p["hi"]
	var d: float = p["d"]
	var belly: float = p["belly"]
	var bust: float = p["bust"]
	var bellyf := func(th: float) -> float: return belly * maxf(0.0, cos(deg_to_rad(th * 1.5)))
	var bustf := func(th: float) -> float: return bust * maxf(0.0, 1.0 - pow((absf(th) - 22.0) / 22.0, 2.0)) if absf(th) < 60.0 else 0.0
	var pit := func(th: float) -> float: return 1.0 - 0.45 * maxf(0.0, absf(sin(deg_to_rad(th))) - 0.6) / 0.4
	var rows := [
		# y, rx, rz, cz, weights, ao, off
		[1.545, 0.056, 0.056, 0.0, {"Chest": 0.7, "Neck": 0.3}, 0.8, Callable(), Callable()],
		[1.512, 0.115 * sh, 0.074 * d, 0.0, {"Chest": 1.0}, 0.9, Callable(), Callable()],
		[1.485, 0.190 * sh, 0.090 * d, 0.0, {"Chest": 1.0}, 0.95, Callable(), Callable()],
		[1.420, 0.168 * ch, 0.108 * d, 0.0, {"Chest": 1.0}, 0.9, Callable(), pit],
		[1.330, 0.156 * ch, 0.115 * d, 0.0, {"Chest": 0.85, "Spine": 0.15}, 0.95, bustf, pit],
		[1.225, 0.142 * lerpf(ch, wa, 0.5), 0.104 * d, 0.0, {"Chest": 0.5, "Spine": 0.5}, 0.95, bellyf, Callable()],
		[1.120, 0.130 * wa, 0.092 * d, 0.0, {"Spine": 1.0}, 0.92, bellyf, Callable()],
		[1.020, 0.150 * lerpf(wa, hi, 0.6), 0.100 * d, 0.0, {"Spine": 0.5, "Hips": 0.5}, 0.95, bellyf, Callable()],
		[0.940, 0.172 * hi, 0.108 * d, 0.004, {"Hips": 1.0}, 0.9, Callable(), Callable()],
		[0.855, 0.145 * hi, 0.095 * d, 0.004, {"Hips": 1.0}, 0.45, Callable(), Callable()],
	]
	var rings: Array = []
	for r in rows:
		var rg := _ring(Vector3(0, r[0], r[3]), r[1], r[2], (1.545 - r[0]) / 0.69, r[4], r[5])
		if r[6] is Callable and (r[6] as Callable).is_valid():
			rg["off"] = r[6]
		if r[7] is Callable and (r[7] as Callable).is_valid():
			rg["aof"] = r[7]
		rings.append(rg)
	_loft(acc, rings, ANG_TORSO, AN_TORSO, PedAtlas.TORSO, 1.0, true, true)

static func _neck_head(acc: Acc, p: Dictionary) -> void:
	var neck := [
		_ring(Vector3(0, 1.495, 0.004), 0.054, 0.058, 0.0, {"Chest": 0.5, "Neck": 0.5}, 0.8),
		_ring(Vector3(0, 1.545, 0.0), 0.047, 0.052, 0.55, {"Neck": 0.8, "Head": 0.2}, 0.85),
		_ring(Vector3(0, 1.585, -0.004), 0.046, 0.052, 1.0, {"Head": 0.7, "Neck": 0.3}, 0.8),
	]
	_loft(acc, neck, ANG_LIMB, AN_LIMB, PedAtlas.NECK)
	var H := {"Head": 1.0}
	var vh := func(y: float) -> float: return clampf((1.778 - y) / 0.230, 0.0, 1.0)
	var lips := func(th: float) -> float: return 0.009 * maxf(0.0, 1.0 - absf(th) / 40.0)
	var nose := func(th: float) -> float:
		return 0.030 * maxf(0.0, 1.0 - absf(th) / 18.0) + (0.006 if absf(th) > 20.0 and absf(th) < 25.0 else 0.0)
	var eyes := func(th: float) -> float:
		return 0.014 * maxf(0.0, 1.0 - absf(th) / 12.0) - (0.004 if absf(th) > 20.0 and absf(th) < 25.0 else 0.0)
	var brow := func(th: float) -> float: return 0.014 * maxf(0.0, 1.0 - absf(th) / 40.0)
	var earf := func(th: float) -> float: return 0.020 * maxf(0.0, 1.0 - absf(absf(th) - 90.0) / 30.0)
	var chinf := func(th: float) -> float: return 0.012 * maxf(0.0, 1.0 - absf(th) / 40.0)
	var ears_nose := func(th: float) -> float: return nose.call(th) + earf.call(th)
	var ears_eyes := func(th: float) -> float: return eyes.call(th) + earf.call(th)
	var rows := [
		# y, rx, rz, cz, ao, off
		[1.548, 0.036, 0.048, -0.052, 0.35, chinf],
		[1.572, 0.066, 0.092, -0.006, 0.65, Callable()],
		[1.598, 0.072, 0.098, -0.002, 0.9, lips],
		[1.625, 0.075, 0.100, 0.0, 1.0, ears_nose],
		[1.652, 0.077, 0.101, 0.002, 1.0, ears_eyes],
		[1.682, 0.078, 0.102, 0.004, 1.0, brow],
		[1.738, 0.072, 0.098, 0.008, 1.0, Callable()],
		[1.778, 0.030, 0.050, 0.012, 1.0, Callable()],
	]
	var rings: Array = []
	for r in rows:
		var rg := _ring(Vector3(0, r[0], r[3]), r[1], r[2], vh.call(r[0]), H, r[4])
		if (r[5] as Callable).is_valid():
			rg["off"] = r[5]
		rings.append(rg)
	_loft(acc, rings, ANG_HEAD, AN_HEAD, PedAtlas.HEAD, 1.0, true, true, PedAtlas.HEAD_TOP)

static func _arm(acc: Acc, p: Dictionary, side: int) -> void:
	var limb: float = p["limb"]
	var sfx := "_R" if side == 1 else "_L"
	var U := "UpperArm" + sfx
	var L := "LowerArm" + sfx
	var Hn := "Hand" + sfx
	var s := sin(deg_to_rad(ARM_TILT))
	var c := cos(deg_to_rad(ARM_TILT))
	var d := Vector3(side * s, -c, 0)
	# lateral axis must have +X component (right = +X for both sides)
	var ax := Vector3(c, side * s, 0)
	var S := Vector3(side * float(p["arm_x"]), 1.46, 0)
	var inner := func(th: float) -> float: return 1.0 - 0.4 * maxf(0.0, -sin(deg_to_rad(th)))
	var rows := [
		# s along arm from shoulder, rx, rz, weights, ao
		[-0.045, 0.040, 0.042, {U: 0.5, "Chest": 0.5}, 0.6],
		[0.005, 0.056, 0.058, {U: 0.8, "Chest": 0.2}, 0.8],
		[0.12, 0.054, 0.056, {U: 1.0}, 0.95],
		[0.29, 0.043, 0.045, {U: 0.5, L: 0.5}, 0.85],
		[0.36, 0.048, 0.048, {L: 1.0}, 1.0],
		[0.46, 0.040, 0.040, {L: 1.0}, 1.0],
		[0.55, 0.029, 0.025, {L: 0.75, Hn: 0.25}, 0.9],
	]
	var rings: Array = []
	var total := 0.55 + 0.045
	for r in rows:
		var rg := _ring(S + d * r[0], r[1] * limb, r[2] * limb, (r[0] + 0.045) / total, r[3], r[4], ax)
		rg["aof"] = inner
		rings.append(rg)
	var m := float(side)
	_loft(acc, rings, ANG_LIMB, AN_LIMB, PedAtlas.ARM, m, true, false)
	# hand: first ring duplicates the wrist (same position / weights, hand UVs) -> no crack
	var wr := S + d * 0.55
	var hr := [
		_ring(wr, 0.029 * limb, 0.025 * limb, 0.0, {L: 0.75, Hn: 0.25}, 0.9, ax),
		_ring(wr + d * 0.075, 0.025, 0.050, 0.35, {Hn: 1.0}, 1.0, ax),
		_ring(wr + d * 0.125, 0.022, 0.046, 0.65, {Hn: 1.0}, 1.0, ax),
		_ring(wr + d * 0.165 + Vector3(0, 0, -0.008), 0.013, 0.036, 1.0, {Hn: 1.0}, 0.85, ax),
	]
	_loft(acc, hr, ANG_LIMB, AN_LIMB, PedAtlas.HAND, m, false, true)
	# thumb: small tube from the palm, pointing forward (-Z) and down
	var p0 := wr + d * 0.045 + Vector3(0, 0, -0.022) - ax * 0.004
	var p1 := p0 + d * 0.040 + Vector3(0, 0, -0.016)
	var p2 := p1 + d * 0.030 + Vector3(0, 0, -0.012)
	var tr := [
		_ring(p0, 0.015, 0.015, 0.2, {Hn: 1.0}, 0.9, ax),
		_ring(p1, 0.0125, 0.0125, 0.5, {Hn: 1.0}, 1.0, ax),
		_ring(p2, 0.0085, 0.0085, 0.8, {Hn: 1.0}, 1.0, ax),
	]
	_loft(acc, tr, ANG_ROUND6, AN_LIN6, PedAtlas.HAND, 1.0, true, true)

static func _leg(acc: Acc, p: Dictionary, side: int) -> void:
	var limb: float = p["limb"]
	var sfx := "_R" if side == 1 else "_L"
	var U := "UpperLeg" + sfx
	var L := "LowerLeg" + sfx
	var F := "Foot" + sfx
	var x := side * 0.082
	var inner := func(th: float) -> float: return 1.0 - 0.45 * maxf(0.0, -sin(deg_to_rad(th)))
	var back_knee := func(th: float) -> float: return 1.0 - 0.35 * maxf(0.0, -cos(deg_to_rad(th)))
	var rows := [
		# y, rx, rz, cz, weights, ao
		[0.975, 0.075, 0.080, 0.0, {U: 0.5, "Hips": 0.5}, 0.5],
		[0.900, 0.098, 0.098, 0.004, {U: 0.85, "Hips": 0.15}, 0.6],
		[0.720, 0.088, 0.092, 0.0, {U: 1.0}, 1.0],
		[0.500, 0.057, 0.063, -0.002, {U: 0.5, L: 0.5}, 0.8],
		[0.340, 0.058, 0.066, 0.012, {L: 1.0}, 1.0],
		[0.105, 0.032, 0.036, 0.0, {L: 0.75, F: 0.25}, 0.9],
		[0.060, 0.030, 0.034, 0.0, {F: 1.0}, 0.6],
	]
	var rings: Array = []
	for r in rows:
		var rg := _ring(Vector3(x, r[0], r[3]), r[1] * limb, r[2] * limb, (0.975 - r[0]) / 0.915, r[4], r[5])
		rg["aof"] = inner if r[0] > 0.6 else back_knee
		rings.append(rg)
	_loft(acc, rings, ANG_LIMB, AN_LIMB, PedAtlas.LEG, float(side), true, true)

static func _shoe(acc: Acc, side: int) -> void:
	var F := {"Foot_R" if side == 1 else "Foot_L": 1.0}
	var x := side * 0.082
	var sole := func(th: float) -> float: return 0.4 if cos(deg_to_rad(th)) < -0.6 else 1.0
	var rows := [
		# z, cy, rx, ry, ao
		[0.080, 0.042, 0.034, 0.042, 0.6],
		[0.040, 0.052, 0.042, 0.052, 0.9],
		[-0.040, 0.044, 0.046, 0.044, 1.0],
		[-0.130, 0.036, 0.047, 0.036, 1.0],
		[-0.215, 0.026, 0.030, 0.024, 0.8],
	]
	var rings: Array = []
	var ax := Vector3.RIGHT
	var az := Vector3.DOWN
	for r in rows:
		var rg := _ring(Vector3(x, r[1], r[0]), r[2], r[3], (0.080 - r[0]) / 0.295, F, r[4], ax, az)
		rg["pw"] = 0.75
		rg["aof"] = sole
		rings.append(rg)
	# ring angle 0 = top, 90 = +X; mirrored for the left foot
	_loft(acc, rings, ANG_SHOE, AN_SHOE, PedAtlas.SHOE, float(side), true, true)
