extends Control
const PointerLock := preload("res://scripts/ui/web_pointer_lock.gd")
## In-game overlay: player list, chat log, toasts and pause panel.

const UI := preload("res://scripts/online/ui_theme.gd")

signal leave_requested
signal chat_submitted(text: String, nearby: bool)
signal controls_changed(enabled: bool)
signal avatar_requested
signal admin_action(action: String, fields: Dictionary)

const MAX_LINES := 8
const LINE_LIFE := 8.0
const FADE_TIME := 1.5
const TOAST_LIFE := 3.5

var _my_id := -1
var _muted := {}
var _roster_key := ""
var _chat_open := false
var _paused := false
var _is_admin := false
var _admin_open := false
var _admin_panel: PanelContainer
var _players: Array = []
var _nearby := true
var _lines: Array = []  # [Label, birth_msec]

var _list_panel: PanelContainer
var _list_box: VBoxContainer
var _log_box: VBoxContainer
var _chat_row: HBoxContainer
var _chat_input: LineEdit
var _scope_button: Button
var _toast: Label
var _toast_until := 0
var _pause_panel: PanelContainer
var _health_label: Label  # server-authoritative hp, bottom right
var _radio_label: Label  # dash readout, shown only while a car radio exists


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var keeper: Node = load("res://scripts/ui/input_keeper.gd").new()
	keeper.live = func() -> bool: return is_processing() and visible and not _paused and not _chat_open and not _admin_open
	add_child(keeper)
	_build()
	if OS.has_feature("web"):
		var lock_watch = PointerLock.new()
		lock_watch.released.connect(_on_browser_release)
		add_child(lock_watch)
	set_process(false)


