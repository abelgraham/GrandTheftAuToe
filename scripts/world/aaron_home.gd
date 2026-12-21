extends Node3D
## Story only. Aaron's own house in St. Cloud (west of the old Rockin' 101 building) with the home studio of the
## Steel Toe Morning Show. build_shell() runs inside WorldBuilder.build (walls reach the navmesh); setup() furnishes
## it, seats the cohost and owns the show's money, cooldown and Johnny's optional chair side quest.

const ShowMenu := preload("res://scripts/ui/show_menu.gd")
const CENTER := Vector3(-50, 0, -18)
const SPAWN := Vector3(-50, 0.1, -18.2)   # well inside, so the chase camera is indoors too
const SEAT := Vector3(-0.7, 0, -3.25)     # local, behind the desk
const JOHNNY := Vector3(1.4, 0, -3.2)
const COOLDOWN := 90.0

var game: Node
var house: WalkInBuilding
var menu: CanvasLayer
var desk_it: Interactable
var johnny_it: Interactable
var cohost: Node3D
var cam: Camera3D
var _prev_cam: Camera3D
var _on_air: Label3D
var _live := false       # seated, show camera up
var _paid := false       # this broadcast's tips are already banked
var _celebrate := false


static func build_shell(wb: Node3D) -> WalkInBuilding:
	return WalkInBuilding.build(wb, {"id": "aaron_home", "name": "AARON'S", "center": CENTER, "size": Vector2(10, 9),
		"h": 3.6, "out": Vector3(0, 0, 1), "door_w": 2.6, "color": Color(0.34, 0.22, 0.15)})


func setup(g: Node) -> void:
	game = g
	house = game.world.get_extra("aaron_home") as WalkInBuilding
	if house == null:
		return
	_furnish()
	SignFit.apply(house)
	menu = ShowMenu.new()
	add_child(menu)
	menu.finished.connect(_on_finished)
	menu.closed.connect(_on_closed)
	cam = Camera3D.new()
	cam.fov = 62.0
	house.add_child(cam)
	cam.position = Vector3(0.3, 2.35, 1.3)
	cam.look_at(house.to_global(Vector3(0.3, 0.65, -3.2)))
	desk_it = game._make_interactable("show_desk", "Go on air (Steel Toe Morning Show)", house.to_global(Vector3(-0.7, 0, -1.6)), 2.0)
	desk_it.availability_check = can_go_on_air
	johnny_it = game._make_interactable("cohost_johnny", "Talk to Johnny", house.to_global(Vector3(2.9, 0, -2.6)), 1.7)
	johnny_it.availability_check = func() -> bool: return not _live and not menu.visible
	desk_it.triggered.connect(func(_i: Interactable) -> void: start_show())
	johnny_it.triggered.connect(func(_i: Interactable) -> void: talk_to_johnny())
	var mark := Node3D.new()
	mark.position = CENTER + Vector3(0, 6.2, 0)
	var l := MapMarkers._label("HOME", UiKit.GOLD_HI, 0.014)
	mark.add_child(l)
	add_child(mark)
	Missions.mission_completed.connect(_on_errand)
	if GameConfig.start_mode == "new":   # a new game starts at home
		game.player.teleport_to(SPAWN)
		game.dog.place_near(SPAWN + Vector3(1.4, 0, 0))
		game.cam_rig.yaw = 0.0


func _exit_tree() -> void:
	if Missions.mission_completed.is_connected(_on_errand):
		Missions.mission_completed.disconnect(_on_errand)


## Errands are fresh material: no waiting, and a warmer room.
func _on_errand(_id: String) -> void:
	Economy.show_fresh = mini(3, Economy.show_fresh + 1)
	Economy.show_cooldown = 0.0
	SaveManager.save_game()


func can_go_on_air() -> bool:
	return not _live and not menu.visible and Economy.show_cooldown <= 0.0 and Wanted.heat == 0 and game.player.in_vehicle == null


