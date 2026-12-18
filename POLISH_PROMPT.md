# Polish Pass Prompt (Grand Theft AuToe)

Use this as the standing brief for a timed polish session. Read `GAME_DESIGN.md`, `PROJECT_STATUS.md`, `MODEL_COMPARISON_NOTES.md` first.

## Mission
Make what already exists feel finished. Do not add big new systems; sharpen feel, feedback, visuals, and reliability, in both story mode and online free roam. Work in priority order and stop on the clock.

## Order of work
1. **Never break the build.** Before and after each change run the relevant tests serially (some are load sensitive: rerun in isolation before blaming load). A red test blocks the next change.
2. **Shooting feel** (both modes): camera-accurate aim, tracer/flash/impact, hit markers, recoil, aim assist, lag-compensated online hits, manual reload. Spec in `GAME_DESIGN.md` section 3.
3. **Car feel**: grip/slip, handbrake, body roll/pitch, collision response. Spec in section 4. Story first; online only with matching server model.
4. **Rockville props and vehicles**: replace block props with the shared prop kit; real cars everywhere. See `MODEL_COMPARISON_NOTES.md`.
5. **UI/UX**: HUD clarity at any aspect ratio, readable prompts, consistent hit/arrest/toast feedback.
6. **Performance**: web frame time, draw calls, no per-shot lights, no allocation spikes in `_process`.

## Rules
- Tests first for server behaviour; add a test for every fixed bug. Keep server and client protocol changes additive.
- Never print or commit secrets; never relax TLS/origin checks; no paid audio generation.
- Commit small, verified steps with the Co-Authored-By trailer. A commit on `main` publishes the web build; only commit when the suites are green.
- Deploy the server only after its tests pass, with a profile backup first; verify with a guest probe and the live revision.
- Stop only processes you started. Temp files go in the job tmp dir.

## Done means
Real test results recorded in `PROJECT_STATUS.md`, remaining gaps listed honestly, design doc updated.
