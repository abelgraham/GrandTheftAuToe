extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var script: GDScript = load("res://scripts/online/lobby.gd")
	var stable: Control = script.new()
	root.add_child(stable)
	check(stable._server == null and stable._mode.visible, "stable keeps the public server and accounts")
	stable.free()
	ProjectSettings.set_setting("application/config/name", "St. Cloud: Aaron & Oz Beta")
	var beta: Control = script.new()
	root.add_child(beta)
	check(beta._server != null and beta._server.text == "ws://127.0.0.1:9443/", "beta asks for a private server")
	check(not beta._mode.visible, "beta offers no public accounts")
	check(beta.session._validate(beta._server.text, false) == "", "the default private address is accepted")
	beta.free()
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
