extends Control
## Online UI owns no story actors, progression or save state.
const UI := preload("res://scripts/online/ui_theme.gd")
var DEFAULT_ENDPOINT := "wss://ergot.xyz/game" if OS.has_feature("web") else "wss://ergot.xyz:9443/"

var session
var _form: Control
var _fields: VBoxContainer
var _mode: OptionButton
var _instructions: Label
var _nickname: LineEdit
var _server: LineEdit          # beta only: the private server to join
var _credential: LineEdit
var _error: Label
var _join_button: Button
var _pending: VBoxContainer
var _phase: Label
var _phase_text := ""
var _connecting := false
var _my_id := 0
var _hud
var district_hud: Control
var _avatar_menu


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
	if is_beta():   # newer protocol and map: beta never joins the public server
		_server = _field("Private server address", 200)
		_server.text = PRIVATE_DEFAULT
		_mode.hide()
	_credential = _field("One-time code from game-login", 128)
	_credential.secret = true
	_credential.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	_join_button = UI.button(_fields, "Join free roam", _join, true)
	UI.button(_fields, "Avatar", _open_avatar)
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
	UI.finish(_form)
	_change_mode(0)
	_hud = load("res://scripts/online/ui_hud.gd").new()
	UI.fill(_hud, layer)
	district_hud = load("res://scripts/online/district_hud.gd").new()
	_hud.add_child(district_hud)
	_hud.move_child(district_hud, 0)
	_hud.hide()
	_hud.leave_requested.connect(_leave)
	_hud.chat_submitted.connect(_send)
	_hud.controls_changed.connect(_controls)
	_hud.avatar_requested.connect(_open_avatar)
	_hud.admin_action.connect(func(a: String, f: Dictionary) -> void: session.send_admin(a, f))
	session = load("res://scripts/online/session.gd").new()
	add_child(session)
	session.status_changed.connect(_status)
	session.joined.connect(_joined)
	session.snapshot.connect(_snapshot)
	session.chat_received.connect(_hud.receive)
	session.admin_info.connect(_hud.admin_info)
	session.health_changed.connect(_hud.set_health)
	session.combat_event.connect(_hud.combat)
	session.disconnected.connect(_disconnected)
	_avatar_menu = load("res://scripts/online/avatar_menu.gd").new()
	UI.fill(_avatar_menu, layer)
	_avatar_menu.z_index = 20
	_avatar_menu.saved.connect(_avatar_saved)
	_avatar_menu.cancelled.connect(_avatar_closed)
	session.look_result.connect(_look_result)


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
		_instructions.text = "Run game-login over SSH on ergot.xyz and paste the single-use code. Never enter your Unix password."
		_credential.grab_focus()
	elif is_beta():
		_instructions.text = "Beta multiplayer is private: host your own server (release page), or enter a friend's wss:// address. Pick a 3–16 letter nickname."
		_nickname.grab_focus()
	else:
		_instructions.text = "3–16 letters, numbers or underscores. Start with a letter. Guest progress lasts one session."
		_nickname.grab_focus()


const PRIVATE_DEFAULT := "ws://127.0.0.1:9443/"   # what host-private starts


## Beta builds are exported with " Beta" on the project name (tools/publish-web).
static func is_beta() -> bool:
	return str(ProjectSettings.get_setting("application/config/name")).ends_with(" Beta")


func _join() -> void:
	if _connecting or _my_id:
		return
	var url: String = _server.text.strip_edges() if _server != null else DEFAULT_ENDPOINT
	var guest := _nickname.text.strip_edges() if _mode.selected == 0 else ""
	var token := _credential.text.strip_edges()
	_credential.clear()
	if _mode.selected == 1:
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
	district_hud.set("view", session.roam)
	_hud.set_admin(session.is_admin)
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
	_join_button.text = "Retry" if not reason.is_empty() else "Join free roam"
	if _mode.selected == 1:
		_credential.clear()
		_credential.grab_focus()
	else:
		_nickname.grab_focus()


func _open_avatar() -> void:
	if _connecting or _avatar_menu.visible:
		return
	var current: Dictionary = session.my_look if _my_id else AvatarLook.load_saved()
	if _my_id:
		_controls(false)
	_avatar_menu.open(current)
	_avatar_menu.set_status("Others see this look." if _my_id else "Saved on this device and used when you join.")


func _avatar_saved(look: Dictionary) -> void:
	session.set_look(look)
	if _my_id:
		_hud.notice("Avatar saved")
	_avatar_closed()


func _avatar_closed() -> void:
	if _my_id:
		_controls(true)
	elif _mode.selected == 0:
		_nickname.grab_focus()


func _look_result(ok: bool, _look: Dictionary) -> void:
	if _my_id and not ok:
		_hud.notice("The server did not accept that look.")


func _leave() -> void:
	session.leave()
	_disconnected("")


func _title() -> void:
	_credential.clear()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if _avatar_menu != null and _avatar_menu.visible:
		return
	if _my_id or not event.is_action_pressed("ui_cancel"):
		return
	if _connecting:
		_leave()
	else:
		_title()
