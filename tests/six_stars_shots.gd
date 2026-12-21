extends SceneTree
## Screenshots of the level 6 response. Frame-counted so it stays quick under software rendering.
##   gta-virtual-test -s tests/six_stars_shots.gd --resolution 960x540 -- OUTDIR
var W: Node
var g: Node
var cam: Camera3D
var out := ""


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at)
	cam.current = true


func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	W = root.get_node("Wanted")
	GameConfig.start_mode = "new"
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await _frames(3)
	root.get_node("Missions").abort()
	W.enabled = false
	var here := Vector3(20, 0.1, 0)
	g.player.teleport_to(here)
	W._set_heat(6)
	var cars: Array = []
	for spec in [["van", -6.0], ["state", 0.0], ["cruiser", 6.0]]:
		var c = load("res://scripts/actors/police_car.gd").new()
		c.graph = g.world.graph
		c.variant = spec[0]
		c.position = here + Vector3(spec[1], 0, -9)
		c.rotation.y = 0.5
		g.actors.add_child(c)
		c.dismount()
		cars.append(c)
	g.spawn_officer(here + Vector3(3, 0, -4))
	g.spawn_helicopter()
	var heli: Node3D = get_first_node_in_group("police_air")
	W.report_sighting(here)
	heli.spot = here
	heli.global_position = here + Vector3(5, 14, -14)
	W._last_seen_msec = -100000
	W._set_state(W.State.SEARCH)
	W.hidden_timer = 9.0
	await _frames(8)
	await _shot("1_level6_hud")
	cam = Camera3D.new()
	root.add_child(cam)
	_look(here + Vector3(9, 4.5, 3), here + Vector3(-1, 1, -9))
	await _frames(3)
	await _shot("2_vehicles")
	_look(heli.global_position + Vector3(7, 0, -9), heli.global_position)
	await _frames(2)
	await _shot("3_helicopter")
	cam.queue_free()
	W.busted.emit()
	await _frames(4)
	await _shot("4_busted")
	quit()