func start_show() -> void:
	if not can_go_on_air():
		return
	_live = true
	_paid = false
	var p: Player = game.player
	p.input_enabled = false
	p.velocity = Vector3.ZERO
	p.teleport_to(house.to_global(SEAT))
	p.model.rotation.y = house.yaw_facing(Vector3(0, 0, 1))
	p.model.position.y = -0.27
	CharacterBuilder.seat_pose(p.model)
	p.prompt = ""
	p.prompt_changed.emit("")
	_prev_cam = get_viewport().get_camera_3d()
	cam.make_current()
	game.hud.visible = false
	_on_air.modulate = Color(1.0, 0.25, 0.2)
	menu.open(Economy.show_fresh)


## Runs once per broadcast (finished or walked out on), so tips can never be paid twice.
func _on_finished(tips: int, rounds: int, complete: bool) -> void:
	if _paid or rounds <= 0:
		return
	_paid = true
	var before := Economy.show_earned
	Economy.bank_show(tips, complete)
	# a later mission rewind restores checkpoint cash: keep the broadcast money in it
	if Missions.checkpoint.has("economy"):
		Missions.checkpoint["economy"]["cash"] = int(Missions.checkpoint["economy"]["cash"]) + tips
	Economy.show_fresh = 0
	Economy.show_cooldown = COOLDOWN
	_celebrate = before < GameConfig.SHOW_GOAL and Economy.show_earned >= GameConfig.SHOW_GOAL
	SaveManager.save_game(GameConfig.loc("aaron_home") + Vector3(0, 0.1, 0))


func _on_closed() -> void:
	if not _live:
		return
	_live = false
	var p: Player = game.player
	p.model.position.y = 0.0
	p.teleport_to(house.to_global(SEAT + Vector3(-0.3, 0.1, -0.55)))
	p.input_enabled = true
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	game.hud.visible = true
	_on_air.modulate = Color(0.45, 0.15, 0.15)
	if _celebrate:
		_celebrate = false
		game.hud.show_banner("STEEL TOE MORNING SHOW: $%d" % GameConfig.SHOW_GOAL, "You did it. It's a real show. Keep broadcasting as long as you like.")
	elif _paid:
		game.hud.show_hint("Johnny needs a minute. An errand gets you fresh material.")


func talk_to_johnny() -> void:
	if Economy.chair_quest:
		var can := Economy.cash >= GameConfig.QUICK_CONTRIBUTION and Economy.fund < GameConfig.FUND_GOAL
		_ask("Side quest: Johnny's chair  $%d / $%d" % [Economy.fund, GameConfig.FUND_GOAL],
			"\"No rush. The squeak's part of the brand now.\"",
			["Chip in $%d" % GameConfig.QUICK_CONTRIBUTION, "Not now"] if can else ["Catch you later"],
			func(i: int) -> void:
				if can and i == 0 and Economy.contribute(GameConfig.QUICK_CONTRIBUTION) > 0:
					SaveManager.save_game()
					game.hud.show_hint("$%d to Johnny's chair" % GameConfig.QUICK_CONTRIBUTION))
	elif Economy.shows_done > 0:
		_ask("Johnny", "\"Good show. Look, unrelated: this chair's on its last bearing. If you ever have money that isn't the show's...\"",
			["Start side quest: Johnny's chair (optional)", "Maybe later"],
			func(i: int) -> void:
				if i == 0:
					Economy.chair_quest = true
					SaveManager.save_game()
					game.hud.show_hint("Side quest added: Johnny's chair. Talk to Johnny to chip in."))
	else:
		Missions.say_if_quiet("Johnny", "Desk's right there, chief. I'm not doing this thing alone.")


func _ask(head: String, text: String, choices: Array, cb: Callable) -> void:
	_live = true
	_paid = false
	_prev_cam = get_viewport().get_camera_3d()
	game.player.input_enabled = false
	cam.make_current()
	game.hud.visible = false
	menu.ask(head, text, choices, cb)


func _process(delta: float) -> void:
	if house == null:
		return
	Economy.show_cooldown = maxf(0.0, Economy.show_cooldown - delta)
	desk_it.blocked_prompt = "Lose the cops before going on air" if Wanted.heat > 0 \
		else "Off air for %ds. Run an errand for fresh material" % ceili(Economy.show_cooldown)
	var p: Node3D = game.player
	house.roof.visible = not (_live or house.contains(p.global_position))
	# arrest, respawn or anything else that drags Aaron off the chair ends the broadcast
	if _live and menu.visible and (Wanted.heat > 0 or p.global_position.distance_to(house.to_global(SEAT)) > 6.0):
		menu.leave()


