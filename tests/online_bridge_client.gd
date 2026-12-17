extends SceneTree
# Local server only. args: ws url, role (Walker|Watcher). The Walker sprints east over the Veterans-style bridge
# (z=0) to Benton Drive, north along it, then west over the north bridge (z=-60). The Watcher is a second client
# that tracks the Walker's avatar. Both fail if an avatar is ever in the river (TownLayout.in_water).
# Prints "RESULT <role> ..." lines that tests/run_bridge_online.sh compares. Not used by story mode.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var role: String = args[1]
	var layout = load("res://scripts/core/town_layout.gd")
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	lobby.DEFAULT_ENDPOINT = args[0]
	lobby._nickname.text = "Bridge" + role
	lobby._join()
	var deadline := Time.get_ticks_msec() + 150000
	var other := 0
	var phase := -1
	var water := 0
	var max_x := -999.0
	var min_z := 999.0
	var last := Vector3.ZERO
	var still_since := 0
	var seen := false
	var gone := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if lobby._error.text != "":
			print("Lobby: ", lobby._error.text)
			break
		if not lobby._my_id or lobby.session.roam == null:
			continue
		var roam = lobby.session.roam
		for id in roam.avatars:
			if id != lobby._my_id:
				other = id
		var me: Vector3 = roam.avatars[lobby._my_id].position
		if role == "Walker":
			if other == 0:
				continue   # wait until the watcher is in so it sees the whole walk
			Input.action_press("sprint")
			if layout.in_water(me):
				water += 1
			max_x = maxf(max_x, me.x)
			min_z = minf(min_z, me.z)
			match phase:
				-1:   # sidestep north off the road centre line: parked car at (14,-2) and lamp posts at z=-6 leave a lane at z=-5.1
					Input.action_press("move_forward")
					if me.z <= -5.1:
						Input.action_release("move_forward")
						phase = 0
				0:
					Input.action_press("move_right")
					if me.x >= 186.0:
						Input.action_release("move_right")
						phase = 1
				1:
					Input.action_press("move_forward")
					if me.z <= -60.0:
						Input.action_release("move_forward")
						phase = 2
				2:
					Input.action_press("move_left")
					if me.x <= 100.0:
						Input.action_release("move_left")
						Input.action_release("sprint")
						phase = 3
						still_since = Time.get_ticks_msec()
				3:
					if Time.get_ticks_msec() - still_since > 4500:
						break
		else:
			if other != 0 and roam.avatars.has(other):
				seen = true
				var p: Vector3 = roam.avatars[other].position
				if layout.in_water(p):
					water += 1
				max_x = maxf(max_x, p.x)
				min_z = minf(min_z, p.z)
				last = p
			elif seen:
				gone = true
				break
	for a in ["move_right", "move_forward", "move_left", "sprint"]:
		Input.action_release(a)
	if role == "Walker":
		last = lobby.session.roam.avatars[lobby._my_id].position if lobby.session.roam != null else last
	print("RESULT ", role, " x=", snappedf(last.x, 0.01), " z=", snappedf(last.z, 0.01), " max_x=", snappedf(max_x, 0.1),
		" min_z=", snappedf(min_z, 0.1), " water_frames=", water, " seen=", seen, " other_gone=", gone, " phase=", phase)
	lobby._leave()
	await process_frame
	var ok: bool = water == 0 and max_x > 180.0 and min_z < -55.0 and (phase == 3 if role == "Walker" else gone)
	print("RESULT ", role, " ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
