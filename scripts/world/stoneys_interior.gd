class_name StoneysInterior
extends RefCounted
## Dressing for Stoney's Bar and Grill (owner: Cheeto) inside a WalkInBuilding. Local frame: +Z is the
## door/street side, -Z the back wall. The anchors it adds are read by game.gd to place interactables.

const COUNTER_Z := -2.6
const STOOL_XS := [-2.4, -0.8, 0.8, 2.4]
const STOOL_Z := -1.6
const WOOD := Color(0.42, 0.26, 0.14)
const DARK := Color(0.16, 0.12, 0.1)


static func build(b: WalkInBuilding) -> void:
	var d := b.size.y
	var w := b.size.x
	# bar counter (solid) with a brass rail and a lit top
	b.solid(Vector3(0, 0.55, COUNTER_Z), Vector3(7.4, 1.1, 0.95), WOOD)
	b.deco(Vector3(0, 1.13, COUNTER_Z), Vector3(7.6, 0.08, 1.15), Color(0.8, 0.62, 0.38), 0.4)
	b.deco(Vector3(0, 0.3, COUNTER_Z + 0.55), Vector3(7.2, 0.07, 0.07), Color(0.85, 0.7, 0.3), 0.3)
	# back bar: shelves of bottles along the rear wall
	b.solid(Vector3(0, 0.45, -d * 0.5 + 0.35), Vector3(8.4, 0.9, 0.6), DARK)
	for row in 2:
		b.deco(Vector3(0, 1.7 + row * 0.8, -d * 0.5 + 0.2), Vector3(8.0, 0.06, 0.4), WOOD)
		for i in 16:
			var c := Color.from_hsv(float((i * 7 + row * 3) % 10) / 10.0, 0.55, 0.75)
			b.deco(Vector3(-3.75 + i * 0.5, 1.9 + row * 0.8, -d * 0.5 + 0.2), Vector3(0.16, 0.42, 0.16), c, 0.3)
	# neon and chalkboard
	var neon := CharacterBuilder.label(b, "STONEY'S\nBAR AND GRILL", Vector3(0, 3.8, -d * 0.5 + 0.08), 0.5, Color(1.0, 0.45, 0.65))
	neon.outline_size = 12
	CharacterBuilder.label(b, "CHEETO'S SPECIALS\nLight Lager  $4\nHotdish Shot  $5\nJuicy Lucy  $10", Vector3(-w * 0.5 + 0.12, 1.5, 3.6), 0.2, Color(1, 0.95, 0.7)).rotation.y = PI / 2.0
	# stools (4 sit-able ones at the bar)
	for x in STOOL_XS:
		b.solid(Vector3(x, 0.38, STOOL_Z), Vector3(0.42, 0.76, 0.42), Color(0.5, 0.12, 0.12))
	# tables and chairs by the windows (solid tables, chairs visual)
	for tx in [-3.7, 3.7]:
		for tz in [2.0, 4.6]:
			b.solid(Vector3(tx, 0.4, tz), Vector3(1.3, 0.8, 1.3), WOOD)
			for cx in [-1.0, 1.0]:
				b.deco(Vector3(tx + cx, 0.25, tz), Vector3(0.45, 0.5, 0.45), Color(0.3, 0.2, 0.12), 0.9)
	# the jukebox stands out on the customer side, facing the room; then the TV
	var jukebox := Jukebox.new()
	jukebox.name = "Jukebox"
	jukebox.position = Vector3(w * 0.5 - 0.55, 0, 0.3)
	jukebox.rotation.y = -PI / 2.0
	b.add_child(jukebox)
	b.deco(Vector3(-w * 0.5 + 0.1, 2.6, -2.0), Vector3(0.1, 0.9, 1.6), Color(0.05, 0.06, 0.08), 0.4)
	b.deco(Vector3(-w * 0.5 + 0.17, 2.6, -2.0), Vector3(0.02, 0.75, 1.4), Color(0.4, 0.6, 0.9), 0.3, 0.8)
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
