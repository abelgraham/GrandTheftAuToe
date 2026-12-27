# Builds assets/props/metro_props.glb: road signs, street furniture, houses, towers, airport pieces and the
# Minneapolis landmarks used by scripts/world/metro_kit.gd.
# Run: flatpak run org.blender.Blender -b --python tools/blender/metro_props.py -- assets/props/metro_props.glb
# Every object is one vertex-painted mesh. "<name>__glow" holds the lit parts of <name>.
# Coordinates below are GODOT space (x right, y up, +z front); converted to Blender on creation.
import bpy, math, sys

out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)


def lin(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


STEEL, DARK, BLACK = (0.45, 0.47, 0.52), (0.18, 0.19, 0.23), (0.05, 0.05, 0.06)
WHITE, SNOW, RED = (0.93, 0.93, 0.9), (0.92, 0.95, 1.0), (0.75, 0.08, 0.07)
GOLD, PURPLE = (0.98, 0.76, 0.16), (0.30, 0.12, 0.48)
GREEN, BLUE, YELLOW = (0.05, 0.36, 0.22), (0.07, 0.2, 0.55), (0.96, 0.78, 0.1)
BRICK, STONE, GRANITE = (0.55, 0.27, 0.2), (0.74, 0.71, 0.63), (0.58, 0.32, 0.27)
GLASS, WARM, WOOD = (0.2, 0.34, 0.5), (1.0, 0.82, 0.48), (0.5, 0.33, 0.18)
COPPER, CONCRETE = (0.3, 0.55, 0.47), (0.62, 0.65, 0.7)

cur = {}  # part suffix -> (verts, faces, colours)


def add(verts, faces, col, glow=False):
    v, f, c = cur.setdefault("__glow" if glow else "", ([], [], []))
    base = len(v)
    v.extend((x, -z, y) for x, y, z in verts)
    for face in faces:
        f.append([base + i for i in face])
        c.append(lin(col))


def hull(bottom, top, col, glow=False, caps=(True, True)):
    """A prism between two equally long rings of (x, y, z), both counter-clockwise seen from above."""
    n = len(bottom)
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    if caps[0]:
        faces.append(tuple(reversed(range(n))))
    if caps[1]:
        faces.append(tuple(range(n, 2 * n)))
    add(list(bottom) + list(top), faces, col, glow)


def ring(cx, y, cz, rx, rz, n, start=0.0):
    return [(cx + rx * math.cos(start + math.tau * i / n), y, cz - rz * math.sin(start + math.tau * i / n)) for i in range(n)]


def box(size, at, col, glow=False):
    w, h, d = size
    x, y, z = at
    b = [(x - w / 2, y - h / 2, z + d / 2), (x + w / 2, y - h / 2, z + d / 2), (x + w / 2, y - h / 2, z - d / 2), (x - w / 2, y - h / 2, z - d / 2)]
    hull(b, [(px, py + h, pz) for px, py, pz in b], col, glow)


def cyl(r0, r1, h, at, col, n=8, glow=False):
    x, y, z = at
    hull(ring(x, y - h / 2, z, r0, r0, n, math.pi / n), ring(x, y + h / 2, z, r1, r1, n, math.pi / n), col, glow)


def plate(pts, z, t, col, back=None):
    """A flat shape in the x/y plane (counter-clockwise seen from the front), t thick, facing +z."""
    n = len(pts)
    verts = [(x, y, z + t / 2) for x, y in pts] + [(x, y, z - t / 2) for x, y in pts]
    add(verts, [tuple(range(n))], col)
    add(verts, [tuple(reversed(range(n, 2 * n)))], back or col)
    add(verts, [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)], back or col)


def scaled(pts, k):
    return [(x * k, y * k) for x, y in pts]


def bar(a, b, r, col, n=6):
    ax, ay, az = a
    bx, by, bz = b
    d = (bx - ax, by - ay, bz - az)
    ln = math.sqrt(sum(v * v for v in d)) or 1.0
    d = tuple(v / ln for v in d)
    up = (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0)
    u = (d[1] * up[2] - d[2] * up[1], d[2] * up[0] - d[0] * up[2], d[0] * up[1] - d[1] * up[0])
    ul = math.sqrt(sum(v * v for v in u))
    u = tuple(v / ul for v in u)
    w = (d[1] * u[2] - d[2] * u[1], d[2] * u[0] - d[0] * u[2], d[0] * u[1] - d[1] * u[0])
    rings = []
    for p in (a, b):
        rings.append([tuple(p[k] + r * (u[k] * math.cos(math.tau * i / n) + w[k] * math.sin(math.tau * i / n)) for k in range(3)) for i in range(n)])
    hull(rings[0], rings[1], col)


def done(name):
    for suffix, (v, f, c) in cur.items():
        me = bpy.data.meshes.new(name + suffix)
        me.from_pydata(v, [], f)
        ca = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        i = 0
        for poly, col in zip(me.polygons, c):
            for _ in poly.loop_indices:
                ca.data[i].color = (*col, 1.0)
                i += 1
        me.materials.append(paint)
        ob = bpy.data.objects.new(name + suffix, me)
        bpy.context.collection.objects.link(ob)
    cur.clear()


paint = bpy.data.materials.new("paint")
paint.use_nodes = True
node = paint.node_tree.nodes.new("ShaderNodeVertexColor")
node.layer_name = "Col"
paint.node_tree.links.new(node.outputs["Color"], paint.node_tree.nodes["Principled BSDF"].inputs["Base Color"])

# ====================================================================== road signs (face centred on the origin)


def braces(w, h):
    for y in (-h * 0.25, h * 0.25):
        box((w * 0.8, 0.06, 0.05), (0, y, -0.045), STEEL)
        for sx in (-0.3, 0.3):
            box((0.035, 0.035, 0.02), (sx * w, y, -0.08), DARK)


# post: 1 m tall from the ground, scaled in y by the game; base plate and bolts
cyl(0.055, 0.055, 1.0, (0, 0.5, 0), STEEL, 6)
done("post")
box((0.3, 0.04, 0.3), (0, 0.02, 0), DARK)
cyl(0.09, 0.07, 0.1, (0, 0.09, 0), STEEL, 6)
for sx in (-0.11, 0.11):
    for sz in (-0.11, 0.11):
        cyl(0.022, 0.022, 0.05, (sx, 0.06, sz), STEEL, 5)
