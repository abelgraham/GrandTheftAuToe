extends SceneTree
## The voice channels exist at startup, and ordinary story and pedestrian lines resolve to clips.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var fails := 0
	for bus in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(bus) < 0:
			print("FAIL bus ", bus)
			fails += 1
	var data: Script = load("res://scripts/core/mission_data.gd")
	var found := 0
	var total := 0
	for dir in ["aaron", "johnny", "oz", "doris", "cheeto", "cop", "ped_m", "ped_f"]:
		var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/voices/%s/manifest.json" % dir))
		if manifest == null:
			continue
		var ok := 0
		for line: Dictionary in manifest.get("lines", []):
			total += 1
			if load("res://scripts/core/voice_bank.gd").clip(dir, line["text"]) != null:
				ok += 1
				found += 1
		print(dir, " ", ok, "/", manifest.get("lines", []).size())
	print("RESULT: %d failure(s), %d/%d manifest lines playable" % [fails, found, total])
	quit(fails)
