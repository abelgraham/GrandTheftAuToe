extends SceneTree
# Two independent processes exercise the actual lobby, network and avatar paths.
var observed_chat := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	lobby.DEFAULT_ENDPOINT = args[0]
	lobby._nickname.text = args[1]
	lobby.session.chat_received.connect(func(_id, _who, text, _local): observed_chat = text == "Snow day")
	lobby._join()
	var deadline := Time.get_ticks_msec() + 20000
	var other := 0
	var start := Vector3.ZERO
	var seen := false
	var moved := false
	var sent := false
	var finish := 0
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if lobby._error.text != "":
			print("Lobby: ", lobby._error.text)
			break
		if not lobby._my_id:
			continue
		var roam = lobby.session.roam
		if not seen:
			if roam.avatars.size() != 2:
				continue
			for id in roam.avatars:
				if id != lobby._my_id:
					other = id
			await create_timer(0.4).timeout
			start = roam.avatars[other].position
			seen = true
			Input.action_press("move_right")
			finish = Time.get_ticks_msec()+2300
		elif roam.avatars.has(other):
			if not sent:
				lobby.session.send_chat("Snow day", false)
				sent = true
			if start.distance_to(roam.avatars[other].position) > 1.0:
				moved = true
			if Time.get_ticks_msec() > finish and args[1] == "FirstGuest":
				break
		elif args[1] == "OtherGuest":
			break
	Input.action_release("move_right")
	var cleaned: bool = args[1] == "FirstGuest" or (lobby.session.roam != null and not lobby.session.roam.avatars.has(other))
	lobby._leave()
	await process_frame
	var ok: bool = seen and moved and cleaned and observed_chat and lobby.session.roam == null
	print(args[1], " joined=", seen, " remote_movement=", moved, " cleanup=", cleaned, " chat=", observed_chat)
	quit(0 if ok else 1)
