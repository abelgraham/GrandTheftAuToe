class_name CrashFx
extends RefCounted
## Cheap, reversible car crash detail. All state lives in a Dictionary stored as meta "crash" on the Vehicle:
## the body meshes keep their original transforms and are only moved/scaled (no mesh rebuild), so reset() restores them.
## Hit by impact speed and direction: panel dents, hood crumple, hanging bumper, cracked then missing glass,
## broken lamps, sparks, pooled debris (max 12), smoke at heavy damage, crunch sound, camera kick.
## vehicle.gd calls CrashFx.on_step() once per physics tick; tests/tools may call apply_hit() directly.

const HIT_MIN := 4.0            ## impact speed (m/s) below which nothing happens
const COOLDOWN := 0.3
const MAX_DEBRIS := 12
const FULL_IMPACT := 22.0       ## impact speed that counts as a full-strength hit

static var _debris: Array = []  # pooled MeshInstance3D
static var _debris_i := 0
static var _crack_mat: StandardMaterial3D
static var _dead_lamp: StandardMaterial3D
static var _crunch: AudioStreamWAV
static var _meshes: Dictionary = {}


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
	for g: MeshInstance3D in _state(v)["glass"]:
		if g.visible and g.position.z < 0.2:
			_shatter(v, g)
			g.visible = false


## Apply one hit at `local_point` (vehicle space) with the given impact speed (m/s). Returns the new damage 0..1.
static func apply_hit(v: Node3D, local_point: Vector3, impact: float) -> float:
	if v.get("model") is Node3D:
		StaticMerge.drop_proxy(v.get("model"))   # before _state lists the body meshes
	var st := _state(v)
	var s := clampf(impact / FULL_IMPACT, 0.0, 1.2)
	var dmg := clampf(damage_of(v) + s * 0.6, 0.0, 1.0)
	v.set_meta("crash_damage", dmg)
	st["damage"] = dmg
	var inward := Vector3(-local_point.x, 0.0, -local_point.z)
	inward = inward.normalized() if inward.length() > 0.01 else Vector3.FORWARD
	var front := local_point.z < 0.0
	var reach := 1.1 + 1.4 * s
	var def: Dictionary = st["def"]
	for mi: MeshInstance3D in st["body"]:
		var o: Transform3D = st["orig"][mi]
		# where the part really is: many are modelled with their position in the vertices, origin at zero
		var box := o * mi.mesh.get_aabb()
		var p := box.get_center()
		# distance to the part's surface, not its middle, so long bumpers and grilles are reached end to end
		var near := local_point.clamp(box.position, box.end)
		near.y = lerpf(near.y, p.y, 0.7)
		var w := clampf(1.0 - near.distance_to(local_point) / reach, 0.0, 1.0) * clampf(s * 1.5, 0.0, 1.0)
		var d: Vector4 = def.get(mi, Vector4.ZERO)   # xyz = push, w = crumple amount
		var ax := absf(inward.x) > absf(inward.z)
		var seed_f := fposmod(p.x * 7.3 + p.z * 3.1, 1.0) - 0.5
		# the end that was hit folds in: everything on that nose or tail shoves back, more the closer it is
		var nose := p.z * local_point.z > 0.0 and absf(p.z) > 1.7 and absf(local_point.z) > 1.7
		if nose:
			w = maxf(w, clampf(s * 0.8, 0.0, 0.8))
		if w <= 0.0:
			continue
		var push := inward * w * 0.46
		var hood := p.y > 0.8 and p.y < 1.2 and absf(p.z) > 0.8 and (p.z < 0.0) == front
		var bumper := absf(p.z) > 2.2 and p.y < 0.62 and (p.z < 0.0) == front
		d.x += push.x
		d.z += push.z
		d.y += (0.06 * w if hood else (-0.12 * w if bumper else 0.0)) + seed_f * 0.05 * w
		d.w = clampf(d.w + w * (0.9 if hood else 0.5), 0.0, 1.0)
		def[mi] = d
		_pose(mi, o, d, ax, bumper, hood, seed_f, front)
		# bumpers and the mirror that took the whole blow fly off at heavy damage
		if bumper and dmg > 0.8 and w > 0.6 and mi.visible and mi.get_meta("crash_gone", false) == false:
			mi.set_meta("crash_gone", true)
			_spawn_debris(v, mi, inward)
			mi.visible = false
		elif nose and dmg > 0.55 and w > 0.35 and mi.visible and box.size.x < 1.0 and box.size.y < 0.3 and p.y < 0.85 and mi.get_meta("crash_gone", false) == false:
			if fposmod(p.x * 13.7 + p.y * 5.3 + p.z * 2.9, 1.0) < dmg - 0.35:
				mi.set_meta("crash_gone", true)
				_spawn_debris(v, mi, inward)   # grille slats, badges, lamp bezels
				mi.visible = false
			else:
				mi.position += Vector3(0, -0.06 * dmg, 0)
				mi.rotate_z((0.5 if p.x >= 0.0 else -0.5) * dmg * 0.6)
		elif p.y > 0.95 and absf(p.x) > 0.9 and absf(p.x - local_point.x) < 0.7 and absf(p.z - local_point.z) < 1.0 and mi.visible and w > 0.4:
			mi.set_meta("crash_gone", true)
			_spawn_debris(v, mi, inward)   # side mirror
			mi.visible = false
	for g: MeshInstance3D in st["glass"]:
		var gw := clampf(1.0 - g.position.distance_to(local_point) / (reach + 1.0), 0.0, 1.0)
		if dmg > 0.3 or gw * s > 0.3:
			if dmg > 0.75 and gw > 0.2:
				if g.visible:
					_shatter(v, g)
				g.visible = false
			elif g.visible:
				g.material_override = _cracked()
	for l: MeshInstance3D in st["lamps"]:
		if l.position.distance_to(local_point) < reach * 0.9 and s > 0.35:
			l.material_override = _dead()
			if l.get_meta("crash_gone", false) == false:
				l.set_meta("crash_gone", true)
				_spawn_debris(v, l, inward, true)
	sparks(v, local_point, int(6 + 14 * s))
	_sound(v, clampf(0.4 + s, 0.0, 1.0))
	_shake(v, s * 1.7)
	_smoke(v, st, front)
	return dmg


