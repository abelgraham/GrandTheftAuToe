extends Node3D
## Free-roam multiplayer client view of St. Cloud. Pure presentation + input:
## no networking, HUD or menus. The caller feeds it server snapshots and sends
## read_input() to the server.
##
## Contract
##   var r = load("res://scripts/online/roam.gd").new(); add_child(r); r.setup(my_id)
##   r.apply_snapshot({players:[{id,name,guest,x,y,z,yaw,speed,car}], cars:[{id,x,y,z,yaw,speed,driver}]})
##   Player rows may carry "look" (small-int dict, see avatar_look.gd); it is validated and applied to the
##   avatar (rows without one keep the default model). r.set_own_look(look) shows my own pick at once.
##   r.read_input() -> {x, z, run, jump}   on foot: world-space WASD direction, camera relative;
##                                          driving: x = steer (right +), z = throttle (forward NEGATIVE)
##   r.set_controls_enabled(false)          while chat / pause owns the keyboard and mouse
##   signal interact_requested              E pressed (enter/exit car, etc.)
## Server yaw is Godot Y radians, facing -Z at 0. car/driver 0 means none.
##
## Other players and cars are drawn ~interp_delay behind the newest snapshot and
## interpolated between snapshots. The local avatar is predicted from input and
## gently reconciled to the server position; the local car is interpolated.

signal interact_requested
signal action_requested(payload: Dictionary)
const District := preload("res://scripts/online/district.gd")
var district: District
const OnlineFx := preload("res://scripts/online/online_fx.gd")
var fx: OnlineFx
var walk_ins := false   # server says its map has doorways: build the walk-in interiors (colliders must match)
var server_crashes := false   # server reports crashes itself (dents, "dmg"): stop guessing them from speed drops
var _wrecks := {}       # car id -> hits still to be drawn on a car we have not built yet
const MAX_WRECK_HITS := 4
## Client-side body styles for some car slots; the server's collision circles are the same for every car.
const SUPER_SLOTS := {2: "gt", 5: "muscle"}
signal attack_requested  ## attack key/button: the server decides whether it hits

const SEAT_SCALE := 0.76
const SEAT_DRIVER := Vector3(-0.45, 0.52, 0.25)
const SEAT_PASSENGER := Vector3(0.45, 0.50, 0.2)
const MAX_SAMPLES := 20   # about 0.66 s of history at 30 Hz
const SNAP_DISTANCE := 8.0
const CAR_COLORS: Array[Color] = [
	Color(0.62, 0.14, 0.14), Color(0.16, 0.32, 0.6), Color(0.2, 0.45, 0.28),
	Color(0.75, 0.62, 0.15), Color(0.35, 0.35, 0.4), Color(0.55, 0.25, 0.5),
]
const SHIRTS: Array[Color] = [
	Color(0.7, 0.25, 0.2), Color(0.2, 0.45, 0.7), Color(0.25, 0.6, 0.35), Color(0.8, 0.6, 0.2),
	Color(0.55, 0.3, 0.65), Color(0.2, 0.6, 0.6), Color(0.75, 0.4, 0.5),
]
const GUEST_COLOR := Color(0.72, 0.8, 0.92)
const MEMBER_COLOR := Color(1.0, 0.82, 0.3)

var my_id := 0
var avatars := {}          # player id (int) -> Node3D (root; child "Model" is the character)
var cars := {}             # car id (int) -> Node3D
var world: WorldBuilder
var cam_rig: CameraRig
var world_enabled := true  # tests can skip the (slow) map before add_child
var controls_enabled := true
var interp_delay := 0.09
var _snap_gap := 0.05
var _last_snap := 0.0
var rtt := 0.0             # smoothed round trip (s) from the session's ping; 0 = unknown
const FIRE_GAP := 0.57     # client rate limit just above the server's 0.55 s cooldown
const AIM_RANGE := 20.0
const AIM_SNAP := deg_to_rad(4.0)
var aim := {"yaw": 0.0, "point": Vector3.ZERO, "target": 0}   # what the crosshair means right now
## Tab weapon wheel: only what the server knows (equip armed true/false).
const WHEEL_ITEMS: Array[String] = ["fists", "mitten_popper"]
var wheel_open := false
var wheel_hover := 0
var _wheel_vec := Vector2.ZERO
var _next_fire := 0.0
var _kick_left := 0.0
var radio: RadioPlayer     # exists only while the local player rides in any car
var radio_enabled := true  # tests/headless can skip the stream
var clock_override := -1.0 # tests: fixed clock in seconds (>= 0)

