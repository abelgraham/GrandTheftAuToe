class_name PoliceHelicopter
extends Node3D
## Level 5+ air unit: cheap primitive meshes, one shadowless spotlight plus a faked beam cone,
## and a synthesised rotor loop. It reports sightings while its searchlight pool is on the player,
## so it keeps sight in the open. Indoors, or outrunning the pool, breaks it.

const ALTITUDE := 26.0
const SPEED := 22.0
const SPOT_SPEED := 14.0   ## a fast car can slip out from under the light
const SPOT_RADIUS := 7.0

var leaving := false
var spot := Vector3.ZERO
var _rotor: Node3D
var _tail: Node3D
var _light: SpotLight3D
var _beam: MeshInstance3D
var _pool: MeshInstance3D
var _audio: AudioStreamPlayer3D
var _t := 0.0
var _sight_t := 0.0
var _leave_t := 8.0
static var _loop: AudioStreamWAV


func _ready() -> void:
	add_to_group("police_air")
	var navy := CharacterBuilder.mat(Color(0.07, 0.1, 0.22), 0.45)
	var white := CharacterBuilder.mat(Color(0.9, 0.91, 0.94), 0.45)
	var dark := CharacterBuilder.mat(Color(0.04, 0.04, 0.05), 0.7)
	var glass := CharacterBuilder.mat(Color(0.35, 0.5, 0.62), 0.1)
	CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(1.7, 1.4, 2.8)), Vector3.ZERO, navy)
	CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(1.5, 0.9, 0.8)), Vector3(0, -0.1, -1.7), glass)
	CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(1.74, 0.3, 2.82)), Vector3(0, -0.1, 0), white)
	CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(0.35, 0.35, 3.2)), Vector3(0, 0.3, 2.9), navy)
	CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(0.1, 1.1, 0.5)), Vector3(0, 0.75, 4.4), white)
	for sx: float in [-0.75, 0.75]:
		CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(0.1, 0.1, 2.8)), Vector3(sx, -1.15, 0), dark)
		for z: float in [-0.7, 0.7]:
			CharacterBuilder.mesh(self, CharacterBuilder.box(Vector3(0.08, 0.5, 0.08)), Vector3(sx, -0.9, z), dark)
	_rotor = Node3D.new()
	_rotor.position = Vector3(0, 0.95, 0)
	add_child(_rotor)
	for a in 2:
		var blade := CharacterBuilder.mesh(_rotor, CharacterBuilder.box(Vector3(7.6, 0.04, 0.24)), Vector3.ZERO, dark)
		blade.rotation.y = a * PI / 2.0
	_tail = Node3D.new()
	_tail.position = Vector3(0.22, 0.4, 4.4)
	add_child(_tail)
	CharacterBuilder.mesh(_tail, CharacterBuilder.box(Vector3(0.04, 1.3, 0.12)), Vector3.ZERO, dark)
	_light = SpotLight3D.new()
	_light.light_color = Color(0.85, 0.92, 1.0)
	_light.light_energy = 14.0
	_light.spot_range = 55.0
	_light.spot_angle = 14.0
	_light.spot_attenuation = 0.4
	_light.shadow_enabled = false
	_light.top_level = true
	add_child(_light)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.25
	cone.bottom_radius = SPOT_RADIUS * 0.8
	cone.height = 1.0
	cone.radial_segments = 16
	cone.cap_top = false
	cone.cap_bottom = false
	_beam = _ghost(cone, 0.07)
	var disc := CylinderMesh.new()
	disc.top_radius = SPOT_RADIUS * 0.8
	disc.bottom_radius = SPOT_RADIUS * 0.8
	disc.height = 0.02
	disc.radial_segments = 24
	disc.cap_bottom = false
	_pool = _ghost(disc, 0.14)
	_audio = AudioStreamPlayer3D.new()
	_audio.stream = rotor_loop()
	_audio.volume_db = -2.0
	_audio.unit_size = 22.0
	_audio.max_distance = 180.0
	add_child(_audio)
	_audio.play()
	spot = Wanted.last_known_pos


func _ghost(m: Mesh, alpha: float) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.88, 1.0, alpha)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mi


## One second of blade slap: low-passed noise plus a thump, pulsed 11 times a second.
static func rotor_loop() -> AudioStreamWAV:
	if _loop:
		return _loop
	var s := PackedFloat32Array()
	s.resize(AudioGen.RATE)
	var low := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in s.size():
		var t := float(i) / AudioGen.RATE
		var p := fmod(t * 11.0, 1.0)
		low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.12)
		s[i] = (low * 0.9 + 0.35 * sin(TAU * 55.0 * t)) * exp(-p * 5.0) * 0.6
	_loop = AudioGen._make(s, true)
	return _loop


func stand_down() -> void:
	leaving = true
	_leave_t = 8.0


func _physics_process(delta: float) -> void:
	_t += delta
	_rotor.rotation.y += delta * 28.0
	_tail.rotation.x += delta * 40.0
	var player := Wanted.player
	if player == null:
		return
	if leaving:
		_leave_t -= delta
		global_position += Vector3(0, 5.0, 0) * delta - global_transform.basis.z * SPEED * delta
		_light.visible = false
		_beam.visible = false
		_pool.visible = false
		_audio.volume_db -= 6.0 * delta
		if _leave_t <= 0.0:
			queue_free()
		return
	var hunting := Wanted.state == Wanted.State.PURSUIT and not Wanted.player_indoors()
	var aim := player.global_position
	if not hunting:  # sweep circles over the last known position
		var r := Wanted.search_radius() * 0.35
		aim = Wanted.last_known_pos + Vector3(cos(_t * 0.7) * r, 0, sin(_t * 0.7) * r)
	spot = spot.move_toward(aim, SPOT_SPEED * delta)
	var hover := spot + Vector3(cos(_t * 0.25) * 11.0, ALTITUDE, sin(_t * 0.25) * 11.0)
	global_position = global_position.move_toward(hover, SPEED * delta)
	var look := Vector3(spot.x - global_position.x, 0, spot.z - global_position.z)
	if look.length() > 1.0:
		rotation.y = lerp_angle(rotation.y, atan2(-look.x, -look.z), minf(1.0, delta * 2.0))
	_aim_beam()
	_sight_t -= delta
	if _sight_t <= 0.0:
		_sight_t = 0.3
		if can_see(player):
			Wanted.report_sighting(player.global_position)


func can_see(player: Player) -> bool:
	var flat := Vector2(player.global_position.x - spot.x, player.global_position.z - spot.z)
	if leaving or flat.length() > SPOT_RADIUS or Wanted.player_indoors():
		return false
	return Wanted.has_los(global_position + Vector3.DOWN * 1.5, player.global_position + Vector3.UP * 1.2)


func _aim_beam() -> void:
	var from := global_position + Vector3.DOWN
	var to := Vector3(spot.x, 0.1, spot.z)
	var dir := to - from
	var length := dir.length()
	if length < 1.0:
		return
	var y := -dir / length
	var x := y.cross(Vector3.FORWARD).normalized()
	_beam.global_transform = Transform3D(Basis(x, y * length, x.cross(y)), from + dir * 0.5)
	_pool.global_position = to
	_light.global_position = from
	_light.look_at(to, Vector3.FORWARD)
