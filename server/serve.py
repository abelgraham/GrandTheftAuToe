"""Headless free-roam server. One event loop owns all simulation and profile mutations.

Protocol changes (all additive; old clients ignore unknown fields and message types):
  state.players[i] gains  hp (int 0..MAX_HP) and down (0/1).
  welcome gains           hp, max_hp.
  server -> client events (JSON, "type"):
    health  {id, hp, max_hp, invuln}        sent to the owner whenever hp/invulnerability changes
    hit     {id, by, src, dmg, hp, x, z}    broadcast; src is "car", "crash" or "melee"; by = attacker id or 0
    down    {id, by}                        broadcast when a player reaches 0 hp
    respawn {id, x, z, hp}                  broadcast when a downed player comes back (INVULN_SECONDS grace)
  client -> server:
    punch   {}                              melee attempt; the server checks cooldown, reach and facing.
    Newer additions (all optional; details and field meanings in ROAM.md):
      welcome: interiors, max_heat, cars.   state.cars[i]: style, slip, drift.   players[i].heat: 0..6.
      hit: kx, kz, speed, knock, car.   events: bump, shove, emote, officer_shot.
      client -> server: shove {}, emote {kind}.   In a gt/muscle, input.jump is the handbrake.
    look    {look:{skin,hair,hairc,beard,hat,glasses,shirt,pants,build}}
                                            avatar customisation, integers only (see LOOK_FIELDS for the
                                            ranges). Anything but a dict of plain ints in range is rejected
                                            whole (no strings, floats or bools); unknown keys are dropped;
                                            missing keys keep the current value. At most 1 per LOOK_INTERVAL
                                            seconds per account (survives reconnects). Replies to the sender
                                            with look_ack {ok, look|reason}.
  Avatar look (additive): state.players[i].look and welcome.look hold ONLY that small int dict, and only
  after the player chose one (absent = the client draws its default). Members' looks are saved inside
  their private profile row (key "look", re-validated on load; old rows without it still work); guests'
  looks live for the session only. No other profile field is ever put in a public row.
    Story physics (additive; nothing new is read from clients):
      welcome: crashes (true), wrecks {car id: [[lx, lz, impact], ...]} (recent hits, for late joiners).
      state.cars[i].dmg 1..100 (absent = undamaged).   players[i].tumble 1 while thrown / knocked down.
      events: crash {car, lx, lz, v}   (car-space point, impact m/s)
              tumble {id, kind: "bail"|"eject"|"hit", x, y, z, vx, vy, vz, time}
Damage values are never read from a client. Rules and numbers are the constants below.

Collision model: static footprints come from map.json (exported from world_builder.gd by map.gd with
story_interiors on, so buildings have walls and doorways; the
test in test_collision.py fails when they drift). Players are circles (PLAYER_R); cars are two circles
(CAR_R at +-CAR_OFF along the heading). Contacts are swept along each tick's path so fast cars cannot
tunnel through people or other cars.
"""
import argparse
import asyncio
from collections import deque
import contextlib
import heapq
import json
import math
import os
import random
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
WALK_INS = True   # map.json is the walk-in export (map.gd); clients build matching interiors
CHEATS = {"sprint": "Super sprint", "jump": "Super jump", "turbo": "Turbo cars"}
SPRINT_X, JUMP_X, TURBO_X = 1.8, 1.8, 1.6

# World limits: inner faces of the boundary walls (world_builder.gd; X_MAX 256 comes from
# TownLayout.X_MAX). The old south river railing at z 68.45 is now a normal footprint in map.json;
# the river itself is handled by in_water() below. The client predicts movement with no limits of its
# own and reconciles to server positions, so these are the only world bounds on the online side.
WORLD_X0, WORLD_X1, WORLD_Z0, WORLD_Z1 = -560.0, 256.0, -95.0, 95.0   # west end: Rockville (TownLayout.X_MIN; the wall is outside it)
# River (mirror of TownLayout in scripts/core/town_layout.gd; test_collision.py compares the two).
RIVER_X0, RIVER_X1, SOUTH_RIVER_Z, RIVER_Z_MIN = 120.0, 154.0, 68.6, -98.0
BRIDGE_Z, BRIDGE_HALF_W = (0.0, -60.0), 6.0
PLAYER_R = .36   # player capsule radius is .35 in the client
CAR_R, CAR_OFF = 1.0, 1.3  # two circles approximate the 1.95 x 4.7 m car body

# Health and damage (all server-side, all bounded).
MAX_HP = 100
RESPAWN_SECONDS = 4.0
INVULN_SECONDS = 3.0
CAR_HIT_MIN_SPEED = 4.0      # m/s; slower cars only push people
CAR_HIT_BASE, CAR_HIT_PER_MS, CAR_HIT_MAX = 8, 2.5, 60
CAR_HIT_COOLDOWN = .7        # per (car, victim)
CRASH_MIN_SPEED = 6.0        # relative m/s between two cars
CRASH_PER_MS, CRASH_MAX, CRASH_COOLDOWN = 2.5, 35, 1.0
KNOCK_MAX = 9.0              # m/s ceiling on any knockback velocity
KNOCK_DECAY = 5.0            # 1/s
PUNCH_DAMAGE, PUNCH_REACH, PUNCH_ARC, PUNCH_COOLDOWN, PUNCH_KNOCK = 10, 1.7, math.radians(60), .6, 3.0
SPEED_LIMIT = 40.0
# Cars: ids in CAR_STYLES get that body and the grip/slip (drift) handling; the rest keep the simple model.
# The slot numbers mirror SUPER_SLOTS / VehicleBuilder.FREE_ROAM_STYLES in the client.
CAR_STYLES = {1: "cutlass", 2: "gt", 3: "wagon", 4: "sedan", 5: "muscle", 6: "wagon", 7: "cutlass", 8: "buick"}
CAR_TOP = 48.0   # absolute ceiling, turbo included
SUPER = {   # online is a bit tamer than the story (58 / 46 m/s there)
    "gt": dict(max=38., accel=15., brake=40., reverse=9., drag=1.6, turn=2.25, hst=.3, grip=2.1, rear=2.35,
               df=.8, hb=.1, traction=1.4),
    "muscle": dict(max=32., accel=13., brake=34., reverse=9., drag=1.8, turn=2.2, hst=.34, grip=1.8, rear=1.95,
                   df=.15, hb=.12, traction=1.3),
}
# Every other body: the story's BASE_PHYSICS grip/slip with the online speeds (vehicle.gd).
BASE_CAR = dict(max=23., accel=13., brake=34., reverse=8., drag=2., turn=2.3, hst=.35, grip=3.0, rear=3.3,
                df=0., hb=.25, traction=.7, attack=6., release=9., slow=1.)
for _spec, _slow in ((SUPER["gt"], .5), (SUPER["muscle"], .55)):
    _spec.update(attack=5.5, release=8.5, slow=_slow)
# Crashes, bail-outs and the windshield (crash_fx.gd, player_tumble.gd). All numbers are server-side.
DENT_MIN = 4.0               # m/s of impact below which nothing happens (CrashFx.HIT_MIN)
DENT_FULL = 22.0             # impact that counts as a full-strength hit (CrashFx.FULL_IMPACT)
DENT_COOLDOWN = .3
WRECK_HITS = 4               # recent hits remembered per car for late joiners
REPAIR_AFTER, REPAIR_RANGE = 90., 40.
WALL_HURT_MIN, WALL_HURT_PER_MS = 9.0, 2.4
EJECT_SPEED = 19.0           # head-on into the front: out through the glass
EJECT_HURT_PER_MS, EJECT_DAMAGE_MAX = 2.2, 90
EXIT_MAX_SPEED = 6.0         # faster than this, getting out is a bail
BAIL_HURT, BAIL_HURT_BASE = 2.6, 6.
LAUNCH_LIMIT = 22.0
TUMBLE_SECONDS = {"bail": 2.2, "eject": 2.8, "hit": 1.6}
TUMBLE_HIT_SPEED = 10.0      # a car this fast takes a person off their feet
TUMBLE_IMMUNITY = 2.0        # after getting up, a car cannot floor the same person again for this long
# AI traffic and stealable parked cars (ROAM.md). Both are ordinary rows of state.cars with ids above the fleet.
TRAFFIC_DEFAULT, TRAFFIC_MAX = 5, 8
TRAFFIC_SPEED, TRAFFIC_CORNER = 9.0, 5.0
TRAFFIC_STUCK, TRAFFIC_STUN, CAR_RECYCLE = 10., 3., 45.
TRAFFIC_ID, PARKED_ID = 101, 201


def _ring(x0, z0, x1, z1, inset=2.5):
    return [(x0+inset, z0+inset), (x1-inset, z0+inset), (x1-inset, z1-inset), (x0+inset, z1-inset)]


# Right-hand lanes, kept off the join spawn: the St. Cloud ring road, both bridges, Hwy 23, Benton Drive.
TRAFFIC_LOOPS = [_ring(-60, -60, 60, 60),
                 [(62.5, -57.5), (183.5, -57.5), (183.5, -2.5), (62.5, -2.5)],
                 [(-300., 2.5), (-110., 2.5), (-110., -2.5), (-300., -2.5)],
                 [(183.5, -80.), (188.5, -80.), (188.5, 50.), (183.5, 50.)]]
PARKED_SPOTS = [(45., -3.4, math.pi/2), (30., 56.6, -math.pi/2), (-45., -56.6, -math.pi/2), (-130., -3.4, math.pi/2),
                (-20., 56.6, -math.pi/2), (20., -56.6, math.pi/2)]
PARKED_DEFAULT = 4
BUMP_MIN_SPEED = 2.0         # m/s; a slower-than-damaging car makes people flinch
KNOCKDOWN_SPEED = 6.0        # car hits above this are a knock-down (client ragdoll), below a stagger
SHOVE_REACH, SHOVE_ARC, SHOVE_KNOCK = 1.6, math.radians(70), 4.0
SHOVE_COOLDOWN, SHOVE_VICTIM_COOLDOWN = 1.0, 2.0
EMOTES = ("taunt", "wave", "talk")
EMOTE_LIMIT, EMOTE_RANGE = (3, 5.), 40.
RESPAWN_POINTS = [(-3, 0), (-1, 0), (1, 0), (3, 0), (-3, 1.25), (-1, 1.25), (1, 1.25), (3, 1.25),
                  (186., 4.), (186., -4.)]   # the last two are on Benton Drive (Sauk Rapids)


