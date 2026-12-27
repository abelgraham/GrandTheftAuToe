class_name Vehicle
extends CharacterBody3D
## Arcade vehicle controller.
##
## Tradeoff: a kinematic CharacterBody3D with a scalar speed + yaw rate instead of
## VehicleBody3D wheel physics. It cannot flip, jitter or tunnel, handles the same
## for player/AI, and is trivially tunable (GameConfig.CAR). It does not simulate
## suspension, drifting or realistic crashes - good enough for a sandbox prototype.

signal driver_changed(driver: Node)

@export var enterable := true
@export var owned := false      # true = taking it is not a crime
@export var traffic := false    # ambient AI car
@export var body_color := Color(0.12, 0.22, 0.45)
@export var display_name := "Sedan"
@export var style := "sedan"  # VehicleBuilder.STYLES: sedan, buick, cutlass, wagon

var params: Dictionary = GameConfig.CAR
## Per-style overrides on top of GameConfig.CAR. A style that is not listed keeps the legacy
## model unchanged. "slip_model" (player-driven only) swaps in the grip/slip integrator; AI-driven
## cars of every style use the kinematic model so they path exactly as before.
## Every other style: slip model with generous grip (close to the old on-rails feel), plus the visual
## suspension, anti-roll and curb smoothing.
const BASE_PHYSICS := {
	"slip_model": true, "suspension": true, "grip": 3.0, "rear_grip": 3.3, "downforce": 0.0,
	"handbrake_grip": 0.25, "traction_use": 0.7, "gears": [1.0], "pitch_gain": 0.003, "roll_gain": 0.0025, "mass": 1500.0,
}
const STYLE_PARAMS := {
	"gt": {
		"slip_model": true, "voice": "gt", "suspension": true,
		"max_speed": 58.0, "accel": 15.0, "brake": 58.0, "reverse_speed": 9.0, "drag": 1.6,
		"turn_rate": 2.25, "high_speed_turn": 0.3, "steer_attack": 5.5, "steer_release": 8.5, "steer_speed_slow": 0.5,
		"mass": 1350.0, "grip": 2.1, "rear_grip": 2.35, "downforce": 0.8, "handbrake_grip": 0.1,
		"traction_use": 1.4, "gears": [0.13, 0.26, 0.41, 0.57, 0.76, 1.0], "seat_y": 0.4,
		"pitch_gain": 0.0032, "roll_gain": 0.0026,
	},
	"muscle": {
		"slip_model": true, "voice": "muscle", "suspension": true,
		"max_speed": 46.0, "accel": 13.0, "brake": 46.0, "reverse_speed": 9.0, "drag": 1.8,
		"turn_rate": 2.2, "high_speed_turn": 0.34, "steer_attack": 5.5, "steer_release": 8.5, "steer_speed_slow": 0.55,
		"mass": 1800.0, "grip": 1.8, "rear_grip": 1.95, "downforce": 0.15, "handbrake_grip": 0.12,
		"traction_use": 1.3, "gears": [0.2, 0.4, 0.62, 1.0], "seat_y": 0.52,
		"pitch_gain": 0.0042, "roll_gain": 0.0034,
	},
	# the Blender-built fleet (GlbCars): everyday cars
	"metro": {"max_speed": 36.0, "accel": 9.5, "brake": 42.0, "turn_rate": 2.25, "high_speed_turn": 0.5, "mass": 1300.0, "grip": 3.2, "rear_grip": 3.5},
	"regent": {"max_speed": 40.0, "accel": 8.5, "brake": 36.0, "turn_rate": 1.85, "high_speed_turn": 0.42, "mass": 1950.0, "grip": 2.8, "rear_grip": 3.1, "roll_gain": 0.0034},
	"pico": {"max_speed": 30.0, "accel": 8.0, "brake": 40.0, "turn_rate": 2.55, "high_speed_turn": 0.55, "mass": 1000.0, "grip": 3.3, "rear_grip": 3.4},
	"taxi": {"max_speed": 34.0, "accel": 8.5, "brake": 40.0, "turn_rate": 2.1, "mass": 1650.0},
	# pickups
	"hauler": {"max_speed": 35.0, "accel": 9.0, "brake": 34.0, "turn_rate": 1.75, "high_speed_turn": 0.45, "mass": 2500.0, "grip": 2.6, "rear_grip": 2.5, "roll_gain": 0.0036},
	"rancher": {"max_speed": 29.0, "accel": 6.5, "brake": 28.0, "turn_rate": 1.8, "mass": 2100.0, "grip": 2.4, "rear_grip": 2.2, "roll_gain": 0.0038, "pitch_gain": 0.004},
	"dune": {"max_speed": 37.0, "accel": 10.5, "brake": 34.0, "turn_rate": 2.0, "mass": 2200.0, "grip": 2.3, "rear_grip": 2.3, "roll_gain": 0.0042, "pitch_gain": 0.0046},
	# supercars (low seats)
	"vespera": {"voice": "gt", "seat_y": 0.4, "max_speed": 62.0, "accel": 16.0, "brake": 60.0, "drag": 1.6, "turn_rate": 2.3, "high_speed_turn": 0.3, "mass": 1400.0, "grip": 2.3, "rear_grip": 2.5, "downforce": 0.9, "traction_use": 1.35, "gears": [0.13, 0.26, 0.41, 0.57, 0.76, 1.0]},
	"halcyon": {"voice": "gt", "seat_y": 0.4, "max_speed": 52.0, "accel": 13.5, "brake": 52.0, "turn_rate": 2.35, "high_speed_turn": 0.36, "mass": 1500.0, "grip": 2.4, "rear_grip": 2.55, "downforce": 0.4, "traction_use": 1.2, "gears": [0.17, 0.34, 0.54, 0.76, 1.0]},
	"apex": {"voice": "gt", "seat_y": 0.4, "max_speed": 68.0, "accel": 18.0, "brake": 66.0, "drag": 1.5, "turn_rate": 2.4, "high_speed_turn": 0.28, "mass": 1250.0, "grip": 2.5, "rear_grip": 2.6, "downforce": 1.3, "traction_use": 1.5, "gears": [0.12, 0.24, 0.38, 0.53, 0.7, 0.85, 1.0]},
	# vans and the SUV
	"summit": {"max_speed": 34.0, "accel": 8.5, "brake": 34.0, "turn_rate": 1.85, "mass": 2300.0, "grip": 2.7, "rear_grip": 2.9, "roll_gain": 0.0038},
	"nestor": {"max_speed": 31.0, "accel": 7.0, "brake": 34.0, "turn_rate": 1.9, "mass": 2000.0, "roll_gain": 0.0036},
	"courier": {"max_speed": 28.0, "accel": 6.0, "brake": 30.0, "turn_rate": 1.7, "high_speed_turn": 0.45, "mass": 2600.0, "grip": 2.6, "rear_grip": 2.7, "roll_gain": 0.004},
}
var driver: Node = null
var player_driven := false
var ai_active := false          # police AI etc.
var speed := 0.0                # signed forward speed (m/s)
var stolen := false
var occupant: Node3D = null    # visible seated driver of an ambient car (carjackable)
var jacked := false            # taken by force: the player's entry is a carjacking, not plain theft
const JACK_MAX_SPEED := 4.5    # you can only yank someone out of a nearly stopped car
var throttle := 0.0
var steer := 0.0
var handbrake := false
var home_transform := Transform3D.IDENTITY
var passenger_seat: Marker3D   # right side (US)
var driver_seat: Marker3D      # left side (US), facing -Z
var wheel: Node3D
var model: Node3D
var graph: RoadGraph = null