func _build() -> void:
	_radio_label = UI.label(self, "", 15, UI.GOLD)
	_radio_label.visible = false
	_radio_label.anchor_top = 1.0
	_radio_label.anchor_bottom = 1.0
	_radio_label.offset_left = 16
	_radio_label.offset_top = -34
	_radio_label.offset_bottom = -8
	_health_label = UI.label(self, "", 18, UI.GOLD)
	_health_label.anchor_left = 1.0
	_health_label.anchor_right = 1.0
	_health_label.anchor_top = 1.0
	_health_label.anchor_bottom = 1.0
	_health_label.offset_left = -220
	_health_label.offset_right = -16
	_health_label.offset_top = -40
	_health_label.offset_bottom = -12
	_health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_list_panel = PanelContainer.new()
	_list_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list_panel.add_theme_stylebox_override("panel", UI.style(Color(UI.INK, 0.72), 10))
	add_child(_list_panel)
	_list_panel.anchor_left = 1.0
	_list_panel.anchor_right = 1.0
	_list_panel.offset_left = -300
	_list_panel.offset_right = -16
	_list_panel.offset_top = 16
	_list_panel.grow_vertical = Control.GROW_DIRECTION_END
	_list_box = VBoxContainer.new()
	_list_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list_box.add_theme_constant_override("separation", 4)
	_list_panel.add_child(_list_box)

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 6)
	add_child(left)
	left.anchor_top = 1.0
	left.anchor_bottom = 1.0
	left.offset_left = 16
	left.offset_right = 556
	left.offset_bottom = -16
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log_box = VBoxContainer.new()
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_box.add_theme_constant_override("separation", 2)
	left.add_child(_log_box)

	_chat_row = HBoxContainer.new()
	_chat_row.add_theme_constant_override("separation", 6)
	_chat_row.visible = false
	left.add_child(_chat_row)
	_scope_button = Button.new()
	_scope_button.custom_minimum_size = Vector2(90, 34)
	_scope_button.focus_mode = Control.FOCUS_NONE
	_scope_button.pressed.connect(_toggle_scope)
	_chat_row.add_child(_scope_button)
	_chat_input = LineEdit.new()
	_chat_input.max_length = 160
	_chat_input.placeholder_text = "Say something..."
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.custom_minimum_size.y = 34
	_chat_input.text_submitted.connect(_submit)
	_chat_input.gui_input.connect(_input_key)
	_chat_row.add_child(_chat_input)
	_refresh_scope()

	_toast = UI.label(self, "", 18, UI.GOLD)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.offset_left = -300
	_toast.offset_right = 300
	_toast.offset_top = 24
	_toast.visible = false

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.fill(center, self)
	_pause_panel = PanelContainer.new()
	_pause_panel.add_theme_stylebox_override("panel", UI.style(UI.INK, 20))
	_pause_panel.custom_minimum_size.x = 300
	_pause_panel.visible = false
	center.add_child(_pause_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_pause_panel.add_child(box)
	var title := UI.label(box, "Paused", 22, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.button(box, "Resume", _resume, true)
	UI.button(box, "Avatar  (F8)", func() -> void:
		_resume()
		avatar_requested.emit())
	UI.button(box, "Leave game", func() -> void: leave_requested.emit())
	_admin_panel = load("res://scripts/online/admin_panel.gd").new()
	_admin_panel.visible = false
	_admin_panel.action.connect(func(a: String, f: Dictionary) -> void: admin_action.emit(a, f))
	_admin_panel.visibility_changed.connect(func() -> void:
		if _admin_open and not _admin_panel.visible:
			_close_admin())
	center.add_child(_admin_panel)


func start(my_id: int) -> void:
	_my_id = my_id
	_roster_key = ""
	_close_all(false)
	show()
	set_process(true)


func stop() -> void:
	set_process(false)
	_close_all(false)
	_is_admin = false
	_players = []
	_clear_chat()
	_clear(_list_box)
	_roster_key = ""
	_toast.visible = false
	_muted.clear()
	hide()


func set_admin(value: bool) -> void:
	_is_admin = value
	if value:
		notice("You are an admin. Press F9 for the admin panel.")


func admin_info(data: Dictionary) -> void:
	if _admin_open:
		_admin_panel.set_info(data)


func _open_admin() -> void:
	_admin_open = true
	_admin_panel.open(_players, _my_id)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	controls_changed.emit(false)


func _close_admin() -> void:
	if not _admin_open:
		return
	_admin_open = false
	_admin_panel.hide()
	controls_changed.emit(true)


func update_players(players: Array) -> void:
	var key := ""
	for p in players:
		key += "%s|%s|%s|%s|%s;" % [p.get("id", 0), p.get("name", ""), p.get("guest", false), p.get("admin", false), p.get("cheats", [])]
	if key == _roster_key:
		return
	_roster_key = key
	_players = players
	if _admin_open:
		_admin_panel.set_players(players)
	_clear(_list_box)
	UI.label(_list_box, "Players (%d)" % players.size(), 15, UI.GOLD)
	for p in players:
		_add_row(p)


func receive(id: int, sender: String, text: String, nearby: bool) -> void:
	if _muted.has(id):
		return
	var line := ("[near] " if nearby else "") + "%s: %s" % [sender, text]
	var field := UI.label(_log_box, line, 15, UI.FROST if nearby else Color.WHITE)
	field.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	field.custom_minimum_size.x = 520
	field.add_theme_color_override("font_outline_color", UI.INK)
	field.add_theme_constant_override("outline_size", 4)
	_lines.append([field, Time.get_ticks_msec()])
	while _lines.size() > MAX_LINES:
		_lines.pop_front()[0].queue_free()


func set_health(hp: int, max_hp: int, invuln: bool) -> void:
	_health_label.text = "HP %d/%d%s" % [hp, max_hp, "  (protected)" if invuln else ""]
	_health_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25) if hp * 4 <= max_hp else UI.GOLD)


## Short toast for combat events that involve the local player.
func combat(kind: String, data: Dictionary) -> void:
	var me := int(data.get("id", 0)) == _my_id
	if kind == "hit" and me:
		notice("-%d HP" % clampi(int(data.get("dmg", 0)), 0, 999))
	elif kind == "down" and me:
		notice("You are down. Respawning...")
	elif kind == "arrest" and me:
		notice("Busted    •    $%d fine" % maxi(0, int(data.get("fine", 0))))
	elif kind == "respawn" and me:
		notice("Back on your feet")


