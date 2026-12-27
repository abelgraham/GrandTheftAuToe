extends Node
## Sounds that follow Aaron and need no hooks of their own: downtown and airfield ambience, the
## parachute, reloading and the empty click. Also gives every aircraft its extra voices. Added as a child of FeelFx.

const Craft := preload("res://scripts/core/aircraft_audio.gd")
const Fields := preload("res://scripts/world/airport_security.gd")
const DOWNTOWN := Rect2(-105, -105, 210, 210)

var _feel: FeelFx
var _city: AudioStreamPlayer
var _field: AudioStreamPlayer
var _chute: AudioStreamPlayer
var _flutter: AudioStreamPlayer
var _hands: AudioStreamPlayer
var _opened := false
var _reloading := false
var _scan_t := 0.0
var _warm_t := 2.0
var _warm: Array[Callable] = [AudioGen.crash.bind(true), AudioGen.crash.bind(false), AudioGen.glass, AudioGen.gunshot,
	AudioGen.aircraft_crash, AudioGen.chute_open, AudioGen.chute_flutter]


func _ready() -> void:
	_feel = get_parent() as FeelFx
	_city = _voice(-60.0)
	_field = _voice(-60.0)
	_chute = _voice(-6.0)
	_flutter = _voice(-12.0)
	_hands = _voice(-9.0)


func _voice(db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = &"SFX"
	p.volume_db = db
	add_child(p)
	return p


func _process(delta: float) -> void:
	var player := _feel.player as Player
	if player == null:
		return
	_warm_t -= delta
	if _warm_t <= 0.0 and not _warm.is_empty():   # one at a time, so no first crash or shot hitches
		_warm_t = 0.25
		(_warm.pop_front() as Callable).call()
	if (Input.is_action_just_pressed("attack") and player.input_enabled and not player.wheel_open
			and player.in_vehicle == null and player.flying == null
			and Weapons.is_gun(player.weapon_id) and player.ammo_of(player.weapon_id) <= 0):
		_hands.stream = AudioGen.dry_click()
		_hands.play()
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 1.0
		for craft in get_tree().get_nodes_in_group("aircraft"):
			if not craft.has_meta("extra_audio"):
				craft.set_meta("extra_audio", true)
				craft.add_child(Craft.new())
	var at := Vector2(player.global_position.x, player.global_position.z)
	var field := false
	for f: Dictionary in Fields.FIELDS:
		field = field or (f["rect"] as Rect2).grow(30.0).has_point(at)
	var town := not field and (DOWNTOWN.has_point(at) or SouthMetro.METRO.has_point(at))
	var out := not _feel.indoors
	_fade(_city, AudioGen.city_ambience, out and town, -16.0, delta)
	_fade(_field, AudioGen.airport_ambience, out and field, -14.0, delta)

	var open: bool = player.chute != null and player.chute.active and player.chute.opened
	if open and not _opened:
		_chute.stream = AudioGen.chute_open()
		_chute.play()
		_flutter.stream = AudioGen.chute_flutter()
		_flutter.play()
	elif _opened and not open:
		_flutter.stop()
	_opened = open

	var busy: bool = player.gun != null and player.gun.reloading
	if busy and not _reloading:
		_hands.stream = AudioGen.reload_gun(float(PlayerGun.RELOAD_S.get(player.weapon_id, 1.2)))
		_hands.play()
	elif _reloading and not busy:
		_hands.stop()
	_reloading = busy


## Fade a bed in or out; it is only synthesised the first time it is needed.
func _fade(p: AudioStreamPlayer, make: Callable, on: bool, db: float, delta: float) -> void:
	if on and not p.playing:
		p.stream = make.call()
		p.play()
	p.volume_db = move_toward(p.volume_db, db if on else -60.0, 30.0 * delta)
	if not on and p.playing and p.volume_db <= -59.0:
		p.stop()
