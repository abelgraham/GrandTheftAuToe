class_name BankRobbery
extends Node
## The Granite Valley Credit Union heist (story mode). One state machine, one building (BankInterior).
##
##   IDLE      outside, or inside with nothing happening yet
##   CASING    inside. A drawn gun makes the "Announce the robbery" prompt appear at the lobby counter, or just
##             hold the aim on a teller. The guard notices a gun that stays out and warns you, then draws.
##   ACTIVE    threatening. Aim at a teller to make them comply (they open their drawer), at the guard to make
##             him surrender, at the manager to make him open the vault. Tellers may press the silent alarm
##             while you are not covering them. Customers lie down or run out the front (and call it in).
##   ESCAPE    you left (or the police were called). Loot is HOT. Clear the heat to keep it.
##   COOLDOWN  resolved or busted. The staff are recovering; drawers refill with game time (Economy.bank_stock).
##
## Police timing (all through Wanted.commit_crime, which adds its own 1.5 s): loud alarm LOUD_DELAY, silent alarm
## SILENT_DELAY, a customer who ran out CUSTOMER_DELAY, shots inside SHOT_DELAY, the camera CAMERA_DELAY after it
## first sees you. A repeat attempt adds a second report (more heat) and a quicker guard.
## Money goes through Economy.add_cash (so the HUD shows it); Economy.hot_cash marks the part that is lost on a bust
## and never saved. Nothing here can pay the same drawer twice: every payout flips the drawer state first.
##
## Owned by the game scene: `game` provides player, hud, world and _make_interactable.

enum S { IDLE, CASING, ACTIVE, ESCAPE, COOLDOWN }

const BAG_CAP := 8                 # slots: a drawer takes 1, a vault stack takes 2
const DRAWER_BASE := [180, 230, 160]
const STACK_BASE := 640
const DRAWER_STOCK := 0.10         # share of the bank's stock one drawer / stack uses up
const STACK_STOCK := 0.18
const MIN_STOCK := 0.30            # below this the bank cannot be robbed again yet
const REFILL_SECONDS := 480.0      # empty to full, game time
const GRAB_HOLD := 0.6

const AIM_CONE := 0.92
const AIM_RANGE := 15.0
const TELLER_COMPLY := 1.1         # seconds of aim until a teller gives in
const MANAGER_COMPLY := 1.5
const GUARD_SURRENDER := 0.9
const SILENT_DELAY := 14.0
const LOUD_DELAY := 3.0
const CUSTOMER_DELAY := 6.0
const SHOT_DELAY := 3.5
const CAMERA_DELAY := 30.0
const STAFF_DELAY := 5.0
const CLEAR_SECONDS := 6.0
const QUIET_ESCAPE_SECONDS := 20.0  # nobody called it in: this long outside and it is over

var game: Node
var bank: WalkInBuilding
var refs := {}
var state := S.IDLE
var announced := false
var loud := false
var silent_pressed := false
var bag_slots := 0
var bag_value := 0
var attempts_this_session := 0
var last_line_id := ""
var last_grab := 0
var events: Array[String] = []     # readable log, used by the tests

var _inside := false
var _stock_at_start := 1.0
var _reports: Array[Dictionary] = []
var _fired := {}
var _tellers: Array[Dictionary] = []
var _guard := {}
var _manager := {}
var _civs: Array[Dictionary] = []
var _watch_t := 0.0
var _cam_seen := 0.0
var _cam_alive := true
var _clear_t := 0.0
var _outside_t := 0.0
var _sub_cd := 0.0
var _blink := 0.0
var _greeted := false
var _objective := ""
var _announce_it: Interactable
var _drawer_its: Array[Interactable] = []
var _stack_its: Array[Interactable] = []
var _sfx: AudioStreamPlayer3D
var _alarm_snd: AudioStreamPlayer3D
var _cash_snd: AudioStreamWAV
var _barks := {}
var _target: Node3D = null
var _vault_open := false
var _vault_t := 0.0


# ------------------------------------------------------------------ setup
func setup(g: Node) -> void:
	game = g
	bank = game.world.get_extra("bank") as WalkInBuilding
	if bank == null:
		return
	refs = bank.get_meta("bank_refs")
	_tellers.clear()
	for i in (refs["tellers"] as Array).size():
		var n: Node3D = refs["tellers"][i]
		_tellers.append({"n": n, "i": i, "home": n.position, "yaw": n.rotation.y, "state": "work", "threat": 0.0, "alarm_t": 99.0,
			"drawer": refs["drawers"][i], "dstate": "closed", "amount": 0, "up_t": 0.0, "down_t": 0.0})
	_guard = {"n": refs["guard"], "home": (refs["guard"] as Node3D).position, "yaw": (refs["guard"] as Node3D).rotation.y,
		"state": "post", "threat": 0.0, "react_t": 99.0, "draw_t": 0.0, "pull_t": -1.0, "down_t": 0.0}
	_manager = {"n": refs["manager"], "home": (refs["manager"] as Node3D).position, "yaw": (refs["manager"] as Node3D).rotation.y,
		"state": "work", "threat": 0.0, "down_t": 0.0}
	_civs.clear()
	for c in refs["civilians"]:
		var n: Node3D = c
		_civs.append({"n": n, "home": n.position, "yaw": n.rotation.y, "state": "calm", "react_t": 0.0, "wp": 0, "style": str(n.get_meta("style", "freeze")), "down_t": 0.0})
	_make_audio()
	_make_interactables()
	game.player.shot_result.connect(_on_shot)
	Wanted.busted.connect(_on_busted)
	reset_state()


