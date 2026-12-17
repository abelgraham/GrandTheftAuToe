"""Headless free-roam server. One event loop owns all simulation and profile mutations."""
import argparse
import asyncio
from collections import deque
import contextlib
import json
import math
import os
from pathlib import Path
import signal
import ssl
import time
import unicodedata

from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed
from identity import Identity

MAP = json.loads(Path(__file__).with_name("map.json").read_text())
CLOCK = time.monotonic
# Admin-grantable perks. Session-only (never saved), applied by the server, so a client cannot
# give itself one: only a verified admin's "cheat" action changes this set.
CHEATS = {"sprint": "Super sprint", "jump": "Super jump", "turbo": "Turbo cars"}
SPRINT_X, JUMP_X, TURBO_X = 1.8, 1.8, 1.6


def clear(x, z, radius=.36):
    if abs(x) + radius > 88 or z - radius < -88 or z + radius > 65:
        return False
    return not any(a-radius < x < c+radius and b-radius < z < d+radius
                   for a, b, c, d in MAP)


def distance(a, b):
    return math.hypot(a["x"]-b["x"], a["z"]-b["z"])


def move(body, dx, dz, radius):
    # Split large steps and slide along solid walls.
    steps = max(1, math.ceil(math.hypot(dx, dz)/.4))
    for _ in range(steps):
        if clear(body["x"] + dx/steps, body["z"], radius):
            body["x"] += dx/steps
        if clear(body["x"], body["z"] + dz/steps, radius):
            body["z"] += dz/steps


def packet(raw):
    if not isinstance(raw, str):
        raise ValueError
    value = json.loads(raw)
    if not isinstance(value, dict):
        raise ValueError
    return value


def allow(history, limit, seconds):
    now = CLOCK()
    while history and history[0] < now - seconds:
        history.popleft()
    if len(history) >= limit:
        return False
    history.append(now)
    return True


def clean_chat(text):
    """Return the message to broadcast, or None if it must be dropped.

    Only visible text survives: no control/format/private-use characters (this also removes
    bidi overrides and zero-width characters), no line or paragraph separators, no non-ASCII
    spaces, and no stacked combining marks (which can overflow the chat box)."""
    if not isinstance(text, str) or len(text) > 160:
        return None
    text = unicodedata.normalize("NFC", text)
    run = marks = 0
    visible = False
    for ch in text:
        cat = unicodedata.category(ch)
        if cat[0] == "C" or cat in ("Zl", "Zp") or (cat == "Zs" and ch != " "):
            return None
        if cat[0] == "M":
            run += 1
            marks += 1
            if run > 2 or marks > 12:
                return None
        else:
            run = 0
            visible = visible or ch != " "
    text = " ".join(text.split(" ")).strip()
    return text if visible and 1 <= len(text) <= 160 else None


