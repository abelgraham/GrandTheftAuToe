extends SceneTree
## Dev helper for voice_build.py: turns decoded audio files into .res clips with dialogue metadata.
func _initialize() -> void:
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	for job: Dictionary in jobs:
		var src: String = job["src"]
		var clip: AudioStream
		if src.ends_with(".wav"):
			clip = AudioStreamWAV.load_from_file(src)
		else:
			clip = AudioStreamMP3.load_from_file(src)
		if clip == null or clip.get_length() < 0.2:
			push_error("Bad audio for " + str(job["id"]))
			quit(1)
			return
		clip.set_meta("dialogue_text", job["text"])
		clip.set_meta("dialogue_id", job["id"])
		if ResourceSaver.save(clip, job["out"]) != OK:
			quit(1)
			return
	print("PACKED ", jobs.size())
	quit(0)