func notice(message: String) -> void:
	_toast.text = message
	_toast.visible = true
	_toast_until = Time.get_ticks_msec() + int(TOAST_LIFE * 1000)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	for entry in _lines:
		var age := (now - int(entry[1])) / 1000.0
		var alpha := 1.0
		if not _chat_open:
			alpha = clampf((LINE_LIFE + FADE_TIME - age) / FADE_TIME, 0.0, 1.0)
		(entry[0] as Label).modulate.a = alpha
	_refresh_radio()
	if _toast.visible and now > _toast_until:
		_toast.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_ESCAPE and OS.has_feature("web") and PointerLock.just_released():
		get_viewport().set_input_as_handled()
		return
	if _chat_open:
		return
	if _admin_open:
		if key == KEY_ESCAPE or key == KEY_F9:
			_close_admin()
			get_viewport().set_input_as_handled()
		return
	if key == KEY_F8 and not _paused:
		avatar_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_F9 and _is_admin and not _paused:
		_open_admin()
		get_viewport().set_input_as_handled()
		return
	if _paused:
		if key == KEY_ESCAPE:
			_resume()
			get_viewport().set_input_as_handled()
		return
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			_open_chat()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			_open_pause()
			get_viewport().set_input_as_handled()
		KEY_L:   # Tab is the weapon wheel
			_list_panel.visible = not _list_panel.visible
			get_viewport().set_input_as_handled()


func _input_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close_chat()
		_chat_input.accept_event()


func _open_chat() -> void:
	_chat_open = true
	_chat_row.visible = true
	_chat_input.text = ""
	_chat_input.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	controls_changed.emit(false)


func _close_chat() -> void:
	if not _chat_open:
		return
	_chat_open = false
	_chat_row.visible = false
	_chat_input.release_focus()
	controls_changed.emit(true)


func _submit(text: String) -> void:
	var clean := text.strip_edges()
	if not clean.is_empty():
		chat_submitted.emit(clean, _nearby)
	_close_chat()


func _toggle_scope() -> void:
	_nearby = not _nearby
	_refresh_scope()
	_chat_input.grab_focus()


func _refresh_scope() -> void:
	_scope_button.text = "Nearby" if _nearby else "Global"


func _on_browser_release() -> void:
	if is_processing() and visible and not _paused and not _chat_open and not _admin_open:
		notice("Click to look around again")   # keep playing; Esc again opens the menu


func _open_pause() -> void:
	_paused = true
	_pause_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	controls_changed.emit(false)


func _resume() -> void:
	if not _paused:
		return
	_paused = false
	_pause_panel.visible = false
	controls_changed.emit(true)


func _close_all(emit_change: bool) -> void:
	_chat_open = false
	_admin_open = false
	_admin_panel.hide()
	_paused = false
	_chat_row.visible = false
	_pause_panel.visible = false
	if _chat_input.has_focus():
		_chat_input.release_focus()
	if emit_change:
		controls_changed.emit(true)


func _add_row(p: Dictionary) -> void:
	var id := int(p.get("id", 0))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	_list_box.add_child(row)
	var kind := "(guest)" if p.get("guest", false) else ("(admin)" if p.get("admin", false) else "(member)")
	var text := "%s %s" % [p.get("name", "?"), kind]
	var field := UI.label(row, text, 14, UI.GOLD if id == _my_id else Color.WHITE)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.clip_text = true
	field.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if id == _my_id:
		UI.label(row, "you", 13, UI.FROST)
		return
	var mute := Button.new()
	mute.toggle_mode = true
	mute.button_pressed = _muted.has(id)
	mute.text = "Unmute" if mute.button_pressed else "Mute"
	mute.focus_mode = Control.FOCUS_NONE
	mute.custom_minimum_size = Vector2(64, 24)
	mute.add_theme_font_size_override("font_size", 12)
	mute.toggled.connect(func(on: bool) -> void:
		if on:
			_muted[id] = true
		else:
			_muted.erase(id)
		mute.text = "Unmute" if on else "Mute")
	row.add_child(mute)


func _clear_chat() -> void:
	for entry in _lines:
		(entry[0] as Label).queue_free()
	_lines.clear()


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _refresh_radio() -> void:
	var nodes := get_tree().get_nodes_in_group("radio")
	if nodes.is_empty():
		_radio_label.visible = false
		return
	var r := nodes[0] as RadioPlayer
	_radio_label.visible = true
	_radio_label.text = "%s  %.1f MHz  %s   [T on/off  , . tune  - = vol]" % [
		GameConfig.STATION_BRAND, r.frequency, r.status_text() if r.enabled else "Off"]
