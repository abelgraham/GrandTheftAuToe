extends Control
## Story transitions never initialize the network client.

const UI := preload("res://scripts/online/ui_theme.gd")
const STORY := "res://scenes/game.tscn"

var _status: Label
var _box: VBoxContainer
var _loading := false
var _starting := false


func _ready() -> void:
	UI.backdrop(self)
	var art := UI.cover(self)
	art.position = Vector2(32, 32)
	art.size = Vector2(720, 656)
	_box = VBoxContainer.new()
	_box.position = Vector2(795, 283)
	_box.custom_minimum_size.x = 420
	_box.add_theme_constant_override("separation", 12)
	add_child(_box)
	UI.label(_box, "STORY MODE", 16, UI.GOLD)
	UI.label(_box, "St. Cloud, MN", 42)
	_status = UI.label(_box, "Loading the district…", 20, UI.FROST)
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
	match ResourceLoader.load_threaded_get_status(STORY):
		ResourceLoader.THREAD_LOAD_LOADED:
			_starting = true
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_failed()


func _failed() -> void:
	_loading = false
	_status.text = "Could not load Story Mode."
	UI.button(_box, "Back to title", func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
