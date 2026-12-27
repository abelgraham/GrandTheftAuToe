class_name HudOverlay
extends Control
## Custom-drawn HUD parts: wanted stars, arrest meter, world markers, minimap, weapon / radio / vehicle
## plates and the weapon wheel. Every box is placed from the 5% safe rect (UiKit.safe_margins) and the
## per-viewport scale, so layout is the same pure geometry at 16:9, 21:9 and below (see tests/hud_layout_test.gd).
const K = preload("res://scripts/ui/ui_kit.gd")

var player: Player
var cam_rig: CameraRig
var oz: DogCompanion
var radio: RadioPlayer

const MAP_SIZE := 170.0
const FONT_BODY := 15
var _heat_a := 0.0
var _star_msec := -100000
var _star_level := 0
var _wpn_id := ""
var _wpn_t := 99.0
var _wpn_a := 0.0
var _radio_sig := ""
var _radio_t := 99.0
var _radio_a := 0.0
var _veh_a := 0.0
var _air_a := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(d: float) -> void:
	if player != null:
		# secondary readouts appear when relevant and fade after a few seconds
		if Wanted.heat > _star_level:
			_star_msec = Time.get_ticks_msec()
		_star_level = Wanted.heat
		var heat_on: bool = Wanted.heat > 0 or not Wanted.pending_reports.is_empty()
		_heat_a = move_toward(_heat_a, 1.0 if heat_on else 0.0, d * (4.0 if heat_on else 1.2))
		if player.weapon_id != _wpn_id:
			_wpn_id = player.weapon_id
			_wpn_t = 0.0
		_wpn_t += d
		var wpn_on: bool = Weapons.is_gun(player.weapon_id) or _wpn_t < 4.0
		_wpn_a = move_toward(_wpn_a, 1.0 if wpn_on and player.in_vehicle == null else 0.0, d * 4.0)
		if radio != null:
			var sig := "%s|%.1f|%.1f|%s" % [radio.enabled, radio.frequency, radio.volume, radio.state]
			if sig != _radio_sig:
				_radio_sig = sig
				_radio_t = 0.0
		_radio_t += d
		var radio_on: bool = radio != null and (player.in_vehicle != null or _radio_t < 6.0)
		_radio_a = move_toward(_radio_a, 1.0 if radio_on else 0.0, d * 4.0)
		_veh_a = move_toward(_veh_a, 1.0 if player.in_vehicle != null else 0.0, d * 6.0)
		_air_a = move_toward(_air_a, 1.0 if player.flying != null or (player.chute != null and player.chute.active) else 0.0, d * 6.0)
	queue_redraw()


# ------------------------------------------------------------ shared drawing helpers
func _plate(r: Rect2, accent: Color, alpha := 0.82) -> void:
	draw_rect(r, Color(K.STEEL_900, alpha))
	draw_rect(Rect2(r.position, Vector2(3.0, r.size.y)), accent)
	draw_rect(r, Color(0, 0, 0, 0.6), false, 1.0)


## Text-drawn key cap; returns its width. `g` comes from InputGlyphs.glyph().
func _cap(p: Vector2, g: Dictionary, fs: int) -> float:
	var font := K.bold_font()
	var txt: String = g["text"]
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := fs + 8.0
	var w := maxf(h, tw + 12.0)
	if g["pad"]:
		draw_circle(p + Vector2(w * 0.5, h * 0.5), maxf(w, h) * 0.5, K.STEEL_500)
		draw_arc(p + Vector2(w * 0.5, h * 0.5), maxf(w, h) * 0.5, 0, TAU, 20, K.SNOW, 1.5, true)
		draw_string(font, p + Vector2(0, h * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, K.SNOW)
	else:
		draw_rect(Rect2(p, Vector2(w, h)), K.SNOW)
		draw_rect(Rect2(p + Vector2(0, h - 3.0), Vector2(w, 3.0)), K.STEEL_300)
		draw_rect(Rect2(p, Vector2(w, h)), Color(0, 0, 0, 0.7), false, 1.0)
		draw_string(font, p + Vector2(0, h * 0.5 + fs * 0.3), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, K.BANDANA)
	return w


## "[X] Attack   [Tab] Wheel" style row of real bindings. Returns the end x.
func _hint_row(p: Vector2, items: Array, fs: int, a: float) -> float:
	var x := p.x
	for it: Array in items:
		var acts: Array = it[0] if it[0] is Array else [it[0]]
		for act: String in acts:
			x += _cap(Vector2(x, p.y), InputGlyphs.glyph(act), fs) + 3.0
		x += 2.0
		var lbl: String = it[1]
		draw_string(ThemeDB.fallback_font, Vector2(x, p.y + fs + 3.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(K.STEEL_200, a))
		x += ThemeDB.fallback_font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 14.0
	return x


func _draw() -> void:
	if player == null or cam_rig == null:
		return
	_draw_heat()
	_draw_marker()
	_draw_minimap()
	_draw_crosshair()
	_draw_radio()
	_draw_weapon_badge()
	_draw_vehicle()
	_draw_flight()
	_draw_wheel()
	_draw_arrest()


func _draw_arrest() -> void:
	if Wanted.arrest_progress <= 0.02:
		return
	var sc := _sc(size)
	var w := 300.0 * sc
	var r := Rect2(size.x * 0.5 - w * 0.5, size.y * 0.74, w, 44.0 * sc)
	_plate(r, K.WANTED_RED, 0.9)
	var bar := Rect2(r.position + Vector2(14, r.size.y - 14.0 * sc), Vector2(r.size.x - 24, 6.0 * sc))
	draw_rect(bar, K.STEEL_700)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * Wanted.arrest_progress, bar.size.y)), K.WANTED_RED)
	draw_string(K.bold_font(), r.position + Vector2(14, 20.0 * sc), "BEING ARRESTED - BREAK AWAY", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20, int(15 * sc), K.SNOW)


