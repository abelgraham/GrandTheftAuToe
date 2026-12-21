extends SceneTree
## One online client of a two-process avatar check (see tests/run_avatar_online.sh).
## args: endpoint nickname look_json other_look_json
## Picks its look before joining (stored locally, sent after the welcome) and waits until the other
## client's avatar shows the other look.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var mine: Dictionary = AvatarLook.clean(JSON.parse_string(args[2]))
	var theirs: Dictionary = AvatarLook.clean(JSON.parse_string(args[3]))
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	lobby.DEFAULT_ENDPOINT = args[0]
	lobby._nickname.text = args[1]
	lobby.session.set_look(mine)  # before joining: remembered, sent once the welcome arrives
	lobby._join()
	var deadline := Time.get_ticks_msec() + 25000
	var other_ok := false
	var own_ok := false
	var seen := {"acked": false}  # lambdas capture plain variables by value
	lobby.session.look_result.connect(func(ok: bool, _l: Dictionary) -> void: seen["acked"] = ok)
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if lobby._error.text != "":
			print("Lobby: ", lobby._error.text)
			break
		var roam = lobby.session.roam
		if roam == null:
			continue
		for id in roam.avatars:
			var model: Node = (roam.avatars[id] as Node).get_node_or_null("Model")
			if model == null:
				continue
			var key: String = str(model.get_meta("avatar_key", ""))
			if id == lobby._my_id:
				own_ok = key == AvatarLook.key(mine)
			elif key == AvatarLook.key(theirs):
				other_ok = true
		if other_ok and own_ok and seen["acked"]:
			await create_timer(5.0).timeout  # linger: the other client may still be building its world and bodies
			break
	var same_server: bool = lobby.session.server_look == mine
	var acked: bool = seen["acked"]
	lobby._leave()
	await process_frame
	print(args[1], " own_shown=", own_ok, " other_shown=", other_ok, " server_confirmed=", acked and same_server)
	quit(0 if (own_ok and other_ok and acked and same_server) else 1)
