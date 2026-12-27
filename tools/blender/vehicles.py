# Builds assets/props/vehicles.glb: the fictional road vehicles added on top of the procedural sedans.
# Run: flatpak run org.blender.Blender -b --python tools/blender/vehicles.py -- /abs/assets/props/vehicles.glb
# One empty per style; its children are separate named panels so CrashFx can crumple, open and drop them.
# Everything is written in CAR space (x right, y up, z back: the nose is at -z, as in Godot) and converted.
# Materials are only names; scripts/gfx/glb_cars.gd swaps in the game's shared materials.
import bpy, math, sys

out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)

COLORS = {"paint": (0.5, 0.05, 0.04), "trim": (0.2, 0.02, 0.02), "dark": (0.004, 0.004, 0.005),
          "glass": (0.01, 0.02, 0.04), "chrome": (0.6, 0.62, 0.66), "steel": (0.1, 0.1, 0.12),
          "head": (1.0, 0.9, 0.5), "tail": (0.6, 0.002, 0.002), "amber": (1.0, 0.25, 0.01),
          "white": (0.8, 0.8, 0.82), "sign": (1.0, 0.6, 0.02)}
MATS = {}
for name, rgb in COLORS.items():
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = 0.4
    MATS[name] = m

WHEEL_Y = 0.34


# ------------------------------------------------------------------ mesh collection
def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def mul(a, k): return (a[0] * k, a[1] * k, a[2] * k)


class Part:
    def __init__(self):
        self.faces = []   # (points, material name)

    def face(self, pts, mat, hint):
        """A polygon turned so that it faces `hint` (Newell normal, so slightly bent quads are fine)."""
        clean = []
        for p in pts:
            if not clean or max(abs(c) for c in sub(p, clean[-1])) > 1e-5:
                clean.append(p)
        if len(clean) > 2 and max(abs(c) for c in sub(clean[0], clean[-1])) < 1e-5:
            clean.pop()
        if len(clean) < 3:
            return
        n = (0.0, 0.0, 0.0)
        for i in range(len(clean)):
            n = add(n, cross(clean[i], clean[(i + 1) % len(clean)]))
        if dot(n, n) < 1e-10:
            return
        if dot(n, hint) < 0:
            clean.reverse()
        self.faces.append((clean, mat))

    def solid(self, rings, mat, caps=True):
        """Closed tube through equal-length rings of points (convex sections)."""
        for i in range(len(rings) - 1):
            a, b = rings[i], rings[i + 1]
            n = len(a)
            mid = mul((sum(p[0] for p in a + b), sum(p[1] for p in a + b), sum(p[2] for p in a + b)), 1.0 / (2 * n))
            for j in range(n):
                q = [a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]]
                c = mul((sum(p[0] for p in q), sum(p[1] for p in q), sum(p[2] for p in q)), 0.25)
                self.face(q, mat, sub(c, mid))
        if caps:
            for r, o in ((rings[0], rings[1]), (rings[-1], rings[-2])):
                c0 = mul((sum(p[0] for p in r), sum(p[1] for p in r), sum(p[2] for p in r)), 1.0 / len(r))
                c1 = mul((sum(p[0] for p in o), sum(p[1] for p in o), sum(p[2] for p in o)), 1.0 / len(o))
                self.face(list(r), mat, sub(c0, c1))

    def box(self, c, s, mat, bevel=0.0):
        """Axis box; `bevel` chamfers the four edges running along x (soft top and bottom)."""
        x0, x1 = c[0] - s[0] / 2, c[0] + s[0] / 2
        h, d = s[1] / 2, s[2] / 2
        b = min(bevel, h * 0.8, d * 0.8)
        if b > 0:
            sec = [(-h + b, -d), (h - b, -d), (h, -d + b), (h, d - b), (h - b, d), (-h + b, d), (-h, d - b), (-h, -d + b)]
        else:
            sec = [(-h, -d), (h, -d), (h, d), (-h, d)]
        self.solid([[(x, c[1] + y, c[2] + z) for y, z in sec] for x in (x0, x1)], mat)

    def disc(self, c, r, depth, mat, axis=2, n=10, r2=None):
        r2 = r if r2 is None else r2
        rings = []
        for t, rr in ((-depth / 2, r), (depth / 2, r2)):
            ring = []
            for i in range(n):
                a = math.tau * i / n
                p = [0.0, 0.0, 0.0]
                p[axis] = t
                p[(axis + 1) % 3] = math.cos(a) * rr
                p[(axis + 2) % 3] = math.sin(a) * rr
                ring.append(add(c, p))
            rings.append(ring)
        self.solid(rings, mat)


