"""Modelling helpers for build_vehicles.py (headless Blender, bpy 5.x).

Godot space throughout: +Y up, fronts face -Z, origin on the ground. G()
turns a Godot point into Blender space (a proper rotation, so a face wound
counter-clockwise seen from outside keeps its outward normal).

Shapes: bevelled side profiles, rounded boxes, cylinders, blobs, tubes,
lathed rings (tyres, rims, lamp bezels), and flat decals (shut lines, text,
badges) laid on a Plane a few millimetres off a surface. Text uses a small
stroke font of our own (A-Z, 0-9, a few signs), so plates and slogans are
geometry and need no texture.
"""
import math
import os

import bpy  # noqa: F401  (bpy first: it sets up bmesh)
import bmesh
from mathutils import Vector

MATS = ["paint", "paint2", "dark", "canopy", "glass", "chrome", "light", "tail", "seat", "tyre", "rim", "plate",
        "indicator", "reflector", "interior", "dash", "trim", "seam", "rubber", "metal", "decal_dark",
        "decal_white", "decal_red", "decal_yellow", "decal_blue", "garland", "charm", "wood", "rope", "cng"]

LITE = [False]      # traffic-only kinds: fewer segments, no small interior bits


def lite():
    return LITE[0]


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


def obj_from_bm(name, bm, mat, recalc=True):
    me = bpy.data.meshes.new(name)
    if recalc:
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


def profile(name, pts, width, mat, bev=0.06, segs=3, taper=None, x0=0.0, skip=()):
    """Side profile [(z, y), ...] in Godot space, extruded across `width`.
    `taper` (y_from, scale, y_to): vertices above y_from are pulled in towards
    the centre line, for tumblehome on cabins and rounded tops. `skip` lists
    profile edges (i -> i+1) left open, e.g. a cabin's floor."""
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
    n = len(pts)
    if not skip:
        bm.faces.new(rings[0])
        bm.faces.new(list(reversed(rings[1])))
    else:
        for r in (rings[0], list(reversed(rings[1]))):
            bm.faces.new(r)
    for i in range(n):
        if i in skip:
            continue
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
        bevel(ob, min(bev, min(s) * 0.49), _segs(s, segs), 30.0)
    return ob


def _segs(s, segs):
    """Small parts and traffic-only kinds get single-segment bevels."""
    return 1 if lite() or max(s) < 0.3 else segs


def tbox(name, c, s, mat, rot=(0.0, 0.0, 0.0), bev=0.0, segs=1):
    """Box rotated by Euler angles (radians, Godot x, y, z, applied x then y then z)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        p = Vector((v.co.x * s[0], v.co.z * s[1], -v.co.y * s[2]))
        p = _rot(p, rot)
        v.co = G(c[0] + p.x, c[1] + p.y, c[2] + p.z)
    ob = obj_from_bm(name, bm, mat)
    if bev > 0:
        bevel(ob, min(bev, min(s) * 0.49), _segs(s, segs), 30.0)
    return ob


def _rot(p, rot):
    x, y, z = p.x, p.y, p.z
    a, b, c = rot
    y, z = y * math.cos(a) - z * math.sin(a), y * math.sin(a) + z * math.cos(a)
    x, z = x * math.cos(b) + z * math.sin(b), -x * math.sin(b) + z * math.cos(b)
    x, y = x * math.cos(c) - y * math.sin(c), x * math.sin(c) + y * math.cos(c)
    return Vector((x, y, z))


def cyl(name, c, r, depth, axis, mat, segs=14, bev=0.0, r2=None):
    """Cylinder (or cone with r2) along Godot axis 'x', 'y' or 'z'."""
    if lite():
        segs = max(6, segs * 2 // 3)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=depth)
    for v in bm.verts:
        p = Vector(v.co)    # along Blender z
        if axis == "x":
            g = (p.z, p.y, p.x)
        elif axis == "y":
            g = (p.x, p.z, p.y)
        else:
            g = (p.x, p.y, -p.z)
        v.co = G(c[0] + g[0], c[1] + g[1], c[2] + g[2])
    ob = obj_from_bm(name, bm, mat)
    if bev > 0:
        bevel(ob, bev, 2, 30.0)
    return ob


def blob(name, c, s, mat, subdiv=2):
    """Smooth ellipsoid (scooter cowls, seats, tanks, lamps)."""
    if lite():
        subdiv = min(subdiv, 1)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    for v in bm.verts:
        p = v.co
        v.co = G(c[0] + p.x * s[0], c[1] + p.z * s[1], c[2] - p.y * s[2])
    return obj_from_bm(name, bm, mat)


def uvsphere(name, c, s, mat, segs=10, rings=6):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    for v in bm.verts:
        p = v.co
        v.co = G(c[0] + p.x * s[0], c[1] + p.z * s[1], c[2] - p.y * s[2])
    return obj_from_bm(name, bm, mat)


def tube(name, pts, r, mat, sides=6, cyclic=False, smooth=False):
    """Tube through Godot points (frames, bars, pillars). sides 4 or 8."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 0 if sides <= 6 else (1 if sides <= 8 else 2)
    if lite():
        cu.bevel_resolution = 0
    cu.use_fill_caps = not cyclic
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (*G(*p), 1.0)
    sp.use_cyclic_u = cyclic
    ob = link(bpy.data.objects.new(name, cu))
    ob.data.materials.append(bpy.data.materials[mat])
    return ob