## Restore the car to showroom condition.
static func reset(v: Node3D) -> void:
	if not v.has_meta("crash"):
		return
	var st: Dictionary = v.get_meta("crash")
	for mi: MeshInstance3D in st["body"]:
		mi.transform = st["orig"][mi]
		mi.visible = true
		mi.set_meta("crash_gone", false)
	for k in ["glass", "lamps"]:
		for mi: MeshInstance3D in st[k]:
			mi.material_override = st["mat"][mi]
			mi.visible = true
			mi.set_meta("crash_gone", false)
	(st["def"] as Dictionary).clear()
	st["damage"] = 0.0
	v.set_meta("crash_damage", 0.0)
	if st["smoke"] != null:
		(st["smoke"] as CPUParticles3D).emitting = false


## --- state / classification ---------------------------------------------------------------------

static func _state(v: Node3D) -> Dictionary:
	if v.has_meta("crash"):
		return v.get_meta("crash")
	var st := {"body": [], "glass": [], "lamps": [], "orig": {}, "mat": {}, "def": {}, "damage": 0.0,
		"hit_t": -9.0, "spark_t": -9.0, "smoke": null, "spark": null, "audio": null}
	var model: Node = v.get("model") if v.get("model") != null else v
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if _under(m, model, ["Wheel", "SteerPivot", "SteeringWheel", "RadioDisplay", "RadioLabel", "LightRed", "LightBlue", "FarProxy"]):
			continue
		var mat := m.material_override as StandardMaterial3D
		st["mat"][m] = m.material_override
		if m.name.begins_with("HeadLamp") or m.name.begins_with("TailLamp"):
			st["lamps"].append(m)
		elif mat != null and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a < 0.9 and mat.emission_enabled == false:
			st["glass"].append(m)
		elif mat != null and mat.emission_enabled and mat.emission_energy_multiplier > 0.2 and absf(m.position.z) > 2.0 and m.position.y > 0.4:
			st["lamps"].append(m)   # builder lamps are un-named: front lens / tail lights sit at the car ends
		else:
			st["body"].append(m)
			st["orig"][m] = m.transform
	for g in st["glass"]:
		st["orig"][g] = g.transform
	v.set_meta("crash", st)
	return st


static func _under(n: Node, root: Node, names: Array) -> bool:
	var p := n
	while p != null and p != root:
		for nm: String in names:
			if str(p.name).begins_with(nm):
				return true
		p = p.get_parent()
	return false


## Pose a body mesh from its original transform plus the accumulated deformation.
static func _pose(mi: MeshInstance3D, o: Transform3D, d: Vector4, _ax: bool, bumper: bool, hood: bool, seed_f: float, front: bool) -> void:
	var t := o
	t.origin = o.origin + Vector3(d.x, d.y, d.z)
	var b := o.basis
	# crumple: squash along the push axis, sheared and bent so panels look dented, not just smaller
	var sq := 1.0 - 0.28 * d.w
	var push := Vector3(d.x, 0.0, d.z)
	if push.length() > 0.001:
		var pn := push.normalized()
		var sc := Basis.IDENTITY.scaled(Vector3.ONE - pn.abs() * (1.0 - sq))
		b = sc * b
	var bend := Basis.from_euler(Vector3(seed_f * 0.35 * d.w, seed_f * 0.5 * d.w, seed_f * 0.4 * d.w))
	if hood:
		bend = Basis.from_euler(Vector3((0.22 if front else -0.22) * d.w * (1.0 if hood else 0.0), 0, seed_f * 0.2 * d.w))
		b = b.scaled(Vector3(1.0, 1.0 + 0.4 * d.w, 1.0))
	if bumper:
		bend = Basis.from_euler(Vector3(0.1 * d.w, 0.0, (0.35 if seed_f > 0 else -0.5) * d.w))   # one end hangs low
	t.basis = bend * b
	var c := mi.mesh.get_aabb().get_center()
	t.origin += o.basis * c - t.basis * c
	mi.transform = t


