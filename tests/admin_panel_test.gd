extends SceneTree
## UI-level check of the admin panel: hidden for normal players, F9 opens it for an admin,
## rows/actions are emitted, Esc closes and restores controls.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s tests/admin_panel_test.gd
var fails := 0
var actions: Array = []
var controls: Array = []


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hud = load("res://scripts/online/ui_hud.gd").new()
	var holder := Control.new()
	root.add_child(holder)
	holder.add_child(hud)
	hud.admin_action.connect(func(a: String, f: Dictionary) -> void: actions.append([a, f]))
	hud.controls_changed.connect(func(v: bool) -> void: controls.append(v))
	hud.start(1)
	hud.update_players([{"id": 1, "name": "ag", "guest": false, "admin": true}, {"id": 2, "name": "Pal_One", "guest": true}])
	await process_frame
	var panel: PanelContainer = hud._admin_panel
	_key(KEY_F9)
	await process_frame
	check(not panel.visible, "F9 does nothing for a non-admin")
	hud.set_admin(true)
	_key(KEY_F9)
	await process_frame
	await process_frame
	check(panel.visible and hud._admin_open, "F9 opens the panel for an admin")
	check(controls.back() == false, "game controls are released while the panel is open")
	check(actions.any(func(a): return a[0] == "info"), "panel asks the server for info")
	hud.admin_info({"players": 2, "limit": 16, "tick": 30, "uptime": 75, "cars_in_use": 0, "muted": []})
	await process_frame
	var buttons: Array = panel.find_children("*", "Button", true, false).filter(func(b): return b.text in ["Mute", "Kick"])
	check(buttons.size() == 2, "only the other (guest) player gets Mute and Kick (%d buttons)" % buttons.size())
	for b in buttons:
		b.pressed.emit()
	check(actions.any(func(a): return a[0] == "mute" and a[1]["id"] == 2), "Mute sends the target id")
	check(actions.any(func(a): return a[0] == "kick" and a[1]["id"] == 2), "Kick sends the target id")
	var perk_buttons: Array = panel.find_children("*", "Button", true, false).filter(func(b): return "Turbo" in b.text)
	check(perk_buttons.size() == 2, "every player row has cheat toggles (%d Turbo buttons)" % perk_buttons.size())
	perk_buttons[1].pressed.emit()
	check(actions.any(func(a): return a[0] == "cheat" and a[1] == {"id": 2, "name": "turbo", "on": true}), "granting a cheat sends id, name and on")
	hud.update_players([{"id": 1, "name": "ag", "guest": false, "admin": true}, {"id": 2, "name": "Pal_One", "guest": true, "cheats": ["turbo"]}])
	await process_frame
	await process_frame
	var granted: Array = panel.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("✔"))
	check(granted.size() == 1, "granted cheat shows as ticked (%d)" % granted.size())
	granted[0].pressed.emit()
	check(actions.any(func(a): return a[0] == "cheat" and a[1] == {"id": 2, "name": "turbo", "on": false}), "ticked cheat toggles off")
	var edit: LineEdit = panel.find_children("*", "LineEdit", true, false)[0]
	edit.text = "Server restart soon"
	edit.text_submitted.emit(edit.text)
	check(actions.any(func(a): return a[0] == "announce" and a[1]["text"] == "Server restart soon"), "announce sends text")
	hud.admin_info({"players": 2, "limit": 16, "tick": 30, "uptime": 75, "cars_in_use": 0, "muted": [2]})
	await process_frame
	var unm: Array = panel.find_children("*", "Button", true, false).filter(func(b): return b.text == "Unmute")
	check(unm.size() == 1, "muted players show Unmute")
	_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	check(not panel.visible and not hud._admin_open and controls.back() == true, "Esc closes the panel and returns controls")
	hud.stop()
	check(not hud._is_admin, "leaving the game clears admin UI state")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
