extends SceneTree
# Prints TownLayout.in_water / on_bridge on a grid (plus the exact river and deck edges) as one JSON
# line, so server/test_collision.py can check the Python mirror (serve.in_water / serve.on_bridge).
func _initialize() -> void:
	var layout = load("res://scripts/core/town_layout.gd")
	var xs := [118.0, 119.999, 120.0, 120.001, 153.999, 154.0, 154.001, 156.0, 156.001]
	var zs := [-98.0, -97.999, -66.001, -66.0, -60.0, -54.0, -53.999, -6.001, -6.0, 0.0, 6.0, 6.001, 67.999, 68.0, 68.001, 98.0]
	var x := -98.0
	while x <= 256.0:
		xs.append(x)
		x += 1.75
	var z := -98.0
	while z <= 98.0:
		zs.append(z)
		z += 2.25
	var rows := []
	for zz: float in zs:
		for xx: float in xs:
			var p := Vector3(xx, 0.0, zz)
			rows.append([xx, zz, 1 if layout.in_water(p) else 0, 1 if layout.on_bridge(p) else 0])
	print("WATERGRID ", JSON.stringify(rows))
	quit()
