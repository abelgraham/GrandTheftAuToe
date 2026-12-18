# Enterable buildings: framework and rollout plan

## Framework (built)
`WalkInBuilding` (`scripts/world/walk_in_building.gd`): a hollow shell standing at its real place on the street, with a doorway gap you walk through. No fade, no teleport, no separate room. Local frame: +Z out of the door, -Z back wall. Solid parts are layer-1 colliders under `WorldBuilder.statics`, so navmesh, `server/map.json` and the client agree. The lintel is above 2.7 m, so the server's 2D footprint keeps the door open.
- Presence is derived from the player's position each frame (`Game._update_bar_presence`): the roof lifts while inside, combat locks, a hint and the owner's greeting fire, `Missions.notify("entered:<id>")`. Arrest, respawn and teleports cannot leave stale state.
- An interior script dresses the room and publishes `anchors` (counter, stools, door); `game.gd` turns anchors into `Interactable`s (order, sit) that are only available while inside.
- Policy: cops outside only block service (owner refuses), they do not trap or eject you. Combat is locked inside; robbery is not wired for bars yet.
- First building: **Stoney's Bar and Grill** (`StoneysInterior`, `BarShop`, owner Cheeto), built at the Rockville lot, see `TownLayout.STONEYS_LOT`.

The three old teleport interiors (`GameConfig.BUILDINGS`: gun_store, curd_shop, diner) still work and keep their saves, doors, robbery, favors and tests. Converting them is the rollout below.

## Rollout per building
Cost: S = reuse `WalkInBuilding` + a dressing script, M = also new menu/logic, L = new mission hooks. For each, remove the matching solid box from `world_builder._buildings` (or `_building(..., collide)`), build the shell at the same footprint, keep the exterior door position, and re-export `server/map.json`.

| Building | Where | Interior | Size | Order |
|---|---|---|---|---|
| Stoney's Bar and Grill | Rockville MN (-430,6), moved from Sauk Rapids | bar, stools, Cheeto | done | 1 |
| Cheese Curd Emporium | (-13,32) west bank | counter, till, stools, robbery, Curds Run, Doris pie | M: move `FoodInterior` dressing to a walk-in; keep `entered:curd_shop`, `bagged:*` events and `Robbery`/`Favors` anchors | 2 |
| Hotdish Hut (diner) | (-14,-38) | same dressing, Cold on Arrival pickup, pie | M, with Curd | 2 |
| Walleye Arms (guns) | (-34,44) | `GunStoreInterior` | M: gun menu, no robbery | 3 |
| Lucky Loop Pawn | (-30,13) | envelope/fence mission lives in the alley, interior is dressing + sell menu | M: after the Past Due mission is re-tested | 4 |
| WHMH-FM studio | (-30,-14) | studio door is a mission lock (`door` step); keep locked, later a booth | S | 5 |
| Johnny's home | (30,14) | accessible home already; add couch/chair interior; safehouse hooks stay at the door | L: Johnny's home steps (`johnny_home`, `johnny_door`) | 5 |
| Big Ed's Auto (garage) | (30,-14) | garage door, fence NPC, vehicle store; `fence_it` stays | M | 6 |
| East-bank shop row (8) | Benton Drive | one generic `StoreInterior` (counter + shelves + clerk) driven by name/colour; lit window dressing exists | S each, shared script | 6 |
| Hotel Granite, Laundro-Mat, Bait & Tackle, Bingo, Granite City Bank | various | lobby/one room each, no logic until a mission needs it | S | 7 |

Per-building checklist: footprint and door gap; collision tight to model; interior light; roof hide; anchors -> interactables; staff NPC with `NpcLines` category and voice IDs; menu (shop logic outside the UI); policy for heat; mission events; robbery or not; `map.json` re-export; test that walks in and out with real input (see `tests/stoneys_test.gd`); virtual-monitor screenshots of door, inside, menu.

## Conversion path for the old teleport interiors
1. Build the walk-in shell at the real footprint; point `GameConfig.BUILDINGS[id]["door"]` at the doorway so existing exterior markers and mission targets still work.
2. Re-home `FoodInterior`/`GunStoreInterior` dressing into the shell's local frame (they already use local +Z = door), keep `COUNTER_LOCAL`, `TILL_LOCAL`, `STOOLS`.
3. Replace `_enter_building/_leave_building` with `_update_*_presence`; keep `interior_id` semantics by setting it from presence so Robbery/Favors/Missions keep working.
4. Drop the far-away rooms at (300..380, 300) once all three are converted.
