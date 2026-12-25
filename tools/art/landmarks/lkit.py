"""Landmark modelling kit for build_landmarks.py (headless Blender, bpy 5.x).

Everything is built in Godot space: +Y up, metres, origin on the ground at
the middle of the lot, and the landmark's FRONT faces +Z (the placer turns
+Z towards the street or the sea). Faces are wound counter-clockwise seen
from outside. Geometry collects in one Python-side mesh (`M`) with a
palette colour per face; `finish()` turns it into a Blender mesh, bakes
ambient occlusion with Cycles into the vertex colours and exports a GLB.

Three architecture kits sit on top of the primitives:
  * Gothic (Victorian Gothic of Fort: pointed arches, gables, spires,
    pinnacles, rose windows, clock faces, banded stone)
  * Saracenic (Indo-Saracenic: round and cusped arches, onion and ribbed
    domes, chhatris, jaali screens, minarets, crenellations)
  * Deco (Art Deco: fins, eyebrow ledges, rounded corners, stepped parapets,
    portholes, pastel plaster)
plus props (lamps, trees, stalls, tetrapods, boats, laundry, railings).
"""
import math
import random

# ------------------------------------------------------------------ palette
# sRGB base colours, painted warm for the golden-hour grade.
PAL = {
    "basalt": (0.80, 0.63, 0.40), "basalt_dk": (0.60, 0.45, 0.29), "stone": (0.86, 0.77, 0.60),
    "stone_dk": (0.66, 0.56, 0.42), "stone_grey": (0.64, 0.61, 0.57), "stone_red": (0.74, 0.40, 0.29),
    "blue_stone": (0.52, 0.55, 0.57), "plaster_w": (0.93, 0.90, 0.83), "plaster_c": (0.94, 0.83, 0.63),
    "deco_pink": (0.93, 0.71, 0.63), "deco_mint": (0.71, 0.84, 0.74), "deco_yellow": (0.95, 0.84, 0.55),
    "deco_blue": (0.67, 0.77, 0.86), "deco_peach": (0.96, 0.76, 0.56), "roof_red": (0.66, 0.31, 0.21),
    "roof_grey": (0.44, 0.43, 0.45), "dome_green": (0.42, 0.57, 0.50), "dome_white": (0.95, 0.94, 0.90),
    "dome_grey": (0.62, 0.66, 0.62), "gilt": (0.93, 0.71, 0.27), "wood": (0.42, 0.26, 0.16),
    "wood_lt": (0.62, 0.44, 0.27), "metal": (0.19, 0.19, 0.21), "iron_green": (0.20, 0.33, 0.28),
    "void": (0.09, 0.07, 0.11), "glass": (0.22, 0.28, 0.36), "grass": (0.42, 0.56, 0.26),
    "grass_dry": (0.63, 0.62, 0.34), "earth": (0.67, 0.52, 0.36), "sand": (0.89, 0.79, 0.59),
    "water": (0.24, 0.42, 0.47), "concrete": (0.70, 0.68, 0.63), "concrete_dk": (0.50, 0.49, 0.47),
    "leaf": (0.30, 0.46, 0.21), "leaf_dk": (0.20, 0.34, 0.16), "bark": (0.38, 0.28, 0.20),
    "marble": (0.96, 0.95, 0.92), "tile_red": (0.62, 0.27, 0.19), "saffron": (0.95, 0.55, 0.15),
    "red": (0.78, 0.18, 0.15), "blue": (0.20, 0.36, 0.66), "yellow": (0.96, 0.78, 0.20),
    "green": (0.22, 0.55, 0.30), "pink": (0.92, 0.45, 0.62), "white": (0.96, 0.96, 0.94),
    "black": (0.10, 0.10, 0.11), "turf": (0.36, 0.52, 0.22), "rust": (0.55, 0.30, 0.18),
    "glow": (1.00, 0.86, 0.56), "glow_w": (1.0, 0.97, 0.88), "glow_red": (1.0, 0.35, 0.25),
}
# palette entries that go to their own GLB materials (rest is "lm")
MAT_OF = {"glow": "glow", "glow_w": "glow", "glow_red": "glow", "glass": "glass", "water": "glass"}

# lighter detail sets for the phone tier are made by Godot's LOD import;
# SEG scales every round thing's segment count (1.0 = PC LOD0)
SEG = [1.0]


def segs(n):
    return max(3, int(round(n * SEG[0])))


class Mesh:
    def __init__(self):
        self.v = []          # [(x, y, z)]
        self.f = []          # [(indices, colour, smooth, mat)]
        self.solids = []     # collision boxes [(centre, size, yaw)]
        self.rng = random.Random(7)
        self.stack = [(0.0, 0.0, 0.0, 0.0, 1.0)]   # (tx, ty, tz, yaw, scale)
        self.jitter = 0.05

    # -- transform stack: translate + yaw (about Y) + uniform scale
    def push(self, t=(0, 0, 0), yaw=0.0, s=1.0):
        px, py, pz, pyaw, ps = self.stack[-1]
        c, sn = math.cos(pyaw), math.sin(pyaw)
        x, y, z = t
        self.stack.append((px + (c * x + sn * z) * ps, py + y * ps, pz + (-sn * x + c * z) * ps, pyaw + yaw, ps * s))
        return self

    def pop(self):
        self.stack.pop()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.pop()

    def at(self, t=(0, 0, 0), yaw=0.0, s=1.0):
        return self.push(t, yaw, s)

    def xf(self, p):
        tx, ty, tz, yaw, s = self.stack[-1]
        c, sn = math.cos(yaw), math.sin(yaw)
        x, y, z = p
        return (tx + (c * x + sn * z) * s, ty + y * s, tz + (-sn * x + c * z) * s)

    def colour(self, mat, jit=None):
        r, g, b = PAL[mat]
        j = self.jitter if jit is None else jit
        k = 1.0 + self.rng.uniform(-j, j)
        return (min(1, r * k), min(1, g * k), min(1, b * k))

    def face(self, pts, mat, smooth=False, col=None):
        base = len(self.v)
        for p in pts:
            self.v.append(self.xf(p))
        self.f.append((list(range(base, base + len(pts))), col or self.colour(mat), smooth, MAT_OF.get(mat, "lm")))

    def solid(self, c, size, yaw=0.0):
        tx, ty, tz, syaw, s = self.stack[-1]
        p = self.xf(c)
        self.solids.append(([round(p[0], 2), round(p[1], 2), round(p[2], 2)],
                            [round(size[0] * s, 2), round(size[1] * s, 2), round(size[2] * s, 2)], round(syaw + yaw, 4)))

    def tris(self):
        return sum(len(i) - 2 for i, *_ in self.f)


M = Mesh()


def reset(seed=7):
    global M
    M = Mesh()
    M.rng.seed(seed)
    return M


# ------------------------------------------------------------- primitives

