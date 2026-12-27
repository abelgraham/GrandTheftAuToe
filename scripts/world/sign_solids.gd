extends Node
## Makes signs and thin street furniture solid to Aaron on foot without stopping cars: the boxes sit on
## their own physics layer that only the walker's mask includes. Story game only, so the server's collision
## export never sees them. Cars keep breaking the breakable ones (see Destructibles).

const LAYER := 64


## A box the walker bumps into (and cars too when `cars`). Returns its body (null outside the story game).
static func add(world: Node3D, center: Vector3, size: Vector3, yaw := 0.0, cars := false) -> StaticBody3D:
	if not WorldBuilder.story_interiors:
		return null
	var host := world.get_node_or_null("WalkSolids")
	if host == null:
		host = new()
		host.name = "WalkSolids"
		world.add_child(host)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER | (1 if cars else 0)
	body.collision_mask = 0
	body.position = center
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	host.add_child(body)
	return body


func _physics_process(_delta: float) -> void:
	var p := get_tree().get_first_node_in_group("player") as CollisionObject3D
	if p != null and p.collision_mask & LAYER == 0:
		p.collision_mask |= LAYER
