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


## Plays a whole show. `stunts` per segment before cutting; `rig` 0 never backfires, 1 always does.
func play(stunts: int, rig := 0) -> int:
	var home: Node = game.aaron_home
	var m: Node = home.menu
	var before: int = Economy.show_earned
	home.start_show()
	m.set_process(false)
	m.rigged = rig
	m.press(0)
	var guard := 0
	while m.state != "end" and guard < 100:
		guard += 1
		match m.state:
			"pick":
				m.press(guard % 3)
				m.finish_stunt()
			"decide":
				m.press(0 if m.stunts < stunts else 1)
			"wipe":
				m.press(0)
	m.set_process(true)
	m.rigged = -1
	check(m.state == "end", "show reaches sign-off after %d stunts (grade %s)" % [m.round_no, m.grade])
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
	var m: Node = home.menu
	await key(KEY_1)
	check(m.state == "pick" and m.cards.size() == 3, "key 1 goes live with three stunt cards")
	check([m.pips(m.cards[0]), m.pips(m.cards[1]), m.pips(m.cards[2])] == [1, 2, 3], "card danger shows as 1, 2, 3 pips")
	await frames(100)
	check(m.state == "pick", "no timer: the cards wait for the player")
	await shot("4_cards")
	m.rigged = 0
	await key(KEY_2)
	check(m.state == "stunt", "a card starts its stunt")
	m.finish_stunt()
	check(m.state == "decide" and m.pot > 0 and m.tips == 0, "stunt fills the pot ($%d), nothing banked yet" % m.pot)
	await shot("5_decide")
	var pot: int = m.pot
	await key(KEY_1)
	check(m.state == "pick" and m.pips(m.cards[0]) == 2, "one more: the danger goes up")
	await key(KEY_1)
	m.finish_stunt()
	check(m.pot > pot and m.multiplier() > 1.5, "excitement multiplies the pot ($%d)" % m.pot)
	pot = m.pot
	await key(KEY_2)
	check(m.tips == pot and m.pot == 0 and m.segment == 1 and m.state == "pick", "cut to commercial banks $%d" % pot)
	m.rigged = 1
	await key(KEY_3)
	m.finish_stunt()
	check(m.state == "wipe" and m.pot == 0 and m.tips == pot, "a backfire keeps only banked money")
	await shot("6_wipe")
	await key(KEY_1)
	check(m.segment == 2 and m.state == "pick", "next segment")
	m.rigged = 0
	await key(KEY_1)
	m.finish_stunt()
	var tips: int = m.tips
	var cash: int = Economy.cash
	await key(KEY_ESCAPE)
	await frames(10)
	check(not home.menu.visible and game.player.input_enabled and not paused, "Esc leaves, input back, not paused")
	check(Economy.show_earned == tips and Economy.cash == cash + tips, "leaving early keeps tips once ($%d)" % tips)
	home.menu.leave()
	home._on_finished(50, 3, true)
	check(Economy.show_earned == tips, "no duplicate money on retry")
	check(not home.can_go_on_air(), "cooldown after a broadcast")
	await shot("6b_studio")
	Missions.mission_completed.emit("job_test")
	check(home.can_go_on_air() and Economy.show_fresh == 1, "errand clears the cooldown, fresh material")
	# weak show earns little, great show a lot but not the whole goal
	var weak: int = await play(1)
	check(weak < 30, "timid show earns little: $%d" % weak)
	Economy.show_cooldown = 0.0
	check(await play(5, 1) == 0, "every stunt backfiring earns nothing")
	Economy.show_cooldown = 0.0
	Economy.show_earned = 0
	var great: int = await play(3)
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
		await play(3)
		shows += 1
	check(Economy.show_earned >= GameConfig.SHOW_GOAL and shows >= 3, "goal reached after %d great shows" % shows)
	check(game.hud._banner.text.begins_with("STEEL TOE"), "celebration banner")
	await shot("8_goal")
	Economy.show_cooldown = 0.0
	check(home.can_go_on_air(), "free play continues after the goal")
	Economy.show_cooldown = 0.0
	home.start_show()
	check(home.menu.visible, "back on air for the stage check")
	for id: String in load("res://scripts/ui/show_lines.gd").STUNTS:
		home.stage(id, true)
		await create_timer(1.7).timeout
		if out != "":
			await shot("fail_" + id)
		home.stage(id, false)
		await create_timer(1.1).timeout
		if id == "desk":
			check(game.player.model.global_position.y > 0.6, "Aaron is up on the desk (y %.2f)" % game.player.model.global_position.y)
		if out != "":
			await shot("stunt_" + id)
	home.menu.leave()
	await frames(3)
	check(home._props.is_empty() and game.player.model.position.length() < 0.2 and not game.player.seated and home.cohost.position == home.JOHNNY, "studio resets after stunts")
	for id: String in load("res://scripts/ui/show_lines.gd").CALL:
		check(MissionData.voice_for("Aaron", load("res://scripts/ui/show_lines.gd").CALL[id]) != null, "voice for " + id)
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