def box(c, s, mat, col=False, top=True, bottom=False, jit=None):
    """Axis box centred at c with size s. col=True adds a collision box."""
    x, y, z = c
    hx, hy, hz = s[0] * 0.5, s[1] * 0.5, s[2] * 0.5
    p = [(x - hx, y - hy, z + hz), (x + hx, y - hy, z + hz), (x + hx, y + hy, z + hz), (x - hx, y + hy, z + hz),
         (x - hx, y - hy, z - hz), (x + hx, y - hy, z - hz), (x + hx, y + hy, z - hz), (x - hx, y + hy, z - hz)]
    cl = M.colour(mat, jit)
    M.face([p[0], p[1], p[2], p[3]], mat, col=cl)          # +Z
    M.face([p[5], p[4], p[7], p[6]], mat, col=cl)          # -Z
    M.face([p[1], p[5], p[6], p[2]], mat, col=cl)          # +X
    M.face([p[4], p[0], p[3], p[7]], mat, col=cl)          # -X
    if top:
        M.face([p[3], p[2], p[6], p[7]], mat, col=cl)
    if bottom:
        M.face([p[4], p[5], p[1], p[0]], mat, col=cl)
    if col:
        M.solid(c, s)


def plane_y(x0, z0, x1, z1, y, mat):
    M.face([(x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0)], mat)


def quad_xy(x0, y0, x1, y1, z, mat, back=False):
    """Vertical panel facing +Z (or -Z with back=True)."""
    if back:
        M.face([(x1, y0, z), (x0, y0, z), (x0, y1, z), (x1, y1, z)], mat)
    else:
        M.face([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], mat)


def poly_ccw(pts):
    a = 0.0
    for i in range(len(pts)):
        x0, z0 = pts[i]
        x1, z1 = pts[(i + 1) % len(pts)]
        a += x0 * z1 - x1 * z0
    return a < 0.0   # x right, z towards viewer: CCW seen from above has negative shoelace


def prism(pts, y0, y1, mat, top=True, bottom=False, smooth=False, col=False, top_mat=None):
    """Extrude a 2D outline [(x, z)] from y0 to y1."""
    if not poly_ccw(pts):
        pts = pts[::-1]
    n = len(pts)
    cl = M.colour(mat)
    for i in range(n):
        x0, z0 = pts[i]
        x1, z1 = pts[(i + 1) % n]
        M.face([(x0, y0, z0), (x1, y0, z1), (x1, y1, z1), (x0, y1, z0)], mat, smooth, cl)
    if top:
        M.face([(x, y1, z) for x, z in pts], top_mat or mat)
    if bottom:
        M.face([(x, y0, z) for x, z in reversed(pts)], mat)
    if col:
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        M.solid(((min(xs) + max(xs)) * 0.5, (y0 + y1) * 0.5, (min(zs) + max(zs)) * 0.5),
                (max(xs) - min(xs), y1 - y0, max(zs) - min(zs)))


def ngon(r, n, rot=None, cx=0.0, cz=0.0):
    rot = math.pi / n if rot is None else rot
    return [(cx + r * math.cos(rot + 2 * math.pi * i / n), cz - r * math.sin(rot + 2 * math.pi * i / n)) for i in range(n)]


def rect(w, d, cx=0.0, cz=0.0):
    return [(cx - w / 2, cz + d / 2), (cx + w / 2, cz + d / 2), (cx + w / 2, cz - d / 2), (cx - w / 2, cz - d / 2)]


def lathe(c, prof, n, mat, smooth=True, cap=True, mats=None):
    """Revolve a profile [(r, y)] (bottom to top) about the Y axis at c."""
    n = segs(n)
    x, y, z = c
    ring = []
    for r, h in prof:
        ring.append([(x + r * math.cos(2 * math.pi * k / n), y + h, z - r * math.sin(2 * math.pi * k / n)) for k in range(n)])
    cl = M.colour(mat)
    for j in range(len(prof) - 1):
        m = mats[j] if mats else mat
        cj = cl if not mats else M.colour(m)
        a, b = ring[j], ring[j + 1]
        for k in range(n):
            k2 = (k + 1) % n
            if prof[j][0] < 1e-4 and prof[j + 1][0] < 1e-4:
                continue
            if prof[j + 1][0] < 1e-4:
                M.face([a[k], a[k2], b[k]], m, smooth, cj)
            elif prof[j][0] < 1e-4:
                M.face([a[k], b[k2], b[k]], m, smooth, cj)
            else:
                M.face([a[k], a[k2], b[k2], b[k]], m, smooth, cj)
    if cap and prof[-1][0] > 1e-4:
        M.face(ring[-1], mats[-1] if mats else mat, False, cl)


def cyl(c, r, h, mat, n=10, smooth=True, cap=True):
    lathe(c, [(r, 0), (r, h)], n, mat, smooth, cap)


def cone(c, r, h, mat, n=10, smooth=False):
    lathe(c, [(r, 0), (0, h)], n, mat, smooth)


def sphere(c, r, mat, n=10, rings=6):
    prof = [(r * math.sin(math.pi * i / rings), r - r * math.cos(math.pi * i / rings)) for i in range(rings + 1)]
    lathe((c[0], c[1] - r, c[2]), prof, n, mat)


