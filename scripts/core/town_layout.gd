class_name TownLayout
extends RefCounted
## One source of truth for the compressed St. Cloud / Sauk Rapids world (see TOWN_DESIGN.md).
## Everything that needs to know where the river, the two bridges, Benton Drive, the east bank
## landmarks or the world limits are (visuals, road graph, navmesh, minimap, markers, server map
## export, tests) reads these constants. Coordinates are metres; -Z is north.
## Departures from the design sketch are recorded in TOWN_NOTES.md.

# World limits (walls). The original district is x -98..98, z -98..98 (south strip is river).
const X_MIN := -560.0                 # was -98 before the Rockville expansion (west)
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
const FORMER_STONEYS_LOT := Vector3(198.0, 0.0, -34.0)     # Sauk Rapids storefront Stoney's used to occupy: now a generic business (see STORE_ROW gap note)
# Storefront row east of Benton Drive (faces west toward the street): [centre z, depth along z, width in x, height].
# Gaps are deliberate: z -65..-55 and -5..5 are the two east roads; z -40..-28 is the former Stoney's site (generic business now).
const STORE_ROW_X := 198.0
const STORE_ROW := [
	[-84.0, 11.0, 13.0, 8.0], [-72.0, 11.0, 13.0, 9.0], [-48.0, 12.0, 13.0, 8.0],
	[-22.0, 12.0, 13.0, 9.0], [-10.0, 9.0, 13.0, 8.0], [12.0, 10.0, 13.0, 9.0],
	[24.0, 12.0, 13.0, 8.0], [38.0, 12.0, 13.0, 9.0],
]


# ------------------------------------------------------------------ Rockville (west)
# Real geography: Rockville MN lies about 10 miles south-west of St. Cloud on Highway 23, with St. Augusta
# between them; Sauk Rapids is north-east across the river. The game keeps the direction (west, a little
# south) and compresses the 10 miles to roughly 450 m of driving (about 30 s at 15 m/s).
# West road ("HWY 23 WEST") leaves the old west edge at x=-98 along z=0, jogs south at HWY_JOG_X, and becomes
# Rockville's Main Street at ROCKVILLE_Z. Transition: St. Cloud strip -> low-density roadside -> open land ->
# small town. Stoney's Bar and Grill (owned by Cheeto) now stands in Rockville, not Sauk Rapids.
const HWY_Z := 0.0
const HWY_JOG_X := -320.0                                  # north-south jog connecting HWY_Z to ROCKVILLE_Z
const STRIP_END_X := -170.0                                # commercial strip ends (west of the old wall)
const RURAL_END_X := -330.0                                # open land ends, town edge begins
const ROCKVILLE_Z := 24.0                                  # Rockville Main Street centre line (east-west)
const ROCKVILLE_X_EAST := -320.0                           # Main Street joins the jog here
const ROCKVILLE_X_WEST := -520.0                           # Main Street dead end
const ROCKVILLE_CROSS_X := -440.0                          # Cross Street (north-south), z -50..58
const ROCKVILLE_CENTER := Vector3(-440.0, 0.0, 24.0)
const STONEYS_LOT := Vector3(-430.0, 0.0, 6.0)             # Stoney's: east of Cross Street, door faces west onto it
const ROCKVILLE_COOP := Vector3(-462.0, 0.0, 40.0)         # Rockville Co-op grocery (south of Main Street, enterable)
const ROCKVILLE_WATER_TOWER := Vector3(-470.0, 0.0, -34.0)
const ROCKVILLE_PARKING := Vector3(-440.0, 0.0, 14.0)      # public parking by the square
const ST_AUGUSTA_STOP := Vector3(-190.0, 0.0, -10.0)       # roadside gas and convenience stop, north of the highway
const FARM_STAND := Vector3(-268.0, 0.0, 10.0)             # roadside farm stand pull-off, south of the highway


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
	if p.x > RIVER_X0 and p.x < RIVER_X1 and p.z > Z_MIN and p.z < Z_MAX + 32.0 and not on_bridge(p):
		return true
	return p.z > SOUTH_RIVER_Z and p.z < Z_MAX + 32.0 and p.x < RIVER_X1   # further south is dry land again (SouthMetro)


# ------------------------------------------------ Rockville town centre (added by RockvilleTown, do not rename)
# Cross Street (x=-440) and Main Street (z=24) have 10 m roads plus 4 m sidewalks: buildings keep 9.6 m clear.
# ROCKVILLE_PARKING above lies on Cross Street itself; the public lot is built beside it, west of the street.
const STONEYS_BUILDING := Vector3(-413.2, 0.0, 6.0)        # Stoney's centre; door faces west across its parking lot
const STONEYS_DOOR := Vector3(-420.0, 0.0, 6.0)            # outside face of the doorway (walk in toward +x)
const STONEYS_PARKING := Rect2(-430.2, -3.0, 10.2, 16.8)   # x, z, w, d of Stoney's lot (between Cross Street and the door)
const ROCKVILLE_COOP_DOOR := Vector3(-462.0, 0.0, 35.2)    # Co-op doorway, faces north onto Main Street
const ROCKVILLE_PARKING_LOT := Vector3(-454.9, 0.0, 4.3)   # public lot west of Cross Street, north of Main
const ROCKVILLE_SQUARE := Vector3(-418.0, 0.0, 45.0)       # town square (gazebo, flagpole, lit tree), SE of the crossing
