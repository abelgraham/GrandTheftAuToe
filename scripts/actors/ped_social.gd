class_name PedSocial
extends RefCounted
## Everyday life of pedestrians: conversations, shoves, idle habits, chatting pairs and reactions to trouble.
## Reactions and habits are "acts" layered over the walk/idle states (PedNPC.act), so story logic is unchanged.

const SHOVE_GAP := 0.78
const TEMPERS := ["friendly", "friendly", "jumpy", "grumpy"]
const REACTIONS := ["gawk", "back", "cower", "phone"]
## the two St. Cloud benches (see MapDetail): [position, yaw]
const BENCHES := [[Vector3(-8.5, 0, 15.8), 0.0], [Vector3(-8.8, 0, -26.3), PI]]
const OPTIONS := ["Be friendly", "Be rude", "Ask about town"]
const CHAT := {
	"friendly": ["Well hey there! Cold enough for ya?", "Say, what can I do ya for?"],
	"jumpy": ["Oh! Geez. You startled me.", "Is this about the parking?"],
	"grumpy": ["What.", "You lost or something?"],
}
const REPLY := {
	"friendly": {
		"friendly": ["Oh, stop it, you're gonna make me blush.", "Aw, you too. Drive safe out there."],
		"jumpy": ["Oh. Okay. That's... nice. Thank you.", "Phew. I thought you wanted something."],
		"grumpy": ["Hm. Fine. Nice coat.", "Don't get used to it, but yeah. You too."]},
	"rude": {
		"friendly": ["Well. That's different.", "Gosh. Somebody skipped breakfast."],
		"jumpy": ["Okay! Okay, I'm going!", "Don't hurt me, I'm just walking!"],
		"grumpy": ["Say that again, bud. Slower.", "That's it."]},
	"ask": {
		"friendly": ["Stoney's out in Rockville has the good jukebox.", "Cheese curds. Ask at the counter, you won't regret it."],
		"jumpy": ["I heard the bank's got real nervous tellers.", "Don't go asking around about the envelope. Not that there is one."],
		"grumpy": ["Road goes both ways. Pick one.", "Bridge to Sauk Rapids is that way. Use it."]},
}
const SHOVED := {
	"friendly": ["Ope! Sorry, that was probably me.", "Whoops-a-daisy. You okay there?"],
	"jumpy": ["Hey, hey! Easy!", "Uff da! Don't do that!"],
	"grumpy": ["Watch it, bud.", "You wanna try that again?"],
}
const REACT_LINES := {
	"gawk": ["Oh, would you look at that.", "Everybody okay over there?", "Well, that's gonna be on the news."],
	"back": ["Nope. Nope, nope.", "I'm just gonna stand over here."],
	"cower": ["Don't look at me! I didn't see it!", "Oh no, oh no!"],
	"phone": ["Yeah, hi, police? You're gonna want to hear this.", "I'm calling this in!"],
	"yell": ["Hey! Knock it off!", "Some people! Honestly!", "Take it to Wisconsin!"],
}


static func temper(ped: Node) -> String:
	return TEMPERS[absi(hash(str(ped.get("display_name")) + str(ped.get("look_seed")))) % TEMPERS.size()]


static func calm(ped: Node) -> bool:
	return ped.get("state") in ["idle", "walk"] and not ped.has_meta("protected") and not ped.get("carjack_victim")


static func voice_group(ped: Node) -> String:
	return "ped_m" if (int(ped.get("look_seed")) & 1) == 0 else "ped_f"


static func attach(ped: Node3D) -> void:
	var talk := Interactable.new()
	talk.name = "Talk"
	talk.id = "talk_ped"
	talk.radius = 1.7
	talk.prompt = "Talk to %s" % ped.get("display_name")
	talk.availability_check = func() -> bool:
		return ped.get("state") in ["idle", "walk"] and ped.visible and not ped.get("act") in REACTIONS \
			and not ped.has_node("TalkBox")
	talk.triggered.connect(func(_i: Interactable) -> void: chat(ped))
	ped.add_child(talk)


