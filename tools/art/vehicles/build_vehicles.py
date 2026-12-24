#!/usr/bin/env python3
"""Detailed rounded vehicle models for Seven Islands, built in headless Blender.

    pip install bpy==5.3.1
    python3 tools/art/vehicles/build_vehicles.py <repo root> [kinds...]

Every vehicle starts from a few soft shapes (side profiles extruded across
the width and bevelled, wheel arches cut with booleans, the cabin hollowed out
so the interior shows through see-through glass) and then gets the small
stuff: shut lines, handles, hinges, wipers, gutters, badges and number plates
as geometry (vlib's stroke font), grille slats, chrome trim, seals, interiors
with dashboards, seats and a garlanded mirror, treaded tyres and proper rims.
Ambient occlusion is baked into the vertex colours with Cycles (a ground plane
under each vehicle darkens the sills and the wheel wells). Output
art/vehicles/<kind>.json.gz (gzipped JSON):

    {"parts": [{"mat": name, "v": [x,y,z,...], "n": [...], "ao": [...], "i": [...]}],
     "tris": n}

in Godot space (+Y up, front faces -Z, origin on the ground, clockwise
fronts). Materials are names (vlib.MATS); VehicleMeshes colours and finishes
them per kind and variant. Makes, badges, operators and slogans are invented
(the game's own names: Pankhudi, Gilli, Rikku, Hawa, Daudh, Bail, SITC).
"""
import gzip
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402  (bpy first: it sets up bmesh)
import bmesh  # noqa: E402

import vlib  # noqa: E402
from vlib import (G, arc, arch_cut, blob, boolean, clear, cyl, front_plane, lamp, link, mirror_garland,  # noqa: E402,F401
                  plate, profile, quads, rbox, rear_plane, rect_poly, ring, rrect, seam, set_face_mats,
                  side_plane, side_u, steering, strokes, tbox, text, text_width, top_plane, tube, uvsphere,
                  wheel, lathe, disc_poly, Plane, tyre, rim)

# ------------------------------------------------------------- finishing

