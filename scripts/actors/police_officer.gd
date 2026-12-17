class_name PoliceOfficer
extends CharacterBody3D
## Foot cop. Chases Aaron over the navmesh, searches around the last known
## position, and gives up (stands down) when heat clears.

var leaving := false
var nav_map: RID
var model: Node3D

var _path := PackedVector3Array()
var _repath_t := 0.0
var _sight_t := 0.0
var _anim_t := 0.0
var _search_pt := Vector3.ZERO
var _search_wait := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _stuck_count := 0
var _leave_t := 0.0
var _path_i := 0
const ACCEL := 38.0  ## m/s^2: ramps up after leaving the car and eases through corners
const TURN_RATE := 11.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	model = CharacterBuilder.build_person(Color(0.1, 0.14, 0.3), Color(0.07, 0.09, 0.2), Color(0.05, 0.07, 0.15))
	add_child(model)
	add_to_group("police_units")
	add_to_group("officers")
	_last_pos = global_position
	_search_pt = global_position


func stand_down() -> void:
	leaving = true
	_leave_t = 6.0


func _physics_process(delta: float) -> void:
	_anim_t += delta
	var player := Wanted.player
	if player == null:
		return
	if leaving:
		_leave_t -= delta
		CharacterBuilder.animate(model, 0.0, _anim_t)
		if _leave_t <= 0.0:
			queue_free()
		return
	_sight_t -= delta
	if _sight_t <= 0.0:
		_sight_t = 0.25
		var eye := global_position + Vector3(0, 1.6, 0)
		var target := player.global_position + Vector3(0, 1.0, 0)
		if eye.distance_to(target) <= GameConfig.COP_SIGHT_RANGE * 0.8 and Wanted.has_los(eye, target):
			Wanted.report_sighting(player.global_position)
	var dest := player.global_position
	var spd := GameConfig.OFFICER_SPEED
	if Wanted.state != Wanted.State.PURSUIT:
		_search_wait -= delta
		if global_position.distance_to(_search_pt) < 1.5 or _search_pt == Vector3.ZERO:
			if _search_wait <= 0.0:
				_search_wait = randf_range(1.0, 3.0)
				var a := randf() * TAU
				var raw := Wanted.last_known_pos + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 18.0)
				_search_pt = NavigationServer3D.map_get_closest_point(nav_map, raw) if nav_map.is_valid() else raw
			dest = global_position
			spd = 0.0
		else:
			dest = _search_pt
			spd = GameConfig.OFFICER_SPEED * 0.6
	_move(dest, spd, delta)
	_check_stuck(delta, spd)


func _move(dest: Vector3, spd: float, delta: float) -> void:
	var flat := Vector3(dest.x - global_position.x, 0, dest.z - global_position.z)
	var want := Vector2.ZERO
	if spd > 0.0 and flat.length() >= 1.0:
		_repath_t -= delta
		if _repath_t <= 0.0 or _path.is_empty():
			_repath_t = 0.4
			_path = NavigationServer3D.map_get_path(nav_map, global_position, dest, true) if nav_map.is_valid() else PackedVector3Array()
			_path_i = 1 if _path.size() > 1 else 0
		var next := _next_waypoint(dest)
		var dir := Vector3(next.x - global_position.x, 0, next.z - global_position.z).normalized()
		want = Vector2(dir.x, dir.z) * spd
	# Velocity eases toward the wanted velocity (no instant direction flips or stops).
	var cur := Vector2(velocity.x, velocity.z).move_toward(want, ACCEL * delta)
	velocity.x = cur.x
	velocity.z = cur.y
	if cur.length() > 0.4:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-cur.x, -cur.y), clampf(TURN_RATE * delta, 0.0, 1.0))
	velocity.y = -0.5 if is_on_floor() else velocity.y - GameConfig.GRAVITY * delta
	move_and_slide()
	CharacterBuilder.animate(model, Vector2(velocity.x, velocity.z).length(), _anim_t)


## Next point to steer for. The index only moves forward along the path, so a path computed a
## moment ago never sends the officer back toward waypoints already passed.
func _next_waypoint(dest: Vector3) -> Vector3:
	var pos := Vector2(global_position.x, global_position.z)
	while _path_i < _path.size() - 1:
		var cur := Vector2(_path[_path_i].x, _path[_path_i].z)
		var nxt := Vector2(_path[_path_i + 1].x, _path[_path_i + 1].z)
		var seg := nxt - cur
		var passed := seg.length_squared() > 0.0001 and (pos - cur).dot(seg) > seg.length_squared()
		if pos.distance_to(cur) < 0.7 or passed:
			_path_i += 1
		else:
			break
	return _path[_path_i] if _path_i < _path.size() else dest


## Stuck recovery: re-path first, then hop to the closest navmesh point toward
## the target, and finally give up (Wanted spawns a replacement).
func _check_stuck(delta: float, spd: float) -> void:
	if spd > 0.0 and global_position.distance_to(_last_pos) < 0.03:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
	_last_pos = global_position
	if _stuck_t > 2.0:
		_stuck_t = 0.0
		_path = PackedVector3Array()
		_stuck_count += 1
		if _stuck_count >= 3:
			queue_free()
		elif nav_map.is_valid():
			global_position = NavigationServer3D.map_get_closest_point(nav_map, global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))) + Vector3(0, 0.1, 0)
			reset_physics_interpolation()
