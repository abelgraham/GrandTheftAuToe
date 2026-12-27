extends Node3D
const PointerLock := preload("res://scripts/ui/web_pointer_lock.gd")
const GunStoreInterior := preload("res://scripts/world/gun_store_interior.gd")
const ShopMenu := preload("res://scripts/ui/shop_menu.gd")
## Game root: builds the district, spawns actors, wires missions/police/UI together.

var world: WorldBuilder
var player: Player
var dog: DogCompanion
var cam_rig: CameraRig
var hud: Hud
var pause_menu: PauseMenu
var results: ResultScreen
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
var shop_menu: CanvasLayer
var interior_id := ""        # building the player is inside ("" = outside)
var _transition := false     # a door fade is running


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON  # story world only (see Boot)
	actors = Node3D.new()
	actors.name = "Actors"
	add_child(actors)
	WorldBuilder.story_bank = true
	WorldBuilder.story_interiors = true
	world = WorldBuilder.new()
	world.name = "World"
	add_child(world)
	world.build()
	var lights := TrafficLights.new()
	add_child(lights)
	lights.setup(world.graph)
	_spawn_player_and_dog()
	player.home_spot = player.global_position
	for spec in SouthMetro.PARKED:
		var air := Aircraft.new(spec[0])
		air.position = spec[1]
		air.rotation.y = spec[2]
		add_child(air)
	var fraud := FraudStory.new()
	add_child(fraud)
	fraud.setup(self)
	var security := AirportSecurity.new()
	add_child(security)
	security.setup(self)
	ModLoader.start(self)
	_prewarm_police()
	_spawn_vehicles()
	# every parked car in the world becomes drivable as the player comes up to it (story only)
	var scenery := preload("res://scripts/world/scenery_cars.gd").new()
	scenery.name = "SceneryCars"
	add_child(scenery)
	scenery.setup(world, player, actors)
	_spawn_npcs()
	# Ambient named pedestrians (story world only; never touches the story peds above).
	var crowd := AmbientCrowd.new()
	crowd.name = "AmbientCrowd"
	add_child(crowd)
	crowd.setup(player, actors)
	_spawn_interactables()
	_register_hooks()
	_build_ui()
	_setup_buildings()
	_setup_markers()
	_start_game()
	aaron_home = preload("res://scripts/world/aaron_home.gd").new()
	aaron_home.name = "AaronHome"
	add_child(aaron_home)
	aaron_home.setup(self)
	add_child(preload("res://scripts/core/banter.gd").new())   # flavour chatter
	var mods := preload("res://scripts/ui/mod_menu.gd").new()   # F12
	mods.name = "ModMenu"
	mods.game = self
	add_child(mods)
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
	Wanted.state_changed.connect(_police_warning)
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
	if traffic:
		v.seat_occupant(int(pos.x * 31.0 + pos.z * 17.0))   # a visible driver: carjackable
	return v


## Ambient traffic very rarely turns out to be a supercar (about 1 in 14 cars) or a muscle car (1 in 9).
func _rare_super(style: String) -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var r := rng.randf()
	if r < 0.07:
		return "gt"
	if r < 0.07 + 0.11:
		return "muscle"
	return style


func _spawn_vehicles() -> void:
	mission_car = _make_car(GameConfig.loc("sedan_home"), PI / 2.0, Color(0.1, 0.22, 0.5), "Corey's Buick", true, false, "buick")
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
		var st := _rare_super(spec[3])
		_make_car(spec[0], spec[1], SupercarKit.paint_for(st, randi()) if SupercarKit.is_super(st) else spec[2], "Traffic", true, true, st)
	# showroom spot on the street south of the pawn shop, a short walk from the start: a STRATA
	# Corsa supercar to try. Free to take (it is the dealer's demo car, not a crime).
	var demo := _make_car(Vector3(-44, 0.05, 3.0), -PI / 2.0, SupercarKit.paint_for("gt", 0), "STRATA Corsa", true, false, "gt")
	demo.name = "ShowroomGT"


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
	it.name = id
	it.prompt = prompt
	it.radius = radius
	it.hold_time = hold
	it.position = pos
	actors.add_child(it)
	return it


## Cold on Arrival: the vendor at The Clearing offers the favor once (never again after it pays out).
func _setup_vendor() -> void:
	var pos := GameConfig.loc("cold_vendor")
	vendor_it = _make_interactable("cold_vendor", "Talk to the vendor", pos, 3.0)
	var body := CharacterBuilder.build_person(Color(0.8, 0.25, 0.2), Color(0.2, 0.22, 0.3), Color(0.15, 0.3, 0.2), Color(0.9, 0.72, 0.6), 4242, "ped")
	body.rotation.y = PI   # faces the road
	vendor_it.add_child(body)
	preload("res://scripts/gfx/anim_life.gd").give(body, "vendor")
	CharacterBuilder.label(vendor_it, "VENDOR", Vector3(0, 2.4, 0), 0.4, Color(1, 0.9, 0.5)).billboard = BaseMaterial3D.BILLBOARD_ENABLED
	vendor_it.availability_check = func() -> bool:
		return Missions.completed.has("past_due") and not Missions.completed.has("cold_arrival") and not Missions.is_active()
	vendor_it.triggered.connect(func(_i: Interactable) -> void:
		_carrying_order = false
		Missions.start(MissionData.make_favor("cold_arrival"))
		hud.show_hint("Favor: Cold on Arrival"))


## Hot Hands Delivery: Johnny offers the Rockville run once (never again after it pays out).
func _setup_hot_hands() -> void:
	hot_it = _make_interactable("hot_hands_offer", "Ask Johnny about the hotdish order", GameConfig.loc("johnny_door") + Vector3(-2.2, 0, 0), 2.2)
	hot_it.availability_check = func() -> bool:
		return Missions.completed.has("past_due") and not Missions.completed.has("hot_hands") and not Missions.is_active()
	hot_it.triggered.connect(func(_i: Interactable) -> void:
		_carrying_order = false
		Missions.start(MissionData.make_favor("hot_hands"))
		hud.show_hint("Favor: Hot Hands Delivery (Rockville)"))


