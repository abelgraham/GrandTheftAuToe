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
var return_fire := false
var cork_hits := 0
var _hit_recovery := 0.0
var _shot_grace := 0.0
var _arrest_hold := 0.0  ## after `busted`, no second arrest or hit lands while the respawn sequence runs


func _cease_fire() -> void:
	return_fire = false
	cork_hits = 0
	_hit_recovery = 0.0
	_shot_grace = 0.0


## Only a bullet that reaches a police unit or passes close to one escalates a chase.
## The caller clips the segment at the first obstruction.
func police_targeted(origin: Vector3, end: Vector3, struck: Object) -> void:
	if not enabled or not is_instance_valid(player) or player.combat_locked:
		return
	for unit in get_tree().get_nodes_in_group("police_units"):
		if unit.get("leaving") or unit.is_queued_for_deletion():
			continue
		if unit.has_method("is_incapacitated") and unit.is_incapacitated():
			continue
		if unit.get("has_driver") == false:
			continue
		var center: Vector3 = unit.global_position + Vector3.UP * 1.25
		var near := Geometry3D.get_closest_point_to_segment(center, origin, end)
		if unit != struck and (near.distance_to(center) > .85 or near.distance_to(origin) < .25 or not has_los(origin, center)):
			continue
		if not return_fire:
			if unit != struck or not unit.is_in_group("officers"):
				commit_crime("gunfire", origin, true, "the police")
			return_fire = true
			player.hint.emit("Police returning fire! Break sight or send Oz.")
		return


func police_hit() -> void:
	if not return_fire or _shot_grace > 0 or _arrest_hold > 0 or not player.input_enabled or player.combat_locked or player.in_vehicle:
		return
	_shot_grace = 1.1
	_hit_recovery = 8.0
	cork_hits += 1
	if cork_hits >= 3:
		_cease_fire()
		_arrest_hold = 4.0
		busted.emit()
	else:
		player.hint.emit("Hit %d/3! Get behind cover for 8 seconds." % cork_hits)


func reset() -> void:
	_cease_fire()
	_arrest_hold = 0.0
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
func commit_crime(kind: String, pos: Vector3, forced := false, source := "") -> bool:
	var def: Dictionary = GameConfig.CRIMES.get(kind, {"label": kind, "heat": 1})
	var who := source if source != "" else "Scripted witness"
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


## Hitting an on-foot officer is reported by the police themselves (no civilian witness needed).
## One report per officer per window, and another when that officer is put down.
func report_officer_attack(officer: Node, downed: bool) -> bool:
	var now := Time.get_ticks_msec()
	var kind := "officer_down" if downed else "assault_officer"
	var key := "%s:%d" % [kind, officer.get_instance_id()]
	if _incidents.get(key, 0) > now:
		return false
	_incidents[key] = now + (20000 if downed else 8000)
	return commit_crime(kind, officer.global_position, true, "the police")


func find_witness(pos: Vector3) -> Node:
	if player == null or not is_inside_tree():
		return null
	var eye := pos + Vector3(0, 1.3, 0)
	for u in get_tree().get_nodes_in_group("police_units"):
		if u.has_method("is_incapacitated") and u.call("is_incapacitated"):
			continue  # a knocked-out cop sees nothing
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
	_shot_grace = maxf(0, _shot_grace - delta)
	_arrest_hold = maxf(0, _arrest_hold - delta)
	_hit_recovery = maxf(0, _hit_recovery - delta)
	if cork_hits > 0 and _hit_recovery <= 0:
		cork_hits = 0
		player.hint.emit("Recovered from police fire.")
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
	_cease_fire()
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
	if _arrest_hold > 0.0:
		_arrest_t = 0.0
		arrest_progress = 0.0
		return
	var near := false
	var need := GameConfig.ARREST_TIME_FOOT
	var pp := player.global_position
	if player.in_vehicle == null:
		for o in get_tree().get_nodes_in_group("officers"):
			if o.global_position.distance_to(pp) < GameConfig.ARREST_RANGE_FOOT and not o.get("leaving") \
					and not (o.has_method("is_incapacitated") and o.call("is_incapacitated")) \
					and not (o.has_method("is_distracted") and o.call("is_distracted")):
				near = true  # knocked-down or distracted officers cannot make an arrest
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
		_cease_fire()   # a foot or car arrest also wipes any shot damage and return-fire state
		_arrest_hold = 4.0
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
