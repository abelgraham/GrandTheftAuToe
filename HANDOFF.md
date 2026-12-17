# Grand Theft AuToe — Claude handoff
Updated 2026-12-16 · /home/ag/GrandTheftAuToe · Godot 4.8 stable · GL Compatibility

See [Development history](#development-history-and-source-guide) for the original briefs, Git timeline and private session index.

## Start here

The user reports multiplayer already works and asked Claude to raise the tick rate. Check with the active Claude session before editing. The previous session reported 30 Hz client input and about 30.1 state messages/sec on ergot with TICK=30. The service template defaults to 20. Verify the running rate before changing anything. Avoid a redundant restart.

1. Run `git status --short --branch`, `git diff --stat` and `git diff --cached`. Review `scripts/online/` and `tests/online_client.gd` together. Preserve concurrent and untracked work. Check any new AGENTS.md or CLAUDE.md.
2. Fix the local test harness first. The lobby removed the address field, but `tests/online_client.gd` still writes `lobby._endpoint.text`. If unchanged, set `lobby.DEFAULT_ENDPOINT = args[0]` in the test before connecting. Keep the production lobby locked to trusted endpoints.
3. Rerun two isolated guest clients against a local server. Check both clients see names and smooth movement, exchange chat, contend for one car, disconnect without stale avatars and reconnect. Verify duplicate names, full capacity and spam limits. Record measured state rate, CPU and RSS at the actual configured tick rate.
4. Verify offline Story Mode with no server. Then test browser and native guest joins and registered login, including replay rejection and profile persistence. Report actual passes, failures and untested paths before release.

Claude owns implementation and any small, bounded parallel tasks. Assign distinct files and avoid nested delegation. Codex coordinates review, integration and verification. Keep updates brief and avoid duplicate runs.

## Development history and source guide

Start with the timeline below. Read the linked material for the area you are changing. The latest user direction takes precedence over historical plans. Treat earlier session instructions as records of past decisions.

### Before Git and the first playable build

- [Original game brief](CLAUDE_ST_CLOUD_GAME_PROMPT.md) defines the satire, visual identity, constraints and opening mission “Past Due.” Fictional former radio host Aaron and his dog Oz take odd jobs in St. Cloud to cover Johnny’s wheelchair payments. Preserve the original cover and the relationship between these characters.
- [Project status](PROJECT_STATUS.md) records prototype development, completed Step 3 work, pending requests and verification gaps. The initial Git import already contains a developed game. Use the session index below for earlier decisions.
- Early feedback covered building quality, awnings obscuring signs, smoother controls and animation, crosshair, vehicle speed and sound, left-side driver seats, right-side traffic, heads clipping through roofs, Oz’s motion and 16:9 UI clipping. The radio request evolved into live in-car-only WHMH-FM Rockin’ 101 at 101.7 MHz via https://ice5.securenetsystems.net/WHMH. Playback failures were reported more than once. Verify audible output on each target.
- Step 3 covered pedestrian collisions, combat, fist selection, a weapon wheel and consequences. Check the current diff and tests before declaring these complete. The minimap, markers, shop, interiors and loot checks are a separate backlog.
- [Fleet and multiplayer master prompt](ERGOT_GAME_FLEET_MASTER_PROMPT.md) records the later expansion, identity model, deployment and acceptance criteria. Later instructions reserve delegation for Claude and exclude escort work and naming from this milestone.

### Complete Git snapshot at handoff

All 16 commits reachable from local refs on 2026-12-16 follow in chronological order, including generated web releases. Use `git show --stat <hash>` to inspect one entry. Refresh with `git log --all --reverse --date-order --oneline --decorate` and inspect `git status --short` for work outside history.

- [3fb247c](https://github.com/abelgraham/GrandTheftAuToe/commit/3fb247cd86cd3c142bdc32eb9a74e0c10bef3d66) Initialize Grand Theft AuToe and automate Godot Web releases
- [495f049](https://github.com/abelgraham/GrandTheftAuToe/commit/495f04916c0cba9bd01fb36080a497d77c462617) Web build for 3fb247cd86cd3c142bdc32eb9a74e0c10bef3d66
- [829f147](https://github.com/abelgraham/GrandTheftAuToe/commit/829f147c5a10f2abb0291499ec97132698c0e06d) Give Oz a speaking role with eight voiced reactions and speech-driven mouth movement
- [811b2fd](https://github.com/abelgraham/GrandTheftAuToe/commit/811b2fdd63c6c3319d9098c0da5552e94f77308c) Web build for 829f147c5a10f2abb0291499ec97132698c0e06d
- [4e64a95](https://github.com/abelgraham/GrandTheftAuToe/commit/4e64a9525389fd142116d24b4cef510b25210ffb) Publish each Web release to GitHub Pages
- [92ec739](https://github.com/abelgraham/GrandTheftAuToe/commit/92ec7398015e3a090029f8200271ce7cf07578cf) Web build for 4e64a9525389fd142116d24b4cef510b25210ffb
- [5ca1a2f](https://github.com/abelgraham/GrandTheftAuToe/commit/5ca1a2fa9b1dd62208af4b0a1dee89c43615de1d) Ship Aaron’s offline ElevenLabs dialogue and gated, cached voice workflow
- [c6cd18b](https://github.com/abelgraham/GrandTheftAuToe/commit/c6cd18bcaf4249359707cc7260bbc49142320bd4) Web build for 5ca1a2fa9b1dd62208af4b0a1dee89c43615de1d
- [46abee0](https://github.com/abelgraham/GrandTheftAuToe/commit/46abee0ab8c58b52b2f52f8b5f5788228509e04f) Add Johnny’s nine offline voice lines and share the dialogue pipeline
- [817d4d7](https://github.com/abelgraham/GrandTheftAuToe/commit/817d4d7b0cbf430a2ca8a51f004dccddaa711e45) Web build for 46abee0ab8c58b52b2f52f8b5f5788228509e04f
- [5f4c393](https://github.com/abelgraham/GrandTheftAuToe/commit/5f4c39303d913a8411a9f4fd072403e558b18f0a) Add separate free roam, authoritative WebSocket server and Unix account login
- [2687ed4](https://github.com/abelgraham/GrandTheftAuToe/commit/2687ed46fa25c29ce539b23bc1d90eaebaabafa1) Give Oz eight cached ElevenLabs lines with normalized speech and animated mouth
- [16e3e94](https://github.com/abelgraham/GrandTheftAuToe/commit/16e3e94847048bb9f0a3509a34a5fb764034e5e9) Web build for 2687ed46fa25c29ce539b23bc1d90eaebaabafa1
- [5da148b](https://github.com/abelgraham/GrandTheftAuToe/commit/5da148b679aa57dfd346089c0bdef1ead8157fdc) Web build: multiplayer, car radio, 30 Hz input
- [6409f48](https://github.com/abelgraham/GrandTheftAuToe/commit/6409f48efb549812cd9fcfd0ab8f5d5f17b071eb) Route browser multiplayer through ergot.xyz/game (source tree accbd8dd9c04b6aee8d0a7fb1be99b633e7dc2c3)
- [1f7ff9c](https://github.com/abelgraham/GrandTheftAuToe/commit/1f7ff9c1303a668d71d6eee11a9799ec02166f21) Allow play.ergot.xyz multiplayer and include the Pages domain in web deployments

### Changes spanning multiple releases

- [Voice workflow](tools/VOICE_WORKFLOW.md) covers the transition from Oz’s first speaking role to cached character audio. Aaron established the paid generation workflow, Johnny shared it, and Oz gained normalized speech and mouth animation. Keep dialogue IDs, subtitles, character mappings and offline audio together.
- [README](README.md) covers running the game. Compare it with the current source, deployment notes below and [previous local handoff](~/.local/state/GrandTheftAuToe/HANDOFF-1797469339762683872.md). The previous handoff predates the latest endpoint and publishing changes.
- For pre-Git work, troubleshooting and user decisions, consult the private local index at **~/.local/state/GrandTheftAuToe/session-index.md**. It lists matching Claude, Copilot and Codex records and available checkpoint directories. Search narrowly by feature. Never paste raw transcripts or secrets into a repo, issue, prompt or log. Records missing from this machine or lacking the project name may be absent.
- At the end of each iteration record the request, changed files, tests actually run, source and deployed revisions, and unresolved issues. Preserve earlier entries so the next session can follow decisions across releases.

## Protect the working tree and release

Local snapshot only. Main tracked origin/main at `1f7ff9c`. Cached origin/gh-pages at `6409f48` recorded source `accbd8dd9c04b6aee8d0a7fb1be99b633e7dc2c3` in revision.txt. Cached origin/web at `16e3e94` used `2687ed4`. Check current refs and live revision.txt before inferring what players have.

Uncommitted work includes README, PROJECT_STATUS, player and vehicle scripts, online lobby/session/roam/HUD and the story HUD. Check untracked server download and proxy scripts, JOIN.txt, combat_test.gd and UID files. Avoid blanket staging, resets and cleanup.

**A commit on main can publish immediately.** Inspect `.githooks/post-commit` and `tools/publish-web`. The hook builds a clean archive of committed main and pushes main, web and gh-pages atomically. Uncommitted endpoint changes will be omitted. Reconcile the browser route and Pages domain before committing a finished iteration. Verify deployed revision and a real browser join afterward. Use a reviewed revert for Git rollback. Keep this handoff local.

## Game and network boundaries

- Preserve the original `assets/cover.jpg` and aspect ratio on responsive loading and joining screens. See `scripts/online/loading.gd` and `ui_theme.gd`. Keep Story Mode fully offline with separate saves, money, progression and inventory. Multiplayer uses the existing world for free roam. Leave escort work and naming out of scope.
- `scripts/online/session.gd` handles connections and credential destination checks. `roam.gd` uses prediction and 0.09 s interpolation. Check seated avatars and labels. `ui_hud.gd` handles nearby/global chat, 160-character messages, mute, Tab roster and Esc pause.
- Web uses `wss://ergot.xyz/game`. The proposed route in `server/install-game-proxy` forwards to `https://127.0.0.1:9443/`. Verify live routing separately. Linux uses `wss://ergot.xyz:9443/` with a trusted SSH tunnel option at `wss://127.0.0.1:9443/` and public cert `assets/ergot.crt`. Never relax TLS or origin checks. Keep tokens off plaintext guest sockets, URLs and logs.
- `server/serve.py` uses Python asyncio and websockets 15+. Keep movement, vehicle ownership and consequential actions authoritative. Rebuild `server/map.json` via `server/map.gd` after geometry changes.
- `server/game-login` runs through SSH. `server/identity.py` gets Unix identity from Linux SO_PEERCRED and issues a single-use 90-second credential. Never request passwords or private keys. Reject spoofing and duplicate identities. Keep validated guests visibly marked and session-only. Registered profiles use private SQLite storage.

## Reproduce checks from the repository root

```bash
G=/home/ag/.var/app/io.github.MakovWait.Godots/data/godot/app_userdata/Godots/versions/Godot_v4_8-stable_linux_x86_64/Godot_v4.8-stable_linux.x86_64
"$G" --version
(cd server && python3 -B -m unittest test_identity test_online)
XDG_DATA_HOME="$(mktemp -d)" "$G" --headless --path . -s tests/story_offline.gd
XDG_DATA_HOME="$(mktemp -d)" "$G" --headless --path . -s tests/smoke_test.gd
python3 -B server/load_test.py
```

Use a fresh XDG_DATA_HOME for each client and test. Some tests delete user://save.json. Run visual tests only on the virtual monitor via `~/.local/bin/gta-virtual-test -s tests/hud_layout_test.gd`. Use real time for driving, mission, radio, cabin, combat and voice tests. Check exit codes and output for SCRIPT ERROR or FAIL. Refresh the Godot import cache if new classes fail to resolve.

Prior results predate the lobby edits. Twelve Python tests passed, two Godot guests moved, chatted and disconnected, and registered login worked over an SSH tunnel. Local 20 Hz load at 4/8/16 players used 34.1/35.4/37.7 MiB RSS and 2.9/4.7/9.0% of one core. These figures do not establish current production performance.

## Ergot operations

Use `ssh -F /dev/null -o BatchMode=yes -o StrictHostKeyChecking=yes ag@ergot.xyz`. Verify `id -un` returns `ag`. Check `systemctl --user status autoe.service autoe-downloads.service`. Shared host has 8 GB total. Keep 16 slots initially, aim below 1.5 GiB steady and retain a 2 GiB ceiling where supported. Leave privileged proxy, firewall, home permissions and unrelated services alone.

- Private root is `~/.local/share/autoe` with `current` pointing into `releases/`. Keep `server.env` mode 0600 and never print it. Back up `profiles/profiles.sqlite3` with SQLite's backup command into private storage before upgrades.
- Review `server/package` and `server/install` before deployment. For authorized service changes use `systemctl --user stop autoe.service` and `systemctl --user start autoe.service`. For rollback restore the prior current symlink and restart after checking database compatibility.
- Earlier bindings were TLS 9443, loopback guest WS 9444 and loopback downloads 9445. Verify before relying on them. Direct /public/ag previously returned 403. Review `server/publish-client` and use a verified READY release as SRC. Publish only client ZIPs, VERSION, game-login, JOIN.txt and SHA256SUMS under `~/public/GrandTheftAuToe`. Verify checksums and actual downloads. Keep databases, logs, secrets and server runtime private.

## Remaining gameplay checks

Preserve left-hand driving position, right-side traffic, seated head clearance, Oz's smooth motion and car-only WHMH 101.7 audio. Check minimap and 3D markers on foot and driving, sign visibility, 16:9 HUD, pedestrian collisions, wanted consequences, shop UI and building entry. Validate loot against building geometry, especially ice_auger at (-12, 0, 24) and bingo_urn at (46, 0, -34).

See `tools/VOICE_WORKFLOW.md`. Cached Aaron, Johnny and Oz audio should play offline. Oz uses PCM for mouth motion. Keep existing mappings and synchronized subtitles. Estimate credits before batches. Avoid paid regeneration unless requested. Never commit credentials or raw voice samples.
