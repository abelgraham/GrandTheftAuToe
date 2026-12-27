class_name AvatarLook
extends RefCounted
## Online avatar customisation: a bounded palette of small integers shared with server/serve.py
## (LOOK_FIELDS there must stay identical). A look is a Dictionary of ints, e.g.
##   {"build":1,"skin":2,"hair":3,"hairc":1,"beard":0,"hat":1,"glasses":0,"shirt":5,"pants":2}
## Nothing else is ever sent or stored. build() turns a look into the same rig CharacterBuilder.build_person
## produces (it reuses the builder's static part helpers and Appearance's trait vocabulary), so
## CharacterBuilder.animate/seat_pose work on it. Everything is deterministic: same look, same model.

## key -> number of choices (valid values 0..n-1). Order = order in the menu.
const FIELDS := {"build": 3, "skin": 6, "hair": 8, "hairc": 8, "beard": 4, "hat": 5, "glasses": 4,
	"shirt": 12, "pants": 8}
const TITLES := {"build": "Build", "skin": "Skin tone", "hair": "Hair style", "hairc": "Hair colour",
	"beard": "Facial hair", "hat": "Hat", "glasses": "Glasses", "shirt": "Shirt", "pants": "Trousers"}
const SAVE_PATH := "user://avatar_look.json"
const FACE_SEED := 11  # fixed, so the preview is exactly what other players see

const BUILD_NAMES := ["Slim", "Average", "Stocky"]
const BUILD_SCALE := [Vector2(1.05, 0.9), Vector2(1.0, 1.0), Vector2(0.96, 1.14)]  # (height, width)
const BEARD := ["none", "moustache", "beard", "goatee"]
const BEARD_NAMES := ["Clean shaven", "Moustache", "Full beard", "Goatee"]
const HAT_STYLES := ["", "cap", "beanie", "fedora", "bucket"]
const HAT_NAMES := ["No hat", "Cap", "Beanie", "Fedora", "Bucket hat"]
const HAT_COLORS: Array[Color] = [Color(0, 0, 0, 0), Color(0.75, 0.15, 0.15), Color(0.2, 0.35, 0.6),
	Color(0.3, 0.24, 0.18), Color(0.5, 0.58, 0.35)]
const GLASSES := ["none", "round", "square", "shades"]
const GLASSES_NAMES := ["No glasses", "Round", "Square", "Shades"]
const HAIR_NAMES := ["Short", "Long", "Bald", "Ponytail", "Bun", "Curly", "Buzz cut", "Mohawk"]
const HAIR_COLOR_NAMES := ["Black", "Dark brown", "Brown", "Light brown", "Blond", "Auburn", "Grey", "Midnight"]
const SKIN_NAMES := ["Fair", "Light", "Tan", "Brown", "Deep brown", "Dark"]
const SHIRT_COLORS: Array[Color] = [
	Color(0.78, 0.18, 0.16), Color(0.9, 0.45, 0.15), Color(0.88, 0.75, 0.2), Color(0.3, 0.62, 0.3),
	Color(0.16, 0.5, 0.5), Color(0.2, 0.42, 0.78), Color(0.2, 0.22, 0.5), Color(0.55, 0.3, 0.68),
	Color(0.85, 0.45, 0.6), Color(0.92, 0.92, 0.9), Color(0.5, 0.52, 0.56), Color(0.1, 0.1, 0.12)]
const SHIRT_NAMES := ["Red", "Orange", "Yellow", "Green", "Teal", "Blue", "Navy", "Purple", "Pink", "White", "Grey", "Black"]
const PANTS_COLORS: Array[Color] = [
	Color(0.12, 0.14, 0.2), Color(0.2, 0.3, 0.5), Color(0.1, 0.1, 0.12), Color(0.35, 0.28, 0.2),
	Color(0.5, 0.45, 0.35), Color(0.3, 0.32, 0.34), Color(0.22, 0.3, 0.22), Color(0.5, 0.2, 0.2)]
const PANTS_NAMES := ["Dark denim", "Blue jeans", "Black", "Brown", "Khaki", "Charcoal", "Olive", "Maroon"]
const DEFAULT := {"build": 1, "skin": 1, "hair": 0, "hairc": 1, "beard": 0, "hat": 0, "glasses": 0,
	"shirt": 5, "pants": 0}


static func keys() -> Array:
	return FIELDS.keys()


static func option_name(field: String, index: int) -> String:
	var i := clampi(index, 0, int(FIELDS.get(field, 1)) - 1)
	match field:
		"build": return BUILD_NAMES[i]
		"skin": return SKIN_NAMES[i]
		"hair": return HAIR_NAMES[i]
		"hairc": return HAIR_COLOR_NAMES[i]
		"beard": return BEARD_NAMES[i]
		"hat": return HAT_NAMES[i]
		"glasses": return GLASSES_NAMES[i]
		"shirt": return SHIRT_NAMES[i]
		"pants": return PANTS_NAMES[i]
	return ""


## The swatch colour of an option, or alpha 0 for options that are not colours.
static func swatch(field: String, index: int) -> Color:
	var i := clampi(index, 0, int(FIELDS.get(field, 1)) - 1)
	match field:
		"skin": return Appearance.SKIN_TONES[i]
		"hairc": return Appearance.HAIR_COLORS[i]
		"shirt": return SHIRT_COLORS[i]
		"pants": return PANTS_COLORS[i]
		"hat": return HAT_COLORS[i]
	return Color(0, 0, 0, 0)