done("post_base")

octagon = [(0.48 * math.cos(math.pi / 8 + i * math.pi / 4), 0.48 * math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(8)]
plate(octagon, 0, 0.03, WHITE, STEEL)
plate(scaled(octagon, 0.9), 0.018, 0.008, RED)
braces(0.8, 0.7)
done("sign_stop")

tri = [(0.0, -0.5), (0.58, 0.45), (-0.58, 0.45)]
plate(tri, 0, 0.03, RED, STEEL)
plate(scaled(tri, 0.58), 0.02, 0.01, WHITE)
braces(0.6, 0.45)
done("sign_yield")


def rect(w, h):
    return [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]


plate(rect(0.68, 0.86), 0, 0.03, WHITE, STEEL)
plate(rect(0.62, 0.8), 0.018, 0.006, BLACK)
plate(rect(0.56, 0.74), 0.023, 0.006, WHITE)
braces(0.66, 0.8)
done("sign_speed")

# Minnesota trunk highway marker: blue square, gold cap with the North Star
plate(rect(0.86, 0.86), 0, 0.03, WHITE, STEEL)
plate(rect(0.8, 0.8), 0.018, 0.006, BLUE)
plate([(-0.4, 0.14), (0.4, 0.14), (0.4, 0.4), (-0.4, 0.4)], 0.024, 0.006, GOLD)
star = []
for i in range(8):
    r = 0.13 if i % 2 == 0 else 0.035
    a = math.pi / 2 + i * math.pi / 4
    star.append((r * math.cos(a), 0.27 + r * math.sin(a)))
plate(star, 0.03, 0.006, BLUE)
braces(0.8, 0.8)
done("shield_mn")

us = [(0.0, -0.46), (0.26, -0.38), (0.42, -0.2), (0.44, 0.02), (0.36, 0.16), (0.44, 0.34), (0.3, 0.44), (0.14, 0.38), (0.0, 0.46),
      (-0.14, 0.38), (-0.3, 0.44), (-0.44, 0.34), (-0.36, 0.16), (-0.44, 0.02), (-0.42, -0.2), (-0.26, -0.38)]
plate(rect(0.96, 0.98), -0.012, 0.024, BLACK, STEEL)
plate(us, 0.012, 0.01, WHITE)
braces(0.9, 0.9)
done("shield_us")

inter = [(0.0, -0.5), (0.26, -0.36), (0.4, -0.14), (0.45, 0.1), (0.42, 0.3), (0.47, 0.42), (0.3, 0.46), (0.14, 0.42), (0.0, 0.46),
         (-0.14, 0.42), (-0.3, 0.46), (-0.47, 0.42), (-0.42, 0.3), (-0.45, 0.1), (-0.4, -0.14), (-0.26, -0.36)]
plate(inter, 0, 0.03, WHITE, STEEL)
plate(scaled(inter, 0.93), 0.018, 0.006, BLUE)
plate([(-0.39, 0.2), (0.39, 0.2), (0.41, 0.39), (0.27, 0.42), (0.13, 0.39), (0.0, 0.42), (-0.13, 0.39), (-0.27, 0.42), (-0.41, 0.39)], 0.024, 0.006, RED)
braces(0.7, 0.7)
done("shield_i")

# street name blade, read from both sides
box((1.5, 0.3, 0.025), (0, 0, 0), WHITE)
box((1.46, 0.26, 0.035), (0, 0, 0), GREEN)
box((0.14, 0.1, 0.07), (0, -0.19, 0), STEEL)
done("blade")

# guide board: 1 x 1, scaled to size by the game
box((1.0, 1.0, 0.03), (0, 0, -0.015), STEEL)
box((0.98, 0.95, 0.012), (0, 0, 0.004), WHITE)
box((0.955, 0.9, 0.012), (0, 0, 0.008), GREEN)
for y in (-0.3, 0.3):
    box((0.86, 0.06, 0.05), (0, y, -0.055), DARK)
done("guide")

# breakable roadside speed sign: post, base and plate in one mesh
cyl(0.04, 0.04, 2.0, (0, 1.0, 0), STEEL, 6)
box((0.22, 0.03, 0.22), (0, 0.015, 0), DARK)
for sx in (-0.08, 0.08):
    for sz in (-0.08, 0.08):
        cyl(0.016, 0.016, 0.04, (sx, 0.045, sz), STEEL, 5)
for y, w, h, z, col in ((2.2, 0.62, 0.78, 0.045, WHITE), (2.2, 0.56, 0.72, 0.064, BLACK), (2.2, 0.5, 0.66, 0.07, WHITE)):
    box((w, h, 0.03 if w > 0.6 else 0.006), (0, y, z), col)
for x in (-0.09, 0.09):
    box((0.11, 0.24, 0.008), (x, 2.12, 0.076), BLACK)
box((0.34, 0.05, 0.008), (0, 2.42, 0.076), BLACK)
for y in (2.0, 2.4):
    box((0.4, 0.05, 0.04), (0, y, 0.02), DARK)
box((0.64, 0.05, 0.09), (0, 2.615, 0.045), SNOW)
done("sign_prop")

# ====================================================================== street furniture (ground at y=0)
cyl(0.2, 0.17, 0.45, (0, 0.22, 0), DARK)
for sx in (-0.2, 0.2):
    for sz in (-0.2, 0.2):
        cyl(0.03, 0.03, 0.07, (sx, 0.04, sz), STEEL, 5)
cyl(0.11, 0.07, 6.0, (0, 3.2, 0), DARK)
bar((0, 6.1, 0), (0, 6.45, 0.6), 0.05, DARK)
bar((0, 6.45, 0.6), (0, 6.45, 1.5), 0.045, DARK)
box((0.34, 0.16, 0.7), (0, 6.42, 1.75), STEEL)
box((0.38, 0.05, 0.6), (0, 6.53, 1.72), SNOW)
box((0.24, 0.05, 0.5), (0, 6.31, 1.77), WARM, True)
done("lamp")

for y in (4.9, 3.35):
    bar((0, y, 0), (0.75, y, 0), 0.025, DARK)
box((0.6, 1.45, 0.02), (0.43, 4.12, 0), PURPLE)
for y in (3.55, 4.7):
    box((0.6, 0.11, 0.03), (0.43, y, 0), GOLD)
horn = [(0.2, 4.0), (0.62, 4.22), (0.68, 4.42), (0.55, 4.34), (0.2, 4.1)]
plate(horn, 0.025, 0.006, GOLD)
done("banner")

for sx in (-0.75, 0.75):
    box((0.08, 0.45, 0.45), (sx, 0.22, 0), DARK)
    box((0.08, 0.55, 0.06), (sx, 0.68, -0.2), DARK)
    box((0.1, 0.06, 0.5), (sx, 0.62, 0.02), DARK)
for z in (-0.13, 0.03, 0.19):
    box((1.8, 0.06, 0.13), (0, 0.47, z), WOOD)
for y in (0.72, 0.9):
    box((1.8, 0.13, 0.05), (0, y, -0.18), WOOD)
box((1.0, 0.07, 0.4), (0.2, 0.53, 0.03), SNOW)
done("bench")

cyl(0.21, 0.21, 0.07, (0, 0.035, 0), RED)
for i in range(6):
    a = i * math.tau / 6
    cyl(0.022, 0.022, 0.05, (0.17 * math.cos(a), 0.09, 0.17 * math.sin(a)), STEEL, 5)
cyl(0.16, 0.14, 0.55, (0, 0.34, 0), RED)
cyl(0.2, 0.2, 0.07, (0, 0.64, 0), RED)
cyl(0.17, 0.09, 0.14, (0, 0.74, 0), YELLOW)
cyl(0.05, 0.04, 0.09, (0, 0.85, 0), RED, 5)
for sx in (-1, 1):
    bar((0.1 * sx, 0.43, 0), (0.24 * sx, 0.43, 0), 0.08, YELLOW)
    bar((0.24 * sx, 0.43, 0), (0.28 * sx, 0.43, 0), 0.04, RED)
bar((0, 0.39, 0.1), (0, 0.39, 0.23), 0.1, YELLOW)
bar((0, 0.39, 0.23), (0, 0.39, 0.27), 0.04, RED)
done("hydrant")

for sx in (-0.22, 0.22):
    for sz in (-0.18, 0.18):
        box((0.07, 0.3, 0.07), (sx, 0.15, sz), DARK)
        box((0.11, 0.03, 0.11), (sx, 0.015, sz), DARK)
box((0.6, 0.7, 0.5), (0, 0.65, 0), BLUE)
arc = [(0.3 * math.cos(math.pi * i / 6), 1.0 + 0.2 * math.sin(math.pi * i / 6)) for i in range(7)]
plate(arc, 0, 0.5, BLUE)
box((0.4, 0.07, 0.04), (0, 1.07, 0.26), BLACK)
box((0.3, 0.035, 0.05), (0, 1.0, 0.27), STEEL)
box((0.4, 0.18, 0.02), (0, 0.72, 0.26), SNOW)
box((0.4, 0.04, 0.022), (0, 0.72, 0.262), RED)
box((0.44, 0.04, 0.4), (0, 1.2, 0), SNOW)
done("mailbox")

cyl(0.09, 0.07, 0.08, (0, 0.04, 0), DARK)
cyl(0.045, 0.045, 1.05, (0, 0.58, 0), STEEL, 6)
box((0.24, 0.24, 0.15), (0, 1.22, 0), DARK)
dome = [(0.12 * math.cos(math.pi * i / 6), 1.34 + 0.11 * math.sin(math.pi * i / 6)) for i in range(7)]
plate(dome, 0, 0.14, DARK)
box((0.15, 0.09, 0.01), (0, 1.34, 0.076), WHITE)
box((0.015, 0.06, 0.012), (0.02, 1.35, 0.084), RED)
box((0.05, 0.012, 0.02), (0, 1.22, 0.082), STEEL)
bar((0.12, 1.2, 0), (0.17, 1.2, 0), 0.035, STEEL)
done("meter")

cyl(0.28, 0.33, 0.85, (0, 0.43, 0), (0.22, 0.42, 0.3), 10)
for y in (0.16, 0.7):
    cyl(0.345, 0.345, 0.05, (0, y, 0), STEEL, 10)
for i in range(10):
    a = i * math.tau / 10
    bar((0.31 * math.cos(a), 0.18, 0.31 * math.sin(a)), (0.335 * math.cos(a), 0.68, 0.335 * math.sin(a)), 0.012, DARK, 4)
cyl(0.36, 0.16, 0.18, (0, 0.95, 0), DARK, 10)
cyl(0.07, 0.07, 0.06, (0, 1.07, 0), STEEL, 6)
done("trash")

# pine
cyl(0.2, 0.16, 1.1, (0, 0.55, 0), (0.28, 0.18, 0.11), 6)
for i, (r, y) in enumerate(((1.7, 1.6), (1.35, 2.6), (1.0, 3.5), (0.62, 4.3))):
    cyl(r, 0.02, 1.5, (0, y, 0), (0.09, 0.24, 0.17), 8)
    cyl(r * 0.55, 0.0, 0.7, (0, y + 0.45, 0), SNOW, 8)
done("pine")

# parked car: white paint takes the instance colour
BODY = (1.0, 1.0, 1.0)
box((1.8, 0.45, 4.3), (0, 0.6, 0), BODY)
box((1.82, 0.12, 4.36), (0, 0.42, 0), DARK)
cab = [(-0.86, 0.82, 1.0), (0.86, 0.82, 1.0), (0.86, 0.82, -1.35), (-0.86, 0.82, -1.35)]
top = [(-0.72, 1.45, 0.35), (0.72, 1.45, 0.35), (0.72, 1.45, -0.95), (-0.72, 1.45, -0.95)]
hull(cab, top, (0.12, 0.17, 0.25))
box((1.48, 0.07, 1.34), (0, 1.48, -0.3), BODY)
box((1.3, 0.1, 1.1), (0, 1.56, -0.3), SNOW)
for sx in (-0.9, 0.9):
    for sz in (-1.4, 1.45):
        bar((sx - 0.12, 0.34, sz), (sx + 0.12, 0.34, sz), 0.34, BLACK, 8)
        bar((sx - 0.135, 0.34, sz), (sx + 0.135, 0.34, sz), 0.15, STEEL, 6)
for sx in (-0.6, 0.6):
    box((0.36, 0.14, 0.04), (sx, 0.66, 2.17), (1.0, 0.95, 0.75))
    box((0.36, 0.14, 0.04), (sx, 0.66, -2.17), RED)
done("car")


# ====================================================================== homes
def windows(cols, rows, w, x0, x1, y0, dy, z, lit_every=3):
    for r in range(rows):
        for c in range(cols):
            x = x0 + (x1 - x0) * (c + 0.5) / cols
            y = y0 + r * dy
            box((w + 0.16, dy * 0.55 + 0.16, 0.05), (x, y, z), WHITE)
            lit = (r * 5 + c * 3) % lit_every == 0
            box((w, dy * 0.55, 0.09), (x, y, z), WARM if lit else GLASS, lit)


# house 9 x 7, door toward +z
box((9, 3.2, 7), (0, 1.6, 0), (0.94, 0.92, 0.88))
eave, ridge = 3.2, 5.3
for x in (-4.5, 4.5):
    plate_pts = [(x, eave, 3.5), (x, eave, -3.5), (x, ridge, 0)]
    add(plate_pts, [(0, 1, 2) if x > 0 else (0, 2, 1)], (0.94, 0.92, 0.88))
for sz in (1, -1):
    quad = [(-4.9, eave - 0.15, sz * 4.0), (4.9, eave - 0.15, sz * 4.0), (4.9, ridge + 0.05, 0), (-4.9, ridge + 0.05, 0)]
    add(quad, [(0, 1, 2, 3) if sz > 0 else (3, 2, 1, 0)], SNOW)
    add([(p[0], p[1] - 0.14, p[2]) for p in quad], [(3, 2, 1, 0) if sz > 0 else (0, 1, 2, 3)], DARK)
    box((9.8, 0.14, 0.1), (0, eave - 0.2, sz * 4.0), DARK)
box((0.7, 2.0, 0.7), (2.6, 5.0, -1.2), BRICK)
box((0.8, 0.14, 0.8), (2.6, 6.05, -1.2), SNOW)
box((1.1, 2.1, 0.08), (0, 1.05, 3.52), (0.35, 0.12, 0.1))
box((0.08, 0.08, 0.08), (0.35, 1.05, 3.6), GOLD)
box((1.9, 0.12, 1.0), (0, 2.35, 4.0), DARK)
box((1.8, 0.1, 0.9), (0, 2.45, 4.0), SNOW)
box((1.8, 0.2, 0.9), (0, 0.1, 4.0), CONCRETE)
windows(2, 1, 1.3, -4.2, -0.8, 1.7, 2.2, 3.5, 2)
windows(2, 1, 1.3, 0.8, 4.2, 1.7, 2.2, 3.5, 3)
windows(3, 1, 1.2, -4.0, 4.0, 1.7, 2.2, -3.5, 2)
done("house")

# walk-up apartment block 22 x 10
box((22, 10, 10), (0, 5, 0), (0.95, 0.9, 0.86))
box((22.5, 0.45, 10.5), (0, 10.2, 0), DARK)
box((22, 0.25, 10), (0, 10.55, 0), SNOW)
box((2.4, 2.6, 0.2), (0, 1.3, 5.05), DARK)
box((3.6, 0.2, 1.4), (0, 2.9, 5.6), PURPLE)
for z in (5.0, -5.0):
    windows(5, 3, 1.3, -10.6, -1.6, 1.8, 3.0, z)
    windows(5, 3, 1.3, 1.6, 10.6, 1.8, 3.0, z, 4)
for x in (-6.1, 6.1):
    for y in (3.9, 6.9):
        box((9.2, 0.12, 0.9), (x, y, 5.45), CONCRETE)
        box((9.2, 0.06, 0.06), (x, y + 0.9, 5.85), DARK)
        for i in range(13):
            box((0.05, 0.9, 0.05), (x - 4.5 + i * 0.75, y + 0.45, 5.85), DARK)
for x in (-8, 6):
    box((2.2, 0.9, 1.6), (x, 11.1, -2), STEEL)
done("apartment")

# Cedar-Riverside style tower: ordinary homes, coloured panels
W, D, H = 14.0, 11.0, 40.0
box((W, H, D), (0, H / 2, 0), CONCRETE)
panels = [(0.9, 0.9, 0.86), (0.82, 0.24, 0.16), (0.95, 0.75, 0.18), (0.2, 0.4, 0.66), (0.9, 0.9, 0.86)]
for face in (1, -1):
    for fl in range(12):
        y = 3.6 + fl * 3.0
        for c in range(5):
            x = -W / 2 + 1.4 + c * 2.8
            box((2.3, 0.9, 0.12), (x, y - 1.0, face * D / 2), panels[(c * 3 + fl * 7 + (face > 0)) % 5])
            lit = (c * 2 + fl * 5) % 7 == 0
            box((2.3, 1.3, 0.1), (x, y + 0.2, face * D / 2), WARM if lit else GLASS, lit)
        box((W + 0.3, 0.14, 0.3), (0, y - 1.55, face * D / 2), DARK)
    for fl in range(12):
        box((0.12, 1.3, D - 3), (face * W / 2, 3.8 + fl * 3.0, 0), GLASS)
box((5, 2.6, 4), (-2, H + 1.3, 0), DARK)
box((W + 0.4, 0.4, D + 0.4), (0, H + 0.2, 0), SNOW)
box((4, 2.8, 0.3), (0, 1.4, D / 2 + 0.05), DARK)
done("riverside")


# ====================================================================== downtown towers: unit box, scaled by the game
def faces(fn):
    """fn(u, v, du, dv, depth) on the four walls of the unit box."""
    fn(lambda u, v, du, dv, t: box((du, dv, t), (u, v, 0.5), WALLC[0], False))


def wall_box(side, u, v, du, dv, t, col, glow=False):
    if side < 2:
        box((du, dv, t), (u, v, 0.5 if side == 0 else -0.5), col, glow)
    else:
        box((t, dv, du), (0.5 if side == 2 else -0.5, v, u), col, glow)


def tower(name, style):
    box((1, 1, 1), (0, 0.5, 0), (0.95, 0.95, 0.95))
    for side in range(4):
        if style == "bands":
            for fl in range(14):
                v = 0.085 + fl * 0.064
                wall_box(side, 0, v, 0.94, 0.036, 0.008, (0.28, 0.4, 0.56))
        elif style == "ribs":
            for c in range(7):
                wall_box(side, -0.39 + c * 0.13, 0.52, 0.075, 0.86, 0.006, (0.25, 0.36, 0.52))
                wall_box(side, -0.455 + c * 0.13, 0.5, 0.02, 1.0, 0.03, (1, 1, 1))
        else:
            for fl in range(11):
                for c in range(5):
                    lit = (fl * 7 + c * 3 + side) % 9 == 0
                    wall_box(side, -0.36 + c * 0.18, 0.1 + fl * 0.079, 0.1, 0.045, 0.008, WARM if lit else (0.3, 0.38, 0.52), lit)
        wall_box(side, 0, 0.025, 1.0, 0.05, 0.03, (0.45, 0.45, 0.5))
        wall_box(side, 0, 0.985, 1.0, 0.03, 0.035, (0.75, 0.75, 0.78))
    box((0.55, 0.05, 0.5), (0.05, 1.025, 0), (0.45, 0.45, 0.5))
    box((0.9, 0.012, 0.9), (0, 1.008, 0), SNOW)
    done(name)


tower("tower_bands", "bands")
tower("tower_ribs", "ribs")
tower("tower_grid", "grid")


# ====================================================================== landmarks (front toward +z)
def arched(x, y, z, w, h, col=GLASS, glow=False):
    pts = [(-w / 2, 0), (w / 2, 0), (w / 2, h - w / 2)]
    pts += [(w / 2 * math.cos(math.pi * i / 6), h - w / 2 + w / 2 * math.sin(math.pi * i / 6)) for i in range(1, 6)]
    pts += [(-w / 2, h - w / 2)]
    plate([(x + px, y + py) for px, py in pts], z, 0.16, col)


def pyramid(x, y, z, w, d, h, col):
    b = [(x - w / 2, y, z + d / 2), (x + w / 2, y, z + d / 2), (x + w / 2, y, z - d / 2), (x - w / 2, y, z - d / 2)]
    hull(b, [(x + (p[0] - x) * 0.04, y + h, z + (p[2] - z) * 0.04) for p in b], col)


# City Hall: red granite, corner turrets, the clock tower
box((34, 15, 20), (0, 7.5, 0), GRANITE)
box((34.6, 0.6, 20.6), (0, 15.3, 0), STONE)
for face in (1, -1):
    for i in range(12):
        x = -15.4 + i * 2.8
        if abs(x) < 3.6:
            continue
        for y, h in ((1.2, 3.2), (6.0, 3.0), (10.6, 2.6)):
            arched(x, y, face * 10.0, 1.5, h)
    pyramid(0, 15.6, face * 6.0, 33, 8, 4.0, COPPER)
for sx in (-16, 16):
    for sz in (-9, 9):
        cyl(2.4, 2.4, 19, (sx, 9.5, sz), GRANITE, 8)
        cyl(2.9, 0.05, 5.5, (sx, 21.7, sz), COPPER, 8)
box((7.4, 34, 7.4), (0, 17, 7.6), GRANITE)
box((8.2, 0.7, 8.2), (0, 26, 7.6), STONE)
box((8.2, 0.7, 8.2), (0, 34, 7.6), STONE)
for face, z in ((1, 11.35), (-1, 3.85)):
    clock = [(2.4 * math.cos(math.tau * i / 16), 30 + 2.4 * math.sin(math.tau * i / 16)) for i in range(16)]
    plate(clock, z, 0.1, WHITE)
    box((0.22, 1.9, 0.08), (0, 30.8, z + face * 0.08), BLACK)
    box((1.3, 0.22, 0.08), (0.55, 30, z + face * 0.08), BLACK)
arched(0, 0, 11.35, 3.2, 5.0, DARK)
pyramid(0, 34.3, 7.6, 8.4, 8.4, 11, COPPER)
for sx in (-3.5, 3.5):
    for sz in (4.1, 11.1):
        pyramid(sx, 34.3, sz, 1.4, 1.4, 4.0, COPPER)
bar((0, 45, 7.6), (0, 49, 7.6), 0.12, GOLD)
done("city_hall")

# Hennepin County Government Center: two granite slabs joined high up
for sx in (-8.5, 8.5):
    box((11, 44, 18), (sx, 22, 0), (0.66, 0.5, 0.45))
    for face in (1, -1):
        for c in range(5):
            box((0.9, 41, 0.14), (sx - 4 + c * 2.0, 21.5, face * 9.0), (0.2, 0.27, 0.38))
    for fl in range(14):
        box((11.2, 0.22, 18.2), (sx, 3 + fl * 3, 0), (0.56, 0.42, 0.38))
    box((11.4, 0.7, 18.4), (sx, 44.3, 0), DARK)
    box((10.6, 0.3, 17.6), (sx, 44.8, 0), SNOW)
for y in (13, 27, 41):
    box((6.2, 2.6, 7), (0, y, 0), (0.25, 0.36, 0.5))
    box((6.3, 0.3, 7.2), (0, y + 1.45, 0), DARK)
done("gov_center")

# federal courthouse: pale stone, portico
box((30, 13, 16), (0, 6.5, -1), STONE)
box((31, 0.9, 17), (0, 13.4, -1), (0.84, 0.82, 0.76))
box((30.5, 0.3, 16.5), (0, 14, -1), SNOW)
for face_z in (7.0, -9.0):
    for i in range(10):
        x = -13 + i * 2.89
        if face_z > 0 and abs(x) < 8:
            continue
        for y in (2.4, 6.4, 10.4):
            box((1.3, 2.4, 0.12), (x, y, face_z), GLASS)
for i in range(3):
    box((17 - i * 0.8, 0.28, 4.4 - i * 0.7), (0, 0.14 + i * 0.28, 8.4 - i * 0.35), CONCRETE)
for i in range(6):
    x = -6.5 + i * 2.6
    cyl(0.55, 0.47, 8.6, (x, 5.0, 8.6), (0.86, 0.84, 0.78), 10)
    box((1.4, 0.35, 1.4), (x, 9.45, 8.6), STONE)
    box((1.4, 0.3, 1.4), (x, 0.9, 8.6), STONE)
box((16, 1.5, 3.4), (0, 10.3, 8.4), (0.84, 0.82, 0.76))
hull([(-8, 11.05, 10.1), (8, 11.05, 10.1), (8, 11.05, 6.9), (-8, 11.05, 6.9)],
     [(-0.2, 14.4, 10.1), (0.2, 14.4, 10.1), (0.2, 14.4, 6.9), (-0.2, 14.4, 6.9)], STONE)
box((2.6, 4.2, 0.2), (0, 3.0, 7.05), DARK)
done("courthouse")

# Central Library: glass box under the sweeping wing roof
box((30, 11, 18), (0, 5.5, 0), (0.34, 0.55, 0.68))
for face in (1, -1):
    for i in range(16):
        box((0.16, 11, 0.14), (-15 + i * 2, 5.5, face * 9), (0.82, 0.84, 0.86))
    for y in (3.6, 7.3):
        box((30.2, 0.3, 0.2), (0, y, face * 9), (0.82, 0.84, 0.86))
    box((5, 3.4, 0.2), (0, 1.7, face * 9.1), WARM, True)
hull([(-18, 11.2, 11), (18, 13.6, 11), (18, 13.6, -11), (-18, 11.2, -11)],
     [(-18, 11.7, 11), (18, 14.1, 11), (18, 14.1, -11), (-18, 11.7, -11)], (0.86, 0.88, 0.9))
for sx in (-13, 13):
    bar((sx, 0, 10.4), (sx, 11.4 if sx < 0 else 13.0, 10.4), 0.2, STEEL)
done("library")

# IDS Center: eight-sided blue glass with stepped corners
oct_pts = [(-9, 4), (-7, 7), (-4, 9), (4, 9), (7, 7), (9, 4), (9, -4), (7, -7), (4, -9), (-4, -9), (-7, -7), (-9, -4)]


def ids_ring(y, k=1.0):
    return [(x * k, y, z * k) for x, z in oct_pts]


hull(ids_ring(0), ids_ring(62), (0.3, 0.48, 0.68))
for fl in range(20):
    hull(ids_ring(3 + fl * 3, 1.008), ids_ring(3.25 + fl * 3, 1.008), (0.66, 0.76, 0.86), caps=(False, False))
for x, z in oct_pts:
    bar((x * 1.01, 0, z * 1.01), (x * 1.01, 62, z * 1.01), 0.14, (0.75, 0.82, 0.9), 4)
hull(ids_ring(62, 0.94), ids_ring(64, 0.94), (0.8, 0.9, 1.0), True)
hull(ids_ring(64, 0.7), ids_ring(66, 0.7), DARK)
box((13, 4.4, 0.4), (0, 2.2, 9.1), WARM, True)
for sx in (-3, 3):
    bar((sx, 66, 0), (sx, 74, 0), 0.12, STEEL)
done("ids")

# Foshay Tower: tapered limestone obelisk
for y0, y1, w0, w1 in ((0, 6, 11, 11), (6, 38, 8, 5.6), (38, 40, 6.2, 6.2)):
    hull([(-w0 / 2, y0, w0 / 2), (w0 / 2, y0, w0 / 2), (w0 / 2, y0, -w0 / 2), (-w0 / 2, y0, -w0 / 2)],
         [(-w1 / 2, y1, w1 / 2), (w1 / 2, y1, w1 / 2), (w1 / 2, y1, -w1 / 2), (-w1 / 2, y1, -w1 / 2)], STONE)
for fl in range(10):
    y = 8 + fl * 2.9
    w = 8 - (y - 6) / 32 * 2.4
    for face in (1, -1):
        for c in range(3):
            box((w * 0.14, 1.6, 0.1), ((c - 1) * w * 0.26, y, face * w / 2), GLASS)
            box((0.1, 1.6, w * 0.14), (face * w / 2, y, (c - 1) * w * 0.26), GLASS)
pyramid(0, 40, 0, 5.8, 5.8, 4.5, STONE)
bar((0, 44, 0), (0, 52, 0), 0.1, STEEL)
done("foshay")

# the football stadium: a purple glass prow leaning west
base = [(-32, 0, 0), (-18, 0, 24), (30, 0, 24), (32, 0, 16), (32, 0, -16), (30, 0, -24), (-18, 0, -24)]
mid = [(-35, 16, 0), (-19, 14, 24), (30, 13, 24), (32, 13, 16), (32, 13, -16), (30, 13, -24), (-19, 14, -24)]
hull(base, mid, (0.2, 0.13, 0.3))
roof = [(-35, 16.01, 0), (-19, 14.01, 24), (30, 13.01, 24), (32, 13.01, 16), (32, 13.01, -16), (30, 13.01, -24), (-19, 14.01, -24)]
ridge_a, ridge_b = (-39, 36, 0), (26, 23, 0)
rv = roof + [ridge_a, ridge_b]
add(rv, [(0, 1, 7), (1, 2, 8, 7), (2, 3, 8)], PURPLE)
add(rv, [(4, 5, 8), (5, 6, 7, 8), (6, 0, 7)], (0.38, 0.17, 0.6))
add(rv, [(3, 4, 8)], (0.45, 0.65, 0.85))
bar(ridge_a, ridge_b, 0.5, GOLD)
for p in base:
    q = mid[base.index(p)]
    bar(p, q, 0.35, (0.6, 0.66, 0.75))
for i in range(12):
    x = -16 + i * 4
    for face in (1, -1):
        box((3.2, 9, 0.2), (x, 5.5, face * 24.1), (0.34, 0.5, 0.68))
    bar((x + 2, 13.2, 24.2), (x + 2, 13.2, -24.2), 0.0, GOLD, 3)
for face in (1, -1):
    box((49, 1.0, 0.4), (6, 11.5, face * 24.2), GOLD)
for z in range(-12, 13, 4):
    box((0.2, 7, 3.4), (32.15, 4.5, z), (0.45, 0.65, 0.85))
box((0.6, 4.5, 14), (32.3, 2.25, 0), WARM, True)
done("stadium")

# the Gjallarhorn out front (mouth up, curling)
prev = None
for i in range(11):
    t = i / 10.0
    a = -0.3 + t * 2.2
    p = (math.sin(a) * 3.6 - 1.0, 0.8 + (1 - math.cos(a)) * 3.6, 0)
    r = 0.14 + t * t * 1.5
    if prev:
        q, rr = prev
        d = (p[0] - q[0], p[1] - q[1])
        ln = math.hypot(*d)
        nx, ny = -d[1] / ln, d[0] / ln
        lo = [(q[0] + nx * rr * math.cos(math.tau * k / 8), q[1] + ny * rr * math.cos(math.tau * k / 8), rr * math.sin(math.tau * k / 8)) for k in range(8)]
        hi = [(p[0] + nx * r * math.cos(math.tau * k / 8), p[1] + ny * r * math.cos(math.tau * k / 8), r * math.sin(math.tau * k / 8)) for k in range(8)]
        hull(lo, hi, GOLD if i in (3, 4, 10) else (0.93, 0.89, 0.76))
    prev = (p, r)
box((3, 0.8, 2.4), (-1.2, 0.4, 0), CONCRETE)
done("horn")

# walleye on a fork (a plaza sculpture)
box((8, 0.8, 8), (0, 0.4, 0), CONCRETE)
bar((0, 0.8, 0), (0, 7.2, 0), 0.34, STEEL, 8)
box((2.6, 0.5, 0.6), (0, 7.4, 0), STEEL)
for x in (-1.05, -0.35, 0.35, 1.05):
    bar((x, 7.4, 0), (x, 10.0, 0), 0.14, STEEL)
body = [(-3.8, 10.5), (-3.0, 9.8), (-1.2, 9.4), (0.8, 9.6), (2.6, 10.2), (3.6, 10.5), (2.6, 10.9), (0.6, 11.7), (-1.2, 11.8), (-3.0, 11.2)]
plate(body, 0, 0.9, (0.6, 0.55, 0.22))
plate([(3.4, 10.5), (4.9, 9.4), (4.5, 10.5), (4.9, 11.6)], 0, 0.3, (0.5, 0.44, 0.2))
plate([(-1.0, 11.7), (0.0, 12.8), (1.2, 11.6)], 0, 0.15, (0.5, 0.44, 0.2))
plate([(-2.9, 10.5), (-2.6, 10.8), (-2.3, 10.5), (-2.6, 10.25)], 0.48, 0.08, BLACK)
for x in (-1.4, -0.2, 1.0):
    plate([(x, 9.8), (x + 0.3, 9.8), (x + 0.6, 11.4), (x + 0.3, 11.4)], 0.47, 0.05, (0.3, 0.3, 0.14))
done("walleye")

# ballpark: tiered limestone stands around a snowed-in diamond, open toward +z (the street)
for tier in range(4):
    h = 3 + tier * 2.6
    off = tier * 2.2
    box((2.2, h, 40), (-31 - off, h / 2, -2), STONE if tier % 2 == 0 else (0.66, 0.6, 0.5))
    box((2.2, h, 40), (31 + off, h / 2, -2), STONE if tier % 2 == 0 else (0.66, 0.6, 0.5))
    box((64 + off * 2, h, 2.0), (0, h / 2, -22 - off * 0.9), STONE if tier % 2 == 0 else (0.66, 0.6, 0.5))
    for sx in (-31 - off, 31 + off):
        box((2.0, 0.25, 39.6), (sx, h + 0.12, -2), (0.1, 0.25, 0.2))
box((60, 0.08, 40), (0, 0.06, -1), SNOW)
diamond = [(0, 14), (-11, 3), (0, -8), (11, 3)]
for i in range(4):
    a, b = diamond[i], diamond[(i + 1) % 4]
    bar((a[0], 0.12, a[1]), (b[0], 0.12, b[1]), 0.45, (0.66, 0.45, 0.3), 4)
    box((1.3, 0.25, 1.3), (a[0], 0.2, a[1]), WHITE)
for sx in (-36, 36):
    for sz in (-24, 16):
        bar((sx, 0, sz), (sx, 24, sz), 0.35, STEEL)
        box((6, 3, 0.8), (sx * 0.97, 25, sz), DARK)
        for i in range(8):
            box((0.9, 0.9, 0.2), (sx * 0.97 - 2.2 + (i % 4) * 1.45, 24.4 + (i // 4) * 1.2, sz + 0.5), WARM, True)
box((20, 7, 1.0), (0, 14, -30), (0.08, 0.14, 0.12))
for sx in (-8, 8):
    bar((sx, 0, -30), (sx, 11, -30), 0.4, STEEL)
for sx in (-21, 21):
    box((18, 6, 2), (sx, 3, 19), STONE)
    for i in range(5):
        arched(sx - 6.4 + i * 3.2, 0, 20.05, 2.0, 4.0, DARK)
done("ballpark")

# Stone Arch Bridge parapet and cutwaters, 38 m along z, deck 8 wide, deck top at ground level
for sx in (-4.2, 4.2):
    box((0.6, 0.35, 38), (sx, 0.18, 0), GRANITE)
    box((0.5, 0.2, 38), (sx, 1.05, 0), STONE)
    for i in range(20):
        box((0.45, 0.62, 0.7), (sx, 0.65, -18.6 + i * 1.96), STONE)
    for z in (-12.7, 0.0, 12.7):
        out_x = sx * 1.6
        hull([(sx, 0, z + 2.2), (out_x, 0, z), (sx, 0, z - 2.2), (sx * 0.9, 0, z)] if sx > 0 else [(sx, 0, z - 2.2), (out_x, 0, z), (sx, 0, z + 2.2), (sx * 0.9, 0, z)],
             [(sx, 1.0, z + 1.8), (out_x * 0.93, 1.0, z), (sx, 1.0, z - 1.8), (sx * 0.9, 1.0, z)] if sx > 0 else [(sx, 1.0, z - 1.8), (out_x * 0.93, 1.0, z), (sx, 1.0, z + 1.8), (sx * 0.9, 1.0, z)], GRANITE)
done("arch_bridge")

# Mill City: the ruined flour mill wall and its silos
for y in (0, 4.2, 8.4):
    for i in range(9):
        x = -16 + i * 4
        if y > 8 and i in (2, 3, 7):
            continue
        box((1.4, 4.2, 1.4), (x - 2, y + 2.1, 0), BRICK)
        if not (y > 4 and i == 3):
            box((2.6, 1.0, 1.2), (x, y + 3.7, 0), (0.62, 0.34, 0.25))
            box((2.8, 0.14, 1.3), (x, y + 4.26, 0), SNOW)
    box((1.4, 4.2, 1.4), (18, y + 2.1, 0), BRICK)
for i in range(3):
    x = -9 + i * 6.4
    cyl(3.1, 3.1, 19, (x, 9.5, -8), (0.82, 0.8, 0.72), 10)
    cyl(3.2, 0.8, 2.0, (x, 20, -8), SNOW, 10)
    for y in (6, 12, 18):
        cyl(3.18, 3.18, 0.25, (x, y, -8), STEEL, 10)
box((8, 6, 6), (-9 + 3 * 6.4, 14, -8), BRICK)
windows(3, 1, 1.0, 6.6, 13.8, 14, 3.0, -5.0, 2)
done("mill")

# brick warehouse shell (also hides the shop back rooms that sit on the riverfront)
box((13.4, 7, 11.4), (0, 3.5, 0), BRICK)
box((13.9, 0.45, 11.9), (0, 7.1, 0), DARK)
box((13.4, 0.3, 11.4), (0, 7.45, 0), SNOW)
for z in (5.72, -5.72):
    for i in range(4):
        arched(-4.8 + i * 3.2, 1.0, z, 1.6, 2.4)
        arched(-4.8 + i * 3.2, 4.2, z, 1.6, 2.2)
for x in (-6.72, 6.72):
    for y in (2.2, 5.3):
        for z in (-3, 0, 3):
            box((0.14, 1.8, 1.3), (x, y, z), GLASS)
done("warehouse")


# ====================================================================== airports
def terminal(name, w):
    box((w, 7, 12), (0, 3.5, 0), (0.78, 0.8, 0.83))
    box((w + 2, 0.5, 14), (0, 7.25, 0), (0.25, 0.28, 0.34))
    box((w, 0.25, 12), (0, 7.6, 0), SNOW)
    n = int(w / 3)
    for face in (1, -1):
        box((w - 3, 3.6, 0.12), (0, 2.5, face * 6.0), (0.3, 0.52, 0.68))
        for i in range(n + 1):
            x = -(w - 3) / 2 + i * (w - 3) / n
            box((0.14, 3.6, 0.1), (x, 2.5, face * 6.08), (0.85, 0.87, 0.9))
        for x in (-w / 4, w / 4):
            box((2.6, 2.6, 0.16), (x, 1.3, face * 6.1), DARK)
            box((2.2, 2.3, 0.06), (x, 1.2, face * 6.2), WARM, True)
        box((w - 3, 0.25, 1.8), (0, 4.45, face * 6.9), STEEL)
        for i in range(int(w / 8) + 1):
            x = -(w - 4) / 2 + i * (w - 4) / int(w / 8)
            cyl(0.14, 0.14, 4.4, (x, 2.2, face * 7.6), STEEL, 6)
    for i in range(int(w / 12)):
        box((2.6, 1.0, 2.0), (-w / 2 + 6 + i * 12, 8.1, -2), STEEL)
    done(name)


terminal("terminal_small", 34)
terminal("terminal_big", 90)

box((3.6, 18, 3.6), (0, 9, 0), CONCRETE)
for y in (4, 9, 14):
    for z in (1.85, -1.85):
        box((0.8, 1.4, 0.1), (0, y, z), GLASS)
hull([(-2.4, 18, 2.4), (2.4, 18, 2.4), (2.4, 18, -2.4), (-2.4, 18, -2.4)],
     [(-3.4, 20.6, 3.4), (3.4, 20.6, 3.4), (3.4, 20.6, -3.4), (-3.4, 20.6, -3.4)], (0.22, 0.44, 0.58))
box((7.4, 0.6, 7.4), (0, 20.9, 0), (0.25, 0.28, 0.34))
box((5.0, 0.2, 5.0), (0, 17.9, 0), STEEL)
for sx in (-3.0, 3.0):
    for sz in (-3.0, 3.0):
        bar((sx * 0.85, 18.3, sz * 0.85), (sx * 1.1, 20.7, sz * 1.1), 0.1, STEEL, 4)
bar((0, 21.2, 0), (0, 23.4, 0), 0.08, STEEL)
box((0.45, 0.45, 0.45), (0, 23.5, 0), (1.0, 0.2, 0.15), True)
done("control_tower")

# hangar 20 wide, 14 deep, open toward +z, curved roof
metal = (0.52, 0.57, 0.64)
box((20, 6.4, 0.4), (0, 3.2, -7), metal)
for sx in (-10, 10):
    box((0.4, 6.4, 14), (sx, 3.2, 0), metal)
    for z in (-5, -1, 3):
        box((0.6, 6.4, 0.25), (sx, 3.2, z), (0.42, 0.46, 0.54))
arc = [(-10.4 + 20.8 * i / 10, 6.4 + 2.6 * math.sin(math.pi * i / 10)) for i in range(11)]
for (x0, y0), (x1, y1) in zip(arc, arc[1:]):
    q = [(x0, y0, 7.4), (x1, y1, 7.4), (x1, y1, -7.4), (x0, y0, -7.4)]
    add(q, [(0, 1, 2, 3)], (0.34, 0.38, 0.47))
    add([(x, y - 0.12, z) for x, y, z in q], [(3, 2, 1, 0)], DARK)
for z in (7.35, -7.35):
    gable = [(x, y) for x, y in arc]
    plate([(-10.4, 6.3), (10.4, 6.3)] + list(reversed(gable))[1:-1], z, 0.2, metal)
done("hangar")

bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True)
print("MODELS", len(bpy.data.objects), "TRIS", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects))
