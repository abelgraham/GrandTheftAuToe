extends Node3D
## Extra voices for a flyable aircraft, added as its child: the plane's lumpy idle under the running
## engine, the stall warner and airframe buffet, hard knocks and the final break-up. Reads the
## aircraft's state only; its own motor and slipstream players are left alone.

var _idle: AudioStreamPlayer3D
var _horn: AudioStreamPlayer
var _buffet: AudioStreamPlayer
var _hit: AudioStreamPlayer3D
var _hp := 100.0


func _ready() -> void:
	var craft := get_parent() as Aircraft
	if craft.kind == "plane":
		_idle = _spatial(AudioGen.propeller_idle(), 160.0)
		_horn = _flat(AudioGen.stall_horn(), -14.0)
		_buffet = _flat(AudioGen.airframe_buffet(), -8.0)
	_hit = _spatial(null, 220.0)
	_hp = craft.hp


func _spatial(stream: AudioStream, dist: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = &"SFX"
	p.max_distance = dist
	p.unit_size = 14.0
	add_child(p)
	return p


func _flat(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = &"SFX"
	p.volume_db = db
	add_child(p)
	return p


func _process(_delta: float) -> void:
	var craft := get_parent() as Aircraft
	var rpm: float = craft._rpm
	if craft.hp < _hp:
		_hit.stream = AudioGen.aircraft_crash() if craft.wrecked else AudioGen.crash(_hp - craft.hp > 15.0)
		_hit.volume_db = 3.0 if craft.wrecked else -3.0
		_hit.play()
	_hp = craft.hp
	if _idle == null:
		return
	_switch(_idle, rpm > 0.01 and rpm < 0.75)
	_idle.pitch_scale = 0.75 + 0.7 * rpm
	_idle.volume_db = linear_to_db(clampf(rpm * 4.0, 0.001, 1.0) * clampf((0.75 - rpm) / 0.4, 0.001, 1.0)) - 9.0
	var flying := craft.pilot != null and not craft.wrecked and craft.airborne()
	_switch(_horn, flying and craft.speed < Aircraft.STALL + 2.5)
	_switch(_buffet, flying and craft.speed < Aircraft.STALL + 0.5)


static func _switch(p: Node, on: bool) -> void:
	if on != bool(p.get("playing")):
		p.call("play" if on else "stop")
