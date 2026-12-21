"""Builds the clothed character meshes from the CC0 Quaternius bodies.

Run (repeatable, from anywhere):
  flatpak run --filesystem=<project> org.blender.Blender -b --python <project>/tools/blender/build_clothes.py

Writes assets/characters/clothed/<sex>_<build>.glb (skinned garments on the unchanged 65-bone skeleton, names
matching the body's) and tools/blender/clothes.blend (the male_heavy scene, for hand editing).
Garments start as copies of the body surface (so they inherit its skin weights), are bisected at clean hem
lines, then re-shaped radially into loose tubes. Blender space: +Z up, the character faces -Y.
"""
import bpy, bmesh, math, os
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = ROOT + "/assets/characters/ubc/Superhero_%s_FullBody.gltf"
OUT = ROOT + "/assets/characters/clothed/"
SECTORS = 36


def clamp(v, a=0.0, b=1.0):
    return max(a, min(b, v))


def smooth01(a, b, v):
    t = clamp((v - a) / (b - a))
    return t * t * (3 - 2 * t)


def interp(x, pts):
    if x <= pts[0][0]:
        return pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return pts[-1][1]


def mat(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


class Body:
    def __init__(self, sex, heavy):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=SRC % sex)
        self.arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        self.obj = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
        for o in list(bpy.data.objects):
            if o not in (self.arm, self.obj):
                bpy.data.objects.remove(o)
        self.female = sex == "Female"
        self.heavy = heavy
        self.groups = [g.name for g in self.obj.vertex_groups]
        self.joint = {b.name: self.arm.matrix_world @ b.head_local for b in self.arm.data.bones}
        self.neck = self.joint["neck_01"].z
        self.head = self.joint["Head"].z
        self.shoulder = abs(self.joint["upperarm_l"].x)
        self.wrist = abs(self.joint["hand_l"].x)
        self.arm_y = self.joint["lowerarm_l"].y
        self.arm_z = self.joint["lowerarm_l"].z
        self.hip = self.joint["thigh_l"].z
        self.foot_x = abs(self.joint["foot_l"].x)
        self.shape_body()
        self.index_body()

    def weights(self, v, layer):
        return {self.groups[i]: w for i, w in v[layer].items() if w > 0.0}

    # --- ordinary proportions instead of superhero muscles
    def shape_body(self):
        bm = bmesh.new()
        bm.from_mesh(self.obj.data)
        lay = bm.verts.layers.deform.verify()
        limbs = {"upperarm": ("lowerarm", 0.14), "lowerarm": ("hand", 0.0), "thigh": ("calf", -0.08), "calf": ("foot", -0.18)}
        for v in bm.verts:
            p = v.co.copy()
            move = Vector()
            for nm, w in self.weights(v, lay).items():
                stem = nm.split("_")[0]
                if stem in limbs:
                    a = self.joint[nm]
                    b = self.joint[limbs[stem][0] + nm[-2:]]
                    ab = b - a
                    q = a + ab * clamp((p - a).dot(ab) / ab.length_squared)
                    move += (q - p) * w * limbs[stem][1]
            p += move
            # less V-shaped torso: narrower lats, a bit more waist
            if abs(p.x) < self.shoulder + 0.02 and self.hip < p.z < self.neck - 0.08:
                chest = math.exp(-((p.z - (self.neck - 0.24)) / 0.12) ** 2)
                waist = math.exp(-((p.z - (self.hip + 0.13)) / 0.1) ** 2)
                p.x *= 1.0 - 0.07 * chest + 0.03 * waist
            if self.heavy:
                if self.hip - 0.1 < p.z < self.neck - 0.1 and abs(p.x) < 0.24:
                    belly = math.exp(-((p.z - (self.hip + 0.14)) / 0.16) ** 2)
                    p.x *= 1.0 + 0.13 * belly + 0.04
                    p.y -= 0.065 * belly * clamp(-p.y / 0.08 + 0.3)
                    p.y *= 1.04
                elif self.neck - 0.03 < p.z < self.head + 0.01 and abs(p.x) < 0.1:
                    c = Vector((0, 0.03, p.z))
                    p = c + (p - c) * 1.09
                elif p.z >= self.head + 0.01:   # rounder, fuller face and a soft jaw
                    cheek = math.exp(-((p.z - (self.head + 0.07)) / 0.06) ** 2)
                    jaw = math.exp(-((p.z - (self.head + 0.035)) / 0.035) ** 2)
                    p.x *= 1.0 + 0.13 * cheek + 0.12 * jaw
                    if p.y < -0.04:
                        p.z += 0.006 * jaw
                elif abs(p.x) >= 0.2 and p.z > self.hip + 0.3:  # thicker arms
                    k = 1.0 + 0.1 * clamp((self.wrist - abs(p.x)) / 0.2)
                    p.y = self.arm_y + (p.y - self.arm_y) * k
                    p.z = self.arm_z + (p.z - self.arm_z) * k
                elif p.z <= self.hip - 0.1 and p.z > 0.2:
                    s = math.copysign(self.foot_x, p.x)
                    p.x = s + (p.x - s) * 1.06
                    p.y = 0.04 + (p.y - 0.04) * 1.06
            v.co = p
        bm.to_mesh(self.obj.data)
        bm.free()
        self.obj.data.update()

    def index_body(self):
        me = self.obj.data
        self.points = []
        for v in me.vertices:
            w = {self.groups[g.group]: g.weight for g in v.groups}
            arm = sum(x for n, x in w.items() if n.split("_")[0] in ("upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky"))
            self.points.append((v.co.copy(), arm, w))
        self.hulls = {}

    # --- torso cross sections
    def hull_radius(self, z, ang):
        """Distance from the body axis to the convex outline of the torso/hips slice at height z."""
        key = round(z * 100)
        if key not in self.hulls:
            zz = key / 100.0
            pts = [(p.x, p.y - 0.02) for p, arm, _ in self.points if abs(p.z - zz) < 0.025 and arm < 0.35 and abs(p.x) < self.shoulder + 0.03]
            rad = []
            for s in range(SECTORS):
                a = math.tau * s / SECTORS
                d = (math.cos(a), math.sin(a))
                rad.append(max((x * d[0] + y * d[1] for x, y in pts), default=0.1))
            # support distances -> ray/outline distances (the intersection of the tangent half planes)
            out = []
            for s in range(SECTORS):
                best = 9.0
                for k in range(-7, 8):
                    best = min(best, rad[(s + k) % SECTORS] / math.cos(math.tau * k / SECTORS))
                out.append(best)
            self.hulls[key] = out
        f = (ang % math.tau) / math.tau * SECTORS
        i = int(f)
        h = self.hulls[key]
        return h[i % SECTORS] * (1 - (f - i)) + h[(i + 1) % SECTORS] * (f - i)

    # --- garment helpers
    def copy_body(self, name):
        bm = bmesh.new()
        bm.from_mesh(self.obj.data)
        return bm

    def cut(self, bm, co, normal, where=None):
        geom = [f for f in bm.faces if where is None or where(f.calc_center_median())]
        es = {e for f in geom for e in f.edges}
        vs = {v for f in geom for v in f.verts}
        bmesh.ops.bisect_plane(bm, geom=list(vs) + list(es) + geom, plane_co=co, plane_no=normal, dist=0.0001)

    def keep(self, bm, pred):
        bm.faces.ensure_lookup_table()
        dead = [f for f in bm.faces if not pred(f.calc_center_median(), f)]
        bmesh.ops.delete(bm, geom=dead, context="FACES")

    def finish(self, name, bm, material, ratio=1.0, smooth=True):
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        for g in self.groups:
            o.vertex_groups.new(name=g)
        me.materials.clear()
        me.materials.append(mat(material))
        for p in me.polygons:
            p.material_index = 0
            p.use_smooth = smooth
        if ratio < 1.0:
            m = o.modifiers.new("d", "DECIMATE")
            m.ratio = ratio
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier="d")
        o.parent = self.arm
        o.modifiers.new("Armature", "ARMATURE").object = self.arm
        return o