var _engine: AudioStreamPlayer3D
var _turbo: AudioStreamPlayer3D
var _squeal: AudioStreamPlayer3D
var _pops: AudioStreamPlayer3D
var _lat := 0.0                 # lateral (body-frame) velocity of the slip model, +right
var _shift_t := 0.0
var _pop_left := 0
var _pop_t := 0.0
var _prev_throttle := 0.0
var _boost := 0.0
var _slip_amt := 0.0
var drifting := false
var drift_score := 0.0           # seconds-metres of the current slide
var _skids: SkidFx
## Visual-only body motion (model node): pitch / roll springs and curb-bump smoothing.
var _pitch := 0.0
var _pitch_v := 0.0
var _roll := 0.0
var _roll_v := 0.0
var _vis_y := 0.0
var _last_y := 0.0
var _prev_speed := 0.0
var _yaw_rate := 0.0
var _wheels: Array = []
var _steer_pivots: Array = []
var _lamps := {}
var _lamp_state := {}
var lamps_forced := false       # headlights on regardless of driver (dusk shots, night)
var _gear := 0
var _rev := 0.76
var _load_level := 0.0
const SHIFT_POINTS := [0.24, 0.46, 0.72, 1.0]
var _vy := 0.0
# AI state
var _path := PackedVector3Array()
var _path_i := 0
var _stuck_t := 0.0
var _reverse_t := 0.0
var _stuck_count := 0
var _blocked_t := 0.0


const PED_HIT_MIN_SPEED := 2.5
signal pedestrian_hit


func _ready() -> void:
	collision_layer = 4  # layer 3: vehicles
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.4
	params = GameConfig.CAR.merged(BASE_PHYSICS, true)
	if STYLE_PARAMS.has(style):
		params = params.merged(STYLE_PARAMS[style], true)
	if display_name == "Sedan" and GlbCars.has(style):
		display_name = GlbCars.INFO[style][0]
	add_to_group("vehicles")
	_build()
	set_radio_display(RadioPlayer.display_text)
	home_transform = global_transform


func _build() -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.95, 1.2, 4.7)
	cs.shape = shape
	cs.position = Vector3(0, 0.62, 0)
	add_child(cs)
	model = _make_model()
	add_child(model)
	driver_seat = Marker3D.new()
	var seat_y: float = float(params.get("seat_y", 0.52))
	driver_seat.position = Vector3(-0.45, seat_y, 0.25)
	driver_seat.name = "DriverSeat"
	add_child(driver_seat)
	wheel = model.find_child("SteeringWheel", true, false) as Node3D
	passenger_seat = Marker3D.new()
	passenger_seat.position = Vector3(0.45, seat_y - 0.02, 0.2)
	passenger_seat.name = "PassengerSeat"
	add_child(passenger_seat)
	_engine = AudioStreamPlayer3D.new()
	var voice: String = params.get("voice", "")
	_engine.stream = AudioGen.engine_gt() if voice != "" else AudioGen.engine()
	_engine.volume_db = -14.0
	_engine.max_distance = 60.0
	_engine.unit_size = 8.0
	add_child(_engine)
	_wheels = model.find_children("Wheel*", "Node3D", true, false)
	_steer_pivots = model.find_children("SteerPivot*", "Node3D", true, false)
	_collect_lamps()
	StaticMerge.trim_vehicle(model)
	model.set_meta("proxy_key", "%s|%s|%s|%s" % [get_script().resource_path, style, body_color.to_html(), get("kind")])
	StaticMerge.proxy_vehicle(model, str(model.get_meta("proxy_key")))   # CrashFx.reset rebuilds it
	var readout := model.find_child("RadioLabel", true, false) as Label3D
	if readout != null:
		readout.visibility_range_end = 12.0
	if voice != "":
		_turbo = _voice_player(AudioGen.whoosh(), -60.0, 40.0)
		_squeal = _voice_player(AudioGen.squeal(), -60.0, 45.0)
		_pops = _voice_player(AudioGen.pop(), -9.0, 70.0)


