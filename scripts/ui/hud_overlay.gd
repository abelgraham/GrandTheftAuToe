class_name HudOverlay
extends Control
## Custom-drawn HUD parts: heat stars, arrest meter, world markers, minimap.

var player: Player
var cam_rig: CameraRig
var oz: DogCompanion
var radio: RadioPlayer

const MAP_SIZE := 170.0
const MAP_RANGE := 100.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if player == null or cam_rig == null:
		return
	_draw_heat()
	_draw_marker()
	_draw_minimap()
	_draw_crosshair()
	_draw_radio()
	_draw_weapon_badge()
	_draw_wheel()
	if Wanted.arrest_progress > 0.02:
		var s := size
		var r := Rect2(s.x * 0.5 - 120, s.y * 0.72, 240, 14)
		draw_rect(r, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(r.position, Vector2(r.size.x * Wanted.arrest_progress, r.size.y)), Color(0.9, 0.2, 0.2))
		draw_string(ThemeDB.fallback_font, r.position + Vector2(0, -6), "BEING ARRESTED - GET AWAY!", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, Color(1, 0.8, 0.8))


## Subtle crosshair. It reflects the player's real interaction target:
## dot only = nothing to use, ring = ready (E), dim red ring = blocked, and the
## ring fills while a hold-interaction is in progress. Corner brackets mark the target.
func _draw_crosshair() -> void:
	if player.in_vehicle != null or not player.input_enabled:
		return
	var c := size * 0.5
	var col := Color(1, 1, 1, 0.55)
	draw_circle(c, 1.8, col)
	var state := player.target_state
	if state == 0 or player.target == null or not is_instance_valid(player.target):
		return
	var go := state == 1
	var ring := Color(1.0, 0.86, 0.35, 0.85) if go else Color(0.9, 0.35, 0.3, 0.6)
	draw_arc(c, 9.0, 0.0, TAU, 32, Color(ring.r, ring.g, ring.b, 0.35), 1.5, true)
	if player.hold_progress > 0.0:
		draw_arc(c, 9.0, -PI / 2.0, -PI / 2.0 + TAU * player.hold_progress, 32, ring, 2.5, true)
	var cam := cam_rig.cam
	var wp := player.target.global_position + Vector3(0, 1.1, 0)
	if cam.is_position_behind(wp):
		return
	var sp := cam.unproject_position(wp)
	if sp.x < 10.0 or sp.y < 10.0 or sp.x > size.x - 10.0 or sp.y > size.y - 10.0:
		return
	var h := 14.0
	var l := 6.0
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var o: Vector2 = sp + corner * h
		draw_line(o, o - Vector2(corner.x * l, 0), ring, 1.5)
		draw_line(o, o - Vector2(0, corner.y * l), ring, 1.5)


## Radio readout, bottom-left: station identity, tuned frequency, live status and volume.
## Larger and brighter while driving (the dash display).
func _draw_radio() -> void:
	if radio == null:
		return
	var driving := player.in_vehicle != null
	var font := ThemeDB.fallback_font
	var fs := 17 if driving else 13
	var origin := Vector2(16, size.y - (74.0 if driving else 56.0))
	var w := 330.0 if driving else 250.0
	draw_rect(Rect2(origin - Vector2(8, 18), Vector2(w, 62 if driving else 46)), Color(0, 0, 0, 0.45 if driving else 0.3))
	var live := radio.state == RadioPlayer.State.PLAYING
	var on := radio.enabled
	var head := Color(1.0, 0.82, 0.3) if on else Color(0.6, 0.6, 0.6)
	draw_string(font, origin, "%s  %s" % [GameConfig.STATION_BRAND.to_upper(), GameConfig.STATION_CALL], HORIZONTAL_ALIGNMENT_LEFT, w - 16, fs, head)
	var status := radio.status_text()
	var scol := Color(0.5, 1.0, 0.6) if live else (Color(1, 0.6, 0.4) if on else Color(0.7, 0.7, 0.7))
	draw_string(font, origin + Vector2(0, fs + 4), "%.1f MHz  %s" % [radio.frequency, status], HORIZONTAL_ALIGNMENT_LEFT, w - 16, fs, scol)
	var bars := int(round(radio.volume * 10.0))
	for i in 10:
		var bc := Color(1, 1, 1, 0.8) if (i < bars and on) else Color(1, 1, 1, 0.2)
		draw_rect(Rect2(origin + Vector2(w - 90 + i * 7, fs + 4 - 2 - i), Vector2(5, 3 + i)), bc)
	if driving:
		draw_string(font, origin + Vector2(0, 2 * fs + 8), "T on/off   , . tune   - = volume", HORIZONTAL_ALIGNMENT_LEFT, w - 16, 12, Color(1, 1, 1, 0.6))


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var rad := r if i % 2 == 0 else r * 0.42
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * rad)
	draw_colored_polygon(pts, col)