func _hot_at_bar() -> void:
	_carrying_order = false   # handed over; eating is no longer a problem
	_cheeto_says("cheeto.hotdish", "Hotdish! Johnny sent you? Co-op's got his envelope.")
	Missions.say_if_quiet("Oz", NpcLines.pick("oz.rockville")["text"])


## The vendor remarks on the route the first time the player is on a bridge with the order.
func _cold_route_comment() -> void:
	if not _carrying_order or _cold_comment_done or not TownLayout.on_bridge(player.global_position):
		return
	_cold_comment_done = true
	var north: bool = absf(player.global_position.z - float(TownLayout.BRIDGE_Z[1])) < 10.0
	hud.show_subtitle("Vendor", "North bridge? Scenic. It'd better still be hot." if north else "Veterans bridge, the sensible way. Mind the ice.", 4.0)


func _spawn_interactables() -> void:
	if not has_node("AmbientMotion"):
		var motion: Node3D = preload("res://scripts/world/ambient_motion.gd").new()
		motion.name = "AmbientMotion"
		motion.set("rooms", world.interiors)
		add_child(motion)
	_setup_vendor()
	_setup_hot_hands()
	var door := _make_interactable("station_door", "Try the Rockin' 101 studio door", GameConfig.loc("station_door"), 3.0)
	door.availability_check = func() -> bool: return Missions.current_step_id() == "door"
	door.triggered.connect(func(_i: Interactable) -> void:
		UbcDriver.play(player.model, "Interact")   # rattles the handle
		hud.show_hint("Locked. Somebody changed the locks."))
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
	return Economy.chair_quest and Economy.cash >= GameConfig.QUICK_CONTRIBUTION and Economy.fund < GameConfig.FUND_GOAL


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
	Economy.changed.connect(func() -> void:
		if Missions.current_step_id() in ["curds_enter", "curds_buy"] and Economy.cash < 6 and not _carrying_curds:
			Missions.fail("You can't afford the curds any more."))
	Missions.mission_started.connect(func(_id: String) -> void: _cancel_rooster())
	Missions.mission_failed.connect(func(_id: String, _r: String) -> void: _cancel_rooster())
	Missions.register_hook("curds_delivered", func() -> void: _carrying_curds = false)
	Missions.mission_failed.connect(func(_id: String, _r: String) -> void: _carrying_curds = false)
	Missions.mission_completed.connect(func(_id: String) -> void: _carrying_curds = false)
	Missions.register_hook("cold_delivered", func() -> void: _carrying_order = false)
	Missions.register_hook("hot_at_bar", _hot_at_bar)
	Missions.register_hook("hot_got_envelope", func() -> void:
		hud.show_hint("Co-op cash envelope in hand. Take it back to Johnny.")
		Missions.say_if_quiet("Oz", "I smelled curds. Back to St. Cloud then, or what?"))
	Missions.mission_failed.connect(func(_id: String, _r: String) -> void: _carrying_order = false)
	Missions.mission_completed.connect(func(id: String) -> void:
		_carrying_order = false
		if id == "cold_arrival" or id == "hot_hands":
			Missions.completed[id] = true   # one payout only; saved with the other completions
			SaveManager.save_game())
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
	if _rooster_kept:
		# The alternate ending: the envelope money stays in Aaron's pocket. No payment, no bonus.
		_rooster_kept = false
		hud.show_hint("You kept the $%d. Johnny kept a rubber rooster." % GameConfig.PAYMENT_DUE)
		return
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


func _on_result_banner(title: String, sub: String) -> void:
	# Results card for finished missions/jobs ("Title  +$N" is the banner's own format).
	if title != "MISSION COMPLETE" and title != "JOB DONE":
		return
	var parts := sub.rsplit("  +$", true, 1)
	results.show_mission(title, parts[0], int(parts[1]) if parts.size() > 1 else 0, Economy.cash, Economy.show_ratio())


func _on_mission_completed(id: String) -> void:
	_clear_job_props()
	if id.begins_with("job_"):
		Missions.say([["Johnny", NpcLines.pick("johnny.react")["text"]]])
	elif id == "cold_arrival":
		Missions.say([["Vendor", NpcLines.pick("vendor.thanks")["text"]]])
	elif id == "hot_hands":
		Missions.say([["Johnny", "Cheeto's envelope, all there. Rockville treats you well."]])
	if id == "past_due":
		hud.show_hint("Press J to ask Johnny for more work")


# ------------------------------------------------------- rubber rooster (alternate ending)
func _rooster_available() -> bool:
	return Missions.current_step_id() == "deliver" and not _rooster_busy and not _rooster_kept \
		and player.in_vehicle == null and player.input_enabled and interior_id == "" \
		and player.global_position.distance_to(johnny.global_position) < 9.0


func _exit_tree() -> void:
	WorldBuilder.story_bank = false   # online worlds built later keep the solid bank (server footprints)
	WorldBuilder.story_interiors = false


func _process(_delta: float) -> void:
	_cold_route_comment()
	_update_bar_presence()
	if johnny == null:
		return
	if _rooster_tag == null:
		_rooster_tag = CharacterBuilder.label(johnny, "[T] Toss rubber rooster\n(keep the money, no payment)", Vector3(0, 2.8, 0), 0.26, Color(1.0, 0.7, 0.3))
		_rooster_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_rooster_tag.visible = false
	_rooster_tag.visible = _rooster_available()


