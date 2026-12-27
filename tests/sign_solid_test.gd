extends SceneTree
## Every family of sign stops Aaron on foot; the breakable ones still break under a car.
##   godot --headless --path . -s tests/sign_solid_test.gd

var fails := 0
var g: Node


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


## True when a 2.4 m walk at `post` from any of four sides is stopped short.
func _blocks(post: Vector3) -> bool:
	for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var from := Transform3D(Basis.IDENTITY, Vector3(post.x, 0.12, post.z) - d * 1.2)
		if g.player.test_move(from, d * 2.4):
			return true
	return false


## Where one post of a two-post guide board stands.
func _post_of(at: Array, w: float) -> Vector3:
	var yaw: float = at[1]
	return (at[0] as Vector3) + Vector3(cos(yaw), 0, -sin(yaw)) * w * 0.38 - Vector3(sin(yaw), 0, cos(yaw)) * 0.14


func _run() -> void:
	g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	for i in 40:
		await physics_frame
	check(g.player.collision_mask & 64 != 0, "the walker collides with the sign layer")

	# [family, post position]
	for s: Array in [
			["metro route shield (US 10)", SouthMetro.beside(14.0, 7.6)[0]],
			["metro speed limit", SouthMetro.beside(70.0, 7.6)[0]],
			["metro guide board", _post_of(SouthMetro.beside(40.0, 12.0), 8.0)],
			["metro stop sign", Vector3(273.5, 0, 578.0)],
			["metro street blades", Vector3(280.0 - 5.9, 0, 372.0 - 5.9)],
			["metro nameplate", Vector3(214.0 - 4.2, 0, 325.0)],
			["old town street blades", Vector3(5.9, 0, -5.9)],
			["Highway 23 shield", Vector3(-226.0, 0, -6.6)],
			["Rockville sign post", Vector3(-158.0, 0, -8.0)],
			["town approach sign", Vector3(88.0, 0, 7.5)],
			["Sauk Rapids pylon", Vector3(175.5, 0, -70.0)],
			["service lane sign", Vector3(-52.8, 0, 21.0)],
			["airport restricted sign (STC)", Vector3(294.0, 0, 9.0)],
			["airport restricted sign (MSP)", Vector3(250.0, 0, 713.0)],
			]:
		check(_blocks(s[1]), "walking into the %s is blocked" % s[0])

	var props: Node = g.find_children("Destructibles", "", true, false)[0]
	var tried := {}
	for i in props.props.size():
		var e: Dictionary = props.props[i]
		var kind: String = e["type"]
		if kind == "cone" or tried.has(kind):
			continue
		tried[kind] = i
		check(_blocks(e["pos"]), "walking into a %s is blocked" % kind)
	var k: int = tried["sign"]
	props.smash(k, Vector3(0, 0, -10))
	await physics_frame
	await physics_frame
	check((props.props[k]["body"] as StaticBody3D).collision_layer == 0, "a smashed sign no longer blocks")
	var car_mask := 1 | 2 | 4
	check((props.props[tried["hydrant"]]["body"] as StaticBody3D).collision_layer & car_mask == 0, "cars are not stopped by props, so they can still break them")
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