def arc(c, r, a0, a1, n, plane="yz"):
    """Points on an arc around c. plane 'yz' (wheel arches), 'xy', 'xz'."""
    out = []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        if plane == "yz":
            out.append((c[0], c[1] + r * math.sin(a), c[2] + r * math.cos(a)))
        elif plane == "xy":
            out.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a), c[2]))
        else:
            out.append((c[0] + r * math.cos(a), c[1], c[2] + r * math.sin(a)))
    return out


def arch_cut(ob, wheels, r, width):
    """Boolean out a wheel arch round each wheel centre (x, y, z)."""
    for i, w in enumerate(wheels):
        cutter = cyl("cut%d" % i, w, r, width, "x", "dark", segs=24)
        boolean(ob, cutter)


def boolean(ob, cutter, op="DIFFERENCE"):
    m = ob.modifiers.new("bool%d" % len(ob.modifiers), "BOOLEAN")
    m.operation = op
    m.solver = "EXACT"
    m.object = cutter
    cutter.hide_render = True
    cutter["cutter"] = True
    return cutter


def cutter_box(name, c, s):
    return rbox(name, c, s, "dark", 0.0)


def lamp(name, c, r, face, mat="light", depth=0.06, segs=12):
    """Round lamp facing 'front' (-z) or 'back' (+z)."""
    z = c[2] + (-depth * 0.3 if face == "front" else depth * 0.3)
    return cyl(name, (c[0], c[1], z), r, depth, "z", mat, segs=segs)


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


# ------------------------------------------------------------- lathe