func _make_audio() -> void:
	_sfx = AudioStreamPlayer3D.new()
	_sfx.max_distance = 30.0
	_sfx.unit_size = 8.0
	bank.add_child(_sfx)
	_sfx.position = Vector3(0, 1.5, 0)
	_alarm_snd = AudioStreamPlayer3D.new()
	_alarm_snd.max_distance = 70.0
	_alarm_snd.unit_size = 14.0
	bank.add_child(_alarm_snd)
	_alarm_snd.position = Vector3(3.4, 4.3, 9.5)
	var bell := PackedFloat32Array()
	var n := AudioGen.RATE
	bell.resize(n)
	for i in n:
		var t := float(i) / AudioGen.RATE
		var ring := fmod(t, 0.5) < 0.38
		bell[i] = (0.22 * sin(TAU * 1180.0 * t) + 0.12 * sin(TAU * 1760.0 * t)) * (1.0 if ring else 0.0) * (1.0 - fmod(t, 0.5) * 1.3)
	_alarm_snd.stream = AudioGen._make(bell, true)
	var rustle := PackedFloat32Array()
	var m := int(AudioGen.RATE * 0.32)
	rustle.resize(m)
	for i in m:
		var t := float(i) / AudioGen.RATE
		var env := (1.0 - t / 0.32) * (0.6 + 0.4 * sin(TAU * 38.0 * t))
		rustle[i] = randf_range(-1.0, 1.0) * 0.28 * env + 0.12 * sin(TAU * 220.0 * t) * exp(-t * 14.0)
	_cash_snd = AudioGen._make(rustle, false)


func _make_interactables() -> void:
	var a: Vector3 = bank.local_to_world(bank.anchors["announce"])
	_announce_it = game._make_interactable("bank_announce", "Announce the robbery", a, 4.2)
	_announce_it.availability_check = func() -> bool: return _inside and state == S.CASING and _gun_drawn() and can_rob()
	_announce_it.is_shown_override = func() -> bool: return _inside and (state == S.CASING or state == S.COOLDOWN)
	_announce_it.triggered.connect(func(_i: Interactable) -> void: _begin("announce"))
	for i in _tellers.size():
		var ii := i
		var dpos: Vector3 = (_tellers[i]["drawer"] as Node3D).position
		var it: Interactable = game._make_interactable("bank_drawer_%d" % i, "Grab the cash", bank.local_to_world(Vector3(dpos.x, 0, BankInterior.COUNTER_Z + 0.35)), 1.7, GRAB_HOLD)
		it.availability_check = func() -> bool: return _inside and _drawer_ready(ii) and bag_slots + 1 <= BAG_CAP
		it.is_shown_override = func() -> bool: return _inside and String(_tellers[ii]["dstate"]) == "open"
		it.triggered.connect(func(_s: Interactable) -> void: grab_drawer(ii))
		_drawer_its.append(it)
	var stacks: Array = refs["stacks"]
	for i in stacks.size():
		var ii := i
		var sp: Vector3 = (stacks[i] as Node3D).position
		var it: Interactable = game._make_interactable("bank_stack_%d" % i, "Fill the bag from the vault", bank.local_to_world(Vector3(sp.x, 0, sp.z + 0.6)), 1.5, GRAB_HOLD)
		it.availability_check = func() -> bool: return _inside and _stack_ready(ii) and bag_slots + 2 <= BAG_CAP
		it.is_shown_override = func() -> bool: return _inside and _stack_ready(ii)
		it.triggered.connect(func(_s: Interactable) -> void: grab_stack(ii))
		_stack_its.append(it)


# ------------------------------------------------------------------ public queries
func can_rob() -> bool:
	return Economy.bank_stock >= MIN_STOCK


func is_active() -> bool:
	return state == S.ACTIVE or state == S.ESCAPE


func state_name() -> String:
	return S.keys()[state]


func is_inside() -> bool:
	return _inside


func report_count() -> int:
	return _reports.size()


func teller_state(i: int) -> String:
	return String(_tellers[i]["state"])


func drawer_state(i: int) -> String:
	return String(_tellers[i]["dstate"])


func guard_state() -> String:
	return String(_guard["state"])


func manager_state() -> String:
	return String(_manager["state"])


func civilian_state(i: int) -> String:
	return String(_civs[i]["state"])


func vault_open() -> bool:
	return _vault_open


func _gun_drawn() -> bool:
	var p: Player = game.player
	return Weapons.is_gun(p.weapon_id) and p.owns(p.weapon_id)


func _drawer_ready(i: int) -> bool:
	return (state == S.ACTIVE or state == S.ESCAPE) and String(_tellers[i]["dstate"]) == "open"


func _stack_ready(i: int) -> bool:
	return (state == S.ACTIVE or state == S.ESCAPE) and _vault_open and _vault_t >= 1.0 and (refs["stacks"][i] as Node3D).visible