func _toss_rooster() -> void:
	if not _rooster_available():
		return
	_rooster_busy = true
	var rooster := _build_rooster()
	_rooster_node = rooster
	add_child(rooster)
	var from: Vector3 = player.global_position + Vector3(0, 1.4, 0)
	var to: Vector3 = johnny.global_position + Vector3(0, 1.9, 0)
	rooster.global_position = from
	hud.show_hint("You wind up...")
	var tw := create_tween()
	_rooster_tween = tw
	tw.tween_method(func(t: float) -> void:
		var p := from.lerp(to, t)
		p.y += sin(t * PI) * 2.2   # a visible arc
		rooster.global_position = p
		rooster.rotation.z = t * TAU * 2.0
		rooster.rotation.y = t * 3.0, 0.0, 1.0, 0.9)
	tw.tween_callback(func() -> void: _rooster_lands(rooster))


func _build_rooster() -> Node3D:
	var r := Node3D.new()
	r.name = "RubberRooster"
	var body := CharacterBuilder.mat(Color(0.95, 0.75, 0.1), 0.6)
	CharacterBuilder.mesh(r, CharacterBuilder.sphere(0.2), Vector3.ZERO, body)
	CharacterBuilder.mesh(r, CharacterBuilder.sphere(0.12), Vector3(0, 0.2, -0.1), body)
	CharacterBuilder.mesh(r, CharacterBuilder.box(Vector3(0.04, 0.1, 0.14)), Vector3(0, 0.34, -0.1), CharacterBuilder.mat(Color(0.9, 0.1, 0.1), 0.6))
	CharacterBuilder.mesh(r, CharacterBuilder.box(Vector3(0.05, 0.04, 0.1)), Vector3(0, 0.2, -0.24), CharacterBuilder.mat(Color(1.0, 0.5, 0.1), 0.6))
	CharacterBuilder.mesh(r, CharacterBuilder.box(Vector3(0.04, 0.2, 0.12)), Vector3(0, 0.1, 0.22), CharacterBuilder.mat(Color(0.85, 0.3, 0.1), 0.6))
	return r


## Drops an in-flight toss without any effect (E, restart, arrest or a new mission during the arc).
func _cancel_rooster() -> void:
	if _rooster_tween != null and _rooster_tween.is_valid():
		_rooster_tween.kill()
	_rooster_tween = null
	if _rooster_node != null and is_instance_valid(_rooster_node) and _rooster_node.get_parent() == self:
		_rooster_node.queue_free()
	_rooster_node = null
	_rooster_busy = false
	_rooster_kept = false
	Missions.skip_reward = false


func _rooster_lands(rooster: Node3D) -> void:
	_rooster_tween = null
	_rooster_node = null
	if Missions.current_step_id() != "deliver" or _rooster_kept:
		# the delivery was settled some other way while the rooster was in the air
		rooster.queue_free()
		_rooster_busy = false
		return
	# harmless squawk and a flinch; the rooster ends up on Johnny's head
	rooster.get_parent().remove_child(rooster)
	johnny.add_child(rooster)
	rooster.position = Vector3(0, 2.05, 0)
	rooster.rotation = Vector3.ZERO
	var squawk := AudioStreamPlayer3D.new()
	squawk.stream = AudioGen.bark()
	squawk.pitch_scale = 2.4
	squawk.volume_db = -4.0
	rooster.add_child(squawk)
	squawk.play()
	var flinch := create_tween()
	flinch.tween_property(johnny.model, "rotation:z", 0.35, 0.12)
	flinch.tween_property(johnny.model, "rotation:z", -0.25, 0.12)
	flinch.tween_property(johnny.model, "rotation:z", 0.0, 0.2)
	_rooster_kept = true
	Missions.skip_reward = true   # no bonus on top of the money Aaron already holds
	Missions.override_say = [
		["Johnny", "AAAARGH! Is that a ROOSTER?!"],
		["Aaron", "It's rubber. Mostly."],
		["Johnny", "Keep the money! Just... take the bird off my head."],
		["Johnny", "Ring me (J) when you want more work. And bring NO poultry."],
	]
	Missions.notify("interact:johnny_door")
	_rooster_busy = false
	hud.show_hint("SQUAWK! Johnny wears a rubber rooster now.")


func start_job() -> void:
	if not Missions.completed.has("past_due"):
		if Missions.is_active():
			hud.show_hint("Finish what you're doing first.")
		else:
			Missions.start(MissionData.PAST_DUE)
		return
	if Missions.is_active():
		hud.show_hint("Finish what you're doing first.")
		return
	# Johnny rotates: odd job, then the three side jobs (curds, hold-up, getaway), then repeat.
	var pick := _job_rotation % (MissionData.SIDE_JOBS.size() + 1)
	if pick > 0:
		var kind: String = MissionData.SIDE_JOBS[pick - 1]
		if kind == "hold_up" and not player.owns_any_gun():
			hud.show_hint("Johnny: \"You need a gun for that one. Walleye Arms.\" Press J for a different job.")
			_job_rotation += 1
			return
		if kind == "curds_run" and (Economy.cash < 6 or SaveManager.weight >= GameConfig.WEIGHT_MAX - 0.001):
			hud.show_hint("Johnny: \"You can't even afford a basket, or you're too stuffed. Ask again.\"")
			_job_rotation += 1   # skip it cleanly; the next J offers the next job
			return
		_job_rotation += 1
		_carrying_curds = false
		Missions.start(MissionData.make_side_job(kind))
		hud.show_hint("Job: %s" % Missions.active["title"])
		return
	_job_rotation += 1
	var spot: Dictionary = GameConfig.JOB_SPOTS[randi() % GameConfig.JOB_SPOTS.size()]
	var payout := randi_range(GameConfig.JOB_PAYOUT_MIN, GameConfig.JOB_PAYOUT_MAX)
	Missions.start(MissionData.make_job(spot, payout))


