class_name CrashFx
extends RefCounted
## Reversible car crash damage. All state lives in a Dictionary stored as meta "crash" on the Vehicle.
## Two layers: (1) a continuous dent field (one dent per face of the car) that displaces the vertices of the
## body meshes (small trim just rides along), so skin, trim, glass and lamps crumple together without tearing; a
## mesh is copied per damaged car only when a dent reaches it. (2) Part states driven by the damage of each face ("zone"): hood / trunk pop
## open, doors swing and sag, bumpers and grille hang then fall off, mirrors snap, glass cracks, crazes then
## shatters, lamps die, wheels toe out and wobble, wisps then steam then black smoke. reset() restores all of it.
## vehicle.gd calls on_step() once per physics tick and tick() to let loose parts flap; tools may call apply_hit().

const HIT_MIN := 4.0            ## impact speed (m/s) below which nothing happens
const COOLDOWN := 0.3
const MAX_DEBRIS := 24
const DEBRIS_STAYS := 12.0      ## seconds a lost part lies in the road
const FULL_IMPACT := 22.0       ## impact speed that counts as a full-strength hit

static var _debris: Array = []  # pooled MeshInstance3D
static var _debris_i := 0
static var _crack_mat: StandardMaterial3D
static var _dead_lamp: StandardMaterial3D
static var _crunch: AudioStreamWAV
static var _sources: Dictionary = {}   # mesh instance id -> [mesh, subdivided surfaces]
static var _crazed_mat: StandardMaterial3D
static var _under_mat: StandardMaterial3D
static var _shard: BoxMesh
static var _camera_rig: Node


## --- public API -------------------------------------------------------------------------------

static func damage_of(v: Node) -> float:
	return float(v.get_meta("crash_damage", 0.0))


## Called every physics tick from Vehicle with the forward speed from before movement.
static func on_step(v: CharacterBody3D, pre_speed: float) -> void:
	if absf(pre_speed) < HIT_MIN - 1.0:
		return
	var st := _state(v)
	var now := Time.get_ticks_msec() * 0.001
	var dir := -v.global_transform.basis.z * signf(pre_speed)
	for i in v.get_slide_collision_count():
		var c := v.get_slide_collision(i)
		var n := c.get_normal()
		if n.y >= 0.7:
			continue
		var head_on := clampf(-dir.dot(n), 0.0, 1.0)
		var impact := absf(pre_speed) * head_on
		var graze := absf(pre_speed) * (1.0 - head_on)
		if graze > 5.0 and now - float(st["spark_t"]) > 0.12:
			st["spark_t"] = now
			sparks(v, v.to_local(c.get_position()), mini(int(graze), 14))
			_sound(v, 0.25)
		if impact >= HIT_MIN and now - float(st["hit_t"]) > COOLDOWN:
			st["hit_t"] = now
			var at := v.to_local(c.get_position())
			apply_hit(v, at, impact)
			_hit_other(c, v, impact, now)
			var who: Object = v.get("driver")
			var tumble: Variant = who.get("tumble") if who != null else null   # only Aaron has one
			if tumble != null:
				if impact >= EJECT_SPEED and pre_speed > 0.0 and at.z < -1.0:
					_burst_windshield(v)
					tumble.eject.call_deferred(v, impact)
					return
				tumble.hurt((impact - 9.0) * 2.4)
			var seat: Node3D = v.get("driver_seat")
			if seat != null:   # whoever is at the wheel flinches
				for body in seat.get_children():
					if body is Node3D and body.has_meta("parts"):
						UbcDriver.play(body as Node3D, "Hit_Head" if impact > 9.0 else "Hit_Chest")
			return


const EJECT_SPEED := 19.0   # m/s head-on (about 43 mph): out through the glass


static func _burst_windshield(v: Node3D) -> void:
	for p: Dictionary in _state(v)["parts"]:
		if p["group"] == "glass" and (p["centre"] as Vector3).z < 0.2:
			p["crack"] = 9.0
			_glass(v, p)


## The car that was run into crumples too.
static func _hit_other(c: KinematicCollision3D, v: Node, impact: float, now: float) -> void:
	var other := c.get_collider() as Node3D
	if other == null or other == v or not other.is_in_group("vehicles"):
		return
	var st := _state(other)
	if now - float(st["hit_t"]) > COOLDOWN:
		st["hit_t"] = now
		apply_hit(other, other.to_local(c.get_position()), impact * 0.8)