## Subtle crosshair. It reflects the player's real interaction target:
## dot only = nothing to use, ring = ready (E), dim red ring = blocked, and the
## ring fills while a hold-interaction is in progress. Corner brackets mark the target.
func _draw_crosshair() -> void:
	if player.in_vehicle != null or not player.input_enabled:
		return
	var c := size * 0.5
	var col := Color(1, 1, 1, 0.55)
	draw_circle(c, 1.8, col)
	if Weapons.is_gun(player.weapon_id):
		_draw_gun_reticle(c)
	if player.aiming:
		# aiming reticle: open cross with a gap, tinted gold when something can be used
		var aim_col := Color(1.0, 0.86, 0.35, 0.95) if player.target_state == 1 else Color(1, 1, 1, 0.9)
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + d * 7.0, c + d * 16.0, aim_col, 2.0)
		draw_arc(c, 22.0, 0.0, TAU, 40, Color(aim_col.r, aim_col.g, aim_col.b, 0.35), 1.5, true)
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


## Gun reticle: four ticks spaced by the live spread, red over a valid target, plus the hit tick.
func _draw_gun_reticle(c: Vector2) -> void:
	var fov := deg_to_rad(cam_rig.cam.fov) if cam_rig.cam != null else deg_to_rad(70.0)
	var px := tan(deg_to_rad(player.spread_deg())) / tan(fov * 0.5) * size.y * 0.5
	var gap := clampf(px, 4.0, 90.0)
	var col := Color(1.0, 0.3, 0.25, 0.95) if player.aim_over_target else Color(1, 1, 1, 0.8)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		draw_line(c + d * gap, c + d * (gap + 7.0), col, 2.0)
	if player.hit_marker_t > 0.0:
		var a := clampf(player.hit_marker_t / 0.2, 0.0, 1.0)
		var hc := Color(1.0, 0.82, 0.2, a) if player.hit_marker_down else Color(1, 1, 1, a)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + d * 6.0, c + d * 13.0, hc, 2.5)


## Radio plate, bottom-left. Always shown while driving (the dash display); on foot it appears for a few
## seconds when the station, frequency or volume changes and then fades away.
func _draw_radio() -> void:
	if radio == null or _radio_a < 0.02:
		return
	var driving := player.in_vehicle != null
	var sc := _sc(size)
	var r := radio_rect(size, driving)
	var a := _radio_a
	var fs := int((15 if driving else 13) * sc)
	var live := radio.state == RadioPlayer.State.PLAYING
	var on := radio.enabled
	draw_rect(r, Color(K.STEEL_900, 0.82 * a))
	draw_rect(Rect2(r.position, Vector2(3.0, r.size.y)), Color(K.GOLD if on else K.STEEL_500, a))
	var o := r.position + Vector2(14.0 * sc, 4.0 * sc + fs)
	var head := Color(K.GOLD_HI if on else K.STEEL_300, a)
	draw_string(K.bold_font(), o, "%s  %s" % [GameConfig.STATION_BRAND.to_upper(), GameConfig.STATION_CALL], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24, fs, head)
	var status := radio.status_text()
	var scol := Color(K.SNOW if live else (Color("#e8a070") if on else K.STEEL_300), a)
	draw_string(ThemeDB.fallback_font, o + Vector2(0, fs + 4), "%.1f MHz  %s" % [radio.frequency, status], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 110.0 * sc, fs, scol)
	var bars := int(round(radio.volume * 10.0))
	for i in 10:
		var bc := Color(K.SNOW, 0.9 * a) if (i < bars and on) else Color(K.SNOW, 0.18 * a)
		draw_rect(Rect2(Vector2(r.end.x - 84.0 * sc + i * 7.0 * sc, o.y + fs + 4 - 2 - i), Vector2(5.0 * sc, 3 + i)), bc)
	if driving:
		_hint_row(r.position + Vector2(10.0 * sc, r.size.y - 22.0 * sc), [["radio_toggle", "On/off"], [["radio_tune_down", "radio_tune_up"], "Tune"], [["radio_vol_down", "radio_vol_up"], "Vol"]], int(11 * sc), a * 0.9)


func _star(c: Vector2, r: float, col: Color, outline := Color(0, 0, 0, 0.8)) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var rad := r if i % 2 == 0 else r * 0.42
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * rad)
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, outline, 1.5)


## Wanted level, top-right. Stars are gold when steady; during PURSUIT they alternate police red / blue
## and the tag is solid red; SEARCHING (cops lost you) is amber with a countdown bar that only fills
## once you are actually hidden (EVADING). Fades out entirely at zero heat.
func _draw_heat() -> void:
	if _heat_a < 0.02:
		return
	var sc := _sc(size)
	var sr := safe_rect(size)
	var font := K.bold_font()
	var pursuit: bool = Wanted.state == Wanted.State.PURSUIT
	var step := 26.0 * sc
	var rad := 11.0 * sc
	var right := sr.end.x
	var tag := ""
	var tag_col := K.STEEL_300
	if Wanted.heat > 0:
		if pursuit:
			tag = "POLICE CHASE"
			tag_col = K.WANTED_RED
		elif Wanted.hidden_timer > 0.5:
			tag = "EVADING"
			tag_col = Color("#e8a84a")
		else:
			tag = "SEARCHING"
			tag_col = Color("#e8a84a")
	elif not Wanted.pending_reports.is_empty():
		tag = "WITNESS CALLING POLICE"
		tag_col = K.WANTED_RED
	var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * sc)).x
	var bw := maxf(step * GameConfig.MAX_HEAT + 24.0 * sc, tw + 28.0 * sc)
	var searching: bool = Wanted.heat > 0 and not pursuit and Wanted.hidden_timer > 0.5
	var box := Rect2(Vector2(right - bw, sr.position.y), Vector2(bw, (78.0 if searching else 64.0) * sc))
	draw_rect(box, Color(K.STEEL_900, 0.8 * _heat_a))
	draw_rect(Rect2(box.end.x - 3.0, box.position.y, 3.0, box.size.y), Color(tag_col, _heat_a))
	var flip := int(Time.get_ticks_msec() / 280.0) % 2 == 0
	for i in GameConfig.MAX_HEAT:
		var on := i < Wanted.heat
		var col := Color(K.GOLD_HI, _heat_a) if on else Color(K.STEEL_500, 0.7 * _heat_a)
		if on and pursuit:
			col = Color(K.WANTED_RED if (flip == (i % 2 == 0)) else K.WANTED_BLUE, _heat_a)
		if on and i == Wanted.heat - 1 and Time.get_ticks_msec() - _star_msec < 1600:
			col = Color(K.SNOW if flip else K.GOLD_HI, _heat_a)  # the newest star blinks
		_star(Vector2(box.end.x - 14.0 * sc - rad - (GameConfig.MAX_HEAT - 1 - i) * step, box.position.y + 8.0 * sc + rad), rad, col, Color(0, 0, 0, 0.8 * _heat_a))
	var ty := box.position.y + 8.0 * sc + rad * 2.0 + 8.0 * sc + 14.0 * sc
	draw_string(font, Vector2(box.position.x + 10.0 * sc, ty), tag, HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 24.0 * sc, int(14 * sc), Color(tag_col if tag_col != K.STEEL_300 else K.SNOW, _heat_a))
	if searching:
		var need := float(GameConfig.HIDE_TIME_TO_CLEAR[clampi(Wanted.heat, 1, GameConfig.HIDE_TIME_TO_CLEAR.size() - 1)])
		var bar := Rect2(box.position.x + 10.0 * sc, box.end.y - 10.0 * sc, box.size.x - 24.0 * sc, 4.0 * sc)
		draw_rect(bar, Color(K.STEEL_700, _heat_a))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(Wanted.hidden_timer / maxf(need, 1.0), 0.0, 1.0), bar.size.y)), Color(K.SNOW, _heat_a))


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