def emit(root, name, part):
    if not part.faces:
        return
    lo = [min(p[i] for f, _ in part.faces for p in f) for i in range(3)]
    hi = [max(p[i] for f, _ in part.faces for p in f) for i in range(3)]
    c = tuple((lo[i] + hi[i]) / 2 for i in range(3))
    verts, index, faces, mats, fm = [], {}, [], [], []
    for pts, mat in part.faces:
        f = []
        for p in pts:
            key = (round(p[0], 4), round(p[1], 4), round(p[2], 4))
            if key not in index:
                index[key] = len(verts)
                verts.append((p[0] - c[0], -(p[2] - c[2]), p[1] - c[1]))
            f.append(index[key])
        if len(set(f)) < 3:
            continue
        if mat not in mats:
            mats.append(mat)
        faces.append(f)
        fm.append(mats.index(mat))
    me = bpy.data.meshes.new(root.name + "_" + name)
    me.from_pydata(verts, [], faces)
    for mat in mats:
        me.materials.append(MATS[mat])
    for poly, i in zip(me.polygons, fm):
        poly.material_index = i
        poly.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(42))
    uv = me.uv_layers.new(name="UVMap")   # same projection as CarBody.Loft (paint grain, crack stars)
    for loop in me.loops:
        v = me.vertices[loop.vertex_index].co
        gx, gy, gz = v.x + c[0], v.z + c[1], -v.y + c[2]
        uv.data[loop.index].uv = (gz + gx * 0.5 - c[2], gy + gx * 0.5 - c[1])
    ob = bpy.data.objects.new(root.name + "_" + name, me)
    bpy.context.collection.objects.link(ob)
    ob.parent = root
    ob.location = (c[0], -c[2], c[1])


def empty(name):
    e = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(e)
    return e


# ------------------------------------------------------------------ body loft
def curve(keys, z):
    if z <= keys[0][0]:
        return keys[0][1]
    for (za, va), (zb, vb) in zip(keys, keys[1:]):
        if z <= zb:
            t = (z - za) / (zb - za)
            t = t + (t * t * (3 - 2 * t) - t) * 0.5
            return va + (vb - va) * t
    return keys[-1][1]


def lower(s, z):
    y = s["floor"]
    for wz in s["wheels"]:
        dz = abs(z - wz)
        if dz < s["R"]:
            y = max(y, WHEEL_Y + math.sqrt(s["R"] ** 2 - dz * dz))
    return y


def flare(s, z):
    out_ = 0.0
    for wz in s["wheels"]:
        t = min(max((abs(z - wz) - s["R"] - 0.02) / 0.2, 0.0), 1.0)
        out_ = max(out_, s["flare"] * (1 - t * t * (3 - 2 * t)))
    return out_


def bed_at(s, z):
    return s["tail"] == "bed" and s["gh"]["rz0"] + 0.04 < z


def half(s, z):
    """Right half of the cross-section: floor centre, wheel well, side, shoulder, deck centre."""
    w, fl, yb, yd = curve(s["w"], z), flare(s, z), lower(s, z), curve(s["deck"], z)
    g = s["gh"]
    crown = 0.0 if g["fz0"] < z < g["rz0"] else s["crown"]
    xin = min(0.66, w - 0.15)
    ym = max((s["floor"] + yd) / 2, yb + 0.06)
    ys = max(yd - s["shoulder"], ym + 0.04)
    ye = max(yd - 0.02, ys + 0.025)
    h = [(0, s["floor"]), (xin, s["floor"]), (xin, yb), (w - 0.035 + fl, yb), (w - 0.004 + fl, yb + 0.05),
         (w + fl, ym), (w + fl * 0.35, ys), (w - 0.03, ye), (w - 0.1, max(yd + crown * 0.3, ye)),
         (w * 0.5, max(yd + crown * 0.8, ye)), (0, yd + crown)]
    if bed_at(s, z):
        fy = s["bedfloor"]
        h[7] = (w - 0.02, yd)
        h[8] = (w - 0.11, yd)
        h[9] = (w - 0.13, fy)
        h[10] = (0, fy)
    return h


def ring(s, z):
    h = half(s, z)
    pts = [(x, y, z) for x, y in h] + [(-h[i][0], h[i][1], z) for i in range(9, 0, -1)]
    return pts + [pts[0]]


def stations(s):
    g = s["gh"]
    z0, z1 = s["deck"][0][0], s["deck"][-1][0]
    zs = [z0, z0 + 0.05, z0 + 0.13, z1 - 0.13, z1 - 0.05, z1, g["fz0"], g["rz0"], g["rz0"] + 0.04, g["rz0"] + 0.06,
          s["doors"][0], s["doors"][1]]
    for wz in s["wheels"]:
        zs += [wz + math.cos(math.pi * a / 6) * (s["R"] - 0.001) for a in range(7)]
        zs += [wz - s["R"] - 0.03, wz + s["R"] + 0.03, wz - s["R"] - 0.21, wz + s["R"] + 0.21]
    z = z0 + 0.25
    while z < z1 - 0.2:
        zs.append(z)
        z += 0.34
    res = []
    for v in sorted(zs):
        if z0 <= v <= z1 and (not res or v - res[-1] > 0.015):
            res.append(v)
    return res


