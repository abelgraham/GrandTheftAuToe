class_name WheelchairRider
extends Node
## Keeps a seated person and their wheelchair turning and rolling as one, spins the wheels and makes the arms push.
## The body's rotation.y is the heading (game code turns it as it likes); this eases it and brings the chair along.

const OFFSET := Vector3(0, -0.31, 0.06)
const HALF_TRACK := 0.3
const WHEEL_R := 0.3
const TURN_RATE := 2.6            # rad/s: a chair swings round, it does not snap

var body: Node3D
var chair: Node3D
var watch_player := false         # turn to Aaron when nobody else is steering the heading
var roll_home := Vector3.INF      # set to let him roll up to greet, and back again
var _yaw := 0.0
var _target := 0.0              # where the game last asked him to face
var _last := Vector3.INF
var _phase := 0.0
var _effort := 0.0


static func attach(holder: Node3D, p_body: Node3D, p_chair: Node3D) -> WheelchairRider:
	var r := WheelchairRider.new()
	r.name = "Rider"
	r.body = p_body
	r.chair = p_chair
	r._yaw = p_body.rotation.y
	r._target = r._yaw
	holder.add_child(r)
	return r


func _process(delta: float) -> void:
	var holder := get_parent() as Node3D
	if not is_instance_valid(body) or holder == null or delta <= 0.0:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if absf(wrapf(body.rotation.y - _yaw, -PI, PI)) > 0.0001:
		_target = body.rotation.y   # someone (dialogue, a script) turned him: that is the new heading
	var want := _target
	if player and (watch_player or roll_home != Vector3.INF):
		var to := player.global_position - holder.global_position
		var near := Vector2(to.x, to.z).length() < 6.0
		if near:
			want = atan2(-to.x, -to.z) - holder.global_rotation.y
		if roll_home != Vector3.INF:
			var goal := roll_home
			if near and Vector2(to.x, to.z).length() > 2.3:
				var step := Vector3(to.x, 0, to.z).limit_length(1.2)
				goal = roll_home + step
			var at := holder.global_position
			holder.global_position = at.move_toward(Vector3(goal.x, at.y, goal.z), 0.8 * delta)
	var before := _yaw
	_yaw = rotate_toward(_yaw, want, TURN_RATE * delta)
	var spin := wrapf(_yaw - before, -PI, PI) / delta
	var moved := Vector3.ZERO
	if _last != Vector3.INF:
		moved = (holder.global_position - _last) / delta
	_last = holder.global_position
	var forward := -(Basis(Vector3.UP, _yaw + holder.global_rotation.y)).z
	var speed := moved.dot(forward)
	body.rotation.y = _yaw
	chair.rotation.y = _yaw
	body.position = Basis(Vector3.UP, _yaw) * OFFSET
	var wheel_speed := {"WheelL": speed - spin * HALF_TRACK, "WheelR": speed + spin * HALF_TRACK}
	for key in wheel_speed:
		var w := chair.get_node_or_null(key) as Node3D
		if w:
			w.rotate_x(-wheel_speed[key] / WHEEL_R * delta)
	_push(delta, wheel_speed["WheelL"], wheel_speed["WheelR"])


func _push(delta: float, left: float, right: float) -> void:
	var parts: Dictionary = body.get_meta("parts", {})
	if not parts.has("armL"):
		return
	_effort = move_toward(_effort, clampf(maxf(absf(left), absf(right)) * 1.8, 0.0, 1.0), delta * 4.0)
	if _effort < 0.05:
		if body.has_meta("rolling"):
			body.remove_meta("rolling")
			CharacterBuilder.seat_pose(body)
		return
	body.set_meta("rolling", true)   # the animator lets the arm pivots drive while this is set
	_phase += delta * 6.5
	for side in ["L", "R"]:
		var v: float = left if side == "L" else right
		var stroke := sin(_phase) * signf(v if absf(v) > 0.02 else 1.0)
		(parts["arm" + side] as Node3D).rotation.x = lerpf(0.45, -0.15 + stroke * 0.75, _effort)
		(parts["arm" + side] as Node3D).rotation.z = (-0.12 if side == "L" else 0.12) * _effort
		(parts["elbow" + side] as Node3D).rotation.x = lerpf(0.7, 0.55 + cos(_phase) * 0.45, _effort)
