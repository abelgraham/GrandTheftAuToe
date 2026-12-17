class_name Appearance
extends RefCounted
## Deterministic look generator for humanoid models. Everything is derived from a seed,
## so the same seed (or the same clothing colours) always gives the same person.

const SKIN_TONES: Array[Color] = [
	Color(0.96, 0.8, 0.68), Color(0.9, 0.72, 0.6), Color(0.82, 0.6, 0.45),
	Color(0.68, 0.47, 0.34), Color(0.5, 0.33, 0.24), Color(0.36, 0.23, 0.17),
]
const HAIR_COLORS: Array[Color] = [
	Color(0.08, 0.06, 0.05), Color(0.2, 0.12, 0.07), Color(0.36, 0.22, 0.1), Color(0.55, 0.38, 0.16),
	Color(0.78, 0.62, 0.3), Color(0.55, 0.2, 0.1), Color(0.62, 0.62, 0.64), Color(0.12, 0.1, 0.2),
]
const IRIS_COLORS: Array[Color] = [
	Color(0.25, 0.3, 0.2), Color(0.3, 0.2, 0.1), Color(0.15, 0.3, 0.5), Color(0.1, 0.08, 0.06),
]
const SHOE_COLORS: Array[Color] = [
	Color(0.1, 0.09, 0.09), Color(0.35, 0.22, 0.12), Color(0.85, 0.85, 0.85), Color(0.6, 0.12, 0.1), Color(0.15, 0.2, 0.4),
]
const SCARF_COLORS: Array[Color] = [
	Color(0.7, 0.15, 0.15), Color(0.15, 0.4, 0.55), Color(0.85, 0.7, 0.2), Color(0.3, 0.3, 0.32),
]
## The first eight are indexed by AvatarLook; new styles are appended.
const HAIR_STYLES := ["short", "long", "bald", "ponytail", "bun", "curly", "buzz", "mohawk", "sidepart", "balding", "shag"]
const FACIAL := ["none", "none", "none", "moustache", "beard", "goatee"]
const GLASSES := ["none", "none", "none", "none", "round", "square", "shades"]
const HATS := ["cap", "cap", "beanie", "fedora", "bucket", "earflap", "toque", "trucker"]
const OUTFITS := ["shirt", "tee", "hoodie", "jacket", "polo", "parka", "parka", "vest", "flannel", "flannel", "sweater"]
## name: [height, width, head size]
const BUILDS := {
	"slim": [1.03, 0.88, 1.0], "avg": [1.0, 1.0, 1.0], "stocky": [0.96, 1.14, 1.02],
	"big": [1.0, 1.24, 1.06], "tall": [1.1, 0.95, 0.96], "short": [0.9, 1.0, 1.08],
}
const BUILD_POOL := ["slim", "avg", "avg", "avg", "stocky", "big", "tall", "short"]
const MITTEN_COLORS: Array[Color] = [
	Color(0.7, 0.15, 0.15), Color(0.15, 0.3, 0.5), Color(0.3, 0.3, 0.32), Color(0.85, 0.7, 0.2), Color(0.2, 0.35, 0.25),
]
## Shirt/work colours for Stoney's staff and regulars.
const CHEETO_ORANGE := Color(0.95, 0.5, 0.1)
const MOUTHS := ["flat", "smile", "smile", "frown", "open"]
const DEFAULT_SKIN := Color(0.9, 0.72, 0.6)


static func seed_from(shirt: Color, pants: Color, hat: Color, skin: Color) -> int:
	return absi(hash("%s|%s|%s|%s" % [shirt.to_html(), pants.to_html(), hat.to_html(), skin.to_html()]))


## Guess a role from the clothing the existing call sites pass, unless one is given.
static func guess_role(shirt: Color, pants: Color, hat: Color) -> String:
	if hat.a > 0.0 and hat.is_equal_approx(Color(0.05, 0.07, 0.15)):
		return "police"
	if hat.a > 0.0 and hat.is_equal_approx(Color(0.15, 0.4, 0.2)) and shirt.is_equal_approx(Color(0.7, 0.25, 0.15)):
		return "clerk"
	if hat.a > 0.0 and shirt.r > 0.85 and shirt.g > 0.85 and shirt.b > 0.85:
		return "cook"
	if shirt.is_equal_approx(Color(0.2, 0.3, 0.5)) and pants.is_equal_approx(Color(0.1, 0.1, 0.12)):
		return "johnny"
	return "ped"


static func _pick(rng: RandomNumberGenerator, a: Array):
	return a[rng.randi() % a.size()]