def dome(c, r, h, mat, kind="round", n=16, drum=0.0, finial="gilt", ribs=False):
    """round | onion | ribbed | flat | bulb domes, with an optional drum and finial."""
    x, y, z = c
    if drum > 0:
        cyl((x, y, z), r, drum, mat if kind == "flat" else "stone", n=n)
        y += drum
    if kind == "onion":
        prof = [(r, 0), (r * 1.12, h * 0.22), (r * 1.08, h * 0.42), (r * 0.78, h * 0.62), (r * 0.34, h * 0.82),
                (r * 0.12, h * 0.93), (0, h)]
    elif kind == "bulb":
        prof = [(r * 0.9, 0), (r * 1.05, h * 0.3), (r * 0.9, h * 0.6), (r * 0.45, h * 0.85), (0, h)]
    elif kind == "flat":
        prof = [(r, 0), (r * 0.9, h * 0.6), (r * 0.5, h * 0.95), (0, h)]
    else:
        k = 7
        prof = [(r * math.cos(0.5 * math.pi * i / k), h * math.sin(0.5 * math.pi * i / k)) for i in range(k + 1)]
        prof[-1] = (0, h)
    lathe((x, y, z), prof, n, mat)
    if ribs:
        nr = max(8, n // 2)
        for i in range(nr):
            a = 2 * math.pi * i / nr
            pts = []
            for rr, hh in prof[:-1]:
                pts.append((x + (rr + 0.04 * r) * math.cos(a), y + hh, z - (rr + 0.04 * r) * math.sin(a)))
            rib_strip(pts, 0.05 * r, "stone" if mat != "stone" else "stone_dk")
    if finial:
        fy = y + h
        lathe((x, fy, z), [(r * 0.08, 0), (r * 0.12, r * 0.08), (r * 0.03, r * 0.2), (r * 0.07, r * 0.28),
                           (0, r * 0.45)], 6, finial)


def rib_strip(pts, w, mat):
    """Thin ribbon through 3D points (dome ribs, cables, mouldings)."""
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        dx, dz = b[0] - a[0], b[2] - a[2]
        L = math.hypot(dx, dz) or 1.0
        ox, oz = -dz / L * w, dx / L * w
        if L < 1e-3:
            ox, oz = w, 0
        M.face([(a[0] - ox, a[1], a[2] - oz), (a[0] + ox, a[1], a[2] + oz), (b[0] + ox, b[1], b[2] + oz),
                (b[0] - ox, b[1], b[2] - oz)], mat)


def tube(pts, r, mat, n=6):
    """Round tube along 3D points (railings, cables, poles that bend)."""
    n = segs(n)
    rings = []
    for i, p in enumerate(pts):
        a = pts[max(0, i - 1)]
        b = pts[min(len(pts) - 1, i + 1)]
        d = [b[k] - a[k] for k in range(3)]
        L = math.sqrt(sum(x * x for x in d)) or 1.0
        d = [x / L for x in d]
        up = (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0)
        u = cross(d, up)
        lu = math.sqrt(sum(x * x for x in u)) or 1
        u = [x / lu for x in u]
        v = cross(u, d)
        rings.append([tuple(p[k] + r * (math.cos(2 * math.pi * j / n) * u[k] + math.sin(2 * math.pi * j / n) * v[k])
                            for k in range(3)) for j in range(n)])
    cl = M.colour(mat)
    for i in range(len(rings) - 1):
        for j in range(n):
            j2 = (j + 1) % n
            M.face([rings[i][j], rings[i + 1][j], rings[i + 1][j2], rings[i][j2]], mat, True, cl)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def gable(c, w, d, h, mat, wall_mat=None):
    """Pitched roof over a w x d footprint (ridge along Z), eaves at c.y."""
    x, y, z = c
    hw, hd = w / 2, d / 2
    a, b = (x - hw, y, z + hd), (x + hw, y, z + hd)
    e, f = (x - hw, y, z - hd), (x + hw, y, z - hd)
    r0, r1 = (x, y + h, z + hd), (x, y + h, z - hd)
    M.face([a, r0, r1, e], mat)
    M.face([f, r1, r0, b], mat)
    wm = wall_mat or mat
    M.face([a, b, r0], wm)
    M.face([f, e, r1], wm)


def gable_x(c, w, d, h, mat, wall_mat=None):
    """Pitched roof with the ridge along X (gable ends face +-X)."""
    with M.at(c, math.pi / 2):
        gable((0, 0, 0), d, w, h, mat, wall_mat)


def hip(c, w, d, h, mat, ridge=0.0):
    """Hip roof / pyramid (ridge length along X)."""
    x, y, z = c
    hw, hd = w / 2, d / 2
    r = min(ridge, w) / 2
    a, b, cc, dd = (x - hw, y, z + hd), (x + hw, y, z + hd), (x + hw, y, z - hd), (x - hw, y, z - hd)
    p, q = (x - r, y + h, z), (x + r, y + h, z)
    if r < 1e-3:
        for u, v in ((a, b), (b, cc), (cc, dd), (dd, a)):
            M.face([u, v, p], mat)
    else:
        M.face([a, b, q, p], mat)
        M.face([cc, dd, p, q], mat)
        M.face([b, cc, q], mat)
        M.face([dd, a, p], mat)


def steps(c, w, n, rise, run, mat, depth_extra=0.0, col=True):
    """A flight of n steps climbing towards -Z, front edge at c (+Z side)."""
    x, y, z = c
    for i in range(n):
        dz = run * (n - i) + depth_extra
        box((x, y + rise * (i + 0.5), z - dz / 2), (w, rise, dz), mat, col=col)


# ------------------------------------------------------------- arches

def arch_curve(kind, w, h, n=10):
    """Arch outline from the left springing point over to the right one,
    returned as [(x, y)] with x in [-w/2, w/2] and y from the springing
    line (0) to the apex (h). kinds: round, pointed, flat, cusped, ogee."""
    n = segs(n)
    hw = w / 2
    pts = []
    for i in range(n + 1):
        t = i / n
        a = math.pi * (1 - t)
        if kind == "round":
            x, y = hw * math.cos(a), h * math.sin(a)
        elif kind == "pointed":
            # two arcs meeting at the apex
            s = t * 2 if t <= 0.5 else (1 - t) * 2
            ang = 0.5 * math.pi * s
            x = (-hw + hw * (1 - math.cos(ang))) if t <= 0.5 else (hw - hw * (1 - math.cos(ang)))
            y = h * math.sin(ang) ** 0.85
        elif kind == "ogee":
            s = t * 2 if t <= 0.5 else (1 - t) * 2
            x = -hw * (1 - s) if t <= 0.5 else hw * (1 - s)
            y = h * (0.5 - 0.5 * math.cos(math.pi * s)) if s < 0.8 else h * (0.5 - 0.5 * math.cos(math.pi * 0.8)) + (s - 0.8) / 0.2 * (h - h * (0.5 - 0.5 * math.cos(math.pi * 0.8)))
        elif kind == "cusped":
            x, y = hw * math.cos(a), h * math.sin(a)
            y -= 0.07 * h * abs(math.sin(5 * a))
        else:
            x, y = -hw + w * t, h * (0.0 if t in (0.0, 1.0) else 1.0)
        pts.append((x, y))
    if kind == "flat":
        pts = [(-hw, 0), (-hw, h), (hw, h), (hw, 0)]
    return pts


def arch_wall(w, h, t, ow, oh, spring, kind="round", mat="stone", soffit=None, back=True, ox=0.0, col=True):
    """A wall panel w wide, h tall, t thick (front face at z = +t/2, centred
    at the local origin, base y = 0) with one arched opening ow wide whose
    springing line is at y = spring and apex at spring + oh. Real hole: you
    can see and walk through it. Returns nothing; collision is two piers and
    a lintel box."""
    curve = arch_curve(kind, ow, oh)
    n = len(curve)
    # opening outline: up the left jamb, over the arch, down the right jamb
    hole = [(ox - ow / 2, 0.0)] + [(ox + x, spring + y) for x, y in curve] + [(ox + ow / 2, 0.0)]
    m = len(hole)
    # outer boundary sampled to match: left edge up, top, right edge down
    outer = []
    for i in range(m):
        s = i / (m - 1)
        if s < 0.25:
            u = s / 0.25
            outer.append((-w / 2, h * u if i > 0 else 0.0))
        elif s <= 0.75:
            u = (s - 0.25) / 0.5
            outer.append((-w / 2 + w * u, h))
        else:
            u = (s - 0.75) / 0.25
            outer.append((w / 2, h * (1 - u)))
    outer[0] = (-w / 2, 0.0)
    outer[-1] = (w / 2, 0.0)
    cl = M.colour(mat)
    for zf, flip in ((t / 2, False), (-t / 2, True)):
        if zf < 0 and not back:
            continue
        for i in range(m - 1):
            a, b = outer[i], outer[i + 1]
            c, d = hole[i + 1], hole[i]
            q = [(a[0], a[1], zf), (d[0], d[1], zf), (c[0], c[1], zf), (b[0], b[1], zf)]
            M.face(q[::-1] if flip else q, mat, col=cl)
    sc = M.colour(soffit or mat)
    for i in range(m - 1):
        a, b = hole[i], hole[i + 1]
        M.face([(a[0], a[1], -t / 2), (b[0], b[1], -t / 2), (b[0], b[1], t / 2), (a[0], a[1], t / 2)], soffit or mat, col=sc)
    # outer sides and top
    M.face([(-w / 2, 0, -t / 2), (-w / 2, 0, t / 2), (-w / 2, h, t / 2), (-w / 2, h, -t / 2)], mat, col=cl)
    M.face([(w / 2, 0, t / 2), (w / 2, 0, -t / 2), (w / 2, h, -t / 2), (w / 2, h, t / 2)], mat, col=cl)
    M.face([(-w / 2, h, t / 2), (w / 2, h, t / 2), (w / 2, h, -t / 2), (-w / 2, h, -t / 2)], mat, col=cl)
    if col:
        lw = (w - ow) / 2 + ox
        rw = (w - ow) / 2 - ox
        if lw > 0.05:
            M.solid((-w / 2 + lw / 2, h / 2, 0), (lw, h, t))
        if rw > 0.05:
            M.solid((w / 2 - rw / 2, h / 2, 0), (rw, h, t))
        top = spring + oh
        if h - top > 0.05:
            M.solid((ox, (top + h) / 2, 0), (ow, h - top, t))


def arch_panel(cx, cy, z, w, h, kind, mat="void", frame="stone_dk", fw=0.12, depth=0.06, sill=True):
    """Window: a dark arch-shaped inset on a +Z facing wall at depth z with a
    raised moulded frame. cy = sill height; h = total height."""
    spring = h - (w * 0.5 if kind in ("round", "cusped") else w * 0.65 if kind in ("pointed", "ogee") else 0)
    ah = h - spring
    curve = arch_curve(kind, w, ah, 8)
    outline = [(cx - w / 2, cy)] + [(cx + x, cy + spring + y) for x, y in curve] + [(cx + w / 2, cy)]
    if kind == "flat":
        outline = [(cx - w / 2, cy), (cx - w / 2, cy + h), (cx + w / 2, cy + h), (cx + w / 2, cy)]
    # dark glass/void slightly proud so it never z-fights
    M.face([(x, y, z + 0.01) for x, y in reversed(outline)], mat)
    if frame:
        for i in range(len(outline) - 1):
            a, b = outline[i], outline[i + 1]
            dx, dy = b[0] - a[0], b[1] - a[1]
            L = math.hypot(dx, dy) or 1
            nx, ny = dy / L * fw, -dx / L * fw   # outward (to the right of the CW-from-left path)
            M.face([(a[0], a[1], z + depth), (a[0] - nx, a[1] - ny, z + depth), (b[0] - nx, b[1] - ny, z + depth),
                    (b[0], b[1], z + depth)][::-1], frame)
        if sill:
            box((cx, cy - 0.06, z + 0.08), (w + 0.3, 0.12, 0.16), frame)


def window_grid(x0, x1, y0, rows, floor_h, z, n, kind="flat", w=1.0, h=1.6, mat="void", frame="stone_dk",
                skip=()):
    """Evenly spaced windows on a +Z facing wall from x0 to x1."""
    if n <= 0:
        return
    step = (x1 - x0) / n
    for r in range(rows):
        for i in range(n):
            if (r, i) in skip or i in skip:
                continue
            arch_panel(x0 + step * (i + 0.5), y0 + r * floor_h, z, w, h, kind, mat, frame)


def facade_ring(w, d, y0, rows, floor_h, n_w, n_d, kind="flat", ww=1.0, wh=1.6, mat="void", frame="stone_dk",
                sides=(0, 1, 2, 3), y_sill=0.9):
    """Windows on all four walls of a w x d block centred at the origin."""
    for s in sides:
        yaw = [0, math.pi / 2, math.pi, -math.pi / 2][s]
        half_face = (w if s in (0, 2) else d) / 2
        depth = (d if s in (0, 2) else w) / 2
        n = n_w if s in (0, 2) else n_d
        with M.at((0, 0, 0), yaw):
            window_grid(-half_face + 0.6, half_face - 0.6, y0 + y_sill, rows, floor_h, depth, n, kind, ww, wh, mat, frame)


def band(w, d, y, h, out, mat):
    """Horizontal cornice / string course round a w x d block."""
    prism(rect(w + out * 2, d + out * 2), y, y + h, mat, bottom=True)


def crenels(w, d, y, h, mat, step=1.0, out=0.0):
    """Battlements along the top edge of a w x d block."""
    for (x0, z0, x1, z1) in ((-w / 2, d / 2, w / 2, d / 2), (w / 2, d / 2, w / 2, -d / 2),
                             (w / 2, -d / 2, -w / 2, -d / 2), (-w / 2, -d / 2, -w / 2, d / 2)):
        L = math.hypot(x1 - x0, z1 - z0)
        n = max(1, int(L / step))
        for i in range(n):
            if i % 2:
                continue
            t = (i + 0.5) / n
            cx, cz = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
            sx = step if abs(z1 - z0) < 1e-3 else 0.35
            sz = step if abs(x1 - x0) < 1e-3 else 0.35
            box((cx, y + h / 2, cz), (sx, h, sz), mat)


def balustrade(a, b, y, h, mat, post=0.55):
    """Railing of little posts and a top rail from a to b (x, z)."""
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    n = max(2, int(L / post))
    yaw = math.atan2(-(b[1] - a[1]), b[0] - a[0])
    with M.at((a[0], y, a[1]), yaw):
        for i in range(n + 1):
            box((L * i / n, h * 0.45, 0), (0.12, h * 0.9, 0.12), mat, top=False)
        box((L / 2, h * 0.95, 0), (L, 0.1, 0.22), mat)


def pinnacle(c, r, h, mat, finial=None):
    x, y, z = c
    prism(ngon(r, 4, math.pi / 4, x, z), y, y + h * 0.45, mat)
    lathe((x, y + h * 0.45, z), [(r * 1.1, 0), (0, h * 0.55)], 4, mat, smooth=False)
    if finial:
        sphere((x, y + h + 0.1, z), r * 0.35, finial, 6, 3)


def spire(c, r, h, mat, sides=8, band_mat=None):
    x, y, z = c
    prism(ngon(r * 1.05, sides, None, x, z), y, y + 0.3, band_mat or mat)
    lathe((x, y + 0.3, z), [(r, 0), (0, h)], sides, mat, smooth=False)


def clock_face(c, r, face="white", ring="gilt", t=0.1):
    """Clock on a +Z facing wall at c."""
    x, y, z = c
    n = segs(20)
    rim = [(x + r * 1.12 * math.cos(2 * math.pi * k / n), y + r * 1.12 * math.sin(2 * math.pi * k / n), z + t * 0.5)
           for k in range(n)]
    M.face(rim, ring)
    M.face([(x + r * math.cos(2 * math.pi * k / n), y + r * math.sin(2 * math.pi * k / n), z + t) for k in range(n)], face)
    for k in range(12):
        a = 2 * math.pi * k / 12
        box((x + r * 0.82 * math.cos(a), y + r * 0.82 * math.sin(a), z + t + 0.01), (r * 0.08, r * 0.08, 0.02), "black")
    with M.at((x, y, z + t + 0.03)):
        box((0, r * 0.3, 0), (r * 0.07, r * 0.6, 0.02), "black")
        box((r * 0.22, 0, 0.01), (r * 0.45, r * 0.06, 0.02), "black")


def rose_window(c, r, frame="stone", glass="glass", spokes=8):
    x, y, z = c
    n = segs(18)
    M.face([(x + r * math.cos(2 * math.pi * k / n), y + r * math.sin(2 * math.pi * k / n), z + 0.02) for k in range(n)], glass)
    lathe_ring_xy((x, y, z + 0.06), r, r * 0.12, frame)
    for k in range(spokes):
        a = 2 * math.pi * k / spokes
        with M.at((x, y, z + 0.07)):
            p0 = (0, 0)
            p1 = (r * math.cos(a), r * math.sin(a))
            tube([(p0[0], p0[1], 0), (p1[0], p1[1], 0)], r * 0.05, frame, 4)


def lathe_ring_xy(c, r, w, mat):
    x, y, z = c
    n = segs(18)
    for k in range(n):
        a0, a1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        M.face([(x + r * math.cos(a0), y + r * math.sin(a0), z), (x + (r + w) * math.cos(a0), y + (r + w) * math.sin(a0), z),
                (x + (r + w) * math.cos(a1), y + (r + w) * math.sin(a1), z), (x + r * math.cos(a1), y + r * math.sin(a1), z)][::-1], mat)


def column(c, r, h, mat, n=8, base=True, capital=True, cap_mat=None):
    x, y, z = c
    if base:
        box((x, y + 0.12, z), (r * 3, 0.24, r * 3), cap_mat or mat)
        y0 = y + 0.24
    else:
        y0 = y
    hh = h - (0.24 if base else 0) - (0.3 if capital else 0)
    lathe((x, y0, z), [(r, 0), (r * 0.86, hh)], n, mat)
    if capital:
        lathe((x, y0 + hh, z), [(r * 0.86, 0), (r * 1.25, 0.18)], n, cap_mat or mat)
        box((x, y0 + hh + 0.24, z), (r * 2.8, 0.12, r * 2.8), cap_mat or mat)


# ------------------------------------------------------------- Gothic kit

def gothic_block(w, d, floors, fh, mat="stone", band_mat="stone_red", roof="roof_grey", win="pointed",
                 nw=None, nd=None, roof_h=None, col=True, gables=0, dormers=True, sides=(0, 1, 2, 3)):
    """A banded Victorian Gothic wing: stone walls, coloured string courses,
    pointed windows, a steep slate roof with gables and small dormers."""
    H = floors * fh
    prism(rect(w, d), 0, H, mat, col=col)
    for f in range(1, floors + 1):
        band(w, d, f * fh - 0.25, 0.25, 0.12, band_mat if f % 2 else "stone_dk")
    band(w, d, 0, 0.8, 0.15, "stone_dk")
    nw = nw or max(1, int(w / 2.6))
    nd = nd or max(1, int(d / 2.6))
    facade_ring(w, d, 0, floors, fh, nw, nd, win, min(1.1, w / nw * 0.45), fh * 0.55, "void", band_mat, sides)
    rh = roof_h or min(w, d) * 0.45
    if w >= d:
        gable_x((0, H, 0), w, d, rh, roof, mat)
    else:
        gable((0, H, 0), w, d, rh, roof, mat)
    for g in range(gables):
        gx = -w / 2 + w * (g + 0.5) / gables
        gw = min(w / gables * 0.6, d * 0.6)
        with M.at((gx, H, d / 2 - 0.3)):
            gable((0, 0, 0), gw, 0.6, gw * 0.8, mat)
            arch_panel(0, 0.3, 0.31, gw * 0.35, gw * 0.55, "pointed", "void", band_mat)
            pinnacle((0, gw * 0.8, 0.2), 0.12, 1.0, mat)
    if dormers and floors >= 2:
        n = max(1, int(w / 6))
        for i in range(n):
            dx = -w / 2 + w * (i + 0.5) / n
            with M.at((dx, H + rh * 0.25, d / 2 - rh * 0.25 * d / max(0.1, rh) * 0.45)):
                box((0, 0.5, 0), (0.9, 1.0, 0.9), mat)
                gable((0, 1.0, 0), 1.0, 1.0, 0.6, roof)
    return H, rh


def gothic_tower(r, h, mat="stone", band_mat="stone_red", sides=8, spire_h=None, roof="roof_grey",
                 clock=False, open_top=True, pinnacles=True):
    """Octagonal (or square) Gothic tower with banding, lancets, a belfry
    with open arches, corner pinnacles and a spire."""
    pts = ngon(r, sides)
    prism(pts, 0, h, mat, col=True)
    n = max(3, int(h / 6))
    for i in range(1, n):
        prism(ngon(r * 1.06, sides), h * i / n - 0.2, h * i / n, band_mat if i % 2 else "stone_dk")
    # lancets on alternate faces
    for k in range(sides):
        a = 2 * math.pi * (k + 0.5) / sides + math.pi / sides
        fx, fz = math.cos(a + 0) * r * math.cos(math.pi / sides), -math.sin(a) * r * math.cos(math.pi / sides)
        yaw = math.atan2(fx, fz)
        if k % 2 == 0:
            with M.at((fx, 0, fz), yaw):
                for j in range(1, n):
                    arch_panel(0, h * j / n + 0.6, 0.0, r * 0.4, min(3.0, h / n - 1.4), "pointed", "void", band_mat, 0.08)
    if clock:
        for k in range(4):
            yaw = k * math.pi / 2
            with M.at((0, 0, 0), yaw):
                clock_face((0, h * 0.82, r * math.cos(math.pi / sides) + 0.05), r * 0.5)
    top = h
    if open_top:
        # belfry: four piers with pointed openings
        bh = r * 1.6
        for k in range(4):
            with M.at((0, top, 0), k * math.pi / 2):
                arch_wall(r * 1.6, bh, 0.35, r * 0.95, r * 0.5, bh * 0.45, "pointed", mat, col=False)
                pass
        with M.at((0, 0, 0)):
            pass
        top += bh
        prism(ngon(r * 1.08, sides), top, top + 0.4, band_mat)
        top += 0.4
    if pinnacles:
        for k in range(sides if sides <= 4 else 4):
            a = 2 * math.pi * k / 4 + math.pi / 4
            pinnacle((r * 0.95 * math.cos(a), top, -r * 0.95 * math.sin(a)), r * 0.13, r * 1.1, mat, "gilt")
    sh = spire_h if spire_h is not None else r * 3.0
    if sh > 0:
        spire((0, top, 0), r * 0.85, sh, roof, sides, band_mat)
        sphere((0, top + sh + 0.2, 0), 0.25, "gilt", 6, 3)
    return top + sh


# --------------------------------------------------------- Saracenic kit

def chhatri(c, r, h, mat="stone", dome_mat=None, posts=4, kind="round"):
    """Open domed pavilion: posts, a deep chhajja eave, a small dome."""
    x, y, z = c
    for k in range(posts):
        a = 2 * math.pi * k / posts + math.pi / posts
        cyl((x + r * 0.8 * math.cos(a), y, z - r * 0.8 * math.sin(a)), r * 0.09, h * 0.55, mat, 6)
    prism(ngon(r * 1.15, max(4, posts), None, x, z), y + h * 0.55, y + h * 0.62, mat)
    lathe((x, y + h * 0.55, z), [(r * 1.35, -0.02), (r * 1.15, 0.07 * h)], max(4, posts) if posts > 4 else 8, "stone_dk")
    dome((x, y + h * 0.62, z), r * 0.85, h * 0.38, dome_mat or mat, kind, 10, finial="gilt")


def minaret(c, r, h, mat="plaster_w", balconies=3, dome_mat=None):
    x, y, z = c
    for i in range(balconies):
        y0 = y + h * i / balconies
        y1 = y + h * (i + 1) / balconies
        rr = r * (1 - 0.12 * i)
        prism(ngon(rr, 8, None, x, z), y0, y1, mat, col=(i == 0))
        prism(ngon(rr * 1.35, 12, None, x, z), y1 - 0.25, y1, "stone_dk")
        balustrade_ring((x, y1, z), rr * 1.3, 0.6, mat)
    chhatri((x, y + h, z), r * 0.9, r * 2.6, mat, dome_mat or mat, 6, "onion")


def balustrade_ring(c, r, h, mat, n=10):
    x, y, z = c
    pts = ngon(r, n, None, x, z)
    for i in range(n):
        balustrade(pts[i], pts[(i + 1) % n], y, h, mat, 0.4)


def jaali(x0, x1, y0, y1, z, mat="stone", hole="void", cell=0.35):
    """Pierced stone screen: a dark backing with a lattice proud of it."""
    M.face([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], hole)
    nx = max(1, int((x1 - x0) / cell))
    ny = max(1, int((y1 - y0) / cell))
    for i in range(nx + 1):
        x = x0 + (x1 - x0) * i / nx
        box((x, (y0 + y1) / 2, z + 0.03), (0.05, y1 - y0, 0.05), mat, top=False)
    for j in range(ny + 1):
        y = y0 + (y1 - y0) * j / ny
        box(((x0 + x1) / 2, y, z + 0.03), (x1 - x0, 0.05, 0.05), mat, top=False)


def saracenic_bay(w, h, z, kind="cusped", mat="basalt", frame="basalt_dk", jaali_top=True, balcony=False):
    """One Indo-Saracenic window bay on a +Z wall: cusped arch, jaali fill
    and a projecting chhajja hood."""
    arch_panel(0, 0, z, w, h, kind, "void", frame, 0.14)
    if jaali_top:
        jaali(-w * 0.4, w * 0.4, h * 0.5, h * 0.72, z + 0.02, mat, "void", w * 0.18)
    # chhajja: sloped stone eave over the opening
    M.face([(-w * 0.7, h + 0.25, z + 0.05), (w * 0.7, h + 0.25, z + 0.05), (w * 0.7, h + 0.05, z + 0.6), (-w * 0.7, h + 0.05, z + 0.6)], frame)
    for sx in (-1, 1):
        box((sx * w * 0.55, h + 0.1, z + 0.25), (0.1, 0.25, 0.45), frame)
    if balcony:
        box((0, -0.15, z + 0.35), (w * 1.2, 0.15, 0.7), frame)
        balustrade((-w * 0.6, z + 0.68), (w * 0.6, z + 0.68), 0, 0.8, frame, 0.3)


def saracenic_block(w, d, floors, fh, mat="basalt", trim="basalt_dk", kind="cusped", col=True, crenel=True,
                    sides=(0, 1, 2, 3), bay_w=None):
    H = floors * fh
    prism(rect(w, d), 0, H, mat, col=col)
    band(w, d, 0, 0.9, 0.15, trim)
    for f in range(1, floors + 1):
        band(w, d, f * fh - 0.3, 0.3, 0.12, trim)
    for s in sides:
        yaw = [0, math.pi / 2, math.pi, -math.pi / 2][s]
        L = w if s in (0, 2) else d
        D = d if s in (0, 2) else w
        bw = bay_w or 2.6
        n = max(1, int(L / bw))
        with M.at((0, 0, 0), yaw):
            for f in range(floors):
                for i in range(n):
                    with M.at((-L / 2 + L * (i + 0.5) / n, f * fh + 0.9, D / 2)):
                        saracenic_bay(min(1.3, L / n * 0.5), fh * 0.55, 0.0, kind, mat, trim, f == 0, f == 1 and i % 2 == 0)
    if crenel:
        crenels(w, d, H, 0.7, mat, 0.8)
    return H


# -------------------------------------------------------------- Deco kit

def deco_block(w, d, floors, fh, mat="deco_pink", trim="plaster_w", round_corner=True, fins=True, col=True,
               sides=(0, 1, 2, 3), eyebrows=True, stepped=True):
    """Art Deco block: plaster walls, rounded corner on the front left,
    eyebrow sunshades over window bands, vertical fins, stepped parapet."""
    H = floors * fh
    if round_corner:
        rc = min(w, d) * 0.25
        pts = [(-w / 2 + rc, d / 2)]
        pts += [(-w / 2 + rc - rc * math.sin(math.pi / 2 * k / 5), d / 2 - rc + rc * math.cos(math.pi / 2 * k / 5)) for k in range(1, 6)]
        pts += [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2)]
        prism(pts, 0, H, mat, col=False, smooth=False)
        M.solid((0, H / 2, 0), (w, H, d))
    else:
        prism(rect(w, d), 0, H, mat, col=col)
    band(w, d, 0, 0.6, 0.08, trim)
    for s in sides:
        yaw = [0, math.pi / 2, math.pi, -math.pi / 2][s]
        L = w if s in (0, 2) else d
        D = d if s in (0, 2) else w
        n = max(1, int(L / 2.2))
        with M.at((0, 0, 0), yaw):
            for f in range(1, floors):
                y = f * fh
                # horizontal window band
                M.face([(-L / 2 + 0.8, y + 0.8, D / 2 + 0.01), (L / 2 - 0.8, y + 0.8, D / 2 + 0.01),
                        (L / 2 - 0.8, y + 2.1, D / 2 + 0.01), (-L / 2 + 0.8, y + 2.1, D / 2 + 0.01)], "glass")
                for i in range(n + 1):
                    box((-L / 2 + 0.8 + (L - 1.6) * i / n, y + 1.45, D / 2 + 0.04), (0.12, 1.3, 0.08), trim, top=False)
                if eyebrows:
                    box((0, y + 2.25, D / 2 + 0.35), (L - 1.2, 0.1, 0.7), trim)
            if fins and L > 6:
                for sx in (-1, 1):
                    box((sx * L * 0.18, H / 2 + 1.0, D / 2 + 0.25), (0.35, H + 2.0, 0.5), trim)
    if stepped:
        box((0, H + 0.4, 0), (w, 0.8, d), trim)
        box((0, H + 1.1, d * 0.1), (w * 0.4, 1.4, d * 0.5), mat)
        box((0, H + 2.0, d * 0.1), (w * 0.2, 0.6, d * 0.3), trim)
    return H


