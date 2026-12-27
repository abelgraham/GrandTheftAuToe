extends Node
## Versioned local save (user://save.json). Missing/corrupt files never crash the game.

const PATH := "user://save.json"

var spawn: Vector3 = GameConfig.LOC["safehouse"]
var last_error := ""
var arsenal := {}  # owned gun id -> ammo; fists are implicit
var flags := {}    # one-off story flags
var weight := 0.0   # 0..GameConfig.WEIGHT_MAX; saves written before this existed load as 0


func has_save() -> bool:
	return FileAccess.file_exists(PATH)


func save_game(spawn_pos: Vector3 = spawn) -> bool:
	spawn = spawn_pos
	# Continue restarts Past Due. Never persist its temporary envelope or
	# goods bought with it independently of the mission's payment.
	var state := Economy.snapshot()
	if Economy.envelope_pending() and Missions.checkpoint.has("economy"):
		state = Missions.checkpoint["economy"]
	var data := {
		"version": GameConfig.SAVE_VERSION,
		"cash": maxi(0, int(state["cash"]) - Economy.hot_cash),   # hot bank loot is never saved
		"fund": state["fund"],
		"contributions": state["contributions"],
		"completed": Missions.completed.keys(),
		"spawn": [spawn.x, spawn.y, spawn.z],
		"arsenal": state["arsenal"],
		"flags": flags,
		"weight": state["weight"],
		"tills": Economy.tills,
		"bank": [Economy.bank_stock, Economy.bank_heists],
		"show": [Economy.show_earned, Economy.shows_done, Economy.show_fresh, Economy.show_cooldown, Economy.chair_quest],
	}
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_error = "cannot write save"
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if DirAccess.rename_absolute(tmp, PATH) != OK:
		last_error = "cannot replace save"
		return false
	return true


## Returns true if a valid save was applied. On any problem, state is left untouched.
func load_game() -> bool:
	if not has_save():
		return false
	var text := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_quarantine("not a JSON object")
		return false
	var d: Dictionary = parsed
	var version := int(d.get("version", -1))
	if version < 1 or version > GameConfig.SAVE_VERSION:
		_quarantine("unsupported version %d" % version)
		return false
	var sp: Variant = d.get("spawn", null)
	if typeof(d.get("cash")) != TYPE_FLOAT or typeof(d.get("fund")) != TYPE_FLOAT \
			or typeof(sp) != TYPE_ARRAY or (sp as Array).size() != 3:
		_quarantine("missing fields")
		return false
	Economy.tills.clear()
	var balances: Variant = d.get("tills", {})
	if balances is Dictionary:
		for shop in GameConfig.BUILDINGS:
			var balance: Variant = balances.get(shop)
			if balance is float and is_finite(balance):
				Economy.tills[shop] = clampf(balance, 0.0, GameConfig.TILL_CAP)
	Economy.bank_stock = 1.0
	Economy.bank_heists = 0
	Economy.hot_cash = 0
	var bank: Variant = d.get("bank", [])
	if bank is Array and (bank as Array).size() == 2 and (bank[0] is float) and is_finite(bank[0]) and (bank[1] is float):
		Economy.bank_stock = clampf(bank[0], 0.0, 1.0)
		Economy.bank_heists = clampi(int(bank[1]), 0, 1000)
	Economy.restore({
		"cash": maxi(0, int(d["cash"])),
		"fund": clampi(int(d["fund"]), 0, 1_000_000),
		"contributions": d.get("contributions", []),
	})
	# saves from before the show have no "show" entry; anyone who had chipped in keeps the chair side quest
	var show: Variant = d.get("show", [])
	var ok: bool = show is Array and (show as Array).size() == 5 and show[0] is float and show[1] is float and show[2] is float and show[3] is float and show[4] is bool
	Economy.show_earned = clampi(int(show[0]), 0, 1_000_000) if ok else 0
	Economy.shows_done = clampi(int(show[1]), 0, 100000) if ok else 0
	Economy.show_fresh = clampi(int(show[2]), 0, 3) if ok else 0
	Economy.show_cooldown = clampf(show[3], 0.0, 90.0) if ok else 0.0
	Economy.chair_quest = show[4] if ok else Economy.fund > GameConfig.PAYMENT_DUE
	Economy.changed.emit()
	Missions.completed.clear()
	for id in d.get("completed", []):
		Missions.completed[str(id)] = true
	var fl: Variant = d.get("flags", {})
	flags = (fl as Dictionary).duplicate() if fl is Dictionary else {}
	arsenal.clear()
	var ars: Variant = d.get("arsenal", {})
	if typeof(ars) == TYPE_DICTIONARY:
		for k in (ars as Dictionary):
			if Weapons.is_item(str(k)) and ars[k] is float:
				arsenal[str(k)] = clampi(int(ars[k]), 0, int(Weapons.DEFS[k]["cap"]))
	weight = clampf(float(d.get("weight", 0.0)), 0.0, GameConfig.WEIGHT_MAX) if typeof(d.get("weight", 0.0)) == TYPE_FLOAT else 0.0
	var arr: Array = sp
	spawn = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(PATH)


func _quarantine(reason: String) -> void:
	last_error = "Save ignored: " + reason
	push_warning(last_error)
	DirAccess.rename_absolute(PATH, PATH + ".corrupt")
