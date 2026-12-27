extends Node
## Cosmetic layer of online free roam: reactions and knock-downs, car lean / wheels / skid marks / crash damage,
## footsteps, the jukebox and (when the server's map allows it) walk-in rooms. Everything is derived from
## snapshots and events on this client; nothing here is sent to the server or changes collision.

const KNOCK_SECONDS := 1.8       ## hard car hit that does not down a remote player
const SKID_LATERAL := 14.0       ## m/s^2 of turning that leaves tyre marks
const SKID_SLIP := 0.2           ## rad between heading and travel that counts as a slide
const CRASH_DROP := 7.0          ## m/s lost between two snapshots that reads as a collision
const REPAIR_AFTER := 90.0       ## seconds before an abandoned, far-away wreck looks new again

var view: Node3D
var _rags := {}        # player id -> {rag: Ragdoll, until: float (0 = until no longer down)}
var _down := {}        # player id -> bool (latest snapshot)
var _cars := {}        # car id -> per-car visual state
var _clock := 0.0
var _walked := 0.0
var _last_pos := Vector3.INF
var _feet: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _busted: ResultScreen
var _rode := 0
var _siren: AudioStreamPlayer
var _heat := 0
var _in_bar := false


func _ready() -> void:
	_feet = AudioStreamPlayer.new()
	add_child(_feet)
	_fx = AudioStreamPlayer.new()
	add_child(_fx)
	_wind = AudioStreamPlayer.new()
	_wind.stream = AudioGen.wind()
	_wind.volume_db = -30.0
	add_child(_wind)


func _play(stream: AudioStream, db: float) -> void:
	_fx.stream = stream
	_fx.volume_db = db
	_fx.play()


## Wind (quieter indoors), car doors, the bar door and Cheeto's greeting.
func _ambience() -> void:
	if not _wind.playing:
		_wind.play()
	var lc: int = view.local_car_id()
	if (lc != 0) != (_rode != 0):
		_play(AudioGen.car_door(), -9.0)
	_rode = lc
	var bar: Node = view.world.get_extra("stoneys") if view.world else null
	var inside: bool = bar != null and lc == 0 and bar.contains(view._local_pos)
	if inside != _in_bar:
		_in_bar = inside
		_play(AudioGen.door(), -12.0)
		if inside:
			_say("cheeto.greet", bar.get_node_or_null("Cheeto"))
	_wind.volume_db = -40.0 if inside else (-30.0 if lc != 0 else -23.0)


func _exit_tree() -> void:
	for pid in _rags.keys():
		stand_up(pid)
	# the shared print / skid fields live in the current scene, which outlives an online session
	for field in [SkidFx._field, Footprints._field]:
		if is_instance_valid(field):
			field.queue_free()


func _model_of(pid: int) -> Node3D:
	var root: Node3D = view.avatars.get(pid)
	return root.get_node_or_null("Model") as Node3D if root else null


func emote(pid: int, clip: String, seconds := 0.0) -> void:
	var model: Node3D = view.avatars[pid].get_node_or_null("Model") if view.avatars.has(pid) else null
	if model and not _rags.has(pid):
		UbcDriver.play(model, clip, seconds)


# --------------------------------------------------------------- knock-downs
func ragdolled(pid: int) -> bool:
	return _rags.has(pid)


## `from` is where the blow came from; `force` is the launch speed.
func knock_down(pid: int, from: Vector3, force: float, seconds := 0.0) -> void:
	if _rags.has(pid):
		if seconds == 0.0:
			_rags[pid].until = 0.0
		return
	var model := _model_of(pid)
	if model == null or not model.is_inside_tree() or Ragdoll.live_count(get_tree()) >= PedNPC.MAX_RAGDOLLS:
		return
	var away := model.global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else model.global_basis.z.normalized()
	# timed knock-downs are car hits (legs swept); the rest catch the upper body
	var height := -1.0 if force <= 1.5 else (0.55 if seconds > 0.0 else 1.3)
	var rag := Ragdoll.start(model, away * force + Vector3.UP * 2.0, Vector3.ZERO, Ragdoll.MAX_SPEED, height)
	if rag:
		_rags[pid] = {"rag": rag, "until": _clock + seconds if seconds > 0.0 else 0.0}


func stand_up(pid: int) -> void:
	if not _rags.has(pid):
		return
	var rag = _rags[pid].rag
	_rags.erase(pid)
	if is_instance_valid(rag):
		rag.finish()