def relax(bm, passes, amount=0.5):
    bm.normal_update()
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(passes):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=amount, use_axis_x=True, use_axis_y=True, use_axis_z=True)


def arm_weight(b, v, lay):
    return sum(w for n, w in b.weights(v, lay).items() if n.split("_")[0] in ("upperarm", "lowerarm", "hand"))


# ------------------------------------------------------------------ tops
def top(b, name, hem, sleeve, ease, sh_r, end_r, drape=0.93, quilt=0.0, neck_front=0.055):
    """sleeve: x where the sleeve ends; sh_r/end_r: sleeve radius at the shoulder and at the end."""
    bm = b.copy_body(name)
    lay = bm.verts.layers.deform.verify()
    zn = b.neck + 0.035
    hem_z = b.hip + hem
    b.cut(bm, (0, 0, hem_z), (0, 0, 1))
    for s in (1, -1):
        b.cut(bm, (s * sleeve, 0, 0), (1, 0, 0), lambda c: c.z > b.hip + 0.25)
    # neckline: a tilted plane, lower at the front
    tilt = Vector((0, -neck_front / 0.11, 1)).normalized()
    b.cut(bm, (0, 0.02, zn - neck_front * 0.35), tilt, lambda c: c.z > b.neck - 0.14 and abs(c.x) < 0.1)

    def inside(c, f):
        w = sum(arm_weight(b, v, lay) for v in f.verts) / len(f.verts)
        if abs(c.x) > b.shoulder + 0.04 and c.z > b.hip + 0.25:
            return abs(c.x) < sleeve
        if c.z < hem_z and w < 0.5:
            return False
        if c.z < b.hip - 0.2:
            return False
        if abs(c.x) < 0.09 and (c - Vector((0, 0.02, zn - neck_front * 0.35))).dot(tilt) > 0 and c.z > b.neck - 0.14:
            return False
        if c.z > b.neck + 0.07:
            return False
        return True
    b.keep(bm, inside)
    bm.normal_update()
    chest_z = b.neck - 0.22
    newco = {}
    for v in bm.verts:
        p = v.co
        n = v.normal
        aw = arm_weight(b, v, lay)
        base = p + n * (ease + 0.008 * smooth01(b.neck - 0.12, b.neck - 0.02, p.z))
        # torso: loose tube hanging from the chest
        tor = base
        ang = math.atan2(p.y - 0.02, p.x)
        rad = math.hypot(p.x, p.y - 0.02)
        if p.z < b.neck - 0.1:
            z = max(p.z, hem_z + 0.02)
            want = b.hull_radius(z, ang)
            if z < chest_z:
                want = max(want, b.hull_radius(chest_z, ang) * drape)
                want = max(want, b.hull_radius(max(hem_z + 0.03, z - 0.06), ang))
            want += ease + 0.031 * smooth01(b.hip + 0.11, b.hip + 0.03, z)
            if quilt:
                want += quilt * abs(math.sin((p.z - hem_z) * math.pi / 0.085))
            k = smooth01(b.neck - 0.1, b.neck - 0.2, p.z)
            t = Vector((math.cos(ang) * want, 0.02 + math.sin(ang) * want, p.z))
            tor = base.lerp(t, k)
        # arm: straight sleeve tube round the arm axis
        ax = abs(p.x)
        axis = Vector((p.x, b.arm_y, b.arm_z))
        r = p - axis
        radius = interp(ax, [(b.shoulder, sh_r), (b.shoulder + 0.2, (sh_r + end_r * 2) / 3), (sleeve, end_r)])
        if quilt:
            radius += quilt * abs(math.sin(ax * math.pi / 0.08))
        if ax > sleeve - 0.07 and sleeve > b.wrist - 0.1:   # cloth bunches above the cuff
            radius += 0.008 * math.sin((ax - sleeve) * math.pi / 0.035) ** 2
        slv = axis + r.normalized() * max(r.length + 0.006, radius)
        k = smooth01(b.shoulder - 0.01, b.shoulder + 0.09, ax)
        slv = base.lerp(slv, k)
        aw = smooth01(0.15, 0.85, aw)
        if ax > b.shoulder + 0.09:
            aw = 1.0
        out = tor.lerp(slv, aw)
        # fabric wrinkles
        if quilt == 0.0:
            out += n * noise.noise(out * 22.0) * 0.004
        newco[v] = out
    for v, co in newco.items():
        v.co = co
    relax(bm, 3 if not quilt else 1)
    for v in bm.verts:   # keep hem and cuffs straight after smoothing
        if v.is_boundary:
            if abs(v.co.z - hem_z) < 0.03 and abs(v.co.x) < b.shoulder + 0.05:
                v.co.z = hem_z
    o = b.finish(name, bm, "cloth_top", 0.5)
    neckline(b, o, neck_front)
    return o


