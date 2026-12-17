extends PanelContainer
## Admin panel (F9). Only shown to a verified admin; every action is re-checked by the server,
## so this UI grants nothing by itself. Rows: mute/unmute and kick, plus announce and reset cars.
const UI := preload("res://scripts/online/ui_theme.gd")

signal action(name: String, fields: Dictionary)

var _my_id := -1
var _players: Array = []
var _muted: Array = []
var _cheats := {"sprint": "Super sprint", "jump": "Super jump", "turbo": "Turbo cars"}
var _info: Label
var _rows: VBoxContainer
var _announce: LineEdit
var _poll := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UI.style(UI.INK, 18))
	custom_minimum_size.x = 440
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	UI.label(box, "Admin panel", 22, UI.GOLD)
	_info = UI.label(box, "Loading…", 13, UI.FROST)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	scroll.add_child(_rows)
	var row := HBoxContainer.new()
	box.add_child(row)
	_announce = LineEdit.new()
	_announce.placeholder_text = "Announce to everyone (160 max)"
	_announce.max_length = 160
	_announce.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_announce.text_submitted.connect(func(_t: String) -> void: _send_announce())
	row.add_child(_announce)
	UI.button(row, "Send", _send_announce)
	UI.button(box, "Reset all cars", func() -> void: action.emit("reset_cars", {}))
	UI.button(box, "Close (F9)", func() -> void: hide())


func open(players: Array, my_id: int) -> void:
	_my_id = my_id
	set_players(players)
	_announce.clear()
	_poll = 0.0
	show()
	action.emit("info", {})


func set_players(players: Array) -> void:
	_players = players
	_rebuild()


func set_info(data: Dictionary) -> void:
	_muted = data.get("muted", [])
	if data.get("cheats", null) is Dictionary:
		_cheats = data["cheats"]
	_info.text = "%d/%d players · %d Hz · up %s · cars in use %d" % [
		int(data.get("players", 0)), int(data.get("limit", 0)), int(data.get("tick", 0)),
		_uptime(int(data.get("uptime", 0))), int(data.get("cars_in_use", 0))]
	_rebuild()


func _process(delta: float) -> void:
	if not visible:
		return
	_poll += delta
	if _poll >= 2.0:
		_poll = 0.0
		action.emit("info", {})


func _uptime(s: int) -> String:
	return "%dh %02dm" % [s / 3600, (s / 60) % 60] if s >= 3600 else "%dm %02ds" % [s / 60, s % 60]


func _send_announce() -> void:
	var text := _announce.text.strip_edges()
	if text.is_empty():
		return
	action.emit("announce", {"text": text})
	_announce.clear()


func _rebuild() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for p in _players:
		var id := int(p.get("id", 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_rows.add_child(row)
		var kind := "admin" if p.get("admin", false) else ("guest" if p.get("guest", false) else "member")
		var tag := UI.label(row, "%s (%s)" % [p.get("name", "?"), kind], 14, UI.GOLD if id == _my_id else Color.WHITE)
		tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tag.clip_text = true
		if id != _my_id and not p.get("admin", false):
			var muted := _muted.has(id)
			_small(row, "Unmute" if muted else "Mute", func() -> void: action.emit("unmute" if muted else "mute", {"id": id}))
			_small(row, "Kick", func() -> void: action.emit("kick", {"id": id}))
		var perks: Array = p.get("cheats", []) if p.get("cheats", []) is Array else []
		var cheat_row := HBoxContainer.new()
		cheat_row.add_theme_constant_override("separation", 6)
		_rows.add_child(cheat_row)
		UI.label(cheat_row, "   Cheats:", 12, UI.FROST)
		for perk in _cheats.keys():
			var key := str(perk)
			var on := perks.has(key)
			var b := _small(cheat_row, ("✔ " if on else "") + str(_cheats[perk]), func() -> void:
				action.emit("cheat", {"id": id, "name": key, "on": not on}))
			b.custom_minimum_size.x = 104


func _small(row: HBoxContainer, caption: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(64, 24)
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(fn)
	row.add_child(b)
	return b
