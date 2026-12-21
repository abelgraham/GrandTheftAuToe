extends Node
## Cash, wheelchair-fund contributions and arrest penalties.

signal changed
signal contributed(amount: int)

var cash: int = GameConfig.START_CASH
var fund: int = 0
var contributions: Array[int] = []
# Steel Toe Morning Show (the main goal). Kept out of snapshot(): an arrest rewind never takes back a broadcast.
var show_earned := 0
var shows_done := 0
var show_fresh := 0        # 0..3, from errands; spent by the next show
var show_cooldown := 0.0   # game seconds
var chair_quest := false   # optional side quest: Johnny's chair fund
# Depleted registers refill only during gameplay. An empty dictionary means full stock.
var tills: Dictionary = {}
# Credit union heist (BankRobbery): stock refills with game time and is saved, so reloading never restocks it.
# hot_cash is loot already in `cash` that is lost on a bust and never written to a save.
var bank_stock := 1.0
var bank_heists := 0
var hot_cash := 0


func reset() -> void:
	cash = GameConfig.START_CASH
	tills.clear()
	bank_stock = 1.0
	bank_heists = 0
	hot_cash = 0
	fund = 0
	contributions.clear()
	show_earned = 0
	shows_done = 0
	show_fresh = 0
	show_cooldown = 0.0
	chair_quest = false
	changed.emit()


func add_cash(amount: int) -> void:
	cash = maxi(0, cash + amount)
	changed.emit()


func spend(amount: int) -> bool:
	if amount <= 0 or amount > cash:
		return false
	if envelope_pending() and Missions.current_step_id() != "epilogue" and cash - amount < GameConfig.PAYMENT_DUE:
		return false
	cash -= amount
	changed.emit()
	return true


## Moves up to `amount` from cash to Johnny's fund. Returns what was paid.
func contribute(amount: int) -> int:
	var paid := clampi(amount, 0, cash)
	if paid <= 0:
		return 0
	cash -= paid
	fund += paid
	contributions.append(paid)
	changed.emit()
	contributed.emit(paid)
	return paid


## Arrest takes a percentage of cash (never the fund). Returns the amount lost.
func apply_arrest_penalty(stars := 1) -> int:
	var loss := maxi(int(cash * GameConfig.ARREST_PENALTY_PCT), GameConfig.ARREST_PENALTY_MIN)
	loss = int(loss * (1.0 + GameConfig.ARREST_FINE_PER_STAR * maxi(stars - 1, 0)))
	loss = mini(loss, cash)
	cash -= loss
	changed.emit()
	return loss


## One broadcast's tips: spendable cash, and counted toward the show goal.
func bank_show(amount: int, complete: bool) -> void:
	cash += amount
	show_earned += amount
	if complete:
		shows_done += 1
	changed.emit()


func show_ratio() -> float:
	return clampf(float(show_earned) / float(GameConfig.SHOW_GOAL), 0.0, 1.0)


func fund_ratio() -> float:
	return clampf(float(fund) / float(GameConfig.FUND_GOAL), 0.0, 1.0)


func envelope_pending() -> bool:
	return Missions.active.get("id", "") == "past_due" and Missions.current_step_id() in ["escape", "deliver", "epilogue"]


# A rewind must restore both sides of a purchase, including the goods.
func snapshot() -> Dictionary:
	return {"cash": cash, "fund": fund, "contributions": contributions.duplicate(),
		"arsenal": SaveManager.arsenal.duplicate(), "weight": SaveManager.weight}


func restore(s: Dictionary) -> void:
	if s.has("arsenal"):
		SaveManager.arsenal = s["arsenal"].duplicate()
		SaveManager.weight = s["weight"]
		if is_instance_valid(Missions.game) and is_instance_valid(Missions.game.player):
			var player: Player = Missions.game.player
			if not player.owns(player.weapon_id):
				player.equip(Weapons.FISTS)
			player.refresh_weight()
	cash = int(s.get("cash", cash))
	fund = int(s.get("fund", fund))
	contributions.clear()
	for c in s.get("contributions", []):
		contributions.append(int(c))
	changed.emit()
