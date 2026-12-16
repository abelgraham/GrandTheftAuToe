import asyncio
import os
from pathlib import Path
import pwd
import secrets
import stat
import tempfile
import unittest
from unittest.mock import patch

from identity import Identity, TTL


class IdentityTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name)
        self.owner = pwd.getpwuid(os.getuid()).pw_name
        name = "test-" + secrets.token_hex(12)
        self.enterContext(patch.dict(os.environ, ERGOT_LOGIN_SOCKET=name))
        self.ident = Identity(self.path)
        await self.ident.start()

    async def asyncTearDown(self):
        await self.ident.close()

    async def command(self, owner=None):
        proc = await asyncio.create_subprocess_exec(
            Path(__file__).with_name("game-login"), "--owner", owner or self.owner,
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
        out, err = await proc.communicate()
        if not proc.returncode:
            self.assertEqual(len(out.strip()), 43)
            self.assertFalse(out.strip() in err)
        else:
            self.assertFalse(out)
        return out.decode().strip()

    async def test_ssh_peer_and_replay(self):
        ticket = await self.command()
        self.assertTrue(ticket)
        self.assertFalse(await self.command(), "No immediate second issuance")
        ident = self.ident.login("", ticket)
        self.assertEqual((ident["uid"], ident["name"]), (os.getuid(), self.owner))
        self.assertFalse(ident["guest"])
        self.ident.issued.clear()
        second = await self.command()
        with self.assertRaisesRegex(ValueError, "already connected"):
            self.ident.login("", second)
        self.ident.logout(ident, {"money": 123})
        with self.assertRaisesRegex(ValueError, "expired"):
            self.ident.login("", ticket)

    async def test_persistent_profile(self):
        ident = self.ident.login("", await self.command())
        self.ident.logout(ident, {"money": 123, "pos": [1, 2]})
        self.assertEqual(stat.S_IMODE((self.path / "profiles.sqlite3").stat().st_mode), 0o600)
        await self.ident.close()
        self.ident = Identity(self.path)
        await self.ident.start()
        restored = self.ident.login("", await self.command())
        self.assertEqual(restored["profile"], {"money": 123, "pos": [1, 2]})
        self.ident.logout(ident, {"money": -1})
        self.assertTrue(self.ident.active)

    async def test_stale_and_replaced(self):
        with patch("identity.TTL", -TTL):
            code = await self.command()
        self.assertTrue(code)
        with self.assertRaises(ValueError):
            self.ident.login("", code)
        self.ident.issued.clear()
        first = await self.command()
        self.ident.issued.clear()
        second = await self.command()
        self.assertTrue(first and second)
        with self.assertRaises(ValueError):
            self.ident.login("", first)
        self.assertFalse(self.ident.login("", second)["guest"])

    async def test_guest_isolation(self):
        for invalid in ("", "ab", "a" * 17, "  abc", "root", "1abc", "admin", "Guest_X",
                        "A\nB", "Tom/D", "NOBODY", "Dæm", self.owner.upper(), 1):
            with self.assertRaises(ValueError):
                self.ident.login(invalid, "")
        with self.assertRaises(ValueError):
            self.ident.login("Fish9", "token")
        fish = self.ident.login("Fish9", "")
        with self.assertRaises(ValueError):
            self.ident.login("FISH9", "")
        self.ident.logout(fish, {"money": 123})
        self.assertEqual(self.ident.login("Fish9", "")["profile"], {})
        self.assertEqual(self.ident.db.execute("SELECT count(*) FROM profiles").fetchone()[0], 0)

    async def test_private_only(self):
        public = self.path / "public"
        public.mkdir()
        public.chmod(0o755)
        with self.assertRaises(PermissionError):
            Identity(public)

    async def test_spoofed_server(self):
        with patch.dict(os.environ, ERGOT_LOGIN_SOCKET=os.environ["ERGOT_LOGIN_SOCKET"]):
            self.assertFalse(await self.command("nobody" if self.owner != "nobody" else "root"))
        self.assertFalse(self.ident.tickets)


if __name__ == "__main__":
    unittest.main()
