class_name Jukebox
extends Node3D
## Stoney's jukebox: press E to play the house favourite, press again to stop. The radio stays off meanwhile.

const TUNE := "res://assets/audio/jukebox/frankie_minnesota.ogg"

var _player: AudioStreamPlayer3D
var _button: Interactable
var _resume_radio := false


func _ready() -> void:
	add_to_group("jukebox")
	_build_cabinet()
	_player = AudioStreamPlayer3D.new()
	_player.stream = load(TUNE) if ResourceLoader.exists(TUNE) else null
	_player.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	_player.max_distance = 26.0
	_player.unit_size = 7.0
	_player.position.y = 1.4
	_player.finished.connect(stop)
	add_child(_player)
	_button = Interactable.new()
	_button.position.z = 0.8   # in front of the cabinet
	_button.id = "stoneys_jukebox"
	_button.radius = 1.6
	_button.prompt = "Play the jukebox"
	_button.availability_check = func() -> bool: return _player.stream != null
	_button.triggered.connect(func(_i: Interactable) -> void: toggle())
	add_child(_button)


## A real 50s cabinet: wood body, arched crown with neon tubes, record window, chrome grille and a sign.
func _build_cabinet() -> void:
	var wood := _mat(Color(0.36, 0.17, 0.09), 0.45)
	var chrome := _mat(Color(0.85, 0.86, 0.9), 0.2)
	var dark := _mat(Color(0.07, 0.05, 0.06), 0.6)
	var amber := _mat(Color(1.0, 0.68, 0.2), 0.3, 2.2)
	var pink := _mat(Color(1.0, 0.25, 0.55), 0.3, 2.6)
	var teal := _mat(Color(0.2, 0.95, 0.85), 0.3, 2.2)
	_box(Vector3(1.05, 1.15, 0.6), Vector3(0, 0.575, 0), wood)
	var crown := CylinderMesh.new()
	crown.top_radius = 0.525
	crown.bottom_radius = 0.525
	crown.height = 0.59
	_part(crown, Vector3(0, 1.15, 0), wood).rotation.x = PI / 2.0
	for ring in [[0.5, pink], [0.42, amber], [0.34, teal]]:
		var tube := TorusMesh.new()
		tube.inner_radius = float(ring[0]) - 0.022
		tube.outer_radius = float(ring[0]) + 0.022
		_part(tube, Vector3(0, 1.15, 0.31), ring[1]).rotation.x = PI / 2.0
	_box(Vector3(0.6, 0.34, 0.03), Vector3(0, 1.18, 0.315), dark)      # record window
	var record := CylinderMesh.new()
	record.top_radius = 0.14
	record.bottom_radius = 0.14
	record.height = 0.012
	_part(record, Vector3(-0.1, 1.18, 0.34), _mat(Color(0.02, 0.02, 0.02), 0.15)).rotation.x = PI / 2.0
	_box(Vector3(0.07, 0.07, 0.012), Vector3(-0.1, 1.18, 0.352), pink)
	_box(Vector3(0.78, 0.09, 0.05), Vector3(0, 0.9, 0.31), chrome)     # selector strip
	for i in 9:
		_box(Vector3(0.05, 0.045, 0.02), Vector3(-0.32 + i * 0.08, 0.9, 0.345), amber if i % 2 == 0 else teal)
	for i in 8:
		_box(Vector3(0.045, 0.55, 0.03), Vector3(-0.28 + i * 0.08, 0.45, 0.31), chrome)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.07, 1.1, 0.07), Vector3(side * 0.47, 0.6, 0.31), amber)
	_box(Vector3(1.12, 0.12, 0.66), Vector3(0, 0.06, 0), chrome)
	var sign := Label3D.new()
	sign.text = "JUKEBOX"
	sign.font_size = 72
	sign.pixel_size = 0.0036
	sign.outline_size = 14
	sign.modulate = Color(1.0, 0.85, 0.35)
	sign.position = Vector3(0, 1.93, 0.1)
	add_child(sign)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.45, 0.6)
	glow.omni_range = 3.0
	glow.light_energy = 1.2
	glow.position = Vector3(0, 1.3, 0.8)
	add_child(glow)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cube := BoxShape3D.new()
	cube.size = Vector3(1.05, 1.7, 0.6)
	shape.shape = cube
	shape.position.y = 0.85
	body.add_child(shape)
	add_child(body)


static func _mat(color: Color, rough: float, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit * 0.5
	return m


func _part(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	add_child(mi)
	return mi


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var cube := BoxMesh.new()
	cube.size = size
	_part(cube, at, material)


func playing() -> bool:
	return _player.playing


func toggle() -> void:
	if _player.playing:
		stop()
		return
	_player.play()
	_button.prompt = "Stop the jukebox"
	var radio: Node = get_tree().get_first_node_in_group("radio")
	_resume_radio = radio != null and bool(radio.get("enabled"))
	if _resume_radio:
		radio.call("set_enabled", false)


func stop() -> void:
	_player.stop()
	_button.prompt = "Play the jukebox"
	var radio: Node = get_tree().get_first_node_in_group("radio")
	if _resume_radio and radio:
		radio.call("set_enabled", true)
	_resume_radio = false


func _process(_dt: float) -> void:
	# walking well away from the bar ends the song and gives the radio back
	if _player.playing:
		var cam := get_viewport().get_camera_3d()
		if cam and cam.global_position.distance_to(global_position) > 32.0:
			stop()
