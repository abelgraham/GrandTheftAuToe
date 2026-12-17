extends Node3D
const PointerLock := preload("res://scripts/ui/web_pointer_lock.gd")
## Game root: builds the district, spawns actors, wires missions/police/UI together.

var world: WorldBuilder
var player: Player
var dog: DogCompanion
var cam_rig: CameraRig
var hud: Hud
var pause_menu: PauseMenu
var actors: Node3D
var mission_car: Vehicle
var lookout: PedNPC
var doris: PedNPC
var johnny: PedNPC

var envelope_it: Interactable
var envelope_vis: Node3D
var envelope_taken := false
var johnny_it: Interactable
var fence_it: Interactable
var job_it: Interactable
var job_spot: Dictionary = {}

var radio: RadioPlayer
var music: AudioStreamPlayer
const MUSIC_DB := -20.0
var _busted_lock := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON  # story world only (see Boot)
	actors = Node3D.new()
	actors.name = "Actors"
	add_child(actors)
	world = WorldBuilder.new()
	world.name = "World"
	add_child(world)
	world.build()
	_spawn_player_and_dog()
	_spawn_vehicles()
	_spawn_npcs()
	_spawn_interactables()
	_register_hooks()
	_build_ui()
	_start_game()
	var ambient := Timer.new()
	ambient.wait_time = 100.0
	ambient.timeout.connect(_ambient_comment)
	add_child(ambient)
	ambient.start()


var _ambient_index := 0
var _car_comment_done := false


func _ambient_comment() -> void:
	if not player.input_enabled or player.in_vehicle or Wanted.heat > 0 or Missions.is_active():
		return
	var ids := ["ambient.snow", "ambient.street"]
	if Missions.say_if_quiet("Aaron", MissionData.aaron_text(ids[_ambient_index])):
		_ambient_index = (_ambient_index + 1) % ids.size()


# ------------------------------------------------------------------- setup
func _spawn_player_and_dog() -> void:
	cam_rig = CameraRig.new()
	add_child(cam_rig)
	player = Player.new()
	player.name = "Aaron"
	player.position = GameConfig.loc("start")
	actors.add_child(player)
	dog = DogCompanion.new()
	dog.name = "Oz"
	dog.position = GameConfig.loc("start") + Vector3(1.5, 0, 1.0)
	actors.add_child(dog)
	player.bind_camera(cam_rig)
	player.dog = dog
	dog.player = player
	dog.nav_map = world.nav_map
	dog.world_root = actors
	cam_rig.set_target(player, false)
	Wanted.player = player
	Wanted.spawner = self
	Wanted.reset()
	Wanted.enabled = true
	Missions.game = self
	Missions.abort()
	Missions.hooks.clear()
	Wanted.busted.connect(_on_busted)
	Missions.mission_completed.connect(_on_mission_completed)


func _make_car(pos: Vector3, yaw: float, color: Color, car_name: String, owned := false, traffic := false, style := "sedan") -> Vehicle:
	var v := Vehicle.new()
	v.style = style
	v.body_color = color
	v.display_name = car_name
	v.owned = owned
	v.traffic = traffic
	v.graph = world.graph
	v.position = pos
	v.rotation.y = yaw
	if traffic:
		v.enterable = false
		v.owned = true
	actors.add_child(v)
	return v


func _spawn_vehicles() -> void:
	mission_car = _make_car(GameConfig.loc("sedan_home"), PI / 2.0, Color(0.1, 0.22, 0.5), "Gary's Buick", true, false, "buick")
	_make_car(Vector3(18, 0.05, 3.0), -PI / 2.0, Color(0.55, 0.25, 0.15), "Rusty Cutlass", false, false, "cutlass")
	_make_car(Vector3(-8, 0.05, 3.0), -PI / 2.0, Color(0.2, 0.4, 0.3), "Green Sedan")
	_make_car(Vector3(-3.0, 0.05, -30), PI, Color(0.5, 0.12, 0.15), "Maroon Sedan")
	_make_car(Vector3(3.0, 0.05, 25), 0.0, Color(0.45, 0.47, 0.5), "Gray Sedan")
	_make_car(Vector3(57, 0.05, -40), PI, Color(0.7, 0.62, 0.45), "Tan Wagon", false, false, "wagon")
	# traffic starts in the right-hand lane, heading along its road (US rules)
	for spec in [
		[Vector3(62.5, 0.05, 40), 0.0, Color(0.3, 0.3, 0.4), "wagon"],              # northbound
		[Vector3(-62.5, 0.05, -40), PI, Color(0.6, 0.55, 0.2), "buick"],            # southbound
		[Vector3(40, 0.05, -57.5), -PI / 2.0, Color(0.4, 0.2, 0.45), "cutlass"],    # eastbound
		[Vector3(-40, 0.05, 57.5), PI / 2.0, Color(0.25, 0.45, 0.5), "sedan"],      # westbound
	]:
		_make_car(spec[0], spec[1], spec[2], "Traffic", true, true, spec[3])


