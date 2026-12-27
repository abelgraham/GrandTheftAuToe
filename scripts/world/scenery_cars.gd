extends Node
## Makes every scenery car drivable (story game only). World builders just tag() the car they draw:
## the online/server world keeps the plain mesh + static box, so its footprints never change.
## When the player is near, the tagged car is swapped for a real Vehicle with the same model and
## transform. An untouched one is swapped back once the player is far; one that has been driven or
## moved stays a Vehicle where it was left, and its scenery copy is gone for good.

const SceneryVehicle := preload("res://scripts/actors/scenery_vehicle.gd")
const GROUP := "scenery_cars"
const PROMOTE_RANGE := 15.0
const DEMOTE_RANGE := 28.0
const PROMOTE_MAX_SPEED := 14.0   # no model building while racing past; the static box still collides
const NAMES := {"tractor": "Tractor", "grain": "Grain Truck", "plow": "Snowplow"}
const STYLE_NAMES := {"pickup": "Pickup", "wagon": "Wagon", "buick": "Buick", "cutlass": "Cutlass"}   # short: the HUD clips long names

var player: Node3D
var actors: Node3D
var slots: Array = []    # {visual, body, car, home}
var _t := 0.0


## `visual` faces -Z (VehicleBuilder convention); `body` is its static collider.
static func tag(visual: Node3D, kind: String, style: String, color: Color, body: StaticBody3D) -> void:
	visual.set_meta("car_kind", kind)
	visual.set_meta("car_style", style)
	visual.set_meta("car_color", color)
	visual.set_meta("car_body", body)
	visual.add_to_group(GROUP)
	body.set_meta("scenery_visual", visual)


func setup(world: Node, player_: Node3D, actors_: Node3D) -> void:
	player = player_
	actors = actors_
	add_to_group("scenery_keeper")
	for n in get_tree().get_nodes_in_group(GROUP):
		if world.is_ancestor_of(n):
			slots.append({"visual": n, "body": n.get_meta("car_body"), "car": null, "home": Vector3.ZERO})


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.1
	var ride: Vehicle = player.get("in_vehicle")
	var at: Vector3 = ride.global_position if ride != null else player.global_position
	var nearest: Dictionary = {}
	var best := PROMOTE_RANGE
	for i in range(slots.size() - 1, -1, -1):
		var s: Dictionary = slots[i]
		var car: Vehicle = s["car"]
		if car == null:
			var d := _flat(at, (s["visual"] as Node3D).global_position)
			if d < best:
				best = d
				nearest = s
		elif _touched(s):
			(s["visual"] as Node).queue_free()
			(s["body"] as Node).queue_free()
			slots.remove_at(i)
		elif _flat(at, car.global_position) > DEMOTE_RANGE:
			_demote(s)
	# one per tick, so a full lot never hitches a frame
	if not nearest.is_empty() and (ride == null or absf(ride.speed) < PROMOTE_MAX_SPEED):
		promote(nearest)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _touched(s: Dictionary) -> bool:
	var car: Vehicle = s["car"]
	return car.driver != null or car.stolen or float(car.get_meta("crash_damage", 0.0)) > 0.0 \
		or _flat(car.global_position, s["home"]) > 0.3


## Something drove into this prop car (faster than the walk-up promotion allows).
func wake(visual: Node3D) -> Vehicle:
	for s: Dictionary in slots:
		if s["visual"] == visual:
			return s["car"] if s["car"] != null else promote(s)
	return null


func promote(s: Dictionary) -> Vehicle:
	var vis: Node3D = s["visual"]
	var kind: String = vis.get_meta("car_kind")
	var car: Vehicle = SceneryVehicle.new()
	car.kind = kind
	car.style = vis.get_meta("car_style")
	car.body_color = vis.get_meta("car_color")
	car.display_name = NAMES.get(kind, STYLE_NAMES.get(car.style, "Sedan"))
	car.graph = actors.get_parent().get("world").graph
	car.position = vis.global_position + Vector3(0, 0.03, 0)
	car.rotation.y = vis.global_rotation.y
	_set_scenery(s, false)
	actors.add_child(car)
	car.reset_physics_interpolation()
	s["car"] = car
	s["home"] = car.global_position
	return car


func _demote(s: Dictionary) -> void:
	var car: Vehicle = s["car"]
	s["car"] = null
	car.remove_from_group("vehicles")
	car.queue_free()
	_set_scenery(s, true)


func _set_scenery(s: Dictionary, on: bool) -> void:
	(s["visual"] as Node3D).visible = on
	for c in (s["body"] as Node).get_children():
		if c is CollisionShape3D:
			c.disabled = not on
