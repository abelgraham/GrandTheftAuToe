extends SceneTree
## Walk into the diner, order with E through the real menu button, watch Aaron eat and fill out.

var fails := 0


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var p: Node3D = g.get("player")
	var eco: Node = root.get_node("Economy")
	eco.add_cash(200)
	var counter: Node3D = g.find_child("diner_walkin_counter", true, false)
	p.call("teleport_to", counter.global_position + Vector3(0, 0.1, 0))
	for i in 40:
		await physics_frame
	check(String(p.get("prompt")).contains("Order food"), "prompt is the counter, not a chat: '%s'" % p.get("prompt"))
	Input.action_press("interact")
	await physics_frame
	await physics_frame
	Input.action_release("interact")
	await process_frame
	var menu: Node = g.get("shop_menu")
	check(menu.visible, "food menu opens")
	var skel: Skeleton3D = p.get("model").get_meta("skeleton")
	var pelvis := skel.find_bone("pelvis")
	var before_w := skel.get_bone_pose_scale(pelvis).z
	var cash: int = eco.cash
	var bought := false
	for b: Button in menu.find_children("*", "Button", true, false):
		if not b.disabled and b.is_visible_in_tree() and not b.text.to_lower().contains("close") and not b.text.to_lower().contains("leave"):
			b.pressed.emit()
			await create_timer(0.2).timeout
			if eco.cash < cash:
				bought = true
				break
	check(bought, "buying costs money (%d -> %d)" % [cash, eco.cash])
	if menu.visible:
		menu.call("close_menu")
	await create_timer(6.0).timeout
	var after_w := skel.get_bone_pose_scale(pelvis).z
	check(after_w > before_w, "Aaron got bigger (%.3f -> %.3f)" % [before_w, after_w])
	print("RESULT: %d failure(s)" % fails)
	quit(fails)
