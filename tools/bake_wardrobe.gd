extends SceneTree
## Development-only. Rebuild with Godot --headless -s tools/bake_wardrobe.gd
## Neutral tiles take each character's existing palette. Baked mipmaps prevent
## fine weave and narrow lines from flickering at the third-person camera.
const FOLDER := "res://assets/materials/wardrobe/"
const SIZE := 128
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	for id in ["face", "canvas", "denim", "leather", "plaid", "tartan", "bandana", "hair", "fur", "knit", "cap"]:
		rng.seed = hash(id)
		var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for y in SIZE:
			for x in SIZE:
				var uv := (Vector2(x, y) + Vector2(.5, .5)) / SIZE
				image.set_pixel(x, y, _sample(id, uv, x, y))
		image.generate_mipmaps()
		var texture := ImageTexture.create_from_image(image)
		var err := ResourceSaver.save(texture, FOLDER + id + ".res", ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			printerr("Cannot bake ", id, " ", err)
			quit(1)
			return
	print("WARDROBE_OK")
	quit()


func _stripe(t: float, center: float, width: float) -> float:
	return 1.0 - smoothstep(width * .6, width, absf(t - center))


func _spot(uv: Vector2, x: float, y: float, w: float, h: float) -> float:
	return 1.0 - smoothstep(0, 1, ((uv - Vector2(x, y)) / Vector2(w, h)).length())


func _sample(id: String, uv: Vector2, x: int, y: int) -> Color:
	var u := uv.x
	var v := uv.y
	var grain := rng.randf_range(-1, 1)
	var twill := sin((x + y) * PI * .5)
	var weave := sin((x - y) * PI * .5)
	var f := .93
	match id:
		"face":
			# Texture coordinates follow the face rings, forehead at v=0.
			var across := absf(u - .5)
			var cheek := _spot(Vector2(across, v), .11, .61, .086, .125)
			var lid := _spot(Vector2(across, v), .062, .436, .05, .064)
			var side := smoothstep(.12, .32, across)
			var shade := 1.0 - .10 * side - .115 * lid - .08 * smoothstep(.72, 1, v)
			return Color(1, 1 - .128 * cheek, 1 - .135 * cheek) * (shade + .012 * grain)
		"canvas":
			f = .933 + .04 * twill + .019 * weave + grain * .029
			f -= .055 * _stripe(v, .95, .018)
			if x % 6 < 4 and y == 120:
				f += .105
		"denim":
			var seam := minf(absf(u - .25), absf(u - .75))
			f = .86 + twill * .064 + grain * .043
			f += .1 * _spot(uv, .5, .54, .235, .46)
			f -= .21 * _stripe(seam, 0, .019)
			if y % 6 < 4 and absf(seam - .024) < .005:
				return Color(1, .84, .61)
			return Color(f * .93, f * .97, f)
		"leather":
			f = .878 + grain * .057 + .038 * sin(33 * u + 7 * sin(12 * v))
			f -= .15 * _stripe(v, .78, .015)
			if x % 5 != 0 and y == 96:
				return Color(.98, .92, .81)
		"plaid", "tartan":
			var stripe := _stripe(u, .5, .214) + _stripe(v, .5, .214)
			var pin := maxf(_stripe(u, .5, .015), _stripe(v, .5, .015))
			var pale := maxf(_stripe(u, .11, .018), _stripe(v, .11, .018))
			var accent := maxf(_stripe(u, .16, .011), _stripe(v, .16, .011))
			var c := Color(.99, .99, 1) if id == "plaid" else Color(.175, .185, .215)
			c = c.lerp(Color(.012, .012, .02), .416 * stripe)
			c = c.lerp(Color(.75, .76, .8), .34 * pin + .57 * pale)
			c = c.lerp(Color(.52, .32, .26), accent * .64)
			return c * (1.0 + .074 * twill + .052 * grain)
		"bandana":
			# Offset rows of small curled teardrops, with a white stitched border.
			var pt := Vector2(fposmod(2 * u + floor(2 * v) * .5, 1.0), fposmod(v * 2, 1.0))
			pt.x += .17 * sin(5.3 * pt.y)
			var dist := ((pt - Vector2(.5, .48)) / Vector2(.128 + pt.y * .21, .339)).length()
			var ink := _stripe(dist, 1, .095) + _stripe(dist, .62, .065)
			ink += _spot(pt, .5, .56, .094, .12) + _spot(pt, .91, .86, .048, .048)
			ink += _stripe(absf(v - .5), .465, .009)
			return Color(.044, .046, .064).lerp(Color(.89, .866, .823), clampf(ink, 0, 1)) * (1 + .08 * grain)
		"fur", "hair":
			var strand := u * TAU + .043 * sin(8 * v + 9 * u)
			var shadow := sin(13 * strand + 1.4 * sin(v * 6))
			f = .895 + .053 * sin(47 * strand) + .063 * shadow + .048 * grain
			if id == "fur":
				f = .946 + .023 * shadow + .024 * sin(53 * strand) + .035 * grain
		"knit":
			f = .895 + .065 * cos(x * PI / 2 + 1.55 * sin(PI * y / 4)) + .032 * grain
			f -= .082 * _stripe(v, .9, .022)
		"cap":
			f = .925 + .032 * twill + .033 * grain
			var seam := absf(fposmod(6 * u + .5, 1) - .5)
			f -= .29 * _stripe(seam, 0, .058)
			if y % 4 != 0 and seam > .055 and seam < .095:
				f += .16
	return Color(f, f, f)

