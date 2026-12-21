extends Control
## Standalone Settings scene opened from the main menu (scenes/settings.tscn). Back returns to the title.

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var art := preload("res://scripts/ui/title_art.gd").new()
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var s := SettingsScreen.new()
	add_child(s)
	s.closed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	s.open(0)
