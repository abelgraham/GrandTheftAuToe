# Builds assets/props/traffic_signal.glb: signal head, pole and mast arm with their small hardware.
# Run: flatpak run org.blender.Blender -b --python tools/blender/traffic_signal.py -- assets/props/traffic_signal.glb
# Modelled Z-up with the front toward -Y (the exporter turns that into Godot's +Z).
import bpy, math, sys

out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)

def material(name, rgb, rough=0.6, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m

paint = material("paint", (0.012, 0.016, 0.02), 0.5, 0.3)
yellow = material("yellow", (0.62, 0.40, 0.01), 0.5)
steel = material("steel", (0.16, 0.17, 0.19), 0.45, 0.7)
black = material("black", (0.004, 0.004, 0.005), 0.9)
white = material("white", (0.75, 0.76, 0.72), 0.7)
parts = []

def keep(o, mat):
    o.data.materials.clear()
    o.data.materials.append(mat)
    parts.append(o)
    return o

def box(size, at, mat, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=rot)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = o.modifiers.new("b", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier="b")
    return keep(o, mat)

def cyl(r1, r2, depth, at, mat, rot=(0, 0, 0), n=10):
    bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r1, radius2=r2, depth=depth, location=at, rotation=rot)
    return keep(bpy.context.object, mat)

def visor(z):
    """A tunnel hood: the top two thirds of a tube standing out from the face, longer at the crown."""
    n, verts, faces = 12, [], []
    for i in range(n + 1):
        a = math.radians(-35 + 250 * i / n)
        x, zz = math.cos(a) * 0.15, math.sin(a) * 0.15
        reach = 0.08 + 0.13 * max(0.0, math.sin(a))
        verts += [(x, -0.15, z + zz), (x * 1.04, -0.15 - reach, z + zz * 1.04)]
    for i in range(n):
        faces.append((i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2))
    me = bpy.data.meshes.new("visor")
    me.from_pydata(verts, [], faces)
    o = bpy.data.objects.new("visor", me)
    bpy.context.collection.objects.link(o)
    keep(o, black)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    mod = o.modifiers.new("s", "SOLIDIFY")
    mod.thickness = 0.008
    mod.offset = 0
    bpy.ops.object.modifier_apply(modifier="s")

def join(name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    bpy.context.object.name = name
    bpy.context.object.data.name = name
    parts.clear()

# ---- head: three housings bolted together, hoods, backplate with a reflective border
for i, z in enumerate((0.34, 0.0, -0.34)):
    box((0.42, 0.26, 0.335), (0, -0.02, z), yellow, bevel=0.035)
    cyl(0.145, 0.145, 0.02, (0, -0.152, z), black, (math.pi / 2, 0, 0), 14)
    visor(z)
    for sx in (-0.17, 0.17):
        cyl(0.012, 0.012, 0.03, (sx, -0.155, z + 0.135), steel, (math.pi / 2, 0, 0), 6)
box((0.68, 0.02, 1.34), (0, 0.04, 0), black)
for sx in (-0.33, 0.33):
    box((0.035, 0.012, 1.34), (sx, 0.026, 0), yellow)
for sz in (-0.655, 0.655):
    box((0.68, 0.012, 0.035), (0, 0.026, sz), yellow)
cyl(0.05, 0.05, 0.14, (0, 0.0, 0.57), steel)              # hanger up to the arm
box((0.12, 0.12, 0.09), (0, 0.0, 0.64), steel, bevel=0.015)
box((0.2, 0.03, 0.75), (0, 0.12, 0), steel)               # rear bracket
join("Head")

# ---- pole: origin at mid height (2.65 above the ground)
base = -2.65
box((0.5, 0.5, 0.1), (0, 0, base + 0.05), steel, bevel=0.03)
for sx in (-0.18, 0.18):
    for sy in (-0.18, 0.18):
        cyl(0.025, 0.025, 0.06, (sx, sy, base + 0.12), black, n=6)
cyl(0.19, 0.14, 0.28, (0, 0, base + 0.24), paint)
cyl(0.125, 0.085, 5.0, (0, 0, base + 2.85), paint, n=12)
box((0.09, 0.02, 0.34), (0, -0.122, base + 0.75), steel)  # access hatch
for dz in (-0.14, 0.14):
    cyl(0.01, 0.01, 0.02, (0, -0.135, base + 0.75 + dz), black, (math.pi / 2, 0, 0), 6)
for h in (1.6, 3.4, 4.9):
    cyl(0.135 - h * 0.008, 0.135 - h * 0.008, 0.07, (0, 0, base + h), steel, n=12)
box((0.16, 0.12, 0.22), (0, -0.14, base + 1.15), yellow, bevel=0.02)     # push button
cyl(0.035, 0.035, 0.03, (0, -0.205, base + 1.12), steel, (math.pi / 2, 0, 0), 10)
box((0.13, 0.01, 0.06), (0, -0.203, base + 1.21), white)
box((0.36, 0.2, 0.36), (0, -0.2, base + 2.75), black, bevel=0.03)         # walk signal
box((0.26, 0.012, 0.26), (0, -0.306, base + 2.75), paint)
box((0.07, 0.008, 0.15), (-0.02, -0.314, base + 2.73), white)
box((0.05, 0.008, 0.05), (-0.01, -0.314, base + 2.85), white)
box((0.05, 0.14, 0.05), (0, -0.08, base + 2.75), steel)
cyl(0.11, 0.02, 0.12, (0, 0, base + 5.4), steel, n=12)                    # cap
join("Pole")

# ---- mast arm: 2.6 long along X, the pole at +X
cyl(0.04, 0.065, 2.6, (0, 0, 0), paint, (0, math.pi / 2, 0))
cyl(0.11, 0.11, 0.2, (1.3, 0, 0), steel, (0, 0, 0), 12)
cyl(0.022, 0.022, 1.15, (0.82, 0, -0.3), steel, (0, math.radians(-58), 0), 8)   # brace
cyl(0.11, 0.11, 0.1, (1.3, 0, -0.6), steel, n=12)
cyl(0.05, 0.05, 0.03, (-1.31, 0, 0), black, (0, math.pi / 2, 0), 10)
for x in (-0.6, 0.3):
    box((0.04, 0.1, 0.1), (x, 0, 0), steel)
box((0.7, 0.025, 0.2), (0.15, -0.07, -0.17), white)                        # street name blade
box((0.66, 0.012, 0.16), (0.15, -0.086, -0.17), material("blade", (0.006, 0.11, 0.05), 0.6))
join("Arm")

bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True)
print("TRIS", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"))
