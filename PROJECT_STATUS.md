# Project Status

**Milestone:** vertical slice code-complete, headless-validated (Godot 4.8.stable.official.6b1d9928d).

## Done
Core systems (movement, driving, Oz, wanted/police, economy, missions, HUD, menus, saving), procedural district, README, smoke test (14 checks) and a full "Past Due" mission walkthrough test (17 checks), all passing.

## Step 3 (pedestrian collisions and combat) - done
- Cars knock pedestrians down (non-graphic: stagger or dazed, get up, flee). Hits are geometric with a per-ped cooldown.
- Fists are always available; gun slots (fictional Mitten Popper, Walleye Scattergun, Hotdish Hose) are owned/ammo via `SaveManager.arsenal`.
- Radial weapon wheel: hold Tab, mouse or 1-4 to pick, release to equip, Esc / right mouse cancels.
- Incidents (`assault`, `hit_and_run`, `gunfire`) go through witness reports, wanted level, police and the existing arrest penalty. `Wanted.report_incident` makes one collision or fight one report.
- Tests: `tests/combat_test.gd`. Car-only radio and seat fixes preserved.

## Done since (2026-12)
- Job pickups are invisible, door-side interactions (no loot boxes/labels); `tests/job_test.gd` plays all three jobs to payout.
- Vehicle jitter fixed with physics interpolation for the story world only; `tests/jitter_test.gd` (144/240 fps backward frames 58% -> 0%).
- Police: emptied cruisers brake and stay parked; foot officers steer along a forward-only path with limited acceleration; `tests/police_test.gd`.
- Browser Escape: one press pauses, Resume recaptures; verified in Chromium on the GPU (story). Online chat in a browser is untested.
- Distinct body styles (sedan, Buick, Cutlass, wagon) used in story, traffic and free roam; `tests/vehicle_styles_test.gd`, `tests/render_vehicles.gd`.
- Verified admin (`ag`) panel (F9) with server-side enforcement; `tests/admin_panel_test.gd`.
- First enterable building: Walleye Arms gun store (was Ice Fishing Supply). Walk to the door, E to enter; interior is a separate room (`GameConfig.BUILDINGS`, `scripts/world/gun_store_interior.gd`), counter menu (`scripts/ui/shop_menu.gd`) over `scripts/core/gun_shop.gd` (prices in `Weapons.DEFS`). Cash and ammo use the existing Economy and `SaveManager.arsenal`; every purchase saves at once. Door is locked while wanted; heat, arrest or respawn while inside puts the player back on the street; Oz waits outside; no fighting inside. `tests/shop_test.gd` (virtual monitor).
- Story-mode police combat: Aaron's fists and equipped guns hit on-foot officers (`PoliceOfficer.take_hit`, 60 hp): stagger with knockback, knocked flat after enough damage (fists 3 punches, popper 2 shots, scattergun 1), gets back up after 9 s at 60% hp. Hitting an officer is reported by the police themselves (`Wanted.report_officer_attack`: `assault_officer` once per officer per 8 s, `officer_down` once per knockdown), so heat rises. Staggered, downed, distracted or standing-down officers cannot make arrests and see nothing. Officers do not fight back yet and police-car occupants cannot be hit. `tests/police_combat_test.gd`.
- Oz distracts officers: F (existing key) sends Oz at the nearest distractable target, the Past Due lookout or an on-foot officer. The officer chases Oz's lure (14 m away from Aaron) for 6 s, sees and arrests nobody, then resumes the chase; 10 s cooldown per officer; other officers are unaffected; heat and pursuit state are not changed. `tests/oz_distract_test.gd` (also covers the lookout).
- Aaron's punch now extends forward in his facing direction (it swung backwards before) and the hit cone uses the same `Player.facing_forward()`; `tests/punch_test.gd` checks eight facings.

## Overnight expansion (story mode only; uncommitted, not deployed)
- **Curd loop:** the CHEESE CURD EMPORIUM and HOTDISH HUT are enterable (doors at the existing buildings, E). Counter menu (E), cash payment, eating animation, weight gag. Interiors are separate rooms entered with a fade teleport: NOT seamless (known limitation). `GameConfig.BUILDINGS` now drives every interior (kind guns/food); `scripts/world/food_interior.gd`, `scripts/core/food_shop.gd`, generalized `ShopMenu.setup(...)`.
- **Weight gag:** `SaveManager.weight` 0..1 (saved), food adds, walking/running burns (`GameConfig.WEIGHT_*`), `CharacterBuilder.apply_weight` widens torso/legs with head/arms counter-scaled; tier remarks; collision unchanged.
- **Hold RIGHT MOUSE to aim** (gun equipped): aim pose, over-the-shoulder camera + narrower FOV, reticle, 45% walk, no sprint; drops on menus/vehicles. Left click still fires. New `aim` action (RMB also still cancels the weapon wheel).
- **Robbery** (`scripts/world/robbery.gd`): aim at the clerk ~1.2 s, hands up, hold E at the register; bounded till (`TILL_CAP`, slow refill), forced `robbery` heat, thrown out. Register storage now lives in `Economy.tills` (Codex).
- **Carjacking:** traffic cars show a seated driver; E on a nearly stopped car ejects them (they flee), car becomes the player's, `carjacking` heat via witnesses. Abandoned police cruisers can be stolen (`police_car_theft`, forced heat, keeps livery). Pedestrians flee from an aimed gun.
- **Side jobs (J rotates):** odd job, Curds Run, Hold-Up, Getaway. Getaway requires the actual carjacked car at the garage and fails if it is abandoned/destroyed. Curds Run is skipped if broke/stuffed and fails if you eat the delivery or lose the cash.
- **Rubber rooster alternate Past Due ending:** at the delivery step press T near Johnny: visible arc, squawk, keep the money, no bonus (`Missions.skip_reward`), completion saved. E still pays normally; toss is cancelled cleanly by E/restart/arrest.
- **Models:** `scripts/gfx/appearance.gd` + `CharacterBuilder.build_person(..., seed, role)`: faces, hair, hats, outfits, accessories; police, clerks, Aaron and a Johnny look from the owner's reference.
- **Voice:** 3 Johnny rooster lines cached in `assets/audio/voices/johnny` (manifest updated, verify OK); subtitles play via the existing manifest path.
- Tests: `tests/curd_loop_test.gd`, `carjack_test.gd`, `side_jobs_test.gd`, `appearance_test.gd`.