# ------------------------------------------------------------------ state machine
func _set_state(s: S) -> void:
	if s == state:
		return
	events.append("%s>%s" % [state_name(), S.keys()[s]])
	state = s
	_update_objective()


func _begin(trigger: String) -> void:
	if announced or not _inside:
		return
	if not can_rob():
		return
	announced = true
	_stock_at_start = Economy.bank_stock
	attempts_this_session += 1
	var repeat := Economy.bank_heists > 0 or attempts_this_session > 1
	events.append("begin:" + trigger)
	_set_state(S.ACTIVE)
	Missions.notify("threatened:bank")
	if trigger == "announce":
		game.hud.show_subtitle("Aaron", str(NpcLines.BANK["aaron.bank"][randi() % 2]), 2.6)
	var gt: float = 2.2 if repeat else 4.5
	_guard["react_t"] = gt
	_guard["threat"] = 0.0
	if String(_guard["state"]) == "post":
		pass
	for t in _tellers:
		t["alarm_t"] = randf_range(6.0, 10.0) if repeat else randf_range(9.0, 15.0)
		t["threat"] = 0.0
	for c in _civs:
		c["react_t"] = randf_range(0.3, 1.2)
		c["state"] = "alert"
	if repeat and String(_guard["state"]) == "post":
		_say(_guard, "randy.repeat", true)
	game.hud.show_hint("Cover the tellers. Aim (hold right mouse) at each one, then grab the cash from open drawers.")


func reset_state() -> void:
	## Restores every actor, drawer, the vault and the alarm. Safe to call at any time.
	_reports.clear()
	_fired.clear()
	announced = false
	loud = false
	silent_pressed = false
	bag_slots = 0
	bag_value = 0
	last_grab = 0
	_watch_t = 0.0
	_cam_seen = 0.0
	_clear_t = 0.0
	_outside_t = 0.0
	_cam_alive = true
	_vault_open = false
	_vault_t = 0.0
	_barks.clear()
	_alarm(false)
	for t in _tellers:
		_restore(t)
		t["state"] = "work"
		t["threat"] = 0.0
		t["alarm_t"] = 99.0
		t["dstate"] = "closed"
		t["amount"] = 0
		t["up_t"] = 0.0
		var dr: Node3D = t["drawer"]
		(dr.get_node("Slide") as Node3D).position = Vector3.ZERO
		(dr.get_node("Slide/Cash") as Node3D).visible = false
	for i in _tellers.size():
		((refs["panic_mats"] as Array)[i] as StandardMaterial3D).emission_energy_multiplier = 0.0
	_restore(_guard)
	_guard["state"] = "post"
	_guard["threat"] = 0.0
	_guard["react_t"] = 99.0
	_guard["draw_t"] = 0.0
	_guard["pull_t"] = -1.0
	_restore(_manager)
	_manager["state"] = "work"
	_manager["threat"] = 0.0
	for c in _civs:
		_restore(c)
		c["state"] = "calm"
		c["wp"] = 0
		(c["n"] as Node3D).visible = true
	(refs["vault_door"] as Node3D).rotation.y = 0.0
	((refs["vault_body"]) as StaticBody3D).collision_layer = 1
	for s in refs["stacks"]:
		(s as Node3D).visible = true
	(refs["camera"] as Node3D).visible = true
	(refs["camera_led"] as StandardMaterial3D).emission_energy_multiplier = 2.0
	_clear_labels()
	_update_objective()


func _restore(a: Dictionary) -> void:
	var n: Node3D = a["n"]
	n.position = a["home"]
	n.rotation = Vector3(0, float(a["yaw"]), 0)
	_pose(n, "stand")
	a["down_t"] = 0.0


func _clear_labels() -> void:
	for a in _all_actors():
		var n: Node3D = a["n"]
		var l := n.get_node_or_null("Bark") as Label3D
		if l:
			l.visible = false
		var w := n.get_node_or_null("Warn") as Label3D
		if w:
			w.visible = false


func _all_actors() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(_tellers)
	out.append(_guard)
	out.append(_manager)
	out.append_array(_civs)
	return out


# ------------------------------------------------------------------ frame loop
func _physics_process(delta: float) -> void:
	if game == null or bank == null:
		return
	var p: Player = game.player
	Economy.bank_stock = minf(1.0, Economy.bank_stock + delta / REFILL_SECONDS)
	_sub_cd = maxf(0.0, _sub_cd - delta)
	var inside: bool = p.in_vehicle == null and bank.contains(p.global_position)
	if inside != _inside:
		_inside = inside
		_on_presence()
	if state == S.COOLDOWN and can_rob():
		_set_state(S.CASING if _inside else S.IDLE)
	_update_prompts()
	if announced or state == S.CASING:
		_tick_actors(delta)
	if announced:
		_tick_reports(delta)
		_tick_camera(delta)
		_tick_escape(delta)
	_tick_vault(delta)
	_tick_fx(delta)


func _on_presence() -> void:
	if _inside:
		bank.roof.visible = false
		Missions.notify("entered:bank")
		if state == S.IDLE:
			_set_state(S.CASING)
		_greet()
	else:
		bank.roof.visible = true
		_greeted = false
		_watch_t = 0.0
		if state == S.CASING:
			_set_state(S.IDLE)
		elif state == S.ACTIVE:
			_set_state(S.ESCAPE)
			var any := false
			for t in _tellers:
				any = any or String(t["state"]) != "work"
			if any or String(_manager["state"]) != "work":
				_queue("staff", STAFF_DELAY, "robbery", "a teller")
			game.hud.show_hint("Get clear! The loot is hot until the heat is gone.")
		_update_objective()


