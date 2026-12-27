extends SceneTree
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var builder: GDScript = load("res://scripts/gfx/vehicle_builder.gd")
	var vehicle: GDScript = load("res://scripts/actors/vehicle.gd")
	var names: Array = builder.STYLES
	for style: String in names:
		var car: Node3D = vehicle.new()
		car.style = style
		root.add_child(car)
		await process_frame
		var before: Array = car._wheels.map(func(w: Node3D) -> float: return w.rotation.x)
		car.speed = 10.0
		car._update_visuals(0.05, 0.0)
		var turned := 0
		for i in car._wheels.size():
			if absf(angle_difference(before[i], car._wheels[i].rotation.x)) > 0.5:
				turned += 1
		check(turned >= 4, "%s: all four wheels turn (%d of %d)" % [style, turned, car._wheels.size()])
		car.free()
	print("%d FAIL" % fails)
	quit(1 if fails > 0 else 0)
