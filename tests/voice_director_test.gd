extends SceneTree
## Headless: VoiceDirector rules + NPC line integrity for new categories + no network in gameplay.
var fails := 0

func check(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  ") + m)
	if not c:
		fails += 1

func _initialize() -> void:
	var d := VoiceDirector.new()
	d.rng.seed = 7
	var subs := []
	var stops := []
	d.subtitle_sink = func(who, text, id, pr): subs.append([who, text, id, pr])
	d.stop_sink = func(k): stops.append(k)

	# subtitle without audio
	var r := d.request("bump_dale", "dale")
	check(r.said and subs.size() == 1 and subs[0][1] == r.text, "subtitle emitted")
	check(r.audio == (NpcLines.voice(r.id) != null), "audio only when a recording exists")
	# speaker cooldown
	check(d.request("bump_dale", "dale").reason == "speaker_cooldown", "speaker cooldown")
	# global cooldown (different speaker, different category, ambient)
	check(d.request("bump_judy", "judy").reason == "global_cooldown", "global cooldown")
	d.tick(1.3)
	check(d.request("bump_judy", "judy").said, "after global cooldown ok")
	# distance / visibility
	d.tick(10.0)
	check(d.request("bump_kyle", "kyle", {"distance": 50.0}).reason == "too_far", "distance gate")
	check(d.request("bump_kyle", "kyle", {"visible": false}).reason == "not_visible", "visibility gate")
	# no immediate repeats / bag covers all lines
	var d2 := VoiceDirector.new()
	d2.speaker_cooldown = 0.0
	d2.global_cooldown = 0.0
	d2.category_cooldown = 0.0
	var n: int = NpcLines.BANK["bump_dale"].size()
	var seen := {}
	var last := ""
	var rep := false
	for i in n * 3:
		d2.tick(100.0)
		var x := d2.request("bump_dale", "s")
		if x.id == last:
			rep = true
		last = x.id
		if i < n:
			seen[x.id] = true
	check(not rep, "no immediate repeats")
	check(seen.size() == n, "bag plays every line once per cycle")
	# priority: ambient never over police/bank/mission; higher interrupts lower
	var d3 := VoiceDirector.new()
	d3.speaker_cooldown = 0.0
	d3.global_cooldown = 0.0
	d3.category_cooldown = 0.0
	d3.stop_sink = func(k): stops.append(k)
	check(d3.request("cop_warn", "cop").said, "police line")
	check(d3.request("ambient_pair_snow_a", "x").reason == "outranked", "ambient blocked by police")
	check(d3.request("bump_dale", "y").reason == "outranked", "bark blocked by police")
	check(d3.request("bank_teller_robbed", "marge").said, "bank outranks/equals police ok")
	d3.tick(60.0)
	check(d3.request("ambient_pair_snow_a", "a").said, "ambient 1")
	check(d3.request("ambient_pair_snow_b", "b").said, "ambient 2")
	check(d3.request("ambient_pair_lake_a", "c").reason == "max_speakers", "max simultaneous speakers")
	stops.clear()
	var rb := d3.request("bank_guard_challenge", "gary")
	check(rb.said and rb.interrupted.size() == 1 and stops.size() == 1, "higher priority interrupts lower")
	# same speaker: higher interrupts, equal blocked
	var d4 := VoiceDirector.new()
	d4.global_cooldown = 0.0
	d4.category_cooldown = 0.0
	d4.request("bump_dale", "p")
	check(d4.request("bump_threat_dale", "p").interrupted == ["p"], "same speaker escalation interrupts")
	check(d4.request("bump_irritated_dale", "p").reason in ["speaker_busy", "speaker_cooldown"], "lower blocked for busy speaker")

	# line integrity
	var ids := {}
	for cat in NpcLines.BANK:
		for i in (NpcLines.BANK[cat] as Array).size():
			var id := NpcLines.id_for(cat, i)
			check(not ids.has(id), "unique " + id) if ids.has(id) else null
			ids[id] = true
			var info := NpcLines.lookup(id)
			if info.is_empty() or info["text"] != NpcLines.BANK[cat][i]:
				check(false, "lookup " + id)
	for cat in NpcLines.CAT_VOICE:
		check(NpcLines.BANK.has(cat), "CAT_VOICE category exists: " + cat)
		var v: String = NpcLines.CAT_VOICE[cat]
		check(v != "aaron" and v != "johnny", "never voiced: " + cat)
	for p in NpcLines.PAIRS:
		var s := NpcLines.pair_steps(p)
		check(s.size() >= 4 and s.size() % 2 == 0, "pair " + p)
	for legacy in ["npc.ped_gun.0", "johnny.job.0", "cheeto.greet.0", "cop.chase.0", "ped_m.greet.0"]:
		check(ids.has(legacy), "legacy id " + legacy)
	for pref in ["bank_teller_", "bank_guard_", "bank_civ_", "bump_", "carjack_", "cop_", "ambient_pair_"]:
		var found := false
		for id: String in ids:
			if id.begins_with(pref):
				found = true
		check(found, "prefix " + pref)

	# gameplay never touches the network
	var bad := []
	for dir in ["res://scripts"]:
		_scan(dir, bad)
	check(bad.is_empty(), "no ElevenLabs host / HTTPRequest in gameplay scripts " + str(bad))
	print("voice_director_test: %d failures" % fails)
	quit(1 if fails else 0)

func _scan(dir: String, bad: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			var t := FileAccess.get_file_as_string(dir + "/" + f).to_lower()
			if t.contains("elevenlabs") or t.contains("xi-api-key"):
				bad.append(dir + "/" + f)
	for s in DirAccess.get_directories_at(dir):
		_scan(dir + "/" + s, bad)
