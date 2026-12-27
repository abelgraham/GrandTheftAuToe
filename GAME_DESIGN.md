# Grand Theft AuToe: Game Design

Living design doc. Owner: project lead (Claude). Status notes live in `PROJECT_STATUS.md`; this file says what the game should feel like and how each system is meant to work. Update it with every system change.

## 0. Current state (2026-12-21) - read this first

**Live:** release `9693dc9` (web) and server `ebf87ec689cff09e` at 30 ticks. The next web publish moves the game to
`/play/` behind a homepage with Windows and Linux downloads.

**Story:** starts in Aaron's house. Main goal: $200 from the Steel Toe Morning Show. Johnny cohosts; his money errand
is a side quest (J). Digger is the only person in Johnny's house. Shops are seamless: order at the counter.

**Controls rule:** nobody should need Esc then Resume to get mouse or keyboard back.

**Open problems, in order**
1. Web performance: about 2,800-3,000 draw calls at the start, slow load; not measured on real hardware.
2. Voices: about 145 of 546 lines unrecorded (ElevenLabs key quota); Minnesotan Oz not recorded.
3. Little of the multiplayer port has been seen on screen; bridge online test timed out.
4. Characters: puffer coat lumpy, Aaron looks young, small gaps at cuffs and waists.
5. NPCs and Oz stand slightly sunk into pavement slabs; no gamepad movement.
6. `police_combat_test` scattergun check is intermittent.

Sections below record how each system was specified and built; where they disagree, this section wins.

## 1. Pillars

1. **Cold, funny, Minnesota.** A satirical crime comedy (Aaron & Oz). Cork pistols, hotdish hoses, lutefisk gags. No graphic violence; hits stagger, down and arrest.
2. **One world, two modes.** Story mode (single player, scripted) and online free roam (server-authoritative) share the same town, roads, buildings and weapon feel.
3. **Readable and fair.** Every shot, crash and arrest has clear feedback. The server decides all consequences online; clients only predict presentation.
4. **Runs on the web.** GL Compatibility, no per-shot real-time lights, cheap particles, ~3.5k meshes, play.ergot.xyz must hold framerate on integrated GPUs.

## 2. World (current)

St. Cloud (x -100..100), Sauk Rapids over the river (x 120..256), Rockville to the west along Hwy 23 (x -560..-100). Rockville has Main/Cross St, Stoney's bar (hot-dish courier job), the Co-op, farm stand, water tower. The online server has the same bounds (`server/serve.py` WORLD_X0..X1) and a patrol graph that covers Rockville with its own deputy.

## 3. Shooting (story and online): refinement spec

### 3.1 Problems found
Online:
- Hit tests use the target's position *now*, but the shooter sees targets about 90 ms in the past (interpolation) plus network delay, so shots at what you see miss.
- The reticle is a fixed point 12 m ahead of the body; the camera sits behind and above the shoulder, so the shot does not go where the reticle points.
- Reload happens only when empty; no manual reload; no hit confirmation, muzzle flash, impact or sound cue; no hold-to-fire.
- The hit circle (0.45 m) is unforgiving at range.

Story:
- Shots leave the chest horizontally along *body facing*, not the camera crosshair; no pitch; reticle and shot disagree.
- No tracer, flash, impact, hit marker, recoil or kill confirmation.
- No aim assist; no spread model; guns feel identical apart from numbers.

### 3.2 Design
Shared feel (both modes), implemented once in `GunFx` (static helpers):
- **Muzzle flash** (emissive mesh, 60 ms), **tracer** (130 ms), **impact puff** (cork pop on bodies, dust on cover). No real-time lights.
- **Hit marker** at the reticle: white tick for a hit, gold for a down/arrest, brief; **reticle** turns red when the aim ray is over a valid target.
- **Camera recoil**: small pitch kick plus shake that settles in 120 ms. Stronger for the Scattergun, minimal for the Hose.
- **Aim from the camera**: the shot direction is muzzle to the point under the crosshair (camera ray hit, or a point at weapon range), which removes camera/body parallax.
- **Aim assist**: if a target is within ~4 degrees of the camera ray and in range with no cover between, bearing snaps to its chest. Stronger when aiming (RMB), none on the first frame after a flick.
- **Spread**: hip fire has bloom that grows while moving and fires; aimed fire is tight. The Scattergun fires several pellets.