# ----------------------------------------------------------------- props

def lamp(c, h=5.0, kind="classic", glow="glow"):
    x, y, z = c
    if kind == "classic":
        cyl((x, y, z), 0.12, h, "iron_green", 6)
        box((x, y + 0.2, z), (0.4, 0.4, 0.4), "iron_green")
        for sx in (-1, 1):
            tube([(x, y + h - 0.4, z), (x + sx * 0.4, y + h - 0.1, z), (x + sx * 0.55, y + h - 0.2, z)], 0.04, "iron_green", 4)
            sphere((x + sx * 0.55, y + h - 0.45, z), 0.2, glow, 6, 3)
    else:   # modern sea-face lamp with a curved arm over the road
        cyl((x, y, z), 0.1, h, "metal", 6)
        tube([(x, y + h, z), (x, y + h + 0.4, z + 0.5), (x, y + h + 0.3, z + 1.4)], 0.06, "metal", 4)
        box((x, y + h + 0.2, z + 1.4), (0.3, 0.12, 0.6), glow)


def tree(c, h=7.0, r=3.0, kind="rain", seed=0):
    x, y, z = c
    rng = random.Random(seed)
    cyl((x, y, z), r * 0.08, h * 0.55, "bark", 6)
    if kind == "palm":
        cyl((x, y, z), 0.18, h, "bark", 6)
        for k in range(8):
            a = 2 * math.pi * k / 8 + rng.uniform(-0.2, 0.2)
            tip = (x + math.cos(a) * r, y + h - 1.2, z - math.sin(a) * r)
            mid = (x + math.cos(a) * r * 0.5, y + h + 0.4, z - math.sin(a) * r * 0.5)
            leaf_strip([(x, y + h, z), mid, tip], 0.45, "leaf")
        return
    for k in range(5):
        a = 2 * math.pi * k / 5 + rng.uniform(0, 1)
        rr = r * rng.uniform(0.45, 0.7)
        cx, cz = x + math.cos(a) * r * 0.45, z - math.sin(a) * r * 0.45
        sphere((cx, y + h * rng.uniform(0.68, 0.85), cz), rr, "leaf" if k % 2 else "leaf_dk", 7, 4)
    sphere((x, y + h * 0.9, z), r * 0.6, "leaf", 7, 4)


