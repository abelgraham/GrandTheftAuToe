"""Shop and building facade parts: window frame, awning, door surround, display-window frame.

flatpak run org.blender.Blender -b --python tools/blender/facade_kit.py -- assets/props/facade_kit.glb

Written in Godot coordinates (x right, y up, z out of the wall); white meshes are tinted by the game.
"""
import sys

import bpy

OUT = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)


def mesh(name, parts):
    """parts: convex solids, each (8 corners) as bottom ring then top ring."""
    verts, faces = [], []
    for c in parts:
        n = len(verts)
        verts += [(x, -z, y) for x, y, z in c]
        for f in ((0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
            faces.append([n + i for i in f])
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    bm_obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(bm_obj)
    bpy.context.view_layer.objects.active = bm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def box(cx, cy, cz, w, h, d):
    x0, x1, y0, y1, z0, z1 = cx - w / 2, cx + w / 2, cy - h / 2, cy + h / 2, cz - d / 2, cz + d / 2
    return [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1),
            (x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)]


def slope(x0, x1, y_back, y_front, z_back, z_front, t):
    """A sheet falling from the wall out to its front lip."""
    return [(x0, y_back - t, z_back), (x1, y_back - t, z_back), (x1, y_front - t, z_front), (x0, y_front - t, z_front),
            (x0, y_back, z_back), (x1, y_back, z_back), (x1, y_front, z_front), (x0, y_front, z_front)]


# Window: origin at the centre of a 1.3 x 1.7 pane, wall at z = -0.03.
mesh("window_frame", [
    box(-0.70, 0.0, 0.03, 0.10, 1.84, 0.10),                                  # jambs
    box(0.70, 0.0, 0.03, 0.10, 1.84, 0.10),
    box(0.0, 0.90, 0.045, 1.52, 0.12, 0.13),                                  # head
    box(0.0, 1.00, 0.065, 1.64, 0.08, 0.17),                                  # drip cap
    box(0.0, -0.90, 0.08, 1.60, 0.09, 0.22),                                  # sill
    box(0.0, -0.99, 0.04, 1.40, 0.09, 0.10),                                  # apron
    box(0.0, 0.15, 0.025, 1.30, 0.07, 0.07),                                  # meeting rail
    box(0.0, -0.37, 0.02, 0.05, 1.00, 0.05),                                  # lower muntin
])

# Awning, 6 m wide, hung at y = 0 on the wall (z = 0). Two meshes: coloured and white stripes.
STRIPES = 12
W = 6.0 / STRIPES
for name, first in (("awning_colour", 0), ("awning_white", 1)):
    parts = []
    for i in range(first, STRIPES, 2):
        x0 = -3.0 + i * W
        parts.append(slope(x0, x0 + W, 0.0, -0.45, 0.0, 1.35, 0.06))
        parts.append(box(x0 + W / 2, -0.62, 1.34, W, 0.24, 0.04))              # valance
        parts.append(box(x0 + W / 2, -0.77, 1.34, W * 0.55, 0.07, 0.04))       # scallop
    mesh(name, parts)
mesh("awning_iron", [box(-2.98, -0.27, 0.66, 0.05, 0.05, 1.36), box(2.98, -0.27, 0.66, 0.05, 0.05, 1.36),
                     box(0.0, -0.50, 1.31, 6.0, 0.05, 0.05)])

# Door surround for a 2 m doorway, origin on the ground at the wall.
mesh("door_surround", [
    box(-1.11, 1.40, 0.08, 0.22, 2.80, 0.22), box(1.11, 1.40, 0.08, 0.22, 2.80, 0.22),   # posts
    box(-1.11, 0.20, 0.11, 0.30, 0.40, 0.28), box(1.11, 0.20, 0.11, 0.30, 0.40, 0.28),   # plinths
    box(0.0, 2.29, 0.08, 2.0, 0.09, 0.14),                                               # transom rail
    box(0.0, 2.55, 0.12, 0.05, 0.44, 0.05),                                              # transom bar
    box(0.0, 2.84, 0.09, 2.50, 0.14, 0.24),                                              # lintel
    box(0.0, 2.95, 0.13, 2.70, 0.08, 0.32),                                              # cap
])

# Display window frame for a 3 x 1.75 pane, origin on the ground; scaled along x to fit.
mesh("shop_window", [
    box(-1.57, 1.55, 0.05, 0.14, 2.00, 0.18), box(1.57, 1.55, 0.05, 0.14, 2.00, 0.18),
    box(0.0, 2.50, 0.06, 3.30, 0.16, 0.20),                                   # head
    box(0.0, 0.64, 0.10, 3.34, 0.09, 0.26),                                   # sill
    box(0.0, 0.32, 0.04, 3.14, 0.55, 0.12),                                   # bulkhead
    box(-0.75, 0.32, 0.11, 1.20, 0.34, 0.03), box(0.75, 0.32, 0.11, 1.20, 0.34, 0.03),
    box(0.0, 1.55, 0.13, 0.06, 1.75, 0.05),                                   # mullion
    box(0.0, 2.12, 0.13, 3.00, 0.05, 0.05),                                   # transom rail
])

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_materials="NONE")
print("facade_kit:", sorted(o.name for o in bpy.data.objects))
