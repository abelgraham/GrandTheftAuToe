# St. Cloud: Aaron & Oz

[Play Grand Theft AuToe in your browser](https://play.ergot.xyz/)

Satirical single-player 3D crime-comedy sandbox prototype (fictional characters; no real-person claims). Built for **Godot 4.8.stable.official.6b1d9928d**, Compatibility renderer, typed GDScript.

## Run
```
godot --path . 
```
Or open `project.godot` in the editor and press F5. Main scene: `res://scenes/main_menu.tscn`.

Export: Project > Export with the standard Godot 4.8 templates (none configured here).

## Test
```
godot --headless --path . -s tests/smoke_test.gd
```
Also `-s tests/mission_test.gd` walks the whole "Past Due" mission (Oz distraction, envelope, robbery heat, arrest rollback to checkpoint, delivering $300) using the real systems, with the player teleported between steps.

Smoke test checks spawn, mission start, witness rules, heat, economy, save/load (incl. corrupt save), car enter/exit.

## Controls

Inside a car, **T** toggles Rockin’ 101 (WHMH-FM). Use **,** and **.** to tune back to 101.7 MHz and **−** and **=** to adjust volume. The live stream requires internet access. Desktop builds use FFmpeg on the game’s PATH. Web builds use browser AAC playback where supported. Leaving the car disconnects the stream. Power, frequency and volume are remembered for the next ride.
WASD move, Shift sprint, Space jump, mouse look, E interact (hold for loot), Q call Oz, Z Oz stay/follow, F Oz distract, R reset car, J ask Johnny for a job (after the first mission), Esc/P pause.

## What's in it
- Third-person Aaron, chase camera, snow.
- Arcade driving (kinematic controller, not VehicleBody3D — chosen for reliability/tunability), traffic, enterable parked cars.
- Oz the pug: follow, stay, distract, rides in cars, nav-stuck recovery.
- Witness-based wanted system: crimes only count if a civilian/cop sees them; reports take time; hide to clear; pursuit escalates.
- Economy: cash, Johnny's chair fund ($1500 goal), arrest penalty (25%, min $20, never touches the fund).
- Missions: "Past Due" (checkpointed, arrest rolls back to checkpoint) and a repeatable steal-and-fence job.
- HUD with minimap/objective marker, pause menu, JSON save (`user://save.json`, atomic, corrupt files quarantined).

## Models & rigging
`scripts/gfx/character_builder.gd` builds jointed procedural rigs: humans (torso/head, shoulder+elbow, hip+knee) and the pug (body, head, ears, 4 legs with knees, curled tail, bandana tail, swinging bone tag). `animate()` drives idle breathing, walk, run lean and a jump pose. `python`-free preview: `godot --path . -s tests/render_models.gd` writes `/tmp/models_*.png` (needs a display).

## Assets / licenses
Aaron and Johnny use 13 and 9 pre-rendered ElevenLabs clips respectively in `assets/audio/voices/`. See the [offline voice workflow](tools/VOICE_WORKFLOW.md). The original Piper recordings remain as fallbacks.

Meshes, textures and engine loops are generated in code. The 24 offline dialogue clips in `audio/dialogue` were synthesized with Piper using [Bryce](https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_US/bryce/medium) for Aaron and [Joe](https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_US/joe/medium) for Johnny and a pitch-shifted Oz. No voice models are required at runtime. The cover image is a reference only and is not loaded by default (optional `res://assets/cover.jpg` backdrop for the title).

## Combat and the weapon wheel
- **Left mouse / X** attack. **Hold Tab** opens the wheel; move the mouse (or press 1-4) and release to equip. **Esc or right mouse** cancels. Fists are always selectable; guns show "not owned" until acquired.
- Cars at speed knock pedestrians down; punches and shots stagger or daze them (no gore). They get up and flee.
- Witnessed hits are reported once per incident, raise your wanted level and bring police; arrest fines apply as usual.
- Test: `tests/combat_test.gd`.

## Radio: WHMH-FM "Rockin' 101" (101.7 MHz)
Live audio from `https://ice5.securenetsystems.net/WHMH` (AAC+, 32 kbps). Godot cannot decode AAC, so the game
spawns `ffmpeg` (must be on PATH) and streams raw PCM from a worker thread into an `AudioStreamGenerator` on a "Radio" bus.
- Keys: **T** on/off, **, .** tune, **- =** volume (also in the pause menu). Settings persist in `user://radio.cfg`.
- Only 101.7 plays the stream; other frequencies play generated static. Stalls/drops reconnect with 1-30 s back-off; gameplay is never blocked.
- The generated score is muted while the radio is live. Off/quit kills ffmpeg.
- Auto-connects outside headless mode; set `ROCKIN101_RADIO=off` to disable. Tests: `tests/radio_test.gd` (needs network, run without `--fixed-fps`).
- Limits: needs network + ffmpeg; low-fidelity stream; real-speaker audibility not verified by ear.

## Known limitations
- Validated only with headless runs and the smoke test; **no interactive playtest was done** — feel, camera, handling and balance are untested.
- Cars pass through pedestrians (no ped collision/injury).
- Navmesh bake and AI paths are only lightly exercised; expect stuck cases.
- The mission test teleports the player and calls interactions directly; real walking/driving routes are untested.
- Unvoiced dialogue uses a subtitle cue.

## Web builds

The `main` branch contains the Godot 4.8 project. The [web branch](https://github.com/abelgraham/GrandTheftAuToe/tree/web) contains a ready-to-serve single-threaded browser build. Serve its files over HTTP or HTTPS and open `index.html`. The file `revision.txt` identifies the source commit.

On the publishing checkout, `git config core.hooksPath .githooks` enables automatic release builds and atomic pushes to main, web and gh-pages after each commit to main. This requires Bash, Git, flock, Python 3, Godot 4.8 and its single-threaded Web release template. Set `GODOT_BIN` if Godot is outside PATH. Run `tools/publish-web` to retry a failed release. Local output is in `build/web` and `build/GrandTheftAuToe-web.zip`.
