"""Gesture and movement clips the CC0 library does not have, posed on its own skeleton, plus the hand props.

Run (repeatable):
  flatpak run --filesystem=<project> org.blender.Blender -b --python <project>/tools/blender/build_anims.py

Writes scripts/gfx/extra_clips.gd: per clip, keyframes of each posed bone's global turn away from its rest
pose (in the game skeleton's axes), so it retargets onto any body; bones not listed keep playing whatever the body
was doing. Writes assets/characters/anims/props.glb: cup, burger, phone and cigarette, in rest space of hand_r, placed
so they sit upright where the clip uses them.
Blender space: +Z up, the character faces -Y, their right hand is at -X.
"""
import bpy, json, math, os
from mathutils import Vector, Quaternion, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = ROOT + "/assets/characters/anims/"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ROOT + "/assets/characters/ual/ual.glb")
ARM = next(o for o in bpy.data.objects if o.type == "ARMATURE")
J = {b.name: ARM.matrix_world @ b.head_local for b in ARM.data.bones}
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
FWD = -Y
SIDE = {"r": -1.0, "l": 1.0}
TORSO = ["spine_01", "spine_02", "spine_03", "neck_01", "clavicle_l", "clavicle_r"]


def turn(pitch=0.0, yaw=0.0, roll=0.0):
    """degrees; pitch + leans forward, yaw + turns to the character's left, roll + tips to the left"""
    return (Quaternion(Z, math.radians(yaw)) @ Quaternion(X, math.radians(pitch))
            @ Quaternion(Y, math.radians(roll)))


def aim(carry, a, b, to):
    """rest bone a->b carried by `carry`, then swung to point along `to`"""
    return (carry @ (J[b] - J[a])).rotation_difference(Vector(to)) @ carry


def pose(hips=(0, 0, 0), torso=(0, 0, 0), head=(0, 0, 0), hands=None, arms=None, legs=None, twist=None):
    """one keyframe -> ({bone: delta}, hips offset, {side: wrist position})"""
    d, wrists = {}, {}
    body = turn(*torso)
    for b in TORSO:
        d[b] = body
    d["pelvis"] = turn(torso[0] * 0.35, torso[1] * 0.3, torso[2] * 0.3)
    d["Head"] = turn(*head) @ body
    off = Vector(hips)
    pelvis = J["pelvis"] + off

    def carried(p):
        return pelvis + body @ (J[p] - J["pelvis"])

    for s in ("r", "l"):
        up, lo, hand = "upperarm_" + s, "lowerarm_" + s, "hand_" + s
        k = SIDE[s]
        if hands and s in hands:     # two-bone IK to a wrist position
            target, pole = Vector(hands[s][0]), Vector(hands[s][1])
            sh = carried(up)
            l1, l2 = (J[lo] - J[up]).length, (J[hand] - J[lo]).length
            u = target - sh
            dist = max(abs(l1 - l2) + 0.01, min(u.length, l1 + l2 - 0.005))
            u.normalize()
            a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
            v = (pole - u * pole.dot(u)).normalized()
            elbow = sh + u * a + v * math.sqrt(max(0.0, l1 * l1 - a * a))
            d[up] = aim(body, up, lo, elbow - sh)
            d[lo] = aim(d[up], lo, hand, sh + u * dist - elbow)
            wrists[s] = sh + u * dist
        elif arms and s in arms:     # plain directions: (upper, lower) as (out, forward, up)
            (a, b) = arms[s]
            d[up] = aim(body, up, lo, (a[0] * k, -a[1], a[2]))
            d[lo] = aim(d[up], lo, hand, (b[0] * k, -b[1], b[2]))
        if up in d:
            roll = (twist or {}).get(s, 0.0)
            along = d[lo] @ (J[hand] - J[lo])
            d[hand] = Quaternion(along.normalized(), math.radians(roll)) @ d[lo]
            for f in ("thumb", "index", "middle", "ring", "pinky"):
                for n in (1, 2, 3):
                    name = "%s_0%d_%s" % (f, n, s)
                    if name in J:      # fingers curl round whatever is held
                        fwd = d[hand] @ (J["middle_01_" + s] - J[hand]).normalized()
                        axis = fwd.cross(d[hand] @ Vector((0, 0, -1)))
                        curl = 28.0 * n if f != "thumb" else 10.0 * n
                        d[name] = Quaternion(axis.normalized(), math.radians(curl)) @ d[hand]
        th, ca, ft = "thigh_" + s, "calf_" + s, "foot_" + s
        if legs and s in legs:       # (thigh, shin) directions as (out, forward, up)
            (a, b) = legs[s]
            d[th] = aim(d["pelvis"], th, ca, (a[0] * k, -a[1], a[2]))
            d[ca] = aim(d[th], ca, ft, (b[0] * k, -b[1], b[2]))
            d[ft] = d[ca].slerp(Quaternion(), 0.5)
    return d, off, wrists