## Apply one hit at `local_point` (vehicle space) with the given impact speed (m/s). Returns the new damage 0..1.
static func apply_hit(v: Node3D, local_point: Vector3, impact: float) -> float:
	StaticMerge.drop_proxy(_model(v))   # before _state lists the body meshes; a dented car is drawn from its parts
	var st := _state(v)
	var s := clampf(impact / FULL_IMPACT, 0.0, 1.2)
	var dmg := clampf(damage_of(v) + s * 0.6, 0.0, 1.0)
	v.set_meta("crash_damage", dmg)
	st["damage"] = dmg

	# which face took it; a corner blow also counts for the neighbouring side
	var nx := absf(local_point.x) / HALF_W
	var nz := absf(local_point.z) / HALF_L
	var face := ("R" if local_point.z > 0.0 else "F") if nz >= nx * 0.98 else ("Rt" if local_point.x > 0.0 else "L")
	var end := face == "F" or face == "R"
	var zone: Dictionary = st["zone"]
	zone[face] = minf(float(zone[face]) + s * 0.75, 1.5)
	if end and nx > 0.6:
		var side := "Rt" if local_point.x > 0.0 else "L"
		zone[side] = minf(float(zone[side]) + s * 0.25, 1.5)

	var dents: Dictionary = st["dents"]
	var add := s * (0.5 if end else 0.3)
	var at := local_point.x if end else local_point.z
	if dents.has(face):
		var d: Vector2 = dents[face]   # x = where along the face, y = depth
		dents[face] = Vector2(lerpf(d.x, at, add / maxf(add + d.y, 0.001)), minf(maxf(d.y, add) + minf(d.y, add) * 0.6, 0.62 if end else 0.34))
	else:
		dents[face] = Vector2(at, add)

	for p: Dictionary in st["parts"]:
		if p["group"] == "glass":
			var near := clampf(1.35 - (p["centre"] as Vector3).distance_to(local_point) / 2.6, 0.0, 1.0)
			p["crack"] = float(p["crack"]) + s * near
	for w: Dictionary in st["wheels"]:
		var wp: Vector3 = w["centre"]
		var dist := Vector2(wp.x - local_point.x, wp.z - local_point.z).length()
		w["bend"] = minf(float(w["bend"]) + s * clampf(1.5 - dist / 1.3, 0.0, 1.0), 1.0)
	st["jolt"] = minf(float(st["jolt"]) + s * 0.25, 0.3)
	st["rest"] = false

	_update(v, st, local_point)
	sparks(v, local_point, int(6 + 14 * s))
	_sound(v, clampf(0.4 + s, 0.0, 1.0))
	_shake(v, s * 1.7)
	_smoke(v, st)
	return dmg


## Restore the car to showroom condition.
static func reset(v: Node3D) -> void:
	if not v.has_meta("crash"):
		return
	var st: Dictionary = v.get_meta("crash")
	for p: Dictionary in st["parts"]:
		var mi: MeshInstance3D = p["mi"]
		mi.mesh = p["mesh"]
		mi.transform = p["xf"]
		mi.material_override = p["mat"]
		mi.visible = p["vis"]
	for l: Dictionary in st["labels"]:
		var n: Node3D = l["node"]
		n.transform = l["xf"]
		n.visible = true
	for w: Dictionary in st["wheels"]:
		var n: Node3D = w["node"]
		n.position = w["pos"]
		n.rotation.y = w["rot"].y
		n.rotation.z = w["rot"].z
	for k in ["smoke", "spark", "audio"]:
		if is_instance_valid(st[k]):
			(st[k] as Node).queue_free()
	v.remove_meta("crash")   # the next hit starts from a clean slate
	v.set_meta("crash_damage", 0.0)
	var model := _model(v)
	if model.has_meta("proxy_key"):
		StaticMerge.proxy_vehicle(model, str(model.get_meta("proxy_key")))


## Loose panels flap with speed. Called every physics tick by Vehicle; does nothing for an intact or resting car.
static func tick(v: Node3D, delta: float) -> void:
	if not v.has_meta("crash"):
		return
	var st: Dictionary = v.get_meta("crash")
	if (st["loose"] as Array).is_empty():
		return
	var jolt := float(st["jolt"]) * exp(-2.5 * delta)
	var amp := jolt + clampf(absf(float(v.get("speed"))) / 30.0, 0.0, 1.0) * 0.09
	st["jolt"] = jolt
	var still := amp < 0.004
	if still and st["rest"]:
		return
	st["rest"] = still
	st["phase"] = float(st["phase"]) + delta * 17.0
	var sway := 0.0 if still else sin(float(st["phase"])) * amp
	for group: String in st["loose"]:
		var h: Dictionary = st["hinges"][group]
		_place(st, group, _hinge_xf(h, float(h["angle"]) + sway * float(h["flap"])))


## --- state / classification ---------------------------------------------------------------------

const HALF_W := 0.97
const HALF_L := 2.4


static func _model(v: Node3D) -> Node3D:
	return v.get("model") if v.get("model") is Node3D else v