Online specifics:
- **Lag compensation**: the server keeps ~1 s of position history per player and officer. A `shoot` carries `lag` (the shooter's displayed delay: interpolation delay plus half round trip), clamped 0..0.3 s; targets are rewound to that time for the hit test. The shooter's own position is never rewound; cover is static.
- **Manual reload** (R). A `reload` command; 2.5 s; cannot shoot while reloading; the HUD shows a reload bar and ammo pips.
- **Hold to fire** at the cooldown (0.55 s).
- **Forgiving hit radius** grows slightly with distance (0.45 m + 0.015 m per metre).
- `shot` events carry `hit` (`player`, `officer`, `cover`, `none`) and `vid` so every client draws the right impact and the shooter gets the hit marker.

Story specifics:
- Each gun keeps its own cooldown/damage/range from `Weapons.DEFS`; add `spread`, `recoil`, `pellets` there. The Hose keeps hold-to-fire.
- Pitch is respected (a ped on stairs or a cop in a cruiser can be hit); walls and cars block; story Wanted heat reports are unchanged.

### 3.3 Tests
- Server: lag-compensated hit on a moving target, miss when the shooter's lag is ignored, lag clamp, reload gating, event fields, aim-assist radius, no regressions in `test_roam`/`test_online`.
- Godot: `tests/shooting_story_test.gd` (aim from camera, hit and miss, pellets, recoil settle, hit marker state), online wire test extended with the new event fields, `police_return_fire_test` and `combat_test` stay green.

## 4. Car physics: spec

### 4.1 Current model
Story `scripts/actors/vehicle.gd` is a kinematic `CharacterBody3D` with a scalar forward speed and a yaw rate. There is no lateral slip, no weight transfer, no handbrake, no surface effects. The online server (`serve.py`) uses a similar scalar model for cars, and the online client predicts the local car from input. Police and ambient AI use the same vehicle class. This is stable and cheap but feels on rails, especially on snow.

### 4.2 Goals
- **Lateral grip and slip**: velocity is decoupled from heading. Grip pulls velocity toward the facing direction; low grip on snow/ice gives drift and understeer, high grip on plowed road.
- **Handbrake** (Space): cuts rear grip for a controllable slide.
- **Weight transfer**: body pitch on braking/accel and roll in turns (visual only, from existing model parts).
- **Collisions**: speed-dependent impulse, spin from off-centre hits, damage scaled by closing speed. Keep the existing ped-hit and heat rules.
- **Per-style tuning**: sedan, buick, cutlass, wagon, pickup, plow each get `grip`, `mass`, `handbrake_grip`, `snow_grip` in `params`.
- **Surface grip**: road, sidewalk/snow, bridge deck, ice on the river banks.

### 4.3 Constraints and risk
- Police pursuit AI, ambient traffic, the Rockville drive tests, the jitter test and `town_drive_test` (bridge chase) are tuned to the current model; slip must default to near-zero for AI-driven cars so they path as before.
- Online: the server must remain authoritative. The same slip model has to run in Python (`serve.py` car step) and in the client prediction, or the client will rubber-band. Land it behind a protocol-compatible change: cars already replicate x, z, yaw, speed; add `slip` (lateral velocity) to the snapshot, clients ignore unknown fields.
- Web performance: no new physics bodies, math only.

### 4.4 Rollout
1. Story first: slip model in `vehicle.gd` with params, handbrake, visual roll/pitch; keep AI at legacy grip until retuned.
2. Tests: `driving_test`, `jitter_test`, `town_drive_test`, `rockville_drive_test`, new `tests/car_slide_test.gd` (handbrake slide angle, snow vs road stopping distance, no wall tunnelling at max speed).
3. Online: Python model plus client prediction; `server/test_roam.py` car tests; verify with the local two-client scripts before deploy.

## 5. Delivery plan

1. Commit and deploy the verified Rockville/multiplayer build (in progress).
2. Shooting overhaul: server (lag comp, reload, event fields, tests), online client, story (`GunFx`, camera aim, aim assist, recoil, HUD).
3. Car physics, story first, then online.
4. Update `PROJECT_STATUS.md` after each step with real test results.

## 6. Open design questions
- Should story guns have magazines and reload, or stay a reserve-ammo pool? (Default: keep the pool, add a short reload beat only for the Scattergun.)
- Should online players be able to shoot from a car window? (Default: no, as today.)
- Slip on ambient traffic: off until retuned.

## 7. Backlog (on hold until the owner says go)

Nothing below is in progress. The owner asked for these to be recorded here for now.

### Next up
1. **Car physics**, story first, then the matching server model (section 4): lateral grip and slip, handbrake, body roll and pitch, collision response, per-style tuning, surface grip. Tests: `car_slide_test.gd`, `driving_test`, `jitter_test`, `town_drive_test`, `rockville_drive_test`, `server/test_roam.py`.
2. **Minnesotan voices, Fargo style.** Scope: Oz and the supporting cast (Cheeto, cop, bartender, Doris, vendor, pedestrians). Never Aaron or Johnny. Blocked on the owner confirming the ElevenLabs key has text-to-speech and voice permissions (the current key can list voices but cannot read the account). Follow `tools/VOICE_WORKFLOW.md`: estimate, one test line, listen, then batch. Keep the key out of chat, args, files and commits; the owner should also rotate the key that was printed into a session by mistake.
3. **Update `PROJECT_STATUS.md`** with Rockville, Hot Hands, shooting, aspect-ratio expand, the shop fix, the real test results and the gaps below.

### Known issues
- `town_drive_test` "cruiser kept up across both bridges" fails (gap 111-150 m against a 110 m limit, about 570 s) on the original published commit `2c691b8` as well. Load sensitive, not a Rockville regression. Needs a proper look at pursuit repathing (the cruiser stalls at a path end for about 1.3 s) or a looser test.
- `weapons_cars_visual_test` has never finished a clean run (it hung for 31 minutes once). Needs investigation.
- Rockville parked cars cost about 100 meshes each because `VehicleBuilder` always builds an interior. Add a no-interior option for parked and far cars.
- Rockville prop colliders are exported to the server map but have only been checked on the Hwy 23 and Stoney's routes. A prop on a sidewalk blocked an online test route once; keep props off patrol routes.
- A prop-kit draw-call baseline has not been measured.

### Shooting follow-ups
- Audio cues for shots and hits.
- Online gold hit marker for officer arrests (the `arrest` event has no `by` field; officers never go down).
- A test for the online reticle, hit marker and reload bar drawing, and for hold-to-fire.
- Story: reload beat for the Scattergun, per-gun recoil tuning, Scattergun spread was lowered to 1.8 for `police_combat_test`.

### World and polish
- Rockville: farm vehicles that move, a working snowplow, more jobs.
- Seamless interiors conversion (`BUILDING_ROLLOUT.md`), a full playtest pass, web GPU frame-time check, 16:9 web HUD screenshot, `tools/snap-test` snapshot wrapper.
- Zen/Firefox: shop menus were frozen by browser pointer-lock handling; fixed in `4b7f113` (verified by the owner after a hard reload). A cached older build can keep serving; consider a visible build revision in the menu.

## 8. Test log: release `721bac8` / `4b7f113` (2026-12-17)

Real results, run serially.

Server and online (before release, quiet machine):
- `python3 -B -m unittest discover` in `server/`: 83 of 83 pass.
- Online scripts: `run_courier_online`, `run_district_online`, `run_bridge_online`, `run_rockville_online` pass when run alone. Rockville and bridge each failed once under load or on a stale test route (fixed in the test) and passed on rerun.

Godot suites after the release (headless, one at a time, quiet machine):
- Pass (0 failures, 0 script errors): smoke, mission, favors, cold_arrival, side_jobs, economy_integrity, hud_layout, hud_markers, ambient_crowd, vehicle_styles, town_landmarks, minimap_town, rockville_town, stoneys, rockville_run, police_combat, police_return_fire, shooting_story, shop (incl. the pointer-lock regression checks), driving, jitter.
- **Fail: `combat_test`, 1 failure: "police are dispatched after the report".** Not yet investigated. Likely related to the story gun rework (shots now follow the camera) or to timing; rerun alone first, then check whether the punch report path still dispatches police.
- **Unfinished: `weapons_cars_visual_test`** never completed (was still running at the stop point and was stopped by PID). Same behavior as the earlier 31-minute hang.
- Not run in this batch: `town_drive_test` (known pre-existing chase failure, see section 7), `rockville_drive_test`, `aspect_ratio_test` (passed at 2556x1051 and 1076x1321 earlier in the session).

Live: play.ergot.xyz revision `4b7f113` (verified); ergot server release `81622ca11cc3a0c5`, `autoe.service` active; guest probe over `wss://ergot.xyz/game` returned welcome, 4 officers, 8 cars and ping/pong; shop menu verified working in Zen after a hard reload.

Stopped here at the owner's request. Nothing in progress. Uncommitted: this document.

## 9. Polish stopping point (2026-12-18 17:40 EST) - NOT committed, NOT deployed
Live site 4b7f113 / server 81622ca11cc3a0c5 unchanged. Working tree has uncommitted polish.
- Done: 4x MSAA + smooth retro filter (toned grade); Oz pug rebuilt (pug_mesh.gd); cars (car_kit, nuance, chrome, plates); sky dome + treeline; building skins + street decals + window glass; mipmapped textures; camera near 0.25; zfight audit test (451 offenders left, gate 500).
- NEW skinned humanoids (ped_mesh/ped_paint/skeleton_driver, CharacterBuilder.use_skinned = true): works, 33/33 skinned, smoke/ped_rig/appearance pass. Flaws: head/hat/glasses/pendant attachments misfit (HEAD_FIT guesses), A-pose arms, hand ring floats, 1280 tris, held-weapon grip height unverified, atlas paint ~21 ms (lazy-generate for web), no web check, remaining suites (combat, shooting, crowd, hud) not run with skinned on.
- Before shipping: batch props draw calls (+600-900), fix 451 z-fight offenders, verify wall skins in screenshots, remove assets/third_party and rejected packs, full serial regression, web export check.
- 17:45 update: skinned peds switched OFF again (use_skinned=false in character_builder.gd) on the owner's instruction; original rigid models are live in the tree. Idea kept: PedMesh/PedPaint/SkeletonDriver files remain. Tweaks made so far: head attach scale (0.44,0.52,0.5), torso attach (0.7,0.95,0.78), SkeletonDriver.ARM_IN=17 deg to pull A-pose arms down, Aaron traits heavy/shoulder 0.75. Open: floating ring, garbled pendant, stiff walk, hand-grip height, small face.

## Minnesotan dialogue and VoiceDirector
- `scripts/core/npc_lines.gd`: new categories (`bump_*`, `bank_teller_*`, `bank_guard_*`, `bank_manager_*`, `bank_civ_*`, `carjack_driver_*`, `carjack_witness`, `cop_warn/pursuit/arrest/lost/witness`, `ambient_pair_*_a/_b`, `mission_nudge_*`). IDs are `<category>.<n>`; legacy IDs unchanged. `CAT_VOICE` maps category to `assets/audio/voices/<voice>/`; `PAIRS` defines two-person conversations.
- `scripts/core/voice_director.gd` (`VoiceDirector`): priorities, speaker/global/category cooldowns, shuffled bags, interruption, distance/visibility gating, max speakers. Subtitle is always emitted; audio only if a local `.res/.ogg/.mp3` exists. `VoiceDirector.subtitle()` is the single route into `Missions.say_if_quiet`.
- Offline tools: `tools/voice_manifest.py` (cost/diff, no network), `tools/voice_generate.py` (dry run by default, env `ELEVENLABS_API_KEY`, `--budget-chars`, never aaron/johnny). Voice ids/authorization in `tools/voice_map.json`.

## Title screen and UI kit (UI-A)
- `scripts/ui/ui_kit.gd` (`UiKit`): shared palette, `UiKit.theme()`, label/button helpers, `ui_scale` ([ui] in user://settings.cfg, applied via window content scale), safe margins, focus wrap helpers, synth blips.
- Title: `scripts/ui/title_art.gd` (cover crop + parallax + snow) and `scripts/ui/main_menu.gd` (Continue only with a valid save, New Game confirms if a save exists, Multiplayer, Settings, Credits, Quit disabled on web). Credits text in `scripts/ui/credits_data.gd` (cover provenance is a placeholder). Test: `tests/title_menu_test.gd`.

## Pedestrian impact reactions and ragdolls
- Vehicle hits are graded by the car's speed (`vehicle.gd` passes its velocity as ped meta `hit_vel`): under 2 m/s a flinch and side-step with an "Ope!" line (`ped_bump`, no damage); 2-6 m/s a stagger with a catch step, then flee; over 6 m/s (or hp gone) a knock-down.
- Knock-downs use `scripts/actors/ragdoll.gd`: 10 jointed rigid bodies built from the humanoid's pivots (layer 256, mask world+vehicles, no self or player collision, speed/spin clamped, extra damping after 3 s). Max 6 at once (`PedNPC.MAX_RAGDOLLS`), the rest use the old fall animation; guns keep the old non-graphic fall. Peds more than 70 m from the player just stand up.
- Get-up waits for the ragdoll to settle and for an upright capsule of free space (world + vehicles), snaps the body to the torso xz and the ground, restores the pivots and plays a 0.7 s rise (`rising` state).
- Repeated hits inside 40 s escalate: longer and farther flee, nearby peds scatter (max 3), the third punch reports "assault" once per 45 s through `Wanted.report_incident` and fires `Missions.notify("ped_threatened")`.
- Tests: `tests/ragdoll_test.gd`, `tests/ped_impact_test.gd`; frames: `tests/ragdoll_shots_test.gd`. The player is never knocked by cars (movement untouched).

## Granite Valley Credit Union heist (story mode, `BankRobbery`)
Walk-in building on the old bank lot (-45,-41), front door south onto the street, staff back door north (`BankInterior`, `WalkInBuilding` with `back_door`). Lobby, glass teller counter (3 tellers: Brenda, Kayla, Gordy), manager's office, vault, guard Randy, 5 customers, security camera, alarm bell + strobe. `WorldBuilder.story_bank` is set only by the story game, so online/server worlds and `server/map.json` keep the old solid box.
Flow (`scripts/world/bank_robbery.gd`): IDLE -> CASING (inside; draw a gun, press E at the lobby counter, or hold aim on a teller) -> ACTIVE -> ESCAPE (left the building / police called) -> COOLDOWN. Aiming only covers the nearest person in the line. Tellers hesitate then comply and open their drawer; a teller you are not covering reaches for the silent alarm (a "!" shows, cover her to stop it). The guard draws after a few seconds unless you cover him (then he surrenders); a drawn guard you ignore stops you (bust). Covering the manager opens the vault (3 stacks, 2 bag slots each). Bag = 8 slots (drawer 1). Grabs are E-hold 0.6 s per drawer/stack. Customers lie down, freeze or run out and call it in.
Police timing through `Wanted.commit_crime`: loud alarm +3 s, shots +3.5 s, customer who fled +6 s, staff after you leave +5 s, camera +30 s once it has seen you (shoot it out to cancel), silent alarm +14 s (all plus Wanted's own 1.5 s). A repeat attempt makes the guard and tellers quicker and queues a second dispatch (more heat).
Money: grabs go straight to `Economy.cash` (HUD) and `Economy.hot_cash`; hot loot is lost on a bust, never written to a save, and becomes yours when heat is gone and nothing is pending for 6 s outside. `Economy.bank_stock` (0..1, saved as `bank` with the heist count) refills over 8 minutes of game time and scales payouts; below 0.3 the bank cannot be robbed again ("staff recovering"). `reset_state()` restores every NPC, drawer, the vault and the alarm. Lines are `brenda.*`, `kayla.*`, `gordy.*`, `randy.*`, `halvorsen.*`, `customer.*`, `aaron.bank` in `NpcLines` (stable positional IDs, no audio yet). Test: `tests/bank_robbery_test.gd`.

## Settings, pause, results and loading (UI-C)
- `scripts/ui/game_settings.gd` (GameSettings) owns `user://settings.cfg`: [audio] master/music/sfx/voice, [graphics] msaa/render_scale/vsync/retro_look, [display] fullscreen/resolution, [input] mouse_sens/pad_sens/pad_invert_y, [subtitles] on/size/speakers, [ui] ui_scale. Everything is sanitised/clamped on load and set; applied at startup from `Boot`.
- Music/SFX/Voice buses are created at runtime (no bus layout exists); players on Master are routed by a `node_added` hook, HUD/dialogue voice and the score set their bus explicitly.
- `scripts/ui/settings_screen.gd` (SettingsScreen) is used by the pause menu and `scenes/settings.tscn` (title menu). Display changes get a 15 s keep/revert prompt and are only saved once kept; display tab is hidden on web. Key bindings are a read-only list (rebinding not offered).
- `scripts/ui/result_screen.gd`: BUSTED / WASTED veils and the mission-results card (non-blocking, never takes input). There is no death system yet, so WASTED is only reachable via `show_wasted()`.
- Loading (`scenes/loading.tscn`) shows real `load_threaded_get_status` progress and rotating Minnesota tips. Tests: `tests/settings_test.gd`, `tests/menus_visual_test.gd`.

## Car crash detail (CrashFx)
`scripts/gfx/crash_fx.gd`: Vehicle calls `CrashFx.on_step()` each physics tick. Impact speed along the hit normal dents/crumples nearby body meshes (transform only, reversible via `CrashFx.reset`), hangs or drops bumpers, cracks then removes glass, kills lamps, throws pooled debris (max 12), sparks on scrapes, smoke at damage >= 0.6, crunch sound, camera kick. Damage 0..1 persists as vehicle meta `crash_damage`. Test: `tests/crash_fx_test.gd`.

## 10. Supercars and car handling (story)
- Styles `gt` (STRATA Corsa, mid-engine wedge, wing, quad exhausts, 58 m/s) and `muscle` (BRAWLER Stallion, 46 m/s): `scripts/gfx/supercar_kit.gd`; `VehicleBuilder.build(style, color, police, interior)`; `interior=false` is the ambient LOD. Lamp meshes (HeadLamp/TailLamp/ReverseLamp/IndicatorLamp) own per-car materials; front wheels sit in `SteerPivot*`.
- Handling: `Vehicle.BASE_PHYSICS` / `STYLE_PARAMS` (data-driven). Player-driven cars use a grip/slip integrator (soft understeer, tail steps out under throttle via friction circle, handbrake slide, downforce); AI-driven cars keep the kinematic model. Visual-only pitch/roll springs, curb smoothing and wheel spin/steer on the model node; the body never tips.
- Audio: synthesized supercar loop + turbo whoosh + exhaust pops + tyre squeal (`AudioGen.engine_gt/whoosh/pop/squeal`).
- Spawns: demo `gt` at (-20, 3) on the start street; ambient traffic is rarely a gt/muscle. Online free-roam styles are untouched.

## In-game HUD (UI-B)
Steel/charcoal plates with a coloured left bar, snow-white text, gold for emphasis, red/blue only for wanted. Everything sits in the 5% safe rect (`UiKit.safe_margins`). Top-left money with +$/-$ ticks, conditions (drunk/stuffed); top-centre objective (bright when new, dims after 9 s) and hints (urgent = large, red bar); top-right wanted stars + state (POLICE CHASE / SEARCHING / EVADING with countdown); centre prompt with a real key cap read from InputMap (`InputGlyphs`, switches to gamepad glyph after gamepad input); bottom-centre subtitles with speaker name; bottom-left weapon/ammo and radio (both fade when idle); bottom-right minimap, plus speed/gear only while driving. No health bar exists in the game, no reload and no fuel, so none are shown. Screenshots: `tests/hud_shots_test.gd`.

## Voiced dialogue

Dialogue lines play a local clip where one has been generated (412 of 545 line and speaker pairs so far) under assets/audio/voices (see tools/VOICE_WORKFLOW.md). Peds and bank staff speak from their position on the Voice bus; the HUD speaks everyone else. A missing clip leaves the subtitle and blip as before. Supporting voices are stock voices with Minnesotan phrasing. Oz still has the earlier voice and wording; the Minnesotan rewrite is pending (tools/oz_minnesota.py).

## All cars drivable (story)
Every car you can see is enterable. World builders draw parked cars and farm machines as plain mesh +
static box and `SceneryCars.tag()` them; in story mode `scripts/world/scenery_cars.gd` swaps a tagged one
for a real Vehicle within 15 m (same model and transform) and swaps it back past 28 m if untouched.
A driven, moved or damaged car stays where it was left. Taking one is ordinary car theft (witnesses only).
Online and the server map export keep the static versions. New scenery cars must call `tag()`;
`tests/all_cars_test.gd` fails on a loose wheel. Parked cars reset on reload (vehicles are not saved).

## Walk-in interiors (story only)
- `WorldBuilder.story_interiors` (set by `game.gd`, cleared on exit) makes every ordinary building enterable; online/server keep solid boxes.
- `scripts/world/interiors.gd`: each building registers a site (walls with a doorway replace the box collider). Within 20 m of a player on foot the far facade is swapped for a hollow shell, one furniture mesh and 1-4 `InteriorNPC`s; freed beyond 28 m. Caps: 5 rooms, 12 inhabitants. Seeded by building position.
- A drawn gun inside: hands up and one line; aiming at them: one `Wanted.report_incident` per building per session.
- Not converted: gun store / food venue shop menus still use their door prompt and fade room; silos, towers, house garages and backdrop skyline stay solid.
- Test: `tests/interiors_test.gd` (walks every doorway; with an OUTDIR argument takes screenshots only).

## Wanted levels (story mode, 6 stars)

Online free roam keeps its own 3-level server rules (`server/serve.py`, unchanged).

| Stars | Response |
|---|---|
| 1 | One cruiser and an officer, warnings |
| 2 | Two cruisers, pursuit |
| 3 | Three faster cruisers that ram a moving car |
| 4 | Roadblocks ahead of a driving player; officers armed with cork pistols |
| 5 | Tactical vans, more officers, helicopter with searchlight |
| 6 | State Patrol and everything above, shorter search pauses |

- Crimes carry points and a cap (`GameConfig.CRIMES`, `LEVEL_POINTS`). Ordinary mischief stops at 2, gunfire at 3, bank jobs start at 3 and reach 5. A spree (4+ violent reports in 90 s) unlocks 5, 7+ unlocks 6.
- Evasion time grows with level (14 to 52 s). The minimap shows the search circle; outside it cools 1.35x, indoors 2x, and switching to another car unseen knocks off half the timer (once per search).
- The helicopter only sees what its searchlight covers: go indoors or outrun the beam.
- Police radio is subtitle-only. Arrest fines rise 25% per star above one.

## Car bodies

Cars are lofted, not boxed (`scripts/gfx/car_body.gd`): a cross-section swept nose to tail, with arches cut around the wheels, flared wings, tumblehome, a crowned roof and curved glass (`CarKit.greenhouse`). Each style is a small table in `CarBody.spec()` (deck line, width, flares, screen positions, pickup bed). The skin is split into panels (hood, trunk, doors, fenders, quarters, caps) and four windows so `CrashFx` can dent and crack them one at a time. Stripes, seams and police doors follow the surface as "ribbons". Body and glass are about 2,500-3,200 triangles per car, wheels and trim extra.

## Game feel (camera, movement, sound)

- Camera: two sphere sweeps (head to pivot, pivot to camera) keep it out of walls; never below 35 cm; teleports snap.
  In cars: speed FOV, a longer boom, road rumble, and the view leans into a slide.
- Aaron turns at a capped rate and eases into a run. Car doors, footsteps (snow, boards, pavement), landing thuds,
  wind, room tone, door creaks, gunshots and hit ticks are all synthesised (`AudioGen`, `FeelFx`).
- Floors and pavements are thin visual slabs over the y = 0 physics ground; `FeelFx` lifts Aaron's model onto them.
- Getting out of a car needs ground, body clearance and a clear line from the car (never through a wall or rail).

## Steel Toe Morning Show (main goal, story mode)

- Goal: earn **$200** on the show (`GameConfig.SHOW_GOAL`, `Economy.show_earned`). Tips are also spendable cash; the goal counts everything ever earned on air. Free play continues afterwards.
- Aaron's home (`scripts/world/aaron_home.gd`): walk-in house west of the old Rockin' 101 building, "Home" on the minimap, flat entry, studio desk, bed, couch. A new game starts inside it.
- The show (`scripts/ui/show_menu.gd`): E at the desk. Five segments; the chat hints at the mood (mad / cozy / dumb), pick 1 of 3 bits (1/2/3, click or gamepad), bonus for picking while the applause light is in the gold. A perfect show pays about $70-90, a weak one a few dollars. Esc leaves and keeps the tips received.
- Between shows: 90 s cooldown. Finishing any mission or job clears it and gives "fresh material" (warmer room, up to 3).
- Johnny cohosts from his wheelchair and his remarks move the meter. His chair fund ($1,500) is now an **optional side quest**, offered when you talk to him after a show. Old saves that had chipped in keep it.
- Past Due remains the opening errand.

## Set dressing (outdoor and indoor)
- `scripts/world/dressing.gd` (`Dressing.build`, one hook in `WorldBuilder.build`): pines, birches, curb snowbanks, poles and wires, street furniture, Rockville porches and back yards, lot vignettes, facade and rooftop detail, forest belts, field fences and ice fishing shacks. Merged into ArrayMeshes per 48 m chunk (far layer, close layer culled at 95 m, lit-glass layer). Colliders only in story mode, so `server/map.json` is unchanged. Placement avoids colliders, roads, doors, building footprints and mission spots.
- `Interiors._dress` (second furnishing pass, same single room mesh): trim, beams, pendant lamps, windows, wall art, coats, table settings, stocked shelves, and per-type modules (booths, pool tables, aisles, desks, project cars, den/laundry corners) in large rooms with a clear aisle from the door.
- Shots: `tests/env_shots_test.gd` (town, with draw-call counts), `tests/env_interior_shots_test.gd` (rooms before/after).

## Performance notes
- `UbcDriver` shares sampled poses (30 per second) between bodies with the same rig, and updates by camera distance: every frame under 25 m, every 2nd/4th/8th further out, every 16th when off screen (beyond 10 m). Ragdolls stay at full rate.
- Export presets leave out `assets/third_party/*` (nothing loads it) and the 1024 px icon (the game uses `cover_icon_256.png`). UBC normal/roughness maps are capped at 64 px (vertex shading does not use them visibly).

## Living pedestrians (`scripts/actors/ped_social.gd`)

- **Talk** (E): a short line plus three replies on keys 1-3 (friendly, rude, ask); the mouse stays with the camera. Walking off closes it. Temper (friendly, jumpy, grumpy) picks the answer; rudeness twice makes a grumpy one shove back.
- **Contact:** walking into someone pushes them; repeats make them flee or shove back; a sprinting check staggers them. Walkers steer round the player and each other.
- **Habits:** look around, check the watch, phone, smoke break, wave, sit on the two St. Cloud benches, and pairs stopping to chat.
- **Trouble:** shoves, crashes, punches and gunfire (severity 1-3) make bystanders gawk, yell, back off, cower, run or "call it in", by temper and distance, with cooldowns. The call is flavour only; Wanted rules are unchanged.

## Character clothing (modelled garments)
`tools/blender/build_clothes.py` (Blender, headless; hand-edit source `tools/blender/clothes.blend`, male heavy only)
builds `assets/characters/clothed/{male,female}_{average,heavy}.glb`: shirts, hoodie, puffer/parka, jeans, work pants,
boots, sneakers and Aaron's head pieces and MN chain, skinned to the unchanged UBC skeleton, with only visible skin kept.
`scripts/gfx/ubc_body.gd` picks pieces from the appearance spec and colours them by material; without the GLBs it falls
back to the old painted-body shader. Rebuild: `flatpak run --filesystem=<repo> org.blender.Blender -b --python <repo>/tools/blender/build_clothes.py`, then `--import`.

## Draw-call batching (StaticMerge)
`scripts/gfx/static_merge.gd`, run at the end of `WorldBuilder.build`, bakes static meshes into one ArrayMesh per material per 48 m chunk (flat colours share a vertex-colour material). Scenery cars and walk-in buildings merge only within themselves; named, scripted, hideable and interior nodes are left alone; colliders are unchanged. Small details are culled at distance and cast no shadow; moving cars only get that trim. Rules for new world code: a mesh that will be hidden, moved or looked up later needs a name (or a script/meta). Disable with `StaticMerge.enabled = false`.

## Police fire and story walls
Armed officers (return fire, or heat 4+) need a clear line: walls, vehicles and people block it. With story interiors the
buildings are hollow, so their walls block sight from both sides. `tests/police_return_fire_test.gd` clears walkers and
traffic and shoots along x = 12, which is open ground.

## Online parity (server side)
Server-authoritative: 30 Hz tick, 6 wanted stars with patrol escalation and police corks at 4+, gt/muscle drift handling, AI traffic, carjacking and stealable parked cars, knock-down/bump event data, shove and emotes, walk-in building walls. Numbers and the exact protocol fields: `server/ROAM.md`, "Parity update". Not ported: story missions, police cruisers/roadblocks/helicopter, driving the static scenery cars.

## Online client: story features ported (`scripts/online/`, no story content)
- Skinned, clothed bodies for players (avatar choices map onto them), officers and local-only NPC traffic drivers; clips for punch, shot, reload, hit, talk, interact and driving. Knock-downs use `Ragdoll`.
- `online_fx.gd` is the cosmetic layer: car lean/wheels/skids/squeal/engines/crash damage (inferred from snapshots), footsteps/wind/doors, law audio and BUSTED screen, carjacked-driver tumble, jukebox, walk-in rooms.
- Tab opens a weapon wheel with what the server knows (fists, cork pistol); the player list moved to L. F shoves, G waves, Space is the handbrake in gt/muscle.
- Walk-ins are built only when `welcome.interiors` is true (map.json must be the matching export). Interpolation delay follows the snapshot rate (20 or 30 Hz).
- Test: `tests/online_fx_test.gd` (offline, hand-made snapshots).

## Breakable roadside props (`scripts/world/destructibles.gd`)
- Mailboxes, trash cans, hydrants (water spray), parking meters, signs, cones, newspaper boxes, snowmen, fence sections and bus benches along the streets of all three towns. Seeded placement; MultiMesh batches per type and 120 m cell; no colliders (server `map.json` unchanged).
- Vehicles above 3 m/s break them (debris capped at 24, small speed loss and camera kick); Aaron's punches and shots too in the story game. They respawn after 3 minutes when the camera is over 45 m away.
- Breakage is local: online players see the same layout but not each other's wreckage history. Test: `tests/destructibles_test.gd`.

## Oz model (pug)
`tools/blender/build_oz.py` (Blender 5.3, headless) builds `assets/characters/oz/oz.glb`: one vertex-painted mesh per rig pivot, named `<pivot>` or `<pivot>__<material>`, ~11k triangles. `CharacterBuilder.build_oz()` swaps these onto the existing pivots; without the file the old lofted pug is used. Edit the script and re-run it, then re-import.

### Car detail pass
Keep vehicle add-ons in proportion: no flat snow slabs on the hood or trunk (roof snow stays lofted on the greenhouse), slim police light bar and open push bar, compact plow hopper. Every car has windscreen wipers (CarKit.greenhouse); road cars add small badges, hollow exhaust tip, and mud flaps on wagon/pickup/plow. Review with tests/car_round_shots_test.gd.

## World signs
`scripts/gfx/sign_fit.gd` (SignFit) shrinks each fixed sign label to fit the board behind it, at build time (before StaticMerge). Non-BoxMesh boards: set_meta("sign_max", Vector2). Floating text: SignFit.back(). Check: tests/sign_fit_test.gd.

## Quiet beats (story mode)
- Home ending (`MissionData.HOME_ENDING`): plays once, after the show that crosses $200. Oz gets a bed by the couch and the whiteboard is ticked; both reappear on Continue.
- Chair ending (`MissionData.CHAIR_ENDING`): plays once, when the last chip-in fills Johnny's $1,500 fund.
- Four things to look at in Aaron's house (`MissionData.HOME_LOOKS`), different lines before and after the home is his. Callers on the show (`ShowLines.CALLERS`) are captions only and stay up until the player chooses.
- Only Oz's last ending line is recorded; the other new lines are subtitles until there is quota. Test: `tests/story_beats_test.gd`.

## Dec. 26 evening pass (branch `cooking`, not published)

**Flying.** Bush plane and helicopter at Sky Central and MSP. Thrust, drag, stall below about 17 m/s, banked turns, flare assist on gentle approaches. Hard landings, sloppy dives and flying into things wreck the aircraft; it is hauled home later. Leaving in the air gives freefall, then a steerable parachute (Space opens, A/D turn, W dive, S brake). Oz rides along.

**Airfields** are restricted: trespass 2 stars at Sky Central, 3 at MSP; taking an aircraft 3 or 4.

**On foot.** Vault or climb obstacles 0.45 to 2 m high, variable jump height, no chained rolls, fall damage above 10 m/s.

**Weapons** are Blender models (`tools/blender/weapons.py`) held with two-bone arm reach. New: hockey stick, Opener Rifle, Tater Tot Mortar.

**Also.** M opens a full map (story pauses), L toggles the minimap legend. Snow, road and concrete have their own footstep and tyre noise. Car doors swing as Aaron gets in and out. The Reimbursables: three clues, each naming the next door, $150 once. Mods: see `MODDING.md`.

**How it was checked.** Headless tests under `tests/` with isolated saves (`aircraft_*`, `fall_damage`, `vault`, `surface_sound`, `full_map`, `mod_loader`, `south_metro`, `gun_handling`, `wheel_spin`). Flying, parachute, vault and door animations have not been played by a person.

### Later the same evening
- **Cars.** 13 new Blender body styles (pickups, supercars, sedans, SUV, van, taxi), wheels that spin, part-by-part crash damage, and a struck car is now shoved and spun (`tests/car_bump_test.gd`).
- **Minneapolis.** Lane traffic and parked cars are real, enterable cars; beyond about 40 m each is one mesh (draw calls stayed level with the old stand-ins at four test views). US 10 and the Mississippi curve, with guide signs.
- **Buildings.** Roofs stay on indoors and the camera keeps under them. Furniture and facades are Blender models with less clutter. The three shop interiors moved to z -300, clear of Minneapolis.
- **People.** New hats and hair, ragdoll get-up, sit, eat and drink clips, NPC and police vaulting.
- **Sound.** Non-voice sound rebuilt in `audio_gen.gd`. Judged from waveforms only; nobody has listened to it.
- **Also.** FPS counter (on in test builds), footprints no longer drop from cars, textures and quality presets.
- **Release page.** `tools/publish-web` builds stable from `main` and beta from a `beta` branch (web, Linux, Windows). Beta uses its own save folder and private servers only (`tools/site/HOSTING.txt`).

### Checks before the Dec. 26 deploy
- Server: 102 Python tests pass against the newly exported map.
- Game: 46 gameplay tests run. Fixed tonight: stale shop entry in `side_jobs`, the curved Highway 10 check, a freed-sun error.
- Still failing, the same way on the previously live code: `side_jobs` (getaway car, skip-when-broke; 7 checks), `oz_distract`, `stool`, `jukebox`, `car_cabin`.
- Beta web build loaded and driven in Chromium. Not checked: audio by ear, gamepad, a human playthrough, Firefox.
- Oz has his own parachute; aircraft show altitude, speed and stall warnings and turn back at the map edge.
- Known: one white square wall light on the main street.
