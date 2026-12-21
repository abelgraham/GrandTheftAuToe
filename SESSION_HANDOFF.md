# Session handoff (written 2026-12-19)

Project: /home/ag/GrandTheftAuToe (Godot 4.8, GL Compatibility; story mode "Aaron & Oz" + Python WebSocket multiplayer server `server/serve.py`).
Full transcript of this session: /home/ag/.claude/projects/-home-ag/8137628f-4e9d-4140-b660-93a1ad4955e3.jsonl

## 1. Live state (what players see right now)
- Web: commit `4b7f113` on main, served by GitHub Pages at play.ergot.xyz (hard reload Ctrl+Shift+R after deploys; Zen caches).
- Server: release `81622ca11cc3a0c5` on ergot (deployed over ssh; profile DB backups in ~/.local/share/autoe/backups).
- Released this session: Rockville town + online shooting (lag-compensated), story gun rework, aspect-ratio expand, Zen browser shop-menu freeze fixes (verified by owner after hard reload).
- A commit on `main` auto-publishes the web build via `.githooks/post-commit` -> `tools/publish-web`. Be deliberate about committing.

## 2. Uncommitted polish in the working tree (NOT committed, NOT deployed; owner said nothing ships until they say go)
Done and visible:
- 4x MSAA (`project.godot`) and a smooth, toned-down retro PS2 filter (`scripts/gfx/retro_look.gd`, pause-menu toggle).
- Oz the pug rebuilt (`scripts/gfx/pug_mesh.gd`, `build_oz`): best result of the session.
- Cars: `car_kit.gd`, `vehicle_builder.gd` (`_nuance`: salt skirt, rust, scratches, plates, reverse lamps, rails, plow rams), brighter chrome in `texture_kit.gd`; Rockville parked cars skip interiors.
- World: `building_skins.gd` (grime walls, varied window glass), `street_decals.gd` (manholes, crosswalks, stains, tire tracks, puddles), `sky_dome.gd` (sky + tree-line), textured roads, baked textures with mipmaps enabled, camera near plane 0.25.
- Aaron's beard removed; weapons refined; character baked shading + painted faces (`character_contours.gd`, `character_builder.gd`).
- `tests/zfight_audit_test.gd` (451 offenders left, gate 500).
Built but OFF: skinned PS2-style humanoids (`ped_mesh.gd`, `ped_paint.gd`, `skeleton_driver.gd`, `ped_atlas.gd`). `CharacterBuilder.use_skinned = false` in `character_builder.gd`; the original rigid models are in use. Tweaks so far: head attach scale (0.44,0.52,0.5), torso attach (0.7,0.95,0.78), `SkeletonDriver.ARM_IN=17`, Aaron traits heavy/shoulder 0.75.

## 3. Known problems before anything ships
- Props pass adds +600-900 draw calls (budget +40): batch cornices, awning teeth, vents, tree tiers into MultiMeshes.
- 451 z-fight offenders left: curb/road-paint strips vs walls, bridge deck vs rails, car body panels, rooftop boxes; car dirt skirt is 0.4 cm off the body (z-fight risk) and shows as a dark translucent plane; front plate text sits below the plate; chrome is overbright.
- Wall/roof skins never verified in a screenshot; shopfront glass still bright cream in some shots; crosswalk decals speckled; decals only cover the St. Cloud grid (not Rockville/east town).
- Thin meshes under 2 cm not thickened; `_textured_for()` colour-match hack still in `world_builder.gd`.
- Unused rejected asset packs in `assets/third_party/` (~3.7 MB) plus `tests/asset_trial_shots_test.gd`: delete before any commit.
- `PedPaint` atlas costs ~21 ms desktop (generate lazily on web).

## 4. Skinned humanoid retry checklist
Floating ring near the hand (old accessory), garbled MN pendant, stiff walk, held-weapon grip height (old pivot tree is ~15% taller), small faces, hat/glasses fit only checked on Aaron, 1280 tris (target <=1100), crotch seam, boxy torso, fingers are one slab; run combat, shooting_story, police_return_fire, ambient_crowd, hud_layout, avatar_menu with `use_skinned=true`, then check a web export.

## 5. Goals for the next session
1. Decide: ship the polish batch or keep iterating (owner decides). Never commit without their go.
2. Fix the section 3 items, then full serial regression: server suite, online scripts one at a time, all Godot suites, secrets scan, web export check, then commit (auto-publishes), package + deploy the server only if it changed, verify revision and live load.
3. Retry skinned humanoids per section 4 (owner wants PS2-GTA level, "looks like Roblox" is the complaint); characters remain the weakest area. CC0 packs were judged not better than procedural.
4. On hold (owner said wait): car physics (story first, then server), Minnesotan/Fargo voices for Oz only (blocked on ElevenLabs key permissions; key leaked into transcript once: owner should rotate it; read it only as a plain value from /home/ag/GTATOENV, never `source` it), `PROJECT_STATUS.md` update.
5. Known test issues: `combat_test` "police are dispatched after the report" fails once; `town_drive_test` chase check fails (pre-existing, load-sensitive); `weapons_cars_visual_test` hangs; driving/jitter/town_drive tests must run alone.

## 6. Working rules
- Never print secrets or `server.env`; never relax TLS/origin checks; stop only processes you started, by PID; never discard others' uncommitted work (use targeted edits).
- Godot: `G=/home/ag/.var/app/io.github.MakovWait.Godots/data/godot/app_userdata/Godots/versions/Godot_v4_8-stable_linux_x86_64/Godot_v4.8-stable_linux.x86_64`; headless `XDG_DATA_HOME=$(mktemp -d) "$G" --headless --path . -s tests/X.gd`; run `--import` after adding assets/class_name scripts; screenshots via `~/.local/bin/gta-virtual-test -s tests/X.gd -- OUTDIR`.
- Server deploy recipe: `server/package` -> scp to ag@ergot.xyz -> back up profile DB -> `bash ./install` -> check `systemctl --user is-active autoe.service` -> guest probe over wss://ergot.xyz/game with origin https://play.ergot.xyz.
- Commit trailer: `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
- Cost note: Pro plan, usage credits off; the subagent fleet drains plan limits fast, so use workers sparingly.
- Design details and test log: `GAME_DESIGN.md` (sections 7-9).
