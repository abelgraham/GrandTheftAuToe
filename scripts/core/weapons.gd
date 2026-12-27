class_name Weapons
extends RefCounted
## Static data for the (fictional, non-graphic) arcade arsenal. Fists are always available.

const FISTS := "fists"
const ORDER: Array[String] = ["fists", "hockey_stick", "mitten_popper", "walleye_scattergun", "hotdish_hose", "opener_rifle", "tot_mortar"]

const DEFS := {
	"fists": {"name": "Fists", "desc": "Always with you", "damage": 20.0, "range": 1.9, "cooldown": 0.45, "color": Color(0.9, 0.72, 0.6), "gun": false},
	"mitten_popper": {"name": "Mitten Popper", "desc": "Cork pistol", "damage": 35.0, "range": 30.0, "cooldown": 0.35, "spread": 1.0, "recoil": 1.2, "pellets": 1, "color": Color(0.8, 0.3, 0.25), "gun": true, "price": 60, "pack": 12, "pack_price": 15, "cap": 60},
	"walleye_scattergun": {"name": "Walleye Scattergun", "desc": "Short range, hits hard", "damage": 60.0, "range": 12.0, "cooldown": 0.9, "spread": 1.8, "recoil": 3.2, "pellets": 6, "color": Color(0.3, 0.55, 0.4), "gun": true, "price": 150, "pack": 8, "pack_price": 25, "cap": 40},
	"hotdish_hose": {"name": "Hotdish Hose", "desc": "Rapid casserole spray", "damage": 14.0, "range": 16.0, "cooldown": 0.12, "spread": 2.2, "recoil": 0.35, "pellets": 1, "color": Color(0.85, 0.65, 0.2), "gun": true, "price": 240, "pack": 60, "pack_price": 30, "cap": 240},
	"hockey_stick": {"name": "Hockey Stick", "desc": "Road game equipment", "damage": 45.0, "range": 2.4, "cooldown": 0.7, "color": Color(0.72, 0.5, 0.26), "gun": false, "melee": true, "price": 30, "pack": 1, "pack_price": 0, "cap": 1},
	"opener_rifle": {"name": "Opener Rifle", "desc": "Deer season cork rifle, long range", "damage": 110.0, "range": 60.0, "cooldown": 1.3, "spread": 0.35, "recoil": 4.0, "pellets": 1, "color": Color(0.36, 0.28, 0.18), "gun": true, "price": 300, "pack": 10, "pack_price": 30, "cap": 40},
	"tot_mortar": {"name": "Tater Tot Mortar", "desc": "Lobs a hotdish that goes off", "damage": 90.0, "range": 35.0, "cooldown": 1.5, "spread": 0.8, "recoil": 5.0, "pellets": 1, "blast": 5.0, "color": Color(0.25, 0.34, 0.2), "gun": true, "price": 450, "pack": 4, "pack_price": 40, "cap": 16},
}


static func is_valid(id: String) -> bool:
	return DEFS.has(id)


static func is_gun(id: String) -> bool:
	return bool(DEFS.get(id, {}).get("gun", false))


## Anything that is bought and carried (fists are always there).
static func is_item(id: String) -> bool:
	return id != FISTS and DEFS.has(id)


static func label(id: String) -> String:
	return str(DEFS.get(id, {}).get("name", id))
