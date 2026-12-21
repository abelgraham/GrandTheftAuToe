extends SceneTree
## Screenshots of pause menu, results (busted/wasted/mission), loading and lobby.
##   GTA_MONITOR_MODE=3440x1440 ~/.local/bin/gta-virtual-test -s tests/menus_visual_test.gd -- OUT_DIR
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _shot(out: String, name: String) -> void:
	await create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%dx%d.png" % [out, name, DisplayServer.window_get_size().x, DisplayServer.window_get_size().y])


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	DirAccess.make_dir_recursive_absolute(out)
	var pm := PauseMenu.new()
	root.add_child(pm)
	pm.visible = true
	await _shot(out, "pause")
	pm._open_settings(1)
	await _shot(out, "pause_settings")
	pm._settings.close()
	pm.visible = false
	pm.queue_free()
	var rs := ResultScreen.new()
	root.add_child(rs)
	rs.show_busted("Fined $38. Back to the last checkpoint.")
	await _shot(out, "busted")
	rs.show_wasted("Oz is disappointed.")
	await _shot(out, "wasted")
	rs.hide_all()
	rs.show_mission("MISSION COMPLETE", "Past Due", 120, 340, 0.35)
	await _shot(out, "mission")
	rs.queue_free()
	var ld: Node = load("res://scenes/loading.tscn").instantiate()
	root.add_child(ld)
	await _shot(out, "loading")
	ld.queue_free()
	await create_timer(0.2).timeout
	var lobby: Node = load("res://scenes/lobby.tscn").instantiate()
	root.add_child(lobby)
	await _shot(out, "lobby")
	print("RESULT: %d failure(s)" % fails)
	quit(0)