# ------------------------------------------------------------ enterable buildings
## Every entry of GameConfig.BUILDINGS gets an interior room far outside the district, a door, an
## exit and a counter. The kind picks the room dressing and the menu logic.
const FoodInterior := preload("res://scripts/world/food_interior.gd")
const Robbery := preload("res://scripts/world/robbery.gd")
const Favors := preload("res://scripts/world/favors.gd")
var aaron_home: Node3D
var _interiors := {}   # building id -> interior root node
var robbery: Node
var bank_job: BankRobbery
var favors: Node
var _rooster_kept := false     # the slapstick alternate Past Due ending was chosen
var _rooster_busy := false
var _rooster_tag: Label3D
var _rooster_tween: Tween
var _rooster_node: Node3D
var _job_rotation := 0
var _stand_msec := -10000
var _carrying_order := false   # Cold on Arrival hotdish, not yet eaten
var _cold_comment_done := false
var vendor_it: Interactable
var hot_it: Interactable
var _carrying_curds := false   # the Curds Run delivery, not yet eaten


func _setup_buildings() -> void:
	shop_menu = ShopMenu.new()
	add_child(shop_menu)
	shop_menu.closed.connect(func() -> void: player.input_enabled = not player.seated)
	shop_menu.purchased.connect(_on_purchased)
	player.remark.connect(func(t: String) -> void: hud.show_hint(t))
	for id in GameConfig.BUILDINGS:
		_setup_building(id)
	_setup_bar()
	favors = Favors.new()
	favors.name = "Favors"
	add_child(favors)
	favors.setup(self)
	robbery = Robbery.new()
	robbery.name = "Robbery"
	add_child(robbery)
	robbery.setup(self)
	bank_job = BankRobbery.new()
	bank_job.name = "BankRobbery"
	add_child(bank_job)
	bank_job.setup(self)
	Wanted.heat_changed.connect(func(level: int) -> void:
		if level > 0 and interior_id != "":
			hud.show_hint("Cops outside! The clerk shoves you out the door.")
			_force_exit())


func _setup_building(id: String) -> void:
	var b: Dictionary = GameConfig.BUILDINGS[id]
	var origin: Vector3 = b["origin"]
	var guns: bool = b["kind"] == "guns"
	var interior: Node3D = GunStoreInterior.build() if guns else FoodInterior.build(id)
	interior.position = origin
	add_child(interior)
	_interiors[id] = interior
	var exit_local: Vector3 = GunStoreInterior.EXIT_LOCAL if guns else FoodInterior.EXIT_LOCAL
	var counter_local: Vector3 = GunStoreInterior.COUNTER_LOCAL if guns else FoodInterior.COUNTER_LOCAL
	_setup_walk_in_counter(id, guns)
	# you just walk in and order; the old back room opens only while Johnny's hold-up job needs it
	var door := _make_interactable(id + "_door", "Slip into %s's back room" % b["name"], b["door"], 2.6)
	door.availability_check = func() -> bool: return interior_id == "" and Wanted.heat == 0 and Missions.current_step_id() == "hold_rob"
	door.triggered.connect(func(_i: Interactable) -> void:
		UbcDriver.play(player.model, "Interact")
		_enter_building(id))
	var leave := _make_interactable(id + "_exit", "Leave %s" % b["name"], origin + exit_local, 1.7)
	leave.triggered.connect(func(_i: Interactable) -> void:
		UbcDriver.play(player.model, "Interact")
		_leave_building())
	if not guns:
		for j in FoodInterior.STOOLS.size():
			var stool := _make_interactable("%s_stool_%d" % [id, j], "Sit at the counter", origin + (FoodInterior.STOOLS[j] as Vector3) + Vector3(0, 0, 0.8), 0.9)
			stool.availability_check = func() -> bool: return interior_id == id and not player.seated and not shop_menu.visible
			var jj := j
			stool.triggered.connect(func(_i: Interactable) -> void: _sit(id, jj))
	var counter := _make_interactable(id + "_counter", "Browse the guns" if guns else "Order at the counter", origin + counter_local, 2.6)
	counter.availability_check = func() -> bool: return interior_id == id and not shop_menu.visible and not _robbery_active(id)
	counter.triggered.connect(func(_i: Interactable) -> void: open_shop(id))


## The counter inside the building that already stands in the open world: order without any door prompt or fade.
func _setup_walk_in_counter(id: String, guns: bool) -> void:
	var rooms: Interiors = world.interiors
	if rooms == null:
		return
	var door: Vector3 = GameConfig.BUILDINGS[id]["door"]
	for site: Dictionary in rooms.sites:
		if rooms.distance_to_site(site, door) > 3.0:
			continue
		var centre: Vector3 = (site["xf"] as Transform3D) * Vector3(0, 0, 0)
		var reach := minf(float(site["lat"]), float(site["depth"])) * 0.5
		var counter := _make_interactable(id + "_walkin_counter", "Browse the guns" if guns else "Order food", centre, maxf(reach, 3.5))
		var room := site
		var was := [false]
		counter.availability_check = func() -> bool:
			# asked every frame: walking in off the street counts as entering the shop (missions listen for it)
			var here := rooms.inside(room, player.global_position)
			if here and not was[0]:
				Missions.notify("entered:" + id)
			was[0] = here
			return here and not shop_menu.visible
		counter.triggered.connect(func(_i: Interactable) -> void: open_shop(id, true))
		return
	push_warning("No walk-in room found for " + id)


# --------------------------------------------------- Stoney's Bar and Grill (seamless building)
var bar: WalkInBuilding
var _in_bar := false
var _bar_seat := -1
var drunk_fx: CanvasLayer


