class_name PoliceCar
extends Vehicle
## AI cruiser. Drives the road graph toward the dispatch point / player,
## searches around the last known position, and stands down when heat clears.

var leaving := false
## False once the officers have gotten out: an empty cruiser brakes to a stop and stays
## where it is. Only a car with a driver at the wheel pursues or searches.
var has_driver := true
var display_name_unit := "Cruiser"
var _repath_t := 0.0
var _sight_t := 0.0
var _search_target := Vector3.ZERO
var _search_wait := 0.0
var _leave_t := 0.0
var _siren: AudioStreamPlayer3D
var _flash := 0.0


func _ready() -> void:
	enterable = false
	owned = true
	display_name = "Police Cruiser"
	body_color = Color(0.08, 0.08, 0.1)
	super._ready()
	ai_active = true
	add_to_group("police_units")
	add_to_group("police_cars")
	_siren = AudioStreamPlayer3D.new()
	_siren.stream = AudioGen.siren()
	_siren.volume_db = -8.0
	_siren.max_distance = 120.0
	_siren.unit_size = 14.0
	add_child(_siren)
	_siren.play()
	_search_target = Wanted.last_known_pos


func _make_model() -> Node3D:
	return VehicleBuilder.build_sedan(body_color, true)


func _max_speed() -> float:
	return GameConfig.POLICE_CAR_SPEED_BASE + GameConfig.POLICE_CAR_SPEED_PER_HEAT * Wanted.heat


## The driver gets out (see Wanted._maintain_units). The car stops and stays parked.
func dismount() -> void:
	has_driver = false
	enterable = true   # an abandoned cruiser can be stolen
	owned = false
	_path = PackedVector3Array()
	throttle = 0.0


## The player takes the abandoned cruiser. It stops being a police unit (no more dispatch, no
## despawn, no stand-down timer) but keeps its livery and light bar, so everyone can see what it is.
func hijack() -> void:
	has_driver = false
	leaving = false
	ai_active = false
	owned = false
	stolen = true
	remove_from_group("police_units")
	remove_from_group("police_cars")
	if _siren:
		_siren.stop()
	handbrake = false


func stand_down() -> void:
	leaving = true
	_leave_t = 8.0
	_siren.stop()


func _process(delta: float) -> void:
	_flash += delta * 8.0
	var r := model.get_node_or_null("LightRed") as MeshInstance3D
	var b := model.get_node_or_null("LightBlue") as MeshInstance3D
	if r and b and not leaving:
		r.visible = sin(_flash) > 0.0
		b.visible = sin(_flash) <= 0.0


func _ai_control(delta: float) -> void:
	if leaving:
		_leave_t -= delta
		throttle = 0.0
		speed = move_toward(speed, 0.0, 6.0 * delta)
		if _leave_t <= 0.0:
			queue_free()
		return
	if not has_driver:
		throttle = 0.0
		steer = 0.0
		handbrake = true
		_siren.stop()
		return
	handbrake = false
	var player := Wanted.player
	if player == null or graph == null:
		return
	_sight_t -= delta
	if _sight_t <= 0.0:
		_sight_t = 0.25
		_look_for_player(player)
	var ppos := player.global_position
	var max_spd := _max_speed()
	if Wanted.state == Wanted.State.PURSUIT:
		var d := global_position.distance_to(ppos)
		if d < 30.0 and Wanted.has_los(global_position + Vector3(0, 1, 0), ppos + Vector3(0, 1, 0)):
			ai_drive_to(ppos, max_spd, delta, 5.0)
			return
		_follow_graph_to(ppos, max_spd, delta)
	else:
		_search(delta, max_spd)


func _look_for_player(player: Player) -> void:
	var eye := global_position + Vector3(0, 1.3, 0)
	var target := player.global_position + Vector3(0, 1.0, 0)
	if eye.distance_to(target) <= GameConfig.COP_SIGHT_RANGE and Wanted.has_los(eye, target):
		Wanted.report_sighting(player.global_position)


func _follow_graph_to(dest: Vector3, max_spd: float, delta: float) -> void:
	_repath_t -= delta
	if _repath_t <= 0.0 or path_done():
		_repath_t = 1.5
		set_path(graph.find_path(global_position, dest))
	if ai_follow_path(delta, max_spd, 6.0):
		throttle = 0.0
		speed = move_toward(speed, 0.0, 15.0 * delta)


func _search(delta: float, max_spd: float) -> void:
	var anchor := Wanted.last_known_pos
	if global_position.distance_to(_search_target) < 12.0 or _search_target == Vector3.ZERO:
		_search_wait -= delta
		throttle = 0.0
		speed = move_toward(speed, 0.0, 10.0 * delta)
		if _search_wait <= 0.0:
			_search_wait = randf_range(1.0, 2.5)
			var n := graph.nearest(anchor)
			var conns := graph.astar.get_point_connections(n)
			if conns.is_empty() or randf() < 0.35:
				_search_target = graph.node_pos(n)
			else:
				_search_target = graph.node_pos(conns[randi() % conns.size()])
			set_path(graph.find_path(global_position, _search_target))
		return
	if ai_follow_path(delta, max_spd * 0.8, 6.0):
		_search_target = Vector3.ZERO
