class_name Aircraft
extends CharacterBody3D
## Flyable bush plane and helicopter. Arcade handling: they want to fly, and punish only hard arrivals.
## Plane: W/S throttle, A/D turn, jump (Space) nose up, sprint (Shift) nose down. Helicopter: Space
## climbs, Shift descends, W/S fly forward and back, A/D turn. E gets out; in the air that means the parachute.

const BOUND_X := Vector2(-540.0, 540.0)
const BOUND_Z := Vector2(-90.0, 884.0)
const CEILING := 120.0
const PLANE_TOP := 46.0
const TAKEOFF := 19.0
const STALL := 17.0
const THRUST := 11.0
const GRAVITY := 9.8
const HARD_DOWN := 7.5     # m/s onto the gear before something breaks
const HARD_HIT := 11.0     # m/s into anything else before something breaks
const WRECK_RESET := 45.0  # seconds before a wreck is hauled home (once nobody is near)

var kind := "plane"        # "plane" | "heli"
var pilot: Node3D = null
var speed := 0.0
var throttle := 0.0
var climb := 0.0
var display_name := "bush plane"
var model: Node3D
var _spin: Array[Node3D] = []
var _bank := 0.0
var _pitch := 0.0
var _boarded_frame := -1
var _motor: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _rpm := 0.0             # 0 stopped, 1 flat out: the engine spools, it does not switch on
var hp := 100.0
var wrecked := false
var attitude := 0.0         # nose up, radians
var roll := 0.0             # right wing down is negative
var _wreck_t := 0.0
var _home := Transform3D()
var _homed := false
var _smoke: GPUParticles3D
var _debris: Array = []     # [node, velocity, spin, original parent, original transform]


func _init(k := "plane") -> void:
	kind = k
	display_name = "bush plane" if k == "plane" else "helicopter"


func _ready() -> void:
	add_to_group("aircraft")
	collision_layer = 1
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.6, 1.6, 6.0) if kind == "plane" else Vector3(2.0, 2.0, 4.6)
	cs.shape = sh
	cs.position.y = sh.size.y * 0.5
	add_child(cs)
	model = Node3D.new()
	add_child(model)
	if kind == "plane":
		_build_plane()
	else:
		_build_heli()
	for part in model.find_children("*", "MeshInstance3D", true, false):
		var m := part as MeshInstance3D
		m.set_meta("paint", m.material_override)
		var size := m.mesh.get_aabb().size
		if maxf(size.x, maxf(size.y, size.z)) > 1.2 and absf(m.position.x) + size.x * 0.5 > 1.5 or m.get_parent() != model or absf(m.position.z) > 2.9:
			m.set_meta("tears_off", true)   # wings, tail, rotors
	_motor = _loop(AudioGen.propeller() if kind == "plane" else AudioGen.rotor(), 220.0)
	_wind = _loop(AudioGen.whoosh(), 60.0)
	set_physics_process(true)