## --- effects ------------------------------------------------------------------------------------

static func _cracked() -> StandardMaterial3D:
	if _crack_mat == null:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.6, 0.72, 0.8, 0.45))
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for k in 14:   # a few radiating lines from a star point + rings
			var a := rng.randf() * TAU
			var len := rng.randf_range(30.0, 90.0)
			for step in int(len):
				var px := 64 + int(cos(a + step * 0.004) * step)
				var py := 64 + int(sin(a + step * 0.004) * step)
				if px >= 0 and px < 128 and py >= 0 and py < 128:
					img.set_pixel(px, py, Color(0.95, 0.97, 1.0, 0.95))
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.2
		_crack_mat = m
	return _crack_mat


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


static func _smoke(v: Node3D, st: Dictionary, front: bool) -> void:
	if float(st["damage"]) < 0.6:
		return
	var p: CPUParticles3D = st["smoke"]
	if p == null or not is_instance_valid(p):
		p = CPUParticles3D.new()
		p.amount = 14
		p.lifetime = 1.8
		p.direction = Vector3.UP
		p.spread = 18.0
		p.initial_velocity_min = 0.8
		p.initial_velocity_max = 1.6
		p.gravity = Vector3(0, 0.6, 0)
		p.scale_amount_min = 1.0
		p.scale_amount_max = 2.2
		var q := QuadMesh.new()
		q.size = Vector2(0.7, 0.7)
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.45))
		grow.add_point(Vector2(1, 1.0))
		p.scale_amount_curve = grow
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.25, 0.25, 0.27, 0.6)
		mat.albedo_texture = GunFx.soft_tex()   # round soft puffs, not flat squares
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		q.material = mat
		p.mesh = q
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 0.8))
		gr.set_color(1, Color(1, 1, 1, 0.0))
		p.color_ramp = gr
		p.local_coords = false
		v.add_child(p)
		st["smoke"] = p
	p.position = Vector3(0, 1.0, -1.5 if front else 1.6)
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
	for n in v.get_tree().root.find_children("*", "CameraRig", true, false):
		return n
	return null


static func _spawn_debris(v: Node3D, src: MeshInstance3D, dir: Vector3, small := false) -> void:
	var host := v.get_parent()
	if host == null:
		return
	while _debris.size() < MAX_DEBRIS:
		var d := MeshInstance3D.new()
		d.top_level = true
		d.visible = false
		host.add_child(d)
		_debris.append(d)
	var d: MeshInstance3D = _debris[_debris_i % MAX_DEBRIS]
	_debris_i += 1
	if not is_instance_valid(d):
		_debris.clear()
		return
	if d.get_parent() != host:
		d.reparent(host)
	d.mesh = src.mesh
	d.material_override = src.material_override if not small else _dead()
	d.scale = src.global_transform.basis.get_scale() * (0.7 if small else 1.0)
	d.global_transform = Transform3D(src.global_transform.basis, src.global_position)
	d.visible = true
	var start := d.global_position
	var out := -dir * 0.0 + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(1.5, 3.5)
	var vel := out + Vector3(0, randf_range(3.0, 5.0), 0)
	var tw := d.create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(d):
			var pos := start + Vector3(vel.x * t, vel.y * t - 9.8 * 0.5 * t * t, vel.z * t)
			d.global_position = Vector3(pos.x, maxf(pos.y, 0.08), pos.z)
			d.rotate_x(0.25)
			d.rotate_z(0.18), 0.0, 1.0, 1.0)
	tw.tween_interval(3.5)
	tw.tween_callback(func() -> void:
		if is_instance_valid(d):
			d.visible = false)


## A few pooled shards from a broken window (reuses the debris pool).
static func _shatter(v: Node3D, g: MeshInstance3D) -> void:
	var shard := BoxMesh.new()
	shard.size = Vector3(0.12, 0.12, 0.01)
	for i in 3:
		var tmp := MeshInstance3D.new()
		tmp.mesh = shard
		tmp.material_override = _cracked()
		tmp.global_transform = Transform3D(g.global_transform.basis, g.global_position + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3)))
		v.add_child(tmp)
		_spawn_debris(v, tmp, Vector3.ZERO, false)
		tmp.queue_free()
