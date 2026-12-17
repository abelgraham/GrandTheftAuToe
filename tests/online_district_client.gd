extends SceneTree
## Two local guest processes. Use the loopback server from tests/run_bridge_online.sh.
var got_hit := false
var seen_officers := false
var saw_weapon := false
var fired := false
var heat := 0
var ammo := -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or not args[0].begins_with("ws://127.0.0.1:"):
		quit(2)
		return
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	var shooter := args[1] == "Walker"
	lobby.DEFAULT_ENDPOINT = args[0]
	lobby._nickname.text = "Cork" + args[1]
	lobby.session.combat_event.connect(func(kind, data):
		if kind == "hit" and data.get("src") == "cork" and int(data.get("hp", 0)) == 88:
			got_hit = true)
	lobby._join()
	var end := Time.get_ticks_msec() + 35000
	var equip_sent := false
	while Time.get_ticks_msec() < end:
		await process_frame
		var roam = lobby.session.roam
		if not roam or not roam.district or not lobby._my_id:
			continue
		var city = roam.district
		if city.local.is_empty():
			continue
		seen_officers = seen_officers or city.officers.size() >= 4
		heat = maxi(heat, int(city.local.heat))
		ammo = int(city.local.ammo)
		for id in roam.avatars:
			if city.armed.get(id, false):
				var m = roam.avatars[id].get_node_or_null("Model")
				if m and m.get_meta("parts").elbowR.has_node("OnlineCork"):
					saw_weapon = true
			if id == lobby._my_id or not shooter:
				continue
			if not equip_sent:
				var key := InputEventKey.new()
				key.keycode = KEY_2
				key.pressed = true
				roam._unhandled_input(key)
				equip_sent = true
			elif saw_weapon and not fired:
				var a: Vector3 = roam.avatars[lobby._my_id].position
				var b: Vector3 = roam.avatars[id].position
				if a.distance_to(b) < .6 or a.distance_to(b) > 17:
					continue
				roam.cam_rig.yaw = atan2(a.x - b.x, a.z - b.z)
				var click := InputEventAction.new()
				click.action = "attack"
				click.pressed = true
				roam._unhandled_input(click)
				fired = true
		if got_hit and seen_officers and saw_weapon and (not shooter or (heat > 0 and ammo == 5)):
			break
	var ok := got_hit and seen_officers and saw_weapon and (not shooter or (heat > 0 and ammo == 5))
	print("RESULT ", args[1], " hit=", got_hit, " officers=", seen_officers, " sidearm=", saw_weapon, " heat=", heat, " ammo=", ammo)
	lobby._leave()
	await process_frame
	quit(0 if ok else 1)