## Name of the shop the player is inside ("" outside). `game` can be set by tests.
var game: Node


func _interior_id() -> String:
	var g: Node = game if game != null else get_tree().current_scene
	if g == null:
		return ""
	var v: Variant = g.get("interior_id")
	return "" if v == null else str(v)


# ------------------------------------------------------------ minimap
## North-up, player-centred. The window shows ZOOM_HALF[zoom_index] metres each side of the
## player (the world is 816 m wide, so it scrolls); `[` and `]` zoom, L toggles the legend, M opens the full map.
## Everything below that is static is pure geometry shared with tests/minimap_town_test.gd.
const ZOOM_HALF := [55.0, 90.0, 160.0, 300.0]   # the last one is the St. Cloud to Rockville overview
const LABEL_MAX_HALF := 90.0                      # place names are hidden when zoomed out (they overlap)
const WHMH_MAST := Vector3(-39.0, 0.0, -14.0)    # radio mast on the station roof (world_builder _buildings)
const COL_LAND := Color(0.15, 0.19, 0.24, 0.94)      # cold steel ground
const COL_VOID := Color(0.03, 0.035, 0.045, 0.94)    # bandana black outside the world
const COL_WATER := Color(0.13, 0.27, 0.42)
const COL_ROAD := Color(0.5, 0.56, 0.63)
const COL_BRIDGE := Color(0.7, 0.74, 0.8)
const COL_MAST := Color(0.95, 0.35, 0.3)
const COL_PARK := Color(0.25, 0.7, 0.35)
const COL_GOAL := Color(0.95, 0.76, 0.25)

var zoom_index := 1
var show_legend := true
var show_labels := true


func _map_scale() -> float:
	return clampf(size.y / 720.0, 1.0, 1.5)


static func _sc(view: Vector2) -> float:
	return clampf(view.y / 720.0, 1.0, 1.5)


## The 5% title-safe rect every HUD block is placed inside.
static func safe_rect(view: Vector2) -> Rect2:
	var m := UiKit.safe_margins(view)
	return Rect2(m, view - m * 2.0)


## Minimap geometry for a viewport: square `rect` in the bottom-right of the safe rect, legend strip above it.
static func map_layout(view: Vector2) -> Dictionary:
	var sc := _sc(view)
	var ms := minf(MAP_SIZE * sc, view.x * 0.3)
	var sr := safe_rect(view)
	var rect := Rect2(sr.end - Vector2.ONE * ms, Vector2.ONE * ms)
	var lh := LEGEND_ROWS * LEGEND_ROW_H * ms / MAP_SIZE + 8.0
	return {"scale": ms / MAP_SIZE, "size": ms, "rect": rect,
		"legend": Rect2(rect.position.x, rect.position.y - lh - 2.0, ms, lh)}


static func _left_w(view: Vector2, base: float) -> float:
	return clampf(base * _sc(view), 200.0, view.x * 0.4)


## Screen-space boxes of the other bottom readouts, shared with the layout test. Bottom-left stack:
## weapon plate at the bottom; radio above it on foot, or at the bottom (larger) while driving.
static func badge_rect(view: Vector2) -> Rect2:
	var sc := _sc(view)
	var sr := safe_rect(view)
	var h := 50.0 * sc
	return Rect2(Vector2(sr.position.x, sr.end.y - h), Vector2(_left_w(view, 284.0), h))


static func radio_rect(view: Vector2, driving: bool) -> Rect2:
	var sc := _sc(view)
	var sr := safe_rect(view)
	if driving:
		var h := 74.0 * sc
		return Rect2(Vector2(sr.position.x, sr.end.y - h), Vector2(_left_w(view, 380.0), h))
	var b := badge_rect(view)
	var h2 := 46.0 * sc
	return Rect2(Vector2(sr.position.x, b.position.y - h2 - 8.0), Vector2(_left_w(view, 250.0), h2))


## Speed / gear plate, immediately left of the minimap, only while driving.
static func vehicle_rect(view: Vector2) -> Rect2:
	var sc := _sc(view)
	var m: Rect2 = map_layout(view)["rect"]
	var w := 230.0 * sc
	var h := 74.0 * sc
	return Rect2(Vector2(m.position.x - w - 14.0 * sc, m.end.y - h), Vector2(w, h))


## World (x, z) metres to minimap pixels for a window centred on `center` showing `half` metres each side.
static func world_to_map(world: Vector3, center: Vector3, half: float, rect: Rect2) -> Vector2:
	var k := rect.size.x / (half * 2.0)
	return rect.position + rect.size * 0.5 + Vector2(world.x - center.x, world.z - center.z) * k


static func map_to_world(p: Vector2, center: Vector3, half: float, rect: Rect2) -> Vector3:
	var k := rect.size.x / (half * 2.0)
	var d := (p - rect.position - rect.size * 0.5) / k
	return Vector3(center.x + d.x, 0.0, center.z + d.y)


static func pixels_per_metre(half: float, rect: Rect2) -> float:
	return rect.size.x / (half * 2.0)


