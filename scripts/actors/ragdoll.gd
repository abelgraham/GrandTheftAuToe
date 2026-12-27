class_name Ragdoll
extends Node3D
## Articulated ragdoll built from the pivots of a CharacterBuilder humanoid (parts meta).
## 12 rigid bodies (pelvis, chest, head, 2x upper arm, forearm, thigh, shin) joined by 6DOF joints with human limits.
## Bodies collide with the world only (layer 256 vs mask 1|4), never with each other, so limbs cannot jitter
## against neighbours. The launch is one rigid motion (momentum, height of impact, spin), limbs flail while it
## flies and go slack as it lands, and finish() blends the skinned body back to its feet (see GetUp).

const LAYER := 256
const MAX_SPEED := 12.0
const SETTLE_SPEED := 0.35
const GETUP_TIME := 1.35     ## seconds finish() takes to stand the body up again
const TOPPLE := 1.3          ## spin (rad/s) per metre of lever arm per m/s of an off-centre hit
const MAX_TOPPLE := 7.0

var limit := MAX_SPEED     # raised for a windshield exit

# [name, parent pivot key ("" = the hips, which have none), parent body, joint limits (x lo, x hi in the pivot's own
#  rotation.x sense, +-y, +-z, degrees), mass, capsule radius, capsule height, capsule centre, joint offset]
const DEF := [
	["pelvis", "", "", [0, 0, 0, 0], 14.0, 0.14, 0.38, Vector3(0, -0.02, 0), Vector3.ZERO],
	["torso", "torso", "pelvis", [-55, 22, 25, 22], 24.0, 0.18, 0.6, Vector3(0, 0.33, 0), Vector3.ZERO],
	["head", "head", "torso", [-45, 35, 45, 30], 5.0, 0.15, 0.3, Vector3.ZERO, Vector3(0, -0.17, 0)],
	["armR", "armR", "torso", [-55, 165, 55, 80], 2.5, 0.065, 0.4, Vector3(0, -0.15, 0), Vector3.ZERO],
	["armL", "armL", "torso", [-55, 165, 55, 80], 2.5, 0.065, 0.4, Vector3(0, -0.15, 0), Vector3.ZERO],
	["elbowR", "elbowR", "armR", [0, 140, 8, 6], 1.8, 0.055, 0.44, Vector3(0, -0.17, 0), Vector3.ZERO],
	["elbowL", "elbowL", "armL", [0, 140, 8, 6], 1.8, 0.055, 0.44, Vector3(0, -0.17, 0), Vector3.ZERO],
	["legR", "legR", "pelvis", [-30, 105, 22, 28], 9.0, 0.095, 0.52, Vector3(0, -0.22, 0), Vector3.ZERO],
	["legL", "legL", "pelvis", [-30, 105, 22, 28], 9.0, 0.095, 0.52, Vector3(0, -0.22, 0), Vector3.ZERO],
	["kneeR", "kneeR", "legR", [-140, 0, 5, 5], 5.0, 0.075, 0.54, Vector3(0, -0.23, 0), Vector3.ZERO],
	["kneeL", "kneeL", "legL", [-140, 0, 5, 5], 5.0, 0.075, 0.54, Vector3(0, -0.23, 0), Vector3.ZERO],
]
## skeleton bones that hang off each pivot (same table UbcDriver follows)
const BONES := {"spine_01": "torso", "Head": "head", "upperarm_r": "armR", "lowerarm_r": "elbowR", "upperarm_l": "armL",
	"lowerarm_l": "elbowL", "thigh_r": "legR", "calf_r": "kneeR", "thigh_l": "legL", "calf_l": "kneeL"}

var bodies := {}          # name -> RigidBody3D
var _restore := []        # [pivot, original parent, original local transform]
var _model: Node3D
var _age := 0.0
var _phase := 0.0         # makes every body flail differently
var active := false


## Number of live ragdolls (callers cap this; extra falls use the plain fall animation).
static func live_count(tree: SceneTree) -> int:
	return tree.get_nodes_in_group("ragdolls").size()


