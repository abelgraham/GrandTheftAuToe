"""Hats, glasses, mohawk and under-hat hair, fitted to the two CC0 Quaternius heads.

Run (repeatable):
  flatpak run --filesystem=<project> org.blender.Blender -b --python <project>/tools/blender/build_headwear.py

Writes assets/characters/headwear/<male|female>.glb: static meshes in the body's bind space (the game hangs them on
the Head bone). Every hat is lofted from rays cast against the real skull, so nothing can sink into the head, and
each hair style has an "under_" twin pressed flat above the hat line so nothing can poke out through a hat.
Material names (main / dark / light / text / metal / lens / hair) are recoloured in game.
Blender space: +Z up, the character faces -Y.
"""
import bpy, bmesh, math, os
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
UBC = ROOT + "/assets/characters/ubc/"
OUT = ROOT + "/assets/characters/headwear/"
HAIRS = ["Hair_Long", "Hair_Buns", "Hair_SimpleParted", "Hair_Buzzed"]
SEG = 28


def interp(x, pts):
    if x <= pts[0][0]:
        return pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return pts[-1][1]


def mat(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


class Head:
    def __init__(self, sex):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=UBC + "Superhero_%s_FullBody.gltf" % sex)
        arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        body = max(meshes, key=lambda o: len(o.data.vertices))
        self.joint = arm.matrix_world @ arm.data.bones["Head"].head_local
        eyes = [o.matrix_world @ v.co for o in meshes if o is not body and "brow" not in o.name.lower()
                for v in o.data.vertices]
        eyes = [p for p in eyes if p.z > self.joint.z]
        self.eye_z = sum(p.z for p in eyes) / len(eyes) if eyes else self.joint.z + 0.07
        me = body.data
        pts = [body.matrix_world @ v.co for v in me.vertices]
        faces = [list(p.vertices) for p in me.polygons if min(pts[i].z for i in p.vertices) > self.joint.z - 0.02]
        self.bvh = BVHTree.FromPolygons(pts, faces)
        used = [pts[i] for f in faces for i in f]
        self.top = max(p.z for p in used)
        skull = [p for p in used if p.z > self.eye_z + 0.03]
        self.centre = Vector((0.0, (min(p.y for p in skull) + max(p.y for p in skull)) * 0.5, self.eye_z + 0.01))
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        print(sex, "eye_z %.3f top %.3f centre %.3f %.3f" % (self.eye_z, self.top, self.centre.y, self.centre.z))

    # ---- the skull as a function of direction
    def direction(self, az, el):
        """az 0 = face (-Y), growing toward +X; el = elevation."""
        return Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))

    def radius(self, d):
        hit = self.bvh.ray_cast(self.centre, d, 0.4)
        return hit[3] if hit[0] is not None else 0.1

    def band_z(self, y, lift=0.0):
        """the hat line: above the brows at the front, down toward the nape behind"""
        rel = y - self.centre.y
        return lift + interp(rel, [(-0.11, self.eye_z + 0.048), (-0.04, self.eye_z + 0.043),
                                   (0.03, self.eye_z + 0.022), (0.1, self.eye_z + 0.002)])

    def band_el(self, az, lift=0.0):
        lo, hi = -0.6, 1.2
        for _ in range(18):
            mid = (lo + hi) * 0.5
            d = self.direction(az, mid)
            p = self.centre + d * self.radius(d)
            if p.z < self.band_z(p.y, lift):
                lo = mid
            else:
                hi = mid
        return lo

    def surface(self, az, t, gap, lift=0.0, puff=0.0, front=0.0):
        """t 0 = hat line, 1 = crown of the head; gap = clearance, puff = extra height, front = tall front panel"""
        e0 = self.band_el(az, lift)
        el = e0 + (math.pi / 2 - e0) * t
        d = self.direction(az, el)
        # widest neighbour, so a flat facet between two samples cannot dip into the skull
        r = max(self.radius(self.direction(az + a, el + e)) for a in (-0.09, 0, 0.09) for e in (-0.06, 0, 0.06))
        p = self.centre + d * (r + gap)
        p.z += puff * t * t
        f = max(0.0, math.cos(az)) ** 2 * math.sin(min(1.0, t / 0.8) * math.pi)
        p += Vector((0.0, -front * 0.75, front * 0.6)) * f
        return p