def leaf_strip(pts, w, mat):
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        dx, dz = b[0] - a[0], b[2] - a[2]
        L = math.hypot(dx, dz) or 1
        ox, oz = -dz / L * w, dx / L * w
        M.face([(a[0] - ox * 0.3, a[1], a[2] - oz * 0.3), (a[0] + ox * 0.3, a[1], a[2] + oz * 0.3), (b[0] + ox, b[1], b[2] + oz),
                (b[0] - ox, b[1], b[2] - oz)], mat)


def stall(c, yaw=0.0, awning="red", goods="yellow", seed=0):
    rng = random.Random(seed)
    with M.at(c, yaw):
        box((0, 0.45, 0), (2.0, 0.9, 1.0), "wood")
        for sx in (-0.95, 0.95):
            for sz in (-0.45, 0.45):
                cyl((sx, 0, sz), 0.04, 2.2, "metal", 4)
        M.face([(-1.15, 2.4, 0.75), (1.15, 2.4, 0.75), (1.15, 2.1, -0.65), (-1.15, 2.1, -0.65)][::-1], awning)
        M.face([(-1.15, 2.4, 0.75), (1.15, 2.4, 0.75), (1.15, 2.1, -0.65), (-1.15, 2.1, -0.65)], awning)
        for i in range(6):
            sphere((-0.75 + i * 0.3, 1.0, rng.uniform(-0.2, 0.2)), 0.14, goods if i % 2 else rng.choice(["red", "green", "saffron"]), 5, 3)


