extends SceneTree
## Development helper. Package decoded MP3 resources or verify HUD playback.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var speaker := str(args[0]).capitalize()
	var manifest_path: String = MissionData.MANIFESTS.get(speaker, "res://assets/audio/voices/%s/manifest.json" % str(args[0]))
	args = args.slice(1)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	var count := 0
	var hud = null
	var capture := AudioEffectCapture.new()
	if args[0] == "play":
		hud = load("res://scripts/ui/hud.gd").new()
		root.add_child(hud)
		hud._blip.volume_db = -80
		capture.buffer_length = 1.0
		AudioServer.add_bus_effect(0, capture)
	for line in manifest["lines"]:
		if args[1] != "all" and args[1] != line["id"]:
			continue
		if args[0] == "pack":
			var clip: AudioStream
			if speaker == "Oz":
				clip = AudioStreamWAV.load_from_file(args[2])
			else:
				clip = AudioStreamMP3.load_from_file(args[2])
			if not clip or clip.get_length() < 0.2:
				quit(1)
				return
			clip.set_meta("dialogue_text", line["text"])
			clip.set_meta("dialogue_id", line["id"])
			var tmp := str(line["audio"]) + ".tmp.res"
			if ResourceSaver.save(clip, tmp) != OK or DirAccess.rename_absolute(tmp, line["audio"]) != OK:
				quit(1)
				return
		else:
			var clip: AudioStream = MissionData.voice_for(speaker, line["text"]) if MissionData.MANIFESTS.has(speaker) \
					else NpcLines.voice(line["id"])
			if not clip or clip.resource_path != line["audio"] or clip.get_meta("dialogue_id") != line["id"]:
				quit(1)
				return
			capture.clear_buffer()
			hud.show_subtitle(speaker, line["text"], clip.get_length() + 0.15)
			var peak := 0.0
			var deadline := Time.get_ticks_msec() + 2000 + int(clip.get_length() * 1000)
			while hud._voice.playing and Time.get_ticks_msec() < deadline:
				await process_frame
				var available := capture.get_frames_available()
				if available > 0:
					for frame in capture.get_buffer(available):
						peak = maxf(peak, absf(frame.x))
			print("%s %.2f seconds, peak %.4f" % [line["id"], clip.get_length(), peak])
			if peak < 0.003 or hud._voice.playing:
				quit(1)
				return
		count += 1
	if count > 0:
		print("VOICE_OK ", count)
	quit(0 if count else 1)