func _voice_player(stream: AudioStream, db: float, dist: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = stream
	a.volume_db = db
	a.max_distance = dist
	a.unit_size = 8.0
	add_child(a)
	return a


## Lamp meshes built by SupercarKit (HeadLamp / TailLamp / ReverseLamp / IndicatorLamp) own their
## material per car, so their emission can be switched here. Other styles have none: no change.
func _collect_lamps() -> void:
	for kind in ["HeadLamp", "TailLamp", "ReverseLamp", "IndicatorLamp"]:
		var mats: Array = []
		for n in model.find_children(kind + "*", "MeshInstance3D", true, false):
			var mat := (n as MeshInstance3D).material_override as StandardMaterial3D
			if mat != null and not mats.has(mat):
				mats.append(mat)
		if not mats.is_empty():
			_lamps[kind] = mats


func _set_lamp(kind: String, energy: float) -> void:
	if not _lamps.has(kind) or is_equal_approx(float(_lamp_state.get(kind, -1.0)), energy):
		return
	_lamp_state[kind] = energy
	for mat in _lamps[kind]:
		(mat as StandardMaterial3D).emission_energy_multiplier = energy


func _update_lamps() -> void:
	if _lamps.is_empty():
		return
	var lit := lamps_forced or driver != null or traffic or ai_active
	var braking := (throttle * speed < -0.01 and absf(speed) > 0.4) or (handbrake and absf(speed) > 0.4)
	_set_lamp("HeadLamp", 4.0 if lit else 0.12)
	_set_lamp("TailLamp", 3.6 if braking else (1.3 if lit else 0.5))
	_set_lamp("ReverseLamp", 3.0 if (speed < -0.3 and throttle < -0.01) else 0.05)
	var blink := absf(steer) > 0.6 and absf(speed) < 12.0 and int(Time.get_ticks_msec() / 400) % 2 == 0
	_set_lamp("IndicatorLamp", 3.0 if blink else 0.15)


func _make_model() -> Node3D:
	return VehicleBuilder.build(style, body_color)


## Dashboard radio readout (frequency or OFF), driven by RadioPlayer.
func set_radio_display(text: String) -> void:
	var l := model.find_child("RadioLabel", true, false) as Label3D if model else null
	if l:
		l.text = text


## Gives an ambient car a visible driver so it can be carjacked.
func seat_occupant(skin_seed: int) -> void:
	if occupant != null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = skin_seed
	occupant = CharacterBuilder.build_person(Color.from_hsv(rng.randf(), 0.5, 0.7), Color(0.2, 0.2, 0.28), Color(0, 0, 0, 0) if rng.randf() < 0.5 else Color.from_hsv(rng.randf(), 0.6, 0.5))
	occupant.name = "Occupant"
	occupant.scale = Vector3.ONE * 0.76
	occupant.position = Vector3(0, -0.94 * 0.76, 0)
	driver_seat.add_child(occupant)
	CharacterBuilder.seat_pose(occupant)


func can_be_jacked() -> bool:
	return occupant != null and driver == null and absf(speed) <= JACK_MAX_SPEED


## Removes the occupant, who is handed back for the caller to put on the pavement. The car stops
## being ambient traffic (so the AI stops steering it) and becomes the thief's. Safe to call twice.
func eject_occupant() -> Node3D:
	var o := occupant
	if o == null:
		return null
	occupant = null
	jacked = true
	traffic = false
	enterable = true
	owned = false
	stolen = true
	throttle = 0.0
	steer = 0.0
	o.get_parent().remove_child(o)
	return o


func set_driver(d: Node, is_player: bool) -> void:
	driver = d
	player_driven = is_player and d != null
	if d == null:
		throttle = 0.0
		steer = 0.0
	driver_changed.emit(d)


var _quiet := 0                 # ticks a parked car has sat perfectly still
var _quiet_at := Vector3.INF


func _physics_process(delta: float) -> void:
	# a parked car that has settled needs no physics until somebody drives it or moves it
	if driver == null and not traffic and not ai_active and absf(speed) < 0.01 and global_position.distance_squared_to(_quiet_at) < 0.000001:
		_quiet += 1
		if _quiet > 45:
			return
	else:
		_quiet = 0
		_quiet_at = global_position
	if player_driven:
		throttle = Input.get_axis("move_back", "move_forward")
		var steer_in := Input.get_axis("move_left", "move_right")
		var key := "steer_attack" if absf(steer_in) > absf(steer) else "steer_release"
		var rate := float(params[key])
		if params.has("steer_speed_slow"):
			# slower, smoother steering at speed: keyboard taps and mouse/axis input are filtered alike
			rate *= lerpf(1.0, float(params["steer_speed_slow"]), clampf(absf(speed) / float(params["max_speed"]), 0.0, 1.0))
		steer = move_toward(steer, steer_in, rate * delta)
		handbrake = Input.is_action_pressed("jump")
	elif traffic or ai_active or driver != null:
		_ai_control(delta)
	else:
		throttle = 0.0
		steer = 0.0
		handbrake = false
	var crash_pre_speed := speed
	var yaw_before := rotation.y
	var y_before := global_position.y
	if params.get("slip_model", false) and player_driven:
		_integrate_slip(delta)
	else:
		_lat = 0.0
		_integrate(delta)
	_yaw_rate = wrapf(rotation.y - yaw_before, -PI, PI) / maxf(delta, 0.0001)
	_crash_hook(crash_pre_speed)
	_bump_others(crash_pre_speed)
	_coast_shove(delta)
	_check_ped_hits()
	if wheel:
		wheel.rotation.z = lerpf(wheel.rotation.z, -steer * 1.4, clampf(14.0 * delta, 0.0, 1.0))
	_update_visuals(delta, global_position.y - y_before)
	_update_lamps()
	if _engine != null and params.get("voice", "") != "":
		_update_audio_super(delta)
	else:
		_update_audio(delta)


# ----------------------------------------------------------------- car to car
const PUSH_SHARE := 0.65        # of the closing speed handed to the car that was hit
var _shove := Vector3.ZERO      # momentum from being hit, on top of its own driving
var _spin := 0.0                # and the turn that an off-centre hit gives it


func shoved() -> bool:
	return _shove != Vector3.ZERO or _spin != 0.0


## Hit by something at world point `at`: slide that way, turning if the blow was off centre.
func shove(push: Vector3, at: Vector3) -> void:
	push.y = 0.0
	_shove = (_shove + push).limit_length(30.0)
	var arm := at - global_position
	arm.y = 0.0
	_spin = clampf(_spin + arm.cross(push).y * 0.06, -3.5, 3.5)
	_quiet = 0
	set_physics_process(true)   # a sleeping or lane-driven car takes over its own movement


func _bump_others(pre_speed: float) -> void:
	if absf(pre_speed) < 2.0:
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		if n.y >= 0.7:
			continue
		var hit := c.get_collider() as Node3D
		if hit != null and hit.has_meta("scenery_visual"):   # a parked prop car: make it real, then push it
			var keeper := get_tree().get_first_node_in_group("scenery_keeper")
			if keeper != null:
				hit = keeper.wake(hit.get_meta("scenery_visual"))
		var other := hit as Vehicle
		if other == null or other == self:
			continue
		var closing := (-global_basis.z * pre_speed - other.velocity - other._shove).dot(-n)
		if closing < 1.0:
			continue
		other.shove(-n * closing * PUSH_SHARE, c.get_position())
		speed = pre_speed * (1.0 - PUSH_SHARE)   # carry on into the space it leaves


func _coast_shove(delta: float) -> void:
	if not shoved():
		return
	var hit := move_and_collide(_shove * delta)
	if hit != null and hit.get_normal().y < 0.7:
		var other := hit.get_collider() as Vehicle
		if other != null:
			other.shove(_shove * PUSH_SHARE, hit.get_position())
			_shove *= 1.0 - PUSH_SHARE
		else:
			_shove = _shove.slide(hit.get_normal()) * 0.6
	rotation.y += _spin * delta
	_shove = _shove.move_toward(Vector3.ZERO, 9.0 * delta)   # locked wheels on packed snow
	_spin = move_toward(_spin, 0.0, 3.0 * delta)
	if _shove.length_squared() < 0.04:
		_shove = Vector3.ZERO
	if absf(_spin) < 0.05:
		_spin = 0.0


## Crash detail (dents, glass, sparks, debris): see CrashFx. Damage 0..1 persists in meta "crash_damage".
func _crash_hook(pre_speed: float) -> void:
	CrashFx.on_step(self, pre_speed)
	CrashFx.tick(self, get_physics_process_delta_time())


func _integrate(delta: float) -> void:
	var p := params
	var max_speed: float = p["max_speed"]
	if throttle > 0.01:
		if speed < -0.5:
			speed += float(p["brake"]) * delta
		else:
			speed += float(p["accel"]) * throttle * (1.0 - pow(clampf(speed / max_speed, 0.0, 1.0), 2.0)) * delta
	elif throttle < -0.01:
		if speed > 0.5:
			speed -= float(p["brake"]) * delta
		else:
			speed = maxf(speed + float(p["reverse_accel"]) * throttle * delta, -float(p["reverse_speed"]))
	else:
		speed = move_toward(speed, 0.0, float(p["drag"]) * delta)
	if handbrake:
		speed = move_toward(speed, 0.0, float(p["brake"]) * 1.2 * delta)
	speed = clampf(speed, -float(p["reverse_speed"]), max_speed)
	var steer_scale := clampf(absf(speed) / 3.0, 0.0, 1.0) * lerpf(1.0, float(p["high_speed_turn"]), clampf(absf(speed) / max_speed, 0.0, 1.0))
	rotation.y -= steer * float(p["turn_rate"]) * steer_scale * signf(speed) * delta
	var fwd := -global_transform.basis.z
	velocity = fwd * speed
	if is_on_floor():
		_vy = 0.0
	else:
		_vy -= GameConfig.GRAVITY * delta
	velocity.y = _vy
	move_and_slide()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	speed = flat.dot(fwd) if flat.length() > 0.01 else 0.0
	if get_slide_collision_count() > 0 and absf(speed) > 1.0:
		speed *= 0.985


## Grip / slip integrator for player-driven cars with "slip_model". Forward speed `speed` and body-frame
## lateral speed `_lat`. Front grip is the steering limit (understeer: yaw saturates smoothly);
## rear grip is what is left after the drive force takes its share (friction circle), so full throttle
## in a corner steps the tail out; the handbrake collapses rear grip for a slide. Lift or counter-steer
## and the rear regains grip, shrinking the slip. Downforce raises both grips with speed squared.
func _integrate_slip(delta: float) -> void:
	var p := params
	var max_speed: float = p["max_speed"]
	var pace := clampf(absf(speed) / max_speed, 0.0, 1.0)
	var a_long := 0.0
	if throttle > 0.01:
		if speed < -0.5:
			speed += float(p["brake"]) * delta
		else:
			a_long = float(p["accel"]) * throttle * _gear_torque(pace) * (1.0 - pow(pace, 3.0))
			speed += a_long * delta
	elif throttle < -0.01:
		if speed > 0.5:
			speed -= float(p["brake"]) * delta
		else:
			speed = maxf(speed + float(p["reverse_accel"]) * throttle * delta, -float(p["reverse_speed"]))
	else:
		speed = move_toward(speed, 0.0, (float(p["drag"]) + 1.2 * pace * pace) * delta)
	if handbrake:
		# a handbrake flick at speed keeps its momentum; only a straight-line pull really stops the car
		speed = move_toward(speed, 0.0, float(p["brake"]) * (0.08 if absf(steer) > 0.2 else 0.3) * delta)
	speed = clampf(speed, -float(p["reverse_speed"]), max_speed)
	# steering lock shrinks with speed
	var steer_scale := clampf(absf(speed) / 3.0, 0.0, 1.0) * lerpf(1.0, float(p["high_speed_turn"]), pow(pace, 0.8))
	var yaw_cmd := steer * float(p["turn_rate"]) * steer_scale * signf(speed)
	var df := 1.0 + float(p["downforce"]) * pace * pace
	var g_front := float(p["grip"]) * 9.81 * df
	var req := absf(yaw_cmd) * absf(speed)
	var ratio := req / maxf(g_front, 0.1)
	var yaw := yaw_cmd
	if ratio > 0.01:
		yaw = yaw_cmd / pow(1.0 + pow(ratio, 4.0), 0.25)   # soft saturation: progressive understeer
	if handbrake or drifting:
		yaw = yaw_cmd * (1.35 if handbrake else 1.15)   # the tail is loose: the nose answers more
	if ratio > 1.0 and not (handbrake or drifting):
		speed = move_toward(speed, 0.0, (ratio - 1.0) * 6.0 * delta)   # scrubbing speed off in a push
	var dpsi := -yaw * delta
	rotation.y += dpsi
	# the body turns under a world-fixed velocity: slip appears
	_lat += dpsi * speed
	speed -= dpsi * _lat
	# rear tyres pull the slip back, limited by what grip the drive force and handbrake leave
	var g_rear := float(p["rear_grip"]) * 9.81 * df
	var drive := a_long * float(p["traction_use"])
	g_rear = sqrt(maxf(g_rear * g_rear - drive * drive, 0.0))
	if handbrake:
		g_rear = minf(g_rear, float(p["rear_grip"]) * 9.81 * float(p["handbrake_grip"]))
	var slip_ang := atan2(absf(_lat), absf(speed) + 1.0)
	# drift: break traction with the handbrake (or power), then hold it on the throttle and steer it
	if not drifting and speed > 9.0 and slip_ang > 0.22 and (handbrake or throttle > 0.6):
		drifting = true
		drift_score = 0.0
	elif drifting and (speed < 6.0 or slip_ang < 0.1 or (throttle < 0.2 and not handbrake)):
		drifting = false
	if drifting:
		drift_score += absf(_lat) * delta
		g_rear *= 0.42 if throttle > 0.5 else 0.75
	var peak := 1.0 - 0.3 * clampf((slip_ang - 0.17) / 0.33, 0.0, 1.0)   # grip falls past ~10 degrees
	var pull := minf(14.0 * absf(_lat), g_rear * peak) * delta
	var lat_before := _lat
	_lat = move_toward(_lat, 0.0, pull)
	speed = move_toward(speed, 0.0, absf(lat_before - _lat) * (0.08 if drifting else 0.35))
	if drifting and throttle > 0.5:
		speed = minf(speed + float(p["accel"]) * 0.32 * delta, max_speed)
	# never past ~55 degrees: a slide stays catchable instead of becoming a spin
	var lat_max := maxf(absf(speed) * 1.4, 2.0)
	if absf(_lat) > lat_max:
		_lat = signf(_lat) * lat_max
	_slip_amt = clampf((absf(_lat) - 1.2) / 5.0, 0.0, 1.0)
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	velocity = fwd * speed + right * _lat
	if is_on_floor():
		_vy = 0.0
	else:
		_vy -= GameConfig.GRAVITY * delta
	velocity.y = _vy
	move_and_slide()
	if is_on_floor() and (drifting or _slip_amt > 0.3 or (handbrake and absf(speed) > 6.0)):
		if _skids == null:
			_skids = SkidFx.new()
			add_child(_skids)
		_skids.mark(self)
	elif _skids != null:
		_skids.lift()
	rotation.x = 0.0   # anti-roll: the body node never tips, only the visual model leans
	rotation.z = 0.0
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	fwd = -global_transform.basis.z
	right = global_transform.basis.x
	speed = flat.dot(fwd) if flat.length() > 0.01 else 0.0
	_lat = flat.dot(right) if flat.length() > 0.01 else 0.0
	# only real impacts (walls, other cars) cost speed: the ground is a "collision" every tick
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y < 0.7 and absf(speed) > 1.0:
			speed *= 0.985
			_lat *= 0.9


## Engine force by gear: full pull at the bottom of each gear fading toward the shift point, and a
## brief dip while the box changes.
func _gear_torque(pace: float) -> float:
	var gears: Array = params.get("gears", [1.0])
	if gears.size() <= 1:
		return 1.0
	var g := 0
	while g < gears.size() - 1 and pace > float(gears[g]):
		g += 1
	var lo: float = 0.0 if g == 0 else float(gears[g - 1])
	var t := clampf((pace - lo) / maxf(float(gears[g]) - lo, 0.01), 0.0, 1.0)
	var torque := lerpf(1.0, 0.58, t) if g > 0 else lerpf(0.9, 0.62, t)
	return torque * (0.55 if _shift_t > 0.0 else 1.0)


## Wheels spin and steer, the body leans on springs and curb bumps are smoothed. All visual:
## the model node moves, the collision body never does.
func _update_visuals(delta: float, dy: float) -> void:
	var spin := speed * delta / 0.34
	for w in _wheels:
		var wn := w as Node3D
		if not (handbrake and str(wn.get_parent().name).begins_with("RearPivot")):
			wn.rotation.x = fposmod(wn.rotation.x - spin, TAU)
	if not _steer_pivots.is_empty():
		var lock := 0.5 * lerpf(1.0, 0.45, clampf(absf(speed) / float(params["max_speed"]), 0.0, 1.0))
		for sp in _steer_pivots:
			(sp as Node3D).rotation.y = lerpf((sp as Node3D).rotation.y, -steer * lock, clampf(18.0 * delta, 0.0, 1.0))
	if not params.get("suspension", false) or model == null:
		return
	var a_long := (speed - _prev_speed) / maxf(delta, 0.0001)
	_prev_speed = speed
	var a_lat := -_yaw_rate * speed
	var pt := clampf(a_long * float(params["pitch_gain"]), -0.06, 0.06)
	var rt := clampf(a_lat * float(params["roll_gain"]), -0.07, 0.07)
	# damped springs (w = 13 rad/s, a little under critical damping)
	var w := 13.0
	_pitch_v += (-w * w * (_pitch - pt) - 2.0 * 0.55 * w * _pitch_v) * delta
	_pitch += _pitch_v * delta
	_roll_v += (-w * w * (_roll - rt) - 2.0 * 0.55 * w * _roll_v) * delta
	_roll += _roll_v * delta
	# curb / kerb smoothing: a sudden step in height is absorbed by the model, then eased out
	if absf(dy) > 0.015 and absf(dy) < 0.5 and is_on_floor():
		_vis_y = clampf(_vis_y - dy, -0.2, 0.2)
	_vis_y = lerpf(_vis_y, 0.0, clampf(10.0 * delta, 0.0, 1.0))
	model.rotation.x = _pitch
	model.rotation.z = _roll
	model.position.y = _vis_y


## Cars are not blocked by pedestrians (they are knocked aside), so detect hits geometrically.
## Each ped has a hit cooldown and each player collision is one incident, so a single
## impact can never stack penalties.
func _check_ped_hits() -> void:
	if absf(speed) < PED_HIT_MIN_SPEED or not is_inside_tree():
		return
	var hit_any := false
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Node3D  # duck-typed: PedNPC pulls in autoloads
		if ped == null or ped.call("is_incapacitated"):
			continue
		var l := to_local(ped.global_position)
		if absf(l.x) > 1.25 or absf(l.z) > 2.6 or absf(l.y) > 1.6:
			continue
		if signf(-l.z) != signf(speed) and absf(l.z) > 1.4:
			continue  # only the end of the car that is moving
		var dir := (-global_transform.basis.z) * signf(speed) + global_transform.basis.x * clampf(l.x, -1.0, 1.0) * 0.6
		ped.set_meta("hit_vel", -global_transform.basis.z * speed)  # momentum for the ped reaction
		if ped.call("take_hit", absf(speed) * 6.0 * float(params.get("mass", 1400.0)) / 1400.0, "vehicle", dir):
			hit_any = true
			if player_driven:
				get_node("/root/Wanted").report_incident("vehicle:%d" % get_instance_id(), "hit_and_run", ped.global_position)
	if hit_any:
		speed *= 0.8
		pedestrian_hit.emit()


func _update_audio(delta: float) -> void:
	var active := driver != null or traffic or ai_active
	if not active:
		if _engine.playing:
			_engine.stop()
		_gear = 0
		_rev = 0.76
		_load_level = 0.0
		return
	if not _engine.playing:
		_engine.play(float(get_instance_id() % 400) * 0.01)
	var pace := clampf(absf(speed) / float(params["max_speed"]), 0.0, 1.0)
	# Separate up/down thresholds prevent hunting around a shift point.
	if speed < 0.0:
		_gear = 0
	elif _gear < 3 and pace > SHIFT_POINTS[_gear]:
		_gear += 1
	elif _gear > 0 and pace < SHIFT_POINTS[_gear - 1] - 0.065:
		_gear -= 1
	var effort := absf(throttle) if throttle * speed >= 0.0 else 0.0
	_load_level = lerpf(_load_level, effort, 1.0 - exp(-7.0 * delta))
	var ratio := clampf(pace / float(SHIFT_POINTS[_gear]), 0.0, 1.0)
	var target := 0.76 + 1.85 * ratio + 0.46 * _load_level
	_rev = lerpf(_rev, target, 1.0 - exp(-9.0 * delta))
	_engine.pitch_scale = _rev * (0.96 + float(get_instance_id() % 9) * 0.01)
	_engine.volume_db = (-19.0 if player_driven else -26.0) + 7.0 * _load_level + 3.0 * pace


## Supercar voice. RPM comes from road speed through the gearbox (short dip at each shift), jumps
## when you blip the throttle at a standstill, and rev-limits at the top of the last gear. The
## fundamental runs ~0.7x..3x of a 110 Hz base, so a high-revving scream at the top. A turbo/intake
## whoosh follows boost (throttle x rpm); lifting off at high rpm fires a few exhaust pops; tyres
## squeal from lateral slip, wheelspin, handbrake and hard braking.
func _update_audio_super(delta: float) -> void:
	var active := driver != null or traffic or ai_active
	if not active:
		for a in [_engine, _turbo, _squeal]:
			if a != null and a.playing:
				a.stop()
		_gear = 0
		_rev = 0.0
		_boost = 0.0
		return
	for a in [_engine, _turbo, _squeal]:
		if a != null and not a.playing:
			a.play(float(get_instance_id() % 400) * 0.01)
	var gears: Array = params["gears"]
	var pace := clampf(absf(speed) / float(params["max_speed"]), 0.0, 1.0)
	var g := 0
	while g < gears.size() - 1 and pace > float(gears[g]):
		g += 1
	if g != _gear and speed > 0.0:
		if g > _gear:
			_shift_t = 0.2
		_gear = g
	_shift_t = maxf(_shift_t - delta, 0.0)
	var lo: float = 0.0 if g == 0 else float(gears[g - 1])
	var in_gear := clampf((pace - lo) / maxf(float(gears[g]) - lo, 0.01), 0.0, 1.0)
	var rpm_road := 0.3 + 0.7 * in_gear if pace > 0.02 else 0.0
	var effort := clampf(throttle, 0.0, 1.0) if speed > -0.5 else 0.0
	var target := maxf(rpm_road, 0.2 + 0.6 * effort * (1.0 if pace < 0.06 else 0.0))
	target = maxf(target, 0.2)
	if _shift_t > 0.0:
		target -= 0.2
	var rate := 12.0 if target > _rev else 5.0
	_rev = lerpf(_rev, target, 1.0 - exp(-rate * delta))
	_load_level = lerpf(_load_level, effort, 1.0 - exp(-8.0 * delta))
	var limiter := 1.0 - (0.02 if (_rev > 0.97 and effort > 0.5 and int(Time.get_ticks_msec() / 60) % 2 == 0) else 0.0)
	_engine.pitch_scale = lerpf(0.7, 3.0, _rev) * limiter * (0.98 + float(get_instance_id() % 5) * 0.01)
	_engine.volume_db = (-17.0 if player_driven else -25.0) + 7.0 * _load_level + 4.0 * _rev - (3.0 if _shift_t > 0.0 else 0.0)
	# turbo / intake whoosh follows boost, blows off when the throttle is lifted
	var boost_t := effort * clampf((_rev - 0.3) / 0.7, 0.0, 1.0)
	_boost = lerpf(_boost, boost_t, 1.0 - exp(-(3.0 if boost_t > _boost else 7.0) * delta))
	_turbo.pitch_scale = 0.7 + 1.5 * _boost
	_turbo.volume_db = lerpf(-60.0, -15.0 if player_driven else -22.0, _boost)
	# exhaust pops: lift off at speed and rpm
	if _prev_throttle > 0.5 and throttle < 0.1 and _rev > 0.5 and _pop_left == 0 and speed > 8.0:
		_pop_left = 2 + int(get_instance_id() % 3)
		_pop_t = 0.04
	_prev_throttle = throttle
	if _pop_left > 0:
		_pop_t -= delta
		if _pop_t <= 0.0:
			_pop_left -= 1
			_pop_t = 0.05 + float((get_instance_id() + _pop_left * 7) % 9) * 0.02
			_pops.pitch_scale = 0.8 + float((_pop_left * 5 + get_instance_id()) % 6) * 0.1
			_pops.play()
	# tyre squeal
	var sq := _slip_amt
	if throttle > 0.9 and absf(speed) < 6.0 and player_driven:
		sq = maxf(sq, 0.45)
	if handbrake and absf(speed) > 5.0:
		sq = maxf(sq, 0.7)
	if throttle * speed < -0.01 and absf(speed) > 14.0:
		sq = maxf(sq, 0.4)
	_squeal.pitch_scale = 0.9 + 0.3 * sq
	_squeal.volume_db = lerpf(-60.0, -9.0, sq) if sq > 0.05 else -60.0


## Finds a collision-free spot beside the car for a character to step out.
## `side` -1 = left door (driver, the default), +1 = right door (passenger).
func find_exit_point(radius := 0.4, side := -1.0) -> Vector3:
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var b := global_transform.basis
	var offsets: Array[Vector3] = [
		b.x * side * 2.2, b.x * side * 2.2 + b.z * 1.8, b.x * side * 2.2 - b.z * 1.8,
		b.x * side * 3.4, -b.x * side * 2.2, -b.x * side * 2.2 + b.z * 1.8,
		b.z * 3.6, -b.z * 3.6, -b.x * side * 3.4,
	]
	for off in offsets:
		var p := global_position + off + Vector3(0, 0.9, 0)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis.IDENTITY, p)
		q.collision_mask = 1 | 4
		q.exclude = [get_rid()]
		if space.intersect_shape(q, 1).is_empty():
			# make sure there is ground below
			var ray := PhysicsRayQueryParameters3D.create(p, p + Vector3(0, -3, 0), 1)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				return (hit["position"] as Vector3) + Vector3(0, 0.1, 0)
	return global_position + Vector3(0, 3.0, 0)  # last resort: drop in from above


