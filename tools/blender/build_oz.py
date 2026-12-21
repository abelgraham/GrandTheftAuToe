# Builds assets/characters/oz/oz.glb (Oz the pug), one mesh per rig pivot, vertex painted.
# Run: flatpak run --filesystem=<repo> org.blender.Blender -b --python tools/blender/build_oz.py
# All coordinates below are GODOT pivot-local (x right, y up, -z forward); converted on export.
# Object names are "<pivot>" or "<pivot>__<material>" (see CharacterBuilder._oz_glb).
import bpy, bmesh, math, os, random
from mathutils import Vector as V, noise

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/characters/oz/oz.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)

FAWN, FAWN_DK, CREAM = V((.82,.66,.45)), V((.56,.41,.26)), V((.90,.79,.60))
MASK, EAR, SILVER = V((.125,.10,.088)), V((.13,.095,.08)), V((.80,.82,.86))

def ss(a, b, x):
    t = max(0.0, min(1.0, (x-a)/(b-a))); return t*t*(3-2*t)
def mix(a, b, t): return a.lerp(b, max(0.0, min(1.0, t)))

def ell(bm, c, r, sub=3, rz=0.0):
    ret = bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    cz, sz = math.cos(rz), math.sin(rz)
    for v in ret["verts"]:
        x, y, z = v.co.x*r[0], v.co.y*r[1], v.co.z*r[2]
        v.co = V((c[0]+x*cz-y*sz, c[1]+x*sz+y*cz, c[2]+z))
def capsule(bm, a, b, ra, rb, n=7):
    for i in range(n):
        t = i/(n-1); p = V(a).lerp(V(b), t); r = ra+(rb-ra)*t
        ell(bm, p, (r, r, r), 2)

def obj(name, bm):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o
def apply(o, kind, **kw):
    m = o.modifiers.new(kind, kind)
    for k, v in kw.items(): setattr(m, k, v)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=m.name)
def fuse(o, voxel, smooth=3):
    apply(o, 'REMESH', mode='VOXEL', voxel_size=voxel)
    if smooth: apply(o, 'SMOOTH', factor=0.6, iterations=smooth)
def tris(o): return sum(len(p.vertices)-2 for p in o.data.polygons)
def decimate(o, target):
    n = tris(o)
    if n > target: apply(o, 'DECIMATE', ratio=target/n, use_collapse_triangulate=True)
def paint(o, fn):
    me = o.data; me.update()
    ca = me.color_attributes.get("Color") or me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    normals = [n.vector.copy() for n in me.vertex_normals]
    for i, v in enumerate(me.vertices):
        c = fn(v.co, normals[i]); ca.data[i].color = (c[0], c[1], c[2], 1.0)
def fur(c, p, amp=.07):
    k = 1.0 + amp*noise.noise(p*55.0) + amp*.6*noise.noise(p*170.0)
    return c*k

# ------------------------------------------------------------------ head
def seg_d(p, line):
    best = 9.0
    for a, b in zip(line, line[1:]):
        ax, ay = a; bx, by = b; dx, dy = bx-ax, by-ay
        t = max(0.0, min(1.0, ((p.x-ax)*dx+(p.y-ay)*dy)/(dx*dx+dy*dy)))
        best = min(best, math.hypot(p.x-ax-dx*t, p.y-ay-dy*t))
    return best
def both(l): return [l, [(-x, y) for x, y in l]]
# (polyline, depth, width)
WRINKLES = [([(-.095,.108),(-.045,.128),(0,.112),(.045,.128),(.095,.108)], .015, .0095),
    ([(-.07,.155),(-.02,.168),(0,.16),(.02,.168),(.07,.155)], .010, .009),
    ([(0,.115),(0,.055)], .010, .008),
    ([(-.118,-.062),(-.07,-.012),(-.028,.012),(0,.006),(.028,.012),(.07,-.012),(.118,-.062)], .022, .010),
    ([(0,-.062),(0,-.108)], .014, .007),
    ([(-.105,-.158),(-.055,-.118),(0,-.106),(.055,-.118),(.105,-.158)], .017, .008)]
for l, d, w in [([(.022,.055),(.06,.092),(.12,.102),(.17,.075)], .012, .009),
                ([(.04,-.012),(.095,-.042),(.155,-.022),(.185,.02)], .011, .009),
                ([(.135,-.045),(.15,-.10),(.13,-.15)], .010, .009)]:
    WRINKLES += [(x, d, w) for x in both(l)]
