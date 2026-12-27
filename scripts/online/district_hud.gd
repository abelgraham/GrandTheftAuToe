extends Control
## North-up overview, driven only by online snapshots and the local camera.
const District := preload("res://scripts/online/district.gd")
const K = preload("res://scripts/ui/ui_kit.gd")   # same palette as the story HUD and menus
const BG := Color(0.039, 0.051, 0.067, 0.88)     # STEEL_900
const ICE := Color("#aab5c0")                      # STEEL_200: secondary text
const GOLD := Color("#f3cb63")                     # GOLD_HI
const ALERT := Color("#ef6a5c")
const ROAD := Color("#7f8c9a")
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
	draw_string_outline(ThemeDB.fallback_font, at, content, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 3, Color(0, 0, 0, 0.7))
	draw_string(ThemeDB.fallback_font, at, content, HORIZONTAL_ALIGNMENT_LEFT, -1, height, tint)


## Sharp steel plate with a coloured left bar.
func _plate(r: Rect2, accent: Color) -> void:
	draw_rect(r, BG)
	draw_rect(Rect2(r.position, Vector2(3, r.size.y)), accent)
	draw_rect(r, Color(0, 0, 0, 0.6), false, 1.0)


## Text-drawn key cap; returns its width.
func _cap(at: Vector2, key: String, fs: int) -> float:
	var f: Font = K.bold_font()
	var w := maxf(fs + 8.0, f.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0)
	var h := fs + 8.0
	draw_rect(Rect2(at, Vector2(w, h)), K.SNOW)
	draw_rect(Rect2(at + Vector2(0, h - 3), Vector2(w, 3)), K.STEEL_300)
	draw_string(f, at + Vector2(0, h * 0.5 + fs * 0.3), key, HORIZONTAL_ALIGNMENT_CENTER, w, fs, K.BANDANA)
	return w


func _help(at: Vector2, items: Array, fs := 13) -> void:
	var x := at.x
	for it: Array in items:
		x += _cap(Vector2(x, at.y), it[0], fs) + 5.0
		draw_string(ThemeDB.fallback_font, Vector2(x, at.y + fs + 3), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ICE)
		x += ThemeDB.fallback_font.get_string_size(it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 14.0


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
	var heat := clampi(int(me.get("heat", 0)), 0, 6)
	var district := "ST. CLOUD" if pos.x < TownLayout.RIVER_X0 else "SAUK RAPIDS"
	if pos.x >= TownLayout.RIVER_X0 and pos.x <= TownLayout.RIVER_X1:
		district = "NORTH BRIDGE" if pos.z < -30 else "VETERANS BRIDGE"
	var sr := Rect2(UiKit.safe_margins(size), size - UiKit.safe_margins(size) * 2.0)
	var o := sr.position
	_plate(Rect2(o, Vector2(360, 92)), ALERT if heat else GOLD)
	_text(o + Vector2(14, 25), district, K.SNOW, 16)
	var cash_txt := "$" + str(int(me.get("cash", 0)))
	draw_string(K.bold_font(), o + Vector2(0, 25), cash_txt, HORIZONTAL_ALIGNMENT_RIGHT, 346, 20, GOLD)
	var status := "Clear" if heat == 0 else "WANTED"
	var ammo := int(me.get("ammo", 0))
	var item := "Cork pistol  %d/6" % ammo if ammo > 0 else "Reloading..."
	if not armed:
		item = "Fists" if car == 0 else "Driving"
	_text(o + Vector2(14, 50), status + "     " + item, ALERT if heat else K.SNOW, 15)
	if heat:   # six-star wanted row, top right
		for i in 6:
			var at := Vector2(sr.end.x - 24.0 - (5 - i) * 34.0, sr.position.y + 22.0)
			var pts := PackedVector2Array()
			for k in 10:
				pts.append(at + Vector2.UP.rotated(k * PI / 5.0) * (15.0 if k % 2 == 0 else 6.5))
			draw_colored_polygon(pts, GOLD if i < heat else Color(0, 0, 0, 0.55))
	var help: Array = [["Tab", "Weapons"], ["Click", "Attack"], ["R", "Reload"], ["F", "Shove"]]
	if car:
		var fast: bool = view.cars.has(car) and absf(float(view.cars[car].get_meta("speed", 0.0))) > 6.0
		help = [["E", "Bail out" if fast else "Exit vehicle"], ["Space", "Handbrake"]]
	elif city.can_deliver(pos):
		help = [["E", "Deliver parcel" if city.destination >= 0 else "Take courier job  +$40"]]
		if view.nearest_car_id():
			help.append(["Shift+E", "Car"])
	elif view.nearest_car_id():
		var near: Node3D = view.cars[view.nearest_car_id()]
		var verb := "Enter vehicle"
		if near.get_meta("ai", false):
			verb = "Too fast to carjack" if absf(float(near.get_meta("speed", 0.0))) > 6.0 else "Carjack"
		elif near.get_meta("parked", false):
			verb = "Steal car"
		help = [["E", verb]]
	elif view.fx and view.fx.near_jukebox(pos):
		help = [["E", "Stop the jukebox" if view.fx.jukebox().playing() else "Play the jukebox"]]
	_help(o + Vector2(14, 62), help, 12)
	if view.wheel_open:
		_wheel()
		return
	if armed and not car:
		var camera: Camera3D = view.cam_rig.cam
		var aim_point: Vector3 = view.aim.point
		if camera and not camera.is_position_behind(aim_point):
			_reticle(camera.unproject_position(aim_point), view.aim.target != 0, city)
	var dims := Vector2(TownLayout.X_MAX - TownLayout.X_MIN, TownLayout.Z_MAX - TownLayout.Z_MIN) * SCALE
	_base = sr.end - dims - Vector2(7, 7)
	_plate(Rect2(_base - Vector2(7, 33), dims + Vector2(14, 40)), K.STEEL_500)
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



## The story wheel's look, limited to the weapons the server handles.
func _wheel() -> void:
	var lay: Dictionary = HudOverlay.wheel_layout(size)
	var c: Vector2 = lay.center
	var outer: float = lay.outer
	var inner: float = lay.inner
	var fs: int = lay.font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	for i in 2:
		var from := -PI + i * PI + 0.02
		var pts := PackedVector2Array()
		for s in 25:
			pts.append(c + Vector2.from_angle(from + (PI - 0.04) * s / 24.0) * outer)
		for s in 25:
			pts.append(c + Vector2.from_angle(from + (PI - 0.04) * (1.0 - s / 24.0)) * inner)
		var hot: bool = i == view.wheel_hover
		draw_colored_polygon(pts, Color(K.GOLD, 0.95) if hot else Color(K.STEEL_800, 0.9))
		var id: String = view.WHEEL_ITEMS[i]
		var at := c + Vector2(0, (inner + outer) * (-0.5 if i == 0 else 0.5))
		draw_string(ThemeDB.fallback_font, at + Vector2(-outer, fs * 0.4), "%d  %s" % [i + 1, Weapons.label(id)], HORIZONTAL_ALIGNMENT_CENTER, outer * 2.0, fs, K.BANDANA if hot else Color.WHITE)
	draw_circle(c, inner * 0.96, Color(K.BANDANA, 0.94))
	draw_string(ThemeDB.fallback_font, c + Vector2(-outer * 1.25, outer + fs * 2.0), "Release Tab: equip      Esc / right mouse: cancel      1-2: quick pick", HORIZONTAL_ALIGNMENT_CENTER, outer * 2.5, int(fs * 0.8), Color(1, 1, 1, 0.75))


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
