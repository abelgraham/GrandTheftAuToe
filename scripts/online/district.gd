extends Node3D
## Online-only presentation. All consequences, shots, payments and officer positions
## arrive from the server. This code never touches Missions, Economy or Wanted.
const STOPS := [Vector3(-30, 0, -6.5), Vector3(169, 0, -23.5)]
const NAMES := ["WHMH", "THE CLEARING"]
const RADIUS := 3.5
var officers := {}
var targets := {}
var tracks := {}
var local := {}
var armed := {}
var destination := -1
var _tags := []
var _swing := {}
var _clock := 0.0


func _ready() -> void:
	for i in 2:
		var marker := Node3D.new()
		add_child(marker)
		marker.position = STOPS[i]
		var gold := Color("#ffce58")
		CharacterBuilder.mesh(marker, CharacterBuilder.torus(.72, .79), Vector3.UP * .09, CharacterBuilder.mat(gold, .65, true))
		var text := CharacterBuilder.label(marker, NAMES[i] + "  /  COURIER", Vector3.UP * 2.7, .34, gold)
		text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		text.visibility_range_end = 40
		_tags.append(marker)


func nearest_stop(pos: Vector3) -> int:
	return 0 if pos.distance_squared_to(STOPS[0]) < pos.distance_squared_to(STOPS[1]) else 1


func can_deliver(pos: Vector3) -> bool:
	var stop := nearest_stop(pos)
	return not local.get("down", false) and (destination < 0 or destination == stop) and pos.distance_to(STOPS[stop]) <= RADIUS


func accept(view: Node, state: Dictionary, time: float) -> void:
	_view = view
	var seen := {}
	for row in state.get("officers", []):
		if not row is Dictionary or officers.size() >= 8 and not officers.has(int(row.get("id", 0))):
			continue
		var id := int(row.get("id", 0))
		if id < 1:
			continue
		seen[id] = true
		if not officers.has(id):
			var officer := CharacterBuilder.build_person(Color(.1, .14, .3), Color(.07, .09, .2), Color(.05, .07, .15), Appearance.DEFAULT_SKIN, 100 + id, "police")
			add_child(officer)
			officers[id] = officer
		targets[id] = int(row.get("target", 0))
		view._push(tracks, id, time, row)
	for id in officers.keys():
		if not seen.has(id):
			officers[id].queue_free()
			officers.erase(id)
			targets.erase(id)
			tracks.erase(id)
	armed.clear()
	for p in state.get("players", []):
		if not p is Dictionary:
			continue
		var pid := int(p.get("id", 0))
		armed[pid] = p.get("armed", false) == true and not p.get("down", false) and int(p.get("car", 0)) == 0
		if pid != view.my_id:
			continue
		local = p
		var ammo := int(p.get("ammo", 0))
		if ammo <= 0 and _prev_ammo != 0:
			reload_at = _clock
			if p.get("armed", false) == true:
				_emote(pid, "Pistol_Reload")
		_prev_ammo = ammo
		var pos := Vector3(float(p.x), 0, float(p.z))
		if not p.get("delivery", false):
			destination = -1
		elif destination < 0:
			destination = 1 - nearest_stop(pos)
		for i in 2:
			_tags[i].visible = destination < 0 or destination == i


