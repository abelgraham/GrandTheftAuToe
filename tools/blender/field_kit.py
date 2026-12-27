# Builds assets/props/field_kit.glb: bush plane, helicopter, parachute, airport ground equipment and the
# breakable street furniture. Loaded by scripts/gfx/field_kit.gd.
# Run: flatpak run --filesystem=$PWD org.blender.Blender -b --python $PWD/tools/blender/field_kit.py -- $PWD/assets/props/field_kit.glb
# Coordinates below are GODOT's (x right, y up, -z forward); converted on creation.
# Every object is one vertex-coloured mesh; "*_glass" objects get the glass material in game.
import bpy, bmesh, math, sys
from mathutils import Vector, Matrix

out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)

YELLOW, PURPLE, GOLD = (0.90, 0.68, 0.12), (0.30, 0.12, 0.46), (0.95, 0.75, 0.17)
DARK, BLACK, RUBBER = (0.17, 0.18, 0.21), (0.05, 0.05, 0.06), (0.09, 0.09, 0.10)
STEEL, ALU, WHITE = (0.46, 0.48, 0.53), (0.70, 0.72, 0.76), (0.90, 0.91, 0.90)
RED, ORANGE, BLUE = (0.72, 0.09, 0.07), (0.95, 0.42, 0.05), (0.07, 0.20, 0.52)
GLASS, SNOW = (0.13, 0.22, 0.31), (0.92, 0.95, 1.0)
WOOD, GREEN = (0.48, 0.31, 0.16), (0.20, 0.38, 0.27)