func _make_ped(id: String, pname: String, role: String, pos: Vector3, shirt: Color, hat := Color(0, 0, 0, 0), patrol := PackedVector3Array()) -> PedNPC:
	var n := PedNPC.new()
	n.npc_id = id
	n.display_name = pname
	n.role = role
	n.shirt = shirt
	n.hat = hat
	n.patrol = patrol
	n.position = pos
	actors.add_child(n)
	return n


func _spawn_npcs() -> void:
	lookout = _make_ped("lookout", "Rick (lookout)", "lookout", GameConfig.loc("lookout"), Color(0.8, 0.45, 0.1), Color(0.1, 0.1, 0.1))
	doris = _make_ped("doris", "Doris", "witness", GameConfig.loc("doris"), Color(0.6, 0.3, 0.6), Color(0.85, 0.85, 0.9))
	johnny = _make_ped("johnny", "Johnny", "johnny", GameConfig.loc("johnny_home"), Color(0.2, 0.3, 0.5))
	_make_ped("dale", "Dale", "ped", Vector3(-50, 0, -7.9), Color(0.25, 0.4, 0.3), Color(0.5, 0.1, 0.1), PackedVector3Array([Vector3(-50, 0, -7.9), Vector3(-12, 0, -7.9)]))
	_make_ped("marge", "Marge", "ped", Vector3(6, 0, 7.8), Color(0.7, 0.3, 0.3), Color(0, 0, 0, 0), PackedVector3Array([Vector3(6, 0, 7.8), Vector3(21, 0, 7.8)]))
	_make_ped("lars", "Lars", "ped", Vector3(-40, 0, 66.5), Color(0.3, 0.3, 0.45), Color(0.2, 0.2, 0.2), PackedVector3Array([Vector3(-40, 0, 66.5), Vector3(40, 0, 66.5)]))
	_make_ped("gladys", "Gladys", "ped", Vector3(8, 0, -7.9), Color(0.5, 0.5, 0.2), Color(0, 0, 0, 0), PackedVector3Array([Vector3(8, 0, -7.9), Vector3(20, 0, -7.9)]))


func _make_interactable(id: String, prompt: String, pos: Vector3, radius := 2.5, hold := 0.0) -> Interactable:
	var it := Interactable.new()
	it.id = id
	it.prompt = prompt
	it.radius = radius
	it.hold_time = hold
	it.position = pos
	actors.add_child(it)
	return it


func _spawn_interactables() -> void:
	var door := _make_interactable("station_door", "Try the Rockin' 101 studio door", GameConfig.loc("station_door"), 3.0)
	door.availability_check = func() -> bool: return Missions.current_step_id() == "door"
	door.triggered.connect(func(_i: Interactable) -> void: hud.show_hint("Locked. Somebody changed the locks."))
	# envelope on a crate in the pawn-shop alley
	envelope_it = _make_interactable("envelope", "Take the envelope", GameConfig.loc("envelope"), 2.4)
	envelope_vis = CharacterBuilder.mesh(envelope_it, CharacterBuilder.box(Vector3(0.45, 0.04, 0.3)), Vector3(0, 0.85, 0), CharacterBuilder.mat(Color(0.95, 0.92, 0.75)))
	CharacterBuilder.label(envelope_it, "$$$", Vector3(0, 1.2, 0), 0.35, Color(0.6, 1, 0.6)).billboard = BaseMaterial3D.BILLBOARD_ENABLED
	envelope_it.blocked_prompt = "Lookout is watching! Press F to send Oz at him"
	envelope_it.availability_check = _envelope_ready
	# Johnny's door
	johnny_it = _make_interactable("johnny_door", "", GameConfig.loc("johnny_door"), 3.5)
	johnny_it.availability_check = _johnny_available
	johnny_it.triggered.connect(_on_johnny_door)
	# fence at the garage (enabled by the job)
	fence_it = _make_interactable("fence", "Sell the goods to Big Ed's cousin", GameConfig.loc("garage_fence"), 3.0)
	fence_it.active = false
	# Invisible doorway interaction, enabled only for the current pickup.
	job_it = _make_interactable("job_item", "", Vector3.ZERO, 2.6, GameConfig.JOB_HOLD_SECONDS)
	job_it.active = false
	job_it.availability_check = func() -> bool: return Missions.current_step_id() == "steal"


func _envelope_ready() -> bool:
	if envelope_taken or Missions.current_step_id() != "grab":
		return false
	return lookout.is_distracted() and lookout.global_position.distance_to(GameConfig.loc("envelope")) > 5.5