def neckline(b, o, neck_front):
    """Iron out the rim of the neck hole (decimation leaves it ragged)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    rim = [v for v in bm.verts if v.is_boundary and v.co.z > b.neck - 0.13 and abs(v.co.x) < 0.14]
    for _ in range(6):
        new = {}
        for v in rim:
            near = [e.other_vert(v).co for e in v.link_edges if e.is_boundary]
            if len(near) == 2:
                new[v] = v.co.lerp((near[0] + near[1]) / 2, 0.6)
        for v, co in new.items():
            v.co = co
    bm.to_mesh(o.data)
    bm.free()


# ------------------------------------------------------------------ trousers
def trousers(b, name, thigh, knee, cuff, hem_z, ease=0.01):
    bm = b.copy_body(name)
    lay = bm.verts.layers.deform.verify()
    waist = b.hip + 0.075
    b.cut(bm, (0, 0, waist), (0, 0, 1))
    b.cut(bm, (0, 0, hem_z), (0, 0, 1))
    b.keep(bm, lambda c, f: hem_z < c.z < waist and abs(c.x) < 0.3)
    bm.normal_update()
    newco = {}
    for v in bm.verts:
        p = v.co
        base = p + v.normal * ease
        side = 1 if p.x >= 0 else -1
        t = clamp((b.hip - p.z) / (b.hip - b.joint["calf_l"].z))
        axis = Vector((side * interp(p.z, [(0.1, b.foot_x), (b.hip, b.foot_x + 0.0)]), interp(p.z, [(0.1, 0.045), (0.55, 0.035), (b.hip, 0.035)]), p.z))
        r = p - axis
        radius = interp(p.z, [(hem_z, cuff + 0.014), (hem_z + 0.05, cuff + 0.019), (hem_z + 0.1, cuff + 0.004), (0.53, knee), (b.hip - 0.2, thigh)])
        radius += 0.016 * smooth01(0.24, 0.12, p.z) * clamp(r.normalized().y)
        leg = axis + r.normalized() * max(r.length + 0.008, radius)
        k = smooth01(b.hip - 0.04, b.hip - 0.2, p.z)
        out = base.lerp(leg, k)
        if out.x * side < 0.004 and p.z < b.hip - 0.09:
            out.x = side * 0.004
        out += v.normal * noise.noise(out * 25.0) * 0.004
        newco[v] = out
    for v, co in newco.items():
        v.co = co
    relax(bm, 2)
    return b.finish(name, bm, "cloth_bottom", 0.45)


# ------------------------------------------------------------------ loose extra pieces
class Builder:
    """Hand-made geometry; weights come from a rule or from the nearest body vertex."""

    def __init__(self, b):
        self.b = b
        self.kd = KDTree(len(b.points))
        for i, (p, _, _) in enumerate(b.points):
            self.kd.insert(p, i)
        self.kd.balance()
        self.begin()

    def begin(self):
        self.verts, self.faces, self.fmat, self.w = [], [], [], []
        self.fixed = {}

    def near(self, p):
        acc = {}
        for _, i, d in self.kd.find_n(p, 4):
            k = 1.0 / (d + 0.01)
            for n, w in self.b.points[i][2].items():
                acc[n] = acc.get(n, 0) + w * k
        total = sum(acc.values())
        return {n: w / total for n, w in acc.items() if w / total > 0.02}

    def v(self, p, w=None):
        self.verts.append(Vector(p))
        self.w.append(w if isinstance(w, dict) else {w: 1.0} if w else self.near(Vector(p)))
        return len(self.verts) - 1

    def f(self, ids, m):
        self.faces.append(ids)
        self.fmat.append(m)

    def grid(self, rows, m, w=None, closed=False):
        ids = [[self.v(p, w(p) if callable(w) else w) for p in row] for row in rows]
        n = len(rows[0])
        for r in range(len(rows) - 1):
            for k in range(n if closed else n - 1):
                self.f([ids[r][k], ids[r][(k + 1) % n], ids[r + 1][(k + 1) % n], ids[r + 1][k]], m)
        return ids

    def cap(self, ring, m):
        self.f(list(ring), m)

    def box(self, c, sx, sy, sz, m, w=None):
        c = Vector(c)
        ids = [self.v(c + Vector((x * sx / 2, y * sy / 2, z * sz / 2)), w) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.f([ids[i] for i in q], m)

    def tube(self, path, radius, m, seg=5, w=None, closed=False):
        rows = []
        for i, p in enumerate(path):
            p = Vector(p)
            a = Vector(path[(i - 1) % len(path) if closed else max(0, i - 1)])
            c = Vector(path[(i + 1) % len(path) if closed else min(len(path) - 1, i + 1)])
            t = (c - a).normalized()
            u = t.orthogonal().normalized() if not rows else (prev_u - t * prev_u.dot(t)).normalized()
            prev_u = u
            s = t.cross(u)
            rows.append([p + (u * math.cos(math.tau * k / seg) + s * math.sin(math.tau * k / seg)) * radius for k in range(seg)])
        if closed:
            rows.append(rows[0])
        self.grid(rows, m, w, True)

    def make(self, name, smooth=True):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        names = []
        for m in self.fmat:
            if m not in names:
                names.append(m)
        for m in names:
            me.materials.append(mat(m))
        for i, p in enumerate(me.polygons):
            p.material_index = names.index(self.fmat[i])
            p.use_smooth = smooth
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        for g in self.b.groups:
            o.vertex_groups.new(name=g)
        for i, w in enumerate(self.w):
            for n, x in w.items():
                o.vertex_groups[n].add([i], x, "REPLACE")
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        bmesh.ops.recalc_face_normals(bm, faces=[f for i, f in enumerate(bm.faces) if i not in self.fixed])
        bm.to_mesh(me)
        bm.free()
        o.parent = self.b.arm
        o.modifiers.new("Armature", "ARMATURE").object = self.b.arm
        self.begin()
        return o


class Surface:
    """Ray access to a finished garment, to lay patches onto it."""

    def __init__(self, *objs):
        verts, faces = [], []
        for o in objs:
            off = len(verts)
            verts += [v.co.copy() for v in o.data.vertices]
            faces += [[off + i for i in p.vertices] for p in o.data.polygons]
        self.t = BVHTree.FromPolygons(verts, faces)

    def front(self, x, z, off, back=False):
        d = -1.0 if back else 1.0
        for dz in (0.0, -0.012, 0.012, -0.03, 0.03, -0.06):
            hit = self.t.ray_cast(Vector((x, -d, z + dz)), Vector((0, d, 0)))
            if hit[0] is not None:
                return Vector((x, hit[0].y - d * off, z))
        return Vector((x, -d * 0.1, z))

    def patch(self, g, pts_x, zs, off, m, back=False):
        """pts_x(z) -> list of x across the patch."""
        first = len(g.faces)
        g.grid([[self.front(x, z, off, back) for x in sorted(pts_x(z), reverse=back)] for z in zs], m)
        for i in range(first, len(g.faces)):
            g.fixed[i] = True


def lin(a, b, n):
    return [a + (b - a) * i / (n - 1) for i in range(n)]


def ring(b, z, ease, seg=24, yoff=0.0, sag=0.0):
    out = []
    for s in range(seg):
        a = math.tau * s / seg
        r = b.hull_radius(z, a) + ease
        out.append(Vector((math.cos(a) * r, 0.02 + yoff + math.sin(a) * r, z + sag * math.sin(a))))
    return out


def neck_ring(b, rx, ry, zf, zb, seg=20, a0=0.0, a1=math.tau, cy=0.02):
    out = []
    for s in range(seg):
        a = a0 + (a1 - a0) * s / (seg - 1)
        out.append(Vector((math.cos(a) * rx, cy + math.sin(a) * ry, zb + (zf - zb) * (0.5 - 0.5 * math.sin(a)))))
    return out


def collar_and_front(b, g, surf, hem_z, name, open_collar=True, pockets=True, stand=0.045):
    """Open flannel/jacket front: undershirt V, collar points, button placket, chest pockets, sleeve cuffs."""
    zn = b.neck
    top_z = zn - 0.035
    v_low = zn - 0.165
    if open_collar:
        surf.patch(g, lambda z: lin(-1, 1, 5) and [x * 0.058 * clamp((z - v_low) / (top_z - v_low)) for x in lin(-1, 1, 5)], lin(v_low, top_z, 6), 0.005, "under")
        for s in (1, -1):
            # collar: folds out from the neckline to a point on the chest
            a = [surf.front(s * 0.045, zn - 0.008, 0.024), surf.front(s * 0.098, zn - 0.03, 0.016)]
            c = [surf.front(s * 0.022, zn - 0.092, 0.024), surf.front(s * 0.105, zn - 0.115, 0.014)]
            g.fixed[len(g.faces)] = True
            g.grid([c[::s], a[::s]], "trim")
    # collar stand round the back of the neck
    g.grid([neck_ring(b, 0.076, 0.082, zn - 0.035, zn + 0.028, a0=-0.55, a1=math.pi + 0.55),
            neck_ring(b, 0.088, 0.094, zn - 0.055, zn + 0.01 + stand * 0.2, a0=-0.55, a1=math.pi + 0.55)], "trim")
    lo = hem_z + 0.005
    zs = lin(lo, v_low if open_collar else zn - 0.07, 12)
    surf.patch(g, lambda z: [-0.019, 0.0, 0.019], zs, 0.006, "trim")
    for i in range(5):
        z = lo + 0.05 + (zs[-1] - lo - 0.08) * i / 4.0
        p = surf.front(0.0, z, 0.009)
        g.box(p, 0.011, 0.005, 0.011, "button", g.near(p))
    if pockets:
        pz = zn - 0.23
        for s in (1, -1):
            xs = lambda z, s=s: [s * x for x in lin(0.045, 0.135, 5)]
            surf.patch(g, xs, lin(pz - 0.055, pz + 0.04, 4), 0.006, "pocket")
            surf.patch(g, xs, lin(pz + 0.028, pz + 0.05, 2), 0.01, "trim")


def cuffs(b, g, x, radius, m="trim", width=0.04):
    for s in (1, -1):
        rows = []
        for dx, rr in ((-width, radius + 0.002), (-width * 0.9, radius + 0.008), (0.006, radius + 0.006), (0.008, radius - 0.006)):
            rows.append([Vector((s * (x + dx), b.arm_y + math.cos(math.tau * k / 10) * rr, b.arm_z + math.sin(math.tau * k / 10) * rr)) for k in range(10)])
        g.grid(rows, m, None, True)


def hem_band(b, g, o, z, m, h=0.028, off=0.004):
    surf = Surface(o)
    rows = []
    for dz in (0.004, h):
        row = []
        for s in range(32):
            a = math.tau * s / 32
            d = Vector((math.cos(a), math.sin(a), 0))
            hit = surf.t.ray_cast(Vector((0, 0.02, z + dz)) + d * 0.6, -d, 0.6)
            r = (hit[0] - Vector((0, 0.02, z + dz))).length if hit[0] is not None else b.hull_radius(z + dz, a) + 0.02
            row.append(Vector((0, 0.02, z + dz)) + d * (r + off))
        rows.append(row)
    g.grid(rows, m, None, True)


def shoes(b, g, name, boot):
    # [y (toe is -), half width, height]
    rings = [(0.128, 0.03, 0.068), (0.115, 0.047, 0.095), (0.082, 0.055, 0.118 if boot else 0.092), (0.035, 0.056, 0.122 if boot else 0.094),
             (-0.03, 0.062, 0.095 if boot else 0.078), (-0.075, 0.062, 0.076 if boot else 0.06), (-0.12, 0.056, 0.064 if boot else 0.048),
             (-0.142, 0.036, 0.044 if boot else 0.032)]
    sole = 0.03 if boot else 0.024
    seg = 12
    for s, side in ((1, "l"), (-1, "r")):
        def w(p, side=side):
            t = smooth01(-0.04, -0.09, p.y)
            u = smooth01(0.13, 0.19, p.z)
            out = {"foot_" + side: (1 - t) * (1 - u), "ball_" + side: t, "calf_" + side: u * (1 - t)}
            return {k: v for k, v in out.items() if v > 0.01}
        up, low = [], []
        for y, hw, h in rings:
            row = []
            for k in range(seg + 1):
                a = math.pi * k / seg
                c = math.cos(a)
                row.append(Vector((s * b.foot_x + hw * math.copysign(abs(c) ** 0.6, c), y, sole + (h - sole) * math.sin(a) ** 0.7)))
            up.append(row)
            low.append([Vector((s * b.foot_x + x * (hw + 0.006), y + (0.006 if y > 0.15 else -0.006 if y < -0.15 else 0), z)) for x, z in ((1, sole + 0.002), (1, 0.0), (-1, 0.0), (-1, sole + 0.002))])
        ids = g.grid(up, "shoe", w)
        g.cap(ids[0], "shoe")
        g.cap(ids[-1], "shoe")
        sid = g.grid(low, "sole", w, True)
        g.cap(sid[0], "sole")
        g.cap(sid[-1], "sole")
        if boot:
            rows = [[Vector((s * b.foot_x + math.cos(math.tau * k / 10) * r, 0.052 + math.sin(math.tau * k / 10) * r, z)) for k in range(10)] for z, r in ((0.08, 0.054), (0.19, 0.056))]
            g.grid(rows, "shoe", w, True)
        else:
            for i in range(3):
                y = 0.005 - 0.032 * i
                z = sole + (interp(-y, [(-0.035, 0.078), (0.03, 0.06), (0.085, 0.04)])) - 0.0
                g.box((s * b.foot_x, y, z + 0.004), 0.05, 0.009, 0.005, "sole", w(Vector((0, y, z))))
    return g.make(name, True)


def skin_piece(b, name, arm_from, decimate):
    """What stays visible of the body: head, neck, upper chest and hands (and forearms for short sleeves)."""
    bm = b.copy_body(name)
    lay = bm.verts.layers.deform.verify()
    for s in (1, -1):
        b.cut(bm, (s * arm_from, 0, 0), (1, 0, 0), lambda c: c.z > b.hip + 0.3)
    b.keep(bm, lambda c, f: (abs(c.x) > arm_from and c.z > b.hip + 0.3) or (c.z > b.neck - 0.075 and abs(c.x) < 0.11))
    bm.normal_update()
    tuck = [(v, v.co - v.normal * 0.012 * smooth01(b.neck + 0.035, b.neck - 0.01, v.co.z)) for v in bm.verts if abs(v.co.x) < 0.13]
    for v, co in tuck:   # the upper chest sits well inside the shirts
        v.co = co
    o = b.finish(name, bm, "skin", decimate)
    return o


def hood(b, g, m, up=False, big=1.0):
    zn = b.neck
    rows = []
    for t, rx, ry, cy, zf, zb in ((0, 0.085, 0.09, 0.02, -0.03, 0.035), (1, 0.13, 0.14, 0.05, -0.075, 0.04), (2, 0.12, 0.13, 0.08, -0.09, -0.01), (3, 0.05, 0.075, 0.1, -0.1, -0.11)):
        rows.append(neck_ring(b, rx * big, ry * big, zn + zf, zn + zb, 16, -0.35, math.pi + 0.35, cy))
    g.grid(rows, m, "spine_03")


def parka_skirt(b, g, hem_z):
    z0 = b.hip + 0.04
    rows = []
    for i, z in enumerate(lin(z0, hem_z, 5)):
        rows.append(ring(b, max(z, b.hip - 0.06), 0.043 + 0.004 * i, 28))
        for p in rows[-1]:
            p.z = z

    def w(p):
        k = smooth01(z0, hem_z, p.z) * 0.75
        t = smooth01(-0.05, 0.05, p.x)
        out = {"pelvis": 1 - k, "thigh_l": k * t, "thigh_r": k * (1 - t)}
        return {n: v for n, v in out.items() if v > 0.01}
    g.grid(rows, "cloth_top", w, True)


# ------------------------------------------------------------------ head pieces
def head_shell(b, name, material, offset, keep, ratio=0.5):
    bm = b.copy_body(name)
    b.keep(bm, lambda c, f: c.z > b.head and keep(c))
    bm.normal_update()
    for v, co in [(v, v.co + v.normal * offset) for v in bm.verts]:
        v.co = co
    relax(bm, 2)
    return b.finish(name, bm, material, ratio)


def head_stuff(b, g):
    top = max(p.z for p, _, _ in b.points)
    eye_z = top - 0.108
    ear_x = max(abs(p.x) for p, _, _ in b.points if eye_z - 0.04 < p.z < eye_z + 0.02 and abs(p.x) < 0.14)
    centre_y = 0.012
    # short dark hair: sides and back up to a hairline
    head_shell(b, "hair_short", "hair", 0.0055, lambda c: (c.y > -0.035 and c.z > eye_z - 0.02) or (c.y > 0.045 and c.z > eye_z - 0.06))

    def band(c):   # bandana / beanie lower edge: above the brows at the front, down to the nape behind
        return interp(c.y, [(-0.09, eye_z + 0.047), (-0.02, eye_z + 0.04), (0.04, eye_z + 0.005), (0.1, eye_z - 0.01)])
    for nm, m, off, puff in (("bandana", "bandana", 0.017, 0.004), ("beanie", "beanie", 0.016, 0.02)):
        bm = b.copy_body(nm)
        b.keep(bm, lambda c, f: c.z > band(c) - 0.012 and c.z > b.head + 0.04)
        bm.normal_update()
        for v, co in [(v, v.co + v.normal * off + Vector((0, 0, puff * smooth01(top - 0.07, top, v.co.z)))) for v in bm.verts]:
            v.co = co
        relax(bm, 3)
        for v in bm.verts:
            if v.is_boundary:
                v.co.z = band(v.co)
        o = b.finish(nm, bm, m, 0.45)
        rim = [v.co for v in o.data.vertices]
        surf = BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get())
        path = []
        for s in range(24):
            a = math.tau * s / 24
            d = Vector((math.cos(a), math.sin(a), 0))
            z = band(Vector((0, centre_y + math.sin(a) * 0.1, 0))) + 0.012
            hit = surf.ray_cast(Vector((0, centre_y, z)) + d * 0.4, -d, 0.4)
            if hit[0] is not None:
                path.append(hit[0] + d * 0.002)
        g.tube(path, 0.0065 if nm == "bandana" else 0.011, m, 5, "Head", True)
        if nm == "bandana":
            back = max(path, key=lambda p: p.y)
            g.box(back + Vector((0.01, 0.012, 0)), 0.04, 0.026, 0.028, m, "Head")
            for dx, dz in ((0.035, -0.1), (-0.008, -0.085)):
                a0 = back + Vector((0.01, 0.018, 0))
                a1 = a0 + Vector((dx, 0.022, dz))
                g.grid([[a0 + Vector((-0.012, 0, 0)), a0 + Vector((0.012, 0, 0))], [a1 + Vector((-0.024, 0, 0.006)), a1 + Vector((0.02, 0, -0.008))]], m, "Head")
        o2 = g.make(nm + "_trim")
    # thin rectangular glasses just in front of the eyes
    front = min(p.y for p, _, _ in b.points if abs(p.z - eye_z) < 0.012 and 0.015 < abs(p.x) < 0.05)
    gy = min(front - 0.011, -0.092)
    for s in (1, -1):
        cx = s * 0.034
        hw, hh = 0.027, 0.0145
        pts = [(cx - hw, gy, eye_z - hh), (cx + hw, gy, eye_z - hh), (cx + hw, gy, eye_z + hh), (cx - hw, gy, eye_z + hh)]
        for i in range(4):
            g.tube([pts[i], pts[(i + 1) % 4]], 0.0022, "frame", 4, "Head")
        hinge = Vector((s * (0.034 + hw), gy, eye_z + 0.008))
        ear = Vector((s * (ear_x + 0.006), 0.012, eye_z + 0.004))
        g.tube([hinge, Vector((s * (ear_x + 0.004), gy + 0.035, eye_z + 0.008)), ear, ear + Vector((-s * 0.005, 0.02, -0.022))], 0.002, "frame", 4, "Head")
    g.tube([(-0.008, gy, eye_z + 0.006), (0.0, gy - 0.004, eye_z + 0.01), (0.008, gy, eye_z + 0.006)], 0.0022, "frame", 4, "Head")
    g.make("glasses", False)


MINNESOTA = [(0.0, 1.0), (0.3, 1.0), (0.31, 1.07), (0.36, 1.06), (0.39, 0.96), (0.55, 0.91), (0.66, 0.93), (0.76, 0.87), (1.0, 0.85),
             (0.72, 0.7), (0.56, 0.55), (0.56, 0.4), (0.51, 0.33), (0.57, 0.27), (0.6, 0.18), (0.78, 0.1), (0.84, 0.0), (0.05, 0.0),
             (0.05, 0.4), (0.0, 0.48), (0.03, 0.62), (-0.01, 0.75)]


def chain(b, g, surf):
    zn = b.neck
    pz = zn - 0.2   # top of the pendant
    path = []
    for i, x in enumerate(lin(0.068, 0.0, 8)):
        t = i / 7.0
        z = (zn - 0.025) + (pz - (zn - 0.025)) * t ** 0.8
        path.append(surf.front(x * (1 - 0.15 * t), z, 0.008))
    left = [Vector((-p.x, p.y, p.z)) for p in path]
    left = [surf.front(p.x, p.z, 0.008) for p in left]
    back = neck_ring(b, 0.071, 0.077, zn - 0.02, zn + 0.035, 9, 0.0, math.pi)
    g.tube(left[::-1][:0] + path[::-1] + back + left[1:], 0.0034, "silver", 4)
    # pendant: the outline of Minnesota, standing proud of the shirt, with MN on it
    w, h = 0.062, 0.066
    y = min(surf.front(x, z, 0.0).y for x in (-0.028, 0, 0.028) for z in lin(pz - h, pz, 5)) - 0.009
    front = [Vector(((u - 0.45) * w, y, pz - h + v / 1.07 * h)) for u, v in MINNESOTA]
    fi = [g.v(p, "spine_03") for p in front]
    bi = [g.v(p + Vector((0, 0.007, 0)), "spine_03") for p in front]
    g.f(fi, "silver")
    g.f(bi[::-1], "silver")
    for i in range(len(fi)):
        j = (i + 1) % len(fi)
        g.f([fi[i], fi[j], bi[j], bi[i]], "silver")
    cz = pz - h * 0.55
    ly = y - 0.0015
    for stroke in ([(-0.022, -0.01), (-0.022, 0.01), (-0.013, -0.001), (-0.004, 0.01), (-0.004, -0.01)],
                   [(0.004, -0.01), (0.004, 0.01), (0.018, -0.01), (0.018, 0.01)]):
        for p, q in zip(stroke, stroke[1:]):
            g.tube([(p[0], ly, cz + p[1]), (q[0], ly, cz + q[1])], 0.0021, "ink", 4, "spine_03")
    g.make("chain", False)


# ------------------------------------------------------------------ export
def uvs(b, o):
    """UVs in metres so the shader patterns have a real size: cylinders round the torso, arms and legs."""
    me = o.data
    lay = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        c = p.center
        if abs(c.x) > b.shoulder + 0.035 and c.z > b.hip + 0.25:
            mode, cy, cz, rad = "arm", b.arm_y, b.arm_z, 0.055
        elif c.z < b.hip - 0.08:
            mode, cy, cz, rad = "leg", math.copysign(b.foot_x, c.x), 0.04, 0.08
        else:
            mode, cy, cz, rad = "torso", 0.0, 0.02, 0.17

        def ang(q):
            if mode == "arm":
                return math.atan2(q.z - cz, -(q.y - cy))
            if mode == "leg":
                return math.atan2(q.x - cy, -(q.y - cz))
            return math.atan2(q.x, -(q.y - cz))
        a0 = ang(c)
        for li in p.loop_indices:
            q = me.vertices[me.loops[li].vertex_index].co
            a = ang(q)
            a = a0 + (a - a0 + math.pi) % math.tau - math.pi
            lay.data[li].uv = (a * rad, abs(q.x) if mode == "arm" else q.z)


def skin_uv2(b, o):
    me = o.data
    while len(me.uv_layers) > 1:
        me.uv_layers.remove(me.uv_layers[-1])
    lay = me.uv_layers.new(name="mask")
    for p in me.polygons:
        for li in p.loop_indices:
            q = me.vertices[me.loops[li].vertex_index].co
            jaw = 0.0
            if q.y < -0.01 and abs(q.x) < 0.085:
                jaw = smooth01(b.head - 0.01, b.head + 0.012, q.z) * (1 - smooth01(b.head + 0.06, b.head + 0.085, q.z))
                if q.y < -0.085 and abs(q.x) < 0.03 and q.z > b.head + 0.035:
                    jaw *= 0.35
            lay.data[li].uv = (jaw, 0.0)


def build(sex, heavy):
    b = Body(sex, heavy)
    g = Builder(b)
    s, w = b.shoulder, b.wrist
    hz = b.hip

    # flannel / shirt / jacket / sweater
    fl = top(b, "flannel", -0.055, w - 0.012, 0.018, 0.078, 0.043, 0.95)
    surf = Surface(fl)
    collar_and_front(b, g, surf, hz - 0.055, "flannel")
    g.make("flannel_trim")
    cuffs(b, g, w - 0.012, 0.043)
    g.make("flannel_cuffs")

    tee = top(b, "tee", -0.045, s + 0.15, 0.012, 0.064, 0.052, 0.9, neck_front=0.04)
    g.grid([neck_ring(b, 0.07, 0.076, b.neck - 0.035, b.neck + 0.028), neck_ring(b, 0.082, 0.089, b.neck - 0.047, b.neck + 0.018)], "trim", None)
    cuffs(b, g, s + 0.15, 0.052, "trim", 0.018)
    g.make("tee_trim")

    hd = top(b, "hoodie", -0.05, w - 0.015, 0.027, 0.086, 0.05, 0.95, neck_front=0.045)
    surf = Surface(hd)
    hood(b, g, "cloth_top")
    g.make("hoodie_hood")
    surf.patch(g, lambda z: lin(-1, 1, 7) and [x * interp(z, [(hz + 0.02, 0.125), (hz + 0.08, 0.12), (hz + 0.15, 0.075)]) for x in lin(-1, 1, 7)], lin(hz + 0.012, hz + 0.15, 6), 0.011, "pocket")
    for x in (-0.028, 0.028):
        g.tube([surf.front(x, z, 0.012) for z in lin(b.neck - 0.06, b.neck - 0.19, 5)], 0.0038, "button", 4)
    cuffs(b, g, w - 0.015, 0.047)
    hem_band(b, g, hd, hz - 0.05, "trim", 0.04)
    g.make("hoodie_trim")

    pf = top(b, "puffer", -0.07, w - 0.02, 0.038, 0.098, 0.058, 0.98, quilt=0.014)
    surf = Surface(pf)
    g.grid([neck_ring(b, 0.09, 0.098, b.neck - 0.06, b.neck + 0.0), neck_ring(b, 0.087, 0.092, b.neck - 0.015, b.neck + 0.075)], "trim", "spine_03")
    surf.patch(g, lambda z: [-0.008, 0.008], lin(hz - 0.06, b.neck - 0.07, 14), 0.008, "button")
    cuffs(b, g, w - 0.02, 0.052)
    hem_band(b, g, pf, hz - 0.07, "trim", 0.035)
    g.make("puffer_trim")
    parka_skirt(b, g, hz - 0.23)
    hood(b, g, "cloth_top", big=1.12)
    g.tube(neck_ring(b, 0.145, 0.155, b.neck - 0.085, b.neck + 0.045, 18, -0.4, math.pi + 0.4, 0.05), 0.02, "fur", 6, "spine_03")
    g.make("parka_extra")

    jeans = trousers(b, "jeans", 0.092, 0.076, 0.076, 0.098)
    work = trousers(b, "workpants", 0.102, 0.086, 0.08, 0.075, 0.016)
    for nm, tr in (("jeans_trim", jeans),):
        surf = Surface(tr)
        hem_band(b, g, tr, hz + 0.04, "belt", 0.03, -0.002)
        p = surf.front(0.0, hz + 0.054, 0.002)
        g.box(p, 0.045, 0.008, 0.034, "silver", "pelvis")
        for x in (0.085, -0.085):
            surf.patch(g, lambda z, x=x: [x + dx for dx in lin(-0.042, 0.042, 4)], lin(hz - 0.135, hz - 0.04, 4), 0.006, "cloth_bottom", True)
        g.make(nm)

    shoes(b, g, "boots", True)
    shoes(b, g, "sneakers", False)

    skin_uv2(b, skin_piece(b, "skin_long", w - 0.06, 0.8))
    skin_uv2(b, skin_piece(b, "skin_short", s + 0.11, 0.8))
    head_stuff(b, g)
    chain(b, g, Surface(fl, bpy.data.objects["flannel_trim"]))

    bpy.data.objects.remove(b.obj)
    for o in bpy.data.objects:
        if o.type == "MESH" and not o.name.startswith("skin"):
            uvs(b, o)
    name = "%s_%s" % (sex.lower(), "heavy" if heavy else "average")
    bpy.ops.export_scene.gltf(filepath=OUT + name + ".glb", export_format="GLB", export_animations=False,
        export_materials="EXPORT", export_image_format="NONE", export_yup=True, export_apply=False,
        export_tangents=False, export_morph=False)
    if sex == "Male" and heavy:
        bpy.ops.wm.save_as_mainfile(filepath=ROOT + "/tools/blender/clothes.blend", compress=True)
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"}
    print("BUILT", name, sum(tris.values()), tris)


os.makedirs(OUT, exist_ok=True)
for sex in ("Male", "Female"):
    for heavy in (False, True):
        build(sex, heavy)
