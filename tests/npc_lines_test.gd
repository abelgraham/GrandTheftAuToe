extends SceneTree
## Offline check: NpcLines IDs are unique and every non-legacy voice manifest line matches the bank
## text; existing clips carry matching dialogue metadata.
func _initialize() -> void:
	var errors := 0
	var texts := {}
	for cat in NpcLines.BANK:
		for i in (NpcLines.BANK[cat] as Array).size():
			var id := NpcLines.id_for(cat, i)
			if texts.has(id) or str(NpcLines.BANK[cat][i]).strip_edges().is_empty():
				push_error("Duplicate or empty line " + id)
				errors += 1
			texts[id] = NpcLines.BANK[cat][i]
	var voiced := 0
	var dirs := DirAccess.get_directories_at("res://assets/audio/voices")
	for dir in dirs:
		if not FileAccess.file_exists("res://assets/audio/voices/%s/manifest.json" % dir):
			continue
		if MissionData.MANIFESTS.has(dir.capitalize()):
			continue
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/voices/%s/manifest.json" % dir))
		for line in data["lines"]:
			var id: String = line["id"]
			# "script.*" ids are lines written in scripts; "npc.*" are generic lines shared by voices
			if not id.begins_with("script.") and (not texts.has(id) or texts[id] != line["text"]):
				push_error("Manifest line not in NpcLines or text differs: " + id)
				errors += 1
				continue
			if not ResourceLoader.exists(line["audio"]):
				push_error("Clip not generated yet: " + id)
				errors += 1
				continue
			var clip := VoiceBank.clip(dir, line["text"])
			if not clip or MissionData.voice_for(dir, line["text"]) == null:
				push_error("HUD routing failed for " + id)
				errors += 1
			if clip == null or clip.get_meta("dialogue_text", "") != line["text"] or clip.get_length() < 0.2:
				push_error("Bad clip " + id)
				errors += 1
			else:
				voiced += 1
	print("NpcLines: %d ids, %d voiced clips, %d failures" % [texts.size(), voiced, errors])
	quit(1 if errors else 0)