# Free-roam rules (ROAM.md): cork pistol, police, crimes, courier deliveries. Everything is decided here.
AMMO_MAX, SHOT_COOLDOWN, RELOAD_SECONDS, SHOT_RANGE, SHOT_RADIUS, CORK_DAMAGE = 6, .55, 2.5, 18., .45, 12
AIM_HOLD = .6
TICK_DEFAULT = 30
MAX_REWIND, SHOT_FORGIVE, TRAIL_LEN = .3, .015, 32   # lag compensation window (s), extra hit radius per metre, ~1 s of history at 30 Hz
EQUIP_LIMIT = (4, 1.)         # at most 4 equip toggles per second
ACTIVITY_LIMIT = (4, 2.)      # and 4 activity calls per 2 s
OFFICERS_BASE, OFFICERS_MAX = 4, 8
OFFICER_WALK = 2.2
OFFICER_SIGHT, OFFICER_CALL, OFFICER_DROP = 30., 80., 90.
ARREST_RANGE, ARREST_SECONDS, ARREST_FINE_PCT, ARREST_FINE_MAX = 1.8, 1.5, .2, 50
STAGGER_SECONDS = 2.5
HEAT_MAX, HEAT_DECAY_SECONDS = 6, 25.
HEAT_DECAY_HIGH = 12.        # seconds per level above 3
CRIME_POINTS = {"melee": 1., "cork": 1., "car": 2., "officer": 3., "theft": 1., "carjack": 2.}
CRIME_CAP = {"melee": 3, "cork": 3, "car": 4, "officer": 6, "theft": 2, "carjack": 3}
HEAT_STEP_SECONDS = 6.       # above 3 stars: one level at a time, this far apart
# Patrol response by stars 0..6 (officers total stay <= OFFICERS_MAX).
OFFICER_WANT = (0, 0, 2, 3, 3, 4, 4)
OFFICER_SPEEDS = (0., 6.0, 6.0, 6.5, 6.8, 7.0, 7.2)
ARREST_TIMES = (1.5, 1.5, 1.5, 1.5, 1.3, 1.2, 1.1)
REINFORCE_SECONDS = (8., 8., 8., 8., 6., 5., 5.)
POLICE_FIRE_HEAT = 4         # officers carry corks from here; they never down anyone
POLICE_FIRE_RANGE, POLICE_FIRE_COOLDOWN, POLICE_DAMAGE = 14., 2.0, 6
POLICE_FIRE_DODGE = 6.0      # m/s; a sprinting target is missed
POLICE_HITS, POLICE_HIT_MEMORY = 3, 8.0   # third hit inside the window is an arrest
MONEY_MAX = 1000000
SEND_TIMEOUT = 30      # seconds one send may stall before the client is dropped
SLOW_DROPS = 600       # consecutive discarded messages that mean a client is really gone
WHMH_CURB, CLEARING = (-30., -6.5), (169., -23.5)     # courier endpoints (story cold_vendor for the Clearing)
ENDPOINT_RADIUS, DELIVERY_PAY = 3.5, 40
DELIVERY_MIN_SECONDS, DELIVERY_EXPIRES, DELIVERY_COOLDOWN = 12., 360., 20.
JAIL_POINT = WHMH_CURB
EAST_RESPAWNS = [(186., 4.), (186., -4.)]
ROCKVILLE_X = -150.       # west of this the world is Rockville and the country road


# Avatar look palette: key -> number of choices (valid values are 0..n-1). The client mirrors this in
# scripts/online/avatar_look.gd; both sides only ever exchange small ints.
LOOK_FIELDS = {"build": 3, "skin": 6, "hair": 8, "hairc": 8, "beard": 4, "hat": 5, "glasses": 4,
               "shirt": 12, "pants": 8}
LOOK_INTERVAL = 2.0


def clean_look(value, base=None):
    """Return a validated look dict, or None when value is unusable. Only plain ints in range pass
    (bool, float and str are rejected); unknown keys are dropped; missing keys come from base/0."""
    if not isinstance(value, dict):
        return None
    out = {k: 0 for k in LOOK_FIELDS}
    if isinstance(base, dict):
        out.update({k: v for k, v in base.items() if k in LOOK_FIELDS})
    for key, count in LOOK_FIELDS.items():
        if key in value:
            v = value[key]
            if type(v) is not int or not 0 <= v < count:
                return None
            out[key] = v
    return out


GRID = 8.0


