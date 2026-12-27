class_name GunShop
extends RefCounted
## Walleye Arms stock, prices and purchase rules. Pure logic on the existing Economy cash and
## SaveManager.arsenal so the menu, tests and saves all agree. Story mode only.
##
## Items: "gun:<id>" buys a weapon with its starting rounds, "ammo:<id>" adds one pack for an
## owned weapon up to the weapon's cap. Every purchase is all-or-nothing and saved at once.

const SHOP_NAME := "Walleye Arms"


## Catalogue in display order: each gun followed by its ammo pack.
static func catalog() -> Array:
	var items := []
	for id in Weapons.ORDER:
		if not Weapons.is_item(id):
			continue
		var d: Dictionary = Weapons.DEFS[id]
		items.append({"id": "gun:" + id, "weapon": id, "kind": "gun", "name": str(d["name"]),
			"desc": d["desc"] if d.has("melee") else "%s - %d rounds included" % [d["desc"], int(d["pack"])], "price": int(d["price"])})
		if d.has("melee"):
			continue
		items.append({"id": "ammo:" + id, "weapon": id, "kind": "ammo", "name": "%s ammo" % d["name"],
			"desc": "+%d rounds (max %d)" % [int(d["pack"]), int(d["cap"])], "price": int(d["pack_price"])})
	return items


static func find(item_id: String) -> Dictionary:
	for it in catalog():
		if it["id"] == item_id:
			return it
	return {}


## {"state": "ok"|"owned"|"need_gun"|"full"|"poor", "text": short button/status text}
static func status(item_id: String) -> Dictionary:
	var it := find(item_id)
	if it.is_empty():
		return {"state": "invalid", "text": "Not sold here"}
	var id: String = it["weapon"]
	var owned := SaveManager.arsenal.has(id)
	if it["kind"] == "gun" and owned:
		return {"state": "owned", "text": "Owned"}
	if it["kind"] == "ammo":
		if not owned:
			return {"state": "need_gun", "text": "Buy the gun first"}
		if int(SaveManager.arsenal[id]) >= int(Weapons.DEFS[id]["cap"]):
			return {"state": "full", "text": "Full"}
	if Economy.cash < int(it["price"]):
		return {"state": "poor", "text": "Need $%d more" % (int(it["price"]) - Economy.cash)}
	return {"state": "ok", "text": "Buy $%d" % int(it["price"])}


## Attempts a purchase. Returns {"ok": bool, "message": String}. Nothing changes on failure.
static func buy(item_id: String) -> Dictionary:
	var it := find(item_id)
	var st := status(item_id)
	if it.is_empty():
		return {"ok": false, "message": "The clerk has never heard of that."}
	match st["state"]:
		"owned":
			return {"ok": false, "message": "You already own the %s." % it["name"]}
		"need_gun":
			return {"ok": false, "message": "You need the gun before you can buy its ammo."}
		"full":
			return {"ok": false, "message": "You can't carry any more %s." % it["name"]}
		"poor":
			return {"ok": false, "message": "Not enough cash: %s costs $%d, you have $%d." % [it["name"], int(it["price"]), Economy.cash]}
	var id: String = it["weapon"]
	var d: Dictionary = Weapons.DEFS[id]
	if not Economy.spend(int(it["price"])):
		return {"ok": false, "message": "Not enough cash."}
	var have := int(SaveManager.arsenal.get(id, 0))
	SaveManager.arsenal[id] = mini(have + int(d["pack"]), int(d["cap"]))
	var saved := SaveManager.save_game()
	var msg := "Bought %s for $%d." % [it["name"], int(it["price"])]
	if not saved:
		msg += " (Could not write the save file.)"
	return {"ok": true, "message": msg, "weapon": id, "kind": it["kind"]}