# ------------------------------------------------------------------ conversation
static func chat(ped: Node3D) -> void:
	var player := ped.get_tree().get_first_node_in_group("player") as Node3D
	if player == null or ped.has_node("TalkBox"):
		return
	for other in ped.get_tree().get_nodes_in_group("talk_boxes"):
		(other as TalkBox).finish()
	if ped.get("act") != "sit":
		stop(ped)
		ped.call("_face", player.global_position, 1.0)
	var lines: Array = CHAT[temper(ped)]
	var n: int = ped.get_meta("chat_n", 0)
	ped.set_meta("chat_n", n + 1)
	var text: String = lines[n % lines.size()]
	if temper(ped) == "friendly" and n % 2 == 0:
		text = NpcLines.pick(voice_group(ped) + ".greet")["text"]   # recorded
	var box := TalkBox.new()
	box.name = "TalkBox"
	box.ped = ped
	ped.add_child(box)
	box.say(text, OPTIONS)


## Answer the open conversation: 0 friendly, 1 rude, 2 ask.
static func reply(ped: Node3D, choice: int) -> String:
	var player := ped.get_tree().get_first_node_in_group("player") as Node3D
	var mood := temper(ped)
	var kind: String = ["friendly", "rude", "ask"][clampi(choice, 0, 2)]
	var pool: Array = REPLY[kind][mood]
	var n: int = ped.get_meta("reply_n_" + kind, 0)
	ped.set_meta("reply_n_" + kind, n + 1)
	var text: String = pool[n % pool.size()]
	if kind == "friendly" and mood == "friendly" and n % 2 == 1:
		text = NpcLines.pick(voice_group(ped) + ".nice")["text"]
	elif kind == "ask" and n % 3 == 2:
		text = NpcLines.pick(voice_group(ped) + ".weather")["text"]
	if kind == "rude" and player != null:
		if mood == "grumpy" and n >= 1:
			_shove_back(ped, player as CharacterBody3D)
		elif mood == "jumpy":
			start(ped, "back", 1.3, player.global_position)
	elif kind == "friendly" and mood == "friendly":
		start(ped, "wave", 2.0, player.global_position if player else ped.global_position)
	return text


