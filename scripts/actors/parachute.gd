class_name Parachute
extends Node3D
## Aaron's way down from an aircraft. A short freefall, the canopy cracks open, then it glides like a
## ram-air wing: A/D turn, W dives for speed, S brakes. Brake before touching down to stay on his feet.

const AUTO_OPEN := 0.9      # seconds of freefall before it opens by itself (jump opens it sooner)

var active := false
var opened := false
var player: CharacterBody3D
var heading := 0.0
var _t := 0.0
var _open := 0.0            # 0 packed, 1 full
var _speed := 0.0           # forward glide
var _sink := 0.0
var _drift := Vector3.ZERO  # what is left of the aircraft's speed
var _bank := 0.0
var _canopy: Node3D


func _ready() -> void:
	_canopy = Node3D.new()
	_canopy.position.y = 5.2
	add_child(_canopy)
	FieldKit.parachute(self, _canopy)
	visible = false


func start(velocity: Vector3, yaw: float) -> void:
	FieldKit.wear_pack(player.model)
	active = true
	opened = false
	heading = yaw
	_t = 0.0
	_open = 0.0
	_bank = 0.0
	_drift = Vector3(velocity.x, 0.0, velocity.z)
	_speed = 4.0
	_sink = maxf(0.0, -velocity.y)   # jumping from a climbing plane does not throw him upward
	visible = false


func stop() -> void:
	active = false
	opened = false
	visible = false
	if player != null:
		FieldKit.drop_pack(player.model)


## One physics step. `steer` is (turn -1..1 right positive, pitch -1 dive .. 1 brake).
func step(delta: float, steer: Vector2, pull: bool) -> void:
	_t += delta
	if not opened and (pull or _t > AUTO_OPEN or _near_ground(9.0)):
		opened = true
		visible = true
		if player.get("cam_rig") != null:
			player.get("cam_rig").add_kick(0.05, 0.12)   # the jerk of it catching
	_drift = _drift.move_toward(Vector3.ZERO, (14.0 if opened else 3.0) * delta)
	var turn := 0.0
	if opened:
		_open = move_toward(_open, 1.0, 2.4 * delta)
		turn = steer.x
		var glide := 8.0 + (5.0 if steer.y < 0.0 else 4.5) * -steer.y
		var sink := 4.5 - (2.0 if steer.y > 0.0 else -3.0) * steer.y
		_speed = move_toward(_speed, glide * _open, 7.0 * delta)
		_sink = move_toward(_sink, sink, (16.0 if _sink > sink else 6.0) * delta)
		heading -= turn * 1.5 * delta
	else:
		_sink = move_toward(_sink, 30.0, 14.0 * delta)
	_bank = lerpf(_bank, -turn * 0.4, 1.0 - exp(-4.0 * delta))
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	player.velocity = _drift + fwd * _speed + Vector3(0.0, -_sink, 0.0)
	player.move_and_slide()
	# the canopy unfurls from a bundle, sways, and leans into turns
	var k := _open * _open * (3.0 - 2.0 * _open)
	_canopy.scale = Vector3(0.15 + 0.85 * k, 0.4 + 0.6 * k, 0.5 + 0.5 * k)
	for cord in get_tree().get_nodes_in_group("chute_lines"):
		(cord as Node3D).visible = _open > 0.7
	rotation = Vector3(steer.y * 0.12 + sin(_t * 1.7) * 0.025, heading, _bank + sin(_t * 2.3) * 0.03)


func soft_landing() -> bool:
	return opened and _sink < 3.6


func _near_ground(height: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(player.global_position, player.global_position + Vector3(0, -height, 0), 1)
	q.exclude = [player.get_rid()]
	return not player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