var own_look := {}         # my chosen look (validated); wins over the server echo while set
var _look_keys := {}       # player id -> AvatarLook.key of the model currently shown ("" = default model)
var _tracks := {}          # player id -> Array[Dictionary] samples {t, p, yaw, speed}
var _car_tracks := {}      # car id -> Array[Dictionary] samples
var _meta := {}            # player id -> {name, guest, car}
var _car_driver := {}      # car id -> driver id
var _seated_in := {}       # player id -> car id the model is parented to
var _anim := {}            # player id -> animation clock
var _local_pos := Vector3.ZERO
var _local_speed := 0.0
var local_cheats: Array = []   # perks the server granted me (prediction only; the server enforces them)
var _cam_state := 0        # 0 none, 1 on foot, 2 driving
var _was_in_car := false


func _now() -> float:
	return clock_override if clock_override >= 0.0 else Time.get_ticks_msec() / 1000.0


# ------------------------------------------------------------------ setup
func setup(id: int) -> void:
	my_id = id
	if world_enabled and world == null:
		world = WorldBuilder.new()
		world.name = "World"
		add_child(world)
		var was := WorldBuilder.story_interiors
		WorldBuilder.story_interiors = walk_ins
		world.build(false)  # No AI navigation in server-simulated free roam.
		WorldBuilder.story_interiors = was
	cam_rig = CameraRig.new()
	cam_rig.name = "CameraRig"
	add_child(cam_rig)
	_local_pos = GameConfig.loc("start")
	var root := _make_avatar(my_id, "You", true)
	root.position = _local_pos
	if not own_look.is_empty():
		apply_look(my_id, own_look)
	fx = OnlineFx.new()
	fx.view = self
	add_child(fx)
	cam_rig.yaw = 0.0
	set_controls_enabled(controls_enabled)
	_set_camera(1)


func _exit_tree() -> void:
	_sync_radio(0)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_controls_enabled(value: bool) -> void:
	controls_enabled = value
	if not value:
		wheel_open = false
	if cam_rig != null:
		cam_rig.look_enabled = value
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE


func _close_wheel(commit: bool) -> void:
	if not wheel_open:
		return
	wheel_open = false
	cam_rig.look_enabled = controls_enabled
	if commit and local_car_id() == 0:
		action_requested.emit({"type": "equip", "armed": wheel_hover == 1})


func _unhandled_input(event: InputEvent) -> void:
	if wheel_open:
		if event is InputEventMouseMotion:
			_wheel_vec = (_wheel_vec + event.relative).limit_length(120.0)
			if _wheel_vec.length() > 30.0:
				wheel_hover = 0 if _wheel_vec.y < 0.0 else 1
		elif event is InputEventKey and event.pressed and event.keycode in [KEY_1, KEY_2]:
			wheel_hover = 0 if event.keycode == KEY_1 else 1
		if event.is_action_pressed("wheel_cancel"):
			_close_wheel(false)
		elif event.is_action_released("weapon_wheel"):
			_close_wheel(true)
		get_viewport().set_input_as_handled()
		return
	if controls_enabled and district and local_car_id() == 0 and event.is_action_pressed("weapon_wheel"):
		wheel_open = true
		_wheel_vec = Vector2.ZERO
		wheel_hover = 1 if district.armed.get(my_id, false) else 0
		cam_rig.look_enabled = false
		return
	if controls_enabled and local_car_id() == 0 and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F:
			action_requested.emit({"type": "shove"})
		elif event.keycode == KEY_G:
			action_requested.emit({"type": "emote", "kind": "wave"})
	if controls_enabled and event.is_action_pressed("interact"):
		if fx and local_car_id() == 0 and fx.near_jukebox(_local_pos) and nearest_car_id() == 0:
			fx.emote(my_id, "Interact", 0.6)
			fx.jukebox().toggle()
		elif district and local_car_id() == 0 and district.can_deliver(_local_pos) and not Input.is_key_pressed(KEY_SHIFT):
			action_requested.emit({"type": "activity"})
		else:
			# Holster before boarding: the server ignores equip while seated and would keep the pistol drawn on exit.
			if district and local_car_id() == 0 and district.armed.get(my_id, false) and nearest_car_id() != 0:
				action_requested.emit({"type": "equip", "armed": false})
			if fx and local_car_id() == 0:
				fx.emote(my_id, "Interact", 0.6)
			interact_requested.emit()
	elif controls_enabled and district and local_car_id() == 0 and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_1, KEY_2]:
			action_requested.emit({"type": "equip", "armed": event.keycode == KEY_2})
		elif event.keycode == KEY_R and district.armed.get(my_id, false):
			var ammo := int(district.local.get("ammo", 0))
			if ammo > 0 and ammo < 6:
				action_requested.emit({"type": "reload"})
	elif controls_enabled and event.is_action_pressed("attack") and local_car_id() == 0:
		if district and district.armed.get(my_id, false):
			try_fire()
		else:
			if district:
				district.punch(my_id)
			attack_requested.emit()


## Seconds the shooter's screen trails the server: render delay plus about half the round trip.
func shoot_lag() -> float:
	return interp_delay + (rtt * 0.5 if rtt > 0.0 else 0.04)


