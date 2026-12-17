extends SceneTree
# Joins a LOCAL server (args: ws url, nickname, seconds-to-stay) and records authoritative health events.
# A scripted peer punches this client; passes when the HUD shows reduced HP. Not used by story mode.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	lobby.DEFAULT_ENDPOINT = args[0]
	lobby._nickname.text = args[1]
	var seen := []
	var events := []
	lobby.session.health_changed.connect(func(hp, mx, inv): seen.append(hp))
	lobby.session.combat_event.connect(func(kind, d): events.append(kind))
	lobby._join()
	var end := Time.get_ticks_msec() + int(float(args[2]) * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
	if args.size() > 3:  # optional: save the rendered viewport (needs a non-headless run)
		root.get_texture().get_image().save_png(args[3])
	var label: String = lobby._hud._health_label.text
	print("health_seen=", seen, " events=", events, " label=", label)
	lobby._leave()
	await process_frame
	var ok: bool = seen.size() >= 2 and seen[0] == 100 and seen.min() < 100 and events.has("hit") and label.begins_with("HP ")
	print("RESULT ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