## For a target point in map pixels: where to draw its icon and whether it is off the map. Off-map
## targets sit on the inset border along the line from the map centre; `angle` points outward.
static func edge_arrow(p: Vector2, rect: Rect2, inset: float) -> Dictionary:
	var inner := rect.grow(-inset)
	if inner.has_point(p):
		return {"off": false, "pos": p, "angle": 0.0}
	var c := rect.get_center()
	var d := p - c
	var k := minf(inner.size.x * 0.5 / maxf(absf(d.x), 0.0001), inner.size.y * 0.5 / maxf(absf(d.y), 0.0001))
	return {"off": true, "pos": c + d * k, "angle": d.angle()}


## Intersection of a world-space rect (already in pixels) with the minimap, or an empty Rect2.
static func clip_rect(r: Rect2, bounds: Rect2) -> Rect2:
	return r.intersection(bounds)


## Road network as world-space rects (x, z, w, d) from the constants that build it: the old 3x3
## grid, both east roads to the river and past it to their dead ends, and Benton Drive.
static func road_rects() -> Array[Rect2]:
	var w := WorldBuilder.ROAD_W
	var out: Array[Rect2] = []
	var len_v := WorldBuilder.Z_SOUTH - WorldBuilder.Z_NORTH
	for x: float in WorldBuilder.X_LINES:
		out.append(Rect2(x - w * 0.5, WorldBuilder.Z_NORTH, w, len_v))
	for z: float in WorldBuilder.Z_LINES:
		out.append(Rect2(-WorldBuilder.X_EDGE, z - w * 0.5, WorldBuilder.X_EDGE * 2.0, w))
	# Rockville run: Highway 23 west, the jog south, Main Street and Cross Street
	out.append(Rect2(TownLayout.HWY_JOG_X - w * 0.5, minf(TownLayout.HWY_Z, TownLayout.ROCKVILLE_Z) - w * 0.5, w, absf(TownLayout.ROCKVILLE_Z - TownLayout.HWY_Z) + w))
	out.append(Rect2(TownLayout.HWY_JOG_X, TownLayout.HWY_Z - w * 0.5, -WorldBuilder.X_EDGE - TownLayout.HWY_JOG_X, w))
	out.append(Rect2(TownLayout.ROCKVILLE_X_WEST, TownLayout.ROCKVILLE_Z - w * 0.5, TownLayout.ROCKVILLE_X_EAST - TownLayout.ROCKVILLE_X_WEST, w))
	out.append(Rect2(TownLayout.ROCKVILLE_CROSS_X - w * 0.5, -50.0, w, 108.0))
	for z: float in TownLayout.EAST_ROAD_Z:
		out.append(Rect2(90.0, z - w * 0.5, TownLayout.RIVER_X0 - 90.0, w))
		out.append(Rect2(TownLayout.RIVER_X1, z - w * 0.5, TownLayout.EAST_END_X + 5.0 - TownLayout.RIVER_X1, w))
	out.append(Rect2(TownLayout.BENTON_X - w * 0.5, TownLayout.BENTON_Z0, w, TownLayout.BENTON_Z1 - TownLayout.BENTON_Z0))
	out.append_array(SouthMetro.road_rects())
	out.append_array(SouthMetro.runway_rects())
	return out


## River as world rects: the north-south run (off the north wall) plus the south strip that turns into it.
static func water_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	out.append(Rect2(TownLayout.RIVER_X0, TownLayout.Z_MIN, TownLayout.RIVER_X1 - TownLayout.RIVER_X0, TownLayout.Z_MAX - TownLayout.Z_MIN))
	out.append(Rect2(TownLayout.X_MIN, TownLayout.SOUTH_RIVER_Z, TownLayout.RIVER_X1 - TownLayout.X_MIN, TownLayout.Z_MAX - TownLayout.SOUTH_RIVER_Z))
	out.append_array(SouthMetro.water_rects())
	return out


static func bridge_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for bz: float in TownLayout.BRIDGE_Z:
		out.append(Rect2(TownLayout.RIVER_X0 - 3.0, bz - TownLayout.BRIDGE_HALF_W, TownLayout.RIVER_X1 - TownLayout.RIVER_X0 + 6.0, TownLayout.BRIDGE_HALF_W * 2.0))
	return out


static func world_rect() -> Rect2:
	return Rect2(TownLayout.X_MIN, TownLayout.Z_MIN, SouthMetro.STC.end.x - TownLayout.X_MIN, SouthMetro.METRO.end.y - TownLayout.Z_MIN)


## Landmarks drawn on the minimap: MapMarkers.landmark_defs() (also the 3D labels) plus the mast.
static func landmarks() -> Array:
	var out: Array = [{"id": "mast", "name": "WHMH", "pos": WHMH_MAST, "kind": "mast"}]
	out.append_array(MapMarkers.landmark_defs())
	return out


## Landmark id under a screen point (within `radius` px), or "" (nothing / outside the map).
static func pick_landmark(pt: Vector2, center: Vector3, half: float, rect: Rect2, radius := 8.0) -> String:
	if not rect.has_point(pt):
		return ""
	var best := ""
	var best_d := radius
	for lm: Dictionary in landmarks():
		var d := world_to_map(lm["pos"], center, half, rect).distance_to(pt)
		if d <= best_d:
			best_d = d
			best = lm["id"]
	return best


## Objectives that get an edge arrow when off the map: [world position, colour, label]
func _arrow_targets() -> Array:
	var out: Array = [[WHMH_MAST, COL_MAST, "WHMH"], [TownLayout.THE_CLEARING, COL_PARK, "CLEARING"], [TownLayout.STONEYS_LOT, Color(0.95, 0.5, 0.75), "STONEY'S"]]
	var tp: Variant = Missions.target_position()
	if tp != null:
		out.append([tp, COL_GOAL, ""])
	return out


func _view_center() -> Vector3:
	return player.in_vehicle.global_position if player.in_vehicle != null else player.global_position