def body(s, parts):
    g = s["gh"]
    zs = stations(s)
    rings = [ring(s, z) for z in zs]

    def P(n):
        return parts.setdefault(n, Part())

    for i in range(len(zs) - 1):
        zm = (zs[i] + zs[i + 1]) / 2
        axis = (0, (curve(s["deck"], zm) + s["floor"]) / 2, zm)
        for j in range(20):
            hj = j if j < 10 else 19 - j
            q = [rings[i][j], rings[i + 1][j], rings[i + 1][j + 1], rings[i][j + 1]]
            c = mul(add(add(q[0], q[1]), add(q[2], q[3])), 0.25)
            hint = sub(c, axis)
            side = "R" if j < 10 else "L"
            if hj < 3:
                P("Underside").face(q, "dark", (0, -1, 0) if hj != 1 else (-c[0], 0, 0))
                continue
            mat = "paint"
            if hj == 3 or (hj == 4 and s.get("cladding")):
                mat = s.get("sill", "trim")
            if hj >= 7:
                if bed_at(s, zm):
                    name = "Quarter" + side if hj == 7 else "Deck"
                    mat = "paint" if hj == 7 else "dark"
                    hint = (0, 1, 0) if hj != 8 else (-c[0], 0.2, 0)
                else:
                    name = "Hood" if zm < g["fz0"] else ("Trunk" if zm > g["rz0"] and s["tail"] == "trunk" else "Deck")
                    hint = (0, 1, 0)
            else:
                name = ("Fender" if zm < s["doors"][0] else ("Quarter" if zm > s["doors"][1] else "Door")) + side
            P(name).face(q, mat, hint)
    # rounded nose and tail
    for end, d in ((0, -1.0), (len(zs) - 1, 1.0)):
        r0 = rings[end]
        c = (0, (curve(s["deck"], zs[end]) + s["floor"]) / 2, zs[end])
        shrunk = [r0]
        for k, push in ((0.965, 0.022), (0.9, 0.03)):
            shrunk.append([(p[0] * k, c[1] + (p[1] - c[1]) * k, zs[end] + d * push) for p in r0])
        tip = (0, c[1], zs[end] + d * 0.032)
        name = "NoseCap" if d < 0 else "TailCap"
        for j in range(20):
            for k in range(2):
                q = [shrunk[k][j], shrunk[k][j + 1], shrunk[k + 1][j + 1], shrunk[k + 1][j]]
                out_ = (shrunk[k][j][0], shrunk[k][j][1] - c[1], d * (0.4 + k))
                P(name).face(q, "paint", out_)
            P(name).face([shrunk[2][j], shrunk[2][j + 1], tip], "paint", (0, 0, d))
    # door seams and handles
    for sx, side in ((-1, "L"), (1, "R")):
        door = P("Door" + side)
        for z in s["seams"]:
            top = curve(s["deck"], z) - 0.09
            x = sx * (curve(s["w"], z) + 0.006)
            door.face([(x, 0.42, z - 0.008), (x, 0.42, z + 0.008), (x, top, z + 0.008), (x, top, z - 0.008)], "dark", (sx, 0, 0))
        for z in s["handles"]:
            door.box((sx * (curve(s["w"], z) + 0.008), curve(s["deck"], z) - 0.14, z), (0.022, 0.035, 0.16), s["handle_mat"])


# ------------------------------------------------------------------ greenhouse
def greenhouse(s, parts):
    g = s["gh"]
    fz0, fz1, rz1, rz0, roof = g["fz0"], g["fz1"], g["rz1"], g["rz0"], g["roof"]
    hb, hr = g["hb"], g["hr"]
    zs = [fz0 + (fz1 - fz0) * i / 4 for i in range(5)] + [rz1 + (rz0 - rz1) * i / 4 for i in range(5)]
    zs += [fz1 + (rz1 - fz1) * i / 4 for i in range(1, 4)]
    posts = g.get("posts", [])
    for bz in posts:
        zs += [bz - 0.055, bz + 0.055]
    glass_to = g.get("side_to", rz0)
    zs.append(glass_to)
    z_ = []
    for v in sorted(zs):
        if fz0 <= v <= rz0 and (not z_ or v - z_[-1] > 0.01):
            z_.append(v)
    rings = []
    for z in z_:
        belt = curve(s["deck"], z)
        h, bow = 1.0, 0.0
        if z < fz1:
            t = min(max((z - fz0) / (fz1 - fz0), 0), 1)
            h, bow = 1 - (1 - t) ** 1.35, -0.09 * (1 - t * 0.6)
        elif z > rz1:
            t = min(max((rz0 - z) / max(rz0 - rz1, 0.001), 0), 1)
            h, bow = 1 - (1 - t) ** 1.35, 0.06 * (1 - t * 0.6) * min(max((rz0 - rz1) * 3, 0.2), 1)
        rise = (roof - belt) * h
        xr = hb + (hr - hb) * h
        mid = hb + ((hb + hr) / 2 + 0.03 - hb) * h
        hf = [(hb, belt), (mid, belt + rise * 0.55), (xr, belt + max(rise - 0.07, 0)),
              (xr - 0.09, belt + rise), (xr * 0.55, belt + rise + 0.03), (0, belt + rise + 0.042)]
        r = [(x, y, z + bow * (1 - (x / hb) ** 2)) for x, y in hf]
        r += [(-p[0], p[1], p[2]) for p in reversed(r[:-1])]
        rings.append(r)

    def P(n):
        return parts.setdefault(n, Part())

    for i in range(len(z_) - 1):
        zm = (z_[i] + z_[i + 1]) / 2
        axis = (0, curve(s["deck"], zm), zm)
        for j in range(10):
            hj = j if j < 5 else 9 - j
            q = [rings[i][j], rings[i + 1][j], rings[i + 1][j + 1], rings[i][j + 1]]
            c = mul(add(add(q[0], q[1]), add(q[2], q[3])), 0.25)
            hint = sub(c, axis)
            glassy = None
            if hj < 2:
                post = zm > glass_to or any(abs(zm - bz) < 0.055 for bz in posts)
                if not post:
                    glassy = "GlassR" if j < 5 else "GlassL"
            elif hj >= 3:
                if zm < fz1:
                    glassy = "GlassFront"
                elif zm > rz1:
                    glassy = "GlassRear"
            if glassy:
                P(glassy).face(q, "glass", hint)
                continue
            roofmat = g.get("roofmat", "paint")
            mat = roofmat if hj >= 2 else g.get("pillar", "paint")
            P("Cabin").face(q, mat, hint)
            P("Cabin").face([add(p, mul(hint, -0.012 / max(math.sqrt(dot(hint, hint)), 0.01))) for p in q], "dark", mul(hint, -1))


