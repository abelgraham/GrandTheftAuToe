extends SceneTree
## The quiet beats: the home becomes Aaron's after a real show (ending lines, Oz's bed, whiteboard, reload),
## things to look at in the house, the chair ending, and the caller line.
##   godot --headless --path . -s tests/story_beats_test.gd

var fails := 0
var game: Node
var Economy: Node
var Missions: Node
var SaveManager: Node


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Runs the subtitle queue and returns what was said, in order.
func drain() -> Array:
	var said: Array = []
	if Missions._say_timer > 0.0 and game.hud._sub_t > 0.0:
		said.append(game.hud._last_sub)
	for l in Missions._say_queue:
		said.append([l[0], l[1]])
	Missions.clear_subtitles()
	return said


func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


func start_game(mode: String) -> void:
	if game != null:
		game.queue_free()
		await frames(5)
	GameConfig.start_mode = mode
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await frames(30)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Economy = root.get_node("Economy")
	Missions = root.get_node("Missions")
	SaveManager = root.get_node("SaveManager")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	Economy.reset()
	await start_game("new")
	var data: Script = load("res://scripts/core/mission_data.gd")
	var home: Node = game.aaron_home
	Missions.clear_subtitles()

	# things to look at: stand there, press E
	for spot: Array in [["jersey", Vector3(-4.2, 0.1, -2.2)], ["board", Vector3(3.7, 0.1, -3.8)],
			["couch", Vector3(3.4, 0.1, 2.2)], ["bed", Vector3(-2.3, 0.1, 2.4)]]:
		var id: String = spot[0]
		Missions.clear_subtitles()
		game.player.teleport_to(home.house.to_global(spot[1]))
		await frames(12)
		await key(KEY_E)
		await frames(2)
		check(int(home._look_n.get(id, 0)) == 1, "E at the %s says something (prompt '%s')" % [id, game.player.prompt])
	check(not home._settled, "no dog bed before the home is his")

	# the ending, reached through a real broadcast
	Economy.show_earned = GameConfig.SHOW_GOAL - 5
	Missions.clear_subtitles()
	home.start_show()
	var m: Node = home.menu
	m.set_process(false)
	m.rigged = 0
	m.press(0)
	m.cards = ["caller", "guitar", "desk"]
	m.press(0)
	var quote: String = m._caption.text
	check(quote in load("res://scripts/ui/show_lines.gd").CALLERS, "a caller says something: " + quote)
	m.finish_stunt()
	check(m._caption.text == quote, "the caller's line stays up while choosing")
	var guard := 0
	while m.state != "end" and guard < 40:
		guard += 1
		match m.state:
			"pick":
				m.press(0)
				m.finish_stunt()
			"decide":
				m.press(1)
	m.set_process(true)
	m.press(0)
	await frames(3)
	var said: Array = []
	for l in Missions._say_queue:
		said.append(l[1])
	for line: Array in data.HOME_ENDING.slice(1):
		if not line[1] in said:
			check(false, "ending line queued: " + line[1])
	check(said.size() >= data.HOME_ENDING.size() - 1, "home ending plays after the show (%d lines)" % said.size())
	check(home._settled and "(done)" in home._board.text, "Oz gets a bed and the whiteboard is ticked")
	var last: Array = data.HOME_ENDING[-1]
	var clip: AudioStream = data.voice_for(last[0], last[1])
	check(clip != null and clip.get_length() > 0.5, "Oz's last line is voiced")
	# the whole ending plays out on its own
	var waited := 0
	while (not Missions._say_queue.is_empty() or Missions._say_timer > 0.0) and waited < 40000:
		waited += 1
		await create_timer(0.1).timeout
	check(Missions._say_queue.is_empty(), "ending finishes")

	# once only
	Economy.show_cooldown = 0.0
	Missions.clear_subtitles()
	home.start_show()
	m.set_process(false)
	m.press(0)
	m.press(0)
	m.finish_stunt()
	m.press(1)
	m.leave()
	await frames(3)
	check(Missions._say_queue.filter(func(l: Array) -> bool: return l[1] == last[1]).is_empty(), "ending does not replay")

	# survives a reload, without replaying
	SaveManager.save_game()
	await start_game("continue")
	home = game.aaron_home
	check(home._settled and "(done)" in home._board.text, "bed and whiteboard after Continue")
	Missions.clear_subtitles()
	home.look_at_thing("bed")
	check(Missions._say_queue.size() + int(Missions._say_timer > 0.0) >= 1, "after-goal look at the bed")

	# chair ending, once, when the last chip-in lands
	Missions.clear_subtitles()
	Economy.fund = GameConfig.FUND_GOAL - 100
	Economy.chair_quest = true
	Economy.cash = 300
	Economy.contribute(100)
	var chair: Array = Missions._say_queue.map(func(l: Array) -> String: return l[1])
	check(chair.size() == data.CHAIR_ENDING.size(), "chair ending when the fund fills")
	Missions.clear_subtitles()
	Economy.contribute(100)
	check(Missions._say_queue.is_empty(), "chair ending does not repeat")

	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