## Starts a ragdoll for `model` (a built humanoid with meta "parts"). `vel` is the launch velocity of the whole body,
## `spin` an optional angular velocity (rad/s, world axes) about its centre of mass. `hit_height` (metres above the
## model's feet) is where the blow landed: low hits sweep the legs out, high ones throw the head back.
## Returns null when the model has no rig.
static func start(model: Node3D, vel: Vector3, spin := Vector3.ZERO, max_speed := MAX_SPEED, hit_height := -1.0) -> Ragdoll:
	if model == null or not model.has_meta("parts"):
		return null
	var parts: Dictionary = model.get_meta("parts")
	for k in ["torso", "head", "armR", "armL", "elbowR", "elbowL", "legR", "legL", "kneeR", "kneeL"]:
		if not parts.has(k):
			return null
	stop_get_up(model)
	var r := Ragdoll.new()
	r.name = "Ragdoll"
	r.add_to_group("ragdolls")
	var host: Node = model.get_tree().current_scene
	if host == null:
		host = model.get_tree().root
	r.limit = max_speed
	r.process_priority = 10   # after UbcDriver, so the hips can be corrected
	host.add_child(r)
	r._build(model, parts, vel, spin, hit_height)
	return r


## Drops a get-up blend still running on `model` (teleports, resets, a second knock-down).
static func stop_get_up(model: Node3D) -> void:
	if model == null:
		return
	var g := model.get_node_or_null("GetUp")
	if g != null:
		model.remove_child(g)
		g.queue_free()


func _build(model: Node3D, parts: Dictionary, vel: Vector3, spin: Vector3, hit_height: float) -> void:
	_model = model
	active = true
	_phase = randf() * TAU
	# bodies first (positions follow the current animated pose), then reparent the meshes, then joints
	for d in DEF:
		var piv: Node3D = parts["torso" if d[1] == "" else d[1]]
		var rb := RigidBody3D.new()
		rb.name = d[0]
		rb.mass = d[4]
		rb.collision_layer = LAYER
		rb.collision_mask = 1 | 4
		rb.linear_damp = 0.1
		rb.angular_damp = 0.8
		rb.can_sleep = true
		rb.continuous_cd = d[0] in ["pelvis", "torso", "head"]
		var mat := PhysicsMaterial.new()
		mat.friction = 0.8
		mat.bounce = 0.05
		rb.physics_material_override = mat
		add_child(rb)
		rb.global_transform = Transform3D(piv.global_basis.orthonormalized(), piv.global_position)  # bodies never carry scale
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = d[5]
		cap.height = maxf(d[6], d[5] * 2.0 + 0.02)
		cs.shape = cap
		cs.position = d[7]
		if d[0] == "pelvis":
			cs.rotation.z = PI * 0.5   # across the hips
		rb.add_child(cs)
		bodies[d[0]] = rb
	_launch(model.global_position.y, vel, spin, hit_height)
	for d in DEF:
		if d[1] != "":
			var piv: Node3D = parts[d[1]]
			_restore.append([piv, piv.get_parent(), piv.transform])
	# parents come first in DEF: a pivot moves with its whole subtree, then each child pivot moves on into its own body
	for d in DEF:
		if d[1] != "":
			(parts[d[1]] as Node3D).reparent(bodies[d[0]], true)
	_join()


## One rigid-body motion for the whole figure, so limbs never fight their joints on the first frame.
func _launch(feet_y: float, vel: Vector3, spin: Vector3, hit_height: float) -> void:
	var com := Vector3.ZERO
	var total := 0.0
	var centre := {}
	for d in DEF:
		var rb: RigidBody3D = bodies[d[0]]
		centre[d[0]] = rb.global_transform * (d[7] as Vector3)
		com += (centre[d[0]] as Vector3) * rb.mass
		total += rb.mass
	com /= total
	var flat := Vector3(vel.x, 0.0, vel.z)
	var omega := spin
	if hit_height >= 0.0:
		var lever := Vector3(0.0, feet_y + hit_height - com.y, 0.0)
		omega += (lever.cross(flat) * TOPPLE).limit_length(MAX_TOPPLE)
	for k in bodies:
		var rb: RigidBody3D = bodies[k]
		var at: Vector3 = centre[k]
		var v := vel + omega.cross(at - com)
		if hit_height >= 0.0:   # what the blow touched leaves first
			v += flat * 0.3 * clampf(1.0 - absf(at.y - feet_y - hit_height) / 0.6, 0.0, 1.0)
		rb.linear_velocity = v.limit_length(limit)
		rb.angular_velocity = omega.limit_length(14.0)
		# nobody goes over like a plank: knees give way and the arms fly up, never quite evenly
		if k.begins_with("knee"):
			rb.angular_velocity -= rb.global_basis.x * randf_range(2.0, 5.0)
		elif k.begins_with("arm"):
			rb.angular_velocity += rb.global_basis.x * randf_range(0.5, 4.0) + rb.global_basis.z * randf_range(-2.0, 2.0)