# ------------------------------------------------------------------ add-on parts
def bumper(s, parts, front):
    d = -1.0 if front else 1.0
    z = d * 2.37
    y, h, dep, mat = s["bumper"]
    halfw = curve(s["w"], d * 2.15) + 0.012
    rings = []
    for i in range(11):
        u = -1 + 0.2 * i
        u = math.copysign(abs(u) ** 0.6, u)
        back = abs(u) ** 5 * 0.14
        k = 1 - abs(u) ** 10 * 0.35
        r = []
        for a in range(8):
            ang = math.tau * a / 8 + math.tau / 16
            cy = math.copysign(abs(math.sin(ang)) ** 0.6, math.sin(ang))
            cz = math.copysign(abs(math.cos(ang)) ** 0.6, math.cos(ang))
            r.append((u * halfw, y + cy * h * 0.54 * k, z - d * back + d * cz * dep * 0.54 * k))
        rings.append(r)
    p = parts.setdefault("BumperFront" if front else "BumperRear", Part())
    p.solid(rings, mat)


def front_end(s, parts):
    kind, y, w, h = s["grille"]
    g = parts.setdefault("Grille", Part())
    z = -2.33
    if kind == "intake":      # low mouth, no chrome
        g.box((0, y, z), (w, h, 0.05), "dark", 0.02)
        g.box((0, y, z - 0.028), (w * 0.96, 0.02, 0.02), "steel")
    else:
        g.box((0, y, z), (w, h, 0.045), "dark")
        frame = s.get("frame", "chrome")
        for yy in (y - h / 2, y + h / 2):
            g.box((0, yy, z - 0.018), (w + 0.05, 0.035, 0.04), frame, 0.008)
        for sx in (-1, 1):
            g.box((sx * w / 2, y, z - 0.018), (0.04, h, 0.04), frame)
        if kind == "bars":
            n = max(int(h / 0.065), 2)
            for i in range(1, n):
                g.box((0, y - h / 2 + h * i / n, z - 0.028), (w - 0.04, 0.022, 0.025), frame)
        elif kind == "slats":
            n = int(w / 0.09)
            for i in range(1, n):
                g.box((-w / 2 + w * i / n, y, z - 0.028), (0.028, h - 0.04, 0.025), frame)
        elif kind == "star":   # split grille with one fat centre bar
            g.box((0, y, z - 0.03), (w - 0.04, 0.05, 0.03), frame, 0.012)
            g.box((0, y, z - 0.035), (0.05, h - 0.03, 0.03), frame)
    shape, lx, ly, lw, lh = s["lamp"]
    for sx, side in ((-1, "L"), (1, "R")):
        lamp = parts.setdefault("HeadLamp" + side, Part())
        cx = sx * lx
        g.box((cx, ly, -2.318), (lw + 0.05, lh + 0.05, 0.05), "dark" if shape == "slit" else s.get("frame", "chrome"), 0.02)
        if shape == "round":
            lamp.disc((cx, ly, -2.352), lh / 2, 0.04, "head", 2, 12, lh / 2 * 0.8)
        elif shape == "quad":
            for o in (-lw / 4, lw / 4):
                lamp.disc((cx + o, ly, -2.352), lh / 2, 0.04, "head", 2, 10, lh / 2 * 0.8)
        else:
            lamp.box((cx, ly, -2.35), (lw, lh, 0.035), "head", 0.015)
        g.box((sx * (lx + 0.02), s["bumper"][0] + 0.1, -2.345), (0.14, 0.05, 0.03), "amber", 0.01)


def rear_end(s, parts):
    lx, ly, lw, lh = s["tlamp"]
    for sx, side in ((-1, "L"), (1, "R")):
        lamp = parts.setdefault("TailLamp" + side, Part())
        lamp.box((sx * lx, ly, 2.34), (lw, lh, 0.045), "tail", 0.012)
    p = parts.setdefault("Exhaust", Part())
    for sx in s.get("pipes", [0.5]):
        p.disc((sx, max(s["floor"] - 0.02, 0.24), 2.34), 0.045, 0.2, "chrome", 2, 8)
        p.disc((sx, max(s["floor"] - 0.02, 0.24), 2.443), 0.03, 0.01, "dark", 2, 8)


def mirrors(s, parts):
    z = s["gh"]["fz0"] + 0.24
    y = curve(s["deck"], z) + 0.1
    w = curve(s["w"], z)
    for sx, side in ((-1, "L"), (1, "R")):
        p = parts.setdefault("Mirror" + side, Part())
        p.box((sx * (w + 0.02), y - 0.05, z), (0.14, 0.035, 0.05), "dark")
        p.box((sx * (w + 0.09), y, z), (0.11, 0.11, 0.15), "paint", 0.035)
        p.box((sx * (w + 0.09), y, z + 0.077), (0.085, 0.08, 0.008), "chrome")