func reset_to_road() -> void:
	CrashFx.reset(self)
	if graph == null:
		global_transform = home_transform
		reset_physics_interpolation()
		speed = 0.0
		return
	var id := graph.nearest(global_position)
	var p := graph.node_pos(id)
	var nb := graph.neighbor_toward_center(id)
	var dir := (nb - p)
	dir.y = 0
	global_position = p + Vector3(0, 0.1, 0)
	rotation = Vector3(0, atan2(-dir.x, -dir.z), 0)
	reset_physics_interpolation()
	speed = 0.0
	_path = PackedVector3Array()


func reset_home() -> void:
	CrashFx.reset(self)
	global_transform = home_transform
	reset_physics_interpolation()
	speed = 0.0
	velocity = Vector3.ZERO


# ----------------------------------------------------------------- AI helpers
func _ai_control(delta: float) -> void:
	if traffic:
		_traffic_ai(delta)
	else:
		throttle = 0.0
		steer = 0.0


## Drive toward `target`. Returns true when within `arrive` meters.
func ai_drive_to(target: Vector3, max_spd: float, delta: float, arrive := 4.0) -> bool:
	var to := target - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < arrive:
		throttle = 0.0
		steer = 0.0
		speed = move_toward(speed, 0.0, 20.0 * delta)
		return true
	if _reverse_t > 0.0:
		_reverse_t -= delta
		throttle = -1.0
		steer = -_stuck_dir()
		return false
	var local := global_transform.basis.inverse() * to
	var ang := atan2(local.x, -local.z)
	steer = clampf(ang * 1.6, -1.0, 1.0)
	var want := max_spd * clampf(1.15 - absf(ang) / 1.4, 0.3, 1.0)
	want = minf(want, maxf(dist * 0.9, 6.0))
	if speed < want:
		throttle = 1.0
	elif speed > want + 3.0:
		throttle = -1.0 if speed > 0.0 else 0.0
	else:
		throttle = 0.2
	# stuck recovery: pressing the gas but not moving
	if throttle > 0.3 and absf(speed) < 0.8:
		_stuck_t += delta
		if _stuck_t > 1.4:
			_stuck_t = 0.0
			_reverse_t = 1.2
			_stuck_count += 1
			if _stuck_count >= 3:
				_stuck_count = 0
				reset_to_road()
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)
		if absf(speed) > 3.0:
			_stuck_count = 0
	return false


