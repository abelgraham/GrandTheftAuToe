extends Node
## Wanted system.
##
## Crime rules (readable version):
##  1. A crime only creates heat if it is REPORTED.
##  2. It is reported when (a) a witness NPC within WITNESS_RANGE has clear line of
##     sight and is not distracted, (b) a police unit sees it, or (c) a scripted
##     story event forces it.
##  3. A witness takes WITNESS_REPORT_DELAY seconds to call it in; then heat rises
##     and police are dispatched to the crime location.
##  4. Police that see Aaron enter PURSUIT. Lost sight => SEARCH around the last
##     known position. Staying unseen for HIDE_TIME_TO_CLEAR[heat] clears heat.

signal heat_changed(level: int)
signal state_changed(state: int)
signal crime_result(kind: String, witnessed: bool, who: String)
signal busted

enum State { IDLE, PURSUIT, SEARCH }

var heat := 0
var state: State = State.IDLE
var last_known_pos := Vector3.ZERO
var hidden_timer := 0.0
var arrest_progress := 0.0  # 0..1, for the HUD
var pending_reports: Array[Dictionary] = []
var player: Player = null
var spawner: Node = null  # must provide spawn_police_car(), spawn_officer(pos)
var enabled := true

var _last_seen_msec := -100000
var _heat_cooldown := 0.0
var _pursuit_visible_time := 0.0
var _spawn_timer := 0.0
var _arrest_t := 0.0
var _incidents := {}


func reset() -> void:
	_incidents.clear()
	pending_reports.clear()
	_set_heat(0)
	_set_state(State.IDLE)
	hidden_timer = 0.0
	arrest_progress = 0.0
	_arrest_t = 0.0
	_pursuit_visible_time = 0.0
	if is_inside_tree():
		for u in get_tree().get_nodes_in_group("police_units"):
			u.queue_free()


# ------------------------------------------------------------------ crimes
## Returns true if the crime was witnessed/forced and a report is pending.
func commit_crime(kind: String, pos: Vector3, forced := false) -> bool:
	var def: Dictionary = GameConfig.CRIMES.get(kind, {"label": kind, "heat": 1})
	var who := "Scripted witness"
	var delay := 1.5
	if not forced:
		var w: Node = find_witness(pos)
		if w == null:
			crime_result.emit(kind, false, "")
			return false
		who = str(w.get("display_name"))
		if w.has_method("start_call"):
			w.call("start_call")
			delay = GameConfig.WITNESS_REPORT_DELAY
		else:
			delay = 0.2  # police witness: instant
	pending_reports.append({"kind": kind, "pos": pos, "delay": delay, "heat": int(def["heat"])})
	crime_result.emit(kind, true, who)
	return true


## One incident = one report. A repeated key inside `window` seconds (same collision,
## same fight) never adds another report. Keys only lock once a witness actually reports it.
func report_incident(key: String, kind: String, pos: Vector3, window := 10.0) -> bool:
	var now := Time.get_ticks_msec()
	if _incidents.get(key, 0) > now:
		return false
	var ok := commit_crime(kind, pos)
	if ok:
		_incidents[key] = now + int(window * 1000.0)
	return ok


func find_witness(pos: Vector3) -> Node:
	if player == null or not is_inside_tree():
		return null
	var eye := pos + Vector3(0, 1.3, 0)
	for u in get_tree().get_nodes_in_group("police_units"):
		if u.global_position.distance_to(pos) < GameConfig.COP_SIGHT_RANGE and has_los(u.global_position + Vector3(0, 1.4, 0), eye):
			return u
	for n in get_tree().get_nodes_in_group("witnesses"):
		if not n.has_method("can_witness") or not n.call("can_witness"):
			continue
		var head: Vector3 = n.global_position + Vector3(0, 1.6, 0)
		if head.distance_to(eye) <= GameConfig.WITNESS_RANGE and has_los(head, eye):
			return n
	return null


func has_los(from: Vector3, to: Vector3) -> bool:
	if player == null:
		return true
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return space.intersect_ray(q).is_empty()


func _apply_report(r: Dictionary) -> void:
	last_known_pos = r["pos"]
	hidden_timer = 0.0
	if heat == 0:
		_set_heat(int(r["heat"]))
		_heat_cooldown = GameConfig.HEAT_COOLDOWN
	elif _heat_cooldown <= 0.0:
		_set_heat(heat + 1)
		_heat_cooldown = GameConfig.HEAT_COOLDOWN
	if state == State.IDLE:
		_set_state(State.SEARCH)


# ------------------------------------------------------------- sightings
func report_sighting(pos: Vector3) -> void:
	if heat == 0:
		return
	last_known_pos = pos
	hidden_timer = 0.0
	_last_seen_msec = Time.get_ticks_msec()
	_set_state(State.PURSUIT)