def cart(c, yaw=0.0, top="saffron", seed=0):
    with M.at(c, yaw):
        box((0, 0.85, 0), (1.6, 0.25, 0.9), "wood_lt")
        for sx in (-0.5, 0.5):
            lathe((sx, 0.42, 0.5), [(0.4, -0.05), (0.4, 0.05)], 10, "metal")
        box((0, 1.15, 0), (1.4, 0.4, 0.75), "glass")
        cyl((0.7, 0.95, 0), 0.03, 1.2, "metal", 4)
        cone((0.7, 2.0, 0), 0.9, 0.5, top, 8)


def tetrapod(c, s=1.0, seed=0):
    rng = random.Random(seed)
    with M.at(c, rng.uniform(0, 6.28), s):
        for (dx, dy, dz) in ((0, 1, 0), (0.94, -0.33, 0), (-0.47, -0.33, 0.82), (-0.47, -0.33, -0.82)):
            lathe((0, 0, 0), [(0.35, 0), (0.18, 0.9)], 5, "concrete", smooth=False) if dy > 0 else None
            if dy <= 0:
                tube([(0, 0, 0), (dx * 0.9, dy * 0.9, dz * 0.9)], 0.25, "concrete", 5)


def boat(c, yaw=0.0, L=8.0, hull="blue", stripe="yellow", cabin=True, flags=True):
    with M.at(c, yaw):
        w = L * 0.28
        prof = [(-L / 2, 0.0), (-L / 2 + 0.6, -0.9), (L / 2 - 1.5, -0.9), (L / 2, 0.4)]
        for side in (-1, 1):
            pts = [(side * w / 2 * (0.25 if i == 3 else 1.0), y, z) for i, (z, y) in enumerate(prof)]
            M.face([(side * w / 2, 0.6, -L / 2), (side * w / 2, -0.5, -L / 2 + 0.6), (side * w / 2, -0.5, L / 2 - 1.5),
                    (side * w * 0.15, 0.9, L / 2)][::(-1 if side > 0 else 1)], hull)
            box((side * w / 2, 0.35, 0), (0.06, 0.25, L * 0.8), stripe)
        M.face([(-w / 2, 0.3, -L / 2), (w / 2, 0.3, -L / 2), (w * 0.15, 0.3, L / 2), (-w * 0.15, 0.3, L / 2)][::-1], "wood")
        M.face([(-w / 2, 0.6, -L / 2), (w / 2, 0.6, -L / 2), (w / 2, -0.5, -L / 2 + 0.6), (-w / 2, -0.5, -L / 2 + 0.6)], hull)
        if cabin:
            box((0, 1.0, -L * 0.15), (w * 0.7, 1.4, L * 0.3), "white")
            box((0, 1.75, -L * 0.15), (w * 0.8, 0.12, L * 0.36), stripe)
        if flags:
            cyl((0, 0.3, L * 0.2), 0.04, 4.0, "wood", 4)
            for k, fc in enumerate(("saffron", "red", "green")):
                M.face([(0, 3.9 - k * 0.5, L * 0.2), (0, 3.6 - k * 0.5, L * 0.2), (0, 3.7 - k * 0.5, L * 0.2 + 0.8)], fc)
                M.face([(0, 3.6 - k * 0.5, L * 0.2), (0, 3.9 - k * 0.5, L * 0.2), (0, 3.7 - k * 0.5, L * 0.2 + 0.8)], fc)


