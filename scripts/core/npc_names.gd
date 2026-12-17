class_name NpcNames
extends RefCounted
## Fictional, Minnesota-flavoured first names (and an optional one-line trait) for the ambient
## townspeople. Pure data; AmbientCrowd picks names that are not already on the street.

const FIRST := [
	"Arvid", "Bjorn", "Britta", "Clarice", "Darlene", "Duane", "Edie", "Elmer", "Erik", "Freya",
	"Gordy", "Greta", "Harold", "Helga", "Ingrid", "Jens", "Karin", "Kurt", "Leif", "Lorraine",
	"Magnus", "Maren", "Merle", "Nels", "Norma", "Olaf", "Orville", "Patsy", "Rolf", "Ruth",
	"Sigrid", "Stan", "Sven", "Tilda", "Torvald", "Vern", "Wendell", "Yvonne", "Axel", "Birgit",
	"Cal", "Dagny", "Earl", "Fritz", "Gunnar", "Hattie", "Inga", "Joni", "Knute", "Lenore",
	"Milo", "Nils", "Opal", "Pete", "Roy", "Selma", "Todd", "Ulla", "Vera", "Walt",
	"Hjalmar", "Bev", "Cheryl", "Randy",
]

const TRAITS := [
	"retired mailman", "ice fishing guide", "church choir", "hockey mom", "snowplow driver",
	"bingo regular", "high school coach", "hardware store clerk", "bakes bars", "knits mittens",
	"dairy farmer's cousin", "bait shop regular", "night-shift nurse", "retired teacher",
	"hotdish judge", "lutefisk skeptic", "curling league", "granite quarry retiree",
	"amateur birder", "deer-camp veteran",
]


## `used` is a Dictionary of first names currently on the street. Returns {"name", "trait", "label"}.
static func pick(rng: RandomNumberGenerator, used: Dictionary) -> Dictionary:
	var name := ""
	for i in 40:
		var n: String = FIRST[rng.randi() % FIRST.size()]
		if not used.has(n):
			name = n
			break
	if name == "":
		return {}
	var trait_text := ""
	if rng.randf() < 0.45:
		trait_text = TRAITS[rng.randi() % TRAITS.size()]
	return {"name": name, "trait": trait_text, "label": name if trait_text == "" else "%s (%s)" % [name, trait_text]}
