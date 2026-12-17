class_name FoodShop
extends RefCounted
## Menus, prices and purchase rules for the food businesses. Same shape as GunShop so one menu
## UI serves both. Buying food is eating it: the price comes out of Economy.cash and the item's
## weight change goes into SaveManager.weight (bounded, saved at once). Story mode only.

const SHOPS := {
	"curd_shop": {
		"title": "CHEESE CURD EMPORIUM",
		"blurb": "Squeaky, fresh and fried. Cash only.",
		"items": [
			{"id": "curds_basket", "name": "Basket of Squeaky Curds", "desc": "Fresh from the vat. They squeak.", "price": 6, "weight": 0.06},
			{"id": "curds_beer", "name": "Beer-Battered Curds", "desc": "Deep fried. Don't tell your doctor.", "price": 9, "weight": 0.09},
			{"id": "curds_family", "name": "Family-Size Curd Tub", "desc": "Feeds a family. Or one broadcaster.", "price": 14, "weight": 0.15},
			{"id": "choc_milk", "name": "Chocolate Milk", "desc": "To wash it down.", "price": 3, "weight": 0.02},
		],
	},
	"diner": {
		"title": "HOTDISH HUT",
		"blurb": "Casseroles since forever. Cash only.",
		"items": [
			{"id": "hotdish", "name": "Tater Tot Hotdish", "desc": "A casserole. A hug. A warning.", "price": 9, "weight": 0.10},
			{"id": "walleye", "name": "Walleye Basket", "desc": "Fried. Obviously.", "price": 12, "weight": 0.08},
			{"id": "pie", "name": "Slice of Pie", "desc": "Sour cream raisin. Don't ask.", "price": 5, "weight": 0.05},
			{"id": "salad", "name": "Sad Side Salad", "desc": "Nobody orders this. Lighter by a hair.", "price": 4, "weight": -0.02},
		],
	},
}


static func title(shop_id: String) -> String:
	return str(SHOPS.get(shop_id, {}).get("title", "SHOP"))


static func blurb(shop_id: String) -> String:
	return str(SHOPS.get(shop_id, {}).get("blurb", ""))


static func catalog(shop_id: String) -> Array:
	var out := []
	for it in SHOPS.get(shop_id, {}).get("items", []):
		var d: Dictionary = (it as Dictionary).duplicate()
		d["kind"] = "food"
		d["shop"] = shop_id
		out.append(d)
	return out


static func find(shop_id: String, item_id: String) -> Dictionary:
	for it in catalog(shop_id):
		if it["id"] == item_id:
			return it
	return {}


## {"state": "ok"|"poor"|"stuffed"|"invalid", "text": ...}. item_id first so menus can bind the shop.
static func status(item_id: String, shop_id: String) -> Dictionary:
	var it := find(shop_id, item_id)
	if it.is_empty():
		return {"state": "invalid", "text": "Not on the menu"}
	if float(it["weight"]) > 0.0 and SaveManager.weight >= GameConfig.WEIGHT_MAX - 0.001:
		return {"state": "stuffed", "text": "Too stuffed"}
	if Economy.cash < int(it["price"]):
		return {"state": "poor", "text": "Need $%d more" % (int(it["price"]) - Economy.cash)}
	return {"state": "ok", "text": "Buy $%d" % int(it["price"])}


## All or nothing. Returns {"ok", "message", "item", "gain", ...}.
static func buy(item_id: String, shop_id: String) -> Dictionary:
	var it := find(shop_id, item_id)
	if it.is_empty():
		return {"ok": false, "message": "They don't serve that."}
	var st := status(item_id, shop_id)
	match st["state"]:
		"poor":
			return {"ok": false, "message": "Not enough cash: %s is $%d, you have $%d." % [it["name"], int(it["price"]), Economy.cash]}
		"stuffed":
			return {"ok": false, "message": "Aaron can't fit another bite. The waitress looks concerned."}
	if not Economy.spend(int(it["price"])):
		return {"ok": false, "message": "Not enough cash."}
	SaveManager.save_game()   # the money is gone for good; the weight lands when Aaron has eaten (Player.start_eating)
	return {"ok": true, "message": "Ordered %s for $%d." % [it["name"], int(it["price"])], "kind": "food",
		"item": it["id"], "name": it["name"], "gain": float(it["weight"]), "shop": shop_id}


## 0 trim .. 3 gravity-defying; used for remarks and NPC lines.
static func tier(w: float) -> int:
	var t := 0
	for edge in GameConfig.WEIGHT_TIERS:
		if w >= float(edge):
			t += 1
	return t


const REMARKS := [
	"Aaron feels light as a snowflake.",
	"Aaron's jacket fits a little snugger.",
	"Aaron's belt files a formal complaint.",
	"Aaron's plaid has entered a new era of tension.",
]
