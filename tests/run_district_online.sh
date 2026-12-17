#!/usr/bin/env bash
# Local-only multiplayer interaction test. Start the same private server as the bridge test.
set -eu
G=${GODOT:-$HOME/.var/app/io.github.MakovWait.Godots/data/godot/app_userdata/Godots/versions/Godot_v4_8-stable_linux_x86_64/Godot_v4.8-stable_linux.x86_64}
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
ERGOT_LOGIN_SOCKET="cork-test-$$" python3 -B server/serve.py --bind 127.0.0.1 --port "$PORT" --data "$TMP/data" > "$TMP/server.log" 2>&1 &
SERVER=$!
trap 'kill "$SERVER" 2>/dev/null || true; wait "$SERVER" 2>/dev/null || true; rm -rf "$TMP"' EXIT
sleep 1
run_guest() {
 XDG_DATA_HOME="$TMP/$1" ROCKIN101_RADIO=off timeout 55 "$G" --headless --path . -s tests/online_district_client.gd -- "ws://127.0.0.1:$PORT/" "$1"
}
run_guest Watcher > "$TMP/watch.log" 2>&1 & W=$!
sleep 2
run_guest Walker > "$TMP/shoot.log" 2>&1 & A=$!
rc=0
wait "$A" || rc=1
wait "$W" || rc=1
grep -h '^RESULT ' "$TMP"/*.log || rc=1
if grep -hE 'SCRIPT ERROR|Traceback|^ERROR:' "$TMP"/*.log; then rc=1; fi
if ((rc)); then tail -n 16 "$TMP"/*.log; fi
exit "$rc"