def lin(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def B(p):
    return Vector((p[0], -p[2], p[1]))


cur = {}  # object name suffix -> (verts, faces, colours)


def emit(bm, col, smooth=True, tag=""):
    """Takes a bmesh in Godot space; col is a colour or f(face centre) -> (colour, tag)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.index_update()
    pos = [v.co.copy() for v in bm.verts]
    groups = {}
    for f in bm.faces:
        c, t = col(f.calc_center_median()) if callable(col) else (col, tag)
        groups.setdefault(t, []).append(([v.index for v in f.verts], c))
    for t, faces in groups.items():
        v, fs, cs = cur.setdefault(t, ([], [], []))
        used = {}
        for idx, c in faces:
            face = []
            for i in idx:
                if i not in used:
                    used[i] = len(v)
                    v.append(B(pos[i]))
                face.append(used[i])
            fs.append((face, smooth))
            cs.append(lin(c))
    bm.free()


def mesh_of(verts, faces):
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    return bm


def loft(rings, col, smooth=True, caps=(True, True)):
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces = []
    for k in range(len(rings) - 1):
        a, b = k * n, (k + 1) * n
        faces += [(a + i, a + (i + 1) % n, b + (i + 1) % n, b + i) for i in range(n)]
    if caps[0]:
        faces.append(tuple(range(n)))
    if caps[1]:
        faces.append(tuple(range(n * (len(rings) - 1), n * len(rings))))
    emit(mesh_of(verts, faces), col, smooth)


def box(size, at, col, bevel=0.0, rot=(0, 0, 0), tag=""):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(size) * 0.45), segments=1, affect="EDGES", profile=0.5)
    m = Matrix.Translation(at) @ (Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X"))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    emit(bm, col, bevel > 0, tag)


def frame(d):
    d = d.normalized()
    u = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))).normalized()
    return u, d.cross(u)


def tube(a, b, r, col, r1=None, n=8, caps=True):
    a, b = Vector(a), Vector(b)
    u, w = frame(b - a)
    rings = [[p + (u * math.cos(math.tau * i / n) + w * math.sin(math.tau * i / n)) * rr for i in range(n)]
             for p, rr in ((a, r), (b, r if r1 is None else r1))]
    loft(rings, col, True, (caps, caps))


def path(pts, r, col, n=6):
    """A bent pipe through pts with shared rings, so bends stay closed."""
    pts = [Vector(p) for p in pts]
    rings = []
    u, w = frame(pts[1] - pts[0])
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = (u - d * u.dot(d)).normalized()
        w = d.cross(u)
        rings.append([p + (u * math.cos(math.tau * k / n) + w * math.sin(math.tau * k / n)) * r for k in range(n)])
    loft(rings, col, True)


def revolve(profile, at, axis, col, n=14):
    """profile = [(offset along axis, radius)], swept round axis ('x', 'y' or 'z')."""
    at = Vector(at)
    ax = {"x": Vector((1, 0, 0)), "y": Vector((0, 1, 0)), "z": Vector((0, 0, 1))}[axis]
    u, w = frame(ax)
    rings = [[at + ax * o + (u * math.cos(math.tau * i / n) + w * math.sin(math.tau * i / n)) * r for i in range(n)] for o, r in profile]
    loft(rings, col, True, (profile[0][1] > 0.001, profile[-1][1] > 0.001))


def wheel(at, r, width, hub=STEEL, n=14):
    h = width / 2
    revolve([(-h * 0.8, r * 0.55), (-h, r * 0.72), (-h * 0.9, r * 0.92), (-h * 0.55, r), (h * 0.55, r),
             (h * 0.9, r * 0.92), (h, r * 0.72), (h * 0.8, r * 0.55)], at, "x", RUBBER, n)
    revolve([(-h * 0.9, 0.0), (-h * 0.86, r * 0.5), (h * 0.86, r * 0.5), (h * 0.9, 0.0)], at, "x", hub, 10)


def side(pts, width, col, x=0.0, bevel=0.03, tag=""):
    """A side silhouette [(z, y), ...] extruded to width."""
    bm = bmesh.new()
    left = [bm.verts.new((x - width / 2, y, z)) for z, y in pts]
    right = [bm.verts.new((x + width / 2, y, z)) for z, y in pts]
    bm.faces.new(left)
    bm.faces.new(list(reversed(right)))
    n = len(pts)
    for i in range(n):
        bm.faces.new((left[i], right[i], right[(i + 1) % n], left[(i + 1) % n]))
    if bevel > 0:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", profile=0.5)
    emit(bm, col, True, tag)


def done(name, origin=(0, 0, 0)):
    o3 = B(origin)
    for suffix, (v, f, c) in cur.items():
        full = name + ("_" + suffix if suffix else "")
        me = bpy.data.meshes.new(full)
        me.from_pydata([p - o3 for p in v], [], [face for face, _ in f])
        ca = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        i = 0
        for poly, col, (_, smooth) in zip(me.polygons, c, f):
            poly.use_smooth = smooth
            for _ in poly.loop_indices:
                ca.data[i].color = (*col, 1.0)
                i += 1
        me.set_sharp_from_angle(angle=math.radians(38))
        me.materials.append(paint)
        ob = bpy.data.objects.new(full, me)
        ob.location = o3
        bpy.context.collection.objects.link(ob)
    cur.clear()


paint = bpy.data.materials.new("paint")
paint.use_nodes = True
vc = paint.node_tree.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Col"
paint.node_tree.links.new(vc.outputs["Color"], paint.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


# ====================================================================== bush plane (wheels on y=0, nose -z)
def hull_ring(z, w, yb, yt, waist):
    """Fuselage cross-section: 18 points, so each paint stripe and the window band is its own strip of faces."""
    h = yt - yb
    s0, s1, s2 = max(waist - 0.46, yb + h * 0.24), max(waist - 0.38, yb + h * 0.32), max(waist - 0.19, yb + h * 0.5)
    half = [(0.0, yb), (w * 0.66, yb + h * 0.03), (w * 0.93, yb + h * 0.17), (w * 0.975, s0), (w * 0.985, s1), (w * 0.995, s2),
            (w, waist), (w * 0.86, yt - h * 0.13), (w * 0.5, yt - h * 0.01), (0.0, yt)]
    pts = half + [(-x, y) for x, y in reversed(half[1:-1])]
    return [Vector((x, y, z)) for x, y in pts]


def skin(rows, col):
    """col(strip, z): strip 0 = belly .. 3 and 4 = stripes, 6 = windows, 8 = roof; mirrored left and right."""
    rings = [hull_ring(*r) for r in rows]
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces, cols = [], []
    for k in range(len(rings) - 1):
        for i in range(n):
            faces.append((k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i))
            cols.append(col(min(i, n - 1 - i), (rows[k][0] + rows[k + 1][0]) / 2))
    for k, z in ((0, rows[0][0]), (len(rings) - 1, rows[-1][0])):
        faces.append(tuple(range(k * n, k * n + n)))
        cols.append(col(0, z))
    bm = mesh_of(verts, faces)
    centres = [(f.calc_center_median(), c) for f, c in zip(bm.faces, cols)]
    emit(bm, lambda p: min(centres, key=lambda e: (e[0] - p).length_squared)[1])


def plane_skin(strip, z):
    if -1.66 < z < -1.2 and strip >= 6:
        return GLASS, "glass"                                   # windscreen
    if strip == 6 and (-1.15 < z < -0.45 or -0.37 < z < 0.3):
        return GLASS, "glass"                                   # side windows
    if z < -2.55 or (strip == 4 and z < 2.7):
        return PURPLE, ""                                       # cowl lip, cheatline
    if strip == 3 and z < 2.7:
        return WHITE, ""
    return YELLOW, ""


skin([
    (-2.86, 0.34, 0.95, 1.50, 1.24), (-2.62, 0.52, 0.76, 1.66, 1.28), (-2.2, 0.61, 0.66, 1.76, 1.36),
    (-1.66, 0.66, 0.62, 1.80, 1.62), (-1.2, 0.69, 0.60, 2.15, 1.62), (-1.15, 0.69, 0.60, 2.15, 1.62),
    (-0.45, 0.70, 0.60, 2.16, 1.62), (-0.37, 0.70, 0.60, 2.16, 1.62), (0.3, 0.66, 0.64, 2.12, 1.62),
    (0.9, 0.52, 0.76, 1.88, 1.50), (2.0, 0.31, 0.96, 1.69, 1.42), (3.0, 0.15, 1.12, 1.62, 1.40), (3.55, 0.05, 1.22, 1.55, 1.38)], plane_skin)
# intake, chin scoop, exhaust
for sx in (-0.2, 0.2):
    box((0.2, 0.17, 0.06), (sx, 1.36, -2.865), BLACK, 0.02)
box((0.34, 0.14, 0.3), (0, 0.76, -2.35), PURPLE, 0.05, (-0.2, 0, 0))
tube((0.34, 0.74, -2.2), (0.42, 0.58, -1.85), 0.06, DARK)
# door seams, handles, window posts, steps
for sx in (-1, 1):
    box((0.012, 0.86, 0.025), (sx * 0.695, 1.2, -1.2), DARK)
    box((0.012, 0.86, 0.025), (sx * 0.70, 1.2, -0.36), DARK)
    box((0.03, 0.035, 0.14), (sx * 0.715, 1.52, -0.52), STEEL, 0.008)
    path([(sx * 0.6, 0.66, -0.9), (sx * 0.86, 0.5, -0.9), (sx * 0.9, 0.5, -0.55)], 0.022, DARK)
    path([(sx * 0.68, 1.70, -1.2), (sx * 0.34, 2.13, -1.22)], 0.028, YELLOW)
# gear: vee legs, axle brace, tundra tyres, tailwheel
for sx in (-1, 1):
    path([(sx * 0.5, 0.72, -1.55), (sx * 1.0, 0.36, -1.22)], 0.05, DARK)
    path([(sx * 0.5, 0.72, -0.8), (sx * 1.0, 0.36, -1.18)], 0.045, DARK)
    path([(sx * 1.0, 0.36, -1.2), (sx * 0.02, 0.62, -1.2)], 0.028, DARK)
    wheel((sx * 1.14, 0.36, -1.2), 0.36, 0.3, YELLOW)
path([(0, 1.14, 2.9), (0, 0.72, 3.02), (0, 0.5, 3.12)], 0.03, DARK)
wheel((0, 0.15, 3.16), 0.15, 0.09, STEEL, 10)
# radio aerial, beacon
path([(0, 2.14, 0.3), (0, 2.45, 0.42)], 0.012, BLACK, 4)
revolve([(0, 0.055), (0.05, 0.045), (0.09, 0.0)], (0, 2.14, -0.2), "y", RED, 8)
done("plane_body")


# wings: airfoil sections along x
def airfoil(x, y, zc, chord, t):
    """z from the leading edge (-) to trailing (+), round nose."""
    top = [(0.0, 0.0), (0.04, 0.55), (0.14, 0.92), (0.32, 1.0), (0.62, 0.7), (1.0, 0.06)]
    bot = [(1.0, -0.02), (0.62, -0.18), (0.32, -0.3), (0.14, -0.36), (0.04, -0.28)]
    return [Vector((x, y + v * t, zc - chord / 2 + u * chord)) for u, v in top + bot]


for s, name in ((-1, "wing_l"), (1, "wing_r")):
    stations = [(0.02, 2.13, 1.36, 0.17), (0.9, 2.15, 1.36, 0.17), (2.6, 2.19, 1.34, 0.16), (4.6, 2.25, 1.30, 0.14),
                (5.0, 2.27, 1.16, 0.12), (5.2, 2.275, 0.82, 0.07)]

    def wing_col(c):
        if abs(c.x) > 4.6:
            return PURPLE, ""
        if c.z < -1.28:
            return PURPLE, ""                      # de-ice boot along the leading edge
        if c.z > -0.32 and 2.3 < abs(c.x) < 4.5:
            return WHITE, ""                       # aileron
        return YELLOW, ""
    loft([airfoil(s * x, y, -0.75 + (0.06 if x > 4.9 else 0.0), ch, t) for x, y, ch, t in stations], wing_col)
    path([(s * 0.62, 0.78, -1.12), (s * 2.55, 2.15, -1.02)], 0.04, DARK)
    path([(s * 0.62, 0.78, -0.62), (s * 2.55, 2.15, -0.45)], 0.033, DARK)
    path([(s * 1.55, 1.44, -1.07), (s * 1.6, 2.17, -0.7)], 0.02, DARK)
    revolve([(0, 0.0), (0.02, 0.04), (0.08, 0.035), (0.11, 0.0)], (s * 5.2, 2.275, -0.75), "x", RED if s < 0 else (0.1, 0.7, 0.25), 8)
    done(name, (s * 2.6, 2.19, -0.75))

# tail: fin, rudder, tailplanes
side([(2.55, 1.55), (3.12, 2.72), (3.38, 2.86), (3.5, 2.78), (3.56, 1.5)], 0.09, PURPLE)
side([(3.5, 2.8), (3.68, 2.66), (3.78, 2.2), (3.76, 1.45), (3.56, 1.34), (3.56, 2.7)], 0.07, YELLOW)
side([(3.1, 2.34), (3.22, 2.52), (3.49, 2.52), (3.49, 2.34)], 0.105, GOLD, bevel=0.0)
for s in (-1, 1):
    loft([airfoil(s * x, 1.42, zc, ch, t) for x, zc, ch, t in [(0.05, 3.1, 0.98, 0.07), (1.3, 3.18, 0.82, 0.06), (1.68, 3.27, 0.56, 0.04)]],
         lambda c: (PURPLE if abs(c.x) > 1.3 else YELLOW, ""))
    path([(s * 0.1, 1.15, 3.2), (s * 0.9, 1.4, 3.15)], 0.016, DARK, 4)
done("plane_tail", (0, 1.7, 3.2))

# prop + spinner, at the origin of the spin
for s in (-1, 1):
    rings = []
    for y, w, t, tw in [(0.1, 0.08, 0.05, 0.9), (0.35, 0.17, 0.035, 0.6), (0.75, 0.16, 0.025, 0.36), (1.05, 0.12, 0.016, 0.24), (1.17, 0.06, 0.008, 0.2)]:
        ct, st = math.cos(tw * s), math.sin(tw * s)
        rings.append([Vector((a * ct - b * st, s * y, a * st + b * ct)) for a, b in [(-w / 2, 0), (0, -t / 2), (w / 2, 0), (0, t / 2)]])
    loft(rings, lambda c: (GOLD if abs(c.y) > 0.98 else DARK, ""), False)
revolve([(0.25, 0.2), (0.02, 0.2), (-0.12, 0.15), (-0.22, 0.08), (-0.26, 0.0)], (0, 0, 0), "z", PURPLE, 14)
done("plane_prop")


# ====================================================================== helicopter
def heli_skin(strip, z):
    if z < -1.05 and strip >= 5:
        return GLASS, "glass"                                   # bubble
    if strip == 6 and (-0.98 < z < -0.3 or -0.18 < z < 0.34):
        return GLASS, "glass"
    if strip <= 2:
        return GOLD, ""
    if strip == 3:
        return WHITE, ""
    return PURPLE, ""


skin([
    (-2.2, 0.16, 1.0, 1.36, 1.18), (-2.02, 0.5, 0.78, 1.66, 1.2), (-1.66, 0.76, 0.66, 1.96, 1.22), (-1.05, 0.9, 0.6, 2.17, 1.34),
    (-0.98, 0.91, 0.6, 2.18, 1.36), (-0.3, 0.93, 0.6, 2.22, 1.38), (-0.18, 0.93, 0.6, 2.22, 1.38), (0.34, 0.86, 0.66, 2.17, 1.4),
    (0.9, 0.6, 0.92, 2.04, 1.5), (1.35, 0.3, 1.3, 1.85, 1.57)], heli_skin)
path([(0, 1.0, -2.19), (0, 1.55, -2.05), (0, 1.98, -1.66), (0, 2.175, -1.05)], 0.03, PURPLE)  # windscreen centre post
for sx in (-1, 1):
    path([(sx * 0.77, 1.22, -1.66), (sx * 0.62, 1.82, -1.64), (sx * 0.0, 1.97, -1.66)], 0.022, PURPLE, 4)
    box((0.015, 1.1, 0.025), (sx * 0.93, 1.25, -0.24), DARK)
    box((0.03, 0.035, 0.14), (sx * 0.945, 1.3, -0.36), STEEL, 0.008)
# engine deck, intakes, exhaust, mast
side([(-0.85, 2.12), (-0.55, 2.38), (0.45, 2.4), (1.0, 2.16), (1.1, 1.92), (-0.85, 2.0)], 0.78, PURPLE, bevel=0.1)
for sx in (-1, 1):
    box((0.02, 0.14, 0.42), (sx * 0.395, 2.24, 0.12), BLACK)
tube((0.2, 2.24, 0.85), (0.26, 2.34, 1.2), 0.09, DARK)
revolve([(0, 0.17), (0.12, 0.14), (0.16, 0.07), (0.38, 0.06)], (0, 2.36, -0.2), "y", DARK, 10)
for sx in (-0.09, 0.09):
    path([(sx, 2.4, -0.3), (sx, 2.6, -0.24)], 0.018, STEEL, 4)
# tail boom
loft([[Vector((r * math.cos(math.tau * i / 10), y + r * math.sin(math.tau * i / 10), z)) for i in range(10)]
      for z, y, r in [(0.9, 1.55, 0.33), (2.4, 1.62, 0.21), (4.25, 1.74, 0.11)]],
     lambda c: (GOLD if 3.0 < c.z < 3.35 else PURPLE, ""))
# skids, cross tubes, steps
for sx in (-1, 1):
    path([(sx * 1.0, 0.55, -2.05), (sx * 1.0, 0.24, -1.85), (sx * 1.0, 0.08, -1.55), (sx * 1.0, 0.08, 1.05), (sx * 1.0, 0.12, 1.3)], 0.065, DARK, 8)
    for z in (-1.1, 0.45):
        path([(sx * 1.0, 0.1, z), (sx * 0.86, 0.45, z), (sx * 0.55, 0.72, z), (0, 0.76, z)], 0.045, STEEL, 6)
    box((0.14, 0.035, 0.5), (sx * 1.02, 0.42, -0.6), DARK, 0.01)
    path([(sx * 0.82, 0.5, -0.6), (sx * 1.0, 0.42, -0.6)], 0.018, DARK, 4)
revolve([(0, 0.06), (0.05, 0.05), (0.1, 0.0)], (0, 2.39, 0.6), "y", RED, 8)
path([(0, 0.66, -1.5), (0, 0.45, -1.4)], 0.012, BLACK, 4)
done("heli_body")

for s in (-1, 1):
    loft([airfoil(s * x, 1.66, zc, ch, 0.05) for x, zc, ch in [(0.1, 3.3, 0.5), (0.95, 3.36, 0.4)]], GOLD)
    side([(3.14, 1.45), (3.3, 2.02), (3.52, 2.02), (3.6, 1.45), (3.48, 1.34)], 0.045, PURPLE, x=s * 0.97, bevel=0.012)
side([(3.75, 1.74), (4.28, 2.78), (4.55, 2.76), (4.45, 1.74)], 0.08, GOLD)
side([(3.85, 1.7), (4.32, 1.7), (4.46, 1.05), (4.28, 1.02)], 0.07, PURPLE)
path([(0, 1.0, 4.36), (0, 0.92, 4.7)], 0.022, DARK)                     # rotor guard stinger
path([(0.0, 1.75, 4.2), (0.2, 1.75, 4.2)], 0.07, DARK, 8)              # tail gearbox
done("heli_tail", (0, 1.8, 4.0))

for i in range(4):
    a = i * math.tau / 4
    d, p = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
    rings = []
    for r, w, t, y in [(0.45, 0.12, 0.035, 0.0), (0.8, 0.28, 0.045, 0.0), (3.9, 0.27, 0.035, -0.03), (4.2, 0.2, 0.02, -0.045)]:
        rings.append([d * r + p * (a_ * w) + Vector((0, y + b * t, 0)) for a_, b in [(-0.5, 0), (-0.2, 0.5), (0.5, 0.05), (-0.2, -0.5)]])
    loft(rings, lambda c: (GOLD if Vector((c.x, 0, c.z)).length > 3.9 else DARK, ""), False)
    tube(d * 0.1, d * 0.55, 0.04, STEEL)
revolve([(-0.1, 0.15), (0.03, 0.16), (0.09, 0.08), (0.12, 0.0)], (0, 0, 0), "y", DARK, 12)
done("heli_rotor")

for s in (-1, 1):
    box((0.025, 0.56, 0.12), (0, s * 0.37, 0), DARK, 0.008, (0, s * 0.18, 0))
    box((0.03, 0.12, 0.125), (0, s * 0.6, 0), GOLD, 0.008, (0, s * 0.18, 0))
tube((-0.06, 0, 0), (0.07, 0, 0), 0.06, STEEL)
done("heli_tail_rotor")


# ====================================================================== parachute: canopy (origin = its centre), lines, pack
def rib(u, frac):
    """Cross-section of the ram-air wing at span u (-1..1); frac runs 0..1 across one cell."""
    puff = 0.55 + 0.75 * math.sin(math.pi * frac) ** 0.6
    chord = 1.0 - 0.28 * u * u
    roll = -u * 0.55
    at = Vector((u * 2.95, -u * u * 0.95, 0))
    # (z, y): top lip, top surface aft to the trailing edge, bottom forward to the lower lip
    prof = [(-0.82, 0.12), (-0.55, 0.22), (-0.1, 0.23), (0.45, 0.14), (0.88, 0.0), (0.4, -0.05), (-0.2, -0.08), (-0.76, -0.08)]
    pts = []
    for z, y in prof:
        yy = y * puff if y > 0 else y
        pts.append(at + Vector((-math.sin(roll) * yy, math.cos(roll) * yy, z * chord)))
    return pts


CELLS = 9
for i in range(CELLS):
    u0, u1 = -1 + 2 * i / CELLS, -1 + 2 * (i + 1) / CELLS
    rings = [rib(u0 + (u1 - u0) * k / 4, k / 4) for k in range(5)]
    base = PURPLE if i % 2 == 0 else GOLD
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces = [(k * n + j, k * n + (j + 1) % n, (k + 1) * n + (j + 1) % n, (k + 1) * n + j) for k in range(4) for j in range(n)]
    bm = mesh_of(verts, faces)
    bm.faces.index_update()
    # the last strip of each slice (lower lip to upper lip) is the open mouth of the cell
    centres = [(f.calc_center_median(), (0.07, 0.04, 0.1) if f.index % n == n - 1 else base) for f in bm.faces]
    emit(bm, lambda c, centres=centres: (min(centres, key=lambda e: (e[0] - c).length_squared)[1], ""))
for s in (-1, 1):
    r = rib(float(s), 0.0)
    emit(mesh_of(r, [tuple(range(len(r)))]), PURPLE, False)
    tip = [r[1], r[5], r[5] + Vector((s * 0.06, -0.42, 0)), r[1] + Vector((s * 0.06, -0.3, 0))]
    loft([tip, [p + Vector((s * 0.02, 0, 0)) for p in tip]], GOLD, False)
done("chute_canopy")

TOP = Vector((0, 5.2, 0))
for i in (0, 2, 4, 6, 8):
    u = -1 + 2 * (i + 0.5) / CELLS
    sx = -1 if u < 0 else 1
    for s in ((-1, 1) if i == 4 else (sx,)):
        riser = Vector((s * 0.22, 1.85, 0.05))
        for z in (-0.55, 0.0, 0.55):
            top = TOP + Vector((u * 2.95 - math.sin(u * 0.55) * 0.08, -u * u * 0.95 - 0.08, z * (1 - 0.28 * u * u)))
            tube(riser, top, 0.007, (0.82, 0.82, 0.85), n=3, caps=False)
for s in (-1, 1):
    tube((s * 0.19, 1.45, 0.04), (s * 0.22, 1.86, 0.05), 0.022, BLACK, n=4)
    tube((s * 0.27, 1.62, -0.06), (s * 0.34, 1.62, -0.06), 0.035, GOLD, n=6)     # toggle
done("chute_lines")

# pack: origin between the shoulders' backs, +z is behind him
box((0.38, 0.46, 0.17), (0, 0, 0.09), PURPLE, 0.06)
box((0.3, 0.2, 0.06), (0, -0.09, 0.19), PURPLE, 0.025)
box((0.4, 0.045, 0.185), (0, 0.07, 0.09), GOLD, 0.008)
box((0.05, 0.3, 0.012), (0, -0.02, 0.228), BLACK)
box((0.09, 0.05, 0.02), (0.1, -0.17, 0.225), RED, 0.008)
for s in (-1, 1):
    path([(s * 0.13, 0.19, 0.04), (s * 0.15, 0.26, -0.1), (s * 0.15, 0.15, -0.26), (s * 0.13, -0.1, -0.265), (s * 0.15, -0.24, -0.1), (s * 0.14, -0.2, 0.05)], 0.022, BLACK, 4)
path([(-0.13, 0.04, -0.27), (0.13, 0.04, -0.27)], 0.018, BLACK, 4)
box((0.06, 0.05, 0.02), (0, 0.04, -0.285), STEEL, 0.006)
done("chute_pack")


# ====================================================================== airport ground equipment (ground y=0, front -z)
def axle_pair(z, track, r, w, hub=STEEL):
    for s in (-1, 1):
        wheel((s * track, r, z), r, w, hub, 12)


# baggage tractor
side([(-1.15, 0.35), (-1.2, 0.8), (-1.05, 0.95), (-0.45, 1.0), (-0.3, 0.72), (0.55, 0.72), (0.62, 0.95), (1.1, 0.95), (1.15, 0.35)], 1.3, YELLOW, bevel=0.05)
axle_pair(-0.75, 0.66, 0.3, 0.22)
axle_pair(0.72, 0.66, 0.3, 0.22)
box((0.5, 0.12, 0.45), (-0.25, 0.86, 0.25), BLACK, 0.04)
box((0.5, 0.45, 0.1), (-0.25, 1.1, 0.5), BLACK, 0.04)
path([(-0.25, 0.95, -0.5), (-0.25, 1.2, -0.28)], 0.025, DARK)
revolve([(0, 0.17), (0.035, 0.17)], (-0.25, 1.2, -0.27), "z", BLACK, 10)
for s in (-1, 1):
    path([(s * 0.6, 0.9, -0.45), (s * 0.6, 1.85, -0.3), (s * 0.6, 1.85, 0.85), (s * 0.6, 0.9, 0.95)], 0.028, DARK)
    box((0.2, 0.1, 0.04), (s * 0.45, 0.66, -1.215), WHITE, 0.012)
    box((0.14, 0.09, 0.03), (s * 0.5, 0.66, 1.165), RED, 0.008)
box((1.3, 0.05, 1.2), (0, 1.88, 0.27), YELLOW, 0.02)
revolve([(0, 0.07), (0.07, 0.055), (0.11, 0.0)], (0, 1.9, 0.27), "y", ORANGE, 8)
box((0.12, 0.08, 0.3), (0, 0.4, 1.28), DARK, 0.02)
done("tug")

# baggage cart with luggage
box((1.3, 0.1, 1.9), (0, 0.52, 0), DARK, 0.02)
axle_pair(-0.65, 0.62, 0.22, 0.14)
axle_pair(0.65, 0.62, 0.22, 0.14)
for sx in (-0.62, 0.62):
    for sz in (-0.9, 0.9):
        path([(sx, 0.55, sz), (sx, 1.55, sz)], 0.025, STEEL)
    path([(sx, 1.55, -0.9), (sx, 1.55, 0.9)], 0.025, STEEL)
for sz in (-0.9, 0.9):
    path([(-0.62, 1.55, sz), (0.62, 1.55, sz)], 0.025, STEEL)
    box((1.26, 0.25, 0.04), (0, 0.69, sz), BLUE, 0.008)
box((1.36, 0.04, 1.9), (0, 1.6, 0), BLUE, 0.015)
for size, at, col, ry in [((0.55, 0.3, 0.8), (-0.27, 0.73, -0.4), (0.16, 0.2, 0.3), 0.08), ((0.5, 0.36, 0.55), (0.32, 0.76, -0.5), (0.45, 0.1, 0.1), -0.12),
                          ((0.6, 0.26, 0.6), (-0.2, 1.01, -0.35), (0.35, 0.25, 0.16), -0.2), ((0.9, 0.34, 0.4), (0.05, 0.75, 0.3), (0.2, 0.3, 0.2), 0.05),
                          ((0.45, 0.55, 0.3), (0.3, 0.85, 0.68), (0.1, 0.1, 0.12), 0.0), ((0.5, 0.28, 0.45), (-0.3, 0.72, 0.65), (0.6, 0.45, 0.15), 0.15)]:
    box(size, at, col, 0.05, (0, ry, 0))
path([(0, 0.5, -0.95), (0, 0.42, -1.45)], 0.035, DARK)
done("bag_cart")

# belt loader
box((1.5, 0.35, 3.4), (0, 0.62, 0), WHITE, 0.08)
axle_pair(-1.15, 0.74, 0.34, 0.24)
axle_pair(1.15, 0.74, 0.34, 0.24)
box((0.6, 0.75, 0.9), (-0.42, 1.15, 1.0), WHITE, 0.1)
box((0.5, 0.35, 0.02), (-0.42, 1.3, 0.54), GLASS)
side([(1.9, 0.82), (1.9, 1.0), (-2.6, 2.32), (-2.6, 2.14)], 0.72, BLACK, x=0.32, bevel=0.015)
for dx in (-0.4, 0.4):
    side([(1.95, 0.8), (1.95, 1.12), (-2.65, 2.46), (-2.65, 2.14)], 0.06, ORANGE, x=0.32 + dx, bevel=0.012)
path([(0.32, 0.7, -0.7), (0.32, 1.62, -1.15)], 0.08, STEEL)
box((0.5, 0.36, 0.4), (0.32, 1.33, 0.55), (0.35, 0.25, 0.16), 0.07, (0.28, 0, 0))
box((0.45, 0.3, 0.6), (0.32, 1.78, -0.9), (0.16, 0.2, 0.3), 0.07, (0.28, 0, 0))
done("belt_loader")

# passenger stairs on a small truck
box((1.7, 0.3, 4.2), (0, 0.62, 0), WHITE, 0.06)
axle_pair(-1.45, 0.82, 0.38, 0.26)
axle_pair(1.4, 0.82, 0.38, 0.26)
side([(1.05, 0.75), (1.05, 2.0), (1.35, 2.1), (2.05, 1.9), (2.15, 0.75)], 1.7, WHITE, bevel=0.08)
box((1.45, 0.55, 0.05), (0, 1.62, 2.14), GLASS, 0.0, (-0.12, 0, 0))
for s in (-1, 1):
    box((0.02, 0.5, 0.6), (s * 0.86, 1.6, 1.55), GLASS)
STEPS = 11
for i in range(STEPS):
    y, z = 0.85 + i * 0.22, 0.85 - i * 0.27
    box((1.25, 0.06, 0.3), (0, y, z), ALU, 0.008)
top_y, top_z = 0.85 + (STEPS - 1) * 0.22, 0.85 - (STEPS - 1) * 0.27
box((1.35, 0.1, 0.9), (0, top_y, top_z - 0.55), ALU, 0.02)
for s in (-1, 1):
    side([(1.0, 0.62), (1.0, 0.92), (top_z - 1.0, top_y + 0.05), (top_z - 1.0, top_y - 0.25), (top_z - 0.15, top_y - 0.25)], 0.06, PURPLE, x=s * 0.66, bevel=0.012)
    path([(s * 0.66, 1.75, 1.0), (s * 0.66, top_y + 0.95, top_z), (s * 0.66, top_y + 0.95, top_z - 0.98)], 0.03, GOLD)
    for k in range(0, STEPS, 3):
        path([(s * 0.66, 0.85 + k * 0.22, 0.85 - k * 0.27), (s * 0.66, 1.78 + k * 0.22, 0.85 - k * 0.27)], 0.02, STEEL, 4)
    path([(s * 0.66, top_y, top_z - 0.98), (s * 0.66, top_y + 0.95, top_z - 0.98)], 0.02, STEEL, 4)
    path([(s * 0.6, 0.7, -0.9), (s * 0.6, top_y - 0.35, top_z + 0.3)], 0.07, DARK)
done("stairs_truck")

# fuel bowser
box((1.5, 0.22, 5.0), (0, 0.72, 0.1), DARK, 0.04)
for z in (-1.75, 0.9, 1.85):
    axle_pair(z, 0.9, 0.45, 0.32)
side([(-2.55, 0.75), (-2.6, 1.55), (-2.4, 2.25), (-1.35, 2.3), (-1.3, 0.75)], 2.0, RED, bevel=0.12)
box((1.72, 0.55, 0.05), (0, 1.85, -2.52), GLASS, 0.0, (0.28, 0, 0))
for s in (-1, 1):
    box((0.03, 0.55, 0.65), (s * 1.0, 1.85, -1.85), GLASS, 0.005)
    box((0.28, 0.16, 0.05), (s * 0.7, 1.05, -2.6), WHITE, 0.02)
box((2.05, 0.25, 0.2), (0, 0.8, -2.58), STEEL, 0.05)
loft([[Vector((1.02 * math.cos(math.tau * i / 16), 1.62 + 0.78 * math.sin(math.tau * i / 16), z)) for i in range(16)]
      for z in (-1.1,)] + [[Vector((1.02 * k * math.cos(math.tau * i / 16), 1.62 + 0.78 * k * math.sin(math.tau * i / 16), z)) for i in range(16)]
                           for z, k in ((2.45, 1.0), (2.6, 0.82))], lambda c: (RED if -0.2 < c.y - 1.5 < 0.05 else ALU, ""))
for z in (-0.6, 0.6, 1.8):
    revolve([(0, 0.2), (0.1, 0.18)], (0, 2.37, z), "y", STEEL, 10)
for s in (-1, 1):
    box((0.18, 0.1, 3.4), (s * 0.95, 0.98, 0.7), STEEL, 0.02)
revolve([(-0.12, 0.3), (0.12, 0.3)], (1.0, 0.95, 0.0), "x", DARK, 12)
path([(1.12, 0.95, 0.0), (1.2, 0.5, 0.25), (1.1, 0.35, 0.8)], 0.04, BLACK)
box((0.5, 0.35, 0.03), (0, 1.5, 2.62), WHITE, 0.0, (0, 0, math.pi / 4))
done("fuel_truck")

# windsock on a mast
revolve([(0, 0.22), (0.12, 0.2)], (0, 0, 0), "y", DARK, 8)
revolve([(0.1, 0.08), (5.4, 0.05)], (0, 0, 0), "y", ALU, 8)
for k in range(5):
    a, b = Vector((0.1 + k * 0.42, 5.3 - k * k * 0.03, 0)), Vector((0.1 + (k + 1) * 0.42, 5.3 - (k + 1) * (k + 1) * 0.03, 0))
    tube(a, b, 0.3 - k * 0.038, ORANGE if k % 2 == 0 else WHITE, 0.3 - (k + 1) * 0.038, 10, False)
    tube(b, a, 0.27 - (k + 1) * 0.038, ORANGE if k % 2 == 0 else WHITE, 0.27 - k * 0.038, 10, False)
done("windsock")

# ====================================================================== breakable street furniture (ground y=0, front +z)
# hydrant
revolve([(0.0, 0.21), (0.06, 0.21), (0.08, 0.155), (0.14, 0.145), (0.56, 0.15), (0.58, 0.2), (0.65, 0.2), (0.66, 0.165),
         (0.73, 0.15), (0.80, 0.105), (0.84, 0.06), (0.85, 0.0)], (0, 0, 0), "y", RED, 14)
revolve([(0.845, 0.04), (0.91, 0.035)], (0, 0, 0), "y", STEEL, 5)
for i in range(6):
    a = i * math.tau / 6
    for y in (0.065, 0.655):
        revolve([(0, 0.022), (0.022, 0.018)], (0.18 * math.cos(a), y, 0.18 * math.sin(a)), "y", STEEL, 6)
for s in (-1, 1):
    revolve([(s * 0.12, 0.085), (s * 0.21, 0.085)], (0, 0.43, 0), "x", RED, 10)
    revolve([(s * 0.21, 0.098), (s * 0.255, 0.092)], (0, 0.43, 0), "x", GOLD, 10)
    revolve([(s * 0.255, 0.035), (s * 0.29, 0.03)], (0, 0.43, 0), "x", STEEL, 5)
revolve([(0.12, 0.115), (0.22, 0.115)], (0, 0.39, 0), "z", RED, 12)
revolve([(0.22, 0.132), (0.27, 0.125)], (0, 0.39, 0), "z", GOLD, 12)
revolve([(0.27, 0.045), (0.31, 0.04)], (0, 0.39, 0), "z", STEEL, 5)
revolve([(0.85, 0.075), (0.88, 0.05), (0.89, 0.0)], (0.0, -0.005, 0), "y", SNOW, 8)
done("hydrant")

# mailbox: blue collection box with a barrel top
for sx in (-0.23, 0.23):
    for sz in (-0.19, 0.19):
        box((0.06, 0.3, 0.06), (sx, 0.17, sz), BLUE, 0.01)
        box((0.11, 0.025, 0.11), (sx, 0.013, sz), DARK, 0.006)
arc = [(0.25 * math.cos(math.pi * i / 10), 0.98 + 0.23 * math.sin(math.pi * i / 10)) for i in range(11)]
side([(z, y) for z, y in [(0.25, 0.3)] + arc + [(-0.25, 0.3)]], 0.58, BLUE, bevel=0.022)
box((0.46, 0.05, 0.05), (0, 1.1, 0.215), BLUE, 0.015, (-0.5, 0, 0))     # hopper lip
box((0.38, 0.045, 0.02), (0, 1.055, 0.235), BLACK, 0.004)
box((0.24, 0.025, 0.045), (0, 1.02, 0.262), STEEL, 0.008)
box((0.42, 0.19, 0.012), (0, 0.74, 0.253), WHITE, 0.004)
box((0.4, 0.035, 0.012), (0, 0.775, 0.258), RED)
for y in (0.73, 0.69):
    box((0.3, 0.016, 0.012), (0, y, 0.258), BLUE)
box((0.5, 0.02, 0.012), (0, 0.56, 0.253), DARK)
box((0.04, 0.05, 0.02), (0.18, 0.5, 0.255), STEEL, 0.005)
box((0.44, 0.035, 0.24), (0, 1.215, -0.02), SNOW, 0.015)
done("mailbox")

# litter bin: slatted steel can with a domed lid
revolve([(0.0, 0.24), (0.05, 0.27), (0.1, 0.26), (0.78, 0.29), (0.82, 0.27)], (0, 0, 0), "y", DARK, 16)
for i in range(16):
    a = i * math.tau / 16
    c, s_ = math.cos(a), math.sin(a)
    path([(0.285 * c, 0.1, 0.285 * s_), (0.315 * c, 0.76, 0.315 * s_)], 0.019, GREEN, 4)
for y, r in ((0.12, 0.3), (0.75, 0.33)):
    revolve([(-0.025, r), (0.025, r)], (0, y, 0), "y", STEEL, 16)
revolve([(0.82, 0.34), (0.87, 0.34), (0.96, 0.26), (1.02, 0.14), (1.04, 0.0)], (0, 0, 0), "y", GREEN, 16)
for s in (-1, 1):
    box((0.24, 0.085, 0.04), (0, 0.925, s * 0.268), BLACK, 0.01, (-s * 0.75, 0, 0))
box((0.16, 0.2, 0.015), (0, 0.45, 0.318), WHITE, 0.004)
revolve([(1.035, 0.09), (1.065, 0.05), (1.075, 0.0)], (0, 0, 0), "y", SNOW, 8)
done("trash")

# park bench: cast-iron ends, wooden slats, seat faces +z
for sx in (-0.82, 0.82):
    path([(sx, 0.0, 0.24), (sx, 0.22, 0.2), (sx, 0.43, 0.22)], 0.032, DARK)
    path([(sx, 0.0, -0.3), (sx, 0.25, -0.17), (sx, 0.45, -0.18), (sx, 0.72, -0.23), (sx, 0.98, -0.31)], 0.032, DARK)
    path([(sx, 0.43, 0.26), (sx, 0.42, -0.18)], 0.028, DARK)
    path([(sx, 0.42, 0.2), (sx, 0.63, 0.22), (sx, 0.67, 0.12), (sx, 0.65, -0.2)], 0.028, DARK)
    for z in (0.24, -0.3):
        box((0.1, 0.025, 0.09), (sx, 0.013, z), DARK, 0.006)
for z in (-0.11, 0.01, 0.13, 0.245):
    box((1.82, 0.035, 0.1), (0, 0.465, z), WOOD, 0.01)
for y, z, a in ((0.63, -0.2, -0.17), (0.77, -0.232, -0.22), (0.91, -0.272, -0.27)):
    box((1.82, 0.11, 0.032), (0, y, z), WOOD, 0.01, (a, 0, 0))
box((0.12, 0.06, 0.008), (0, 0.78, -0.21), GOLD, 0.0, (-0.22, 0, 0))
box((0.7, 0.03, 0.3), (0.42, 0.493, 0.04), SNOW, 0.014)
done("bench")

# parking meter
revolve([(0.0, 0.1), (0.03, 0.1), (0.08, 0.065), (0.1, 0.045), (1.05, 0.042), (1.1, 0.065), (1.13, 0.06)], (0, 0, 0), "y", STEEL, 10)
head = [(-0.13, 1.13), (0.13, 1.13), (0.15, 1.34)] + [(0.15 * math.cos(math.pi * i / 8), 1.34 + 0.12 * math.sin(math.pi * i / 8)) for i in range(1, 8)] + [(-0.15, 1.34)]
bm = bmesh.new()
front = [bm.verts.new((x, y, 0.075)) for x, y in head]
back = [bm.verts.new((x, y, -0.075)) for x, y in head]
bm.faces.new(front)
bm.faces.new(list(reversed(back)))
for i in range(len(head)):
    bm.faces.new((front[i], back[i], back[(i + 1) % len(head)], front[(i + 1) % len(head)]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.018, segments=1, affect="EDGES", profile=0.5)
emit(bm, DARK)
for s in (-1, 1):
    box((0.19, 0.11, 0.008), (0, 1.355, s * 0.078), WHITE, 0.003)
    box((0.012, 0.075, 0.006), (0.02, 1.345, s * 0.084), RED, 0.0, (0, 0, -0.5 * s))
    box((0.07, 0.02, 0.008), (0, 1.235, s * 0.08), STEEL, 0.004)
box((0.035, 0.05, 0.012), (0.0, 1.17, 0.08), BLACK, 0.004)
revolve([(0, 0.03), (0.05, 0.025)], (0.14, 1.23, 0), "x", STEEL, 8)
revolve([(1.452, 0.09), (1.475, 0.06), (1.488, 0.0)], (0, 0, 0), "y", SNOW, 8)
done("meter")

bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True)
for o in bpy.data.objects:
    print("TRIS", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons))