def conv(q):
    return [round(q.x, 5), round(q.z, 5), round(-q.y, 5), round(q.w, 5)]


CLIPS, POSES = {}, {}


def clip(name, keys, loop=False):
    built = [(t, pose(**kw)) for t, kw in keys]
    bones = []
    for _t, (d, _o, _w) in built:
        bones += [b for b in d if b not in bones]
    rows = []
    for t, (d, off, _w) in built:
        rows.append([t, [conv(d.get(b, Quaternion())) for b in bones], [round(off.x, 4), round(off.z, 4), round(-off.y, 4)]])
    CLIPS[name] = {"len": keys[-1][0], "loop": loop, "bones": bones, "keys": rows,
                   "hips": any(k[1].get("hips") for k in keys)}
    POSES[name] = built


# ---------------------------------------------------------------- hand and mouth gestures (upper body only)
head_z = J["Head"].z
MOUTH = Vector((-0.02, -0.12, head_z + 0.03))
REST_R = ((-0.27, -0.12, 1.02), (-1, 0.6, 0))
CARRY = (-0.2, -0.28, 1.17)
AT_LIPS = (-0.075, -0.21, head_z - 0.03)
POLE_R = (-0.8, 0.2, -0.8)


def only_r(wrist, pole=POLE_R, **kw):
    d = {"hands": {"r": (wrist, pole)}}
    d.update(kw)
    return d


clip("Drink", [(0.0, only_r(CARRY, twist={"r": 80})), (0.55, only_r(AT_LIPS, twist={"r": 80}, head=(-4, 0, 0))),
               (1.0, only_r((AT_LIPS[0], AT_LIPS[1], AT_LIPS[2] + 0.02), twist={"r": 80}, head=(-16, 0, 0))),
               (1.45, only_r((AT_LIPS[0], AT_LIPS[1], AT_LIPS[2] + 0.02), twist={"r": 80}, head=(-16, 0, 0))),
               (2.0, only_r(CARRY, twist={"r": 80})), (2.6, only_r(CARRY, twist={"r": 80}))])
clip("Eat", [(0.0, only_r(CARRY, twist={"r": 60})), (0.45, only_r(AT_LIPS, twist={"r": 60}, head=(10, 0, 0))),
             (0.75, only_r(AT_LIPS, twist={"r": 60}, head=(2, 0, 0))), (1.1, only_r(CARRY, twist={"r": 60}, head=(6, 0, 0))),
             (1.35, only_r(CARRY, twist={"r": 60}, head=(-3, 0, 0))), (1.6, only_r(CARRY, twist={"r": 60}, head=(5, 0, 0))),
             (2.0, only_r(AT_LIPS, twist={"r": 60}, head=(10, 0, 0))), (2.3, only_r(AT_LIPS, twist={"r": 60}, head=(2, 0, 0))),
             (2.8, only_r(CARRY, twist={"r": 60}))])
EAR = (-0.14, -0.05, head_z - 0.02)
clip("Phone_Talk", [(0.0, only_r(EAR, (-1.0, -0.2, -0.6), twist={"r": 90}, head=(0, 0, 0))),
                    (0.9, only_r(EAR, (-1.0, -0.2, -0.6), twist={"r": 90}, head=(6, 9, -6))),
                    (1.9, only_r(EAR, (-1.0, -0.2, -0.6), twist={"r": 90}, head=(-3, -6, -5))),
                    (3.0, only_r(EAR, (-1.0, -0.2, -0.6), twist={"r": 90}, head=(0, 0, 0)))], True)