class Grid:
    """Buckets footprints so a lookup costs a few boxes, not the whole map (walk-ins tripled the count)."""
    def __init__(self, boxes):
        self.cells = {}
        for box in boxes:
            for key in self.keys(box[0], box[1], box[2], box[3]):
                self.cells.setdefault(key, []).append(tuple(box))

    @staticmethod
    def keys(x0, z0, x1, z1):
        for i in range(int(x0//GRID), int(x1//GRID)+1):
            for j in range(int(z0//GRID), int(z1//GRID)+1):
                yield i, j

    def near(self, x0, z0, x1, z1):
        out = set()
        for key in self.keys(x0, z0, x1, z1):
            out.update(self.cells.get(key, ()))
        return out


BOXES = Grid(MAP)


def on_bridge(x, z):
    # Mirror of TownLayout.on_bridge.
    return RIVER_X0 - 2 <= x <= RIVER_X1 + 2 and any(abs(z-bz) <= BRIDGE_HALF_W for bz in BRIDGE_Z)


def in_water(x, z):
    # Mirror of TownLayout.in_water (scripts/core/town_layout.gd): river off the bridge decks, plus the
    # south strip. Backs up the railings so nothing can reach the water if a rail footprint is missing.
    if RIVER_X0 < x < RIVER_X1 and z > RIVER_Z_MIN and not on_bridge(x, z):
        return True
    return z > SOUTH_RIVER_Z and x < RIVER_X1


def clear(x, z, radius=PLAYER_R):
    if in_water(x, z):
        return False
    if x - radius < WORLD_X0 or x + radius > WORLD_X1 or z - radius < WORLD_Z0 or z + radius > WORLD_Z1:
        return False
    cells = BOXES.cells
    for key in BOXES.keys(x-radius, z-radius, x+radius, z+radius):
        for a, b, c, d in cells.get(key, ()):
            if a-radius < x < c+radius and b-radius < z < d+radius:
                return False
    return True


def car_circles(x, z, yaw):
    fx, fz = -math.sin(yaw), -math.cos(yaw)
    return ((x+fx*CAR_OFF, z+fz*CAR_OFF), (x-fx*CAR_OFF, z-fz*CAR_OFF))


def clear_car(x, z, yaw):
    return all(clear(cx, cz, CAR_R) for cx, cz in car_circles(x, z, yaw))


def seg_box_t(ax, az, bx, bz, box, pad=0.):
    """Entry fraction 0..1 of segment a->b into the footprint box expanded by pad, or None (slab test)."""
    x0, z0, x1, z1 = box[0]-pad, box[1]-pad, box[2]+pad, box[3]+pad
    t0, t1 = 0., 1.
    for a, d, lo, hi in ((ax, bx-ax, x0, x1), (az, bz-az, z0, z1)):
        if abs(d) < 1e-9:
            if a < lo or a > hi:
                return None
        else:
            u, v = (lo-a)/d, (hi-a)/d
            if u > v:
                u, v = v, u
            t0, t1 = max(t0, u), min(t1, v)
            if t0 > t1:
                return None
    return t0


def seg_clear(ax, az, bx, bz, pad=0.):
    """No footprint (grown by pad) and no water between the two points."""
    near = BOXES.near(min(ax, bx)-pad, min(az, bz)-pad, max(ax, bx)+pad, max(az, bz)+pad)
    if any(seg_box_t(ax, az, bx, bz, box, pad) is not None for box in near):
        return False
    if min(ax, bx) < RIVER_X1 and max(ax, bx) > RIVER_X0 or max(az, bz) > SOUTH_RIVER_Z:
        steps = max(1, int(math.hypot(bx-ax, bz-az)/1.5))
        return not any(in_water(ax+(bx-ax)*i/steps, az+(bz-az)*i/steps) for i in range(steps+1))
    return True


def ray_circle_t(ox, oz, dx, dz, cx, cz, r, length):
    """Distance along the unit ray to the circle, or None."""
    fx, fz = cx-ox, cz-oz
    along = fx*dx+fz*dz
    if along < 0 or along > length+r:
        return None
    off2 = fx*fx+fz*fz-along*along
    if off2 > r*r:
        return None
    return max(0., along-math.sqrt(r*r-off2))


def clean_aim(value):
    """Optional shoot aim: a finite real number, wrapped to 0..2pi; anything else is ignored (None)."""
    if type(value) not in (int, float) or not math.isfinite(value) or abs(value) > 1e6:
        return None
    return value % math.tau


def clean_lag(value):
    """Optional shoot lag (seconds the shooter's screen trails the server): finite, clamped to 0..MAX_REWIND."""
    if type(value) not in (int, float) or not math.isfinite(value):
        return 0.
    return min(MAX_REWIND, max(0., float(value)))


def clean_money(value):
    return value if type(value) is int and 0 <= value <= MONEY_MAX else 0


def distance(a, b):
    return math.hypot(a["x"]-b["x"], a["z"]-b["z"])


def move(body, dx, dz, radius, test=None):
    # Split large steps and slide along solid walls. test(x, z) overrides the circle check (cars).
    # Returns (blocked_x, blocked_z).
    bx = bz = False
    test = test or (lambda x, z: clear(x, z, radius))
    steps = max(1, math.ceil(math.hypot(dx, dz)/.4))
    for _ in range(steps):
        if test(body["x"] + dx/steps, body["z"]):
            body["x"] += dx/steps
        else:
            bx = bx or dx != 0
        if test(body["x"], body["z"] + dz/steps):
            body["z"] += dz/steps
        else:
            bz = bz or dz != 0
    return bx, bz


def move_car(car, dx, dz):
    return move(car, dx, dz, CAR_R, lambda x, z: clear_car(x, z, car["yaw"]))


def drive_car(car, vx, vz, dt):
    """Move at world velocity (vx, vz). Returns (velocity left, velocity lost against walls)."""
    bx, bz = move_car(car, vx*dt, vz*dt)
    return (0. if bx else vx, 0. if bz else vz), (vx if bx else 0., vz if bz else 0.)


def car_local(car, x, z):
    """World offset from the car's centre -> car space (+x right, -z forward)."""
    fx, fz = heading(car["yaw"])
    return x*-fz + z*fx, -(x*fx + z*fz)


def body_point(car, dx, dz):
    """Where on the body a blow coming from world direction (dx, dz) lands, in car space."""
    lx, lz = car_local(car, dx, dz)
    k = min(.95/max(abs(lx), 1e-9), 2.35/max(abs(lz), 1e-9))
    return lx*k, lz*k


def heading(yaw):
    return -math.sin(yaw), -math.cos(yaw)


def lerp_pose(a, b, t):
    dyaw = (b[2]-a[2] + math.pi) % math.tau - math.pi
    return (a[0]+(b[0]-a[0])*t, a[1]+(b[1]-a[1])*t, a[2]+dyaw*t)


def swept(prev, cur, steps):
    return [lerp_pose(prev, cur, i/steps) for i in range(steps+1)]


def penetration(ca, ra, cb, rb):
    """Deepest overlap between two circle sets: (depth, nx, nz) with the normal pointing a -> b."""
    best = (0., 0., 0.)
    for ax, az in ca:
        for bx, bz in cb:
            dx, dz = bx-ax, bz-az
            d = math.hypot(dx, dz)
            depth = ra+rb-d
            if depth > best[0]:
                best = (depth, dx/d, dz/d) if d > 1e-6 else (depth, 1., 0.)
    return best


def first_contact(pa, ca, ra, pb, cb, rb):
    """Index of the first sample where two swept bodies overlap, or None. ca/cb map pose -> circles."""
    for i, (a, b) in enumerate(zip(pa, pb)):
        if penetration(ca(a), ra, cb(b), rb)[0] > 0:
            return i
    return None


def sweep_steps(*travel):
    return min(12, max(1, math.ceil(max(travel)/.35)))


def car_step(car, spec, top, throttle, steer, handbrake, coast, dt):
    """Grip / slip step (port of vehicle.gd _integrate_slip). car["slip"] is the body-frame
    sideways speed (+ = to the car's right), car["drift"] 0/1. Moves through the wall check and returns
    the world velocity a wall took away this tick (0, 0 when nothing was hit)."""
    speed, lat = car["speed"], car["slip"]
    pace = min(1., abs(speed)/top)
    push = 0.
    if throttle > .01:
        if speed < -.5:
            speed += spec["brake"]*dt
        else:
            push = spec["accel"]*throttle*(1.-pace**3)
            speed += push*dt
    elif throttle < -.01:
        if speed > .5:
            speed -= spec["brake"]*dt
        else:
            speed = max(speed + 9.*throttle*dt, -spec["reverse"])
    else:
        speed = approach(speed, 0., (coast if coast else spec["drag"] + 1.2*pace*pace)*dt)
    if handbrake:
        speed = approach(speed, 0., spec["brake"]*(.08 if abs(steer) > .2 else .3)*dt)
    speed = max(-spec["reverse"], min(top, speed))
    scale = min(1., abs(speed)/3.)*(1. + (spec["hst"]-1.)*pace**.8)
    yaw_cmd = steer*spec["turn"]*scale*(1. if speed >= 0 else -1.)
    df = 1. + spec["df"]*pace*pace
    ratio = abs(yaw_cmd*speed)/(spec["grip"]*9.81*df)
    drifting = bool(car["drift"])
    rate = yaw_cmd/(1.+ratio**4)**.25
    if handbrake or drifting:
        rate = yaw_cmd*(1.35 if handbrake else 1.15)
    elif ratio > 1.:
        speed = approach(speed, 0., (ratio-1.)*6.*dt)
    turn = -rate*dt
    yaw = (car["yaw"] + turn) % math.tau
    if clear_car(car["x"], car["z"], yaw):   # never rotate the body into a wall
        car["yaw"] = yaw
        lat += turn*speed                     # the body turns under a world-fixed velocity: slip appears
        speed -= turn*lat
    g_rear = spec["rear"]*9.81*df
    g_rear = math.sqrt(max(g_rear*g_rear - (push*spec["traction"])**2, 0.))
    if handbrake:
        g_rear = min(g_rear, spec["rear"]*9.81*spec["hb"])
    angle = math.atan2(abs(lat), abs(speed)+1.)
    if not drifting and speed > 9. and angle > .22 and (handbrake or throttle > .6):
        drifting = True
    elif drifting and (speed < 6. or angle < .1 or (throttle < .2 and not handbrake)):
        drifting = False
    if drifting:
        g_rear *= .42 if throttle > .5 else .75
    peak = 1. - .3*max(0., min(1., (angle-.17)/.33))
    before = lat
    lat = approach(lat, 0., min(14.*abs(lat), g_rear*peak)*dt)
    speed = approach(speed, 0., abs(before-lat)*(.08 if drifting else .35))
    if drifting and throttle > .5:
        speed = min(speed + spec["accel"]*.32*dt, top)
    limit = max(abs(speed)*1.4, 2.)
    lat = max(-limit, min(limit, lat))
    fx, fz = heading(car["yaw"])
    rx, rz = -fz, fx
    (mx, mz), lost = drive_car(car, fx*speed + rx*lat, fz*speed + rz*lat, dt)   # what the walls let through
    car["speed"] = max(-CAR_TOP, min(CAR_TOP, mx*fx + mz*fz))
    car["slip"] = max(-CAR_TOP, min(CAR_TOP, mx*rx + mz*rz))
    car["drift"] = int(drifting and abs(car["speed"]) >= 6.)
    return lost


CAR_OPTIONAL = ("slip", "drift", "ai", "parked", "dmg")


def wire_car(car):
    """Snapshot row: the optional fields are left out while zero (absent = 0), which keeps 30 Hz affordable."""
    return {k: v for k, v in car.items() if k not in CAR_OPTIONAL or (abs(v) >= .005)}


def approach(value, goal, step):
    return value + max(-step, min(step, goal-value))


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


class Patrol:
    """Walkable waypoint graph over both banks (sidewalks, Benton Drive, both bridge decks). Built once from
    the footprints; used by officers to roam and to chase across the river. Pure geometry, no players."""
    LINK = 18.

    def __init__(self):
        dense = [-85, -67, -53, -37, -22, -7, 7, 22, 37, 53, 67, 85]
        side = (-67, -53, -7, 7, 53, 67)
        pts = {(x, z) for x in side for z in dense} | {(x, z) for z in side for x in dense}
        for bz in BRIDGE_Z:   # deck walkways, plus the approaches on both banks
            for x in range(95, 166, 10):
                pts.add((float(x), bz+3.8))
        for z in range(-85, 56, 12):   # Benton Drive sidewalks
            pts.update({(179., float(z)), (193., float(z))})
        for z in (7, -7, -53, -67):    # east road sidewalks
            for x in range(166, 226, 12):
                pts.add((float(x), float(z)))
        # Rockville (west): Hwy 23 sidewalks, the jog, Main Street and Cross Street (TownLayout "Rockville" block)
        for x in range(-100, -321, -14):
            pts.update({(float(x), -7.), (float(x), 7.)})
        for z in range(-7, 32, 12):
            pts.update({(-327., float(z)), (-313., float(z))})
        for x in range(-320, -521, -14):
            pts.update({(float(x), 17.), (float(x), 31.)})
        for z in range(-48, 59, 12):
            pts.update({(-447., float(z)), (-433., float(z))})
        pts.add(WHMH_CURB)
        pts.add(CLEARING)
        self.nodes = sorted(pt for pt in pts if clear(pt[0], pt[1], .5))
        self.adj = [[] for _ in self.nodes]
        for i, a in enumerate(self.nodes):
            for j in range(i+1, len(self.nodes)):
                b = self.nodes[j]
                d = math.hypot(a[0]-b[0], a[1]-b[1])
                if d <= self.LINK and seg_clear(a[0], a[1], b[0], b[1], .4):
                    self.adj[i].append((j, d))
                    self.adj[j].append((i, d))
        self.west = [i for i, n in enumerate(self.nodes) if -100 <= n[0] < 100]   # St. Cloud proper
        self.rockville = [i for i, n in enumerate(self.nodes) if n[0] < -150]
        self.east = [i for i, n in enumerate(self.nodes) if n[0] > 165]

    def nearest(self, x, z, need_sight=True):
        order = heapq.nsmallest(8, range(len(self.nodes)), key=lambda i: (self.nodes[i][0]-x)**2+(self.nodes[i][1]-z)**2)
        for i in order:
            n = self.nodes[i]
            if not need_sight or seg_clear(x, z, n[0], n[1], .3):
                return i
        return order[0]

    def route(self, frm, to):
        """Waypoint list (x, z) from a position to a position, or [] when unreachable."""
        a, b = self.nearest(*frm), self.nearest(*to)
        best, prev, heap = {a: 0.}, {}, [(0., a)]
        while heap:
            cost, i = heapq.heappop(heap)
            if i == b:
                break
            if cost > best.get(i, 1e9):
                continue
            for j, d in self.adj[i]:
                c = cost+d+math.hypot(self.nodes[j][0]-to[0], self.nodes[j][1]-to[1])*.001
                if c < best.get(j, 1e9):
                    best[j], prev[j] = c, i
                    heapq.heappush(heap, (c, j))
        if b not in best:
            return []
        out, i = [], b
        while i != a:
            out.append(self.nodes[i])
            i = prev[i]
        out.append(self.nodes[a])
        return out[::-1]


_PATROL = None


def patrol():
    global _PATROL
    if _PATROL is None:
        _PATROL = Patrol()
    return _PATROL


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
        self.profile["money"] = clean_money(self.profile.get("money"))   # online cash only; never story data
        saved = clean_look(self.profile.pop("look", None))  # re-validate whatever the store holds
        if saved:
            self.profile["look"] = saved
        x, z = self.profile.get("x", -3+2*(slot%4)), self.profile.get("z", slot//4*1.25)
        if not clear(x, z):
            x, z = -3, 0
        self.body = dict(id=pid, name=ident["name"], guest=ident["guest"],
                         x=x, y=.07, z=z, yaw=0., speed=0., car=0)
        if admin:
            self.body["admin"] = True
        if saved:
            self.body["look"] = dict(saved)
        self.sync_cheats()
        self.vy = 0.
        self.hp, self.down_until, self.invuln_until = MAX_HP, 0., 0.
        self.kick = [0., 0.]      # knockback velocity (m/s), decays, applied through the wall check
        self.tumble_until = self.tumble_free_at = 0.
        self.thrown = False       # out of a car: cars pass until back up
        self.last_punch = 0.
        self.sync_health()
        # free-roam state (session only except cash): see ROAM.md
        self.armed, self.ammo, self.last_shot, self.reload_at = False, AMMO_MAX, 0., 0.
        self.wanted, self.unseen = 0., 0.      # crime points and seconds without an officer watching
        self.escalated = -1e9                  # last time the star count rose
        self.police_hits, self.police_hit_at = 0, -1e9
        self.steer = 0.                        # eased steering for the supercars
        self.last_shove, self.shoved_at = 0., -1e9
        self.delivery = None                   # {"from": 0|1, "t0", "dist", "last": (x, z)}
        self.last_payout = -1e9
        self.equips, self.activities = deque(), deque()
        self.last_activity, self.aim_until = 0., 0.
        self.sync_roam()
        self.control = {}
        self.last_input = self.last_action = 0.
        self.chat, self.frames = deque(), deque()
        self.out = asyncio.Queue(24)   # about 0.6 s of 30 Hz snapshots plus events
        self.slow = False
        self.dropped = 0

    def sync_cheats(self):
        self.body["cheats"] = sorted(self.cheats)

    @property
    def heat(self):
        return min(HEAT_MAX, int(math.ceil(self.wanted-1e-9))) if self.wanted > 0 else 0

    def sync_roam(self):
        b = self.body
        b["heat"], b["delivery"], b["cash"] = self.heat, self.delivery is not None, self.profile["money"]
        b["armed"], b["ammo"] = self.armed, self.ammo

    @property
    def down(self):
        return self.hp <= 0

    @property
    def tumbling(self):
        return self.tumble_until > 0.

    def get_up(self):
        if self.tumbling:
            self.tumble_until, self.thrown = 0., False
            self.tumble_free_at = CLOCK() + TUMBLE_IMMUNITY
            self.kick = [0., 0.]
            self.body.pop("tumble", None)

    def slide(self, dt):
        """Thrown or knocked down: ballistic, then skidding to a stop. Input is ignored."""
        p, k = self.body, self.kick
        before = p.copy()
        bx, bz = move(p, k[0]*dt, k[1]*dt, PLAYER_R)
        f = math.exp(-(3.5 if p["y"] <= .07 else .5)*dt)
        k[0], k[1] = 0. if bx else k[0]*f, 0. if bz else k[1]*f
        self.vy -= dt*18
        p["y"] = max(.07, p["y"]+self.vy*dt)
        if p["y"] <= .07:
            self.vy = 0.
        p["speed"] = distance(p, before)/dt

    def sync_health(self):
        self.body["hp"] = self.hp
        self.body["down"] = int(self.down)

    def save(self):
        self.profile.update(x=self.body["x"], z=self.body["z"])
        return self.profile

    def enqueue(self, payload):
        # A desktop client stops reading for a while as it builds and first draws the town. Keep the newest
        # messages and drop the oldest; only a client that stays stuck (about 20 s of traffic) is cut off.
        if self.out.full():
            self.out.get_nowait()
            self.dropped += 1
            if self.dropped > SLOW_DROPS:
                self.slow = True
        else:
            self.dropped = 0
        self.out.put_nowait(payload)

    async def writer(self, ws):
        while True:
            try:
                await asyncio.wait_for(ws.send(await self.out.get()), SEND_TIMEOUT)
                if self.slow:
                    break
            except (TimeoutError, ConnectionClosed):
                break
        await ws.close(1013, "Slow connection")

    def step(self, cars, dt):
        """Returns (car, lost wall velocity) for the car this player drives, else None."""
        p = self.body
        if self.tumbling:
            self.control = {}
            self.slide(dt)
            if CLOCK() >= self.tumble_until and p["y"] <= .07 and not self.down:
                self.get_up()
            return None
        if self.down:
            p["speed"] = 0.
            self.control = {}
            return None
        cmd = self.control if CLOCK()-self.last_input < .32 else {}
        x, z = cmd.get("x", 0), cmd.get("z", 0)
        if p["car"]:
            c = cars[p["car"]]
            if c["driver"] != p["id"]:
                p["car"] = 0
                return None
            spec = SUPER.get(c["style"], BASE_CAR)
            top = min(CAR_TOP, spec["max"]*(TURBO_X if "turbo" in self.cheats else 1))
            rate = spec["attack" if abs(x) > abs(self.steer) else "release"]
            rate *= 1. + (spec["slow"]-1.)*min(1., abs(c["speed"])/top)
            self.steer = approach(self.steer, x, rate*dt)
            lost = car_step(c, spec, top, -z, self.steer, bool(cmd.get("jump")), 0. if cmd else 16., dt)
            p.update({k:c[k] for k in ("x","z","yaw","speed")})
            return c, lost
        speed = (8 if cmd.get("run") else 5)*(SPRINT_X if "sprint" in self.cheats else 1)/max(1, math.hypot(x,z))
        before = p.copy()
        move(p, x*speed*dt, z*speed*dt, PLAYER_R)
        k = self.kick
        if k[0] or k[1]:
            move(p, k[0]*dt, k[1]*dt, PLAYER_R)
            f = math.exp(-KNOCK_DECAY*dt)
            k[0], k[1] = k[0]*f, k[1]*f
            if math.hypot(*k) < .3:
                k[0] = k[1] = 0.
        p["speed"] = distance(p, before)/dt
        if p["speed"] > .01 and CLOCK() >= self.aim_until:   # a recent shot keeps the camera aim visible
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
        # the last two cars wait on Benton Drive (Sauk Rapids); the other six are on the west bank
        starts = [(-3,-3),(3,-10),(-14,2),(14,-2),(60,3),(-60,3),(188.5,14.),(183.5,-12.)]
        self.officers, self.next_officer, self.reinforce_t = {}, 1, 0.
        self.trails = {}
        self.officer_count = max(0, min(OFFICERS_BASE+2, getattr(args, "officers", OFFICERS_BASE)))   # 0 = no police
        patrol()   # build the walkable graph now, not in the first tick
        self.started = CLOCK()
        self.chat_history = {}  # per name, survives reconnects so a rejoin can't reset the limit
        self.look_times = {}  # per name, last accepted look change (survives reconnects)
        self.emote_times = {}  # per name, emote rate limit (survives reconnects)
        self.chat_all = deque()  # server-wide cap: many accounts can't flood everyone
        # Admin = a verified member (Unix account login) named here. Guests can never match: their
        # nicknames may not equal a local account name (see Identity.login).
        self.admins = set(args.admin)
        self.respawn_seconds = getattr(args, "respawn_delay", RESPAWN_SECONDS)
        self.cooldowns = {}  # ("car"|"crash", a, b) -> time until which that pair cannot damage again
        self.wrecks = {}     # car id -> dict(hits=deque of [lx, lz, impact], at=time of the last one)
        self.rolling = {}    # car id -> player id who left it moving
        self.cars = {i:dict(id=i,x=x,y=.07,z=z,yaw=0.,speed=0.,driver=0,style=CAR_STYLES[i],slip=0.,drift=0,ai=0,parked=0)
                     for i,(x,z) in enumerate(starts, 1)}
        self.starts = starts
        self.side = {}   # server-only state of traffic and parked cars, by car id
        traffic = max(0, min(TRAFFIC_MAX, getattr(args, "traffic", 0)))
        parked = max(0, min(len(PARKED_SPOTS), getattr(args, "parked", 0)))
        for n in range(traffic):
            self.add_side_car(TRAFFIC_ID+n, dict(loop=n % len(TRAFFIC_LOOPS), slot=n//len(TRAFFIC_LOOPS)))
        for n in range(parked):
            self.add_side_car(PARKED_ID+n, dict(spot=PARKED_SPOTS[n]))

    def add_side_car(self, cid, side):
        style = ("sedan", "buick", "cutlass", "wagon")[cid % 4]
        self.cars[cid] = dict(id=cid, x=0., y=.07, z=0., yaw=0., speed=0., driver=0,
                              style=style, slip=0., drift=0, ai=0, parked=0)
        self.side[cid] = side
        self.park_side_car(cid)

    def park_side_car(self, cid):
        """(Re)place a traffic car on its lane or a parked car at its curb."""
        car, side = self.cars[cid], self.side[cid]
        side.update(idle=0., wait=0., stun=0., taken=False)
        self.rolling.pop(cid, None)
        self.repair(car)
        if "spot" in side:
            x, z, yaw = side["spot"]
            car.update(parked=1)
        else:
            loop = TRAFFIC_LOOPS[side["loop"]]
            i = (side["slot"]*2) % len(loop)
            a, b = loop[i], loop[(i+1) % len(loop)]
            x, z = (a[0]+b[0])/2, (a[1]+b[1])/2
            yaw = math.atan2(-(b[0]-a[0]), -(b[1]-a[1]))
            side["next"] = (i+1) % len(loop)
            car.update(ai=1)
        car.update(x=x, z=z, yaw=yaw % math.tau, speed=0., slip=0., drift=0, driver=0)

    def lonely(self, car, reach):
        return all(distance(car, q.body) > reach for q in self.players.values())

    def step_traffic(self, dt, now):
        for cid, side in self.side.items():
            car = self.cars[cid]
            if car["driver"]:
                side["idle"] = 0.
                continue
            if not car["ai"]:
                if side["taken"]:     # abandoned: goes back once nobody is around to see it
                    side["idle"] += dt
                    if side["idle"] > CAR_RECYCLE and self.lonely(car, 60.):
                        self.park_side_car(cid)
                continue
            if now < side["stun"]:
                car["speed"] = 0.
                continue
            loop = TRAFFIC_LOOPS[side["loop"]]
            tx, tz = loop[side["next"]]
            dx, dz = tx-car["x"], tz-car["z"]
            dist = math.hypot(dx, dz)
            if dist < 3.:
                side["next"] = (side["next"]+1) % len(loop)
                continue
            fx, fz = heading(car["yaw"])
            goal = TRAFFIC_CORNER if dist < 8. else TRAFFIC_SPEED
            things = [o for o in self.cars.values() if o is not car]
            things += [q.body for q in self.players.values() if not q.body["car"] and not q.down]
            things += list(self.officers.values())
            for o in things:
                ox, oz = o["x"]-car["x"], o["z"]-car["z"]
                if 0. < ox*fx+oz*fz < 9. and abs(oz*fx-ox*fz) < 2.:
                    goal = 0.
                    break
            v = approach(car["speed"], goal, (6. if goal > car["speed"] else 24.)*dt)
            want = math.atan2(-dx, -dz)
            turn = (want-car["yaw"]+math.pi) % math.tau - math.pi
            yaw = (car["yaw"] + max(-3.5*dt, min(3.5*dt, turn))) % math.tau
            if clear_car(car["x"], car["z"], yaw):
                car["yaw"] = yaw
            move_car(car, -math.sin(car["yaw"])*v*dt, -math.cos(car["yaw"])*v*dt)
            car["speed"] = v
            side["wait"] = side["wait"]+dt if v < .5 else 0.
            if side["wait"] > TRAFFIC_STUCK and self.lonely(car, 30.):
                self.park_side_car(cid)

    def take_car(self, player, car):
        """Law side of getting into a traffic or parked car (the eight fleet cars are free to use)."""
        side = self.side.get(car["id"])
        if side is None:
            return
        kind = "traffic" if car["ai"] else "parked"
        first = car["ai"] or not side["taken"]
        side["taken"] = True
        car.update(ai=0, parked=0)
        if not first:
            return
        self.event(dict(type="carjack", id=player.body["id"], car=car["id"], kind=kind,
                        x=round(car["x"], 2), z=round(car["z"], 2), yaw=round(car["yaw"], 3)))
        self.crime(player, "carjack" if kind == "traffic" else "theft")

    def interact(self, player):
        if CLOCK()-player.last_action < .35 or player.down or player.tumbling:
            return
        player.last_action = CLOCK()
        p = player.body
        if p["car"]:
            c = self.cars[p["car"]]
            if c["driver"] != p["id"]:
                return
            speed = math.hypot(c["speed"], c["slip"])
            for side in (-2, 2):    # the driver's (left) door first
                x, z = c["x"]+side*math.cos(c["yaw"]), c["z"]-side*math.sin(c["yaw"])
                if clear(x,z) and seg_clear(c["x"], c["z"], x, z):
                    p.update(x=x, z=z, car=0, speed=0)
                    c.update(driver=0, slip=0., drift=0)
                    player.control = {}
                    if abs(c["speed"]) > .1:
                        self.rolling[c["id"]] = p["id"]   # the car keeps going
                    if speed > EXIT_MAX_SPEED:
                        self.bail(player, c, speed, side)
                    return
        else:
            c = min((item for item in self.cars.values() if not item["driver"]),
                    key=lambda item:distance(p,item), default=None)
            if c and distance(p,c) <= 3.8 and p["y"] < .2 and not (c["ai"] and abs(c["speed"]) > 6):
                c["driver"] = p["id"]
                self.rolling.pop(c["id"], None)
                p.update(car=c["id"], x=c["x"], z=c["z"], yaw=c["yaw"], speed=0)
                player.steer = 0.
                player.armed = False   # boarding holsters: the pistol never reappears on exit
                player.sync_roam()
                player.control = {}
                player.kick = [0., 0.]
                self.take_car(player, c)

    def say(self, text, sender="Server", only=None):
        payload = json.dumps(dict(type="chat", id=0, sender=sender, text=text, nearby=False))
        for other in ([only] if only else self.players.values()):
            other.enqueue(payload)

    # ------------------------------------------------------------------ look
    def set_look(self, player, value):
        now = CLOCK()
        key = player.body["name"].casefold()
        if now - self.look_times.get(key, -1e9) < LOOK_INTERVAL:
            player.enqueue(json.dumps(dict(type="look_ack", ok=False, reason="rate")))
            return
        look = clean_look(value, player.profile.get("look"))
        if look is None:
            player.enqueue(json.dumps(dict(type="look_ack", ok=False, reason="invalid")))
            return
        if len(self.look_times) > 512:
            self.look_times = {k: t for k, t in self.look_times.items() if now - t < LOOK_INTERVAL}
        self.look_times[key] = now
        player.profile["look"] = look
        player.body["look"] = dict(look)
        if not player.identity["guest"]:
            self.users.save(player.identity, player.save())  # guests are never written (Identity.save)
        player.enqueue(json.dumps(dict(type="look_ack", ok=True, look=look), separators=(",", ":")))

    # ------------------------------------------------------------------ health
    def event(self, payload, only=None):
        data = json.dumps(payload, separators=(",", ":"))
        for other in ([only] if only else self.players.values()):
            other.enqueue(data)

    def send_health(self, player):
        self.event(dict(type="health", id=player.body["id"], hp=player.hp, max_hp=MAX_HP,
                        invuln=CLOCK() < player.invuln_until), only=player)

    def eject(self, player):
        p = player.body
        if p["car"]:
            c = self.cars.get(p["car"])
            if c and c["driver"] == p["id"]:
                c.update(driver=0, speed=0., slip=0., drift=0)
            p["car"] = 0
        p["speed"] = 0.
        player.control = {}

    def tumble(self, player, kind, vx, vz, vy):
        """Take a player off their feet. The server moves the body; clients draw a ragdoll."""
        m = math.hypot(vx, vz)
        if m > LAUNCH_LIMIT:
            vx, vz = vx/m*LAUNCH_LIMIT, vz/m*LAUNCH_LIMIT
        p = player.body
        player.kick, player.vy, player.control = [vx, vz], vy, {}
        player.tumble_until = CLOCK() + TUMBLE_SECONDS[kind]
        player.thrown = kind != "hit"
        p["tumble"] = 1
        self.event(dict(type="tumble", id=p["id"], kind=kind, x=round(p["x"], 2), y=round(p["y"], 2),
                        z=round(p["z"], 2), vx=round(vx, 2), vy=round(vy, 2), vz=round(vz, 2),
                        time=TUMBLE_SECONDS[kind]))

    def bail(self, player, car, speed, side):
        fx, fz = heading(car["yaw"])
        ahead = .8*car["speed"]
        sx, sz = side/2*math.cos(car["yaw"])*3., -side/2*math.sin(car["yaw"])*3.
        self.tumble(player, "bail", fx*ahead+sx, fz*ahead+sz, 2.)
        self.hurt(player, (speed-EXIT_MAX_SPEED)*BAIL_HURT+BAIL_HURT_BASE, "crash", 0,
                  dict(speed=round(speed, 2), knock=0))

    def windshield(self, player, car, impact):
        """Out over the hood, as far forward as there is open ground, else beside the car."""
        fx, fz = heading(car["yaw"])
        rx, rz = -fz, fx
        x, z = car["x"], car["z"]
        spots = [(x+fx*d, z+fz*d) for d in (2.9, 2.0, 1.0)] + [(x+rx*s, z+rz*s) for s in (-2., 2.)]
        px, pz = next((pt for pt in spots if clear(*pt) and seg_clear(x, z, *pt)), (x, z))
        car.update(driver=0, speed=0., slip=0., drift=0)
        player.body.update(car=0, x=px, z=pz, y=1.1)
        self.tumble(player, "eject", fx*impact*.85, fz*impact*.85, 4.5)

    # ------------------------------------------------------------------ crashes
    def dent(self, car, lx, lz, impact):
        """Record one hit on a car's body and tell the clients. True when it counted."""
        if impact < DENT_MIN or not self.cooled(("dent", car["id"]), DENT_COOLDOWN):
            return False
        impact = min(impact, CAR_TOP)
        car["dmg"] = min(100, car.get("dmg", 0) + round(min(1.2, impact/DENT_FULL)*60))
        wreck = self.wrecks.setdefault(car["id"], dict(hits=deque(maxlen=WRECK_HITS), at=0.))
        hit = [round(lx, 2), round(lz, 2), round(impact, 1)]
        wreck["hits"].append(hit)
        wreck["at"] = CLOCK()
        self.event(dict(type="crash", car=car["id"], lx=hit[0], lz=hit[1], v=hit[2]))
        return True

    def repair(self, car):
        car.pop("dmg", None)
        self.wrecks.pop(car["id"], None)

    def crash_driver(self, car, impact, lz, forward, damage, by=0):
        """Consequences for whoever sits in a car that just took a hit. forward = it drove into it."""
        driver = self.players.get(car["driver"])
        if driver is None:
            return
        extra = dict(speed=round(impact, 2), knock=0, car=car["id"])
        if forward and lz < -1. and impact >= EJECT_SPEED:
            self.windshield(driver, car, impact)
            self.hurt(driver, impact*EJECT_HURT_PER_MS, "crash", by, extra, EJECT_DAMAGE_MAX)
        elif damage > 0:
            self.hurt(driver, damage, "crash", by, extra)

    def wall_hit(self, car, lost):
        impact = math.hypot(*lost)
        if impact < DENT_MIN:
            return
        lx, lz = body_point(car, *lost)
        forward = lost[0]*heading(car["yaw"])[0] + lost[1]*heading(car["yaw"])[1] > 0
        if self.dent(car, lx, lz, impact):
            self.crash_driver(car, impact, lz, forward, (impact-WALL_HURT_MIN)*WALL_HURT_PER_MS)

    def step_rolling(self, dt):
        """Cars left moving coast to a stop on their own."""
        for cid in list(self.rolling):
            car = self.cars[cid]
            if car["driver"] or abs(car["speed"]) < .1:
                if not car["driver"]:
                    car["speed"] = 0.
                del self.rolling[cid]
                continue
            v = approach(car["speed"], 0., (BASE_CAR["drag"]+2.)*dt)
            fx, fz = heading(car["yaw"])
            (mx, mz), lost = drive_car(car, fx*v, fz*v, dt)
            car["speed"] = mx*fx+mz*fz
            self.wall_hit(car, lost)

    def step_repairs(self, now):
        for cid in list(self.wrecks):
            car = self.cars[cid]
            if now-self.wrecks[cid]["at"] > REPAIR_AFTER and not car["driver"] and self.lonely(car, REPAIR_RANGE):
                self.repair(car)

    def hurt(self, victim, amount, src, by=0, extra=None, cap=CAR_HIT_MAX):
        """The only place hp goes down. amount is computed by the server, never by a client."""
        now = CLOCK()
        if victim.down or now < victim.invuln_until:
            return False
        amount = max(1, min(cap, int(round(amount))))
        victim.hp = max(0, victim.hp - amount)
        victim.sync_health()
        b = victim.body
        attacker = self.players.get(by)
        if attacker is not None and attacker is not victim and src in CRIME_POINTS and victim.heat == 0:
            self.crime(attacker, src if src != "crash" else "car")   # PvP assault or hit and run on a non-wanted player
        self.event(dict(type="hit", id=b["id"], by=by, src=src, dmg=amount, hp=victim.hp,
                        x=round(b["x"], 2), z=round(b["z"], 2), **(extra or {})))
        self.send_health(victim)
        if victim.down:
            victim.down_until = now + self.respawn_seconds
            self.clear_roam(victim)
            if not victim.tumbling:
                victim.kick = [0., 0.]
            self.eject(victim)
            self.event(dict(type="down", id=b["id"], by=by))
            print(f"down: {b['name']} ({src})", flush=True)
        return True

    def respawn(self, player):
        others = [q.body for q in self.players.values() if q is not player and not q.down]
        def room(pt):
            return min((math.hypot(pt[0]-o["x"], pt[1]-o["z"]) for o in others), default=99)
        spots = [pt for pt in RESPAWN_POINTS if clear(*pt)] or [(-3, 0)]
        x, z = max(spots, key=room)
        p = player.body
        player.get_up()
        player.tumble_free_at = 0.
        p.update(x=x, z=z, y=.07, speed=0., car=0)
        player.vy, player.kick, player.control = 0., [0., 0.], {}
        player.hp = MAX_HP
        player.invuln_until = CLOCK() + INVULN_SECONDS
        player.ammo, player.reload_at = AMMO_MAX, 0.
        player.sync_health()
        self.event(dict(type="respawn", id=p["id"], x=x, z=z, hp=player.hp))
        self.send_health(player)

    def punch(self, player):
        now = CLOCK()
        p = player.body
        if player.down or player.tumbling or p["car"] or now - player.last_punch < PUNCH_COOLDOWN:
            return
        player.last_punch = now
        fx, fz = heading(p["yaw"])
        best, best_d = None, PUNCH_REACH
        for other in self.players.values():
            o = other.body
            if other is player or other.down or o["car"] or abs(o["y"]-p["y"]) > 1.2:
                continue
            dx, dz = o["x"]-p["x"], o["z"]-p["z"]
            d = math.hypot(dx, dz)
            if d > best_d or d < 1e-6:
                continue
            if math.acos(max(-1., min(1., (dx*fx+dz*fz)/d))) <= PUNCH_ARC:
                best, best_d = other, d
        if best is None:   # fists on an officer: stagger and a heat-3 crime
            for off in self.officers.values():
                dx, dz = off["x"]-p["x"], off["z"]-p["z"]
                d = math.hypot(dx, dz)
                if 1e-6 < d <= best_d and math.acos(max(-1., min(1., (dx*fx+dz*fz)/d))) <= PUNCH_ARC:
                    self.hit_officer(player, off)
                    break
        if best:
            dx, dz = best.body["x"]-p["x"], best.body["z"]-p["z"]
            d = math.hypot(dx, dz) or 1.
            kx, kz = dx/d*PUNCH_KNOCK, dz/d*PUNCH_KNOCK
            if self.hurt(best, PUNCH_DAMAGE, "melee", p["id"],
                         dict(kx=round(kx, 2), kz=round(kz, 2), speed=PUNCH_KNOCK, knock=1)) and not best.down:
                best.kick = [kx, kz]

    def shove(self, player):
        """A push with no damage and no crime. Short cooldowns for both sides so it cannot pin anyone."""
        now, p = CLOCK(), player.body
        if player.down or player.tumbling or p["car"] or now - player.last_shove < SHOVE_COOLDOWN:
            return
        player.last_shove = now
        fx, fz = heading(p["yaw"])
        for other in self.players.values():
            o = other.body
            if other is player or other.down or other.tumbling or o["car"] or abs(o["y"]-p["y"]) > 1.2 \
                    or now < other.invuln_until or now - other.shoved_at < SHOVE_VICTIM_COOLDOWN:
                continue
            dx, dz = o["x"]-p["x"], o["z"]-p["z"]
            d = math.hypot(dx, dz)
            if 1e-6 < d <= SHOVE_REACH and math.acos(max(-1., min(1., (dx*fx+dz*fz)/d))) <= SHOVE_ARC \
                    and seg_clear(p["x"], p["z"], o["x"], o["z"]):
                other.shoved_at = now
                other.kick = [dx/d*SHOVE_KNOCK, dz/d*SHOVE_KNOCK]
                self.event(dict(type="shove", id=p["id"], vid=o["id"],
                                kx=round(other.kick[0], 2), kz=round(other.kick[1], 2)))
                return

    def emote(self, player, kind):
        """taunt / wave / talk gesture, relayed to players nearby. kind is from a fixed list only."""
        if not isinstance(kind, str) or kind not in EMOTES or player.down or player.muted:
            return
        if len(self.emote_times) > 512:
            now = CLOCK()
            self.emote_times = {k: q for k, q in self.emote_times.items() if q and q[-1] > now-EMOTE_LIMIT[1]}
        if not allow(self.emote_times.setdefault(player.body["name"].casefold(), deque()), *EMOTE_LIMIT):
            return
        p = player.body
        data = dict(type="emote", id=p["id"], kind=kind)
        for other in list(self.players.values()):
            if distance(p, other.body) <= EMOTE_RANGE:
                self.event(data, only=other)

    # ------------------------------------------------------------------ contacts
    def place(self, car, pose):
        car.update(x=pose[0], z=pose[1], yaw=pose[2] % math.tau)
        d = self.players.get(car["driver"])
        if d:
            d.body.update(x=car["x"], z=car["z"], yaw=car["yaw"])

    def cooled(self, key, seconds):
        now = CLOCK()
        if self.cooldowns.get(key, 0) > now:
            return False
        if len(self.cooldowns) > 512:
            self.cooldowns = {k: v for k, v in self.cooldowns.items() if v > now}
        self.cooldowns[key] = now + seconds
        return True

    def resolve_cars(self, prev):
        cars = list(self.cars.values())
        for i, a in enumerate(cars):
            for b in cars[i+1:]:
                if abs(a["x"]-b["x"]) > 16 or abs(a["z"]-b["z"]) > 16:
                    continue
                pa, pb = prev[("c", a["id"])], prev[("c", b["id"])]
                ca, cb = (a["x"], a["z"], a["yaw"]), (b["x"], b["z"], b["yaw"])
                n = sweep_steps(math.hypot(ca[0]-pa[0], ca[1]-pa[1]), math.hypot(cb[0]-pb[0], cb[1]-pb[1]))
                circ = lambda q: car_circles(*q)
                k = first_contact(swept(pa, ca, n), circ, CAR_R, swept(pb, cb, n), circ, CAR_R)
                if k is None:
                    continue
                va, vb = a["speed"], b["speed"]
                ha, hb = heading(a["yaw"]), heading(b["yaw"])
                rel = math.hypot(ha[0]*va-hb[0]*vb, ha[1]*va-hb[1]*vb)
                at = max(0, k)
                _, nx, nz = penetration(car_circles(*swept(pa, ca, n)[at]), CAR_R,
                                        car_circles(*swept(pb, cb, n)[at]), CAR_R)
                if k > 0:
                    self.place(a, swept(pa, ca, n)[k-1])
                    self.place(b, swept(pb, cb, n)[k-1])
                else:  # already overlapping (spawned or pushed together): push apart, bounded
                    depth, nx, nz = penetration(car_circles(a["x"], a["z"], a["yaw"]), CAR_R,
                                                car_circles(b["x"], b["z"], b["yaw"]), CAR_R)
                    push = min(1.5, depth/2+.05)
                    move_car(a, -nx*push, -nz*push)
                    move_car(b, nx*push, nz*push)
                    self.place(a, (a["x"], a["z"], a["yaw"]))
                    self.place(b, (b["x"], b["z"], b["yaw"]))
                crash = rel >= CRASH_MIN_SPEED and self.cooled(("crash", a["id"], b["id"]), CRASH_COOLDOWN)
                for car, other, v, h, sign in ((a, b, va, ha, 1.), (b, a, vb, hb, -1.)):
                    lx, lz = body_point(car, nx*sign, nz*sign)
                    self.dent(car, lx, lz, rel)
                    if crash:
                        # its own speed into the other car: what throws the driver out of a head-on
                        into = max(0., (h[0]*nx+h[1]*nz)*sign*v)
                        damage = min(CRASH_MAX, (rel-CRASH_MIN_SPEED)*CRASH_PER_MS+5)
                        into = min(into, rel)   # matching speeds is not a hard hit
                        self.crash_driver(car, into if into >= EJECT_SPEED else rel, lz, into >= EJECT_SPEED,
                                          damage, other["driver"])
                if rel >= CRASH_MIN_SPEED:
                    sa = .25*va+.35*(ha[0]*hb[0]+ha[1]*hb[1])*vb
                    sb = .25*vb+.35*(ha[0]*hb[0]+ha[1]*hb[1])*va
                    a["speed"], b["speed"] = [max(-SPEED_LIMIT, min(SPEED_LIMIT, v)) for v in (sa, sb)]
                    for car in (a, b):   # a shunted empty car rolls to a stop
                        if not car["driver"] and not car["ai"]:
                            self.rolling.setdefault(car["id"], 0)
                else:
                    a["speed"], b["speed"] = a["speed"]*.5, b["speed"]*.5
                for car in (a, b):
                    if car["ai"] and rel >= CRASH_MIN_SPEED:
                        self.side[car["id"]]["stun"] = CLOCK() + TRAFFIC_STUN
                a["slip"] *= .3
                b["slip"] *= .3

    def resolve_car_people(self, prev):
        circ = lambda q: car_circles(*q)
        one = lambda q: ((q[0], q[1]),)
        for car in self.cars.values():
            pc = prev[("c", car["id"])]
            cc = (car["x"], car["z"], car["yaw"])
            for player in self.players.values():
                p = player.body
                if player.down or player.thrown or p["car"] or p["y"] > 1.6 or abs(p["x"]-car["x"]) > 12 or abs(p["z"]-car["z"]) > 12:
                    continue
                pp = prev[("p", p["id"])]
                pcur = (p["x"], p["z"], 0.)
                n = sweep_steps(math.hypot(cc[0]-pc[0], cc[1]-pc[1]), math.hypot(pcur[0]-pp[0], pcur[1]-pp[1]))
                path_p = swept(pp, pcur, n)
                k = first_contact(swept(pc, cc, n), circ, CAR_R, path_p, one, PLAYER_R)
                if k is None:
                    continue
                fx, fz = heading(car["yaw"])
                sign = 1. if car["speed"] >= 0 else -1.
                speed = math.hypot(car["speed"], car["slip"])
                driver = car["driver"] or self.rolling.get(car["id"], 0)
                hit = driver and speed >= CAR_HIT_MIN_SPEED
                side = (p["x"]-car["x"])*fz*-1+(p["z"]-car["z"])*fx  # lateral side of the car's path
                lat = 1. if side >= 0 else -1.
                kv = min(KNOCK_MAX, .6*speed)
                kx, kz = fx*sign*kv-fz*lat*2.5, fz*sign*kv+fx*lat*2.5
                m = math.hypot(kx, kz)
                if m > KNOCK_MAX:
                    kx, kz = kx/m*KNOCK_MAX, kz/m*KNOCK_MAX
                if hit:
                    dmg = CAR_HIT_BASE+(speed-CAR_HIT_MIN_SPEED)*CAR_HIT_PER_MS
                    if self.cooled(("car", car["id"], p["id"]), CAR_HIT_COOLDOWN):
                        if speed >= TUMBLE_HIT_SPEED and not player.tumbling and CLOCK() >= player.tumble_free_at \
                                and CLOCK() >= player.invuln_until:
                            self.tumble(player, "hit", kx, kz, 3.)
                        self.hurt(player, dmg, "car", driver, dict(
                            kx=round(kx, 2), kz=round(kz, 2), speed=round(speed, 2),
                            knock=2 if speed >= KNOCKDOWN_SPEED else 1, car=car["id"]))
                        player.kick = [kx, kz]
                        self.dent(car, *body_point(car, p["x"]-car["x"], p["z"]-car["z"]), speed*.35)
                        car["speed"] *= .9
                else:
                    if car["driver"] and speed >= BUMP_MIN_SPEED and self.cooled(("bump", car["id"], p["id"]), 1.5):
                        self.event(dict(type="bump", id=p["id"], car=car["id"], speed=round(speed, 2),
                                        kx=round(kx, 2), kz=round(kz, 2)))
                    if k > 0:
                        p["x"], p["z"] = path_p[k-1][0], path_p[k-1][1]  # walked into it: stop at the edge
                depth, nx, nz = penetration(car_circles(*cc), CAR_R, ((p["x"], p["z"]),), PLAYER_R)
                if depth > 0:
                    move(p, nx*min(1.5, depth+.02), nz*min(1.5, depth+.02), PLAYER_R)

    def resolve_people(self, prev):
        live = [q for q in self.players.values() if not q.down and not q.thrown and not q.body["car"]]
        one = lambda q: ((q[0], q[1]),)
        for i, a in enumerate(live):
            for b in live[i+1:]:
                A, B = a.body, b.body
                if abs(A["y"]-B["y"]) > 1.2 or abs(A["x"]-B["x"]) > 6 or abs(A["z"]-B["z"]) > 6:
                    continue
                pa, pb = prev[("p", A["id"])], prev[("p", B["id"])]
                ca, cb = (A["x"], A["z"], 0.), (B["x"], B["z"], 0.)
                n = sweep_steps(math.hypot(ca[0]-pa[0], ca[1]-pa[1]), math.hypot(cb[0]-pb[0], cb[1]-pb[1]), 0)
                sa, sb = swept(pa, ca, n), swept(pb, cb, n)
                k = first_contact(sa, one, PLAYER_R, sb, one, PLAYER_R)
                if k is None:
                    continue
                if k > 0:  # would have crossed: stop both where they met
                    A["x"], A["z"], B["x"], B["z"] = sa[k-1][0], sa[k-1][1], sb[k-1][0], sb[k-1][1]
                depth, nx, nz = penetration(((A["x"], A["z"]),), PLAYER_R, ((B["x"], B["z"]),), PLAYER_R)
                if depth > 0:
                    if abs(nx)+abs(nz) > 0 and (A["x"], A["z"]) == (B["x"], B["z"]):
                        nx, nz = (1., 0.) if A["id"] < B["id"] else (-1., 0.)
                    push = min(.3, depth/2+.01)
                    move(A, -nx*push, -nz*push, PLAYER_R)
                    move(B, nx*push, nz*push, PLAYER_R)

    def contacts(self, prev):
        self.resolve_cars(prev)
        self.resolve_car_people(prev)
        self.resolve_people(prev)

    def tick(self, dt):
        now = CLOCK()
        prev = {("c", c["id"]): (c["x"], c["z"], c["yaw"]) for c in self.cars.values()}
        prev.update({("p", q.body["id"]): (q.body["x"], q.body["z"], 0.) for q in self.players.values()})
        walls = [hit for player in self.players.values() if (hit := player.step(self.cars, dt))]
        for car, lost in walls:
            self.wall_hit(car, lost)
        self.step_rolling(dt)
        if self.players:
            self.step_traffic(dt, now)
        self.contacts(prev)
        self.tick_roam(dt, now)
        self.step_repairs(now)
        for player in self.players.values():
            if player.down and now >= player.down_until:
                self.respawn(player)
            elif player.invuln_until and now >= player.invuln_until:
                player.invuln_until = 0.
                self.send_health(player)

    # ------------------------------------------------ crimes, police, cork pistol, courier (ROAM.md)
    def crime(self, player, kind):
        before = player.heat
        now, points = CLOCK(), CRIME_POINTS[kind]
        if before < 3:
            target = min(3., player.wanted + points)
        else:   # the top three stars come one at a time
            target = player.wanted + (1. if now - player.escalated >= HEAT_STEP_SECONDS else 0.)
        player.wanted = max(player.wanted, min(float(CRIME_CAP[kind]), target))
        player.unseen = 0.
        player.sync_roam()
        if player.heat > before:
            player.escalated = now
            if player.heat >= POLICE_FIRE_HEAT > before:
                self.say("Police: corks loaded. Break line of sight or keep sprinting.", "Police", only=player)
            self.say("Police: you are wanted (heat %d). Break line of sight, outrun them, or lie low." % player.heat, "Police", only=player)

    def clear_roam(self, player, delivery_too=True):
        player.wanted = player.unseen = 0.
        player.escalated, player.police_hits = -1e9, 0
        if delivery_too:
            player.delivery = None
        player.sync_roam()

    def new_officer(self, x, z, temp=False, target=0):
        o = dict(id=self.next_officer, x=x, z=z, yaw=0., speed=0., target=target,
                 ai=dict(temp=temp, goal=None, route=[], repath=0., stuck=0., stagger=0., arrest=0., scan=0., idle=0., free=0., fire=0.))
        self.next_officer += 1
        self.officers[o["id"]] = o
        return o

    def spawn_base(self):
        pt = patrol()
        n = self.officer_count
        for bank, count in ((pt.west, n//2), (pt.east, n-n//2)):
            for i in random.sample(bank, min(count, len(bank))):
                self.new_officer(*pt.nodes[i])

    def officer_pick_target(self, o):
        best, best_d = 0, 1e9
        for pl in self.players.values():
            if pl.down or pl.heat == 0:
                continue
            d = distance(o, pl.body)
            if d > OFFICER_CALL + (20. if pl.heat >= 5 else 0.):
                continue
            seen = d <= OFFICER_SIGHT and seg_clear(o["x"], o["z"], pl.body["x"], pl.body["z"], 0.)
            if seen:
                pl.unseen = 0.   # watched: heat does not decay
            if (seen or pl.heat >= 2 or o["target"] == pl.body["id"]) and d < best_d:
                best, best_d = pl.body["id"], d
        o["target"] = best

    def arrest(self, player):
        p = player.body
        player.get_up()
        p["y"] = .07
        fine = min(ARREST_FINE_MAX, int(player.profile["money"]*ARREST_FINE_PCT))
        player.profile["money"] -= fine
        self.eject(player)
        p.update(x=JAIL_POINT[0], z=JAIL_POINT[1], y=.07, speed=0.)
        player.vy, player.kick = 0., [0., 0.]
        player.invuln_until = CLOCK() + 2.
        self.clear_roam(player)
        self.send_health(player)
        self.event(dict(type="arrest", id=p["id"], fine=fine))
        self.say("Arrested. Fine $%d. You were released at the WHMH curb." % fine, "Police", only=player)
        print(f"arrest: {p['name']} fine {fine}", flush=True)

    def officer_step(self, o, pt, dt, now):
        ai = o["ai"]
        o["speed"] = 0.
        if now < ai["stagger"]:
            return
        ai["scan"] -= dt
        if ai["scan"] <= 0:
            ai["scan"] = .25
            self.officer_pick_target(o)
        target = self.players.get(o["target"])
        if target and (target.down or target.heat == 0 or distance(o, target.body) > OFFICER_DROP + (20. if target.heat >= 5 else 0.)):
            o["target"], target = 0, None
        goal, speed = None, 0.
        if target:
            ai["free"] = 0.
            tb = target.body
            d = distance(o, tb)
            speed = OFFICER_SPEEDS[target.heat]
            cornered = d <= ARREST_RANGE and not (tb["car"] and abs(tb["speed"]) > 2)
            if cornered:
                ai["arrest"] += dt
                if ai["arrest"] >= ARREST_TIMES[target.heat]:
                    self.arrest(target)
                    ai["arrest"] = 0.
                return
            ai["arrest"] = max(0., ai["arrest"]-dt)
            if self.police_fire(o, target, d, now):
                return
            if d < 25 and seg_clear(o["x"], o["z"], tb["x"], tb["z"], .3):
                goal, ai["route"] = (tb["x"], tb["z"]), []
            else:
                ai["repath"] -= dt
                if ai["repath"] <= 0 or not ai["route"]:
                    ai["repath"] = .5
                    ai["route"] = pt.route((o["x"], o["z"]), (tb["x"], tb["z"]))[1:]
                goal = ai["route"][0] if ai["route"] else (tb["x"], tb["z"])
        else:
            ai["free"] += dt
            if ai["idle"] > 0:
                ai["idle"] -= dt
                return
            ai["arrest"] = 0.
            if ai["goal"] is None or distance(o, dict(x=ai["goal"][0], z=ai["goal"][1])) < 1.2:
                if ai["goal"] is not None:
                    ai["idle"] = random.uniform(1., 4.)
                bank = pt.rockville if o["x"] < ROCKVILLE_X else (pt.west if o["x"] < 140 else pt.east)
                near = [pt.nodes[i] for i in bank if math.hypot(pt.nodes[i][0]-o["x"], pt.nodes[i][1]-o["z"]) < 45]
                ai["goal"] = random.choice(near) if near else None
                ai["route"] = []
                if ai["goal"] is None:
                    return
            if not ai["route"] or ai["repath"] <= 0:
                ai["repath"] = 3.
                ai["route"] = pt.route((o["x"], o["z"]), ai["goal"])[1:]
            ai["repath"] -= dt
            goal, speed = (ai["route"][0] if ai["route"] else ai["goal"]), OFFICER_WALK
        if ai["route"] and math.hypot(goal[0]-o["x"], goal[1]-o["z"]) < 1.2:
            ai["route"].pop(0)
            return
        dx, dz = goal[0]-o["x"], goal[1]-o["z"]
        m = math.hypot(dx, dz)
        if m < 1e-6:
            return
        dx, dz = dx/m*speed*dt, dz/m*speed*dt
        bx, bz = o["x"], o["z"]
        move(o, dx, dz, PLAYER_R)
        moved = math.hypot(o["x"]-bx, o["z"]-bz)
        o["speed"] = moved/dt
        o["yaw"] = math.atan2(-dx, -dz)
        ai["stuck"] = ai["stuck"]+dt if moved < .25*speed*dt else 0.
        if ai["stuck"] > 1.:
            ai["stuck"], ai["route"], ai["goal"] = 0., [], None
            ai["repath"] = 0.

    def police_fire(self, o, target, d, now):
        """Cork sidearm at POLICE_FIRE_HEAT and above. True when the target was arrested by it."""
        ai, b = o["ai"], target.body
        if target.heat < POLICE_FIRE_HEAT or target.tumbling or b["car"] or d > POLICE_FIRE_RANGE or now < ai["fire"] \
                or now < target.invuln_until or not seg_clear(o["x"], o["z"], b["x"], b["z"]):
            return False
        ai["fire"] = now + POLICE_FIRE_COOLDOWN
        o["yaw"] = math.atan2(-(b["x"]-o["x"]), -(b["z"]-o["z"]))
        hit = b["speed"] < POLICE_FIRE_DODGE
        self.event(dict(type="officer_shot", officer=o["id"], x=round(o["x"], 2), z=round(o["z"], 2),
                        tx=round(b["x"], 2), tz=round(b["z"], 2), vid=b["id"], hit=hit))
        if not hit:
            return False
        if now - target.police_hit_at > POLICE_HIT_MEMORY:
            target.police_hits = 0
        target.police_hit_at = now
        target.police_hits += 1
        if target.police_hits >= POLICE_HITS:
            self.arrest(target)
            return True
        amount = min(POLICE_DAMAGE, target.hp - 1)   # police corks never put anyone down
        if amount > 0:
            self.hurt(target, amount, "police")
        return False

    def tick_roam(self, dt, now):
        if not self.players:
            self.officers.clear()
            self.trails.clear()
            return
        self.record_trails(now)
        pt = patrol()
        if not self.officer_count:
            self.officers.clear()
        elif not any(not o["ai"]["temp"] for o in self.officers.values()):
            self.spawn_base()
        if self.officer_count and any(not pl.down and pl.body["x"] < ROCKVILLE_X for pl in self.players.values()) \
                and not any(o["x"] < ROCKVILLE_X for o in self.officers.values()):
            self.new_officer(*pt.nodes[random.choice(pt.rockville)])   # the small town has its own deputy while someone is there
        self.reinforce_t -= dt
        if self.reinforce_t <= 0:
            self.reinforce_t = min([REINFORCE_SECONDS[pl.heat] for pl in self.players.values()] or [8.])
            for pl in self.players.values():
                if pl.down or pl.heat < 2 or len(self.officers) >= OFFICERS_MAX or not self.officer_count:
                    continue
                have = sum(1 for o in self.officers.values() if o["target"] == pl.body["id"])
                spots = [n for n in pt.nodes if 40 <= math.hypot(n[0]-pl.body["x"], n[1]-pl.body["z"]) <= 75]
                if have < OFFICER_WANT[pl.heat] and spots:
                    self.new_officer(*random.choice(spots), temp=True, target=pl.body["id"])
        for o in list(self.officers.values()):
            self.officer_step(o, pt, dt, now)
            if o["ai"]["temp"] and o["ai"]["free"] > 20.:
                del self.officers[o["id"]]
        for pl in self.players.values():
            if pl.heat:
                pl.unseen += dt
                if pl.unseen >= (HEAT_DECAY_HIGH if pl.heat > 3 else HEAT_DECAY_SECONDS):
                    pl.unseen, pl.wanted = 0., max(0., pl.wanted-1.)
                    if pl.heat == 0:
                        self.say("Police: you lost them. Stay out of trouble.", "Police", only=pl)
            d = pl.delivery
            if d:
                b = pl.body
                step = math.hypot(b["x"]-d["last"][0], b["z"]-d["last"][1])
                if step <= 3.:
                    d["dist"] += step
                d["last"] = (b["x"], b["z"])
                if now - d["t0"] > DELIVERY_EXPIRES:
                    pl.delivery = None
                    self.say("Courier: the delivery went cold. Start a new one at either end.", "Courier", only=pl)
            if pl.ammo == 0 and pl.reload_at and now >= pl.reload_at:
                pl.ammo, pl.reload_at = AMMO_MAX, 0.
            pl.sync_roam()

    def equip(self, player, armed):
        if type(armed) is not bool or player.down or player.tumbling or player.body["car"] or not allow(player.equips, *EQUIP_LIMIT):
            return
        player.armed = armed
        player.sync_roam()

    def record_trails(self, now):
        """~1 s of (time, x, z) per player and officer so shots can be tested where the shooter saw the target."""
        live = set()
        for pl in self.players.values():
            key = ("p", pl.body["id"])
            live.add(key)
            self.trails.setdefault(key, deque(maxlen=TRAIL_LEN)).append((now, pl.body["x"], pl.body["z"]))
        for o in self.officers.values():
            key = ("o", o["id"])
            live.add(key)
            self.trails.setdefault(key, deque(maxlen=TRAIL_LEN)).append((now, o["x"], o["z"]))
        for key in [k for k in self.trails if k not in live]:
            del self.trails[key]

    def rewound(self, key, x, z, t):
        """Where the entity stood at time t (linear between samples); the current spot if there is no history."""
        trail = self.trails.get(key)
        if not trail or t >= trail[-1][0]:
            return x, z
        if t <= trail[0][0]:
            return trail[0][1], trail[0][2]
        prev = trail[0]
        for sample in trail:
            if sample[0] >= t:
                span = sample[0]-prev[0]
                k = (t-prev[0])/span if span > 0 else 1.
                return prev[1]+(sample[1]-prev[1])*k, prev[2]+(sample[2]-prev[2])*k
            prev = sample
        return x, z

    def reload(self, player):
        now = CLOCK()
        if not player.armed or player.down or player.tumbling or player.body["car"] or player.ammo >= AMMO_MAX or player.reload_at:
            return
        player.ammo, player.reload_at = 0, now + RELOAD_SECONDS
        player.sync_roam()

    def shoot(self, player, aim=None, lag=None):
        now, p = CLOCK(), player.body
        if not player.armed or player.down or player.tumbling or p["car"] or player.ammo <= 0 or now - player.last_shot < SHOT_COOLDOWN:
            return
        yaw = clean_aim(aim)
        if yaw is not None:
            p["yaw"] = yaw          # replicated aim: kept for AIM_HOLD s even while walking
            player.aim_until = now + AIM_HOLD
        seen = now - clean_lag(lag)  # the moment the shooter's screen was showing
        player.last_shot = now
        player.ammo -= 1
        if player.ammo == 0:
            player.reload_at = now + RELOAD_SECONDS
        fx, fz = heading(p["yaw"])
        ox, oz = p["x"], p["z"]
        ex, ez = ox + fx*SHOT_RANGE, oz + fz*SHOT_RANGE
        reach, cover = SHOT_RANGE, False
        for box in BOXES.near(min(ox, ex), min(oz, ez), max(ox, ex), max(oz, ez)):   # cover: the first footprint on the ray stops the shot
            t = seg_box_t(ox, oz, ex, ez, box)
            if t is not None and t*SHOT_RANGE < reach:
                reach, cover = t*SHOT_RANGE, True
        victim, kind, best = None, "", reach
        for other in self.players.values():
            o = other.body
            if other is player or other.down or o["car"] or abs(o["y"]-p["y"]) > 1.2:
                continue
            cx, cz = self.rewound(("p", o["id"]), o["x"], o["z"], seen)
            t = ray_circle_t(ox, oz, fx, fz, cx, cz, SHOT_RADIUS + SHOT_FORGIVE*math.hypot(cx-ox, cz-oz), reach)
            if t is not None and t < best:
                victim, kind, best = other, "player", t
        for off in self.officers.values():
            cx, cz = self.rewound(("o", off["id"]), off["x"], off["z"], seen)
            t = ray_circle_t(ox, oz, fx, fz, cx, cz, SHOT_RADIUS + SHOT_FORGIVE*math.hypot(cx-ox, cz-oz), reach)
            if t is not None and t < best:
                victim, kind, best = off, "officer", t
        end = min(best, reach)
        hit = kind or ("cover" if cover and best >= reach else "none")
        vid = victim.body["id"] if kind == "player" else victim["id"] if kind == "officer" else 0
        self.event(dict(type="shot", id=p["id"], x=round(ox, 2), z=round(oz, 2),
                        tx=round(ox+fx*end, 2), tz=round(oz+fz*end, 2), hit=hit, vid=vid))
        player.sync_roam()
        if kind == "player":
            self.hurt(victim, CORK_DAMAGE, "cork", p["id"])
        elif kind == "officer":
            self.hit_officer(player, victim)

    def hit_officer(self, attacker, officer):
        officer["ai"]["stagger"] = CLOCK() + STAGGER_SECONDS
        officer["speed"] = 0.
        self.crime(attacker, "officer")

    def activity(self, player):
        now, p = CLOCK(), player.body
        if player.down or player.tumbling or p["car"] or now - player.last_activity < .5 or not allow(player.activities, *ACTIVITY_LIMIT):
            return
        player.last_activity = now
        spot = next((i for i, pt in enumerate((WHMH_CURB, CLEARING))
                     if math.hypot(p["x"]-pt[0], p["z"]-pt[1]) <= ENDPOINT_RADIUS), None)
        d = player.delivery
        if spot is None:
            self.say("Courier: stand at the WHMH curb or at The Clearing and press E.", "Courier", only=player)
        elif d is None:
            if now - player.last_payout < DELIVERY_COOLDOWN:
                self.say("Courier: give it a few seconds before the next order.", "Courier", only=player)
                return
            player.delivery = dict(frm=spot, t0=now, dist=0., last=(p["x"], p["z"]))
            self.say("Courier: order picked up. Take it to %s, on foot at the door, and press E." %
                     ("The Clearing" if spot == 0 else "the WHMH curb"), "Courier", only=player)
        elif d["frm"] == spot:
            self.say("Courier: that is where you picked it up. Take it to the other end.", "Courier", only=player)
        else:
            need = math.hypot(CLEARING[0]-WHMH_CURB[0], CLEARING[1]-WHMH_CURB[1])*.9
            if now - d["t0"] < DELIVERY_MIN_SECONDS or d["dist"] < need:
                self.say("Courier: that was too quick to be a real trip. Actually deliver it.", "Courier", only=player)
                return
            player.delivery = None
            player.last_payout = now
            player.profile["money"] = min(MONEY_MAX, player.profile["money"] + DELIVERY_PAY)
            self.say("Courier: delivered! +$%d (cash $%d)." % (DELIVERY_PAY, player.profile["money"]), "Courier", only=player)
        player.sync_roam()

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
                car.update(x=x, z=z, yaw=0., speed=0., driver=0, slip=0., drift=0)
                self.rolling.pop(car["id"], None)
                self.repair(car)
            for cid in self.side:
                if self.cars[cid]["driver"] in self.players:
                    rider = self.players[self.cars[cid]["driver"]]
                    rider.body.update(car=0, speed=0)
                    rider.control = {}
                self.park_side_car(cid)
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
        elif kind == "punch":
            self.punch(player)
        elif kind == "shove":
            self.shove(player)
        elif kind == "emote":
            self.emote(player, msg.get("kind"))
        elif kind == "equip":
            self.equip(player, msg.get("armed"))
        elif kind == "shoot":
            self.shoot(player, msg.get("aim"), msg.get("lag"))
        elif kind == "reload":
            self.reload(player)
        elif kind == "ping":   # client RTT probe: echo the token (short int/str only)
            tok = msg.get("t")
            if type(tok) is int or type(tok) is str and len(tok) <= 16:
                player.enqueue(json.dumps(dict(type="pong", t=tok), separators=(",", ":")))
        elif kind == "activity":
            self.activity(player)
        elif kind == "admin":
            self.admin_command(player, msg)
        elif kind == "look":
            self.set_look(player, msg.get("look"))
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
            welcome = dict(type="welcome", id=pid, profile=player.profile, admin=player.admin,
                           hp=player.hp, max_hp=MAX_HP, max_heat=HEAT_MAX, interiors=WALK_INS,
                           tick=self.args.tick, crashes=True,
                           wrecks={cid: list(w["hits"]) for cid, w in self.wrecks.items()})
            if "look" in player.body:
                welcome["look"] = player.body["look"]
            player.enqueue(json.dumps(welcome))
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
                for cid, rider in list(self.rolling.items()):
                    if rider == pid:
                        self.rolling[cid] = 0
                for car in self.cars.values():
                    if car["driver"] == pid:
                        car.update(driver=0, speed=0., slip=0., drift=0)
                self.users.logout(ident, player.save())
                with contextlib.suppress(asyncio.CancelledError):
                    await writer
        except ConnectionClosed:
            pass

    async def simulate(self):
        dt = 1/self.args.tick
        last_save = CLOCK()
        due = CLOCK()
        while True:
            start = CLOCK()
            self.tick(dt)
            if self.players:
                bodies = [p.body for p in self.players.values()]
                cars = list(self.cars.values())
                def compact(row):
                    return {k:round(v,2) if isinstance(v,float) else v for k,v in row.items()}
                officers = [compact({k: o[k] for k in ("id", "x", "z", "yaw", "speed", "target")}) for o in self.officers.values()]
                payload = json.dumps(dict(type="state", players=list(map(compact,bodies)),
                                          cars=[compact(wire_car(c)) for c in cars], officers=officers),
                                     separators=(",",":"))
                for player in self.players.values():
                    player.enqueue(payload)
                if start - last_save > 30:
                    for player in self.players.values():
                        self.users.save(player.identity, player.save())
                    last_save = start
            # fixed schedule: sleeping "dt minus work" drifts low at 30 Hz
            due = max(due + dt, CLOCK() - dt)
            await asyncio.sleep(max(0, due-CLOCK()))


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
                         ping_interval=15,ping_timeout=45)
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
    parser.add_argument("--tick", type=int, choices=range(10,31), default=TICK_DEFAULT)
    parser.add_argument("--admin", action="append", default=["ag"],
                        help="verified member name with admin rights (repeatable; default: ag)")
    parser.add_argument("--respawn-delay", type=float, default=RESPAWN_SECONDS,
                        help="seconds a downed player waits before respawning (0.2-30)")
    parser.add_argument("--officers", type=int, choices=range(0, OFFICERS_BASE+3), default=OFFICERS_BASE,
                        help="roaming foot officers (0 turns the police off)")
    parser.add_argument("--traffic", type=int, choices=range(0, TRAFFIC_MAX+1), default=TRAFFIC_DEFAULT,
                        help="AI traffic cars (0 turns traffic off)")
    parser.add_argument("--parked", type=int, choices=range(0, len(PARKED_SPOTS)+1), default=PARKED_DEFAULT,
                        help="stealable parked cars")
    parser.add_argument("--cert")
    parser.add_argument("--key")
    parser.add_argument("--origin", action="append", default=[])
    options = parser.parse_args()
    options.respawn_delay = max(.2, min(30., options.respawn_delay))
    asyncio.run(main(options))
