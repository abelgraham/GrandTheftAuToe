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
var _settled := false    # the home is his: Oz's bed is down and the whiteboard says so
var _board: Label3D
var _look_n := {}        # thing id -> times looked at
# stunt staging
var _props: Array[Node] = []
var _tweens: Array[Tween] = []
var _oz: Node3D           # show stand-in for Oz, up on the desk
var _lamps: Array[OmniLight3D] = []
var _stage_base := Vector3.ZERO   # Aaron's model offset while standing at the mic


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
	menu.staged.connect(stage)
	menu.calmed.connect(reset_stage)
	cam = Camera3D.new()
	cam.fov = 62.0
	house.add_child(cam)
	_wide()
	desk_it = game._make_interactable("show_desk", "Go on air (Steel Toe Morning Show)", house.to_global(Vector3(-0.7, 0, -1.6)), 2.0)
	desk_it.availability_check = can_go_on_air
	johnny_it = game._make_interactable("cohost_johnny", "Talk to Johnny", house.to_global(Vector3(2.9, 0, -2.6)), 1.7)
	johnny_it.availability_check = func() -> bool: return not _live and not menu.visible
	desk_it.triggered.connect(func(_i: Interactable) -> void: start_show())
	johnny_it.triggered.connect(func(_i: Interactable) -> void: talk_to_johnny())
	var mark := Node3D.new()
	mark.position = CENTER + Vector3(0, 6.2, 0)
	var l := MapMarkers._label("HOME", UiKit.GOLD_HI, 0.014)
	l.visibility_range_begin = 38.0   # a wayfinder for the walk back; up close the house speaks for itself
	mark.add_child(l)
	add_child(mark)
	_add_looks()
	Missions.mission_completed.connect(_on_errand)
	Economy.contributed.connect(_on_chair_money)
	game.player.home_spot = SPAWN
	if GameConfig.start_mode == "new":   # a new game starts at home
		game.player.teleport_to(SPAWN)
		game.dog.place_near(SPAWN + Vector3(1.4, 0, 0))
		game.cam_rig.yaw = 0.0


func _exit_tree() -> void:
	if Missions.mission_completed.is_connected(_on_errand):
		Missions.mission_completed.disconnect(_on_errand)
	if Economy.contributed.is_connected(_on_chair_money):
		Economy.contributed.disconnect(_on_chair_money)


# ------------------------------------------------------------------ small discoveries and quiet endings
func _add_looks() -> void:
	for look: Array in [["jersey", "Look at the jersey", Vector3(-4.2, 0, -2.2), 1.2], ["board", "Read the whiteboard", Vector3(3.7, 0, -3.8), 1.1],
			["couch", "Look at the couch", Vector3(3.4, 0, 2.2), 1.3], ["bed", "Look at the bed", Vector3(-2.3, 0, 2.4), 1.3]]:
		var id: String = look[0]
		var it: Interactable = game._make_interactable("home_" + id, look[1], house.to_global(look[2]), look[3])
		it.availability_check = func() -> bool: return not _live and not menu.visible and Missions._say_timer <= 0.0
		it.triggered.connect(func(_i: Interactable) -> void: look_at_thing(id))


func look_at_thing(id: String) -> void:
	var set_: Array = MissionData.HOME_LOOKS[id]["after" if Economy.show_earned >= GameConfig.SHOW_GOAL else "before"]
	var n := int(_look_n.get(id, 0))
	_look_n[id] = n + 1
	Missions.say(set_[n % set_.size()])


## Oz gets a bed once the home is Aaron's. Also applied on loading a save that already got there.
func _settle() -> void:
	_settled = true
	var at := Vector3(2.7, 0, 2.9)
	_cyl(at + Vector3(0, 0.19, 0), 0.5, 0.12, Color(0.2, 0.35, 0.55))
	_cyl(at + Vector3(0, 0.26, 0), 0.36, 0.04, Color(0.85, 0.78, 0.62))
	_text("OZ", at + Vector3(0, 0.6, 0), 0.16, Color(1.0, 0.86, 0.45), PI)
	_board.text = _board.text.replace("- get $200", "- get $200  (done)")