func _stuck_dir() -> float:
	return 1.0 if _stuck_count % 2 == 0 else -1.0


func ai_follow_path(delta: float, max_spd: float, arrive := 4.0, mid_arrive := 7.0) -> bool:
	if _path.is_empty() or _path_i >= _path.size():
		return true
	var wp := _path[_path_i]
	var last := _path_i == _path.size() - 1
	var reach := arrive if last else mid_arrive
	if not last:
		# a sharp corner (junction on the road graph) is driven to its centre. Cutting it at the
		# usual mid-path radius clips whatever stands on the inside of the corner (kerbside props)
		var d_in := wp - global_position
		var d_out := _path[_path_i + 1] - wp
		d_in.y = 0.0
		d_out.y = 0.0
		if d_in.length() > 0.1 and d_out.length() > 0.1 and d_in.normalized().dot(d_out.normalized()) < 0.7:
			reach = minf(reach, 3.5)
	if ai_drive_to(wp, max_spd, delta, reach):
		_path_i += 1
		return _path_i >= _path.size()
	return false


func set_path(p: PackedVector3Array) -> void:
	_path = p
	_path_i = 0
	# skip a first waypoint that is behind us and close
	if _path.size() > 1:
		var local := global_transform.basis.inverse() * (_path[0] - global_position)
		if local.z > 0.0 and local.length() < 25.0:
			_path_i = 1


