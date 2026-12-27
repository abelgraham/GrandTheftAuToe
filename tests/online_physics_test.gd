extends SceneTree
## Offline check of crash / tumble presentation in the online view, fed hand-made server messages.

var fails := 0
var roam
var t := 0.0
var players := []
var cars := []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _row(id: int, x: float, extra := {}) -> Dictionary:
	var r := {"id": id, "name": "P%d" % id, "guest": true, "x": x, "y": 0.07, "z": 0.0, "yaw": 0.0, "speed": 0.0,
		"car": 0, "down": 0, "armed": false, "ammo": 6, "cash": 0, "heat": 0}
	r.merge(extra, true)
	return r


func _step(frames := 4) -> void:
	for i in frames:
		t += 0.05
		roam.clock_override = t
		roam.apply_snapshot({"players": players, "cars": cars, "officers": []})
		await process_frame


func _damage(cid: int) -> float:
	return CrashFx.damage_of((roam.cars[cid] as Node3D).get_child(0))


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	current_scene = holder
	roam = load("res://scripts/online/roam.gd").new()
	roam.world_enabled = false
	roam.radio_enabled = false
	holder.add_child(roam)
	roam.server_crashes = true
	roam.load_wrecks({"2": [[0.0, -2.3, 20.0]], "junk": "x", "3": [[NAN, 0.0, 9.0], [1.0]]})
	roam.setup(1)
	players = [_row(1, 0.0, {"car": 1}), _row(2, 4.0)]
	cars = [{"id": 1, "x": 0.0, "z": 0.0, "speed": 20.0, "driver": 1, "style": "sedan"},
		{"id": 2, "x": 8.0, "z": 0.0, "speed": 0.0, "driver": 0, "style": "sedan", "dmg": 55},
		{"id": 3, "x": 16.0, "z": 0.0, "speed": 0.0, "driver": 0, "style": "sedan", "dmg": 5}]
	await _step()
	_check(_damage(2) > 0.3, "a wreck from the welcome is drawn")
	_check(_damage(3) == 0.0, "malformed hits are ignored")

	cars[0]["speed"] = 0.0   # a big speed drop with no crash event: nothing is guessed
	await _step()
	_check(_damage(1) == 0.0, "no dents guessed from speed when the server reports crashes")
	roam.crash({"car": 1, "lx": 0.0, "lz": -2.3, "v": 20.0})
	cars[0]["dmg"] = 55
	await _step()
	_check(_damage(1) > 0.3, "crash event dents the car")
	roam.crash({"car": 1, "lx": "no", "lz": INF, "v": 20.0})
	_check(_damage(1) <= 1.0, "a bad crash event is harmless")

	roam.tumble({"id": 1, "kind": "eject", "x": 0.0, "y": 1.1, "z": -3.0, "vx": 0.0, "vy": 4.5, "vz": -18.0, "time": 1.0})
	players[0] = _row(1, 0.0, {"z": -6.0, "tumble": 1})
	await _step()
	_check(roam.tumbling() and roam.local_car_id() == 0, "thrown out of the car")
	_check(roam.fx.ragdolled(1), "ragdoll while thrown")
	_check((roam.avatars[1] as Node3D).position.z < -2.0, "avatar follows the server, not input")
	players[0] = _row(1, 0.0, {"z": -9.0})
	roam.fx._clock += 2.0   # knock-down timers run on frame time, not the fed clock
	await _step(30)
	_check(not roam.tumbling() and not roam.fx.ragdolled(1), "back up afterwards")
	_check((roam.avatars[1] as Node3D).get_node_or_null("Model") != null, "model restored")

	cars[0].erase("dmg")
	await _step()
	_check(_damage(1) == 0.0, "server repair restores the car")
	print("FAILS: %d" % fails)
	quit(1 if fails else 0)
