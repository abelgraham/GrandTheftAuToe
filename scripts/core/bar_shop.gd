class_name BarShop
extends RefCounted
## Stoney's Bar and Grill menu: drinks add intoxication (Player.drunk 0..1, recovers on its own and
## faster with water, coffee and food); the cook's counter food adds weight like FoodShop. Same
## status/buy shape as FoodShop so the one shop menu serves it. Story mode only, nothing is saved
## except the cash and weight changes the economy already persists.

const CUT_OFF := 0.8   # Cheeto refuses alcohol above this
const SHOPS := {
	"stoneys": {
		"title": "STONEY'S BAR AND GRILL",
		"blurb": "Cheeto's place. Cold drinks, hot food, no fights. Cash only.",
		"items": [
			{"id": "light_lager", "name": "Northwoods Light Lager", "desc": "Tastes like a Tuesday.", "price": 4, "weight": 0.01, "alcohol": 0.18, "sober": 0.0},
			{"id": "hotdish_shot", "name": "Hotdish Shot", "desc": "Do not ask what is in it.", "price": 5, "weight": 0.0, "alcohol": 0.30, "sober": 0.0},
			{"id": "juicy_lucy", "name": "Juicy Lucy", "desc": "Molten cheese inside. Wait a minute.", "price": 10, "weight": 0.08, "alcohol": 0.0, "sober": 0.15},
			{"id": "coffee", "name": "Hot Coffee", "desc": "Black. Like the ice at night.", "price": 2, "weight": 0.0, "alcohol": 0.0, "sober": 0.25},
			{"id": "water", "name": "Ice Water", "desc": "Cheeto's eyebrow says you need this.", "price": 1, "weight": 0.0, "alcohol": 0.0, "sober": 0.12},
		],
	},
}


static func title(shop_id: String) -> String:
	return str(SHOPS.get(shop_id, {}).get("title", "BAR"))


static func blurb(shop_id: String) -> String:
	return str(SHOPS.get(shop_id, {}).get("blurb", ""))


static func catalog(shop_id: String) -> Array:
	var out := []
	for it in SHOPS.get(shop_id, {}).get("items", []):
		var d: Dictionary = (it as Dictionary).duplicate()
		d["kind"] = "drink"
		d["shop"] = shop_id
		out.append(d)
	return out


static func find(shop_id: String, item_id: String) -> Dictionary:
	for it in catalog(shop_id):
		if it["id"] == item_id:
			return it
	return {}


## Mirrors Player.drunk (Player updates it) so the menu and the buy rules need no scene lookups.
static var drunk_now := 0.0


static func _drunk() -> float:
	return drunk_now


## item_id first so menus can bind the shop; `drunk` is read from the live player.
static func status(item_id: String, shop_id: String) -> Dictionary:
	var it := find(shop_id, item_id)
	if it.is_empty():
		return {"state": "invalid", "text": "Not on the menu"}
	if float(it["alcohol"]) > 0.0 and _drunk() >= CUT_OFF:
		return {"state": "cut_off", "text": "Cut off"}
	if float(it["weight"]) > 0.0 and SaveManager.weight >= GameConfig.WEIGHT_MAX - 0.001:
		return {"state": "stuffed", "text": "Too stuffed"}
	if Economy.cash < int(it["price"]):
		return {"state": "poor", "text": "Need $%d more" % (int(it["price"]) - Economy.cash)}
	return {"state": "ok", "text": "Buy $%d" % int(it["price"])}


static func buy(item_id: String, shop_id: String) -> Dictionary:
	var it := find(shop_id, item_id)
	if it.is_empty():
		return {"ok": false, "message": "Cheeto doesn't serve that."}
	var st := status(item_id, shop_id)
	match st["state"]:
		"cut_off":
			return {"ok": false, "message": "Cheeto slides a water over. \"Last call for you, bud.\""}
		"poor":
			return {"ok": false, "message": "Not enough cash: %s is $%d, you have $%d." % [it["name"], int(it["price"]), Economy.cash]}
		"stuffed":
			return {"ok": false, "message": "Aaron can't fit another bite."}
	if not Economy.spend(int(it["price"])):
		return {"ok": false, "message": "Not enough cash."}
	SaveManager.save_game()
	return {"ok": true, "message": "%s, $%d." % [it["name"], int(it["price"])], "kind": "drink",
		"item": it["id"], "name": it["name"], "gain": float(it["weight"]), "alcohol": float(it["alcohol"]),
		"sober": float(it["sober"]), "shop": shop_id}
