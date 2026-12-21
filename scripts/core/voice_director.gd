class_name VoiceDirector
extends RefCounted
## Decides WHEN an NPC line is spoken. Pure logic plus two sinks, no network, no scene
## dependency, so it is fully testable headless. Create one (e.g. in Game), call tick(delta)
## every frame and request() on gameplay triggers.
##
## Rules: priorities (higher interrupts lower, ambient never talks over mission/bank/police),
## per-speaker + global + per-category cooldowns, shuffled bag per category (no immediate
## repeat), distance/visibility gating, max simultaneous speakers. A subtitle is ALWAYS
## emitted for a spoken line, even when no recording exists (audio is a bonus).
## Audio is resolved locally via NpcLines.voice(); a missing file means subtitle only.

const AMBIENT := 0
const BARK := 1
const REACTION := 2
const POLICE := 3
const BANK := 4
const MISSION := 5

const SPEAKER_COOLDOWN := 6.0
const GLOBAL_COOLDOWN := 1.2
const CATEGORY_COOLDOWN := 4.0
const MAX_SPEAKERS := 2

var clock := 0.0
var max_speakers := MAX_SPEAKERS
var speaker_cooldown := SPEAKER_COOLDOWN
var global_cooldown := GLOBAL_COOLDOWN
var category_cooldown := CATEGORY_COOLDOWN
var rng := RandomNumberGenerator.new()

## Callable(speaker: String, text: String, id: String, priority: int). Always called when a line is said.
var subtitle_sink := Callable()
## Callable(speaker_key: String, stream: AudioStream, id: String). Only called when a recording exists.
var audio_sink := Callable()
## Callable(speaker_key: String). Called when a line is interrupted.
var stop_sink := Callable()

var _active := {}        # speaker_key -> {end, priority, id}
var _speaker_last := {}  # speaker_key -> {t, priority}
var _category_last := {} # category -> t
var _global_last := -1000.0
var _bags := {}          # category -> Array of remaining indices
var _last_index := {}    # category -> last index
var log := []            # recent {id, speaker, priority, audio} for tests/debug


## Default priority from the category prefix.
static func priority_for(category: String) -> int:
	if category.begins_with("mission") or category.begins_with("johnny.") or category.begins_with("oz."):
		return MISSION
	if category.begins_with("bank_"):
		return BANK
	if category.begins_with("cop"):
		return POLICE
	if category.begins_with("bump_threat") or category.begins_with("bump_harass") or category.begins_with("carjack"):
		return REACTION
	if category.begins_with("bump_") or category.begins_with("ped_hit") or category.begins_with("ped_gun"):
		return BARK
	return AMBIENT


func tick(delta: float) -> void:
	clock += delta
	_prune()


func is_speaking(speaker_key: String = "") -> bool:
	_prune()
	return not _active.is_empty() if speaker_key == "" else _active.has(speaker_key)


func active_count() -> int:
	_prune()
	return _active.size()