## The little box with the three answers. Keys 1-3 (the mouse stays with the camera); walking off ends it.
class TalkBox extends Node:
	var ped: Node3D
	var menu: CanvasLayer
	var t := 0.0
	var answered := false
	var text := ""

	func _ready() -> void:
		add_to_group("talk_boxes")
		menu = load("res://scripts/ui/dialogue_menu.gd").new()
		menu.set("take_mouse", false)
		add_child(menu)
		menu.connect("chosen", choose)

	func say(line: String, options: Array) -> void:
		text = line
		t = 14.0 if not options.is_empty() else 3.2
		menu.call("open", ped.get("display_name"), line, options)
		ped.call("say_line", line, false)
		UbcDriver.play(ped.get("model"), "Idle_Talking_Loop", 2.6)

	func choose(i: int) -> void:
		if answered or i < 0 or i > 2:
			return
		answered = true
		say(PedSocial.reply(ped, i), [])

	func finish() -> void:
		menu.call("close_menu")
		if is_inside_tree():
			remove_from_group("talk_boxes")
		name = "TalkBoxDone"
		queue_free()

	func _unhandled_input(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key != null and key.pressed and not key.echo and key.keycode >= KEY_1 and key.keycode <= KEY_3:
			var player := get_tree().get_first_node_in_group("player")
			if player != null and player.get("wheel_open"):
				return
			choose(key.keycode - KEY_1)
			get_viewport().set_input_as_handled()

	func _process(delta: float) -> void:
		t -= delta
		var player := get_tree().get_first_node_in_group("player") as Node3D
		if t <= 0.0 or player == null or player.get("in_vehicle") != null or not ped.get("state") in ["idle", "walk"] \
				or player.global_position.distance_to(ped.global_position) > 3.5:
			finish()


# ------------------------------------------------------------------ acts
static func start(ped: Node3D, act: String, seconds: float, at := Vector3.ZERO) -> void:
	stop(ped)
	if ped is InteriorNPC:
		return   # they keep their places
	ped.set("act", act)
	ped.set("act_t", seconds)
	ped.set("act_at", at)
	var model: Node3D = ped.get("model")
	match act:
		"cower":
			UbcDriver.play(model, "Crouch_Idle_Loop", seconds)
		"watch":
			UbcDriver.play(model, "Interact")
		"chat":
			pass


## Ends whatever the ped was doing and puts body and collision back.
static func stop(ped: Node3D) -> void:
	var act: String = ped.get("act")
	if act == "":
		return
	ped.set("act", "")
	var model: Node3D = ped.get("model")
	if model.has_meta("action"):
		model.remove_meta("action")
	if act == "sit":
		(ped.get("_cs") as CollisionShape3D).disabled = false
		ped.global_position = ped.get_meta("stand_at", ped.global_position)
		ped.reset_physics_interpolation()
	model.position.y = 0.0
	model.rotation.x = 0.0
	var parts: Dictionary = model.get_meta("parts", {})
	for n in ["armL", "armR", "elbowL", "elbowR", "legL", "legR", "kneeL", "kneeR"]:
		if parts.has(n):
			(parts[n] as Node3D).rotation = Vector3.ZERO
	if ped.has_meta("partner"):
		var p: Variant = ped.get_meta("partner")
		ped.remove_meta("partner")
		if is_instance_valid(p) and (p as Node).has_meta("partner"):
			(p as Node).remove_meta("partner")
			stop(p)
	var cig := model.get_node_or_null("Cig")
	if cig:
		cig.queue_free()


## A short habit for a ped that has stopped walking.
static func idle_break(ped: Node3D) -> void:
	if not calm(ped) or ped.get("act") != "":
		return
	var pick := randf()
	if pick < 0.34:
		start(ped, "look", randf_range(2.5, 4.5))
	elif pick < 0.52:
		start(ped, "watch", 2.2)
	elif pick < 0.66:
		start(ped, "phone", randf_range(4.0, 7.0))
	elif pick < 0.84:
		start(ped, "smoke", randf_range(6.0, 10.0))
		_cigarette(ped.get("model"))
	else:
		sit_on_bench(ped, 14.0)


static func _cigarette(model: Node3D) -> void:
	var cig := MeshInstance3D.new()
	cig.name = "Cig"
	var box := BoxMesh.new()
	box.size = Vector3(0.02, 0.02, 0.09)
	cig.mesh = box
	cig.position = Vector3(0.03, 1.6, -0.2)
	model.add_child(cig)


## Walk to a free bench within `reach` metres and sit on it. False when there is none.
static func sit_on_bench(ped: Node3D, reach: float) -> bool:
	for b: Array in BENCHES:
		var at: Vector3 = b[0]
		if Vector2(at.x - ped.global_position.x, at.z - ped.global_position.z).length() > reach:
			continue
		var taken := false
		for o in ped.get_tree().get_nodes_in_group("pedestrians"):
			if o != ped and o.get("act") in ["to_bench", "sit"] and (o.get("act_at") as Vector3).distance_to(at) < 0.5:
				taken = true
		if taken:
			continue
		start(ped, "to_bench", 12.0, at)
		ped.set_meta("bench_yaw", b[1])
		return true
	return false


# ------------------------------------------------------------------ per tick
## Called every physics tick by ordinary pedestrians. True while the ped stays put (or steers itself).
static func tick(ped: CharacterBody3D, delta: float) -> bool:
	if not ped.get("state") in ["idle", "walk"]:
		return false
	var player := ped.get_tree().get_first_node_in_group("player") as CharacterBody3D
	if player != null and player.get("in_vehicle") != null and _dodge(ped, player.get("in_vehicle")):
		return false
	var near := INF
	if player != null and player.get("in_vehicle") == null:
		var away := ped.global_position - player.global_position
		away.y = 0.0
		var gap := away.length()
		near = gap
		if gap < SHOVE_GAP and gap > 0.01 and ped.get("act") != "sit" and ped.get("pose") != "sit":
			# intent counts: the player's own velocity is already zeroed by the collision
			var vel := Vector2(player.velocity.x, player.velocity.z)
			var dir := Vector2(away.x, away.z) / gap
			var into := vel.dot(dir)
			var f: Vector3 = player.call("facing_forward") if player.has_method("facing_forward") else Vector3.ZERO
			if Input.is_action_pressed("move_forward") and Vector2(f.x, f.z).dot(dir) > 0.5:
				into = maxf(into, 4.0 if not Input.is_action_pressed("sprint") else 6.0)
			if into > 0.4:
				stop(ped)
				_shove(ped, player, away / gap, into)
	if ped.has_node("TalkBox"):
		if ped.get("act") != "sit" and player != null:
			ped.call("_face", player.global_position, delta)
			return true
	_look(ped, player, near, delta)
	if ped.get("act") != "":
		return _run(ped, player, delta)
	if near < 5.0 and ped.get("state") == "walk" and temper(ped) == "friendly" and _ready_for(ped, "wave_at", 45000):
		start(ped, "wave", 1.8, player.global_position)
		return true
	if ped.get("state") == "idle":
		var next: int = ped.get_meta("break_at", 0)
		var now := Time.get_ticks_msec()
		if now >= next:
			ped.set_meta("break_at", now + randi_range(7000, 16000))
			if next != 0 and ped.get("role") == "ped" and not ped is InteriorNPC:
				idle_break(ped)
	return false


## Paying attention to the road: a car bearing down gets noticed, and they get out of its way.
static func _dodge(ped: CharacterBody3D, car: Node3D) -> bool:
	var v: Vector3 = (-car.global_transform.basis.z) * float(car.get("speed"))
	var to := ped.global_position - car.global_position
	to.y = 0.0
	v.y = 0.0
	var gap := to.length()
	if v.length() < 6.0 or gap > 16.0 or gap < 2.5 or v.normalized().dot(to / gap) < 0.86 or not _ready_for(ped, "dodged_at", 6000):
		return false
	var side := v.normalized().cross(Vector3.UP)
	if side.dot(to) < 0.0:
		side = -side
	stop(ped)
	UbcDriver.play(ped.get("model"), "Jog_Fwd_Loop", 0.6)
	var hop := ped.create_tween()
	hop.tween_method(func(_k: float) -> void: ped.move_and_collide(side * 0.11), 0.0, 1.0, 0.4)
	ped.call("say_line", SHOVED[temper(ped)][0])
	ped.call("scare", car.global_position, 4.0)
	return true


static func _ready_for(ped: Node, key: String, cooldown: int) -> bool:
	var now := Time.get_ticks_msec()
	if now < int(ped.get_meta(key, 0)):
		return false
	ped.set_meta(key, now + cooldown)
	return true


## Head turns: toward the trouble, toward a chat partner, toward the player, or a slow scan.
static func _look(ped: Node3D, player: Node3D, near: float, delta: float) -> void:
	var model: Node3D = ped.get("model")
	var act: String = ped.get("act")
	var at := Vector3.INF
	if act in REACTIONS or act == "chat":
		at = ped.get("act_at")
	elif (near < 4.5 and act != "watch") or ped.has_node("TalkBox"):
		at = player.global_position
	var yaw := 0.0
	if at != Vector3.INF:
		var d := at - ped.global_position
		yaw = wrapf(atan2(-d.x, -d.z) - model.rotation.y, -PI, PI)
		yaw = clampf(yaw, -1.2, 1.2) if absf(yaw) < 2.2 else 0.0
	elif act == "look":
		yaw = sin(float(ped.get("act_t")) * 2.1) * 1.1
	var cur: float = model.get_meta("look_yaw", 0.0)
	model.set_meta("look_yaw", lerpf(cur, yaw, clampf(6.0 * delta, 0.0, 1.0)))


static func _run(ped: CharacterBody3D, player: Node3D, delta: float) -> bool:
	var act: String = ped.get("act")
	var t: float = float(ped.get("act_t")) - delta
	ped.set("act_t", t)
	var at: Vector3 = ped.get("act_at")
	var model: Node3D = ped.get("model")
	if t <= 0.0:
		stop(ped)
		return false
	match act:
		"gawk", "phone", "cower":
			if at != Vector3.ZERO:
				ped.call("_face", at, delta)
		"wave":
			ped.call("_face", at, delta)
		"back":
			var away := ped.global_position - at
			away.y = 0.0
			away = away.normalized() if away.length() > 0.05 else Vector3.BACK
			ped.velocity = away * 1.8
			ped.velocity.y = -0.5
			ped.move_and_slide()
			ped.call("_face", at, delta)
			ped.set_meta("moving", 1.6)
			if t <= delta * 2.0:
				start(ped, "gawk", 3.5, at)
		"to_bench":
			var yaw: float = ped.get_meta("bench_yaw", 0.0)
			var front: Vector3 = at + Basis(Vector3.UP, yaw) * Vector3(0, 0, -0.75)
			if Vector2(front.x - ped.global_position.x, front.z - ped.global_position.z).length() > 0.3:
				ped.set_meta("moving", ped.call("_step_toward", front, ped.get("walk_speed"), delta))
			else:
				ped.set_meta("stand_at", ped.global_position)
				ped.set("act", "sit")
				ped.set("act_t", randf_range(12.0, 24.0))
				(ped.get("_cs") as CollisionShape3D).disabled = true
				ped.global_position = Vector3(at.x, ped.global_position.y, at.z)
				model.rotation.y = yaw
				ped.reset_physics_interpolation()
		"chat":
			var p: Variant = ped.get_meta("partner") if ped.has_meta("partner") else null
			if not is_instance_valid(p) or not calm(p) or p.get("act") != "chat":
				stop(ped)
				return false
			var other := p as Node3D
			ped.set("act_at", other.global_position)
			ped.call("_face", other.global_position, delta)
			if ped.global_position.distance_to(other.global_position) > 1.4:
				ped.set_meta("moving", ped.call("_step_toward", other.global_position, 1.1, delta))
			elif ped.has_meta("leads"):
				var next: float = float(ped.get_meta("turn_t", 0.3)) - delta
				if next <= 0.0:
					next = 3.0
					var turn: int = ped.get_meta("turn", 0)
					ped.set_meta("turn", turn + 1)
					var who: Node3D = ped if turn % 2 == 0 else other
					var topic: String = [".greet", ".weather", ".weather", ".nice"][turn % 4]
					who.call("say_line", NpcLines.pick(voice_group(who) + topic)["text"])
					UbcDriver.play(who.get("model"), "Idle_Talking_Loop", 2.6)
				ped.set_meta("turn_t", next)
	return true


## Pair up two calm walkers for a chat (called by AmbientCrowd).
static func pair(a: Node3D, b: Node3D, seconds := 14.0) -> void:
	start(a, "chat", seconds + 4.0, b.global_position)
	start(b, "chat", seconds + 4.0, a.global_position)
	a.set_meta("partner", b)
	b.set_meta("partner", a)
	a.set_meta("leads", true)
	a.set_meta("turn", 0)
	b.remove_meta("leads")


## Pose overrides applied after the walk animation; work on the doll pivots, which the skinned arms also follow.
static func pose(ped: Node3D) -> void:
	var model: Node3D = ped.get("model")
	var parts: Dictionary = model.get_meta("parts", {})
	if not parts.has("armR"):
		return
	var head: Node3D = parts["head"]
	head.rotation.y += float(model.get_meta("look_yaw", 0.0))
	var act: String = ped.get("act")
	if act == "":
		return
	var t: float = ped.get("act_t")
	var arm_r: Node3D = parts["armR"]
	var arm_l: Node3D = parts["armL"]
	var skinned := model.has_meta("skeleton")
	match act:
		"wave":
			arm_r.rotation = Vector3(0, 0, 2.5 + sin(t * 11.0) * 0.3)
			(parts["elbowR"] as Node3D).rotation.x = 0.3
		"phone":
			arm_r.rotation = Vector3(1.0, 0, 0.6)
			(parts["elbowR"] as Node3D).rotation.x = 2.3
		"watch":
			head.rotation.x = -0.35
		"smoke":
			if fposmod(t, 3.2) < 1.3:
				arm_r.rotation = Vector3(0.9, 0, 0.6)
				(parts["elbowR"] as Node3D).rotation.x = 2.2
			model.rotation.x = 0.07   # leaning back on the heels
		"cower":
			for s in ["L", "R"]:
				(parts["arm" + s] as Node3D).rotation.x = 2.5
				(parts["elbow" + s] as Node3D).rotation.x = 1.4
				if not skinned:
					(parts["leg" + s] as Node3D).rotation.x = 1.0
					(parts["knee" + s] as Node3D).rotation.x = -1.9
			if not skinned:
				model.position.y = -0.4
		"sit":
			CharacterBuilder.seat_pose(model)
			model.position.y = -0.4
			arm_l.rotation.z = -0.06


# ------------------------------------------------------------------ contact
static func _shove(ped: CharacterBody3D, player: CharacterBody3D, dir: Vector3, force: float) -> void:
	# the body really gives way: harder contact, longer slide
	ped.move_and_collide(dir * minf(force, 7.0) * 0.045)
	var now := Time.get_ticks_msec()
	if now - int(ped.get_meta("shoved_at", -10000)) < 1400:
		return
	var count: int = 1 if now - int(ped.get_meta("shoved_at", -100000)) > 25000 else int(ped.get_meta("shoves", 0)) + 1
	ped.set_meta("shoved_at", now)
	ped.set_meta("shoves", count)
	var mood := temper(ped)
	var model: Node3D = ped.get("model")
	UbcDriver.play(model, "Hit_Chest" if force > 2.5 else "Hit_Head")
	ped.call("say_line", SHOVED[mood][(count - 1) % (SHOVED[mood] as Array).size()])
	if force > 5.0:
		ped.call("take_hit", 4.0, "shove", dir)   # a running shoulder check staggers them
	elif count >= 3:
		if mood == "grumpy":
			_shove_back(ped, player)
			ped.set_meta("shoves", 0)
		else:
			ped.call("scare", player.global_position, 5.0)
	event(ped.get_tree(), ped.global_position, 1, ped)


static func _shove_back(ped: CharacterBody3D, player: CharacterBody3D) -> void:
	var dir := ped.global_position - player.global_position
	dir.y = 0.0
	dir = dir.normalized()
	ped.call("_face", player.global_position, 1.0)
	UbcDriver.play(ped.get("model"), "Punch_Jab")
	player.velocity -= dir * 9.0
	player.move_and_collide(-dir * 0.35)


# ------------------------------------------------------------------ trouble
## Something happened at `at`: 1 a shove or fender bender, 2 a fight or crash, 3 gunfire or somebody run over.
## Bystanders answer by temper and distance; each has a cooldown and at most two of them speak.
static func event(tree: SceneTree, at: Vector3, severity: int, except: Node = null) -> int:
	var radius: float = [0.0, 9.0, 18.0, 28.0][severity]
	var reacted := 0
	var spoke := 0
	var now := Time.get_ticks_msec()
	for o in tree.get_nodes_in_group("pedestrians"):
		var ped := o as Node3D
		if ped == null or ped == except or ped is InteriorNPC or not calm(ped) or ped.has_node("TalkBox"):
			continue
		var d := ped.global_position.distance_to(at)
		if d > radius or (now < int(ped.get_meta("react_at", 0)) and severity <= int(ped.get_meta("react_sev", 0))):
			continue
		var what := reaction(temper(ped), severity, d)
		ped.set_meta("react_at", now + 9000)
		ped.set_meta("react_sev", severity)
		if what == "flee":
			stop(ped)
			ped.call("scare", at, 5.0)
		elif what == "yell":
			start(ped, "gawk", 4.0, at)
		else:
			start(ped, what, 1.3 if what == "back" else randf_range(4.0, 6.5), at)
		if spoke < 2 and REACT_LINES.has(what):
			spoke += 1
			var pool: Array = REACT_LINES[what]
			ped.call("say_line", pool[randi() % pool.size()])
		reacted += 1
		if reacted >= 8:
			break
	return reacted


static func reaction(mood: String, severity: int, distance: float) -> String:
	var close := distance < 7.0
	match mood:
		"jumpy":
			if severity == 1:
				return "back"
			return "cower" if severity == 3 and close else "flee"
		"grumpy":
			if severity == 3:
				return "back" if close else "phone"
			return "yell"
		_:
			if severity == 3:
				return "cower" if close else "phone"
			if severity == 2:
				return "back" if close else "gawk"
			return "gawk"


## Sideways nudge so walkers go round the player and each other (recomputed a few times a second).
static func steer(ped: Node3D, dir: Vector3) -> Vector3:
	var now := Time.get_ticks_msec()
	if now >= int(ped.get_meta("steer_at", 0)):
		ped.set_meta("steer_at", now + 150)
		var push := Vector3.ZERO
		var others := ped.get_tree().get_nodes_in_group("pedestrians")
		var player := ped.get_tree().get_first_node_in_group("player")
		if player != null and player.get("in_vehicle") == null:
			others.append(player)
		var side := Vector3(-dir.z, 0.0, dir.x)
		for o in others:
			if o == ped or (ped.has_meta("partner") and o == ped.get_meta("partner")):
				continue
			var to: Vector3 = (o as Node3D).global_position - ped.global_position
			to.y = 0.0
			var d := to.length()
			if d > 1.8 or d < 0.01 or dir.dot(to / d) < 0.3:
				continue
			push += side * (-1.0 if side.dot(to) > 0.05 else 1.0) * (1.8 - d)
		ped.set_meta("steer", push.limit_length(1.2))
	var out: Vector3 = dir + (ped.get_meta("steer") as Vector3)
	return out.normalized() if out.length() > 0.05 else dir