class Geo:
    def __init__(self):
        self.verts, self.faces, self.mats, self.names = [], [], [], []

    def v(self, p):
        self.verts.append(Vector(p))
        return len(self.verts) - 1

    def f(self, ids, m):
        if m not in self.names:
            self.names.append(m)
        self.faces.append(ids)
        self.mats.append(self.names.index(m))

    def grid(self, rows, m, closed=True):
        ids = [[self.v(p) for p in r] for r in rows]
        for a, b in zip(ids, ids[1:]):
            n = len(a)
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                self.f([a[i], a[j], b[j], b[i]], m if isinstance(m, str) else m(i))
        return ids

    def fan(self, ring, p, m):
        c = self.v(p)
        for i in range(len(ring)):
            self.f([ring[i], ring[(i + 1) % len(ring)], c], m)

    def box(self, c, sx, sy, sz, m):
        c = Vector(c)
        k = [self.v(c + Vector((x * sx, y * sy, z * sz)) * 0.5) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.f([k[i] for i in q], m)

    def ball(self, c, r, m, seg=8):
        rows = []
        for j in range(1, 4):
            el = -math.pi / 2 + math.pi * j / 4
            rows.append([Vector(c) + Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el))) * r
                         for a in [math.tau * i / seg for i in range(seg)]])
        ids = self.grid(rows, m)
        self.fan(ids[0], Vector(c) - Vector((0, 0, r)), m)
        self.fan(ids[-1], Vector(c) + Vector((0, 0, r)), m)

    def tube(self, path, r, m, seg=5, closed=False):
        rows = []
        n = len(path)
        for i, p in enumerate(path):
            a = path[(i - 1) % n if closed else max(i - 1, 0)]
            b = path[(i + 1) % n if closed else min(i + 1, n - 1)]
            d = (Vector(b) - Vector(a)).normalized()
            u = d.orthogonal().normalized()
            if rows:
                prev = rows[-1][0] - Vector(path[i - 1])
                u = (prev - d * prev.dot(d)).normalized()
            w = d.cross(u)
            rows.append([Vector(p) + (u * math.cos(math.tau * k / seg) + w * math.sin(math.tau * k / seg)) * r
                         for k in range(seg)])
        if closed:
            rows.append(rows[0])
        self.grid(rows, m)

    def make(self, name, smooth=True):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        for n in self.names:
            me.materials.append(mat(n))
        for p, i in zip(me.polygons, self.mats):
            p.material_index = i
            p.use_smooth = smooth
        me.update()
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(o)
        return o


def azimuths(n=SEG):
    return [math.tau * i / n for i in range(n)]


def crown(h, g, m, gap=0.008, lift=0.0, puff=0.0, front=0.0, ts=(0.0, 0.16, 0.34, 0.54, 0.74, 0.9)):
    """skull cap from the hat line to the top; returns the band ring"""
    rows = [[h.surface(a, t, gap, lift, puff, front) for a in azimuths()] for t in ts]
    # tuck the edge in under itself so no gap shows between hat and head
    lip = [h.surface(a, 0.0, 0.0015, lift) for a in azimuths()]
    ids = g.grid([lip] + rows, m)
    g.fan(ids[-1], h.surface(0.0, 1.0, gap, lift, puff), m if isinstance(m, str) else m(0))
    return rows[0]


def band(h, g, m, t0, t1, gap, lift=0.0, puff=0.0):
    """a raised ribbon / folded cuff around the hat"""
    rows = [[h.surface(a, t, k, lift, puff) for a in azimuths()] for t, k in
            ((t0, gap - 0.006), (t0, gap), (t1, gap), (t1, gap - 0.006))]
    g.grid(rows, m)


def button(h, g, m, gap, puff=0.0, r=0.009):
    g.ball(h.surface(0.0, 1.0, gap, 0.0, puff), r, m)


def bill(h, g, m, length, droop, spread=1.05, lift=0.0, gap=0.008):
    n = 12
    top, under = [], []
    for k in (0.0, 0.5, 1.0):
        row = []
        for i in range(n + 1):
            u = i / n * 2 - 1
            az = u * spread
            p = h.surface(az, 0.0, gap, lift)
            reach = length * max(0.0, 1.0 - u * u) ** 0.5 * k
            p += Vector((math.sin(az) * reach * 0.25, -reach, -droop * k - 0.014 * u * u * k + 0.004))
            row.append(p)
        top.append(row)
        under.append([p - Vector((0, 0, 0.007)) for p in row])
    g.grid(top, m, False)
    g.grid(list(reversed(under)), m, False)
    g.grid([top[-1], under[-1]], m, False)


def brim(h, g, m, width, droop, lift=0.0, gap=0.008):
    inner = [h.surface(a, 0.0, gap - 0.004, lift) for a in azimuths()]

    def out(k, dz):
        return [p + Vector((math.sin(a), -math.cos(a), 0)) * width * k + Vector((0, 0, -droop * k + dz))
                for p, a in zip(inner, azimuths())]
    g.grid([out(0, 0.008), out(1, 0.004), out(1, -0.004), out(0, -0.001)], m)