static func _state(v: Node3D) -> Dictionary:
	if v.has_meta("crash"):
		return v.get_meta("crash")
	var st := {"parts": [], "labels": [], "wheels": [], "groups": {}, "hinges": {}, "loose": [], "gone": {},
		"zone": {"F": 0.0, "R": 0.0, "L": 0.0, "Rt": 0.0}, "dents": {}, "damage": 0.0, "jolt": 0.0, "phase": 0.0,
		"rest": false, "hit_t": -9.0, "spark_t": -9.0, "smoke": null, "spark": null, "audio": null}
	var model := _model(v)
	var trunk := model.get_node_or_null("Trunk") as MeshInstance3D
	var bed := trunk != null and trunk.mesh.get_aabb().size.z > 1.0   # pickup: the "trunk" lid is the tailgate
	for n: Node3D in model.find_children("*", "Node3D", true, false):
		if str(n.name).begins_with("Wheel"):
			st["wheels"].append({"node": n, "pos": n.position, "rot": n.rotation, "centre": _to_model(n, model).origin, "bend": 0.0})
			continue
		if not (n is MeshInstance3D or n is Label3D):
			continue
		if n.has_meta("crash_skip") or _under(n, model, ["Wheel", "SteerPivot", "RearPivot", "SteeringWheel", "Radio", "LightRed", "LightBlue", "FarProxy"]):
			continue
		var xf := _to_model(n, model)
		if n is Label3D:
			st["labels"].append({"node": n, "xf": n.transform, "posed": n.transform, "group": _group_at(xf.origin, Vector3.ZERO, bed)})
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var box := xf * mi.mesh.get_aabb()
		var group := _group_of(str(mi.name), box, mi.material_override as StandardMaterial3D, bed)
		var parent_xf := _to_model(mi.get_parent() as Node3D, model) if mi.get_parent() != model else Transform3D.IDENTITY
		var part := {"mi": mi, "mesh": mi.mesh, "xf": mi.transform, "mat": mi.material_override, "vis": mi.visible,
			"rel": xf, "parent_xf": parent_xf, "inv_parent": parent_xf.affine_inverse(), "box": box,
			"centre": box.get_center(), "group": group, "crack": 0.0, "key": "", "shift": Vector3.ZERO,
			"small": box.get_longest_axis_size() < 0.55}
		st["parts"].append(part)
		if not st["groups"].has(group):
			st["groups"][group] = []
		st["groups"][group].append(part)
	v.set_meta("crash", st)
	return st


static func _to_model(n: Node3D, model: Node3D) -> Transform3D:
	var x := n.transform
	var p := n.get_parent()
	while p != model and p is Node3D:
		x = (p as Node3D).transform * x
		p = p.get_parent()
	return x


static func _group_of(nm: String, box: AABB, mat: StandardMaterial3D, bed: bool) -> String:
	var c := box.get_center()
	var side := "R" if c.x > 0.0 else "L"
	var end := "F" if c.z < 0.0 else "R"
	if nm.begins_with("Glass"):
		return "glass"
	if nm.begins_with("HeadLamp") or nm.begins_with("TailLamp") or nm.begins_with("ReverseLamp") or nm.begins_with("IndicatorLamp"):
		return "lamp" + end + side
	match nm:
		"Hood": return "hood"
		"Trunk": return "body" if bed else "trunk"
		"DoorL": return "doorL"
		"DoorR": return "doorR"
		"BumperFront": return "bumperF"
		"BumperRear": return "bumperR"
		"Spoiler", "Tailgate", "Hatch": return "trunk"
		"Grille": return "grille"
		"MirrorL": return "mirrorL"
		"MirrorR": return "mirrorR"
		"Exhaust", "Fin", "RollBar", "Rack", "RoofSign": return "body"
		"Underside", "Cabin", "Deck", "FenderL", "FenderR", "QuarterL", "QuarterR", "NoseCap", "TailCap", "EngineBay": return "body"
	# builder lamps are un-named: recognised by their lit lens colour at the car ends
	if mat != null and mat.emission_enabled and mat.emission_energy_multiplier >= 0.35 and absf(c.z) > 2.0 and box.size.x < 0.6:
		return "lamp" + end + side
	return _group_at(c, box.size, bed)


static func _group_at(c: Vector3, size: Vector3, bed: bool) -> String:
	var side := "R" if c.x > 0.0 else "L"
	if size.x > 1.75 or size.z > 1.5:
		return "body"   # plow blades and other large pieces only deform
	if c.z < -2.18 and c.y < 0.55:
		return "bumperF"
	if c.z < -2.2 and c.y < 1.0:
		return "grille"   # grille, lamp bezels, front trim
	if c.z > 2.2 and c.y < 0.56:
		return "bumperR"
	if bed and c.z > 2.2 and c.y > 0.95:
		return "trunk"
	if absf(c.x) > 0.84 and c.y > 0.93 and c.y < 1.15 and c.z > -0.9 and c.z < -0.3:
		return "mirror" + side
	if absf(c.x) > 0.88 and c.y > 0.7 and c.y < 0.92 and c.z > -0.6 and c.z < 1.15 and size.z < 0.25:
		return "door" + side   # handles
	if c.z < -1.0 and c.y > 0.86 and absf(c.x) < 0.6:
		return "hood"   # badge, intake, scoop, ornament
	return "body"


static func _under(n: Node, root: Node, names: Array) -> bool:
	var p := n
	while p != null and p != root:
		for nm: String in names:
			if str(p.name).begins_with(nm):
				return true
		p = p.get_parent()
	return false


## --- damage state -> geometry -------------------------------------------------------------------