### Backlog (kept from the owner)
- **Stoney's Bar and Grill** (done locally): walk-in bar owned by Cheeto with counter, drinks, intoxication and recovery; `tests/stoneys_test.gd` 19 checks pass. Remaining: interiors for the other buildings (see `BUILDING_ROLLOUT.md`).
- **Police return fire** (done locally, story): officers shoot back only after Aaron shoots at them (hit or near miss), with a 1 s warning, dodge window, shared hit grace, 8 s recovery and one arrest on three hits; cover, vehicles and NPCs block the shot; downed or distracted officers cannot fire or arrest; combat-locked interiors (Stoney's) are a safe spot by design. `tests/police_return_fire_test.gd` 55 checks pass (about 3 min). Gaps: friendly fire tested with static bodies, not live PedNPCs; no navmesh in the test.
- Seamless interiors (no fade teleport), stickups at more shop types, NPC favors beyond Doris's pie, curd shop second-story seating, minimap rotation with the camera, compact look encoding on the wire (see avatar caveat).

## Still queued (not started)

- **Stoney's Bar and Grill** — Add an enterable bar owned by **Cheeto**. Let Aaron order and pay for alcoholic drinks at the counter. Repeated drinks can get him drunk. Give him visible, temporary effects that wear off, plus reactions from Cheeto. Check that leaving the bar, arrest and respawn restore normal controls.

- Officer melee and interactions with occupied police vehicles remain separate follow-ups.
- Live minimap (player-centred) and 3D marker diagnosis/fix on foot and in cars.
- Stickups (TODO, not started): robbing shop clerks at gunpoint with a Wanted incident and cash payout. Needs design before any code; not part of the gun store work.
- More enterable buildings: the interior framework exists (gun store is the first); other shops are not converted.

### Multiplayer TODO

- [ ] Add a character customizer. Show each player's chosen appearance to other players and save it with registered multiplayer profiles. Keep guest choices session-only.
- [ ] Fix oversized object hitboxes so players can walk close to visible edges and through clear gaps. Check collision shapes against the actual models.
- [ ] Prevent players from passing through people and cars. Test stationary and moving targets from both clients, including vehicles at speed.
- [ ] Add server-validated damage that players can deal and receive. Support hits from another person and vehicle strikes. Verify both clients agree on health and each impact counts once.
- [ ] Later, bring punching and weapons to multiplayer. Match hits to facing direction and reach, and validate attacks on the server.

## Not verified
Interactive playtest, collision/punch feel, wheel mouse feel, full "Past Due" run-through, driving feel, police AI tuning, audio mix.

## Next
1. Playtest and tune camera/car/Oz.
2. Extend mission test to drive/walk real routes and test the repeatable job.
3. (done) Pedestrian-vehicle collisions and combat; next: more jobs and districts.
4. Real art/audio pass; export presets.


## Online free roam (local only, not deployed)
- Server (`server/`): cork pistol, server-owned heat 0..3, roaming officers on both banks, arrests, courier deliveries WHMH curb (-30,-6.5) to The Clearing (169,-23.5) for $40, east-bank cars. Contract and operations in `server/ROAM.md`. `python3 -B -m unittest discover` in `server/`: 74 tests OK (about 84 s). Tick cost with 16 wanted players and 8 officers: mean 4.8 ms, p99 7 ms of 50 ms.
- Client (`scripts/online/district.gd`, `district_hud.gd`, `roam.gd`): `tests/run_courier_online.sh` passes both directions ($80 total), `run_district_online.sh` and `run_bridge_online.sh` pass.
- Gaps: no 16:9 web HUD screenshot, arrest toast and holster-in-car not exercised by a client test (the server holsters on boarding and has a test), no hardware web FPS claim, not deployed.

## Working with the Godot editor open
The owner may keep the Godot editor open on this project while Claude works. Rules:
- Turn on Editor Settings → Text Editor → Behavior → "Auto Reload Scripts on External Change" so edits to `.gd` files appear live.
- Do not edit the same script or scene in the editor that a worker is editing. The last save wins. Say which files you are in and Claude stays out. Claude rarely edits `.tscn` files (`scenes/game.tscn` is the main one).
- Claude's headless test and import runs should use a throwaway snapshot copy of the project (own `.godot/` cache, fresh `XDG_DATA_HOME`), not the editor's tree, so imports never race. `tools/snap-test` (planned) will wrap this.
- Do not press Run in the editor while driving or jitter tests are running: they are load-sensitive and fail under contention.
- New files under `assets/` make the editor re-import. Expect a short pause.
- No commits to `main` unless intended: a commit on `main` runs `.githooks/post-commit` and publishes the web build.