def engine_bay(s, parts):
    g = s["gh"]
    top = curve(s["deck"], -1.5) - 0.17
    base = s["floor"]
    p = parts.setdefault("EngineBay", Part())
    z1 = min(g["fz0"] - 0.04, -1.05)
    mid = (-2.02 + z1) / 2
    p.box((0, base + 0.06, mid), (1.24, 0.12, z1 + 2.02), "dark")
    p.box((0, (base + top) / 2, -1.98), (1.0, top - base, 0.07), "steel")             # radiator
    p.box((0, (base + top) / 2, z1), (1.24, top - base, 0.05), "dark")                # firewall
    p.box((0, top - 0.09, mid), (0.5, 0.18, 0.55), "steel", 0.04)                     # block
    for sx in (-1, 1):
        p.box((sx * 0.15, top + 0.01, mid), (0.16, 0.07, 0.5), "chrome", 0.025)       # rocker covers
        p.box((sx * 0.56, (base + top) / 2, mid), (0.1, top - base, z1 + 2.0), "dark")
    p.disc((0, top + 0.07, mid + 0.05), 0.17, 0.07, "dark", 1, 12)                    # air cleaner
    p.box((0.42, top - 0.06, z1 - 0.18), (0.2, 0.16, 0.24), "dark", 0.02)             # battery
    p.box((0.42, top + 0.03, z1 - 0.18), (0.05, 0.03, 0.05), "amber")


def extras(s, parts):
    g = s["gh"]
    P = lambda n: parts.setdefault(n, Part())
    kind = s["tail"]
    if kind == "hatch":
        h = P("Hatch")
        top = curve(s["deck"], 2.28) - 0.04
        h.box((0, (top + 0.5) / 2, 2.318), (curve(s["w"], 2.2) * 1.7, top - 0.5, 0.045), "paint", 0.02)
        h.box((0, top - 0.09, 2.348), (0.34, 0.035, 0.02), "chrome")
    if kind == "bed":
        top = curve(s["deck"], 2.28)
        t = P("Tailgate")
        t.box((0, (s["bedfloor"] - 0.06 + top) / 2, 2.31), (curve(s["w"], 2.2) * 1.9, top - s["bedfloor"] + 0.06, 0.07), "paint", 0.02)
        t.box((0, top - 0.08, 2.352), (0.4, 0.045, 0.02), "chrome")
    for name in s.get("extras", []):
        if name == "wing":
            p = P("Spoiler")
            y = curve(s["deck"], 1.95) + 0.26
            p.box((0, y, 2.08), (1.74, 0.035, 0.34), "dark", 0.012)
            for sx in (-1, 1):
                p.box((sx * 0.58, y - 0.14, 2.05), (0.045, 0.27, 0.12), "dark")
                p.box((sx * 0.87, y + 0.02, 2.08), (0.025, 0.13, 0.38), "paint")
        elif name == "ducktail":
            p = P("Spoiler")
            p.box((0, curve(s["deck"], 2.15) + 0.045, 2.18), (1.6, 0.05, 0.2), "paint", 0.02)
        elif name == "fin":
            p = P("Fin")
            y = curve(s["deck"], 1.4)
            p.solid([[(x, y - 0.02, 0.8), (x, y - 0.02, 2.0), (x, y + 0.3, 1.95), (x, y + 0.12, 1.3)] for x in (-0.02, 0.02)], "paint")
        elif name == "scoop":
            P("Hood").box((0, curve(s["deck"], -1.55) + 0.055, -1.55), (0.5, 0.09, 0.6), "paint", 0.035)
        elif name == "vents":
            for sx in (-1, 1):
                for i in range(3):
                    z = 1.0 + i * 0.12
                    x = sx * (curve(s["w"], z) + 0.012)
                    P("Quarter" + ("L" if sx < 0 else "R")).box((x, 0.58 + i * 0.03, z), (0.025, 0.2, 0.05), "dark")
        elif name == "rollbar":
            p = P("RollBar")
            y = curve(s["deck"], g["rz0"] + 0.3)
            for sx in (-1, 1):
                p.box((sx * 0.74, (y + 1.6) / 2, g["rz0"] + 0.22), (0.07, 1.6 - y, 0.07), "dark", 0.02)
                p.box((sx * 0.74, y + 0.2, g["rz0"] + 0.45), (0.05, 0.05, 0.5), "dark")
            p.box((0, 1.6, g["rz0"] + 0.22), (1.55, 0.07, 0.07), "dark", 0.02)
            for x in (-0.42, -0.14, 0.14, 0.42):
                p.box((x, 1.68, g["rz0"] + 0.22), (0.16, 0.09, 0.09), "dark", 0.02)
                p.disc((x, 1.68, g["rz0"] + 0.16), 0.05, 0.03, "head", 2, 8)
        elif name == "rack":
            p = P("Rack")
            y = g["roof"] + 0.09
            for sx in (-1, 1):
                p.box((sx * (g["hr"] - 0.12), y, (g["fz1"] + g["rz1"]) / 2), (0.035, 0.035, g["rz1"] - g["fz1"]), "dark")
                for z in (g["fz1"] + 0.1, g["rz1"] - 0.1):
                    p.box((sx * (g["hr"] - 0.12), y - 0.03, z), (0.05, 0.06, 0.05), "dark")
            for z in (g["fz1"] + 0.35, g["rz1"] - 0.3):
                p.box((0, y, z), (g["hr"] * 2 - 0.24, 0.025, 0.04), "steel")
        elif name == "taxisign":
            p = P("RoofSign")
            z = (g["fz1"] + g["rz1"]) / 2
            p.box((0, g["roof"] + 0.075, z), (0.62, 0.06, 0.24), "dark")
            p.box((0, g["roof"] + 0.17, z), (0.56, 0.14, 0.18), "sign", 0.035)
            for sx, side in ((-1, "L"), (1, "R")):
                for i in range(16):
                    zz = -0.8 + i * 0.11
                    x = sx * (curve(s["w"], zz) + 0.012)
                    name_ = ("Door" if s["doors"][0] < zz < s["doors"][1] else ("Quarter" if zz > 0 else "Fender")) + side
                    yy = 0.66 + (0.05 if i % 2 else 0.0)
                    P(name_).box((x, yy, zz), (0.012, 0.05, 0.11), "dark")
        elif name == "cladding":
            for sx, side in ((-1, "L"), (1, "R")):
                P("Door" + side).box((sx * (curve(s["w"], 0.1) + 0.01), 0.42, sum(s["doors"]) / 2), (0.05, 0.12, s["doors"][1] - s["doors"][0] - 0.04), "dark", 0.02)