## Fire the sidearm if armed, loaded, not reloading and off cooldown. Returns true if a shot was sent.
func try_fire() -> bool:
	if not district or not district.armed.get(my_id, false) or local_car_id() != 0 or tumbling():
		return false
	var now := _now()
	if now < _next_fire or int(district.local.get("ammo", 0)) <= 0:
		return false
	_next_fire = now + FIRE_GAP
	compute_aim()
	action_requested.emit({"type": "shoot", "aim": aim.yaw, "lag": shoot_lag()})
	# Predicted feedback: flash on click (the tracer waits for the server's shot event) and a camera kick.
	var muzzle := Vector3(_local_pos.x, 1.48, _local_pos.z)
	GunFx.muzzle_flash(self, muzzle, Vector3(-sin(aim.yaw), 0, -cos(aim.yaw)), 1.0)
	if cam_rig != null:
		cam_rig.pitch = minf(cam_rig.pitch + 0.035, 0.5)
		_kick_left += 0.035
	return true


## Resolve the crosshair: a displayed player/officer near the view ray, else the point 20 m down it.
## Yaw is measured from the muzzle (the avatar) so parallax from the over-the-shoulder camera cancels.
func compute_aim() -> Dictionary:
	var muzzle := Vector3(_local_pos.x, 1.48, _local_pos.z)
	var yaw := cam_rig.yaw if cam_rig != null else 0.0
	if cam_rig == null or cam_rig.cam == null or not cam_rig.cam.is_inside_tree():
		aim = {"yaw": yaw, "point": muzzle + Vector3(-sin(yaw), 0, -cos(yaw)) * AIM_RANGE, "target": 0}
		return aim
	var xf := cam_rig.cam.global_transform
	var origin := xf.origin
	var fwd := -xf.basis.z
	var best_t := 0
	var best_a := AIM_SNAP
	var best_p := Vector3.ZERO
	var cands := []
	for pid in avatars:
		if pid != my_id and not _seated_in.has(pid) and (avatars[pid] as Node3D).visible:
			cands.append([int(pid), (avatars[pid] as Node3D).position])
	if district:
		for oid in district.officers:
			cands.append([-int(oid), (district.officers[oid] as Node3D).position])
	for c in cands:
		var chest: Vector3 = c[1] + Vector3.UP * 1.2
		var to := chest - origin
		var d := to.length()
		if d < 1.0 or d > 25.0 or chest.distance_to(muzzle) > 19.0:
			continue
		var a := fwd.angle_to(to)
		if a < best_a:
			best_a = a
			best_t = c[0]
			best_p = chest
	var point := origin + fwd * AIM_RANGE
	if best_t != 0:
		point = best_p
	var flat := Vector2(point.x - muzzle.x, point.z - muzzle.z)
	if flat.length() > 1.5:
		yaw = atan2(-flat.x, -flat.y)
	aim = {"yaw": yaw, "point": point, "target": best_t}
	return aim


## True while a reload is under way (server ammo stays 0 until it finishes).
func is_reloading() -> bool:
	return district != null and district.armed.get(my_id, false) and int(district.local.get("ammo", 1)) <= 0


## True while the server says the local player sits in a car.
func local_car_id() -> int:
	return int(_meta.get(my_id, {}).get("car", 0))


## Nearest car to the local avatar within `max_dist` metres (0 if none), for enter prompts.
func nearest_car_id(max_dist := 4.0) -> int:
	var best := 0
	var best_d := max_dist
	var origin: Vector3 = _local_pos if local_car_id() == 0 else (cars[local_car_id()] as Node3D).position
	for cid in cars:
		var taken := int(_car_driver.get(cid, 0))
		if taken != 0 and taken != my_id:
			continue
		var d := (cars[cid] as Node3D).position.distance_to(origin)
		if d < best_d:
			best_d = d
			best = int(cid)
	return best


# ------------------------------------------------------------------ input
func read_input() -> Dictionary:
	var out := {"x": 0.0, "z": 0.0, "run": false, "jump": false}
	if not controls_enabled:
		return out
	if local_car_id() != 0:
		out["x"] = Input.get_axis("move_left", "move_right")
		out["z"] = Input.get_axis("move_forward", "move_back")  # forward is negative
		out["jump"] = Input.is_action_pressed("jump")  # handbrake in gt / muscle (ignored by older servers)
		return out
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw := cam_rig.yaw if cam_rig != null else 0.0
	var d := Basis(Vector3.UP, yaw) * Vector3(v.x, 0.0, v.y)
	out["x"] = d.x
	out["z"] = d.z
	out["run"] = Input.is_action_pressed("sprint")
	out["jump"] = Input.is_action_pressed("jump")
	return out