func seconds_since_seen() -> float:
	return (Time.get_ticks_msec() - _last_seen_msec) / 1000.0


# --------------------------------------------------------------- main loop
func _physics_process(delta: float) -> void:
	if player == null or not enabled:
		return
	_heat_cooldown = maxf(0.0, _heat_cooldown - delta)
	for i in range(pending_reports.size() - 1, -1, -1):
		pending_reports[i]["delay"] = float(pending_reports[i]["delay"]) - delta
		if float(pending_reports[i]["delay"]) <= 0.0:
			_apply_report(pending_reports[i])
			pending_reports.remove_at(i)
	if heat == 0:
		arrest_progress = 0.0
		return
	_update_state(delta)
	_maintain_units(delta)
	_check_arrest(delta)


func _update_state(delta: float) -> void:
	if state == State.PURSUIT:
		if seconds_since_seen() > GameConfig.PURSUIT_LOST_AFTER:
			_set_state(State.SEARCH)
			_pursuit_visible_time = 0.0
		else:
			_pursuit_visible_time += delta
			if _pursuit_visible_time > GameConfig.PURSUIT_ESCALATION_TIME and heat < GameConfig.MAX_HEAT:
				_pursuit_visible_time = 0.0
				_set_heat(heat + 1)
	else:
		hidden_timer += delta
		if hidden_timer >= float(GameConfig.HIDE_TIME_TO_CLEAR[heat]):
			_clear()


func _clear() -> void:
	_set_heat(0)
	_set_state(State.IDLE)
	hidden_timer = 0.0
	arrest_progress = 0.0
	for u in get_tree().get_nodes_in_group("police_units"):
		if u.has_method("stand_down"):
			u.call("stand_down")


func _maintain_units(delta: float) -> void:
	_spawn_timer -= delta
	var cars: Array = []
	for c in get_tree().get_nodes_in_group("police_cars"):
		if c.get("has_driver") != false:  # parked, emptied cars do not pursue or call in officers
			cars.append(c)
	var officers := get_tree().get_nodes_in_group("officers")
	for u in get_tree().get_nodes_in_group("police_units"):
		if u.global_position.distance_to(player.global_position) > GameConfig.UNIT_DESPAWN_DISTANCE:
			u.queue_free()  # pursuit limit: runaway units are replaced closer in
	if _spawn_timer > 0.0 or spawner == null:
		return
	if cars.size() < int(GameConfig.MAX_CARS[heat]):
		_spawn_timer = GameConfig.UNIT_SPAWN_INTERVAL
		spawner.call("spawn_police_car")
		return
	# On-foot pursuit: cars that reach Aaron drop officers.
	if player.in_vehicle == null and officers.size() < int(GameConfig.MAX_OFFICERS[heat]):
		for c in cars:
			if c.global_position.distance_to(player.global_position) < 22.0:
				_spawn_timer = GameConfig.UNIT_SPAWN_INTERVAL
				spawner.call("spawn_officer", c.global_position + c.global_transform.basis.x * 2.4)
				if c.has_method("dismount"):
					c.call("dismount")
				return


func _check_arrest(delta: float) -> void:
	var near := false
	var need := GameConfig.ARREST_TIME_FOOT
	var pp := player.global_position
	if player.in_vehicle == null:
		for o in get_tree().get_nodes_in_group("officers"):
			if o.global_position.distance_to(pp) < GameConfig.ARREST_RANGE_FOOT and not o.get("leaving"):
				near = true
	else:
		need = GameConfig.ARREST_TIME_CAR
		if absf(player.in_vehicle.speed) < 3.0:
			for u in get_tree().get_nodes_in_group("police_units"):
				if u.get("has_driver") == false:
					continue
				if u.global_position.distance_to(pp) < GameConfig.ARREST_RANGE_CAR and not u.get("leaving"):
					near = true
	if near:
		_arrest_t += delta
	else:
		_arrest_t = maxf(0.0, _arrest_t - delta * 1.5)
	arrest_progress = clampf(_arrest_t / need, 0.0, 1.0)
	if _arrest_t >= need:
		_arrest_t = 0.0
		arrest_progress = 0.0
		busted.emit()


func _set_heat(h: int) -> void:
	h = clampi(h, 0, GameConfig.MAX_HEAT)
	if h != heat:
		heat = h
		heat_changed.emit(heat)


func _set_state(s: State) -> void:
	if s != state:
		state = s
		state_changed.emit(s)


func state_text() -> String:
	match state:
		State.PURSUIT:
			return "POLICE CHASE"
		State.SEARCH:
			return "SEARCHING  %d/%ds" % [int(hidden_timer), int(GameConfig.HIDE_TIME_TO_CLEAR[maxi(heat, 1)])]
	return ""
