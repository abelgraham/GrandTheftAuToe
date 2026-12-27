# Builds assets/props/weapons.glb: every held weapon as one named mesh, grip at the origin.
# Run: flatpak run --filesystem=$PWD org.blender.Blender -b --python tools/blender/weapons.py -- $PWD/assets/props/weapons.glb
# All coordinates below are Godot's (x right, y up, -z out of the muzzle); they are converted here.
import bpy, bmesh, math, sys
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
mats = {}

def M(name, rgb=None, rough=0.55, metal=0.0):
    if name not in mats:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        lin = tuple(c ** 2.2 for c in rgb)
        b.inputs["Base Color"].default_value = (*lin, 1)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
        mats[name] = m
    return mats[name]

gunmetal = M("gunmetal", (0.17, 0.18, 0.21), 0.42, 0.65)
steel = M("steel", (0.62, 0.64, 0.68), 0.3, 0.8)
black = M("black", (0.06, 0.06, 0.07), 0.8)
wood = M("wood", (0.50, 0.30, 0.15), 0.55)
woodd = M("wooddark", (0.30, 0.17, 0.08), 0.55)
grip = M("grip", (0.11, 0.09, 0.08), 0.9)
brass = M("brass", (0.83, 0.66, 0.26), 0.35, 0.8)
cork = M("cork", (0.80, 0.62, 0.38), 0.95)
red = M("red", (0.75, 0.10, 0.09), 0.6)
knit = M("knit", (0.92, 0.92, 0.95), 0.95)
orange = M("orange", (0.95, 0.42, 0.05), 0.6)
olive = M("olive", (0.27, 0.33, 0.20), 0.6, 0.2)
cream = M("cream", (0.93, 0.88, 0.74), 0.35)
cheese = M("cheese", (0.95, 0.70, 0.16), 0.6)
tot = M("tot", (0.72, 0.45, 0.16), 0.9)
glass = M("glass", (0.20, 0.45, 0.60), 0.08, 0.3)
parts = []

def B(p):  # Godot -> Blender
    return Vector((p[0], -p[2], p[1]))

def finish(o, mat, bevel=0.0, smooth=False):
    o.data.materials.clear()
    o.data.materials.append(mat)
    bpy.context.view_layer.objects.active = o
    if bevel > 0:
        mod = o.modifiers.new("b", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        mod.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier="b")
    for f in o.data.polygons:
        f.use_smooth = smooth
    parts.append(o)
    return o

def link(name, bm, mat, bevel, smooth=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return finish(o, mat, bevel, smooth)

def profile(pts, width, mat, bevel=0.006, x=0.0):
    """A side silhouette [(z, y), ...] extruded to `width`: what makes a stock look like a stock."""
    bm = bmesh.new()
    left = [bm.verts.new(B((x - width / 2, y, z))) for z, y in pts]
    right = [bm.verts.new(B((x + width / 2, y, z))) for z, y in pts]
    bm.faces.new(left)
    bm.faces.new(list(reversed(right)))
    n = len(pts)
    for i in range(n):
        bm.faces.new((left[i], right[i], right[(i + 1) % n], left[(i + 1) % n]))
    return link("profile", bm, mat, bevel)

def tube(r, z0, z1, y, mat, x=0.0, r1=None, n=14, caps=True):
    """Along the barrel axis from z0 to z1; r at z0, r1 at z1."""
    r1 = r if r1 is None else r1
    bm = bmesh.new()
    a = [bm.verts.new(B((x + math.cos(t) * r, y + math.sin(t) * r, z0))) for t in (2 * math.pi * i / n for i in range(n))]
    b = [bm.verts.new(B((x + math.cos(t) * r1, y + math.sin(t) * r1, z1))) for t in (2 * math.pi * i / n for i in range(n))]
    for i in range(n):
        f = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
        f.smooth = True
    if caps:
        bm.faces.new(a)
        bm.faces.new(b)
    o = link("tube", bm, mat, 0.0)
    for f in o.data.polygons:
        f.use_smooth = len(f.vertices) == 4
    return o

def box(size, pos, mat, tilt=0.0, bevel=0.004, roll=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[2], v.co.z * size[1]))
    o = link("box", bm, mat, min(bevel, min(size) * 0.3))
    o.location = B(pos)
    o.rotation_euler = (tilt, roll, 0)
    return o

