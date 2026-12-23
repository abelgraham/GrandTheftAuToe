# St. Cloud: Aaron & Oz

**[play.ergot.xyz](https://play.ergot.xyz/)**: play in the browser, or download for Windows or Linux.

A satirical, fictional 3D crime-comedy sandbox set in a snowy Minnesota, built with **Godot 4.8** (Compatibility
renderer, typed GDScript). Story mode plus online free roam on a server-authoritative Python WebSocket server.

## What's in it
- **Aaron's house and the Steel Toe Morning Show**: the main goal is $200 in tips; Johnny cohosts from his wheelchair.
- **Seamless town**: St. Cloud, Sauk Rapids and Rockville; walk into buildings, order food at the counter.
- **Characters**: skinned, clothed bodies with motion clips and ragdolls; pedestrians you can talk to or shove.
- **Driving**: every car is drivable, drifting, supercars, crash damage, breakable roadside props.
- **Law**: six wanted stars with roadblocks, vans and a helicopter.
- **Extras**: bank job, side errands, Stoney's jukebox, Oz.

## Controls
WASD move, Shift sprint, Space jump (handbrake in a car), mouse look, E use / enter / order, F on foot Oz distract,
Q call Oz, Z Oz stay, Tab weapon wheel, J Johnny's errands, R reset car, Esc pause.
In a car: T radio, `,` `.` tune, `-` `=` volume. Online: L player list, F shove, G wave, Enter chat.
If the browser lets go of the mouse, just click or press a key.

## Run and test
```
godot --path .
godot --headless --path . -s tests/smoke_test.gd        # one suite at a time
(cd server && python3 -B -m unittest discover)          # server suite
```
Driving, jitter and town-drive tests are load sensitive: run them alone.

## Ship
- Every push to `main` runs `tools/publish-web` on GitHub Actions (`.github/workflows/build.yml`): homepage `/`, web game `/play/`, `/downloads/` (Windows and Linux zips).
- Server: `server/package`, copy to the host, run `install` (keeps releases under `~/.local/share/autoe/`).
- Voices: see `tools/VOICE_WORKFLOW.md`. Character meshes: `tools/blender/`.

## Docs and credits
Design and status: `GAME_DESIGN.md`. Asset sources and licences: `SOURCE.md` files under `assets/`
(Quaternius characters and animations, CC0; dog barks, CC0).
