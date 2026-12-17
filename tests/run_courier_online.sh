#!/usr/bin/env bash
# Local-only courier route test. Start the same private server as the bridge test.
set -eu
G=${GODOT:-$HOME/.var/app/io.github.MakovWait.Godots/data/godot/app_userdata/Godots/versions/Godot_v4_8-stable_linux_x86_64/Godot_v4.8-stable_linux.x86_64}
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
ERGOT_LOGIN_SOCKET="cork-test-$$" python3 -B server/serve.py --bind 127.0.0.1 --port "$PORT" --data "$TMP/data" > "$TMP/server.log" 2>&1 &
SERVER=$!
trap 'kill "$SERVER" 2>/dev/null || true; wait "$SERVER" 2>/dev/null || true; rm -rf "$TMP"' EXIT
sleep 1
XDG_DATA_HOME="$TMP/runner" ROCKIN101_RADIO=off timeout 170 "$G" --headless --path . -s tests/online_courier_client.gd -- "ws://127.0.0.1:$PORT/"