func _loop(stream: AudioStream, dist: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = &"SFX"
	p.max_distance = dist
	p.unit_size = 14.0
	p.volume_db = -60.0
	add_child(p)
	return p


func _process(delta: float) -> void:
	if wrecked:
		_fall_apart(delta)
		_wreck_t += delta
		var eye := get_viewport().get_camera_3d()
		if _wreck_t > WRECK_RESET and pilot == null and (eye == null or eye.global_position.distance_to(global_position) > 60.0):
			repair()
	var goal := 0.0
	if pilot != null and not wrecked:
		goal = 0.3 + 0.7 * (throttle if kind == "plane" else clampf(absf(climb) / 9.0 + absf(speed) / 40.0 + 0.35, 0.0, 1.0))
	_rpm = move_toward(_rpm, goal, delta * (0.45 if goal > _rpm else 0.3))
	if _rpm <= 0.01:
		if _motor.playing:
			_motor.stop()
			_wind.stop()
		return
	if not _motor.playing:
		_motor.play()
		_wind.play()
	_motor.pitch_scale = (0.55 + 0.75 * _rpm) if kind == "plane" else (0.6 + 0.45 * _rpm)
	_motor.volume_db = lerpf(-30.0, -6.0, clampf(_rpm * 1.6, 0.0, 1.0))
	_wind.pitch_scale = 0.7 + absf(speed) / PLANE_TOP * 0.6
	_wind.volume_db = lerpf(-48.0, -16.0, clampf((absf(speed) - 8.0) / 34.0, 0.0, 1.0))


func airborne() -> bool:
	return global_position.y > 1.2 and not is_on_floor()


func board(who: Node3D) -> void:
	pilot = who
	_boarded_frame = Engine.get_physics_frames()


## Where the pilot steps out: left of the fuselage, or the right if a wall is in the way.
func door_spot() -> Vector3:
	var from := global_position + Vector3(0, 1.0, 0)
	for side in [-2.2, 2.2, -3.2, 3.2]:
		var spot: Vector3 = global_position + global_basis.x * float(side) + Vector3(0, 0.05, 0)
		var q := PhysicsRayQueryParameters3D.create(from, spot + Vector3(0, 1.0, 0), 1)
		q.exclude = [get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return keep_over_land(spot)
	return keep_over_land(global_position + Vector3(0, 2.4, 0))


## There is no ground south of the old town west of Minneapolis, so nothing flies or floats there.
static func keep_over_land(p: Vector3) -> Vector3:
	p.x = clampf(p.x, BOUND_X.x, BOUND_X.y)
	p.z = clampf(p.z, BOUND_Z.x, BOUND_Z.y)
	var west := SouthMetro.METRO.position.x + 4.0
	if p.z > 96.0 and p.x < west:
		if p.z - 96.0 < west - p.x:
			p.z = 96.0
		else:
			p.x = west
	return p


func _physics_process(delta: float) -> void:
	if not _homed:
		_homed = true
		_home = global_transform
	if pilot == null and is_on_floor() and speed < 0.1:
		return   # parked: costs nothing
	var gas := 0.0
	var turn := 0.0
	var lift := 0.0
	if pilot != null:
		gas = Input.get_axis("move_back", "move_forward")
		turn = Input.get_axis("move_right", "move_left")
		lift = Input.get_action_strength("jump") - Input.get_action_strength("sprint")
	drive(delta, gas, turn, lift)


## One step of flight from plain control values, so tests can fly without a keyboard.
func drive(delta: float, gas: float, turn: float, lift: float) -> void:
	var flying := airborne() or (climb < -4.0 and not is_on_floor())   # a dive is flight right down to the snow
	if wrecked:
		gas = 0.0
		turn = 0.0
		lift = 0.0
	if kind == "plane":
		_fly_plane(delta, gas, turn, lift, flying)
	else:
		_fly_heli(delta, gas, turn, lift, flying)
	var fwd := -global_basis.z
	var along := speed * (cos(attitude) if kind == "plane" else 1.0)
	velocity = Vector3(fwd.x * along, climb, fwd.z * along)
	if global_position.y >= CEILING and velocity.y > 0.0:
		velocity.y = 0.0
	var before := velocity
	var banked := absf(roll)
	var nose := attitude
	var was_down := is_on_floor()
	move_and_slide()
	_contacts(before, not was_down, banked, nose)   # the last metre of a dive still counts as flying
	global_position = keep_over_land(global_position)
	model.rotation = Vector3(attitude, 0.0, roll)
	var rpm := (8.0 + throttle * 40.0) if kind == "plane" else 32.0
	if (pilot != null or airborne()) and not wrecked:
		for s in _spin:
			if s.get_meta("axis", "z") == "y":
				s.rotate_y(rpm * delta)
			elif s.get_meta("axis", "z") == "x":
				s.rotate_x(rpm * delta)
			else:
				s.rotate_z(rpm * delta)


## Thrust against drag along the nose, gravity trading height for speed, a wing that stops flying
## below the stall, and turns made by banking.
func _fly_plane(delta: float, gas: float, turn: float, lift: float, flying: bool) -> void:
	throttle = clampf(throttle + gas * 0.6 * delta, 0.0, 1.0) if pilot != null and not wrecked else 0.0
	var drag := THRUST * speed * absf(speed) / (PLANE_TOP * PLANE_TOP) + (0.6 if flying else 2.0)
	var accel := throttle * THRUST - drag - GRAVITY * sin(attitude) * 0.75
	if not flying and gas < 0.0:
		accel -= 11.0   # wheel brakes
	if wrecked and not flying:
		accel = -18.0
	speed = clampf(speed + accel * delta, 0.0, PLANE_TOP * 1.35)
	var pitch_goal := lift * (0.42 if lift > 0.0 else 0.26)
	if flying and speed < STALL:
		pitch_goal = -0.45   # the nose falls through until there is air over the wing again
	elif not flying:
		pitch_goal = maxf(pitch_goal, 0.0) if speed > TAKEOFF * 0.85 else 0.0
	attitude = lerpf(attitude, pitch_goal, 1.0 - exp(-2.4 * delta))
	roll = lerpf(roll, turn * 0.85 if flying else 0.0, 1.0 - exp(-2.6 * delta))
	if flying:
		rotation.y += clampf(GRAVITY * tan(roll) / maxf(speed, 12.0), -1.2, 1.2) * 1.7 * delta
	else:
		rotation.y += turn * 0.9 * clampf(speed / 6.0, 0.0, 1.0) * delta
	var wing := clampf((speed - STALL * 0.6) / (STALL * 0.5), 0.0, 1.0)   # 1 flying, 0 stalled
	var want := speed * sin(attitude) * wing - 11.0 * (1.0 - wing) - absf(sin(roll)) * 1.5
	if not flying and want <= 0.0:
		want = -1.0
	if flying and speed < 30.0 and banked_level() and not wrecked:
		want = maxf(want, -_sink_limit())   # an unhurried, wings-level approach is helped down
	climb = move_toward(climb, want, (14.0 if speed >= STALL else GRAVITY) * delta)


func banked_level() -> bool:
	return absf(roll) < 0.3


func _fly_heli(delta: float, gas: float, turn: float, lift: float, flying: bool) -> void:
	var power := pilot != null and not wrecked
	# it leans first and speeds up after, and keeps drifting when you let go
	var goal := gas * 26.0 if flying and power else 0.0
	speed = move_toward(speed, goal, (8.0 if gas != 0.0 else 4.0 if flying else 20.0) * delta)
	rotation.y += turn * 1.4 * delta * (1.0 if flying and power else 0.0)
	var want := maxf(lift * 9.0, -_sink_limit()) if power else -22.0
	climb = move_toward(climb, want, (12.0 if power else GRAVITY) * delta)
	roll = lerpf(roll, turn * 0.22 if flying else 0.0, 1.0 - exp(-3.0 * delta))
	attitude = lerpf(attitude, -gas * 0.22 if flying else 0.0, 1.0 - exp(-2.5 * delta))


## Flare assist: the closer to the ground, the gentler the way down.
func _sink_limit() -> float:
	return lerpf(3.5, 13.0, clampf(global_position.y / 14.0, 0.0, 1.0))


## What the world did to us this step: a kind touchdown is free, anything else bends metal.
func _contacts(before: Vector3, was_flying: bool, banked: float, nose: float) -> void:
	var hit := 0.0
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		var into := -before.dot(n)
		if n.y > 0.6:   # the ground, or a roof
			if was_flying:
				var sloppy := banked > 0.45 or nose < -0.22
				if into > HARD_DOWN or (sloppy and before.length() > 12.0):
					hit = maxf(hit, maxf(into * 1.6, maxf(14.0, before.length() * 0.6) if sloppy else 0.0))   # nose first at speed is the end of it
		elif into > 4.0:
			hit = maxf(hit, into)
	if hit <= 4.0:
		return
	speed *= 0.35
	throttle *= 0.3
	climb = maxf(climb, 0.0)
	damage((hit - 4.0) * (7.0 if hit > HARD_HIT else 3.0), hit)


func damage(amount: float, hit := 12.0) -> void:
	if wrecked:
		return
	hp -= amount
	if pilot != null and pilot.get("tumble") != null:
		if pilot.get("cam_rig") != null:
			pilot.get("cam_rig").add_kick(0.06, clampf(hit * 0.01, 0.05, 0.16))
		pilot.get("tumble").hurt(maxf(0.0, hit - 8.0) * 2.2)
	if hp < 65.0:
		_start_smoke()
	if hp <= 0.0:
		_wreck()


func _wreck() -> void:
	wrecked = true
	_wreck_t = 0.0
	throttle = 0.0
	_start_smoke()
	var host := get_tree().current_scene
	if host == null:
		host = get_tree().root
	for k in 6:
		var off := Vector3(randf_range(-2, 2), randf_range(0.5, 2.0), randf_range(-2, 2))
		GunFx.muzzle_flash(host, global_position + off, Vector3.UP, 7.0)
		GunFx.impact(host, global_position + off, "cover", 10)
	for part in model.find_children("*", "MeshInstance3D", true, false):
		var m := part as MeshInstance3D
		if m.has_meta("tears_off"):
			var at := m.global_transform
			var out := (at.origin - global_position).normalized()
			_debris.append([m, velocity * 0.4 + out * randf_range(4, 9) + Vector3(0, randf_range(4, 8), 0),
				Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)), m.get_parent(), m.transform])
			m.top_level = true
			m.global_transform = at
	var burnt := CharacterBuilder.mat(Color(0.06, 0.055, 0.05), 1.0)
	for part in model.find_children("*", "MeshInstance3D", true, false):
		if randf() < 0.55:
			(part as MeshInstance3D).material_overlay = null
			(part as MeshInstance3D).material_override = burnt
	if pilot != null and pilot.has_method("leave_aircraft"):
		pilot.call_deferred("leave_aircraft")