## Walk-in building: no fade or teleport. Presence is derived from the player's position every frame,
## so arrests, respawns and teleports can never leave the state stale.
func _setup_bar() -> void:
	bar = world.get_extra("stoneys") as WalkInBuilding
	if bar == null:
		return
	drunk_fx = load("res://scripts/ui/drunk_fx.gd").new()
	add_child(drunk_fx)
	player.drunk_changed.connect(func(l: float) -> void: drunk_fx.set_level(l))
	var order := _make_interactable("stoneys_counter", "Order at the bar", bar.local_to_world(bar.anchors["counter"]), 2.4)
	order.availability_check = func() -> bool: return _in_bar and not shop_menu.visible and not player.seated
	order.triggered.connect(func(_i: Interactable) -> void: open_bar())
	var stools: Array = bar.anchors["stools"]
	for j in stools.size():
		var s: Vector3 = stools[j]
		var st := _make_interactable("stoneys_stool_%d" % j, "Sit at the bar", bar.local_to_world(Vector3(s.x, 0, s.z + 0.8)), 0.9)
		st.availability_check = func() -> bool: return _in_bar and not player.seated and not shop_menu.visible
		var jj := j
		st.triggered.connect(func(_i: Interactable) -> void: _sit_bar(jj))


func _update_bar_presence() -> void:
	if bar == null or player == null:
		return
	var inside := player.in_vehicle == null and bar.contains(player.global_position)
	if inside == _in_bar:
		return
	_in_bar = inside
	bar.roof.visible = not inside
	player.combat_locked = inside or interior_id != ""
	if inside:
		hud.show_hint("Stoney's Bar and Grill. Order at the bar, or take a stool.")
		_cheeto_says("cheeto.greet", "Hey there. Grab a stool, I'm Cheeto.")
		Missions.notify("entered:stoneys")
	else:
		if shop_menu.visible:
			shop_menu.close_menu()
		_bar_seat = -1


func _cheeto_says(category: String, fallback: String) -> void:
	var line := NpcLines.pick(category)
	hud.show_subtitle("Cheeto", line["text"] if line["text"] != "" else fallback, 3.2)


func open_bar() -> void:
	if not _in_bar or shop_menu.visible:
		return
	if Wanted.heat > 0:
		_cheeto_says("cheeto.wanted", "Not with the cops circling, pal. Sit tight or go out the back, there is no back.")
		return
	shop_menu.setup(BarShop.title("stoneys"), BarShop.blurb("stoneys"), "What'll it be?",
		BarShop.catalog("stoneys"), BarShop.status.bind("stoneys"), BarShop.buy.bind("stoneys"))
	player.input_enabled = false
	player.velocity = Vector3.ZERO
	shop_menu.open_menu()
	if player.drunk >= BarShop.CUT_OFF:
		_cheeto_says("cheeto.last_call", "Water and coffee for you, bud.")
	elif player.drunk > 0.3:
		_cheeto_says("cheeto.drunk", "You doing okay there, Aaron?")


func _sit_bar(stool: int) -> void:
	if not _in_bar or player.seated or _transition or Time.get_ticks_msec() - _stand_msec < 500:
		return
	var s: Vector3 = (bar.anchors["stools"] as Array)[stool]
	_bar_seat = stool
	player.seated = true
	player.velocity = Vector3.ZERO
	player.teleport_to(bar.local_to_world(Vector3(s.x, 0.0, s.z + 0.05)))
	player.model.rotation.y = bar.yaw_facing(Vector3(0, 0, -1))
	player.model.position.y = -0.27
	CharacterBuilder.seat_pose(player.model)
	cam_rig.yaw = player.model.rotation.y
	player.prompt = ""
	player.prompt_changed.emit("")
	open_bar()
	hud.show_hint("Seated. Press E to stand up.")


func _on_bar_purchase(result: Dictionary) -> void:
	var alcohol := float(result.get("alcohol", 0.0))
	if alcohol > 0.0:
		player.add_drunk(alcohol)
		_cheeto_says("cheeto.serve", "There you go.")
	else:
		_cheeto_says("cheeto.thanks", "Good call.")
	var sober := float(result.get("sober", 0.0))
	if sober > 0.0:
		player.sober_up(sober)
	shop_menu.close_menu()
	player.start_eating(str(result["name"]), float(result["gain"]))
	hud.show_hint("%s.%s" % [result["name"], " Aaron sways." if player.drunk > 0.5 else ""])


## Direction pointing from the door out into the street (-Z unless the entry says otherwise).
func _door_out(id: String) -> Vector3:
	return GameConfig.BUILDINGS[id].get("out", Vector3(0, 0, -1))


func _door_exit_pos(id: String) -> Vector3:
	return (GameConfig.BUILDINGS[id]["door"] as Vector3) + Vector3(0, 0.1, 0) + _door_out(id) * 0.4


func _out_yaw(id: String) -> float:
	var o := _door_out(id)
	return atan2(-o.x, -o.z)


func _enter_building(id: String) -> void:
	if _transition or interior_id != "" or Wanted.heat > 0 or player.in_vehicle != null:
		return
	_transition = true
	player.input_enabled = false
	hud.fade_to(1.0, 0.25)
	await get_tree().create_timer(0.3).timeout
	var b: Dictionary = GameConfig.BUILDINGS[id]
	interior_id = id
	dog.wait_at((b["door"] as Vector3) + _door_out(id) * 1.5 + Vector3(2.5, 0, 0))
	player.teleport_to((b["origin"] as Vector3) + (b["inside"] as Vector3))
	player.model.rotation.y = 0.0   # facing -Z, into the shop
	player.combat_locked = true
	cam_rig.yaw = 0.0
	cam_rig.set_target(player, false)
	hud.show_hint("%s. Talk to the clerk at the counter, or leave through the door." % b["name"])
	hud.fade_to(0.0, 0.25)
	player.input_enabled = true
	_transition = false
	Missions.notify("entered:" + id)


func _leave_building() -> void:
	if _transition or interior_id == "":
		return
	_transition = true
	player.input_enabled = false
	shop_menu.close_menu()
	player.input_enabled = false
	hud.fade_to(1.0, 0.25)
	await get_tree().create_timer(0.3).timeout
	_exit_now()
	hud.fade_to(0.0, 0.25)
	player.input_enabled = true
	_transition = false


