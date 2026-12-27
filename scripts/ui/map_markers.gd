class_name MapMarkers
extends Node3D
## Purely visual 3D markers: a floating name/icon over every enterable shop door and a strong
## beacon at the active mission target. No collision, no shadows; hidden while indoors.

const SHOW_RANGE := 35.0
const H := 6.8
const KIND_COLOR := {"guns": Color(1.0, 0.45, 0.2), "food": Color(0.4, 0.9, 0.4)}
const KIND_ICON := {"guns": "ARMS", "food": "FOOD"}   # text tags, matching the menus (no ASCII art)

const LANDMARK_RANGE := 70.0
const PARK_COLOR := Color(0.35, 0.85, 0.5)
const BRIDGE_COLOR := Color(1.0, 0.9, 0.55)
const ROAD_COLOR := Color(0.7, 0.8, 1.0)

var game: Node
var landmark_markers: Dictionary = {}   # landmark id -> Node3D
var shop_markers: Dictionary = {}   # building id -> Node3D
var beacon: Node3D
var _beacon_label: Label3D
var _t := 0.0


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _visual(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _label(text: String, col: Color, px: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 14
	l.outline_modulate = Color(UiKit.BANDANA, 0.95)
	l.font = UiKit.bold_font()
	l.font_size = 48
	l.shaded = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l


static func _diamond(r: float, col: Color) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 4
	s.rings = 2
	return _visual(s, _mat(col))


## Named places on the east side of the river, the crossings and the Rockville run (west), all read from TownLayout so they
## move with it. `kind` drives the minimap icon; entries with "h" (label height) also get a 3D marker.
## Positions are ground level; the minimap uses x/z only.
static func landmark_defs() -> Array:
	var out: Array = []
	out.append({"id": "clearing", "name": "THE CLEARING", "pos": TownLayout.THE_CLEARING, "kind": "park", "h": 7.5, "color": PARK_COLOR})
	out.append({"id": "overlook", "name": "RAPIDS OVERLOOK", "pos": TownLayout.OVERLOOK, "kind": "park", "h": 6.0, "color": PARK_COLOR})
	var cx := (TownLayout.RIVER_X0 + TownLayout.RIVER_X1) * 0.5
	for i in TownLayout.BRIDGE_Z.size():
		out.append({"id": "bridge%d" % i, "name": TownLayout.BRIDGE_NAMES[i], "pos": Vector3(cx, 0.0, TownLayout.BRIDGE_Z[i]),
			"kind": "bridge", "h": 12.0, "color": BRIDGE_COLOR})
	out.append({"id": "benton_s", "name": "BENTON DRIVE", "pos": Vector3(TownLayout.BENTON_X, 0.0, TownLayout.BENTON_Z1 - 14.0), "kind": "road", "h": 7.0, "color": ROAD_COLOR})
	out.append({"id": "benton_n", "name": "BENTON DRIVE", "pos": Vector3(TownLayout.BENTON_X, 0.0, TownLayout.BENTON_Z0 + 14.0), "kind": "road", "h": 7.0, "color": ROAD_COLOR})
	out.append({"id": "bus_stop", "name": "BUS STOP", "pos": TownLayout.BUS_STOP, "kind": "bus"})
	out.append({"id": "water_tower", "name": "WATER TOWER", "pos": TownLayout.WATER_TOWER, "kind": "tower"})
	out.append({"id": "stoneys", "name": "STONEY'S BAR AND GRILL", "pos": TownLayout.STONEYS_LOT, "kind": "shop"})
	out.append({"id": "rockville_coop", "name": "ROCKVILLE CO-OP", "pos": TownLayout.ROCKVILLE_COOP, "kind": "shop"})
	out.append({"id": "st_augusta_stop", "name": "ST. AUGUSTA STOP", "pos": TownLayout.ST_AUGUSTA_STOP, "kind": "stop"})
	out.append({"id": "farm_stand", "name": "FARM STAND", "pos": TownLayout.FARM_STAND, "kind": "stop"})
	out.append({"id": "venue_parking", "name": "PARKING", "pos": TownLayout.VENUE_PARKING, "kind": "parking"})
	var purple := Color(0.72, 0.5, 1.0)
	out.append({"id": "stc", "name": "SKY CENTRAL AIRPORT", "pos": Vector3(334.0, 0, -44.0), "kind": "air", "h": 14.0, "color": ROAD_COLOR})
	out.append({"id": "msp", "name": "MSP AIRPORT", "pos": Vector3(280.0, 0, 704.0), "kind": "air", "h": 14.0, "color": ROAD_COLOR})
	out.append({"id": "stadium", "name": "SKOL STADIUM", "pos": Vector3(424.0, 0, 408.0), "kind": "place", "h": 30.0, "color": purple})
	for p: Array in [["lake_george", "LAKE GEORGE", Vector3(-134, 0, -62), "park"], ["scsu", "ST. CLOUD STATE", Vector3(-136, 0, 50), "place"],
			["gardens", "MUNSINGER GARDENS", Vector3(166, 0, 46), "park"], ["quarry", "GRANITE QUARRY", Vector3(-384, 0, -66), "place"],
			["ids", "IDS CENTER", Vector3(233, 0, 408), "place"], ["city_hall", "CITY HALL", Vector3(214, 0, 342), "place"],
			["mill_city", "MILL CITY", Vector3(424, 0, 352), "place"], ["ballpark", "TARGET FIELD", Vector3(328, 0, 486), "place"],
			["loring", "LORING PARK", Vector3(141, 0, 483), "park"], ["arch", "STONE ARCH BRIDGE", Vector3(330, 0, 257), "bridge"],
			["cedar", "CEDAR-RIVERSIDE", Vector3(424, 0, 470), "place"], ["mn23", "MN 23", Vector3(-226, 0, 0), "road"],
			["us10", "US 10", Vector3(186, 0, 160), "road"]]:
		out.append({"id": p[0], "name": p[1], "pos": p[2], "kind": p[3]})
	return out


func setup(g: Node) -> void:
	game = g
	name = "MapMarkers"
	for id in GameConfig.BUILDINGS:
		var b: Dictionary = GameConfig.BUILDINGS[id]
		var col: Color = KIND_COLOR.get(b.get("kind", ""), Color.WHITE)
		var n := Node3D.new()
		n.name = "Shop_" + str(id)
		n.position = (b["door"] as Vector3) + Vector3(0, H, 0)
		n.add_child(_diamond(0.28, col))
		var l := _label("%s  %s" % [KIND_ICON.get(b.get("kind", ""), "SHOP"), str(b["name"]).to_upper()], col, 0.011)
		l.position = Vector3(0, 0.75, 0)
		n.add_child(l)
		var beam := CylinderMesh.new()
		beam.top_radius = 0.04
		beam.bottom_radius = 0.04
		beam.height = 2.4
		beam.radial_segments = 6
		var bm := _visual(beam, _mat(Color(col, 0.35)))
		bm.position = Vector3(0, -1.5, 0)
		n.add_child(bm)
		n.visible = false
		add_child(n)
		shop_markers[id] = n
	for lm: Dictionary in landmark_defs():
		if not lm.has("h"):
			continue
		var col: Color = lm["color"]
		var ln := Node3D.new()
		ln.name = "Landmark_" + str(lm["id"])
		ln.position = (lm["pos"] as Vector3) + Vector3(0, lm["h"], 0)
		ln.add_child(_diamond(0.35, col))
		var ll := _label(str(lm["name"]), col, 0.014)
		ll.position = Vector3(0, 0.9, 0)
		ln.add_child(ll)
		ln.visible = false
		add_child(ln)
		landmark_markers[lm["id"]] = ln
	beacon = Node3D.new()
	beacon.name = "ObjectiveBeacon"
	var gold := UiKit.GOLD_HI
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.9
	cyl.height = 60.0
	cyl.radial_segments = 12
	var bm2 := _visual(cyl, _mat(Color(gold, 0.22)))
	bm2.position = Vector3(0, 30.0, 0)
	beacon.add_child(bm2)
	var d := _diamond(0.6, gold)
	d.name = "Diamond"
	d.position = Vector3(0, 3.2, 0)
	beacon.add_child(d)
	_beacon_label = _label("OBJECTIVE", gold, 0.012)
	_beacon_label.position = Vector3(0, 4.6, 0)
	beacon.add_child(_beacon_label)
	beacon.visible = false
	add_child(beacon)


func _player_pos() -> Vector3:
	var p: Variant = game.get("player")
	return (p as Node3D).global_position if p != null else Vector3.ZERO


func _process(delta: float) -> void:
	_t += delta
	if game == null:
		return
	var indoors: bool = str(game.get("interior_id")) != ""
	var pp := _player_pos()
	for id in shop_markers:
		var n: Node3D = shop_markers[id]
		n.visible = not indoors and n.global_position.distance_to(pp + Vector3(0, H, 0)) < SHOW_RANGE + 3.6
	for id in landmark_markers:
		var ln: Node3D = landmark_markers[id]
		ln.visible = not indoors and Vector2(ln.global_position.x - pp.x, ln.global_position.z - pp.z).length() < LANDMARK_RANGE
	var tp: Variant = get_node("/root/Missions").target_position()
	if indoors or tp == null:
		beacon.visible = false
		return
	beacon.visible = true
	beacon.global_position = tp as Vector3
	var dist := pp.distance_to(tp as Vector3)
	_beacon_label.text = "OBJECTIVE  %d m" % int(dist)
	var dm := beacon.get_node("Diamond") as Node3D
	dm.rotation.y = _t * 2.0
	dm.position.y = 3.2 + sin(_t * 3.0) * 0.25