func _greet() -> void:
	if _greeted:
		return
	_greeted = true
	if state == S.COOLDOWN:
		var pick: Array = [_tellers[0], _tellers[1], _tellers[2], _guard, _manager]
		var a: Dictionary = pick[randi() % pick.size()]
		_say(a, "%s.cooldown" % str((a["n"] as Node3D).get_meta("who")), true)
		game.hud.show_hint("The staff are still shaken. The drawers are nearly empty.")
	elif not announced:
		game.hud.show_hint("Granite Valley Credit Union. Draw a gun, then press E at the lobby counter to rob it.")
		if Economy.bank_heists > 0 or attempts_this_session > 0:
			_say(_guard, "randy.repeat", true)
		else:
			_say(_guard, "randy.watch", true)


func _update_prompts() -> void:
	_announce_it.blocked_prompt = "Draw a gun first (weapon wheel) to rob the bank" if not _gun_drawn() else ("The drawers are nearly empty. Come back later" if not can_rob() else "")
	for i in _drawer_its.size():
		var open := String(_tellers[i]["dstate"]) == "open"
		_drawer_its[i].blocked_prompt = ("Bag full (%d/%d). Get out!" % [bag_slots, BAG_CAP]) if open and bag_slots + 1 > BAG_CAP else ""
		_drawer_its[i].prompt = "Grab the cash (bag %d/%d)" % [bag_slots, BAG_CAP]
	for i in _stack_its.size():
		_stack_its[i].blocked_prompt = ("Bag full (%d/%d). Get out!" % [bag_slots, BAG_CAP]) if bag_slots + 2 > BAG_CAP else ""
		_stack_its[i].prompt = "Fill the bag from the vault (bag %d/%d)" % [bag_slots, BAG_CAP]


func _update_objective() -> void:
	var text := ""
	match state:
		S.CASING:
			text = "Case the credit union. Draw a gun and press E at the counter."
		S.ACTIVE:
			text = "Cover the staff and fill the bag (%d/%d)." % [bag_slots, BAG_CAP] if _vault_open or bag_slots > 0 else "Aim at the tellers to open their drawers. Watch the guard."
		S.ESCAPE:
			text = "Get away with the loot ($%d is hot). Lose the police." % Economy.hot_cash if Economy.hot_cash > 0 else "Get away before the police find you."
	if text == _objective:
		return
	_objective = text
	if not Missions.is_active():
		Missions.objective_changed.emit(text)


# ------------------------------------------------------------------ aiming helpers
func _aimed_at(n: Node3D, max_range := AIM_RANGE) -> bool:
	var p: Player = game.player
	if not p.aiming:
		return false
	if _target != null and _target != n and _target.visible:
		return false   # only the nearest person in the line of fire is covered
	var to := n.global_position - p.global_position
	to.y = 0.0
	if to.length() > max_range or to.length() < 0.2:
		return false
	return p.facing_forward().dot(to.normalized()) >= AIM_CONE


## The nearest actor inside the aim cone: aiming down the counter threatens the teller, not the manager behind her.
func _pick_target() -> void:
	_target = null
	var p: Player = game.player
	if not p.aiming or not _inside:
		return
	var best := INF
	var fwd: Vector3 = p.facing_forward()
	for a in _all_actors():
		var n: Node3D = a["n"]
		if not n.visible or String(a["state"]) in ["down", "hit", "gone"]:
			continue
		var to: Vector3 = n.global_position - p.global_position
		to.y = 0.0
		var d := to.length()
		if d < 0.2 or d > 17.0 or fwd.dot(to.normalized()) < AIM_CONE:
			continue
		if d < best:
			best = d
			_target = n


func _dist(n: Node3D) -> float:
	var to: Vector3 = n.global_position - game.player.global_position
	to.y = 0.0
	return to.length()


# ------------------------------------------------------------------ actors
func _tick_actors(delta: float) -> void:
	var p: Player = game.player
	_pick_target()
	# CASING: a gun that stays out makes the guard nervous; aiming at a teller starts it
	if state == S.CASING and _inside:
		if _gun_drawn() and can_rob():
			_watch_t += delta
			var warn_at := 3.0
			var draw_at := 6.0 if (Economy.bank_heists > 0 or attempts_this_session > 0) else 9.0
			if _watch_t >= warn_at and not _fired.has("warned"):
				_fired["warned"] = true
				_say(_guard, "randy.warn", true)
			if _watch_t >= draw_at:
				_begin("guard")
				_guard_draw()
			for t in _tellers:
				if _aimed_at(t["n"]):
					t["threat"] = float(t["threat"]) + delta
					if float(t["threat"]) >= 1.0:
						_begin("aim")
				else:
					t["threat"] = maxf(0.0, float(t["threat"]) - delta)
		else:
			_watch_t = maxf(0.0, _watch_t - delta * 2.0)
			_fired.erase("warned")
		return
	if not announced:
		return
	for t in _tellers:
		_tick_teller(t, delta)
	_tick_guard(delta)
	_tick_manager(delta)
	for c in _civs:
		_tick_civ(c, delta)
	_update_objective()


