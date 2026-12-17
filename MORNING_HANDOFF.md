# Morning handoff (overnight expansion, 2026-12-17)

Everything is **local and uncommitted**: no commits, no deploys, no restarts. A commit on `main` auto-publishes the web build (`.githooks/post-commit`), so commit deliberately. The server needs a later deploy for the multiplayer changes (avatar sync, damage, collision). Story mode does not depend on the server.

## Controls (new or changed)
| Key | What |
|---|---|
| **Hold right mouse** | Aim a gun (needs a gun equipped): aim pose, over-the-shoulder camera, reticle, slower walk, no sprint. Left click / X still fires. RMB still cancels the weapon wheel |
| E | Enter shops, order at the counter, sit on a counter stool (E again stands), carjack a nearly stopped car, steal an abandoned police cruiser, talk to Doris, empty a register (hold) |
| **T** | Near Johnny at the Past Due delivery: toss the rubber rooster instead of paying (keeps the money, no bonus) |
| J | Johnny's jobs rotate: odd job, Curds Run, Hold-Up (needs a gun), Getaway |
| M | Toggle the minimap legend |
| F8 | Online avatar customizer (multiplayer client) |

## How to reach the content
- **Cheese Curd Emporium** (door at -13,15.6) and **Hotdish Hut** (door at -14,-26.6): enter, order (curds/hotdish/pie/etc. cost cash and add weight), or sit at the counter. **Walleye Arms** is the gun store.
- **Weight gag:** food raises `SaveManager.weight` (0..1, saved); walking/running burns it. Aaron's torso/legs widen (head/arms/collision unchanged). Clerks and Doris comment by tier.
- **Robbery:** with a gun, hold RMB on a clerk about 1.2 s, clerk puts hands up, hold E at the register. Till is capped and refills slowly (`Economy.tills`, Codex's persistence). Silent alarm gives heat and the clerk throws you out.
- **Carjack:** traffic cars have a visible driver; E when the car is slow. Pedestrians flee from an aimed gun. Abandoned police cars can be stolen (forced heat, livery kept).
- **Doris's pie favor:** talk to Doris (snowbank west), ask if she needs anything; buy a pie at the Hut (bagged, do not eat anything), deliver. Eat it and she remembers.
- Voice: three Johnny rooster lines and the 15 side-job exchange lines (Codex generated) play through the existing manifest path. `NPC_LINE_AUDITION.md` lists the unvoiced generic NPC lines (`scripts/core/npc_lines.gd`).

## Verification (all run locally in this pass)
Headless, fresh `XDG_DATA_HOME`: smoke, story_offline, mission, job, combat, driving, car_cabin, vehicle_styles, jitter, admin_panel, economy_integrity, entry_prompt, appearance, map_detail, hud_layout, hud_markers: all exit 0 with no script errors (after the last HUD edit; see the final run below). New tests, all 0 failures: `curd_loop_test` (virtual monitor, ~54 checks), `carjack_test` (virtual), `side_jobs_test` (~45 checks incl. rooster and arrest), `favors_test`, `stool_test`, `aim_view_test` (virtual, reticle clear of Aaron). Presentation, avatar (server and Godot, two real clients) and multiplayer collision/damage suites passed per their workers (Python: collision 18, online 11, avatar 6). Screenshots are in `~/.local/state/GrandTheftAuToe/{curd-shots,carjack-shots,stool-shots,hud-shots,map-shots,presentation-shots,avatar-shots,appearance-shots}/`.

## Known limitations
- **Interiors are not seamless**: entering a shop is a fade plus teleport to a separate room far outside the map (door locks while wanted; cops force you out).
- The in-shop HUD panel replacing the minimap needs the game as the current scene (works in play; SceneTree tests that add the scene to root show the map).
- Aim camera and pose are tuned by screenshot only; the pistol model is simple. Seated eating reuses the standing pose.
- Minimap is north-up, 4:3/tall layouts were checked only as 16:9 letterbox composites.
- Map props (benches, lamps, dumpster) were moved by Codex after the helper's pass: re-verify visually in the road areas.
- Multiplayer: avatar look adds about 85 bytes per player per tick (compact encoding is backlog); punches facing uses the server yaw, which updates only while moving.
- Oz still cannot distract more than one officer at a time; officers do not return fire (backlog).

## Files to know
New: `scripts/core/{food_shop,npc_lines}.gd`, `scripts/world/{food_interior,robbery,favors,map_detail}.gd`, `scripts/ui/{dialogue_menu,map_markers,menu_stage,cover_frame,snow_fx}.gd`, `scripts/gfx/appearance.gd`, `scripts/online/avatar_{look,menu}.gd`, tests listed above. Edited (shared, review carefully): `game.gd`, `player.gd`, `camera_rig.gd`, `character_builder.gd`, `mission_data.gd`, `mission_manager.gd`, `vehicle.gd`, `police_car.gd`, `ped_npc.gd`, `world_builder.gd`, `hud_overlay.gd`, `server/serve.py`, `project.godot` (splash/icon only).

## Next steps
1. Review `git status`, run the test list above, then commit in logical chunks (story vs server vs presentation).
2. Deploy the server (`serve.py` plus `map.json`) and rebuild the web export for avatars/damage.
3. Backlog (in PROJECT_STATUS.md): Stoney's, conditional police return fire, seamless interiors, more favors.
