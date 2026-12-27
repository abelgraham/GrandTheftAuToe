class_name AirportSecurity
extends Node3D
## The airfields are off limits. Walking or driving onto one gets a moment's warning and then stars;
## Minneapolis takes it far more seriously than St. Cloud, and taking an aircraft is worse still.

const GRACE := 4.0
const FIELDS := [
	{"name": "Sky Central", "rect": Rect2(296.0, -36.0, 252.0, 88.0), "foot": "airport_trespass", "theft": "aircraft_theft",
		"signs": [[Vector3(294.0, 0, 9.0), -PI / 2.0], [Vector3(294.0, 0, -22.0), -PI / 2.0]]},
	{"name": "MSP", "rect": Rect2(90.0, 714.0, 450.0, 152.0), "foot": "msp_trespass", "theft": "msp_aircraft_theft",
		"signs": [[Vector3(250.0, 0, 713.0), 0.0], [Vector3(312.0, 0, 713.0), 0.0], [Vector3(186.0, 0, 713.0), 0.0]]},
]

var game: Node
var _inside := -1
var _t := 0.0
var _reported := false


func setup(g: Node) -> void:
	game = g
	add_to_group("airport_security")
	for f in FIELDS:
		for s in f["signs"]:
			var root := Node3D.new()
			root.position = s[0]
			root.rotation.y = s[1]
			add_child(root)
			CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(0.12, 1.5, 0.12)), Vector3(0, 0.75, 0), CharacterBuilder.mat(Color(0.4, 0.42, 0.46), 0.6))
			CharacterBuilder.mesh(root, CharacterBuilder.box(Vector3(2.6, 0.9, 0.08)), Vector3(0, 1.8, 0), CharacterBuilder.mat(Color(0.72, 0.1, 0.1), 0.6))
			for side in [1.0, -1.0]:
				var l := CharacterBuilder.label(root, "RESTRICTED AREA\nAUTHORIZED ONLY", Vector3(0, 1.8, 0.05 * side), 0.24, Color.WHITE)
				l.rotation.y = 0.0 if side > 0.0 else PI
				l.visibility_range_end = 90.0


static func field_at(p: Vector3) -> int:
	for i in FIELDS.size():
		if (FIELDS[i]["rect"] as Rect2).has_point(Vector2(p.x, p.z)):
			return i
	return -1


func _physics_process(delta: float) -> void:
	var p: Node3D = game.player if game != null else null
	if p == null:
		return
	var at := field_at(p.global_position) if p.global_position.y < 8.0 else -1
	var wanted := get_node_or_null("/root/Wanted")
	if at < 0:
		_inside = -1
		_reported = _reported and wanted != null and int(wanted.heat) > 0
		return
	if at != _inside:
		_inside = at
		_t = 0.0
		if not _reported and p.get("flying") == null:
			game.hud.show_hint("RESTRICTED AREA: %s airfield. Turn back now." % FIELDS[at]["name"], true)
	if _reported or wanted == null or p.get("flying") != null:
		return
	_t += delta
	if _t >= GRACE:
		_reported = true
		wanted.commit_crime(FIELDS[at]["foot"], p.global_position, true, "airport security")


## Taking the controls of somebody else's aircraft, wherever it is parked.
func stolen(a: Node3D) -> void:
	var wanted := get_node_or_null("/root/Wanted")
	if wanted == null or a.get_meta("stolen", false):
		return
	a.set_meta("stolen", true)
	var at := field_at(a.global_position)
	_reported = true
	wanted.commit_crime(FIELDS[maxi(at, 0)]["theft"], a.global_position, true, "the control tower")
