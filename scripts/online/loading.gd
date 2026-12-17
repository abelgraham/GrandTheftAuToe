extends Control
## Story transitions never initialize the network client.

const UI := preload("res://scripts/online/ui_theme.gd")
const STORY := "res://scenes/game.tscn"

var _status: Label
var _bar: ProgressBar
var _tip: Label
var _box: VBoxContainer
var _loading := false
var _starting := false


func _ready() -> void:
	UI.backdrop(self)
	var art := UI.cover(self)
	art.position = Vector2(28, 30)
	art.size = Vector2(730, 660)
	_box = VBoxContainer.new()
	_box.position = Vector2(795, 230)
	_box.custom_minimum_size.x = 450
	_box.add_theme_constant_override("separation", 12)
	add_child(_box)
	UI.label(_box, "STORY MODE", 16, UI.GOLD)
	UI.label(_box, "ST. CLOUD, MN", 52)
	UI.label(_box, "Aaron & Oz  /  Winter crime comedy", 17, UI.ICE)
	_status = UI.label(_box, "Loading the district…", 22, UI.FROST)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 14
	_bar.max_value = 1.0
	_bar.show_percentage = false
	var back := UI.style(Color("#0c1c2c"), 0)
	back.set_corner_radius_all(7)
	var fillbox := UI.style(UI.GOLD, 0)
	fillbox.set_corner_radius_all(7)
	_bar.add_theme_stylebox_override("background", back)
	_bar.add_theme_stylebox_override("fill", fillbox)
	_box.add_child(_bar)
	_tip = UI.label(_box, "Tip: Oz is always judging you.", 14, Color("#a9c8da"))
	UI.finish(self)
	# Give the cover a frame before loading, including on single-thread Web.
	await get_tree().process_frame
	await get_tree().process_frame
	if ResourceLoader.load_threaded_request(STORY, "PackedScene") != OK:
		_failed()
	else:
		_loading = true


func _process(_delta: float) -> void:
	if not _loading:
		return
	var phase := int(Time.get_ticks_msec() / 280) % 3
	_status.text = ("Opening the streets" if _starting else "Loading the district") + ".".repeat(phase + 1)
	if _starting:
		_loading = false
		var scene := ResourceLoader.load_threaded_get(STORY) as PackedScene
		if not scene or get_tree().change_scene_to_packed(scene) != OK:
			_failed()
		return
	var prog: Array = []
	var status := ResourceLoader.load_threaded_get_status(STORY, prog)
	if not prog.is_empty():
		_bar.value = float(prog[0])
	match status:
		ResourceLoader.THREAD_LOAD_LOADED:
			_bar.value = 1.0
			_starting = true
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_failed()


func _failed() -> void:
	_loading = false
	_status.text = "Could not load Story Mode."
	UI.button(_box, "Back to title", func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
