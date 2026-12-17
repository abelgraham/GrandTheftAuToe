class_name TownLayout
extends RefCounted
## One source of truth for the compressed St. Cloud / Sauk Rapids world (see TOWN_DESIGN.md).
## Everything that needs to know where the river, the two bridges, Benton Drive, the east bank
## landmarks or the world limits are (visuals, road graph, navmesh, minimap, markers, server map
## export, tests) reads these constants. Coordinates are metres; -Z is north.
## Departures from the design sketch are recorded in TOWN_NOTES.md.

# World limits (walls). The original district is x -98..98, z -98..98 (south strip is river).
const X_MIN := -98.0
const X_MAX := 256.0
const Z_MIN := -98.0
const Z_MAX := 98.0

# The Mississippi bends around the old district: the original south strip (z > 68) turns north
# between RIVER_X0 and RIVER_X1 and runs off the north wall.
const RIVER_X0 := 120.0
const RIVER_X1 := 154.0
const SOUTH_RIVER_Z := 68.6           # south bank line (the original railing)
const BRIDGE_Z := [0.0, -60.0]        # [Veterans-style bridge, north bridge]
const BRIDGE_HALF_W := 6.0            # deck half width (10 m road + sidewalks)
const BRIDGE_NAMES := ["VETERANS BRIDGE", "NORTH BRIDGE"]

# Roads (centre lines). The two old main streets continue east across the bridges.
const EAST_ROAD_Z := [0.0, -60.0]
const BENTON_X := 186.0               # Benton Drive, runs north-south on the east bank
const BENTON_Z0 := -92.0
const BENTON_Z1 := 62.0
const EAST_END_X := 230.0             # the two east roads dead-end here

# East St. Cloud (west bank of the new river): landing, rail, workshops, fenced lots.
const EAST_ST_CLOUD := Rect2(92.0, -92.0, 26.0, 154.0)    # x, z, w, d
const RAIL_X := 106.0                                      # railway line, north-south

# Sauk Rapids (east bank)
const THE_CLEARING := Vector3(169.0, 0.0, -30.0)           # open pavilion
const OVERLOOK := Vector3(158.5, 0.0, -24.0)               # rapids overlook platform
const RAPIDS_ROCKS_Z := [-48.0, -14.0]                     # dark rocks span between these z at the bank
const VENUE_PARKING := Vector3(177.0, 0.0, -14.0)          # parking bays by The Clearing
const BUS_STOP := Vector3(181.0, 0.0, -52.0)
const WATER_TOWER := Vector3(238.0, 0.0, -72.0)
const STONEYS_LOT := Vector3(198.0, 0.0, -34.0)            # reserved storefront (Stoney's Bar and Grill, owned by Cheeto)
# Storefront row east of Benton Drive (faces west toward the street): [centre z, depth along z, width in x, height].
# Gaps are deliberate: z -65..-55 and -5..5 are the two east roads; z -40..-28 is Stoney's Bar and Grill, owned by Cheeto.
const STORE_ROW_X := 198.0
const STORE_ROW := [
	[-84.0, 11.0, 13.0, 8.0], [-72.0, 11.0, 13.0, 9.0], [-48.0, 12.0, 13.0, 8.0],
	[-22.0, 12.0, 13.0, 9.0], [-10.0, 9.0, 13.0, 8.0], [12.0, 10.0, 13.0, 9.0],
	[24.0, 12.0, 13.0, 8.0], [38.0, 12.0, 13.0, 9.0],
]


static func river_rect() -> Rect2:
	return Rect2(RIVER_X0, Z_MIN, RIVER_X1 - RIVER_X0, SOUTH_RIVER_Z + 30.0 - Z_MIN)


static func on_bridge(p: Vector3) -> bool:
	if p.x < RIVER_X0 - 2.0 or p.x > RIVER_X1 + 2.0:
		return false
	for bz: float in BRIDGE_Z:
		if absf(p.z - bz) <= BRIDGE_HALF_W:
			return true
	return false


## True where the player or a car would be standing in the river (off the decks).
static func in_water(p: Vector3) -> bool:
	if p.x > RIVER_X0 and p.x < RIVER_X1 and p.z > Z_MIN and not on_bridge(p):
		return true
	return p.z > SOUTH_RIVER_Z and p.x < RIVER_X1