func _text(font: Font, p: Vector2, s: String, size_px: int, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(font, p, s, align, width, size_px, 3, Color(0, 0, 0, 0.85))
	draw_string(font, p, s, align, width, size_px, col)


func _fill(r: Rect2, bounds: Rect2, col: Color) -> void:
	var c := clip_rect(r, bounds)
	if c.size.x > 0.0 and c.size.y > 0.0:
		draw_rect(c, col)


func _fill_world(wr: Rect2, center: Vector3, half: float, bounds: Rect2, col: Color) -> void:
	var a := world_to_map(Vector3(wr.position.x, 0, wr.position.y), center, half, bounds)
	var k := pixels_per_metre(half, bounds)
	_fill(Rect2(a, wr.size * k), bounds, col)


func _draw_minimap() -> void:
	var lay := map_layout(size)
	var rect: Rect2 = lay["rect"]
	var ms: float = lay["size"]
	var sc: float = lay["scale"]
	var o := rect.position
	var font := ThemeDB.fallback_font
	var inside := _interior_id()
	if inside != "":
		var b: Dictionary = GameConfig.BUILDINGS.get(inside, {})
		draw_rect(rect, Color(K.STEEL_900, 0.9))
		_map_frame(rect, sc)
		draw_string(K.bold_font(), o + Vector2(8, ms * 0.45), str(b.get("name", "Inside")), HORIZONTAL_ALIGNMENT_CENTER, ms - 16, int(16 * sc), K.GOLD_HI)
		var g := InputGlyphs.glyph("interact")
		var gw := _cap(o + Vector2(ms * 0.5 - 40.0 * sc, ms * 0.45 + 12.0 * sc), g, int(12 * sc))
		draw_string(font, o + Vector2(ms * 0.5 - 40.0 * sc + gw + 6.0, ms * 0.45 + 12.0 * sc + 14.0 * sc), "Leave", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * sc), K.STEEL_200)
		return
	var half: float = ZOOM_HALF[zoom_index]
	var ctr := _view_center()
	var k := pixels_per_metre(half, rect)
	draw_rect(rect, COL_VOID)
	_fill_world(world_rect(), ctr, half, rect, COL_LAND)
	for wr in water_rects():
		_fill_world(wr, ctr, half, rect, COL_WATER)
	for rr in road_rects():
		_fill_world(rr, ctr, half, rect, COL_ROAD)
	for br in bridge_rects():
		_fill_world(br, ctr, half, rect, COL_BRIDGE)
		_fill_world(Rect2(br.position.x, br.position.y + br.size.y * 0.5 - 0.4, br.size.x, 0.8), ctr, half, rect, Color(0.9, 0.75, 0.2))
	var inner := rect.grow(-3.0)
	# fixed landmarks: home / garage / safehouse
	_diamond_icon(_pt_in(GameConfig.loc("johnny_home"), ctr, half, rect), 4.0 * sc, Color(0.75, 0.45, 0.95), inner)
	_square_icon(_pt_in(GameConfig.loc("garage_fence"), ctr, half, rect), 3.5 * sc, Color(0.95, 0.6, 0.15), inner)
	var sp := _pt_in(GameConfig.loc("safehouse"), ctr, half, rect)
	if inner.has_point(sp):
		draw_circle(sp, 3.0 * sc, Color(0.2, 0.55, 0.9))
		draw_arc(sp, 3.0 * sc, 0, TAU, 12, Color(1, 1, 1), 1.0)
	if WorldBuilder.story_interiors:
		var hp := _pt_in(GameConfig.loc("aaron_home"), ctr, half, rect)
		if inner.has_point(hp):
			_square_icon(hp + Vector2(0, 1.5 * sc), 3.0 * sc, Color(0.95, 0.75, 0.25))
			draw_colored_polygon(PackedVector2Array([hp + Vector2(-5, -1.5) * sc, hp + Vector2(0, -6.5) * sc, hp + Vector2(5, -1.5) * sc]), Color(0.85, 0.3, 0.2))
			draw_string(font, hp + Vector2(6, 3) * sc, "Home", HORIZONTAL_ALIGNMENT_LEFT, -1, int(10 * sc), Color(1, 1, 1))
	# town landmarks: mast, park, bridges, Benton Drive, east-bank spots
	for lm: Dictionary in landmarks():
		_draw_landmark(lm, ctr, half, rect, sc, font)
	# shops by kind
	for id in GameConfig.BUILDINGS:
		var b: Dictionary = GameConfig.BUILDINGS[id]
		var p := _pt_in(b["door"] as Vector3, ctr, half, rect)
		if not inner.has_point(p):
			continue
		var col: Color = MapMarkers.KIND_COLOR.get(b.get("kind", ""), Color.WHITE)
		if b.get("kind", "") == "guns":
			_square_icon(p, 4.0 * sc, col, inner)
		else:
			draw_circle(p, 4.0 * sc, col)
			draw_arc(p, 4.0 * sc, 0, TAU, 12, Color(0, 0, 0, 0.8), 1.0)
	var flash := int(Time.get_ticks_msec() / 300.0) % 2 == 0
	var hot: bool = Wanted.heat > 0
	if hot and Wanted.state == Wanted.State.SEARCH:
		_draw_search_circle(_pt_in(Wanted.last_known_pos, ctr, half, rect), Wanted.search_radius() * k, inner, flash)
	for h in get_tree().get_nodes_in_group("police_air"):
		var hp := _pt_in((h as Node3D).global_position, ctr, half, rect)
		if inner.has_point(hp):
			draw_circle(hp, 3.5 * sc, Color(0.3, 0.55, 1.0) if flash else Color(1.0, 0.25, 0.2))
			draw_line(hp + Vector2(-6, 0) * sc, hp + Vector2(6, 0) * sc, Color(1, 1, 1), 1.0)
	for u in get_tree().get_nodes_in_group("police_units"):
		var up := _pt_in((u as Node3D).global_position, ctr, half, rect)
		if not inner.has_point(up):
			continue
		draw_circle(up, 3.0 * sc, Color(0.95, 0.1, 0.15) if (not hot or flash) else Color(0.95, 0.1, 0.15, 0.25))
	if oz != null and oz.mode != DogCompanion.Mode.IN_CAR:
		var oz_p := _pt_in(oz.global_position, ctr, half, rect)
		if inner.has_point(oz_p):
			draw_circle(oz_p, 2.5 * sc, Color(0.85, 0.7, 0.45))
	# off-map arrows (WHMH, The Clearing, current objective); on-map objective is a diamond
	for t in _arrow_targets():
		var tw: Vector3 = t[0]
		var e := edge_arrow(_pt_in(tw, ctr, half, rect), rect, 7.0 * sc)
		if e["off"]:
			_arrow_icon(e["pos"], e["angle"], 6.0 * sc, t[1])
			if t[2] == "" and show_labels:
				var dist := int(Vector2(tw.x - ctr.x, tw.z - ctr.z).length())
				var lp: Vector2 = (e["pos"] as Vector2).lerp(rect.get_center(), 0.28)
				_text(font, lp + Vector2(-20, 4), "%d m" % dist, int(9 * sc), Color(1, 1, 1), 40.0, HORIZONTAL_ALIGNMENT_CENTER)
		elif t[2] == "":
			_diamond_icon(e["pos"], 6.0 * sc, COL_GOAL, rect.grow(-2.0))
	var yaw: float = player.in_vehicle.rotation.y if player.in_vehicle else (player.flying.rotation.y if player.flying else player.model.rotation.y)
	var c := rect.get_center()
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	draw_colored_polygon(PackedVector2Array([c + fwd * 7.0 * sc, c - fwd * 4.0 * sc + side * 4.0 * sc, c - fwd * 4.0 * sc - side * 4.0 * sc]), Color(1, 1, 1))
	_map_frame(rect, sc)
	# north indicator (map is north-up) and scale bar
	draw_rect(Rect2(o + Vector2(ms * 0.5 - 8, 3), Vector2(16, 16)), Color(K.STEEL_900, 0.85))
	draw_string(K.bold_font(), o + Vector2(ms * 0.5 - 8, 16), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 12, K.GOLD_HI)
	var bar_m := 20.0
	var bar := Vector2(o.x + 6.0, o.y + ms - 8.0)
	draw_line(bar, bar + Vector2(bar_m * k, 0), Color(0, 0, 0, 0.85), 2.0)
	_text(font, bar + Vector2(bar_m * k + 4.0, 4.0), "%d m" % int(bar_m), int(8 * sc + 1), Color(1, 1, 1))
	if show_legend:
		_draw_legend(lay, font)


