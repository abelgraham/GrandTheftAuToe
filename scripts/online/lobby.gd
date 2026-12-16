extends Control
## Online UI owns no story actors, progression or save state.
const UI := preload("res://scripts/online/ui_theme.gd")
const DEFAULT_ENDPOINT := "wss://ergot.xyz:9443/"

var session
var _form: Control
var _fields: VBoxContainer
var _mode: OptionButton
var _instructions: Label
var _endpoint: LineEdit
var _nickname: LineEdit
var _credential: LineEdit
var _error: Label
var _join_button: Button
var _pending: VBoxContainer
var _phase: Label
var _phase_text := ""
var _connecting := false
var _my_id := 0
var _hud


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	var layer := CanvasLayer.new()
	add_child(layer)
	_form = Control.new()
	UI.fill(_form, layer)
	UI.backdrop(_form)
	var art := UI.cover(_form)
	art.position = Vector2(28, 30)
	art.size = Vector2(716, 660)
	_fields = _column(60)
	UI.label(_fields, "ST. CLOUD    /    ONLINE", 15, UI.GOLD)
	UI.label(_fields, "Multiplayer", 40)
	UI.label(_fields, "Free roam  •  Separate from your story save", 17, UI.FROST)
	_mode = OptionButton.new()
	_mode.add_item("Guest")
	_mode.add_item("Ergot account")
	_mode.custom_minimum_size.y = 42
	_mode.item_selected.connect(_change_mode)
	_fields.add_child(_mode)
	_instructions = UI.label(_fields, "", 16, UI.FROST)
	_instructions.custom_minimum_size.y = 64
	_instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nickname = _field("Guest nickname", 16)
	_credential = _field("One-time code from game-login", 128)
	_credential.secret = true
	_credential.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	UI.label(_fields, "Server address", 15, UI.FROST)
	_endpoint = _field("wss://ergot.xyz:9443/", 160)
	_endpoint.text = DEFAULT_ENDPOINT
	_join_button = UI.button(_fields, "Join free roam", _join, true)
	UI.button(_fields, "Back to title", _title)
	_error = UI.label(_fields, "", 16, UI.ERROR)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.max_lines_visible = 4
	_pending = _column(258)
	UI.label(_pending, "MULTIPLAYER    /    FREE ROAM", 15, UI.GOLD)
	UI.label(_pending, "Joining St. Cloud", 36)
	_phase = UI.label(_pending, "", 18, UI.FROST)
	_phase.custom_minimum_size.y = 64
	_phase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.button(_pending, "Cancel", _leave)
	_pending.hide()
	_change_mode(0)
	_hud = load("res://scripts/online/ui_hud.gd").new()
	UI.fill(_hud, layer)
	_hud.hide()
	_hud.leave_requested.connect(_leave)
	_hud.chat_submitted.connect(_send)
	_hud.controls_changed.connect(_controls)
	session = load("res://scripts/online/session.gd").new()
	add_child(session)
	session.status_changed.connect(_status)
	session.joined.connect(_joined)
	session.snapshot.connect(_snapshot)
	session.chat_received.connect(_hud.receive)
	session.disconnected.connect(_disconnected)


func _column(y: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.position = Vector2(777, y)
	box.custom_minimum_size.x = 448
	box.add_theme_constant_override("separation", 12)
	_form.add_child(box)
	return box


func _field(hint: String, limit: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = hint
	edit.max_length = limit
	edit.custom_minimum_size.y = 44
	edit.text_submitted.connect(func(_text: String) -> void: _join())
	_fields.add_child(edit)
	return edit


func _change_mode(index: int) -> void:
	_credential.clear()
	_credential.visible = index == 1
	_nickname.visible = index == 0
	_error.text = ""
	if index == 1:
		_endpoint.text = DEFAULT_ENDPOINT
		_instructions.text = "Use the Linux client and SSH tunnel for Ergot login. Run game-login over SSH. Never enter your Unix password."
		if not OS.has_feature("web"):
			_endpoint.text = "wss://127.0.0.1:9443/"
		_credential.grab_focus()
	else:
		_instructions.text = "3–16 letters, numbers or underscores. Guest progress lasts one session. Ergot currently requires an SSH tunnel."
		if _endpoint.text == "wss://127.0.0.1:9443/":
			_endpoint.text = DEFAULT_ENDPOINT
		_nickname.grab_focus()


func _join() -> void:
	if _connecting or _my_id:
		return
	var url := _endpoint.text.strip_edges()
	var guest := _nickname.text.strip_edges() if _mode.selected == 0 else ""
	var token := _credential.text.strip_edges()
	_credential.clear()
	if _mode.selected == 1:
		if not session.account_endpoint(url):
			_error.text = "Use the trusted Ergot server or native SSH tunnel."
			return
		if token.is_empty():
			_error.text = "Enter a fresh code from game-login."
			return
	else:
		token = ""
		if not RegEx.create_from_string("^[A-Za-z][A-Za-z0-9_]{2,15}$").search(guest):
			_error.text = "Check the nickname rules above."
			return
	_connecting = true
	_error.text = ""
	_phase_text = "Connecting"
	_fields.hide()
	_pending.show()
	# Show the cover and cancel action before any network or world setup.
	await get_tree().process_frame
	if _connecting and is_inside_tree():
		session.connect_to(url, guest, token)


func _process(_delta: float) -> void:
	if _connecting:
		_phase.text = _phase_text + ".".repeat(1 + int(Time.get_ticks_msec() / 280) % 3)


func _status(message: String) -> void:
	if _connecting:
		_phase_text = message.strip_edges().trim_suffix("…").trim_suffix(".")
	elif _my_id:
		_hud.notice(message)


func _joined(id: int) -> void:
	if not _connecting:
		return
	_connecting = false
	_my_id = id
	_form.hide()
	_hud.start(id)
	_controls(true)


func _snapshot(data: Dictionary) -> void:
	if _my_id:
		_hud.update_players(data.get("players", []))


func _controls(value: bool) -> void:
	if _my_id:
		session.set_controls_enabled(value)


func _send(text: String, nearby: bool) -> void:
	if _my_id:
		session.send_chat(text, nearby)


func _disconnected(reason: String) -> void:
	_connecting = false
	_my_id = 0
	_hud.stop()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pending.hide()
	_form.show()
	_fields.show()
	_error.text = reason
	if reason != "" and _endpoint.text == DEFAULT_ENDPOINT:
		_error.text += "  For the guest SSH tunnel use ws://127.0.0.1:9444/"
	_join_button.text = "Retry" if not reason.is_empty() else "Join free roam"
	if _mode.selected == 1:
		_credential.clear()
		_credential.grab_focus()
	else:
		_nickname.grab_focus()


func _leave() -> void:
	session.leave()
	_disconnected("")


func _title() -> void:
	_credential.clear()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if _my_id or not event.is_action_pressed("ui_cancel"):
		return
	if _connecting:
		_leave()
	else:
		_title()
