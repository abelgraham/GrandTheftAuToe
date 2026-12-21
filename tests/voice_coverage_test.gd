extends SceneTree
## Offline: every line of dialogue the game shows as text resolves to a recorded clip through the
## same lookup the HUD uses. The inventory is collected here from the game sources.
var total := 0
var missing: Array[String] = []

const PED := ["ped_m", "ped_f", "Dale", "Marge", "Gladys"]
## generic categories -> speakers that can show them
const LEGACY := {
	"ped_gun": PED, "ped_hit": PED + ["Rick (lookout)", "Doris", "Johnny"],
	"ped_bump": PED + ["Rick (lookout)", "Doris", "Johnny"], "carjack_victim": ["Shaken driver"],
	"clerk_greet_food": ["Clerk"], "clerk_greet_guns": ["Clerk"], "clerk_thanks": ["Clerk"],
	"clerk_poor": ["Clerk"], "clerk_robbed": ["Clerk"], "clerk_weight_1": ["Clerk", "Doris"],
	"clerk_weight_2": ["Clerk", "Doris"], "clerk_weight_3": ["Clerk", "Doris"],
	"cop_chase": ["Cop"], "cop_stolen_car": ["Cop"], "bystander_idle": ["mn_dale"],
	"bystander_alarm": ["mn_arlene"], "doris_chat": ["Doris"],
}


func _initialize() -> void:
	_run.call_deferred()


func _need(speaker: String, text: String) -> void:
	total += 1
	var clip := MissionData.voice_for(speaker, text)
	if clip == null or clip.get_length() < 0.2 or clip.get_meta("dialogue_text", "") != text:
		missing.append("%s: %s" % [speaker, text])


func _matches(pattern: String, source: String) -> Array[RegExMatch]:
	var re := RegEx.new()
	re.compile(pattern)
	return re.search_all(source)


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _run() -> void:
	const STR := "\"((?:[^\"\\\\]|\\\\.)*)\""
	for cat: String in NpcLines.BANK:
		var speakers: Array = LEGACY.get(cat, [])
		if NpcLines.voice_dir_for_category(cat) != "":
			speakers = [NpcLines.voice_dir_for_category(cat)]
		if speakers.is_empty():
			missing.append("category with no speaker: " + cat)
		for text: String in NpcLines.BANK[cat]:
			for s: String in speakers:
				_need(s, text)
	var quick := str(GameConfig.QUICK_CONTRIBUTION)
	var game := _read("res://scripts/game.gd")
	for source in [_read("res://scripts/core/mission_data.gd"), game]:
		for m in _matches("\\[\\s*\"(Aaron|Johnny|Oz|Doris|Vendor)\",\\s*" + STR, source):
			_need(m.get_string(1), m.get_string(2).replace("%d", quick))
	for m in _matches("say_if_quiet\\(\"(\\w+)\", " + STR, game):
		_need(m.get_string(1), m.get_string(2))
	for m in _matches("show_subtitle\\(\"Vendor\", " + STR + " if north else " + STR, game):
		_need("Vendor", m.get_string(1))
		_need("Vendor", m.get_string(2))
	for m in _matches("_comment\\(" + STR, _read("res://scripts/actors/dog_companion.gd")):
		_need("Oz", m.get_string(1))
	var favors := _read("res://scripts/world/favors.gd")
	for m in _matches("(?:menu\\.open\\(\"Doris\", |line = )" + STR, favors):
		_need("Doris", m.get_string(1).replace("%d", "35"))
	var robbery: Dictionary = load("res://scripts/world/robbery.gd").get_script_constant_map()["LINES"]
	for kind in robbery:
		for text: String in robbery[kind]:
			_need("Clerk", text)
	for id in ["mission.odd_job", "ambient.snow", "ambient.street", "interaction.car", "oz.walk", "oz.window"]:
		_need("Aaron", MissionData.aaron_text(id))
	for text in missing:
		print("MISSING  ", text)
	print("voice coverage: %d/%d" % [total - missing.size(), total])
	quit(1 if missing else 0)