func repair() -> void:
	wrecked = false
	hp = 100.0
	speed = 0.0
	climb = 0.0
	attitude = 0.0
	roll = 0.0
	velocity = Vector3.ZERO
	for d in _debris:
		var m: MeshInstance3D = d[0]
		m.top_level = false
		m.transform = d[4]
	_debris.clear()
	for part in model.find_children("*", "MeshInstance3D", true, false):
		var m := part as MeshInstance3D
		if m.has_meta("paint"):
			m.material_override = m.get_meta("paint")
	if _smoke != null:
		_smoke.emitting = false
	if _homed:
		global_transform = _home
		model.rotation = Vector3.ZERO
		reset_physics_interpolation()


func _start_smoke() -> void:
	if _smoke == null:
		_smoke = GPUParticles3D.new()
		_smoke.amount = 36
		_smoke.lifetime = 2.2
		_smoke.local_coords = false
		_smoke.position = Vector3(0, 1.6, -1.8)
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.spread = 18.0
		pm.initial_velocity_min = 1.5
		pm.initial_velocity_max = 3.0
		pm.gravity = Vector3(0.4, 1.0, 0.2)
		pm.scale_min = 0.6
		pm.scale_max = 1.8
		_smoke.process_material = pm
		var puff := SphereMesh.new()
		puff.radius = 0.3
		puff.height = 0.6
		puff.radial_segments = 6
		puff.rings = 3
		var soot := StandardMaterial3D.new()
		soot.albedo_color = Color(0.1, 0.1, 0.11, 0.55)
		soot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		soot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		puff.material = soot
		_smoke.draw_pass_1 = puff
		add_child(_smoke)
	_smoke.emitting = true


