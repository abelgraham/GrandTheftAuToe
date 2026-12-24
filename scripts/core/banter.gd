extends Node
## Flavour chatter for the story world. Watches game state (never changes it) and speaks short lines
## from NpcLines through Missions.say_if_quiet, so it never talks over a mission or another subtitle.
## A moment queues a line; it waits for quiet and is dropped if it goes stale. Added by game.gd.

const GAP := 6.0            # quiet seconds between two banter lines
const CHECK := 0.2
## Used while a category has no recording yet: an older voiced category in the same voice.
const FALLBACK := {"cop.heat_low": "cop.warning", "cop.heat_mid": "cop.chase", "cop.heat_high": "cop.chase",
	"ped_m.car2": "ped_m.car", "ped_m.gun2": "ped_m.gun", "ped_m.big": "ped_m.weight",
	"ped_f.car2": "ped_f.car", "ped_f.gun2": "ped_f.gun", "ped_f.big": "ped_f.weight"}

var game: Node = null
var clock := 0.0
var spoken: Array = []      # recent {category, speaker, text}, for tests and debugging
var _pending := {}          # category -> {speaker, at, until}
var _cool := {}             # category -> clock when it may queue again
var _bags := {}             # category -> unused line indices
var _quiet_since := 0.0
var _tick := 0.0

var _car: Object = null
var _car_t := 0.0           # seconds in this car
var _air_t := 0.0
var _damage := 0.0
var _heat := 0
var _corks := 0
var _idle_t := 0.0
var _place := ""
var _place_t := 0.0
var _flat_n := 0
var _jukebox_heard := false
var _digger: Node = null
var _ride_next := 45.0
var _ped_next := 10.0
var _cop_next := 0.0
var _slow := 0.0


func _ready() -> void:
	add_to_group("banter")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	game = get_parent()
	game.player.vehicle_changed.connect(_on_vehicle)
	game.player.ate.connect(func(_item: String) -> void:
		want("aaron.eat", "Aaron", 45.0, 0.4)
		want("oz.food", "Oz", 90.0, 4.0, 0.5))
	game.player.weight_changed.connect(func(_w: float, tier_up: bool) -> void:
		if tier_up:
			want("aaron.fat", "Aaron", 20.0, 3.0, 1.0, 30.0))
	game.shop_menu.purchased.connect(func(_result: Dictionary) -> void:
		want("aaron.buy", "Aaron", 40.0, 1.0, 0.7, 20.0))
	_heat = Wanted.heat


## Queue a line for this moment. `cooldown` applies per category, whether or not it gets said.
func want(category: String, speaker: String, cooldown := 40.0, delay := 0.3, chance := 1.0, ttl := 8.0) -> void:
	if clock < float(_cool.get(category, 0.0)) or _pending.has(category):
		return
	_cool[category] = clock + cooldown
	if randf() <= chance:
		_pending[category] = {"speaker": speaker, "at": clock + delay, "until": clock + delay + ttl}


func quiet() -> bool:
	if Missions._say_timer > 0.0 or not Missions._say_queue.is_empty():
		return false
	if game.hud != null and float(game.hud._sub_t) > 0.0:   # clerks and vendors write to the HUD directly
		return false
	return get_tree().get_nodes_in_group("dialogue_open").is_empty()


## A line from a shuffled bag. Recorded lines only, when the category (or its fallback) has any.
func _line(category: String) -> String:
	var source := category
	var ids := _voiced(source)
	if ids.is_empty() and FALLBACK.has(category):
		source = FALLBACK[category]
		ids = _voiced(source)
	if ids.is_empty():
		ids = range((NpcLines.BANK[source] as Array).size())
	var bag: Array = _bags.get(category, [])
	if bag.is_empty():
		bag = ids.duplicate()
		bag.shuffle()
	var i: int = bag.pop_back()
	_bags[category] = bag
	return NpcLines.BANK[source][i]


func _voiced(category: String) -> Array:
	return range((NpcLines.BANK[category] as Array).size()).filter(func(i: int) -> bool:
		return NpcLines.voice(NpcLines.id_for(category, i)) != null)


func _process(delta: float) -> void:
	clock += delta
	_tick += delta
	if _tick < CHECK:
		return
	var dt := _tick
	_tick = 0.0
	if game.player == null:
		return
	if not quiet():
		_quiet_since = clock
	_watch(dt)
	_say_pending()


