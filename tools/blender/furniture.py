# Builds assets/props/furniture.glb: every indoor prop as one named mesh, standing on y = 0, front toward +Z.
# Run: flatpak run --filesystem=$PWD org.blender.Blender -b --python $PWD/tools/blender/furniture.py -- $PWD/assets/props/furniture.glb
# All coordinates are Godot's (x right, y up, z toward the viewer). Material names matter to scripts/gfx/furniture_kit.gd:
# "tint*" takes the placement's colour, "glow*" is unlit, "glass*" is see-through; everything else is vertex colour.
import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix

out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(7)
mats = {}
parts = []


def M(name, rgb):
    if name not in mats:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*[c ** 2.2 for c in rgb], 1)
        b.inputs["Roughness"].default_value = 0.7
        mats[name] = m
    return mats[name]


TINT = M("tint", (1.0, 1.0, 1.0))
TINT2 = M("tint2", (0.80, 0.80, 0.80))
TINT3 = M("tint3", (0.60, 0.60, 0.60))
wood = M("wood", (0.48, 0.30, 0.17))
woodl = M("woodlight", (0.62, 0.43, 0.25))
woodd = M("wooddark", (0.29, 0.17, 0.09))
black = M("black", (0.08, 0.08, 0.09))
dark = M("dark", (0.17, 0.17, 0.19))
chrome = M("chrome", (0.74, 0.76, 0.80))
steel = M("steel", (0.52, 0.55, 0.60))
steeld = M("steeldark", (0.34, 0.36, 0.40))
brass = M("brass", (0.82, 0.64, 0.26))
white = M("white", (0.90, 0.90, 0.86))
cream = M("cream", (0.90, 0.85, 0.70))
red = M("red", (0.62, 0.15, 0.13))
redd = M("reddark", (0.43, 0.09, 0.09))
green = M("green", (0.24, 0.42, 0.25))
greend = M("greendark", (0.15, 0.29, 0.18))
felt = M("felt", (0.10, 0.38, 0.24))
blue = M("blue", (0.24, 0.35, 0.55))
navy = M("navy", (0.12, 0.17, 0.30))
yellow = M("yellow", (0.88, 0.69, 0.22))
orange = M("orange", (0.84, 0.44, 0.14))
amber = M("amber", (0.60, 0.35, 0.09))
brown = M("brown", (0.34, 0.17, 0.07))
terra = M("terra", (0.62, 0.31, 0.19))
card = M("card", (0.64, 0.49, 0.31))
tape = M("tape", (0.78, 0.69, 0.48))
cash = M("cash", (0.38, 0.56, 0.36))
cheese = M("cheese", (0.95, 0.74, 0.20))
wax = M("wax", (0.66, 0.13, 0.11))
foam = M("foam", (0.96, 0.94, 0.87))
screen = M("glow_screen", (0.34, 0.54, 0.72))
screeng = M("glow_green", (0.35, 0.80, 0.52))
bulb = M("glow_bulb", (1.0, 0.91, 0.66))
glass = M("glass", (0.66, 0.84, 0.92))


def B(p):  # Godot -> Blender
    return Vector((p[0], -p[2], p[1]))


def link(bm, mat, bevel=0.0, smooth=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("p")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("p", me)
    bpy.context.collection.objects.link(o)
    me.materials.append(mat)
    bpy.context.view_layer.objects.active = o
    if bevel > 0:
        mod = o.modifiers.new("b", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        mod.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier="b")
    if smooth:
        for f in o.data.polygons:
            f.use_smooth = True
        o.data.set_sharp_from_angle(angle=math.radians(40))
    parts.append(o)
    return o


def box(w, h, d, x, y, z, mat, bevel=0.008, rx=0.0, ry=0.0, rz=0.0):
    """Box centred on (x, y, z); rotations are Godot's about that centre."""
    R = Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rx, 3, "X") @ Matrix.Rotation(rz, 3, "Z")
    bm = bmesh.new()
    vs = []
    for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
        p = R @ Vector((sx * w / 2, sy * h / 2, sz * d / 2))
        vs.append(bm.verts.new(B((p.x + x, p.y + y, p.z + z))))
    for f in ((0, 1, 2, 3), (5, 4, 7, 6), (4, 0, 3, 7), (1, 5, 6, 2), (3, 2, 6, 7), (4, 5, 1, 0)):
        bm.faces.new([vs[i] for i in f])
    return link(bm, mat, min(bevel, min(w, h, d) * 0.3))


def lathe(profile, x, z, mat, n=12, y=0.0, smooth=True):
    """Turned part: profile [(radius, height), ...] from bottom to top around the vertical through (x, z)."""
    bm = bmesh.new()
    rings = []
    for r, h in profile:
        rings.append([bm.verts.new(B((x + math.cos(a) * r, y + h, z + math.sin(a) * r))) for a in (2 * math.pi * i / n for i in range(n))])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return link(bm, mat, 0.0, smooth)


def cyl(r, y0, y1, x, z, mat, n=12, r1=None):
    return lathe([(r, y0), (r if r1 is None else r1, y1)], x, z, mat, n)