## Recompute every part from the zones and dents; only meshes a dent reaches are rebuilt.
static func _update(v: Node3D, st: Dictionary, hit: Vector3) -> void:
	var zone: Dictionary = st["zone"]
	var front := float(zone["F"])
	var rear := float(zone["R"])
	var dents: Dictionary = st["dents"]
	var groups: Dictionary = st["groups"]
	var hinges: Dictionary = st["hinges"]
	var loose: Array = st["loose"]
	var lopsided := 1.0 if (dents.get("F", Vector2.ZERO) as Vector2).x >= 0.0 else -1.0
	var fall := {}   # groups that come off now
	loose.clear()
	for group: String in groups:
		if st["gone"].has(group):
			continue
		var box: AABB = groups[group][0]["box"]
		for p: Dictionary in groups[group]:
			box = box.merge(p["box"])
		var side := 1.0 if group.ends_with("R") else -1.0
		var z := float(zone["Rt"] if side > 0.0 else zone["L"])
		var h: Dictionary = hinges.get(group, {})
		match group:
			"hood":
				if front > 0.3:   # hinged at the windscreen end, the nose lifts high enough to see over the roof
					h = _hinge(Vector3(0, box.end.y - 0.05, box.end.z), Vector3.RIGHT, lerpf(0.2, 0.95, smoothstep(0.3, 1.0, front)), 1.0)
			"trunk":
				if rear > 0.3:
					var a := lerpf(0.25, 0.95, smoothstep(0.3, 1.0, rear))
					var gate := box.size.z < 0.2 and str(groups[group][0]["mi"].name) != "Hatch"   # tailgate drops, lid and hatch lift
					var hinge_y := box.position.y if gate else (box.end.y if box.size.z < 0.2 else box.end.y - 0.05)
					h = _hinge(Vector3(0, hinge_y, box.position.z), Vector3.RIGHT, a * 1.5 if gate else -a, 0.8)
			"doorL", "doorR":
				if z >= 1.05:
					fall[group] = true
				elif z > 0.3:   # swings out on the front hinge, then sags on it
					h = _hinge(Vector3(side * 0.94, 0.6, box.position.z + 0.03), Vector3.UP, side * lerpf(0.2, 0.75, smoothstep(0.3, 0.9, z)), 1.4)
					h["sag"] = clampf(z - 0.55, 0.0, 0.4) * 0.3
			"bumperF", "bumperR":
				var d := front if group == "bumperF" else rear
				if d >= 1.15:
					fall[group] = true
				elif d > 0.3:   # one end lets go and hangs
					var endx := lopsided if group == "bumperF" else -lopsided
					h = _hinge(Vector3(endx * 0.85, 0.45, box.get_center().z), Vector3.BACK, endx * (0.06 if d < 0.55 else 0.19), 0.35)
					if d >= 0.55:
						h["yaw"] = endx * (0.14 if group == "bumperF" else -0.14)
			"grille":
				if front > 0.8:
					fall[group] = true
				elif front > 0.35:
					h = _hinge(Vector3(0, box.end.y, box.position.z), Vector3.RIGHT, -lerpf(0.2, 0.6, smoothstep(0.35, 0.8, front)), 0.6)
					h["drop"] = 0.05
			"lampFL", "lampFR", "lampRL", "lampRR":
				var d := front if group[4] == "F" else rear
				var hit_side := (hit.x >= 0.0) == (side > 0.0)
				if d > 0.95 and hit_side:
					fall[group] = true
				elif d > (0.55 if hit_side else 1.1):   # hanging on its wires
					h = _hinge(Vector3(box.get_center().x, box.position.y, box.get_center().z), Vector3.BACK, -side * 0.6, 0.8)
					h["drop"] = 0.07
				if d > (0.15 if hit_side else 0.55):
					for p: Dictionary in groups[group]:
						(p["mi"] as MeshInstance3D).material_override = _dead()
			"mirrorL", "mirrorR":
				if z > 0.55:
					fall[group] = true
				elif z > 0.2:
					h = _hinge(Vector3(side * 0.9, 0.99, box.get_center().z), Vector3.BACK, -side * 1.1, 1.0)
		if not h.is_empty() and not fall.has(group):
			hinges[group] = h
			loose.append(group)

	for p: Dictionary in st["parts"]:
		if st["gone"].has(p["group"]):
			continue
		var group: String = p["group"]
		if (p["mi"] as Node).has_meta("lofted") and hinges.has("hood") and GlbCars.available():
			# the plain filler block becomes a modelled engine, radiator and battery once there is something to see
			(p["mi"] as MeshInstance3D).mesh = GlbCars.engine_bay()[0]
			p["shift"] = (GlbCars.engine_bay()[1] as Vector3) - (p["xf"] as Transform3D).origin
			continue
		if p["small"]:   # trim, lamps, handles: carried along whole, no mesh copy
			p["shift"] = _field(p["centre"], dents) - (p["centre"] as Vector3)
		else:
			_deform(p, dents, group in ["hood", "trunk", "doorL", "doorR"] and (hinges.has(group) or fall.has(group)))
		if group == "glass":
			_glass(v, p)
	for l: Dictionary in st["labels"]:
		var posed: Transform3D = l["xf"]
		posed.origin = _field(posed.origin, dents)
		l["posed"] = posed
	for group: String in groups:
		if not st["gone"].has(group):
			_place(st, group, _hinge_xf(hinges[group], float(hinges[group]["angle"])) if hinges.has(group) else Transform3D.IDENTITY)

	for group: String in fall:
		st["gone"][group] = true
		var big: MeshInstance3D = null
		var best := -1.0
		for p: Dictionary in groups[group]:
			var size := (p["box"] as AABB).size.length()
			if size > best:
				best = size
				big = p["mi"]
		if big.visible:
			_spawn_debris(v, big)
		for p: Dictionary in groups[group]:
			(p["mi"] as MeshInstance3D).visible = false
		for l: Dictionary in st["labels"]:
			if l["group"] == group:
				(l["node"] as Node3D).visible = false

	for w: Dictionary in st["wheels"]:
		var bend := float(w["bend"])
		if bend < 0.2:
			continue
		var n: Node3D = w["node"]
		var side := 1.0 if (w["centre"] as Vector3).x > 0.0 else -1.0
		n.rotation.y = w["rot"].y + side * 0.34 * bend   # toed out
		n.rotation.z = w["rot"].z + side * 0.26 * bend   # cambered: it wobbles as it spins
		n.position = w["pos"] + Vector3(side * 0.05 * bend, -0.03 * bend, 0)


