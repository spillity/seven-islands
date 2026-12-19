#!/usr/bin/env python3
"""Rounded vehicle models for Seven Islands, built in headless Blender.

    pip install bpy==5.3.1
    python3 tools/art/vehicles/build_vehicles.py <repo root>

Every vehicle is a few soft shapes: side profiles extruded across the width
and bevelled, wheel arches cut with booleans, round lamps, tube frames and
handlebars. Ambient occlusion is baked into the vertex colours with Cycles
(a ground plane under each vehicle darkens the sills and the wheel wells), so
the game needs no lightmaps. Output art/vehicles/<kind>.json:

    {"parts": [{"mat": name, "v": [x,y,z,...], "n": [...], "ao": [...], "i": [...]}],
     "tris": n}

in Godot space (+Y up, front faces -Z, origin on the ground, clockwise
fronts). Materials are names (paint, paint2, dark, canopy, glass, chrome,
light, tail, seat, tyre, rim, plate); VehicleMeshes colours them per variant.
Shapes are generic, no real makes or badges (rename list).
"""
import json
import math
import os
import sys

import bpy  # noqa: E402  (bpy first: it sets up bmesh)
import bmesh
from mathutils import Vector

MATS = ["paint", "paint2", "dark", "canopy", "glass", "chrome", "light", "tail", "seat", "tyre", "rim", "plate"]


# ------------------------------------------------------------------ helpers

def G(x, y, z):
    """Godot (x, y up, z back) -> Blender (x, y forward = -z, z up)."""
    return Vector((x, -z, y))


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in MATS:
        m = bpy.data.materials.new(name)
        m.use_nodes = True


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def obj_from_bm(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(bpy.data.materials[mat])
    return ob


def bevel(ob, width, segs=3, angle=35.0):
    m = ob.modifiers.new("bevel", "BEVEL")
    m.width = width
    m.segments = segs
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    m.harden_normals = False
    return ob


def profile(name, pts, width, mat, bev=0.06, segs=3, taper=None, x0=0.0):
    """Side profile [(z, y), ...] in Godot space, extruded across `width`.
    `taper` (y_from, scale): vertices above y_from are pulled in towards the
    centre line, for tumblehome on cabins and rounded tops."""
    bm = bmesh.new()
    rings = []
    for sx in (-0.5, 0.5):
        ring = []
        for z, y in pts:
            x = x0 + sx * width
            if taper and y > taper[0]:
                t = min(1.0, (y - taper[0]) / max(1e-4, taper[2] - taper[0])) if len(taper) > 2 else 1.0
                x = x0 + sx * width * (1.0 - (1.0 - taper[1]) * t)
            ring.append(bm.verts.new(G(x, y, z)))
        rings.append(ring)
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[1])))
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([rings[0][i], rings[0][j], rings[1][j], rings[1][i]])
    ob = obj_from_bm(name, bm, mat)
    if bev > 0:
        bevel(ob, bev, segs)
    return ob