def finish(kind, out_dir, ground=True):
    """Apply modifiers, join, smooth by angle, bake AO, export JSON."""
    scene = bpy.context.scene
    deps = bpy.context.evaluated_depsgraph_get()
    obs = [o for o in scene.objects if not o.get("cutter")]
    cutters = [o for o in scene.objects if o.get("cutter")]
    meshes = []
    stats = {}
    for o in obs:
        ev = o.evaluated_get(deps)
        me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=False, depsgraph=deps)
        key = o.name.rstrip("0123456789.-_")[:10]
        stats[key] = stats.get(key, 0) + sum(len(p.vertices) - 2 for p in me.polygons)
        mo = link(bpy.data.objects.new(o.name + "_m", me))
        mo.matrix_world = o.matrix_world
        meshes.append(mo)
    if os.environ.get("VSTATS"):
        print(kind, sorted(stats.items(), key=lambda kv: -kv[1])[:45])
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
    # gzip with a fixed timestamp, so a rebuild of an unchanged model is byte-identical
    raw = json.dumps(out, separators=(",", ":")).encode()
    with open(os.path.join(out_dir, kind + ".json.gz"), "wb") as f:
        with gzip.GzipFile(fileobj=f, mode="wb", mtime=0, filename="") as g:
            g.write(raw)
    old = os.path.join(out_dir, kind + ".json")
    if os.path.exists(old):
        os.remove(old)
    print(kind, out["tris"], "tris", {p["mat"]: len(p["i"]) // 3 for p in out["parts"]})


# ------------------------------------------------------------------ models


# ------------------------------------------------------------ car parts

def hollow(ob, z0, z1, hw_in, y_floor, y_top=3.0):
    """Cut the cabin well out of a body profile (walls hw_in in from the
    centre line, floor at y_floor): the interior shows through the glass."""
    c = rbox("well", (0, (y_floor + y_top) * 0.5, (z0 + z1) * 0.5), (hw_in * 2, y_top - y_floor, z1 - z0),
             "interior", 0.0)
    boolean(ob, c)


def greenhouse(name, pts, width, taper, roof_mat="paint", pillar_mat="paint", bz=None, quarter=True,
               gutter_mat="chrome", belt_mat="chrome", pillar_r=0.034):
    """Glass cabin on four points [(z, y)]: windscreen base, windscreen top,
    rear screen top, rear screen base. Open floor, painted roof slab, A, B and
    C pillars, rubber seals round the screens, chrome belt and drip
    mouldings, rain gutters, quarter-light dividers. Returns xw(y), the half
    width of the glass at height y."""
    (za, base), (zb, top), (zc, top2), (zd, base2) = pts

    def xw(y):
        t = max(0.0, min(1.0, (y - base) / max(1e-4, top - base)))
        return width * 0.5 * (1.0 - (1.0 - taper) * t)
    profile(name, pts, width * 0.985, "glass", bev=0.0, taper=(base, taper, top), skip=(3,))
    wt = width * taper
    profile(name + "_roof", [(zb - 0.05, top - 0.035), (zb + 0.06, top + 0.035), (zc - 0.06, top2 + 0.035),
                             (zc + 0.05, top2 - 0.035)], wt + 0.05, roof_mat, bev=0.03, segs=2)
    # roof lining seen from inside
    rbox(name + "_lining", (0, (top + top2) * 0.5 - 0.045, (zb + zc) * 0.5), (wt - 0.04, 0.012, zc - zb - 0.06),
         "interior", 0.0)
    for s in (-1, 1):
        tube(name + "_a%d" % s, [(s * xw(base) * 0.995, base, za), (s * xw(top) * 0.995, top, zb)], pillar_r, pillar_mat)
        tube(name + "_c%d" % s, [(s * xw(top) * 0.995, top2, zc), (s * xw(base) * 0.995, base2, zd)], pillar_r * 1.2,
             pillar_mat)
        if bz is not None:
            tube(name + "_b%d" % s, [(s * xw(base) * 0.995, base, bz), (s * xw(top) * 0.995, top, bz - 0.04)],
                 pillar_r * 0.85, pillar_mat)
        # belt moulding and drip rail
        tube(name + "_belt%d" % s, [(s * (xw(base) + 0.004), base + 0.012, za + 0.02),
                                    (s * (xw(base) + 0.004), base2 + 0.012, zd - 0.02)], 0.011, belt_mat, 4)
        tube(name + "_drip%d" % s, [(s * (wt * 0.5 + 0.03), top - 0.03, zb - 0.02),
                                    (s * (wt * 0.5 + 0.03), top2 - 0.03, zc + 0.02)], 0.012, gutter_mat, 4)
        if quarter:
            f = 0.55
            tube(name + "_q%d" % s, [(s * xw(base) * 0.99, base + 0.01, za + 0.3),
                                     (s * xw(base + (top - base) * f) * 0.99, base + (top - base) * f,
                                      za + (zb - za) * f)], 0.009, belt_mat, 4)
    # rubber seals round the windscreen and the rear screen
    for tag, (z0, y0), (z1, y1) in (("ws", (za, base), (zb, top)), ("rs", (zd, base2), (zc, top2))):
        tube(name + "_" + tag, [(-xw(y0) * 0.96, y0 + 0.012, z0), (xw(y0) * 0.96, y0 + 0.012, z0),
                                (xw(y1) * 0.96, y1 - 0.012, z1), (-xw(y1) * 0.96, y1 - 0.012, z1)],
             0.012, "rubber", 4, cyclic=True)
    return xw


def side_lines(hw, zs, y0, y1, sill=None):
    """Door shut lines on both flanks: verticals at zs from y0 to y1 (a list
    of (z, y0, y1) overrides), and a sill line."""
    for s in (-1, 1):
        x = s * (hw + 0.0015)
        for z in zs:
            za, ya, yb = (z, y0, y1) if not isinstance(z, tuple) else z
            seam("door%d_%.2f" % (s, za), [(x, ya, za), (x, yb, za + 0.01)])
        if sill:
            seam("sill%d" % s, [(x, sill[0], sill[1]), (x, sill[0], sill[2])])


def top_lines(name, xs, z0, z1, y_at, close_front=False):
    """Shut lines round a bonnet or boot lid: two along the length at +-xs,
    one across at z1 (and z0 when close_front)."""
    n = 6
    for s in (-1, 1):
        seam(name + "%d" % s, [(s * xs, y_at(z0 + (z1 - z0) * k / n) + 0.002, z0 + (z1 - z0) * k / n)
                               for k in range(n + 1)])
    seam(name + "_x1", [(-xs, y_at(z1) + 0.002, z1), (xs, y_at(z1) + 0.002, z1)])
    if close_front:
        seam(name + "_x0", [(-xs, y_at(z0) + 0.002, z0), (xs, y_at(z0) + 0.002, z0)])


def lerp_y(pts):
    """y on a polyline of (z, y) points, for laying lines on a profile top."""
    def f(z):
        for (za, ya), (zb, yb) in zip(pts, pts[1:]):
            if min(za, zb) <= z <= max(za, zb):
                t = (z - za) / (zb - za) if zb != za else 0.0
                return ya + (yb - ya) * t
        return pts[0][1] if z < pts[0][0] else pts[-1][1]
    return f


def handle(name, x, y, z, mat="chrome"):
    s = 1 if x > 0 else -1
    rbox(name, (x + s * 0.012, y, z), (0.022, 0.026, 0.13), mat, 0.01, 1)
    rbox(name + "_lock", (x + s * 0.008, y, z + 0.09), (0.012, 0.022, 0.022), "metal", 0.0)


def hinge(name, x, y, z, mat="chrome"):
    if vlib.lite():
        return
    s = 1 if x > 0 else -1
    cyl(name, (x + s * 0.012, y, z), 0.014, 0.07, "y", mat, 6)


def wipers(base, za, xs, length=0.42, slope=0.6):
    for k, x in enumerate(xs):
        cyl("wpiv%d" % k, (x, base + 0.02, za - 0.03), 0.018, 0.03, "y", "dark", 8)
        dz = length * 0.2
        tube("wiper%d" % k, [(x, base + 0.03, za - 0.02), (x - length, base + 0.03 + dz * slope, za + dz * 0.5)],
             0.008, "dark", 4)
        tube("wblade%d" % k, [(x - 0.04, base + 0.04, za + 0.0), (x - length, base + 0.04 + dz * slope, za + dz * 0.6)],
             0.006, "rubber", 4)


def mud_flap(name, x, z, y_top, w=0.22, h=0.2):
    rbox(name, (x, y_top - h * 0.5, z), (w, h, 0.016), "rubber", 0.004, 1)
    rbox(name + "_r", (x, y_top - h * 0.75, z + 0.009), (w * 0.5, h * 0.12, 0.004), "reflector", 0.0)


def exhaust(name, x, y, z, length=0.26, r=0.028):
    cyl(name, (x, y, z), r, length, "z", "metal", 10)
    ring(name + "_tip", (x, y, z + length * 0.5), r * 1.25, r * 0.8, 0.05, "z", "chrome", 12)
    cyl(name + "_hole", (x, y, z + length * 0.5 + 0.012), r * 0.8, 0.01, "z", "seam", 10)


def round_lamp(name, x, y, z, r, face="front", ring_mat="chrome", lens="light", hood=True):
    sg = -1 if face == "front" else 1
    lamp(name, (x, y, z), r, face, lens, 0.05, 14)
    ring(name + "_bezel", (x, y, z + sg * 0.012), r * 1.25, r * 0.92, 0.045, "z", ring_mat, 16)
    cyl(name + "_dot", (x, y, z + sg * 0.03), r * 0.3, 0.01, "z", "chrome", 8)
    if hood:
        cyl(name + "_pod", (x, y, z - sg * 0.04), r * 1.3, 0.08, "z", "paint", 14)


def grille_slats(name, cx, cy, z, w, h, n, mat="chrome", r=0.008, face="front", surround=True):
    sg = -1 if face == "front" else 1
    rbox(name + "_back", (cx, cy, z - sg * 0.01), (w, h, 0.03), "seam", 0.01, 1)
    for k in range(n):
        y = cy - h * 0.42 + h * 0.84 * k / max(1, n - 1)
        tube(name + "_s%d" % k, [(cx - w * 0.48, y, z + sg * 0.008), (cx + w * 0.48, y, z + sg * 0.008)], r, mat, 4)
    if surround:
        tube(name + "_sur", [(cx - w * 0.5, cy - h * 0.5, z + sg * 0.01), (cx + w * 0.5, cy - h * 0.5, z + sg * 0.01),
                             (cx + w * 0.5, cy + h * 0.5, z + sg * 0.01), (cx - w * 0.5, cy + h * 0.5, z + sg * 0.01)],
             r * 1.4, "chrome", 4, cyclic=True)


def car_plate(name, z, y, face, txt, w=0.4, h=0.11, two_rows=False):
    pl = front_plane(z, y) if face == "front" else rear_plane(z, y)
    if two_rows:
        a, b = txt.split("|")
        plate(name, pl, w, h, "", rows=[(a, h * 0.32, h * 0.2), (b, h * 0.36, -h * 0.2)])
    else:
        plate(name, pl, w, h, txt.replace("|", " "))
    # two fixing screws
    for sx in (-1, 1):
        q = pl.p(sx * w * 0.42, h * 0.32, 0.014)
        cyl(name + "_scr%d" % sx, q, 0.007, 0.006, "z", "chrome", 6)


def wing_mirror(name, x, y, z, mat="chrome", r=0.055, stalk=0.12, door=False):
    s = 1 if x > 0 else -1
    if door:
        rbox(name + "_arm", (x - s * 0.02, y - 0.02, z), (0.08, 0.03, 0.06), "dark", 0.01)
        rbox(name, (x + s * 0.06, y + 0.02, z), (0.17, 0.11, 0.07), mat, 0.03, 2)
        rbox(name + "_glass", (x + s * 0.06, y + 0.02, z + 0.037), (0.15, 0.09, 0.004), "chrome", 0.0)
        return
    tube(name + "_stalk", [(x, y - stalk, z), (x + s * 0.03, y, z)], 0.008, "chrome", 4)
    cyl(name, (x + s * 0.03, y + r * 0.6, z), r, 0.04, "z", mat, 12)
    cyl(name + "_glass", (x + s * 0.03, y + r * 0.6, z + 0.021), r * 0.85, 0.004, "z", "chrome", 12)


def indicator(name, x, y, z, face, w=0.08, h=0.05):
    sg = -1 if face == "front" else (1 if face == "back" else 0)
    if sg:
        rbox(name, (x, y, z + sg * 0.01), (w, h, 0.03), "indicator", 0.012, 1)
    else:
        s = 1 if face == "right" else -1
        rbox(name, (x + s * 0.006, y, z), (0.014, h * 0.6, w), "indicator", 0.005, 1)


def dash(z0, z1, y_top, hw, dx, mat="dash", style="classic"):
    """Dashboard between z0 (windscreen) and z1 (driver side face), dials in
    a hood in front of the driver at x = dx, glovebox, vents or a radio."""
    rbox("dash", (0, y_top - 0.12, (z0 + z1) * 0.5), (hw * 2, 0.24, z1 - z0), mat, 0.04, 2)
    rbox("dash_top", (0, y_top - 0.005, (z0 + z1) * 0.5 - 0.02), (hw * 2 - 0.04, 0.03, z1 - z0), "trim", 0.012, 1)
    rbox("binnacle", (dx, y_top + 0.025, z1 - 0.05), (0.34, 0.07, 0.12), mat, 0.03, 2)
    face = rear_plane(z1 + 0.002)
    for k, ox in enumerate((-0.075, 0.075)):
        c = (dx + ox, y_top - 0.045, z1 + 0.004)
        cyl("dial%d" % k, c, 0.05, 0.008, "z", "decal_white", 12)
        ring("dialr%d" % k, (c[0], c[1], c[2] + 0.004), 0.058, 0.049, 0.012, "z", "chrome", 10)
        tube("needle%d" % k, [(c[0], c[1], c[2] + 0.006), (c[0] - 0.03, c[1] + 0.025, c[2] + 0.006)], 0.003,
             "decal_red", 4)
    strokes("glovebox", face, [rrect(-dx, y_top - 0.1, 0.32, 0.12, 0.02)], 0.006, "seam",
            0.002, closed=True)
    cyl("glove_knob", (-dx + 0.12, y_top - 0.08, z1 + 0.008), 0.012, 0.014, "z", "chrome", 6)
    if style == "classic":
        rbox("radio", (0.0, y_top - 0.11, z1 + 0.006), (0.2, 0.06, 0.012), "chrome", 0.004, 1)
        for k in range(4):
            cyl("radio_k%d" % k, (-0.07 + k * 0.047, y_top - 0.11, z1 + 0.014), 0.01, 0.012, "z", "dark", 6)
    else:
        rbox("screen", (0.0, y_top - 0.07, z1 + 0.008), (0.24, 0.12, 0.01), "decal_dark", 0.005, 1)
        for k, vx in enumerate((-hw + 0.14, -0.2, 0.2, hw - 0.14)):
            ring("vent%d" % k, (vx, y_top - 0.06, z1 + 0.006), 0.045, 0.032, 0.016, "z", "chrome", 12)
            cyl("vent_in%d" % k, (vx, y_top - 0.06, z1 + 0.002), 0.034, 0.01, "z", "seam", 12)


def seat(name, x, z, y_cush, y_floor, w=0.5, d=0.5, back_h=0.56, headrest=True, tilt=0.2, bolster=True):
    """Seat facing -z: cushion (top at y_cush), base, reclined back,
    headrest on posts, piping lines."""
    rbox(name + "_c", (x, y_cush - 0.06, z), (w, 0.12, d), "seat", 0.05, 2)
    rbox(name + "_base", (x, (y_floor + y_cush - 0.12) * 0.5, z + 0.02), (w * 0.8, max(0.02, y_cush - 0.12 - y_floor),
                                                                          d * 0.8), "dark", 0.01, 1)
    zb = z + d * 0.5 - 0.04
    yb = y_cush - 0.02 + back_h * 0.5 * math.cos(tilt)
    zbc = zb + back_h * 0.5 * math.sin(tilt)
    tbox(name + "_b", (x, yb, zbc), (w, back_h, 0.13), "seat", (tilt, 0, 0), 0.05, 2)
    if bolster and w < 0.7:
        for s in (-1, 1):
            tbox(name + "_bo%d" % s, (x + s * (w * 0.5 - 0.03), yb, zbc - 0.04), (0.07, back_h * 0.85, 0.08), "seat",
                 (tilt, 0, 0), 0.03, 1)
    # piping across the cushion
    seam(name + "_pipe", [(x - w * 0.42, y_cush + 0.002, z - d * 0.12), (x + w * 0.42, y_cush + 0.002, z - d * 0.12)],
         0.006, "trim")
    if headrest:
        ytop = y_cush - 0.02 + back_h * math.cos(tilt)
        ztop = zb + back_h * math.sin(tilt)
        nh = 1 if w < 0.7 else 2
        for k in range(nh):
            hx = x if nh == 1 else x + (k - 0.5) * w * 0.5
            for s in (-1, 1):
                tube(name + "_post%d%d" % (k, s), [(hx + s * 0.06, ytop - 0.03, ztop), (hx + s * 0.06, ytop + 0.07, ztop + 0.02)],
                     0.008, "chrome", 4)
            rbox(name + "_head%d" % k, (hx, ytop + 0.12, ztop + 0.03), (0.25, 0.15, 0.09), "seat", 0.04, 2)


def gear_lever(x, y_floor, z, h=0.32):
    rbox("gear_boot", (x, y_floor + 0.04, z), (0.12, 0.08, 0.14), "rubber", 0.03, 1)
    tube("gear_rod", [(x, y_floor + 0.06, z), (x, y_floor + h, z - 0.06)], 0.01, "chrome", 4)
    blob("gear_knob", (x, y_floor + h + 0.02, z - 0.065), (0.03, 0.03, 0.03), "dark", 1)


def door_cards(hw_in, zs, y, mat="trim"):
    for s in (-1, 1):
        for k, (z0, z1) in enumerate(zs):
            rbox("arm%d%d" % (s, k), (s * (hw_in - 0.03), y, (z0 + z1) * 0.5), (0.06, 0.05, (z1 - z0) * 0.7), mat, 0.02, 1)
            rbox("pull%d%d" % (s, k), (s * (hw_in - 0.012), y + 0.09, z0 + (z1 - z0) * 0.25), (0.02, 0.03, 0.08),
                 "chrome", 0.006, 1)
            cyl("winder%d%d" % (s, k), (s * (hw_in - 0.01), y - 0.08, z0 + (z1 - z0) * 0.7), 0.025, 0.012, "x",
                "chrome", 8)


def sun_visors(y, z, xs):
    for k, x in enumerate(xs):
        rbox("visor%d" % k, (x, y, z), (0.42, 0.02, 0.16), "interior", 0.008, 1)


def arch_lip(name, hw, c, r, mat="chrome", a0=-0.12, a1=None):
    a1 = math.pi + 0.12 if a1 is None else a1
    for s in (-1, 1):
        tube(name + "%d" % s, arc((s * (hw + 0.004), c[1], c[2]), r, a0, a1, 6 if vlib.lite() else 12), 0.014, mat, 4)


def spare_z(name, c, r, w, rim_mat="rim", segs=20):
    """Spare wheel facing back (axis z): grooved tyre and a pressed rim."""
    hw = w * 0.5
    loop = [(r * 0.62, -hw * 0.8), (r * 0.8, -hw * 1.02), (r * 0.97, -hw * 0.95), (r, -hw * 0.6), (r * 0.985, -hw * 0.3),
            (r, 0.0), (r * 0.985, hw * 0.3), (r, hw * 0.6), (r * 0.97, hw * 0.95), (r * 0.8, hw * 1.02),
            (r * 0.62, hw * 0.8)]
    lathe(name + "_tyre", loop, c, "tyre", segs, "z")
    lathe(name + "_rim", [(r * 0.63, hw * 0.75), (r * 0.5, hw * 0.55), (r * 0.25, hw * 0.65), (0.0, hw * 0.65),
                          (0.0, -hw * 0.5), (r * 0.63, -hw * 0.5)], c, rim_mat, segs, "z")
    for k in range(5):
        a = math.tau * k / 5
        cyl(name + "_nut%d" % k, (c[0] + r * 0.16 * math.cos(a), c[1] + r * 0.16 * math.sin(a), c[2] + hw * 0.68),
            0.012, 0.02, "z", "chrome", 6)


# ------------------------------------------------------------------ cars

PLATE_TAXI = "SI 07 T 4521"


def taxi(body_only):
    """Rounded 1960s three-box sedan (the invented Pankhudi Deluxe): black
    body, yellow roof, chrome everywhere, roof TAXI sign, flag meter."""
    wz, wy, r, ht = 1.3, 0.32, 0.32, 0.72
    hw = 0.79
    pts = [(-2.02, 0.26), (-2.06, 0.6), (-1.96, 0.84), (-0.72, 0.9), (1.05, 0.9), (1.9, 0.86), (2.04, 0.62),
           (2.0, 0.26)]
    body = profile("body", pts, hw * 2, "paint", bev=0.1, segs=3)
    arch_cut(body, [(0, wy, -wz), (0, wy, wz)], r + 0.05, 2.0)
    hollow(body, -0.66, 1.3, hw - 0.07, 0.36)
    top = lerp_y(pts[2:6])
    xw = greenhouse("cab", [(-0.72, 0.9), (-0.2, 1.42), (0.92, 1.44), (1.38, 0.9)], 1.42, 0.86, "paint2", "paint",
                    bz=0.26)
    # roof sign, lit
    rbox("sign_foot", (0, 1.5, 0.3), (0.3, 0.04, 0.1), "dark", 0.01, 1)
    rbox("sign", (0, 1.6, 0.3), (0.56, 0.15, 0.17), "light", 0.04, 2)
    rbox("sign_cap", (0, 1.69, 0.3), (0.5, 0.03, 0.12), "paint", 0.012, 1)
    text("sign_f", front_plane(0.3 - 0.087, 1.6), "TAXI", 0.075, "decal_dark")
    text("sign_r", rear_plane(0.3 + 0.087, 1.6), "TAXI", 0.075, "decal_dark")
    # bonnet and boot lid shut lines, bonnet ridge and badge
    top_lines("bonnet", 0.66, -1.9, -0.78, top)
    top_lines("boot", 0.66, 1.88, 1.42, top)
    seam("ridge", [(0, top(-1.94) + 0.004, -1.94), (0, top(-0.8) + 0.004, -0.8)], 0.008, "chrome")
    blob("mascot", (0, top(-1.9) + 0.02, -1.9), (0.03, 0.025, 0.06), "chrome", 1)
    # lamps, grille, bumpers with overriders
    for x in (-0.55, 0.55):
        round_lamp("head%.1f" % x, x, 0.68, -2.06, 0.095)
        indicator("ind_f%.1f" % x, x * 1.3, 0.5, -2.05, "front", 0.1, 0.045)
        rbox("tail%.1f" % x, (x * 1.2, 0.72, 2.03), (0.2, 0.13, 0.05), "tail", 0.025)
        tube("tail_r%.1f" % x, [(x * 1.2 - 0.11, 0.65, 2.06), (x * 1.2 + 0.11, 0.65, 2.06), (x * 1.2 + 0.11, 0.79, 2.06),
                                (x * 1.2 - 0.11, 0.79, 2.06)], 0.01, "chrome", 4, cyclic=True)
        indicator("ind_r%.1f" % x, x * 1.2, 0.58, 2.03, "back", 0.16, 0.035)
        for z, sg in ((-2.17, -1), (2.15, 1)):
            blob("over%.1f%.1f" % (x, z), (x * 0.62, 0.45, z + sg * 0.02), (0.045, 0.12, 0.05), "chrome", 1)
            blob("overtip%.1f%.1f" % (x, z), (x * 0.62, 0.54, z + sg * 0.03), (0.035, 0.025, 0.035), "rubber", 1)
    grille_slats("grille", 0, 0.66, -2.06, 0.62, 0.17, 5)
    rbox("bumper_f", (0, 0.4, -2.12), (1.66, 0.1, 0.1), "chrome", 0.045)
    rbox("bumper_r", (0, 0.4, 2.1), (1.66, 0.1, 0.1), "chrome", 0.045)
    car_plate("plate_f", -2.075, 0.52, "front", PLATE_TAXI, 0.42, 0.1)
    car_plate("plate_r", 2.05, 0.52, "back", "SI 07 T|4521", 0.3, 0.14, True)
    rbox("plate_lamp", (0, 0.61, 2.06), (0.12, 0.03, 0.03), "chrome", 0.01, 1)
    text("badge_r", rear_plane(2.035, 0.82), "PANKHUDI", 0.03, "chrome", off=0.004)
    rbox("boot_handle", (0, 0.76, 2.04), (0.16, 0.03, 0.03), "chrome", 0.012, 1)
    # side: chrome moulding, shut lines, handles, hinges, arches, fuel cap
    for s in (-1, 1):
        x = s * (hw + 0.006)
        for z0, z1 in ((-1.98, -1.56), (-1.04, 1.04), (1.56, 1.96)):
            tube("moul%d%.1f" % (s, z0), [(x, 0.64, z0), (x, 0.64, z1)], 0.011, "chrome", 4)
        handle("hdl_f%d" % s, s * hw, 0.79, 0.1)
        handle("hdl_r%d" % s, s * hw, 0.79, 0.8)
        for y in (0.5, 0.76):
            hinge("hng%d%.1f" % (s, y), s * hw, y, -0.68)
        indicator("rep%d" % s, s * hw, 0.72, -1.82, "right" if s > 0 else "left", 0.07, 0.04)
    side_lines(hw, [(-0.7, 0.36, 0.86), (0.22, 0.32, 0.88), (0.92, 0.42, 0.88)], 0.32, 0.88, sill=(0.33, -0.7, 0.92))
    arch_lip("lip_f", hw, (0, wy, -wz), r + 0.06)
    arch_lip("lip_r", hw, (0, wy, wz), r + 0.06)
    cyl("fuel", (-hw - 0.004, 0.76, 1.6), 0.05, 0.02, "x", "chrome", 12)
    wipers(0.9, -0.72, (0.5, -0.1))
    for s in (-1, 1):
        wing_mirror("mirror%d" % s, s * 0.66, 0.97, -1.25, "chrome")
    tube("aerial", [(-0.72, 0.88, -1.6), (-0.74, 1.6, -1.66)], 0.004, "chrome", 4)
    # flag meter on its bracket off the left wing
    tube("meter_arm", [(-0.72, 0.9, -0.85), (-0.86, 0.98, -0.85)], 0.012, "chrome", 4)
    rbox("meter", (-0.87, 1.0, -0.85), (0.06, 0.12, 0.1), "dark", 0.015, 1)
    rbox("meter_face", (-0.87, 1.01, -0.799), (0.045, 0.05, 0.004), "decal_white", 0.0)
    tube("meter_flag_rod", [(-0.87, 1.06, -0.85), (-0.87, 1.18, -0.85)], 0.005, "chrome", 4)
    rbox("meter_flag", (-0.87, 1.16, -0.81), (0.01, 0.05, 0.08), "decal_red", 0.004, 1)
    text("meter_word", Plane((-0.877, 1.16, -0.81), (0, 0, 1), (0, 1, 0)), "FOR", 0.018, "decal_white", off=0.002)
    for s in (-1, 1):
        mud_flap("flap_r%d" % s, s * 0.7, 1.72, 0.34)
    exhaust("exhaust", 0.48, 0.2, 1.92, 0.22)
    for s in (-1, 1):
        rbox("refl%d" % s, (s * 0.7, 0.42, 2.155), (0.07, 0.035, 0.008), "reflector", 0.0)
    # interior
    if not vlib.lite():
        dash(-0.72, -0.62, 0.96, hw - 0.08, 0.36, "dash", "classic")
        steering(0.36, 0.98, -0.52)
        tube("col_stalk", [(0.36, 0.86, -0.6), (0.56, 0.9, -0.56)], 0.008, "chrome", 4)
        blob("col_knob", (0.57, 0.9, -0.56), (0.018, 0.018, 0.018), "dark", 0)
        seat("front", 0, 0.08, 0.52, 0.36, w=1.36, d=0.52, back_h=0.5, headrest=True, tilt=0.16)
        seat("rear", 0, 0.92, 0.52, 0.36, w=1.36, d=0.46, back_h=0.48, headrest=False, tilt=0.24)
        rbox("parcel", (0, 0.92, 1.3), (1.4, 0.03, 0.12), "interior", 0.01, 1)
        door_cards(hw - 0.07, [(-0.62, 0.2), (0.24, 0.9)], 0.72)
        sun_visors(1.36, -0.12, (-0.36, 0.36))
        mirror_garland("rvm", 0, 1.32, -0.14)
        rbox("meter_in", (-0.5, 0.97, -0.6), (0.14, 0.09, 0.08), "dark", 0.01, 1)
        rbox("meter_in_face", (-0.5, 0.98, -0.555), (0.1, 0.05, 0.004), "light", 0.0)
    else:
        steering(0.36, 0.98, -0.52)
        rbox("dash", (0, 0.86, -0.67), (1.4, 0.2, 0.1), "dash", 0.02)
        seat("front", 0, 0.08, 0.52, 0.36, w=1.36, d=0.52, back_h=0.5, headrest=False, tilt=0.16, bolster=False)
    if not body_only:
        for z in (-wz, wz):
            for x in (-ht, ht):
                wheel("w%s%s" % (x, z), (x, wy, z), r, 0.2, "steel_cap", segs=20 if vlib.lite() else 28,
                      blocks=16 if vlib.lite() else 22)


def hatch(body_only):
    """Small modern hatchback (the invented Gilli GX): one soft box, steep tail."""
    wz, wy, r, ht = 1.15, 0.3, 0.3, 0.68
    hw = 0.81
    pts = [(-1.84, 0.26), (-1.9, 0.55), (-1.78, 0.78), (-0.95, 0.94), (1.62, 0.98), (1.84, 0.86), (1.86, 0.26)]
    body = profile("body", pts, hw * 2, "paint", bev=0.14, segs=3)
    arch_cut(body, [(0, wy, -wz), (0, wy, wz)], r + 0.05, 2.0)
    hollow(body, -0.88, 1.5, hw - 0.07, 0.34)
    top = lerp_y(pts[2:5])
    greenhouse("cab", [(-0.95, 0.94), (-0.12, 1.46), (1.38, 1.48), (1.76, 1.0)], 1.48, 0.84, "paint", "dark",
               bz=0.3, quarter=False, gutter_mat="dark", belt_mat="trim")
    # roof rails
    for s in (-1, 1):
        x = s * 0.56
        tube("rail%d" % s, [(x, 1.5, -0.0), (x, 1.56, 0.1), (x, 1.57, 1.1), (x, 1.53, 1.25)], 0.016, "trim", 6)
        for z in (0.05, 1.2):
            rbox("rail_ft%d%.1f" % (s, z), (x, 1.52, z), (0.04, 0.05, 0.1), "dark", 0.01, 1)
    # roof spoiler over the hatch, rear wiper, high stop lamp
    rbox("spoiler", (0, 1.52, 1.42), (1.1, 0.05, 0.16), "paint", 0.02, 1)
    rbox("stop_hi", (0, 1.5, 1.5), (0.3, 0.025, 0.02), "tail", 0.0)
    cyl("rwipe_piv", (0, 1.12, 1.73), 0.02, 0.03, "z", "dark", 8)
    tube("rwipe", [(0, 1.12, 1.74), (-0.38, 1.3, 1.65)], 0.008, "dark", 4)
    top_lines("bonnet", 0.64, -1.84, -1.0, top)
    seam("bonnet_x0", [(-0.7, 0.72, -1.83), (0.7, 0.72, -1.83)])
    # hatch shut line round the tailgate
    seam("hatch_l", [(-0.7, 0.62, 1.86), (-0.7, 0.86, 1.84), (-0.62, 0.98, 1.65)])
    seam("hatch_r", [(0.7, 0.62, 1.86), (0.7, 0.86, 1.84), (0.62, 0.98, 1.65)])
    seam("hatch_b", [(-0.7, 0.62, 1.865), (0.7, 0.62, 1.865)])
    rbox("hatch_handle", (0, 0.76, 1.86), (0.24, 0.04, 0.03), "chrome", 0.012, 1)
    text("badge_r", rear_plane(1.857, 0.86), "GILLI GX", 0.032, "chrome", off=0.005)
    # lamps and bumpers
    for x in (-0.58, 0.58):
        blob("head%s" % x, (x, 0.78, -1.82), (0.2, 0.07, 0.06), "light", 2)
        tube("drl%s" % x, [(x - 0.17, 0.72, -1.86), (x + 0.15, 0.72, -1.865)], 0.01, "indicator", 4)
        blob("head_in%s" % x, (x + 0.06 * (1 if x > 0 else -1), 0.79, -1.86), (0.05, 0.035, 0.02), "chrome", 1)
        rbox("tail%s" % x, (x, 0.95, 1.84), (0.22, 0.2, 0.05), "tail", 0.03)
        rbox("tail_ind%s" % x, (x, 0.88, 1.866), (0.16, 0.035, 0.01), "indicator", 0.0)
        cyl("fog%s" % x, (x * 1.05, 0.38, -1.94), 0.04, 0.03, "z", "light", 10)
        ring("fogr%s" % x, (x * 1.05, 0.38, -1.95), 0.055, 0.04, 0.02, "z", "chrome", 12)
        rbox("refl%s" % x, (x * 1.15, 0.42, 1.93), (0.12, 0.03, 0.008), "reflector", 0.0)
    rbox("grille", (0, 0.6, -1.9), (0.8, 0.14, 0.04), "dark", 0.03)
    grille_slats("grille_u", 0, 0.6, -1.915, 0.74, 0.1, 3, "chrome", 0.006, surround=False)
    blob("badge_f", (0, 0.71, -1.885), (0.06, 0.03, 0.012), "chrome", 1)
    rbox("bumper_f", (0, 0.38, -1.88), (1.64, 0.18, 0.14), "dark", 0.06)
    grille_slats("intake", 0, 0.34, -1.955, 0.7, 0.08, 3, "trim", 0.006, surround=False)
    rbox("bumper_r", (0, 0.4, 1.86), (1.64, 0.18, 0.12), "dark", 0.06)
    car_plate("plate_f", -1.96, 0.47, "front", "SI 03 MH 2210", 0.46, 0.1)
    car_plate("plate_r", 1.871, 0.68, "back", "SI 03 MH 2210", 0.44, 0.1)
    exhaust("exhaust", -0.5, 0.24, 1.8, 0.18)
    for s in (-1, 1):
        x = s * hw
        handle("hdl_f%d" % s, x, 0.86, -0.04, "trim")
        handle("hdl_r%d" % s, x, 0.88, 0.9, "trim")
        wing_mirror("mirror%d" % s, s * 0.76, 1.0, -0.78, "paint", door=True)
        indicator("rep%d" % s, x, 0.78, -1.45, "right" if s > 0 else "left", 0.06, 0.03)
        tube("rubstrip%d" % s, [(s * (hw + 0.008), 0.5, -0.8), (s * (hw + 0.008), 0.5, 0.78)], 0.014, "trim", 4)
        mud_flap("flap_f%d" % s, s * 0.68, -0.76, 0.3, 0.18, 0.12)
        mud_flap("flap_r%d" % s, s * 0.68, 1.54, 0.3, 0.18, 0.12)
    side_lines(hw, [(-0.92, 0.42, 0.92), (0.3, 0.3, 0.95), (1.4, 0.5, 0.95)], 0.3, 0.95, sill=(0.31, -0.84, 0.82))
    arch_lip("lip_f", hw, (0, wy, -wz), r + 0.06, "trim")
    arch_lip("lip_r", hw, (0, wy, wz), r + 0.06, "trim")
    cyl("fuel", (hw + 0.004, 0.86, 1.3), 0.06, 0.016, "x", "paint", 14)
    seam("fuel_ring", vlib.arc((hw + 0.006, 0.86, 1.3), 0.065, 0, math.tau, 12, "yz"), 0.004)
    wipers(0.94, -0.95, (0.5, -0.05), 0.48)
    tube("aerial", [(0, 1.5, 1.2), (0, 1.62, 1.38)], 0.006, "dark", 4)
    if not vlib.lite():
        dash(-0.93, -0.74, 1.0, hw - 0.08, 0.36, "dash", "modern")
        steering(0.36, 1.0, -0.62)
        seat("drv", 0.36, -0.02, 0.48, 0.34, w=0.5, d=0.5, back_h=0.56, tilt=0.2)
        seat("pas", -0.36, -0.02, 0.48, 0.34, w=0.5, d=0.5, back_h=0.56, tilt=0.2)
        seat("rear", 0, 0.92, 0.5, 0.34, w=1.38, d=0.46, back_h=0.5, headrest=True, tilt=0.22)
        rbox("console", (0, 0.42, -0.2), (0.18, 0.16, 0.7), "trim", 0.03, 1)
        gear_lever(0, 0.48, -0.36, 0.2)
        tube("hbrake", [(0, 0.52, -0.05), (0.0, 0.58, -0.25)], 0.014, "dark", 4)
        door_cards(hw - 0.07, [(-0.86, 0.28), (0.32, 1.2)], 0.74)
        sun_visors(1.4, -0.05, (-0.36, 0.36))
        mirror_garland("rvm", 0, 1.38, -0.04, 0.12)
        rbox("shelf", (0, 0.98, 1.55), (1.4, 0.025, 0.28), "dark", 0.01, 1)
    else:
        steering(0.36, 1.0, -0.62)
        rbox("dash", (0, 0.9, -0.84), (1.4, 0.2, 0.12), "dash", 0.02)
        seat("drv", 0.36, -0.02, 0.48, 0.34, w=0.5, d=0.5, back_h=0.56, tilt=0.2, bolster=False)
        seat("pas", -0.36, -0.02, 0.48, 0.34, w=0.5, d=0.5, back_h=0.56, tilt=0.2, bolster=False)
    if not body_only:
        for z in (-wz, wz):
            for x in (-ht, ht):
                wheel("w%s%s" % (x, z), (x, wy, z), r, 0.2, "alloy5", segs=20, blocks=16)


def police_jeep(with_wheels):
    """Boxy patrol jeep (generic): high flat bonnet, hard top, bull bar,
    spare wheel under a cover on the tailgate, side steps, roof rack, window
    grilles. White with a blue band; the light bar is added by code."""
    wz, wy, r, ht = 1.3, 0.33, 0.33, 0.72
    hw = 0.83
    pts = [(-1.98, 0.42), (-2.0, 0.98), (-1.9, 1.08), (-0.75, 1.1), (1.95, 1.1), (2.0, 0.98), (2.0, 0.42)]
    body = profile("body", pts, hw * 2, "paint", bev=0.07, segs=2)
    arch_cut(body, [(0, wy, -wz), (0, wy, wz)], r + 0.07, 2.2)
    hollow(body, -0.7, 1.88, hw - 0.06, 0.5)
    for s in (-1, 1):
        profile("band%d" % s, [(-2.01, 0.72), (2.01, 0.72), (2.01, 0.86), (-2.01, 0.86)], 0.02, "paint2", bev=0.0,
                x0=s * (hw + 0.003))
    rbox("band_f", (0, 0.79, -2.0), (1.5, 0.14, 0.02), "paint2", 0.0)
    rbox("band_r", (0, 0.79, 2.008), (1.5, 0.14, 0.02), "paint2", 0.0)
    # arches cut the band too: flared plastic arch trims hide the ends
    for z in (-wz, wz):
        for s in (-1, 1):
            tube("flare%d%.1f" % (s, z), arc((s * (hw + 0.02), wy, z), r + 0.1, -0.05, math.pi + 0.05, 10), 0.035,
                 "dark", 4)
    greenhouse("cab", [(-0.75, 1.1), (-0.45, 1.86), (1.9, 1.88), (1.95, 1.1)], 1.6, 0.95, "paint", "paint", bz=0.3,
               quarter=False, gutter_mat="dark", belt_mat="dark", pillar_r=0.04)
    for s in (-1, 1):
        tube("pil_d%d" % s, [(s * 0.79, 1.1, 1.1), (s * 0.77, 1.88, 1.1)], 0.034, "paint")
        x = s * hw
        text("pol_s%d" % s, side_plane(s * (hw + 0.016), 0.79), "POLICE", 0.075, "decal_white", side_u(s, 0.25), 0.0,
             off=0.002)
        handle("hdl_f%d" % s, x, 0.98, 0.18, "dark")
        handle("hdl_r%d" % s, x, 0.98, 1.0, "dark")
        for y in (0.6, 0.98):
            hinge("hng%d%.1f" % (s, y), x, y, -0.68, "dark")
            hinge("hng2%d%.1f" % (s, y), x, y, 0.34, "dark")
        wing_mirror("mirror%d" % s, s * 0.86, 1.32, -0.72, "dark", door=True)
        indicator("rep%d" % s, x, 0.95, -1.6, "right" if s > 0 else "left", 0.07, 0.04)
        # side step
        rbox("step%d" % s, (s * (hw + 0.08), 0.36, 0.0), (0.16, 0.04, 1.45), "metal", 0.012, 1)
        for z in (-0.5, 0.5):
            rbox("step_br%d%.1f" % (s, z), (s * (hw - 0.02), 0.39, z), (0.16, 0.05, 0.05), "dark", 0.0)
        for k in range(4):
            rbox("step_tread%d%d" % (s, k), (s * (hw + 0.08), 0.385, -0.54 + k * 0.36), (0.14, 0.008, 0.1),
                 "rubber", 0.0)
        # grilles over the rear side windows
        gx = s * 0.775
        for k in range(5):
            zg = 0.5 + k * 0.3
            tube("grl_v%d%d" % (s, k), [(gx + s * 0.03, 1.16, zg), (gx + s * 0.03, 1.8, zg)], 0.007, "dark", 4)
        for y in (1.3, 1.5, 1.7):
            tube("grl_h%d%.1f" % (s, y), [(gx + s * 0.032, y, 0.42), (gx + s * 0.032, y, 1.78)], 0.007, "dark", 4)
        mud_flap("flap_r%d" % s, s * 0.74, 1.74, 0.46, 0.24, 0.24)
    side_lines(hw, [(-0.72, 0.5, 1.08), (0.32, 0.46, 1.08), (1.1, 0.5, 1.08)], 0.46, 1.08, sill=(0.47, -0.72, 0.95))
    top_lines("bonnet", 0.74, -1.9, -0.78, lambda z: 1.1 if z > -1.9 else 1.08, close_front=False)
    text("pol_f", front_plane(-2.012, 0.79), "POLICE", 0.07, "decal_white", off=0.002)
    # grille, lamps with guards, bull bar
    grille_slats("grille", 0, 0.86, -2.02, 0.9, 0.26, 7, "dark", 0.012)
    for x in (-0.6, 0.6):
        round_lamp("head%.1f" % x, x, 0.88, -2.03, 0.1, ring_mat="chrome", hood=False)
        for k in range(3):
            tube("lguard%.1f%d" % (x, k), [(x - 0.1 + k * 0.1, 0.77, -2.1), (x - 0.1 + k * 0.1, 0.99, -2.1)], 0.006,
                 "dark", 4)
        indicator("ind_f%.1f" % x, x * 1.25, 0.66, -2.01, "front", 0.08, 0.06)
        rbox("tail%.1f" % x, (x * 1.2, 0.85, 2.02), (0.12, 0.22, 0.04), "tail", 0.02)
        indicator("ind_r%.1f" % x, x * 1.2, 0.68, 2.02, "back", 0.12, 0.06)
        rbox("refl%.1f" % x, (x * 1.2, 0.5, 2.13), (0.12, 0.04, 0.008), "reflector", 0.0)
    for x in (-0.68, 0.68):
        tube("bb_up%.2f" % x, [(x, 0.42, -2.1), (x, 0.98, -2.18), (x * 0.9, 1.06, -2.16)], 0.032, "dark", 8)
        rbox("bb_foot%.2f" % x, (x, 0.5, -2.06), (0.08, 0.1, 0.12), "dark", 0.02)
    tube("bb_top", [(-0.61, 1.06, -2.16), (0.61, 1.06, -2.16)], 0.032, "dark", 8)
    tube("bb_mid", [(-0.68, 0.66, -2.15), (0.68, 0.66, -2.15)], 0.026, "dark", 8)
    for x in (-0.22, 0.22):
        tube("bb_v%.2f" % x, [(x, 0.66, -2.15), (x, 1.06, -2.17)], 0.02, "dark", 6)
    rbox("bumper_f", (0, 0.5, -2.06), (1.74, 0.14, 0.12), "dark", 0.04)
    rbox("bumper_r", (0, 0.5, 2.06), (1.74, 0.14, 0.12), "dark", 0.04)
    car_plate("plate_f", -2.165, 0.5, "front", "SI 01 G 0100", 0.44, 0.1)
    car_plate("plate_r", 2.124, 0.6, "back", "SI 01 G|0100", 0.3, 0.14, True)
    hook = (0, 0.42, -2.13)
    tube("tow_f", [(-0.06, 0.42, -2.1), (0, 0.38, -2.16), (0.06, 0.42, -2.1)], 0.012, "metal", 4)
    del hook
    # tailgate: shut lines, handle, spare under a cover, hinges
    seam("tg_l", [(-0.74, 0.46, 2.005), (-0.74, 1.08, 2.005)])
    seam("tg_r", [(0.74, 0.46, 2.005), (0.74, 1.08, 2.005)])
    rbox("tg_handle", (0.4, 1.0, 2.02), (0.14, 0.03, 0.03), "dark", 0.01, 1)
    for y in (0.6, 0.98):
        rbox("tg_hinge%.1f" % y, (-0.74, y, 2.02), (0.05, 0.08, 0.03), "dark", 0.0)
    tube("spare_br", [(0, 0.95, 2.01), (0, 0.95, 2.07)], 0.03, "metal", 6)
    # (the tyre is under the cover)
    lathe("spare_cover", [(0.0, -0.105), (0.3, -0.105), (0.335, -0.06), (0.335, 0.08), (0.3, 0.11), (0.0, 0.11)],
          (0, 1.2, 2.14), "paint2", 16, "z")
    text("spare_txt", rear_plane(2.252, 1.2), "POLICE", 0.06, "decal_white", off=0.002)
    ring("spare_ring", (0, 1.2, 2.25), 0.33, 0.3, 0.012, "z", "decal_white", 16)
    # roof: light-bar base (PoliceLights sits here) and a rack on the back half
    rbox("light_base", (0, 1.92, -0.2), (0.9, 0.06, 0.24), "dark", 0.02)
    for s in (-1, 1):
        tube("rack_side%d" % s, [(s * 0.68, 1.91, 0.3), (s * 0.7, 1.94, 0.4), (s * 0.7, 1.94, 1.7),
                                 (s * 0.68, 1.91, 1.78)], 0.016, "dark", 6)
    for k in range(5):
        tube("rack_x%d" % k, [(-0.7, 1.94, 0.45 + k * 0.31), (0.7, 1.94, 0.45 + k * 0.31)], 0.012, "dark", 4)
    tube("aerial", [(0.66, 1.92, 1.6), (0.68, 2.6, 1.7)], 0.005, "dark", 4)
    wipers(1.1, -0.75, (0.55, -0.05), 0.5)
    cyl("fuel", (-hw - 0.004, 0.96, 1.5), 0.06, 0.03, "x", "dark", 12)
    exhaust("exhaust", 0.55, 0.36, 2.0, 0.22)
    # interior
    dash(-0.75, -0.62, 1.16, hw - 0.07, 0.38, "dash", "classic")
    steering(0.38, 1.15, -0.55)
    seat("drv", 0.38, 0.06, 0.68, 0.5, w=0.5, d=0.48, back_h=0.58, tilt=0.15)
    seat("pas", -0.38, 0.06, 0.68, 0.5, w=0.5, d=0.48, back_h=0.58, tilt=0.15)
    gear_lever(0.0, 0.5, -0.25, 0.32)
    rbox("radio_set", (-0.0, 1.0, -0.55), (0.3, 0.1, 0.12), "dark", 0.01, 1)
    tube("mic_cord", [(0.1, 1.0, -0.49), (0.16, 0.88, -0.45), (0.2, 0.94, -0.48)], 0.005, "dark", 4)
    # rear benches along the sides, facing in
    for s in (-1, 1):
        rbox("rbench%d" % s, (s * 0.55, 0.68, 1.25), (0.38, 0.1, 1.1), "seat", 0.04, 2)
        rbox("rbench_b%d" % s, (s * 0.72, 0.95, 1.25), (0.08, 0.42, 1.06), "seat", 0.03, 1)
        rbox("rbench_leg%d" % s, (s * 0.55, 0.58, 1.25), (0.3, 0.12, 1.0), "dark", 0.01, 1)
    door_cards(hw - 0.06, [(-0.66, 0.3)], 0.88, "trim")
    sun_visors(1.8, -0.36, (-0.38, 0.38))
    mirror_garland("rvm", 0, 1.76, -0.38, 0.12)
    if with_wheels:
        for z in (-wz, wz):
            for x in (-ht, ht):
                wheel("w%s%s" % (x, z), (x, wy, z), r, 0.24, "steel", segs=18, blocks=14)


# ------------------------------------------------------------------ wheels

def wheel_unit(style="alloy5"):
    """Unit wheel (radius 1, width 1 along x) for vehicles that spin their
    own: treaded tyre and a rim in the given style, both faces dressed."""
    tyre("w", (0, 0, 0), 1.0, 1.0, 20, 16, 0.62)
    rim("w", (0, 0, 0), 1.0, 1.0, style, 18, 0)


# ------------------------------------------------------------------ auto

def auto(body_only):
    """Three-wheeler (the invented Rikku): green tub, yellow cowl and panels,
    black rexine hood with stitching and bows, rolled side curtains, fare
    meter, passenger bench, grab rail, CNG cylinder seen through the rear
    window, spare wheel on the back, slogan strip, single front wheel."""
    lt = vlib.lite()
    tub = profile("tub", [(-0.35, 0.3), (1.22, 0.3), (1.3, 0.52), (1.24, 0.82), (-0.2, 0.82), (-0.42, 0.55)],
                  1.32, "paint", bev=0.1, segs=3)
    arch_cut(tub, [(0, 0.24, 0.78)], 0.3, 2.0)
    hollow(tub, -0.3, 0.62, 0.6, 0.4)                      # passenger foot well
    rbox("floor_mat", (0, 0.405, 0.16), (1.18, 0.01, 0.86), "rubber", 0.0)
    for k in range(5):
        seam("floor_rib%d" % k, [(-0.55, 0.412, -0.2 + k * 0.18), (0.55, 0.412, -0.2 + k * 0.18)], 0.005, "dark")
    # yellow upper rim of the tub with the slogan strip
    profile("stripe", [(-0.3, 0.62), (1.27, 0.62), (1.27, 0.72), (-0.3, 0.72)], 1.35, "paint2", bev=0.02, segs=1)
    for s in (-1, 1):
        text("slogan%d" % s, side_plane(s * 0.679, 0.67), "RIKKU * SEVEN ISLANDS", 0.05, "decal_red",
             side_u(s, 0.52), 0.0, off=0.002)
    text("slogan_r", rear_plane(1.29, 0.67), "HORN PLEASE", 0.055, "decal_dark", off=0.003)
    text("slogan_r2", rear_plane(1.272, 0.42), "DRIVE SLOW * SMILE MORE", 0.032, "decal_yellow", off=0.004)
    # front cowl: narrow nose tapering up to the windscreen
    profile("cowl", [(-1.32, 0.3), (-1.42, 0.62), (-1.3, 1.02), (-0.95, 1.12), (-0.45, 1.0), (-0.35, 0.3)],
            0.74, "paint2", bev=0.12, segs=3, taper=(0.7, 0.85, 1.12))
    profile("cowl_low", [(-1.3, 0.3), (-1.36, 0.55), (-0.38, 0.55), (-0.38, 0.3)], 0.9, "paint", bev=0.08, segs=2)
    for s in (-1, 1):
        seam("cowl_seam%d" % s, [(s * 0.451, 0.32, -1.25), (s * 0.451, 0.53, -1.3), (s * 0.451, 0.53, -0.45)], 0.005)
        for k in range(4):
            cyl("rivet%d%d" % (s, k), (s * 0.452, 0.46, -1.15 + k * 0.22), 0.008, 0.006, "x", "chrome", 6)
    text("badge_f", front_plane(-1.425, 0.75), "RIKKU", 0.04, "chrome", off=0.004)
    # windscreen in a black frame, single wiper
    profile("screen", [(-1.02, 1.1), (-0.92, 1.62), (-0.86, 1.62), (-0.96, 1.1)], 1.12, "glass", bev=0.0)
    for s in (-1, 1):
        tube("scr_f%d" % s, [(s * 0.56, 1.1, -0.99), (s * 0.56, 1.62, -0.9)], 0.018, "dark", 4)
    tube("scr_b", [(-0.56, 1.11, -0.99), (0.56, 1.11, -0.99)], 0.018, "dark", 4)
    tube("scr_t", [(-0.56, 1.61, -0.9), (0.56, 1.61, -0.9)], 0.018, "dark", 4)
    cyl("wpiv", (0.0, 1.14, -1.0), 0.016, 0.03, "z", "dark", 8)
    tube("wiper", [(0.0, 1.14, -1.01), (0.34, 1.4, -0.96)], 0.007, "dark", 4)
    # rexine hood: curved shell from the windscreen top over the back
    outer = [(-1.0, 1.64), (-0.6, 1.72), (0.2, 1.76), (0.85, 1.72), (1.2, 1.58), (1.34, 1.32), (1.38, 0.92)]
    inner = [(z - 0.07, y - 0.08) for z, y in reversed(outer)]
    hood = profile("hood", outer + inner, 1.46, "canopy", bev=0.04, segs=2, taper=(1.5, 0.94, 1.76))
    rw = rbox("rear_win_cut", (0, 1.2, 1.33), (0.7, 0.24, 0.4), "canopy", 0.0)
    boolean(hood, rw)
    rbox("rear_win", (0, 1.2, 1.33), (0.72, 0.26, 0.01), "glass", 0.0)
    tube("rear_win_f", [(-0.36, 1.07, 1.355), (0.36, 1.07, 1.355), (0.36, 1.33, 1.315), (-0.36, 1.33, 1.315)], 0.012,
         "trim", 4, cyclic=True)
    for z, y in ((-0.6, 1.72), (-0.2, 1.745), (0.2, 1.76), (0.55, 1.745), (0.85, 1.72)):
        seam("stitch%.1f" % z, [(-0.68, y + 0.003, z), (0.68, y + 0.003, z)], 0.005, "rubber")
    for s in (-1, 1):
        seam("hem%d" % s, [(s * 0.7, 1.64, -1.0), (s * 0.7, 1.72, -0.6), (s * 0.7, 1.76, 0.2), (s * 0.7, 1.72, 0.85),
                           (s * 0.71, 1.58, 1.2), (s * 0.72, 1.32, 1.34), (s * 0.73, 0.92, 1.38)], 0.007, "rubber")
    # fixed rear quarter of the side curtain, the rest rolled up under the hood
    for s in (-1, 1):
        x = s * 0.71
        profile("flap%d" % s, [(0.95, 1.6), (1.28, 1.58), (1.36, 0.9), (0.95, 0.9)], 0.03, "canopy", bev=0.0, x0=x)
        cyl("roll%d" % s, (s * 0.72, 1.62, 0.2), 0.035, 1.4, "z", "canopy", 10)
        for z in (-0.3, 0.2, 0.7):
            tube("strap%d%.1f" % (s, z), vlib.arc((s * 0.72, 1.62, z), 0.04, 0, math.tau, 10, "yz"), 0.006, "rope", 4)
            rbox("buckle%d%.1f" % (s, z), (s * 0.761, 1.62, z), (0.008, 0.02, 0.016), "chrome", 0.0)
    # hood bows and frame
    for s in (-1, 1):
        x = s * 0.68
        tube("pole_f%d" % s, [(x * 0.82, 1.08, -0.95), (x, 1.64, -0.9)], 0.02, "dark")
        tube("pole_m%d" % s, [(x, 0.82, 0.15), (x, 1.68, 0.15)], 0.022, "dark")
        tube("pole_r%d" % s, [(x, 0.82, 0.95), (x, 1.6, 0.95)], 0.02, "dark")
        tube("rail%d" % s, [(x, 1.0, 0.18), (x + s * 0.03, 1.08, 0.3), (x + s * 0.03, 1.08, 0.82), (x, 1.0, 0.92)],
             0.016, "chrome", 6)
        wing_mirror("mirror%d" % s, s * 0.5, 1.32, -0.92, "chrome", 0.05, 0.22)
    tube("bow_m", [(-0.68, 1.66, 0.15), (0, 1.7, 0.15), (0.68, 1.66, 0.15)], 0.016, "dark", 4)
    # grab rail behind the driver and the meter on its stalk
    tube("grab", [(-0.55, 0.98, 0.1), (-0.5, 1.22, 0.12), (0.5, 1.22, 0.12), (0.55, 0.98, 0.1)], 0.016, "chrome", 6)
    rbox("drv_back", (0, 1.0, 0.04), (0.6, 0.34, 0.06), "seat", 0.025, 1)
    tube("meter_stalk", [(-0.3, 1.0, -0.78), (-0.4, 1.12, -0.76)], 0.012, "chrome", 4)
    rbox("meter", (-0.44, 1.2, -0.76), (0.2, 0.14, 0.09), "dark", 0.015, 1)
    rbox("meter_disp", (-0.44, 1.22, -0.713), (0.15, 0.05, 0.004), "decal_dark", 0.0)
    text("meter_digits", rear_plane(-0.709, 1.22, 0), "18.00", 0.03, "decal_red", -0.44, 0.0, off=0.001)
    cyl("meter_btn", (-0.4, 1.16, -0.714), 0.008, 0.006, "z", "decal_red", 6)
    text("meter_label", rear_plane(-0.712, 1.16), "FARE", 0.016, "decal_white", -0.48, 0.0, off=0.001)
    # passenger bench with backrest, driver seat
    rbox("bench", (0, 0.9, 0.85), (1.14, 0.14, 0.44), "seat", 0.05)
    seam("bench_pipe", [(-0.54, 0.972, 0.66), (0.54, 0.972, 0.66)], 0.006, "trim")
    tbox("bench_back", (0, 1.22, 1.13), (1.14, 0.46, 0.1), "seat", (0.12, 0, 0), 0.04, 2)
    for k in range(3):
        seam("back_tuft%d" % k, [(-0.5, 1.08 + k * 0.12, 1.08 + k * 0.014), (0.5, 1.08 + k * 0.12, 1.08 + k * 0.014)],
             0.005, "trim")
    rbox("drv_seat", (0, 0.74, -0.22), (0.56, 0.1, 0.36), "seat", 0.04)
    rbox("drv_seat_base", (0, 0.62, -0.22), (0.4, 0.16, 0.3), "dark", 0.01, 1)
    # handlebar, levers, cables, starter, dash pod
    tube("bar", [(-0.36, 1.12, -0.8), (-0.2, 1.16, -0.9), (0.2, 1.16, -0.9), (0.36, 1.12, -0.8)], 0.02, "chrome", 6)
    for s in (-1, 1):
        tube("grip%d" % s, [(s * 0.36, 1.12, -0.8), (s * 0.44, 1.11, -0.75)], 0.026, "rubber", 6)
        tube("lever%d" % s, [(s * 0.3, 1.13, -0.86), (s * 0.4, 1.12, -0.86), (s * 0.44, 1.11, -0.82)], 0.007,
             "metal", 4)
        tube("cable%d" % s, [(s * 0.29, 1.14, -0.86), (s * 0.2, 1.06, -0.84), (s * 0.08, 1.0, -0.86)], 0.006,
             "dark", 4)
    rbox("pod", (0, 1.13, -0.93), (0.22, 0.12, 0.1), "dark", 0.03, 2)
    cyl("speedo", (0, 1.15, -0.875), 0.04, 0.01, "z", "decal_white", 12)
    ring("speedo_r", (0, 1.15, -0.87), 0.048, 0.038, 0.01, "z", "chrome", 12)
    tube("starter", [(0.32, 0.7, -0.5), (0.36, 0.86, -0.62)], 0.012, "metal", 4)
    blob("starter_knob", (0.36, 0.87, -0.63), (0.025, 0.02, 0.025), "rubber", 0)
    mirror_garland("rvm", 0, 1.56, -0.88, 0.12)
    # lamps, indicators, plates
    round_lamp("head", 0, 0.92, -1.42, 0.09, hood=False)
    for x in (-0.2, 0.2):
        blob("ind%s" % x, (x, 1.03, -1.33), (0.035, 0.03, 0.03), "indicator", 1)
    for x in (-0.56, 0.56):
        rbox("tail%s" % x, (x, 0.5, 1.3), (0.1, 0.1, 0.04), "tail", 0.02)
        rbox("tail_i%s" % x, (x, 0.38, 1.29), (0.1, 0.05, 0.04), "indicator", 0.01)
        rbox("refl%s" % x, (x * 0.8, 0.8, 1.258), (0.08, 0.03, 0.008), "reflector", 0.0)
    car_plate("plate_r", 1.31, 0.52, "back", "SI 02|R 7788", 0.26, 0.13, True)
    car_plate("plate_f", -1.418, 0.42, "front", "SI 02 R 7788", 0.3, 0.07)
    # spare wheel on the back panel, CNG cylinder in the boot
    rbox("spare_br", (0, 0.86, 1.33), (0.08, 0.08, 0.08), "dark", 0.0)
    spare_z("spare", (0, 0.88, 1.42), 0.22, 0.13, "dark", 14 if lt else 18)
    cyl("cng", (0, 1.06, 1.25), 0.1, 0.9, "x", "cng", 14)
    for s in (-1, 1):
        lathe("cng_end%d" % s, [(0.0, 0.0), (0.1, 0.0), (0.07, s * 0.06), (0.0, s * 0.07)], (s * 0.45, 1.06, 1.25),
              "cng", 12, "x")
        tube("cng_strap%d" % s, vlib.arc((s * 0.3, 1.06, 1.25), 0.104, 0, math.tau, 10, "yz"), 0.008, "dark", 4)
    cyl("cng_valve", (0.53, 1.06, 1.25), 0.02, 0.04, "x", "metal", 8)
    # front fork, shock and mudguard, disc
    tube("fork", [(0, 0.98, -1.2), (0, 0.24, -1.12)], 0.03, "dark")
    tube("fork_shock", [(0.08, 0.86, -1.2), (0.08, 0.3, -1.12)], 0.02, "chrome", 6)
    profile("guard", [(-1.4, 0.38), (-1.3, 0.52), (-1.0, 0.52), (-0.92, 0.38)], 0.16, "paint", bev=0.03, segs=2)
    tube("exhaust", [(0.4, 0.3, 0.4), (0.5, 0.26, 1.0), (0.5, 0.26, 1.28)], 0.03, "metal", 6)
    exhaust("exhaust_tip", 0.5, 0.26, 1.32, 0.08, 0.032)
    if not body_only:
        wheel("wf", (0, 0.24, -1.12), 0.24, 0.14, "steel", segs=20, blocks=14)
        for x in (-0.6, 0.6):
            wheel("wr%s" % x, (x, 0.24, 0.78), 0.24, 0.14, "steel", segs=20, blocks=14)


# ------------------------------------------------------------------ bus

def bus():
    """Red double-decker of the invented Seven Islands Transport (SITC):
    hollow decks seen through framed windows, seats and handrails inside,
    folding doors, lit destination and route boards, rear engine grille."""
    body = profile("body", [(-5.2, 0.3), (-5.25, 2.2), (-5.2, 4.1), (-4.95, 4.3), (4.95, 4.3), (5.2, 4.1),
                            (5.25, 0.3)], 2.5, "paint", bev=0.18, segs=3)
    arch_cut(body, [(0, 0.5, -3.6), (0, 0.5, 2.9)], 0.58, 3.0)
    boolean(body, rbox("decks", (0, 2.3, 0), (2.34, 3.8, 10.2), "interior", 0.0))
    for y0, y1 in ((1.35, 2.05), (2.75, 3.75)):
        boolean(body, rbox("wcut%.1f" % y0, (0, (y0 + y1) * 0.5, 0), (3.0, y1 - y0, 10.0), "interior", 0.0))
        boolean(body, rbox("wcutf%.1f" % y0, (0, (y0 + y1) * 0.5, 0), (2.1, y1 - y0, 11.0), "interior", 0.0))
        profile("band%s" % y0, [(-5.27, y0), (-5.27, y1), (5.27, y1), (5.27, y0)], 2.53, "glass", bev=0.12, segs=2)
    # door openings on the kerb (left) side
    for z0, z1 in ((-5.0, -4.3), (3.55, 4.35)):
        boolean(body, rbox("dcut%.1f" % z0, (-1.2, 1.2, (z0 + z1) * 0.5), (0.4, 1.8, z1 - z0), "interior", 0.0))
        zc = (z0 + z1) * 0.5
        for k, (za, zb) in enumerate(((z0 + 0.02, zc - 0.01), (zc + 0.01, z1 - 0.02))):
            rbox("door%.1f%d" % (z0, k), (-1.2, 1.2, (za + zb) * 0.5), (0.03, 1.74, zb - za), "glass", 0.0)
            tube("door_f%.1f%d" % (z0, k), [(-1.225, 0.34, za), (-1.225, 2.06, za), (-1.225, 2.06, zb), (-1.225, 0.34, zb)],
                 0.02, "dark", 4, cyclic=True)
            tube("door_m%.1f%d" % (z0, k), [(-1.225, 1.2, za), (-1.225, 1.2, zb)], 0.018, "dark", 4)
        tube("pole%.1f" % z0, [(-1.0, 0.35, zc), (-1.0, 2.25, zc)], 0.022, "chrome", 6)
        rbox("step%.1f" % z0, (-1.1, 0.32, zc), (0.3, 0.06, z1 - z0), "metal", 0.01, 1)
    # floors, seats and rails inside
    rbox("floor_lo", (0, 0.36, 0), (2.3, 0.04, 10.1), "dark", 0.0)
    rbox("floor_up", (0, 2.4, 0), (2.36, 0.12, 10.1), "interior", 0.0)
    rbox("ceil", (0, 4.12, 0), (2.36, 0.04, 10.1), "interior", 0.0)
    for deck, yf in ((0, 0.38), (1, 2.46)):
        for k in range(9):
            z = -3.8 + k * 0.95 if deck == 0 else -4.4 + k * 1.05
            if deck == 0 and (z < -3.9 or z > 3.3):
                continue
            for s in (-1, 1):
                x = s * 0.72
                rbox("st%d%d%d" % (deck, k, s), (x, yf + 0.45, z), (0.8, 0.1, 0.42), "seat", 0.0)
                rbox("sb%d%d%d" % (deck, k, s), (x, yf + 0.8, z + 0.2), (0.8, 0.62, 0.07), "seat", 0.0)
                if not vlib.lite():
                    tube("sh%d%d%d" % (deck, k, s), [(x - s * 0.38, yf + 0.98, z + 0.22), (x - s * 0.38, yf + 1.04, z + 0.12)],
                         0.012, "chrome", 4)
        for s in (-1, 1):
            tube("rail%d%d" % (deck, s), [(s * 0.3, yf + 1.75, -4.9), (s * 0.3, yf + 1.75, 4.9)], 0.016, "chrome", 4)
    tube("stair_rail", [(0.6, 0.4, 4.9), (0.6, 2.3, 3.7), (0.6, 3.2, 3.6)], 0.018, "chrome", 4)
    # window pillars and rails
    for s in (-1, 1):
        x = s * 1.255
        for y0, y1, step, z0 in ((1.35, 2.05, 1.1, -3.6), (2.75, 3.75, 1.05, -4.7)):
            z = z0
            while z < 5.0:
                tube("pil%d%.1f%.1f" % (s, y0, z), [(x, y0, z), (x, y1, z)], 0.035, "paint", 4)
                z += step
            tube("wrail%d%.1f" % (s, y0), [(x, y0 + 0.02, -5.0), (x, y0 + 0.02, 5.0)], 0.018, "chrome", 4)
            tube("wtop%d%.1f" % (s, y0), [(x, y1 - 0.02, -5.0), (x, y1 - 0.02, 5.0)], 0.014, "rubber", 4)
        # cream band between the decks with the operator's name
        profile("cream%d" % s, [(-5.1, 2.25), (5.1, 2.25), (5.1, 2.55), (-5.1, 2.55)], 0.02, "paint2", bev=0.0,
                x0=s * 1.255)
        text("oper%d" % s, side_plane(s * 1.268, 2.4), "SEVEN ISLANDS TRANSPORT", 0.16, "decal_red",
             side_u(s, 0.2), 0.0, off=0.002)
        text("fleet%d" % s, side_plane(s * 1.255, 0.9), "SITC 1408", 0.1, "decal_white", side_u(s, -2.2), 0.0)
        for z in (-1.6, 0.4, 2.0):
            seam("panel%d%.1f" % (s, z), [(s * 1.252, 0.45, z), (s * 1.252, 1.3, z)], 0.006)
        rbox("route_s%d" % s, (s * 1.256, 1.75, -2.0 if s > 0 else 2.0), (0.01, 0.26, 0.5), "light", 0.0)
        text("route_st%d" % s, side_plane(s * 1.262, 1.75), "123", 0.15, "decal_dark", side_u(s, -2.0 if s > 0 else 2.0))
        tube("mir_arm%d" % s, [(s * 1.2, 2.0, -5.1), (s * 1.45, 2.05, -5.2), (s * 1.45, 1.85, -5.3)], 0.018, "dark", 4)
        rbox("mirror%d" % s, (s * 1.45, 1.7, -5.3), (0.16, 0.32, 0.05), "dark", 0.02)
        mud_flap("flap%d" % s, s * 1.0, 3.55, 0.5, 0.36, 0.3)
    # front: destination board, windscreen frame, lamps, wipers, plate
    rbox("dest", (0, 2.45, -5.27), (1.7, 0.28, 0.04), "light", 0.02)
    text("dest_t", front_plane(-5.295, 2.45), "123  COLABA DEPOT", 0.13, "decal_dark", off=0.002)
    tube("dest_f", [(-0.86, 2.3, -5.29), (0.86, 2.3, -5.29), (0.86, 2.6, -5.29), (-0.86, 2.6, -5.29)], 0.02, "dark", 4,
         cyclic=True)
    tube("ws_mid", [(0.0, 1.35, -5.28), (0.0, 2.05, -5.28)], 0.03, "dark", 4)
    tube("ws_mid_u", [(0.0, 2.75, -5.28), (0.0, 3.75, -5.28)], 0.03, "paint", 4)
    wipers(1.35, -5.27, (0.9, -0.1), 0.7, 0.0)
    for x in (-0.95, 0.95):
        round_lamp("head%s" % x, x, 0.75, -5.28, 0.12, hood=False)
        indicator("ind_f%s" % x, x * 1.12, 1.0, -5.26, "front", 0.12, 0.08)
        rbox("tail%s" % x, (x, 0.9, 5.27), (0.2, 0.35, 0.05), "tail", 0.03)
        indicator("ind_r%s" % x, x, 1.18, 5.27, "back", 0.18, 0.1)
        rbox("refl%s" % x, (x, 0.55, 5.3), (0.14, 0.05, 0.01), "reflector", 0.0)
    rbox("bumper_f", (0, 0.45, -5.3), (2.4, 0.22, 0.12), "dark", 0.06)
    rbox("bumper_r", (0, 0.42, 5.3), (2.4, 0.2, 0.12), "dark", 0.06)
    car_plate("plate_f", -5.36, 0.45, "front", "SI 01 B 1408", 0.5, 0.12)
    car_plate("plate_r", 5.36, 0.64, "back", "SI 01 B 1408", 0.5, 0.12)
    text("badge_f", front_plane(-5.255, 1.15), "SITC", 0.14, "decal_yellow", off=0.003)
    # rear: route number board, engine grille, emergency window
    rbox("route_r", (0, 3.25, 5.27), (0.6, 0.3, 0.04), "light", 0.01)
    text("route_rt", rear_plane(5.295, 3.25), "123", 0.18, "decal_dark", off=0.002)
    grille_slats("eng", 0, 0.82, 5.26, 1.5, 0.44, 8, "dark", 0.014, face="back")
    for x in (-0.82, 0.82):
        seam("eng_hinge%.1f" % x, [(x, 0.56, 5.27), (x, 1.12, 5.27)], 0.008)
    text("emerg", rear_plane(5.265, 2.15), "EMERGENCY EXIT", 0.07, "decal_white", off=0.002)
    for z in (-3.6, 2.9):
        for x in (-1.0, 1.0):
            wheel("w%s%s" % (x, z), (x, 0.5, z), 0.5, 0.32, "steel", segs=20, blocks=14)


# ------------------------------------------------------------- two-wheelers

def bar_controls(name, y, z, half, back=0.08, lever_mat="metal", mirror_h=0.25):
    """Handlebar with grips, levers, cables, switch pods and mirrors."""
    tube(name, [(-half, y, z + back), (-half * 0.45, y + 0.02, z), (half * 0.45, y + 0.02, z), (half, y, z + back)],
         0.016, "chrome", 6)
    for s in (-1, 1):
        x = s * half
        tube(name + "_grip%d" % s, [(x, y, z + back), (x + s * 0.11, y - 0.004, z + back + 0.02)], 0.022, "rubber", 6)
        cyl(name + "_end%d" % s, (x + s * 0.115, y - 0.004, z + back + 0.02), 0.02, 0.012, "x", "chrome", 8)
        rbox(name + "_sw%d" % s, (x - s * 0.03, y, z + back - 0.01), (0.05, 0.04, 0.045), "dark", 0.012, 1)
        cyl(name + "_perch%d" % s, (x - s * 0.06, y + 0.002, z + back - 0.03), 0.014, 0.03, "y", "metal", 6)
        tube(name + "_lever%d" % s, [(x - s * 0.06, y + 0.005, z + back - 0.04), (x + s * 0.04, y + 0.0, z + back - 0.08),
                                     (x + s * 0.11, y - 0.008, z + back - 0.06)], 0.007, lever_mat, 4)
        tube(name + "_cable%d" % s, [(x - s * 0.07, y + 0.01, z + back - 0.02), (x - s * 0.12, y + 0.08, z - 0.05),
                                     (s * 0.06, y - 0.06, z - 0.08), (s * 0.03, y - 0.25, z - 0.06)], 0.0055, "dark", 4)
        tube(name + "_mst%d" % s, [(x - s * 0.08, y + 0.01, z + back - 0.02), (x - s * 0.02, y + mirror_h, z + back - 0.04)],
             0.0065, "chrome", 4)
        rbox(name + "_mir%d" % s, (x - s * 0.03, y + mirror_h + 0.04, z + back - 0.05), (0.12, 0.08, 0.025), "dark", 0.012, 1)
        rbox(name + "_mirg%d" % s, (x - s * 0.03, y + mirror_h + 0.04, z + back - 0.035), (0.1, 0.065, 0.004), "chrome",
             0.0)


def disc_brake(name, x, c, r=0.11):
    ring(name, (x, c[1], c[2]), r, r * 0.55, 0.006, "x", "metal", 18)
    for k in range(6):
        a = math.tau * k / 6
        cyl(name + "_h%d" % k, (x + (0.004 if x > 0 else -0.004), c[1] + r * 0.78 * math.cos(a), c[2] + r * 0.78 * math.sin(a)),
            0.008, 0.004, "x", "seam", 6)
    rbox(name + "_cal", (x + (0.012 if x > 0 else -0.012), c[1] + r * 0.6, c[2] + r * 0.65), (0.03, 0.08, 0.06),
         "decal_red", 0.01, 1)


def spring(name, a, b, r, turns=7, wire=0.006, mat="decal_red"):
    pts = []
    n = turns * 6
    for k in range(n + 1):
        t = k / n
        ang = math.tau * turns * t
        pts.append((a[0] + (b[0] - a[0]) * t + r * math.cos(ang), a[1] + (b[1] - a[1]) * t,
                    a[2] + (b[2] - a[2]) * t + r * math.sin(ang)))
    tube(name, pts, wire, mat, 4)


def scooter():
    """Step-through scooter (the invented Hawa): apron with horn grille and
    badge, floorboard with rubber strips, round rear cowl with a side seam,
    stepped seat with a lip, grab rail and carrier, speedo in the headset,
    levers and cables, kick starter, side and centre stands, front disc."""
    profile("floor", [(-0.32, 0.26), (0.28, 0.26), (0.32, 0.34), (-0.3, 0.34)], 0.36, "dark", bev=0.03, segs=2)
    for k in range(6):
        rbox("strip%d" % k, (0, 0.345, -0.24 + k * 0.095), (0.3, 0.012, 0.04), "rubber", 0.004, 1)
    for s in (-1, 1):
        tube("floor_trim%d" % s, [(s * 0.18, 0.34, -0.32), (s * 0.18, 0.34, 0.3)], 0.01, "chrome", 4)
    # front apron (shield) with a bulge, and the leg shield behind
    profile("apron", [(-0.62, 0.22), (-0.72, 0.6), (-0.66, 1.05), (-0.52, 1.08), (-0.42, 0.62), (-0.36, 0.26)],
            0.46, "paint", bev=0.07, segs=3, taper=(0.8, 0.7, 1.08))
    grille_slats("horn", 0, 0.82, -0.705, 0.12, 0.1, 4, "chrome", 0.005)
    text("badge_f", front_plane(-0.705, 0.62), "HAWA", 0.045, "chrome", off=0.006)
    rbox("glovebox", (0, 0.78, -0.42), (0.26, 0.2, 0.06), "paint", 0.03, 2)
    rbox("hook", (0, 0.92, -0.39), (0.03, 0.04, 0.03), "chrome", 0.0)
    cyl("key", (0.08, 0.86, -0.39), 0.016, 0.012, "z", "chrome", 8)
    # rear cowl, seam, side badge, vents
    blob("cowl", (0, 0.56, 0.45), (0.2, 0.2, 0.42), "paint", 3)
    for s in (-1, 1):
        text("side_badge%d" % s, side_plane(s * 0.203, 0.6), "HAWA", 0.03, "chrome", side_u(s, 0.45), 0.0, off=0.004)
    for k in range(4):
        seam("vent%d" % k, [(0.192, 0.45 + k * 0.025, 0.48), (0.192, 0.45 + k * 0.025, 0.6)], 0.004, "dark")
    # seat: two steps with a raised lip, piping, base
    profile("seat", [(-0.06, 0.7), (-0.04, 0.78), (0.05, 0.81), (0.36, 0.8), (0.44, 0.84), (0.66, 0.85), (0.72, 0.9),
                     (0.78, 0.88), (0.8, 0.72)], 0.3, "seat", bev=0.06, segs=3, taper=(0.76, 0.8, 0.9))
    for s in (-1, 1):
        seam("seat_pipe%d" % s, [(s * 0.151, 0.74, -0.03), (s * 0.151, 0.74, 0.78)], 0.005, "trim")
    rbox("seat_base", (0, 0.7, 0.37), (0.28, 0.04, 0.84), "dark", 0.015)
    tube("grab", [(-0.16, 0.74, 0.5), (-0.17, 0.8, 0.78), (-0.1, 0.81, 0.9), (0.1, 0.81, 0.9), (0.17, 0.8, 0.78),
                  (0.16, 0.74, 0.5)], 0.014, "chrome", 6)
    for k in range(3):
        tube("carrier%d" % k, [(-0.1 + k * 0.1, 0.81, 0.78), (-0.1 + k * 0.1, 0.81, 0.9)], 0.008, "chrome", 4)
    # front: guard, stem, headset with speedo, controls
    blob("guard_f", (0, 0.36, -0.62), (0.1, 0.08, 0.2), "paint", 2)
    car_plate("plate_f", -0.81, 0.36, "front", "SI 04 S|3091", 0.14, 0.08, True)
    tube("stem", [(0, 0.95, -0.6), (0, 0.23, -0.62)], 0.03, "chrome")
    tube("fork_l", [(-0.07, 0.45, -0.62), (-0.07, 0.23, -0.62)], 0.018, "metal", 6)
    disc_brake("disc", -0.075, (0, 0.23, -0.62), 0.1)
    blob("head_cowl", (0, 1.06, -0.62), (0.17, 0.09, 0.12), "paint", 2)
    rbox("speedo_pod", (0, 1.11, -0.53), (0.16, 0.06, 0.06), "dark", 0.02, 1)
    cyl("speedo", (0, 1.12, -0.497), 0.038, 0.006, "z", "decal_white", 12)
    ring("speedo_r", (0, 1.12, -0.495), 0.045, 0.036, 0.01, "z", "chrome", 12)
    bar_controls("bar", 1.08, -0.6, 0.3, 0.06, mirror_h=0.15)
    round_lamp("head", 0, 1.06, -0.73, 0.06, hood=False)
    for s in (-1, 1):
        blob("ind_f%d" % s, (s * 0.16, 1.03, -0.7), (0.03, 0.02, 0.025), "indicator", 1)
        blob("ind_r%d" % s, (s * 0.12, 0.66, 0.85), (0.025, 0.018, 0.025), "indicator", 1)
    rbox("tail", (0, 0.66, 0.87), (0.14, 0.05, 0.04), "tail", 0.015)
    car_plate("plate_r", 0.885, 0.5, "back", "SI 04 S|3091", 0.18, 0.1, True)
    rbox("refl", (0, 0.42, 0.86), (0.06, 0.02, 0.008), "reflector", 0.0)
    # engine side: exhaust with shield, kick starter, stands
    cyl("exhaust", (0.16, 0.24, 0.45), 0.035, 0.36, "z", "chrome", 10)
    rbox("ex_shield", (0.185, 0.25, 0.45), (0.02, 0.06, 0.24), "dark", 0.008, 1)
    exhaust("ex_tip", 0.16, 0.24, 0.66, 0.06, 0.03)
    tube("kick", [(0.2, 0.36, 0.3), (0.22, 0.4, 0.46), (0.25, 0.4, 0.5)], 0.01, "metal", 4)
    rbox("kick_pad", (0.26, 0.4, 0.5), (0.04, 0.02, 0.06), "rubber", 0.006, 1)
    tube("sidestand", [(-0.12, 0.24, 0.05), (-0.16, 0.18, 0.32)], 0.01, "dark", 4)
    tube("mainstand", [(-0.12, 0.22, 0.3), (-0.12, 0.13, 0.42), (0.12, 0.13, 0.42), (0.12, 0.22, 0.3)], 0.01,
         "dark", 4)
    tube("brake_pedal", [(0.12, 0.3, -0.25), (0.14, 0.33, -0.12)], 0.01, "metal", 4)
    spring("shock_r", (0.12, 0.3, 0.6), (0.12, 0.55, 0.45), 0.022, 6)


def motorbike(with_wheels):
    """Commuter motorbike (the invented Daudh 100): tank with knee pads and
    badge, finned cylinder, crankcase covers, carburettor, chain and guard,
    twin rear shocks, fork gaiters, speedo nacelle, levers and cables, disc
    front and drum rear, grab rail, footrests, kick starter, side stand."""
    lt = vlib.lite()
    blob("tank", (0, 0.86, -0.25), (0.15, 0.1, 0.27), "paint", 3 if not lt else 2)
    cyl("tank_cap", (0, 0.955, -0.32), 0.035, 0.02, "y", "chrome", 10)
    for s in (-1, 1):
        blob("knee%d" % s, (s * 0.135, 0.84, -0.12), (0.02, 0.05, 0.08), "rubber", 1)
        text("tank_badge%d" % s, side_plane(s * 0.152, 0.87), "DAUDH", 0.035, "chrome", side_u(s, -0.3), 0.0, off=0.004)
        blob("side_panel%d" % s, (s * 0.1, 0.66, 0.12), (0.035, 0.09, 0.15), "paint", 1)
        text("sp_t%d" % s, side_plane(s * 0.136, 0.66), "100", 0.03, "decal_white", side_u(s, 0.12), 0.0, off=0.002)
    blob("seat", (0, 0.82, 0.25), (0.13, 0.05, 0.32), "seat", 2)
    blob("seat_lip", (0, 0.86, 0.5), (0.12, 0.025, 0.06), "seat", 1)
    seam("seat_pipe", [(-0.12, 0.83, 0.0), (0.0, 0.875, 0.0), (0.12, 0.83, 0.0)], 0.004, "trim")
    blob("tailpanel", (0, 0.72, 0.42), (0.11, 0.08, 0.26), "paint", 2)
    tube("grab", [(-0.12, 0.8, 0.35), (-0.13, 0.82, 0.55), (0, 0.83, 0.62), (0.13, 0.82, 0.55), (0.12, 0.8, 0.35)],
         0.012, "chrome", 6)
    # engine: crankcase, finned cylinder, covers, carb
    rbox("engine", (0, 0.42, -0.12), (0.24, 0.24, 0.34), "metal", 0.06)
    cyl("cyl_head", (0, 0.6, -0.28), 0.07, 0.2, "x", "metal", 10)
    for k in range(5 if not lt else 3):
        cyl("fin%d" % k, (0, 0.53 + k * 0.035, -0.29 + k * 0.012), 0.1, 0.012, "y", "metal", 12)
    cyl("spark", (0, 0.72, -0.31), 0.012, 0.04, "y", "dark", 6)
    lathe("cover_r", [(0.0, 0.0), (0.11, 0.0), (0.1, 0.025), (0.06, 0.04), (0.0, 0.04)], (0.12, 0.4, -0.08), "chrome",
          16, "x")
    lathe("cover_l", [(0.0, 0.0), (0.08, 0.0), (0.075, -0.03), (0.0, -0.035)], (-0.12, 0.38, -0.02), "metal", 14, "x")
    rbox("carb", (0.0, 0.58, -0.06), (0.08, 0.07, 0.08), "metal", 0.01, 1)
    blob("airbox", (0.0, 0.62, 0.06), (0.06, 0.06, 0.06), "dark", 1)
    tube("frame", [(0, 0.82, -0.52), (0, 0.48, -0.36), (0, 0.32, 0.05), (0, 0.7, 0.6)], 0.025, "dark")
    tube("frame_top", [(0, 0.85, -0.52), (0, 0.78, 0.0), (0, 0.76, 0.4)], 0.02, "dark")
    # fork with gaiters, guard, nacelle, speedo, controls
    for s in (-1, 1):
        tube("fork%d" % s, [(s * 0.07, 0.98, -0.6), (s * 0.07, 0.3, -0.7)], 0.02, "chrome", 6)
        for k in range(4):
            cyl("gaiter%d%d" % (s, k), (s * 0.07, 0.62 - k * 0.04, -0.655 + k * 0.006), 0.028, 0.025, "y", "rubber", 8)
    blob("guard_f", (0, 0.5, -0.7), (0.07, 0.05, 0.22), "paint", 2)
    car_plate("plate_f", -0.92, 0.5, "front", "SI 05|K 6020", 0.12, 0.08, True)
    blob("head", (0, 0.98, -0.66), (0.11, 0.11, 0.09), "paint", 2)
    round_lamp("lamp", 0, 0.98, -0.74, 0.07, hood=False)
    rbox("nacelle", (0, 1.07, -0.62), (0.2, 0.06, 0.1), "dark", 0.02, 1)
    for k, x in enumerate((-0.045, 0.045)):
        cyl("dial%d" % k, (x, 1.1, -0.57), 0.035, 0.006, "z", "decal_white", 12)
        ring("dialr%d" % k, (x, 1.1, -0.566), 0.04, 0.032, 0.008, "z", "chrome", 12)
    bar_controls("bar", 1.04, -0.56, 0.32, 0.1, mirror_h=0.16)
    for s in (-1, 1):
        blob("ind_f%d" % s, (s * 0.16, 0.95, -0.66), (0.03, 0.02, 0.025), "indicator", 1)
        tube("ind_fs%d" % s, [(s * 0.08, 0.95, -0.66), (s * 0.14, 0.95, -0.66)], 0.006, "dark", 4)
        blob("ind_r%d" % s, (s * 0.14, 0.7, 0.66), (0.03, 0.02, 0.025), "indicator", 1)
        tube("ind_rs%d" % s, [(s * 0.05, 0.7, 0.66), (s * 0.12, 0.7, 0.66)], 0.006, "dark", 4)
        tube("peg%d" % s, [(s * 0.1, 0.32, 0.02), (s * 0.24, 0.32, 0.02)], 0.015, "rubber", 6)
        tube("ppeg%d" % s, [(s * 0.1, 0.42, 0.42), (s * 0.2, 0.42, 0.44)], 0.012, "rubber", 6)
        tube("ppeg_br%d" % s, [(s * 0.06, 0.55, 0.32), (s * 0.1, 0.42, 0.42)], 0.01, "dark", 4)
        spring("shock%d" % s, (s * 0.11, 0.34, 0.6), (s * 0.11, 0.72, 0.38), 0.022, 7 if not lt else 4)
        tube("shock_rod%d" % s, [(s * 0.11, 0.34, 0.6), (s * 0.11, 0.72, 0.38)], 0.01, "chrome", 4)
    tube("exhaust", [(0.04, 0.55, -0.3), (0.12, 0.34, -0.25), (0.16, 0.3, 0.1), (0.17, 0.38, 0.62)], 0.032, "chrome", 8)
    rbox("ex_shield", (0.205, 0.34, 0.3), (0.02, 0.06, 0.3), "metal", 0.008, 1)
    exhaust("ex_tip", 0.17, 0.39, 0.66, 0.06, 0.03)
    # chain on the left, guard, sprockets
    cyl("sprocket_f", (-0.11, 0.33, 0.0), 0.05, 0.01, "x", "metal", 12)
    cyl("sprocket_r", (-0.1, 0.3, 0.7), 0.09, 0.01, "x", "metal", 14)
    for y0, y1 in ((0.38, 0.39), (0.28, 0.21)):
        tube("chain%.2f" % y0, [(-0.105, y0, 0.0), (-0.1, y1, 0.7)], 0.007, "dark", 4)
    profile("chainguard", [(-0.05, 0.37), (0.62, 0.38), (0.72, 0.36), (0.72, 0.4), (0.6, 0.43), (-0.05, 0.41)], 0.02,
            "paint", bev=0.0, x0=-0.125)
    lathe("drum", [(0.0, -0.02), (0.1, -0.02), (0.1, 0.03), (0.0, 0.035)], (0.06, 0.3, 0.7), "metal", 14, "x")
    disc_brake("disc", 0.07, (0, 0.3, -0.7), 0.1)
    tube("swing", [(0, 0.34, 0.08), (0.08, 0.3, 0.7)], 0.022, "dark")
    tube("swing_l", [(0, 0.34, 0.08), (-0.08, 0.3, 0.7)], 0.022, "dark")
    tube("kick", [(0.15, 0.42, 0.05), (0.18, 0.5, 0.2), (0.22, 0.5, 0.24)], 0.01, "metal", 4)
    rbox("kick_pad", (0.23, 0.5, 0.24), (0.03, 0.02, 0.05), "rubber", 0.006, 1)
    tube("gear_pedal", [(-0.13, 0.36, -0.05), (-0.16, 0.34, -0.18)], 0.01, "metal", 4)
    tube("brake_pedal", [(0.13, 0.32, 0.0), (0.16, 0.31, -0.16)], 0.01, "metal", 4)
    tube("sidestand", [(-0.1, 0.28, 0.05), (-0.13, 0.25, 0.32)], 0.01, "dark", 4)
    rbox("tail", (0, 0.72, 0.68), (0.1, 0.05, 0.04), "tail", 0.015)
    car_plate("plate_r", 0.845, 0.6, "back", "SI 05|K 6020", 0.18, 0.1, True)
    rbox("refl", (0, 0.52, 0.7), (0.06, 0.02, 0.008), "reflector", 0.0)
    blob("guard_r", (0, 0.58, 0.68), (0.06, 0.04, 0.16), "paint", 1)
    if with_wheels:
        wheel("wf", (0, 0.3, -0.7), 0.3, 0.1, "spokes", 0.82, segs=20, blocks=14)
        wheel("wr", (0, 0.3, 0.7), 0.3, 0.11, "spokes", 0.82, segs=20, blocks=14)


# ------------------------------------------------------------------ tempo

def tempo(with_wheels):
    """Small delivery tempo (the invented Bail): rounded cab with an
    interior, steps and a roof rack, plank bed with tie hooks, tarp roped
    down, tailgate on chains, painted HORN PLEASE."""
    lt = vlib.lite()
    cab = profile("cab", [(-2.12, 0.5), (-2.18, 1.0), (-2.08, 1.78), (-1.95, 2.02), (-1.0, 2.04), (-0.95, 0.5)],
                  1.66, "paint", bev=0.12, segs=3)
    arch_cut(cab, [(0, 0.36, -1.5)], 0.42, 2.0)
    boolean(cab, rbox("cab_well", (0, 1.3, -1.45), (1.54, 1.38, 0.92), "interior", 0.0))
    for s in (-1, 1):
        boolean(cab, rbox("win_cut%d" % s, (s * 0.83, 1.58, -1.5), (0.3, 0.52, 0.66), "interior", 0.0))
    boolean(cab, rbox("ws_cut", (0, 1.5, -2.12), (1.36, 0.58, 0.3), "interior", 0.0))
    profile("screen", [(-2.2, 1.18), (-2.11, 1.8), (-2.05, 1.8), (-2.14, 1.18)], 1.42, "glass", bev=0.0)
    tube("ws_seal", [(-0.68, 1.2, -2.16), (0.68, 1.2, -2.16), (0.68, 1.79, -2.09), (-0.68, 1.79, -2.09)], 0.014,
         "rubber", 4, cyclic=True)
    for s in (-1, 1):
        x = s * 0.835
        rbox("side_glass%d" % s, (x, 1.58, -1.5), (0.012, 0.52, 0.66), "glass", 0.0)
        tube("sg_seal%d" % s, [(x, 1.32, -1.83), (x, 1.84, -1.83), (x, 1.84, -1.17), (x, 1.32, -1.17)], 0.012, "rubber",
             4, cyclic=True)
        seam("door_f%d" % s, [(s * 0.831, 0.62, -1.92), (s * 0.831, 1.9, -1.92)])
        seam("door_r%d" % s, [(s * 0.831, 0.62, -1.05), (s * 0.831, 1.92, -1.05)])
        seam("door_b%d" % s, [(s * 0.831, 0.62, -1.92), (s * 0.831, 0.62, -1.05)])
        handle("hdl%d" % s, s * 0.83, 1.22, -1.16, "chrome")
        for y in (0.9, 1.5):
            hinge("hng%d%.1f" % (s, y), s * 0.83, y, -1.9, "dark")
        rbox("cstep%d" % s, (s * 0.82, 0.48, -1.4), (0.18, 0.04, 0.5), "metal", 0.01, 1)
        tube("cstep_br%d" % s, [(s * 0.74, 0.55, -1.6), (s * 0.82, 0.48, -1.6)], 0.012, "dark", 4)
        wing_mirror("mirror%d" % s, s * 0.92, 1.55, -1.95, "dark", door=True)
        tube("mir_arm%d" % s, [(s * 0.83, 1.4, -1.95), (s * 0.95, 1.45, -1.95)], 0.012, "dark", 4)
        indicator("rep%d" % s, s * 0.83, 1.0, -2.0, "right" if s > 0 else "left", 0.06, 0.04)
        text("door_txt%d" % s, side_plane(s * 0.834, 0.95), "BAIL", 0.09, "decal_white", side_u(s, -1.48), 0.0,
             off=0.002)
    seam("cab_roof", [(-0.7, 2.045, -1.9), (0.7, 2.045, -1.9)])
    # roof rack over the cab
    for s in (-1, 1):
        tube("rack_l%d" % s, [(s * 0.72, 2.04, -1.95), (s * 0.74, 2.18, -1.9), (s * 0.74, 2.18, -1.05),
                              (s * 0.72, 2.04, -1.0)], 0.016, "dark", 6)
    for k in range(4):
        tube("rack_x%d" % k, [(-0.74, 2.18, -1.85 + k * 0.26), (0.74, 2.18, -1.85 + k * 0.26)], 0.012, "dark", 4)
    if not lt:
        for k in range(3):
            rbox("rack_box%d" % k, (-0.3 + k * 0.32, 2.3, -1.45 + (k % 2) * 0.1), (0.3, 0.22, 0.32), "wood", 0.02, 1)
        tube("rack_rope", [(-0.74, 2.18, -1.6), (-0.4, 2.42, -1.55), (0.4, 2.42, -1.45), (0.74, 2.18, -1.4)], 0.008,
             "rope", 4)
    # chassis, fuel tank, bed with planks and hooks
    rbox("chassis", (0, 0.55, 0.2), (1.5, 0.18, 4.3), "dark", 0.04)
    cyl("tank", (-0.62, 0.55, -0.6), 0.14, 0.5, "z", "metal", 12)
    for z in (-0.75, -0.45):
        tube("tank_strap%.2f" % z, vlib.arc((-0.62, 0.55, z), 0.145, 0, math.tau, 10, "xy"), 0.008, "dark", 4)
    profile("bed", [(-0.9, 0.62), (2.15, 0.62), (2.15, 1.18), (-0.9, 1.18)], 1.72, "paint2", bev=0.04, segs=2)
    for s in (-1, 1):
        for y in (0.76, 0.9, 1.04):
            seam("plank%d%.2f" % (s, y), [(s * 0.861, y, -0.88), (s * 0.861, y, 2.13)], 0.005, "dark")
        for k in range(5):
            z = -0.7 + k * 0.7
            rbox("post%d%d" % (s, k), (s * 0.865, 0.9, z), (0.02, 0.56, 0.06), "metal", 0.0)
            tube("hook%d%d" % (s, k), [(s * 0.87, 1.0, z), (s * 0.9, 0.98, z), (s * 0.9, 1.04, z)], 0.008, "metal", 4)
        tube("bed_rail%d" % s, [(s * 0.86, 1.18, -0.9), (s * 0.86, 1.18, 2.15)], 0.02, "metal", 4)
    for y in (0.76, 0.9, 1.04):
        seam("tg_plank%.2f" % y, [(-0.84, y, 2.151), (0.84, y, 2.151)], 0.005, "dark")
    text("horn", rear_plane(2.152, 0.84), "HORN PLEASE", 0.085, "decal_yellow", off=0.002)
    text("ok", rear_plane(2.152, 1.0), "USE DIPPER AT NIGHT", 0.04, "decal_white", off=0.002)
    for s in (-1, 1):
        cyl("tg_hinge%d" % s, (s * 0.6, 0.64, 2.16), 0.02, 0.12, "x", "metal", 8)
        n = 8
        pts = []
        for k in range(n + 1):
            t = k / n
            pts.append((s * 0.84, 1.16 - 0.36 * t + 0.12 * (1 - (2 * t - 1) ** 2), 2.15 - 0.02 + 0.0 * t))
        tube("tg_chain%d" % s, [(s * 0.86, 1.15, 1.9), (s * 0.87, 1.0, 2.05), (s * 0.87, 0.98, 2.13)], 0.007, "metal", 4)
    # tarp with ropes and bows
    profile("tarp", [(-0.85, 1.12), (-0.85, 1.85), (-0.6, 2.05), (1.9, 2.05), (2.1, 1.85), (2.1, 1.12)],
            1.62, "canopy", bev=0.1, segs=2)
    for k in range(5):
        z = -0.7 + k * 0.7
        seam("tarp_bow%d" % k, [(-0.811, 1.15, z), (-0.811, 1.85, z), (-0.7, 2.051, z), (0.7, 2.051, z), (0.811, 1.85, z),
                                (0.811, 1.15, z)], 0.008, "canopy")
    for s in (-1, 1):
        pts = []
        for k in range(9):
            z = -0.7 + k * 0.35
            pts.append((s * 0.83, 1.0 if k % 2 == 0 else 1.7, z))
        tube("tarp_rope%d" % s, pts, 0.008, "rope", 4)
        tube("tarp_hem%d" % s, [(s * 0.815, 1.16, -0.85), (s * 0.815, 1.16, 2.1)], 0.012, "canopy", 4)
        for k in range(5):
            cyl("eyelet%d%d" % (s, k), (s * 0.813, 1.18, -0.52 + k * 0.7), 0.014, 0.008, "x", "chrome", 6)
    tube("tarp_rope_r", [(-0.84, 1.1, 2.12), (-0.5, 1.75, 2.13), (0.0, 1.2, 2.14), (0.5, 1.75, 2.13), (0.84, 1.1, 2.12)],
         0.008, "rope", 4)
    # front: grille, lamps, bumper, plates, badge, wipers
    grille_slats("grille", 0, 0.85, -2.18, 0.7, 0.24, 5, "chrome", 0.01)
    text("badge_f", front_plane(-2.2, 1.04), "BAIL", 0.06, "chrome", off=0.004)
    for x in (-0.62, 0.62):
        round_lamp("head%.1f" % x, x, 0.92, -2.18, 0.09, hood=False)
        indicator("ind_f%.1f" % x, x * 1.18, 0.7, -2.16, "front", 0.08, 0.06)
        rbox("tail%.1f" % x, (x, 0.8, 2.17), (0.14, 0.12, 0.04), "tail", 0.02)
        rbox("tail_i%.1f" % x, (x, 0.68, 2.17), (0.14, 0.06, 0.04), "indicator", 0.01)
        rbox("refl%.1f" % x, (x * 1.15, 1.1, 2.155), (0.1, 0.03, 0.008), "reflector", 0.0)
    rbox("bumper_f", (0, 0.55, -2.2), (1.64, 0.14, 0.1), "dark", 0.05)
    rbox("bumper_r", (0, 0.5, 2.2), (1.6, 0.1, 0.08), "dark", 0.03)
    car_plate("plate_f", -2.255, 0.58, "front", "SI 06 C 5150", 0.44, 0.1)
    car_plate("plate_r", 2.155, 0.66, "back", "SI 06 C|5150", 0.3, 0.13, True)
    wipers(1.2, -2.16, (0.6, 0.0), 0.5, 0.3)
    for s in (-1, 1):
        rbox("guard_r%d" % s, (s * 0.8, 0.88, 1.5), (0.26, 0.04, 0.95), "dark", 0.015, 1)
        mud_flap("flap_r%d" % s, s * 0.8, 2.0, 0.6, 0.24, 0.24)
        mud_flap("flap_f%d" % s, s * 0.78, -1.0, 0.5, 0.2, 0.16)
    tube("exhaust", [(0.5, 0.45, -0.8), (0.55, 0.42, 1.2), (0.6, 0.4, 1.9)], 0.03, "metal", 6)
    exhaust("ex_tip", 0.6, 0.4, 1.95, 0.08, 0.032)
    # interior
    dash(-2.08, -1.92, 1.3, 0.75, 0.42, "dash", "classic")
    steering(0.42, 1.35, -1.78, 0.75, 0.19)
    seat("bench", 0, -1.3, 0.88, 0.62, w=1.4, d=0.42, back_h=0.6, headrest=False, tilt=0.12)
    gear_lever(-0.05, 0.62, -1.7, 0.42)
    mirror_garland("rvm", 0, 1.86, -2.0, 0.14)
    sun_visors(1.94, -1.95, (-0.38, 0.4))
    door_cards(0.77, [(-1.9, -1.08)], 1.12, "trim")
    if with_wheels:
        for z in (-1.5, 1.5):
            for x in (-0.8, 0.8):
                wheel("w%s%s" % (x, z), (x, 0.36, z), 0.36, 0.22, "steel", segs=20, blocks=14)


# ------------------------------------------------------------------ table

LITE_KINDS = {"taxi", "hatch", "bus", "motorbike", "tempo", "police_jeep_body"}

BUILDS = {
    "taxi": lambda: taxi(False), "taxi_body": lambda: taxi(True),
    "hatch": lambda: hatch(False), "hatch_body": lambda: hatch(True),
    "bus": bus,
    "auto": lambda: auto(False), "auto_body": lambda: auto(True),
    "police_jeep": lambda: police_jeep(True), "police_jeep_body": lambda: police_jeep(False),
    "scooter_body": scooter,
    "motorbike": lambda: motorbike(True), "motorbike_body": lambda: motorbike(False),
    "tempo": lambda: tempo(True), "tempo_body": lambda: tempo(False),
    "wheel": lambda: wheel_unit("alloy5"), "wheel_steel": lambda: wheel_unit("steel_cap"),
    "wheel_spoke": lambda: wheel_unit("spokes"),
}


def main():
    import fleet
    for k, fn in fleet.builds().items():
        BUILDS.setdefault(k, fn)       # the hand-built models win
    LITE_KINDS.update(fleet.lite_kinds())
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    only = sys.argv[2:]
    out_dir = os.path.join(root, "art", "vehicles")
    for kind, fn in BUILDS.items():
        if only and not any(kind == o or (o.endswith("*") and kind.startswith(o[:-1])) for o in only):
            continue
        clear()
        vlib.LITE[0] = kind in LITE_KINDS
        fn()
        finish(kind, out_dir, ground=not kind.startswith("wheel"))


if __name__ == "__main__":
    main()
