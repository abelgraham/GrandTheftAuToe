extends Control
## Avatar customisation panel with a live 3D preview. Pure UI: it edits a look dictionary (see
## avatar_look.gd) and emits `saved(look)` or `cancelled`; whoever opens it decides what to do with it.
## Layout targets the project's 1280 x 720 design viewport.

const UI := preload("res://scripts/online/ui_theme.gd")

signal saved(look: Dictionary)
signal cancelled

const PREVIEW_SIZE := Vector2i(330, 520)

var look := {}
var _original := {}
var _rows := {}          # field -> {value: Label, swatch: ColorRect}
var _model: Node3D
var _pivot: Node3D
var _viewport: SubViewport
var _spin := 0.35
var _drag := false
var _clock := 0.0
var _status: Label
var spin_enabled := true  # tests freeze the turntable


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UI.make_theme()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.05, 0.09, 0.82)
	UI.fill(dim, self)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.btn_style(UI.INK, Color("#356281"), 2, 18))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(820, 640)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)
	UI.label(root, "ONLINE    /    AVATAR", 15, UI.GOLD)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	body.add_child(_make_preview())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	for field in AvatarLook.keys():
		_add_row(right, field)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	root.add_child(actions)
	UI.button(actions, "Randomize", _randomize)
	UI.button(actions, "Reset", _reset)
	UI.button(actions, "Cancel", _cancel)
	UI.button(actions, "Save", _save, true)
	_status = UI.label(root, "", 14, UI.FROST)
	_status.custom_minimum_size.y = 20
	_status.text = "Others see this look. Drag the preview to turn it."


func _make_preview() -> Control:
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", UI.btn_style(Color("#0c1c2c"), Color("#3a6486"), 2, 2))
	holder.custom_minimum_size = Vector2(PREVIEW_SIZE)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(PREVIEW_SIZE)
	container.gui_input.connect(_preview_input)
	holder.add_child(container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.size = PREVIEW_SIZE
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(_viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#16334d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.7, 0.8)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -30, 0)
	sun.light_energy = 1.1
	_viewport.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, 150, 0)
	fill.light_energy = 0.45
	_viewport.add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.7
	disc.bottom_radius = 0.7
	disc.height = 0.04
	floor_mesh.mesh = disc
	floor_mesh.position = Vector3(0, -0.02, 0)
	floor_mesh.material_override = CharacterBuilder.mat(Color("#0b1825"), 0.7)
	_viewport.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.fov = 32.0
	cam.position = Vector3(0, 1.0, 5.0)
	cam.look_at_from_position(cam.position, Vector3(0, 0.93, 0))
	_viewport.add_child(cam)
	cam.current = true
	_pivot = Node3D.new()
	_viewport.add_child(_pivot)
	return holder


func _add_row(parent: Control, field: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size.y = 44
	parent.add_child(row)
	var name_label := UI.label(row, AvatarLook.TITLES[field], 16, UI.FROST)
	name_label.custom_minimum_size.x = 112
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_arrow(row, "<", func() -> void: _step(field, -1))
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(20, 20)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	var value := UI.label(row, "", 17, Color.WHITE)
	value.custom_minimum_size.x = 118
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.clip_text = true
	value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_arrow(row, ">", func() -> void: _step(field, 1))
	_rows[field] = {"value": value, "swatch": swatch}


func _arrow(row: Control, caption: String, action: Callable) -> void:
	var b := UI.button(row, caption, action)
	b.custom_minimum_size = Vector2(44, 40)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER


## Opens the panel editing a copy of `current` (an empty/invalid look starts from the default).
func open(current: Dictionary) -> void:
	_original = AvatarLook.clean(current)
	look = _original.duplicate() if not _original.is_empty() else AvatarLook.DEFAULT.duplicate()
	visible = true
	_refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false


func set_status(text: String) -> void:
	if _status:
		_status.text = text


func _step(field: String, dir: int) -> void:
	var n: int = AvatarLook.FIELDS[field]
	look[field] = posmod(int(look[field]) + dir, n)
	_refresh()


func _randomize() -> void:
	look = AvatarLook.random()
	_refresh()


func _reset() -> void:
	look = _original.duplicate() if not _original.is_empty() else AvatarLook.DEFAULT.duplicate()
	_refresh()


func _save() -> void:
	var out := AvatarLook.clean(look)
	close()
	saved.emit(out)


func _cancel() -> void:
	close()
	cancelled.emit()


func _refresh() -> void:
	for field in _rows:
		var idx := int(look[field])
		var r: Dictionary = _rows[field]
		(r["value"] as Label).text = AvatarLook.option_name(field, idx)
		var c := AvatarLook.swatch(field, idx)
		(r["swatch"] as ColorRect).visible = c.a > 0.0
		(r["swatch"] as ColorRect).color = Color(c, 1.0)
	_rebuild_model()


func _rebuild_model() -> void:
	var rot := 0.0
	if _model != null:
		rot = _model.rotation.y
		_pivot.remove_child(_model)
		_model.queue_free()
	_model = AvatarLook.build(look)
	_model.rotation.y = rot if rot != 0.0 else PI + 0.45  # models face -Z; the camera sits on +Z
	_pivot.add_child(_model)
	# Keep the tallest tier inside the frame: normalise by the model's own scale.
	var s: Vector3 = _model.get_meta("base_scale", Vector3.ONE)
	_pivot.scale = Vector3.ONE * (1.0 / maxf(s.y, 1.0))


func set_turn(radians: float) -> void:
	if _model:
		_model.rotation.y = radians


func _preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
	elif event is InputEventMouseMotion and _drag and _model:
		_model.rotation.y += event.relative.x * 0.012


func _process(delta: float) -> void:
	if not visible or _model == null:
		return
	_clock += delta
	if spin_enabled and not _drag:
		_model.rotation.y += _spin * delta
	CharacterBuilder.animate(_model, 0.0, _clock)


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_ESCAPE or key == KEY_F8:
		_cancel()
		get_viewport().set_input_as_handled()