def guard(z0, z1, y_top, drop, mat):
    """Trigger guard loop with the trigger inside it."""
    profile([(z0, y_top), (z0, y_top - drop), (z1, y_top - drop), (z1, y_top), (z1 + 0.009, y_top),
             (z1 + 0.009, y_top - drop + 0.009), (z0 - 0.009, y_top - drop + 0.009), (z0 - 0.009, y_top)], 0.014, mat, 0.002)
    mid = (z0 + z1) / 2
    profile([(mid - 0.006, y_top), (mid + 0.006, y_top), (mid + 0.012, y_top - drop * 0.45), (mid + 0.004, y_top - drop * 0.75),
             (mid - 0.002, y_top - drop * 0.45)], 0.008, steel, 0.001)

def screws(width, y, z):
    for s in (-1, 1):
        box((0.004, 0.014, 0.014), (s * (width / 2 + 0.001), y, z), steel, bevel=0.003)
        box((0.005, 0.0025, 0.011), (s * (width / 2 + 0.002), y, z), black, bevel=0.0)

def done(name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    o.data.name = name
    parts.clear()

# ------------------------------------------------ cork pistol ("Mitten Popper")
profile([(0.06, 0.035), (0.075, 0.02), (0.045, 0.005), (0.078, -0.13), (0.072, -0.145), (0.012, -0.135), (-0.002, -0.05),
         (-0.02, -0.035), (-0.19, -0.02), (-0.195, 0.035)], 0.04, gunmetal)                     # frame and grip
profile([(0.04, -0.005), (0.068, -0.12), (0.02, -0.122), (0.006, -0.03)], 0.048, grip, 0.008)     # grip panels
for i in range(3):
    box((0.052, 0.012, 0.056), (0, -0.035 - i * 0.03, 0.026 + i * 0.008), red if i % 2 == 0 else knit, -0.2)
screws(0.048, -0.065, 0.034)
profile([(0.075, 0.038), (0.075, 0.09), (0.055, 0.102), (-0.2, 0.102), (-0.215, 0.085), (-0.215, 0.038)], 0.046, gunmetal, 0.008)  # slide
for i in range(5):
    box((0.05, 0.048, 0.006), (0, 0.07, 0.055 - i * 0.015), black, 0.25, 0.001)
box((0.004, 0.026, 0.06), (0.023, 0.08, -0.07), steel)                                             # ejection port
tube(0.017, -0.215, -0.245, 0.068, steel)
tube(0.02, -0.228, -0.24, 0.068, black)
tube(0.013, -0.245, -0.285, 0.068, cork, r1=0.017)
box((0.008, 0.016, 0.014), (0, 0.11, -0.19), red)
for s in (-1, 1):
    box((0.01, 0.018, 0.016), (s * 0.012, 0.11, 0.055), black)
guard(-0.075, -0.012, -0.022, 0.048, gunmetal)
profile([(0.07, 0.08), (0.095, 0.105), (0.088, 0.115), (0.062, 0.095)], 0.014, steel, 0.002)       # hammer
box((0.044, 0.016, 0.07), (0, -0.147, 0.043), knit, -0.2)
done("mitten_popper")

# ------------------------------------------------ pump scattergun
profile([(0.09, 0.055), (0.2, 0.03), (0.47, 0.012), (0.485, -0.01), (0.47, -0.13), (0.43, -0.135), (0.24, -0.075),
         (0.16, -0.08), (0.11, -0.04), (0.08, -0.02)], 0.046, wood, 0.014)                          # stock
profile([(0.47, 0.012), (0.492, -0.008), (0.476, -0.135), (0.455, -0.132)], 0.05, black, 0.004)     # butt pad
profile([(0.10, 0.075), (-0.12, 0.075), (-0.14, 0.055), (-0.14, -0.028), (0.10, -0.028)], 0.056, gunmetal, 0.01)  # receiver
box((0.004, 0.028, 0.085), (0.029, 0.042, -0.03), steel)
screws(0.056, 0.0, 0.07)
screws(0.056, 0.0, -0.1)
tube(0.021, -0.14, -0.80, 0.05, gunmetal)
tube(0.017, -0.14, -0.72, 0.004, gunmetal)
tube(0.022, -0.70, -0.73, 0.004, black)
box((0.03, 0.082, 0.022), (0, 0.027, -0.66), black)
box((0.012, 0.01, 0.62), (0, 0.078, -0.46), black)
tube(0.025, -0.775, -0.805, 0.05, black)
tube(0.016, -0.80, -0.835, 0.05, cork, r1=0.02)
box((0.008, 0.012, 0.008), (0, 0.092, -0.775), brass)
profile([(-0.26, 0.03), (-0.47, 0.03), (-0.485, 0.012), (-0.47, -0.035), (-0.27, -0.035), (-0.255, -0.012)], 0.062, wood, 0.012)  # pump
for i in range(6):
    box((0.067, 0.05, 0.01), (0, -0.004, -0.295 - i * 0.032), woodd)
guard(-0.035, 0.05, -0.028, 0.045, gunmetal)
for i in range(4):
    z = 0.23 + i * 0.038
    tube(0.012, z - 0.011, z + 0.011, -0.035, red, x=-0.034)
    box((0.026, 0.022, 0.026), (-0.034, -0.062, z), brass)
done("walleye_scattergun")

# ------------------------------------------------ casserole submachine gun ("Hotdish Hose")
profile([(0.11, 0.055), (-0.22, 0.055), (-0.24, 0.035), (-0.24, -0.02), (0.11, -0.02)], 0.062, gunmetal, 0.012)
profile([(0.045, -0.015), (0.08, -0.14), (0.028, -0.148), (0.0, -0.02)], 0.042, grip, 0.01)
guard(-0.075, -0.01, -0.02, 0.048, gunmetal)
profile([(-0.12, -0.02), (-0.175, -0.02), (-0.19, -0.15), (-0.135, -0.155)], 0.036, black, 0.006)   # magazine
profile([(0.11, 0.04), (0.25, 0.03), (0.27, -0.06), (0.245, -0.065), (0.225, 0.0), (0.11, 0.0)], 0.024, steel, 0.005)  # wire stock
tube(0.026, -0.24, -0.40, 0.018, black)
for i in range(7):
    tube(0.033, -0.25 - i * 0.022, -0.26 - i * 0.022, 0.018, steel)
tube(0.026, -0.40, -0.47, 0.018, steel, r1=0.044)
tube(0.03, -0.465, -0.49, 0.018, cork)
box((0.05, 0.03, 0.08), (0, 0.07, -0.06), steel)                                                    # feed neck
profile([(0.05, 0.085), (-0.17, 0.085), (-0.19, 0.15), (0.07, 0.15)], 0.13, cream, 0.018)           # casserole dish
box((0.136, 0.012, 0.25), (0, 0.137, -0.06), red)
box((0.115, 0.016, 0.215), (0, 0.156, -0.06), cheese, bevel=0.006)
for i in range(6):
    tube(0.017, -0.13 + (i // 3) * 0.085, -0.095 + (i // 3) * 0.085, 0.174, tot, x=-0.036 + (i % 3) * 0.036, n=8)
for s in (-1, 1):
    box((0.04, 0.022, 0.05), (s * 0.082, 0.138, -0.06), cream)
tube(0.028, 0.0, 0.0001, 0.02, steel, x=0.0, n=12)
box((0.006, 0.042, 0.042), (-0.034, 0.02, -0.02), steel, bevel=0.012)                               # gauge
box((0.008, 0.028, 0.028), (-0.036, 0.02, -0.02), knit, bevel=0.01)
box((0.01, 0.018, 0.004), (-0.04, 0.026, -0.022), red, 0.7, 0.0)
done("hotdish_hose")

# ------------------------------------------------ deer rifle ("Opener Rifle")
profile([(0.085, 0.045), (0.18, 0.02), (0.45, 0.02), (0.47, -0.005), (0.455, -0.125), (0.41, -0.13), (0.2, -0.065),
         (0.13, -0.085), (0.09, -0.075), (0.085, -0.03), (-0.14, -0.02), (-0.40, -0.01), (-0.43, 0.02), (-0.42, 0.045)], 0.048, wood, 0.013)
profile([(0.45, 0.02), (0.473, -0.004), (0.457, -0.128), (0.435, -0.126)], 0.052, black, 0.004)
tube(0.024, 0.10, -0.14, 0.056, gunmetal)                                                           # receiver
tube(0.016, -0.14, -0.94, 0.056, gunmetal, r1=0.012)
tube(0.018, -0.93, -0.97, 0.056, black)
tube(0.012, -0.965, -1.0, 0.056, cork, r1=0.015)
for z in (0.04, -0.10):
    box((0.03, 0.045, 0.02), (0, 0.09, z), black)
tube(0.022, 0.085, -0.15, 0.128, black)                                                             # scope
tube(0.022, -0.15, -0.21, 0.128, black, r1=0.036)
tube(0.031, 0.085, 0.13, 0.128, black, r1=0.027)
tube(0.031, -0.208, -0.212, 0.128, glass)
tube(0.024, 0.129, 0.132, 0.128, glass)
box((0.024, 0.022, 0.024), (0, 0.158, -0.035), black)
box((0.022, 0.024, 0.024), (0.03, 0.128, -0.035), black)
box((0.05, 0.012, 0.012), (0.044, 0.05, 0.05), steel, roll=0.5)                                      # bolt
box((0.022, 0.022, 0.022), (0.072, 0.036, 0.05), black, bevel=0.009)
box((0.054, 0.05, 0.035), (0, 0.008, -0.33), orange)
box((0.036, 0.04, 0.08), (0, -0.04, -0.03), black)                                                   # magazine
guard(0.01, 0.075, -0.026, 0.045, gunmetal)
for z, y in ((0.36, -0.115), (-0.36, -0.022)):
    box((0.01, 0.025, 0.012), (0, y, z), steel)
done("opener_rifle")

# ------------------------------------------------ tot launcher ("Tater Tot Mortar")
tube(0.066, -0.06, -0.50, 0.062, olive, n=18)
tube(0.076, -0.47, -0.52, 0.062, black, n=18)
tube(0.052, -0.515, -0.525, 0.062, black)
tube(0.046, -0.50, -0.56, 0.062, tot, r1=0.04, n=8)
tube(0.074, -0.06, -0.09, 0.062, black, n=18)
tube(0.05, 0.02, -0.06, 0.062, gunmetal)
for i in range(6):                                                                                   # drum
    a = math.radians(60 * i)
    tube(0.03, 0.02, -0.11, -0.01 + math.sin(a) * 0.045, gunmetal, x=math.cos(a) * 0.045, n=10)
profile([(0.09, 0.09), (0.09, 0.02), (0.02, -0.02), (0.02, 0.09)], 0.05, olive, 0.01)
profile([(0.06, -0.01), (0.095, -0.14), (0.045, -0.148), (0.015, -0.02)], 0.042, grip, 0.01)
guard(-0.04, 0.02, -0.018, 0.045, gunmetal)
profile([(-0.27, 0.0), (-0.33, 0.0), (-0.33, -0.12), (-0.285, -0.125)], 0.038, grip, 0.01)           # front grip
profile([(0.09, 0.085), (0.34, 0.06), (0.36, -0.06), (0.32, -0.065), (0.29, 0.025), (0.09, 0.035)], 0.03, olive, 0.008)
box((0.01, 0.075, 0.012), (0.07, 0.15, -0.16), black)
box((0.05, 0.01, 0.012), (0.05, 0.118, -0.16), black)
for z in (-0.2, -0.28):
    tube(0.0685, z, z - 0.03, 0.062, red if z == -0.2 else knit, n=18, caps=False)
done("tot_mortar")

# ------------------------------------------------ hockey stick
profile([(0.15, 0.02), (0.15, -0.02), (-0.86, -0.02), (-0.95, -0.075), (-0.93, -0.11), (-0.83, -0.035), (-0.8, 0.02)], 0.026, wood, 0.006)
profile([(-0.93, -0.072), (-1.22, -0.098), (-1.25, -0.125), (-1.21, -0.17), (-0.93, -0.15), (-0.88, -0.1)], 0.02, black, 0.007)
box((0.034, 0.048, 0.17), (0, 0, 0.07), knit, bevel=0.008)
box((0.036, 0.05, 0.03), (0, 0, 0.165), black, bevel=0.01)
for i in range(5):
    box((0.036, 0.05, 0.004), (0, 0, 0.0 + i * 0.033), steel, 0.4, 0.0)
for z, m in ((-0.56, red), (-0.6, knit), (-0.64, red)):
    box((0.029, 0.043, 0.03), (0, 0, z), m)
for i in range(5):
    box((0.023, 0.075, 0.012), (0, -0.128, -0.98 - i * 0.045), knit, 0.15, 0.0)
done("hockey_stick")

bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True)
for o in bpy.data.objects:
    print("TRIS", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons))