## The area police are sweeping, clipped to the map. Leaving it unseen cools heat faster.
func _draw_search_circle(c: Vector2, r: float, inner: Rect2, flash: bool) -> void:
	var poly := PackedVector2Array()
	for i in 40:
		poly.append(c + Vector2.from_angle(TAU * i / 40.0) * r)
	var box := PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)])
	for part in Geometry2D.intersect_polygons(poly, box):
		if Geometry2D.triangulate_polygon(part).is_empty():
			continue
		draw_colored_polygon(part, Color(0.9, 0.2, 0.2, 0.16 if flash else 0.1))
	for i in 40:
		if inner.has_point(poly[i]) and inner.has_point(poly[(i + 1) % 40]):
			draw_line(poly[i], poly[(i + 1) % 40], Color(1.0, 0.4, 0.35, 0.9), 1.5)


## Steel frame with gold corner ticks (the sign-post look of the menus).
func _map_frame(rect: Rect2, sc: float) -> void:
	draw_rect(rect, K.STEEL_500, false, 2.0)
	draw_rect(rect.grow(1.0), Color(0, 0, 0, 0.85), false, 1.0)
	var t := 9.0 * sc
	for cn in [[rect.position, Vector2(1, 1)], [Vector2(rect.end.x, rect.position.y), Vector2(-1, 1)], [Vector2(rect.position.x, rect.end.y), Vector2(1, -1)], [rect.end, Vector2(-1, -1)]]:
		var p: Vector2 = cn[0]
		var d: Vector2 = cn[1]
		draw_line(p, p + Vector2(t * d.x, 0), K.GOLD, 2.0)
		draw_line(p, p + Vector2(0, t * d.y), K.GOLD, 2.0)


func _pt_in(world: Vector3, ctr: Vector3, half: float, rect: Rect2) -> Vector2:
	return world_to_map(world, ctr, half, rect)


func _draw_landmark(lm: Dictionary, ctr: Vector3, half: float, rect: Rect2, sc: float, font: Font) -> void:
	var p := world_to_map(lm["pos"], ctr, half, rect)
	var inner := rect.grow(-3.0)
	if not inner.has_point(p):
		return
	var kind: String = lm["kind"]
	var label := ""
	match kind:
		"mast":
			# lattice mast: stem with a red beacon and two arms
			draw_line(p + Vector2(0, 6 * sc), p + Vector2(0, -6 * sc), Color(0.2, 0.2, 0.25), 2.0)
			draw_line(p + Vector2(-4 * sc, -2 * sc), p + Vector2(4 * sc, -2 * sc), Color(0.2, 0.2, 0.25), 1.5)
			draw_circle(p + Vector2(0, -7 * sc), 2.4 * sc, COL_MAST)
			label = "WHMH"
		"park":
			draw_circle(p, 4.0 * sc, COL_PARK)
			draw_arc(p, 4.0 * sc, 0, TAU, 12, Color(0, 0, 0, 0.8), 1.0)
			label = lm["name"] if lm["id"] == "clearing" else ""
		"bridge":
			label = lm["name"]
		"road":
			label = lm["name"]
		"bus":
			_square_icon(p, 2.8 * sc, Color(0.3, 0.55, 0.95), inner)
		"tower":
			draw_circle(p, 3.0 * sc, Color(0.55, 0.58, 0.65))
			draw_arc(p, 3.0 * sc, 0, TAU, 12, Color(0, 0, 0, 0.8), 1.0)
		"shop":
			_square_icon(p, 2.8 * sc, Color(0.95, 0.5, 0.75), inner)
			label = lm["name"] if lm["id"] != "stoneys" else "STONEY'S"
		"air", "place":
			_square_icon(p, 3.0 * sc, lm.get("color", Color(0.85, 0.88, 0.95)), inner)
			label = lm["name"]
		"stop":
			_square_icon(p, 2.8 * sc, Color(0.95, 0.75, 0.3), inner)
			label = lm["name"]
		"parking":
			_square_icon(p, 2.8 * sc, Color(0.45, 0.5, 0.58), inner)
			_text(font, p + Vector2(-3, 3), "P", int(7 * sc + 1), Color.WHITE)
	if label != "" and show_labels and (kind == "mast" or half <= LABEL_MAX_HALF):
		var fs := int(10 * sc + 1)
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var lp := p + Vector2(-w * 0.5, (-9.0 if kind == "mast" else 12.0) * sc)
		lp.x = clampf(lp.x, rect.position.x + 3.0, rect.end.x - w - 3.0)
		lp.y = clampf(lp.y, rect.position.y + 24.0 * sc, rect.end.y - 14.0 * sc)
		_text(font, lp, label, fs, Color(1, 1, 1) if kind != "road" else Color(0.9, 0.9, 1.0))