EYES = [V((-.104,.030,-.168)), V((.104,.030,-.168))]

def groove(p):
    g = r = 0.0
    if p.z > -.06: return 0.0, 0.0
    for line, depth, w in WRINKLES:
        d = seg_d(p, line); f = ss(-.06, -.12, p.z)
        g = max(g, depth*math.exp(-(d/w)**2)*f)
        r = max(r, depth*.55*math.exp(-((d-2.0*w)/w)**2)*f)
    return g, r

def head_base():
    bm = bmesh.new()
    ell(bm, (0,.035,.025), (.218,.18,.175), 4)
    ell(bm, (0,.09,-.085), (.172,.082,.095))            # brow
    ell(bm, (0,-.07,.09), (.17,.135,.12))               # neck scruff
    for s in (-1, 1):
        ell(bm, (s*.115,-.06,-.07), (.125,.11,.12))     # cheek
        ell(bm, (s*.056,-.078,-.172), (.082,.07,.08), 4, -s*.35)   # flews
    ell(bm, (0,-.04,-.175), (.075,.055,.07))            # muzzle bridge
    ell(bm, (0,-.137,-.145), (.082,.038,.075))          # chin
    o = obj("head", bm); fuse(o, .0065, 4); return o

head = head_base()
me = head.data; me.update()
nrm = [n.vector.copy() for n in me.vertex_normals]
for i, v in enumerate(me.vertices):
    g, r = groove(v.co)
    socket = max(math.exp(-((v.co-e).length/.05)**4) for e in EYES)
    v.co += nrm[i]*(r*(1-socket) - g) 
    v.co.z += .022*socket*ss(-.1,-.16,v.co.z)
# keep the face dense
vg = head.vertex_groups.new(name="d")
for v in me.vertices:
    vg.add([v.index], 1.0 - .8*ss(-.04,-.13,v.co.z), 'REPLACE')
apply(head, 'DECIMATE', ratio=2800/tris(head), vertex_group="d", vertex_group_factor=2.0, use_collapse_triangulate=True)

def head_col(p, n):
    c = mix(FAWN, FAWN_DK, ss(.06,.2,p.y)*.35)
    c = mix(c, CREAM, ss(-.05,-.14,p.y)*ss(-.16,0,p.z)*.6)
    front = ss(-.09,-.15,p.z)
    d = math.hypot(p.x/.135, (p.y+.082)/(.092 if p.y < -.082 else .098))
    m = ss(1.18,.82,d)*front
    for e in EYES:
        m = max(m, ss(.092,.045,math.hypot((p.x-e.x)*.9, p.y-e.y+.008))*front*.72)
    m = max(m, ss(.035,.012,abs(p.x))*ss(.14,.07,p.y)*ss(-.02,.02,p.y)*front*.55)
    c = mix(c, MASK, m)
    # grizzled chin and whisker pads
    gz = ss(-.095,-.13,p.y)*front*ss(.1,.05,abs(p.x))
    c = mix(c, V((.45,.40,.36)), gz*max(0, .55+noise.noise(p*140)))
    g, r = groove(p)
    c = mix(c, MASK*.6 if m > .5 else FAWN_DK*.45, min(1.0, g/.008)*.85)
    if m > .5: c = c + V((.09,.075,.065))*min(1.0, r/.008)
    else: c = mix(c, CREAM, min(1.0, r/.009)*.35)
    return fur(c, p)
paint(head, head_col)

# nose
bm = bmesh.new()
ell(bm, (0,-.027,-.248), (.044,.026,.022))
for s in (-1, 1): ell(bm, (s*.024,-.031,-.249), (.027,.024,.024))
nose = obj("head__gloss", bm); fuse(nose, .0042, 2); decimate(nose, 240)
paint(nose, lambda p, n: V((.012,.01,.01)) if math.hypot((abs(p.x)-.026)/.012, (p.y+.031)/.0085) < 1 and p.z < -.25
      else V((.05,.042,.042)) + V((.17,.16,.17))*ss(.25,.95,n.y))

# eyes: brown iris, black pupil, bloodshot rim
bm = bmesh.new()
for e in EYES: ell(bm, e, (.049,.047,.047), 4)
eyes = obj("head__eye", bm)
def eye_col(p, n):
    e = EYES[0] if p.x < 0 else EYES[1]
    d = (p-e).normalized(); look = V((0.06 if p.x < 0 else -.06, -.06, -1)).normalized()
    a = math.acos(max(-1, min(1, d.dot(look))))
    if a < .26: return V((.012,.008,.008))
    if a < .62: return mix(V((.62,.38,.14)), V((.24,.12,.05)), ss(.40,.62,a))
    return mix(V((.82,.74,.66)), V((.58,.36,.32)), ss(.8,1.25,a))
