extends SceneTree
## Run with an isolated XDG_DATA_HOME. Refuse to replace an existing save.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1


func _run() -> void:
	var saves = root.get_node("SaveManager")
	if saves.has_save():
		push_error("Use a fresh XDG_DATA_HOME for this test.")
		quit(2)
		return
	var money = root.get_node("Economy")
	var missions = root.get_node("Missions")
	GameConfig.start_mode = "new"
	var g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await physics_frame
	missions.abort()
	money.reset()
	var robbery = g.robbery
	var shop := "curd_shop"
	var start: int = money.cash
	check(not money.spend(-1) and money.cash == start, "invalid price cannot create cash")
	robbery._take_cash(shop)
	check(money.cash == start, "register inaccessible from street")
	g.interior_id = shop
	robbery._take_cash(shop)
	check(money.cash == start, "no payout without a threat")
	robbery._scared[shop] = 4.0
	robbery._take_cash(shop)
	robbery._take_cash(shop)
	check(money.cash == start + GameConfig.TILL_CAP, "one payout on repeated input")
	check(saves.save_game(), "save after robbery")
	money.reset()
	check(saves.load_game() and robbery.till(shop) == 0, "reload cannot restock the till")
	check(robbery.till("diner") == GameConfig.TILL_CAP, "other business keeps its own balance")
	money.reset()
	check(robbery.till(shop) == GameConfig.TILL_CAP, "new game starts stocked")
	root.get_node("Wanted").reset()
	g._exit_now()
	money.add_cash(200)
	start = money.cash
	missions.start({"id": "past_due", "rollback": true, "steps": [
		{"id": "distract", "checkpoint": true, "type": "event", "event": "test"},
		{"id": "deliver", "type": "event", "event": "finish"}]})
	var store = load("res://scripts/core/gun_shop.gd")
	check(store.buy("gun:mitten_popper").ok, "purchase before rewind")
	g.player.equip("mitten_popper")
	saves.weight = 0.5
	missions.restore_checkpoint()
	check(money.cash == start and saves.arsenal.is_empty() and saves.weight == 0.0, "refund also rolls back inventory and weight")
	check(g.player.weapon_id == Weapons.FISTS, "refunded weapon unequipped")
	missions.notify("test")
	money.add_cash(GameConfig.ENVELOPE_CASH)
	check(not money.spend(money.cash - GameConfig.PAYMENT_DUE + 1), "payment owed to Johnny stays available")
	check(saves.save_game(), "save with envelope pending")
	missions.abort()
	check(saves.load_game() and money.cash == start, "Continue cannot duplicate mission cash")
	saves.delete_save()
	print("RESULT: %d failure(s)" % failures)
	quit(1 if failures else 0)