## A "hit" / "down" event from the server.
func combat(kind: String, msg: Dictionary) -> void:
	if kind == "arrest" and int(msg.get("id", 0)) == view.my_id:
		_arrested()
	if kind != "hit" and kind != "down":
		return
	var pid := int(msg.get("id", 0))
	if not view.avatars.has(pid):
		return
	var at: Vector3 = view.avatars[pid].position
	var by := int(msg.get("by", 0))
	var from: Vector3 = view.avatars[by].position if view.avatars.has(by) else at
	if kind == "down":
		_down[pid] = true
		knock_down(pid, from, 4.0)
		return
	var src := str(msg.get("src", ""))
	var car_hit := src == "car" or src == "crash"
	if car_hit and pid != view.my_id and int(msg.get("dmg", 0)) >= 30:
		knock_down(pid, from, 7.0, KNOCK_SECONDS)
	else:
		emote(pid, "Hit_Head" if car_hit else "Hit_Chest")


## bump / shove / emote / officer_shot from newer servers.
func world_event(kind: String, msg: Dictionary) -> void:
	var pid := int(msg.get("id", 0))
	match kind:
		"carjack":
			_carjack(msg)
		"bump":
			emote(pid, "Hit_Chest")
		"shove":
			emote(pid, "Push_Loop", 0.4)
			emote(int(msg.get("vid", 0)), "Hit_Chest")
		"emote":
			emote(pid, "Idle_Talking_Loop" if str(msg.get("kind", "")) == "talk" else "Interact", 1.6)
		"officer_shot":
			var a := Vector3(float(msg.get("x", 0)), 1.45, float(msg.get("z", 0)))
			var b := Vector3(float(msg.get("tx", 0)), 1.25, float(msg.get("tz", 0)))
			if a.is_finite() and b.is_finite() and a.distance_to(b) < 25.0 and a.distance_to(b) > 0.1:
				GunFx.muzzle_flash(view, a, (b - a).normalized())
				GunFx.tracer(view, a, b)
				var officer := int(msg.get("officer", 0))
				if view.district and view.district.officers.has(officer):
					UbcDriver.play(view.district.officers[officer], "Pistol_Shoot")
				if msg.get("hit", false) == true:
					emote(int(msg.get("vid", 0)), "Hit_Chest")


## The thief yanks the door; a traffic driver tumbles out, picks themself up and is gone a few seconds later.
func _carjack(msg: Dictionary) -> void:
	var at := Vector3(float(msg.get("x", 0)), 0.07, float(msg.get("z", 0)))
	var yaw := float(msg.get("yaw", 0))
	if not at.is_finite() or not is_finite(yaw):
		return
	var door := at + Vector3(-cos(yaw), 0, sin(yaw)) * 1.8
	var thump := AudioStreamPlayer3D.new()
	thump.stream = AudioGen.car_door()
	thump.position = door
	thump.autoplay = true
	view.add_child(thump)
	thump.finished.connect(thump.queue_free)
	if str(msg.get("kind", "")) != "traffic":
		return
	var id := int(msg.get("car", 0))
	var driver := CharacterBuilder.build_person(view.SHIRTS[id % view.SHIRTS.size()], Color(0.18, 0.2, 0.28),
		Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 3000 + id)
	view.add_child(driver)
	driver.position = door
	driver.rotation.y = yaw
	_say("carjack_driver_dale", driver)
	var rag := Ragdoll.start(driver, (door - at).normalized() * 3.5 + Vector3.UP * 1.5)
	get_tree().create_timer(2.2).timeout.connect(func() -> void:
		if is_instance_valid(rag):
			rag.finish()
		if is_instance_valid(driver):
			UbcDriver.play(driver, "Hit_Chest"))
	get_tree().create_timer(7.0).timeout.connect(func() -> void:
		if is_instance_valid(driver):
			driver.queue_free())


func _arrested() -> void:
	if _busted == null:
		_busted = ResultScreen.new()
		add_child(_busted)
	_busted.show_busted("Released at the WHMH curb")
	_say("cop_arrest")


## A recorded line for this category, if one exists (silent otherwise).
func _say(category: String, at: Node3D = null) -> void:
	var line: Dictionary = NpcLines.pick(category)
	var stream: AudioStream = null
	for dir in ["cop", "cheeto", "mn_dale", "mn_judy", "ped_m", "ped_f"]:
		if stream == null:
			stream = VoiceBank.clip(dir, str(line.get("text", "")))
	if stream == null:
		return
	if at:
		VoiceBank.play_at(at, stream, 20.0)
		return
	GameSettings.ensure_buses()
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"Voice"
	player.autoplay = true
	add_child(player)
	player.finished.connect(player.queue_free)


## Down flags come with every state row, so a knock-down survives a missed event or a late join.
func snapshot(state: Dictionary) -> void:
	for p in state.get("players", []):
		if p is Dictionary:
			var down = p.get("down", 0)
			_down[int(p.get("id", 0))] = (down is bool or down is float or down is int) and bool(down)


