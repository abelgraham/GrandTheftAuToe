extends SceneTree
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await scene_changed
	current_scene._show_story()
	current_scene._new_game()
	await scene_changed
	print("Loading cover scene ", current_scene.scene_file_path)
	await scene_changed
	var story := current_scene.scene_file_path == "res://scenes/game.tscn"
	var ok: bool = story and root.get_node("Missions").is_active() and current_scene.get("player") != null
	print("Offline Story Mode ", ok)
	quit(0 if ok else 1)