def lathe(name, loop, c, mat, segs=24, axis="x", phase=0.0):
    """Revolve a closed cross-section loop [(radius, offset), ...] around a
    Godot axis through c. Rings for tyres, rims, bezels and drums."""
    if lite():
        segs = max(8, segs * 3 // 4)
    bm = bmesh.new()
    rings = []
    for k in range(segs):
        a = phase + math.tau * k / segs
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for r, o in loop:
            if axis == "x":
                p = (c[0] + o, c[1] + r * ca, c[2] + r * sa)
            elif axis == "z":
                p = (c[0] + r * ca, c[1] + r * sa, c[2] + o)
            else:
                p = (c[0] + r * ca, c[1] + o, c[2] + r * sa)
            ring.append(bm.verts.new(G(*p)))
        rings.append(ring)
    n = len(loop)
    for k in range(segs):
        a, b = rings[k], rings[(k + 1) % segs]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new([a[i], a[j], b[j], b[i]])
    return obj_from_bm(name, bm, mat)


def ring(name, c, r_out, r_in, depth, axis, mat, segs=20):
    """Flat annulus with depth (bezels, rim lips)."""
    h = depth * 0.5
    return lathe(name, [(r_in, -h), (r_out, -h), (r_out, h), (r_in, h)], c, mat, segs, axis)


def sector_box(bm, c, r0, r1, a0, a1, x0, x1, base=True):
    """Annular sector block round the x axis (tread blocks, spokes). base
    False leaves out the inner face (hidden against a carcass)."""
    vs = []
    for x in (x0, x1):
        for r in (r0, r1):
            for a in (a0, a1):
                vs.append(bm.verts.new(G(c[0] + x, c[1] + r * math.cos(a), c[2] + r * math.sin(a))))
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    if base:
        f.append((0, 4, 5, 1))
    for q in f:
        bm.faces.new([vs[i] for i in q])


# ------------------------------------------------------------- decals

class Plane:
    """A flat frame for decals: origin o, unit axes u (right) and v (up) as
    seen from outside; the decal faces n = u x v."""

    def __init__(self, o, u, v):
        self.o = Vector(o)
        self.u = Vector(u).normalized()
        self.v = Vector(v).normalized()
        self.n = self.u.cross(self.v).normalized()

    def p(self, a, b, off=0.0):
        q = self.o + self.u * a + self.v * b + self.n * off
        return (q.x, q.y, q.z)


def front_plane(z, y=0.0, x=0.0):
    return Plane((x, y, z), (-1, 0, 0), (0, 1, 0))


def rear_plane(z, y=0.0, x=0.0):
    return Plane((x, y, z), (1, 0, 0), (0, 1, 0))


def side_plane(x, y=0.0, z=0.0):
    """Side of the vehicle at x (sign picks the side); u runs to the rear on
    the left (-x) side and to the front on the right."""
    if x < 0:
        return Plane((x, y, z), (0, 0, 1), (0, 1, 0))
    return Plane((x, y, z), (0, 0, -1), (0, 1, 0))


def top_plane(y, x=0.0, z=0.0, slope=0.0):
    """Upward-facing plane; slope = dy/dz along the length."""
    return Plane((x, y, z), (1, 0, 0), Vector((0, -slope, -1)).normalized())


def side_u(x, z):
    """Plane u coordinate of a Godot z on a side plane through z = 0."""
    return z if x < 0 else -z


def quads(name, plane, polys, mat, off=0.003):
    """Flat convex polygons [(a, b), ...] (counter-clockwise seen from outside)."""
    bm = bmesh.new()
    for poly in polys:
        vs = [bm.verts.new(G(*plane.p(a, b, off))) for a, b in poly]
        bm.faces.new(vs)
    if not polys:
        bm.free()
        return None
    return obj_from_bm(name, bm, mat, recalc=False)


def stroke_quads(polylines, t, closed=False):
    out = []
    for line in polylines:
        pts = list(line) + ([line[0]] if closed else [])
        for p, q in zip(pts, pts[1:]):
            dx, dy = q[0] - p[0], q[1] - p[1]
            ln = math.hypot(dx, dy)
            if ln < 1e-6:
                continue
            ux, uy = dx / ln, dy / ln
            ex, ey = ux * t * 0.5, uy * t * 0.5
            nx, ny = -uy * t * 0.5, ux * t * 0.5
            out.append([(p[0] - ex - nx, p[1] - ey - ny), (q[0] + ex - nx, q[1] + ey - ny),
                        (q[0] + ex + nx, q[1] + ey + ny), (p[0] - ex + nx, p[1] - ey + ny)])
    return out


def strokes(name, plane, polylines, t, mat, off=0.003, closed=False):
    return quads(name, plane, stroke_quads(polylines, t, closed), mat, off)


def rrect(cx, cy, w, h, r, n=3):
    """Closed rounded rectangle polyline (counter-clockwise)."""
    r = min(r, w * 0.5, h * 0.5)
    pts = []
    for qx, qy, a0 in ((1, -1, -math.pi / 2), (1, 1, 0.0), (-1, 1, math.pi / 2), (-1, -1, math.pi)):
        ox, oy = cx + qx * (w * 0.5 - r), cy + qy * (h * 0.5 - r)
        for i in range(n + 1):
            a = a0 + (math.pi / 2) * i / n
            pts.append((ox + r * math.cos(a), oy + r * math.sin(a)))
    return pts


def disc_poly(cx, cy, r, n=12, ry=None):
    ry = r if ry is None else ry
    return [(cx + r * math.cos(math.tau * i / n), cy + ry * math.sin(math.tau * i / n)) for i in range(n)]


def rect_poly(cx, cy, w, h):
    return [(cx - w / 2, cy - h / 2), (cx + w / 2, cy - h / 2), (cx + w / 2, cy + h / 2), (cx - w / 2, cy + h / 2)]


# Stroke font on a 4 x 6 grid; each glyph a list of polylines.
_O = [(1, 0), (0, 1), (0, 5), (1, 6), (3, 6), (4, 5), (4, 1), (3, 0), (1, 0)]
_P = [(0, 0), (0, 6), (3, 6), (4, 5), (4, 4), (3, 3), (0, 3)]
FONT = {
    "A": [[(0, 0), (0, 4), (2, 6), (4, 4), (4, 0)], [(0, 3), (4, 3)]],
    "B": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 4), (3, 3), (0, 3)], [(3, 3), (4, 2), (4, 1), (3, 0), (0, 0)]],
    "C": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0), (3, 0), (4, 1)]],
    "D": [[(0, 0), (0, 6), (2, 6), (4, 4), (4, 2), (2, 0), (0, 0)]],
    "E": [[(4, 6), (0, 6), (0, 0), (4, 0)], [(0, 3), (3, 3)]],
    "F": [[(4, 6), (0, 6), (0, 0)], [(0, 3), (3, 3)]],
    "G": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0), (3, 0), (4, 1), (4, 3), (2, 3)]],
    "H": [[(0, 0), (0, 6)], [(4, 0), (4, 6)], [(0, 3), (4, 3)]],
    "I": [[(2, 0), (2, 6)], [(1, 6), (3, 6)], [(1, 0), (3, 0)]],
    "J": [[(4, 6), (4, 1), (3, 0), (1, 0), (0, 1)]],
    "K": [[(0, 0), (0, 6)], [(4, 6), (0, 2)], [(1, 3), (4, 0)]],
    "L": [[(0, 6), (0, 0), (4, 0)]],
    "M": [[(0, 0), (0, 6), (2, 3), (4, 6), (4, 0)]],
    "N": [[(0, 0), (0, 6), (4, 0), (4, 6)]],
    "O": [_O],
    "P": [_P],
    "Q": [_O, [(2, 2), (4, 0)]],
    "R": [_P, [(2, 3), (4, 0)]],
    "S": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 4), (1, 3), (3, 3), (4, 2), (4, 1), (3, 0), (1, 0), (0, 1)]],
    "T": [[(0, 6), (4, 6)], [(2, 6), (2, 0)]],
    "U": [[(0, 6), (0, 1), (1, 0), (3, 0), (4, 1), (4, 6)]],
    "V": [[(0, 6), (2, 0), (4, 6)]],
    "W": [[(0, 6), (1, 0), (2, 3), (3, 0), (4, 6)]],
    "X": [[(0, 0), (4, 6)], [(0, 6), (4, 0)]],
    "Y": [[(0, 6), (2, 3), (4, 6)], [(2, 3), (2, 0)]],
    "Z": [[(0, 6), (4, 6), (0, 0), (4, 0)]],
    "0": [_O, [(0.6, 1), (3.4, 5)]],
    "1": [[(1, 5), (2, 6), (2, 0)], [(1, 0), (3, 0)]],
    "2": [[(0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (0, 0), (4, 0)]],
    "3": [[(0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (3, 3), (4, 2), (4, 1), (3, 0), (1, 0), (0, 1)], [(1.5, 3), (3, 3)]],
    "4": [[(3, 0), (3, 6), (0, 2), (4, 2)]],
    "5": [[(4, 6), (0, 6), (0, 3), (3, 3), (4, 2), (4, 1), (3, 0), (0, 0)]],
    "6": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0), (3, 0), (4, 1), (4, 2), (3, 3), (0, 3)]],
    "7": [[(0, 6), (4, 6), (1, 0)]],
    "8": [[(1, 3), (0, 4), (0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (3, 3), (1, 3), (0, 2), (0, 1), (1, 0), (3, 0),
           (4, 1), (4, 2), (3, 3)]],
    "9": [[(4, 3), (1, 3), (0, 4), (0, 5), (1, 6), (3, 6), (4, 5), (4, 1), (3, 0), (1, 0)]],
    "-": [[(1, 3), (3, 3)]],
    ".": [[(1.8, 0), (2.2, 0)]],
    "!": [[(2, 6), (2, 2)], [(1.8, 0), (2.2, 0)]],
    "*": [[(2, 1), (2, 5)], [(0.5, 2), (3.5, 4)], [(0.5, 4), (3.5, 2)]],
    " ": [],
}