## Joint limits are measured from the pose the bodies are in when the joint is made, so every body is turned to the
## rig's rest pose for that instant and put back: a knee bent mid-stride still cannot bend backwards.
func _join() -> void:
	var posed := {}
	for d in DEF:
		var rb: RigidBody3D = bodies[d[0]]
		posed[d[0]] = rb.global_transform
	for d in DEF:
		if d[2] == "":
			continue
		var rb: RigidBody3D = bodies[d[0]]
		var parent: RigidBody3D = bodies[d[2]]
		var anchor: Vector3 = (posed[d[0]] as Transform3D) * (d[8] as Vector3)
		var basis := parent.global_basis
		rb.global_transform = Transform3D(basis, anchor - basis * (d[8] as Vector3))
		var j := Generic6DOFJoint3D.new()
		add_child(j)
		j.global_transform = Transform3D(basis, anchor)
		j.node_a = j.get_path_to(parent)
		j.node_b = j.get_path_to(rb)
		for ax in ["x", "y", "z"]:
			j.set("linear_limit_%s/enabled" % ax, true)
			j.set("linear_limit_%s/upper_distance" % ax, 0.0)
			j.set("linear_limit_%s/lower_distance" % ax, 0.0)
			j.set("angular_limit_%s/enabled" % ax, true)
		var lim: Array = d[3]
		# the solver's angles run opposite to node rotations, hence the swapped, negated x range
		j.set("angular_limit_x/lower_angle", -deg_to_rad(lim[1]))
		j.set("angular_limit_x/upper_angle", -deg_to_rad(lim[0]))
		j.set("angular_limit_y/lower_angle", -deg_to_rad(lim[2]))
		j.set("angular_limit_y/upper_angle", deg_to_rad(lim[2]))
		j.set("angular_limit_z/lower_angle", -deg_to_rad(lim[3]))
		j.set("angular_limit_z/upper_angle", deg_to_rad(lim[3]))
		rb.global_transform = posed[d[0]]


func torso_position() -> Vector3:
	return (bodies["torso"] as RigidBody3D).global_position if bodies.has("torso") else Vector3.ZERO


func speed() -> float:
	var s := 0.0
	for k in bodies:
		s = maxf(s, (bodies[k] as RigidBody3D).linear_velocity.length())
	return s


## True once the body has stopped moving (or too much time passed) so a get-up may begin.
func settled() -> bool:
	return _age > 6.0 or (_age > 0.8 and speed() < SETTLE_SPEED)


## Lying on the back (chest to the sky) rather than on the front.
func face_up() -> bool:
	return bodies.has("torso") and (-(bodies["torso"] as RigidBody3D).global_basis.z).y > 0.0


## The model yaw from which standing up is the least movement: sit up toward the feet, or push up toward the head.
func get_up_yaw() -> float:
	if not bodies.has("head"):
		return 0.0
	var d: Vector3 = (bodies["head"] as RigidBody3D).global_position - (bodies["pelvis"] as RigidBody3D).global_position
	if face_up():
		d = -d
	return atan2(-d.x, -d.z)


func _physics_process(delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_model):   # its owner was freed mid-fall: give the slot back
		active = false
		remove_from_group("ragdolls")
		queue_free()
		return
	_age += delta
	var late := _age > 3.0  # extra damping so nothing tumbles forever
	var hips: RigidBody3D = bodies["pelvis"]
	var resting := _age > 0.7 and hips.linear_velocity.length() < 1.5
	for k in bodies:
		var rb: RigidBody3D = bodies[k]
		rb.linear_damp = 3.0 if late else (0.6 if resting else 0.1)
		rb.angular_damp = 8.0 if late else (3.0 if resting else 0.8)
		if rb.linear_velocity.length() > limit:
			rb.linear_velocity = rb.linear_velocity.normalized() * limit
		if rb.angular_velocity.length() > 14.0:
			rb.angular_velocity = rb.angular_velocity.normalized() * 14.0
		if rb.global_position.y < -3.0:  # fell out of the world: park above ground
			rb.global_position.y = 1.0
			rb.linear_velocity = Vector3.ZERO
	_muscles(delta, hips.linear_velocity.length())


## Joint friction (nothing swings like a wet noodle) plus a short burst of thrashing while the body is flying.
func _muscles(delta: float, travel: float) -> void:
	var flail := clampf((travel - 1.5) / 4.0, 0.0, 1.0) * exp(-_age / 1.1)
	var i := 0
	for d in DEF:
		i += 1
		if d[2] == "":
			continue
		var rb: RigidBody3D = bodies[d[0]]
		var parent: RigidBody3D = bodies[d[2]]
		if rb.sleeping:
			continue
		var stiff := 7.0 if d[0] in ["torso", "head"] else 2.5
		rb.angular_velocity = rb.angular_velocity.lerp(parent.angular_velocity, minf(1.0, stiff * delta))
		if flail > 0.05 and not d[0] in ["torso", "head"]:
			var amp := 45.0 if d[0].begins_with("arm") else (28.0 if d[0].begins_with("leg") else 20.0)
			var wave := sin(_age * (9.0 + float(i % 3) * 2.0) + _phase + float(i) * 2.4)
			rb.angular_velocity += rb.global_basis.x * (wave * amp * flail * delta)