## Put every mesh and label of a group where its hinge transform (in model space) says.
static func _place(st: Dictionary, group: String, x: Transform3D) -> void:
	for p: Dictionary in st["groups"].get(group, []):
		var at := x * Transform3D(Basis.IDENTITY, p["shift"])
		(p["mi"] as Node3D).transform = (p["inv_parent"] as Transform3D) * at * (p["parent_xf"] as Transform3D) * (p["xf"] as Transform3D)
	for l: Dictionary in st["labels"]:
		if l["group"] == group:
			(l["node"] as Node3D).transform = x * (l["posed"] as Transform3D)


static func _hinge(pivot: Vector3, axis: Vector3, angle: float, flap: float) -> Dictionary:
	return {"pivot": pivot, "axis": axis, "angle": angle, "flap": flap, "sag": 0.0, "yaw": 0.0, "drop": 0.0}


static func _hinge_xf(h: Dictionary, angle: float) -> Transform3D:
	var b := Basis(h["axis"] as Vector3, angle)
	if h["sag"] != 0.0:
		b = b * Basis(Vector3.RIGHT, float(h["sag"]))
	if h["yaw"] != 0.0:
		b = Basis(Vector3.UP, float(h["yaw"])) * b
	var pivot: Vector3 = h["pivot"]
	return Transform3D(b, pivot - b * pivot - Vector3(0, h["drop"], 0))


## Where the dents move a point of the car. Continuous, so neighbouring panels stay joined.
static func _field(p: Vector3, dents: Dictionary) -> Vector3:
	var out := p
	for face: String in dents:
		var d: Vector2 = dents[face]
		var sgn := -1.0 if face == "F" or face == "L" else 1.0
		var end := face == "F" or face == "R"
		var deep := (HALF_L + 0.02 - sgn * p.z) if end else (HALF_W + 0.03 - sgn * p.x)
		var t := clampf(deep / (1.25 if end else 0.55), 0.0, 1.0)
		if t >= 1.0:
			continue
		var w := pow(1.0 - t, 1.6)
		if end:
			w *= lerpf(1.0, 0.45, smoothstep(0.2, 1.7, absf(p.x - d.x)))
		else:
			w *= 1.0 - smoothstep(0.3, 1.25, absf(p.z - d.x))
			w *= lerpf(1.0, 0.3, smoothstep(0.95, 1.4, p.y))   # the roof holds better than the doors
		if w <= 0.001:
			continue
		var push := d.y * w
		# creases: wavelengths of a metre or so, long enough for the mesh to follow without shredding
		if end:
			out.z -= sgn * push
			out.y += push * (0.16 * sin(p.z * 6.0 + p.x * 3.5) + (0.2 if p.y > 0.75 else -0.06))
			out.x += push * 0.07 * sin(p.y * 7.0 + p.z * 5.0)
			out.z += push * 0.08 * sin(p.x * 5.5 + p.y * 6.0)
		else:
			out.x -= sgn * push
			out.y += push * 0.08 * sin(p.z * 6.0 + p.y * 4.0)
			out.x += push * 0.12 * sin(p.z * 5.0 + p.y * 7.0)
	return out