# --------------------------------------------------------------- snapshots
func apply_snapshot(state: Dictionary) -> void:
	var t := _now()
	if clock_override < 0.0:
		# interpolate about 1.8 snapshots behind whatever rate the server sends (20 Hz -> 90 ms, 30 Hz -> 66 ms)
		var gap := t - _last_snap
		if _last_snap > 0.0 and gap > 0.005 and gap < 0.25:
			_snap_gap = lerpf(_snap_gap, gap, 0.05)
			interp_delay = clampf(_snap_gap * 1.8, 0.066, 0.1)
		_last_snap = t
	if fx:
		fx.snapshot(state)
	if state.get("officers") is Array:
		if district == null:
			district = District.new()
			add_child(district)
		district.accept(self, state, t)
	var seen_cars := {}
	for c in state.get("cars", []):
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var cid := int(c.get("id", 0))
		if cid <= 0:
			continue
		seen_cars[cid] = true
		if not cars.has(cid):
			_make_car(cid, str(c.get("style", "")))
		var car_node: Node3D = cars[cid]
		if server_crashes:
			_sync_damage(cid, car_node, c)
		car_node.set_meta("drift", int(c.get("drift", 0)) != 0)
		car_node.set_meta("parked", int(c.get("parked", 0)) != 0)
		_set_traffic_driver(car_node, int(c.get("ai", 0)) != 0 and int(c.get("driver", 0)) == 0)
		_car_driver[cid] = int(c.get("driver", 0))
		_push(_car_tracks, cid, t, c)
	var seen := {}
	for p in state.get("players", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var pid := int(p.get("id", 0))
		if pid <= 0:
			continue
		if pid == my_id:
			local_cheats = p.get("cheats", []) if p.get("cheats", []) is Array else []
		seen[pid] = true
		var guest := bool(p.get("guest", true))
		var pname := str(p.get("name", "Player %d" % pid))
		if not avatars.has(pid):
			_make_avatar(pid, pname, guest)
		var m: Dictionary = _meta[pid]
		var admin: bool = p.get("admin", false) == true
		if m["name"] != pname or m["guest"] != guest or m.get("admin", false) != admin:
			m["name"] = pname
			m["guest"] = guest
			m["admin"] = admin
			_refresh_label(pid)
		m["car"] = int(p.get("car", 0))
		m["tumble"] = int(p.get("tumble", 0)) != 0
		if pid != my_id or own_look.is_empty():
			apply_look(pid, p.get("look", {}))
		_push(_tracks, pid, t, p)
	for pid in avatars.keys():
		if pid != my_id and not seen.has(pid):
			_remove_avatar(pid)
	for cid in cars.keys():
		if not seen_cars.has(cid):
			_remove_car(cid)


# ------------------------------------------------------------ crashes and tumbles
## Recent hits per car from the welcome, so a late joiner sees the same wrecks.
func load_wrecks(raw) -> void:
	_wrecks.clear()
	if not raw is Dictionary:
		return
	for key in (raw as Dictionary).keys().slice(0, 32):
		var hits = raw[key]
		if hits is Array:
			for hit in (hits as Array).slice(-MAX_WRECK_HITS):
				if hit is Array and (hit as Array).size() == 3:
					_queue_hit(int(str(key)), hit)


## A "crash" event: {car, lx, lz (car space), v (impact m/s)}.
func crash(msg: Dictionary) -> void:
	var cid := int(msg.get("car", 0))
	var hit := [msg.get("lx"), msg.get("lz"), msg.get("v")]
	if not cars.has(cid):
		_queue_hit(cid, hit)
		return
	_dent(cars[cid], hit)
	if cid == local_car_id() and cam_rig != null:
		var s := clampf(float(msg.get("v", 0.0)) / CrashFx.FULL_IMPACT, 0.0, 1.2)
		cam_rig.add_kick(0.05 * s, 0.12 * s)


func _queue_hit(cid: int, hit: Array) -> void:
	if cid <= 0 or (not _wrecks.has(cid) and _wrecks.size() >= 32):
		return
	var queued: Array = _wrecks.get(cid, [])
	queued.append(hit)
	_wrecks[cid] = queued.slice(-MAX_WRECK_HITS)


func _dent(car: Node3D, hit: Array) -> bool:
	for value in hit:
		if not (value is float or value is int) or not is_finite(value):
			return false
	var at := Vector3(clampf(hit[0], -1.0, 1.0), 0.65, clampf(hit[1], -2.45, 2.45))
	CrashFx.apply_hit(car.get_child(0) as Node3D, at, clampf(hit[2], 0.0, 48.0))
	return true


## Draws queued hits, repairs cars the server has repaired, and keeps the cosmetic layer from guessing.
func _sync_damage(cid: int, car: Node3D, row: Dictionary) -> void:
	var model := car.get_child(0) as Node3D
	var damaged := int(row.get("dmg", 0)) > 0
	if _wrecks.has(cid):
		car.position = Vector3(float(row.get("x", 0.0)), float(row.get("y", 0.0)), float(row.get("z", 0.0)))
		car.rotation.y = float(row.get("yaw", 0.0))
		for hit: Array in _wrecks[cid]:
			if damaged and _dent(car, hit):
				var sound: AudioStreamPlayer3D = model.get_meta("crash")["audio"]
				if sound:
					sound.stop()   # old news: no crunch on arrival
		_wrecks.erase(cid)
	elif not damaged and model.has_meta("crash") and CrashFx.damage_of(model) > 0.0:
		CrashFx.reset(model)


## A "tumble" event: the server has thrown a player (bail / windshield) or a car floored them.
func tumble(msg: Dictionary) -> void:
	var pid := int(msg.get("id", 0))
	if not avatars.has(pid):
		return
	var at := Vector3(float(msg.get("x", 0.0)), float(msg.get("y", 0.0)), float(msg.get("z", 0.0)))
	var vel := Vector3(float(msg.get("vx", 0.0)), 0.0, float(msg.get("vz", 0.0)))
	var seconds := float(msg.get("time", 2.0))
	if not at.is_finite() or not vel.is_finite() or not is_finite(seconds):
		return
	var cid := int(_meta[pid]["car"])
	if str(msg.get("kind", "")) == "eject" and cars.has(cid):
		CrashFx._burst_windshield((cars[cid] as Node3D).get_child(0) as Node3D)
	_meta[pid]["car"] = 0
	_meta[pid]["tumble"] = true
	if _seated_in.has(pid):
		_unseat(pid)
	var root: Node3D = avatars[pid]
	root.position = at
	if pid == my_id:
		_local_pos = at
		_was_in_car = false
	_tracks.erase(pid)
	_push(_tracks, pid, _now(), {"x": at.x, "y": at.y, "z": at.z})
	var dir := vel.normalized() if vel.length() > 0.1 else Vector3.FORWARD
	var model: Node3D = root.get_node_or_null("Model")
	if model:
		model.rotation.y = atan2(-dir.x, -dir.z)
	if fx:
		fx.stand_up(pid)
		fx.knock_down(pid, at - dir, clampf(vel.length(), 1.0, 22.0), clampf(seconds, 0.5, 5.0))


## A "hit" event on me: the screen jolts with it.
func note_hit(msg: Dictionary) -> void:
	if int(msg.get("id", 0)) == my_id and cam_rig != null:
		cam_rig.add_kick(0.02, minf(0.15, float(msg.get("dmg", 0)) * 0.004))


## True while the server is moving me and ignoring input.
func tumbling() -> bool:
	return bool(_meta.get(my_id, {}).get("tumble", false))


func _push(store: Dictionary, id: int, t: float, d: Dictionary) -> void:
	if not store.has(id):
		store[id] = []
	var buf: Array = store[id]
	buf.append({
		"t": t,
		"p": Vector3(float(d.get("x", 0.0)), float(d.get("y", 0.0)), float(d.get("z", 0.0))),
		"yaw": float(d.get("yaw", 0.0)),
		"speed": float(d.get("speed", 0.0)),
	})
	while buf.size() > MAX_SAMPLES:
		buf.remove_at(0)


## Interpolated state at time `rt`; holds the newest sample if we ran out of data.
func _sample(buf: Array, rt: float) -> Dictionary:
	if buf.is_empty():
		return {}
	var first: Dictionary = buf[0]
	if rt <= float(first["t"]):
		return first
	for i in range(1, buf.size()):
		var b: Dictionary = buf[i]
		if rt <= float(b["t"]):
			var a: Dictionary = buf[i - 1]
			var span := maxf(float(b["t"]) - float(a["t"]), 0.0001)
			var k := clampf((rt - float(a["t"])) / span, 0.0, 1.0)
			var dist := (a["p"] as Vector3).distance_to(b["p"])
			var pos: Vector3 = (a["p"] as Vector3).lerp(b["p"], k) if dist < 40.0 else b["p"]  # teleports do not slide
			return {
				"p": pos,
				"yaw": lerp_angle(float(a["yaw"]), float(b["yaw"]), k),
				"speed": lerpf(float(a["speed"]), float(b["speed"]), k),
				"vy": ((b["p"] as Vector3).y - (a["p"] as Vector3).y) / span,
			}
	return buf[buf.size() - 1]


# ------------------------------------------------------------------ frame
func _process(delta: float) -> void:
	update_frame(delta)


## Public so tests can step the view without a running scene loop.
func update_frame(delta: float) -> void:
	if controls_enabled and district and local_car_id() == 0 and my_id in avatars:
		compute_aim()
		if Input.is_action_pressed("attack") and district.armed.get(my_id, false):
			try_fire()
	if _kick_left > 0.0 and cam_rig != null:   # recoil settles in about 120 ms
		var step := _kick_left * (1.0 - exp(-delta / 0.04))
		cam_rig.pitch -= step
		_kick_left -= step
	var rt := _now() - interp_delay
	for cid in cars:
		var s := _sample(_car_tracks.get(cid, []), rt)
		if not s.is_empty():
			var car: Node3D = cars[cid]
			car.position = s["p"]
			car.rotation.y = float(s["yaw"])
			car.set_meta("speed", float(s["speed"]))
	var lc := local_car_id()
	if lc != 0 and not cars.has(lc):
		lc = 0
	_update_local(delta, lc)
	for pid in avatars:
		if pid != my_id:
			_update_remote(pid, rt, delta)
		_apply_seat(pid)
	if district:
		district.render(self, rt, delta)
	if fx:
		fx.update(delta)
	_update_camera(delta, lc)
	_sync_radio(lc)


func _update_local(delta: float, lc: int) -> void:
	var root: Node3D = avatars[my_id]
	if lc == 0 and _seated_in.has(my_id):
		_unseat(my_id)
	var model: Node3D = root.get_node_or_null("Model")
	var buf: Array = _tracks.get(my_id, [])
	if lc != 0:
		root.position = (cars[lc] as Node3D).position
		_local_pos = root.position
		_local_speed = absf(float((cars[lc] as Node3D).get_meta("speed", 0.0)))
		_was_in_car = true
		return
	if tumbling():   # thrown: the server moves me, the ragdoll is only looks
		var thrown := _sample(buf, _now() - interp_delay)
		if not thrown.is_empty():
			_local_pos = thrown["p"]
		root.position = _local_pos
		_local_speed = 0.0
		return
	var server_pos := _local_pos
	if not buf.is_empty():
		server_pos = (buf[buf.size() - 1] as Dictionary)["p"]
	if _was_in_car or _local_pos.distance_to(server_pos) > SNAP_DISTANCE:
		_local_pos = server_pos
		_was_in_car = false
		_local_speed = 0.0
	var inp := read_input()
	var dir := Vector3(float(inp["x"]), 0.0, float(inp["z"]))
	var moving := dir.length() > 0.1
	var spd := GameConfig.SPRINT_SPEED if bool(inp["run"]) else GameConfig.WALK_SPEED
	if local_cheats.has("sprint"):
		spd *= 1.8
	var vel := dir.limit_length(1.0) * spd
	_local_pos += vel * delta
	# reconcile: the server position lags by the network delay, so tolerate that
	# much error while moving and pull gently back once we stop or drift too far
	var err := server_pos - _local_pos
	err.y = 0.0
	var dead := 0.12 if moving else 0.0
	if err.length() > dead:
		var excess := err - err.normalized() * dead
		_local_pos += excess * minf(1.0, (18.0 if moving else 10.0) * delta)
	_local_pos.y = lerpf(_local_pos.y, server_pos.y, minf(1.0, 15.0 * delta))
	root.position = _local_pos
	_local_speed = lerpf(_local_speed, vel.length() if moving else 0.0, 1.0 - exp(-9.0 * delta))
	if moving:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-12.0 * delta))
	_anim[my_id] = float(_anim.get(my_id, 0.0)) + delta
	var vy := 0.0 if buf.size() < 2 else float((buf[buf.size() - 1] as Dictionary)["p"].y - (buf[buf.size() - 2] as Dictionary)["p"].y) / maxf(_snap_gap, 0.02)
	if not _seated_in.has(my_id) and not (fx and fx.ragdolled(my_id)):
		CharacterBuilder.animate(model, _local_speed, float(_anim[my_id]), absf(vy) > 2.0)


