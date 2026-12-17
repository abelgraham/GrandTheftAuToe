#!/usr/bin/env bash
# Local two-client bridge walk: throwaway 127.0.0.1 server + data dir, two headless Godot clients.
# Walker sprints over both bridges and Benton Drive; Watcher must see the same final position, never see
# anyone in the river, and see the Walker disappear on disconnect. Never touches a deployed server.
set -u
G=${GODOT:-/home/ag/.var/app/io.github.MakovWait.Godots/data/godot/app_userdata/Godots/versions/Godot_v4_8-stable_linux_x86_64/Godot_v4.8-stable_linux.x86_64}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
HOME="$TMP/home" ERGOT_LOGIN_SOCKET="bridge-test-$$" python3 -B "$ROOT/server/serve.py" --bind 127.0.0.1 --port "$PORT" --data "$TMP/data" >"$TMP/server.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; rm -rf "$TMP"' EXIT
sleep 1.5
run() { XDG_DATA_HOME="$TMP/x$1" "$G" --headless --path "$ROOT" -s tests/online_bridge_client.gd -- "ws://127.0.0.1:$PORT/" "$1"; }
run Watcher >"$TMP/w.log" 2>&1 & W=$!
sleep 4
run Walker >"$TMP/a.log" 2>&1 & A=$!
wait $A; ra=$?; wait $W; rw=$?
grep -h "^RESULT" "$TMP/a.log" "$TMP/w.log"
python3 - "$TMP/a.log" "$TMP/w.log" <<'P'
import re,sys
v=[re.search(r"RESULT \w+ x=(\S+) z=(\S+)",open(f).read()) for f in sys.argv[1:]]
ok=all(v) and abs(float(v[0][1])-float(v[1][1]))<.5 and abs(float(v[0][2])-float(v[1][2]))<.5
print("positions agree:", ok); sys.exit(0 if ok else 1)
P
rp=$?
grep -c Traceback "$TMP/server.log" | sed 's/^/server tracebacks: /'
exit $((ra+rw+rp))