def lettering(h, g, lines, gap, front, size=0.0205):
    """vector text laid onto the crown that is already in `g`: every vertex is ray-cast onto the cloth"""
    cloth = BVHTree.FromPolygons(g.verts, g.faces)
    band = h.eye_z + 0.048
    for text, up, sz, width in lines:
        cu = bpy.data.curves.new("t", "FONT")
        cu.body = text
        cu.size = size * sz
        cu.align_x, cu.align_y = "CENTER", "CENTER"
        cu.offset = cu.size * 0.028   # heavier strokes read further away
        o = bpy.data.objects.new("t", cu)
        bpy.context.collection.objects.link(o)
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(o)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        for _ in range(3):
            bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 0.006], cuts=1)
            bmesh.ops.triangulate(bm, faces=bm.faces)
        xs = [v.co.x for v in bm.verts]
        squeeze = min(1.0, width / (max(xs) - min(xs)))
        z = band + up
        front_hit = cloth.ray_cast(Vector((0.0, -0.5, z)), Vector((0, 1, 0)), 0.6)[0]
        r = h.centre.y - front_hit.y if front_hit is not None else 0.09
        ids = {}
        for v in bm.verts:
            az = v.co.x * squeeze / r
            out = Vector((math.sin(az), -math.cos(az), 0.0))
            start = Vector((0.0, h.centre.y, z + v.co.y)) + out * 0.3
            hit, normal, _i, _d = cloth.ray_cast(start, -out, 0.4)
            if hit is None:
                hit, normal, _i, _d = cloth.find_nearest(start - out * 0.2)
            if normal.dot(out) < 0:
                normal = -normal
            ids[v] = g.v(hit + normal * 0.0018)
        for f in bm.faces:
            g.f([ids[v] for v in f.verts], "text")
        bm.free()


# ---------------------------------------------------------------- hats
def ballcap(h, name, front=0.01, panel="main", words=None, gap=0.008):
    g = Geo()
    m = (lambda i: panel if (i < 4 or i >= SEG - 4) else "main")
    crown(h, g, m, gap, front=front)
    if words:
        lettering(h, g, words, gap, front)   # first: the rays must only find the crown
    bill(h, g, "dark", 0.072, 0.004, gap=gap)
    button(h, g, "dark", gap)
    g.make(name)