func path_done() -> bool:
	return _path.is_empty() or _path_i >= _path.size()


func _traffic_ai(delta: float) -> void:
	if graph == null:
		return
	if path_done():
		var dest := graph.node_pos(graph.random_node())
		set_path(RoadGraph.lane_path(graph.find_path(global_position, dest)))
		if _path.size() < 2:
			throttle = 0.0
			return
	if TrafficLights.current != null and TrafficLights.current.must_stop(global_position, -global_transform.basis.z, speed):
		_blocked_t = 0.0   # waiting at a light is not being stuck
		throttle = -1.0 if speed > 0.5 else 0.0
		steer = 0.0
		return
	# brake for obstacles ahead
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.8, 0) - global_transform.basis.z * 2.6
	var q := PhysicsRayQueryParameters3D.create(from, from - global_transform.basis.z * 12.0, 2 | 4)
	q.exclude = [get_rid()]
	var blocked := not space.intersect_ray(q).is_empty()
	if blocked:
		_blocked_t += delta
		throttle = -1.0 if speed > 0.5 else 0.0
		steer = 0.0
		if _blocked_t > 7.0:
			_blocked_t = 0.0
			_reverse_t = 1.5
			_path = PackedVector3Array()
		return
	_blocked_t = 0.0
	ai_follow_path(delta, GameConfig.TRAFFIC_SPEED, 3.0, 4.0)
