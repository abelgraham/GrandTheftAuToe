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


class TestServer:
    """Separate process so tests cover the actual CLI and connection lifecycle."""
    __test__ = False

    def __init__(self, limit=16, tls=True):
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
                sys.executable, HERE / "serve.py", "--bind", "127.0.0.1", "--port", port,
                "--data", self.data, "--limit", str(self.limit), "--tick", "20", *self.tls_args,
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

    async def test_chat_delivery_and_limits(self):
        async with TestServer() as server, server.client() as a, server.client() as b:
            uid = await guest(a, "TownRadio")
            await guest(b, "Nearby")
            for nearby in (False, True):
                await send(a, "chat", text="Can you hear me?", nearby=nearby)
                message = await until(b, "chat")
                self.assertEqual(message["id"], uid)
                self.assertEqual(message["nearby"], nearby)
                self.assertEqual(message["text"], "Can you hear me?")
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

    async def test_plaintext_denies_registered_login(self):
        async with TestServer(tls=False) as server:
            # Loopback only; this sentinel isn't a real credential.
            await self.reject(server, token="x" * 43)


if __name__ == "__main__":
    unittest.main(verbosity=2)
