class_name PoliceCar
extends Vehicle
## AI cruiser. Drives the road graph toward the dispatch point / player,
## searches around the last known position, and stands down when heat clears.

var leaving := false
## "cruiser", "van" (tactical, level 5+) or "state" (State Patrol, level 6). Set before add_child.
var variant := "cruiser"
var _glow: OmniLight3D
var _ram_cd := 0.0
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
	if variant == "van":
		style = "wagon"
		display_name = "Tactical Van"
		body_color = Color(0.05, 0.07, 0.14)
	elif variant == "state":
		display_name = "State Patrol"
		body_color = Color(0.28, 0.04, 0.07)
	super._ready()
	_glow = OmniLight3D.new()
	_glow.position = Vector3(0, 2.1, 0.35)
	_glow.omni_range = 8.0
	_glow.light_energy = 1.6
	_glow.shadow_enabled = false
	_glow.distance_fade_enabled = true
	_glow.distance_fade_begin = 35.0
	_glow.distance_fade_length = 10.0
	add_child(_glow)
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
	if variant == "van":
		var van := VehicleBuilder.build("wagon", body_color, true)
		var steel := CharacterBuilder.mat(Color(0.09, 0.11, 0.18), 0.6)
		CharacterBuilder.mesh(van, CharacterBuilder.box(Vector3(1.86, 0.78, 1.65)), Vector3(0, 1.62, 1.45), steel)
		CharacterBuilder.mesh(van, CharacterBuilder.box(Vector3(1.9, 0.1, 1.67)), Vector3(0, 1.5, 1.45), CharacterBuilder.mat(Color(0.9, 0.9, 0.92), 0.5))
		for sx in [-1.0, 1.0]:
			var tag := CharacterBuilder.label(van, "TACTICAL", Vector3(sx * 0.96, 1.75, 1.45), 0.26, Color(0.95, 0.95, 1.0))
			tag.rotation.y = sx * PI / 2.0
		return van
	var car := VehicleBuilder.build_sedan(body_color, true)
	if variant == "state":
		for n in car.get_children():
			if n is Label3D and (n as Label3D).text == "POLICE":
				(n as Label3D).text = "STATE PATROL"
				(n as Label3D).font_size = int((n as Label3D).font_size * 0.65)
				(n as Label3D).modulate = Color(0.25, 0.05, 0.08)
	return car


func _max_speed() -> float:
	var top := GameConfig.POLICE_CAR_SPEED_BASE + GameConfig.POLICE_CAR_SPEED_PER_HEAT * float(GameConfig.POLICE_SPEED_STEPS[Wanted.heat])
	return top * (0.9 if variant == "van" else 1.0)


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
	remove_from_group("police_roadblock")
	if _glow:
		_glow.visible = false
	if _siren:
		_siren.stop()
	handbrake = false


func stand_down() -> void:
	leaving = true
	_leave_t = 8.0
	_siren.stop()


func _process(delta: float) -> void:
	_flash += delta
	_ram_cd = maxf(0.0, _ram_cd - delta)
	var r := model.get_node_or_null("LightRed") as MeshInstance3D
	var b := model.get_node_or_null("LightBlue") as MeshInstance3D
	var live := is_in_group("police_units") and not leaving
	# alternating double strobe: red-red, then blue-blue
	var red_side := fmod(_flash * 1.6, 1.0) < 0.5
	var strobe := fmod(_flash * 6.4, 1.0) < 0.7
	if r and b and live:
		r.visible = red_side and strobe
		b.visible = not red_side and strobe
	if _glow:
		_glow.visible = live
		_glow.light_color = Color(1.0, 0.12, 0.1) if red_side else Color(0.15, 0.3, 1.0)
	if _siren and _siren.playing and Wanted.player:
		# wail at a distance, faster yelp once on top of the suspect
		var close := Wanted.state == Wanted.State.PURSUIT and global_position.distance_to(Wanted.player.global_position) < 22.0
		_siren.pitch_scale = (1.55 if close else 1.0) + float(get_instance_id() % 7) * 0.015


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
		var ramming := Wanted.heat >= GameConfig.RAM_HEAT and player.in_vehicle != null
		if ramming:
			_try_ram(player, d)
		if d < 30.0 and Wanted.has_los(global_position + Vector3(0, 1, 0), ppos + Vector3(0, 1, 0)):
			if ramming and absf(player.in_vehicle.speed) > 5.0:
				# aim through the suspect instead of braking behind them
				var lead := ppos + player.in_vehicle.velocity * 0.3
				var through := lead - global_position
				through.y = 0.0
				ai_drive_to(lead + through.normalized() * 10.0, max_spd, delta, 1.0)
			else:
				ai_drive_to(ppos, max_spd, delta, 5.0)
			return
		_follow_graph_to(ppos, max_spd, delta)
	else:
		_search(delta, max_spd)


func _try_ram(player: Player, d: float) -> void:
	var v := player.in_vehicle
	if _ram_cd > 0.0 or d > 4.6 or absf(speed) < 6.0 or absf(v.speed) < 5.0:
		return
	_ram_cd = 3.0
	v.speed *= 0.72
	v.rotate_y(randf_range(0.08, 0.16) * (1.0 if randf() < 0.5 else -1.0))
	speed *= 0.5
	player.hint.emit("Rammed by the police!")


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
			_search_wait = randf_range(1.0, 2.5) * float(GameConfig.SEARCH_GAP[Wanted.heat])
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