const LEGEND_ROWS := 3
const LEGEND_ROW_H := 17.0
# Only the icons that have no name printed on the map itself (mast, parks and bridges are labelled there).
const LEGEND_ITEMS := [
	["Goal", Color(1, 0.85, 0.2)], ["Home", Color(0.75, 0.45, 0.95)], ["Cops", Color(0.95, 0.1, 0.15)],
	["Shop", Color(0.4, 0.9, 0.4)], ["Guns", Color(1.0, 0.45, 0.2)], ["Safe", Color(0.2, 0.55, 0.9)],
	["Garage", Color(0.95, 0.6, 0.15)], ["Stoney's", Color(0.95, 0.5, 0.75)], ["Parking", Color(0.45, 0.5, 0.58)],
]


func _draw_legend(lay: Dictionary, font: Font) -> void:
	var lg: Rect2 = lay["legend"]
	var sc: float = lay["scale"]
	var ms: float = lay["size"]
	var fs := int(roundf(11.0 * sc))
	var sw := roundf(8.0 * sc)
	draw_rect(lg, Color(K.STEEL_900, 0.9))
	for i in LEGEND_ITEMS.size():
		var lx: float = lg.position.x + 4.0 + ms * [0.0, 0.30, 0.65][i % 3]   # middle column holds the long name
		var ly := lg.position.y + 4.0 + (i / 3 + 0.75) * LEGEND_ROW_H * sc
		var it: Array = LEGEND_ITEMS[i]
		draw_rect(Rect2(lx, ly - sw - 0.5, sw, sw), it[1])
		draw_string(font, Vector2(lx + sw + 3.0, ly), it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
	_text(font, Vector2(lg.position.x, lg.position.y - 4.0), "M map   L legend   [ ] zoom", int(roundf(11.0 * sc)), Color(1, 1, 1, 0.95), ms, HORIZONTAL_ALIGNMENT_RIGHT)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_L:
			show_legend = not show_legend
			show_labels = show_legend
		elif event.keycode == KEY_BRACKETLEFT:
			zoom_index = maxi(zoom_index - 1, 0)
		elif event.keycode == KEY_BRACKETRIGHT:
			zoom_index = mini(zoom_index + 1, ZOOM_HALF.size() - 1)


func _diamond_icon(p: Vector2, r: float, col: Color, bounds := Rect2()) -> void:
	if bounds.size != Vector2.ZERO and not bounds.has_point(p):
		return
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	draw_colored_polygon(pts, col)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0, 0, 0, 0.85), 1.5)


func _square_icon(p: Vector2, r: float, col: Color, bounds := Rect2()) -> void:
	if bounds.size != Vector2.ZERO and not bounds.has_point(p):
		return
	draw_rect(Rect2(p - Vector2.ONE * r, Vector2.ONE * r * 2.0), col)
	draw_rect(Rect2(p - Vector2.ONE * r, Vector2.ONE * r * 2.0), Color(0, 0, 0, 0.85), false, 1.5)


## Arrowhead at `p` pointing along `angle` (radians, screen space).
func _arrow_icon(p: Vector2, angle: float, r: float, col: Color) -> void:
	var f := Vector2.from_angle(angle)
	var s := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([p + f * r, p - f * r * 0.7 + s * r * 0.8, p - f * r * 0.2, p - f * r * 0.7 - s * r * 0.8])
	draw_colored_polygon(pts, col)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0, 0, 0, 0.85), 1.5)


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


## Equipped weapon plate: only for guns, or for a few seconds after switching. Ammo is the focus number
## (amber when low, red when empty). The story game has no magazines or reload, so there is no reload state;
## the control hints show the real bindings for a few seconds after equipping.
func _draw_weapon_badge() -> void:
	if _wpn_a < 0.02:
		return
	var id := player.weapon_id
	var ammo := player.ammo_of(id)
	var sc := _sc(size)
	var r := badge_rect(size)
	var a := _wpn_a
	var gun := Weapons.is_gun(id)
	draw_rect(r, Color(K.STEEL_900, 0.82 * a))
	var accent: Color = Weapons.DEFS[id]["color"] if Weapons.DEFS.has(id) else K.GOLD
	draw_rect(Rect2(r.position, Vector2(3.0, r.size.y)), Color(accent, a))
	draw_rect(r, Color(0, 0, 0, 0.5 * a), false, 1.0)
	var fs := int(15 * sc)
	draw_string(K.bold_font(), r.position + Vector2(14.0 * sc, 6.0 * sc + fs), Weapons.label(id).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 96.0 * sc, fs, Color(K.SNOW, a))
	if gun and ammo >= 0:
		var low := ammo <= 3
		var col := K.DANGER if ammo == 0 else (Color("#e8a84a") if low else K.GOLD_HI)
		var txt := "EMPTY" if ammo == 0 else player.gun.ammo_text(id)
		draw_string(K.display_font(), r.position + Vector2(0, 8.0 * sc + fs * 1.45), txt, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 12.0 * sc, int(22 * sc), Color(col, a))
	if gun and ammo == 0:
		draw_string(ThemeDB.fallback_font, r.position + Vector2(14.0 * sc, r.size.y - 7.0 * sc), "Buy ammo at the gun counter", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0 * sc, int(12 * sc), Color(K.STEEL_200, a))
	elif _wpn_t < 6.0:
		_hint_row(r.position + Vector2(12.0 * sc, r.size.y - 21.0 * sc), [["attack", "Attack"], ["weapon_wheel", "Wheel"]], int(11 * sc), a * clampf(6.0 - _wpn_t, 0.0, 1.0))