class Player:
    def __init__(self, pid, ident, slot, admin=False):
        self.identity = ident
        self.admin = admin
        self.muted = False
        self.cheats = set(CHEATS) if admin else set()
        self.joined = CLOCK()
        self.last_text, self.last_text_at = "", 0.0
        self.ws = None
        self.admin_calls = deque()
        self.profile = dict(money=0, inventory=[])
        self.profile.update(ident["profile"])
        x, z = self.profile.get("x", -3+2*(slot%4)), self.profile.get("z", slot//4*1.25)
        if not clear(x, z):
            x, z = -3, 0
        self.body = dict(id=pid, name=ident["name"], guest=ident["guest"],
                         x=x, y=.07, z=z, yaw=0., speed=0., car=0)
        if admin:
            self.body["admin"] = True
        self.sync_cheats()
        self.vy = 0.
        self.control = {}
        self.last_input = self.last_action = 0.
        self.chat, self.frames = deque(), deque()
        self.out = asyncio.Queue(16)
        self.slow = False

    def sync_cheats(self):
        self.body["cheats"] = sorted(self.cheats)

    def save(self):
        self.profile.update(x=self.body["x"], z=self.body["z"])
        return self.profile

    def enqueue(self, payload):
        if self.out.full():
            self.slow = True
        else:
            self.out.put_nowait(payload)

    async def writer(self, ws):
        while True:
            try:
                await asyncio.wait_for(ws.send(await self.out.get()), 3)
                if self.slow:
                    break
            except (TimeoutError, ConnectionClosed):
                break
        await ws.close(1013, "Slow connection")

    def step(self, cars, dt):
        p = self.body
        cmd = self.control if CLOCK()-self.last_input < .32 else {}
        x, z = cmd.get("x", 0), cmd.get("z", 0)
        if p["car"]:
            c = cars[p["car"]]
            if c["driver"] != p["id"]:
                p["car"] = 0
                return
            target = -z * (23 * (TURBO_X if "turbo" in self.cheats else 1) if z < 0 else 8)
            change = (11 if z else 16)*dt
            v = c["speed"] + max(-change, min(change, target-c["speed"]))
            c["yaw"] = (c["yaw"] - x*dt*max(-1.6, min(1.6, v*.45))) % math.tau
            move(c, -math.sin(c["yaw"])*v*dt, -math.cos(c["yaw"])*v*dt, 2.2)
            c["speed"] = math.copysign(distance(c, p)/dt, v)
            p.update({k:c[k] for k in ("x","z","yaw","speed")})
            return
        speed = (8 if cmd.get("run") else 5)*(SPRINT_X if "sprint" in self.cheats else 1)/max(1, math.hypot(x,z))
        before = p.copy()
        move(p, x*speed*dt, z*speed*dt, .36)
        p["speed"] = distance(p, before)/dt
        if p["speed"] > .01:
            p["yaw"] = math.atan2(-x, -z)
        if cmd.pop("jump", False) and p["y"] <= .07:
            self.vy = 6.*(JUMP_X if "jump" in self.cheats else 1)
        self.vy -= dt * 18
        p["y"] = max(.07, p["y"]+self.vy*dt)
        if p["y"] <= .07:
            self.vy = 0.


class Room:
    def __init__(self, args):
        self.users = Identity(args.data)
        self.args = args
        self.players = {}
        self.next_id = 1
        self.attempts = {}
        starts = [(-3,-3),(3,-10),(-14,2),(14,-2),(60,3),(-60,3),(0,-60),(0,60)]
        self.started = CLOCK()
        self.chat_history = {}  # per name, survives reconnects so a rejoin can't reset the limit
        self.chat_all = deque()  # server-wide cap: many accounts can't flood everyone
        # Admin = a verified member (Unix account login) named here. Guests can never match: their
        # nicknames may not equal a local account name (see Identity.login).
        self.admins = set(args.admin)
        self.cars = {i:dict(id=i,x=x,y=.07,z=z,yaw=0.,speed=0.,driver=0)
                     for i,(x,z) in enumerate(starts, 1)}
        self.starts = starts

    def interact(self, player):
        if CLOCK()-player.last_action < .35:
            return
        player.last_action = CLOCK()
        p = player.body
        if p["car"]:
            c = self.cars[p["car"]]
            if c["driver"] != p["id"] or abs(c["speed"]) > 2:
                return
            for side in (-2, 2):
                x, z = c["x"]+side*math.cos(c["yaw"]), c["z"]-side*math.sin(c["yaw"])
                if clear(x,z):
                    p.update(x=x, z=z, car=0, speed=0)
                    c.update(driver=0, speed=0)
                    player.control = {}
                    return
        else:
            c = min(self.cars.values(), key=lambda item:distance(p,item))
            if not c["driver"] and distance(p,c) <= 3.8 and p["y"] < .2:
                c["driver"] = p["id"]
                p.update(car=c["id"], x=c["x"], z=c["z"], yaw=c["yaw"], speed=0)
                player.control = {}

    def say(self, text, sender="Server", only=None):
        payload = json.dumps(dict(type="chat", id=0, sender=sender, text=text, nearby=False))
        for other in ([only] if only else self.players.values()):
            other.enqueue(payload)

    def admin_command(self, admin, msg):
        if not admin.admin or not allow(admin.admin_calls, 12, 5):
            return
        action = msg.get("action")
        target = self.players.get(msg.get("id")) if type(msg.get("id")) is int else None
        name = admin.body["name"]
        if action == "info":
            admin.enqueue(json.dumps(dict(
                type="admin_info", players=len(self.players), limit=self.args.limit, tick=self.args.tick,
                uptime=int(CLOCK()-self.started), cars_in_use=sum(1 for c in self.cars.values() if c["driver"]),
                muted=[p.body["id"] for p in self.players.values() if p.muted], cheats=CHEATS)))
        elif action == "announce":
            text = msg.get("text")
            if isinstance(text, str) and 1 <= len(text.strip()) <= 160 and len(text) <= 160 \
                    and not any(unicodedata.category(ch).startswith("C") for ch in text):
                self.say(text.strip(), "[Admin] " + name)
        elif action in ("mute", "unmute") and target and not target.admin:
            target.muted = action == "mute"
            self.say("You have been muted by an admin." if target.muted else "You can chat again.", only=target)
            print(f"admin {name}: {action} {target.body['name']}", flush=True)
        elif action == "kick" and target and target is not admin and not target.admin:
            target.enqueue(json.dumps(dict(type="error", message="Removed by an admin.")))
            print(f"admin {name}: kick {target.body['name']}", flush=True)
            asyncio.get_running_loop().call_later(.4, lambda: asyncio.ensure_future(target.ws.close(1008, "Removed by an admin")))
        elif action == "cheat" and target:
            perk, on = msg.get("name"), msg.get("on")
            if perk not in CHEATS or type(on) is not bool:
                return
            (target.cheats.add if on else target.cheats.discard)(perk)
            target.sync_cheats()
            if target is not admin:
                self.say(("An admin gave you: " if on else "An admin removed: ") + CHEATS[perk], only=target)
            print(f"admin {name}: {'grant' if on else 'revoke'} {perk} {target.body['name']}", flush=True)
        elif action == "reset_cars":
            for car, (x, z) in zip(self.cars.values(), self.starts):
                if car["driver"] in self.players:
                    rider = self.players[car["driver"]]
                    rider.body.update(car=0, speed=0)
                    rider.control = {}
                car.update(x=x, z=z, yaw=0., speed=0., driver=0)
            print(f"admin {name}: reset cars", flush=True)

    def handle(self, player, msg):
        kind = msg.get("type")
        if kind == "input":
            if any(type(msg.get(k)) not in (int,float) or not -1 <= msg[k] <= 1 for k in ("x","z")):
                return
            player.control = {k: msg[k] for k in ("x","z")}
            player.control.update(run=msg.get("run") is True, jump=msg.get("jump") is True)
            player.last_input = CLOCK()
        elif kind == "interact":
            self.interact(player)
        elif kind == "admin":
            self.admin_command(player, msg)
        elif kind == "chat":
            text = clean_chat(msg.get("text"))
            if text is None:
                return
            now = CLOCK()
            history = self.chat_history.setdefault(player.body["name"].casefold(), player.chat)
            if not allow(history, 4, 5) or not allow(self.chat_all, 24, 5):
                return
            if player.last_text == text.casefold() and now - player.last_text_at < 4:
                return  # repeated line
            player.last_text, player.last_text_at = text.casefold(), now
            if player.muted:
                self.say("You are muted.", only=player)
                return
            near = msg.get("nearby") is True
            p = player.body
            label = ("Guest: " if p["guest"] else "") + p["name"]
            payload = json.dumps(dict(type="chat", id=p["id"], sender=label, text=text, nearby=near))
            for other in self.players.values():
                if not near or distance(p, other.body) <= 30:
                    other.enqueue(payload)

    async def join(self, ws):
        ip = ws.remote_address[0]
        if len(self.attempts) > 2048:
            self.attempts = {k:q for k,q in self.attempts.items() if q and q[-1] > CLOCK()-60}
        if len(self.attempts) > 2048 or not allow(self.attempts.setdefault(ip,deque()), 48,60):
            raise ValueError("Too many attempts. Wait a minute.")
        msg = packet(await asyncio.wait_for(ws.recv(), 7))
        if msg.get("type") != "join" or ws.request.path != "/":
            raise ValueError("Invalid join request.")
        if len(self.players) >= self.args.limit:
            raise ValueError("Server full. Try again later.")
        if "token" in msg and not ws.transport.get_extra_info("ssl_object"):
            raise ValueError("Registered login requires WSS.")
        return self.users.login(msg.get("guest",""), msg.get("token",""))

    async def connection(self, ws):
        try:
            try:
                ident = await self.join(ws)
            except (json.JSONDecodeError, RecursionError, TimeoutError):
                await ws.send('{"type":"error","message":"Invalid or expired connection."}')
                return
            except ValueError as exc:
                await ws.send(json.dumps(dict(type="error",message=str(exc)[:128] or "Invalid request.")))
                return
            pid = self.next_id
            self.next_id += 1
            player = Player(pid, ident, len(self.players),
                            admin=not ident["guest"] and ident["name"] in self.admins)
            player.ws = ws
            self.players[pid] = player
            writer = asyncio.create_task(player.writer(ws))
            player.enqueue(json.dumps(dict(type="welcome", id=pid, profile=player.profile, admin=player.admin)))
            try:
                async for raw in ws:
                    if not allow(player.frames,70,1):
                        break
                    self.handle(player, packet(raw))
            except (ValueError, RecursionError):
                pass
            finally:
                writer.cancel()
                self.players.pop(pid)
                if len(self.chat_history) > 512:
                    self.chat_history = {k: q for k, q in self.chat_history.items() if q and q[-1] > CLOCK()-30}
                for car in self.cars.values():
                    if car["driver"] == pid:
                        car.update(driver=0, speed=0.)
                self.users.logout(ident, player.save())
                with contextlib.suppress(asyncio.CancelledError):
                    await writer
        except ConnectionClosed:
            pass

    async def simulate(self):
        dt = 1/self.args.tick
        last_save = CLOCK()
        while True:
            start = CLOCK()
            for player in self.players.values():
                player.step(self.cars, dt)
            if self.players:
                bodies = [p.body for p in self.players.values()]
                cars = list(self.cars.values())
                def compact(row):
                    return {k:round(v,3) if isinstance(v,float) else v for k,v in row.items()}
                payload = json.dumps(dict(type="state", players=list(map(compact,bodies)),
                                          cars=list(map(compact,cars))), separators=(",",":"))
                for player in self.players.values():
                    player.enqueue(payload)
                if start - last_save > 30:
                    for player in self.players.values():
                        self.users.save(player.identity, player.save())
                    last_save = start
            await asyncio.sleep(max(0,dt-CLOCK()+start))


async def main(args):
    tls = None
    if args.cert:
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.minimum_version = ssl.TLSVersion.TLSv1_2
        tls.load_cert_chain(args.cert,args.key)
    elif args.bind != "127.0.0.1":
        raise SystemExit("Non-loopback listeners require --cert and --key.")
    room = Room(args)
    stop = asyncio.Event()
    for signum in (signal.SIGINT, signal.SIGTERM):
        asyncio.get_running_loop().add_signal_handler(signum, stop.set)
    await room.users.start()
    try:
        options = dict(max_size=2048,
                         origins=[None,"https://abelgraham.github.io","https://ergot.xyz","https://play.ergot.xyz",*args.origin],
                         max_queue=8, compression=None, open_timeout=6, close_timeout=2,
                         ping_interval=15,ping_timeout=15)
        async with contextlib.AsyncExitStack() as stack:
            await stack.enter_async_context(serve(room.connection,args.bind,args.port,ssl=tls,**options))
            if args.guest_port:
                await stack.enter_async_context(serve(room.connection,"127.0.0.1",args.guest_port,**options))
            print("Free roam ready", args.bind, args.port, flush=True)
            task = asyncio.create_task(room.simulate())
            done, _ = await asyncio.wait([task,asyncio.create_task(stop.wait())],return_when=asyncio.FIRST_COMPLETED)
            if task in done:
                task.result()
            task.cancel()
    finally:
        await room.users.close()


if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    parser.add_argument("--bind", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=9443)
    parser.add_argument("--guest-port", type=int, default=0)
    parser.add_argument("--data", type=Path, default=Path.home()/".local/share/autoe/profiles")
    parser.add_argument("--limit", type=int, choices=range(1,33), default=16)
    parser.add_argument("--tick", type=int, choices=range(10,31), default=20)
    parser.add_argument("--admin", action="append", default=["ag"],
                        help="verified member name with admin rights (repeatable; default: ag)")
    parser.add_argument("--cert")
    parser.add_argument("--key")
    parser.add_argument("--origin", action="append", default=[])
    asyncio.run(main(parser.parse_args()))