def text_quads(s, h, cx=0.0, cy=0.0, t=None, gap=0.32, italic=0.0):
    """Quads for a string centred on (cx, cy), cap height h."""
    sc = h / 6.0
    t = h * 0.15 if t is None else t
    adv = (4 + 4 * gap) * sc
    width = adv * len(s) - 4 * gap * sc
    x0 = cx - width * 0.5
    lines = []
    for k, ch in enumerate(s.upper()):
        for pl in FONT.get(ch, []):
            lines.append([(x0 + k * adv + (px + italic * py) * sc, cy - h * 0.5 + py * sc) for px, py in pl])
    return stroke_quads(lines, t)


def text(name, plane, s, h, mat, cx=0.0, cy=0.0, off=0.004, t=None, gap=0.32, italic=0.0):
    if lite() and h < 0.045:
        return None
    return quads(name, plane, text_quads(s, h, cx, cy, t, gap, italic), mat, off)


def text_width(s, h, gap=0.32):
    sc = h / 6.0
    return (4 + 4 * gap) * sc * len(s) - 4 * gap * sc


# ------------------------------------------------------------- parts

def plate(name, plane, w, h, txt, ink="decal_dark", lines=1, rows=None):
    """Number plate: a thin board with a raised rim and embossed letters,
    invented format (district SI, a series letter, four digits)."""
    o = plane.p(0, 0)
    n = plane.n
    # board as a thin box along the plane normal
    c = (o[0] + n.x * 0.006, o[1] + n.y * 0.006, o[2] + n.z * 0.006)
    s = (abs(plane.u.x) * w + abs(n.x) * 0.012 + abs(plane.v.x) * h,
         abs(plane.u.y) * w + abs(n.y) * 0.012 + abs(plane.v.y) * h,
         abs(plane.u.z) * w + abs(n.z) * 0.012 + abs(plane.v.z) * h)
    rbox(name, c, s, "plate", 0.004, 1)
    face = Plane(plane.p(0, 0, 0.012), plane.u, plane.v)
    if not lite() and w >= SMALL_PLATE:        # no room for a rim on a bike's
        strokes(name + "_rim", face, [rrect(0, 0, w - 0.02, h - 0.018, 0.01, 1)], 0.006, ink, 0.002, closed=True)
    if rows:
        for k, (row, hh, cy) in enumerate(rows):
            hh = plate_cap(row, hh, w, name)
            text(name + "_t%d" % k, face, row, hh, ink, 0, cy, 0.003)
    else:
        hh = plate_cap(txt, min(h * 0.55, (w - 0.05) / max(1, len(txt)) * 1.25), w, name)
        text(name + "_t", face, txt, hh, ink, 0, 0, 0.003)


