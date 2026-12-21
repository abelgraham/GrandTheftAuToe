"""Six stars, police corks, gt/muscle handling, knock-down fields, shove/emote and walk-in walls.
Reuses the fake-clock harness of test_roam (no sockets)."""
import math
from pathlib import Path
import types
import unittest

import serve
import test_roam
from test_roam import DT


class Parity(test_roam.Roam):
    pass


for _name in [n for n in dir(test_roam.Roam) if n.startswith("test_")]:
    setattr(Parity, _name, None)   # harness only; test_roam runs its own cases


def kinds(events, kind):
    return [e for e in events if e["type"] == kind]


class Wanted(Parity):
    def test_crime_caps_and_top_stars_come_one_at_a_time(self):
        a = self.add("Aaa", -10, 0)
        self.room.crime(a, "melee")
        self.assertEqual(a.heat, 1)
        for _ in range(5):
            self.clock.t += 10
            self.room.crime(a, "melee")
        self.assertEqual(a.heat, 3, "fists stop at 3")
        for _ in range(5):
            self.clock.t += 10
            self.room.crime(a, "car")
        self.assertEqual(a.heat, 4)
        self.clock.t += 10
        self.room.crime(a, "officer")
        self.assertEqual(a.heat, 5)
        self.room.crime(a, "officer")
        self.assertEqual(a.heat, 5, "too soon for another star")
        self.clock.t += serve.HEAT_STEP_SECONDS
        self.room.crime(a, "officer")
        self.assertEqual((a.heat, a.body["heat"]), (6, 6))

    def test_high_stars_fade_faster_and_reach_zero(self):
        self.room.officer_count = 0
        a = self.add("Aaa", -10, 0)
        a.wanted = 6.
        self.run_ticks(int(serve.HEAT_DECAY_HIGH/DT)+2)
        self.assertEqual(a.heat, 5)
        self.run_ticks(int((2*serve.HEAT_DECAY_HIGH+3*serve.HEAT_DECAY_SECONDS)/DT)+10)
        self.assertEqual(a.heat, 0)

    def test_reinforcements_stay_capped(self):
        players = [self.add("P%02d" % i, -40+i*5, 7) for i in range(12)]
        for p in players:
            p.wanted, p.invuln_until = 6., 1e9
        for _ in range(8):
            self.room.reinforce_t = 0
            self.run_ticks(1)
        self.assertLessEqual(len(self.room.officers), serve.OFFICERS_MAX)

    def officer_at(self, player, distance=6.):
        o = self.room.new_officer(player.body["x"]+distance, player.body["z"], target=player.body["id"])
        return o

    def test_police_corks_need_four_stars_and_third_hit_arrests(self):
        a = self.add("Aaa", -10, 0)
        o = self.officer_at(a)
        a.wanted = 3.
        self.assertFalse(self.room.police_fire(o, a, 6., self.clock.t))
        self.assertEqual(a.hp, serve.MAX_HP)
        a.wanted = 4.
        self.events(a)
        a.body["speed"] = 8.                        # sprinting: a miss
        self.room.police_fire(o, a, 6., self.clock.t)
        self.assertEqual(a.hp, serve.MAX_HP)
        self.assertFalse(kinds(self.events(a), "officer_shot")[0]["hit"])
        a.body["speed"] = 0.
        for n in range(serve.POLICE_HITS):
            self.clock.t += serve.POLICE_FIRE_COOLDOWN+.1
            arrested = self.room.police_fire(o, a, 6., self.clock.t)
        self.assertTrue(arrested)
        ev = self.events(a)
        self.assertTrue(kinds(ev, "arrest"))
        self.assertEqual([e["src"] for e in kinds(ev, "hit")], ["police", "police"])
        self.assertEqual(a.heat, 0)

    def test_police_corks_never_down(self):
        a = self.add("Aaa", -10, 0)
        a.wanted, a.hp = 5., 2
        self.room.police_fire(self.officer_at(a), a, 6., self.clock.t)
        self.assertEqual(a.hp, 1)
        self.assertFalse(a.down)