func _johnny_available() -> bool:
	if Missions.current_step_id() == "deliver":
		johnny_it.prompt = "Give Johnny $%d" % GameConfig.PAYMENT_DUE
		return true
	if Missions.is_active():
		return false
	johnny_it.prompt = "Chip in $%d for Johnny's chair" % GameConfig.QUICK_CONTRIBUTION
	return Economy.cash >= GameConfig.QUICK_CONTRIBUTION and Economy.fund < GameConfig.FUND_GOAL


func _on_johnny_door(_i: Interactable) -> void:
	if Missions.current_step_id() == "deliver":
		return  # the mission hook handles the payment
	var paid := Economy.contribute(GameConfig.QUICK_CONTRIBUTION)
	if paid > 0:
		SaveManager.save_game()
		Missions.say([["Johnny", "Another $%d. You're a good friend. A terrible criminal, but good friend." % paid]])


# -------------------------------------------------------------------- hooks
func _register_hooks() -> void:
	Missions.register_hook("oz_wander", func() -> void: dog.wait_at(GameConfig.loc("oz_wander")))
	Missions.register_hook("reset_car", _reset_mission_car)
	Missions.register_hook("reset_pawn", _reset_pawn)
	Missions.register_hook("envelope_taken", _envelope_taken)
	Missions.register_hook("pay_due", _pay_due)
	Missions.register_hook("spawn_job_item", _spawn_job_item)
	Missions.register_hook("job_item_taken", _job_item_taken)
	Missions.register_hook("enable_fence", func() -> void: fence_it.active = true)
	Missions.register_hook("pay_job", func() -> void: fence_it.active = false)
	Missions.mission_failed.connect(func(_id: String, _r: String) -> void: _clear_job_props())


func _reset_mission_car() -> void:
	if mission_car.driver == null:
		mission_car.reset_home()


func _reset_pawn() -> void:
	lookout.reset_state()
	doris.reset_state()
	envelope_taken = false
	envelope_vis.visible = true


func _envelope_taken() -> void:
	envelope_taken = true
	envelope_vis.visible = false
	Economy.add_cash(GameConfig.ENVELOPE_CASH)
	hud.show_hint("+$%d crooked promo cash" % GameConfig.ENVELOPE_CASH)
	Wanted.commit_crime("robbery", GameConfig.loc("envelope"), true)
	doris.start_call()


func _pay_due() -> void:
	var paid := Economy.contribute(GameConfig.PAYMENT_DUE)
	hud.show_hint("$%d to Johnny's chair fund" % paid)


func _spawn_job_item() -> void:
	job_spot = GameConfig.JOB_SPOTS[0]
	if Missions.active.has("spot"):
		job_spot = Missions.active["spot"]
	job_it.position = job_spot["pos"]
	job_it.prompt = "Hold E: steal the %s" % job_spot["label"]
	job_it.active = true


func _job_item_taken() -> void:
	job_it.active = false
	Wanted.commit_crime("theft_job", job_it.global_position)


func _clear_job_props() -> void:
	job_it.active = false
	fence_it.active = false


func _on_mission_completed(id: String) -> void:
	_clear_job_props()
	if id == "past_due":
		hud.show_hint("Press J to ask Johnny for more work")


func start_job() -> void:
	if not Missions.completed.has("past_due"):
		hud.show_hint("Johnny's busy. Finish the first job.")
		return
	if Missions.is_active():
		hud.show_hint("Finish what you're doing first.")
		return
	var spot: Dictionary = GameConfig.JOB_SPOTS[randi() % GameConfig.JOB_SPOTS.size()]
	var payout := randi_range(GameConfig.JOB_PAYOUT_MIN, GameConfig.JOB_PAYOUT_MAX)
	Missions.start(MissionData.make_job(spot, payout))


# --------------------------------------------------------------------- UI
func _build_ui() -> void:
	hud = Hud.new()
	add_child(hud)
	hud.bind(player, cam_rig, dog)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.resume_requested.connect(_toggle_pause)
	if OS.has_feature("web"):
		var lock_watch = PointerLock.new()
		lock_watch.released.connect(_on_browser_release)
		add_child(lock_watch)
	pause_menu.checkpoint_requested.connect(_restart_checkpoint)
	pause_menu.unstick_requested.connect(_unstick)
	pause_menu.quit_requested.connect(_quit_to_title)
	music = AudioStreamPlayer.new()
	music.stream = AudioGen.music()
	music.volume_db = MUSIC_DB
	music.autoplay = true
	add_child(music)
	player.vehicle_changed.connect(_on_vehicle_changed)