def hats(h):
    ballcap(h, "cap")
    ballcap(h, "trucker", front=0.022, panel="light")
    ballcap(h, "jcap", front=0.042, words=[("STEEL TOE", 0.057, 1.0, 0.11), ("MORNING SHOW", 0.035, 0.86, 0.138)])
    ballcap(h, "stoneys", front=0.025, words=[("STONEY'S", 0.03, 1.25, 0.12)])

    for name, puff, pom in (("beanie", 0.018, 0.0), ("toque", 0.085, 0.034)):
        g = Geo()
        crown(h, g, "main", 0.01, lift=-0.008, puff=puff)
        band(h, g, "dark", 0.0, 0.2, 0.017, lift=-0.008, puff=puff)
        if pom:
            band(h, g, "light", 0.36, 0.48, 0.013, lift=-0.008, puff=puff)
            g.ball(h.surface(0, 1.0, 0.01, -0.008, puff) + Vector((0, 0, pom * 0.7)), pom, "light")
        else:
            button(h, g, "dark", 0.01, puff)
        g.make(name)

    g = Geo()   # trapper hat: fur band, flaps outside the ears
    crown(h, g, "main", 0.011, puff=0.02)
    band(h, g, "light", 0.0, 0.17, 0.019, puff=0.02)
    for s in (1, -1):
        rows = []
        for k, z in enumerate((h.band_z(h.centre.y) + 0.012, h.eye_z + 0.005, h.eye_z - 0.035, h.eye_z - 0.075)):
            row = []
            for y in (-0.028, 0.008, 0.044):
                widest = 0.0
                for dz in (-0.025, -0.01, 0.0, 0.01, 0.025):
                    for dy in (-0.015, 0.0, 0.015):
                        hit = h.bvh.ray_cast(Vector((s * 0.3, h.centre.y + y + dy, z + dz)), Vector((-s, 0, 0)), 0.3)
                        if hit[0] is not None:
                            widest = max(widest, abs(hit[0].x))
                row.append(Vector((s * (max(widest, 0.055) + 0.012), h.centre.y + y * (1.0 - 0.12 * k), z)))
            rows.append(row)
        g.grid(rows, "main", False)
        g.grid([[p - Vector((s * 0.006, 0, 0)) for p in r] for r in reversed(rows)], "light", False)
        g.tube(rows[-1], 0.007, "light")
    bill(h, g, "dark", 0.03, 0.004, 0.8, gap=0.016)
    g.make("earflap")

    for name, puff, width, droop, ribbon in (("fedora", 0.045, 0.05, 0.004, True), ("bucket", 0.022, 0.042, 0.022, False)):
        g = Geo()
        crown(h, g, "main", 0.012, puff=puff)
        flat = h.top + (0.036 if ribbon else 0.022)   # blocked flat on top, not pointed
        for v in g.verts:
            if v.z > flat:
                v.z = flat + (v.z - flat) * 0.12 - (0.012 * max(0.0, 1.0 - abs(v.x) / 0.035) if ribbon else 0.0)
        brim(h, g, "main" if ribbon else "dark", width, droop, gap=0.012)
        if ribbon:
            band(h, g, "dark", 0.03, 0.2, 0.016, puff=puff)
        g.make(name)

    g = Geo()   # peaked cap
    lo = crown(h, g, "main", 0.008, puff=0.012)
    band(h, g, "dark", 0.02, 0.2, 0.012)
    plate = [h.surface(a, 0.34, 0.01) for a in azimuths()]
    zc = h.top + 0.022
    rim = [Vector((p.x * 1.32, h.centre.y + (p.y - h.centre.y) * 1.3, zc - 0.012 + 0.014 * max(0.0, math.cos(a))))
           for p, a in zip([h.surface(a, 0.2, 0.01) for a in azimuths()], azimuths())]
    top = [p * 1.0 + Vector((0, 0, 0.022)) for p in rim]
    ids = g.grid([plate, rim, top], "main")
    g.fan(ids[-1], Vector((0, h.centre.y, zc + 0.022)), "main")
    bill(h, g, "dark", 0.048, 0.02, 0.9, gap=0.012)
    badge = h.surface(0.0, 0.3, 0.02)
    g.box(badge, 0.028, 0.006, 0.032, "metal")
    g.make("police", False)

    g = Geo()   # chef's toque
    crown(h, g, "main", 0.008)
    base = [h.surface(a, 0.22, 0.011) for a in azimuths()]
    rows = [base]
    for dz, k in ((0.075, 1.02), (0.1, 1.28), (0.14, 1.32), (0.17, 1.1)):
        rows.append([Vector((math.sin(a) * 0.082 * k * (1 + 0.04 * math.cos(a * 7)),
                             h.centre.y - math.cos(a) * 0.092 * k * (1 + 0.04 * math.cos(a * 7)),
                             h.eye_z + 0.075 + dz)) for a in azimuths()])
    ids = g.grid(rows, "main")
    g.fan(ids[-1], Vector((0, h.centre.y, h.eye_z + 0.265)), "main")
    band(h, g, "light", 0.0, 0.25, 0.016)
    g.make("chef")

    g = Geo()   # Aaron's bandana: tied low, knot and tails behind
    crown(h, g, "bandana", 0.0075, ts=(0.0, 0.16, 0.34, 0.54, 0.74, 0.9))
    g.tube([h.surface(a, 0.02, 0.008) for a in azimuths()], 0.0055, "bandana", 5, True)
    knot = h.surface(math.pi, 0.02, 0.014)
    g.ball(knot, 0.015, "bandana")
    for dx, dz in ((0.035, -0.095), (-0.01, -0.082)):
        a1 = knot + Vector((dx, 0.024, dz))
        g.grid([[knot + Vector((-0.012, 0.006, 0)), knot + Vector((0.012, 0.006, 0))],
                [a1 + Vector((-0.022, 0, 0.006)), a1 + Vector((0.018, 0, -0.008))]], "bandana", False)
    o = g.make("bandana")
    uv = o.data.uv_layers.new()
    for loop in o.data.loops:
        p = o.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (math.atan2(p.x, -(p.y - h.centre.y)) * 0.09, p.z + (p.y - h.centre.y) * 0.3)