class Cars(Parity):
    def drive(self, car_id, ticks, x=0., z=-1., jump=False, at=(-300., 0.), yaw=math.pi/2, speed=0.):
        a = self.add("Drv%d" % self.room.next_id, *at)
        car = self.room.cars[car_id]
        car.update(x=at[0], z=at[1], yaw=yaw, speed=speed, driver=a.body["id"])
        a.body["car"] = car_id
        top, drifted = 0., False
        for _ in range(ticks):
            self.room.handle(a, dict(type="input", x=x, z=z, run=False, jump=jump))
            self.clock.t += DT
            a.step(self.room.cars, DT)
            top = max(top, car["speed"])
            drifted = drifted or bool(car["drift"])
        return a, car, top, drifted

    def test_styles_and_snapshot_fields(self):
        self.assertEqual({c["style"] for i, c in self.room.cars.items() if i in (2, 5)}, {"gt", "muscle"})
        for c in self.room.cars.values():
            self.assertTrue({"style", "slip", "drift"} <= set(c))

    def test_supercars_are_faster_but_bounded(self):
        # Hwy 23 heading west (yaw pi/2 faces -x)
        _, _, sedan, _ = self.drive(1, 60, at=(-105., 0.))
        _, _, gt, _ = self.drive(2, 60, at=(-105., 3.))
        self.assertGreater(gt, sedan+3)
        self.assertLessEqual(gt, serve.SUPER["gt"]["max"]+.01)

    def test_handbrake_drifts_only_supercars(self):
        for car_id, expected in ((5, True), (1, False)):
            a, car, _, drifted = self.drive(car_id, 8, x=1., jump=True, at=(-200., 0.), speed=20.)
            self.assertEqual(drifted, expected, car_id)
            self.assertEqual(abs(car["slip"]) > 1., expected, car["slip"])
            self.room.players.clear()

    def test_supercar_stops_at_walls_and_exit_clears_slip(self):
        a, car, _, _ = self.drive(2, 100, at=(-300., 0.), yaw=0.)
        self.assertTrue(serve.clear_car(car["x"], car["z"], car["yaw"]))
        self.run_ticks(60)
        car.update(speed=0., slip=0.)
        a.last_action = 0
        car["slip"] = 5.
        self.room.interact(a)
        self.assertEqual(a.body["car"], car["id"], "cannot bail out of a slide")
        car["slip"] = 0.
        self.clock.t += 1
        self.room.interact(a)
        self.assertEqual((a.body["car"], car["drift"], car["slip"]), (0, 0, 0.))


class Traffic(Parity):
    def setUp(self):
        super().setUp()
        self.room.users.db.close()
        args = types.SimpleNamespace(data=Path(self.tmp.name)/"private", limit=16, tick=30,
                                     admin=[], respawn_delay=2., traffic=8, parked=4)
        self.room = serve.Room(args)

    def test_counts_and_placement(self):
        self.assertEqual(len(self.room.cars), 8+8+4)
        self.assertTrue(all(serve.clear_car(c["x"], c["z"], c["yaw"]) for c in self.room.cars.values()))

    def test_traffic_drives_its_lanes_for_a_minute(self):
        self.room.officer_count = 0
        self.add("Idle", 100, 80)
        start = [i for i, c in self.room.cars.items() if c["ai"]]
        travel = dict.fromkeys(start, 0.)
        dt = 1/30
        for _ in range(1800):
            before = {i: (self.room.cars[i]["x"], self.room.cars[i]["z"]) for i in start}
            self.clock.t += dt
            self.room.tick(dt)
            for i, b in before.items():
                c = self.room.cars[i]
                step = math.dist(b, (c["x"], c["z"]))
                travel[i] += step if step < 2 else 0
                self.assertTrue(serve.clear_car(c["x"], c["z"], c["yaw"]), (i, c))
        self.assertGreater(min(travel.values()), 150., travel)

    def test_traffic_stops_for_a_person(self):
        self.room.officer_count = 0
        car = self.room.cars[serve.TRAFFIC_ID]
        fx, fz = serve.heading(car["yaw"])
        b = self.add("Ped", car["x"]+fx*8, car["z"]+fz*8)
        self.run_ticks(60)
        self.assertEqual((car["speed"], b.hp), (0., serve.MAX_HP))

    def test_carjack_and_parked_theft_are_crimes_once(self):
        car = self.room.cars[serve.TRAFFIC_ID]
        a = self.add("Aaa", car["x"]+2, car["z"]+2)
        self.room.interact(a)
        self.assertEqual((a.body["car"], car["ai"], car["driver"]), (car["id"], 0, a.body["id"]))
        self.assertEqual(a.heat, 2)
        ev = kinds(self.events(a), "carjack")[0]
        self.assertEqual((ev["kind"], ev["car"]), ("traffic", car["id"]))
        parked = self.room.cars[serve.PARKED_ID]
        b = self.add("Bbb", parked["x"], parked["z"]+2)
        self.room.interact(b)
        self.assertEqual((b.heat, parked["parked"]), (1, 0))
        self.clock.t += 1
        self.room.interact(b)
        self.clock.t += 1
        self.room.interact(b)
        self.assertEqual(b.heat, 1, "getting back into the same car is no new crime")

    def test_fleet_cars_stay_free_and_abandoned_cars_recycle(self):
        a = self.add("Aaa", -3, -1)
        self.room.interact(a)
        self.assertEqual((a.body["car"] != 0, a.heat), (True, 0))
        self.room.players.clear()
        parked = self.room.cars[serve.PARKED_ID]
        self.room.side[parked["id"]]["taken"] = True
        parked.update(x=0., z=30., parked=0)
        self.add("Far", 200, 80)
        self.room.step_traffic(serve.CAR_RECYCLE+1, self.clock.t)
        self.assertEqual((parked["parked"], parked["x"]), (1, serve.PARKED_SPOTS[0][0]))

    def test_snapshot_rows_omit_zero_optional_fields(self):
        row = serve.wire_car(self.room.cars[1])
        self.assertIn("style", row)
        self.assertFalse(set(serve.CAR_OPTIONAL) & set(row))
        self.assertEqual(serve.wire_car(self.room.cars[serve.PARKED_ID])["parked"], 1)