## UbcDriver draws hips and chest as one piece; give the hips their own body's turn so the waist can bend.
func _process(_delta: float) -> void:
	if not active or not is_instance_valid(_model):
		return
	var driver := _model.get_node_or_null("SkeletonDriver") as UbcDriver
	if driver == null or driver.skeleton == null:
		return
	var skel := driver.skeleton
	var pelvis := skel.find_bone("pelvis")
	if pelvis < 0:
		return
	var to_model := _model.global_basis.orthonormalized().get_rotation_quaternion().inverse()
	var hips_q := to_model * (bodies["pelvis"] as RigidBody3D).global_basis.get_rotation_quaternion()
	var root_i := skel.get_bone_parent(pelvis)
	var above := skel.get_bone_global_pose(root_i).basis.get_rotation_quaternion() if root_i >= 0 else Quaternion.IDENTITY
	var hips_g: Quaternion = driver.turn.inverse() * hips_q * driver.turn * driver._aligned_q[pelvis]
	skel.set_bone_pose_rotation(pelvis, (above.inverse() * hips_g).normalized())
	var parts: Dictionary = _model.get_meta("parts")
	for bone in ["spine_01", "thigh_r", "thigh_l"]:
		var i := skel.find_bone(bone)
		var piv: Node3D = parts.get(BONES[bone])
		if i < 0 or not is_instance_valid(piv):
			continue
		var q := to_model * piv.global_basis.orthonormalized().get_rotation_quaternion()
		skel.set_bone_pose_rotation(i, (hips_g.inverse() * (driver.turn.inverse() * q * driver.turn * driver._aligned_q[i])).normalized())


## Hands every pivot back to its original parent at its original local transform and frees the physics bodies.
## With `blend` the skinned body then climbs to its feet from the pose it was lying in instead of snapping upright.
func finish(blend := true) -> void:
	if not active:
		return
	active = false
	remove_from_group("ragdolls")
	var getup: GetUp = null
	if blend and is_instance_valid(_model) and _model.is_inside_tree():
		getup = GetUp.capture(_model, face_up())
	for e in _restore:
		var piv: Node3D = e[0]
		var par: Node = e[1]
		if is_instance_valid(piv) and is_instance_valid(par):
			piv.reparent(par, false)
			piv.transform = e[2]
	if getup != null:
		stop_get_up(_model)
		_model.add_child(getup)
		getup.apply(0.0)
	queue_free()


