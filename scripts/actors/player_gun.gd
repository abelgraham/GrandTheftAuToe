class_name PlayerGun
extends Node
## How a gun is handled: magazines and reloading, recoil, where it is carried and aimed, and both
## arms reaching for it (two-bone IK over whatever the body is playing).

const MAG := {"mitten_popper": 8, "walleye_scattergun": 4, "hotdish_hose": 45, "opener_rifle": 5, "tot_mortar": 1}
const RELOAD_S := {"mitten_popper": 1.0, "walleye_scattergun": 1.6, "hotdish_hose": 2.0, "opener_rifle": 1.8, "tot_mortar": 1.4}

var player: Player
var reloading := false
var _mag := {}            # weapon id -> rounds loaded (not saved: a reload tops it up)
var _left := 0.0
var _kick := 0.0          # 1 just fired, back to 0
var _skel: Skeleton3D
var _driver: UbcDriver


func _ready() -> void:
	process_priority = 100   # after the skeleton has been posed this frame


func loaded(id: String) -> int:
	var total := player.ammo_of(id)
	return mini(int(_mag.get(id, MAG.get(id, 1))), total)


func ammo_text(id: String) -> String:
	if reloading and id == player.weapon_id:
		return "reloading"
	return "%d/%d" % [loaded(id), maxi(0, player.ammo_of(id) - loaded(id))]


## Called as the trigger is pulled. False means no shot this time.
func take_round(id: String) -> bool:
	if reloading:
		return false
	if loaded(id) <= 0:
		reload()
		return false
	_mag[id] = loaded(id) - 1
	_kick = 1.0
	UbcDriver.play(player.model, "Pistol_Shoot", 0.25)
	if loaded(id) - 1 < 0 and player.ammo_of(id) > 1:
		_auto_reload.call_deferred()
	return true


func _auto_reload() -> void:
	await get_tree().create_timer(0.35, false).timeout
	if is_inside_tree() and Weapons.is_gun(player.weapon_id) and loaded(player.weapon_id) <= 0:
		reload()


func reload() -> void:
	var id := player.weapon_id
	if reloading or not Weapons.is_gun(id):
		return
	if loaded(id) >= mini(int(MAG[id]), player.ammo_of(id)):
		return   # already full, or nothing left to put in
	reloading = true
	_left = float(RELOAD_S[id])
	UbcDriver.play(player.model, "Pistol_Reload", _left)
	if player.feel != null:
		player.feel.play("car_door", -16.0)


func cancel() -> void:
	reloading = false
	_left = 0.0


func _process(delta: float) -> void:
	var model := player.model
	if model == null:
		return
	var id := player.weapon_id
	var armed := Weapons.is_gun(id) and player.in_vehicle == null and not player.tumble.tumbling
	if reloading:
		_left -= delta
		if not armed:
			cancel()
		elif _left <= 0.0:
			reloading = false
			_mag[id] = mini(int(MAG[id]), player.ammo_of(id))
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	if not armed:
		if model.has_meta("gun_pose"):
			model.remove_meta("gun_pose")
		if player.in_vehicle == null and not player.tumble.tumbling and Weapons.is_item(id):
			_hold(model, false, 0.0)   # the hockey stick rides in his hand too
		return
	var aim := player.aiming or _kick > 0.0
	var pitch: float = player.cam_rig.pitch + 0.08 if player.cam_rig != null else 0.0   # camera looks a little down on him
	if aim:
		model.set_meta("gun_pose", "Pistol_Aim_Neutral")
	elif model.has_meta("gun_pose"):
		model.remove_meta("gun_pose")   # carried low: the free arm swings as usual
	_hold(model, aim, pitch)


## Where the gun sits relative to Aaron (model space, he faces -Z), and how it is tilted.
func _placement(model: Node3D, long: bool, aim: bool, pitch: float) -> Transform3D:
	var at: Vector3
	var turn := Basis.IDENTITY
	var rise := _kick * _kick
	if aim:
		var tilt := clampf(pitch, -1.0, 1.0)
		turn = Basis(Vector3.RIGHT, tilt + rise * (0.16 if long else 0.4))
		var shoulder := Vector3(0.14 if long else 0.1, 1.39, 0.0)   # aim pivots about the shoulder
		var out := Vector3(0.0, -0.03, -0.27 if long else -0.52)
		at = shoulder + Basis(Vector3.RIGHT, tilt) * out + Vector3(0, 0, rise * 0.06)
	elif player.weapon_id == "hockey_stick":
		turn = Basis(Vector3.UP, 0.2) * Basis(Vector3.RIGHT, -0.72)
		at = Vector3(0.19, 1.02, -0.2)
	elif long:   # carried across the body, muzzle down and to the left
		turn = Basis(Vector3.UP, 0.75) * Basis(Vector3.RIGHT, -0.5)
		at = Vector3(0.2, 1.08, -0.2)
	else:        # pistol low along the thigh
		turn = Basis(Vector3.RIGHT, -1.15)
		at = Vector3(0.27, 0.86, -0.1)
	if reloading:
		turn = Basis(Vector3.RIGHT, -0.35) * turn * Basis(Vector3.FORWARD, 0.6)
		at += Vector3(-0.05, -0.08, 0.06)
	var frame := model.global_transform.orthonormalized()
	var size := model.global_basis.get_scale().y
	return Transform3D(frame.basis * turn, frame.origin + frame.basis * (at * size))


