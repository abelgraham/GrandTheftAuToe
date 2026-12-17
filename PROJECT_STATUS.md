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

## Still queued (not started)
- Live minimap (player-centred) and 3D marker diagnosis/fix on foot and in cars.
- Gun shop with purchases (guns are currently only granted in code/tests), enterable buildings and interiors.
- Loot validation: `ice_auger` (-12,0,24) and `bingo_urn` (46,0,-34) sit inside buildings; relocate and add regression checks.

## Not verified
Interactive playtest, collision/punch feel, wheel mouse feel, full "Past Due" run-through, driving feel, police AI tuning, audio mix.

## Next
1. Playtest and tune camera/car/Oz.
2. Extend mission test to drive/walk real routes and test the repeatable job.
3. (done) Pedestrian-vehicle collisions and combat; next: more jobs and districts.
4. Real art/audio pass; export presets.