## Try to say a line. ctx keys (all optional): priority:int, distance:float, visible:bool,
## speaker:String (subtitle name), max_distance:float, force_text:String, index:int.
## Returns {said, reason, id, text, audio, interrupted:Array}.
func request(category: String, speaker_key: String, ctx: Dictionary = {}) -> Dictionary:
	_prune()
	var lines: Array = NpcLines.BANK.get(category, [])
	if lines.is_empty():
		return _no("no_lines")
	var prio: int = int(ctx.get("priority", priority_for(category)))
	var dist: float = float(ctx.get("distance", 0.0))
	var max_d: float = float(ctx.get("max_distance", 14.0 if prio <= BARK else 30.0))
	if dist > max_d:
		return _no("too_far")
	if prio <= BARK and not bool(ctx.get("visible", true)):
		return _no("not_visible")

	# Cooldowns. A strictly higher priority than the speaker's last line bypasses their cooldown.
	var sl: Dictionary = _speaker_last.get(speaker_key, {})
	if not sl.is_empty() and clock - float(sl["t"]) < speaker_cooldown and prio <= int(sl["priority"]):
		return _no("speaker_cooldown")
	if prio < POLICE and clock - _global_last < global_cooldown:
		return _no("global_cooldown")
	if prio < BANK and clock - float(_category_last.get(category, -1000.0)) < category_cooldown:
		return _no("category_cooldown")

	# Interruption and concurrency.
	var interrupted := []
	if _active.has(speaker_key):
		if prio > int(_active[speaker_key]["priority"]):
			interrupted.append(speaker_key)
		else:
			return _no("speaker_busy")
	for k: String in _active:
		if int(_active[k]["priority"]) >= POLICE and prio < int(_active[k]["priority"]):
			return _no("outranked")  # ambient/bark never talks over police/bank/mission
	var live := _active.size() - interrupted.size()
	if live >= max_speakers:
		var victim := ""
		var low := prio
		for k: String in _active:
			if k in interrupted:
				continue
			if int(_active[k]["priority"]) < low:
				low = int(_active[k]["priority"])
				victim = k
		if victim == "":
			return _no("max_speakers")
		interrupted.append(victim)
	for k: String in interrupted:
		_active.erase(k)
		if stop_sink.is_valid():
			stop_sink.call(k)

	var idx: int = int(ctx.get("index", _next_index(category, lines.size())))
	var id := NpcLines.id_for(category, idx)
	var text: String = str(ctx.get("force_text", lines[idx]))
	var stream := NpcLines.voice(id)
	var dur := (stream.get_length() if stream else 0.9 + text.length() * 0.06)
	_active[speaker_key] = {"end": clock + dur, "priority": prio, "id": id}
	_speaker_last[speaker_key] = {"t": clock, "priority": prio}
	_category_last[category] = clock
	_global_last = clock
	var who: String = str(ctx.get("speaker", speaker_key))
	if subtitle_sink.is_valid():
		subtitle_sink.call(who, text, id, prio)
	if stream and audio_sink.is_valid():
		audio_sink.call(speaker_key, stream, id)
	log.append({"id": id, "speaker": speaker_key, "priority": prio, "audio": stream != null})
	if log.size() > 64:
		log.pop_front()
	return {"said": true, "reason": "ok", "id": id, "text": text, "audio": stream != null, "interrupted": interrupted}


## Play an ambient pair conversation: returns the ordered steps [[category, index, speaker_slot]].
## Caller feeds them to request() with ctx {index} as each line finishes (see pair_gap()).
func pair_plan(pair: String) -> Array:
	var out := []
	for s: Array in NpcLines.pair_steps(pair):
		out.append({"category": s[0], "index": s[1], "slot": "a" if str(s[0]).ends_with("_a") else "b"})
	return out


func line_duration(id: String) -> float:
	var info := NpcLines.lookup(id)
	if info.is_empty():
		return 0.0
	var stream := NpcLines.voice(id)
	return stream.get_length() if stream else 0.9 + str(info["text"]).length() * 0.06


## Shuffled bag: every line once before any repeats; never the same line twice in a row.
func _next_index(category: String, n: int) -> int:
	var bag: Array = _bags.get(category, [])
	if bag.is_empty():
		bag = range(n)
		for i in range(n - 1, 0, -1):
			var j := rng.randi() % (i + 1)
			var t = bag[i]
			bag[i] = bag[j]
			bag[j] = t
		if n > 1 and bag[bag.size() - 1] == _last_index.get(category, -1):
			var t2 = bag[0]
			bag[0] = bag[bag.size() - 1]
			bag[bag.size() - 1] = t2
	var idx: int = bag.pop_back()
	_bags[category] = bag
	_last_index[category] = idx
	return idx


func _prune() -> void:
	for k: String in _active.keys():
		if clock >= float(_active[k]["end"]):
			_active.erase(k)


func _no(reason: String) -> Dictionary:
	return {"said": false, "reason": reason, "id": "", "text": "", "audio": false, "interrupted": []}


## The ONE subtitle entry point for gameplay (peds, bank, police, mission companions).
## HUD worker restyles the subtitle UI behind Missions; this just routes into it.
static func subtitle(tree: SceneTree, speaker: String, text: String) -> bool:
	if tree == null or text == "":
		return false
	var m := tree.root.get_node_or_null("Missions")
	if m and m.has_method("say_if_quiet"):
		return bool(m.call("say_if_quiet", speaker, text))
	return false