## True for a whole-number int/float inside 0..count-1.
static func _valid(v, count: int) -> bool:
	if typeof(v) == TYPE_INT:
		return v >= 0 and v < count
	if typeof(v) == TYPE_FLOAT:  # JSON numbers arrive as floats
		return is_equal_approx(v, roundf(v)) and v >= 0.0 and v < float(count)
	return false


## Validated copy of `raw` with every field present, or {} when raw is not a usable look
## (not a dictionary, empty, wrong types, out of range). Unknown keys are ignored. `base` fills gaps.
static func clean(raw, base := {}) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY or raw.is_empty():
		return {}
	var out := {}
	for k in FIELDS:
		var count: int = FIELDS[k]
		if raw.has(k):
			if not _valid(raw[k], count):
				return {}
			out[k] = int(raw[k])
		elif base.has(k) and _valid(base[k], count):
			out[k] = int(base[k])
		else:
			out[k] = int(DEFAULT[k])
	return out


static func random(rng: RandomNumberGenerator = null) -> Dictionary:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var out := {}
	for k in FIELDS:
		out[k] = r.randi() % int(FIELDS[k])
	# keep randomised looks tidy: mostly no hat/glasses/facial hair
	for k in ["hat", "glasses", "beard"]:
		if r.randf() < 0.55:
			out[k] = 0
	return out


## Stable string for caches and change detection ("" for an empty look).
static func key(look: Dictionary) -> String:
	if look.is_empty():
		return ""
	var parts: PackedStringArray = []
	for k in FIELDS:
		parts.append(str(int(look.get(k, 0))))
	return ",".join(parts)


static func traits(look: Dictionary) -> Dictionary:
	var l := clean(look)
	if l.is_empty():
		l = DEFAULT.duplicate()
	var hat_color: Color = HAT_COLORS[l["hat"]]
	var t := Appearance.roll(FACE_SEED, "ped", hat_color, Appearance.SKIN_TONES[l["skin"]])
	t["skin"] = Appearance.SKIN_TONES[l["skin"]]
	t["hair"] = Appearance.HAIR_STYLES[l["hair"]]
	t["hair_col"] = Appearance.HAIR_COLORS[l["hairc"]]
	t["facial"] = BEARD[l["beard"]]
	t["glasses"] = GLASSES[l["glasses"]]
	t["outfit"] = "tee"
	t["mouth"] = "smile"
	t["boots"] = false
	t["belt"] = false
	t["backpack"] = false
	t["scarf"] = false
	t["gloves"] = false
	t["tie"] = false
	t["hat_on"] = l["hat"] > 0
	if l["hat"] > 0:
		t["hat_style"] = HAT_STYLES[l["hat"]]
	var bs: Vector2 = BUILD_SCALE[l["build"]]
	t["height"] = bs.x
	t["width"] = bs.y
	return t


## Builds the avatar rig for a look (an invalid or empty look falls back to DEFAULT).
## The model's base scale is kept in meta "base_scale" so seating code can restore it.
static func build(look: Dictionary) -> Node3D:
	var l := clean(look)
	if l.is_empty():
		l = DEFAULT.duplicate()
	var t := traits(l)
	var shirt: Color = SHIRT_COLORS[l["shirt"]]
	var pants: Color = PANTS_COLORS[l["pants"]]
	var hat: Color = HAT_COLORS[l["hat"]]
	var skin := CharacterBuilder._cm(t["skin"], 0.85)
	var opt := {"belt": false, "boots": false, "forearm": skin}
	var h := CharacterBuilder._humanoid(CharacterBuilder._cm(shirt), CharacterBuilder._cm(pants),
		CharacterBuilder._cm(t["shoe"], 0.6), skin, 1.0, opt)
	var root: Node3D = h["root"]
	var head: Node3D = h["head"]
	var torso: Node3D = h["torso"]
	CharacterBuilder._kill_since(root, [])  # rigid body parts: replaced by the skinned body when there is one
	CharacterBuilder._face_person(head, t)
	CharacterBuilder._hair(head, t, hat)
	if hat.a > 0.0:
		CharacterBuilder._hat(head, t, hat)
	var before := CharacterBuilder._meshes_of(root)
	CharacterBuilder._outfit(torso, t, shirt, pants, hat)
	CharacterBuilder._kill_since(root, before)
	CharacterBuilder._accessories(torso, head, t)
	var base := Vector3(float(t["width"]) * float(t["height"]), float(t["height"]), float(t["width"]))
	root.scale = base
	root.set_meta("parts", h["parts"])
	root.set_meta("rig", "human")
	root.set_meta("look", t)
	root.set_meta("base_scale", base)
	root.set_meta("hat_col", hat)
	root.set_meta("avatar_key", key(l))
	# Same skinned, clothed body the townsfolk use. The choices map onto it: build -> body mesh and width,
	# skin/hair/hair colour/shirt/trousers -> materials, hats/glasses/beards ride on the head bone.
	var female: bool = l["beard"] == 0 and String(t["hair"]) in ["long", "bun", "ponytail"]
	var spec := CharacterBuilder._ped_spec(t, shirt, pants, hat, t["shoe"], "sweater", "ped", FACE_SEED)
	CharacterBuilder._finish_skin(root, h["parts"], {"build": ["thin", "average", "heavy"][l["build"]],
		"female": female, "seed": FACE_SEED, "role": "ped"}, spec)
	return root


# ------------------------------------------------------------ local preference (not secret)
static func load_saved() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null or f.get_length() > 1024:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	return clean(data)


static func save_local(look: Dictionary) -> void:
	var l := clean(look)
	if l.is_empty():
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(l))