def rod(a, b, r, mat, n=8):
    """Cylinder from point a to point b."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    bm = bmesh.new()
    ends = [[bm.verts.new(B(c + (u * math.cos(t) + v * math.sin(t)) * r)) for t in (2 * math.pi * i / n for i in range(n))] for c in (a, b)]
    for i in range(n):
        bm.faces.new((ends[0][i], ends[0][(i + 1) % n], ends[1][(i + 1) % n], ends[1][i]))
    bm.faces.new(ends[0])
    bm.faces.new(ends[1])
    return link(bm, mat, 0.0, True)


def loop(points, r, mat, n=6):
    for p, q in zip(points, points[1:]):
        rod(p, q, r, mat, n)


def ring(rad, r, y, mat, x=0.0, z=0.0, n=16):
    loop([(x + math.cos(2 * math.pi * i / n) * rad, y, z + math.sin(2 * math.pi * i / n) * rad) for i in range(n + 1)], r, mat)


def vring(rad, r, x, y, z, mat, n=16, tube_n=6):
    loop([(x + math.cos(2 * math.pi * i / n) * rad, y + math.sin(2 * math.pi * i / n) * rad, z) for i in range(n + 1)], r, mat, tube_n)


def ball(r, x, y, z, mat, sy=1.0, n=10):
    prof = [(max(r * math.sin(math.pi * i / 6), r * 0.08), -r * sy * math.cos(math.pi * i / 6)) for i in range(7)]
    return lathe(prof, x, z, mat, n, y)


def prism(pts, depth, mat, z=0.0, bevel=0.008):
    """A front silhouette [(x, y), ...] extruded to `depth` along z."""
    bm = bmesh.new()
    a = [bm.verts.new(B((x, y, z - depth / 2))) for x, y in pts]
    b = [bm.verts.new(B((x, y, z + depth / 2))) for x, y in pts]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((a[i], b[i], b[j], a[j]))
    return link(bm, mat, bevel)


def disc(r, x, y, z, depth, mat, n=20):
    prism([(x + math.cos(2 * math.pi * k / n) * r, y + math.sin(2 * math.pi * k / n) * r) for k in range(n)], depth, mat, z, 0.0)


def done(name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    o.data.name = name
    parts.clear()


# ------------------------------------------------------------------ small goods
def bottle(x, y, z, body, label=cream, h=0.3, r=0.042):
    lathe([(r * 0.85, 0), (r, 0.012), (r, h * 0.56), (r * 0.42, h * 0.72), (r * 0.36, h * 0.93), (r * 0.44, h * 0.94), (r * 0.44, h)], x, z, body, 8, y)
    lathe([(r * 1.05, h * 0.18), (r * 1.05, h * 0.44)], x, z, label, 8, y)


def goods_row(x0, x1, y, z, kinds):
    """Faced-up groups of the same product with air between them: a tidy shelf, not a jumble."""
    x = x0
    cols = [redd, blue, greend, yellow, orange, navy]
    while True:
        k = random.choice(kinds)
        col = random.choice(cols)
        n = random.randint(2, 3)
        w = {"can": 0.12, "jar": 0.13, "carton": 0.15, "bottle": 0.11, "bag": 0.17, "book": 0.052}[k]
        if k == "book":
            n = random.randint(5, 9)
        if x + w * n > x1:
            return
        h = random.uniform(0.2, 0.28)
        for i in range(n):
            c = x + w * (i + 0.5)
            if k == "can":
                cyl(0.05, y, y + 0.15, c, z, chrome, 6)
                cyl(0.053, y + 0.02, y + 0.128, c, z, col, 6)
            elif k == "jar":
                lathe([(0.05, 0), (0.055, 0.13), (0.038, 0.16)], c, z, amber if col in (yellow, orange) else redd, 6, y)
                cyl(0.042, y + 0.158, y + 0.183, c, z, cream, 6)
            elif k == "carton":
                box(0.13, h, 0.11, c, y + h / 2, z, col, 0.0)
                box(0.1, h * 0.3, 0.006, c, y + h * 0.56, z + 0.057, cream, 0.0)
            elif k == "bottle":
                body = greend if col in (greend, blue, navy) else brown
                lathe([(0.04, 0), (0.042, (h + 0.05) * 0.56), (0.017, (h + 0.05) * 0.74), (0.017, h + 0.05)], c, z, body, 6, y)
                cyl(0.045, y + (h + 0.05) * 0.18, y + (h + 0.05) * 0.44, c, z, col, 6)
            elif k == "bag":
                box(0.15, 0.19, 0.08, c, y + 0.095, z, col, 0.025)
                box(0.1, 0.07, 0.006, c, y + 0.095, z + 0.042, cream, 0.0)
            else:
                bh = random.uniform(0.25, 0.33)
                box(0.046, bh, 0.2, c, y + bh / 2, z, random.choice([redd, navy, greend, brown, cream, dark]), 0.0)
                box(0.048, 0.025, 0.006, c, y + bh * 0.78, z + 0.1, brass, 0.0)
        x += w * n + random.uniform(0.04, 0.09)


# ------------------------------------------------------------------ seats
def stool(name, top, cush, r=0.2):
    lathe([(0.21, 0.0), (0.21, 0.018), (0.12, 0.045), (0.05, 0.07)], 0, 0, chrome, 16)
    cyl(0.038, 0.06, top - 0.09, 0, 0, chrome, 10)
    fy = min(0.3, top * 0.42)
    ring(0.15, 0.014, fy, chrome)
    for a in range(3):
        t = a * 2.0944
        rod((math.cos(t) * 0.035, fy, math.sin(t) * 0.035), (math.cos(t) * 0.15, fy, math.sin(t) * 0.15), 0.011, chrome, 6)
    cyl(0.1, top - 0.095, top - 0.075, 0, 0, steeld, 12)
    lathe([(r * 0.9, top - 0.082), (r, top - 0.072), (r, top - 0.05)], 0, 0, chrome, 16)
    lathe([(r * 0.98, top - 0.05), (r * 1.03, top - 0.035), (r, top - 0.014), (r * 0.8, top), (r * 0.1, top + 0.004)], 0, 0, cush, 16)
    done(name)


stool("bar_stool", 0.76, red)
stool("counter_stool", 0.65, TINT)
stool("teller_stool", 0.70, dark, 0.18)

# wooden ladder-back chair, seat top 0.50
for x in (-0.2, 0.2):
    box(0.045, 0.47, 0.045, x, 0.235, 0.19, woodd)
    box(0.05, 1.04, 0.045, x, 0.52, -0.21, woodd, 0.01)
    box(0.026, 0.026, 0.38, x, 0.17, -0.01, woodd, 0.004)
box(0.46, 0.04, 0.46, 0, 0.48, 0.0, wood, 0.012)
box(0.38, 0.055, 0.025, 0, 0.43, 0.19, woodd)
box(0.38, 0.055, 0.025, 0, 0.43, -0.21, woodd)
box(0.4, 0.026, 0.026, 0, 0.2, 0.19, woodd, 0.004)
for y, h in ((0.66, 0.06), (0.82, 0.07), (0.99, 0.1)):
    box(0.37, h, 0.022, 0, y, -0.205, wood, 0.008)
done("chair")

# chrome diner chair, seat top 0.45
for x in (-0.17, 0.17):
    rod((x * 1.12, 0, 0.18), (x, 0.42, 0.15), 0.016, chrome)
    rod((x * 1.12, 0, -0.2), (x, 0.42, -0.16), 0.016, chrome)
    rod((x, 0.42, -0.16), (x, 0.86, -0.2), 0.016, chrome)
box(0.4, 0.03, 0.38, 0, 0.41, 0.0, chrome, 0.01)
box(0.4, 0.05, 0.38, 0, 0.428, 0.0, TINT, 0.018)
box(0.4, 0.17, 0.05, 0, 0.76, -0.195, TINT, 0.022)
done("diner_chair")

# swivel desk chair, seat top 0.50
for a in range(5):
    t = a * 1.2566
    e = (math.cos(t) * 0.27, 0.065, math.sin(t) * 0.27)
    rod((0, 0.1, 0), e, 0.022, dark, 6)
    ball(0.032, e[0], 0.032, e[2], black)
cyl(0.03, 0.09, 0.42, 0, 0, chrome)
box(0.2, 0.04, 0.2, 0, 0.42, 0, black)
box(0.5, 0.08, 0.48, 0, 0.46, 0.0, TINT, 0.03)
box(0.06, 0.34, 0.035, 0, 0.6, -0.255, black)
box(0.46, 0.52, 0.08, 0, 0.93, -0.27, TINT, 0.04, rx=-0.08)
for x in (-0.28, 0.28):
    box(0.035, 0.18, 0.035, x, 0.56, -0.05, black)
    box(0.065, 0.035, 0.3, x, 0.665, -0.03, black, 0.014)
done("office_chair")

# three-seat sofa 2.46 wide, seat top 0.47, centred on the seat (back reaches z = -0.6)
for x in (-1.12, 1.12):
    for z in (-0.5, 0.33):
        box(0.07, 0.13, 0.07, x, 0.065, z, woodd)
box(2.04, 0.2, 0.92, 0, 0.23, -0.11, TINT2, 0.025)
for i in range(3):
    x = -0.665 + i * 0.665
    box(0.655, 0.15, 0.76, x, 0.398, 0.015, TINT, 0.045)
    box(0.655, 0.52, 0.2, x, 0.72, -0.42, TINT, 0.07, rx=-0.14)
box(2.04, 0.74, 0.14, 0, 0.66, -0.53, TINT2, 0.04)
for x in (-1.125, 1.125):
    box(0.2, 0.5, 0.94, x, 0.38, -0.12, TINT2, 0.04)
    rod((x, 0.66, -0.55), (x, 0.66, 0.35), 0.115, TINT, 12)
done("sofa")

# cushioned waiting bench with a back, 2.6 long, 0.7 deep
for x in (-1.2, 0.0, 1.2):
    for z in (-0.26, 0.26):
        box(0.07, 0.42, 0.07, x, 0.21, z, woodd)
box(2.6, 0.08, 0.68, 0, 0.45, 0, wood, 0.015)
for x in (-0.65, 0.65):
    box(1.27, 0.09, 0.56, x, 0.535, 0.04, redd, 0.035)
    box(1.27, 0.36, 0.08, x, 0.82, -0.29, redd, 0.03)
box(2.6, 0.06, 0.07, 0, 1.03, -0.31, wood, 0.012)
for x in (-1.27, 0.0, 1.27):
    box(0.05, 0.56, 0.05, x, 0.74, -0.32, woodd)
done("bench")

# church pew: a 1 m length (scaled to fit) and its end panel; seat top 0.51, back on +Z
box(1.0, 0.06, 0.45, 0, 0.48, 0, wood, 0.012)
box(1.0, 0.54, 0.045, 0, 0.82, 0.26, woodd, 0.01, rx=0.08)
box(1.0, 0.05, 0.1, 0, 1.11, 0.29, wood, 0.012)
box(1.0, 0.04, 0.14, 0, 0.7, 0.32, wood, 0.008)
box(1.0, 0.1, 0.06, 0, 0.4, 0.18, woodd)
done("pew_mid")
box(0.07, 1.14, 0.54, 0, 0.57, 0.04, woodd, 0.025)
box(0.09, 0.07, 0.58, 0, 1.16, 0.04, wood, 0.025)
done("pew_end")

# ------------------------------------------------------------------ tables
box(1.2, 0.045, 0.9, 0, 0.7925, 0, woodl, 0.014)
for x in (-0.52, 0.52):
    for z in (-0.37, 0.37):
        lathe([(0.025, 0), (0.03, 0.3), (0.045, 0.66), (0.045, 0.77)], x, z, woodd, 8)
    box(0.03, 0.08, 0.7, x, 0.73, 0, wood)
for z in (-0.37, 0.37):
    box(1.0, 0.08, 0.03, 0, 0.73, z, wood)
done("table_dining")

# round pub table, top at 0.80
lathe([(0.65, 0.745), (0.66, 0.77), (0.65, 0.795), (0.62, 0.80)], 0, 0, woodl, 20, smooth=False)
ring(0.652, 0.012, 0.77, woodd, n=20)
lathe([(0.075, 0.06), (0.055, 0.14), (0.09, 0.26), (0.05, 0.5), (0.055, 0.68), (0.16, 0.745)], 0, 0, woodd, 10)
for r in (0.0, math.pi / 2):
    box(0.84, 0.055, 0.09, 0, 0.0275, 0, black, 0.018, ry=r + 0.785)
done("table_pub")

# diner table, round laminate top with chrome band, top 0.805
lathe([(0.55, 0.755), (0.56, 0.762), (0.56, 0.795), (0.55, 0.801)], 0, 0, chrome, 20, smooth=False)
cyl(0.535, 0.795, 0.805, 0, 0, TINT, 20)
cyl(0.05, 0.03, 0.76, 0, 0, chrome)
lathe([(0.3, 0), (0.3, 0.015), (0.12, 0.05), (0.06, 0.09)], 0, 0, chrome, 16)
done("table_diner")

# booth table 1.05 x 1.05, top 0.815
box(1.05, 0.04, 1.05, 0, 0.79, 0, chrome, 0.01)
box(1.0, 0.012, 1.0, 0, 0.809, 0, TINT, 0.0)
cyl(0.05, 0.03, 0.77, 0, 0, chrome)
box(0.5, 0.035, 0.5, 0, 0.018, 0, steeld, 0.012)
done("table_booth")

# one booth bench: seat top 0.45, back toward -Z, 1.3 wide
box(1.3, 0.2, 0.52, 0, 0.12, 0.02, woodd, 0.01)
box(1.3, 0.15, 0.55, 0, 0.375, 0.02, TINT, 0.05)
box(1.3, 0.62, 0.14, 0, 0.76, -0.27, TINT, 0.05)
for i in range(1, 6):
    box(0.012, 0.54, 0.008, -0.65 + i * 0.217, 0.75, -0.197, TINT3, 0.0)
box(1.34, 0.07, 0.18, 0, 1.105, -0.27, wood, 0.02)
for x in (-0.665, 0.665):
    box(0.03, 1.08, 0.2, x, 0.55, -0.27, wood, 0.008)
done("booth_bench")

box(0.95, 0.04, 0.52, 0, 0.37, 0, wood, 0.014)
box(0.82, 0.025, 0.4, 0, 0.14, 0, woodd, 0.008)
for x in (-0.42, 0.42):
    for z in (-0.21, 0.21):
        box(0.05, 0.36, 0.05, x, 0.18, z, woodd)
done("table_coffee")

# ------------------------------------------------------------------ counters and bar
# 1 m of panelled counter: 1.1 tall, 0.95 deep, customer side +Z, top separate
box(1.0, 1.0, 0.85, 0, 0.6, -0.02, TINT2, 0.0)
box(1.0, 0.1, 0.79, 0, 0.05, -0.05, black, 0.0)
for x in (-0.455, 0.455):
    box(0.09, 0.98, 0.05, x, 0.6, 0.43, TINT3, 0.01)
for y in (0.16, 1.04):
    box(0.82, 0.1, 0.045, 0, y, 0.428, TINT3, 0.01)
box(0.68, 0.66, 0.03, 0, 0.6, 0.418, TINT, 0.014)
done("counter_body")
box(1.0, 0.07, 1.12, 0, 0.035, 0, TINT, 0.008)
rod((-0.5, 0.035, 0.56), (0.5, 0.035, 0.56), 0.038, TINT2, 10)
done("counter_top")
rod((-0.5, 0.3, 0.12), (0.5, 0.3, 0.12), 0.026, brass, 10)
rod((0, 0.3, 0.12), (0, 0.24, 0.0), 0.016, brass, 8)
box(0.07, 0.11, 0.02, 0, 0.24, 0.0, brass)
done("foot_rail")

# gun display case segment: 1 m, 1.0 tall, 0.9 deep; glass front over a velvet tray with two revolvers
box(1.0, 0.5, 0.9, 0, 0.35, 0, wood, 0.012)
box(1.0, 0.1, 0.82, 0, 0.05, -0.02, black, 0.0)
box(0.82, 0.32, 0.02, 0, 0.35, 0.458, woodd, 0.008)
box(1.0, 0.4, 0.08, 0, 0.8, -0.41, wood, 0.01)
for x in (-0.47, 0.47):
    box(0.06, 0.4, 0.82, x, 0.8, 0.04, wood, 0.01)
box(0.88, 0.02, 0.8, 0, 0.615, 0.03, redd, 0.0)
for x, a in ((-0.22, 0.25), (0.22, -0.3)):
    z = 0.14
    ca, sa = math.cos(a), math.sin(a)
    rod((x - 0.14 * ca, 0.648, z + 0.14 * sa), (x, 0.648, z), 0.014, steel, 8)
    rod((x - 0.04 * ca, 0.65, z + 0.04 * sa), (x + 0.03 * ca, 0.65, z - 0.03 * sa), 0.03, steeld, 8)
    box(0.07, 0.03, 0.04, x + 0.055 * ca, 0.648, z - 0.055 * sa, steeld, 0.008, ry=a)
    box(0.05, 0.028, 0.11, x + 0.1 * ca, 0.64, z + 0.05, woodd, 0.01, ry=a + 0.4)
    box(0.09, 0.006, 0.05, x, 0.628, z + 0.2, cream, 0.0)
box(0.88, 0.34, 0.006, 0, 0.8, 0.444, glass, 0.0)
box(1.0, 0.025, 0.03, 0, 0.985, 0.44, brass, 0.006)
box(1.0, 0.012, 0.86, 0, 1.0, 0.0, glass, 0.0)
done("gun_case")

# cash register on a counter (y 0 = counter top), keys toward -Z (the clerk)
box(0.46, 0.1, 0.4, 0, 0.05, 0, dark, 0.012)
box(0.4, 0.012, 0.005, 0, 0.045, -0.2, chrome, 0.0)
box(0.42, 0.1, 0.2, 0, 0.15, 0.08, steeld, 0.02)
box(0.4, 0.03, 0.2, 0, 0.115, -0.09, black, 0.006)
for i in range(5):
    for j in range(4):
        box(0.045, 0.016, 0.034, -0.14 + i * 0.062, 0.137, -0.165 + j * 0.048, red if i == 4 else cream, 0.004)
box(0.04, 0.1, 0.04, 0.08, 0.25, 0.1, dark)
box(0.2, 0.09, 0.05, 0.08, 0.33, 0.1, black, 0.012)
for z in (0.128, 0.072):
    box(0.16, 0.055, 0.005, 0.08, 0.33, z, screeng, 0.0)
done("register")

# beer tap tower on a drip tray (y 0 = counter top), handles toward -Z (bartender)
box(0.5, 0.02, 0.2, 0, 0.01, -0.06, chrome, 0.005)
for i in range(7):
    box(0.01, 0.006, 0.18, -0.18 + i * 0.06, 0.023, -0.06, steeld, 0.0)
cyl(0.045, 0.02, 0.26, 0, 0.05, chrome)
rod((-0.21, 0.28, 0.05), (0.21, 0.28, 0.05), 0.045, chrome, 12)
for x, m in ((-0.15, red), (0.0, cream), (0.15, blue)):
    rod((x, 0.28, 0.02), (x, 0.25, -0.07), 0.016, chrome)
    lathe([(0.014, 0), (0.026, 0.05), (0.02, 0.15), (0.008, 0.17)], x, 0.02, m, 8, 0.3)
done("tap_tower")

lathe([(0.033, 0.0), (0.045, 0.14)], 0, 0, amber, 10)
lathe([(0.046, 0.14), (0.047, 0.165), (0.03, 0.175)], 0, 0, foam, 10)
done("pint")

cyl(0.042, 0.0, 0.1, 0, 0, TINT, 10)
cyl(0.034, 0.1, 0.102, 0, 0, brown, 10)
loop([(0.04, 0.078, 0), (0.07, 0.07, 0), (0.07, 0.035, 0), (0.04, 0.028, 0)], 0.008, TINT)
done("mug")

box(0.46, 0.04, 0.3, 0, 0.02, 0, black)
box(0.46, 0.4, 0.1, 0, 0.22, -0.1, steel, 0.015)
box(0.46, 0.12, 0.3, 0, 0.38, 0, steel, 0.02)
for x in (-0.11, 0.11):
    lathe([(0.055, 0.04), (0.082, 0.09), (0.08, 0.11)], x, 0.03, brown, 10)
    lathe([(0.08, 0.11), (0.076, 0.14), (0.05, 0.18)], x, 0.03, glass, 10)
    cyl(0.052, 0.18, 0.2, x, 0.03, black, 10)
    box(0.022, 0.09, 0.03, x, 0.13, 0.135, black)
    box(0.05, 0.02, 0.006, x, 0.38, 0.152, red, 0.0)
done("coffee_machine")

for x, m in ((-0.07, red), (0.0, yellow)):
    lathe([(0.028, 0), (0.03, 0.11), (0.012, 0.14), (0.006, 0.17)], x, 0, m, 8)
box(0.09, 0.09, 0.05, 0.085, 0.045, 0, chrome, 0.012)
box(0.072, 0.02, 0.03, 0.085, 0.095, 0, white, 0.0)
done("condiments")

lathe([(0.085, 0.0), (0.13, 0.016), (0.135, 0.02)], 0, 0, white, 14)
box(0.11, 0.035, 0.09, -0.01, 0.038, 0.0, amber, 0.012)
for i in range(3):
    for j in range(2):
        cyl(0.016, 0.054, 0.072, -0.045 + i * 0.034, -0.018 + j * 0.036, orange, 7)
box(0.018, 0.006, 0.19, -0.17, 0.004, 0, chrome, 0.002)
box(0.016, 0.006, 0.19, 0.17, 0.004, 0, chrome, 0.002)
done("plate")

# back bar: 2.1 m cabinet (0.9 tall, 0.6 deep) with a mirror and two lit shelves of spaced bottles
for name, seed in (("backbar_a", 11), ("backbar_b", 23)):
    random.seed(seed)
    box(2.1, 0.82, 0.56, 0, 0.49, -0.01, woodd, 0.006)
    box(2.1, 0.08, 0.5, 0, 0.04, -0.04, black, 0.0)
    box(2.1, 0.05, 0.62, 0, 0.925, 0.0, woodl, 0.012)
    for x in (-0.52, 0.52):
        box(0.96, 0.66, 0.02, x, 0.49, 0.275, wood, 0.008)
        box(0.8, 0.5, 0.012, x, 0.49, 0.288, woodd, 0.006)
        ball(0.02, x + (0.38 if x < 0 else -0.38), 0.62, 0.305, brass)
    box(2.1, 2.0, 0.03, 0, 1.95, -0.3, M("mirror", (0.36, 0.43, 0.49)), 0.0)
    for x in (-1.02, 0.0, 1.02):
        box(0.06, 2.0, 0.08, x, 1.95, -0.26, woodd, 0.008)
    box(2.1, 0.1, 0.36, 0, 2.98, -0.14, woodd, 0.015)
    for sy in (1.67, 2.47):
        box(2.1, 0.05, 0.3, 0, sy, -0.14, woodl, 0.008)
        box(2.02, 0.012, 0.02, 0, sy - 0.03, 0.0, bulb, 0.0)
        for half in (-0.51, 0.51):
            for i in range(5):
                bottle(half - 0.32 + i * 0.16, sy + 0.025, -0.14, random.choice([amber, brown, greend, navy, redd, steel]),
                       random.choice([cream, white, yellow, black]), random.uniform(0.32, 0.44), random.uniform(0.043, 0.054))
    for i in range(6):
        lathe([(0.03, 0), (0.042, 0.11)], -0.85 + i * 0.11, -0.05, glass, 8, 0.95)
    for i in range(3):
        bottle(0.45 + i * 0.17, 0.95, -0.08, [amber, greend, brown][i], cream, 0.3)
    done(name)

# ------------------------------------------------------------------ shelving and stock
def shelf_unit(name, kinds, seed):
    """1.2 m shop shelf, 1.7 tall, 0.44 deep, open front +Z."""
    random.seed(seed)
    for x in (-0.585, 0.585):
        box(0.03, 1.7, 0.42, x, 0.85, 0, TINT, 0.004)
    box(1.14, 1.62, 0.02, 0, 0.86, -0.2, TINT3, 0.0)
    box(1.2, 0.03, 0.44, 0, 1.715, 0, TINT, 0.006)
    for row in range(4):
        y = 0.1 + row * 0.42
        box(1.14, 0.035, 0.4, 0, y, 0, TINT, 0.004)
        box(1.14, 0.045, 0.012, 0, y, 0.205, TINT2, 0.002)
        goods_row(-0.55, 0.56, y + 0.018, 0.04, kinds)
    done(name)


shelf_unit("shelf_goods_a", ["can", "carton", "jar", "bag"], 3)
shelf_unit("shelf_goods_b", ["carton", "bottle", "can", "jar"], 5)
shelf_unit("shelf_books", ["book"], 9)
shelf_unit("shelf_dishes", ["jar", "can", "bottle"], 13)

# wall ammo shelves: 3.2 long (x), 0.45 deep, three boards with faced boxes
random.seed(31)
for x in (-1.55, 0.0, 1.55):
    box(0.06, 1.6, 0.06, x, 1.45, -0.18, black, 0.004)
for k in range(3):
    y = 0.9 + k * 0.6
    box(3.2, 0.045, 0.45, 0, y, 0, wood, 0.01)
    for g in range(4):
        x = -1.45 + g * 0.76
        col = [redd, greend, navy, yellow, card][(g + k * 2) % 5]
        for i in range(2):
            for s in range(2 if (g + i + k) % 3 else 3):
                box(0.27, 0.095, 0.24, x + 0.14 + i * 0.29, y + 0.07 + s * 0.098, 0.02, col, 0.008)
                box(0.17, 0.045, 0.006, x + 0.14 + i * 0.29, y + 0.07 + s * 0.098, 0.143, cream, 0.0)
done("ammo_shelf")

# pegboard panel for one gun on the wall (y centred on the gun), 1.45 x 0.8
box(1.45, 0.8, 0.06, 0, 0, 0, woodd, 0.012)
box(1.35, 0.7, 0.02, 0, 0, 0.032, wood, 0.0)
for i in range(9):
    for j in range(5):
        box(0.016, 0.016, 0.004, -0.6 + i * 0.15, -0.3 + j * 0.15, 0.043, black, 0.0)
for x in (-0.25, 0.25):
    rod((x, -0.14, 0.03), (x, -0.14, 0.17), 0.014, brass, 6)
    cyl(0.018, -0.14, -0.1, x, 0.17, brass, 6)
done("gun_board")

for i in range(3):
    r = 0.34 - i * 0.08
    y = i * 0.18
    lathe([(r - 0.035, y), (r, y + 0.035), (r, y + 0.14), (r - 0.035, y + 0.175)], 0, 0, cheese, 18)
    lathe([(r + 0.004, y + 0.05), (r + 0.004, y + 0.12)], 0, 0, wax, 18)
done("cheese_stack")

box(2.0, 0.04, 0.3, 0, -0.02, 0, wood, 0.008)
for x in (-0.85, 0.85):
    box(0.04, 0.16, 0.22, x, -0.11, -0.04, black)
for j in range(5):
    x = -0.74 + j * 0.37
    box(0.26, 0.25, 0.13, x, 0.125, 0, cream, 0.055)
    box(0.18, 0.05, 0.035, x, 0.27, 0, cream, 0.012)
    box(0.17, 0.09, 0.008, x, 0.12, 0.067, yellow if j % 2 else blue, 0.0)
done("curd_shelf")

box(1.14, 0.94, 1.04, 0, 0.5, 0, wood, 0.0)
for y in (0.06, 0.94):
    for z in (-0.52, 0.52):
        box(1.2, 0.12, 0.05, 0, y, z, woodl, 0.008)
    for x in (-0.57, 0.57):
        box(0.05, 0.12, 1.08, x, y, 0, woodl, 0.008)
for x in (-0.57, 0.57):
    for z in (-0.52, 0.52):
        box(0.09, 1.0, 0.08, x, 0.5, z, woodl, 0.01)
for z in (-0.53, 0.53):
    box(0.08, 1.3, 0.02, 0, 0.5, z, woodl, 0.004, rz=0.88)
done("crate")
box(0.7, 0.56, 0.7, 0, 0.28, 0, card, 0.014)
box(0.11, 0.006, 0.706, 0, 0.562, 0, tape, 0.0)
box(0.11, 0.14, 0.004, 0, 0.49, 0.352, tape, 0.0)
box(0.24, 0.12, 0.004, 0.14, 0.22, 0.352, white, 0.0)
done("cardboard_box")

box(1.25, 0.78, 0.9, 0, 0.4, 0, M("hay", (0.76, 0.64, 0.36)), 0.09)
for x in (-0.32, 0.32):
    box(0.03, 0.8, 0.92, x, 0.4, 0, woodd, 0.0)
done("hay_bale")

# ------------------------------------------------------------------ kitchen and laundry (front +Z)
def cab_front(x, w, y, h, z, col):
    box(w - 0.04, h - 0.03, 0.02, x, y, z, col, 0.008)
    box(0.09, 0.016, 0.025, x, y + h / 2 - 0.07, z + 0.022, chrome, 0.004)


box(1.0, 0.8, 0.6, 0, 0.47, -0.02, TINT, 0.006)
box(1.0, 0.08, 0.54, 0, 0.04, -0.05, black, 0.0)
for x in (-0.25, 0.25):
    cab_front(x, 0.5, 0.4, 0.6, 0.29, TINT2)
    cab_front(x, 0.5, 0.78, 0.15, 0.29, TINT2)
box(1.02, 0.04, 0.66, 0, 0.89, 0, woodd, 0.008)
box(0.56, 0.008, 0.44, 0, 0.914, 0.02, chrome, 0.0)
box(0.44, 0.004, 0.32, 0, 0.92, 0.02, steeld, 0.0)
loop([(0, 0.91, -0.24), (0, 1.13, -0.24), (0, 1.11, -0.08)], 0.018, chrome, 8)
for x in (-0.09, 0.09):
    cyl(0.022, 0.91, 0.96, x, -0.24, chrome, 8)
done("kitchen_sink")

box(0.75, 0.88, 0.62, 0, 0.45, -0.01, white, 0.014)
box(0.75, 0.02, 0.64, 0, 0.9, 0, black, 0.004)
for x in (-0.18, 0.18):
    for z in (-0.15, 0.14):
        ring(0.095, 0.008, 0.915, steeld, x, z, 12)
box(0.75, 0.16, 0.06, 0, 0.99, -0.29, white, 0.012)
for i in range(4):
    rod((-0.24 + i * 0.16, 0.99, -0.26), (-0.24 + i * 0.16, 0.99, -0.235), 0.026, black, 8)
box(0.55, 0.34, 0.012, 0, 0.46, 0.306, black, 0.004)
rod((-0.27, 0.71, 0.34), (0.27, 0.71, 0.34), 0.016, chrome)
for x in (-0.25, 0.25):
    rod((x, 0.71, 0.3), (x, 0.71, 0.34), 0.01, chrome, 6)
lathe([(0.13, 0.92), (0.15, 0.94), (0.15, 1.04), (0.155, 1.05)], -0.1, 0.02, red, 14)
lathe([(0.15, 1.05), (0.1, 1.075), (0.02, 1.085)], -0.1, 0.02, redd, 14)
ball(0.022, -0.1, 1.1, 0.02, black)
for x in (-0.28, 0.08):
    box(0.05, 0.025, 0.04, x, 1.03, 0.02, black)
done("stove")

box(0.8, 1.8, 0.6, 0, 0.9, -0.025, TINT, 0.03)
box(0.77, 1.16, 0.05, 0, 0.64, 0.295, TINT, 0.022)
box(0.77, 0.52, 0.05, 0, 1.515, 0.295, TINT, 0.022)
box(0.77, 0.012, 0.02, 0, 1.238, 0.3, dark, 0.0)
for y, h in ((0.98, 0.34), (1.42, 0.22)):
    box(0.035, h, 0.035, -0.3, y, 0.345, chrome, 0.01)
for x, y, m in ((0.05, 1.56, red), (0.2, 1.46, yellow)):
    box(0.07, 0.07, 0.012, x, y, 0.325, m, 0.004)
box(0.2, 0.24, 0.006, 0.18, 0.82, 0.323, white, 0.0)
done("fridge")

box(1.9, 0.6, 0.34, 0, 0.3, -0.02, wood, 0.008)
for i in range(4):
    x = -0.7125 + i * 0.475
    box(0.44, 0.54, 0.022, x, 0.3, 0.16, woodl, 0.008)
    box(0.32, 0.4, 0.008, x, 0.3, 0.175, wood, 0.004)
    ball(0.018, x + (0.16 if i % 2 == 0 else -0.16), 0.14, 0.19, brass)
done("upper_cabinet")

box(0.82, 0.92, 0.66, 0, 0.47, -0.02, white, 0.03)
box(0.78, 0.14, 0.05, 0, 0.86, 0.32, steel, 0.012)
vring(0.23, 0.03, 0, 0.45, 0.32, chrome)
disc(0.21, 0, 0.45, 0.312, 0.02, navy, 14)
rod((-0.24, 0.86, 0.34), (-0.24, 0.86, 0.38), 0.035, chrome, 10)
box(0.2, 0.05, 0.006, 0.18, 0.86, 0.348, screeng, 0.0)
done("washer")

# ------------------------------------------------------------------ bedroom and living
# bed 1.5 x 2.1, head toward -Z, mattress top ~0.6
for x in (-0.72, 0.72):
    box(0.07, 1.14, 0.09, x, 0.57, -1.09, woodd, 0.015)
    ball(0.05, x, 1.18, -1.09, wood)
    box(0.07, 0.6, 0.09, x, 0.3, 1.05, woodd, 0.015)
    box(0.05, 0.18, 2.1, x, 0.27, -0.02, wood, 0.01)
box(1.38, 0.44, 0.04, 0, 0.82, -1.09, wood, 0.012)
box(1.44, 0.07, 0.09, 0, 1.08, -1.09, woodd, 0.02)
box(1.38, 0.24, 0.05, 0, 0.36, 1.05, wood, 0.012)
box(1.4, 0.22, 2.04, 0, 0.42, -0.02, white, 0.06)
box(1.46, 0.09, 1.5, 0, 0.55, 0.27, TINT, 0.035)
box(1.47, 0.04, 0.2, 0, 0.6, -0.4, white, 0.015)
for x in (-0.33, 0.33):
    box(0.56, 0.14, 0.36, x, 0.6, -0.8, cream, 0.065)
box(1.47, 0.008, 0.16, 0, 0.598, 0.62, TINT3, 0.0)
done("bed")

lathe([(0.46, 0.0), (0.52, 0.07), (0.5, 0.15), (0.43, 0.17), (0.37, 0.09)], 0, 0, navy, 18)
lathe([(0.39, 0.05), (0.37, 0.11), (0.2, 0.13), (0.03, 0.13)], 0, 0, cream, 18)
done("dog_bed")

# TV stand with a CRT on it (stand 1.6 x 0.6 x 0.55)
box(1.6, 0.5, 0.52, 0, 0.34, -0.01, woodd, 0.012)
box(1.62, 0.04, 0.56, 0, 0.6, 0, wood, 0.01)
for x in (-0.7, 0.7):
    box(0.1, 0.09, 0.4, x, 0.045, 0, black, 0.008)
for x in (-0.52, 0.52):
    box(0.46, 0.38, 0.02, x, 0.34, 0.26, wood, 0.008)
    ball(0.018, x + (0.17 if x < 0 else -0.17), 0.34, 0.28, brass)
box(0.5, 0.3, 0.012, 0, 0.34, 0.254, black, 0.0)
box(0.36, 0.07, 0.26, 0, 0.23, 0.14, steeld, 0.008)
box(1.02, 0.74, 0.14, 0, 0.99, 0.06, dark, 0.03)
box(0.8, 0.62, 0.34, 0, 0.97, -0.14, dark, 0.09)
box(0.82, 0.6, 0.012, -0.05, 1.01, 0.134, black, 0.004)
box(0.76, 0.54, 0.008, -0.05, 1.01, 0.142, screen, 0.0)
for y in (1.2, 1.08):
    rod((0.42, y, 0.13), (0.42, y, 0.155), 0.025, chrome, 8)
done("tv_stand")

# wall TV 1.6 x 0.9 showing hockey (centred; back at z = 0)
box(1.6, 0.9, 0.07, 0, 0, 0.045, black, 0.015)
box(1.46, 0.76, 0.006, 0, 0.012, 0.083, M("glow_ice", (0.70, 0.80, 0.90)), 0.0)
box(0.012, 0.74, 0.002, 0, 0.012, 0.087, red, 0.0)
for x in (-0.38, 0.38):
    box(0.012, 0.74, 0.002, x, 0.012, 0.087, blue, 0.0)
for x, y, m in ((-0.5, -0.1, red), (-0.18, 0.16, red), (0.12, -0.2, navy), (0.46, 0.08, navy), (0.02, 0.02, red)):
    cyl(0.028, y - 0.05, y + 0.05, x, 0.089, m, 8)
    ball(0.024, x, y + 0.072, 0.089, black)
box(0.34, 0.07, 0.003, -0.5, 0.33, 0.089, navy, 0.0)
done("wall_tv")

# pendant lamp: origin on the ceiling, hangs 0.7
cyl(0.07, -0.03, 0.0, 0, 0, black, 10)
rod((0, -0.02, 0), (0, -0.45, 0), 0.008, black, 6)
lathe([(0.05, -0.43), (0.08, -0.48), (0.24, -0.62), (0.255, -0.65), (0.23, -0.645), (0.06, -0.5)], 0, 0, TINT, 14)
ball(0.07, 0, -0.63, 0, bulb)
done("pendant")

# flush ceiling fixture: origin on the ceiling
box(1.4, 0.06, 0.4, 0, -0.03, 0, white, 0.012)
for z in (-0.09, 0.09):
    rod((-0.62, -0.07, z), (0.62, -0.07, z), 0.028, bulb, 8)
for x in (-0.66, 0.66):
    box(0.05, 0.05, 0.34, x, -0.075, 0, steel, 0.008)
done("ceiling_light")

lathe([(0.2, 0), (0.18, 0.03), (0.03, 0.05)], 0, 0, black, 14)
cyl(0.018, 0.04, 1.55, 0, 0, brass, 8)
lathe([(0.24, 1.42), (0.14, 1.74), (0.12, 1.74), (0.21, 1.44)], 0, 0, cream, 14)
ball(0.06, 0, 1.52, 0, bulb)
done("floor_lamp")

box(0.18, 0.025, 0.11, 0, 0.012, 0, brass, 0.008)
rod((0, 0.02, -0.02), (0, 0.27, -0.02), 0.01, brass, 6)
rod((-0.13, 0.3, 0.02), (0.13, 0.3, 0.02), 0.055, greend, 12)
rod((-0.11, 0.268, 0.035), (0.11, 0.268, 0.035), 0.016, bulb, 6)
done("banker_lamp")

random.seed(41)
lathe([(0.13, 0), (0.19, 0.3), (0.2, 0.34), (0.17, 0.34)], 0, 0, terra, 12)
cyl(0.165, 0.29, 0.31, 0, 0, brown, 10)
for i in range(22):
    a = i * 2.4
    h = 0.5 + (i / 22) * 0.62
    rr = 0.1 + 0.18 * random.random() * (1.0 - i / 34)
    x, z = math.cos(a) * rr, math.sin(a) * rr
    rod((0, 0.3 + i * 0.012, 0), (x, h, z), 0.008, greend, 5)
    box(0.085, 0.012, 0.19, x * 1.25, h + 0.02, z * 1.25, green if i % 3 else greend, 0.005, rx=random.uniform(-0.5, 0.2), ry=math.pi / 2 - a)
done("plant")

# hanging winter coat (origin on the hook, hangs down) with a knit hat; boots for the floor
prism([(-0.11, 0.0), (0.11, 0.0), (0.2, -0.1), (0.17, -0.8), (-0.17, -0.8), (-0.2, -0.1)], 0.11, TINT, 0.0, 0.04)
for s in (-1, 1):
    box(0.085, 0.56, 0.085, s * 0.205, -0.37, 0.015, TINT2, 0.03, rz=s * 0.09)
    box(0.09, 0.06, 0.09, s * 0.23, -0.66, 0.015, TINT3, 0.02)
box(0.012, 0.66, 0.008, 0, -0.45, 0.058, black, 0.0)
box(0.22, 0.07, 0.12, 0, -0.04, 0.01, TINT3, 0.03)
ball(0.09, 0, 0.08, 0.02, TINT2, 0.8)
done("coat")
for x in (-0.09, 0.09):
    box(0.12, 0.2, 0.13, x, 0.13, -0.02, brown, 0.04)
    box(0.13, 0.08, 0.24, x, 0.045, 0.035, brown, 0.03)
    box(0.135, 0.03, 0.25, x, 0.015, 0.035, black, 0.006)
    box(0.13, 0.04, 0.14, x, 0.235, -0.02, cream, 0.015)
done("boots")

# drawer cabinet 1.2 wide, 0.55 deep, 1.0 tall, front +Z
box(1.2, 0.92, 0.52, 0, 0.52, -0.01, TINT, 0.012)
box(1.24, 0.035, 0.57, 0, 0.99, 0, TINT3, 0.008)
box(1.1, 0.06, 0.46, 0, 0.03, -0.02, black, 0.0)
for j in range(3):
    y = 0.22 + j * 0.29
    for x in (-0.29, 0.29):
        box(0.54, 0.25, 0.02, x, y, 0.255, TINT2, 0.008)
        box(0.16, 0.022, 0.026, x, y, 0.276, brass, 0.006)
done("dresser")

# pool table 2.3 x 1.3, bed at 0.855
for x in (-0.98, 0.98):
    for z in (-0.5, 0.5):
        lathe([(0.07, 0), (0.09, 0.06), (0.065, 0.14), (0.1, 0.5), (0.1, 0.62)], x, z, woodd, 10)
box(2.24, 0.2, 1.24, 0, 0.7, 0, wood, 0.02)
box(2.04, 0.03, 1.04, 0, 0.83, 0, felt, 0.0)
for z in (-0.585, 0.585):
    box(2.3, 0.075, 0.13, 0, 0.84, z, woodd, 0.02)
    box(1.96, 0.045, 0.05, 0, 0.855, z - math.copysign(0.085, z), felt, 0.015)
for x in (-1.085, 1.085):
    box(0.13, 0.075, 1.04, x, 0.84, 0, woodd, 0.02)
    box(0.05, 0.045, 0.94, x - math.copysign(0.085, x), 0.855, 0, felt, 0.015)
for x in (-1.04, 0.0, 1.04):
    for z in (-0.54, 0.54):
        cyl(0.055, 0.846, 0.882, x, z, black, 10)
for i, (x, z) in enumerate(((-0.55, 0.05), (-0.62, -0.1), (-0.42, -0.02), (0.3, 0.22), (0.55, -0.25), (0.1, -0.3), (0.75, 0.1))):
    ball(0.034, x, 0.879, z, [white, red, yellow, blue, black, orange, greend][i], 1.0, 8)
rod((-0.3, 0.9, 0.36), (1.02, 0.9, 0.16), 0.012, woodl, 6)
done("pool_table")

# dartboard (centred, back at z = 0)
box(0.72, 0.72, 0.03, 0, 0, 0.015, woodd, 0.01)
for i, (r, m) in enumerate(((0.3, black), (0.25, cream), (0.19, red), (0.16, black), (0.09, green), (0.04, red))):
    disc(r, 0, 0, 0.035 + i * 0.004, 0.01, m)
done("dartboard")

# ------------------------------------------------------------------ office, bank, clinic, garage
# desk set: flat monitor, keyboard, mouse, paper (y 0 = desk top, screen faces +Z)
box(0.22, 0.015, 0.16, 0, 0.008, -0.14, dark)
box(0.05, 0.16, 0.03, 0, 0.09, -0.17, dark)
box(0.56, 0.36, 0.035, 0, 0.32, -0.15, black, 0.01)
box(0.52, 0.32, 0.004, 0, 0.32, -0.13, screen, 0.0)
box(0.42, 0.022, 0.15, -0.02, 0.011, 0.1, steeld, 0.006)
for i in range(9):
    for j in range(3):
        box(0.033, 0.008, 0.03, -0.18 + i * 0.04, 0.025, 0.06 + j * 0.04, dark, 0.002)
box(0.06, 0.03, 0.095, 0.28, 0.015, 0.11, dark, 0.012)
for i in range(3):
    box(0.21, 0.004, 0.28, -0.42 + i * 0.008, 0.003 + i * 0.004, 0.02, white, 0.0, ry=0.12 * i - 0.1)
done("computer")

# office desk 1.2 x 0.9, top 0.815, drawers at -X
box(1.2, 0.04, 0.9, 0, 0.795, 0, TINT, 0.01)
box(0.34, 0.75, 0.82, -0.4, 0.39, 0, TINT2, 0.01)
for j in range(3):
    box(0.015, 0.2, 0.7, -0.575, 0.18 + j * 0.23, 0, TINT, 0.006)
    box(0.02, 0.022, 0.16, -0.59, 0.25 + j * 0.23, 0, chrome, 0.004)
box(0.04, 0.75, 0.82, 0.55, 0.39, 0, TINT2, 0.008)
box(0.9, 0.4, 0.03, 0.07, 0.55, -0.4, TINT3, 0.006)
done("desk_office")

box(2.5, 0.06, 1.0, 0, 1.03, 0, wood, 0.018)
for x in (-0.86, 0.86):
    box(0.68, 0.94, 0.86, x, 0.53, 0, woodd, 0.012)
    for j in range(3):
        box(0.54, 0.22, 0.02, x, 0.25 + j * 0.28, -0.435, wood, 0.008)
        box(0.14, 0.022, 0.026, x, 0.25 + j * 0.28, -0.458, brass, 0.004)
    box(0.48, 0.66, 0.02, x, 0.55, 0.435, wood, 0.012)
    box(0.74, 0.07, 0.9, x, 0.035, 0, black, 0.0)
box(1.06, 0.62, 0.04, 0, 0.68, 0.38, wood, 0.01)
box(0.62, 0.008, 0.44, 0.1, 1.064, -0.15, greend, 0.0)
done("desk_exec")

box(0.16, 0.06, 0.16, 0, 0.03, 0, woodd, 0.008)
lathe([(0.04, 0.06), (0.015, 0.1), (0.015, 0.14), (0.07, 0.19), (0.085, 0.27), (0.07, 0.27)], 0, 0, brass, 12)
for s in (-1, 1):
    loop([(s * 0.08, 0.25, 0), (s * 0.125, 0.22, 0), (s * 0.065, 0.18, 0)], 0.008, brass, 5)
done("trophy")

box(0.7, 1.38, 0.58, 0, 0.7, -0.01, steel, 0.014)
for j in range(4):
    y = 0.2 + j * 0.33
    box(0.64, 0.3, 0.018, 0, y, 0.285, steel, 0.008)
    box(0.18, 0.025, 0.028, 0, y + 0.07, 0.305, chrome, 0.006)
    box(0.11, 0.045, 0.006, 0, y - 0.01, 0.297, cream, 0.0)
done("filing_cabinet")

box(1.0, 0.7, 0.68, 0, 0.39, -0.01, white, 0.025)
for j in range(3):
    box(0.82, 0.16, 0.02, -0.04, 0.17 + j * 0.19, 0.335, cream, 0.008)
    box(0.22, 0.025, 0.026, -0.04, 0.21 + j * 0.19, 0.35, dark, 0.006)
box(1.0, 0.16, 0.68, 0, 0.82, -0.01, steel, 0.025)
box(0.86, 0.09, 0.56, -0.05, 0.945, -0.05, white, 0.025)
box(0.36, 0.03, 0.14, 0.24, 0.89, 0.34, dark, 0.008, rx=0.25)
box(0.1, 0.012, 0.06, 0.17, 0.912, 0.35, screen, 0.0, rx=0.25)
done("copier")

lathe([(0.17, 0), (0.17, 0.025), (0.06, 0.06), (0.03, 0.08)], 0, 0, brass, 14)
cyl(0.028, 0.06, 0.93, 0, 0, brass)
lathe([(0.03, 0.91), (0.05, 0.94), (0.045, 0.99), (0.015, 1.02)], 0, 0, brass, 12)
done("stanchion")
# 1 m of sagging velvet rope between two posts (scaled in x), ends at y 0.93
loop([(-0.5 + i / 8.0, 0.93 - 0.11 * (1 - ((i - 4) / 4.0) ** 2), 0) for i in range(9)], 0.024, redd, 8)
done("rope")

# deposit-slip writing desk 1.0 x 2.6 (z), top 1.15
box(0.86, 0.9, 2.46, 0, 0.55, 0, wood, 0.012)
box(0.9, 0.1, 2.5, 0, 0.05, 0, black, 0.0)
for z in (-0.8, 0.0, 0.8):
    for x in (-0.435, 0.435):
        box(0.02, 0.6, 0.66, x, 0.55, z, woodd, 0.01)
box(1.1, 0.06, 2.7, 0, 1.12, 0, M("marble", (0.74, 0.72, 0.68)), 0.015)
box(0.08, 0.26, 2.3, 0, 1.28, 0, woodd, 0.01)
for x in (-0.11, 0.11):
    for z in (-0.6, 0.6):
        box(0.1, 0.09, 0.34, x, 1.195, z, woodd, 0.006)
        box(0.08, 0.04, 0.3, x, 1.245, z, cream, 0.0)
for x, z in ((-0.32, -0.45), (0.32, 0.45)):
    cyl(0.02, 1.15, 1.19, x, z, black, 8)
    rod((x, 1.17, z), (x * 1.25, 1.27, z + 0.08), 0.008, navy, 5)
done("slip_desk")

# brass-framed glass divider post, stands on the 1.1 counter
for x in (-0.07, 0.07):
    box(0.035, 1.3, 0.11, x, 0.65, 0, brass, 0.008)
box(0.2, 0.05, 0.15, 0, 0.025, 0, brass, 0.012)
box(0.2, 0.05, 0.15, 0, 1.315, 0, brass, 0.012)
done("teller_post")
# brass frame round a hanging 2.6 x 0.6 pane, with its two hanger rods up to the 5.4 ceiling
for y in (-0.33, 0.33):
    box(2.66, 0.05, 0.11, 0, y, 0, brass, 0.012)
for x in (-1.31, 1.31):
    box(0.05, 0.62, 0.11, x, 0, 0, brass, 0.012)
for x in (-1.15, 1.15):
    rod((x, 0.33, 0), (x, 2.72, 0), 0.012, brass, 6)
done("teller_rail")
box(0.5, 0.015, 0.3, 0, 0.008, 0, brass, 0.004)
box(0.4, 0.004, 0.22, 0, 0.018, 0, steeld, 0.0)
lathe([(0.055, 0.0), (0.055, 0.012), (0.03, 0.05), (0.008, 0.058)], 0.38, 0.02, brass, 12)
done("teller_tray")

box(0.7, 0.04, 0.5, 0, -0.05, 0, steeld, 0.006)
for x in (-0.34, -0.11, 0.11, 0.34):
    box(0.02, 0.11, 0.5, x, 0.015, 0, steeld, 0.004)
for z in (-0.24, 0.24):
    box(0.7, 0.11, 0.02, 0, 0.015, z, steeld, 0.004)
box(0.14, 0.03, 0.025, 0, 0.0, -0.265, chrome, 0.006)
done("cash_drawer")
for k in range(3):
    x = -0.22 + k * 0.22
    for s in range(3):
        box(0.17, 0.03, 0.39, x, -0.005 + s * 0.032, 0, cash, 0.004)
    box(0.05, 0.1, 0.4, x, 0.028, 0, cream, 0.004)
done("cash_notes")

for z in (-0.33, 0.0, 0.33):
    box(1.0, 0.08, 0.1, 0, 0.04, z, woodd, 0.006)
for i in range(5):
    box(0.16, 0.04, 0.8, -0.42 + i * 0.21, 0.1, 0, wood, 0.006)
for k in range(6):
    x = -0.3 + (k % 3) * 0.3
    y = 0.165 + (k // 3) * 0.2
    for s in range(3):
        for z in (-0.135, 0.135):
            box(0.27, 0.058, 0.255, x, y + s * 0.064, z, cash, 0.006)
    box(0.07, 0.19, 0.545, x, y + 0.064, 0, cream, 0.003)
done("cash_pallet")

# wall of safe-deposit boxes 6.0 x 2.4 x 0.5
box(6.0, 2.4, 0.46, 0, 1.2, -0.02, steeld, 0.012)
for i in range(16):
    for j in range(7):
        x = -2.8125 + i * 0.375
        y = 0.2 + j * 0.33
        box(0.35, 0.3, 0.02, x, y, 0.215, steel, 0.008)
        cyl(0.02, y - 0.02, y + 0.02, x + 0.11, 0.232, brass, 6)
        box(0.12, 0.05, 0.006, x - 0.06, y + 0.04, 0.227, cream, 0.0)
done("deposit_wall")

# vault door leaf 1.6 x 2.7 x 0.22, hinge at x = 0, outer face +Z
box(1.6, 2.7, 0.22, 0.8, 1.35, 0, steel, 0.035)
box(1.36, 2.44, 0.03, 0.8, 1.35, 0.115, steeld, 0.014)
for y in (0.35, 0.85, 1.35, 1.85, 2.35):
    for x in (0.18, 1.42):
        cyl(0.035, y - 0.035, y + 0.035, x, 0.135, chrome, 8)
for y in (0.55, 2.15):
    cyl(0.075, y - 0.2, y + 0.2, 0.02, 0.1, chrome, 12)
vring(0.38, 0.028, 0.8, 1.35, 0.23, chrome, 18, 8)
for k in range(3):
    a = k * math.pi / 3
    rod((0.8 - math.cos(a) * 0.38, 1.35 - math.sin(a) * 0.38, 0.23), (0.8 + math.cos(a) * 0.38, 1.35 + math.sin(a) * 0.38, 0.23), 0.02, chrome, 8)
rod((0.8, 1.35, 0.12), (0.8, 1.35, 0.27), 0.085, chrome, 14)
rod((0.8, 1.95, 0.12), (0.8, 1.95, 0.17), 0.11, brass, 16)
rod((0.8, 1.95, 0.17), (0.8, 1.95, 0.2), 0.04, black, 10)
done("vault_door")

box(0.9, 2.2, 0.46, 0, 1.1, -0.02, navy, 0.02)
box(0.74, 0.6, 0.03, 0, 1.7, 0.22, steeld, 0.012)
box(0.5, 0.4, 0.006, 0, 1.72, 0.238, screen, 0.0)
box(0.74, 0.3, 0.1, 0, 1.2, 0.24, steel, 0.02, rx=0.35)
for i in range(3):
    for j in range(4):
        box(0.045, 0.014, 0.035, -0.08 + i * 0.065, 1.245 - j * 0.032, 0.262 + j * 0.028, cream, 0.003, rx=0.35)
box(0.16, 0.02, 0.01, 0.22, 1.24, 0.3, black, 0.0, rx=0.35)
box(0.36, 0.035, 0.02, 0, 0.92, 0.22, black, 0.006)
box(0.82, 0.2, 0.02, 0, 2.06, 0.22, white, 0.008)
done("atm")

# rolling privacy screen (0.05 x 1.7 x 2.0)
for z in (-0.98, 0.0, 0.98):
    rod((0, 0.08, z), (0, 2.0, z), 0.016, chrome, 6)
    rod((-0.18, 0.05, z), (0.18, 0.05, z), 0.014, chrome, 6)
    for x in (-0.18, 0.18):
        ball(0.028, x, 0.028, z, black)
for z in (-0.49, 0.49):
    box(0.025, 1.6, 0.94, 0, 1.15, z, M("curtain", (0.60, 0.80, 0.80)), 0.006)
    for i in range(1, 5):
        box(0.035, 1.56, 0.03, 0, 1.15, z - 0.47 + i * 0.188, M("curtain2", (0.52, 0.72, 0.74)), 0.006)
done("privacy_screen")

for a in range(4):
    t = a * 1.5708
    rod((0, 0.08, 0), (math.cos(t) * 0.24, 0.03, math.sin(t) * 0.24), 0.014, steel, 6)
rod((0, 0.06, 0), (0, 1.75, 0), 0.014, chrome, 8)
rod((-0.12, 1.75, 0), (0.12, 1.75, 0), 0.01, chrome, 6)
box(0.13, 0.22, 0.05, 0.1, 1.6, 0, glass, 0.02)
loop([(0.1, 1.48, 0), (0.06, 0.9, 0.05)], 0.004, white, 5)
done("drip_stand")

# garage workbench along x: 2.6 long, 0.72 deep, top 0.98
box(2.6, 0.08, 0.72, 0, 0.94, 0, wood, 0.012)
for x in (-1.22, 0.0, 1.22):
    for z in (-0.3, 0.3):
        box(0.08, 0.9, 0.08, x, 0.45, z, steeld, 0.006)
box(2.5, 0.04, 0.6, 0, 0.3, 0, steeld, 0.006)
box(0.55, 0.3, 0.4, -0.75, 0.47, 0, red, 0.015)
for i in range(3):
    cyl(0.09, 0.32, 0.55, 0.3 + i * 0.24, 0.0, [blue, yellow, black][i], 10)
box(0.16, 0.08, 0.14, 1.0, 1.02, 0.22, steeld, 0.012)
for z in (0.18, 0.3):
    box(0.16, 0.14, 0.05, 1.0, 1.09, z, steeld, 0.012)
rod((0.92, 1.01, 0.34), (1.08, 1.01, 0.34), 0.012, chrome, 6)
box(0.5, 0.22, 0.26, -0.8, 1.09, -0.1, red, 0.02)
box(0.34, 0.03, 0.04, -0.8, 1.24, -0.1, black, 0.01)
done("workbench")

# pegboard of tools 2.4 x 0.9 (centred, back at z = 0)
box(2.4, 0.9, 0.04, 0, 0, 0.02, card, 0.008)
for x in (-1.22, 1.22):
    box(0.05, 0.94, 0.07, x, 0, 0.035, woodd, 0.008)
for i in range(5):
    x = -1.0 + i * 0.13
    h = 0.34 - i * 0.03
    box(0.03, h, 0.018, x, 0.05, 0.055, chrome, 0.006)
    for s in (-1, 1):
        box(0.07, 0.055, 0.022, x, 0.05 + s * h / 2, 0.056, chrome, 0.014)
for x in (-0.25, -0.05):
    box(0.032, 0.34, 0.03, x, -0.02, 0.058, woodl, 0.01)
    box(0.15, 0.06, 0.05, x + 0.02, 0.17, 0.065, steeld, 0.012)
prism([(0.14, 0.2), (0.72, 0.08), (0.72, 0.02), (0.14, -0.02)], 0.012, steel, 0.052, 0.002)
box(0.14, 0.2, 0.04, 0.1, 0.09, 0.062, wood, 0.03)
for i in range(4):
    x = 0.86 + i * 0.09
    cyl(0.022, 0.06, 0.2, x, 0.065, [red, yellow, blue, orange][i], 8)
    cyl(0.008, -0.16, 0.06, x, 0.065, chrome, 6)
vring(0.16, 0.022, -0.55, -0.22, 0.06, orange)
done("pegboard")

lathe([(0.29, 0), (0.31, 0.02), (0.3, 0.05), (0.3, 0.3), (0.32, 0.32), (0.3, 0.34), (0.3, 0.62), (0.32, 0.64), (0.3, 0.66), (0.3, 0.9), (0.31, 0.93), (0.29, 0.95)], 0, 0, TINT, 16)
for x, z in ((0.14, 0.08), (-0.1, -0.14)):
    cyl(0.035, 0.94, 0.965, x, z, chrome, 8)
done("oil_drum")

for j in range(3):
    y = j * 0.25
    lathe([(0.19, y + 0.01), (0.3, y), (0.34, y + 0.05), (0.34, y + 0.19), (0.3, y + 0.24), (0.19, y + 0.23)], 0, 0, black, 16)
    lathe([(0.18, y + 0.02), (0.19, y + 0.12), (0.18, y + 0.22)], 0, 0, dark, 12)
done("tyre_stack")

# a sedan up on stands: 2.5 long (x), 1.3 wide
prism([(-1.27, 0.55), (-1.25, 0.9), (-0.72, 0.99), (0.52, 1.0), (1.2, 0.9), (1.27, 0.62), (1.18, 0.5), (-1.15, 0.5)], 1.28, TINT, 0.0, 0.07)
prism([(-0.78, 0.98), (-0.46, 1.42), (0.3, 1.44), (0.68, 0.99)], 1.14, TINT, 0.0, 0.05)
for s in (-1, 1):
    prism([(-0.66, 1.02), (-0.42, 1.36), (-0.09, 1.37), (-0.09, 1.02)], 0.012, navy, s * 0.576, 0.0)
    prism([(-0.02, 1.02), (-0.02, 1.37), (0.27, 1.38), (0.55, 1.02)], 0.012, navy, s * 0.576, 0.0)
    for x in (-0.2, 0.42):
        box(0.07, 0.03, 0.02, x, 0.86, s * 0.646, chrome, 0.006)
for x, a in ((-0.615, -0.63), (0.5, 0.7)):
    box(0.012, 0.5, 1.02, x, 1.21, 0, navy, 0.0, rz=a)
box(0.08, 0.14, 1.3, -1.27, 0.62, 0, chrome, 0.025)
box(0.08, 0.14, 1.3, 1.27, 0.62, 0, chrome, 0.025)
for s in (-0.42, 0.42):
    box(0.03, 0.1, 0.22, -1.255, 0.82, s, bulb, 0.008)
    box(0.03, 0.1, 0.22, 1.25, 0.8, s, red, 0.008)
for x in (-0.82, 0.82):
    for s in (-1, 1):
        rod((x, 0.56, s * 0.52), (x, 0.56, s * 0.74), 0.3, black, 16)
        rod((x, 0.56, s * 0.73), (x, 0.56, s * 0.755), 0.17, chrome, 12)
        rod((x, 0.56, s * 0.75), (x, 0.56, s * 0.775), 0.05, steeld, 8)
for x in (-0.45, 0.45):
    for s in (-0.42, 0.42):
        lathe([(0.16, 0), (0.05, 0.3), (0.05, 0.5)], x, s, yellow, 4, smooth=False)
done("project_car")

# hockey jersey on a hanger (centred, back at z = 0)
prism([(-0.14, 0.45), (-0.4, 0.38), (-0.66, -0.02), (-0.47, -0.12), (-0.33, 0.1), (-0.35, -0.52), (0.35, -0.52), (0.33, 0.1), (0.47, -0.12), (0.66, -0.02), (0.4, 0.38), (0.14, 0.45), (0.0, 0.34)], 0.04, TINT, 0.025, 0.012)
for y in (-0.4, -0.3):
    box(0.69, 0.05, 0.006, 0, y, 0.047, white, 0.0)
for s in (-1, 1):
    box(0.19, 0.045, 0.006, s * 0.5, 0.02, 0.047, white, 0.0, rz=s * -0.95)
rod((-0.4, 0.44, 0.02), (0.4, 0.44, 0.02), 0.014, wood, 6)
rod((0, 0.44, 0.02), (0, 0.56, 0.02), 0.008, chrome, 5)
done("jersey")

# boom microphone clamped to the desk (origin), capsule toward -X and -Z
box(0.09, 0.05, 0.09, 0, 0.025, 0, black, 0.01)
loop([(0, 0.03, 0), (0.0, 0.46, -0.04)], 0.016, dark, 8)
loop([(0.0, 0.46, -0.04), (-0.42, 0.56, -0.24)], 0.014, dark, 8)
ball(0.028, 0.0, 0.46, -0.04, chrome)
rod((-0.42, 0.56, -0.24), (-0.46, 0.49, -0.27), 0.01, dark, 6)
rod((-0.47, 0.5, -0.3), (-0.47, 0.44, -0.18), 0.052, black, 12)
rod((-0.47, 0.485, -0.27), (-0.47, 0.47, -0.24), 0.056, chrome, 12)
done("boom_mic")
loop([(math.cos(math.pi * i / 8) * 0.1, 0.03, -math.sin(math.pi * i / 8) * 0.11) for i in range(9)], 0.014, black, 6)
for s in (-0.1, 0.1):
    cyl(0.055, 0.0, 0.05, s, 0.01, red, 12)
    cyl(0.045, 0.05, 0.068, s, 0.01, black, 12)
done("headphones")
box(0.52, 0.05, 0.32, 0, 0.025, 0, dark, 0.012)
box(0.48, 0.008, 0.28, 0, 0.052, 0, steeld, 0.0)
for i in range(6):
    x = -0.2 + i * 0.08
    box(0.008, 0.004, 0.13, x, 0.058, 0.05, black, 0.0)
    box(0.03, 0.025, 0.018, x, 0.066, 0.02 + (i * 37 % 7) * 0.012, white, 0.004)
    for j in range(2):
        cyl(0.013, 0.056, 0.08, x, -0.095 + j * 0.045, [red, yellow, blue][(i + j) % 3], 8)
done("mixer")

bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True)
total = 0
for o in bpy.data.objects:
    t = sum(len(p.vertices) - 2 for p in o.data.polygons)
    total += t
    print("TRIS", o.name, t)
print("TOTAL", total, len(bpy.data.objects))
