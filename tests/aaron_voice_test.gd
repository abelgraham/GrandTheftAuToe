extends SceneTree
## Offline regression for voice routing and mission subtitle timing.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var missions := root.get_node("Missions")
	var errors := 0
	for speaker in MissionData.MANIFESTS:
		var path: String = MissionData.MANIFESTS[speaker]
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for line in data["lines"]:
			var text := str(line["text"])
			var clip := MissionData.voice_for(speaker, text)
			if not clip or clip.resource_path != line["audio"] or clip.get_length() < 0.2:
				push_error("Missing recording for " + line["id"])
				errors += 1
				continue
			missions.clear_subtitles()
			missions.say([[speaker, text]])
			missions._update_subtitles(0)
			if not is_equal_approx(missions._say_timer, clip.get_length() + 0.15):
				errors += 1
	for step in MissionData.PAST_DUE["steps"]:
		for cue in step.get("say", []):
			var clip := MissionData.voice_for(cue[0], cue[1])
			if cue[0] in MissionData.MANIFESTS:
				if not clip or clip.resource_path != data_path(cue[0], cue[1]):
					errors += 1
			elif clip != null and clip.get_meta("dialogue_text", cue[1]) != cue[1]:
				errors += 1
	print("Dialogue routing and timing failures: ", errors)
	quit(1 if errors else 0)


func data_path(speaker: String, text: String) -> String:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MissionData.MANIFESTS[speaker]))
	for row in manifest.lines:
		if row.text == text:
			return row.audio
	return ""
