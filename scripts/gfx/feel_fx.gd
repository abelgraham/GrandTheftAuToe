class_name FeelFx
extends Node
## Game feel for Aaron: footsteps (snow / boards / pavement), landing thud, wind and room tone, door creaks,
## and the visual floor height under him. Added as a child of Player. Sounds are synthesised (AudioGen).

const STRIDE := 1.45          ## metres per footstep when walking
const INTERIOR_FLOOR := 0.13  ## Interiors.FLOOR_Y: drawn floor with no collider (the physics floor is y = 0)
const SHELL_FLOOR := 0.07     ## WalkInBuilding floor and threshold decals

var player: CharacterBody3D
var indoors := false
var surface := "snow"         ## "snow" | "road" | "wood" | "hard"
var _walked := 0.0
var _last := Vector3.INF
var _fall := 0.0
var _floor_t := 0.0
var _floor := 0.0
var _rooms: Node
var _shells: Array = []
var _scanned := false
var _feet: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _room: AudioStreamPlayer
var _tyres: AudioStreamPlayer
var _under := ""              # what the tyres are on
static var _roads: Array[Rect2] = []
static var _paved: Array[Rect2] = []
var _started := false


func _ready() -> void:
	player = get_parent() as CharacterBody3D
	_feet = _voice(-13.0)
	_fx = _voice(-8.0)
	_wind = _voice(-60.0)
	_room = _voice(-60.0)
	_tyres = _voice(-60.0)
	_wind.stream = AudioGen.wind()
	_room.stream = AudioGen.room_tone()
	add_child(preload("res://scripts/core/player_audio.gd").new())