func _on_chair_money(amount: int) -> void:
	if Economy.fund >= GameConfig.FUND_GOAL and Economy.fund - amount < GameConfig.FUND_GOAL:
		Missions.say(MissionData.CHAIR_ENDING)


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
	p.seated = true   # stunts move his model around; the ground-snap (FeelFx) leaves a seated model alone
	_stand()
	p.prompt = ""
	p.prompt_changed.emit("")
	_prev_cam = get_viewport().get_camera_3d()
	cam.make_current()
	game.hud.visible = false
	_on_air.modulate = Color(1.0, 0.25, 0.2)
	game.dog.model.visible = false
	_oz = CharacterBuilder.build_oz()
	_oz.scale = Vector3.ONE * 0.75
	house.add_child(_oz)
	reset_stage()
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
	reset_stage()
	p.seated = false
	p.model.position = Vector3.ZERO
	p.model.remove_meta("action")
	game.dog.model.visible = true
	if is_instance_valid(_oz):
		_oz.queue_free()
		_oz = null
	p.teleport_to(house.to_global(SEAT + Vector3(-0.3, 0.1, -0.55)))
	p.input_enabled = true
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	game.hud.visible = true
	_on_air.modulate = Color(0.45, 0.15, 0.15)
	if _celebrate:
		_celebrate = false
		game.hud.show_banner("STEEL TOE MORNING SHOW: $%d" % GameConfig.SHOW_GOAL, "The house is yours. Keep broadcasting as long as you like.")
		Missions.say(MissionData.HOME_ENDING)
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
	if not _settled and not _live and Economy.show_earned >= GameConfig.SHOW_GOAL:
		_settle()
	desk_it.blocked_prompt = "Lose the cops before going on air" if Wanted.heat > 0 \
		else "Off air for %ds. Run an errand for fresh material" % ceili(Economy.show_cooldown)
	var p: Node3D = game.player
	house.roof.visible = not (_live or house.contains(p.global_position))
	# arrest, respawn or anything else that drags Aaron off the chair ends the broadcast
	if _live and menu.visible and (Wanted.heat > 0 or p.global_position.distance_to(house.to_global(SEAT)) > 6.0):
		menu.leave()


# ------------------------------------------------------------------ stunts (show only; all props are thrown away)
const OZ_AT := Vector3(-1.65, 0.85, -2.3)
const WIDE_AT := Vector3(0.1, 2.25, 1.35)
const WIDE_LOOK := Vector3(0.1, 0.95, -2.9)


func _wide() -> void:
	cam.position = WIDE_AT
	cam.fov = 60.0
	cam.look_at(house.to_global(WIDE_LOOK))


## Aaron stands behind the desk for the whole show.
func _stand() -> void:
	var p: Player = game.player
	_stage_base = Vector3.ZERO
	p.model.position = _stage_base
	p.model.rotation = Vector3(0, house.yaw_facing(Vector3(0, 0, 1)), 0)


## A point in house space, as an offset for Aaron's model.
func _at(local: Vector3) -> Vector3:
	return game.player.to_local(house.to_global(local))


func _tw() -> Tween:
	var t := house.create_tween()
	_tweens.append(t)
	return t


func _shot(from: Vector3, look: Vector3, fov: float, delay := 0.0) -> void:
	_tw().tween_callback(func() -> void:
		cam.position = from
		cam.fov = fov + 8.0
		cam.look_at(house.to_global(look))
		_tw().tween_property(cam, "fov", fov, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)).set_delay(delay)


func _shake(power: float, delay := 0.0) -> void:
	var t := _tw()
	t.tween_interval(delay)
	t.tween_method(func(k: float) -> void:
		cam.h_offset = randf_range(-power, power) * k
		cam.v_offset = randf_range(-power, power) * k, 1.0, 0.0, 0.6)


