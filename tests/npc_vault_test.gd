extends SceneTree
## Pedestrians and officers go over a low wall or up onto a deep block instead of grinding against it, only near the
## camera, and the body plays the vault / climb clip meanwhile.

var fails := 0
var world: Node3D


func check(c: bool, msg: String) -> void:
	print(("ok   " if c else "FAIL ") + msg)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	b.position = at
	world.add_child(b)


func _ped(at: Vector3):
	var p = load("res://scripts/actors/ped_npc.gd").new()
	p.role = "ped"
	p.npc_id = "v%d" % randi()
	p.look_seed = 4
	world.add_child(p)
	p.global_position = at
	return p


## Makes `p` run toward -Z for `secs`; returns [vaulted, highest y, clip layer seen].
func _flee(p, secs: float) -> Array:
	p.scare(p.global_position + Vector3(0, 0, 5), secs + 1.0)
	var out := [false, 0.0, ""]
	var drv := p.model.get_node("SkeletonDriver") as UbcDriver
	for i in int(secs * 60.0):
		await physics_frame
		await process_frame
		if p.vault.active:
			out[0] = true
			drv.refresh_now(0.016)
			out[2] = drv._layer
		out[1] = maxf(out[1], p.global_position.y)
	return out


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	_box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 3, 8)
	cam.current = true
	_box(Vector3(0, 0.5, -3), Vector3(6, 1.0, 0.3))        # fence
	_box(Vector3(10, 0.6, -5), Vector3(6, 1.2, 4.0))       # loading dock
	_box(Vector3(200 - 120, 0.5, -3), Vector3(6, 1.0, 0.3))  # fence far from the camera
	for i in 3:
		await physics_frame

	var a = _ped(Vector3(0, 0, 0))
	var r: Array = await _flee(a, 2.5)
	check(r[0] and a.global_position.z < -3.5, "fleeing ped vaults the fence (z %.1f)" % a.global_position.z)
	check(r[2] == "Vault_Over", "with the vault clip (%s)" % r[2])
	check(a.global_position.y < 0.3, "and lands on the ground")

	var b = _ped(Vector3(10, 0, -1.5))
	r = await _flee(b, 1.6)
	check(r[0] and r[1] > 1.0, "fleeing ped climbs the dock (height %.1f)" % r[1])
	check(r[2] == "Climb_Up", "with the climb clip (%s)" % r[2])

	var far = _ped(Vector3(80, 0, 0))
	r = await _flee(far, 2.0)
	check(not r[0] and far.global_position.z > -3.0, "no vaulting away from the camera")

	var cop = load("res://scripts/actors/police_officer.gd").new()
	world.add_child(cop)
	cop.global_position = Vector3(-2, 0, 0)
	cop.set_physics_process(false)
	var went := false
	for i in 200:
		await physics_frame
		if cop._vaulting(1.0 / 60.0):
			went = true
		else:
			cop._move(Vector3(-2, 0, -9), 4.0, 1.0 / 60.0)
	check(went and cop.global_position.z < -3.5, "officer vaults it too (z %.1f)" % cop.global_position.z)

	print("RESULT: %d failure(s)" % fails)
	quit(fails)