# ------------------------------------------------------------------ furniture
func _cyl(pos: Vector3, r: float, h: float, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	return CharacterBuilder.mesh(house, CharacterBuilder.cyl(r, r, h, 20), pos, house._wb._mat(col, 0.7), rot)


func _text(s: String, pos: Vector3, size: float, col: Color, yaw := 0.0) -> Label3D:
	var l := CharacterBuilder.label(house, s, pos, size, col)
	l.rotation.y = yaw
	return l


func _furnish() -> void:
	var wood := Color(0.42, 0.27, 0.16)
	var dark := Color(0.12, 0.12, 0.14)
	var metal := Color(0.6, 0.63, 0.68)
	var white := Color(0.92, 0.92, 0.88)
	var red := Color(0.6, 0.18, 0.16)
	var up := Vector3(PI / 2.0, 0, 0)
	house.deco(Vector3(0, 0.1, 0), Vector3(10, 0.06, 9), Color(0.36, 0.26, 0.18))   # floor above the block snow (top 0.11)
	# flat, wheelchair-friendly entry (no step) and the name by the door
	house.deco(Vector3(0, 0.1, 5.4), Vector3(3.0, 0.05, 1.8), Color(0.4, 0.42, 0.46))
	_text("AARON'S  -  STEEL TOE HQ", Vector3(0, 3.15, 4.84), 0.085, Color(1.0, 0.86, 0.45))
	# desk: open in front so the knees (and the chair) fit
	house.solid(Vector3(0.2, 0.8, -2.3), Vector3(4.4, 0.08, 0.8), wood)
	for x in [-1.95, 2.35]:
		house.solid(Vector3(x, 0.38, -2.3), Vector3(0.1, 0.76, 0.75), wood.darkened(0.3))
	house.deco(Vector3(0.2, 0.55, -1.92), Vector3(4.2, 0.45, 0.04), wood.darkened(0.15))
	# microphones on boom arms, headphones
	for x in [SEAT.x, JOHNNY.x]:
		_cyl(Vector3(x + 0.55, 1.12, -2.25), 0.025, 0.6, metal)
		_cyl(Vector3(x + 0.33, 1.42, -2.4), 0.02, 0.55, metal, Vector3(0.5, 0, 1.35))
		_cyl(Vector3(x + 0.08, 1.36, -2.55), 0.065, 0.2, dark, Vector3(1.2, 0, 0))
		CharacterBuilder.mesh(house, CharacterBuilder.torus(0.09, 0.12), Vector3(x - 0.55, 0.87, -2.25), house._wb._mat(dark, 0.6))
		for s in [-0.1, 0.1]:
			_cyl(Vector3(x - 0.55 + s, 0.88, -2.25), 0.055, 0.06, red, Vector3(0, 0, PI / 2.0))
	house.deco(Vector3(0.35, 0.87, -2.2), Vector3(0.5, 0.05, 0.3), dark)   # mixer
	for i in 4:
		house.deco(Vector3(0.2 + i * 0.1, 0.91, -2.2), Vector3(0.03, 0.03, 0.12), Color(0.9, 0.7, 0.2))
	# Aaron's chair (Johnny brought his own)
	house.deco(Vector3(SEAT.x, 0.46, SEAT.z - 0.05), Vector3(0.55, 0.08, 0.5), dark)
	house.deco(Vector3(SEAT.x, 0.82, SEAT.z - 0.32), Vector3(0.55, 0.7, 0.08), dark)
	_cyl(Vector3(SEAT.x, 0.23, SEAT.z - 0.05), 0.05, 0.44, metal)
	cohost = Node3D.new()
	cohost.name = "CohostJohnny"
	cohost.position = JOHNNY
	cohost.rotation.y = PI
	house.add_child(cohost)
	var chair := CharacterBuilder.build_wheelchair()
	cohost.add_child(chair)
	var body := CharacterBuilder.build_person(Color(0.2, 0.3, 0.5), Color(0.1, 0.1, 0.12), Color(0.15, 0.25, 0.6))
	CharacterBuilder.sit_in_wheelchair(body)
	cohost.add_child(body)
	WheelchairRider.attach(cohost, body, chair).watch_player = true   # swings round to whoever is talking
	_text("JOHNNY - COHOST", Vector3(2.0, 0.62, -1.88), 0.13, white)
	# the big round sign, with a steel toe boot
	_cyl(Vector3(0.2, 2.3, -4.46), 1.1, 0.06, Color(0.85, 0.66, 0.22), up)
	_cyl(Vector3(0.2, 2.3, -4.43), 0.98, 0.06, Color(0.08, 0.12, 0.2), up)
	_text("STEEL TOE", Vector3(0.2, 2.95, -4.38), 0.27, white)
	_text("MORNING SHOW", Vector3(0.2, 1.68, -4.38), 0.21, white)
	var tan := Color(0.55, 0.37, 0.16)
	house.deco(Vector3(0.02, 2.42, -4.38), Vector3(0.34, 0.55, 0.05), tan)
	house.deco(Vector3(0.33, 2.24, -4.38), Vector3(0.36, 0.24, 0.05), tan)
	_cyl(Vector3(0.48, 2.25, -4.37), 0.13, 0.05, metal, up)   # the steel toe
	house.deco(Vector3(0.21, 2.09, -4.37), Vector3(0.78, 0.09, 0.05), dark)
	# ON AIR
	house.deco(Vector3(-2.4, 2.75, -4.45), Vector3(1.2, 0.45, 0.08), dark)
	_on_air = _text("ON AIR", Vector3(-2.4, 2.75, -4.39), 0.3, Color.WHITE)
	_on_air.modulate = Color(0.45, 0.15, 0.15)
	# whiteboard on the back wall
	house.deco(Vector3(3.2, 1.85, -4.46), Vector3(2.0, 1.2, 0.05), white)
	_text("TOMORROW\n- plow guy (again)\n- hotdish court\n- DO NOT say emu\n- get $200", Vector3(3.2, 1.85, -4.41), 0.14, Color(0.1, 0.2, 0.5))
	# hockey jersey on the left wall
	house.deco(Vector3(-4.95, 1.9, -2.2), Vector3(0.04, 1.0, 0.8), Color(0.1, 0.35, 0.22))
	for z in [-2.73, -1.67]:
		house.deco(Vector3(-4.95, 2.18, z), Vector3(0.04, 0.45, 0.26), Color(0.1, 0.35, 0.22))
	house.deco(Vector3(-4.93, 1.55, -2.2), Vector3(0.04, 0.12, 0.8), white)
	_text("GRANITE\n17", Vector3(-4.9, 1.95, -2.2), 0.24, white, PI / 2.0)
	# books on the right wall
	house.solid(Vector3(4.8, 0.9, -2.6), Vector3(0.36, 1.8, 1.6), wood.darkened(0.2))
	var cols := [red, Color(0.2, 0.35, 0.55), Color(0.25, 0.45, 0.3), Color(0.8, 0.65, 0.3), white]
	for row in 3:
		for i in 11:
			house.deco(Vector3(4.6, 0.45 + row * 0.55, -3.27 + i * 0.134), Vector3(0.08, 0.3 + 0.05 * ((i * 3 + row) % 3), 0.1), cols[(i + row * 2) % cols.size()])
	# bed (front left) and couch (front right)
	house.solid(Vector3(-3.8, 0.25, 2.4), Vector3(2.0, 0.5, 2.8), wood.darkened(0.2))
	house.deco(Vector3(-3.8, 0.56, 2.55), Vector3(1.9, 0.14, 2.3), Color(0.25, 0.38, 0.58))
	house.deco(Vector3(-3.8, 0.62, 1.25), Vector3(1.4, 0.18, 0.45), white)
	house.solid(Vector3(4.35, 0.28, 2.2), Vector3(0.95, 0.45, 2.4), red.darkened(0.2))
	house.deco(Vector3(4.72, 0.75, 2.2), Vector3(0.22, 0.7, 2.4), red.darkened(0.3))
	for z in [1.1, 3.3]:
		house.deco(Vector3(4.35, 0.62, z), Vector3(0.9, 0.25, 0.22), red)
	house.deco(Vector3(0.2, 0.135, -0.2), Vector3(3.4, 0.01, 2.0), Color(0.45, 0.2, 0.18))   # rug
