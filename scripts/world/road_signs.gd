extends RefCounted
## Real sign shapes on posts with bases, built from the Blender models in MetroKit. `yaw` is the way the
## face looks: 0 faces south (+z), PI north, PI/2 east, -PI/2 west. Every post is solid to a walker.

const Kit := preload("res://scripts/world/metro_kit.gd")
const Solids := preload("res://scripts/world/sign_solids.gd")
const WHITE := Color(0.97, 0.97, 0.94)
const INK := Color(0.06, 0.06, 0.08)


static func _post(kit: Kit, pos: Vector3, height: float, yaw: float) -> void:
	kit.put("post", pos, yaw, Kit.NEAR, Color.WHITE, Vector3(1, height, 1))
	kit.put("post_base", pos, yaw, Kit.TINY)
	Solids.add(kit.wb, pos + Vector3(0, 1.2, 0), Vector3(0.24, 2.4, 0.24))


static func _face(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


static func _text(kit: Kit, text: String, at: Vector3, size: float, color: Color, yaw: float, far := 70.0) -> void:
	var l := kit.label(text, at + _face(yaw) * 0.05, size, color, yaw, far)
	l.outline_size = 0


static func stop(kit: Kit, pos: Vector3, yaw: float) -> void:
	_post(kit, pos, 2.1, yaw)
	kit.put("sign_stop", pos + Vector3(0, 2.45, 0), yaw, Kit.NEAR)
	_text(kit, "STOP", pos + Vector3(0, 2.45, 0), 0.3, WHITE, yaw)


static func yield_sign(kit: Kit, pos: Vector3, yaw: float) -> void:
	_post(kit, pos, 2.1, yaw)
	kit.put("sign_yield", pos + Vector3(0, 2.45, 0), yaw, Kit.NEAR)
	_text(kit, "YIELD", pos + Vector3(0, 2.62, 0), 0.17, INK, yaw)


static func speed(kit: Kit, pos: Vector3, yaw: float, limit: int) -> void:
	_post(kit, pos, 2.1, yaw)
	kit.put("sign_speed", pos + Vector3(0, 2.45, 0), yaw, Kit.NEAR)
	_text(kit, "SPEED\nLIMIT", pos + Vector3(0, 2.64, 0), 0.13, INK, yaw)
	_text(kit, str(limit), pos + Vector3(0, 2.3, 0), 0.34, INK, yaw)


## Route marker: kind "mn", "us" or "i"; `tab` is a small direction plate above it ("NORTH", "WEST"...).
static func route(kit: Kit, pos: Vector3, yaw: float, kind: String, number: int, tab := "") -> void:
	_post(kit, pos, 2.2, yaw)
	var at := pos + Vector3(0, 2.6, 0)
	kit.put("shield_" + kind, at, yaw, Kit.MID)
	var ink := INK if kind == "us" else WHITE
	_text(kit, str(number), at - Vector3(0, 0.12 if kind == "mn" else 0.05, 0), 0.4, ink, yaw, 110.0)
	if tab != "":
		kit.put("guide", at + Vector3(0, 0.62, 0), yaw, Kit.NEAR, Color.WHITE, Vector3(0.86, 0.28, 1))
		_text(kit, tab, at + Vector3(0, 0.62, 0), 0.17, WHITE, yaw)


## Street-name blades at a corner: `ew` names the road running east-west, `ns` the one running north-south.
static func street(kit: Kit, pos: Vector3, ew: String, ns: String) -> void:
	_post(kit, pos, 3.1, 0.0)
	for side in [[ew, 3.3, 0.0], [ns, 3.65, PI * 0.5]]:
		if side[0] == "":
			continue
		var yaw: float = side[2]
		kit.put("blade", pos + Vector3(0, side[1], 0), yaw, Kit.NEAR)
		for flip: float in [0.0, PI]:
			_text(kit, side[0], pos + Vector3(0, side[1], 0), minf(0.19, 2.0 / maxf(1.0, str(side[0]).length())), WHITE, yaw + flip, 55.0)


## Green guide board on two posts (or hung from an overhead gantry when `span` > 0).
static func guide(kit: Kit, pos: Vector3, yaw: float, text: String, w: float, h := 1.8, span := 0.0, color := Color.WHITE) -> void:
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var y := 6.2 if span > 0.0 else 2.3 + h * 0.5
	var back := _face(yaw) * -0.14
	for sx: float in [-1.0, 1.0]:
		var off: float = span * 0.5 if span > 0.0 else w * 0.38
		var at := pos + side * off * sx + back
		var tall := y + h * 0.5 if span > 0.0 else y
		kit.put("post", at, yaw, Kit.MID, Color.WHITE, Vector3(2.2 if span > 0.0 else 1.5, tall, 2.2 if span > 0.0 else 1.5))
		kit.put("post_base", at, yaw, Kit.NEAR, Color.WHITE, Vector3(1.4, 1.4, 1.4))
		Solids.add(kit.wb, at + Vector3(0, 1.4, 0), Vector3(0.32, 2.8, 0.32), yaw, true)
	if span > 0.0:
		kit.slab(pos + Vector3(0, y + h * 0.5, 0) + back, Vector3(span, 0.18, 0.18), Color(0.4, 0.42, 0.46), Kit.MID, false, yaw)
	kit.put("guide", pos + Vector3(0, y, 0), yaw, Kit.MID, color, Vector3(w, h, 1))
	var l := kit.fit_label(text, pos + Vector3(0, y, 0) + _face(yaw) * 0.05, w * 0.9, h * 0.85, WHITE, yaw, 160.0)
	l.outline_size = 0