func _tick_teller(t: Dictionary, delta: float) -> void:
	var n: Node3D = t["n"]
	var s := String(t["state"])
	var who := str(n.get_meta("who"))
	if s == "down":
		t["down_t"] = float(t["down_t"]) - delta
		if float(t["down_t"]) <= 0.0:
			_pose(n, "stand")
			t["state"] = "work"
		return
	var aimed: bool = _inside and _aimed_at(n)
	if s == "work" or s == "hesitate" or s == "reach":
		if aimed:
			t["threat"] = float(t["threat"]) + delta
			if s == "reach":
				t["state"] = "hesitate"   # caught reaching: hands off the button
				_pose(n, "stand")
				_warn(n, false)
				t["alarm_t"] = float(t["alarm_t"]) + 3.0
				events.append("reach_stopped:%d" % int(t["i"]))
			if float(t["threat"]) >= 0.35 and String(t["state"]) == "work":
				t["state"] = "hesitate"
				_say(t, "%s.hesitate" % who)
			if float(t["threat"]) >= TELLER_COMPLY:
				t["state"] = "comply"
				t["up_t"] = 0.9
				_pose(n, "hands_up")
				_say(t, "%s.comply" % who, true)
				events.append("comply:%d" % int(t["i"]))
		else:
			t["threat"] = maxf(0.0, float(t["threat"]) - delta * 0.6)
		# silent alarm: runs down while you are not covering this teller
		if not aimed and not silent_pressed:
			t["alarm_t"] = float(t["alarm_t"]) - delta
			if float(t["alarm_t"]) <= 2.2 and String(t["state"]) != "reach":
				t["state"] = "reach"
				_pose(n, "reach")
				_warn(n, true)
			if float(t["alarm_t"]) <= 0.0:
				_press_silent(t)
	elif s == "comply":
		t["up_t"] = float(t["up_t"]) - delta
		if float(t["up_t"]) <= 0.0 and String(t["dstate"]) == "closed":
			_open_drawer(t)
		# a complied teller who is left alone for a long while may still go for the button
		if not aimed and not silent_pressed:
			t["alarm_t"] = float(t["alarm_t"]) - delta * 0.35
			if float(t["alarm_t"]) <= 0.0:
				_press_silent(t)
	elif s == "pressed":
		pass


func _press_silent(t: Dictionary) -> void:
	if silent_pressed:
		return
	silent_pressed = true
	t["state"] = "pressed"
	var n: Node3D = t["n"]
	_pose(n, "stand")
	_warn(n, false)
	((refs["panic_mats"] as Array)[int(t["i"])] as StandardMaterial3D).emission_energy_multiplier = 3.0
	events.append("silent_alarm:%d" % int(t["i"]))
	_queue("silent", SILENT_DELAY, "robbery", "the silent alarm")


func _open_drawer(t: Dictionary) -> void:
	t["dstate"] = "open"
	var base: int = DRAWER_BASE[int(t["i"])]
	t["amount"] = maxi(10, int(round(base * clampf(Economy.bank_stock, 0.0, 1.0) / 5.0)) * 5)
	var dr: Node3D = t["drawer"]
	(dr.get_node("Slide/Cash") as Node3D).visible = true
	create_tween().tween_property(dr.get_node("Slide"), "position:z", 0.32, 0.25)
	_sfx.stream = _cash_snd
	_sfx.play()
	events.append("drawer_open:%d" % int(t["i"]))


func _tick_manager(delta: float) -> void:
	var m := _manager
	var n: Node3D = m["n"]
	var s := String(m["state"])
	if s == "down":
		m["down_t"] = float(m["down_t"]) - delta
		if float(m["down_t"]) <= 0.0:
			_pose(n, "stand")
			m["state"] = "work"
		return
	if s == "complied":
		return
	if _inside and _aimed_at(n):
		m["threat"] = float(m["threat"]) + delta
		if float(m["threat"]) >= 0.4 and s == "work":
			m["state"] = "hesitate"
			_say(m, "halvorsen.hesitate")
		if float(m["threat"]) >= MANAGER_COMPLY:
			m["state"] = "complied"
			_pose(n, "hands_up")
			_say(m, "halvorsen.comply", true)
			_open_vault()
	else:
		m["threat"] = maxf(0.0, float(m["threat"]) - delta * 0.6)


func _open_vault() -> void:
	if _vault_open:
		return
	_vault_open = true
	_vault_t = 0.0
	events.append("vault_open")
	_sfx.stream = _cash_snd
	_sfx.play()
	game.hud.show_hint("The manager opens the vault. Cash stacks take 2 bag slots each.")


func _tick_vault(delta: float) -> void:
	if not _vault_open or _vault_t >= 1.0:
		return
	_vault_t = minf(1.0, _vault_t + delta / 1.3)
	(refs["vault_door"] as Node3D).rotation.y = 1.75 * _vault_t
	if _vault_t >= 1.0:
		(refs["vault_body"] as StaticBody3D).collision_layer = 0