paint(eyes, eye_col); decimate(eyes, 440)
bm = bmesh.new()
for e in EYES: ell(bm, e+V((-.014,.004,-.0475)), (.0085,.0085,.004), 1)
paint(obj("head__shine", bm), lambda p, n: V((1,1,1)))

# heavy upper lids and lower lids: shells hugging the eyeballs
def lid(bm, e, s, lo, hi, rad, nu=8, nv=3):
    grid = []
    for j in range(nv+1):
        row = []
        for i in range(nu+1):
            az = -1.45 + 2.9*i/nu
            a0 = lo(az*s); el = a0 + (hi-a0)*j/nv
            rr = rad*(1.0 + (.10 if j in (1,) else 0.0))
            row.append(bm.verts.new(e + V((math.sin(az)*math.cos(el), math.sin(el), -math.cos(az)*math.cos(el)))*rr))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            q = (grid[j][i], grid[j+1][i], grid[j+1][i+1], grid[j][i+1])
            f = bm.faces.new(q if hi > 0 else q[::-1]); f.smooth = True
bm = bmesh.new()
for e in EYES:
    s = -1 if e.x < 0 else 1
    lid(bm, e, s, lambda o: .27 - .13*o, 1.45, .0535)          # droopy upper lid
    lid(bm, e, s, lambda o: -.62 + .05*o*o, -1.3, .0525)       # lower lid
lids = obj("head__lid", bm)
def lid_col(p, n):
    e = EYES[0] if p.x < 0 else EYES[1]
    d = (p-e).normalized(); o = math.asin(max(-1,min(1,d.x)))*(1 if p.x > 0 else -1)
    rim = abs(d.y - (.27-.13*o)) if d.y > -.2 else abs(d.y - (-.57))
    return fur(mix(V((.66,.50,.33)), MASK, ss(.13,.03,rim)), p)
paint(lids, lid_col)

# mouth (scales open for speech); origin = mouth pivot
bm = bmesh.new()
ell(bm, (0,-.004,.012), (.048,.011,.022), 2)
paint(obj("mouth", bm), lambda p, n: V((.19,.085,.085)))

# bandana: offset copy of the crown
def shell(src_fn, name, keep, off):
    o = src_fn(); decimate(o, 2200)
    bm = bmesh.new(); bm.from_mesh(o.data); bpy.data.objects.remove(o)
    bm.normal_update()
    for v in bm.verts: v.co += v.normal*off
    for co, no in keep:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:]+bm.edges[:]+bm.faces[:], plane_co=co, plane_no=no, clear_inner=True)
    for f in bm.faces: f.smooth = True
    return obj(name, bm)
def uvs(o, fn):
    uv = o.data.uv_layers.new()
    for poly in o.data.polygons:
        vals = [fn(o.data.vertices[o.data.loops[l].vertex_index].co) for l in poly.loop_indices]
        us = [u for u, _ in vals]
        wrap = max(us)-min(us) > .5
        for l, (u, v) in zip(poly.loop_indices, vals):
            uv.data[l].uv = (u+1 if wrap and u < .5 else u, v)
white = lambda p, n: V((1,1,1))
band = shell(head_base, "head__bandana", [(V((0,.128,-.1)), V((0,1,.30)).normalized())], .011)
decimate(band, 700); uvs(band, lambda p: (p.x*1.3+.5, p.z*1.3+.5)); paint(band, white)
bm = bmesh.new()
ell(bm, (.085,.115,.205), (.038,.033,.032), 2)
knot = obj("head__bandana2", bm); uvs(knot, lambda p: (p.x*3, p.y*3)); paint(knot, white)
bm = bmesh.new()
for dx, dy, w, ln in [(.055,-.085,.04,1.0), (-.015,-.11,.035,1.0)]:
    a = bm.verts.new((-.022,.0,.0)); b = bm.verts.new((.012,-.01,.012))
    c = bm.verts.new((dx+w,dy,.055)); d = bm.verts.new((dx,dy-.03,.05)); e = bm.verts.new((dx-w,dy,.045))
    bm.faces.new((a,b,c,d,e))