func _update_remote(pid: int, rt: float, delta: float) -> void:
	var root: Node3D = avatars[pid]
	var s := _sample(_tracks.get(pid, []), rt)
	if s.is_empty():
		return
	root.position = s["p"]
	var model: Node3D = root.get_node_or_null("Model")
	if model == null:
		return  # seated: the seat owns the pose
	model.rotation.y = float(s["yaw"])
	_anim[pid] = float(_anim.get(pid, 0.0)) + delta
	if not _seated_in.has(pid) and not (fx and fx.ragdolled(pid)):
		CharacterBuilder.animate(model, float(s["speed"]), float(_anim[pid]), absf(float(s.get("vy", 0.0))) > 2.0)


# -------------------------------------------------------------------- look
## Shows `look` on player `pid`'s avatar. An empty/invalid look keeps whatever is shown (a model that
## never had one stays the default). Rebuilds only when the look actually changed.
func apply_look(pid: int, raw) -> void:
	if not avatars.has(pid):
		return
	var look := AvatarLook.clean(raw)
	if look.is_empty():
		return
	var key := AvatarLook.key(look)
	if _look_keys.get(pid, "") == key:
		return
	_look_keys[pid] = key
	if fx:
		fx.stand_up(pid)
	_swap_model(pid, AvatarLook.build(look))