LOOK = (-0.1, -0.3, 1.27)
clip("Phone_Look", [(0.0, only_r(LOOK, head=(26, -5, 0))), (1.4, only_r((LOOK[0], LOOK[1], LOOK[2] + 0.012), head=(30, -2, 0))),
                    (3.0, only_r(LOOK, head=(26, -5, 0)))], True)
DRAG = (-0.07, -0.2, head_z - 0.02)
LOW = (-0.3, -0.14, 1.0)
clip("Smoke", [(0.0, only_r(LOW, twist={"r": 40})), (0.5, only_r(DRAG, twist={"r": 90})), (1.2, only_r(DRAG, twist={"r": 90})),
               (1.8, only_r(LOW, twist={"r": 40}, head=(-8, 0, 0))), (3.2, only_r(LOW, twist={"r": 40}, head=(-3, 8, 0)))], True)
WAVE = lambda x: only_r((x, -0.12, head_z + 0.12), (-0.6, 0.1, -1.0), twist={"r": -20}, head=(0, 0, 3))
clip("Wave", [(0.0, WAVE(-0.45)), (0.25, WAVE(-0.28)), (0.5, WAVE(-0.47)), (0.75, WAVE(-0.28)), (1.0, WAVE(-0.45))], True)
CROSS = {"r": ((0.14, -0.29, 1.3), (-1, -0.3, -0.3)), "l": ((-0.15, -0.25, 1.24), (1, -0.3, -0.3))}
clip("Arms_Crossed", [(0.0, {"hands": CROSS}), (2.0, {"hands": CROSS, "head": (3, 12, 0)}),
                      (4.0, {"hands": CROSS, "head": (0, -10, 0)}), (6.0, {"hands": CROSS})])

# ---------------------------------------------------------------- idle fidgets
clip("Look_Around", [(0.0, {}), (0.7, {"head": (0, 55, 0), "torso": (0, 12, 0)}), (1.7, {"head": (-4, 50, 0), "torso": (0, 10, 0)}),
                     (2.6, {"head": (2, -48, 0), "torso": (0, -12, 0)}), (3.5, {"head": (0, -40, 0), "torso": (0, -8, 0)}), (4.2, {})])
clip("Stretch", [(0.0, {"arms": {s: ((0.15, 0, -1), (0.05, 0.1, -1)) for s in "rl"}}),
                 (1.0, {"torso": (-12, 0, 0), "head": (-18, 0, 0), "arms": {s: ((0.8, 0, 0.55), (0.1, 0.1, 1)) for s in "rl"}}),
                 (2.0, {"torso": (-15, 0, 4), "head": (-20, 0, 0), "arms": {s: ((0.55, -0.1, 0.8), (-0.15, 0, 1)) for s in "rl"}}),
                 (3.2, {"arms": {s: ((0.15, 0, -1), (0.05, 0.1, -1)) for s in "rl"}})])

# ---------------------------------------------------------------- parachute
RISERS = {"r": ((-0.25, -0.02, 1.78), (-1, 0.1, -0.5)), "l": ((0.25, -0.02, 1.78), (1, 0.1, -0.5))}


def hang(swing, pitch=0.0):
    return {"hands": RISERS, "torso": (pitch, 0, 0), "head": (10, 0, 0),
            "legs": {"r": ((0.1, 0.3 + swing, -1), (0.02, -0.25 + swing, -1)), "l": ((0.1, 0.22 - swing, -1), (0.02, -0.35 - swing, -1))}}


clip("Chute_Hang", [(0.0, hang(0.0)), (0.9, hang(0.09)), (1.8, hang(0.0, 3)), (2.7, hang(-0.07)), (3.6, hang(0.0))], True)


def fall(f):
    return {"torso": (68, 0, 0), "head": (-52, 0, 0), "hips": (0, 0, 0.0),
            "arms": {s: ((1, 0.25 + f, 0.1), (0.45, 0.85, 0.3 - f)) for s in "rl"},
            "legs": {"r": ((0.35, -0.75, -0.6 + f), (0.2, -1, 0.35)), "l": ((0.35, -0.75, -0.6 - f), (0.2, -1, 0.3))}}


