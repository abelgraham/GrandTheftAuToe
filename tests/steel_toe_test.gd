extends SceneTree
## Steel Toe Morning Show: full loop, goal, leaving early, errand bonus, side quest, save/reload, old saves.
##   godot --headless --path . -s tests/steel_toe_test.gd
##   gta-virtual-test -s tests/steel_toe_test.gd -- OUTDIR     (also writes screenshots)

var fails := 0
var out := ""
var game: Node
var Economy: Node
var Missions: Node
var SaveManager: Node
var Wanted: Node


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(n: String) -> void:
	if out == "":
		return
	await frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + n + ".png")


func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


## Plays a whole show by stepping the live clock. `skill` 1: does the right thing on time. -1: mashes airhorn late
## and never dumps, answers or cuts.
func play(skill: int) -> int:
	var home: Node = game.aaron_home
	var m: Node = home.menu
	var before: int = Economy.show_earned
	home.start_show()
	m.set_process(false)
	m.press(0)
	var clock := 0.0
	while m.state == "live" and clock < 200.0:
		m.tick(0.05)
		clock += 0.05
		var e: Dictionary = m.event
		if e.is_empty():
			continue
		var p: float = e.t / e.dur
		if skill < 0:
			if e.kind == "beat" and p > 0.92:
				m.hit_sound(0)
			continue
		match e.kind:
			"beat":
				if p >= m.TARGET - 0.02:
					m.hit_sound(e.cue)
			"dump":
				if e.bad and p > 0.4:
					m.dump()
			"call":
				m.pick_line(1)
			"johnny":
				if not e.good and p > 0.4:
					m.cut()
	m.set_process(true)
	check(m.state == "end", "show reaches sign-off (%.0fs of air, grade %s)" % [clock, m.grade])
	check(skill < 0 or (clock >= 55.0 and clock <= 100.0), "show length %.0fs" % clock)
	m.press(0)
	await frames(3)
	return Economy.show_earned - before


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
		DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _run() -> void:
	Economy = root.get_node("Economy")
	Missions = root.get_node("Missions")
	SaveManager = root.get_node("SaveManager")
	Wanted = root.get_node("Wanted")
	GameConfig.start_mode = "new"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	Economy.reset()
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await frames(30)
	var home: Node = game.aaron_home
	check(home.house != null and home.house.contains(game.player.global_position), "new game starts inside Aaron's home")
	check(game.hud._fund_lbl.text == "STEEL TOE MORNING SHOW  $0 / $200", "HUD goal: " + game.hud._fund_lbl.text)
	await shot("1_home_start")
	# walk up to the desk and press E
	game.player.teleport_to(home.house.to_global(Vector3(-0.7, 0.1, -1.4)))
	game.player.model.rotation.y = 0.0
	await frames(20)
	await shot("2_at_desk")
	await key(KEY_E)
	await frames(10)
	check(home.menu.visible and home.menu.state == "intro", "E at the desk opens the show")
	check(not game.player.input_enabled, "Aaron is seated at the mic")
	await shot("3_intro")
	await key(KEY_1)
	check(home.menu.state == "live", "key 1 goes live")
	var m: Node = home.menu
	m.set_process(false)
	while m.event.is_empty():
		m.tick(0.05)
	check(m.event.kind == "beat", "show opens on a beat")
	m.tick(m.event.dur * m.TARGET - m.event.t)
	m.set_process(true)
	await key(KEY_1 + int(m.event.cue))
	check(m.round_no == 1 and m.combo >= 1 and m.tips > 0, "right sound on the beat pays ($%d)" % m.tips)
	m.set_process(false)
	while m.event.is_empty():
		m.tick(0.05)
	m.tick(m.event.dur * 0.5)
	m._process(0.0)
	await shot("5_reaction")
	m.set_process(true)
	var tips: int = home.menu.tips
	var cash: int = Economy.cash
	await key(KEY_ESCAPE)
	await frames(10)
	check(not home.menu.visible and game.player.input_enabled and not paused, "Esc leaves, input back, not paused")
	check(Economy.show_earned == tips and Economy.cash == cash + tips, "leaving early keeps tips once ($%d)" % tips)
	home.menu.leave()
	home._on_finished(50, 3, true)
	check(Economy.show_earned == tips, "no duplicate money on retry")
	check(not home.can_go_on_air(), "cooldown after a broadcast")
	await shot("6_studio")
	Missions.mission_completed.emit("job_test")
	check(home.can_go_on_air() and Economy.show_fresh == 1, "errand clears the cooldown, fresh material")
	# weak show earns little, great show a lot but not the whole goal
	var weak: int = await play(-1)
	check(weak < 30, "weak show earns little: $%d" % weak)
	Economy.show_cooldown = 0.0
	Economy.show_earned = 0
	var great: int = await play(1)
	check(great >= 55 and great <= 90, "great show: $%d" % great)
	# side quest is offered after a show and is not required
	check(not Economy.chair_quest, "chair quest not started by itself")
	home.talk_to_johnny()
	await shot("7_side_quest")
	home.menu.press(0)
	await frames(3)
	check(Economy.chair_quest and game.player.input_enabled, "side quest accepted from Johnny")
	Economy.add_cash(200)
	var fund: int = Economy.fund
	home.talk_to_johnny()
	home.menu.press(0)
	await frames(3)
	check(Economy.fund == fund + GameConfig.QUICK_CONTRIBUTION, "chip in from the studio")
	var shows := 1
	while Economy.show_earned < GameConfig.SHOW_GOAL and shows < 8:
		Economy.show_cooldown = 0.0
		await play(1)
		shows += 1
	check(Economy.show_earned >= GameConfig.SHOW_GOAL and shows >= 3, "goal reached after %d great shows" % shows)
	check(game.hud._banner.text.begins_with("STEEL TOE"), "celebration banner")
	await shot("8_goal")
	Economy.show_cooldown = 0.0
	check(home.can_go_on_air(), "free play continues after the goal")
	# save / reload
	var earned: int = Economy.show_earned
	var done: int = Economy.shows_done
	check(SaveManager.save_game(), "save ok")
	Economy.reset()
	check(SaveManager.load_game() and Economy.show_earned == earned and Economy.shows_done == done and Economy.chair_quest, "reload restores the show")
	# old save without a show entry
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "cash": 70.0, "fund": 600.0, "spawn": [0, 1, 0]}))
	f.close()
	check(SaveManager.load_game() and Economy.show_earned == 0 and Economy.fund == 600 and Economy.chair_quest, "old save loads; chair fund kept as side quest")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
