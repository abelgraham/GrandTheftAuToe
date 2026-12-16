extends Node
## Versioned local save (user://save.json). Missing/corrupt files never crash the game.

const PATH := "user://save.json"

var spawn: Vector3 = GameConfig.LOC["safehouse"]
var last_error := ""
var arsenal := {}  # owned gun id -> ammo; fists are implicit


func has_save() -> bool:
	return FileAccess.file_exists(PATH)


func save_game(spawn_pos: Vector3 = spawn) -> bool:
	spawn = spawn_pos
	var data := {
		"version": GameConfig.SAVE_VERSION,
		"cash": Economy.cash,
		"fund": Economy.fund,
		"contributions": Economy.contributions,
		"completed": Missions.completed.keys(),
		"spawn": [spawn.x, spawn.y, spawn.z],
		"arsenal": arsenal,
	}
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_error = "cannot write save"
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, PATH)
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
	Economy.restore({
		"cash": maxi(0, int(d["cash"])),
		"fund": clampi(int(d["fund"]), 0, 1_000_000),
		"contributions": d.get("contributions", []),
	})
	Missions.completed.clear()
	for id in d.get("completed", []):
		Missions.completed[str(id)] = true
	arsenal.clear()
	var ars: Variant = d.get("arsenal", {})
	if typeof(ars) == TYPE_DICTIONARY:
		for k in (ars as Dictionary):
			if Weapons.is_gun(str(k)):
				arsenal[str(k)] = clampi(int((ars as Dictionary)[k]), 0, 999)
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