func _draw_heat() -> void:
	var origin := Vector2(size.x - 130, 36)
	for i in GameConfig.MAX_HEAT:
		var on := i < Wanted.heat
		var blink := Wanted.state == Wanted.State.PURSUIT and int(Time.get_ticks_msec() / 250.0) % 2 == 0
		var col := Color(1, 0.85, 0.2) if on else Color(0.2, 0.2, 0.25, 0.6)
		if on and blink:
			col = Color(1, 0.3, 0.2)
		_star(origin + Vector2(i * 38, 0), 16.0, col)
	if Wanted.heat > 0:
		draw_string(ThemeDB.fallback_font, Vector2(size.x - 250, 74), Wanted.state_text(), HORIZONTAL_ALIGNMENT_RIGHT, 235, 15, Color(1, 0.9, 0.7))
	elif not Wanted.pending_reports.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(size.x - 300, 74), "Someone is calling it in...", HORIZONTAL_ALIGNMENT_RIGHT, 285, 15, Color(1, 0.6, 0.5))


func _draw_marker() -> void:
	var tp: Variant = Missions.target_position()
	if tp == null:
		return
	var world_pos: Vector3 = (tp as Vector3) + Vector3(0, 2.5, 0)
	var cam := cam_rig.cam
	var dist := player.global_position.distance_to(tp as Vector3)
	var behind := cam.is_position_behind(world_pos)
	var sp := cam.unproject_position(world_pos)
	var margin := 50.0
	var center := size * 0.5
	if behind:
		sp = center + (center - sp).normalized() * 9999.0
	var rect := Rect2(Vector2(margin, margin), size - Vector2(margin * 2.0, margin * 2.0 + 60.0))
	if not rect.has_point(sp):
		var dir := (sp - center)
		var k := minf(rect.size.x * 0.5 / maxf(absf(dir.x), 0.01), rect.size.y * 0.5 / maxf(absf(dir.y), 0.01))
		sp = center + dir * k
	var col := Color(1.0, 0.85, 0.2)
	var pts := PackedVector2Array([sp + Vector2(0, -14), sp + Vector2(11, 0), sp + Vector2(0, 14), sp + Vector2(-11, 0)])
	draw_colored_polygon(pts, col)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0, 0, 0, 0.8), 2.0)
	draw_string(ThemeDB.fallback_font, sp + Vector2(-30, 32), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 60, 14, Color(1, 1, 1))


func _map_pt(world: Vector3, origin: Vector2) -> Vector2:
	return origin + Vector2((world.x + MAP_RANGE) / (MAP_RANGE * 2.0), (world.z + MAP_RANGE) / (MAP_RANGE * 2.0)) * MAP_SIZE


func _draw_minimap() -> void:
	var origin := Vector2(size.x - MAP_SIZE - 16, size.y - MAP_SIZE - 16)
	draw_rect(Rect2(origin, Vector2.ONE * MAP_SIZE), Color(0.85, 0.9, 0.96, 0.85))
	var k := MAP_SIZE / (MAP_RANGE * 2.0)
	var road := Color(0.25, 0.28, 0.33)
	for x: float in WorldBuilder.X_LINES:
		draw_rect(Rect2(_map_pt(Vector3(x - 5, 0, WorldBuilder.Z_NORTH), origin), Vector2(10 * k, (WorldBuilder.Z_SOUTH - WorldBuilder.Z_NORTH) * k)), road)
	for z: float in WorldBuilder.Z_LINES:
		draw_rect(Rect2(_map_pt(Vector3(-WorldBuilder.X_EDGE, 0, z - 5), origin), Vector2(WorldBuilder.X_EDGE * 2.0 * k, 10 * k)), road)
	draw_rect(Rect2(_map_pt(Vector3(-100, 0, 68), origin), Vector2(MAP_SIZE, (MAP_RANGE - 68.0) * k)), Color(0.55, 0.7, 0.85))
	# landmarks
	for key in ["station_door", "pawn_door", "johnny_door", "safehouse"]:
		draw_circle(_map_pt(GameConfig.loc(key), origin), 2.5, Color(0.5, 0.5, 0.6))
	for u in get_tree().get_nodes_in_group("police_units"):
		draw_circle(_map_pt(u.global_position, origin), 3.0, Color(0.9, 0.15, 0.2) if int(Time.get_ticks_msec() / 300.0) % 2 == 0 else Color(0.2, 0.3, 1.0))
	var tp: Variant = Missions.target_position()
	if tp != null:
		draw_circle(_map_pt(tp as Vector3, origin), 4.0, Color(1, 0.85, 0.2))
	if oz != null and oz.mode != DogCompanion.Mode.IN_CAR:
		draw_circle(_map_pt(oz.global_position, origin), 2.5, Color(0.85, 0.7, 0.45))
	var yaw := player.in_vehicle.rotation.y if player.in_vehicle else player.model.rotation.y
	var c := _map_pt(player.global_position, origin)
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	draw_colored_polygon(PackedVector2Array([c + fwd * 7.0, c - fwd * 4.0 + side * 4.0, c - fwd * 4.0 - side * 4.0]), Color(1, 1, 1))
	draw_rect(Rect2(origin, Vector2.ONE * MAP_SIZE), Color(0, 0, 0, 0.8), false, 2.0)