bt = obj("bandTail__bandana", bm); uvs(bt, lambda p: (p.x*2+.5, p.y*2)); paint(bt, white)

# ------------------------------------------------------------------ ears (folded rose ears)
for s, tag in ((-1,"earL"), (1,"earR")):
    # rows across the flap: (back edge, front edge), base -> folded crest -> hanging tip
    sp = [((-.035,.0,.035), (-.02,.012,-.045)), ((.035,.045,.035), (.025,.04,-.065)),
          ((.095,.012,.01), (.022,-.005,-.092)), ((.108,-.045,-.025), (.045,-.055,-.098)),
          ((.085,-.098,-.072), (.075,-.1,-.085))]
    bm = bmesh.new(); rows = []
    for back, front in sp:
        row = []
        for j in range(5):
            t = j/4
            q = V(back).lerp(V(front), t) + V((.012, .008, 0))*math.sin(t*math.pi)
            row.append(bm.verts.new((s*q.x, q.y, q.z)))
        rows.append(row)
    for i in range(len(rows)-1):
        for j in range(4):
            q = (rows[i][j], rows[i][j+1], rows[i+1][j+1], rows[i+1][j])
            bm.faces.new(q if s > 0 else q[::-1])
    o = obj(tag, bm)
    apply(o, 'SOLIDIFY', thickness=.016, offset=0)
    apply(o, 'SUBSURF', levels=1, render_levels=1)
    for p in o.data.polygons: p.use_smooth = True
    decimate(o, 200)
    paint(o, lambda p, n: fur(mix(EAR, FAWN_DK*.6, ss(.045,-.02,abs(p.x))), p, .14))

# ------------------------------------------------------------------ body, vest, collar
def body_base():
    bm = bmesh.new()
    ell(bm, (0,.0,-.23), (.205,.21,.17), 4)          # deep chest
    ell(bm, (0,-.035,.0), (.178,.168,.26), 4)        # barrel
    ell(bm, (0,.005,.25), (.172,.168,.175))          # rump
    ell(bm, (0,.11,-.29), (.155,.14,.125))           # neck
    for s in (-1,1):
        ell(bm, (s*.11,-.04,-.22), (.10,.13,.105))
        ell(bm, (s*.105,-.025,.28), (.105,.125,.12))
    o = obj("body", bm); fuse(o, .011, 4); return o
body = body_base(); decimate(body, 850)
def body_col(p, n):
    c = mix(FAWN, FAWN_DK, ss(.1,.9,n.y)*.45)
    c = mix(c, CREAM, max(ss(-.1,-.9,n.y), ss(-.3,-.4,p.z)*ss(.1,-.05,p.y)))
    return fur(c, p)
paint(body, body_col)
vest = shell(body_base, "body__vest", [(V((0,0,-.42)), V((0,.25,1)).normalized()), (V((0,0,.255)), V((0,0,-1)))], .012)
decimate(vest, 800)
uvs(vest, lambda p: (math.atan2(p.x, -p.y)/math.tau+.5, p.z*1.4)); paint(vest, white)
bm = bmesh.new()
for s in (-1,1):   # shirt collar points over the shoulders
    pts = [(s*.04,.235,-.285), (s*.155,.165,-.30), (s*.175,.07,-.37), (s*.10,.15,-.385)]
    q = [bm.verts.new(p) for p in pts]; bm.faces.new(q if s < 0 else q[::-1])
col = obj("body__vest2", bm)
apply(col, 'SOLIDIFY', thickness=.014, offset=0)
uvs(col, lambda p: (p.x*.7, p.y*1.4)); paint(col, lambda p, n: V((.75,.75,.78)))

# chain: alternating links draped round the neck
def torus(bm, c, a, b, R, r, nu=6, nv=3):
    side = a.cross(b).normalized(); rows = []
    for i in range(nu):
        t = math.tau*i/nu; rad = a*math.cos(t)*1.35 + b*math.sin(t)
        rows.append([bm.verts.new(c + rad*R + (rad.normalized()*math.cos(math.tau*j/nv) + side*math.sin(math.tau*j/nv))*r) for j in range(nv)])
    for i in range(nu):
        for j in range(nv):
            bm.faces.new((rows[i][j], rows[(i+1)%nu][j], rows[(i+1)%nu][(j+1)%nv], rows[i][(j+1)%nv]))
def chain_pt(t):
    return V((.19*math.sin(t), .085-.118*math.cos(t), -.292-.153*math.cos(t)))
