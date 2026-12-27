# Free-roam server additions (additive protocol, local build, not deployed)

Old clients keep working: nothing existing changes shape. New keys are extra and ignorable.

## Snapshots (`state`, 20 Hz)
- Top level, new: `officers`: array of `{id, x, z, yaw, speed, target}`. `target` is a player id or 0.
  Officer ids are their own namespace (1..N); they are not players and not cars.
- Each `players[i]` gains: `heat` int 0..3, `delivery` bool, `cash` int (online only), `armed` bool, `ammo` int 0..6 (limited clip; auto reload).
- Existing `hp`, `down` unchanged. `cars` unchanged (8 cars; two start on the east bank, Benton Drive).

## Commands (client -> server)
- `{type:"equip", armed:bool}`: draw or holster the cork pistol. Ignored in a car or while down. Limit 4 per second.
- `{type:"shoot", aim?:float}`:
  - `aim` (optional) is a yaw in radians (finite number; the server wraps it to 0..2π and rejects anything else, ignoring the field). It is only used while standing: the server stores it as the player's `yaw`, so the replicated yaw in the next snapshot is the aim. Walking normally rewrites yaw to the move heading each tick, so a shot's aim is held for 0.6 s (`AIM_HOLD`) before the walk heading resumes; the shot itself always uses the aim you sent, never the walk heading. Heading convention is the existing one: forward = `(-sin yaw, -cos yaw)` in (x, z).
  - The server alone decides origin (the player's position), the ray, hit, cover, damage, ammo and cooldown. Without `aim` it uses the current yaw.
  - Needs: armed, not in a car, not down, ammo > 0, cooldown 0.55 s since the last shot. Empty clip reloads on its own in 2.5 s (`ammo` shows it). Range 18 m. Cover: the ray stops at the first footprint (building, rail, prop).
  - Cork damage 12 to a player (existing `hurt`, event `hit` with `src:"cork"`); an officer is staggered 2.5 s.
- `{type:"activity"}`: courier toggle (below). One call per 0.5 s per player, 4 per 2 s.
- Existing commands unchanged. Chat is used for all explanations (sender "Server", `only` the player).

## Broadcast (server -> everyone)
- `{type:"shot", id, x, z, tx, tz}`: shooter id, origin and the end of the ray (hit point, cover point or max range). Sent once per accepted shot.
- `{type:"arrest", id, fine}`: a player was arrested (released at the WHMH curb with 2 s of invulnerability, heat and delivery cleared).
- Existing `hit`, `down`, `respawn`, `health` keep their shapes; `hit.src` can now also be `"cork"`.

## Courier deliveries (independent of story missions)
- Endpoints (world metres, on foot, within 3.5 m):
  - WHMH curb outside the station: x = -30.0, z = -6.5
  - The Clearing (story `cold_vendor`): x = 169.0, z = -23.5
- E at one endpoint with no delivery running starts one (`delivery:true`); E at the other endpoint finishes it. Either direction works.
- Validation: on foot at both ends, at least 90% of the straight distance (about 180 m of the 200 m) walked or driven, minimum 12 s elapsed, expires after 6 minutes, 20 s cooldown between payouts. Downed or arrested players lose the delivery. Distance only counts steps of 3 m or less per tick, so teleports and spoofed positions add nothing (clients never send positions; the server owns them). Disconnect clears it.
- Pay: $40, added to online `cash` only (member profiles keep it in their private row key `money`; guests never saved). Story saves are never read or written.

## Police and crimes
- 4 roaming foot officers (2 per bank) patrol sidewalks, only while players are connected; up to 8 with reinforcements. Cleaned up when the room empties.
- Crimes (server-observed): a punch or cork hit on a player = +1 heat, a car hit or crash on a player = +2, hitting an officer = +3 (caps at 3). Hitting a player who is already wanted is not a crime. Cars: two of the eight now start on Benton Drive (188.5,14) and (183.5,-12); respawns also include (186,±4).
- Heat 0..3 decays 1 level every 25 s out of sight. Officers within 30 m with line of sight pursue; heat 2+ calls reinforcement.
- Arrest: an officer within 1.8 m for 1.5 s. Cost: 20% of cash (max $50) is confiscated, heat clears, the player respawns at the WHMH curb. Down also clears heat.
- Officers never damage players. No officers ever target a player with heat 0.

## Limits and budget
- Officers <= 8, shots limited by cooldown and the existing 70 packets/s frame limit, one A* repath per chasing officer per 0.5 s on a graph of 150 nodes, built at start-up. Measured with 16 wanted players and 8 officers: tick mean 4.8 ms, p99 7 ms of the 50 ms budget.
- Officers do not exist while no player is connected.

## Operations
- `serve.py --officers N` (0..6, default 4) sets the roaming officer count; 0 turns the police off. Tests that punch without wanting arrests use 0.
- Local package: `server/package` writes `build/autoe-server.tar.gz` (serve.py, identity.py, map.json, installer files only; no tests, no secrets). Not deployed.
- Tests: from `server/`, `python3 -B -m unittest discover` runs 73 tests (collision 21, roam 20, online 14, avatar 6, identity 4, others) in about 86 s.

## Rockville (west extension, local)
- World limits: x -560..256 (TownLayout.X_MIN is -560). `map.json` must be re-exported from Godot after any footprint change (`test_collision.py` diffs it).
- Officers, courier endpoints and respawns stay in the original St. Cloud and Sauk Rapids area. A wanted player who drives west into Rockville outruns the patrol graph: officers give up beyond 90 m and heat decays out of sight. Stoney's footprint is in `map.json` like every other building.

## Parity update (walk-ins, 30 Hz, 6 stars, traffic, law). Local, not deployed

All additive: the deployed client keeps working. Everything below is decided by the server.

### Handshake and snapshots
- `welcome` gains `tick` (int, snapshot rate in Hz, default 30: interval = 1/tick s), `max_heat` (6), `interiors` (bool: `map.json` has doorways, so build the world with `WorldBuilder.story_interiors`).
- Interpolation hint: keep about 2 to 3 snapshots of delay (0.07 to 0.1 s at 30 Hz) and buffer at least 0.5 s of samples (>= 16). Do not assume a fixed interval; read `tick` and fall back to 20 when absent. Input rate is unchanged (server drops a connection above 70 frames/s).
- Floats in `state` are rounded to 2 decimals.
- `state.cars[i]`: new `style` (string: sedan, buick, cutlass, wagon, gt, muscle). Optional, **absent means 0**: `slip` (m/s sideways, + = car's right), `drift` (1), `ai` (1 = AI driver aboard, `driver` is 0: seat an NPC), `parked` (1 = untouched parked car).
- Car ids: 1..8 free fleet (2 = gt, 5 = muscle), 101.. AI traffic (default 5, max 8), 201.. stealable parked cars (default 4, max 6). Ids never change meaning; a recycled car keeps its id and teleports.
- `players[i].heat` is now 0..6. The old HUD clamps it to 3.

### Driving
- gt / muscle: top speed 38 / 32 m/s (turbo cheat capped at 48), grip/slip model, `input.jump` is the handbrake. Other cars are unchanged (23 m/s) and ignore it.

### Events (server -> client)
- `hit` gains: car hits `kx, kz` (knockback m/s), `speed` (impact m/s), `knock` (2 = knock-down at >= 6 m/s, ragdoll; 1 = stagger), `car`; melee `kx, kz, speed, knock:1`; crash `speed, knock:0, car`. `src` may also be `"police"` (no `kx`/`knock`).
- `bump {id, car, speed, kx, kz}`: a 2 to 4 m/s nudge, no damage (flinch).
- `shove {id, vid, kx, kz}`, `emote {id, kind}` (only to players within 40 m).
- `officer_shot {officer, x, z, tx, tz, vid, hit}`: police cork (`officer` is an officer id, not a player id).
- `carjack {id, car, kind: "traffic"|"parked", x, z, yaw}`: `id` took the car; for `traffic` spawn the ejected driver (cosmetic) at x, z.

### Commands (client -> server)
- `{type:"shove"}`: push the player in front (1.6 m), no damage or crime; 1 s cooldown, 2 s protection for the victim.
- `{type:"emote", kind:"taunt"|"wave"|"talk"}`: 3 per 5 s; muted or downed players cannot.

### Traffic and theft
- Traffic drives fixed right-hand loops (St. Cloud ring road, both bridges, Hwy 23, Benton Drive), stops for people, officers and cars ahead, and is only simulated while players are connected. `interact` takes it when it moves at <= 6 m/s. Stuck or abandoned cars are recycled out of sight (45 s abandoned, 60 m clear).
- Server flags: `--traffic 0..8`, `--parked 0..6`.
- Static scenery cars in the town stay decorative online.

### Law (replaces the 0..3 rules above)
- Crimes: melee/cork +1 (up to 3 stars), hit-and-run/crash +2 (up to 4), officer +3 (up to 6), taking a parked car +1 (up to 2), carjacking traffic +2 (up to 3). The fleet cars 1..8 are free. Above 3 stars, one star at a time, 6 s apart.
- Decay: 25 s per star at 3 and below, 12 s per star above.
- Patrols per wanted player by stars 1..6: roaming only, 2, 3, 3, 4, 4 (total officers still <= 8); faster run, shorter arrest and quicker reinforcement as stars rise.
- 4+ stars: officers fire corks (6 damage, 14 m, every 2 s, misses a target moving >= 6 m/s, never downs). The third hit within 8 s is an arrest.
- Arrest and fine are unchanged.

### Walk-in buildings
- `server/map.json` was deliberately re-exported with `story_interiors` on (446 -> 1360 footprints; `map.gd` now sets it). Re-export after any world change. Deploy server and client together for matching walls; an old client only sees others walk into a facade.

## Story physics (crashes, windshield, bail-out, knock-downs)
All decided by the server; clients send nothing new (`interact` while driving is the bail-out).
- Handling: every car uses the grip/slip model (`car_step`); `gt`/`muscle` keep their own numbers, the rest use `BASE_CAR`. Jump is the handbrake in any car.
- Walls and cars: an impact of 4 m/s or more dents the body. A wall above 9 m/s hurts the driver; 19 m/s or more nose first throws them through the windshield (up to 90 damage).
- `interact` above 6 m/s bails out (damage rises with speed) and the car coasts on. It can still run people over, credited to whoever left it.
- A car doing 10 m/s or more takes a person off their feet (1.6 s, then 2 s before it can happen again).
- While thrown or floored, input and actions are ignored.
- `welcome`: `crashes: true`, `wrecks: {car id: [[lx, lz, impact], ...]}` (last 4 hits per car).
- `state`: `cars[i].dmg` 1..100 and `players[i].tumble` 1, both left out when zero.
- Events: `crash {car, lx, lz, v}`, `tumble {id, kind: bail|eject|hit, x, y, z, vx, vy, vz, time}`.
- A damaged car is repaired after 90 s untouched with nobody within 40 m, or when a traffic/parked car is recycled, or on admin reset.