## Swap in a crumpled copy of the part's mesh (mostly flat-shaded where it moved, so creases catch the light).
## `inner` adds a dark underside, needed once a panel is open and can be seen from behind.
static func _deform(p: Dictionary, dents: Dictionary, inner: bool) -> void:
	var box: AABB = p["box"]
	var key := "i" if inner else ""
	for face: String in dents:
		var d: Vector2 = dents[face]
		var near := box.position.z < d.x + 1.3 and box.end.z > d.x - 1.3
		var reaches := false
		match face:
			"F": reaches = box.position.z < -HALF_L + 1.3
			"R": reaches = box.end.z > HALF_L - 1.3
			"L": reaches = near and box.position.x < -HALF_W + 0.6
			"Rt": reaches = near and box.end.x > HALF_W - 0.6
		if reaches:
			key += "%s%.2f,%.2f;" % [face, d.x, d.y]
	if key == p["key"]:
		return
	p["key"] = key
	var rel: Transform3D = p["rel"]
	var inv := rel.affine_inverse()
	var mesh := ArrayMesh.new()
	for surf: Array in _source(p["mesh"]):
		var points: PackedVector3Array = surf[0]
		var index: PackedInt32Array = surf[4]
		var moved := PackedVector3Array()   # each shared corner is bent once
		var far := PackedByteArray()
		moved.resize(points.size())
		far.resize(points.size())
		for i in points.size():
			var at := rel * points[i]
			var to := _field(at, dents)
			moved[i] = points[i] if to == at else inv * to
			far[i] = 1 if at.distance_squared_to(to) > 0.0002 else 0
		var verts := PackedVector3Array()
		verts.resize(index.size())
		var norms: PackedVector3Array = (surf[1] as PackedVector3Array).duplicate()
		for i in range(0, index.size(), 3):
			var i0 := index[i]
			var i1 := index[i + 1]
			var i2 := index[i + 2]
			verts[i] = moved[i0]
			verts[i + 1] = moved[i1]
			verts[i + 2] = moved[i2]
			if far[i0] or far[i1] or far[i2]:
				var n := (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i])
				if n.length_squared() > 1e-12:
					n = n.normalized()
					if n.dot(norms[i] + norms[i + 1] + norms[i + 2]) < 0.0:
						n = -n
					# keep some of the old smooth normal: faceted, not shattered
					for k in 3:
						norms[i + k] = (n * 0.55 + norms[i + k] * 0.45).normalized()
		_add_surface(mesh, verts, norms, surf[2], surf[3])
		if inner:
			var bv := verts.duplicate()
			var bn := norms.duplicate()
			for i in range(0, verts.size(), 3):
				for k in 3:
					var j: int = i + [0, 2, 1][k]
					bv[i + k] = verts[j] - norms[j] * 0.012
					bn[i + k] = -norms[j]
			_add_surface(mesh, bv, bn, PackedVector2Array(), _underside())
	(p["mi"] as MeshInstance3D).mesh = mesh


static func _add_surface(mesh: ArrayMesh, verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, mat: Material) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	if not uvs.is_empty():
		a[Mesh.ARRAY_TEX_UV] = uvs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


## The mesh as unindexed triangles with long edges split (same edge -> same split, so no cracks). Shared by the fleet.
static func _source(mesh: Mesh) -> Array:
	var id := mesh.get_instance_id()
	if _sources.has(id):
		return _sources[id][1]
	var out := []
	for s in mesh.get_surface_count():
		var a: Array = (mesh as PrimitiveMesh).get_mesh_arrays() if mesh is PrimitiveMesh else mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv := PackedVector2Array()
		if a[Mesh.ARRAY_TEX_UV] != null:
			uv = a[Mesh.ARRAY_TEX_UV]
		var ix := PackedInt32Array()
		if a[Mesh.ARRAY_INDEX] != null:
			ix = a[Mesh.ARRAY_INDEX]
		var acc := [[], [], []]   # plain arrays: shared by reference through the recursion
		var count := ix.size() if not ix.is_empty() else v.size()
		for i in range(0, count, 3):
			var t := []
			for k in 3:
				var j := ix[i + k] if not ix.is_empty() else i + k
				t.append([v[j], n[j], uv[j] if not uv.is_empty() else Vector2.ZERO])
			_split(acc, t[0], t[1], t[2], 0)
		var seen := {}
		var points := PackedVector3Array()
		var index := PackedInt32Array()
		for q: Vector3 in acc[0]:
			if not seen.has(q):
				seen[q] = points.size()
				points.append(q)
			index.append(seen[q])
		out.append([points, PackedVector3Array(acc[1]), PackedVector2Array(acc[2] if not uv.is_empty() else []),
			null if mesh is PrimitiveMesh else mesh.surface_get_material(s), index])
	_sources[id] = [mesh, out]
	return out


static func _split(acc: Array, a: Array, b: Array, c: Array, depth: int) -> void:
	var ab := (a[0] as Vector3).distance_squared_to(b[0])
	var bc := (b[0] as Vector3).distance_squared_to(c[0])
	var ca := (c[0] as Vector3).distance_squared_to(a[0])
	var longest := maxf(ab, maxf(bc, ca))
	if longest < 0.16 or depth > 9:   # 0.4 m
		for q: Array in [a, b, c]:
			acc[0].append(q[0])
			acc[1].append(q[1])
			acc[2].append(q[2])
		return
	# rotate so that a-b is the longest edge, keeping the winding
	if longest == bc:
		var t := a
		a = b
		b = c
		c = t
	elif longest == ca:
		var t := c
		c = b
		b = a
		a = t
	var m := [(a[0] as Vector3).lerp(b[0], 0.5), ((a[1] as Vector3) + (b[1] as Vector3)).normalized(), (a[2] as Vector2).lerp(b[2], 0.5)]
	_split(acc, a, m, c, depth + 1)
	_split(acc, m, b, c, depth + 1)


## Cracked, then crazed white, then gone.
static func _glass(v: Node3D, p: Dictionary) -> void:
	var g: MeshInstance3D = p["mi"]
	var e := float(p["crack"])
	if not g.visible:
		return
	if e > 1.1:
		_shatter(v, p["centre"])
		g.visible = false
	elif e > 0.65:
		g.material_override = _crazed()
	elif e > 0.22:
		g.material_override = _cracked()