def laundry_line(a, b, y, n, seed=0):
    """A line with hanging cloths from a to b (x, z)."""
    rng = random.Random(seed)
    tube([(a[0], y, a[1]), (b[0], y, b[1])], 0.015, "black", 3)
    cols = ["red", "blue", "yellow", "white", "pink", "green", "saffron", "white", "white"]
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    yaw = math.atan2(-(b[1] - a[1]), b[0] - a[0])
    with M.at((a[0], y, a[1]), yaw):
        x = 0.1
        while x < L - 0.4:
            cw = rng.uniform(0.4, 1.1)
            ch = rng.uniform(0.5, 1.3)
            c = rng.choice(cols)
            M.face([(x, -ch, 0), (x + cw, -ch, 0), (x + cw, 0, 0), (x, 0, 0)], c)
            M.face([(x + cw, -ch, 0), (x, -ch, 0), (x, 0, 0), (x + cw, 0, 0)], c)
            x += cw + rng.uniform(0.05, 0.25)


def railing(a, b, y=0.0, h=1.0, mat="iron_green", step=1.6):
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    n = max(1, int(L / step))
    for i in range(n + 1):
        t = i / n
        cyl((a[0] + (b[0] - a[0]) * t, y, a[1] + (b[1] - a[1]) * t), 0.04, h, mat, 4, smooth=False)
    tube([(a[0], y + h, a[1]), (b[0], y + h, b[1])], 0.035, mat, 4)
    tube([(a[0], y + h * 0.5, a[1]), (b[0], y + h * 0.5, b[1])], 0.025, mat, 4)