## Put the gun where it belongs, then bring the hands to it.
func _hold(model: Node3D, aim: bool, pitch: float) -> void:
	var gun: Node3D = player.held_gun()
	if gun == null:
		return
	if _skel == null or not is_instance_valid(_skel) or not model.is_ancestor_of(_skel):
		var found := model.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return
		_skel = found[0]
	var hold: Dictionary = WeaponBuilder.HOLD.get(player.weapon_id, {})
	if hold.is_empty():
		return
	var long: bool = hold["long"]
	gun.global_transform = _placement(model, long, aim, pitch)
	_grip(model, "r")
	var back := gun.global_basis.z
	# the wrists sit just behind and below what the fingers wrap around
	_reach("r", gun.global_position + back * 0.07 + gun.global_basis.y * -0.02, Vector3(0.7, -1.0, 0.3), model)
	if long or aim:
		var fore: Vector3 = hold["fore"]
		if reloading:   # the off hand goes to the belt and back
			var dip := sin(clampf(1.0 - _left / float(RELOAD_S.get(player.weapon_id, 1.0)), 0.0, 1.0) * PI)
			fore += Vector3(-0.1, -0.35, 0.2) * dip
		_grip(model, "l")
		_reach("l", gun.to_global(fore) + back * 0.05 + gun.global_basis.x * -0.035, Vector3(-0.8, -1.0, 0.2), model)


## Close the fingers round it, borrowing the curl from the library's aiming pose.
func _grip(model: Node3D, side: String) -> void:
	if _driver == null or not is_instance_valid(_driver) or _driver.model != model:
		_driver = null
		var found := model.find_children("*", "Node", true, false).filter(func(n: Node) -> bool: return n is UbcDriver)
		if found.is_empty():
			return
		_driver = found[0]
	if not UbcDriver._anims.has("Pistol_Aim_Neutral"):
		return
	var pose: Array = _driver._pose("Pistol_Aim_Neutral", 0.0)
	for finger in ["thumb", "index", "middle", "ring", "pinky"]:
		for joint in 3:
			var bone := _skel.find_bone("%s_0%d_%s" % [finger, joint + 1, "r"])
			var mine := _skel.find_bone("%s_0%d_%s" % [finger, joint + 1, side])
			if bone < 0 or mine < 0 or bone >= pose.size():
				continue
			var q: Quaternion = pose[bone]
			if side == "l":   # mirror of the right hand
				q = Quaternion(q.x, -q.y, -q.z, q.w)
			_skel.set_bone_pose_rotation(mine, q)


## Two-bone reach: bend the elbow toward `pole` (model space) so the wrist lands on `target` (world).
func _reach(side: String, target: Vector3, pole: Vector3, model: Node3D) -> void:
	var up := _skel.find_bone("upperarm_" + side)
	var low := _skel.find_bone("lowerarm_" + side)
	var hand := _skel.find_bone("hand_" + side)
	if up < 0 or low < 0 or hand < 0:
		return
	var inv := _skel.global_transform.affine_inverse()
	var goal := inv * target
	var bend_dir := (inv.basis * (model.global_basis * pole)).normalized()
	var s := _skel.get_bone_global_pose(up).origin
	var e := _skel.get_bone_global_pose(low).origin
	var h := _skel.get_bone_global_pose(hand).origin
	var a := s.distance_to(e)
	var b := e.distance_to(h)
	var to := goal - s
	var d := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.001)
	var dir := to.normalized()
	var side_dir := (bend_dir - dir * bend_dir.dot(dir)).normalized()
	var c := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var elbow := s + dir * a * c + side_dir * a * sqrt(1.0 - c * c)
	_swing(up, (e - s).normalized(), (elbow - s).normalized())
	e = _skel.get_bone_global_pose(low).origin
	h = _skel.get_bone_global_pose(hand).origin
	_swing(low, (h - e).normalized(), (s + dir * d - e).normalized())


## Turn a bone so that the direction `from` (skeleton space) becomes `to`.
func _swing(bone: int, from: Vector3, to: Vector3) -> void:
	if from.is_zero_approx() or to.is_zero_approx():
		return
	var world := Quaternion(from, to) * _skel.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	var parent := _skel.get_bone_parent(bone)
	var base := _skel.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	_skel.set_bone_pose_rotation(bone, (base.inverse() * world).normalized())
