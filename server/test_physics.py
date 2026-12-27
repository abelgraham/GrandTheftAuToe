"""Story physics on the server: wall crashes, the windshield, bailing out, knock-downs, wrecks."""
import json
import math
import tempfile
import types
import unittest
from pathlib import Path

import serve

DT = 1/30


class Clock:
    def __init__(self):
        self.t = 1000.

    def __call__(self):
        return self.t


class Physics(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clock, self.real = Clock(), serve.CLOCK
        serve.CLOCK = self.clock
        # open ground is a test's own business: one wall across a long empty stretch
        self.boxes = serve.BOXES
        serve.BOXES = serve.Grid([(-330., -40., -320., 40.)])
        args = types.SimpleNamespace(data=Path(self.tmp.name)/"private", limit=16, tick=30, admin=[],
                                     respawn_delay=2., officers=0)
        self.room = serve.Room(args)
        for car in self.room.cars.values():
            car.update(x=-100.-car["id"]*8, z=60.)

    def tearDown(self):
        serve.CLOCK, serve.BOXES = self.real, self.boxes
        self.room.users.db.close()
        self.tmp.cleanup()

    def add(self, name, x, z):
        pid = self.room.next_id
        self.room.next_id += 1
        pl = serve.Player(pid, dict(name=name, guest=True, profile={}), 0)
        pl.body.update(x=x, z=z)
        self.room.players[pid] = pl
        return pl

    def driving(self, speed, x=-300., z=0.):
        """A car heading -x (yaw pi/2), so the wall at x=-320 is dead ahead."""
        a = self.add("Drv%d" % self.room.next_id, x, z)
        car = self.room.cars[1]
        car.update(x=x, z=z, yaw=math.pi/2, speed=speed, driver=a.body["id"], slip=0.)
        a.body["car"] = 1
        return a, car

    def run_for(self, seconds, player=None, **cmd):
        for _ in range(int(seconds/DT)):
            if player:
                self.room.handle(player, dict(dict(type="input", x=0, z=0, run=False, jump=False), **cmd))
            self.clock.t += DT
            self.room.tick(DT)

    def events(self, player, kind):
        out = []
        while not player.out.empty():
            out.append(json.loads(player.out.get_nowait()))
        return [e for e in out if e["type"] == kind]

    def test_gentle_wall_contact_is_free(self):
        a, car = self.driving(3., x=-316.)
        self.run_for(2, a)
        self.assertEqual((a.hp, car.get("dmg", 0)), (serve.MAX_HP, 0))

    def test_wall_crash_dents_the_nose_and_hurts_the_driver(self):
        a, car = self.driving(17., x=-314.)
        self.run_for(1, a, z=-1)
        self.assertLess(a.hp, serve.MAX_HP)
        self.assertEqual(a.body["car"], 1, "below the windshield speed")
        self.assertGreater(car["dmg"], 30)
        hit = self.room.wrecks[1]["hits"][0]
        self.assertLess(hit[1], -2., "front end")
        self.assertGreater(hit[2], 14.)
        self.assertIn("dmg", serve.wire_car(car))

    def test_hard_head_on_goes_through_the_windshield(self):
        a, car = self.driving(23., x=-310.)
        self.run_for(.6, a, z=-1)
        self.assertEqual((a.body["car"], car["driver"], a.body.get("tumble")), (0, 0, 1))
        self.assertTrue(serve.MAX_HP-serve.EJECT_DAMAGE_MAX <= a.hp < 70)
        self.assertTrue(serve.clear(a.body["x"], a.body["z"]))
        seen = []
        while not a.out.empty():
            seen.append(json.loads(a.out.get_nowait()))
        self.assertEqual([e["kind"] for e in seen if e["type"] == "tumble"], ["eject"])
        self.assertTrue([e for e in seen if e["type"] == "crash"])
        self.run_for(3, a, x=1)
        self.assertFalse(a.tumbling)
        self.assertNotIn("tumble", a.body)
        self.assertGreater(a.body["x"], -320., "never through the wall")

    def test_reversing_into_a_wall_never_ejects(self):
        a, car = self.driving(-23., x=-314.)
        car["yaw"] = -math.pi/2 % math.tau     # facing +x, sliding backwards into the wall
        self.run_for(.6, a)
        self.assertEqual(a.body["car"], 1)

    def test_bail_out_at_speed_hurts_and_the_car_rolls_on(self):
        a, car = self.driving(15., x=-200.)
        self.room.interact(a)
        self.assertEqual((a.body["car"], car["driver"], a.body["tumble"]), (0, 0, 1))
        self.assertEqual(a.hp, serve.MAX_HP-round((15-6)*2.6+6))
        self.assertEqual(self.events(a, "tumble")[0]["kind"], "bail")
        self.clock.t += 1
        self.room.interact(a)
        self.assertEqual(a.body["car"], 0, "no climbing back in mid tumble")
        x = car["x"]
        self.run_for(8)
        self.assertLess(car["x"], x-10)
        self.assertEqual((car["speed"], self.room.rolling), (0., {}))
        self.assertFalse(a.tumbling)

    def test_slow_exit_is_a_plain_step_out(self):
        a, car = self.driving(5., x=-200.)
        self.room.interact(a)
        self.assertEqual((a.body["car"], a.hp, a.tumbling), (0, serve.MAX_HP, False))

    def test_thrown_player_cannot_act(self):
        a, car = self.driving(15., x=-200.)
        self.room.interact(a)
        self.room.equip(a, True)
        self.assertFalse(a.armed)
        x = a.body["x"]
        self.run_for(.3, a, x=1, jump=True)
        self.assertLess(a.body["x"], x, "momentum wins over input")

    def test_fast_car_floors_a_person_but_not_twice_running(self):
        a, car = self.driving(20., x=-200.)
        b = self.add("Vic", -206., 0.)
        self.run_for(.5, a, z=-1)
        self.assertEqual(self.events(b, "tumble")[0]["kind"], "hit")
        self.run_for(1.8)
        self.assertFalse(b.tumbling)
        car.update(x=-200., z=0., speed=20.)
        b.body.update(x=-206., z=0.)
        b.invuln_until = 0.
        self.run_for(.5, a, z=-1)
        self.assertFalse(self.events(b, "tumble"), "a moment's grace after getting up")

    def test_wrecks_are_bounded_and_repaired_when_nobody_is_near(self):
        car = self.room.cars[1]
        for _ in range(10):
            self.clock.t += 1
            self.room.dent(car, 0., -2.3, 30.)
        self.assertEqual((car["dmg"], len(self.room.wrecks[1]["hits"])), (100, serve.WRECK_HITS))
        self.assertFalse(self.room.dent(car, 0., -2.3, 2.), "too soft")
        near = self.add("Near", car["x"]+3, car["z"])
        self.run_for(.1)
        self.clock.t += serve.REPAIR_AFTER+1
        self.run_for(.1)
        self.assertIn("dmg", car)
        near.body.update(x=200., z=-80.)
        self.run_for(.1)
        self.assertNotIn("dmg", car)
        self.assertEqual(self.room.wrecks, {})

    def test_down_and_respawn_clear_the_tumble(self):
        a, car = self.driving(23., x=-310.)
        a.hp = 10
        self.run_for(.6, a, z=-1)
        self.assertTrue(a.down)
        self.run_for(3)
        self.assertEqual((a.down, a.tumbling, a.hp), (False, False, serve.MAX_HP))


if __name__ == "__main__":
    unittest.main()
