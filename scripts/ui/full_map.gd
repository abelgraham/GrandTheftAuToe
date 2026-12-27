class_name FullMap
extends CanvasLayer
## The whole world on one screen. M opens and closes it (Esc also closes). In story mode the game
## waits while it is up; online the district carries on underneath. Boot owns the only instance.

const ROAD := Color(0.62, 0.66, 0.74)
const WATER := Color(0.2, 0.42, 0.62)
const LAND := Color(0.11, 0.14, 0.19)

var open := false
var game: Node = null      # story mode
var roam: Node = null      # online free roam
var _view: Control
var _paused_here := false


func _init() -> void:
	layer = 40
	name = "FullMap"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_map)
	add_child(_view)
	_view.visible = false


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).physical_keycode
	if open and (key == KEY_M or event.is_action("pause")):
		close()
		get_viewport().set_input_as_handled()
	elif not open and key == KEY_M and not (get_viewport().gui_get_focus_owner() is LineEdit) and show_map():
		get_viewport().set_input_as_handled()


## False when there is no world to show, or another menu already has the screen.
func show_map() -> bool:
	_find_world()
	if game != null:
		if get_tree().paused or bool(game.call("_menu_owns_mouse")):
			return false
		game.get("player").call("cancel_wheel")
		get_tree().paused = true
		_paused_here = true
	elif roam == null:
		return false
	open = true
	_view.visible = true
	_view.queue_redraw()
	return true


func close() -> void:
	open = false
	_view.visible = false
	if _paused_here:
		get_tree().paused = false
		_paused_here = false


func _process(_delta: float) -> void:
	if not open:
		return
	if game != null and not is_instance_valid(game) or roam != null and not is_instance_valid(roam):
		close()
		return
	_view.queue_redraw()


func _find_world() -> void:
	game = null
	roam = null
	var scene := get_tree().current_scene
	if scene == null:
		return
	if scene.get("player") != null and scene.has_method("_menu_owns_mouse"):
		game = scene
		return
	for n in [scene] + scene.find_children("*", "Node", true, false):
		if n.get("avatars") != null and n.get("my_id") != null:
			roam = n
			return


## Everyone and everything worth marking: [world position, heading (NAN = a plain dot), colour, label]
func markers() -> Array:
	var out: Array = []
	if game != null:
		var p: Node3D = game.get("player")
		for a in get_tree().get_nodes_in_group("aircraft"):
			out.append([(a as Node3D).global_position, NAN, Color(0.75, 0.55, 1.0), str(a.get("display_name")).to_upper()])
		var missions := get_node_or_null("/root/Missions")
		var goal: Variant = missions.call("target_position") if missions else null
		if goal != null:
			out.append([goal, NAN, Color(1.0, 0.8, 0.2), "OBJECTIVE"])
		var yaw: float = p.get("model").global_rotation.y
		for key in ["in_vehicle", "flying"]:
			if p.get(key) != null:
				yaw = (p.get(key) as Node3D).global_rotation.y
		out.append([p.global_position, yaw, Color.WHITE, "YOU"])
	elif roam != null:
		var avatars: Dictionary = roam.get("avatars")
		var mine: int = roam.get("my_id")
		for id in avatars:
			var node: Node3D = avatars[id]
			var me: bool = id == mine
			out.append([node.global_position, node.global_rotation.y if me else NAN, Color.WHITE if me else Color(1.0, 0.6, 0.35), "YOU" if me else ""])
	return out


func _draw_map() -> void:
	var overlay: GDScript = load("res://scripts/ui/hud_overlay.gd")
	var world: Rect2 = overlay.world_rect()
	var size := _view.size
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.05, 0.93))
	var area := Rect2(24.0, 48.0, size.x - 48.0, size.y - 92.0)
	var k := minf(area.size.x / world.size.x, area.size.y / world.size.y)
	var origin := area.get_center() - world.get_center() * k
	var at := func(p: Vector3) -> Vector2: return origin + Vector2(p.x, p.z) * k
	var fill := func(r: Rect2, c: Color) -> void: _view.draw_rect(Rect2(origin + r.position * k, r.size * k), c)
	fill.call(world, LAND)
	for r: Rect2 in overlay.water_rects():
		fill.call(r, WATER)
	for r: Rect2 in overlay.road_rects():
		fill.call(r, ROAD)
	for r: Rect2 in overlay.bridge_rects():
		fill.call(r, ROAD)
	for r: Rect2 in south_roads():
		fill.call(r, ROAD)
	var font := ThemeDB.fallback_font
	var write := func(p: Vector2, text: String, px: int, c: Color) -> void:
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var q := Vector2(clampf(p.x - w * 0.5, area.position.x, area.end.x - w), p.y)
		_view.draw_string_outline(font, q, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0, 0, 0, 0.9))
		_view.draw_string(font, q, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)
	for town in [["ST. CLOUD", Vector3(-10, 0, -78)], ["ROCKVILLE", Vector3(-440, 0, -66)], ["SAUK RAPIDS", Vector3(200, 0, -78)],
			["MINNEAPOLIS", Vector3(280, 0, 280)], ["MSP AIRPORT", Vector3(300, 0, 760)], ["SKY CENTRAL", Vector3(420, 0, -68)]]:
		write.call(at.call(town[1]), town[0], 18, Color(1.0, 0.86, 0.45))
	var taken: Array[Rect2] = []   # landmark names that would sit on each other are left as dots
	for lm: Dictionary in overlay.landmarks():
		var p: Vector2 = at.call(lm["pos"])
		_view.draw_circle(p, 3.0, lm.get("color", Color(0.8, 0.85, 0.95)))
		var box := Rect2(p + Vector2(-40, 2), Vector2(80, 14))
		if not taken.any(func(o: Rect2) -> bool: return o.intersects(box)):
			taken.append(box)
			write.call(p + Vector2(0, 14), str(lm["name"]), 10, Color(0.82, 0.86, 0.94))
	for m in markers():
		var p: Vector2 = at.call(m[0])
		if is_nan(m[1]):
			_view.draw_circle(p, 5.0, m[2])
		else:
			var fwd := Vector2(-sin(m[1]), -cos(m[1]))
			var side := Vector2(-fwd.y, fwd.x)
			_view.draw_colored_polygon(PackedVector2Array([p + fwd * 11.0, p - fwd * 6.0 + side * 7.0, p - fwd * 6.0 - side * 7.0]), m[2])
		if m[3] != "":
			write.call(p + Vector2(0, -10), m[3], 11, m[2])
	write.call(Vector2(area.position.x + 40.0, 34), "MAP", 22, Color.WHITE)
	write.call(Vector2(size.x * 0.5, size.y - 18), "M or Esc to close%s   ·   North is up" % ("   ·   Game paused" if game != null else ""), 14, Color(0.75, 0.8, 0.9))


## Roads and runways of the expansion, curves included (small rects along each bend).
static func south_roads() -> Array[Rect2]:
	var out: Array[Rect2] = SouthMetro.road_rects()
	out.append_array(SouthMetro.runway_rects())
	return out