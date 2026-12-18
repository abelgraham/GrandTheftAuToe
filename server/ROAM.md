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