# ------------------------------------------------------------------ rims (axle along x, outer face +x)
def rim(root, kind):
    p = Part()
    r = 0.245
    n = 14
    for i in range(n):   # lip
        a, b = math.tau * i / n, math.tau * (i + 1) / n
        sec = lambda t: [(-0.03, math.cos(t) * r, math.sin(t) * r), (0.02, math.cos(t) * r, math.sin(t) * r),
                         (0.02, math.cos(t) * (r - 0.03), math.sin(t) * (r - 0.03)), (-0.03, math.cos(t) * (r - 0.03), math.sin(t) * (r - 0.03))]
        p.solid([sec(a), sec(b)], "chrome", False)
    p.disc((-0.04, 0, 0), r - 0.02, 0.012, "dark", 0, n)
    if kind == "steel":
        p.disc((-0.01, 0, 0), r - 0.03, 0.02, "steel", 0, n)
        p.disc((0.012, 0, 0), 0.11, 0.035, "chrome", 0, 12, 0.07)
        for i in range(8):
            a = math.tau * i / 8
            p.disc((0.002, math.cos(a) * 0.165, math.sin(a) * 0.165), 0.028, 0.008, "dark", 0, 6)
    else:
        spokes, wd = (5, 0.062) if kind == "five" else (10, 0.022)
        for i in range(spokes):
            a = math.tau * i / spokes
            u = (math.cos(a), math.sin(a))
            v = (-u[1], u[0])
            sec = []
            for t, x, k in ((0.04, 0.012, 1.0), (r - 0.02, -0.006, 0.6)):
                sec.append([(x + dx, u[0] * t + v[0] * s_ * wd * k / 1.0, u[1] * t + v[1] * s_ * wd * k)
                            for dx, s_ in ((-0.012, -0.5), (0.012, -0.5), (0.012, 0.5), (-0.012, 0.5))])
            p.solid(sec, "chrome" if kind == "five" else "steel")
        p.disc((0.012, 0, 0), 0.06, 0.035, "chrome", 0, 10, 0.045)
    emit(root, "Rim", p)


# ------------------------------------------------------------------ the fleet
def W(a, b, c, d=None):   # half widths: nose, shoulder, tail
    return [(-2.29, a), (-2.15, b - 0.01), (-1.4, b), (0.0, b + 0.004), (1.6, b), (2.15, c), (2.29, d or c - 0.04)]


BASE = {"floor": 0.28, "wheels": (-1.4, 1.5), "R": 0.41, "flare": 0.025, "crown": 0.03, "shoulder": 0.085,
        "doors": (-0.9, 1.05), "tail": "trunk", "seams": [-0.88, 0.05, 1.02], "handles": [-0.14, 0.82], "handle_mat": "chrome",
        "bumper": (0.43, 0.15, 0.16, "paint"), "grille": ("bars", 0.66, 0.8, 0.18), "lamp": ("rect", 0.66, 0.67, 0.3, 0.13),
        "tlamp": (0.66, 0.74, 0.36, 0.13), "rim": "five"}


def V(**kw):
    d = dict(BASE)
    d.update(kw)
    return d


def GH(fz0, fz1, rz1, rz0, roof=1.52, hb=0.84, hr=0.71, **kw):
    d = {"fz0": fz0, "fz1": fz1, "rz1": rz1, "rz0": rz0, "roof": roof, "hb": hb, "hr": hr}
    d.update(kw)
    return d


