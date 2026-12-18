extends Control
## North-up overview, driven only by online snapshots and the local camera.
const District := preload("res://scripts/online/district.gd")
const BG := Color("#071522e6")
const ICE := Color("#88daef")
const GOLD := Color("#ffda79")
const ALERT := Color("#ff7763")
const ROAD := Color("#668299")
const SCALE := .73
var view: Node
var _base := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _map(p: Vector3) -> Vector2:
	return _base + Vector2(p.x - TownLayout.X_MIN, p.z - TownLayout.Z_MIN) * SCALE


func _road(x: float, z: float, x2: float, z2: float) -> void:
	draw_line(_map(Vector3(x, 0, z)), _map(Vector3(x2, 0, z2)), ROAD, 3)


func _text(at: Vector2, content: String, tint: Color, height := 15) -> void:
	draw_string(ThemeDB.fallback_font, at, content, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tint)


func _draw() -> void:
	if not is_instance_valid(view) or not view.district or not view.controls_enabled:
		return
	var city: Node = view.district
	var me: Dictionary = city.local
	if me.is_empty():
		return
	var pos: Vector3 = view._local_pos
	var car: int = view.local_car_id()
	var armed: bool = city.armed.get(view.my_id, false)
	var heat := clampi(int(me.get("heat", 0)), 0, 3)
	var district := "ST. CLOUD" if pos.x < TownLayout.RIVER_X0 else "SAUK RAPIDS"
	if pos.x >= TownLayout.RIVER_X0 and pos.x <= TownLayout.RIVER_X1:
		district = "NORTH BRIDGE" if pos.z < -30 else "VETERANS BRIDGE"
	draw_rect(Rect2(16, 16, 286, 85), BG)
	_text(Vector2(28, 39), district + "    $" + str(int(me.get("cash", 0))), GOLD, 17)
	var status := "Clear" if heat == 0 else "Wanted " + str(heat) + "/3"
	var ammo := int(me.get("ammo", 0))
	var item := "Cork pistol  %d/6" % ammo if ammo > 0 else "Reloading…"
	if not armed:
		item = "Fists" if car == 0 else "Driving"
	_text(Vector2(28, 64), status + "     " + item, ALERT if heat else Color.WHITE)
	var help := "1  Fists    2  Pistol    Click  Attack    R  Reload"
	if car:
		help = "E  Exit vehicle"
	elif city.can_deliver(pos):
		help = "E  Deliver parcel" if city.destination >= 0 else "E  Take courier job  +$40"
		if view.nearest_car_id():
			help += "    Shift+E  Car"
	elif view.nearest_car_id():
		help = "E  Enter vehicle"
	_text(Vector2(28, 88), help, ICE, 14)
	if armed and not car:
		var camera: Camera3D = view.cam_rig.cam
		var aim_point: Vector3 = view.aim.point
		if camera and not camera.is_position_behind(aim_point):
			_reticle(camera.unproject_position(aim_point), view.aim.target != 0, city)
	var dims := Vector2(TownLayout.X_MAX - TownLayout.X_MIN, TownLayout.Z_MAX - TownLayout.Z_MIN) * SCALE
	_base = size - dims - Vector2(23, 56)
	draw_rect(Rect2(_base - Vector2(7, 33), dims + Vector2(14, 40)), BG)
	var stop: int = city.destination if city.destination >= 0 else city.nearest_stop(pos)
	var heading := "DELIVER" if city.destination >= 0 else "COURIER"
	_text(_base + Vector2(0, -12), "%s  /  %s   %dm" % [heading, District.NAMES[stop], roundi(pos.distance_to(District.STOPS[stop]))], GOLD, 14)
	var river := Color("#21597b")
	draw_rect(Rect2(_map(Vector3(TownLayout.RIVER_X0, 0, TownLayout.Z_MIN)), Vector2((TownLayout.RIVER_X1 - TownLayout.RIVER_X0) * SCALE, dims.y)), river)
	draw_rect(Rect2(_map(Vector3(TownLayout.X_MIN, 0, TownLayout.SOUTH_RIVER_Z)), Vector2(dims.x, (TownLayout.Z_MAX - TownLayout.SOUTH_RIVER_Z) * SCALE)), river)
	for x in WorldBuilder.X_LINES:
		_road(x, -90, x, 65)
	for z in WorldBuilder.Z_LINES:
		_road(-90, z, TownLayout.EAST_END_X if z in TownLayout.BRIDGE_Z else 90, z)
	_road(TownLayout.BENTON_X, TownLayout.BENTON_Z0, TownLayout.BENTON_X, TownLayout.BENTON_Z1)
	for i in 2:
		if city.destination < 0 or city.destination == i:
			draw_circle(_map(District.STOPS[i]), 4, GOLD)
	for vehicle in view.cars.values():
		draw_rect(Rect2(_map(vehicle.position) - Vector2(2, 2), Vector2(4, 4)), Color("#bdc6c9"))
	for id in city.officers:
		var marker := _map(city.officers[id].position)
		draw_circle(marker, 3.4, ALERT if city.targets[id] == view.my_id else Color("#4794ff"))
	for id in view.avatars:
		if id != view.my_id:
			draw_circle(_map(view.avatars[id].position), 3, ICE)
	var origin := _map(pos)
	var forward := Vector2.UP.rotated(-view.cam_rig.yaw)
	draw_circle(origin, 5, BG)
	draw_colored_polygon(PackedVector2Array([origin + forward * 8, origin + forward.rotated(2.38) * 6, origin + forward.rotated(-2.38) * 6]), Color.WHITE)



func _reticle(at: Vector2, on_target: bool, city: Node) -> void:
	var tint := ALERT if on_target else Color.WHITE
	draw_arc(at, 6, 0, TAU, 24, BG, 4, true)
	draw_arc(at, 6, 0, TAU, 24, tint, 1.5, true)
	draw_circle(at, 1.75, ALERT if on_target else GOLD)
	var ammo := int(city.local.get("ammo", 0))
	var progress: float = city.reload_progress()
	for i in 6:   # magazine pips under the reticle
		var pip := Rect2(at + Vector2(-21 + i * 7.5, 14), Vector2(5, 5))
		draw_rect(pip.grow(1), BG)
		if i < ammo:
			draw_rect(pip, GOLD)
	if progress >= 0.0:
		var bar := Rect2(at + Vector2(-21, 23), Vector2(40, 4))
		draw_rect(bar.grow(1), BG)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress, bar.size.y)), ICE)
	var alpha: float = city.hit_alpha()
	if alpha > 0.0:
		var c := (GOLD if city.hit_kind == "down" else Color.WHITE)
		c.a = alpha
		var r := 9.0 + (1.0 - alpha) * 4.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(at + d * r, at + d * (r + 6), c, 2.0)
