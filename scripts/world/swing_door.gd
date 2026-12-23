class_name SwingDoor
extends Node3D
## A hinged door with its own momentum: bodies push it open (the faster, the harder), a spring swings it shut,
## it bumps off its stops and settles. Purely physical presentation: it never blocks anyone, so navigation and
## the server's collision map are unaffected.
##
## Local frame: origin on the hinge, the leaf extends along +X * side, +Z is the street side.

const LIMIT := 1.9            # rad
const SPRING := 9.0
const DAMPING := 2.4

var width := 1.3
var height := 2.55
var side := 1.0
var style := "glass"          # "glass" for businesses, "wood" for homes and barns
var angle := 0.0
var spin := 0.0
var _leaf: Node3D
var _last := {}               # body id -> last position, to know how hard it hits
static var _wood: StandardMaterial3D
static var _glass: StandardMaterial3D
static var _brass: StandardMaterial3D
static var _metal: StandardMaterial3D
static var _panel: StandardMaterial3D


## Hangs a door (or a pair) in an opening centred on `centre` (local to `parent`), `opening` metres wide.
static func hang(parent: Node3D, centre: Vector3, opening: float, tall := 2.55, look := "glass") -> Array:
	var made := []
	var pair := opening > (1.55 if look == "glass" else 2.2)   # homes usually get one wide door
	var leaf_w := (opening * 0.5 if pair else opening) - 0.04
	for s in ([1.0, -1.0] if pair else [1.0]):
		var d := SwingDoor.new()
		d.name = "SwingDoor_%d" % made.size()
		d.side = s
		d.style = look
		d.width = leaf_w
		d.height = tall
		d.position = centre + Vector3(-s * (opening * 0.5 - 0.02), 0, 0)
		parent.add_child(d)
		made.append(d)
	return made


static func _material(color: Color, rough: float, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.roughness = rough
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _ready() -> void:
	if _wood == null:
		_wood = _material(Color(0.38, 0.2, 0.11), 0.7)
		_glass = _material(Color(0.6, 0.78, 0.9), 0.1, 0.35)
		_brass = _material(Color(0.85, 0.68, 0.3), 0.3)
		_metal = _material(Color(0.22, 0.24, 0.28), 0.35)
		_panel = _material(Color(0.47, 0.26, 0.14), 0.6)
	_leaf = Node3D.new()
	_leaf.name = "Leaf"
	add_child(_leaf)
	var mid := side * width * 0.5
	if style == "wood":
		_wood_leaf(mid)
	else:
		_glass_leaf(mid)


## Shop front: slim aluminium frame, a full-height pane and a long push bar.
func _glass_leaf(mid: float) -> void:
	for x in [side * 0.045, side * (width - 0.045)]:
		_box(Vector3(0.09, height, 0.06), Vector3(x, height * 0.5, 0), _metal)
	for y in [0.11, height - 0.05]:
		_box(Vector3(width - 0.18, 0.22 if y < 0.5 else 0.1, 0.06), Vector3(mid, y, 0), _metal)
	_box(Vector3(width - 0.18, height - 0.32, 0.02), Vector3(mid, 0.22 + (height - 0.32) * 0.5, 0), _glass)
	for z in [-0.055, 0.055]:
		_box(Vector3(width * 0.62, 0.05, 0.03), Vector3(mid, 1.05, z), _brass)


## Front door of a house: solid planked wood with raised panels, a little window and a knob.
func _wood_leaf(mid: float) -> void:
	_box(Vector3(width, height, 0.07), Vector3(mid, height * 0.5, 0), _wood)
	for z in [-0.042, 0.042]:
		for y in [0.55, 1.25]:
			_box(Vector3(width * 0.68, 0.52, 0.02), Vector3(mid, y, z), _panel)
		_box(Vector3(width * 0.4, 0.34, 0.015), Vector3(mid, height - 0.42, z), _glass)
		_box(Vector3(0.08, 0.08, 0.07), Vector3(side * (width - 0.14), 1.02, z * 1.6), _brass)


func _box(size: Vector3, at: Vector3, m: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.name = "DoorPart"
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.visibility_range_end = 75.0
	_leaf.add_child(mi)


## Kick it from outside: punches, shots, explosions.
func shove(amount: float) -> void:
	spin += amount


func _physics_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(global_position) > 900.0:
		return
	var push := 0.0
	var inverse := global_transform.affine_inverse()
	for group in ["player", "oz", "pedestrians"]:
		for n in get_tree().get_nodes_in_group(group):
			var body := n as Node3D
			if body == null:
				continue
			var at := inverse * body.global_position
			var along := at.x * side
			var id := body.get_instance_id()
			if along < -0.2 or along > width + 0.35 or absf(at.z) > 0.95 or absf(at.y) > 2.0:
				_last.erase(id)
				continue
			var speed := 1.0
			if _last.has(id):
				speed = minf((body.global_position - (_last[id] as Vector3)).length() / maxf(delta, 0.001), 7.0)
			if group == "player" and absf(angle) < 0.05 and body.get("in_vehicle") == null and body.get("model") != null:
				UbcDriver.play(body.get("model"), "Interact", 0.6)
			_last[id] = body.global_position
			# swing away from whoever is coming through; hinge side decides which way the angle runs
			var away := signf(at.z) * side if absf(at.z) > 0.02 else side
			var want := away * clampf(1.45 - absf(at.z) * 0.5, 0.0, 1.6)
			if absf(angle) < absf(want) or signf(angle) != signf(want):
				push += signf(want - angle) * (14.0 + speed * 7.0)
	spin += (push - angle * SPRING - spin * DAMPING) * delta
	angle += spin * delta
	if absf(angle) > LIMIT:
		angle = signf(angle) * LIMIT
		spin = -spin * 0.35   # thumps off the stop
	if absf(angle) < 0.004 and absf(spin) < 0.03 and push == 0.0:
		angle = 0.0
		spin = 0.0
	_leaf.rotation.y = angle
