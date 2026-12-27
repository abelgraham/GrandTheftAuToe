class_name PlayerGun
extends Node
## How a gun is handled: magazines and reloading, recoil, and keeping it in Aaron's actual hand
## with the arm posed by the pistol animations.

const MAG := {"mitten_popper": 8, "walleye_scattergun": 4, "hotdish_hose": 45, "opener_rifle": 5, "tot_mortar": 1}
const RELOAD_S := {"mitten_popper": 1.0, "walleye_scattergun": 1.6, "hotdish_hose": 2.0, "opener_rifle": 1.8, "tot_mortar": 1.4}

var player: Player
var reloading := false
var _mag := {}            # weapon id -> rounds loaded (not saved: a reload tops it up)
var _left := 0.0
var _kick := 0.0          # 1 just fired, back to 0
var _skel: Skeleton3D
var _hand := -1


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
	var pitch: float = -player.cam_rig.pitch if player.cam_rig != null else 0.0
	var pose := "Pistol_Idle_Loop"
	if aim:
		pose = "Pistol_Aim_Up" if pitch > 0.25 else ("Pistol_Aim_Down" if pitch < -0.45 else "Pistol_Aim_Neutral")
	model.set_meta("gun_pose", pose)
	_hold(model, aim, pitch)


## The gun follows the hand bone; where it points follows where he is aiming.
func _hold(model: Node3D, aim: bool, pitch: float) -> void:
	var gun: Node3D = player.held_gun()
	if gun == null:
		return
	if _skel == null or not is_instance_valid(_skel) or not model.is_ancestor_of(_skel):
		var found := model.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return
		_skel = found[0]
		_hand = _skel.find_bone("hand_r")
	if _hand < 0:
		return
	var at := (_skel.global_transform * _skel.get_bone_global_pose(_hand)).origin
	var tilt := clampf(pitch * 0.6, -0.7, 0.7) if aim else -0.75      # lowered: muzzle toward the snow
	var rise := _kick * _kick
	var basis := model.global_basis.orthonormalized() * Basis(Vector3.RIGHT, tilt + rise * 0.45 - (0.5 if reloading else 0.0))
	gun.global_transform = Transform3D(basis, at + basis * Vector3(0, 0.03, -0.04 + rise * 0.09))