func _guard_draw() -> void:
	if String(_guard["state"]) != "post":
		return
	_guard["state"] = "drawn"
	_guard["draw_t"] = 3.0 if (Economy.bank_heists > 0 or attempts_this_session > 1) else 4.5
	_guard["pull_t"] = 1.5
	_pose(_guard["n"], "aim")
	_say(_guard, "randy.draw", true)
	game.hud.show_hint("The guard has drawn on you! Aim at him (right mouse) or he stops you.")
	events.append("guard_draw")


func _tick_guard(delta: float) -> void:
	var g := _guard
	var n: Node3D = g["n"]
	var s := String(g["state"])
	if s == "down":
		g["down_t"] = float(g["down_t"]) - delta
		if float(g["down_t"]) <= 0.0:
			g["state"] = "post"
			g["react_t"] = 3.0
			_pose(n, "stand")
		return
	if s == "surrender":
		return
	var aimed: bool = _inside and _aimed_at(n, 17.0)
	if aimed:
		g["threat"] = float(g["threat"]) + delta
		if float(g["threat"]) >= (0.7 if s == "drawn" else GUARD_SURRENDER):
			g["state"] = "surrender"
			g["pull_t"] = -1.0
			_pose(n, "hands_up")
			_say(g, "randy.surrender", true)
			events.append("guard_surrender")
			return
	else:
		g["threat"] = maxf(0.0, float(g["threat"]) - delta * 0.5)
	if float(g["pull_t"]) > 0.0:
		g["pull_t"] = float(g["pull_t"]) - delta
		if float(g["pull_t"]) <= 0.0:
			_loud_alarm("the guard")
	if s == "post":
		if not aimed:
			g["react_t"] = float(g["react_t"]) - delta
			if float(g["react_t"]) <= 0.0:
				_guard_draw()
	elif s == "drawn" and not aimed:
		g["draw_t"] = float(g["draw_t"]) - delta
		if float(g["draw_t"]) <= 0.0 and _inside:
			g["draw_t"] = 99.0
			events.append("guard_stops_you")
			game.hud.show_hint("The guard got the drop on you.")
			Wanted.busted.emit()


func _tick_civ(c: Dictionary, delta: float) -> void:
	var n: Node3D = c["n"]
	var s := String(c["state"])
	match s:
		"alert":
			c["react_t"] = float(c["react_t"]) - delta
			if float(c["react_t"]) <= 0.0:
				match String(c["style"]):
					"lie":
						c["state"] = "down"
						_pose(n, "prone")
					"flee":
						c["state"] = "flee"
						c["wp"] = 0
						_pose(n, "stand")
					_:
						c["state"] = "freeze"
						_pose(n, "hands_up")
				_say(c, "customer.flee" if String(c["state"]) == "flee" else "customer.panic")
		"flee":
			var wps: Array[Vector3] = [Vector3(n.position.x, 0, 8.4), Vector3(0, 0, 11.4), Vector3(0, 0, 16.0)]
			var wi := int(c["wp"])
			if wi >= wps.size():
				c["state"] = "gone"
				n.visible = false
				events.append("customer_out")
				_queue("customer_%d" % _civs.find(c), CUSTOMER_DELAY, "robbery", "a customer")
				return
			var goal: Vector3 = wps[wi]
			var to := goal - n.position
			to.y = 0.0
			if to.length() < 0.35:
				c["wp"] = wi + 1
			else:
				n.position += to.normalized() * 4.2 * delta
				n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), clampf(12.0 * delta, 0.0, 1.0))
		"hit":
			c["down_t"] = float(c["down_t"]) - delta
			if float(c["down_t"]) <= 0.0:
				c["state"] = "down"


# ------------------------------------------------------------------ alarms and police
func _queue(key: String, delay: float, kind: String, source: String) -> void:
	if _fired.has(key):
		return
	for r in _reports:
		if str(r["key"]) == key:
			r["t"] = minf(float(r["t"]), delay)
			return
	_reports.append({"key": key, "t": delay, "kind": kind, "source": source})
	events.append("queue:" + key)


func _tick_reports(delta: float) -> void:
	for i in range(_reports.size() - 1, -1, -1):
		_reports[i]["t"] = float(_reports[i]["t"]) - delta
		if float(_reports[i]["t"]) <= 0.0:
			var r: Dictionary = _reports[i]
			_reports.remove_at(i)
			_fired[str(r["key"])] = true
			events.append("report:" + str(r["key"]))
			var kind := str(r["kind"])
			Wanted.commit_crime("bank_robbery" if kind == "robbery" else kind, bank.global_position, true, str(r["source"]))
			if not _fired.has("reinforce") and (Economy.bank_heists > 0 or attempts_this_session > 1) and str(r["key"]) != "reinforce":
				_queue("reinforce", 9.0, "robbery", "the dispatcher")   # a known target: a bigger response
			if str(r["key"]) == "gunfire":
				_fired.erase("gunfire")   # each burst of shots can add heat again, spaced by the queue


func _loud_alarm(src: String) -> void:
	if loud:
		return
	loud = true
	events.append("loud_alarm:" + src)
	_alarm(true)
	game.hud.show_hint("The alarm is ringing! The police will be here fast.")
	_queue("loud", LOUD_DELAY, "robbery", "the bank alarm")