bm = bmesh.new()
N = 34
for i in range(N):
    t = -2.3 + 4.6*i/(N-1)
    a = (chain_pt(t+.02)-chain_pt(t-.02)).normalized()
    out = V((math.sin(t), .3, -math.cos(t))).normalized()
    b = out.cross(a).normalized() if i % 2 == 0 else (out - a*out.dot(a)).normalized()
    torus(bm, chain_pt(t), a, b, .0125, .0042)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
paint(obj("body__silver", bm), lambda p, n: SILVER)

# bone tag (the OZ text is a Label3D in front of it)
bm = bmesh.new()
ell(bm, (0,0,0), (.085,.034,.009), 3)
for s in (-1,1):
    for t in (-1,1): ell(bm, (s*.083,t*.022,0), (.032,.032,.009), 3)
tg = obj("tag__silver", bm); fuse(tg, .005, 1); decimate(tg, 300)
paint(tg, lambda p, n: SILVER*(1.0 + .12*noise.noise(p*220)))

# ------------------------------------------------------------------ legs and paws
for i in range(4):
    hind = i >= 2
    bm = bmesh.new()
    capsule(bm, (0,.02,0), (0,-.13,0), .078 if not hind else .088, .05)
    if hind: ell(bm, (0,-.005,.015), (.08,.095,.10))
    o = obj("leg%d" % i, bm); fuse(o, .009, 4); decimate(o, 220)
    paint(o, lambda p, n: fur(mix(FAWN, CREAM, ss(-.02,-.13,p.y)*.35), p))
    if not hind:
        def sleeve_base():
            b = bmesh.new(); capsule(b, (0,.02,0), (0,-.13,0), .078, .05)
            q = obj("s", b); fuse(q, .009, 4); return q
        sl = shell(sleeve_base, "leg%d__vest" % i, [(V((0,-.105,0)), V((0,1,0)))], .008)
        decimate(sl, 180); uvs(sl, lambda p: (math.atan2(p.x, -p.z)/math.tau*.4+.5, p.y*1.4)); paint(sl, white)
    bm = bmesh.new()
    capsule(bm, (0,.005,0), (0,-.072,-.004), .049, .044, 6)
    ell(bm, (0,-.085,-.018), (.056,.032,.06))
    for x in (-.04,-.0135,.0135,.04):
        ell(bm, (x,-.097,-.07+abs(x)*.3), (.0155,.02,.027), 2)
    o = obj("knee%d" % i, bm); fuse(o, .0048, 2); decimate(o, 300)
    def paw_col(p, n):
        c = mix(FAWN, CREAM, ss(-.03,-.1,p.y)*.7)
        line = max(ss(.006,.001,abs(p.x-x)) for x in (-.027,0,.027))*ss(-.045,-.07,p.z)
        c = mix(c, FAWN_DK*.45, line)
        return fur(c, p)
    paint(o, paw_col)
    bm = bmesh.new()
    for x in (-.04,-.0135,.0135,.04):
        ell(bm, (x,-.103,-.096+abs(x)*.3), (.0055,.006,.009), 1)
    paint(obj("knee%d__gloss" % i, bm), lambda p, n: V((.09,.07,.06)))

# ------------------------------------------------------------------ curled tail
bm = bmesh.new()
pts = []
for i in range(29):
    a = 1.85*math.pi*i/28; k = .058*(1-.085*a)
    pts.append(V((.006*a, .052 - k*math.cos(a), .012 + k*math.sin(a))))
pts = [V((0,-.04,-.05))] + pts
for i, p in enumerate(pts): ell(bm, p, [.036-.022*i/len(pts)]*3, 2)
o = obj("tail", bm); fuse(o, .0065, 2); decimate(o, 300)
paint(o, lambda p, n: fur(mix(FAWN, FAWN_DK, ss(.02,.09,p.y)*.6), p))

# ------------------------------------------------------------------ export (Godot -> Blender axes)
total = 0
for o in bpy.data.objects:
    for p in o.data.polygons: p.use_smooth = True
    for v in o.data.vertices: v.co = (v.co.x, -v.co.z, v.co.y)
    o.data.update(); total += tris(o)
    print("  %-20s %d" % (o.name, tris(o)))
print("TOTAL TRIS", total)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, export_vertex_color='ACTIVE',
    export_all_vertex_colors=False, export_materials='NONE', export_animations=False, export_apply=False)
print("WROTE", OUT)
