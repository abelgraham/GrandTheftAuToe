extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hud = load("res://scripts/ui/hud.gd").new()
	root.add_child(hud)
	hud.set_process(false)
	var menu = load("res://scripts/ui/pause_menu.gd").new()
	root.add_child(menu)
	menu.visible = true
	menu._controls.show()
	var failed := false
	for resolution in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		root.size = resolution
		await process_frame
		await process_frame
		var screen := root.get_visible_rect()
		if not hud.overlay.get_rect().is_equal_approx(screen):
			push_error("HUD overlay does not fill %s" % resolution)
			failed = true
		for layer in [hud, menu]:
			for child in layer.get_children():
				if child is Control and not screen.encloses(child.get_rect()):
					push_error("%s outside %s at %s" % [child, screen, resolution])
					failed = true
		print("Checked ", root.size, " logical bounds ", screen)
	quit(1 if failed else 0)