clip("Freefall", [(0.0, fall(0.0)), (0.16, fall(0.07)), (0.32, fall(0.0)), (0.48, fall(-0.07)), (0.64, fall(0.0))], True)

# ---------------------------------------------------------------- vaulting (time is progress 0..1 of Vault's arc)
# over: plant the left hand, whip both legs past on the right
clip("Vault_Over", [
    (0.0, {"torso": (20, 0, 0), "head": (-10, 0, 0), "arms": {"r": ((0.3, 0.4, -1), (0.1, 1, -0.2)), "l": ((0.25, 0.8, -0.4), (0.0, 1, -0.3))},
           "legs": {"r": ((0.05, -0.4, -1), (0, -0.8, -0.6)), "l": ((0.05, 0.7, -0.7), (0, 0.1, -1))}}),
    (0.28, {"torso": (38, 0, 18), "head": (-25, 0, -10), "hands": {"l": ((0.3, -0.45, 0.82), (0.8, 0.4, 0.3))},
            "arms": {"r": ((1, 0.1, 0.0), (0.7, 0.4, 0.5))},
            "legs": {"r": ((0.55, 0.7, -0.2), (0.2, -0.3, -1)), "l": ((-0.1, 0.9, -0.3), (0.1, -0.2, -1))}}),
    (0.55, {"torso": (22, 0, 38), "head": (-18, 0, -22), "hips": (-0.12, 0, 0.02), "hands": {"l": ((0.28, -0.1, 0.72), (0.9, 0.3, 0.4))},
            "arms": {"r": ((1, 0, 0.35), (0.6, 0.2, 0.9))},
            "legs": {"r": ((1, 0.55, 0.05), (0.7, 0.3, -0.6)), "l": ((0.3, 0.95, 0.0), (0.5, 0.2, -0.85))}}),
    (0.8, {"torso": (8, 0, 8), "arms": {"r": ((0.7, 0.3, -0.4), (0.4, 0.8, -0.1)), "l": ((0.5, -0.3, -0.8), (0.3, 0.2, -1))},
           "legs": {"r": ((0.1, 0.65, -0.7), (0.05, 0.2, -1)), "l": ((0.1, 0.35, -0.9), (0.05, -0.5, -0.9))}}),
    (1.0, {"torso": (18, 0, 0), "hips": (0, 0, -0.16), "arms": {s: ((0.4, 0.25, -1), (0.2, 0.7, -0.7)) for s in "rl"},
           "legs": {s: ((0.12, 0.6, -0.8), (0.04, -0.45, -0.9)) for s in "rl"}})])
# up: both hands on the lip, press, get a knee over, stand
clip("Climb_Up", [
    (0.0, {"torso": (-4, 0, 0), "head": (-24, 0, 0), "arms": {s: ((0.25, 0.45, 0.9), (0.02, 0.5, 0.9)) for s in "rl"},
           "legs": {s: ((0.06, 0.25, -1), (0, -0.3, -1)) for s in "rl"}}),
    (0.3, {"torso": (16, 0, 0), "head": (-22, 0, 0), "arms": {s: ((0.75, 0.3, -0.15), (-0.25, 0.85, 0.3)) for s in "rl"},
           "legs": {"r": ((0.1, 0.5, -0.85), (0, -0.6, -0.8)), "l": ((0.08, 0.1, -1), (0, -0.4, -0.9))}}),
    (0.58, {"torso": (48, 0, 0), "head": (-32, 0, 0), "arms": {s: ((0.35, 0.15, -0.95), (0.05, 0.1, -1)) for s in "rl"},
            "legs": {"r": ((0.45, 0.95, 0.15), (0.1, -0.75, -0.65)), "l": ((0.08, -0.25, -1), (0, -0.7, -0.7))}}),
    (0.82, {"torso": (38, 0, 0), "head": (-20, 0, 0), "hips": (0, -0.05, -0.3), "arms": {s: ((0.3, 0.45, -0.85), (0.1, 0.8, -0.6)) for s in "rl"},
            "legs": {"r": ((0.14, 0.95, -0.35), (0.04, -0.3, -1)), "l": ((0.12, 0.3, -0.95), (0.02, -0.95, -0.3))}}),
    (1.0, {"torso": (10, 0, 0), "hips": (0, 0, -0.06), "arms": {s: ((0.2, 0.1, -1), (0.1, 0.35, -0.9)) for s in "rl"},
           "legs": {s: ((0.08, 0.3, -0.95), (0.03, -0.2, -1)) for s in "rl"}})])

