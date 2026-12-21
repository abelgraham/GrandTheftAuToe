class_name SkeletonDriver
extends Node
## Copies the rotations of the (invisible) rigid pivot tree of a CharacterBuilder humanoid onto the bones of the
## skinned body, so every existing animation/pose/weight hook keeps working. See PedAtlas.PART_TO_BONE.

const FAR := 60.0
var model: Node3D
var skeleton: Skeleton3D
var parts: Dictionary = {}
var _map: Array = []  # {part, bone, rest_rot (local), rg (rest global rot), rest_pos, rest_scale}
var _frame := 0
var _head_base := 1.0
var _leg_x := {}


const ARM_IN := 17.0  ## the mesh rests in an A-pose (20 deg out); pull the arms down to hang naturally


func setup(p_model: Node3D, p_skel: Skeleton3D, p_parts: Dictionary) -> void:
	model = p_model
	skeleton = p_skel
	parts = p_parts
	_head_base = float(model.get_meta("head_scale", 1.0))
	for part in PedAtlas.PART_TO_BONE:
		if not parts.has(part):
			continue
		var bi := skeleton.find_bone(PedAtlas.PART_TO_BONE[part])
		if bi < 0:
			continue
		var rest := skeleton.get_bone_rest(bi)
		var rg := skeleton.get_bone_global_rest(bi).basis.get_rotation_quaternion()
		_map.append({"part": parts[part], "name": part, "bone": bi, "rest": rest, "rg": rg})
		if part in ["legL", "legR"]:
			_leg_x[part] = absf((parts[part] as Node3D).position.x)
	refresh_now()


func _process(_dt: float) -> void:
	if model == null or skeleton == null or not model.is_visible_in_tree():
		return
	_frame += 1
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam and (_frame % 4) != 0 and cam.global_position.distance_squared_to(model.global_position) > FAR * FAR:
		return
	refresh_now()


func refresh_now() -> void:
	if skeleton == null:
		return
	for e in _map:
		var piv: Node3D = e["part"]
		if not is_instance_valid(piv):
			continue
		var bi: int = e["bone"]
		var rest: Transform3D = e["rest"]
		var rg: Quaternion = e["rg"]
		var q := piv.quaternion
		if e["name"] == "armR":
			q = Quaternion(Vector3.BACK, deg_to_rad(-ARM_IN)) * q
		elif e["name"] == "armL":
			q = Quaternion(Vector3.BACK, deg_to_rad(ARM_IN)) * q
		# pose = Rg^-1 * q * Rg * restLocal (pivot rotation expressed in the bone's rest frame)
		skeleton.set_bone_pose_rotation(bi, (rg.inverse() * q * rg) * rest.basis.get_rotation_quaternion())
		var nm: String = e["name"]
		match nm:
			"torso":
				var dy: float = piv.position.y - 0.94
				skeleton.set_bone_pose_position(bi, rest.origin + Vector3(0, dy, 0))
				skeleton.set_bone_pose_scale(bi, piv.scale)
			"head":
				skeleton.set_bone_pose_scale(bi, piv.scale * 1.12 / maxf(_head_base, 0.001))
			"armL", "armR", "legL", "legR":
				skeleton.set_bone_pose_scale(bi, piv.scale)
				if nm.begins_with("leg") and _leg_x.has(nm) and _leg_x[nm] > 0.0001:
					var k: float = absf(piv.position.x) / _leg_x[nm]
					skeleton.set_bone_pose_position(bi, Vector3(rest.origin.x * k, rest.origin.y, rest.origin.z))