## --- effects ------------------------------------------------------------------------------------

static func _cracked() -> StandardMaterial3D:
	if _crack_mat == null:
		_crack_mat = _glass_mat(1, 0.5, 11)
	return _crack_mat


static func _crazed() -> StandardMaterial3D:
	if _crazed_mat == null:
		_crazed_mat = _glass_mat(5, 0.7, 23)
	return _crazed_mat


## `stars` impact points of radiating cracks; still tinted like the car glass, so a pane never looks missing.
static func _glass_mat(stars: int, alpha: float, seed_value: int) -> StandardMaterial3D:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.3, 0.4, alpha) if stars == 1 else Color(0.5, 0.58, 0.64, alpha))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for star in stars:
		var c := Vector2(64, 64) if star == 0 else Vector2(rng.randf_range(10, 118), rng.randf_range(10, 118))
		for k in 13:
			var a := rng.randf() * TAU
			for step in int(rng.randf_range(20.0, 80.0)):
				var q := c + Vector2.from_angle(a + step * 0.004) * step
				img.set_pixel(posmod(int(q.x), 128), posmod(int(q.y), 128), Color(0.78, 0.85, 0.92, 0.85))
		for ring in [7.0, 15.0]:   # concentric breaks
			for k in 90:
				if (k / 9) % 3 != 0:
					var q: Vector2 = c + Vector2.from_angle(TAU * k / 90.0) * float(ring)
					img.set_pixel(posmod(int(q.x), 128), posmod(int(q.y), 128), Color(0.85, 0.9, 1.0, 0.85))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.3
	return m


static func _underside() -> StandardMaterial3D:
	if _under_mat == null:
		_under_mat = StandardMaterial3D.new()
		_under_mat.albedo_color = Color(0.09, 0.09, 0.1)
		_under_mat.roughness = 0.75
		_under_mat.metallic = 0.3
	return _under_mat


static func _dead() -> StandardMaterial3D:
	if _dead_lamp == null:
		_dead_lamp = StandardMaterial3D.new()
		_dead_lamp.albedo_color = Color(0.16, 0.14, 0.13)
		_dead_lamp.roughness = 0.6
	return _dead_lamp


static func sparks(v: Node3D, local_pos: Vector3, count: int) -> void:
	var st := _state(v)
	var p: CPUParticles3D = st["spark"]
	if p == null or not is_instance_valid(p):
		p = CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 0.9
		p.lifetime = 0.35
		p.direction = Vector3.UP
		p.spread = 70.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 7.0
		p.gravity = Vector3(0, -14, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.0
		var q := QuadMesh.new()
		q.size = Vector2(0.05, 0.05)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.8, 0.35)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		q.material = mat
		p.mesh = q
		p.local_coords = false
		p.emitting = false
		v.add_child(p)
		st["spark"] = p
	p.position = local_pos + Vector3(0, 0.1, 0)
	p.amount = maxi(count, 4)
	p.restart()
	p.emitting = true


## Front damage: a thin grey wisp, then a white steam plume from the radiator; a wreck burns oily black.
static func _smoke(v: Node3D, st: Dictionary) -> void:
	var front := float(st["zone"]["F"])
	var rear := float(st["zone"]["R"])
	var dmg := float(st["damage"])
	var stage := 0
	if dmg >= 1.0 and (front > 1.1 or rear > 1.1):
		stage = 3
	elif front > 0.7:
		stage = 2
	elif front > 0.4 or dmg > 0.75:
		stage = 1
	if stage == 0:
		return
	var p: CPUParticles3D = st["smoke"]
	if p == null or not is_instance_valid(p):
		p = CPUParticles3D.new()
		p.direction = Vector3.UP
		p.gravity = Vector3(0, 0.6, 0)
		var q := QuadMesh.new()
		q.size = Vector2(0.7, 0.7)
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.4))
		grow.add_point(Vector2(1, 1.0))
		p.scale_amount_curve = grow
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = GunFx.soft_tex()   # round soft puffs, not flat squares
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		q.material = mat
		p.mesh = q
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1.0))
		gr.set_color(1, Color(1, 1, 1, 0.0))
		p.color_ramp = gr
		p.local_coords = false
		p.visibility_range_end = 90.0
		v.add_child(p)
		st["smoke"] = p
	if int(p.get_meta("stage", 0)) != stage:
		p.set_meta("stage", stage)
		var i := stage - 1
		p.color = [Color(0.55, 0.55, 0.58, 0.45), Color(0.95, 0.96, 0.98, 0.75), Color(0.07, 0.06, 0.06, 0.85)][i]
		p.amount = [8, 22, 26][i]
		p.lifetime = [1.4, 1.6, 2.6][i]
		p.spread = [14.0, 20.0, 18.0][i]
		p.initial_velocity_min = [0.6, 1.8, 1.0][i]
		p.initial_velocity_max = [1.1, 2.9, 1.9][i]
		p.scale_amount_min = [0.6, 1.0, 1.5][i]
		p.scale_amount_max = [1.1, 2.1, 2.9][i]
	p.position = Vector3(0, 0.95, -1.75 if front >= rear else 1.8)
	p.emitting = true


