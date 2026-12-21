extends SceneTree
## headless: godot --headless --path . -s tests/ped_paint_test.gd
func _initialize() -> void:
	var fails := 0
	var a := PedPaint.preset("aaron")
	var tex := PedPaint.atlas(a)
	var img := tex.get_image()
	if img.get_width() != 512 or img.get_height() != 512:
		fails += 1; print("FAIL size")
	if tex != PedPaint.atlas(PedPaint.preset("aaron")):
		fails += 1; print("FAIL cache")
	var j := PedPaint.atlas(PedPaint.preset("johnny")).get_image()
	# non-empty + panels differ
	var diff := 0
	for r in [PedAtlas.HEAD, PedAtlas.TORSO, PedAtlas.ARM, PedAtlas.LEG, PedAtlas.SHOE, PedAtlas.HAIR]:
		var n := 0
		for y in range(r.position.y, r.end.y, 3):
			for x in range(r.position.x, r.end.x, 3):
				if img.get_pixel(x, y) != j.get_pixel(x, y):
					n += 1
		if n > 20: diff += 1
	print("panels differing aaron vs johnny: ", diff, "/6")
	if diff < 5: fails += 1; print("FAIL panels differ")
	var lum := 0.0
	var cnt := 0
	for y in range(0, 512, 8):
		for x in range(0, 512, 8):
			lum += img.get_pixel(x, y).get_luminance(); cnt += 1
	if lum / cnt < 0.02: fails += 1; print("FAIL empty")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	PedPaint.image(PedPaint.random_spec(rng, "ped"))  # warm-up
	var specs: Array = []
	var roles := ["ped", "cop", "clerk", "worker"]
	for i in 20:
		specs.append(PedPaint.random_spec(rng, roles[i % 4]))
	var t0 := Time.get_ticks_usec()
	for s in specs:
		PedPaint.image(s)
	var avg := (Time.get_ticks_usec() - t0) / 20000.0
	print("avg ms per atlas (image only): ", avg)
	var t1 := Time.get_ticks_usec()
	var specs2: Array = []
	for i in 20: specs2.append(PedPaint.random_spec(rng, roles[i % 4]))
	for s in specs2:
		PedPaint.atlas(s)
	print("avg ms per atlas() incl. texture upload: ", (Time.get_ticks_usec() - t1) / 20000.0)
	if avg > 25.0: fails += 1; print("FAIL timing")
	print("RESULT ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(fails)
