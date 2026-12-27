extends Node
## Idle habits for standing people: working gestures, chatter, sips, shivering, shovelling, dancing to the jukebox.
## Cheap: thinks a few times a second and only near the camera. Load with preload, attach with give(model, role).

const FAR := 32.0
const ACTS := {
	"clerk": ["Interact", "Interact", "Idle_Talking_Loop", "PickUp_Table", "Phone_Talk", "Drink"],
	"bartender": ["Interact", "PickUp_Table", "Idle_Talking_Loop", "Interact"],
	"cheeto": ["Idle_Talking_Loop", "Interact", "sip"],
	"bank": ["Interact", "Interact", "Idle_Talking_Loop"],
	"patron": ["sip", "sip", "Idle_Talking_Loop"],
	"vendor": ["blow", "shiver", "Idle_Talking_Loop", "Interact"],
	"ped": ["shiver", "blow", "shiver", "shovel", "Idle_Talking_Loop", "Phone_Look", "Drink"],
	"cook": ["Interact", "PickUp_Table", "Fixing_Kneeling"],
	"work": ["Interact", "Fixing_Kneeling", "PickUp_Table"],
	"sit": ["Sitting_Talking_Loop", "Drink", "Eat", "Phone_Look", "Sitting_Talking_Loop"],
	"stand": ["Idle_Talking_Loop", "Interact", "Dance_Loop", "sip"],
}

var model: Node3D
var role := ""
var _wait := 2.0
var _pose_t := 0.0     # seconds left in a hand-posed act (sip, blow)
var _pose := ""
var _tick := 0.0


static func give(target: Node3D, as_role: String) -> void:
	if target == null or not ACTS.has(as_role):
		return
	var n := new()
	n.model = target
	n.role = as_role
	n._wait = randf_range(0.5, 5.0)
	target.add_child(n)


func _process(dt: float) -> void:
	_tick += dt
	if _pose_t > 0.0:
		_pose_step(dt)
		_tick = 0.0
		return
	if _tick < 0.25:
		return
	var step := _tick
	_tick = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null or not model.is_visible_in_tree() or not model.has_meta("parts") \
			or cam.global_position.distance_squared_to(model.global_position) > FAR * FAR:
		return
	if not _free():
		return
	_wait -= step
	var jukebox := get_tree().get_first_node_in_group("jukebox") as Node3D
	if role in ["patron", "stand"] and jukebox != null and jukebox.call("playing") \
			and jukebox.global_position.distance_to(model.global_position) < 11.0:
		if not model.has_meta("action"):
			UbcDriver.play(model, "Dance_Loop", 3.0)
		return
	if _wait > 0.0:
		return
	_wait = randf_range(4.0, 11.0)
	var list: Array = ACTS[role]
	act(list[randi() % list.size()])


## Nobody gestures while the game is posing them (hands up, aiming, fighting, running a PedSocial act).
func _free() -> bool:
	var owner_node := model.get_parent()
	if owner_node != null:
		var state: Variant = owner_node.get("state")
		if state != null and str(state) != "idle" and str(state) != "walk":
			return false
		if owner_node.get("cowering") == true or str(owner_node.get("act")) not in ["", "<null>"]:
			return false
	var parts: Dictionary = model.get_meta("parts")
	var arm := parts.get("armL") as Node3D
	return arm != null and arm.rotation.x < 1.3 and absf(arm.rotation.z) < 0.5


func act(what: String) -> void:
	match what:
		"sip":
			UbcDriver.play(model, "Drink")
		"blow":
			_pose = what
			_pose_t = 2.2
			model.set_meta("pose_arms", true)
		"shiver":
			model.set_meta("shiver_until", Time.get_ticks_msec() + 2600)
		"shovel":
			UbcDriver.play(model, "Push_Loop", 3.0)
		"Sitting_Talking_Loop", "Dance_Loop", "Idle_Talking_Loop", "Fixing_Kneeling":
			UbcDriver.play(model, what, 3.2)
		_:
			UbcDriver.play(model, what)


func _pose_step(dt: float) -> void:
	_pose_t -= dt
	var parts: Dictionary = model.get_meta("parts")
	var done := _pose_t <= 0.0 or not _free()
	var lift := 0.0 if done else minf(1.0, minf(2.2 - _pose_t, _pose_t) * 3.0)
	(parts["armR"] as Node3D).rotation.x = 0.75 * lift
	(parts["elbowR"] as Node3D).rotation.x = 2.0 * lift
	(parts["armL"] as Node3D).rotation.x = 0.7 * lift   # both hands cupped at the mouth
	(parts["elbowL"] as Node3D).rotation.x = 2.0 * lift
	if done:
		_pose_t = 0.0
		model.remove_meta("pose_arms")
