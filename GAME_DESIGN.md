# Grand Theft AuToe: Game Design

Living design doc. Owner: project lead (Claude). Status notes live in `PROJECT_STATUS.md`; this file says what the game should feel like and how each system is meant to work. Update it with every system change.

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
