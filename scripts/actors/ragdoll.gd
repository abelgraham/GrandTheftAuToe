class_name Ragdoll
extends Node3D
## Articulated ragdoll built from the pivots of a CharacterBuilder humanoid (parts meta).
## 11 rigid bodies (torso, head, 2x upper arm, forearm, thigh, shin) joined by 6DOF joints with human limits.
## Bodies collide with the world only (layer 256 vs mask 1|4), never with each other, so limbs cannot jitter
## against neighbours. Velocities are clamped and damped to avoid explosive impulses and endless tumbling.

const LAYER := 256
const MAX_SPEED := 12.0
const SETTLE_SPEED := 0.35

var limit := MAX_SPEED     # raised for a windshield exit

# [name, parent pivot key, parent body, joint (x lo, x hi, y, z in degrees), mass, capsule radius, capsule height, centre offset]
const DEF := [
	["torso", "torso", "", [0, 0, 0, 0], 28.0, 0.19, 0.7, Vector3(0, 0.30, 0)],
	["head", "head", "torso", [-50, 55, 40, 35], 5.0, 0.15, 0.3, Vector3(0, 0.17, 0)],
	["armR", "armR", "torso", [-120, 150, 70, 60], 3.0, 0.065, 0.58, Vector3(0, -0.15, 0)],
	["armL", "armL", "torso", [-120, 150, 70, 60], 3.0, 0.065, 0.58, Vector3(0, -0.15, 0)],
	["elbowR", "elbowR", "armR", [-135, 0, 8, 8], 2.0, 0.055, 0.55, Vector3(0, -0.14, 0)],
	["elbowL", "elbowL", "armL", [-135, 0, 8, 8], 2.0, 0.055, 0.55, Vector3(0, -0.14, 0)],
	["legR", "legR", "torso", [-100, 35, 20, 25], 8.0, 0.095, 0.88, Vector3(0, -0.22, 0)],
	["legL", "legL", "torso", [-100, 35, 20, 25], 8.0, 0.095, 0.88, Vector3(0, -0.22, 0)],
	["kneeR", "kneeR", "legR", [0, 140, 5, 5], 5.0, 0.075, 0.82, Vector3(0, -0.22, 0)],
	["kneeL", "kneeL", "legL", [0, 140, 5, 5], 5.0, 0.075, 0.82, Vector3(0, -0.22, 0)],
]

var bodies := {}          # name -> RigidBody3D
var _restore := []        # [pivot, original parent, original local transform]
var _model: Node3D
var _age := 0.0
var active := false


## Starts a ragdoll for `model` (a built humanoid with meta "parts"). `vel` is the launch velocity of the whole body,
## `spin` an optional angular kick (rad/s) about the world axes. Returns null when the model has no rig.
## Number of live ragdolls (callers cap this; extra falls use the plain fall animation).
static func live_count(tree: SceneTree) -> int:
	return tree.get_nodes_in_group("ragdolls").size()


static func start(model: Node3D, vel: Vector3, spin := Vector3.ZERO, max_speed := MAX_SPEED) -> Ragdoll:
	if model == null or not model.has_meta("parts"):
		return null
	var parts: Dictionary = model.get_meta("parts")
	for k in ["torso", "head", "armR", "armL", "elbowR", "elbowL", "legR", "legL", "kneeR", "kneeL"]:
		if not parts.has(k):
			return null
	var r := Ragdoll.new()
	r.name = "Ragdoll"
	r.add_to_group("ragdolls")
	var host: Node = model.get_tree().current_scene
	if host == null:
		host = model.get_tree().root
	r.limit = max_speed
	host.add_child(r)
	r._build(model, parts, vel, spin)
	return r


func _build(model: Node3D, parts: Dictionary, vel: Vector3, spin: Vector3) -> void:
	_model = model
	active = true
	var v := vel
	if v.length() > limit:
		v = v.normalized() * limit
	# bodies first (positions follow the current animated pose), then reparent the meshes, then joints
	for d in DEF:
		var piv: Node3D = parts[d[1]]
		var rb := RigidBody3D.new()
		rb.name = d[0]
		rb.mass = d[4]
		rb.collision_layer = LAYER
		rb.collision_mask = 1 | 4
		rb.linear_damp = 0.6
		rb.angular_damp = 3.0
		rb.can_sleep = true
		rb.continuous_cd = true
		rb.contact_monitor = false
		var mat := PhysicsMaterial.new()
		mat.friction = 0.9
		mat.bounce = 0.0
		rb.physics_material_override = mat
		add_child(rb)
		rb.global_transform = Transform3D(piv.global_basis.orthonormalized(), piv.global_position)  # bodies never carry scale
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = d[5]
		cap.height = maxf(d[6], d[5] * 2.0 + 0.02)
		cs.shape = cap
		cs.position = d[7]
		rb.add_child(cs)
		rb.linear_velocity = v
		rb.angular_velocity = spin
		bodies[d[0]] = rb
	for d in DEF:
		var piv: Node3D = parts[d[1]]
		_restore.append([piv, piv.get_parent(), piv.transform])
	# parents come first in DEF: a pivot moves with its whole subtree, then each child pivot moves on into its own body
	for d in DEF:
		(parts[d[1]] as Node3D).reparent(bodies[d[0]], true)
	for d in DEF:
		if d[2] == "":
			continue
		var j := Generic6DOFJoint3D.new()
		add_child(j)
		j.global_transform = (bodies[d[0]] as Node3D).global_transform
		j.node_a = j.get_path_to(bodies[d[2]])
		j.node_b = j.get_path_to(bodies[d[0]])
		for ax in ["x", "y", "z"]:
			j.set("linear_limit_%s/enabled" % ax, true)
			j.set("linear_limit_%s/upper_distance" % ax, 0.0)
			j.set("linear_limit_%s/lower_distance" % ax, 0.0)
			j.set("angular_limit_%s/enabled" % ax, true)
		var lim: Array = d[3]
		j.set("angular_limit_x/lower_angle", deg_to_rad(lim[0]))
		j.set("angular_limit_x/upper_angle", deg_to_rad(lim[1]))
		j.set("angular_limit_y/lower_angle", -deg_to_rad(lim[2]))
		j.set("angular_limit_y/upper_angle", deg_to_rad(lim[2]))
		j.set("angular_limit_z/lower_angle", -deg_to_rad(lim[3]))
		j.set("angular_limit_z/upper_angle", deg_to_rad(lim[3]))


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


func _physics_process(delta: float) -> void:
	if not active:
		return
	_age += delta
	var late := _age > 3.0  # extra damping so nothing tumbles forever
	for k in bodies:
		var rb: RigidBody3D = bodies[k]
		if late:
			rb.linear_damp = 3.0
			rb.angular_damp = 8.0
		if rb.linear_velocity.length() > limit:
			rb.linear_velocity = rb.linear_velocity.normalized() * limit
		if rb.angular_velocity.length() > 14.0:
			rb.angular_velocity = rb.angular_velocity.normalized() * 14.0
		if rb.global_position.y < -3.0:  # fell out of the world: park above ground
			rb.global_position.y = 1.0
			rb.linear_velocity = Vector3.ZERO


## Hands every pivot back to its original parent at its original local transform and frees the physics bodies.
func finish() -> void:
	if not active:
		return
	active = false
	remove_from_group("ragdolls")
	for e in _restore:
		var piv: Node3D = e[0]
		var par: Node = e[1]
		if is_instance_valid(piv) and is_instance_valid(par):
			piv.reparent(par, false)
			piv.transform = e[2]
	queue_free()