static func _sound(v: Node3D, vol: float) -> void:
	if _crunch == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var n := int(AudioGen.RATE * 0.45)
		var s := PackedFloat32Array()
		s.resize(n)
		var lp := 0.0
		for i in n:
			var t := float(i) / n
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35 - 0.25 * t)
			s[i] = lp * pow(1.0 - t, 2.2) * (1.0 + 0.8 * sin(t * 90.0)) * 0.9
		_crunch = AudioGen._make(s, false)
	var a: AudioStreamPlayer3D = (_state(v))["audio"]
	if a == null or not is_instance_valid(a):
		a = AudioStreamPlayer3D.new()
		a.stream = _crunch
		a.max_distance = 70.0
		a.unit_size = 10.0
		v.add_child(a)
		_state(v)["audio"] = a
	a.volume_db = lerpf(-14.0, 2.0, vol)
	a.pitch_scale = randf_range(0.85, 1.15)
	a.play()


static func _shake(v: Node, s: float) -> void:
	if not v.is_inside_tree():
		return
	var rig := _rig(v)
	if rig == null:
		return
	var k := 1.0 if v.get("player_driven") == true else 0.0
	if k == 0.0 and v is Node3D and rig.global_position.distance_to((v as Node3D).global_position) < 18.0:
		k = 0.35
	if k > 0.0:
		rig.add_kick(0.05 * s * k, 0.12 * s * k)


static func _rig(v: Node) -> Node:
	if not is_instance_valid(_camera_rig) or not _camera_rig.is_inside_tree():
		_camera_rig = null
		for n in v.get_tree().root.find_children("*", "CameraRig", true, false):
			_camera_rig = n
			break
	return _camera_rig


## Throw a copy of `src` off the car; it tumbles, lands the right way up and lies in the road for a while.
static func _spawn_debris(v: Node3D, src: MeshInstance3D) -> void:
	if not src.is_inside_tree():
		return
	var box := src.mesh.get_aabb()
	var at := src.global_transform
	at.origin = at * box.get_center()   # spin about the part, not about its mesh origin
	_toss(v, src.mesh, src.material_override, at, box.get_center(), (at.basis * box.size).abs().y * 0.5)


static func _toss(v: Node3D, mesh: Mesh, mat: Material, at: Transform3D, centre: Vector3, rest: float) -> void:
	var host := v.get_parent()
	if host == null or not v.is_inside_tree():
		return
	_debris = _debris.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	while _debris.size() < MAX_DEBRIS:
		var n := MeshInstance3D.new()
		n.top_level = true
		n.visible = false
		n.visibility_range_end = 90.0
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		host.add_child(n)
		_debris.append(n)
	var d: MeshInstance3D = _debris[_debris_i % MAX_DEBRIS]
	_debris_i += 1
	if d.get_parent() != host:
		d.reparent(host)
	if d.has_meta("tween"):
		(d.get_meta("tween") as Tween).kill()
	d.mesh = mesh
	d.material_override = mat
	var basis := at.basis
	var start := at.origin
	d.global_transform = Transform3D(basis, start - basis * centre)
	d.visible = true
	var away := start - v.global_position
	away.y = 0.0
	var carry: Vector3 = v.get("velocity") if v.get("velocity") is Vector3 else Vector3.ZERO
	var vel := away.normalized() * randf_range(1.5, 3.5) + carry * 0.35 + Vector3(randf_range(-1, 1), randf_range(2.5, 4.5), randf_range(-1, 1))
	var floor_y := v.global_position.y + rest + 0.02
	var drop := maxf(start.y - floor_y, 0.0)
	var flight := (vel.y + sqrt(vel.y * vel.y + 19.6 * drop)) / 9.8
	var turns := (1.0 if randf() < 0.5 else -1.0) * TAU
	var axis := basis.x.normalized()
	var yaw := randf_range(-2.5, 2.5)
	var tw := d.create_tween()
	d.set_meta("tween", tw)
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(d):
			var k := t / flight
			var pos := start + Vector3(vel.x * t, vel.y * t - 4.9 * t * t, vel.z * t)
			pos.y = maxf(pos.y, floor_y)
			var b := Basis(Vector3.UP, yaw * k) * Basis(axis, turns * k) * basis
			d.global_transform = Transform3D(b, pos - b * centre), 0.0, flight, flight)
	tw.tween_interval(DEBRIS_STAYS)
	tw.tween_callback(func() -> void:
		if is_instance_valid(d):
			d.visible = false)


## A few pooled shards from a broken window.
static func _shatter(v: Node3D, centre: Vector3) -> void:
	if not v.is_inside_tree():
		return
	if _shard == null:
		_shard = BoxMesh.new()
		_shard.size = Vector3(0.11, 0.015, 0.09)
	var at := v.global_transform * centre
	for i in 4:
		var b := Basis(Vector3.UP, randf() * TAU)
		_toss(v, _shard, _cracked(), Transform3D(b, at + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.25, 0.25))), Vector3.ZERO, 0.0)