# ------------------------------------------------------------------ jukebox
func jukebox() -> Jukebox:
	var bar: Node = view.world.get_extra("stoneys") if view.world else null
	return bar.get_node_or_null("Jukebox") as Jukebox if bar else null


func near_jukebox(pos: Vector3) -> bool:
	var box := jukebox()
	return box != null and Vector2(pos.x - box.global_position.x, pos.z - box.global_position.z).length() < 1.7


# -------------------------------------------------------------------- frame
func update(delta: float) -> void:
	_clock += delta
	for pid in _rags.keys():
		var until: float = _rags[pid].until
		if not view.avatars.has(pid) or (_clock > until if until > 0.0 else not _down.get(pid, false)):
			stand_up(pid)
			emote(pid, "Hit_Chest")
	for pid in view.avatars:
		if _down.get(pid, false) and not _rags.has(pid):
			knock_down(pid, view.avatars[pid].position, 1.0)
	for cid in view.cars:
		_car(cid, view.cars[cid], delta)
	for cid in _cars.keys():
		if not view.cars.has(cid):
			_cars.erase(cid)
	_footsteps()
	_ambience()
	_law()
	if view.world and view.world.interiors and view.avatars.has(view.my_id) and view.local_car_id() == 0:
		view.world.interiors.update(view.avatars[view.my_id])


## A cop calls out when you become wanted; from three stars a siren follows, louder as the nearest officer closes.
func _law() -> void:
	var city: Node = view.district
	var heat := int(city.local.get("heat", 0)) if city else 0
	if heat > 0 and _heat == 0:
		_say("cop_warn")
	elif heat >= 3 and _heat < 3:
		_say("cop_pursuit")
	_heat = heat
	var closest := 90.0
	if heat >= 3:
		for id in city.officers:
			closest = minf(closest, (city.officers[id] as Node3D).position.distance_to(view._local_pos))
	if closest >= 90.0:
		if _siren:
			_siren.stop()
		return
	if _siren == null:
		_siren = AudioStreamPlayer.new()
		_siren.stream = AudioGen.siren()
		add_child(_siren)
	_siren.volume_db = lerpf(-14.0, -34.0, closest / 90.0)
	if not _siren.playing:
		_siren.play()


func _footsteps() -> void:
	if not view.avatars.has(view.my_id) or view.local_car_id() != 0 or _rags.has(view.my_id):
		_last_pos = Vector3.INF
		return
	var at: Vector3 = view.avatars[view.my_id].position
	if _last_pos == Vector3.INF or _last_pos.distance_to(at) > 2.0 or at.y > 0.2:
		_last_pos = at
		return
	_walked += Vector2(at.x - _last_pos.x, at.z - _last_pos.z).length()
	_last_pos = at
	if _walked >= 1.6:
		_walked = 0.0
		var bar: Node = view.world.get_extra("stoneys") if view.world else null
		_feet.stream = AudioGen.step("wood" if bar and bar.contains(at) else "snow", randi() % 3)
		_feet.volume_db = -15.0
		_feet.pitch_scale = randf_range(0.9, 1.1)
		_feet.play()


func _car(cid: int, car: Node3D, delta: float) -> void:
	var model := car.get_child(0) as Node3D
	if model == null or delta <= 0.0:
		return
	if not _cars.has(cid):
		_cars[cid] = {"at": car.position, "yaw": car.rotation.y, "speed": 0.0, "lat": 0.0, "long": 0.0,
			"skid": null, "squeal": null, "stamp": -1.0, "raw": 0.0, "hit_at": -100.0,
			"wheels": model.find_children("Wheel", "Node3D", true, false),
			"steer": model.find_children("SteerPivot*", "Node3D", true, false),
			"engine": null, "super": str(model.name), "throttle": 0.0, "pop": null}
	var s: Dictionary = _cars[cid]
	var speed := float(car.get_meta("speed", 0.0))
	var move: Vector3 = car.position - s.at
	move.y = 0.0
	var jumped := move.length() > 5.0   # teleport: respawn or admin reset
	var turn := wrapf(car.rotation.y - float(s.yaw), -PI, PI) / delta
	var accel := (absf(speed) - absf(float(s.speed))) / delta
	s.at = car.position
	s.yaw = car.rotation.y
	s.speed = speed
	s.lat = lerpf(s.lat, 0.0 if jumped else turn * speed, 1.0 - exp(-8.0 * delta))
	s["long"] = lerpf(s["long"], 0.0 if jumped else accel, 1.0 - exp(-6.0 * delta))
	var slip := 0.0
	if not jumped and move.length() / delta > 6.0 and absf(speed) > 6.0:
		var forward := car.rotation.y + (PI if speed < 0.0 else 0.0)
		slip = wrapf(atan2(-move.x, -move.z) - forward, -PI, PI)
		if absf(slip) > 1.4:
			slip = 0.0
	car.set_meta("slip", slip)
	# body lean on the springs (seats stay with the car, so riders do not clip)
	model.rotation.z = clampf(-float(s.lat) * 0.0032, -0.06, 0.06)
	model.rotation.x = clampf(float(s["long"]) * 0.0022, -0.035, 0.035)
	for wheel: Node3D in s.wheels:
		wheel.rotation.x = fposmod(wheel.rotation.x - speed * delta / 0.34, TAU)
	var steer := clampf(turn * signf(speed) * 0.3, -0.5, 0.5) if absf(speed) > 0.5 else 0.0
	for pivot: Node3D in s.steer:
		pivot.rotation.y = lerpf(pivot.rotation.y, steer, 1.0 - exp(-10.0 * delta))
	_skid(s, car, absf(speed) > 8.0 and (absf(float(s.lat)) > SKID_LATERAL or absf(slip) > SKID_SLIP or bool(car.get_meta("drift", false))) and not jumped)
	_crash(cid, s, car, model, jumped)
	_engine(cid, s, car, accel)