## Flight readout, in the speed plate's place: airspeed, height, throttle, and the stall warning.
## Under the canopy it shows height and sink, which is what decides whether he lands on his feet.
func _draw_flight() -> void:
	if _air_a < 0.02:
		return
	var craft: Aircraft = player.flying
	var under_chute: bool = player.chute != null and player.chute.active
	if craft == null and not under_chute:
		return
	var sc := _sc(size)
	var r := vehicle_rect(size)
	var a := _air_a
	var stalled: bool = craft != null and craft.stalling()
	var sinking: bool = under_chute and player.chute.opened and player.global_position.y < 12.0 and not player.chute.soft_landing()
	var warn := stalled or sinking
	draw_rect(r, Color(K.STEEL_900, 0.82 * a))
	draw_rect(Rect2(r.position, Vector2(3.0, r.size.y)), Color(K.WANTED_RED if warn else K.GOLD, a))
	draw_rect(r, Color(0, 0, 0, 0.5 * a), false, 1.0)
	var alt := int(round(maxf(0.0, player.global_position.y)))
	var speed: float = absf(craft.speed) if craft != null else Vector2(player.velocity.x, player.velocity.z).length()
	draw_string(K.display_font(), r.position + Vector2(0, 42.0 * sc), str(int(round(speed * 2.23694))), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 52.0 * sc, int(40 * sc), Color(K.SNOW, a))
	draw_string(K.bold_font(), r.position + Vector2(r.size.x - 46.0 * sc, 42.0 * sc), "MPH", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * sc), Color(K.STEEL_300, a))
	draw_string(K.bold_font(), r.position + Vector2(14.0 * sc, 20.0 * sc), "ALT  %d M" % alt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * sc), Color(K.GOLD_HI, a))
	var note := "CHUTE"
	if craft != null:
		note = "HULL %d%%" % int(ceil(maxf(craft.hp, 0.0))) if craft.hp < 99.5 else ("ROTOR" if craft.kind == "heli" else "THROTTLE %d%%" % int(round(craft.throttle * 100.0)))
	if warn:
		note = "STALL - SHIFT" if stalled else "BRAKE - S"
	draw_string(K.bold_font() if warn else ThemeDB.fallback_font, r.position + Vector2(14.0 * sc, r.size.y - 18.0 * sc), note, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0 * sc, int(11 * sc), Color(K.WANTED_RED.lightened(0.3) if warn else K.STEEL_200, a))
	if craft != null and craft.kind == "plane":
		var bar := Rect2(r.position + Vector2(14.0 * sc, r.size.y - 12.0 * sc), Vector2(r.size.x - 26.0 * sc, 4.0 * sc))
		draw_rect(bar, Color(K.STEEL_700, a))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * craft.throttle, bar.size.y)), Color(K.GOLD, a))


## Speed (mph) and gear, only while driving. Cars here have no fuel model, so none is shown.
func _draw_vehicle() -> void:
	if _veh_a < 0.02 or player.in_vehicle == null:
		return
	var v: Vehicle = player.in_vehicle
	var sc := _sc(size)
	var r := vehicle_rect(size)
	var a := _veh_a
	draw_rect(r, Color(K.STEEL_900, 0.82 * a))
	draw_rect(Rect2(r.position, Vector2(3.0, r.size.y)), Color(K.GOLD, a))
	draw_rect(r, Color(0, 0, 0, 0.5 * a), false, 1.0)
	var mph := int(round(absf(v.speed) * 2.23694))
	draw_string(K.display_font(), r.position + Vector2(0, 42.0 * sc), str(mph), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 52.0 * sc, int(40 * sc), Color(K.SNOW, a))
	draw_string(K.bold_font(), r.position + Vector2(r.size.x - 46.0 * sc, 42.0 * sc), "MPH", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * sc), Color(K.STEEL_300, a))
	var gear := "R" if v.speed < -0.5 else ("N" if absf(v.speed) < 0.4 else str(v._gear + 1))
	draw_string(K.bold_font(), r.position + Vector2(14.0 * sc, 20.0 * sc), "GEAR  " + gear, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * sc), Color(K.GOLD_HI, a))
	var bar := Rect2(r.position + Vector2(14.0 * sc, r.size.y - 12.0 * sc), Vector2(r.size.x - 26.0 * sc, 4.0 * sc))
	draw_rect(bar, Color(K.STEEL_700, a))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(absf(v.speed) / 30.0, 0.0, 1.0), bar.size.y)), Color(K.GOLD, a))
	draw_string(ThemeDB.fallback_font, r.position + Vector2(14.0 * sc, 37.0 * sc), str(v.display_name), HORIZONTAL_ALIGNMENT_LEFT, 74.0 * sc, int(11 * sc), Color(K.STEEL_200, a))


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
		var col := Color(K.STEEL_800, 0.9)
		if hot:
			col = Color(K.GOLD, 0.95) if owned else Color(K.DANGER, 0.8)
		elif equipped:
			col = Color(K.STEEL_500, 0.92)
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
		var tcol := K.BANDANA if hot and owned else (Color.WHITE if owned else Color(1, 1, 1, 0.4))
		var words := Weapons.label(id).split(" ", false, 1)
		var lw := (outer - inner) * 1.05
		var y := -fs * 0.7 * (words.size() - 1) - 2.0
		draw_string(font, lp + Vector2(-lw * 0.5, y), "%d  %s" % [i + 1, words[0]], HORIZONTAL_ALIGNMENT_CENTER, lw, fs, tcol)
		if words.size() > 1:
			y += fs * 1.1
			draw_string(font, lp + Vector2(-lw * 0.5, y), words[1], HORIZONTAL_ALIGNMENT_CENTER, lw, fs, tcol)
		var sub := "always ready" if id == Weapons.FISTS else ("x%d" % player.ammo_of(id) if owned else "not owned")
		draw_string(font, lp + Vector2(-lw * 0.5, y + fs), sub, HORIZONTAL_ALIGNMENT_CENTER, lw, int(fs * 0.78), tcol)
	draw_circle(c, inner * 0.96, Color(K.BANDANA, 0.94))
	var hid: String = Weapons.ORDER[player.wheel_hover]
	var def: Dictionary = Weapons.DEFS[hid]
	draw_string(font, c + Vector2(-inner, -2), Weapons.label(hid), HORIZONTAL_ALIGNMENT_CENTER, inner * 2.0, fs, K.GOLD_HI)
	draw_string(font, c + Vector2(-inner, fs), str(def["desc"]), HORIZONTAL_ALIGNMENT_CENTER, inner * 2.0, int(fs * 0.75), Color(1, 1, 1, 0.7))
	draw_string(font, c + Vector2(-outer * 1.25, outer + fs * 2.0), "Release Tab: equip      Esc / right mouse: cancel      1-%d: quick pick" % n, HORIZONTAL_ALIGNMENT_CENTER, outer * 2.5, int(fs * 0.8), Color(1, 1, 1, 0.75))
	if player.wheel_vec.length() > 2.0:
		draw_line(c, c + player.wheel_vec.limit_length(inner * 0.9), Color(1, 1, 1, 0.8), 2.0)