func _on_vehicle_changed(seated: bool) -> void:
	if not seated:
		hud.overlay.radio = null
		if radio != null:
			# Stop immediately, but keep the driver's saved power preference.
			radio.persist = false
			radio.set_enabled(false)
			radio.remove_from_group("radio")
			radio.set_process_unhandled_input(false)
			radio.queue_free()
			radio = null
		return
	if radio != null:
		return
	if not _car_comment_done and not Missions.is_active():
		_car_comment_done = Missions.say_if_quiet("Aaron", MissionData.aaron_text("interaction.car"))
	radio = RadioPlayer.new()
	radio.name = "Radio"
	add_child(radio)
	radio.state_changed.connect(_on_radio_state)
	hud.overlay.radio = radio
	radio.start(GameConfig.radio_autostart())


## The generated score is the fallback bed; it is muted while the live station plays.
func _on_radio_state(s: int) -> void:
	var live := s == RadioPlayer.State.PLAYING or s == RadioPlayer.State.BUFFERING
	music.volume_db = -80.0 if live else MUSIC_DB


func _start_game() -> void:
	var start_pos := GameConfig.loc("start")
	if GameConfig.start_mode == "continue" and SaveManager.load_game():
		start_pos = SaveManager.spawn
	else:
		Economy.reset()
		Missions.completed.clear()
		SaveManager.arsenal.clear()
	player.teleport_to(start_pos)
	dog.place_near(start_pos)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Missions.completed.has("past_due"):
		hud.show_hint("Free roam. Press J to ask Johnny for work.")
	else:
		Missions.start(MissionData.PAST_DUE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if OS.has_feature("web") and PointerLock.just_released():
			return
		if player.cancel_wheel():
			return
		_toggle_pause()
	elif event.is_action_pressed("call_johnny") and not get_tree().paused:
		start_job()


func _on_browser_release() -> void:
	if not get_tree().paused:
		player.cancel_wheel()
		_toggle_pause()


func _toggle_pause() -> void:
	var p := not get_tree().paused
	get_tree().paused = p
	pause_menu.visible = p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED


func _unstick() -> void:
	_reset_mission_car_forced()
	_toggle_pause()
	hud.show_hint("Gary's Buick is back on its street")


func _reset_mission_car_forced() -> void:
	if mission_car.driver != null:
		mission_car.reset_to_road()
	else:
		mission_car.reset_home()


func _quit_to_title() -> void:
	if Wanted.heat == 0 and player.in_vehicle == null:
		SaveManager.spawn = player.global_position + Vector3(0, 0.1, 0)
	SaveManager.save_game()
	get_tree().paused = false
	Wanted.reset()
	Missions.abort()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


# ------------------------------------------------- arrest / checkpoint flow
func _on_busted() -> void:
	if _busted_lock:
		return
	_busted_lock = true
	player.input_enabled = false
	hud.fade_to(1.0, 0.6)
	hud.show_banner("BUSTED", "")
	await get_tree().create_timer(1.4).timeout
	var spawn: Variant = Missions.on_arrest()
	var loss := Economy.apply_arrest_penalty()
	var back: Vector3 = spawn if spawn != null else GameConfig.loc("safehouse")
	_respawn(back)
	hud.show_banner("BUSTED", "Fined $%d. %s" % [loss, "Back to the last checkpoint." if spawn != null else "Released near the garage."])
	SaveManager.save_game()
	hud.fade_to(0.0, 0.8)
	player.input_enabled = true
	_busted_lock = false


func _restart_checkpoint() -> void:
	var spawn: Variant = Missions.restore_checkpoint()
	_respawn(spawn if spawn != null else GameConfig.loc("safehouse"))
	_toggle_pause()


## Safe respawn: leaves any car, clears police, moves Oz next to Aaron and
## returns the story car to its street so a mission can never lose its vehicle.
func _respawn(pos: Vector3) -> void:
	Wanted.reset()
	player.teleport_to(pos)
	dog.place_near(pos)
	if Missions.current_step_id() in ["travel", "move", "look", "oz", "door", "call", "distract"]:
		_reset_mission_car()
	cam_rig.yaw = 0.0
	cam_rig.set_target(player, false)


# ------------------------------------------------------- police spawning
func spawn_police_car() -> void:
	var g := world.graph
	var id := g.far_end(player.global_position, GameConfig.UNIT_MIN_SPAWN_DISTANCE)
	var pos := g.node_pos(id)
	var dir := g.neighbor_toward_center(id) - pos
	dir.y = 0
	var car := PoliceCar.new()
	car.graph = g
	car.position = pos + Vector3(0, 0.1, 0)
	car.rotation.y = atan2(-dir.x, -dir.z)
	actors.add_child(car)


func spawn_officer(pos: Vector3) -> void:
	var o := PoliceOfficer.new()
	o.nav_map = world.nav_map
	var p := pos
	if world.nav_map.is_valid():
		p = NavigationServer3D.map_get_closest_point(world.nav_map, pos)
	o.position = p + Vector3(0, 0.1, 0)
	actors.add_child(o)