func _say_pending() -> void:
	for category: String in _pending.keys():
		if clock > float(_pending[category]["until"]):
			_pending.erase(category)
	if not quiet() or clock - _quiet_since < 0.6:
		return
	for category: String in _pending:
		var p: Dictionary = _pending[category]
		var gap := 2.0 if category.begins_with("cop.") or category.begins_with("oz.") else GAP
		if clock < float(p["at"]) or (not spoken.is_empty() and clock - float(spoken[-1]["t"]) < gap):
			continue
		var text := _line(category)
		if Missions.say_if_quiet(str(p["speaker"]), text):
			spoken.append({"category": category, "speaker": p["speaker"], "text": text, "t": clock})
			if spoken.size() > 32:
				spoken.pop_front()
			_pending.erase(category)
		return


func _on_vehicle(seated: bool) -> void:
	_car = game.player.in_vehicle
	_car_t = 0.0
	_air_t = 0.0
	_ride_next = 45.0
	if not seated or _car == null:
		return
	_damage = float(_car.get_meta("crash_damage", 0.0))
	if _car.stolen or _car.jacked:
		want("aaron.steal", "Aaron", 60.0, 0.8)
		want("oz.steal", "Oz", 120.0, 5.0, 0.4)


func _watch(dt: float) -> void:
	var p: Player = game.player
	var car: Vehicle = p.in_vehicle
	_watch_wanted()
	if car != null:
		_watch_car(car, dt)
	_watch_place(p, dt)
	var still := car == null and p.input_enabled and not p.seated and Wanted.heat == 0 and p.velocity.length() < 0.2 and not Missions.is_active()
	_idle_t = _idle_t + dt if still else 0.0
	if _idle_t > 30.0:
		_idle_t = 0.0
		if randf() < 0.65:
			want("aaron.idle", "Aaron", 80.0)
		else:
			want("oz.idle", "Oz", 80.0)
	_slow -= dt
	if _slow <= 0.0:
		_slow = 1.0
		_watch_snow(p)
		_watch_jukebox(p)
		_watch_digger(p)
	_watch_peds(p, car)
	_watch_cops(p)


func _watch_wanted() -> void:
	if Wanted.heat > _heat:
		want("aaron.wanted_up", "Aaron", 30.0, 3.5)   # after the police radio
		want("oz.wanted", "Oz", 90.0, 7.0, 0.4)
		_cop_next = clock + 8.0
	elif Wanted.heat == 0 and _heat > 0 and not game._busted_lock:
		_pending.erase("aaron.wanted_up")
		want("aaron.wanted_lost", "Aaron", 20.0, 2.5)
		want("oz.lost", "Oz", 60.0, 6.0, 0.5)
	_heat = Wanted.heat
	if Wanted.cork_hits > _corks:
		want("aaron.hit", "Aaron", 15.0, 0.2, 1.0, 3.0)
		want("oz.hit", "Oz", 40.0, 3.0, 0.5)
	_corks = Wanted.cork_hits


func _watch_car(car: Vehicle, dt: float) -> void:
	_car_t += dt
	var damage := float(car.get_meta("crash_damage", 0.0))
	if damage > _damage + 0.02:
		want("aaron.crash", "Aaron", 25.0, 0.3, 0.85, 4.0)
		want("oz.crash", "Oz", 50.0, 3.5, 0.5)
	_damage = damage
	if car.is_on_floor():
		if _air_t > 0.45:
			want("aaron.jump", "Aaron", 25.0, 0.1, 1.0, 4.0)
			want("oz.jump", "Oz", 50.0, 3.0, 0.6)
		_air_t = 0.0
	else:
		_air_t += dt
	if car.drifting and car.drift_score > 8.0:
		want("aaron.drift", "Aaron", 35.0, 0.2, 0.8, 4.0)
		want("oz.drift", "Oz", 90.0, 3.5, 0.4)
	if _car_t > _ride_next and Wanted.heat == 0 and absf(car.speed) > 4.0:
		_ride_next = _car_t + randf_range(60.0, 100.0)
		want("oz.ride", "Oz", 50.0)


## Which indoor place Aaron is in ("" = outside).
func _where(p: Player) -> String:
	if p.in_vehicle != null:
		return ""
	if game.interior_id != "":
		return "shop"
	if game._in_bar:
		return "bar"
	var bank: Node = game.world.get_extra("bank") as Node
	if bank != null and bank.has_method("contains") and bank.contains(p.global_position):
		return "bank"
	var rooms: Interiors = game.world.interiors
	if rooms != null:
		for s: Dictionary in rooms.sites:
			if s["node"] != null and rooms.inside(s, p.global_position):
				return "house"
	return ""