def glasses(h):
    eye = h.eye_z
    fronts = []
    for x in (0.018, 0.032, 0.046):
        for dz in (-0.014, 0.0, 0.014):
            hit = h.bvh.ray_cast(Vector((x, -0.4, eye + dz)), Vector((0, 1, 0)), 0.5)
            if hit[0] is not None:
                fronts.append(hit[0].y)
    brow = h.bvh.ray_cast(Vector((0.0, -0.4, eye + 0.008)), Vector((0, 1, 0)), 0.5)
    gy = min(min(fronts), brow[0].y if brow[0] is not None else 0.0) - 0.006
    side = h.bvh.ray_cast(Vector((0.3, h.centre.y + 0.008, eye + 0.006)), Vector((-1, 0, 0)), 0.4)
    ear_x = (side[0].x if side[0] is not None else 0.08) + 0.004
    for name, hw, hh, round_, filled in (("glasses_round", 0.022, 0.022, True, False), ("glasses_square", 0.026, 0.015, False, False),
                                         ("glasses_sun", 0.027, 0.018, False, True)):
        g = Geo()
        for s in (1, -1):
            cx = s * 0.034
            if round_:
                pts = [Vector((cx + math.cos(a) * hw, gy, eye + math.sin(a) * hh)) for a in azimuths(12)]
            else:
                pts = [Vector((cx + dx, gy, eye + dz)) for dx, dz in
                       ((-hw, -hh * 0.8), (-hw * 0.7, -hh), (hw * 0.7, -hh), (hw, -hh * 0.8), (hw, hh * 0.8),
                        (hw * 0.7, hh), (-hw * 0.7, hh), (-hw, hh * 0.8))]
            g.tube(pts, 0.0024, "dark", 4, True)
            if filled:
                g.fan([g.v(p) for p in pts], Vector((cx, gy - 0.001, eye)), "lens")
            hinge = Vector((cx + s * hw, gy, eye + 0.008))
            temple = Vector((s * ear_x, gy + 0.04, eye + 0.01))
            ear = Vector((s * ear_x, h.centre.y + 0.012, eye + 0.008))
            g.tube([hinge, temple, ear, ear + Vector((-s * 0.008, 0.022, -0.024))], 0.0022, "dark", 4)
        g.tube([Vector((-0.012, gy, eye + 0.006)), Vector((0, gy - 0.004, eye + 0.011)), Vector((0.012, gy, eye + 0.006))], 0.0022, "dark", 4)
        g.make(name, False)


def mohawk(h):
    g = Geo()
    n = 12
    rows = [[], [], []]
    for i in range(n + 1):
        el = math.radians(38 + 118 * i / n)     # forehead, over the top, to the back
        az = 0.0 if el <= math.pi / 2 else math.pi
        e = el if el <= math.pi / 2 else math.pi - el
        d = h.direction(az, e)
        base = h.centre + d * h.radius(d)
        tall = 0.012 + 0.045 * math.sin(math.pi * i / n) * (1.0 if i % 2 == 0 else 0.7)
        rows[0].append(base + Vector((-0.016, 0, 0)) - d * 0.004)
        rows[1].append(base + d * tall)
        rows[2].append(base + Vector((0.016, 0, 0)) - d * 0.004)
    g.grid(rows, "hair", False)
    g.make("mohawk", False)


# ---------------------------------------------------------------- hair under a hat
def under_hair(h, name, obj):
    """press everything above the hat line into the skull and keep what is just below it close to the head"""
    me = obj.data
    for v in me.vertices:
        d = v.co - h.centre
        r = d.length
        if r < 1e-5:
            continue
        d /= r
        skull = h.radius(d)
        over = v.co.z - h.band_z(v.co.y, -0.006)
        if over > 0.0:
            v.co = h.centre + d * min(r, skull - 0.004)
        elif over > -0.045 and r > skull + 0.006:
            k = (over + 0.045) / 0.045
            v.co = h.centre + d * (r + (skull + 0.006 - r) * min(1.0, k * 1.6))
    obj.name = "under_" + name
    me.name = obj.name
    me.materials.clear()
    me.materials.append(mat("hair"))


def add_hair(h, name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=UBC + name + ".gltf")
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    shift = h.joint - arm.matrix_world @ arm.data.bones["Head"].head_local
    keep = [o for o in new if o.type == "MESH" and "Icosphere" not in o.name]
    for o in keep:
        m = o.matrix_world.copy()
        o.parent = None
        o.matrix_world.identity()
        o.modifiers.clear()
        o.data.transform(m)
        for v in o.data.vertices:
            v.co += shift
        under_hair(h, name, o)
    for o in new:
        if o not in keep:
            bpy.data.objects.remove(o)


def build(sex):
    h = Head(sex)
    hats(h)
    glasses(h)
    mohawk(h)
    for name in HAIRS:
        add_hair(h, name)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT + sex.lower() + ".glb", export_format="GLB", export_skins=False,
                              export_animations=False, export_yup=True, export_image_format="NONE")


for sex in ("Male", "Female"):
    build(sex)