def statue(c, h=2.0, mat="metal", plinth="stone", yaw=0.0, rider=False):
    """A generic figure on a plinth (invented, no real likeness)."""
    x, y, z = c
    box((x, y + h * 0.4, z), (h * 0.6, h * 0.8, h * 0.6), plinth, col=True)
    box((x, y + h * 0.83, z), (h * 0.75, h * 0.06, h * 0.75), "stone_dk")
    with M.at((x, y + h * 0.86, z), yaw):
        if rider:
            box((0, h * 0.35, 0), (h * 0.22, h * 0.25, h * 0.7), mat)
            for sx in (-0.07, 0.07):
                for sz in (-0.25, 0.25):
                    box((sx * h, h * 0.12, sz * h), (h * 0.06, h * 0.24, h * 0.06), mat)
            box((0, h * 0.55, h * 0.38), (h * 0.12, h * 0.22, h * 0.12), mat)
        else:
            lathe((0, 0, 0), [(h * 0.12, 0), (h * 0.15, h * 0.35), (h * 0.11, h * 0.62), (h * 0.06, h * 0.66),
                              (h * 0.07, h * 0.74), (0, h * 0.8)], 8, mat)
            tube([(h * 0.1, h * 0.58, 0), (h * 0.22, h * 0.75, 0.05 * h)], h * 0.03, mat, 4)


def bench(c, yaw=0.0):
    with M.at(c, yaw):
        box((0, 0.42, 0), (1.8, 0.08, 0.45), "wood")
        box((0, 0.7, -0.2), (1.8, 0.35, 0.06), "wood")
        for sx in (-0.8, 0.8):
            box((sx, 0.2, 0), (0.08, 0.4, 0.4), "metal")


def flag(c, h=6.0, colours=("saffron", "white", "green")):
    x, y, z = c
    cyl((x, y, z), 0.06, h, "white", 6)
    for k, fc in enumerate(colours):
        M.face([(x, y + h - 0.1 - k * 0.35, z), (x + 1.6, y + h - 0.1 - k * 0.35, z), (x + 1.6, y + h - 0.45 - k * 0.35, z),
                (x, y + h - 0.45 - k * 0.35, z)][::-1], fc)
        M.face([(x, y + h - 0.1 - k * 0.35, z), (x + 1.6, y + h - 0.1 - k * 0.35, z), (x + 1.6, y + h - 0.45 - k * 0.35, z),
                (x, y + h - 0.45 - k * 0.35, z)], fc)


def plaza(w, d, mat="stone_grey", y=0.15, col=True, border="stone_dk"):
    """Raised paved plaza slab (kerb height) over the lot."""
    prism(rect(w, d), -0.4, y, mat, col=False)
    if col:
        M.solid((0, (y - 0.4) / 2, 0), (w, y + 0.4, d))
    if border:
        for (a, b) in ((( -w / 2, d / 2), (w / 2, d / 2)), ((w / 2, -d / 2), (-w / 2, -d / 2))):
            pass


def paving_grid(w, d, y, step, mat="stone_dk"):
    """Thin joint lines on a plaza so it does not read as one flat colour."""
    n = int(w / step)
    for i in range(1, n):
        x = -w / 2 + w * i / n
        M.face([(x - 0.04, y + 0.005, d / 2), (x + 0.04, y + 0.005, d / 2), (x + 0.04, y + 0.005, -d / 2), (x - 0.04, y + 0.005, -d / 2)], mat)
    n = int(d / step)
    for i in range(1, n):
        z = -d / 2 + d * i / n
        M.face([(-w / 2, y + 0.005, z + 0.04), (w / 2, y + 0.005, z + 0.04), (w / 2, y + 0.005, z - 0.04), (-w / 2, y + 0.005, z - 0.04)], mat)


def sign_board(c, w, h, mat="red", text_mat="white", yaw=0.0, letters=6, seed=0):
    """A painted board with blocky invented lettering (no real text)."""
    rng = random.Random(seed)
    with M.at(c, yaw):
        box((0, 0, 0), (w, h, 0.12), mat)
        lw = w * 0.8 / letters
        for i in range(letters):
            lh = h * rng.uniform(0.45, 0.6)
            box((-w * 0.4 + lw * (i + 0.5), 0, 0.07), (lw * 0.6, lh, 0.02), text_mat, top=False)