def rbox(name, c, s, mat, bev=0.03, segs=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        p = v.co
        v.co = G(c[0] + p.x * s[0], c[1] + p.z * s[1], c[2] - p.y * s[2])
    ob = obj_from_bm(name, bm, mat)
    if bev > 0:
        bevel(ob, min(bev, min(s) * 0.49), segs, 30.0)
    return ob


def cyl(name, c, r, depth, axis, mat, segs=14, bev=0.0):
    """Cylinder along Godot axis 'x', 'y' or 'z'."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r, depth=depth)
    for v in bm.verts:
        p = Vector(v.co)    # along Blender z
        if axis == "x":
            g = (p.z, p.y, p.x)
        elif axis == "y":
            g = (p.x, p.z, p.y)
        else:
            g = (p.x, p.y, p.z)
        v.co = G(c[0] + g[0], c[1] + g[1], c[2] + g[2])
    ob = obj_from_bm(name, bm, mat)
    if bev > 0:
        bevel(ob, bev, 2, 30.0)
    return ob


def blob(name, c, s, mat, subdiv=2):
    """Smooth ellipsoid (scooter cowls, seats, tanks, lamps)."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    for v in bm.verts:
        p = v.co
        v.co = G(c[0] + p.x * s[0], c[1] + p.z * s[1], c[2] - p.y * s[2])
    return obj_from_bm(name, bm, mat)


def tube(name, pts, r, mat, sides=6):
    """Tube through Godot points (frames, bars, pillars)."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = max(0, sides // 4 - 1)
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (*G(*p), 1.0)
    ob = link(bpy.data.objects.new(name, cu))
    ob.data.materials.append(bpy.data.materials[mat])
    return ob


def arch_cut(ob, wheels, r, width):
    """Boolean out a wheel arch round each wheel centre (x, y, z)."""
    for i, w in enumerate(wheels):
        cutter = cyl("cut%d" % i, w, r, width, "x", "dark", segs=20)
        m = ob.modifiers.new("arch%d" % i, "BOOLEAN")
        m.operation = "DIFFERENCE"
        m.solver = "EXACT"
        m.object = cutter
        cutter.hide_render = True
        cutter["cutter"] = True


def wheel(name, c, r, w, rim_r=0.6, segs=14):
    """Tyre with a rounded shoulder, recessed rim and hub."""
    t = cyl(name + "_tyre", c, r, w, "x", "tyre", segs=segs, bev=min(r * 0.3, w * 0.45))
    side = 1.0 if c[0] >= 0 else -1.0
    rim = cyl(name + "_rim", (c[0] + side * w * 0.06, c[1], c[2]), r * rim_r, w * 0.95, "x", "rim", segs=segs)
    hub = cyl(name + "_hub", (c[0] + side * w * 0.12, c[1], c[2]), r * 0.18, w * 0.95, "x", "chrome", segs=8)
    return [t, rim, hub]


def lamp(name, c, r, face, mat="light", depth=0.06):
    """Round lamp facing 'front' (-z) or 'back' (+z)."""
    z = c[2] + (-depth * 0.3 if face == "front" else depth * 0.3)
    return cyl(name, (c[0], c[1], z), r, depth, "z", mat, segs=12)


def set_face_mats(ob, rule):
    """Re-material faces of a mesh object: rule(centre, normal) -> name or None."""
    for name in MATS:
        if name not in [m.name for m in ob.data.materials]:
            ob.data.materials.append(bpy.data.materials[name])
    names = [m.name for m in ob.data.materials]
    for f in ob.data.polygons:
        c = f.center
        n = f.normal
        gc = (c.x, c.z, -c.y)
        gn = (n.x, n.z, -n.y)
        res = rule(gc, gn)
        if res:
            f.material_index = names.index(res)


# ------------------------------------------------------------- finishing

def finish(kind, out_dir, ground=True):
    """Apply modifiers, join, smooth by angle, bake AO, export JSON."""
    scene = bpy.context.scene
    deps = bpy.context.evaluated_depsgraph_get()
    obs = [o for o in scene.objects if not o.get("cutter")]
    cutters = [o for o in scene.objects if o.get("cutter")]
    meshes = []
    for o in obs:
        ev = o.evaluated_get(deps)
        me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=False, depsgraph=deps)
        mo = link(bpy.data.objects.new(o.name + "_m", me))
        mo.matrix_world = o.matrix_world
        meshes.append(mo)
    for o in obs + cutters:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # unify material slots by name
    names = [m.name.split(".")[0] for m in ob.data.materials]
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.set_sharpness_by_angle(angle=math.radians(42.0))
    bpy.ops.object.mode_set(mode="OBJECT")

    # bake AO into a corner colour attribute
    if ground:
        bpy.ops.mesh.primitive_plane_add(size=30.0, location=(0, 0, -0.002))
        plane = bpy.context.view_layer.objects.active
        plane.data.materials.append(bpy.data.materials["dark"])
    attr = ob.data.color_attributes.new("ao", "BYTE_COLOR", "CORNER")
    ob.data.color_attributes.active_color = attr
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    if ground:
        bpy.data.objects.remove(plane, do_unlink=True)

    me = ob.data
    normals = me.corner_normals
    ao = me.color_attributes["ao"].data
    parts = {}
    for tri in me.polygons:
        mat = names[tri.material_index] if tri.material_index < len(names) else "paint"
        part = parts.setdefault(mat, {"mat": mat, "v": [], "n": [], "ao": [], "i": [], "_map": {}})
        idx = []
        for li in tri.loop_indices:
            vi = me.loops[li].vertex_index
            co = me.vertices[vi].co
            n = normals[li].vector
            a = ao[li].color[0]
            key = (vi, round(n.x, 3), round(n.y, 3), round(n.z, 3))
            k = part["_map"].get(key)
            if k is None:
                k = len(part["v"]) // 3
                part["_map"][key] = k
                part["v"] += [round(co.x, 4), round(co.z, 4), round(-co.y, 4)]
                part["n"] += [round(n.x, 3), round(n.z, 3), round(-n.y, 3)]
                part["ao"].append(round(min(1.0, a * 1.15), 3))
            idx.append(k)
        part["i"] += [idx[0], idx[2], idx[1]]   # Blender CCW -> Godot clockwise
    out = {"parts": [], "tris": 0}
    for p in parts.values():
        del p["_map"]
        out["parts"].append(p)
        out["tris"] += len(p["i"]) // 3
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, kind + ".json"), "w") as f:
        json.dump(out, f, separators=(",", ":"))
    print(kind, out["tris"], "tris", {p["mat"]: len(p["i"]) // 3 for p in out["parts"]})


# ------------------------------------------------------------------ models

def sedan_cabin(name, pts, width, roof_mat="paint", pillar_mat="paint", taper=0.86):
    """Greenhouse: glass all round, painted roof, pillars as tubes."""
    top = max(y for _, y in pts)
    base = min(y for _, y in pts)
    cab = profile(name, pts, width, "glass", bev=0.05, segs=2, taper=(base, taper, top))
    set_face_mats(cab, lambda c, n: roof_mat if n[1] > 0.75 else None)
    # pillars along the four slanted / vertical edges of the profile, both sides
    hw = width * 0.5
    for side in (-1, 1):
        for a, b in zip(pts, pts[1:]):
            if abs(a[1] - b[1]) < 0.05:
                continue
            xa = side * hw * (1.0 - (1.0 - taper) * (a[1] - base) / (top - base)) * 0.985
            xb = side * hw * (1.0 - (1.0 - taper) * (b[1] - base) / (top - base)) * 0.985
            tube("%s_p%d" % (name, side), [(xa, a[1], a[0]), (xb, b[1], b[0])], 0.045, pillar_mat)
        # B-pillar in the middle of the side glass
        zm = (pts[1][0] + pts[2][0]) * 0.5 + 0.05
        tube("%s_b%d" % (name, side), [(side * hw * 0.99, base, zm), (side * hw * taper * 0.99, top, zm)], 0.04, pillar_mat)
    return cab


def taxi(body_only):
    """Rounded 1960s three-box sedan, black body and yellow roof (invented make)."""
    wz, wy, r, ht = 1.3, 0.32, 0.32, 0.72
    body = profile("body", [(-2.02, 0.26), (-2.06, 0.6), (-1.96, 0.84), (-0.72, 0.9), (1.05, 0.9),
                            (1.9, 0.86), (2.04, 0.62), (2.0, 0.26)], 1.58, "paint", bev=0.1, segs=3)
    arch_cut(body, [(0, wy, -wz), (0, wy, wz)], r + 0.05, 2.0)
    # bonnet and boot crowns, a little rounder than the body
    sedan_cabin("cab", [(-0.72, 0.9), (-0.2, 1.42), (0.92, 1.44), (1.38, 0.9)], 1.42, "paint2", "paint")
    for x in (-0.52, 0.52):
        lamp("head%s" % x, (x, 0.7, -2.06), 0.09, "front")
        cyl("ring%s" % x, (x, 0.7, -2.05), 0.11, 0.04, "z", "chrome", segs=12)
        rbox("tail%s" % x, (x * 1.15, 0.72, 2.02), (0.18, 0.12, 0.05), "tail", 0.02)
    rbox("grille", (0, 0.66, -2.06), (0.62, 0.18, 0.04), "dark", 0.02)
    rbox("bumper_f", (0, 0.4, -2.12), (1.62, 0.1, 0.1), "chrome", 0.04)
    rbox("bumper_r", (0, 0.4, 2.1), (1.62, 0.1, 0.1), "chrome", 0.04)
    rbox("plate_f", (0, 0.5, -2.15), (0.4, 0.1, 0.02), "plate", 0.0)
    rbox("plate_r", (0, 0.55, 2.13), (0.4, 0.1, 0.02), "plate", 0.0)
    for x in (-0.8, 0.8):
        rbox("mirror%s" % x, (x, 1.02, -0.6), (0.08, 0.06, 0.04), "chrome", 0.015)
    rbox("meter", (-0.82, 0.96, -0.85), (0.06, 0.12, 0.08), "dark", 0.01)   # flag meter on the wing
    steering(0.36, 0.98, -0.52)
    if not body_only:
        for z in (-wz, wz):
            for x in (-ht, ht):
                wheel("w%s%s" % (x, z), (x, wy, z), r, 0.2)


def hatch(body_only):
    """Small modern hatchback: one soft box, steep tail."""
    wz_f, wz_r, wy, r, ht = 1.15, 1.15, 0.3, 0.3, 0.68
    body = profile("body", [(-1.84, 0.26), (-1.9, 0.55), (-1.78, 0.78), (-0.95, 0.94), (1.62, 0.98),
                            (1.84, 0.86), (1.86, 0.26)], 1.62, "paint", bev=0.14, segs=3)
    arch_cut(body, [(0, wy, -wz_f), (0, wy, wz_r)], r + 0.05, 2.0)
    sedan_cabin("cab", [(-0.95, 0.94), (-0.12, 1.46), (1.38, 1.48), (1.76, 1.0)], 1.48, "paint", "paint", 0.84)
    for x in (-0.58, 0.58):
        blob("head%s" % x, (x, 0.78, -1.82), (0.2, 0.07, 0.06), "light", 1)
        rbox("tail%s" % x, (x, 0.95, 1.84), (0.2, 0.2, 0.05), "tail", 0.03)
    rbox("grille", (0, 0.6, -1.9), (0.8, 0.14, 0.04), "dark", 0.03)
    rbox("bumper_f", (0, 0.38, -1.88), (1.6, 0.18, 0.14), "dark", 0.06)
    rbox("bumper_r", (0, 0.4, 1.86), (1.6, 0.18, 0.12), "dark", 0.06)
    rbox("plate_f", (0, 0.42, -1.96), (0.4, 0.1, 0.02), "plate", 0.0)
    rbox("plate_r", (0, 0.68, 1.88), (0.4, 0.1, 0.02), "plate", 0.0)
    for x in (-0.84, 0.84):
        rbox("mirror%s" % x, (x, 1.02, -0.78), (0.1, 0.08, 0.06), "paint", 0.02)
    steering(0.36, 1.0, -0.62)
    if not body_only:
        for z in (-wz_f, wz_r):
            for x in (-ht, ht):
                wheel("w%s%s" % (x, z), (x, wy, z), r, 0.2)


def bus():
    """Red double-decker, invented operator: soft box, two glass bands."""
    body = profile("body", [(-5.2, 0.3), (-5.25, 2.2), (-5.2, 4.1), (-4.95, 4.3), (4.95, 4.3), (5.2, 4.1),
                            (5.25, 0.3)], 2.5, "paint", bev=0.18, segs=3)
    arch_cut(body, [(0, 0.5, -3.6), (0, 0.5, 2.9)], 0.58, 3.0)
    for y0, y1 in ((1.35, 2.05), (2.75, 3.75)):
        profile("band%s" % y0, [(-5.27, y0), (-5.27, y1), (5.27, y1), (5.27, y0)], 2.53, "glass", bev=0.12, segs=2)
    rbox("skirt", (0, 0.42, 0), (2.52, 0.24, 10.3), "dark", 0.08)
    rbox("dest", (0, 2.45, -5.27), (1.6, 0.26, 0.04), "light", 0.02)
    for x in (-0.95, 0.95):
        lamp("head%s" % x, (x, 0.75, -5.28), 0.12, "front")
        rbox("tail%s" % x, (x, 0.9, 5.27), (0.2, 0.35, 0.05), "tail", 0.03)
    rbox("bumper_f", (0, 0.45, -5.3), (2.4, 0.22, 0.12), "dark", 0.06)
    for z in (-3.6, 2.9):
        for x in (-1.0, 1.0):
            wheel("w%s%s" % (x, z), (x, 0.5, z), 0.5, 0.32)


def auto(body_only):
    """Three-wheeler: green tub, yellow cowl and panels, black rexine hood
    curving over driver and passengers, single front wheel."""
    # rear passenger tub
    tub = profile("tub", [(-0.35, 0.3), (1.22, 0.3), (1.3, 0.52), (1.24, 0.82), (-0.2, 0.82), (-0.42, 0.55)],
                  1.32, "paint", bev=0.1, segs=3)
    arch_cut(tub, [(0, 0.24, 0.78)], 0.3, 2.0)
    # yellow upper rim of the tub and rear panel
    profile("stripe", [(-0.3, 0.62), (1.27, 0.62), (1.27, 0.72), (-0.3, 0.72)], 1.35, "paint2", bev=0.02, segs=1)
    # front cowl: narrow nose tapering up to the windscreen
    profile("cowl", [(-1.32, 0.3), (-1.42, 0.62), (-1.3, 1.02), (-0.95, 1.12), (-0.45, 1.0), (-0.35, 0.3)],
            0.74, "paint2", bev=0.12, segs=3, taper=(0.7, 0.85, 1.12))
    profile("cowl_low", [(-1.3, 0.3), (-1.36, 0.55), (-0.38, 0.55), (-0.38, 0.3)], 0.9, "paint", bev=0.08, segs=2)
    # windscreen and its frame
    profile("screen", [(-1.02, 1.1), (-0.92, 1.62), (-0.86, 1.62), (-0.96, 1.1)], 1.12, "glass", bev=0.0)
    # rexine hood: curved shell from the windscreen top over the back
    outer = [(-1.0, 1.64), (-0.6, 1.72), (0.2, 1.76), (0.85, 1.72), (1.2, 1.58), (1.34, 1.32), (1.38, 0.92)]
    inner = [(z - 0.07, y - 0.08) for z, y in reversed(outer)]
    hood = profile("hood", outer + inner, 1.46, "canopy", bev=0.04, segs=2, taper=(1.5, 0.94, 1.76))
    # side curtains of the hood over the rear passenger opening
    for x in (-0.71, 0.71):
        profile("flap%s" % x, [(0.45, 1.66), (1.28, 1.6), (1.36, 0.9), (0.95, 0.9), (0.95, 1.3), (0.45, 1.36)],
                0.03, "canopy", bev=0.0, x0=x)
    # roof frame poles and side rails
    for x in (-0.68, 0.68):
        tube("pole_f%s" % x, [(x * 0.82, 1.08, -0.95), (x, 1.64, -0.9)], 0.02, "dark")
        tube("pole_m%s" % x, [(x, 0.86, 0.15), (x, 1.68, 0.15)], 0.022, "dark")
        tube("rail%s" % x, [(x, 1.02, -0.2), (x, 1.02, 0.25)], 0.018, "chrome")
    # passenger bench and driver seat
    rbox("bench", (0, 0.92, 0.85), (1.12, 0.14, 0.42), "seat", 0.05)
    rbox("bench_back", (0, 1.2, 1.12), (1.12, 0.42, 0.1), "seat", 0.04)
    rbox("driver_seat", (0, 0.74, -0.25), (0.56, 0.1, 0.32), "seat", 0.04)
    # handlebar and headlamp
    tube("bar", [(-0.34, 1.12, -0.82), (-0.2, 1.16, -0.92), (0.2, 1.16, -0.92), (0.34, 1.12, -0.82)], 0.022, "dark")
    lamp("head", (0, 0.92, -1.42), 0.09, "front")
    cyl("head_ring", (0, 0.92, -1.41), 0.11, 0.05, "z", "chrome", segs=12)
    for x in (-0.18, 0.18):
        lamp("ind%s" % x, (x, 1.04, -1.33), 0.03, "front", "paint2")
    for x in (-0.56, 0.56):
        rbox("tail%s" % x, (x, 0.62, 1.31), (0.1, 0.1, 0.04), "tail", 0.02)
    rbox("plate_r", (0, 0.5, 1.32), (0.36, 0.1, 0.02), "plate", 0.0)
    rbox("plate_f", (0, 0.42, -1.4), (0.26, 0.08, 0.02), "plate", 0.0)
    # front fork and mudguard
    tube("fork", [(0, 0.98, -1.2), (0, 0.24, -1.12)], 0.03, "dark")
    profile("guard", [(-1.4, 0.38), (-1.3, 0.52), (-1.0, 0.52), (-0.92, 0.38)], 0.16, "paint", bev=0.03, segs=2)
    if not body_only:
        wheel("wf", (0, 0.24, -1.12), 0.24, 0.14)
        for x in (-0.6, 0.6):
            wheel("wr%s" % x, (x, 0.24, 0.78), 0.24, 0.14)


def scooter():
    """Step-through scooter: apron, floorboard, round rear cowl, wide seat."""
    profile("floor", [(-0.32, 0.26), (0.28, 0.26), (0.32, 0.34), (-0.3, 0.34)], 0.36, "dark", bev=0.03, segs=2)
    # front apron (shield) with a bulge, and the leg shield behind
    profile("apron", [(-0.62, 0.22), (-0.72, 0.6), (-0.66, 1.05), (-0.52, 1.08), (-0.42, 0.62), (-0.36, 0.26)],
            0.46, "paint", bev=0.07, segs=3, taper=(0.8, 0.7, 1.08))
    blob("cowl", (0, 0.56, 0.45), (0.2, 0.2, 0.42), "paint", 2)
    blob("seat", (0, 0.77, 0.32), (0.16, 0.06, 0.38), "seat", 2)
    rbox("seat_base", (0, 0.7, 0.32), (0.3, 0.06, 0.66), "dark", 0.03)
    blob("guard_f", (0, 0.36, -0.62), (0.1, 0.08, 0.2), "paint", 1)
    tube("stem", [(0, 0.95, -0.6), (0, 0.23, -0.62)], 0.03, "chrome")
    blob("head_cowl", (0, 1.06, -0.62), (0.16, 0.08, 0.1), "paint", 1)
    tube("bar", [(-0.34, 1.07, -0.52), (-0.16, 1.09, -0.6), (0.16, 1.09, -0.6), (0.34, 1.07, -0.52)], 0.018, "dark")
    for x in (-0.34, 0.34):
        tube("grip%s" % x, [(x, 1.07, -0.52), (x * 1.18, 1.07, -0.5)], 0.024, "seat")
        rbox("mirror%s" % x, (x * 0.8, 1.32, -0.6), (0.08, 0.06, 0.03), "chrome", 0.01)
        tube("mstem%s" % x, [(x * 0.6, 1.1, -0.58), (x * 0.8, 1.3, -0.6)], 0.008, "chrome")
    lamp("head", (0, 1.06, -0.73), 0.06, "front")
    rbox("tail", (0, 0.62, 0.87), (0.14, 0.05, 0.04), "tail", 0.015)
    rbox("plate_r", (0, 0.5, 0.88), (0.18, 0.1, 0.02), "plate", 0.0)
    cyl("exhaust", (0.16, 0.24, 0.45), 0.035, 0.36, "z", "chrome", segs=8)


def motorbike(with_wheels):
    """Commuter motorbike: tank, flat seat, engine block, fork, exhaust."""
    blob("tank", (0, 0.86, -0.25), (0.15, 0.1, 0.27), "paint", 2)
    blob("seat", (0, 0.82, 0.25), (0.13, 0.05, 0.32), "seat", 2)
    blob("tailpanel", (0, 0.72, 0.42), (0.11, 0.08, 0.26), "paint", 1)
    rbox("engine", (0, 0.42, -0.12), (0.26, 0.26, 0.36), "dark", 0.06)
    cyl("cyl_head", (0, 0.6, -0.28), 0.09, 0.22, "x", "chrome", segs=10)
    tube("frame", [(0, 0.82, -0.52), (0, 0.48, -0.36), (0, 0.32, 0.05), (0, 0.7, 0.6)], 0.025, "dark")
    tube("fork", [(0, 0.98, -0.6), (0, 0.3, -0.7)], 0.026, "chrome")
    blob("guard_f", (0, 0.5, -0.7), (0.07, 0.05, 0.2), "paint", 1)
    blob("head", (0, 0.98, -0.66), (0.1, 0.1, 0.08), "dark", 1)
    lamp("lamp", (0, 0.98, -0.73), 0.07, "front")
    tube("bar", [(-0.36, 1.04, -0.46), (-0.18, 1.04, -0.56), (0.18, 1.04, -0.56), (0.36, 1.04, -0.46)], 0.016, "chrome")
    for x in (-0.36, 0.36):
        tube("grip%s" % x, [(x, 1.04, -0.46), (x * 1.16, 1.04, -0.44)], 0.022, "seat")
        tube("peg%s" % x, [(x * 0.35, 0.32, 0.02), (x * 0.68, 0.32, 0.02)], 0.015, "dark")
    tube("exhaust", [(0.12, 0.34, -0.2), (0.16, 0.3, 0.1), (0.17, 0.38, 0.62)], 0.035, "chrome")
    rbox("tail", (0, 0.72, 0.68), (0.1, 0.05, 0.04), "tail", 0.015)
    rbox("plate_r", (0, 0.6, 0.7), (0.18, 0.1, 0.02), "plate", 0.0)
    tube("swing", [(0, 0.34, 0.08), (0.08, 0.3, 0.7)], 0.022, "dark")
    if with_wheels:
        wheel("wf", (0, 0.3, -0.7), 0.3, 0.1, 0.82)
        wheel("wr", (0, 0.3, 0.7), 0.3, 0.11, 0.82)


def tempo(with_wheels):
    """Small delivery tempo: rounded cab, open bed with a tarp."""
    profile("cab", [(-2.12, 0.5), (-2.18, 1.0), (-2.08, 1.78), (-1.95, 2.02), (-1.0, 2.04), (-0.95, 0.5)],
            1.66, "paint", bev=0.12, segs=3)
    profile("screen", [(-2.2, 1.18), (-2.11, 1.8), (-2.05, 1.8), (-2.14, 1.18)], 1.42, "glass", bev=0.0)
    for x in (-0.835, 0.835):
        profile("side_glass%s" % x, [(-1.9, 1.3), (-1.85, 1.85), (-1.15, 1.85), (-1.15, 1.3)], 0.02, "glass",
                bev=0.0, x0=x)
    rbox("chassis", (0, 0.55, 0.2), (1.5, 0.18, 4.3), "dark", 0.04)
    profile("bed", [(-0.9, 0.62), (2.15, 0.62), (2.15, 1.18), (-0.9, 1.18)], 1.72, "paint2", bev=0.04, segs=2)
    profile("tarp", [(-0.85, 1.12), (-0.85, 1.85), (-0.6, 2.05), (1.9, 2.05), (2.1, 1.85), (2.1, 1.12)],
            1.62, "canopy", bev=0.1, segs=2)
    arch_cut(bpy.data.objects["cab"], [(0, 0.36, -1.5)], 0.42, 2.0)
    for x in (-0.62, 0.62):
        lamp("head%s" % x, (x, 0.92, -2.18), 0.09, "front")
        rbox("tail%s" % x, (x, 0.8, 2.17), (0.14, 0.12, 0.04), "tail", 0.02)
    rbox("grille", (0, 0.85, -2.18), (0.7, 0.24, 0.04), "dark", 0.03)
    rbox("bumper_f", (0, 0.55, -2.2), (1.6, 0.14, 0.1), "dark", 0.05)
    rbox("plate_f", (0, 0.58, -2.26), (0.4, 0.1, 0.02), "plate", 0.0)
    rbox("plate_r", (0, 0.75, 2.17), (0.4, 0.1, 0.02), "plate", 0.0)
    for x in (-0.92, 0.92):
        rbox("mirror%s" % x, (x, 1.55, -1.95), (0.06, 0.16, 0.08), "dark", 0.02)
    steering(0.42, 1.35, -1.78)
    if with_wheels:
        for z in (-1.5, 1.5):
            for x in (-0.8, 0.8):
                wheel("w%s%s" % (x, z), (x, 0.36, z), 0.36, 0.22)


def steering(x, y, z, tilt=0.45, r=0.17):
    """Steering wheel ring and column for right-hand drive cabins."""
    pts = []
    for i in range(13):
        a = math.tau * i / 12
        pts.append((x + r * math.cos(a), y + r * math.sin(a) * math.cos(tilt), z - r * math.sin(a) * math.sin(tilt)))
    tube("steer_ring", pts, 0.018, "dark")
    tube("steer_col", [(x, y, z), (x, y - 0.25, z - 0.3)], 0.02, "dark")


def police_jeep(with_wheels):
    """Boxy patrol jeep (generic): high flat bonnet, hard top, bull bar,
    spare wheel on the tailgate. White with a blue band."""
    wz, wy, r, ht = 1.3, 0.33, 0.33, 0.72
    body = profile("body", [(-1.98, 0.42), (-2.0, 0.98), (-1.9, 1.08), (-0.75, 1.1), (1.95, 1.1), (2.0, 0.98),
                            (2.0, 0.42)], 1.66, "paint", bev=0.07, segs=2)
    arch_cut(body, [(0, wy, -wz), (0, wy, wz)], r + 0.07, 2.2)
    profile("band", [(-2.01, 0.72), (2.01, 0.72), (2.01, 0.86), (-2.01, 0.86)], 1.68, "paint2", bev=0.02, segs=1)
    sedan_cabin("cab", [(-0.75, 1.1), (-0.45, 1.86), (1.9, 1.88), (1.95, 1.1)], 1.6, "paint", "paint", 0.95)
    rbox("grille", (0, 0.86, -2.02), (1.0, 0.3, 0.04), "dark", 0.03)
    for x in (-0.6, 0.6):
        lamp("head%s" % x, (x, 0.88, -2.03), 0.1, "front")
        rbox("tail%s" % x, (x * 1.2, 0.85, 2.02), (0.12, 0.22, 0.04), "tail", 0.02)
    tube("bullbar", [(-0.7, 0.45, -2.12), (-0.7, 0.9, -2.14), (0.7, 0.9, -2.14), (0.7, 0.45, -2.12)], 0.03, "dark")
    rbox("bumper_f", (0, 0.5, -2.06), (1.7, 0.14, 0.12), "dark", 0.04)
    rbox("bumper_r", (0, 0.5, 2.06), (1.7, 0.14, 0.12), "dark", 0.04)
    rbox("plate_f", (0, 0.62, -2.14), (0.4, 0.1, 0.02), "plate", 0.0)
    wheel("spare", (0, 1.2, 2.14), 0.32, 0.2)
    for x in (-0.9, 0.9):
        rbox("mirror%s" % x, (x, 1.3, -0.72), (0.08, 0.14, 0.06), "dark", 0.02)
    rbox("light_base", (0, 1.92, -0.2), (0.9, 0.06, 0.24), "dark", 0.02)   # PoliceLights sits here
    steering(0.38, 1.15, -0.55)
    if with_wheels:
        for z in (-wz, wz):
            for x in (-ht, ht):
                wheel("w%s%s" % (x, z), (x, wy, z), r, 0.24)


def wheel_unit():
    """Unit wheel (radius 1, width 1 along x) for vehicles that spin their own."""
    wheel("w", (0, 0, 0), 1.0, 1.0, 0.62, segs=16)


BUILDS = {
    "taxi": lambda: taxi(False), "taxi_body": lambda: taxi(True),
    "hatch": lambda: hatch(False), "hatch_body": lambda: hatch(True),
    "bus": bus,
    "auto": lambda: auto(False), "auto_body": lambda: auto(True),
    "police_jeep": lambda: police_jeep(True), "police_jeep_body": lambda: police_jeep(False),
    "scooter_body": scooter,
    "motorbike": lambda: motorbike(True), "motorbike_body": lambda: motorbike(False),
    "tempo": lambda: tempo(True), "tempo_body": lambda: tempo(False),
    "wheel": wheel_unit,
}


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    only = sys.argv[2:]
    out_dir = os.path.join(root, "art", "vehicles")
    for kind, fn in BUILDS.items():
        if only and kind not in only:
            continue
        clear()
        fn()
        finish(kind, out_dir, ground=kind != "wheel")


if __name__ == "__main__":
    main()
