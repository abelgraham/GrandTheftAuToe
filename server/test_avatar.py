"""Avatar look protocol: validation, rate limit, persistence, privacy. Run: python3 -B -m unittest test_avatar
Uses the throwaway server/data dir of TestServer (never a real profile store)."""
import asyncio
import json
import unittest

import serve
from test_online import TestServer, send, until, guest, member

GOOD = {"build": 1, "skin": 2, "hair": 3, "hairc": 1, "beard": 2, "hat": 4, "glasses": 3, "shirt": 11, "pants": 7}
INTERVAL = serve.LOOK_INTERVAL + .15


class CleanLook(unittest.TestCase):
    def test_accepts_and_fills(self):
        self.assertEqual(serve.clean_look(GOOD), GOOD)
        partial = serve.clean_look({"skin": 3}, GOOD)
        self.assertEqual(partial["skin"], 3)
        self.assertEqual(partial["hat"], 4)
        self.assertEqual(set(serve.clean_look({})), set(serve.LOOK_FIELDS))

    def test_unknown_keys_dropped(self):
        out = serve.clean_look({"skin": 1, "evil": 5, "name": "x", "__proto__": 1})
        self.assertEqual(set(out), set(serve.LOOK_FIELDS))

    def test_rejects_bad_values(self):
        for bad in (-1, 6, 99, "2", 2.0, True, None, [2], {"a": 1}, 10**30):
            self.assertIsNone(serve.clean_look({"skin": bad}), repr(bad))
        for bad in ("skin", [1], 3, None, [GOOD]):
            self.assertIsNone(serve.clean_look(bad))
        self.assertIsNone(serve.clean_look({"skin": 1, "hat": 5}))


class OnlineLook(unittest.IsolatedAsyncioTestCase):
    async def ack(self, ws, **look):
        await send(ws, "look", look=look)
        return await until(ws, "look_ack")

    async def test_guest_set_visible_to_other_and_not_persisted(self):
        async with TestServer() as server, server.client() as a, server.client() as b:
            ida, idb = await guest(a, "LookerAA"), await guest(b, "WatcherBB")
            welcome_state = member(await until(a, "state"), ida)
            self.assertNotIn("look", welcome_state)   # unset: nothing is invented
            ack = await self.ack(a, **GOOD)
            self.assertEqual((ack["ok"], ack["look"]), (True, GOOD))
            seen = member(await until(b, "state", lambda s: "look" in member(s, ida)), ida)
            self.assertEqual(seen["look"], GOOD)
            self.assertNotIn("look", member(await until(b, "state"), idb))
            # exact public row keys: no profile data leaks into other players' rows
            self.assertLessEqual(set(seen), {"id", "name", "guest", "x", "y", "z", "yaw", "speed", "car",
                                             "cheats", "hp", "down", "look", "admin",
                                     "heat", "delivery", "cash", "armed", "ammo"})
            # guest reconnect: session only
            await a.close()
            async with server.client() as c:
                await send(c, "join", guest="LookerAA")
                w = await until(c, "welcome")
                self.assertNotIn("look", w)
                self.assertNotIn("look", w["profile"])

    async def test_rate_limit_strings_and_ranges(self):
        async with TestServer() as server, server.client() as a:
            uid = await guest(a, "RateLimAA")
            self.assertTrue((await self.ack(a, skin=1))["ok"])
            fast = await self.ack(a, skin=2)
            self.assertEqual((fast["ok"], fast["reason"]), (False, "rate"))
            await asyncio.sleep(INTERVAL)
            for bad in ({"skin": "2"}, {"skin": 9}, {"skin": -1}, {"skin": 1.5}, {"skin": True}, {"hat": None}):
                r = await self.ack(a, **bad)
                self.assertEqual((r["ok"], r["reason"]), (False, "invalid"), bad)
            await asyncio.sleep(0)  # invalid ones do not use the rate budget
            await send(a, "look", look="skin=2")
            self.assertFalse((await until(a, "look_ack"))["ok"])
            await send(a, "look", look=[1, 2])
            self.assertFalse((await until(a, "look_ack"))["ok"])
            ok = await self.ack(a, skin=3, secret="x")
            self.assertTrue(ok["ok"])
            self.assertEqual(ok["look"]["skin"], 3)
            self.assertNotIn("secret", ok["look"])
            self.assertEqual(member(await until(a, "state", lambda s: member(s, uid).get("look", {}).get("skin") == 3), uid)["look"]["skin"], 3)

    async def test_member_look_persists_across_reconnect_and_restart(self):
        async with TestServer() as server:
            async with server.client() as a:
                await send(a, "join", token=await server.ticket())
                uid = (await until(a, "welcome"))["id"]
                self.assertTrue((await self.ack(a, **GOOD))["ok"])
                row = member(await until(a, "state"), uid)
                self.assertEqual(row["look"], GOOD)
            await asyncio.sleep(3.2)  # ticket issuance cooldown
            async with server.client() as b:
                await send(b, "join", token=await server.ticket())
                w = await until(b, "welcome")
                self.assertEqual(w["look"], GOOD)
                state = await until(b, "state")
                self.assertEqual(member(state, w["id"])["look"], GOOD)
                row = member(state, w["id"])
                # public row carries the look but never the private profile fields
                for private in ("profile", "money", "inventory", "uid", "token", "email"):
                    self.assertNotIn(private, row)
            await server.stop()
            await server.start()
            await asyncio.sleep(3.2)
            async with server.client() as c:
                await send(c, "join", token=await server.ticket())
                self.assertEqual((await until(c, "welcome"))["look"], GOOD)
            log = server.log.read_text(errors="replace")
            self.assertNotIn("skin", log)    # looks are never logged


if __name__ == "__main__":
    unittest.main(verbosity=2)