func _lights(colors: Array, beats: int) -> void:
	for i in _lamps.size():
		var lamp := _lamps[i]
		var t := _tw()
		for b in beats:
			var col: Color = colors[(b + i) % colors.size()]
			t.tween_callback(func() -> void:
				lamp.light_color = col
				lamp.light_energy = 4.0)
			t.tween_property(lamp, "light_energy", 0.4, 0.2)
		t.tween_property(lamp, "light_energy", 0.0, 0.2)


func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	return m


func _prop(m: Mesh, pos: Vector3, col: Color, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var n := CharacterBuilder.mesh(house if parent == null else parent, m, pos, _mat(col), rot)
	if parent == null:
		_props.append(n)
	return n


func _burst(at: Vector3, colors: Array, amount: int, speed: float, size: float) -> void:
	var fx := CPUParticles3D.new()
	var bit := CharacterBuilder.box(Vector3(size, size * 0.3, size))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bit.material = m
	fx.mesh = bit
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array(range(colors.size()).map(func(i: int) -> float: return i / maxf(1.0, colors.size() - 1.0)))
	ramp.colors = PackedColorArray(colors)
	fx.color_initial_ramp = ramp
	fx.amount = amount
	fx.lifetime = 2.2
	fx.one_shot = true
	fx.explosiveness = 0.92
	fx.direction = Vector3.UP
	fx.spread = 75.0
	fx.initial_velocity_min = speed * 0.4
	fx.initial_velocity_max = speed
	fx.gravity = Vector3(0, -4.0, 0)
	fx.angular_velocity_min = -400.0
	fx.angular_velocity_max = 400.0
	fx.particle_flag_rotate_y = true
	fx.position = at
	house.add_child(fx)
	fx.emitting = true
	_props.append(fx)


func _word(s: String, at: Vector3, col: Color, size := 0.45) -> void:
	var l := CharacterBuilder.label(house, s, at, size, col)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	_props.append(l)
	l.scale = Vector3.ONE * 0.2
	_tw().tween_property(l, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw().tween_property(l, "position:y", at.y + 0.5, 1.6)


func _sound(name: String, delay: float) -> void:
	var t := _tw()
	t.tween_interval(delay)
	t.tween_callback(func() -> void: menu._play(name))


func _oz_hops(n: int, spin: bool) -> void:
	var t := _tw()
	for i in n:
		t.tween_property(_oz, "position:y", OZ_AT.y + 0.6, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(_oz, "position:y", OZ_AT.y, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if spin:
		_tw().tween_property(_oz, "rotation:y", TAU * 3.0, n * 0.4)


func _rider(on: bool) -> void:
	var r := cohost.get_node_or_null("Rider")
	if r:
		r.set_process(on)


## Puts the studio back the way it was between stunts.
func reset_stage() -> void:
	for t in _tweens:
		if t.is_valid():
			t.kill()
	_tweens.clear()
	for n in _props:
		if is_instance_valid(n):
			n.queue_free()
	_props.clear()
	if _lamps.is_empty():
		for x in [-2.2, 2.4]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x, 2.6, -1.6)
			lamp.omni_range = 6.0
			lamp.light_energy = 0.0
			house.add_child(lamp)
			_lamps.append(lamp)
	for lamp in _lamps:
		lamp.light_energy = 0.0
	cohost.position = JOHNNY
	cohost.rotation = Vector3(0, PI, 0)
	_rider(true)
	if is_instance_valid(_oz):
		_oz.position = OZ_AT
		_oz.rotation = Vector3(0, PI, 0)
	cam.h_offset = 0.0
	cam.v_offset = 0.0
	if _live:
		_wide()
		_stand()
		game.player.model.remove_meta("action")


func stage(id: String, fail: bool) -> void:
	reset_stage()
	var model: Node3D = game.player.model
	var head := SEAT + Vector3(0, 1.65, 0)
	var party := [Color(1, 0.3, 0.6), Color(0.3, 0.7, 1), Color(1, 0.85, 0.3), Color(0.4, 1, 0.5)]
	var red := Color(0.85, 0.15, 0.1)
	var gold := Color(1.0, 0.8, 0.25)
	var close := [Vector3(-0.1, 1.95, 0.25), SEAT + Vector3(0.1, 1.25, 0)]
	_lights(party, 8)
	_shake(0.08)
	match id:
		"horn":
			_shot(close[0], close[1], 52.0)
			UbcDriver.play(model, "Punch_Cross", 1.0)
			var can := _prop(CharacterBuilder.cyl(0.09, 0.09, 0.35), SEAT + Vector3(0.45, 1.35, 0.35), red)
			_prop(CharacterBuilder.cyl(0.2, 0.04, 0.3), Vector3(0, 0.3, 0), gold, Vector3.ZERO, can)
			_tw().tween_property(can, "scale", Vector3.ONE * 1.7, 0.2).set_trans(Tween.TRANS_BACK)
			for k in 4:
				var ring := _prop(CharacterBuilder.torus(0.18, 0.23), head + Vector3(0.45, 0.15, 0.5), gold, Vector3(PI / 2.0, 0, 0))
				ring.scale = Vector3.ZERO
				var t := _tw()
				t.tween_interval(0.25 * k)
				t.tween_property(ring, "scale", Vector3.ONE * 6.0, 0.8)
				t.tween_callback(ring.hide)
			_shake(0.2, 0.4)
			_word("BWAAAP!", head + Vector3(0, 0.7, 0), gold)
		"oz":
			_shot(Vector3(-0.9, 1.7, -0.2), OZ_AT + Vector3(0, 0.4, 0), 46.0)
			_oz_hops(5, true)
			for k in 3:
				_sound("woof", 0.3 + 0.55 * k)
			_word("WOOF!", OZ_AT + Vector3(0, 1.0, 0), gold)
			_burst(OZ_AT + Vector3(0, 0.4, 0), [gold, Color.WHITE], 40, 2.5, 0.05)
		"caller":
			UbcDriver.play(model, "Idle_Talking_Loop", 3.0)
			var phone := _prop(CharacterBuilder.box(Vector3(0.9, 0.3, 0.5)), Vector3(0.1, 4.0, -2.3), red)
			_prop(CharacterBuilder.box(Vector3(1.15, 0.16, 0.2)), Vector3(0, 0.32, 0), red.darkened(0.3), Vector3.ZERO, phone)
			for x in [-0.55, 0.55]:
				_prop(CharacterBuilder.sphere(0.17), Vector3(x, 0.3, 0), red.darkened(0.3), Vector3.ZERO, phone)
			var t := _tw()
			t.tween_property(phone, "position:y", 1.0, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			for k in 10:
				t.tween_property(phone, "rotation:z", 0.2 if k % 2 == 0 else -0.2, 0.07)
			t.tween_property(phone, "rotation:z", 0.0, 0.07)
			_word("RING RING", Vector3(0.2, 2.2, -2.2), Color.WHITE, 0.35)
			_oz_hops(2, false)
		"spin":
			_shot(Vector3(0.6, 2.1, -0.1), JOHNNY + Vector3(0, 0.9, 0), 52.0)
			_rider(false)
			_tw().tween_property(cohost, "rotation:y", PI + TAU * 7.0, 2.6).set_trans(Tween.TRANS_SINE)
			_burst(JOHNNY + Vector3(0, 0.3, 0), [gold, red, Color.WHITE], 60, 3.0, 0.05)
			_word("WHEEEE!", JOHNNY + Vector3(0, 2.1, 0), gold)
			UbcDriver.play(model, "Dance_Loop", 3.0)
		"desk":
			UbcDriver.play(model, "Jump_Start", 0.5)
			var top := _at(Vector3(SEAT.x + 0.5, 0.85, -2.3))
			var t := _tw()
			t.tween_property(model, "position", (model.position + top) * 0.5 + Vector3(0, 1.1, 0), 0.25)
			t.tween_property(model, "position", top, 0.25)
			t.tween_callback(func() -> void: UbcDriver.play(model, "Dance_Loop", 3.0))
			_shot(Vector3(0.3, 1.8, 0.7), Vector3(-0.2, 1.7, -2.4), 58.0, 0.5)
			_burst(Vector3(-0.2, 0.9, -2.3), [Color.WHITE, gold], 40, 3.0, 0.14)   # papers
			_shake(0.15, 0.5)
		"hotdish":
			_shot(close[0], close[1], 50.0)
			var dish := _prop(CharacterBuilder.box(Vector3(0.6, 0.16, 0.4)), Vector3(2.2, 1.4, 0.2), red)
			for k in 6:
				_prop(CharacterBuilder.sphere(0.09), Vector3(-0.22 + 0.09 * k, 0.1, 0.07 * (k % 3) - 0.07), gold, Vector3.ZERO, dish)
			var t := _tw()
			t.tween_property(dish, "position", head + Vector3(0, 0.0, 0.3), 0.6).set_ease(Tween.EASE_IN)
			t.parallel().tween_property(dish, "rotation", Vector3(PI * 2.5, 0, 0.4), 0.6)
			t.tween_callback(func() -> void:
				UbcDriver.play(model, "Hit_Head", 1.0)
				_burst(head + Vector3(0, 0, 0.25), [gold, Color(0.65, 0.35, 0.15), Color(0.95, 0.9, 0.7)], 90, 3.0, 0.08)
				_word("SPLAT!", head + Vector3(0, 0.55, 0.3), gold, 0.35))
			t.tween_property(dish, "position", head + Vector3(0, 0.22, 0.05), 0.15)
			t.parallel().tween_property(dish, "rotation", Vector3(PI * 2.0, 0, 0.25), 0.15)   # now it's a hat
			_sound("splat", 0.6)
			_shake(0.2, 0.6)
		"confetti":
			var tube := _prop(CharacterBuilder.cyl(0.24, 0.14, 0.8), Vector3(-2.2, 1.1, -1.7), Color(0.2, 0.25, 0.5), Vector3(0, 0, -0.6))
			_tw().tween_property(tube, "scale", Vector3(1.4, 0.6, 1.4), 0.1)
			_tw().tween_property(tube, "scale", Vector3.ONE, 0.3).set_delay(0.1)
			_burst(Vector3(-1.8, 1.6, -1.7), party, 260, 6.5, 0.09)
			_burst(Vector3(2.0, 2.0, -2.0), party, 160, 4.0, 0.09)
			UbcDriver.play(model, "Dance_Loop", 3.0)
			_oz_hops(5, true)
			_shake(0.25)
			_word("KABOOM!", Vector3(0, 2.5, -2.4), gold)
		"guitar":
			_shot(close[0], close[1] + Vector3(0, 0.1, 0), 56.0)
			UbcDriver.play(model, "Dance_Loop", 3.0)
			var axe := _prop(CharacterBuilder.cyl(0.26, 0.26, 0.09), SEAT + Vector3(0.05, 1.05, 0.38), red, Vector3(PI / 2.0, 0, 0))
			_prop(CharacterBuilder.box(Vector3(0.8, 0.07, 0.09)), Vector3(0.5, 0, -0.18), Color(0.6, 0.4, 0.22), Vector3(0, 0.45, 0), axe)
			var t := _tw().set_loops(6)
			t.tween_property(axe, "rotation:z", 0.45, 0.18)
			t.tween_property(axe, "rotation:z", -0.15, 0.18)
			for k in 8:
				var note := _prop(CharacterBuilder.sphere(0.07), head + Vector3(0, -0.2, 0.3), party[k % 4])
				_prop(CharacterBuilder.box(Vector3(0.025, 0.25, 0.025)), Vector3(0.06, 0.12, 0), party[k % 4], Vector3.ZERO, note)
				var n := _tw()
				n.tween_interval(0.2 * k)
				n.tween_property(note, "position", head + Vector3(cos(k * 2.3) * 1.3, 0.4 + 0.1 * k, 0.2), 0.9)
			_sound("guitar", 1.1)
	if fail:
		_backfire(id)


## The stunt starts fine and then goes very wrong.
func _backfire(id: String) -> void:
	var t := _tw()
	t.tween_interval(1.3)
	t.tween_callback(func() -> void:
		var model: Node3D = game.player.model
		var red := Color(1.0, 0.1, 0.05)
		for other in _tweens:
			if other != t and other.is_valid():
				other.kill()
		_wide()
		_lights([red, Color(0.2, 0, 0)], 7)
		_shake(0.3)
		menu._play("boom")
		menu._play("boo")
		for n in _props:
			if n is Label3D:
				(n as Label3D).hide()
		_word("FCC ALERT", Vector3(0, 1.75, -2.0), red, 0.45)
		# Aaron goes over backwards (off the desk, if that's where he was), limbs everywhere
		UbcDriver.play(model, "Hit_Head", 2.0)
		var floor_at := _at(SEAT + Vector3(-0.9, 0.35, 0.3))
		var f := _tw()
		f.tween_property(model, "position", (model.position + floor_at) * 0.5 + Vector3(0, 1.5, 0), 0.3).set_ease(Tween.EASE_OUT)
		f.tween_property(model, "position", floor_at, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_tw().tween_property(model, "rotation", model.rotation + Vector3(-PI * 0.5, 0, TAU), 0.75)
		# his chair launches, Johnny rolls off into the books, Oz bails
		var chair := _prop(CharacterBuilder.box(Vector3(0.55, 0.1, 0.5)), SEAT + Vector3(0, 0.5, 0), Color(0.12, 0.12, 0.14))
		_prop(CharacterBuilder.box(Vector3(0.55, 0.7, 0.08)), Vector3(0, 0.36, -0.27), Color(0.12, 0.12, 0.14), Vector3.ZERO, chair)
		_tw().tween_property(chair, "position", Vector3(1.0, 2.6, -1.4), 0.7).set_ease(Tween.EASE_OUT)
		_tw().tween_property(chair, "rotation", Vector3(7, 3, 5), 1.5)
		_rider(false)
		_tw().tween_property(cohost, "position", Vector3(3.8, 0, -2.6), 0.6).set_ease(Tween.EASE_IN)
		_tw().tween_property(cohost, "rotation", Vector3(0, PI + TAU * 2.0, -0.9), 0.9)
		_tw().tween_property(_oz, "position", Vector3(2.4, 0.15, -0.9), 0.6).set_trans(Tween.TRANS_BOUNCE)
		_tw().tween_property(_oz, "rotation", Vector3(0, PI, PI), 0.5)
		_burst(Vector3(0.2, 1.0, -2.3), [Color.WHITE, Color(0.3, 0.3, 0.35)], 80, 4.0, 0.14)
		if id == "hotdish" or id == "desk":
			_burst(Vector3(-0.2, 1.2, -2.3), [Color(1.0, 0.8, 0.25), Color(0.65, 0.35, 0.15)], 70, 4.0, 0.1))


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
	_text("AARON'S  -  STEEL TOE HQ", Vector3(0, 3.22, 4.9), 0.27, Color(1.0, 0.86, 0.45))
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
	# Aaron's chair, pushed back: he works the show on his feet (Johnny brought his own)
	house.deco(Vector3(SEAT.x - 0.9, 0.46, SEAT.z - 0.4), Vector3(0.55, 0.08, 0.5), dark)
	house.deco(Vector3(SEAT.x - 0.9, 0.82, SEAT.z - 0.67), Vector3(0.55, 0.7, 0.08), dark)
	_cyl(Vector3(SEAT.x - 0.9, 0.23, SEAT.z - 0.4), 0.05, 0.44, metal)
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
	_board = _text("TOMORROW\n- plow guy (again)\n- hotdish court\n- DO NOT say emu\n- get $200", Vector3(3.2, 1.85, -4.41), 0.14, Color(0.1, 0.2, 0.5))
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