os.makedirs(OUT, exist_ok=True)
# a script rather than a .json so that exported builds carry it without an include filter
with open(ROOT + "/scripts/gfx/extra_clips.gd", "w") as f:
    f.write("extends RefCounted\n## Generated by tools/blender/build_anims.py: do not edit.\n\nconst CLIPS := ")
    f.write(json.dumps(CLIPS, separators=(",", ":")) + "\n")


# ---------------------------------------------------------------- props, placed in hand_r's rest space
def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = 0.6
    return m


GLASS = mat("glass", (0.75, 0.42, 0.06))
FOAM = mat("foam", (0.85, 0.82, 0.72))
BUN = mat("bun", (0.55, 0.3, 0.08))
MEAT = mat("meat", (0.12, 0.04, 0.02))
GREEN = mat("lettuce", (0.12, 0.35, 0.05))
BLACK = mat("black", (0.015, 0.015, 0.02))
SCREEN = mat("screen", (0.12, 0.3, 0.55))
WHITE = mat("paper", (0.85, 0.83, 0.78))
EMBER = mat("ember", (0.9, 0.2, 0.02))


def part(op, material, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), **kw):
    op(location=loc, rotation=rot, **kw)
    o = bpy.context.object
    o.scale = scale
    o.data.materials.append(material)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return o


cyl = bpy.ops.mesh.primitive_cylinder_add
cube = bpy.ops.mesh.primitive_cube_add
ico = bpy.ops.mesh.primitive_ico_sphere_add


def prop(name, pieces, clip_name, key, offset):
    """pieces are modelled round the origin, upright; they go `offset` from the wrist as posed at clip[key]"""
    d, _off, wrists = POSES[clip_name][key][1]
    q = d["hand_r"]
    wrist = wrists["r"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in pieces:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    if len(pieces) > 1:
        bpy.ops.object.join()
    o = bpy.context.object
    o.name = o.data.name = name
    back = Matrix.Translation(J["hand_r"]) @ q.inverted().to_matrix().to_4x4() @ Matrix.Translation(Vector(offset))
    o.data.transform(back)


prop("cup", [part(cyl, GLASS, (0, 0, 0), vertices=12, radius=0.033, depth=0.12),
             part(cyl, FOAM, (0, 0, 0.065), vertices=12, radius=0.034, depth=0.014)], "Drink", 1, (0.04, -0.045, 0.035))
prop("burger", [part(cyl, BUN, (0, 0, 0.022), vertices=12, radius=0.05, depth=0.022), part(cyl, MEAT, (0, 0, 0.002), vertices=12, radius=0.052, depth=0.018),
                part(cyl, GREEN, (0, 0, -0.01), vertices=10, radius=0.056, depth=0.007), part(cyl, BUN, (0, 0, -0.022), vertices=12, radius=0.048, depth=0.016)],
     "Eat", 1, (0.045, -0.05, 0.035))
prop("phone", [part(cube, BLACK, size=1, scale=(0.07, 0.012, 0.145)), part(cube, SCREEN, (0, 0.0065, 0), size=1, scale=(0.062, 0.002, 0.128))],
     "Phone_Look", 0, (0.035, -0.045, 0.05))
prop("cigarette", [part(cyl, WHITE, rot=(math.pi / 2, 0, 0), vertices=6, radius=0.005, depth=0.075),
                   part(cyl, EMBER, (0, -0.04, 0), rot=(math.pi / 2, 0, 0), vertices=6, radius=0.0052, depth=0.008)], "Smoke", 1, (0.045, -0.06, 0.02))
bpy.ops.export_scene.gltf(filepath=OUT + "props.glb", export_format="GLB", export_animations=False, export_yup=True)
print("clips:", ", ".join(CLIPS))
