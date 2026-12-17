extends SceneTree
## Runs every odd job end to end with real hold-E input: door pickup, heat, fence, payout.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s tests/job_test.gd
var fails := 0
var MS: Node
var WT: Node
var EC: Node


func check(c: bool, msg: String) -> void:
	print(("PASS  " if c else "FAIL  ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait_step(id: String, timeout: float) -> bool:
	var t := 0.0
	while MS.current_step_id() != id and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return MS.current_step_id() == id


func _run() -> void:
	MS = root.get_node("Missions")
	WT = root.get_node("Wanted")
	EC = root.get_node("Economy")
	MS = root.get_node("Missions")
	WT = root.get_node("Wanted")
	EC = root.get_node("Economy")
	GameConfig.start_mode = "new"
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await create_timer(0.5).timeout
	MS.abort()
	MS.completed["past_due"] = true
	# No loot box, no LOOT label anywhere under the job interactable or the scene.
	check(g.job_it.get_child_count() == 0, "job interactable has no mesh or label children")
	var labels := 0
	for n in g.find_children("*", "Label3D", true, false):
		if "LOOT" in (n as Label3D).text:
			labels += 1
	check(labels == 0, "no LOOT label in the world")
	for spot in GameConfig.JOB_SPOTS:
		var name: String = spot["name"]
		var cash0: int = EC.cash
		WT.reset()
		g.player.global_position = spot["pos"] + Vector3(0, 5, 0)
		MS.start(MissionData.make_job(spot, 120))
		g.player.teleport_to(spot["pos"] + Vector3(0, 0.1, 0))
		check(await _wait_step("steal", 5), name + ": reached door -> steal step")
		await create_timer(0.3).timeout
		# the spot must be standable: no static collider overlapping the player capsule
		var shape := CapsuleShape3D.new()
		shape.radius = 0.4
		shape.height = 1.7
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis.IDENTITY, spot["pos"] + Vector3(0, 1.0, 0))
		q.collision_mask = 1
		var hits: Array = g.get_world_3d().direct_space_state.intersect_shape(q, 8)
		check(hits.is_empty(), name + ": spot is not inside geometry (%d hits)" % hits.size())
		check(g.job_it.available_now(), name + ": interaction available at door")
		var held := 0.0
		Input.action_press("interact")
		while MS.current_step_id() == "steal" and held < 6.0:
			await create_timer(0.1).timeout
			held += 0.1
		Input.action_release("interact")
		check(MS.current_step_id() != "steal", name + ": hold-E completed pickup in %.1fs" % held)
		check(WT.heat > 0 or MS.current_step_id() == "escape", name + ": theft raises heat")
		WT.reset()
		check(await _wait_step("fence", 12), name + ": heat clears -> fence")
		g.player.teleport_to(GameConfig.loc("garage_fence"))
		await create_timer(0.3).timeout
		for it in g.actors.get_children():
			if it.has_method("trigger") and it.get("id") == "fence":
				it.call("trigger")
		await create_timer(0.5).timeout
		check(not MS.is_active() and EC.cash >= cash0 + 120, name + ": job paid and finished (cash %d -> %d)" % [cash0, EC.cash])
		check(not g.job_it.active and not g.fence_it.active, name + ": props cleared")
	print("RESULT: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