SMALL_PLATE = 0.25                     # narrower than this is a two-wheeler's


def plate_cap(txt, hh, w, name=""):
    """Cap height no taller than lets `txt`, strokes and all, sit inside the
    rim of a plate `w` wide."""
    fit = (w - (0.014 if w < SMALL_PLATE else 0.006)) / max(1e-6, text_width(txt, 1.0) + 0.15)
    if fit < hh and os.environ.get("PLATE_LOG"):
        print("PLATE_CLAMPED", name, repr(txt), w, round(hh, 4), round(fit, 4), flush=True)
    return min(hh, fit)


def seam(name, pts, r=0.0045, mat="seam"):
    """Raised hairline (panel shut line) through Godot points."""
    return tube(name, pts, r, mat, sides=4)


def tyre(name, c, r, w, segs=28, blocks=20, rim_r=0.62, sidewall="plain"):
    """Tyre: closed cross-section with a bulging sidewall and two staggered
    rows of shallow tread blocks."""
    d = r * 0.03                       # tread depth
    rt = r - d
    hw = w * 0.5
    rb = r * rim_r
    loop = [(rb, -hw * 0.8), (rb + (rt - rb) * 0.5, -hw * 1.03), (rt - r * 0.05, -hw * 0.96), (rt, -hw * 0.8),
            (rt, hw * 0.8), (rt - r * 0.05, hw * 0.96), (rb + (rt - rb) * 0.5, hw * 1.03), (rb, hw * 0.8)]
    if lite():
        # traffic: a grooved carcass instead of separate blocks
        loop = loop[:4] + [(r, -hw * 0.55), (rt, -hw * 0.1), (rt, hw * 0.1), (r, hw * 0.55)] + loop[4:]
        lathe(name + "_carcass", loop, c, "tyre", max(14, segs * 2 // 3))
        return
    lathe(name + "_carcass", loop, c, "tyre", segs)
    bm = bmesh.new()
    pitch = math.tau / blocks
    for k in range(blocks):
        for row, (x0, x1) in enumerate(((-hw * 0.9, -hw * 0.05), (hw * 0.05, hw * 0.9))):
            a0 = k * pitch + (pitch * 0.5 if row else 0.0)
            sector_box(bm, c, rt - d * 0.6, r, a0, a0 + pitch * 0.76, x0, x1, base=False)
    obj_from_bm(name + "_tread", bm, "tyre", recalc=False)
    if sidewall == "ring" and not lite():
        for sx in (-1, 1):
            ring(name + "_sw%d" % sx, (c[0] + sx * hw * 1.0, c[1], c[2]), rb + (rt - rb) * 0.62,
                 rb + (rt - rb) * 0.52, 0.004, "x", "rubber", segs)


def rim(name, c, r, w, style="alloy5", segs=24, outer=0):
    """Rim inside a tyre of radius r, width w. outer: +1 / -1 the face that
    shows (the other side gets a plain dish); 0 both sides (unit wheel)."""
    hw = w * 0.5
    rr = r * 0.62
    if lite():
        segs = max(14, segs * 2 // 3)
    # barrel with lips at both edges
    lathe(name + "_barrel", [(rr * 0.9, -hw * 0.82), (rr * 1.02, -hw * 0.84), (rr * 0.94, -hw * 0.66),
                             (rr * 0.94, hw * 0.66), (rr * 1.02, hw * 0.84), (rr * 0.9, hw * 0.82)], c, "rim", segs)
    if outer == 0 and style == "alloy5":
        cyl(name + "_brake", c, rr * 0.7, w * 0.08, "x", "metal", segs)
    sides = (-1, 1) if outer == 0 else (outer,)
    for sx in sides:
        xf = sx * hw * 0.42           # face recessed into the barrel
        if style == "alloy5":
            # dish behind the spokes, hub, five spokes, lug bolts
            if outer != 0:
                lathe(name + "_dish%d" % sx, [(rr * 0.15, xf - sx * hw * 0.25), (rr * 0.92, xf - sx * hw * 0.25),
                                              (rr * 0.92, xf - sx * hw * 0.2), (rr * 0.15, xf - sx * hw * 0.2)],
                      c, "dark", segs)
            lathe(name + "_hub%d" % sx, [(0.0, xf - sx * 0.02 * r), (rr * 0.3, xf - sx * 0.02 * r),
                                         (rr * 0.28, xf + sx * hw * 0.12), (rr * 0.16, xf + sx * hw * 0.18),
                                         (0.0, xf + sx * hw * 0.18)], c, "rim", 10)
            bm = bmesh.new()
            for k in range(5):
                a = math.tau * k / 5 + 0.3
                sector_box(bm, (c[0], c[1], c[2]), rr * 0.24, rr * 0.94, a - 0.2, a + 0.2,
                           min(xf, xf - sx * hw * 0.2), max(xf, xf - sx * hw * 0.2))
                if sx > 0:
                    pass
            obj_from_bm(name + "_spokes%d" % sx, bm, "rim")
            for k in range(4 if outer == 0 else 5):
                a = math.tau * k / (4 if outer == 0 else 5) + 0.3 + math.pi / 5
                cyl(name + "_lug%d%d" % (sx, k), (c[0] + xf + sx * hw * 0.17, c[1] + rr * 0.2 * math.cos(a),
                                                  c[2] + rr * 0.2 * math.sin(a)), rr * 0.045, hw * 0.08, "x",
                    "chrome", 6)
            cyl(name + "_cap%d" % sx, (c[0] + xf + sx * hw * 0.2, c[1], c[2]), rr * 0.09, hw * 0.06, "x",
                "chrome", 8)
        elif style in ("steel", "steel_cap"):
            # pressed-steel disc with a ring of vent holes and lug nuts
            lathe(name + "_disc%d" % sx, [(rr * 0.92, xf - sx * hw * 0.12), (rr * 0.9, xf), (rr * 0.6, xf + sx * hw * 0.06),
                                          (rr * 0.42, xf + sx * hw * 0.02), (rr * 0.3, xf + sx * hw * 0.12),
                                          (0.0, xf + sx * hw * 0.12), (0.0, xf - sx * hw * 0.04),
                                          (rr * 0.9, xf - sx * hw * 0.16)], c, "rim", segs)
            vents = Plane((c[0] + xf + sx * hw * 0.045, c[1], c[2]), (0, 0, -sx), (0, 1, 0))
            quads(name + "_vents%d" % sx, vents,
                  [disc_poly(rr * 0.62 * math.cos(math.tau * k / 8), rr * 0.62 * math.sin(math.tau * k / 8),
                             rr * 0.09, 6) for k in range(8)], "seam", 0.006)
            if lite() and style != "steel_cap":
                continue
            if style == "steel_cap":
                lathe(name + "_cap%d" % sx, [(0.0, xf + sx * hw * 0.1), (rr * 0.5, xf + sx * hw * 0.1),
                                             (rr * 0.46, xf + sx * hw * 0.3), (rr * 0.25, xf + sx * hw * 0.42),
                                             (0.0, xf + sx * hw * 0.44)], c, "chrome", 16)
            else:
                for k in range(5):
                    a = math.tau * k / 5
                    cyl(name + "_lug%d%d" % (sx, k), (c[0] + xf + sx * hw * 0.16, c[1] + rr * 0.2 * math.cos(a),
                                                      c[2] + rr * 0.2 * math.sin(a)), rr * 0.05, hw * 0.1, "x",
                        "chrome", 6)
                cyl(name + "_nut%d" % sx, (c[0] + xf + sx * hw * 0.18, c[1], c[2]), rr * 0.1, hw * 0.12, "x",
                    "chrome", 8)
        elif style == "spokes":
            # wire spokes laced from a hub drum to the rim
            cyl(name + "_hub", (c[0], c[1], c[2]), rr * 0.2, w * 0.9, "x", "metal", 12)
            n = 12 if lite() else 18
            for k in range(n):
                a = math.tau * k / n
                b = a + (0.5 if k % 2 else -0.5)
                hx = (k % 2 * 2 - 1) * hw * 0.35
                tube(name + "_sp%d" % k, [(c[0] + hx, c[1] + rr * 0.18 * math.cos(b), c[2] + rr * 0.18 * math.sin(b)),
                                          (c[0] + hx * 0.3, c[1] + rr * 0.93 * math.cos(a), c[2] + rr * 0.93 * math.sin(a))],
                     0.0035 * r / 0.3, "chrome", 4)
            break


def wheel(name, c, r, w, style="steel", rim_r=0.62, segs=28, blocks=20):
    """Tyre plus rim; outer face towards +-x by the wheel's side."""
    side = 0 if abs(c[0]) < 1e-3 else (1 if c[0] > 0 else -1)
    tyre(name, c, r, w, segs, blocks, rim_r)
    rim(name, c, r, w, style, segs, side)


def mirror_garland(name, x, y, z, length=0.16):
    """Rear-view mirror with a marigold string and a hanging charm."""
    rbox(name + "_mirror", (x, y, z), (0.2, 0.06, 0.025), "dash", 0.012)
    rbox(name + "_glass", (x, y, z + 0.014), (0.18, 0.045, 0.004), "chrome", 0.0)
    tube(name + "_stalk", [(x, y + 0.03, z), (x, y + 0.08, z - 0.03)], 0.006, "dash", 4)
    if lite():
        return
    # garland drapes in a V from the mirror arms
    n = 7
    for k in range(n):
        t = k / (n - 1)
        px = x - 0.08 + 0.16 * t
        py = y - 0.03 - length * (1.0 - (2 * t - 1) ** 2) * 0.6
        blob(name + "_m%d" % k, (px, py, z + 0.01), (0.014, 0.014, 0.014), "garland", 0)
    tube(name + "_thread", [(x, y - 0.03, z + 0.01), (x, y - length, z + 0.01)], 0.002, "charm", 4)
    blob(name + "_charm", (x, y - length - 0.015, z + 0.01), (0.016, 0.022, 0.006), "charm", 1)
    for k in range(3):
        blob(name + "_chili%d" % k, (x + (k - 1) * 0.008, y - length - 0.05 - k * 0.002, z + 0.01),
             (0.004, 0.018, 0.004), "decal_yellow" if k == 1 else "garland", 0)


def steering(x, y, z, tilt=0.45, r=0.17, mat="dash"):
    """Steering wheel rim, three spokes, hub and column (right-hand drive)."""
    n = 10 if lite() else 16
    pts = []
    ca, sa = math.cos(tilt), math.sin(tilt)

    def at(px, py):     # wheel plane: px right, py up the tilted face
        return (x + px, y + py * ca, z - py * sa)
    for i in range(n):
        a = math.tau * i / n
        pts.append(at(r * math.cos(a), r * math.sin(a)))
    tube("steer_ring", pts, 0.017, mat, 6, cyclic=True)
    for a in (math.pi * 0.0, math.pi, math.pi * 1.5):
        tube("steer_spoke%d" % int(a * 10), [at(0, 0), at(r * 0.95 * math.cos(a), r * 0.95 * math.sin(a))], 0.012, mat, 4)
    cyl("steer_hub", (x, y, z), 0.045, 0.05, "z", mat, 10)
    tube("steer_col", [(x, y, z), (x, y - 0.25, z - 0.3)], 0.022, mat)
