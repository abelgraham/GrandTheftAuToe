class_name ModMenu
extends CanvasLayer
## Story-mode cheat menu on F12 (F10 too, since browsers keep F12 for dev tools). The game pauses
## while it is open. Changes are real and will be saved like anything else. Not used online.

var game: Node
var is_open := false
var _root: Control
var _status: Label
var _frozen_heat := false
var _start := Vector3.ZERO


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start = game.player.global_position


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: Key = (event as InputEventKey).keycode
	if key == KEY_F12 or key == KEY_F10:
		if is_open:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif is_open and key == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	if is_open or get_tree().paused:
		return   # another menu owns the screen
	if _root == null:
		_build()
	is_open = true
	_root.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build() -> void:
	_root = CenterContainer.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.07, 0.12, 0.93)
	box.border_color = Color(0.95, 0.75, 0.25)
	box.set_border_width_all(2)
	box.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", box)
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	var title := Label.new()
	title.text = "MOD MENU"
	title.add_theme_color_override("font_color", Color(0.95, 0.75, 0.25))
	col.add_child(title)
	_row(col, "Money", [["+$100", func() -> void: Economy.add_cash(100)], ["+$1000", func() -> void: Economy.add_cash(1000)],
		["+$50 show tips", func() -> void: Economy.bank_show(50, false)]])
	_row(col, "Weapons", [["All guns, full ammo", _all_guns]])
	_row(col, "Cops", [["Clear stars", func() -> void: Wanted.reset()], ["+1 star", _add_star], ["6 stars", func() -> void: _stars(GameConfig.MAX_HEAT)],
		["Ignore me on/off", _ignore_me]])
	_row(col, "Aaron", [["Slimmer", func() -> void: game.player.add_weight(-0.2)], ["Bigger", func() -> void: game.player.add_weight(0.2)]])
	_row(col, "Spawn car", [["Sedan", _car.bind("sedan")], ["Muscle", _car.bind("muscle")], ["Supercar", _car.bind("gt")], ["Wagon", _car.bind("wagon")], ["Taxi", _car.bind("taxi")], ["Pickup", _car.bind("hauler")], ["SUV", _car.bind("summit")], ["Exotic", _car.bind("apex")]])
	_row(col, "Go to", [["Start", _go.bind(Vector3.INF)], ["Downtown", _go.bind(Vector3(-30, 0.1, -6.5))], ["Main St", _go.bind(Vector3(10, 0.1, 8))],
		["Rockville", _go.bind(Vector3(-420, 0.1, 20))]])
	_row(col, "Speed", [["Slow motion", _speed.bind(0.4)], ["Normal", _speed.bind(1.0)], ["Fast", _speed.bind(1.7)]])
	_status = Label.new()
	col.add_child(_status)
	_row(col, "", [["Close (F12)", close]])


func _row(col: VBoxContainer, label: String, buttons: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	col.add_child(row)
	var name_label := Label.new()
	name_label.text = label
	name_label.custom_minimum_size.x = 90
	row.add_child(name_label)
	for b: Array in buttons:
		var button := Button.new()
		button.text = b[0]
		button.focus_mode = Control.FOCUS_NONE
		var action: Callable = b[1]
		button.pressed.connect(func() -> void:
			action.call()
			_refresh())
		row.add_child(button)


func _refresh() -> void:
	_status.text = "$%d   stars %d%s   show $%d" % [Economy.cash, Wanted.heat, "  (cops ignoring you)" if _frozen_heat else "", Economy.show_earned]


func _all_guns() -> void:
	for id in Weapons.ORDER:
		if Weapons.is_item(id):
			SaveManager.arsenal[id] = int(Weapons.DEFS[id]["cap"])
	game.player.equip(Weapons.ORDER[1])


func _add_star() -> void:
	_stars(Wanted.heat + 1)


func _stars(n: int) -> void:
	if _frozen_heat:
		_ignore_me()
	Wanted._set_heat(n)
	Wanted.report_sighting(game.player.global_position)


func _ignore_me() -> void:
	_frozen_heat = not _frozen_heat
	if _frozen_heat:
		Wanted.reset()
	Wanted.enabled = not _frozen_heat


func _car(style: String) -> void:
	var p: Player = game.player
	var fwd: Vector3 = -get_viewport().get_camera_3d().global_basis.z
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var at := p.global_position + fwd * 6.0
	var paint := SupercarKit.paint_for(style, randi()) if SupercarKit.is_super(style) else Color.from_hsv(randf(), 0.6, 0.55)
	game._make_car(Vector3(at.x, p.global_position.y + 0.1, at.z), atan2(-fwd.x, -fwd.z) + PI / 2.0, paint, "Mod " + style.capitalize(), true, false, style)


func _go(to: Vector3) -> void:
	game.player.teleport_to(_start if to == Vector3.INF else to)


func _speed(scale: float) -> void:
	Engine.time_scale = scale


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Wanted.enabled = true