func _alarm(on: bool) -> void:
	if _alarm_snd == null:
		return
	if on:
		_alarm_snd.play()
	else:
		_alarm_snd.stop()
		(refs["alarm_mat"] as StandardMaterial3D).emission_energy_multiplier = 0.0
		(refs["beacon_mat"] as StandardMaterial3D).emission_energy_multiplier = 0.0
		(refs["strobe"] as OmniLight3D).light_energy = 0.0


func _tick_camera(delta: float) -> void:
	if not _cam_alive or _fired.has("camera"):
		return
	var lp := bank.to_local(game.player.global_position)
	if _inside and lp.z > -4.5:
		_cam_seen += delta
		if _cam_seen >= 3.0:
			_queue("camera", CAMERA_DELAY, "robbery", "the security camera")


func _tick_escape(delta: float) -> void:
	if state != S.ESCAPE:
		return
	if _inside:
		_clear_t = 0.0
		return
	_outside_t += delta
	var pending: bool = not _reports.is_empty() or not Wanted.pending_reports.is_empty()
	var quiet := Wanted.heat == 0 and not pending
	# someone must have called it in first, unless nobody could (no witness left, camera dead)
	var called := not _fired.is_empty() or _outside_t >= QUIET_ESCAPE_SECONDS
	if quiet and called:
		_clear_t += delta
		if _clear_t >= CLEAR_SECONDS:
			_success()
	else:
		_clear_t = 0.0


func _success() -> void:
	var kept := Economy.hot_cash
	Economy.hot_cash = 0
	Economy.bank_heists += 1
	events.append("success:%d" % kept)
	Missions.notify("bank_escaped")
	if kept > 0:
		game.hud.show_banner("GOT AWAY", "$%d is yours. Granite Valley is counting pens." % kept)
	else:
		game.hud.show_banner("LAYING LOW", "You got away. With nothing.")
	reset_state()
	_set_state(S.COOLDOWN if not can_rob() else S.IDLE)
	_greeted = false


func _on_busted() -> void:
	if state == S.IDLE and not announced and Economy.hot_cash == 0:
		return
	var lost := mini(Economy.hot_cash, Economy.cash)
	if lost > 0:
		Economy.add_cash(-lost)
		game.hud.show_hint("The police recovered $%d from the credit union job." % lost)
	Economy.hot_cash = 0
	if announced:
		Economy.bank_stock = maxf(Economy.bank_stock, _stock_at_start)   # the money went back to the vault
	events.append("busted:%d" % lost)
	reset_state()
	_set_state(S.IDLE)
	_greeted = false


# ------------------------------------------------------------------ loot
func grab_drawer(i: int) -> bool:
	if not _inside or not _drawer_ready(i) or bag_slots + 1 > BAG_CAP:
		return false
	var t := _tellers[i]
	var amount := int(t["amount"])
	t["dstate"] = "empty"          # flip first: a second call can never pay again
	t["amount"] = 0
	var dr: Node3D = t["drawer"]
	(dr.get_node("Slide/Cash") as Node3D).visible = false
	bag_slots += 1
	Economy.bank_stock = maxf(0.0, Economy.bank_stock - DRAWER_STOCK)
	_pay(amount, "Drawer")
	_say(t, "%s.after" % str((t["n"] as Node3D).get_meta("who")))
	return true


func grab_stack(i: int) -> bool:
	if not _inside or not _stack_ready(i) or bag_slots + 2 > BAG_CAP:
		return false
	var pile: Node3D = refs["stacks"][i]
	pile.visible = false           # flip first
	bag_slots += 2
	var amount := maxi(10, int(round(STACK_BASE * clampf(Economy.bank_stock + 0.1, 0.0, 1.0) * (0.9 + 0.1 * i) / 5.0)) * 5)
	Economy.bank_stock = maxf(0.0, Economy.bank_stock - STACK_STOCK)
	_pay(amount, "Vault stack")
	return true


func _pay(amount: int, what: String) -> void:
	last_grab = amount
	bag_value += amount
	Economy.add_cash(amount)
	Economy.hot_cash += amount
	_sfx.stream = _cash_snd
	_sfx.play()
	game.hud.show_hint("%s: $%d. Bag %d/%d. Cash is hot until you lose the police." % [what, amount, bag_slots, BAG_CAP])
	events.append("grab:%d" % amount)
	Missions.notify("robbed:bank")
	_update_objective()


# ------------------------------------------------------------------ shots
func _on_shot(_result: Dictionary) -> void:
	if not _inside or bank == null:
		return
	var p: Player = game.player
	if state == S.CASING:
		_begin("shots")
		if not announced:
			return
	if not announced:
		return
	var from := p.global_position + Vector3(0, 1.3, 0)
	var to: Vector3 = p.last_shot.get("point", from)
	_queue("gunfire", SHOT_DELAY, "gunfire", "gunfire at the bank")
	if String(_guard["state"]) in ["post", "drawn"] and float(_guard["pull_t"]) <= 0.0:
		_guard["pull_t"] = 1.8
	# did it land on someone?
	for a in _all_actors():
		var n: Node3D = a["n"]
		if not n.visible:
			continue
		var chest := n.global_position + Vector3(0, 1.1, 0)
		if Geometry3D.get_closest_point_to_segment(chest, from, to).distance_to(chest) < 0.6:
			_knock(a)
			break
	if _cam_alive:
		var cp: Vector3 = (refs["camera"] as Node3D).global_position
		if Geometry3D.get_closest_point_to_segment(cp, from, to).distance_to(cp) < 0.55:
			_destroy_camera()


