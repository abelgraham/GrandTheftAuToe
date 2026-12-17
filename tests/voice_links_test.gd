extends SceneTree
func _initialize() -> void:
	check.call_deferred()

func check() -> void:
	var data = load("res://scripts/core/mission_data.gd")
	var seen := {}
	for kind in data.SIDE_JOBS:
		for step in data.make_side_job(kind)["steps"]:
			for cue in step.get("say", []):
				var audio = data.voice_for(cue[0], cue[1])
				if audio == null or audio.get_meta("dialogue_text", "") != cue[1] or audio.get_length() <= 0.0:
					print("FAIL  missing dialogue ", cue)
					quit(1)
					return
				seen[audio.resource_path] = true
	print("Verified ",seen.size()," unique playable side-job clips with matching subtitles")
	quit(0 if seen.size() == 15 else 1)
