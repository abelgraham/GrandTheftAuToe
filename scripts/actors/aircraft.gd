class_name Aircraft
extends CharacterBody3D
## Flyable bush plane and helicopter. Arcade handling: they want to fly, and punish only hard arrivals.
## Plane: W/S throttle, A/D turn, Space nose up, Shift nose down. Helicopter: Space climbs, Shift
## descends, W/S fly forward and back, A/D turn. E gets out; in the air that means the parachute.

const BOUND_X := Vector2(-540.0, 540.0)
const BOUND_Z := Vector2(-90.0, 884.0)
const CEILING := 120.0
const PLANE_TOP := 46.0
const TAKEOFF := 19.0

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
	set_physics_process(true)


func airborne() -> bool:
	return global_position.y > 1.2 and not is_on_floor()


func board(who: Node3D) -> void:
	pilot = who
	_boarded_frame = Engine.get_physics_frames()


## Where the pilot steps out, on the left of the fuselage.
func door_spot() -> Vector3:
	return global_position - global_basis.x * 2.2 + Vector3(0, 0.05, 0)


func _physics_process(delta: float) -> void:
	if pilot == null and is_on_floor() and speed < 0.1:
		return   # parked: costs nothing
	var gas := 0.0
	var turn := 0.0
	var lift := 0.0
	if pilot != null:
		gas = Input.get_axis("move_back", "move_forward")
		turn = Input.get_axis("move_right", "move_left")
		lift = (1.0 if Input.is_physical_key_pressed(KEY_SPACE) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 0.0)
	drive(delta, gas, turn, lift)


## One step of flight from plain control values, so tests can fly without a keyboard.
func drive(delta: float, gas: float, turn: float, lift: float) -> void:
	var flying := airborne()
	if kind == "plane":
		throttle = clampf(throttle + gas * 0.6 * delta, 0.0, 1.0) if pilot != null else 0.0
		var target := throttle * PLANE_TOP
		speed = move_toward(speed, target, (9.0 if target > speed else (13.0 if not flying and gas < 0.0 else 4.0)) * delta)
		rotation.y += turn * (1.15 if flying else 0.9 * clampf(speed / 6.0, 0.0, 1.0)) * delta
		if speed > TAKEOFF * 0.85:
			var want := lift * 13.0
			if speed < TAKEOFF:
				want = -5.0 if flying else 0.0   # stalling
			climb = move_toward(climb, want, 16.0 * delta)
		else:
			climb = move_toward(climb, -9.0 if flying else -1.0, 9.0 * delta)
		_bank = lerpf(_bank, turn * 0.45 if flying else 0.0, 4.0 * delta)
		_pitch = lerpf(_pitch, clampf(climb / maxf(speed, 12.0), -0.35, 0.35), 4.0 * delta)
	else:
		var power := pilot != null
		speed = move_toward(speed, gas * 24.0 if flying else 0.0, 10.0 * delta)
		rotation.y += turn * 1.4 * delta * (1.0 if flying else 0.0)
		climb = move_toward(climb, (lift * 9.0) if power else -7.0, 14.0 * delta)
		_bank = lerpf(_bank, turn * 0.22 if flying else 0.0, 4.0 * delta)
		_pitch = lerpf(_pitch, -speed * 0.008, 4.0 * delta)
	var fwd := -global_basis.z
	velocity = Vector3(fwd.x * speed, climb, fwd.z * speed)
	if global_position.y >= CEILING and velocity.y > 0.0:
		velocity.y = 0.0
	var before := velocity
	move_and_slide()
	_contacts(before)
	global_position.x = clampf(global_position.x, BOUND_X.x, BOUND_X.y)
	global_position.z = clampf(global_position.z, BOUND_Z.x, BOUND_Z.y)
	model.rotation = Vector3(_pitch, 0.0, _bank)
	var rpm := (8.0 + throttle * 40.0) if kind == "plane" else 32.0
	if pilot != null or airborne():
		for s in _spin:
			if s.get_meta("axis", "z") == "y":
				s.rotate_y(rpm * delta)
			elif s.get_meta("axis", "z") == "x":
				s.rotate_x(rpm * delta)
			else:
				s.rotate_z(rpm * delta)


## A gentle touchdown is free; flying into something is not.
func _contacts(before: Vector3) -> void:
	var lost := (before - get_real_velocity()).length()
	if get_slide_collision_count() == 0 or lost < 9.0:
		return
	speed *= 0.3
	throttle *= 0.4
	climb = maxf(climb, 0.0)
	if pilot != null and pilot.get("tumble") != null:
		pilot.get("tumble").hurt((lost - 9.0) * 2.4)
		if pilot.get("cam_rig") != null:
			pilot.get("cam_rig").add_kick(0.06, 0.16)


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
