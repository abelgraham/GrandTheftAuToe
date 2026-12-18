extends SceneTree
## Local server only. One client walks from the spawn to Rockville (west along Hwy 23, over the jog, Main Street,
## Cross Street) and into Stoney's through the door, with held movement keys only. The server owns the position:
## the avatar must pass x < -432 (Cross Street), end inside the bar with no wall teleport, and Stoney's must exist (once) in the online world.
## Waypoints were planned with the server's own footprints (Patrol.route / seg_clear on server/map.json).
func _initialize() -> void:
	_run.call_deferred()


const ROUTE := [Vector2(0, 0), Vector2(0, -7), Vector2(-7, -7), Vector2(-22, -7), Vector2(-30, -6.5), Vector2(-37, 7), Vector2(-53, 7), Vector2(-67, 7), Vector2(-85, 7), Vector2(-100, 7), Vector2(-114, 7), Vector2(-128, 7), Vector2(-142, 7), Vector2(-156, 7), Vector2(-170, 7), Vector2(-184, 7), Vector2(-198, 7), Vector2(-212, 7), Vector2(-226, 7), Vector2(-240, 7), Vector2(-254, 7), Vector2(-254, -7), Vector2(-268, -7), Vector2(-282, -7), Vector2(-296, -7), Vector2(-296, 7), Vector2(-310, 7), Vector2(-320, 17), Vector2(-334, 17), Vector2(-348, 17), Vector2(-362, 17), Vector2(-376, 17), Vector2(-390, 17), Vector2(-404, 17), Vector2(-418, 17), Vector2(-433, 12), Vector2(-433, 0), Vector2(-424, 6)]
var wp := 0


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


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].begins_with("ws://127.0.0.1:"):
		quit(2)
		return
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	lobby.DEFAULT_ENDPOINT = args[0]
	lobby._nickname.text = "RockvilleWalker"
	lobby._join()
	var end := Time.get_ticks_msec() + 160000
	var stage := 0
	var pos := Vector3.ZERO
	var inside := false
	var stoneys := 0
	var min_x := 0.0
	var jumps := 0
	var prev := Vector3.ZERO
	while Time.get_ticks_msec() < end:
		await process_frame
		var r = lobby.session.roam
		if not r or not r.district or r.district.local.is_empty():
			continue
		pos = r.avatars[lobby._my_id].position
		if prev != Vector3.ZERO and prev.distance_to(pos) > 25.0:
			jumps += 1   # a server correction or wall teleport
			print("JUMP ", prev, " -> ", pos, " stage ", stage, " wp ", wp)
		prev = pos
		min_x = minf(min_x, pos.x)
		Input.action_press("sprint")
		if stage == 0:
			if _walk(pos, ROUTE):
				stage = 1
		elif stage == 1:
			Input.action_press("move_right")   # the door faces west: walk east into the room
			await create_timer(1.6).timeout
			Input.action_release("move_right")
			Input.action_release("sprint")
			await create_timer(0.6).timeout
			pos = r.avatars[lobby._my_id].position
			var bar = r.world.get_extra("stoneys")
			stoneys = r.world.find_children("Building_stoneys", "", true, false).size()
			inside = bar != null and bar.contains(pos)
			break
	for a in ["move_left", "move_right", "move_forward", "move_back", "sprint"]:
		Input.action_release(a)
	print("RESULT RockvilleWalker x=%.1f z=%.1f min_x=%.1f inside=%s stoneys_nodes=%d jumps=%d" % [pos.x, pos.z, min_x, inside, stoneys, jumps])
	var ok := min_x < -432.0 and pos.x > -419.0 and inside and stoneys == 1 and jumps == 0
	print("ROCKVILLE_ONLINE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
