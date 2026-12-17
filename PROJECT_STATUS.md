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

## Still queued (not started)
- Live minimap (player-centred) and 3D marker diagnosis/fix on foot and in cars.
- Gun shop with purchases (guns are currently only granted in code/tests), enterable buildings and interiors.

## Not verified
Interactive playtest, collision/punch feel, wheel mouse feel, full "Past Due" run-through, driving feel, police AI tuning, audio mix.

## Next
1. Playtest and tune camera/car/Oz.
2. Extend mission test to drive/walk real routes and test the repeatable job.
3. (done) Pedestrian-vehicle collisions and combat; next: more jobs and districts.
4. Real art/audio pass; export presets.