## Engine note for every occupied or moving car in earshot, the local one and everyone else's.
func _engine(cid: int, s: Dictionary, car: Node3D, accel: float) -> void:
	var speed := absf(float(s.speed))
	var on: bool = (int(view._car_driver.get(cid, 0)) != 0 or speed > 0.5) and view.cam_rig != null \
			and view.cam_rig.global_position.distance_to(car.global_position) < 60.0
	if not on:
		if s.engine:
			s.engine.stop()
		return
	var fast: bool = car.get_meta("style", "") in ["gt", "muscle"]
	if s.engine == null:
		s.engine = _car_voice(car, AudioGen.engine_gt() if fast else AudioGen.engine(), 55.0)
		if fast:
			s.pop = _car_voice(car, AudioGen.pop(), 70.0)
	if not s.engine.playing:
		s.engine.play()
	var throttle := clampf(accel / 8.0, 0.0, 1.0)
	var gear := fmod(speed, 9.0) / 9.0 if speed < 36.0 else 1.0
	var rev := 0.76 + 1.3 * gear * clampf(speed / 6.0, 0.0, 1.0) + 0.45 * throttle
	s.engine.pitch_scale = lerpf(s.engine.pitch_scale, rev, 0.15)
	s.engine.volume_db = (-19.0 if cid == view.local_car_id() else -26.0) + 7.0 * throttle + minf(speed / 8.0, 3.0)
	if s.pop and float(s.throttle) > 0.4 and accel < -2.0 and speed > 12.0:
		s.pop.play()
	s.throttle = throttle


func _car_voice(car: Node3D, stream: AudioStream, distance: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = stream
	voice.max_distance = distance
	voice.volume_db = -12.0
	car.add_child(voice)
	return voice


func _skid(s: Dictionary, car: Node3D, sliding: bool) -> void:
	var near: bool = view.cam_rig != null and view.cam_rig.global_position.distance_to(car.global_position) < 60.0
	if sliding and near:
		if s.skid == null:
			s.skid = SkidFx.new()
			car.add_child(s.skid)
			var sound := AudioStreamPlayer3D.new()
			sound.stream = AudioGen.squeal()
			sound.volume_db = -14.0
			sound.max_distance = 45.0
			car.add_child(sound)
			s.squeal = sound
		s.skid.mark(car)
		if not s.squeal.playing:
			s.squeal.play()
	elif s.skid != null:
		s.skid.lift()
		s.squeal.stop()


## Collisions are decided by the server; a sudden loss of speed between snapshots is how they look from here.
func _crash(cid: int, s: Dictionary, car: Node3D, model: Node3D, jumped: bool) -> void:
	if view.get("server_crashes") == true:
		return   # dents and repairs arrive from the server: nothing to guess
	var track: Array = view._car_tracks.get(cid, [])
	if not track.is_empty() and float(track[-1].t) != float(s.stamp):
		s.stamp = float(track[-1].t)
		var raw := float(track[-1].speed)
		var lost := absf(float(s.raw)) - absf(raw)
		if lost >= CRASH_DROP and not jumped and _clock - float(s.hit_at) > 0.6:
			s.hit_at = _clock
			var front := -1.0 if float(s.raw) > 0.0 else 1.0
			CrashFx.apply_hit(model, Vector3(randf_range(-0.6, 0.6), 0.65, front * 2.3), lost)
		s.raw = raw
	if _clock - float(s.hit_at) > REPAIR_AFTER and model.has_meta("crash") and int(view._car_driver.get(cid, 0)) == 0 \
			and car.global_position.distance_to(view._local_pos) > 40.0:
		CrashFx.reset(model)
