extends RefCounted
## The outside of Aaron's house (the shell is a plain walk-in box): clapboard, lit curtained windows, a snowy gable
## roof with a chimney, a porch hood, a readable name board and a string of Christmas bulbs. Look only: no colliders.


static func dress(b: WalkInBuilding) -> void:
	var w := b.size.x + 2.0 * WalkInBuilding.T
	var d := b.size.y + 2.0 * WalkInBuilding.T
	var h := b.wall_h
	var fz := d * 0.5
	var trim := Color(0.90, 0.88, 0.84)
	var siding := Color(0.34, 0.22, 0.15)
	var snow := Color(0.95, 0.97, 1.0)
	# clapboard shadow lines on the front (either side of the door) and both ends
	var side := (w - b.door_w) * 0.5
	var y := 1.05
	while y < h - 0.2:
		for s in [-1.0, 1.0]:
			b.deco(Vector3(s * (b.door_w * 0.5 + side * 0.5), y, fz + 0.012), Vector3(side, 0.05, 0.02), siding.darkened(0.35))
			b.deco(Vector3(s * (w * 0.5 + 0.012), y, 0), Vector3(0.02, 0.05, d), siding.darkened(0.35))
		y += 0.36
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.74, 0.38)
	for s in [-1.0, 1.0]:
		var x: float = s * 3.2
		var pane := QuadMesh.new()
		pane.size = Vector2(1.7, 1.3)
		CharacterBuilder.mesh(b, pane, Vector3(x, 1.75, fz + 0.03), glow)
		for c in [-1.0, 1.0]:   # tied-back curtains
			b.deco(Vector3(x + c * 0.66, 1.75, fz + 0.035), Vector3(0.36, 1.3, 0.01), Color(0.56, 0.14, 0.12))
		b.deco(Vector3(x, 2.46, fz + 0.06), Vector3(1.95, 0.13, 0.1), trim)
		b.deco(Vector3(x, 1.04, fz + 0.11), Vector3(2.0, 0.11, 0.22), trim)
		b.deco(Vector3(x, 1.13, fz + 0.12), Vector3(1.9, 0.09, 0.2), snow, 1.0)
		b.deco(Vector3(x, 1.75, fz + 0.055), Vector3(0.07, 1.3, 0.04), trim)
		b.deco(Vector3(x, 1.9, fz + 0.055), Vector3(1.7, 0.07, 0.04), trim)
		for c in [-1.0, 1.0]:
			b.deco(Vector3(x + c * 0.9, 1.75, fz + 0.06), Vector3(0.11, 1.34, 0.08), trim)
			b.deco(Vector3(x + c * 1.14, 1.75, fz + 0.05), Vector3(0.3, 1.34, 0.06), Color(0.14, 0.26, 0.24))   # shutters
		# porch lamp beside the door
		b.deco(Vector3(s * (b.door_w * 0.5 + 0.25), 2.1, fz + 0.1), Vector3(0.16, 0.26, 0.14), Color(1.0, 0.86, 0.55), 0.3, 2.2)
		b.deco(Vector3(s * (b.door_w * 0.5 + 0.25), 2.27, fz + 0.11), Vector3(0.22, 0.06, 0.2), Color(0.1, 0.1, 0.12))
	# snow-topped hood over the door, and the name board above it
	b.deco(Vector3(0, 2.84, fz + 0.34), Vector3(b.door_w + 0.5, 0.1, 0.7), trim)
	b.deco(Vector3(0, 2.93, fz + 0.34), Vector3(b.door_w + 0.4, 0.09, 0.64), snow, 1.0)
	b.deco(Vector3(0, 3.22, fz + 0.04), Vector3(4.3, 0.46, 0.06), Color(0.09, 0.08, 0.09), 0.7)
	# Christmas bulbs sagging along the eave
	var cols := [Color(1.0, 0.25, 0.2), Color(0.3, 0.95, 0.4), Color(1.0, 0.8, 0.25), Color(0.35, 0.55, 1.0)]
	var n := 30
	for i in n + 1:
		var sag := 0.09 * absf(sin(i * PI / 6.0))
		b.deco(Vector3(-w * 0.5 + w * i / n, h - 0.02 - sag, fz + 0.3), Vector3(0.09, 0.12, 0.09), cols[i % 4], 0.4, 1.8)
	b.deco(Vector3(0, h + 0.04, fz + 0.28), Vector3(w, 0.03, 0.03), Color(0.08, 0.14, 0.1))
	# gable roof: rides on the lift-off roof so it vanishes with it when you step inside
	var base := h + 0.65
	var rise := 1.5
	var run := fz + 0.6
	var prism := PrismMesh.new()
	prism.size = Vector3(run * 2.0 - 0.3, rise, w + 0.6)
	var wall_m := StandardMaterial3D.new()
	wall_m.albedo_color = siding.lightened(0.06)
	wall_m.roughness = 0.95
	CharacterBuilder.mesh(b.roof, prism, Vector3(0, base + rise * 0.5, 0), wall_m).rotation.y = PI * 0.5
	var slope := Vector2(run, rise).length()
	var snow_m := StandardMaterial3D.new()
	snow_m.albedo_color = snow
	snow_m.roughness = 1.0
	for s in [-1.0, 1.0]:
		var slab := CharacterBuilder.mesh(b.roof, CharacterBuilder.box(Vector3(w + 1.2, 0.22, slope + 0.15)), Vector3(0, base + rise * 0.5 + 0.08, s * run * 0.5), snow_m)
		slab.rotation.x = s * atan2(rise, run)
	CharacterBuilder.mesh(b.roof, CharacterBuilder.box(Vector3(0.8, 1.5, 0.7)), Vector3(3.3, base + rise * 0.9, -1.2), wall_m)
	CharacterBuilder.mesh(b.roof, CharacterBuilder.box(Vector3(0.96, 0.18, 0.86)), Vector3(3.3, base + rise * 0.9 + 0.82, -1.2), snow_m)
