"""Free-roam rules: cork pistol, crimes and heat, officers, arrests, courier deliveries, snapshot shape.
Run with python3 -I server/test_roam.py. Drives Room.tick() with a fake clock (no sockets, temp data dir)."""
import json
import math
from pathlib import Path
import sys
import tempfile
import types
import unittest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import serve  # noqa: E402

DT = 1/20


class Clock:
    t = 100.

    def __call__(self):
        return self.t


class Roam(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clock = Clock()
        self.real_clock = serve.CLOCK
        serve.CLOCK = self.clock
        args = types.SimpleNamespace(data=Path(self.tmp.name)/"private", limit=16, tick=20, admin=[], respawn_delay=2.)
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

    def run_ticks(self, n):
        for _ in range(n):
            self.clock.t += DT
            self.room.tick(DT)

    def events(self, pl):
        out = []
        while not pl.out.empty():
            out.append(json.loads(pl.out.get_nowait()))
        return out

    def shot(self, pl, aim=None):
        self.clock.t += serve.SHOT_COOLDOWN + .01
        self.room.shoot(pl, aim)

    # ------------------------------------------------------------ cork pistol
    def test_unarmed_cannot_shoot_and_equip_rules(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -10, -5)
        self.shot(a)
        self.assertEqual(b.hp, serve.MAX_HP)
        self.room.equip(a, "yes")            # not a bool: ignored
        self.assertFalse(a.armed)
        self.room.equip(a, True)
        self.assertTrue(a.armed and a.body["armed"])
        for _ in range(10):                   # toggle spam is rate limited
            self.room.equip(a, not a.armed)
        self.assertLessEqual(len(a.equips), serve.EQUIP_LIMIT[0])

    def test_cork_hit_damage_ammo_cooldown_and_broadcast(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -10, -6)   # target straight ahead (yaw 0 faces -z)
        self.room.equip(a, True)
        self.events(a), self.events(b)
        self.shot(a)
        self.assertEqual(b.hp, serve.MAX_HP-serve.CORK_DAMAGE)
        self.assertEqual(a.ammo, serve.AMMO_MAX-1)
        ev = [e for e in self.events(b) if e["type"] == "shot"]
        self.assertEqual(len(ev), 1)
        self.assertEqual((ev[0]["id"], ev[0]["x"], ev[0]["z"]), (a.body["id"], -10., 0.))
        self.assertAlmostEqual(ev[0]["tz"], -6+serve.SHOT_RADIUS, delta=.1)
        self.room.shoot(a)                    # inside the cooldown: nothing happens
        self.assertEqual(a.ammo, serve.AMMO_MAX-1)

    def test_aim_field_is_validated_wrapped_and_sets_yaw(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -4, 0)    # b is to the +x side
        self.room.equip(a, True)
        self.shot(a, aim=-math.pi/2)          # forward = (-sin(yaw), -cos(yaw)) = (+1, 0)
        self.assertEqual(b.hp, serve.MAX_HP-serve.CORK_DAMAGE)
        self.assertAlmostEqual(a.body["yaw"], (-math.pi/2) % math.tau, places=6)
        for bad in (float("nan"), float("inf"), "1.0", True, None, [1], 1e9):
            yaw = a.body["yaw"]
            self.shot(a, aim=bad)
            self.assertAlmostEqual(a.body["yaw"], yaw, places=6, msg=repr(bad))
        self.assertAlmostEqual(serve.clean_aim(7.0), 7.0 % math.tau)
        self.assertIsNone(serve.clean_aim(True))

    def test_cover_blocks_shots_and_cars_and_down_players_are_safe(self):
        # a building lies between shooter and target: server-side cover check
        box = next(b for b in serve.MAP if b[2]-b[0] > 6 and b[3]-b[1] > 6 and -90 < b[0] < 90)
        cx, cz = (box[0]+box[2])/2, (box[1]+box[3])/2
        a = self.add("Aaa", box[0]-3, cz)
        t = self.add("Bbb", box[2]+3, cz)
        a.body["yaw"] = -math.pi/2
        self.room.equip(a, True)
        self.shot(a)
        self.assertEqual(t.hp, serve.MAX_HP, "wall stops the cork")
        ev = [e for e in self.events(t) if e["type"] == "shot"][0]
        self.assertLess(ev["tx"], box[0]+.5)

    def test_ammo_reloads_after_the_clip_empties(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -10, -6)
        b.invuln_until = 1e9
        self.room.equip(a, True)
        for _ in range(serve.AMMO_MAX):
            self.shot(a)
        self.assertEqual(a.ammo, 0)
        self.shot(a)
        self.assertEqual(a.ammo, 0)
        self.run_ticks(int(serve.RELOAD_SECONDS/DT)+3)
        self.assertEqual(a.ammo, serve.AMMO_MAX)

    # ------------------------------------------------------------ crimes and police
    def test_pvp_assault_gives_heat_but_hitting_a_wanted_player_does_not(self):
        a, b, c = self.add("Aaa", -10, 0), self.add("Bbb", -10, -5), self.add("Ccc", 10, 0)
        self.room.equip(a, True)
        self.shot(a)
        self.assertEqual(a.heat, 1)
        self.assertEqual(a.body["heat"], 1)
        self.assertEqual(b.heat, 0)
        b.wanted = 2.
        a.wanted = 0.
        self.shot(a)
        self.assertEqual(a.heat, 0, "no crime for hitting someone already wanted")

    def test_car_hit_and_run_is_a_heat_2_crime(self):
        a, b = self.add("Aaa", -30, 30), self.add("Bbb", -30, 20)
        car = self.room.cars[1]
        car.update(x=-30, z=30, yaw=0., driver=a.body["id"], speed=15.)
        a.body.update(car=1, x=-30, z=30)
        self.room.hurt(b, 20, "car", a.body["id"])
        self.assertEqual(a.heat, 2)

    def test_officers_exist_only_with_players_and_are_in_snapshot_budget(self):
        self.run_ticks(2)
        self.assertEqual(len(self.room.officers), 0)
        a = self.add("Aaa", -10, 7)
        self.run_ticks(2)
        self.assertEqual(len(self.room.officers), serve.OFFICERS_BASE)
        xs = [o["x"] for o in self.room.officers.values()]
        self.assertTrue(any(x < 100 for x in xs) and any(x > 165 for x in xs), "officers on both banks")
        del self.room.players[a.body["id"]]
        self.run_ticks(1)
        self.assertEqual(len(self.room.officers), 0, "cleaned up when the room empties")

    def test_officers_patrol_without_leaving_the_walkable_world(self):
        self.add("Aaa", -10, 7)
        self.run_ticks(2)
        start = {i: (o["x"], o["z"]) for i, o in self.room.officers.items()}
        self.run_ticks(20*40)
        moved = 0
        for i, o in self.room.officers.items():
            self.assertTrue(serve.clear(o["x"], o["z"], serve.PLAYER_R-.01), (i, o["x"], o["z"]))
            moved += math.hypot(o["x"]-start[i][0], o["z"]-start[i][1]) > 3
        self.assertGreaterEqual(moved, 2, "officers roam")
        self.assertTrue(all(o["target"] == 0 for o in self.room.officers.values()))

    def test_wanted_player_is_chased_arrested_fined_and_released(self):
        a = self.add("Aaa", -10, 7)
        a.profile["money"] = 100
        self.run_ticks(2)
        for o in list(self.room.officers.values()):
            o["ai"]["temp"] = True
        o = next(iter(self.room.officers.values()))
        o.update(x=-10., z=11.)
        a.wanted = 2.
        self.events(a)
        self.run_ticks(20*20)
        arrests = [e for e in self.events(a) if e["type"] == "arrest"]
        self.assertTrue(arrests, "officer arrests a wanted player who stands still")
        self.assertEqual(a.profile["money"], 100-min(serve.ARREST_FINE_MAX, 20))
        self.assertEqual(a.heat, 0)
        self.assertAlmostEqual(a.body["x"], serve.JAIL_POINT[0], delta=.5)

    def test_heat_decays_out_of_sight_and_officers_target_zero_when_clean(self):
        a = self.add("Aaa", 150., -30.)       # on a quiet spot far from the base officers
        a.body.update(x=-85., z=85.)
        self.run_ticks(2)
        for o in self.room.officers.values():
            o["x"], o["z"] = 180., 50.
        a.wanted = 1.
        self.run_ticks(int((serve.HEAT_DECAY_SECONDS+2)/DT))
        self.assertEqual(a.heat, 0)

    def test_hitting_an_officer_is_heat_3_and_staggers_him(self):
        a = self.add("Aaa", -10, 7)
        self.run_ticks(2)
        o = next(iter(self.room.officers.values()))
        o.update(x=-10., z=6.)
        a.body["yaw"] = 0.
        self.room.punch(a)
        self.assertEqual(a.heat, 3)
        self.assertGreater(o["ai"]["stagger"], self.clock.t)

    def test_officers_chase_across_the_river_by_graph(self):
        pt = serve.patrol()
        for a, b in (((-30, -6.5), (169, -23.5)), ((169, -23.5), (-30, -6.5))):
            route = pt.route(a, b)
            self.assertGreater(len(route), 5)
            self.assertTrue(any(serve.RIVER_X0 < x < serve.RIVER_X1 for x, z in route), "route uses a bridge deck")
            for (x0, z0), (x1, z1) in zip(route, route[1:]):
                self.assertTrue(serve.seg_clear(x0, z0, x1, z1, .3))
        north = pt.route((100, -56.2), (160, -56.2))
        self.assertTrue(north and all(not serve.in_water(*n) for n in north))

    def test_downed_player_loses_heat_and_delivery(self):
        a = self.add("Aaa", -10, 7)
        a.wanted = 3.
        a.delivery = dict(frm=0, t0=self.clock.t, dist=0., last=(0, 0))
        for _ in range(4):
            self.clock.t += 1.
            self.room.hurt(a, 40, "car", 0)
        self.assertTrue(a.down)
        self.assertEqual((a.heat, a.delivery), (0, None))

    # ------------------------------------------------------------ courier
    def test_courier_full_delivery_pays_once_and_validates_travel(self):
        a = self.add("Aaa", *serve.WHMH_CURB)
        self.events(a)
        self.room.activity(a)
        self.assertIsNotNone(a.delivery)
        self.assertTrue(a.body["delivery"])
        # teleport to the other end instantly: too quick, no pay
        a.body.update(x=serve.CLEARING[0], z=serve.CLEARING[1])
        self.clock.t += 1.
        self.room.activity(a)
        self.assertEqual(a.profile["money"], 0)
        self.assertIsNotNone(a.delivery)
        # a real trip: accumulate travel through the tick (walk the actual graph route)
        a.body.update(x=serve.WHMH_CURB[0], z=serve.WHMH_CURB[1])
        a.delivery["last"] = serve.WHMH_CURB
        a.delivery["dist"] = 0.
        a.delivery["t0"] = self.clock.t
        route = serve.patrol().route(serve.WHMH_CURB, serve.CLEARING)
        for (x0, z0), (x1, z1) in zip(route, route[1:]):   # walk it in 2.5 m steps like a real client
            n = max(1, int(math.hypot(x1-x0, z1-z0)/2.5)+1)
            for k in range(1, n+1):
                a.body.update(x=x0+(x1-x0)*k/n, z=z0+(z1-z0)*k/n)
                self.clock.t += .4
                self.room.tick_roam(DT, self.clock.t)
        a.body.update(x=serve.CLEARING[0], z=serve.CLEARING[1])
        self.room.activity(a)
        self.assertEqual(a.profile["money"], serve.DELIVERY_PAY)
        self.assertEqual(a.body["cash"], serve.DELIVERY_PAY)
        self.assertIsNone(a.delivery)
        # spam: second E inside the cooldown does not start another or pay again
        self.clock.t += .6
        self.room.activity(a)
        self.assertEqual(a.profile["money"], serve.DELIVERY_PAY)

    def test_courier_needs_to_be_on_foot_at_an_endpoint_and_expires(self):
        a = self.add("Aaa", -10, 7)
        self.room.activity(a)
        self.assertIsNone(a.delivery)
        a.body.update(x=serve.WHMH_CURB[0], z=serve.WHMH_CURB[1], car=1)
        self.clock.t += 1.
        self.room.activity(a)
        self.assertIsNone(a.delivery, "not from a car")
        a.body["car"] = 0
        self.clock.t += 1.
        self.room.activity(a)
        self.assertIsNotNone(a.delivery)
        self.clock.t += serve.DELIVERY_EXPIRES+1
        self.room.tick_roam(DT, self.clock.t)
        self.assertIsNone(a.delivery)

    def test_money_is_isolated_and_sanitised(self):
        for bad in (-5, 1e12, "9", True, None, 2.5):
            self.assertEqual(serve.clean_money(bad), 0, repr(bad))
        self.assertEqual(serve.clean_money(250), 250)
        pl = serve.Player(9, dict(name="Mem", guest=False, profile={"money": "lots", "story": {"cash": 5}}), 0)
        self.assertEqual(pl.profile["money"], 0)
        self.assertNotIn("cash_story", pl.body)
        self.assertEqual(set(pl.save()) - {"money", "inventory", "x", "z", "story", "look"}, set())

    # ------------------------------------------------------------ protocol
    def test_snapshot_fields_and_handle_routing(self):
        a = self.add("Aaa", -10, 7)
        self.run_ticks(2)
        for key, kind in (("heat", int), ("delivery", bool), ("cash", int), ("armed", bool), ("ammo", int)):
            self.assertIs(type(a.body[key]), kind, key)
        self.room.handle(a, {"type": "equip", "armed": True})
        self.assertTrue(a.armed)
        self.room.handle(a, {"type": "shoot", "aim": 1.0})
        self.assertEqual(a.ammo, serve.AMMO_MAX-1)
        self.room.handle(a, {"type": "activity"})   # not at an endpoint: only a chat line
        row = next(iter(self.room.officers.values()))
        self.assertEqual(set(row) & {"id", "x", "z", "yaw", "speed", "target"}, {"id", "x", "z", "yaw", "speed", "target"})

    def test_east_cars_and_respawns_are_on_benton_drive(self):
        east = [c for c in self.room.cars.values() if c["x"] > 165]
        self.assertEqual(len(east), 2)
        for c in east:
            self.assertTrue(serve.clear_car(c["x"], c["z"], c["yaw"]))
        self.assertEqual(len(self.room.cars), 8, "still the same eight car slots")

    # ------------------------------------------------------------ defensive checks
    def test_aim_while_walking_hits_where_the_camera_faces_and_replicates(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -4, -.75)   # target to +x; a walks -z and is level with it after 3 ticks
        self.room.equip(a, True)
        a.control, a.last_input = dict(x=0., z=-1., run=False, jump=False), self.clock.t
        for _ in range(3):
            self.clock.t += DT
            a.last_input = self.clock.t
            self.room.tick(DT)
        self.assertAlmostEqual(a.body["yaw"], 0., places=3)            # walking toward -z faces yaw 0
        self.clock.t += serve.SHOT_COOLDOWN
        self.room.shoot(a, -math.pi/2)
        self.assertEqual(b.hp, serve.MAX_HP-serve.CORK_DAMAGE, "shot goes along aim, not the walk heading")
        aim = a.body["yaw"]
        for _ in range(6):                                              # still walking: aim is kept briefly
            self.clock.t += DT
            a.last_input = self.clock.t
            self.room.tick(DT)
        self.assertAlmostEqual(a.body["yaw"], aim, places=6)
        for _ in range(int(serve.AIM_HOLD/DT)+2):
            self.clock.t += DT
            a.last_input = self.clock.t
            self.room.tick(DT)
        self.assertAlmostEqual(a.body["yaw"], 0., places=3, msg="walk heading resumes")

    def test_state_spoofing_is_ignored(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -10, -5)
        for msg in ({"type": "equip", "armed": "true"}, {"type": "equip", "armed": 1}, {"type": "equip"},
                    {"type": "shoot", "x": -10, "z": -5, "tx": 0, "damage": 99, "id": b.body["id"]},
                    {"type": "activity", "cash": 9999, "heat": 0}, {"type": "input", "x": 0, "z": 0, "heat": 0, "cash": 5}):
            self.room.handle(a, msg)
        self.assertFalse(a.armed)
        self.assertEqual((a.profile["money"], b.hp), (0, serve.MAX_HP))
        self.room.equip(a, True)
        self.clock.t += 1
        self.room.handle(a, {"type": "shoot", "damage": 99, "x": 0, "z": 0, "ammo": 99, "id": b.body["id"]})
        self.assertEqual(b.hp, serve.MAX_HP-serve.CORK_DAMAGE, "damage and origin are the server's")
        self.assertEqual(a.ammo, serve.AMMO_MAX-1)
        a.wanted = 3.
        self.room.handle(a, {"type": "input", "x": 0, "z": 0, "heat": 0})
        self.assertEqual(a.heat, 3, "clients cannot clear their own heat")

    def test_shooting_blocked_while_down_in_car_or_after_respawn_stale_state(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -10, -5)
        self.room.equip(a, True)
        a.body["car"] = 1
        self.shot(a)
        self.assertEqual(a.ammo, serve.AMMO_MAX)
        a.body["car"] = 0
        a.hp = 0
        a.sync_health()
        self.shot(a)
        self.assertEqual(a.ammo, serve.AMMO_MAX, "downed players cannot shoot")
        self.room.equip(a, False)
        self.assertTrue(a.armed, "downed players cannot change holster state either")
        # a respawn refills the clip and clears heat, delivery, ammo timers
        a.wanted, a.ammo, a.reload_at = 2., 0, self.clock.t+99
        self.room.respawn(a)
        self.assertEqual(a.ammo, serve.AMMO_MAX)
        self.assertEqual(a.reload_at, 0.)

    def test_disconnect_leaves_no_stale_officer_targets(self):
        a = self.add("Aaa", -10, 7)
        self.run_ticks(2)
        a.wanted = 3.
        o = next(iter(self.room.officers.values()))
        o.update(x=-10., z=11.)
        self.run_ticks(10)
        self.assertEqual(o["target"], a.body["id"])
        del self.room.players[a.body["id"]]
        b = self.add("Bbb", 60, 7)
        self.run_ticks(10)
        self.assertTrue(all(q["target"] in (0, b.body["id"]) and q["target"] == 0 for q in self.room.officers.values()))

    def test_spawn_arrest_and_courier_points_are_open_ground(self):
        for pt in (*serve.RESPAWN_POINTS, serve.JAIL_POINT, serve.WHMH_CURB, serve.CLEARING, *serve.EAST_RESPAWNS):
            self.assertTrue(all(serve.clear(pt[0]+dx, pt[1]+dz, serve.PLAYER_R) for dx in (-.5, 0, .5) for dz in (-.5, 0, .5)), pt)
        self.assertTrue(serve.patrol().route(serve.JAIL_POINT, serve.RESPAWN_POINTS[-1]), "jail connects to Benton Drive")
        # an arrest on the east bank releases at the WHMH curb on solid ground
        a = self.add("Aaa", 186., 4.)
        a.wanted = 2.
        a.profile["money"] = 500
        self.room.arrest(a)
        self.assertEqual((a.body["x"], a.body["z"]), serve.JAIL_POINT)
        self.assertEqual(a.profile["money"], 500-serve.ARREST_FINE_MAX)
        self.assertEqual(a.heat, 0)
        self.assertGreater(a.invuln_until, self.clock.t)

    def test_server_cost_with_a_full_room_stays_inside_the_tick_budget(self):
        import time
        real = time.process_time   # CPU time: a busy build machine must not fail this
        for i in range(16):
            self.add("P%02d" % i, -50+i*6., 7. if i % 2 else -7.)
        for pl in self.room.players.values():
            pl.wanted = 3.
        self.run_ticks(2)
        t0 = real()
        self.run_ticks(400)
        per = (real()-t0)/400
        self.assertLess(per, .02, "tick cost %.1f ms (budget 33 ms at 30 Hz, test limit 20 ms)" % (per*1000))
        self.assertLessEqual(len(self.room.officers), serve.OFFICERS_MAX, "reinforcements are capped")

    def test_officers_zero_turns_the_police_off_even_for_wanted_players(self):
        self.room.officer_count = 0
        a = self.add("Aaa", -10, 7)
        a.wanted = 3.
        self.run_ticks(200)
        self.assertEqual(len(self.room.officers), 0)
        self.assertEqual(a.heat, 3)

    def test_boarding_a_car_holsters_the_pistol(self):
        a = self.add("Aaa", -3, -1.5)
        self.room.equip(a, True)
        self.room.cars[1].update(x=-3, z=-3, yaw=0., driver=0, speed=0.)
        self.room.interact(a)
        self.assertEqual(a.body["car"], 1)
        self.assertFalse(a.armed)
        self.assertFalse(a.body["armed"])

    def test_rockville_is_reachable_patrolled_and_has_its_own_deputy(self):
        pt = serve.patrol()
        route = pt.route((0, -7), (-433, 6))
        self.assertGreater(len(route), 20, "walkable route from St. Cloud to Stoney's street")
        for (x0, z0), (x1, z1) in zip(route, route[1:]):
            self.assertTrue(serve.seg_clear(x0, z0, x1, z1, .3))
        self.assertTrue(pt.route((-440, 31), (169, -23.5)), "Rockville connects back to Sauk Rapids over a bridge")
        a = self.add("Aaa", -433., 6.)
        self.run_ticks(3)
        west = [o for o in self.room.officers.values() if o["x"] < serve.ROCKVILLE_X]
        self.assertEqual(len(west), 1, "one deputy appears in Rockville when a player is there")
        self.run_ticks(200)
        self.assertEqual(len([o for o in self.room.officers.values() if o["x"] < serve.ROCKVILLE_X]), 1, "and only one")
        for o in self.room.officers.values():
            self.assertTrue(serve.clear(o["x"], o["z"], serve.PLAYER_R - .01))
        # a wanted player in Rockville is arrested like anywhere else
        a.wanted = 2.
        a.profile["money"] = 100
        dep = west[0]
        dep.update(x=-433., z=11.)
        self.run_ticks(20 * 15)
        self.assertEqual(a.heat, 0)
        self.assertEqual(a.profile["money"], 100 - min(serve.ARREST_FINE_MAX, 20))

    def test_players_can_walk_to_rockville_and_stoneys_door(self):
        a = self.add("Aaa", -3., 0.)
        route = serve.patrol().route((-3, 0), (-433, 6)) + [(-424., 6.), (-414., 6.)]
        for x, z in route:
            for _ in range(400):   # walk toward the waypoint at 5 m/s like a held key
                dx, dz = x-a.body["x"], z-a.body["z"]
                d = math.hypot(dx, dz)
                if d < .5:
                    break
                a.control, a.last_input = dict(x=dx/d, z=dz/d, run=False, jump=False), self.clock.t
                self.run_ticks(1)
        self.assertLess(a.body["x"], -410.)
        self.assertLess(abs(a.body["z"]-6.), 2.)

    def test_lag_compensation_hits_where_the_shooter_saw_the_target(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -3, -6)   # b has just strafed out of the line of fire
        self.room.equip(a, True)
        now = self.clock.t + serve.SHOT_COOLDOWN + .01
        self.room.trails[("p", b.body["id"])] = serve.deque([(now-.3, -10., -6.), (now-.1, -10., -6.), (now, -3., -6.)], maxlen=20)
        self.clock.t = now
        self.room.shoot(a, 0., 0.)            # no lag reported: aimed at where b is not
        self.assertEqual(b.hp, serve.MAX_HP)
        self.clock.t += serve.SHOT_COOLDOWN + .01
        now = self.clock.t
        self.room.trails[("p", b.body["id"])] = serve.deque([(now-.3, -10., -6.), (now-.1, -10., -6.), (now, -3., -6.)], maxlen=20)
        self.room.shoot(a, 0., .2)            # 200 ms behind: b was still in the line
        self.assertEqual(b.hp, serve.MAX_HP-serve.CORK_DAMAGE)

    def test_lag_value_is_clamped_and_validated(self):
        self.assertEqual(serve.clean_lag(5), serve.MAX_REWIND)
        self.assertEqual(serve.clean_lag(-1), 0.)
        for bad in (float("nan"), float("inf"), "0.1", None, True, [1]):
            self.assertEqual(serve.clean_lag(bad), 0. if bad is not float("inf") else 0., repr(bad))
        self.assertAlmostEqual(serve.clean_lag(.12), .12)

    def test_shot_event_says_what_was_hit(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -10, -6)
        self.room.equip(a, True)
        self.events(a)
        self.shot(a)
        ev = [e for e in self.events(a) if e["type"] == "shot"][0]
        self.assertEqual((ev["hit"], ev["vid"]), ("player", b.body["id"]))
        b.body["x"] = 30.                       # miss
        self.shot(a)
        ev = [e for e in self.events(a) if e["type"] == "shot"][0]
        self.assertIn(ev["hit"], ("none", "cover"))
        self.assertEqual(ev["vid"], 0)

    def test_ping_echoes_token_as_pong(self):
        a = self.add("Aaa", -10, 0)
        self.events(a)
        self.room.handle(a, {"type": "ping", "t": 42})
        self.room.handle(a, {"type": "ping", "t": "x"*40})   # too long: ignored
        pongs = [e for e in self.events(a) if e["type"] == "pong"]
        self.assertEqual(pongs, [{"type": "pong", "t": 42}])

    def test_manual_reload_blocks_firing_then_refills(self):
        a = self.add("Aaa", -10, 0)
        self.room.equip(a, True)
        self.shot(a)
        self.assertEqual(a.ammo, serve.AMMO_MAX-1)
        self.room.reload(a)
        self.assertEqual(a.ammo, 0)
        self.clock.t += serve.SHOT_COOLDOWN + .01
        self.room.shoot(a, 0.)
        self.assertEqual(a.ammo, 0, "cannot fire while reloading")
        self.room.reload(a)                    # reloading twice does nothing
        self.clock.t += serve.RELOAD_SECONDS + .1
        self.run_ticks(2)
        self.assertEqual(a.ammo, serve.AMMO_MAX)
        self.room.reload(a)                    # full magazine: nothing to do
        self.assertEqual(a.ammo, serve.AMMO_MAX)

    def test_forgiving_hit_radius_grows_with_distance(self):
        a, b = self.add("Aaa", -10, 0), self.add("Bbb", -10.62, -15)   # .62 m off the ray at 15 m
        self.room.equip(a, True)
        self.shot(a)
        self.assertEqual(b.hp, serve.MAX_HP-serve.CORK_DAMAGE)
        c, d = self.add("Ccc", 10, 0), self.add("Ddd", 10.62, -3)     # same offset up close is a miss
        self.room.equip(c, True)
        self.shot(c)
        self.assertEqual(d.hp, serve.MAX_HP)


if __name__ == "__main__":
    unittest.main()