## Returns a dictionary of traits. role: "ped", "police", "clerk", "cook", "bartender", "patron",
## "cheeto", "johnny", "".
static func roll(seed_value: int, role: String, hat: Color, skin_col: Color) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value * 2654435761 + 12345)
	var t := {"role": role}
	t["skin"] = skin_col if not skin_col.is_equal_approx(DEFAULT_SKIN) else _pick(rng, SKIN_TONES)
	t["hair_col"] = _pick(rng, HAIR_COLORS)
	t["iris"] = _pick(rng, IRIS_COLORS)
	t["hair"] = _pick(rng, HAIR_STYLES)
	t["facial"] = _pick(rng, FACIAL)
	t["glasses"] = _pick(rng, GLASSES)
	t["mouth"] = _pick(rng, MOUTHS)
	t["nose"] = rng.randf_range(0.8, 1.3)
	t["ear"] = rng.randf_range(0.8, 1.3)
	t["brow"] = rng.randf_range(0.7, 1.5)
	t["brow_tilt"] = rng.randf_range(-0.15, 0.2)
	t["shoe"] = _pick(rng, SHOE_COLORS)
	t["boots"] = rng.randf() < 0.3
	t["outfit"] = _pick(rng, OUTFITS)
	var bn: String = _pick(rng, BUILD_POOL)
	var bd: Array = BUILDS[bn]
	t["build"] = bn
	t["height"] = float(bd[0]) * rng.randf_range(0.96, 1.04)
	t["width"] = float(bd[1]) * rng.randf_range(0.96, 1.04)
	t["head"] = float(bd[2]) * rng.randf_range(0.97, 1.03)
	t["mitten"] = rng.randf() < 0.5
	t["mitten_col"] = _pick(rng, MITTEN_COLORS)
	t["bar_style"] = rng.randi() % 2
	t["belt"] = rng.randf() < 0.6
	t["backpack"] = rng.randf() < 0.16
	t["scarf"] = rng.randf() < 0.22
	t["scarf_col"] = _pick(rng, SCARF_COLORS)
	t["gloves"] = rng.randf() < 0.22  # gloves or mittens (see "mitten")
	t["tie"] = rng.randf() < 0.1
	t["hat_style"] = _pick(rng, HATS)
	t["hat_on"] = hat.a > 0.0
	match role:
		"police":
			t["hair"] = "short" if t["hair"] in ["long", "curly", "mohawk", "bun", "ponytail"] else t["hair"]
			t["outfit"] = "police"
			t["hat_style"] = "police"
			t["glasses"] = "shades" if rng.randf() < 0.3 else "none"
			t["boots"] = true
			t["belt"] = true
			t["backpack"] = false
			t["scarf"] = false
			t["tie"] = true
			t["gloves"] = false
			t["mouth"] = "flat"
			t["facial"] = "moustache" if t["facial"] in ["moustache", "beard"] else "none"
			t["shoe"] = Color(0.05, 0.05, 0.06)
		"clerk", "cook":
			t["outfit"] = "apron"
			t["hat_style"] = "chef" if role == "cook" else "cap"
			t["backpack"] = false
			t["scarf"] = false
			t["gloves"] = false
			t["mouth"] = "smile"
			if role == "clerk":
				t["facial"] = "moustache"
		"bartender":
			t["outfit"] = "bartender"
			t["hat_style"] = "cap"
			t["hat_on"] = false
			t["hair"] = _pick(rng, ["short", "buzz", "ponytail", "bun", "sidepart", "shag", "bald"])
			t["glasses"] = "none" if t["glasses"] == "shades" else t["glasses"]
			t["belt"] = true
			t["backpack"] = false
			t["scarf"] = false
			t["gloves"] = false
			t["tie"] = false
			t["mouth"] = "smile"
			t["boots"] = false
			t["shoe"] = Color(0.08, 0.08, 0.09)
		"patron":
			t["outfit"] = _pick(rng, ["flannel", "flannel", "hoodie", "jacket", "parka", "vest", "sweater"])
			t["hat_style"] = _pick(rng, ["cap", "trucker", "beanie", "earflap", "cap"])
			t["backpack"] = false
			t["tie"] = false
			t["boots"] = rng.randf() < 0.5
			t["mouth"] = _pick(rng, ["smile", "flat", "smile", "open"])
			t["facial"] = _pick(rng, ["beard", "moustache", "none", "goatee", "beard"])
		"cheeto":  # Stoney's owner: big, friendly, ginger goatee, ball cap, bar apron
			t["outfit"] = "cheeto"
			t["hat_style"] = "cap"
			t["hair"] = "short"
			t["hair_col"] = Color(0.62, 0.3, 0.1)
			t["iris"] = Color(0.3, 0.2, 0.1)
			t["facial"] = "goatee"
			t["glasses"] = "none"
			t["mouth"] = "smile"
			t["skin"] = Color(0.93, 0.68, 0.55)
			t["boots"] = true
			t["belt"] = true
			t["gloves"] = false
			t["scarf"] = false
			t["tie"] = false
			t["backpack"] = false
			t["shoe"] = Color(0.3, 0.2, 0.12)
			t["nose"] = 1.12
			t["brow"] = 0.8
			t["build"] = "big"
			t["height"] = 1.04
			t["width"] = 1.2
			t["head"] = 1.06
		"johnny":
			t["hair"] = "short"
			t["hair_col"] = Color(0.5, 0.35, 0.2)
			t["iris"] = Color(0.25, 0.5, 0.85)
			t["facial"] = "trim"
			t["glasses"] = "none"
			t["mouth"] = "smile"
			t["outfit"] = "vneck"
			t["hat_style"] = "jcap"
			t["boots"] = false
			t["belt"] = false
			t["gloves"] = false
			t["tie"] = false
			t["scarf"] = false
			t["nose"] = 1.0
			t["brow"] = 0.9
			t["shoe"] = Color(0.1, 0.09, 0.09)
			t["height"] = 1.0
			t["width"] = 1.0
			t["head"] = 1.0
			t["build"] = "avg"
			t["backpack"] = false
	return t