## My own pick, shown immediately and kept until clear_own_look() (server echoes are ignored meanwhile).
func set_own_look(raw) -> void:
	own_look = AvatarLook.clean(raw)
	if not own_look.is_empty():
		apply_look(my_id, own_look)


func clear_own_look() -> void:
	own_look = {}


func _swap_model(pid: int, fresh: Node3D) -> void:
	var root: Node3D = avatars[pid]
	var old: Node3D = root.get_node_or_null("Model")
	var seated := old == null
	if seated:
		old = _find_seated_model(pid)
	fresh.name = "Model" if not seated else "Model_%d" % pid
	if old == null:
		root.add_child(fresh)
		fresh.name = "Model"
		return
	var parent := old.get_parent()
	fresh.position = old.position
	fresh.rotation = old.rotation
	if seated:
		fresh.scale = Vector3.ONE * SEAT_SCALE * (fresh.get_meta("base_scale") as Vector3)
	parent.remove_child(old)
	old.queue_free()
	parent.add_child(fresh)
	fresh.name = "Model_%d" % pid if seated else "Model"
	if seated:
		CharacterBuilder.seat_pose(fresh)


# ------------------------------------------------------------------ seats
func _apply_seat(pid: int) -> void:
	var car_id := int(_meta.get(pid, {}).get("car", 0))
	if car_id != 0 and cars.has(car_id):
		var car: Node3D = cars[car_id]
		var is_driver := int(_car_driver.get(car_id, 0)) == pid
		if int(_seated_in.get(pid, 0)) != car_id or _seat_of(car, is_driver).get_child_count() == 0:
			_seat_in(pid, car, is_driver)
		(avatars[pid] as Node3D).position = car.position
	elif _seated_in.has(pid):
		_unseat(pid)