## Stands a skinned body up: ragdoll pose -> (sit up | push up) -> kneel / squat -> crouch -> whatever UbcDriver
## wants it to do. Lives under the model and frees itself when done.
class GetUp extends Node:
	# [time, hips height, pivot pitches in degrees: torso, head, armR, armL, elbowR, elbowL, legR, legL, kneeR, kneeL]
	# torso and legs are relative to the model, head and arms to the torso, knees/elbows to their limb.
	const BACK := [
		[0.40, 0.17, [12, -20, -45, -45, 20, 20, 88, 75, -15, -75]],      # sit up, propped on the hands
		[0.72, 0.36, [-40, 20, 65, 55, 35, 40, 112, 95, -135, -125]],     # rock forward over the feet
		[1.00, 0.68, [-35, 15, 30, 20, 40, 40, 62, 40, -95, -70]],        # crouch
	]
	const FRONT := [
		[0.38, 0.45, [-72, 45, 72, 72, 12, 12, 8, 14, -95, -102]],        # push up onto hands and knees
		[0.72, 0.52, [-32, 20, 45, 30, 35, 30, 88, -8, -92, -95]],        # one foot planted
		[1.02, 0.72, [-28, 12, 25, 15, 35, 30, 52, 12, -75, -55]],        # driving up
	]
	const KEYS := ["torso", "head", "armR", "armL", "elbowR", "elbowL", "legR", "legL", "kneeR", "kneeL"]

	var driver: UbcDriver
	var model: Node3D
	var up := true
	var t := 0.0
	var _from: Array[Quaternion] = []   # world orientation of every bone in the ragdoll pose
	var _from_hips := Vector3.ZERO      # world

	static func capture(p_model: Node3D, p_up: bool) -> GetUp:
		var d := p_model.get_node_or_null("SkeletonDriver") as UbcDriver
		if d == null or d.skeleton == null or d.skeleton.find_bone("pelvis") < 0:
			return null
		var g := GetUp.new()
		g.name = "GetUp"
		g.process_priority = 10
		g.driver = d
		g.model = p_model
		g.up = p_up
		var skel := d.skeleton
		var world := skel.global_basis.orthonormalized().get_rotation_quaternion()
		for i in skel.get_bone_count():
			g._from.append(world * skel.get_bone_global_pose(i).basis.get_rotation_quaternion())
		g._from_hips = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("pelvis")).origin
		return g

	func _process(delta: float) -> void:
		t += delta
		if t >= Ragdoll.GETUP_TIME:
			driver.refresh_now()
			get_parent().remove_child(self)
			queue_free()
			return
		apply(delta)

	## Writes the blended pose over the driver's.
	func apply(_delta: float) -> void:
		var skel := driver.skeleton
		driver.refresh_now()   # the standing pose we are heading for
		var frames: Array = BACK if up else FRONT
		var times := [0.0]
		for f in frames:
			times.append(f[0])
		times.append(Ragdoll.GETUP_TIME)
		var seg := 0
		while seg < times.size() - 2 and t >= times[seg + 1]:
			seg += 1
		var k := smoothstep(0.0, 1.0, clampf((t - times[seg]) / (times[seg + 1] - times[seg]), 0.0, 1.0))
		var a := _key(seg, frames)
		var b := _key(seg + 1, frames)
		var pelvis := skel.find_bone("pelvis")
		var global_q: Array[Quaternion] = []
		global_q.resize(skel.get_bone_count())
		for i in skel.get_bone_count():
			var parent := skel.get_bone_parent(i)
			var pg: Quaternion = global_q[parent] if parent >= 0 else Quaternion.IDENTITY
			var q: Quaternion = (a[0][i] as Quaternion).slerp(b[0][i], k)
			global_q[i] = q
			skel.set_bone_pose_rotation(i, (pg.inverse() * q).normalized())
			if i == pelvis:
				var hips: Vector3 = (a[1] as Vector3).lerp(b[1], k)
				var above := skel.get_bone_global_pose(parent) if parent >= 0 else Transform3D()
				skel.set_bone_pose_position(i, above.affine_inverse() * hips)

	## Keyframe `n` as [global bone orientations, hips position], both in skeleton space.
	func _key(n: int, frames: Array) -> Array:
		var skel := driver.skeleton
		var pelvis := skel.find_bone("pelvis")
		var into := skel.global_transform.affine_inverse()
		var out: Array[Quaternion] = []
		if n == 0:
			var local := skel.global_basis.orthonormalized().get_rotation_quaternion().inverse()
			for q in _from:
				out.append(local * q)
			return [out, into * _from_hips]
		var angles: Array = frames[n - 1][2] if n <= frames.size() else []
		var rot := {}
		if not angles.is_empty():
			for i in KEYS.size():
				rot[KEYS[i]] = Quaternion(Vector3.RIGHT, deg_to_rad(angles[i]))
			for side in ["R", "L"]:
				rot["arm" + side] = rot["torso"] * rot["arm" + side]
				rot["elbow" + side] = rot["arm" + side] * rot["elbow" + side]
				rot["knee" + side] = rot["leg" + side] * rot["knee" + side]
			rot["head"] = rot["torso"] * rot["head"]
		for i in skel.get_bone_count():
			var parent := skel.get_bone_parent(i)
			var pg: Quaternion = out[parent] if parent >= 0 else Quaternion.IDENTITY
			var q := pg * skel.get_bone_pose_rotation(i)
			var key: String = Ragdoll.BONES.get(skel.get_bone_name(i), "torso" if i == pelvis else "")
			if key != "" and rot.has(key):
				var d: Quaternion = rot[key]
				if i == pelvis:   # the hips lean only part of the way, the back does the rest
					d = Quaternion.IDENTITY.slerp(d, 0.5)
				q = (driver.turn.inverse() * d * driver.turn * driver._aligned_q[i]).normalized()
			out.append(q)
		if not angles.is_empty():
			return [out, into * (model.global_transform * Vector3(0.0, frames[n - 1][1], 0.0))]
		var above := skel.get_bone_global_pose(skel.get_bone_parent(pelvis)) if skel.get_bone_parent(pelvis) >= 0 else Transform3D()
		return [out, above * skel.get_bone_pose_position(pelvis)]
