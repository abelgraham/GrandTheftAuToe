#!/usr/bin/env bash
# Local two-client avatar sync check: throwaway server + data dir, two headless Godot clients.
set -u
G=${GODOT:-/home/ag/.var/app/io.github.MakovWait.Godots/data/godot/app_userdata/Godots/versions/Godot_v4_8-stable_linux_x86_64/Godot_v4.8-stable_linux.x86_64}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
HOME="$TMP/home" ERGOT_LOGIN_SOCKET="avatar-test-$$" python3 -B "$ROOT/server/serve.py" --port "$PORT" --data "$TMP/data" >"$TMP/server.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; rm -rf "$TMP"' EXIT
sleep 1.5
LA='{"build":0,"skin":0,"hair":1,"hairc":4,"beard":0,"hat":0,"glasses":1,"shirt":0,"pants":1}'
LB='{"build":2,"skin":4,"hair":5,"hairc":0,"beard":2,"hat":3,"glasses":3,"shirt":7,"pants":4}'
run() { XDG_DATA_HOME="$TMP/x$1" "$G" --headless --path "$ROOT" -s tests/avatar_online_client.gd -- "ws://127.0.0.1:$PORT/" "$1" "$2" "$3"; }
run AvatarOneA "$LA" "$LB" >"$TMP/a.log" 2>&1 & A=$!
run AvatarTwoB "$LB" "$LA" >"$TMP/b.log" 2>&1 & B=$!
wait $A; ra=$?; wait $B; rb=$?
grep -h "own_shown" "$TMP/a.log" "$TMP/b.log"
grep -c Traceback "$TMP/server.log" | sed 's/^/server tracebacks: /'
exit $((ra+rb))
