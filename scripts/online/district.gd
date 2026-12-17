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
			parts.armL.rotation = Vector3(1.35, 0, .28)
			parts.elbowL.rotation.x = .5
		elif _swing.has(pid):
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


func shot(msg: Dictionary) -> void:
	var a := Vector3(float(msg.get("x", 0)), 1.48, float(msg.get("z", 0)))
	var b := Vector3(float(msg.get("tx", 0)), 1.32, float(msg.get("tz", 0)))
	if not a.is_finite() or not b.is_finite() or a.distance_to(b) > 21 or a.distance_to(b) < .22:
		return
	var tracer := CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(.025, .025, a.distance_to(b))),
		a.lerp(b, .5), CharacterBuilder.mat(Color(1, .73, .23), .5, true))
	tracer.look_at(b)
	var tween := tracer.create_tween()
	tween.tween_property(tracer, "scale", Vector3(.02, .02, 1), .13)
	tween.tween_callback(tracer.queue_free)