func _watch_place(p: Player, dt: float) -> void:
	var now := _where(p)
	if now != _place:
		_place = now
		_place_t = 0.0
		if now == "bar":
			want("aaron.stoneys", "Aaron", 120.0, 4.0, 0.8, 12.0)   # after Cheeto's welcome
		elif now == "bank" and p.weapon_id == Weapons.FISTS:
			want("aaron.bankvisit", "Aaron", 150.0, 3.0, 0.8, 10.0)
		elif now == "house":
			want("aaron.house", "Aaron", 90.0, 1.5, 0.8)
		if now != "":
			want("oz.door", "Oz", 100.0, 7.0, 0.5)
		return
	_place_t += dt
	if _place_t > 22.0 and not Missions.is_active() and Wanted.heat == 0 and p.weapon_id == Weapons.FISTS:
		if now == "shop":
			want("clerk.loiter", "Clerk", 60.0)
		elif now == "bar":
			want("cheeto.loiter", "Cheeto", 70.0)


func _watch_snow(p: Player) -> void:
	var piles: Node = game.world.get_node_or_null("SnowPiles")
	if piles == null:
		return
	var at := p.global_position
	var n := 0
	for item: Dictionary in piles._flat:
		var o: Vector3 = (item["t"] as Transform3D).origin
		if Vector2(at.x - o.x, at.z - o.z).length_squared() < 9.0:
			n += 1
	if n >= _flat_n + 2:
		if randf() < 0.65:
			want("aaron.snow", "Aaron", 55.0, 0.2, 0.7, 4.0)
		else:
			want("oz.snow", "Oz", 55.0, 0.2, 0.8, 4.0)
	_flat_n = n


func _watch_jukebox(p: Player) -> void:
	if not game._in_bar or game.bar == null:
		_jukebox_heard = false
		return
	var box := game.bar.find_child("Jukebox", true, false) as Jukebox
	var on := box != null and box.playing() and box.global_position.distance_to(p.global_position) < 12.0
	if on and not _jukebox_heard:
		want("aaron.jukebox", "Aaron", 90.0, 2.0, 1.0, 20.0)
	_jukebox_heard = on


func _watch_digger(p: Player) -> void:
	if not is_instance_valid(_digger):
		_digger = null
		if _place != "house":
			return
		for n in game.world.interiors.find_children("*", "Node3D", true, false):
			if n.get("digger") == true:
				_digger = n
				break
	if _digger != null and (_digger as Node3D).global_position.distance_to(p.global_position) < 4.0:
		want("digger.visit", "Digger", 45.0, 3.0, 1.0, 10.0)


## A passing townsperson has something to say about the car, the gun, the winter layer or the dog.
func _watch_peds(p: Player, car: Vehicle) -> void:
	if clock < _ped_next or Wanted.heat > 0 or not quiet():
		return
	_ped_next = clock + 2.0
	for n in get_tree().get_nodes_in_group("ambient_peds"):
		var ped := n as PedNPC
		if ped == null or ped.is_incapacitated() or ped.state == "calling" or ped.global_position.distance_to(p.global_position) > 8.0:
			continue
		var kind := ""
		if car != null:
			if absf(car.speed) < 6.0:
				kind = "car2"
		elif p.weapon_id != Weapons.FISTS and not p.combat_locked:
			kind = "gun2"
		elif FoodShop.tier(SaveManager.weight) > 0 and randf() < 0.5:
			kind = "big"
		elif p.dog != null and p.dog.global_position.distance_to(ped.global_position) < 6.0:
			kind = "oz"
		if kind == "":
			continue
		var category := ("ped_m." if (ped.look_seed & 1) == 0 else "ped_f.") + kind
		var text := _line(category)
		ped.say_line(text)
		spoken.append({"category": category, "speaker": "ped", "text": text, "t": clock})
		_ped_next = clock + randf_range(30.0, 50.0)
		return


func _watch_cops(p: Player) -> void:
	if Wanted.heat <= 0 or Wanted.state != Wanted.State.PURSUIT:
		return
	if clock < _cop_next:
		return
	_cop_next = clock + 2.0
	for unit in get_tree().get_nodes_in_group("police_units"):
		if (unit as Node3D).global_position.distance_to(p.global_position) < 30.0:
			var tier := "low" if Wanted.heat <= 2 else ("mid" if Wanted.heat <= 4 else "high")
			want("cop.heat_" + tier, "Cop", 0.0, 0.0, 1.0, 3.0)
			_cop_next = clock + randf_range(14.0, 22.0)
			return