## Instant exit with no fade; shared by the door, arrest, cops and respawn so the interior
## state can never outlive a teleport.
func _exit_now() -> void:
	var id := interior_id
	if id == "":
		return
	interior_id = ""
	player.seated = false
	player.model.position.y = 0.0
	if robbery:
		robbery.reset_visit(id)
	player.combat_locked = false
	var pos := _door_exit_pos(id)
	player.teleport_to(pos)
	player.model.rotation.y = _out_yaw(id)   # facing away from the shop
	dog.place_near(pos)
	cam_rig.yaw = _out_yaw(id)
	cam_rig.set_target(player, false)


func _force_exit() -> void:
	if shop_menu.visible:
		shop_menu.close_menu()
	_exit_now()
	player.input_enabled = true


## Sit on a counter stool facing the counter: seated pose, the menu opens, E stands up again.
func _sit(id: String, stool: int) -> void:
	if interior_id != id or player.seated or _transition or Time.get_ticks_msec() - _stand_msec < 500:
		return   # (the half second stops the E that stood him up from sitting him straight back down)
	var origin: Vector3 = GameConfig.BUILDINGS[id]["origin"]
	player.seated = true
	player.velocity = Vector3.ZERO
	player.teleport_to(origin + (FoodInterior.STOOLS[stool] as Vector3) + Vector3(0, 0.0, 0.05))
	player.model.rotation.y = 0.0
	player.model.position.y = -0.27
	CharacterBuilder.seat_pose(player.model)
	cam_rig.yaw = 0.0
	player.prompt = ""
	player.prompt_changed.emit("")   # the "Sit at the counter" prompt must not linger while seated
	open_shop(id)
	hud.show_hint("Seated. Press E to stand up.")


func _stand_up() -> void:
	if not player.seated:
		return
	_stand_msec = Time.get_ticks_msec()
	player.seated = false
	player.model.position.y = 0.0
	if interior_id != "":
		var b: Dictionary = GameConfig.BUILDINGS[interior_id]
		var o: Vector3 = b["origin"]
		player.teleport_to(Vector3(player.global_position.x, o.y + 0.1, o.z - 0.9))   # step back from the stool
	elif _bar_seat >= 0 and bar != null:
		var s: Vector3 = (bar.anchors["stools"] as Array)[_bar_seat]
		player.teleport_to(bar.local_to_world(Vector3(s.x, 0.1, s.z + 0.9)))   # step back from the stool
	_bar_seat = -1
	player.input_enabled = not shop_menu.visible


func open_shop(id: String, walk_in := false) -> void:
	if (interior_id != id and not walk_in) or shop_menu.visible or _transition:
		return
	var b: Dictionary = GameConfig.BUILDINGS[id]
	if b["kind"] == "guns":
		shop_menu.setup("WALLEYE ARMS", "Corks, casseroles and the occasional fish. Cash only.", "Welcome in. Cork guns are $60 and up.",
			GunShop.catalog(), GunShop.status, GunShop.buy)
	else:
		shop_menu.setup(FoodShop.title(id), FoodShop.blurb(id), "Hi hon. What can I get you?",
			FoodShop.catalog(id), FoodShop.status.bind(id), FoodShop.buy.bind(id))
	player.input_enabled = false
	player.velocity = Vector3.ZERO
	shop_menu.open_menu()
	_clerk_speaks(id)


## Contextual clerk talk when the counter opens: a greeting, or a remark on Aaron's weight.
func _clerk_speaks(id: String) -> void:
	var kind: String = GameConfig.BUILDINGS[id]["kind"]
	var tier := FoodShop.tier(SaveManager.weight)
	var cat := "clerk_greet_guns" if kind == "guns" else "clerk_greet_food"
	if kind == "food" and tier > 0 and randf() < 0.7:
		cat = "clerk_weight_%d" % tier
	var line := NpcLines.pick(cat)
	if line["text"] != "":
		hud.show_subtitle("Clerk", line["text"], 3.2)


func _on_purchased(result: Dictionary) -> void:
	if str(result.get("kind", "")) == "drink":
		_on_bar_purchase(result)
		return
	if favors != null and favors.on_purchase(result):
		return
	if str(result.get("kind", "")) == "food":
		var thanks := NpcLines.pick("clerk_thanks")
		hud.show_subtitle("Clerk", thanks["text"], 2.5)
		# Curds Run: the first basket is the delivery and goes in a bag, uneaten.
		if Missions.current_step_id() == "curds_buy" and str(result.get("item", "")) == "curds_basket":
			_carrying_curds = true
			shop_menu.close_menu()
			hud.show_hint("Basket bagged. Now deliver it to Johnny, and don't touch it.")
			Missions.notify("bagged:curds")
			return
		if Missions.current_step_id() == "hot_buy" and str(result.get("item", "")) == "hotdish":
			_carrying_order = true
			shop_menu.close_menu()
			hud.show_hint("Hotdish bagged. Take it to Cheeto at Stoney's in Rockville, uneaten.")
			Missions.notify("bagged:hotdish")
			return
		if Missions.current_step_id() == "cold_buy" and str(result.get("item", "")) == "hotdish":
			_carrying_order = true
			_cold_comment_done = false
			shop_menu.close_menu()
			hud.show_hint("Hotdish bagged. Take it across the river to The Clearing, hot.")
			Missions.notify("bagged:hotdish")
			return
		if _carrying_order:
			_carrying_order = false
			Missions.fail("You ate the delivery hotdish. It was supposed to arrive hot.", "JOB FAILED")
		if _carrying_curds:
			_carrying_curds = false
			Missions.fail("You ate Johnny's curds. He can smell it on you.", "JOB FAILED")
		shop_menu.close_menu()
		player.start_eating(str(result["name"]), float(result["gain"]))
		hud.show_hint("%s. Nom." % result["name"])
		return
	UbcDriver.play(player.model, "Interact")   # hands the cash over
	var weapon := str(result.get("weapon", ""))
	var kind := str(result.get("kind", ""))
	hud.show_hint("%s bought. %s" % [Weapons.label(weapon), "Hold Tab to switch weapons." if kind == "gun" else "Ammo: %d" % player.ammo_of(weapon)])
	if kind == "gun":
		player.equip(weapon)


