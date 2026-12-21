extends Vehicle
## A promoted scenery car (scripts/world/scenery_cars.gd). Handles like any other Vehicle; only the
## model differs for the farm machines, plus the tractor's shorter body and high cab seat.

var kind := "car"   # car, plow, grain, tractor


func _make_model() -> Node3D:
	match kind:
		"tractor":
			var t := PropKit.tractor(body_color)
			for c in t.get_children():
				if not c is MeshInstance3D:   # the four wheel nodes: name them so they spin
					c.name = "Wheel"
			return t
		"grain":
			return PropKit.grain_truck(body_color)
	return super._make_model()


func _build() -> void:
	super._build()
	if kind != "tractor":
		return
	var cs := get_child(0) as CollisionShape3D
	(cs.shape as BoxShape3D).size = Vector3(2.4, 1.8, 3.6)
	cs.position = Vector3(0, 0.92, -0.2)
	driver_seat.position = Vector3(0, 1.78, 1.0)
	passenger_seat.position = Vector3(0.4, 1.76, 0.9)
