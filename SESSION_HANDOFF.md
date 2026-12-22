# Session handoff

Start with `GAME_DESIGN.md` section 0 (live state and open problems), then `README.md` (run, test, ship).

Rules that matter: never print secrets or `server.env`; the ElevenLabs key is a bare value in /home/ag/GTATOENV
(read it, never `source` it; it leaked into a transcript once, so rotate it); stop only processes you started, by
PID; do not discard uncommitted work; a commit on `main` publishes the site; deploy the server only after its suite
passes, backing up the profile database first.
