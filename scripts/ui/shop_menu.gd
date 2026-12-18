extends CanvasLayer
## Counter menu for every shop. A pure view: the catalogue, each price/state and every purchase
## come from the shop logic (GunShop, FoodShop) through the callables given to setup(), so the
## menu cannot disagree with the save or the economy.

signal purchased(result: Dictionary)
signal closed

var _title := "SHOP"
var _blurb := ""
var _catalog: Array = []
var _status_fn: Callable
var _buy_fn: Callable
var _title_lbl: Label
var _blurb_lbl: Label
var _welcome := ""

var _cash: Label
var _msg: Label
var _rows: VBoxContainer
var _buttons := {}   # item id -> Button
var _panel: PanelContainer


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS   # the counter must stay clickable even if something pauses the tree behind it
	visible = false
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.07, 0.96)
	sb.border_color = Color(1.0, 0.86, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(620, 0)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	_title_lbl = _label(box, "", 26, Color(1.0, 0.86, 0.45))
	_blurb_lbl = _label(box, "", 13, Color(0.8, 0.85, 0.9))
	_cash = _label(box, "", 20, Color(0.55, 1.0, 0.6))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	box.add_child(_rows)
	_msg = _label(box, " ", 15, Color.WHITE)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var close := Button.new()
	close.text = "Leave the counter (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(0, 36)
	close.pressed.connect(close_menu)
	box.add_child(close)


func _input(event: InputEvent) -> void:
	# Browsers may swallow or reorder Esc around pointer lock; handle leaving the counter here, where it always arrives.
	if visible and event.is_action_pressed("pause"):
		close_menu()
		get_viewport().set_input_as_handled()


func _label(parent: Node, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _add_row(it: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_rows.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var gun: bool = it["kind"] != "ammo"
	_label(info, str(it["name"]), 17 if gun else 14, Color.WHITE if gun else Color(0.8, 0.85, 0.9))
	_label(info, str(it["desc"]), 12, Color(0.7, 0.75, 0.8))
	var b := Button.new()
	b.custom_minimum_size = Vector2(170, 34)
	b.focus_mode = Control.FOCUS_NONE
	var id: String = it["id"]
	b.pressed.connect(func() -> void: _buy(id))
	row.add_child(b)
	_buttons[id] = b


## catalog items need "id", "name", "desc", "price" and "kind". status_fn(item_id) -> {"state","text"};
## buy_fn(item_id) -> {"ok","message",...}. States owned/need_gun/full/stuffed/invalid are disabled.
func setup(title: String, blurb: String, welcome: String, catalog: Array, status_fn: Callable, buy_fn: Callable) -> void:
	_title = title
	_blurb = blurb
	_welcome = welcome
	_catalog = catalog
	_status_fn = status_fn
	_buy_fn = buy_fn
	_title_lbl.text = title
	_blurb_lbl.text = blurb
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_buttons.clear()
	for it in _catalog:
		_add_row(it)


func open_menu() -> void:
	_msg.text = _welcome
	_msg.add_theme_color_override("font_color", Color.WHITE)
	refresh()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_menu() -> void:
	if not visible:
		return
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func refresh() -> void:
	_cash.text = "Cash: $%d" % Economy.cash
	for id in _buttons:
		var st: Dictionary = _status_fn.call(id)
		var b: Button = _buttons[id]
		b.text = str(st["text"])
		# Too-poor stays clickable so the clerk can explain; the rest are plainly unavailable.
		b.disabled = st["state"] in ["owned", "need_gun", "full", "stuffed", "invalid"]


func _buy(id: String) -> void:
	var r: Dictionary = _buy_fn.call(id)
	_msg.text = str(r["message"])
	_msg.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6) if r["ok"] else Color(1.0, 0.5, 0.45))
	refresh()
	if r["ok"]:
		purchased.emit(r)
