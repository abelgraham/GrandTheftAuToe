class_name VoiceBank
extends RefCounted
## Local lookup from (speaker name, subtitle text) to a recorded clip. Reads the manifests under
## assets/audio/voices; no network. Returns null when there is no matching clip, so subtitles
## behave exactly as before.

const ROOT := "res://assets/audio/voices/"
## Subtitle speaker -> voice directories, in lookup order.
const SPEAKERS := {
	"Aaron": ["aaron"], "Johnny": ["johnny"], "Oz": ["oz"], "Doris": ["doris"],
	"Vendor": ["vendor"], "Cheeto": ["cheeto"], "Cop": ["cop", "mn_nygaard"],
	"Clerk": ["clerk", "clerk_guns"], "Digger": ["digger"], "Bartender": ["bartender"], "Patron": ["patron"],
	"Dale": ["mn_dale"], "Marge": ["mn_marge"], "Gladys": ["mn_arlene"], "Lars": ["ped_m"],
	"Rick (lookout)": ["mn_kyle"], "Shaken driver": ["ped_m"],
	"Brenda": ["brenda"], "Kayla": ["kayla"], "Gordy": ["gordy"], "Randy": ["randy"],
	"Halvorsen": ["halvorsen"], "Customer": ["customer"],
}

static var _index := {}     # dir -> {text: path}
static var _spatial := {}   # "speaker|text" -> msec until which the HUD must stay silent


static func _lines(dir: String) -> Dictionary:
	if not _index.has(dir):
		var map := {}
		var path := ROOT + dir + "/manifest.json"
		if FileAccess.file_exists(path):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if data is Dictionary:
				for line in data.get("lines", []):
					map[line["text"]] = line["audio"]
		_index[dir] = map
	return _index[dir]


## Clip recorded for this exact text in one voice directory.
static func clip(dir: String, text: String) -> AudioStream:
	var path: String = _lines(dir).get(text, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStream
	if stream and stream.get_meta("dialogue_text", "") == text:
		return stream
	return null


## `speaker` is a display name ("Doris") or a voice directory ("ped_f").
static func find(speaker: String, text: String) -> AudioStream:
	# named townsfolk without their own voice share the two pedestrian voices
	for dir: String in SPEAKERS.get(speaker, [speaker, "ped_m", "ped_f"]):
		var stream := clip(dir, text)
		if stream:
			return stream
	return null


## A 3D player is already saying this line, so the HUD shows the subtitle without audio.
static func mark_spatial(speaker: String, text: String, seconds: float) -> void:
	_spatial[speaker + "|" + text] = Time.get_ticks_msec() + int(seconds * 1000.0) + 500


static func is_spatial(speaker: String, text: String) -> bool:
	return Time.get_ticks_msec() < int(_spatial.get(speaker + "|" + text, 0))


## Play a clip from a node in the world on the Voice bus. Reuses the node's "Speech" player.
static func play_at(node: Node3D, stream: AudioStream, max_distance := 14.0) -> AudioStreamPlayer3D:
	var source := node.get_node_or_null("Speech") as AudioStreamPlayer3D
	if source:
		source.stop()
	if stream == null:
		return null
	if not source:
		GameSettings.ensure_buses()
		source = AudioStreamPlayer3D.new()
		source.name = "Speech"
		source.bus = &"Voice"
		source.position.y = 1.6
		source.max_distance = max_distance
		node.add_child(source)
	source.stream = stream
	if source.is_inside_tree():
		source.play()
	return source


## VoiceDirector.audio_sink / stop_sink. `speakers` maps speaker_key -> Node3D.
static func connect_director(director: VoiceDirector, speakers: Callable) -> void:
	director.audio_sink = func(key: String, stream: AudioStream, _id: String) -> void:
		var node := speakers.call(key) as Node3D
		if node:
			play_at(node, stream)
	director.stop_sink = func(key: String) -> void:
		var node := speakers.call(key) as Node3D
		if node and node.has_node("Speech"):
			(node.get_node("Speech") as AudioStreamPlayer3D).stop()
