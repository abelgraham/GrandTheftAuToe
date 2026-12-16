"""Local Linux account broker, one-time game tickets and private online profiles.

Call login/save/logout on the game event loop. The network layer handles TLS,
connection throttling and rejecting malformed messages before login().
"""
import asyncio
import hashlib
import json
import os
from pathlib import Path
import pwd
import re
import secrets
import socket
import sqlite3
import stat
import struct
import time


TTL = 90
GUEST = re.compile(r"[a-zA-Z][a-zA-Z0-9_]{2,15}")
TOKEN = re.compile(r"[a-zA-Z0-9_-]{43}")
RESERVED = {"admin", "administrator", "system", "moderator", "mod", "owner",
            "server", "guest", "console", "ergot", "root", "anonymous", "staff"}


def _digest(token):
    return hashlib.sha256(token.encode("ascii")).digest()


def _socket_address():
    name = os.environ.get("ERGOT_LOGIN_SOCKET", f"ergot-game-login-{os.getuid()}")
    if not re.fullmatch(r"[a-zA-Z0-9_.-]{1,95}", name):
        raise ValueError("Invalid login socket name")
    return "\0" + name


class Identity:
    def __init__(self, private_runtime_path: Path):
        directory = Path(private_runtime_path)
        directory.mkdir(mode=0o700, parents=True, exist_ok=True)
        info = directory.lstat()
        if (not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid()
                or info.st_mode & 0o077):
            raise PermissionError("Online profile directory must be private (0700)")
        path = directory / "profiles.sqlite3"
        fd = os.open(path, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
        try:
            info = os.fstat(fd)
            if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
                raise PermissionError("Online database must be private (0600)")
        finally:
            os.close(fd)
        self.db = sqlite3.connect(path, timeout=0.25)
        self.db.execute("CREATE TABLE IF NOT EXISTS profiles ("
                        "uid INTEGER PRIMARY KEY, username TEXT NOT NULL, data TEXT NOT NULL)")
        self.active = {}
        self.tickets = {}
        self.issued = {}
        self.server = None
        self.clients = set()

    async def start(self):
        # Abstract AF_UNIX works across home directories without any public files.
        # Both peers validate the other end using kernel credentials.
        self.server = await asyncio.start_unix_server(
            self._serve, path=_socket_address(), limit=128, backlog=32)

    async def close(self):
        if self.server:
            self.server.close()
            await self.server.wait_closed()
        for writer in list(self.clients):
            writer.close()
        self.tickets.clear()
        self.db.close()

    async def _serve(self, reader, writer):
        if len(self.clients) >= 32:
            writer.close()
            return
        self.clients.add(writer)
        try:
            creds = writer.get_extra_info("socket").getsockopt(
                socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize("iII"))
            _, uid, _ = struct.unpack("iII", creds)
            async with asyncio.timeout(2):
                if await reader.readline() != b"LOGIN\n":
                    return
                try:
                    token = self._issue(uid)
                except (KeyError, ValueError):
                    writer.write(b"DENIED\n")
                else:
                    writer.write(token.encode("ascii") + b"\n")
                await writer.drain()
        except (TimeoutError, OSError, ValueError):
            pass
        finally:
            self.clients.discard(writer)
            writer.close()

    def _issue(self, uid):
        now = time.monotonic()
        self.issued = {u: t for u, t in self.issued.items() if t > now - 3}
        if uid in self.issued:
            raise ValueError("Wait before issuing another ticket")
        self.issued[uid] = now
        name = pwd.getpwuid(uid).pw_name
        # A new ticket replaces the user's previous one, even before expiry.
        self.tickets = {k: v for k, v in self.tickets.items() if v[0] != uid and v[2] > now}
        token = secrets.token_urlsafe(32)
        self.tickets[_digest(token)] = (uid, name, now + TTL)
        return token

    def login(self, guest: str, token: str):
        if (not isinstance(guest, str) or not isinstance(token, str)
                or bool(guest) == bool(token)):
            raise ValueError("Choose a guest name or a one-time login code.")
        profile = {}
        uid = None
        if guest:
            if not GUEST.fullmatch(guest):
                raise ValueError("Use 3-16 letters, numbers or underscores starting with a letter.")
            name = guest
            key = name.lower()
            # Include mixed-case local Unix account names in the reservation.
            if (key in RESERVED or key.startswith(("guest_", "admin_", "server_"))
                    or any(key == entry.pw_name.casefold() for entry in pwd.getpwall())):
                raise ValueError("That nickname is reserved.")
        else:
            ticket = self.tickets.pop(_digest(token), None) if TOKEN.fullmatch(token) else None
            if not ticket or ticket[2] <= time.monotonic():
                raise ValueError("Invalid or expired login code. Run game-login again.")
            uid, name, _ = ticket
            try:
                valid = pwd.getpwuid(uid).pw_name == name
            except KeyError:
                valid = False
            if not valid:
                raise ValueError("Account changed. Run game-login again.")
            row = self.db.execute("SELECT username, data FROM profiles WHERE uid=?", (uid,)).fetchone()
            if row:
                # Fail closed on a renamed or reassigned UID pending manual review.
                if row[0] != name:
                    raise ValueError("Profile identity changed. Contact the server operator.")
                profile = json.loads(row[1])
        key = name.casefold()
        if key in self.active:
            raise ValueError("This player is already connected.")
        identity = dict(name=name, guest=uid is None, uid=uid, profile=profile)
        self.active[key] = identity
        return identity

    def save(self, identity, profile):
        if identity["guest"] or self.active.get(identity["name"].casefold()) is not identity:
            return
        payload = json.dumps(profile, allow_nan=False, separators=(",", ":"))
        with self.db:
            self.db.execute("INSERT INTO profiles(uid,username,data) VALUES (?,?,?) "
                            "ON CONFLICT(uid) DO UPDATE SET data=excluded.data "
                            "WHERE profiles.username=excluded.username",
                            (identity["uid"], identity["name"], payload))

    def logout(self, identity, profile):
        key = identity["name"].casefold()
        if self.active.get(key) is identity:
            try:
                self.save(identity, profile)
            finally:
                del self.active[key]