func _voice(db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.volume_db = db
	add_child(a)
	return a


## A one-off sound on Aaron's own channel: "door", "car_door", "thud", "tick".
func play(kind: String, db := -8.0) -> void:
	var s: AudioStreamWAV = null
	match kind:
		"door": s = AudioGen.door()
		"car_door": s = AudioGen.car_door()
		"thud": s = AudioGen.thud()
		"tick": s = AudioGen.hit_tick()
	if s == null or not is_inside_tree():
		return
	_fx.stream = s
	_fx.volume_db = db
	_fx.pitch_scale = randf_range(0.94, 1.06)
	_fx.play()


func _scan() -> void:
	_scanned = true
	_shells = []
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		if n is Interiors:
			_rooms = n
		elif n is WalkInBuilding:
			_shells.append(n)


## Height of the drawn floor under `p`, and as a side effect the surface and indoor flags.
## The town is flat (physics floor at y = 0); pavements, bridge decks and room floors are thin visual slabs
## on top of it, so without this Aaron's boots sit below them.
func floor_height(p: Vector3) -> float:
	if not _scanned:
		_scan()
	for o: Dictionary in GameConfig.BUILDINGS.values():   # the separate shop rooms (their floor really is y = 0)
		var c: Vector3 = o["origin"]
		if absf(p.x - c.x) < 12.0 and absf(p.z - c.z) < 12.0:
			_set_place(true, "wood")
			return 0.02
	if is_instance_valid(_rooms):
		for s: Dictionary in (_rooms as Interiors).sites:
			var sp: Vector3 = s["pos"]
			if absf(sp.x - p.x) < 20.0 and absf(sp.z - p.z) < 20.0 and (_rooms as Interiors).inside(s, p):
				_set_place(true, "wood")
				return INTERIOR_FLOOR
	for b in _shells:
		if not is_instance_valid(b):
			continue
		var l: Vector3 = (b as Node3D).to_local(p)
		var sz: Vector2 = (b as WalkInBuilding).size
		if absf(l.x) < sz.x * 0.5 and absf(l.z) < sz.y * 0.5 + 0.2:
			_set_place(true, "wood")
			return SHELL_FLOOR
	for bz: float in TownLayout.BRIDGE_Z:
		if p.x > TownLayout.RIVER_X0 - 3.0 and p.x < TownLayout.RIVER_X1 + 3.0 and absf(p.z - bz) < TownLayout.BRIDGE_HALF_W:
			_set_place(false, "hard")
			return 0.11
	# original downtown blocks: pavement ring 8 cm, snow 11 cm (WorldBuilder._blocks)
	var xs := [-80.0, -30.0, 30.0, 80.0]
	var ws := [30.0, 50.0, 50.0, 30.0]
	var zs := [-80.0, -30.0, 30.0]
	var ds := [30.0, 50.0, 50.0]
	for i in xs.size():
		var dx := absf(p.x - float(xs[i]))
		if dx > float(ws[i]) * 0.5:
			continue
		for j in zs.size():
			var dz := absf(p.z - float(zs[j]))
			if dz > float(ds[j]) * 0.5:
				continue
			if dx < float(ws[i]) * 0.5 - 4.0 and dz < float(ds[j]) * 0.5 - 4.0:
				_set_place(false, "snow")
				return 0.11
			_set_place(false, "hard")
			return 0.08
	_set_place(false, ground_at(p))
	return 0.0


## Plowed road, cleared concrete or snow, from the same road lists the maps are drawn from.
static func ground_at(p: Vector3) -> String:
	if _roads.is_empty():
		_roads.assign(load("res://scripts/ui/hud_overlay.gd").road_rects())
		_roads.append_array(load("res://scripts/ui/full_map.gd").south_roads())
		_paved = [Rect2(296, -34, 76, 58), Rect2(312, 24, 12, 8), Rect2(110, 690, 330, 100), Rect2(225, 470, 16, 16)]   # aprons and the plaza
	var at := Vector2(p.x, p.z)
	for r in _roads:
		if r.has_point(at):
			return "road"
	for r in _paved:
		if r.has_point(at):
			return "hard"
	return "snow"


## The tyres of Aaron's ride: silent at rest, louder and higher with speed, a different noise per surface.
func _rolling(delta: float, v: Variant) -> void:
	var pace := 0.0
	if v != null:
		pace = clampf(absf(float(v.speed)) / 28.0, 0.0, 1.0)
		var now := ground_at((v as Node3D).global_position)
		if now != _under or not _tyres.playing:
			_under = now
			_tyres.stream = AudioGen.tyres(now)
			_tyres.play()
	if v == null and _tyres.playing and _tyres.volume_db <= -55.0:
		_tyres.stop()
		_under = ""
	var want := -60.0 if pace < 0.03 else lerpf(-30.0, -13.0, pace)
	_tyres.volume_db = move_toward(_tyres.volume_db, want, 90.0 * delta)
	_tyres.pitch_scale = 0.7 + pace * 0.7


func _set_place(inside: bool, kind: String) -> void:
	indoors = inside
	surface = kind


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var p := player.global_position
	var riding: bool = player.get("in_vehicle") != null
	var was := indoors
	_floor_t -= delta
	if _floor_t <= 0.0:
		_floor_t = 0.06
		_floor = floor_height(p)
		if was != indoors and _started and not riding:
			play("door", -12.0)
		_started = true
	_ambience(delta, riding)
	_rolling(delta, player.get("in_vehicle"))
	if riding or _last == Vector3.INF or _last.distance_to(p) > 2.0:
		_last = p
		_walked = 0.0
		_fall = 0.0
		_floor = floor_height(p)
		_lift_model(delta, riding, true)
		return
	_lift_model(delta, riding, false)
	var flat := Vector2(p.x - _last.x, p.z - _last.z).length()
	_last = p
	if not player.is_on_floor():
		_fall = minf(_fall, player.velocity.y)
		return
	if _fall < -7.0:
		play("thud", lerpf(-16.0, -4.0, clampf((-_fall - 7.0) / 8.0, 0.0, 1.0)))
		var rig: Variant = player.get("cam_rig")
		if rig != null:
			(rig as CameraRig).add_kick(0.0, clampf(-_fall * 0.004, 0.0, 0.06))
	_fall = 0.0
	_walked += flat
	var sprint := Vector2(player.velocity.x, player.velocity.z).length() > GameConfig.WALK_SPEED + 1.0
	if _walked >= STRIDE * (1.35 if sprint else 1.0):
		_walked = 0.0
		_feet.stream = AudioGen.step(surface, randi() % 3)
		_feet.volume_db = -11.0 if sprint else -16.0
		_feet.pitch_scale = randf_range(0.9, 1.1)
		_feet.play()


## Visual only: raise the model so the boots stand on the drawn floor. Never touches the body or a seated pose.
func _lift_model(delta: float, riding: bool, snap: bool) -> void:
	var model: Node3D = player.get("model")
	if model == null or riding or model.get_parent() != player or bool(player.get("seated")):
		return
	var want := maxf(0.0, _floor - player.global_position.y) if player.global_position.y < 0.2 else 0.0
	model.position.y = want if snap else move_toward(model.position.y, want, 1.2 * delta)


func _ambience(delta: float, riding: bool) -> void:
	if not _wind.playing:
		_wind.play()
	if not _room.playing:
		_room.play()
	var wind_db := -23.0
	if indoors:
		wind_db = -40.0
	elif riding:
		var v: Variant = player.get("in_vehicle")
		wind_db = lerpf(-34.0, -17.0, clampf(absf(float(v.speed)) / 30.0, 0.0, 1.0))
	_wind.volume_db = move_toward(_wind.volume_db, wind_db, 40.0 * delta)
	_room.volume_db = move_toward(_room.volume_db, -26.0 if indoors and not riding else -60.0, 50.0 * delta)
