extends SceneTree
## Test real server movement and both E interactions, without touching a story save.
func _initialize() -> void:
	_run.call_deferred()


const ROUTE := [Vector2(-29.5, -7), Vector2(0, -7), Vector2(116, -7), Vector2(116, -4.5), Vector2(158, -4.5), Vector2(170, -4.5), Vector2(170, -19), Vector2(168.5, -23)]
var wp := 0


## Press movement keys toward the current waypoint; true once the last one is reached.
func _walk(pos: Vector3, route: Array) -> bool:
	for a in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(a)
	while wp < route.size() and Vector2(pos.x, pos.z).distance_to(route[wp]) < .7:
		wp += 1
	if wp >= route.size():
		return true
	var d: Vector2 = route[wp] - Vector2(pos.x, pos.z)
	if d.x > .25:
		Input.action_press("move_right")
	elif d.x < -.25:
		Input.action_press("move_left")
	if d.y > .25:
		Input.action_press("move_back")
	elif d.y < -.25:
		Input.action_press("move_forward")
	return false


func _interact(view: Node) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	view._unhandled_input(event)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].begins_with("ws://127.0.0.1:"):
		quit(2)
		return
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	lobby.DEFAULT_ENDPOINT = args[0]
	lobby._nickname.text = "ParcelRunner"
	lobby._join()
	var stage := 0
	var end := Time.get_ticks_msec() + 150000
	var pos := Vector3.ZERO
	var paid_at := 0
	wp = 0
	while Time.get_ticks_msec() < end:
		await process_frame
		var r = lobby.session.roam
		if not r or not r.district or r.district.local.is_empty():
			continue
		var city = r.district
		pos = r.avatars[lobby._my_id].position
		Input.action_press("sprint")
		# Waypoints are planned on the server's own footprints (server/map.json): north of the parked car at
		# (-3,-3), east on z -7, down to z -4.5 to pass the bridge gap in the x=119.6 wall and z -6 rail, then
		# around the park posts to The Clearing. Only held keys move the avatar; the server alone validates the delivery.
		match stage:
			0:
				if _walk(pos, [Vector2(0, 0), Vector2(0, -7), Vector2(-29.5, -7), Vector2(-29.5, -6.6)]):
					await create_timer(.45).timeout
					_interact(r)
					stage = 1
			1:
				if city.destination == 1:
					wp = 0
					stage = 2
			2:
				if _walk(pos, ROUTE):
					await create_timer(.45).timeout
					_interact(r)
					stage = 3
			3:
				if city.destination < 0 and int(city.local.cash) == 40:
					print("PASS courier WHMH to The Clearing paid $40 at ", pos)
					paid_at = Time.get_ticks_msec()
					stage = 4
			4:
				# 20 s payout cooldown, then start the return delivery at The Clearing
				if Time.get_ticks_msec() - paid_at > 21000:
					_interact(r)
					stage = 5
			5:
				if city.destination == 0:
					wp = 0
					stage = 6
			6:
				var back := ROUTE.duplicate()
				back.reverse()
				back.append(Vector2(-29.5, -6.6))
				if _walk(pos, back):
					await create_timer(.45).timeout
					_interact(r)
					stage = 7
			7:
				if city.destination < 0 and int(city.local.cash) == 80:
					print("PASS courier The Clearing to WHMH paid $40 (total 80) at ", pos)
					lobby._leave()
					quit()
					return
	print("FAIL courier stage ", stage, " at ", pos)
	quit(1)