func _seat_of(car: Node3D, driver: bool) -> Node3D:
	return car.get_node("DriverSeat" if driver else "PassengerSeat")


func _seat_in(pid: int, car: Node3D, driver: bool) -> void:
	var model: Node3D = (avatars[pid] as Node3D).get_node_or_null("Model")
	if model == null:
		model = _find_seated_model(pid)
	if model == null:
		return
	if fx:
		fx.stand_up(pid)
	model.set_meta("no_prints", true)
	model.get_parent().remove_child(model)
	var seat := _seat_of(car, driver)
	seat.add_child(model)
	model.name = "Model_%d" % pid
	model.position = Vector3(0, -0.94 * SEAT_SCALE, 0)
	model.rotation = Vector3.ZERO
	model.scale = Vector3.ONE * SEAT_SCALE * _base_scale(model)
	var held := (model.get_meta("parts")["elbowR"] as Node3D).get_node_or_null("OnlineCork") as Node3D
	if held:
		held.hide()
	CharacterBuilder.seat_pose(model)
	_seated_in[pid] = int(car.get_meta("car_id"))


func _find_seated_model(pid: int) -> Node3D:
	var cid := int(_seated_in.get(pid, 0))
	if cars.has(cid):
		for seat_name in ["DriverSeat", "PassengerSeat"]:
			var m := (cars[cid] as Node3D).get_node(seat_name).get_node_or_null("Model_%d" % pid)
			if m != null:
				return m as Node3D
	return null


## Customised avatars carry their build scale in meta; every other model is drawn at 1.
func _base_scale(model: Node3D) -> Vector3:
	var b = model.get_meta("base_scale", Vector3.ONE)
	return b if b is Vector3 else Vector3.ONE


func _unseat(pid: int) -> void:
	var model := _find_seated_model(pid)
	_seated_in.erase(pid)
	if model == null or not avatars.has(pid):
		return
	model.remove_meta("no_prints")
	model.get_parent().remove_child(model)
	var root: Node3D = avatars[pid]
	root.add_child(model)
	model.name = "Model"
	model.position = Vector3.ZERO
	model.scale = _base_scale(model)
	model.rotation = Vector3.ZERO
	var track: Array = _tracks.get(pid, [])
	if not track.is_empty():
		model.rotation.y = float((track[track.size() - 1] as Dictionary)["yaw"])


# --------------------------------------------------------------- creation
func _make_avatar(pid: int, pname: String, guest: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Player_%d" % pid
	add_child(root)
	var model: Node3D
	if pid == my_id:
		model = CharacterBuilder.build_aaron()
	else:
		model = CharacterBuilder.build_person(SHIRTS[pid % SHIRTS.size()], Color(0.15, 0.16, 0.22))
	model.name = "Model"
	root.add_child(model)
	var label := Label3D.new()
	label.name = "NameLabel"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 40
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.9)
	label.position = Vector3(0, 2.3, 0)
	label.no_depth_test = false
	root.add_child(label)
	avatars[pid] = root
	_meta[pid] = {"name": pname, "guest": guest, "car": 0}
	_refresh_label(pid)
	return root


func _refresh_label(pid: int) -> void:
	var m: Dictionary = _meta[pid]
	var label: Label3D = (avatars[pid] as Node3D).get_node("NameLabel")
	var tag := "guest" if m["guest"] else ("admin" if m.get("admin", false) else "member")
	if pid == my_id:
		tag += ", you"
	label.text = "%s\n(%s)" % [m["name"], tag]
	label.modulate = GUEST_COLOR if m["guest"] else MEMBER_COLOR