func _fall_apart(delta: float) -> void:
	for d in _debris:
		var m: MeshInstance3D = d[0]
		var v: Vector3 = d[1]
		if v == Vector3.ZERO:
			continue
		v.y -= GRAVITY * delta
		var at := m.global_position + v * delta
		var spin: Vector3 = d[2]
		if at.y < 0.15:
			at.y = 0.15
			v = Vector3(v.x * 0.4, -v.y * 0.25, v.z * 0.4)
			d[2] = spin * 0.4
			if v.length() < 1.2:
				v = Vector3.ZERO
		m.global_position = at
		m.rotate_x(spin.x * delta)
		m.rotate_z(spin.z * delta)
		d[1] = v


# ------------------------------------------------------------------ models
func _part(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	return CharacterBuilder.mesh(parent if parent else model, CharacterBuilder.box(size), pos, mat, rot)


func _tube(r0: float, r1: float, h: float, pos: Vector3, mat: Material, rot := Vector3(PI / 2.0, 0, 0)) -> MeshInstance3D:
	return CharacterBuilder.mesh(model, CharacterBuilder.cyl(r0, r1, h, 10), pos, mat, rot)


func _build_plane() -> void:
	var paint := CharacterBuilder.mat(Color(0.92, 0.72, 0.14), 0.4)
	var trim := CharacterBuilder.mat(Color(0.32, 0.12, 0.45), 0.4)   # Vikings purple cheatline
	var dark := CharacterBuilder.mat(Color(0.08, 0.09, 0.11), 0.5)
	var glass := CharacterBuilder.mat(Color(0.35, 0.55, 0.68), 0.1)
	_tube(0.62, 0.72, 2.6, Vector3(0, 1.25, -0.9), paint)        # cabin
	_tube(0.72, 0.2, 3.0, Vector3(0, 1.3, 1.9), paint)           # tail cone
	_tube(0.5, 0.62, 0.6, Vector3(0, 1.22, -2.5), trim)          # cowl
	_tube(0.02, 0.22, 0.34, Vector3(0, 1.22, -2.95), dark)       # spinner
	_part(Vector3(1.0, 0.45, 1.1), Vector3(0, 1.86, -0.95), glass)
	_part(Vector3(10.4, 0.14, 1.35), Vector3(0, 2.18, -0.75), paint)   # high wing
	_part(Vector3(10.5, 0.15, 0.22), Vector3(0, 2.18, -1.34), trim)
	for sx in [-1.0, 1.0]:
		_part(Vector3(0.07, 1.25, 0.1), Vector3(sx * 1.55, 1.55, -0.8), dark, Vector3(0, 0, sx * -0.95))   # struts
		_part(Vector3(0.1, 0.85, 0.12), Vector3(sx * 0.85, 0.62, -1.2), dark, Vector3(0, 0, sx * 0.5))     # gear legs
		_tube(0.34, 0.34, 0.24, Vector3(sx * 1.08, 0.34, -1.2), dark, Vector3(0, 0, PI / 2.0))             # tundra tyres
		_part(Vector3(1.7, 0.09, 0.8), Vector3(sx * 0.9, 1.45, 3.1), paint)                                # tailplane
	_part(Vector3(0.1, 1.45, 0.9), Vector3(0, 2.15, 3.15), trim, Vector3(0.28, 0, 0))                      # fin
	_tube(0.13, 0.13, 0.12, Vector3(0, 0.55, 3.0), dark, Vector3(0, 0, PI / 2.0))
	var prop := Node3D.new()
	prop.position = Vector3(0, 1.22, -3.08)
	model.add_child(prop)
	_part(Vector3(0.14, 2.3, 0.05), Vector3.ZERO, dark, Vector3.ZERO, prop)
	_spin.append(prop)


func _build_heli() -> void:
	var paint := CharacterBuilder.mat(Color(0.3, 0.13, 0.46), 0.35)
	var gold := CharacterBuilder.mat(Color(0.95, 0.76, 0.18), 0.4)
	var dark := CharacterBuilder.mat(Color(0.08, 0.09, 0.11), 0.5)
	var glass := CharacterBuilder.mat(Color(0.35, 0.55, 0.68), 0.1)
	var pod := CharacterBuilder.mesh(model, CharacterBuilder.sphere(1.0), Vector3(0, 1.35, -0.4), paint)
	pod.scale = Vector3(0.95, 0.85, 1.55)
	var nose := CharacterBuilder.mesh(model, CharacterBuilder.sphere(1.0), Vector3(0, 1.42, -1.15), glass)
	nose.scale = Vector3(0.82, 0.68, 0.95)
	_tube(0.3, 0.12, 3.6, Vector3(0, 1.55, 2.4), paint)
	_part(Vector3(1.9, 0.12, 0.6), Vector3(0, 1.55, 3.5), gold)
	_part(Vector3(0.09, 1.3, 0.55), Vector3(0, 2.0, 4.15), gold, Vector3(0.3, 0, 0))
	_tube(0.12, 0.16, 0.5, Vector3(0, 2.35, -0.2), dark, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		_tube(0.07, 0.07, 3.0, Vector3(sx * 1.0, 0.1, -0.3), dark)                 # skids
		for z in [-1.2, 0.5]:
			_part(Vector3(0.08, 0.75, 0.08), Vector3(sx * 0.82, 0.45, z), dark, Vector3(0, 0, sx * 0.45))
	var rotor := Node3D.new()
	rotor.position = Vector3(0, 2.65, -0.2)
	rotor.set_meta("axis", "y")
	model.add_child(rotor)
	_part(Vector3(8.4, 0.05, 0.3), Vector3.ZERO, dark, Vector3.ZERO, rotor)
	_part(Vector3(0.3, 0.05, 8.4), Vector3.ZERO, dark, Vector3.ZERO, rotor)
	_spin.append(rotor)
	var tail := Node3D.new()
	tail.position = Vector3(0.2, 1.75, 4.2)
	tail.set_meta("axis", "x")
	model.add_child(tail)
	_part(Vector3(0.04, 1.3, 0.12), Vector3.ZERO, dark, Vector3.ZERO, tail)
	_spin.append(tail)