FLEET = {
    # sedans
    "metro": V(deck=[(-2.29, 0.7), (-2.1, 0.8), (-1.2, 0.9), (-0.9, 0.93), (1.4, 0.98), (2.1, 1.02), (2.29, 0.93)],
               w=W(0.86, 0.94, 0.92), gh=GH(-1.05, -0.38, 0.9, 1.72, 1.55, posts=[0.08]), crown=0.045,
               grille=("intake", 0.56, 0.9, 0.18), lamp=("slit", 0.64, 0.73, 0.36, 0.07), tlamp=(0.62, 0.86, 0.4, 0.09), handle_mat="paint"),
    "regent": V(deck=[(-2.29, 0.92), (-2.16, 0.96), (-1.0, 0.97), (1.7, 0.96), (2.1, 0.94), (2.29, 0.88)],
                w=W(0.9, 0.945, 0.935), gh=GH(-0.82, -0.42, 1.12, 1.5, 1.5, posts=[0.1, 1.0]), doors=(-0.78, 1.18),
                seams=[-0.76, 0.14, 1.14], handles=[-0.02, 0.96], bumper=(0.44, 0.17, 0.16, "chrome"),
                grille=("slats", 0.73, 0.62, 0.3), lamp=("quad", 0.68, 0.74, 0.34, 0.14), tlamp=(0.6, 0.76, 0.5, 0.12), rim="multi", pipes=[-0.55, 0.55]),
    "pico": V(deck=[(-2.1, 0.74), (-1.9, 0.85), (-1.1, 0.95), (1.6, 0.98), (2.29, 0.98)],
              w=W(0.84, 0.925, 0.91), gh=GH(-1.02, -0.5, 1.82, 2.27, 1.6, posts=[0.1, 1.15]), tail="hatch", doors=(-0.85, 1.05),
              grille=("intake", 0.6, 0.6, 0.14), lamp=("round", 0.64, 0.72, 0.2, 0.19), tlamp=(0.78, 0.86, 0.14, 0.24), handle_mat="dark", rim="steel"),
    "taxi": V(deck=[(-2.29, 0.88), (-2.1, 0.93), (-1.1, 0.95), (1.55, 0.96), (2.15, 0.99), (2.29, 0.93)],
              w=W(0.89, 0.945, 0.93), gh=GH(-0.98, -0.6, 1.2, 1.62, 1.6, hr=0.75, posts=[0.06]), extras=["taxisign"],
              bumper=(0.43, 0.16, 0.17, "dark"), grille=("bars", 0.68, 0.7, 0.2), lamp=("rect", 0.65, 0.7, 0.3, 0.15), tlamp=(0.68, 0.75, 0.3, 0.18), rim="steel"),
    # pickups
    "hauler": V(deck=[(-2.29, 1.02), (-2.14, 1.1), (-1.1, 1.13), (-0.9, 1.09), (2.29, 1.09)], floor=0.36, flare=0.055, R=0.43,
                w=W(0.93, 0.965, 0.96, 0.95), gh=GH(-0.98, -0.52, 0.82, 0.94, 1.8, hr=0.76, posts=[-0.08]), tail="bed", bedfloor=0.93,
                doors=(-0.86, 0.8), seams=[-0.84, -0.06, 0.78], handles=[-0.22, 0.6], bumper=(0.48, 0.2, 0.18, "chrome"),
                grille=("bars", 0.82, 1.08, 0.4), lamp=("rect", 0.74, 0.9, 0.24, 0.18), tlamp=(0.82, 0.92, 0.14, 0.26), cladding=True, rim="multi"),
    "rancher": V(deck=[(-2.29, 0.97), (-2.2, 1.0), (-1.0, 1.0), (-0.8, 0.98), (2.29, 0.98)], floor=0.35, crown=0.02,
                 w=W(0.93, 0.94, 0.94, 0.93), gh=GH(-0.86, -0.66, 0.8, 0.86, 1.66, hr=0.77), tail="bed", bedfloor=0.91,
                 doors=(-0.7, 0.76), seams=[-0.68, 0.74], handles=[0.5], bumper=(0.46, 0.14, 0.14, "chrome"),
                 grille=("bars", 0.75, 0.96, 0.24), lamp=("round", 0.72, 0.76, 0.2, 0.19), tlamp=(0.83, 0.78, 0.12, 0.2), rim="steel"),
    "dune": V(deck=[(-2.2, 0.94), (-2.0, 1.04), (-1.1, 1.08), (-0.9, 1.06), (2.29, 1.06)], floor=0.44, flare=0.085, R=0.45,
              w=W(0.82, 0.945, 0.93, 0.9), gh=GH(-0.94, -0.52, 0.78, 0.9, 1.72, hr=0.72), tail="bed", bedfloor=0.92,
              doors=(-0.82, 0.8), seams=[-0.8, 0.78], handles=[0.44], handle_mat="dark", extras=["rollbar", "scoop"], sill="dark", cladding=True,
              bumper=(0.52, 0.2, 0.2, "steel"), grille=("slats", 0.8, 0.8, 0.28), frame="steel",
              lamp=("round", 0.66, 0.86, 0.19, 0.18), tlamp=(0.82, 0.9, 0.12, 0.2), pipes=[-0.6, 0.6]),
    # supercars
    "vespera": V(deck=[(-2.3, 0.45), (-2.15, 0.55), (-0.9, 0.74), (0.4, 0.8), (1.5, 0.9), (2.29, 0.84)], floor=0.22, R=0.405, flare=0.045,
                 w=W(0.76, 0.955, 0.965, 0.9), gh=GH(-0.95, -0.12, 0.5, 1.5, 1.33, 0.8, 0.6, roofmat="dark", pillar="dark"),
                 doors=(-0.8, 0.75), seams=[-0.78, 0.72], handles=[0.5], handle_mat="paint", shoulder=0.13, sill="dark",
                 bumper=(0.29, 0.09, 0.14, "dark"), grille=("intake", 0.36, 1.3, 0.12), lamp=("slit", 0.56, 0.54, 0.34, 0.05),
                 tlamp=(0.5, 0.7, 0.62, 0.05), extras=["vents", "fin"], rim="multi", pipes=[-0.16, 0.16]),
    "halcyon": V(deck=[(-2.29, 0.56), (-2.1, 0.7), (-1.4, 0.87), (-0.7, 0.8), (0.6, 0.8), (1.5, 0.95), (2.1, 0.86), (2.29, 0.7)],
                 floor=0.24, R=0.405, flare=0.065, crown=0.07, w=W(0.72, 0.95, 0.93, 0.82),
                 gh=GH(-0.68, -0.14, 0.5, 1.28, 1.36, 0.78, 0.62, pillar="dark"), doors=(-0.62, 0.78), seams=[-0.6, 0.76], handles=[0.52],
                 handle_mat="paint", bumper=(0.33, 0.11, 0.14, "paint"), grille=("star", 0.46, 0.66, 0.16),
                 lamp=("round", 0.66, 0.65, 0.22, 0.17), tlamp=(0.58, 0.66, 0.26, 0.1), extras=["ducktail"], pipes=[-0.5, -0.36, 0.36, 0.5]),
    "apex": V(deck=[(-2.29, 0.5), (-2.1, 0.66), (-1.4, 0.8), (-0.9, 0.74), (0.6, 0.76), (1.4, 0.96), (2.29, 0.95)],
              floor=0.2, R=0.41, flare=0.075, w=W(0.9, 0.97, 0.975, 0.94),
              gh=GH(-0.92, -0.2, 0.34, 1.05, 1.32, 0.76, 0.55, roofmat="dark", pillar="dark"), doors=(-0.72, 0.62), seams=[-0.7, 0.6],
              handles=[0.36], handle_mat="dark", shoulder=0.16, sill="dark", bumper=(0.27, 0.08, 0.16, "dark"),
              grille=("intake", 0.4, 1.5, 0.18), lamp=("slit", 0.7, 0.56, 0.2, 0.09), tlamp=(0.66, 0.82, 0.4, 0.05),
              extras=["wing", "vents", "scoop"], rim="five", pipes=[-0.12, 0.12]),
    # others
    "summit": V(deck=[(-2.29, 0.96), (-2.12, 1.04), (-1.1, 1.08), (2.29, 1.08)], floor=0.36, flare=0.055, R=0.43,
                w=W(0.92, 0.96, 0.955, 0.93), gh=GH(-1.02, -0.66, 2.1, 2.27, 1.73, 0.86, 0.77, posts=[0.06, 1.14]), tail="hatch",
                doors=(-0.86, 1.05), bumper=(0.48, 0.18, 0.17, "dark"), grille=("slats", 0.8, 0.82, 0.28), lamp=("rect", 0.7, 0.86, 0.26, 0.16),
                tlamp=(0.84, 0.92, 0.12, 0.3), extras=["rack", "cladding"], sill="dark", cladding=True),
    "nestor": V(deck=[(-2.29, 0.66), (-2.1, 0.8), (-1.5, 0.98), (-1.2, 1.02), (2.29, 1.02)], floor=0.3, crown=0.02,
                w=W(0.86, 0.95, 0.945, 0.92), gh=GH(-1.55, -0.72, 2.02, 2.27, 1.76, 0.86, 0.76, posts=[-0.82, 0.1, 1.2]), tail="hatch",
                doors=(-0.9, 1.1), seams=[-0.86, 0.1, 1.16], handles=[-0.05, 0.3], grille=("intake", 0.58, 0.8, 0.14),
                lamp=("rect", 0.64, 0.73, 0.34, 0.1), tlamp=(0.86, 1.0, 0.09, 0.34), handle_mat="paint", rim="steel"),
    "courier": V(deck=[(-2.29, 0.82), (-2.12, 0.98), (-1.6, 1.12), (-1.3, 1.14), (2.29, 1.14)], floor=0.34, crown=0.02,
                 w=W(0.9, 0.955, 0.955, 0.945), gh=GH(-1.62, -1.02, 2.24, 2.29, 1.79, 0.9, 0.84, posts=[-0.3], side_to=-0.3), tail="hatch",
                 doors=(-1.0, 0.1), seams=[-0.98, 0.08, 1.2], handles=[-0.14, 0.26], handle_mat="dark", bumper=(0.46, 0.18, 0.16, "dark"),
                 grille=("bars", 0.72, 0.7, 0.2), frame="steel", lamp=("rect", 0.68, 0.8, 0.26, 0.18), tlamp=(0.86, 0.94, 0.1, 0.34), rim="steel"),
}

for style, s in FLEET.items():
    root = empty(style)
    parts = {}
    body(s, parts)
    greenhouse(s, parts)
    bumper(s, parts, True)
    bumper(s, parts, False)
    front_end(s, parts)
    rear_end(s, parts)
    mirrors(s, parts)
    engine_bay(s, parts)
    extras(s, parts)
    for name, part in parts.items():
        emit(root, name, part)
    rim(root, s["rim"])
    print("VEHICLE", style, sum(len(f) - 2 for p in parts.values() for f, _ in p.faces), "tris", len(parts), "parts")

bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=False,
                          export_materials="EXPORT", export_texcoords=True)
print("WROTE", out)
