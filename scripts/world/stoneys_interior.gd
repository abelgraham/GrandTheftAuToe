class_name StoneysInterior
extends RefCounted
## Dressing for Stoney's Bar and Grill (owner: Cheeto) inside a WalkInBuilding. Local frame: +Z is the
## door/street side, -Z the back wall. The anchors it adds are read by game.gd to place interactables.

const COUNTER_Z := -2.6
const STOOL_XS := [-2.4, -0.8, 0.8, 2.4]
const STOOL_Z := -1.6
const WOOD := Color(0.42, 0.26, 0.14)
const Kit := preload("res://scripts/gfx/furniture_kit.gd")


static func build(b: WalkInBuilding) -> void:
	var d := b.size.y
	var w := b.size.x
	var f := Kit.new()
	# bar counter (solid) with a brass rail and a lit top
	b.collider(Vector3(0, 0.55, COUNTER_Z), Vector3(7.4, 1.1, 0.95))
	for i in 7:
		var cx := -3.7 + (i + 0.5) * 7.4 / 7.0
		f.put("counter_body", Vector3(cx, 0, COUNTER_Z), 0.0, Vector3(7.4 / 7.0, 1, 1), WOOD.lightened(0.08))
		f.put("counter_top", Vector3(-3.8 + (i + 0.5) * 7.6 / 7.0, 1.1, COUNTER_Z), 0.0, Vector3(7.6 / 7.0, 1, 1.02), Color(0.6, 0.4, 0.23))
		f.put("foot_rail", Vector3(cx, 0, COUNTER_Z + 0.475), 0.0, Vector3(7.4 / 7.0, 1, 1))
	f.put("register", Vector3(-3.0, 1.17, COUNTER_Z - 0.15))
	f.put("tap_tower", Vector3(1.3, 1.17, COUNTER_Z - 0.1))
	for x in [-1.9, 0.2, 2.9]:
		f.put("pint", Vector3(x, 1.17, COUNTER_Z + 0.28))
	f.put("condiments", Vector3(-0.6, 1.17, COUNTER_Z + 0.3))
	# back bar: cabinets, mirror and shelves of bottles along the rear wall
	b.collider(Vector3(0, 0.45, -d * 0.5 + 0.35), Vector3(8.4, 0.9, 0.6))
	for i in 4:
		f.put("backbar_a" if i % 2 == 0 else "backbar_b", Vector3(-3.15 + i * 2.1, 0, -d * 0.5 + 0.35))
	# neon and chalkboard
	var neon := CharacterBuilder.label(b, "STONEY'S\nBAR AND GRILL", Vector3(0, 3.8, -d * 0.5 + 0.08), 0.5, Color(1.0, 0.45, 0.65))
	neon.outline_size = 12
	CharacterBuilder.label(b, "CHEETO'S SPECIALS\nLight Lager  $4\nHotdish Shot  $5\nJuicy Lucy  $10", Vector3(-w * 0.5 + 0.12, 1.5, 3.6), 0.2, Color(1, 0.95, 0.7)).rotation.y = PI / 2.0
	# stools (4 sit-able ones at the bar)
	for x in STOOL_XS:
		b.collider(Vector3(x, 0.38, STOOL_Z), Vector3(0.42, 0.76, 0.42))
		f.put("bar_stool", Vector3(x, 0, STOOL_Z))
	# tables and chairs by the windows (solid tables, chairs visual); no chair where a patron stands
	for tx in [-3.7, 3.7]:
		for tz in [2.0, 4.6]:
			b.collider(Vector3(tx, 0.4, tz), Vector3(1.3, 0.8, 1.3))
			f.put("table_pub", Vector3(tx, 0, tz))
			var patron_side := 1.0 if (tx < 0.0 and tz == 2.0) else (-1.0 if (tx > 0.0 and tz == 4.6) else 0.0)
			for cx in [-1.0, 1.0]:
				if cx != patron_side:
					f.put("chair", Vector3(tx + cx, 0, tz), -cx * PI / 2.0)
			f.put("condiments", Vector3(tx, 0.8, tz - 0.22))
			if patron_side != 0.0:
				for j in [-0.25, 0.2]:
					f.put("pint", Vector3(tx + patron_side * 0.34, 0.8, tz + j))
	# the jukebox stands out on the customer side, facing the room; then the TV
	var jukebox := Jukebox.new()
	jukebox.name = "Jukebox"
	jukebox.position = Vector3(w * 0.5 - 0.55, 0, 0.3)
	jukebox.rotation.y = -PI / 2.0
	b.add_child(jukebox)
	f.put("wall_tv", Vector3(-w * 0.5 + 0.005, 2.6, -2.0), PI / 2.0)
	f.put("dartboard", Vector3(w * 0.5 - 0.005, 1.8, -2.4), -PI / 2.0)
	for x in [-2.4, 0.0, 2.4]:
		f.put("pendant", Vector3(x, b.wall_h - 0.04, COUNTER_Z + 0.2), 0.0, Vector3.ONE, Color(0.2, 0.42, 0.26))
	for x in [-3.7, 3.7]:
		f.put("pendant", Vector3(x, b.wall_h - 0.04, 3.3), 0.0, Vector3.ONE, Color(0.55, 0.18, 0.16))
	f.commit(b, 55.0)
	# Cheeto, behind the counter, facing the room
	var cheeto := CharacterBuilder.build_person(Color(0.85, 0.8, 0.7), Color(0.2, 0.2, 0.28), Color(0.15, 0.3, 0.2), Color(0.9, 0.72, 0.6), 9191, "cheeto")
	cheeto.name = "Cheeto"
	cheeto.position = Vector3(-0.8, 0, COUNTER_Z - 1.15)
	cheeto.rotation.y = PI
	b.add_child(cheeto)
	preload("res://scripts/gfx/anim_life.gd").give(cheeto, "cheeto")
	CharacterBuilder.label(b, "CHEETO", Vector3(-0.8, 2.3, COUNTER_Z - 1.15), 0.26, Color(1, 0.9, 0.5)).billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# a bartender next to Cheeto and two patrons at the tables
	var tender := CharacterBuilder.build_person(Color(0.9, 0.9, 0.92), Color(0.12, 0.12, 0.15), Color(0, 0, 0, 0), Color(0.9, 0.72, 0.6), 31, "bartender")
	tender.name = "Bartender"
	tender.position = Vector3(2.0, 0, COUNTER_Z - 1.15)
	tender.rotation.y = PI
	b.add_child(tender)
	preload("res://scripts/gfx/anim_life.gd").give(tender, "bartender")
	var spots := [[Vector3(-3.0, 0, 2.0), 1.2], [Vector3(3.0, 0, 4.6), -1.6]]
	for i in spots.size():
		var patron := CharacterBuilder.build_person(Color(0.55, 0.2, 0.2), Color(0.22, 0.25, 0.35), Color(0.2, 0.3, 0.2), Color(0.9, 0.72, 0.6), 500 + i, "patron")
		patron.name = "Patron%d" % i
		patron.position = spots[i][0]
		patron.rotation.y = spots[i][1]
		b.add_child(patron)
		preload("res://scripts/gfx/anim_life.gd").give(patron, "patron")
	b.anchors["counter"] = Vector3(0, 0, COUNTER_Z + 1.5)
	b.anchors["stools"] = STOOL_XS.map(func(x: float) -> Vector3: return Vector3(x, 0, STOOL_Z))
	b.anchors["cheeto"] = cheeto.position
