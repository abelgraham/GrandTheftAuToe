# Town expansion: what was built and where it departs from the sketch

Source of truth: `scripts/core/town_layout.gd` (`TownLayout`). Roads/river/bridges: `scripts/world/town_roads.gd`. East-bank and East St. Cloud models: `town_landmarks.gd`, `town_models_east.gd`. Graph: `RoadGraph.extend_east/add_column`. Minimap/markers read `TownLayout`.

## Measured
- Playable area: x -98..256 (354 m) by z -98..98 (196 m), about 69k m2 (original district 196 x 196 m incl. river strip).
- Loop (WHMH, Veterans bridge, Benton Drive north, north bridge, back via x=0 and z=0): 576 m. Real-physics drive: **50.4 s at 12 m/s cap, 40.1 s at 18 m/s** (`tests/town_drive_test.gd`, sim time). Below the 60-90 s target; a stop at the river (Cold on Arrival pickup/delivery) adds that in play. Lengthening would mean moving Benton Drive east or adding a jog.
- Walking a bridge: about 9 s sprinting, 17 s walking.
- Added nodes: about 1,250 from landmarks (scene total about 3,000 vs 1,763 before).

## Departures from the sketch
- River is a N-S slab x 120..154 joined to the old south strip; the diagram's Sauk River mouth, campus/trail, Division connector and southern riverfront are not built (backlog).
- Shop fronts sit at x=195.5 (not 198) to clear the sidewalk. Cut-through "North approach" is the z=-60 street.
- Bridges are straight decks (no ramp); Veterans has arches, north has girders.
- WHMH mast position in the HUD is a constant (-39,-14), not in TownLayout.
- Parked Buick (-42,-3) and Tan Wagon (57,-40) still block a lane (old behaviour).

## Cold on Arrival (new job)
Vendor at The Clearing (E) after Past Due. Buy Hotdish at the Hut (bagged), deliver by either bridge. Eating other food or arrest fails and clears the bag; retry is clean. Pays $40 once (`Missions.completed["cold_arrival"]`, saved). `tests/cold_arrival_test.gd`.

## Not measured
Web export size/frame time vs previous build, night lighting of the east bank, virtual-monitor screenshots of the traffic/police runs, non-16:9 HUD shots.

## Server (local only, not deployed)
Limits x -95..256, z -95..95; `in_water`/`on_bridge` mirror TownLayout (checked on a 10k-point grid in `server/test_collision.py`). `server/map.json` 177 footprints (was 80): re-export after any `town_landmarks.gd` change. Tests: collision 21/21, online 13/13, `tests/run_bridge_online.sh` (two clients over both bridges) PASS. Mean tick 1.94 -> 2.49 ms, RSS 29.7 -> 29.8 MB (16 players, 8 cars). Cars still spawn only on the west bank. Server needs a deploy for the new bounds (not done).

## Stoney's Bar and Grill + new systems (this pass)
- Stoney's now stands in Rockville MN (`TownLayout.STONEYS_LOT`), west of St. Cloud on Highway 23; story favor "Hot Hands Delivery" (Johnny, after Past Due) runs Hotdish Hut -> Cheeto -> Rockville Co-op -> Johnny, one payout (`tests/rockville_run_test.gd`). Old saves are unaffected (spawn is a free position, completions are ids).
- Seamless walk-in building framework (`WalkInBuilding`), rollout for every building in `BUILDING_ROLLOUT.md`. Stoney's: Cheeto, a bartender, two patrons, bar counter, 4 stools, drinks via `BarShop`, intoxication (`Player.drunk`, recovers over ~90 s, faster with water/coffee/food, cut-off at 0.8, wobble + camera sway + `drunk_fx.gd`, cleared on respawn). Tests: `tests/stoneys_test.gd`. `server/map.json` re-exported (192 footprints, 2.8 m door gap verified).
- Ambient named NPC crowd (`AmbientCrowd`, budget 14), refined character models (roles cheeto/bartender/patron), refined cars (new pickup and plow styles, unused for now) and weapons (`WeaponBuilder`).
- Dialogue/voice: content banks written, no audio generated (the voice wrapper's key was missing from the keyring); Codex now owns generation, routing, manifests and hints. Cheeto lines use `cheeto.*` NpcLines categories with inline fallbacks.
- Known: `driving_test` can miss its lane-sample count when the machine is loaded (passes alone). Barriers: the dead-end barriers at x=-89/233 and Benton ends are on actual dead ends; no crossing road is blocked. West ends of z=0/-60 still stop at x=-89.
