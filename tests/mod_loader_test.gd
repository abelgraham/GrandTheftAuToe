extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var g: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 30:
		await physics_frame
	var mods: Node = g.get_node_or_null("Mods")
	check(mods != null, "the loader runs with the story")
	for file in ["hello.gd", "armory_drop.gd", "fast_traffic.gd"]:
		check(mods.load_mod(g, "res://mods/examples/" + file), "example %s loads" % file)
	var bad := "user://bad_mod.gd"
	FileAccess.open(bad, FileAccess.WRITE).store_string("extends RefCounted\n")
	check(not mods.load_mod(g, bad) and mods.failed.has(bad), "a mod without setup() is reported, not run")
	for id in ["mod_armory"]:
		var crate: Node = get_nodes_in_group("interactables").filter(func(n: Node) -> bool: return n.id == id)[0]
		crate.trigger()
		check(g.player.owns("opener_rifle"), "the armory crate example hands out weapons")
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
