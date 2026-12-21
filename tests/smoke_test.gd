extends SceneTree
## Headless smoke test. Run:
##   godot --headless --path . -s tests/smoke_test.gd
## Exercises mission flow, witness/heat rules, arrest rollback, economy and save/load.

var fails := 0
var Missions: Node
var Wanted: Node
var Economy: Node
var SaveManager: Node


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Missions = root.get_node("Missions")
	Wanted = root.get_node("Wanted")
	Economy = root.get_node("Economy")
	SaveManager = root.get_node("SaveManager")
	GameConfig.start_mode = "new"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	var game: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await frames(30)
	check(is_instance_valid(game.player) and is_instance_valid(game.dog), "player and Oz spawned")
	check(not Missions.is_active(), "a new game starts free; Johnny's errand is optional")
	game.start_job()
	await frames(5)
	check(Missions.current_step_id() == "call", "story mission starts at first step: " + Missions.current_step_id())
	check(Economy.cash == GameConfig.START_CASH, "starting cash")

	# witness rules: nobody near -> no heat
	game.player.teleport_to(Vector3(40, 0, 40))
	await frames(5)
	Wanted.commit_crime("theft", Vector3(40, 0, 40))
	await frames(5)
	check(Wanted.heat == 0, "unwitnessed crime gives no heat")

	# forced crime -> heat after report delay
	Wanted.commit_crime("robbery", game.player.global_position, true)
	await create_timer(3.0).timeout
	check(Wanted.heat > 0, "forced crime raises heat")
	Wanted.reset()
	check(Wanted.heat == 0, "reset clears heat")

	# economy
	Economy.reset()
	var paid = Economy.contribute(300)
	check(paid == GameConfig.START_CASH, "contribute is capped at available cash")
	Economy.add_cash(500)
	Economy.contribute(300)
	check(Economy.fund == GameConfig.START_CASH + 300, "fund accounting: %d" % Economy.fund)
	var before = Economy.cash
	var loss = Economy.apply_arrest_penalty()
	check(Economy.cash == before - loss and loss >= 0, "arrest penalty applied")

	# save / load round trip + corrupt file
	check(SaveManager.save_game(), "save ok")
	Economy.reset()
	check(SaveManager.load_game() and Economy.fund == GameConfig.START_CASH + 300, "load restores fund")
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	check(not SaveManager.load_game(), "corrupt save rejected safely")

	# car enter / exit with Oz
	var car: Vehicle = game.mission_car
	game.player.teleport_to(car.global_position + Vector3(0, 0, 3))
	game.dog.place_near(game.player.global_position)
	await frames(5)
	game.player.enter_vehicle(car)
	await frames(10)
	check(game.player.in_vehicle == car, "player entered car")
	game.player.exit_vehicle()
	await frames(10)
	check(game.player.in_vehicle == null, "player exited car")

	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.json"))
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
