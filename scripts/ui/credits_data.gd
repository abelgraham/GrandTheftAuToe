class_name CreditsData
extends RefCounted
## Credits text blocks: [heading, body]. Cover provenance is a placeholder until the owner confirms it.

static func blocks() -> Array:
	return [
		["The game", "%s\nA satirical crime comedy sandbox. All characters and events are fictional.\nBuilt with Godot Engine 4 (MIT licence)." % GameConfig.TITLE],
		["Cover art", "assets/cover.jpg: original key art of Aaron and Oz.\nProvenance: PLACEHOLDER. Artist / photographer / licence to be confirmed by the owner before any public release."],
		["3D assets", "Car Kit by Kenney (CC0), kenney.nl\nLow-poly Vehicles by Raphael Goncalves / Rgsdev (CC0), opengameart.org\nLowpoly Cars by Quaternius (CC0), opengameart.org\nCharacters, town and props: generated in code."],
		["Fonts", "Open Sans, bundled with Godot Engine (SIL Open Font License 1.1). No other font files are shipped."],
		["Audio", "Radio, voices and UI blips are generated in code or recorded for this project. Per-asset notes live in the repository."],
		["Engine", "Godot Engine, (c) Juan Linietsky, Ariel Manzur and Godot contributors, MIT licence. godotengine.org"],
	]