## Server traffic has no driver id: seat a local townsperson in it so it does not drive itself.
func _set_traffic_driver(car: Node3D, wanted: bool) -> void:
	car.set_meta("ai", wanted)
	var holder := car.get_node_or_null("Npc") as Node3D
	if not wanted:
		if holder:
			car.remove_child(holder)
			holder.queue_free()
		return
	if holder:
		return
	holder = Node3D.new()
	holder.name = "Npc"
	holder.position = (car.get_node("DriverSeat") as Node3D).position
	car.add_child(holder)
	var cid := int(car.get_meta("car_id"))
	var driver := CharacterBuilder.build_person(SHIRTS[cid % SHIRTS.size()], Color(0.18, 0.2, 0.28),
		Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 3000 + cid)
	driver.position = Vector3(0, -0.94 * SEAT_SCALE, 0)
	driver.scale *= SEAT_SCALE
	driver.set_meta("no_prints", true)
	holder.add_child(driver)
	CharacterBuilder.seat_pose(driver)


func _make_car(cid: int, server_style := "") -> Node3D:
	var car := Node3D.new()
	car.name = "Car_%d" % cid
	car.set_meta("car_id", cid)
	var style: String = server_style if server_style in VehicleBuilder.STYLES else SUPER_SLOTS.get(cid, VehicleBuilder.style_for_slot(cid))
	car.set_meta("style", style)
	car.add_child(VehicleBuilder.build(style, CAR_COLORS[cid % CAR_COLORS.size()]))
	var ds := Node3D.new()
	ds.name = "DriverSeat"
	ds.position = SEAT_DRIVER
	if style == "gt":
		ds.position.y = 0.4
	car.add_child(ds)
	var ps := Node3D.new()
	ps.name = "PassengerSeat"
	ps.position = SEAT_PASSENGER
	ps.position.y = ds.position.y - 0.02
	car.add_child(ps)
	add_child(car)
	cars[cid] = car
	return car


# ----------------------------------------------------------------- cleanup
func _remove_avatar(pid: int) -> void:
	if fx:
		fx.stand_up(pid)
	if _seated_in.has(pid):
		var m := _find_seated_model(pid)
		if m != null:
			m.queue_free()
		_seated_in.erase(pid)
	if avatars.has(pid):
		(avatars[pid] as Node3D).queue_free()
	avatars.erase(pid)
	_tracks.erase(pid)
	_meta.erase(pid)
	_anim.erase(pid)
	_look_keys.erase(pid)


func _remove_car(cid: int) -> void:
	for pid in _seated_in.keys():
		if int(_seated_in[pid]) == cid:
			_unseat(pid)
	for pid in _meta:
		if int((_meta[pid] as Dictionary)["car"]) == cid:
			(_meta[pid] as Dictionary)["car"] = 0
	if cars.has(cid):
		(cars[cid] as Node3D).queue_free()
	cars.erase(cid)
	_car_tracks.erase(cid)
	_car_driver.erase(cid)


## Removes every remote player and car (e.g. after a disconnect).
func clear_remote() -> void:
	if district:
		district.queue_free()
		district = null
	for pid in avatars.keys():
		if pid != my_id:
			_remove_avatar(pid)
	for cid in cars.keys():
		_remove_car(cid)


# ------------------------------------------------------------------ camera
func _set_camera(mode: int, car: Node3D = null) -> void:
	if cam_rig == null:
		return
	_cam_state = mode
	if mode == 2 and car != null:
		cam_rig.set_target(car, true)
	else:
		cam_rig.set_target(avatars[my_id], false)


func _update_camera(delta: float, lc: int) -> void:
	if cam_rig == null:
		return
	if lc != 0:
		var car: Node3D = cars[lc]
		if _cam_state != 2 or cam_rig.target != car:
			_set_camera(2, car)
		var spd := float(car.get_meta("speed", 0.0))
		if cam_rig._since_mouse > 1.2 and absf(spd) > 1.0:
			var goal := car.rotation.y + (PI if spd < -1.0 else 0.0)
			cam_rig.yaw = lerp_angle(cam_rig.yaw, goal, clampf(2.5 * delta, 0.0, 1.0))
	elif _cam_state != 1 or cam_rig.target != avatars[my_id]:
		_set_camera(1)


## Every car has a radio: it starts when the local player is seated (driver or passenger)
## and stops immediately on exit. Keys are handled by RadioPlayer itself.
func _sync_radio(lc: int) -> void:
	if lc != 0 and radio == null and radio_enabled:
		radio = RadioPlayer.new()
		radio.name = "Radio"
		add_child(radio)
		radio.start(GameConfig.radio_autostart())
	elif lc == 0 and radio != null:
		radio.persist = false
		radio.set_enabled(false)
		radio.remove_from_group("radio")
		radio.set_process_unhandled_input(false)
		radio.queue_free()
		radio = null