func _robbery_active(id: String) -> bool:
	return robbery != null and robbery.is_threatening(id)   # nobody serves you while they have their hands up


# --------------------------------------------------------------------- UI
func _build_ui() -> void:
	hud = Hud.new()
	add_child(hud)
	hud.bind(player, cam_rig, dog)
	results = ResultScreen.new()
	add_child(results)
	Missions.banner.connect(_on_result_banner)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.resume_requested.connect(_toggle_pause)
	if OS.has_feature("web"):
		var lock_watch = PointerLock.new()
		lock_watch.released.connect(_on_browser_release)
		add_child(lock_watch)
	var keeper: Node = load("res://scripts/ui/input_keeper.gd").new()
	keeper.live = func() -> bool:
		return not get_tree().paused and not _menu_owns_mouse() and not (aaron_home != null and aaron_home.menu != null \
			and aaron_home.menu.visible) and player.input_enabled and get_tree().get_nodes_in_group("dialogue_open").is_empty()
	add_child(keeper)
	pause_menu.checkpoint_requested.connect(_restart_checkpoint)
	pause_menu.quit_requested.connect(_quit_to_title)
	music = AudioStreamPlayer.new()
	music.stream = AudioGen.music()
	music.volume_db = MUSIC_DB
	music.autoplay = true
	music.bus = &"Music"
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
		SaveManager.weight = 0.0
		SaveManager.flags.clear()
	player.refresh_weight()
	player.teleport_to(start_pos)
	dog.place_near(start_pos)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Missions.completed.has("past_due"):
		hud.show_hint("Free roam. Press J to ask Johnny for work.")
	else:
		# the show is the main goal; Johnny's collection errand is there when you ask for it (J)
		hud.show_hint("Go on air at your desk (E). Press J when you want Johnny's side work.")


func _unhandled_input(event: InputEvent) -> void:
	if player != null and player.seated and not shop_menu.visible and not get_tree().paused \
			and (event.is_action_pressed("interact") or event.is_action_pressed("move_back")):
		_stand_up()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toss_rooster") and not get_tree().paused:
		_toss_rooster()
		return
	if event.is_action_pressed("pause") and shop_menu != null and shop_menu.visible:
		shop_menu.close_menu()   # Esc leaves the counter first; pause needs a second press
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if OS.has_feature("web") and PointerLock.just_released():
			return
		if player.cancel_wheel():
			return
		_toggle_pause()
	elif event.is_action_pressed("call_johnny") and not get_tree().paused:
		start_job()


## True while a counter or dialogue menu deliberately owns the mouse (it released pointer lock itself).
func _menu_owns_mouse() -> bool:
	return (shop_menu != null and shop_menu.visible) or (favors != null and favors.menu != null and favors.menu.visible)


func _on_browser_release() -> void:
	# Opening a shop or dialogue sets the mouse visible, which makes the browser drop pointer lock.
	# That is not the player pressing Esc: pausing here froze the shop menu so it could not be clicked or closed.
	if _menu_owns_mouse():
		return
	# Never freeze the game on a lost mouse: keep playing, and the next click or key takes it back.
	# (Esc again, now that the key reaches the game, still opens the pause menu.)
	if not get_tree().paused:
		player.cancel_wheel()
		hud.show_hint("Click to look around again")


func _toggle_pause() -> void:
	if not get_tree().paused and _menu_owns_mouse():
		# Any attempt to pause behind an open counter or dialogue (browser Esc, lock loss) just leaves the menu.
		if shop_menu.visible:
			shop_menu.close_menu()
		if favors != null and favors.menu != null and favors.menu.visible:
			favors.menu.close_menu()
		return
	var p := not get_tree().paused
	get_tree().paused = p
	pause_menu.visible = p
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED


func _quit_to_title() -> void:
	if interior_id != "":
		SaveManager.spawn = _door_exit_pos(interior_id)   # never save a spot inside the shop room
	elif Wanted.heat == 0 and player.in_vehicle == null:
		SaveManager.spawn = player.global_position + Vector3(0, 0.1, 0)
	SaveManager.save_game()
	get_tree().paused = false
	Wanted.reset()
	Missions.abort()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


# ------------------------------------------------- arrest / checkpoint flow
var _last_police_line := -15000


func _police_warning(state: int) -> void:
	if state != Wanted.State.PURSUIT or not player.input_enabled:
		return
	if Time.get_ticks_msec() - _last_police_line < 15000:
		return
	var car := player.in_vehicle
	var category := "cop.warning" if car == null else "cop.chase"
	var choices := [0, 2] if car == null else [0, 2, 3, 4]
	if car != null:
		if car.velocity.x > 3.0:
			choices.append(1)  # Heading east.
	elif player.weapon_id != Weapons.FISTS:
		choices.append(1)  # Put the weapon away.
	elif player._nearest_vehicle() != null:
		choices.append(3)  # Step away from the vehicle.
	if Missions.say_if_quiet("Cop", NpcLines.BANK[category][choices.pick_random()]):
		_last_police_line = Time.get_ticks_msec()


