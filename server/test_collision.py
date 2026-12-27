"""Collision alignment, contacts and damage rules. Run with python3 -I server/test_collision.py.

Simulation tests drive Room.tick() directly with a fake clock (no sockets, private temp data dir).
Alignment tests read scripts/world/world_builder.gd (read-only) and, when a Godot binary is found
(GODOT env var or the default install path), re-export the footprints headless and diff server/map.json.
"""
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import types
import unittest

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
import serve  # noqa: E402

GODOT = Path(os.environ.get("GODOT", "/home/ag/.var/app/io.github.MakovWait.Godots/data/godot/app_userdata/"
                            "Godots/versions/Godot_v4_8-stable_linux_x86_64/Godot_v4.8-stable_linux.x86_64"))
BUILDER = (ROOT / "scripts/world/world_builder.gd").read_text()
DT = 1/20


class Clock:
    t = 100.

    def __call__(self):
        return self.t


class Alignment(unittest.TestCase):
    def test_world_limits_match_town_layout(self):
        layout = (ROOT / "scripts/core/town_layout.gd").read_text()
        const = lambda n: float(re.search(rf"const {n} := (-?[\d.]+)", layout).group(1))
        # walls are 6 m thick boxes centred 3 m outside TownLayout.X_MAX / Z_MIN / Z_MAX
        self.assertEqual(serve.WORLD_X1, const("X_MAX"))
        self.assertEqual(serve.WORLD_X0, const("X_MIN"))
        self.assertEqual(serve.WORLD_Z0, const("Z_MIN")+3)
        self.assertEqual(serve.WORLD_Z1, const("Z_MAX")-3)
        for name, mine in (("RIVER_X0", serve.RIVER_X0), ("RIVER_X1", serve.RIVER_X1),
                           ("SOUTH_RIVER_Z", serve.SOUTH_RIVER_Z), ("Z_MIN", serve.RIVER_Z_MIN),
                           ("BRIDGE_HALF_W", serve.BRIDGE_HALF_W)):
            self.assertEqual(mine, const(name), name)
        self.assertEqual(list(serve.BRIDGE_Z), [float(v) for v in re.search(r"BRIDGE_Z := \[(.*?)\]", layout).group(1).split(",")])
        # boundary walls exist in the footprints at exactly the server limits
        # no east wall since the road to Sky Central opened: the server limit alone holds online players (checked below)
        self.assertTrue(any(abs(b[2]-serve.WORLD_X0) < .01 for b in serve.MAP), "west wall")
        self.assertTrue(any(abs(b[1]-serve.WORLD_Z1) < .01 for b in serve.MAP), "south wall")
        self.assertTrue(any(abs(b[3]-serve.WORLD_Z0) < .01 for b in serve.MAP), "north wall")
        self.assertTrue(any(abs(b[1]-68.45) < .01 for b in serve.MAP), "old south railing")
        # nobody can stand on any outer edge, but the edge is reachable
        self.assertFalse(serve.clear(serve.WORLD_X1-.2, 30))
        self.assertTrue(serve.clear(serve.WORLD_X1-serve.PLAYER_R-.03, 30))

    @unittest.skipUnless(GODOT.exists(), "no Godot binary")
    def test_water_check_matches_town_layout_on_grid(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = dict(os.environ, XDG_DATA_HOME=tmp, HOME=tmp)
            out = subprocess.run([GODOT, "--headless", "--path", ROOT, "-s", "tests/online_water_probe.gd"],
                                 env=env, capture_output=True, text=True, timeout=100).stdout
        rows = json.loads(next(l for l in out.splitlines() if l.startswith("WATERGRID ")).split(" ", 1)[1])
        self.assertGreater(len(rows), 10000)
        self.assertGreater(sum(r[2] for r in rows), 500)  # the grid really contains water
        for x, z, water, bridge in rows:
            self.assertEqual(int(serve.in_water(x, z)), water, f"in_water({x},{z})")
            self.assertEqual(int(serve.on_bridge(x, z)), bridge, f"on_bridge({x},{z})")

    def test_water_blocks_everything_except_bridge_decks(self):
        self.assertFalse(serve.clear(137, 30))            # mid-river, off any deck
        self.assertFalse(serve.clear(137, -30))
        self.assertFalse(serve.clear(100, 80))            # south strip
        self.assertFalse(serve.in_water(137, 0) or serve.in_water(137, -60))
        for bz in serve.BRIDGE_Z:
            for x in range(118, 157, 2):
                self.assertTrue(serve.clear(x, bz), f"deck {x},{bz}")
                self.assertTrue(serve.clear_car(x, bz, math.pi/2), f"deck car {x},{bz}")
            # rails stop sideways walks off a deck at both edges
            self.assertFalse(serve.clear(137, bz+6.3+serve.PLAYER_R-.05))
            self.assertFalse(serve.clear(137, bz-6.3-serve.PLAYER_R+.05))
        # even with the railing footprints removed the water check alone keeps people out of the river
        solo = serve.MAP[:]
        serve.MAP[:] = []
        try:
            self.assertFalse(serve.clear(137, 20))
            self.assertFalse(serve.clear_car(137, -30, 0.))
            self.assertTrue(serve.clear(137, 0))
        finally:
            serve.MAP[:] = solo

    def test_road_and_bridge_corridors_are_free_of_footprints(self):
        def blocked(x0, x1, z0, z1):
            return [b for b in serve.MAP if b[0] < x1 and b[2] > x0 and b[1] < z1 and b[3] > z0]
        for rz in (0.0, -60.0):   # both east roads: old district edge, across the deck, to the dead end
            self.assertEqual(blocked(95, 230, rz-1, rz+1), [], f"east road z={rz}")
            self.assertEqual(blocked(117, 157, rz-1, rz+1), [], f"bridge z={rz}")
            x = 95.0
            while x <= 230:
                self.assertTrue(serve.clear_car(x, rz, math.pi/2), f"car on east road z={rz} x={x}")
                x += 2
        self.assertEqual(blocked(185, 187, -92, 62), [], "Benton Drive centre line")
        z = -90.0
        while z <= 60:
            self.assertTrue(serve.clear_car(186, z, 0.), f"car on Benton Drive z={z}")
            z += 2

    def test_literal_buildings_are_solid_footprints(self):
        specs = [tuple(map(float, m)) for m in re.findall(
            r"_building\((-?\d+), (-?\d+), (\d+), \d+, (\d+),", BUILDER)]
        specs += [(a, b, w, d) for a, b, w, _h, d in
                  (tuple(map(float, m)) for m in re.findall(r"\[(-?\d+), (-?\d+), (\d+), (\d+), (\d+)\]", BUILDER))]
        self.assertGreaterEqual(len(specs), 20)
        for cx, cz, w, d in specs:
            want = (cx-w/2, cz-d/2, cx+w/2, cz+d/2)
            # either still one solid box, or walk-in: walls with one doorway in the front
            solid = any(all(abs(x-y) < .01 for x, y in zip(want, b)) for b in serve.MAP)
            walls = sum(not serve.clear(x, z, .05) for x, z in (
                (cx-w/2+.1, cz), (cx+w/2-.1, cz), (cx, cz-d/2+.1), (cx, cz+d/2-.1)))
            self.assertTrue(solid or walls >= 3, f"building {cx},{cz} {w}x{d} missing from server/map.json")

    def test_edges_are_walkable_up_to_player_radius(self):
        box = next(b for b in serve.MAP if b[2]-b[0] > 20 and b[3]-b[1] > 8 and -60 < b[0] and b[2] < 60)
        cx = (box[0]+box[2])/2
        cz = (box[1]+box[3])/2
        self.assertTrue(serve.clear(box[0]-serve.PLAYER_R-.03, cz))
        self.assertFalse(serve.clear(box[0]-serve.PLAYER_R+.03, cz))
        self.assertTrue(serve.clear(cx, box[3]+serve.PLAYER_R+.03))

    def test_spawns_and_car_starts_are_clear_of_scenery(self):
        for slot in range(16):
            self.assertTrue(serve.clear(-3+2*(slot % 4), slot//4*1.25), f"join slot {slot}")
        for pt in serve.RESPAWN_POINTS:
            self.assertTrue(serve.clear(*pt), f"respawn {pt}")
        for x, z in [(-3, -3), (3, -10), (-14, 2), (14, -2), (60, 3), (-60, 3), (0, -60), (0, 60)]:
            self.assertTrue(serve.clear_car(x, z, 0.), f"car start {x},{z}")
        # the two main streets stay drivable end to end (no new prop blocks a lane)
        for t in range(-80, 61, 2):
            self.assertTrue(serve.clear_car(t, 0, math.pi/2), f"E-W street at x={t}")
            self.assertTrue(serve.clear_car(0, t, 0.), f"N-S street at z={t}")

    @unittest.skipUnless(GODOT.exists(), "no Godot binary")
    def test_rockville_is_walkable_and_stoneys_is_solid(self):
        # Hwy 23 West from the old edge to Main Street, Main Street, Cross Street: open for people and cars
        for x in range(-90, -530, -10):
            z = 0. if x > -320 else 24.
            self.assertTrue(serve.clear(x, z, serve.PLAYER_R), (x, z))
        self.assertTrue(serve.clear(-440, 40, serve.PLAYER_R) and serve.clear(-440, -30, serve.PLAYER_R), "Cross Street")
        self.assertTrue(serve.clear_car(-440., 24., math.pi/2) and serve.clear_car(-200., 0., math.pi/2))
        # Stoney's: solid shell with one 2.8 m door gap facing west onto Cross Street, interior is walkable by design of the shell
        self.assertFalse(serve.clear(-413.2, 11.45, serve.PLAYER_R), "south wall")
        self.assertFalse(serve.clear(-419.85, 2., serve.PLAYER_R), "front wall beside the door")
        self.assertTrue(serve.clear(-420., 6., serve.PLAYER_R) and serve.clear(-413.2, 6., serve.PLAYER_R), "door gap and the room inside")
        self.assertTrue(serve.clear(-421.5, 6., serve.PLAYER_R), "parking lot in front of the door")
        # world limits
        self.assertFalse(serve.clear(serve.WORLD_X0-.2, 24.))
        # the old Sauk Rapids Stoney's site is a vacant storefront now: solid, and Benton Drive is still open
        self.assertTrue(serve.clear(186., -34., serve.PLAYER_R))

    def test_map_json_matches_fresh_export(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)/"map.json"
            env = dict(os.environ, XDG_DATA_HOME=tmp, HOME=tmp)
            subprocess.run([GODOT, "--headless", "--path", ROOT, "-s", "server/map.gd", "--", out],
                           env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=100)
            fresh = json.loads(out.read_text())
        self.assertEqual(len(fresh), len(serve.MAP), "world_builder.gd changed: re-export server/map.json")
        for a, b in zip(fresh, serve.MAP):
            for x, y in zip(a, b):
                self.assertAlmostEqual(x, y, delta=.01)


class World(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clock = Clock()
        self.real_clock = serve.CLOCK
        serve.CLOCK = self.clock
        args = types.SimpleNamespace(data=Path(self.tmp.name)/"private", limit=16, tick=20, admin=[],
                                     respawn_delay=2.)
        self.room = serve.Room(args)

    def tearDown(self):
        serve.CLOCK = self.real_clock
        self.room.users.db.close()
        self.tmp.cleanup()

    def add(self, name, x, z, yaw=0.):
        pid = self.room.next_id
        self.room.next_id += 1
        pl = serve.Player(pid, dict(name=name, guest=True, profile={}), 0)
        pl.body.update(x=x, z=z, yaw=yaw)
        self.room.players[pid] = pl
        return pl

    def run_ticks(self, n, cmd=None):
        for _ in range(n):
            self.clock.t += DT
            for pl, c in (cmd or {}).items():
                pl.control = dict(c, run=c.get("run", False), jump=False)
                pl.last_input = self.clock.t
            self.room.tick(DT)

    def events(self, pl):
        out = []
        while not pl.out.empty():
            out.append(json.loads(pl.out.get_nowait()))
        return out

    def drive(self, pl, car_id, x, z, yaw=0.):
        c = self.room.cars[car_id]
        c.update(x=x, z=z, yaw=yaw, driver=pl.body["id"], speed=0.)
        pl.body.update(car=car_id, x=x, z=z, yaw=yaw)
        return c

    def test_people_cannot_overlap_or_cross(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -8, 0)
        for _ in range(60):
            self.run_ticks(1, {a: dict(x=1, z=0, run=True), b: dict(x=-1, z=0, run=True)})
            self.assertGreater(math.hypot(a.body["x"]-b.body["x"], a.body["z"]-b.body["z"]), 2*serve.PLAYER_R-.05)
            self.assertLess(a.body["x"], b.body["x"])

    def test_sprinting_cheat_does_not_tunnel_through_person(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -9, 0)
        a.cheats.add("sprint")
        for _ in range(30):
            self.run_ticks(1, {a: dict(x=1, z=0, run=True)})
            self.assertLess(a.body["x"], b.body["x"] + .01)

    def test_parked_car_is_solid_for_people(self):
        a = self.add("Aaa", -3, 6)
        self.room.cars[1].update(x=-3, z=0, yaw=0.)
        for _ in range(80):
            self.run_ticks(1, {a: dict(x=0, z=-1)})
        depth = serve.penetration(serve.car_circles(-3, 0, 0.), serve.CAR_R, ((a.body["x"], a.body["z"]),), serve.PLAYER_R)[0]
        self.assertLessEqual(depth, .05)
        self.assertGreater(a.body["z"], 0)
        self.assertEqual(a.hp, serve.MAX_HP)

    def test_fast_car_damages_once_and_bounds_knockback(self):
        driver, victim = self.add("Drv", 0, 30), self.add("Vic", 0, 0)
        car = self.drive(driver, 2, 0, 30)   # forward is -z, toward the victim
        car["speed"] = 23.
        hits = []
        for _ in range(40):
            self.run_ticks(1, {driver: dict(x=0, z=-1)})
            hits += [e for e in self.events(victim) if e["type"] == "hit"]
            self.assertLessEqual(math.hypot(*victim.kick), serve.KNOCK_MAX+1e-6)
            self.assertLess(victim.body["y"], 1.)   # a hard hit lifts them off their feet, a little
        self.assertEqual(victim.body["y"], .07)
        self.assertEqual(len(hits), 1, hits)
        self.assertEqual((hits[0]["src"], hits[0]["by"]), ("car", driver.body["id"]))
        self.assertEqual(victim.hp, serve.MAX_HP-hits[0]["dmg"])
        self.assertTrue(20 < hits[0]["dmg"] <= serve.CAR_HIT_MAX)
        self.assertEqual(driver.hp, serve.MAX_HP)

    def test_car_cannot_tunnel_through_person_at_top_speed(self):
        driver, victim = self.add("Drv", 0, 30), self.add("Vic", 0, 0)
        self.drive(driver, 2, 0, 30)["speed"] = 36.   # 1.8 m per tick
        self.run_ticks(24, {driver: dict(x=0, z=-1)})
        self.assertLess(victim.hp, serve.MAX_HP)

    def test_slow_car_pushes_but_does_not_hurt(self):
        driver, victim = self.add("Drv", 0, 6), self.add("Vic", 0, 0)
        self.drive(driver, 2, 0, 6)["speed"] = 2.
        self.run_ticks(60, {driver: dict(x=0, z=0)})
        self.assertEqual(victim.hp, serve.MAX_HP)

    def test_car_hits_are_speed_scaled(self):
        dmg = []
        for speed in (5., 12., 23.):
            self.tearDown()
            self.setUp()
            driver, victim = self.add("Drv", 0, 16), self.add("Vic", 0, 0)
            self.drive(driver, 2, 0, 16)["speed"] = speed
            self.run_ticks(30, {driver: dict(x=0, z=-1)})
            dmg.append(serve.MAX_HP-victim.hp)
        self.assertTrue(0 < dmg[0] < dmg[1] < dmg[2], dmg)

    def test_cars_do_not_pass_through_each_other(self):
        d1, d2 = self.add("One", 0, 30), self.add("Two", 0, 0)
        c1, c2 = self.drive(d1, 1, 0, 30), self.drive(d2, 2, 0, 0)
        c1["speed"] = 30.
        for _ in range(30):
            self.run_ticks(1, {d1: dict(x=0, z=-1), d2: dict(x=0, z=0)})
            self.assertGreater(c1["z"] - c2["z"], 2.0)
        self.assertLess(d1.hp, serve.MAX_HP)
        self.assertLess(d2.hp, serve.MAX_HP)
        self.assertLessEqual(serve.MAX_HP-d2.hp, serve.CRASH_MAX)   # the one who was rammed
        self.assertEqual(d1.body["car"], 0, "30 m/s nose first: out through the windshield")

    def test_down_respawn_and_invulnerability(self):
        v = self.add("Vic", 0, 0)
        self.assertTrue(self.room.hurt(v, 60, "car", 9))
        self.clock.t += 1
        self.assertTrue(self.room.hurt(v, 60, "car", 9))
        self.assertTrue(v.down)
        kinds = [e["type"] for e in self.events(v)]
        for k in ("hit", "health", "down"):
            self.assertIn(k, kinds)
        self.assertEqual(v.body["down"], 1)
        self.run_ticks(5, {v: dict(x=1, z=0)})
        self.assertEqual(v.body["x"], 0)
        self.assertFalse(self.room.hurt(v, 10, "melee", 0))
        self.run_ticks(int(2.2/DT))
        self.assertIn("respawn", [e["type"] for e in self.events(v)])
        self.assertEqual((v.hp, v.down), (serve.MAX_HP, False))
        self.assertFalse(self.room.hurt(v, 10, "melee", 0))   # grace period
        self.run_ticks(int((serve.INVULN_SECONDS+.2)/DT))
        self.assertTrue(self.room.hurt(v, 10, "melee", 0))
        self.assertEqual(v.hp, serve.MAX_HP-10)

    def test_death_ejects_driver(self):
        d = self.add("Drv", 0, 0)
        car = self.drive(d, 3, 3, -10)
        self.room.hurt(d, 60, "crash")
        self.room.hurt(d, 60, "crash")
        self.assertTrue(d.down)
        self.assertEqual((car["driver"], d.body["car"]), (0, 0))

    def test_damage_is_clamped_and_never_client_supplied(self):
        v = self.add("Vic", 0, 0)
        self.room.hurt(v, 10**6, "car")
        self.assertEqual(v.hp, serve.MAX_HP-serve.CAR_HIT_MAX)
        for msg in ({"type": "input", "x": 0, "z": 0, "damage": 99, "hp": 1000},
                    {"type": "hit", "id": v.body["id"], "dmg": 99}, {"type": "health", "hp": 100}):
            self.room.handle(v, msg)
        self.assertEqual(v.hp, serve.MAX_HP-serve.CAR_HIT_MAX)

    def test_punch_reach_facing_cooldown(self):
        a = self.add("Aaa", 0, 0, yaw=0.)       # faces -z
        b, c = self.add("Bbb", 0, -1.2), self.add("Ccc", 0, 1.2)
        self.room.handle(a, {"type": "punch"})
        self.assertEqual((b.hp, c.hp), (serve.MAX_HP-serve.PUNCH_DAMAGE, serve.MAX_HP))
        self.room.handle(a, {"type": "punch"})   # cooldown
        self.assertEqual(b.hp, serve.MAX_HP-serve.PUNCH_DAMAGE)
        self.clock.t += 1
        b.body["z"] = -3                          # out of reach
        self.room.handle(a, {"type": "punch"})
        self.assertEqual(b.hp, serve.MAX_HP-serve.PUNCH_DAMAGE)

    def test_walls_stop_knocked_people_and_car_footprint_fits_streets(self):
        self.assertTrue(serve.clear_car(0, 0, 0.))
        self.assertFalse(serve.clear_car(-30, -14, 0.))
        v = self.add("Vic", -30, -8.3)
        v.kick = [0., -9.]
        self.run_ticks(40)
        self.assertTrue(serve.clear(v.body["x"], v.body["z"]))


if __name__ == "__main__":
    unittest.main(verbosity=2)