func render(view: Node, time: float, delta: float) -> void:
	_clock += delta
	for id in officers:
		var sample: Dictionary = view._sample(tracks[id], time)
		var model: Node3D = officers[id]
		model.position = sample.p
		model.rotation.y = sample.yaw
		CharacterBuilder.animate(model, sample.speed, _clock)
	for pid in view.avatars:
		var model: Node3D = view.avatars[pid].get_node_or_null("Model")
		if not model:
			continue
		if view.get("fx") and view.fx.ragdolled(pid):
			continue
		var skinned := model.has_meta("skinned")   # clips do the arms; the pivots only pick the aim pose
		var parts: Dictionary = model.get_meta("parts")
		var elbow: Node3D = parts.elbowR
		var weapon := elbow.get_node_or_null("OnlineCork") as Node3D
		var drawn: bool = armed.get(pid, false)
		if drawn and not weapon:
			weapon = WeaponBuilder.build("mitten_popper")
			weapon.name = "OnlineCork"
			elbow.add_child(weapon)
			weapon.position = Vector3(0, -.3, -.02)
			weapon.rotation.x = -1.55
		if weapon:
			weapon.visible = drawn
		if drawn:
			if pid == view.my_id:
				model.rotation.y = view.cam_rig.yaw
			parts.armR.rotation.x = 1.5
			parts.armR.rotation.z = 0
			elbow.rotation.x = .05
			parts.armL.rotation = Vector3(.3, 0, .28) if skinned else Vector3(1.35, 0, .28)
			parts.elbowL.rotation.x = .5
		elif _swing.has(pid) and not skinned:
			var weight := sin(clampf((_swing[pid] - _clock) / .31, 0, 1) * PI)
			parts.armR.rotation.x = 1.58 * weight
			elbow.rotation.x = .35 * (1.0 - weight)
	for pid in _swing.keys():
		if _clock >= _swing[pid]:
			_swing.erase(pid)
	if view.world:
		var bar = view.world.get_extra("stoneys")
		if bar:
			bar.roof.visible = not bar.contains(view._local_pos)


func punch(pid: int) -> void:
	_swing[pid] = _clock + .31
	_emote(pid, "Punch_Cross" if randi() % 2 == 0 else "Punch_Jab")


func _emote(pid: int, clip: String) -> void:
	if _view and _view.get("fx"):
		_view.fx.emote(pid, clip)


## Hit marker state for the HUD: hit_kind is "" / "hit" / "down"; it fades over HIT_SHOW seconds.
const HIT_SHOW := 0.3
const RELOAD_SECONDS := 2.5
var hit_kind := ""
var hit_at := -10.0
var reload_at := -10.0   # clock time the local ammo hit 0
var _view: Node
var _last_hit_vid := 0
var _last_hit_time := -10.0
var _prev_ammo := -1


func hit_alpha() -> float:
	return clampf(1.0 - (_clock - hit_at) / HIT_SHOW, 0.0, 1.0) if hit_kind != "" else 0.0


## 0..1 progress of the current reload, or -1 when not reloading.
func reload_progress() -> float:
	if not local.get("armed", false) or int(local.get("ammo", 1)) > 0:
		return -1.0
	return clampf((_clock - reload_at) / RELOAD_SECONDS, 0.0, 1.0)


func note_combat(kind: String, msg: Dictionary) -> void:
	# A down credited to me right after my hit on that victim upgrades the tick to gold.
	if kind == "down" and _view and int(msg.get("by", 0)) == _view.my_id and int(msg.get("id", -1)) == _last_hit_vid \
			and _clock - _last_hit_time < 0.6:
		hit_kind = "down"
		hit_at = _clock


func shot(msg: Dictionary) -> void:
	var a := Vector3(float(msg.get("x", 0)), 1.48, float(msg.get("z", 0)))
	var b := Vector3(float(msg.get("tx", 0)), 1.32, float(msg.get("tz", 0)))
	if not a.is_finite() or not b.is_finite() or a.distance_to(b) > 21:
		return
	var sid := int(msg.get("id", 0))
	var mine: bool = _view != null and sid == _view.my_id
	var kind := str(msg.get("hit", "none"))
	_emote(sid, "Pistol_Shoot")
	if kind == "player":
		_emote(int(msg.get("vid", 0)), "Hit_Chest")
	var dir := (b - a).normalized() if a.distance_to(b) > .05 else Vector3.FORWARD
	if not mine:   # my own flash was predicted on click
		GunFx.muzzle_flash(self, a, dir)
	GunFx.tracer(self, a, b)
	if kind == "player" or kind == "officer":
		GunFx.impact(self, b, "body")
	elif kind == "cover":
		GunFx.impact(self, b, "cover")
	if mine and (kind == "player" or kind == "officer"):
		hit_kind = "hit"
		hit_at = _clock
		var tick := AudioStreamPlayer.new()
		tick.stream = AudioGen.hit_tick()
		tick.volume_db = -10.0
		tick.autoplay = true
		add_child(tick)
		tick.finished.connect(tick.queue_free)
		_last_hit_vid = int(msg.get("vid", 0))
		_last_hit_time = _clock