func _on_busted() -> void:
	if _busted_lock:
		return
	_busted_lock = true
	var stars := maxi(Wanted.heat, 1)
	player.input_enabled = false
	hud.fade_to(1.0, 0.6)
	results.show_busted("Hands where we can see them.  Wanted level %d of %d." % [stars, GameConfig.MAX_HEAT])
	Missions.say_if_quiet("Cop", NpcLines.pick("cop.arrest")["text"])
	await get_tree().create_timer(1.4).timeout
	var spawn: Variant = Missions.on_arrest()
	var loss := Economy.apply_arrest_penalty(stars)
	var back: Vector3 = spawn if spawn != null else GameConfig.loc("safehouse")
	_respawn(back)
	results.show_busted("Fined $%d. %s" % [loss, "Back to the last checkpoint." if spawn != null else "Released near the garage."])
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
	_cancel_rooster()
	player.set("seated", false)
	_bar_seat = -1
	player.model.position.y = 0.0
	player.sober_up(1.0)   # the cells sober you up
	if interior_id != "":
		if shop_menu.visible:
			shop_menu.close_menu()
		interior_id = ""
		player.combat_locked = false
		player.input_enabled = true
	Wanted.reset()
	player.teleport_to(pos)
	dog.place_near(pos)
	if Missions.current_step_id() in ["travel", "move", "look", "oz", "door", "call", "distract"]:
		_reset_mission_car()
	cam_rig.yaw = 0.0
	cam_rig.set_target(player, false)


# ------------------------------------------------------- police spawning
## Building the first cruiser costs ~120 ms (meshes, siren). Pay it while loading, not mid-chase.
func _prewarm_police() -> void:
	var car := PoliceCar.new()
	car.graph = world.graph
	car.position = Vector3(0, -40, 0)
	actors.add_child(car)
	actors.remove_child(car)
	car.queue_free()


func spawn_police_car() -> void:
	var g := world.graph
	var id := g.far_end(player.global_position, GameConfig.UNIT_MIN_SPAWN_DISTANCE)
	var pos := g.node_pos(id)
	var dir := g.neighbor_toward_center(id) - pos
	dir.y = 0
	var car := PoliceCar.new()
	car.variant = _police_variant()
	car.graph = g
	car.position = pos + Vector3(0, 0.1, 0)
	car.rotation.y = atan2(-dir.x, -dir.z)
	actors.add_child(car)


func _police_variant() -> String:
	var vans := 0
	var state_cars := 0
	for c in get_tree().get_nodes_in_group("police_cars"):
		if c.get("has_driver") != false:
			vans += int(c.variant == "van")
			state_cars += int(c.variant == "state")
	if Wanted.heat >= 6:
		return "van" if vans < 2 else ("state" if state_cars < 2 else "cruiser")
	return "van" if Wanted.heat == 5 and vans < 2 else "cruiser"


## Two parked cruisers across the road 55-130 m ahead of the player, with an officer or two.
func _roadblock_car(pos: Vector3, yaw: float) -> void:
	var cop := PoliceCar.new()
	cop.graph = world.graph
	cop.variant = "state" if Wanted.heat >= 6 else "cruiser"
	cop.position = pos
	cop.rotation.y = yaw
	actors.add_child(cop)
	cop.dismount()
	cop.add_to_group("police_roadblock")


func spawn_roadblock() -> bool:
	var g := world.graph
	var car := player.in_vehicle
	var here := player.global_position
	var fwd := car.velocity if car != null else -player.model.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 2.0:
		fwd = -(car if car != null else player).global_transform.basis.z
	fwd = fwd.normalized()
	var best := Vector3.ZERO
	var best_dir := Vector3.ZERO
	var best_score := 0.0
	for id in g.astar.get_point_ids():
		var a := g.node_pos(id)
		for other in g.astar.get_point_connections(id):
			var seg := g.node_pos(other) - a
			if seg.length() < 14.0:
				continue
			var dir := seg.normalized()
			var mid := a + seg * 0.5
			var to := mid - here
			to.y = 0.0
			var d := to.length()
			if d < 55.0 or d > 130.0 or absf(dir.dot(fwd)) < 0.8:
				continue
			var score := fwd.dot(to / d) - absf(d - 75.0) * 0.002
			if score > maxf(best_score, 0.85):
				best_score = score
				best = mid
				best_dir = dir
	if best_score <= 0.0:
		return false
	var side := Vector3(-best_dir.z, 0, best_dir.x)
	# one unit per beat: two cruisers and two officers built in one frame froze the game for ~100 ms
	var jobs: Array[Callable] = []
	for s: float in [-1.0, 1.0]:
		jobs.append(_roadblock_car.bind(best + side * s * 2.7 + best_dir * s * 0.4 + Vector3(0, 0.1, 0), atan2(-side.x, -side.z) + s * 0.12))
	var room := int(GameConfig.MAX_OFFICERS[Wanted.heat]) - get_tree().get_nodes_in_group("officers").size()
	for i in mini(room, 2):
		jobs.append(spawn_officer.bind(best + side * (2.0 if i == 0 else -2.0) + best_dir * signf(best_dir.dot(fwd)) * 2.6))
	jobs[0].call()
	for i in range(1, jobs.size()):
		var job := jobs[i]
		get_tree().create_timer(0.08 * i, false).timeout.connect(func() -> void:
			if Wanted.heat > 0:   # cleared or arrested meanwhile: no stragglers
				job.call())
	return true


func spawn_helicopter() -> void:
	var heli := PoliceHelicopter.new()
	actors.add_child(heli)
	var a := randf() * TAU
	heli.global_position = player.global_position + Vector3(cos(a) * 90.0, PoliceHelicopter.ALTITUDE + 10.0, sin(a) * 90.0)
	heli.reset_physics_interpolation()


func spawn_officer(pos: Vector3) -> void:
	var o := PoliceOfficer.new()
	o.nav_map = world.nav_map
	var p := pos
	if world.nav_map.is_valid():
		p = NavigationServer3D.map_get_closest_point(world.nav_map, pos)
	o.position = p + Vector3(0, 0.1, 0)
	actors.add_child(o)


func _setup_markers() -> void:
	var mm := MapMarkers.new()
	add_child(mm)
	mm.setup(self)
