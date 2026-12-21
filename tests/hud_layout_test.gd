extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


var HO: GDScript


func _run() -> void:
	HO = load("res://scripts/ui/hud_overlay.gd")
	var hud = load("res://scripts/ui/hud.gd").new()
	root.add_child(hud)
	hud.set_process(false)
	var menu = load("res://scripts/ui/pause_menu.gd").new()
	root.add_child(menu)
	menu.visible = true
	if menu.get("_controls") != null:   # the pause menu was redesigned; older builds had a controls list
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
	# minimap / radio / weapon badge geometry across aspect ratios (pure layout, no window needed)
	for view in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(800, 600), Vector2(1024, 768), Vector2(600, 1000), Vector2(1080, 1920), Vector2(2560, 1440)]:
		var screen_r := Rect2(Vector2.ZERO, view)
		var lay: Dictionary = HO.map_layout(view)
		var map_r: Rect2 = lay["rect"]
		var legend_r: Rect2 = lay["legend"]
		var ok := screen_r.encloses(map_r) and screen_r.encloses(legend_r)
		for driving in [false, true]:
			var radio_r = HO.radio_rect(view, driving)
			ok = ok and screen_r.encloses(radio_r) and not radio_r.intersects(map_r) and not radio_r.intersects(legend_r)
		var veh_r = HO.vehicle_rect(view)
		ok = ok and screen_r.encloses(veh_r) and not veh_r.intersects(map_r) and not veh_r.intersects(legend_r)
		var safe: Rect2 = HO.safe_rect(view)
		ok = ok and safe.encloses(map_r) and safe.encloses(HO.badge_rect(view)) and safe.encloses(HO.radio_rect(view, true))
		var badge_r = HO.badge_rect(view)
		ok = ok and screen_r.encloses(badge_r) and not badge_r.intersects(map_r) and not badge_r.intersects(legend_r)
		ok = ok and map_r.size.x >= 120.0 and absf(map_r.size.x - map_r.size.y) < 0.01
		if not ok:
			push_error("minimap layout bad at %s: map %s legend %s" % [view, map_r, legend_r])
			failed = true
		else:
			print("minimap layout ok at ", view, " map ", map_r, " legend ", legend_r)
	quit(1 if failed else 0)