# ------------------------------------------------------------ weapon wheel
## Geometry shared with tests: the whole wheel (including its footer hint) must fit the viewport.
static func wheel_layout(view: Vector2) -> Dictionary:
	var outer := minf(view.y * 0.30, view.x * 0.20)
	var center := view * 0.5
	return {
		"center": center,
		"outer": outer,
		"inner": outer * 0.42,
		"font": int(clampf(view.y * 0.026, 13.0, 30.0)),
		"bounds": Rect2(center - Vector2(outer * 1.3, outer * 1.15), Vector2(outer * 2.6, outer * 2.5)),
	}


func _draw_weapon_badge() -> void:
	if player.in_vehicle != null:
		return
	var font := ThemeDB.fallback_font
	var id := player.weapon_id
	var ammo := player.ammo_of(id)
	var txt := Weapons.label(id) + ("" if ammo < 0 else "  x%d" % ammo)
	var p := Vector2(16.0, size.y - 108.0)  # above the radio panel, clear of the minimap
	draw_rect(Rect2(p - Vector2(8, 18), Vector2(240, 42)), Color(0, 0, 0, 0.45))
	draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, 224, 15, Color(1, 0.95, 0.8))
	draw_string(font, p + Vector2(0, 14), "X / click attack   Tab wheel", HORIZONTAL_ALIGNMENT_LEFT, 224, 10, Color(1, 1, 1, 0.5))


func _draw_wheel() -> void:
	if not player.wheel_open:
		return
	var lay := wheel_layout(size)
	var c: Vector2 = lay["center"]
	var outer: float = lay["outer"]
	var inner: float = lay["inner"]
	var fs: int = lay["font"]
	var font := ThemeDB.fallback_font
	var n := Weapons.ORDER.size()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	for i in n:
		var id: String = Weapons.ORDER[i]
		var a0 := -PI / 2.0 + (float(i) - 0.5) * TAU / n + 0.02
		var a1 := -PI / 2.0 + (float(i) + 0.5) * TAU / n - 0.02
		var owned := player.owns(id)
		var hot := i == player.wheel_hover
		var equipped := id == player.weapon_id
		var col := Color(0.12, 0.13, 0.16, 0.85)
		if hot:
			col = Color(0.95, 0.75, 0.2, 0.92) if owned else Color(0.6, 0.25, 0.22, 0.92)
		elif equipped:
			col = Color(0.25, 0.4, 0.3, 0.88)
		var pts := PackedVector2Array()
		var steps := 14
		for s in steps + 1:
			var a := lerpf(a0, a1, float(s) / steps)
			pts.append(c + Vector2(cos(a), sin(a)) * outer)
		for s in steps + 1:
			var a := lerpf(a1, a0, float(s) / steps)
			pts.append(c + Vector2(cos(a), sin(a)) * inner)
		draw_colored_polygon(pts, col)
		var mid := (a0 + a1) * 0.5
		var lp := c + Vector2(cos(mid), sin(mid)) * (inner + outer) * 0.5
		var tcol := Color(0.1, 0.08, 0.05) if hot and owned else (Color.WHITE if owned else Color(1, 1, 1, 0.4))
		var words := Weapons.label(id).split(" ", false, 1)
		var lw := (outer - inner) * 1.05
		var y := -fs * 0.7 * (words.size() - 1) - 2.0
		draw_string(font, lp + Vector2(-lw * 0.5, y), "%d  %s" % [i + 1, words[0]], HORIZONTAL_ALIGNMENT_CENTER, lw, fs, tcol)
		if words.size() > 1:
			y += fs * 1.1
			draw_string(font, lp + Vector2(-lw * 0.5, y), words[1], HORIZONTAL_ALIGNMENT_CENTER, lw, fs, tcol)
		var sub := "always ready" if id == Weapons.FISTS else ("x%d" % player.ammo_of(id) if owned else "not owned")
		draw_string(font, lp + Vector2(-lw * 0.5, y + fs), sub, HORIZONTAL_ALIGNMENT_CENTER, lw, int(fs * 0.78), tcol)
	draw_circle(c, inner * 0.96, Color(0.05, 0.06, 0.08, 0.92))
	var hid: String = Weapons.ORDER[player.wheel_hover]
	var def: Dictionary = Weapons.DEFS[hid]
	draw_string(font, c + Vector2(-inner, -2), Weapons.label(hid), HORIZONTAL_ALIGNMENT_CENTER, inner * 2.0, fs, Color(1, 0.92, 0.6))
	draw_string(font, c + Vector2(-inner, fs), str(def["desc"]), HORIZONTAL_ALIGNMENT_CENTER, inner * 2.0, int(fs * 0.75), Color(1, 1, 1, 0.7))
	draw_string(font, c + Vector2(-outer * 1.25, outer + fs * 2.0), "Release Tab: equip      Esc / right mouse: cancel      1-%d: quick pick" % n, HORIZONTAL_ALIGNMENT_CENTER, outer * 2.5, int(fs * 0.8), Color(1, 1, 1, 0.75))
	if player.wheel_vec.length() > 2.0:
		draw_line(c, c + player.wheel_vec.limit_length(inner * 0.9), Color(1, 1, 1, 0.8), 2.0)
