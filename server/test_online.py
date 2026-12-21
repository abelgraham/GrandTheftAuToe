"""Real loopback WebSocket sessions. Run with python3 server/test_online.py.

Creates an ephemeral server, TLS keypair, abstract socket and private data directory.
Never targets a public service or reads a player's saved game or credentials.
"""
import asyncio
import inspect
import json
import os
from pathlib import Path
import pwd
import secrets
import socket
import ssl
import subprocess
import sys
import tempfile
import unittest

from websockets.asyncio.client import connect
from websockets.exceptions import ConnectionClosed

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))


class TestServer:
    """Separate process so tests cover the actual CLI and connection lifecycle."""
    __test__ = False

    def __init__(self, limit=16, tls=True, extra=()):
        self.extra = list(extra)
        self.limit = limit
        self.tls = tls
        self.process = None
        self.codes = []

    async def __aenter__(self):
        self.work = tempfile.TemporaryDirectory(prefix="autoe-playtest-")
        self.root = Path(self.work.name)
        self.data = self.root / "private"
        self.log = self.root / "server.log"
        self.env = {"PATH": os.environ["PATH"], "HOME": str(self.root),
                    "PYTHONDONTWRITEBYTECODE": "1", "PYTHONUNBUFFERED": "1",
                    "ERGOT_LOGIN_SOCKET": "autoe-test-" + secrets.token_hex(16)}
        self.options = dict(open_timeout=3, close_timeout=1, max_size=1024 * 1024)
        if "proxy" in inspect.signature(connect).parameters:
            self.options["proxy"] = None
        self.tls_args = []
        if self.tls:
            key, cert = self.root / "key.pem", self.root / "cert.pem"
            subprocess.run(
                ["openssl", "req", "-x509", "-newkey", "ec",
                 "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes",
                 "-keyout", key, "-out", cert, "-days", "1",
                 "-subj", "/CN=localhost", "-addext", "subjectAltName=IP:127.0.0.1"],
                check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            self.options["ssl"] = ssl.create_default_context(cafile=str(cert))
            self.tls_args = ["--cert", cert, "--key", key]
        try:
            await self.start()
        except BaseException:
            await self.stop()
            self.work.cleanup()
            raise
        return self

    async def start(self):
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
            port = str(probe.getsockname()[1])
        self.url = f"{'wss' if self.tls else 'ws'}://127.0.0.1:{port}/"
        with self.log.open("ab") as log:
            self.process = await asyncio.create_subprocess_exec(
                sys.executable, HERE / "serve.py", "--bind", "127.0.0.1", "--port", port, "--traffic", "0", "--parked", "0",
                "--data", self.data, "--limit", str(self.limit), "--tick", "20", *self.tls_args, *self.extra,
                env=self.env, stdout=log, stderr=log)
        async with asyncio.timeout(8):
            while self.process.returncode is None:
                try:
                    async with self.client():
                        return
                except ConnectionRefusedError:
                    await asyncio.sleep(0.05)
        # Never echo server logs: if the credential-redaction test failed, they could be sensitive.
        raise RuntimeError(f"Local server exited during startup ({self.process.returncode}). Check CLI/dependencies.")

    def client(self):
        return connect(self.url, **self.options)

    async def ticket(self):
        helper = await asyncio.create_subprocess_exec(
            HERE / "game-login", "--owner", pwd.getpwuid(os.getuid()).pw_name,
            env=self.env, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
        out, _ = await asyncio.wait_for(helper.communicate(), 5)
        if helper.returncode or not out.strip():
            raise RuntimeError("Local game-login helper refused a ticket")
        code = out.decode("ascii").strip()
        self.codes.append(code)
        return code

    async def stop(self):
        if not self.process or self.process.returncode is not None:
            return
        self.process.terminate()
        try:
            await asyncio.wait_for(self.process.wait(), 5)
        except TimeoutError:
            self.process.kill()
            await self.process.wait()
            raise RuntimeError("Server failed to stop on SIGTERM")

    async def __aexit__(self, *_):
        try:
            await self.stop()
            output = self.log.read_text(errors="replace")
            if any(code in output for code in self.codes):
                raise AssertionError("A one-time credential appeared in the server log")
            if "Traceback (most recent call last)" in output:
                raise AssertionError("Server emitted an unexpected Python traceback")
        finally:
            self.work.cleanup()


# ---- east-bank harness: closed-loop drivers so real sessions cross both bridges to Benton Drive ----
import math  # noqa: E402
import serve  # noqa: E402  (only for in_water / bounds: the server itself runs as a separate process)

# parked cars at (14,-2) and (60,3): hug z=2.6 past the first, z=-1.5 past the second
VETERANS = [(10, 2.6), (30, 2.6), (42, 2.2), (52, -1.5), (70, -1.5), (85, 0.9), (110, 0.9),
            (137, 0.9), (170, 0.9), (186, 0.9)]
NORTH = [(3, -30), (3, -58), (20, -62), (110, -62), (137, -62), (170, -62), (186, -62)]


async def latest(ws):
    """Next state message (drains whatever else arrives)."""
    return await until(ws, "state", timeout=3)


async def fresh(ws):
    """Newest state: discards the backlog that built up while this client was not being read."""
    state = await latest(ws)
    while True:
        try:
            async with asyncio.timeout(.015):
                state = await latest(ws)
        except TimeoutError:
            return state


def wrap(a):
    return (a + math.pi) % math.tau - math.pi


async def walk_to(ws, uid, target, tol=1.0, limit=60):
    """Walk straight at target; an x of None keeps the current x. Callers route round parked cars."""
    for _ in range(limit * 20):
        me = member(await latest(ws), uid)
        if target[0] is None:
            target = (me["x"], target[1])
        dx, dz = target[0] - me["x"], target[1] - me["z"]
        if os.environ.get("TRACE") and _ % 20 == 0:
            print("walk", uid, round(me["x"], 1), round(me["z"], 1), me["car"], flush=True)
        if math.hypot(dx, dz) < tol:
            break
        await send(ws, "input", x=dx / math.hypot(dx, dz), z=dz / math.hypot(dx, dz), run=True, jump=False)
    else:
        raise AssertionError(f"never reached {target}")
    await send(ws, "input", x=0, z=0, run=False, jump=False)


async def drive_route(ws, uid, car_id, route, seen, radius=5.0, limit=45, backup=0):
    """Steer car_id through the waypoints; every sampled car position is appended to `seen`."""
    index = 0
    for _ in range(backup):  # reverse while turning right: swings the nose from north round to east
        await send(ws, "input", x=-1, z=1, run=False, jump=False)
        await latest(ws)
    for _ in range(limit * 20):
        state = await latest(ws)
        car = next(c for c in state["cars"] if c["id"] == car_id)
        seen.append((car["x"], car["z"], car["driver"]))
        if os.environ.get("TRACE") and len(seen) % 5 == 0:
            print(car_id, round(car["x"], 1), round(car["z"], 1), round(car["yaw"], 2), round(car["speed"], 1), index, flush=True)
        tx, tz = route[index]
        if math.hypot(tx - car["x"], tz - car["z"]) < radius:
            index += 1
            if index == len(route):
                break
            continue
        want = math.atan2(-(tx - car["x"]), -(tz - car["z"]))
        diff = wrap(want - car["yaw"])
        throttle = -1 if abs(diff) < .5 else -.45
        if car["speed"] > 14:     # the gt goes far faster than this bang-bang driver can steer
            throttle = 0
        await send(ws, "input", x=max(-1., min(1., -diff * 3)), z=throttle, run=False, jump=False)
    else:
        raise AssertionError(f"car {car_id} stuck at {car['x']:.1f},{car['z']:.1f} heading for {route[index]}")
    for _ in range(100):  # brake to a stop so the driver may leave
        await send(ws, "input", x=0, z=1 if car["speed"] > 4 else 0, run=False, jump=False)   # the gt coasts a long way
        car = next(c for c in (await latest(ws))["cars"] if c["id"] == car_id)
        if os.environ.get("TRACE"):
            print("brake", car["x"], car["speed"], flush=True)
        if abs(car["speed"]) < 1.5:
            return
    raise AssertionError("car never stopped")


async def send(ws, kind, **fields):
    await ws.send(json.dumps({"type": kind, **fields}, allow_nan=False))


async def until(ws, kind, predicate=lambda _: True, timeout=3):
    async with asyncio.timeout(timeout):
        while True:
            msg = json.loads(await ws.recv())
            if msg["type"] == "error" and kind != "error":
                raise AssertionError(f"Server rejected a request while waiting for {kind}")
            if msg["type"] == kind and predicate(msg):
                return msg


async def guest(ws, name):
    await send(ws, "join", guest=name)
    return (await until(ws, "welcome"))["id"]


def member(state, uid):
    return next(p for p in state["players"] if p["id"] == uid)


async def step(ws, x, z, count):
    for _ in range(count):
        await send(ws, "input", x=x, z=z, run=False, jump=False)
        await asyncio.sleep(0.05)
    await send(ws, "input", x=0, z=0, run=False, jump=False)


class OnlineTests(unittest.IsolatedAsyncioTestCase):
    async def reject(self, server, **fields):
        async with server.client() as ws:
            await send(ws, "join", **fields)
            msg = await until(ws, "error")
            self.assertTrue(msg["message"])
            await asyncio.wait_for(ws.wait_closed(), 3)

    async def test_guests_movement_full_cleanup_reconnect(self):
        async with TestServer(limit=2) as server, server.client() as a, server.client() as b:
            first = await guest(a, "MinnesotaOne")
            second = await guest(b, "MinnesotaTwo")
            self.assertNotEqual(first, second)
            initial = await until(b, "state", lambda s: len(s["players"]) == 2)
            self.assertTrue(all(p["guest"] for p in initial["players"]))
            self.assertEqual(member(initial, first)["name"], "MinnesotaOne")
            await self.reject(server, guest="MinnesotaThree")
            x0 = member(initial, first)["x"]
            await step(a, 1, 0, 8)
            moved = await until(b, "state", lambda s: member(s, first)["x"] > x0 + 0.5)
            self.assertGreater(member(moved, first)["speed"], 0)
            await a.close()
            remaining = await until(b, "state", lambda s: len(s["players"]) == 1)
            self.assertEqual(remaining["players"][0]["id"], second)
            async with server.client() as c:
                joined = await guest(c, "MinnesotaOne")
                state = await until(b, "state", lambda s: len(s["players"]) == 2)
                self.assertEqual(member(state, joined)["name"], "MinnesotaOne")

    async def test_vehicle_ownership_and_release(self):
        async with TestServer() as server, server.client() as a, server.client() as b:
            owner = await guest(a, "DriverOne")
            rider = await guest(b, "DriverTwo")
            await send(a, "interact")
            def car_id(s):
                return member(s, owner)["car"]
            driving = await until(b, "state", car_id)
            car = car_id(driving)
            def sedan(s):
                return next(v for v in s["cars"] if v["id"] == car)
            self.assertEqual(sedan(driving)["driver"], owner)
            await send(b, "interact")
            await step(a, 0, -1, 12)
            state = await until(a, "state", lambda s: sedan(s)["speed"] > 0.1 and len(s["players"]) == 2)
            self.assertEqual(sedan(state)["driver"], owner)
            self.assertNotEqual(member(state, rider)["car"], car)
            await a.close()
            done = await until(b, "state", lambda s: len(s["players"]) == 1)
            self.assertEqual(sedan(done)["driver"], 0)


    async def test_two_clients_cross_both_bridges_to_benton_drive(self):
        async with TestServer(limit=3) as server, server.client() as a, server.client() as b:
            ua, ub = await guest(a, "Veterans"), await guest(b, "Northern")
            # A takes the car beside the spawn; B walks to its own car on the north side.
            await send(a, "interact")
            car_a = (await until(a, "state", lambda s: member(s, ua)["car"]))["players"]
            car_a = member(await latest(a), ua)["car"]
            await walk_to(b, ub, (3, -8), tol=2)
            await send(b, "interact")
            car_b = member(await until(b, "state", lambda s: member(s, ub)["car"]), ub)["car"]
            self.assertNotEqual(car_a, car_b)
            seen_a, seen_b = [], []
            await asyncio.gather(drive_route(a, ua, car_a, VETERANS, seen_a, backup=24),
                                 drive_route(b, ub, car_b, NORTH, seen_b))
            for seen, route in ((seen_a, VETERANS), (seen_b, NORTH)):
                self.assertGreater(max(x for x, _, _ in seen), 157, "crossed the river")
                self.assertFalse([p for p in seen if serve.in_water(p[0], p[1])], "car entered the water")
                self.assertTrue(all(d in (ua, ub) for _, _, d in seen))  # ownership never changed hands
            self.assertTrue(all(d == ua for _, _, d in seen_a) and all(d == ub for _, _, d in seen_b))
            # both views agree at rest: players, cars and their drivers
            await asyncio.sleep(.3)
            sa, sb = await fresh(a), await fresh(b)
            for uid in (ua, ub):
                for k in ("x", "z", "car"):
                    self.assertAlmostEqual(member(sa, uid)[k], member(sb, uid)[k], delta=.05, msg=f"{uid} {k}")
            for cid, owner in ((car_a, ua), (car_b, ub)):
                va = next(c for c in sa["cars"] if c["id"] == cid)
                vb = next(c for c in sb["cars"] if c["id"] == cid)
                self.assertEqual((va["driver"], vb["driver"]), (owner, owner))
                self.assertAlmostEqual(va["x"], vb["x"], delta=.05)
                self.assertAlmostEqual(va["z"], vb["z"], delta=.05)
                self.assertGreater(va["x"], 170)
            # a stranger cannot take B's occupied car from the passenger side
            async with server.client() as c:
                uc = await guest(c, "Stranger")
                await send(c, "interact")
                state = await latest(c)
                self.assertNotIn(member(state, uc)["car"], (car_a, car_b))
            # both step out on Benton Drive and walk; cars stay behind unowned
            await asyncio.sleep(.5)
            await send(a, "interact")
            await send(b, "interact")
            await walk_to(a, ua, (None, -4.5), tol=1.5)   # step clear of the parked car first
            await walk_to(a, ua, (186, -4.5), tol=1.5)
            await walk_to(b, ub, (None, -67.5), tol=1.5)
            await walk_to(b, ub, (190, -67.5), tol=1.5)
            await asyncio.sleep(.3)
            sa, sb = await fresh(a), await fresh(b)
            for uid in (ua, ub):
                self.assertEqual(member(sa, uid)["car"], 0)
                self.assertAlmostEqual(member(sa, uid)["x"], member(sb, uid)["x"], delta=.05)
                self.assertAlmostEqual(member(sa, uid)["z"], member(sb, uid)["z"], delta=.05)
            self.assertEqual([c["driver"] for c in sa["cars"] if c["id"] in (car_a, car_b)], [0, 0])
            # cleanup: A disconnects, B sees one player left and A's car released
            await a.close()
            done = await until(b, "state", lambda s: len(s["players"]) == 1)
            self.assertEqual(done["players"][0]["id"], ub)
            self.assertEqual(next(c for c in done["cars"] if c["id"] == car_a)["driver"], 0)

    async def test_member_reconnect_restores_east_bank_position_and_releases_car(self):
        async with TestServer() as server, server.client() as obs:
            uo = await guest(obs, "Watcher")
            async with server.client() as m:
                await send(m, "join", token=await server.ticket())
                um = (await until(m, "welcome"))["id"]
                await send(m, "interact")
                car = member(await until(m, "state", lambda s: member(s, um)["car"]), um)["car"]
                seen = []
                await drive_route(m, um, car, VETERANS, seen, backup=24)
                await asyncio.sleep(.5)
                await send(m, "interact")
                await walk_to(m, um, (None, -4.5), tol=1.5)
                await walk_to(m, um, (186, -4.5), tol=1.5)
                await asyncio.sleep(.3)
                here = member(await fresh(m), um)
                self.assertGreater(here["x"], 180)
            gone = await until(obs, "state", lambda s: len(s["players"]) == 1)
            self.assertEqual(next(c for c in gone["cars"] if c["id"] == car)["driver"], 0)
            async with server.client() as m2:
                await send(m2, "join", token=await server.ticket())
                um2 = (await until(m2, "welcome"))["id"]
                back = member(await until(m2, "state"), um2)
                self.assertAlmostEqual(back["x"], here["x"], delta=.2)
                self.assertAlmostEqual(back["z"], here["z"], delta=.2)
                seen = member(await until(obs, "state", lambda s: any(p["id"] == um2 for p in s["players"])), um2)
                self.assertGreater(seen["x"], 180)

    async def test_chat_delivery_and_limits(self):
        async with TestServer() as server, server.client() as a, server.client() as b:
            uid = await guest(a, "TownRadio")
            await guest(b, "Nearby")
            for nearby in (False, True):
                await send(a, "chat", text=f"Can you hear me? {nearby}", nearby=nearby)
                message = await until(b, "chat")
                self.assertEqual(message["id"], uid)
                self.assertEqual(message["nearby"], nearby)
                self.assertEqual(message["text"], f"Can you hear me? {nearby}")
            await send(a, "chat", text="X" * 161, nearby=False)
            for i in range(10):
                await send(a, "chat", text=f"quick {i}", nearby=False)
            seen = 0
            try:
                async with asyncio.timeout(0.8):
                    while True:
                        msg = json.loads(await b.recv())
                        if msg["type"] == "chat":
                            self.assertLessEqual(len(msg["text"]), 160)
                            seen += msg["text"].startswith("quick ")
            except TimeoutError:
                pass
            self.assertLess(seen, 10)

    def test_clean_chat_rejects_hostile_text(self):
        from serve import clean_chat
        self.assertEqual(clean_chat("  hello   world "), "hello   world")
        self.assertEqual(clean_chat("caf\u00e9 \u2603 \U0001f600"), "caf\u00e9 \u2603 \U0001f600")
        for bad in ("", "   ", "a\nb", "a\rb", "a\x00b", "a\x1b[31mred", "\u202eevil", "a\u200bb",
                    "a\u2028b", "a\u00a0b", "a\u3000b", "\ufeffhi", "x" * 161, "e" + "\u0301" * 4,
                    "\ue000", "a\U000e0041b", None, 5, ["hi"]):
            self.assertIsNone(clean_chat(bad), repr(bad))

    async def test_chat_limit_survives_reconnect_and_repeats_are_dropped(self):
        async with TestServer() as server, server.client() as watcher:
            await guest(watcher, "Watcher")
            got = 0
            for attempt in range(3):
                async with server.client() as spam:
                    await guest(spam, "Spammer")
                    for i in range(6):
                        await send(spam, "chat", text=f"msg {attempt}-{i}", nearby=False)
                    await send(spam, "chat", text="same", nearby=False)
                    await send(spam, "chat", text="SAME", nearby=False)
                    await asyncio.sleep(0.2)
            try:
                async with asyncio.timeout(0.8):
                    while True:
                        msg = json.loads(await watcher.recv())
                        got += msg["type"] == "chat"
            except TimeoutError:
                pass
            self.assertLessEqual(got, 5)  # 4 per 5 s for the NAME, however often it reconnects

    async def test_invalid_nick_duplicate_and_malformed_frame(self):
        async with TestServer() as server, server.client() as a:
            await guest(a, "SnowCap")
            for name in ("snowcap", "root", "Guest_User", "No spaces", "Z" * 17):
                await self.reject(server, guest=name)
            async with server.client() as b:
                await b.send("not-json")
                try:
                    msg = json.loads(await asyncio.wait_for(b.recv(), 3))
                    self.assertEqual(msg["type"], "error")
                except ConnectionClosed:
                    pass
            await until(a, "state", lambda s: len(s["players"]) == 1)

    async def test_registered_ticket_replay_and_restart(self):
        async with TestServer() as server:
            username = pwd.getpwuid(os.getuid()).pw_name
            code = await server.ticket()
            async with server.client() as a:
                await send(a, "join", token=code)
                uid = (await until(a, "welcome"))["id"]
                avatar = member(await until(a, "state"), uid)
                self.assertFalse(avatar["guest"])
                self.assertEqual(avatar["name"], username)
                await step(a, 1, 0, 12)
                state = await until(a, "state", lambda s: member(s, uid)["x"] > avatar["x"] + 1 and
                                    member(s, uid)["speed"] < 0.1)
                moved = member(state, uid)
            await self.reject(server, token=code)
            await server.stop()
            await server.start()
            async with server.client() as b:
                await send(b, "join", token=await server.ticket())
                uid = (await until(b, "welcome"))["id"]
                restored = member(await until(b, "state"), uid)
                self.assertAlmostEqual(restored["x"], moved["x"], delta=0.15)
                self.assertAlmostEqual(restored["z"], moved["z"], delta=0.15)

    async def test_admin_member_only_actions(self):
        username = pwd.getpwuid(os.getuid()).pw_name
        async with TestServer(extra=["--admin", username]) as server:
            async with server.client() as admin, server.client() as guest_ws, server.client() as victim:
                await send(admin, "join", token=await server.ticket())
                welcome = await until(admin, "welcome")
                self.assertTrue(welcome["admin"])
                aid = welcome["id"]
                gid = await guest(guest_ws, "Plain_Guest")
                vid = await guest(victim, "Victim_One")
                state = await until(admin, "state", lambda s: len(s["players"]) == 3)
                self.assertTrue(member(state, aid).get("admin"))
                self.assertFalse(member(state, gid).get("admin", False))
                # A guest can never use admin actions, whatever it sends.
                await send(guest_ws, "admin", action="announce", text="free money")
                await send(guest_ws, "admin", action="kick", id=vid)
                await send(guest_ws, "admin", action="mute", id=aid)
                await asyncio.sleep(.4)
                await send(victim, "chat", text="still here", nearby=False)
                self.assertEqual((await until(admin, "chat"))["text"], "still here")
                # Admin announcement reaches everyone, labelled and not as a player.
                await send(admin, "admin", action="announce", text="Server restart soon")
                note = await until(guest_ws, "chat", lambda m: m["sender"].startswith("[Admin]"))
                self.assertEqual(note["text"], "Server restart soon")
                # Mute: the muted guest's chat is dropped, then unmute restores it.
                await send(admin, "admin", action="mute", id=vid)
                await until(victim, "chat", lambda m: "muted by an admin" in m["text"])
                await send(victim, "chat", text="muted words", nearby=False)
                await until(victim, "chat", lambda m: m["text"] == "You are muted.")
                await send(admin, "admin", action="unmute", id=vid)
                await until(victim, "chat", lambda m: "chat again" in m["text"])
                await asyncio.sleep(1.1)
                await send(victim, "chat", text="back again", nearby=False)
                await until(admin, "chat", lambda m: m["text"] == "back again")
                # Info, self-kick is ignored, kick removes a guest with a clear reason.
                await send(admin, "admin", action="info")
                info = await until(admin, "admin_info")
                self.assertEqual((info["players"], info["limit"]), (3, 16))
                # Cheats: a guest cannot grant itself one; the admin can grant and revoke, and the
                # server (not the client) applies it.
                async def top_speed(ws, who, seconds=0.9):
                    best, end = 0.0, asyncio.get_running_loop().time() + seconds
                    while asyncio.get_running_loop().time() < end:
                        await send(ws, "input", x=-1, z=0, run=True, jump=False)
                        state = await until(admin, "state")
                        best = max(best, member(state, who)["speed"])
                    return best
                await send(guest_ws, "admin", action="cheat", id=gid, name="sprint", on=True)
                await send(victim, "admin", action="cheat", id=vid, name="turbo", on=True)
                await asyncio.sleep(.3)
                state = await until(admin, "state")
                self.assertEqual(member(state, gid).get("cheats"), [])
                self.assertEqual(member(state, vid).get("cheats"), [])
                self.assertEqual(sorted(member(state, aid)["cheats"]), ["jump", "sprint", "turbo"])
                normal = await top_speed(victim, vid)
                self.assertLess(normal, 8.5)
                await send(admin, "admin", action="cheat", id=vid, name="sprint", on=True)
                await send(admin, "admin", action="cheat", id=vid, name="bogus", on=True)
                await send(admin, "admin", action="cheat", id=vid, name="jump", on="yes")
                note = await until(victim, "chat", lambda m: "gave you" in m["text"])
                self.assertIn("Super sprint", note["text"])
                state = await until(admin, "state", lambda s: member(s, vid).get("cheats") == ["sprint"])
                await asyncio.sleep(.3)
                self.assertGreater(await top_speed(victim, vid), 11.0)
                await send(admin, "admin", action="cheat", id=vid, name="sprint", on=False)
                await until(admin, "state", lambda s: member(s, vid).get("cheats") == [])
                await send(admin, "admin", action="kick", id=aid)
                await send(admin, "admin", action="kick", id=vid)
                gone = await until(victim, "error")
                self.assertIn("admin", gone["message"])
                await until(admin, "state", lambda s: len(s["players"]) == 2)

    async def test_health_car_hit_punch_and_respawn_over_the_wire(self):
        async with TestServer(extra=["--respawn-delay", "0.5", "--officers", "0"]) as server, server.client() as a, server.client() as b:
            await send(a, "join", guest="DriverAA")
            welcome = await until(a, "welcome")
            self.assertEqual((welcome["hp"], welcome["max_hp"]), (100, 100))
            owner, victim = welcome["id"], await guest(b, "WalkerBB")
            await send(a, "interact")
            await until(b, "state", lambda s: member(s, owner)["car"])
            await step(b, -1, 0, 8)           # walk behind the car's reverse path
            await send(b, "input", x=0, z=0, run=False, jump=False)
            await step(a, 0, 1, 25)           # reverse at up to 8 m/s into the walker
            hit = await until(b, "hit", lambda m: m["id"] == victim, timeout=4)
            self.assertEqual((hit["src"], hit["by"]), ("car", owner))
            self.assertGreater(hit["dmg"], 0)
            health = await until(b, "health")
            self.assertEqual(health["hp"], 100-hit["dmg"])
            st = await until(a, "state", lambda s: member(s, victim)["hp"] < 100)
            self.assertEqual(member(st, victim)["hp"], 100-hit["dmg"])
            self.assertEqual(member(st, owner)["hp"], 100)
            # a forged client damage message changes nothing
            await send(a, "hit", id=victim, dmg=99)
            await send(a, "input", x=0, z=0, run=False, jump=False)
            await asyncio.sleep(.3)
            st = await until(a, "state")
            self.assertEqual(member(st, victim)["hp"], 100-hit["dmg"])

    async def test_punch_down_and_respawn_over_the_wire(self):
        async with TestServer(extra=["--respawn-delay", "0.5", "--officers", "0"]) as server, server.client() as a, server.client() as b:
            puncher, victim = await guest(a, "PuncherAA"), await guest(b, "TargetBBB")
            # slot 0 is at (-3,0) and slot 1 at (-1,0); face +x by walking right into the target
            await step(a, 1, 0, 6)
            seen = []
            async def watch():
                async for raw in b:
                    m = json.loads(raw)
                    seen.append(m["type"])
                    if m["type"] == "respawn":
                        self.assertEqual((m["id"], m["hp"]), (victim, 100))
                        return
            reader = asyncio.create_task(watch())
            for _ in range(16):
                await step(a, 1, 0, 4)   # knockback pushes the target away: follow it
                await send(a, "punch")
                await asyncio.sleep(.5)
            await asyncio.wait_for(reader, 3)
            self.assertIn("down", seen)
            self.assertIn("hit", seen)

    async def test_roam_fields_pistol_shot_and_officers_over_the_wire(self):
        async with TestServer(extra=["--officers", "4"]) as server, server.client() as a, server.client() as b:
            shooter, victim = await guest(a, "ShooterAA"), await guest(b, "TargetBBB")
            state = await fresh(a)
            self.assertEqual(len(state["officers"]), 4)
            for o in state["officers"]:
                self.assertEqual(set(o), {"id", "x", "z", "yaw", "speed", "target"})
            me = member(state, shooter)
            self.assertEqual((me["heat"], me["delivery"], me["cash"], me["armed"], me["ammo"]), (0, False, 0, False, 6))
            await send(a, "equip", armed="yes")     # junk: ignored
            await send(a, "shoot", aim=0.0)         # unarmed: nothing
            await asyncio.sleep(.3)
            self.assertFalse(member(await fresh(a), shooter)["armed"])
            vx, vz = member(state, victim)["x"], member(state, victim)["z"]
            dx, dz = vx-me["x"], vz-me["z"]
            await send(a, "equip", armed=True)
            await send(a, "shoot", aim=math.atan2(-dx, -dz) % math.tau)   # camera aim at the target
            shot = await until(b, "shot", timeout=3)
            self.assertEqual(shot["id"], shooter)
            hit = await until(b, "hit", lambda m: m["src"] == "cork", timeout=3)
            self.assertEqual((hit["id"], hit["by"], hit["hp"]), (victim, shooter, 88))
            after = await fresh(a)
            self.assertEqual((member(after, shooter)["ammo"], member(after, shooter)["armed"], member(after, shooter)["heat"]), (5, True, 1))
            await send(a, "activity")               # not at a courier endpoint: only chat
            note = await until(a, "chat", lambda m: m["sender"] == "Courier", timeout=3)
            self.assertIn("WHMH", note["text"])

    async def test_plaintext_denies_registered_login(self):
        async with TestServer(tls=False) as server:
            # Loopback only; this sentinel isn't a real credential.
            await self.reject(server, token="x" * 43)


if __name__ == "__main__":
    unittest.main(verbosity=2)