class Reactions(Parity):
    def hit_with_car(self, speed):
        self.room.officer_count = 0
        a, b = self.add("Drv", -200, 3), self.add("Vic", -205.5, 0)
        car = self.room.cars[1]
        car.update(x=-201, z=0, yaw=math.pi/2, speed=speed, driver=a.body["id"])
        a.body.update(car=1, x=-201, z=0)
        for _ in range(30):
            self.room.handle(a, dict(type="input", x=0, z=-speed/23, run=False, jump=False))
            self.run_ticks(1)
        return self.events(b)

    def test_fast_hit_is_a_knockdown_with_velocity(self):
        hit = kinds(self.hit_with_car(15.), "hit")[0]
        self.assertEqual((hit["knock"], hit["car"], hit["src"]), (2, 1, "car"))
        self.assertLess(hit["kx"], 0)
        self.assertLessEqual(math.hypot(hit["kx"], hit["kz"]), serve.KNOCK_MAX+.01)

    def test_slow_hit_only_bumps(self):
        ev = self.hit_with_car(3.)
        self.assertFalse(kinds(ev, "hit"))
        self.assertTrue(kinds(ev, "bump"))

    def test_shove_pushes_without_damage_and_cools_down(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -10, -1.2)
        self.events(b)
        self.room.handle(a, dict(type="shove"))
        self.assertEqual((b.hp, a.heat), (serve.MAX_HP, 0))
        self.assertLess(b.kick[1], 0)
        self.assertEqual(kinds(self.events(b), "shove")[0]["vid"], b.body["id"])
        self.clock.t += serve.SHOVE_COOLDOWN+.1
        self.room.shove(a)
        self.assertFalse(kinds(self.events(b), "shove"), "victim is protected for a moment")

    def test_emotes_are_validated_limited_and_local(self):
        a, b, far = self.add("Aaa", -10, 0), self.add("Bbb", -5, 0), self.add("Ccc", 80, 0)
        for bad in (None, 3, "dance", ["taunt"], {"a": 1}):
            self.room.handle(a, dict(type="emote", kind=bad))
        self.assertFalse(self.events(b))
        for _ in range(10):
            self.room.handle(a, dict(type="emote", kind="taunt"))
        self.assertEqual(len(kinds(self.events(b), "emote")), serve.EMOTE_LIMIT[0])
        self.assertFalse(self.events(far))
        a.muted = True
        self.clock.t += 10
        self.room.emote(a, "wave")
        self.assertFalse(self.events(b))


class WalkIns(unittest.TestCase):
    def test_a_building_has_a_doorway_and_a_hollow_inside(self):
        # the Credit Union lot: solid for story-only heist layouts, a walk-in shell online
        self.assertTrue(serve.WALK_INS)
        self.assertTrue(serve.clear(-45, -41), "inside is walkable")
        self.assertFalse(serve.clear(-54.9, -41), "side wall is solid")

    def test_grid_matches_a_full_scan(self):
        for i in range(-560, 256, 7):
            for j in range(-95, 95, 7):
                x, z, r = i+.3, j+.6, serve.PLAYER_R
                slow = not any(a-r < x < c+r and b-r < z < d+r for a, b, c, d in serve.MAP)
                fast = not any(a-r < x < c+r and b-r < z < d+r for a, b, c, d in serve.BOXES.near(x-r, z-r, x+r, z+r))
                self.assertEqual(slow, fast)


if __name__ == "__main__":
    unittest.main()