func _knock(a: Dictionary) -> void:
	var n: Node3D = a["n"]
	if a.has("dstate") and String(a["state"]) in ["work", "hesitate", "reach"]:
		_warn(n, false)
	_pose(n, "prone")
	a["down_t"] = 8.0
	if a == _guard:
		a["state"] = "down"
		a["pull_t"] = -1.0
		_say(a, "randy.hit", true)
		events.append("guard_down")
	elif a == _manager:
		a["state"] = "down"
		events.append("manager_down")
	elif _civs.has(a):
		a["state"] = "hit"
		events.append("customer_hit")
	else:
		a["state"] = "down"
		events.append("teller_down:%d" % int(a["i"]))
	_queue("gunfire", SHOT_DELAY, "gunfire", "gunfire at the bank")


func _destroy_camera() -> void:
	_cam_alive = false
	(refs["camera"] as Node3D).visible = false
	(refs["camera_led"] as StandardMaterial3D).emission_energy_multiplier = 0.0
	events.append("camera_destroyed")
	for i in range(_reports.size() - 1, -1, -1):
		if str(_reports[i]["key"]) == "camera":
			_reports.remove_at(i)
	game.hud.show_hint("You shot out the security camera.")


# ------------------------------------------------------------------ presentation
func _tick_fx(delta: float) -> void:
	_blink += delta
	if _cam_alive:
		(refs["camera_led"] as StandardMaterial3D).emission_energy_multiplier = 2.5 if fmod(_blink, 1.2) < 0.6 else 0.2
	if loud:
		var on := fmod(_blink, 0.5) < 0.25
		(refs["alarm_mat"] as StandardMaterial3D).emission_energy_multiplier = 3.0 if on else 0.3
		(refs["beacon_mat"] as StandardMaterial3D).emission_energy_multiplier = 3.0 if on else 0.2
		(refs["strobe"] as OmniLight3D).light_energy = 2.5 if on else 0.0
	for n in _barks.keys():
		_barks[n] = float(_barks[n]) - delta
		if float(_barks[n]) <= 0.0:
			var l := (n as Node3D).get_node_or_null("Bark") as Label3D
			if l:
				l.visible = false
			_barks.erase(n)


func _say(a: Dictionary, category: String, force := false) -> void:
	var n: Node3D = a["n"]
	var line := NpcLines.pick(category)
	if str(line["text"]) == "":
		return
	last_line_id = str(line["id"])
	events.append("say:" + last_line_id)
	var l := n.get_node_or_null("Bark") as Label3D
	if l == null:
		l = CharacterBuilder.label(n, "", Vector3(0, 2.5, 0), 0.3, Color(1, 0.95, 0.6))
		l.name = "Bark"
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
	l.text = str(line["text"])
	l.visible = true
	_barks[n] = 3.2
	# 3D voice from whoever is talking; the HUD then only shows the subtitle
	var speaker := str(n.get_meta("display", "Customer"))
	var recording := VoiceBank.find(speaker, str(line["text"]))
	VoiceBank.play_at(n, recording, 30.0)
	if recording:
		_barks[n] = maxf(3.2, recording.get_length() + 0.15)
		VoiceBank.mark_spatial(speaker, str(line["text"]), recording.get_length())
	if force or _sub_cd <= 0.0:
		game.hud.show_subtitle(speaker, str(line["text"]), maxf(3.0, recording.get_length() + 0.15) if recording else 3.0)
		_sub_cd = 1.8


func _warn(n: Node3D, on: bool) -> void:
	var w := n.get_node_or_null("Warn") as Label3D
	if w == null and on:
		w = CharacterBuilder.label(n, "!", Vector3(0, 2.2, 0), 0.5, Color(1, 0.45, 0.15))
		w.name = "Warn"
		w.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		w.no_depth_test = true
	if w:
		w.visible = on


## Simple poses on the shared humanoid rig.
func _pose(n: Node3D, kind: String) -> void:
	n.rotation.x = 0.0
	n.position.y = 0.0
	if kind == "prone":
		n.rotation.x = -PI * 0.5
		n.position.y = 0.25
	if not n.has_meta("parts"):
		return
	var parts: Dictionary = n.get_meta("parts")
	var l := parts["armL"] as Node3D
	var r := parts["armR"] as Node3D
	var el := parts["elbowL"] as Node3D
	var er := parts["elbowR"] as Node3D
	l.rotation = Vector3.ZERO
	r.rotation = Vector3.ZERO
	el.rotation = Vector3.ZERO
	er.rotation = Vector3.ZERO
	match kind:
		"hands_up":
			l.rotation = Vector3(2.7, 0, -0.25)
			r.rotation = Vector3(2.7, 0, 0.25)
			el.rotation.x = 0.35
			er.rotation.x = 0.35
		"reach":
			r.rotation = Vector3(0.9, 0, 0.1)
		"aim":
			r.rotation.x = 1.5
			er.rotation.x = 0.05
			l.rotation = Vector3(1.35, 0, 0.28)
			el.rotation.x = 0.5
