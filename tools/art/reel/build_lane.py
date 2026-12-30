"""Models the reel lane: python3 build_lane.py <repo root>.

Writes build/lane/*.pmesh.gz (then run bake_lane.gd): the chawl, the stall, the street, the station
bridge, trees and small props. Needs numpy, scipy, pillow and bpy (only for its
ray caster). Positions come from lane_plan.at(), so the pieces line up with
the reel's stall shot."""
import math
import os
import sys

import numpy as np

import lane_plan as P
from lane_textures import FACADE_H, FACADE_L
from paintkit import Mesh, V, bake_ao, basis, export, grid_tris, rgb, unit

at = P.at
OUT = BUILD = ""
RY = lambda a: np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])


class Set:
    """Meshes by material, exported together as one file."""

    def __init__(self, name):
        self.name, self.m = name, {}

    def __getitem__(self, mat):
        if mat not in self.m:
            self.m[mat] = Mesh(mat)
        return self.m[mat]

    def save(self, extra=(), rays=28, dist=1.6, floor=0.42):
        ms = [m for m in self.m.values() if m.count]
        if rays:
            bake_ao([m for m in ms if not m.mat.startswith(("glow", "smoke"))], rays, dist, floor, extra=extra)
        n = export(os.path.join(BUILD, self.name + ".pmesh.gz"), ms)
        print("%-10s %6d triangles" % (self.name, n))


def steel_lathe(m, ctr, prof, c, sides=28, rot=None):
    """Turned steel with painted reflections: bright and dark upright bands."""
    k = len(m.c)
    m.lathe(ctr, prof, (1, 1, 1), sides, rot)
    for i in range(k, len(m.c)):
        n = m.n[i] if rot is None else m.n[i] @ rot
        a = np.arctan2(n[:, 0], n[:, 2])
        g = lambda x, w: np.exp(-(np.angle(np.exp(1j * (a - x))) / w) ** 2)
        b = .62 + .62 * g(-.55, .22) + .30 * g(.75, .30) - .25 * g(.15, .30) - .22 * g(-1.25, .3) + .10 * g(1.6, .4)
        b = np.where(np.abs(n[:, 1]) > .75, .92, b)[:, None]
        m.c[i] = np.clip(np.asarray(c) * b * (1.06 - .06 * b), 0, 1)


# ------------------------------------------------------------------ chawl

def fp(s, y, out=0.0):
    p, _n = P.wall(s, out)
    return V(p[0], y, p[1])


def wall_box(m, s0, s1, y0, y1, d0, d1, c=(1, 1, 1), uv=None, step=0.7):
    """Box that follows the facade: from s0 to s1, y0 to y1, d0 to d1 outward."""
    k = max(1, int(math.ceil((s1 - s0) / step)))
    ss = np.linspace(s0, s1, k + 1)
    ky = max(1, int((y1 - y0) / 0.8))
    f = lambda a, d, y: fp(a, y, d)
    for a, b in zip(ss[:-1], ss[1:]):
        if uv is None:
            u = [[a, FACADE_H - y0], [b, FACADE_H - y0], [b, FACADE_H - y1], [a, FACADE_H - y1]]
        else:
            t0, t1 = (a - s0) / (s1 - s0), (b - s0) / (s1 - s0)
            u0, u1 = uv[0] + (uv[2] - uv[0]) * t0, uv[0] + (uv[2] - uv[0]) * t1
            u = [[u0, uv[3]], [u1, uv[3]], [u1, uv[1]], [u0, uv[1]]]
        m.quad([f(a, d1, y0), f(b, d1, y0), f(b, d1, y1), f(a, d1, y1)], u, c, (1, ky))
        ud = [[a, 0], [b, 0], [b, d1 - d0], [a, d1 - d0]] if uv is None else [[uv[0], uv[1]]] * 4
        m.quad([f(a, d1, y1), f(b, d1, y1), f(b, d0, y1), f(a, d0, y1)], ud, c)
        m.quad([f(a, d0, y0), f(b, d0, y0), f(b, d1, y0), f(a, d1, y0)], ud, np.asarray(c) * 0.6)
    ue = [[0, FACADE_H - y0], [d1 - d0, FACADE_H - y0], [d1 - d0, FACADE_H - y1], [0, FACADE_H - y1]] if uv is None else [[uv[0], uv[3]]] * 4
    m.quad([f(s0, d0, y0), f(s0, d1, y0), f(s0, d1, y1), f(s0, d0, y1)], ue, np.asarray(c) * 0.9)
    m.quad([f(s1, d1, y0), f(s1, d0, y0), f(s1, d0, y1), f(s1, d1, y1)], ue, np.asarray(c) * 0.9)


def cell_uv(i):
    return ((i % 4) / 4 + 0.004, (i // 4) / 2 + 0.004, (i % 4 + 1) / 4 - 0.004, (i // 4 + 1) / 2 - 0.004)


def railing(m, s0, s1, y, h, out, c):
    """Wrought iron balcony front and sides with a crossed middle band."""
    path = [(s0, 0.0), (s0, out)] + [(s, out) for s in np.linspace(s0, s1, max(2, int((s1 - s0) / 0.4)))[1:-1]] + [(s1, out), (s1, 0.0)]
    pts = [fp(s, 0, d) for s, d in path]
    for a, b in zip(pts[:-1], pts[1:]):
        L = np.linalg.norm(b - a)
        z = basis(b - a)
        for yy, t in ((y + h, 0.075), (y + h * 0.7, 0.04), (y + h * 0.3, 0.04), (y + 0.06, 0.05)):
            m.box((a + b) / 2 + V(0, yy, 0), (t, t, L + 0.03), c, z)
        k = max(1, int(round(L / 0.17)))
        for i in range(k):
            p = a + (b - a) * (i + 0.5) / k
            m.box(p + V(0, y + h / 2, 0), (0.034, h, 0.034), c, z)
        k = max(1, int(round(L / 0.42)))
        for i in range(k):
            q0, q1 = a + (b - a) * i / k, a + (b - a) * (i + 1) / k
            for ya, yb in ((y + h * 0.3, y + h * 0.7), (y + h * 0.7, y + h * 0.3)):
                e0, e1 = q0 + V(0, ya, 0), q1 + V(0, yb, 0)
                m.box((e0 + e1) / 2, (0.03, 0.03, np.linalg.norm(e1 - e0)), c, basis(e1 - e0))


def laundry(m, s0, s1, y, out, items, seed):
    rng = np.random.default_rng(seed)
    k = len(items)
    m.tube([fp(s0, y + 0.02, out), fp((s0 + s1) / 2, y - 0.05, out), fp(s1, y + 0.02, out)], 0.012, (0.2, 0.16, 0.14), 4)
    for i, (col, ln, kind) in enumerate(items):
        a = s0 + (s1 - s0) * (i + 0.06) / k
        b = s0 + (s1 - s0) * (i + 0.90) / k
        rows, cs = 7, 6
        pts, uv, cc = [], [], []
        ph = rng.random() * 6
        for r in range(rows):
            for q in range(cs):
                t, f = r / (rows - 1), q / (cs - 1)
                bulge = 0.05 * math.sin(f * 9 + ph) * (0.3 + t) + 0.05 * t
                pts.append(fp(a + (b - a) * (f + 0.05 * math.sin(t * 3 + ph) * t), y - ln * t, out + 0.03 + bulge))
                uv.append([f * (b - a) * 2, t * ln * 2])
                shade = 0.82 + 0.18 * math.cos(f * 9 + ph)
                if kind and (int(f * 5.9) % 2 or int(t * 6.9) % 2):
                    shade *= 0.72
                cc.append(np.asarray(col) * shade)
        t = grid_tris(rows, cs)[:, [0, 2, 1]]
        m.add(pts, t, uv, cc, smooth=True)
        m.add(np.asarray(pts), t[:, [0, 2, 1]], uv, np.asarray(cc) * 0.6, smooth=True)


def chawl():
    S = Set("chawl")
    pl, dark, win, iron, paint = S["facade"], S["paint"], S["windows"], S["paint"], S["paint"]
    L = P.L1 + P.L2 + P.L3
    grey = np.array([0.30, 0.25, 0.215])
    # the wall itself, above the shops
    y0, y1 = 5.2, P.ROOF
    ss = np.concatenate([np.linspace(0, P.L1, 22), P.L1 + np.linspace(0, P.L2, 15)[1:], P.L1 + P.L2 + np.linspace(0, P.L3, 7)[1:]])
    ys = np.linspace(y0, y1, 16)
    holes = [(P.s_of(b[0]) + 0.12, P.s_of(min(b[2], 640)) - 0.12, P.h_of((b[0] + min(b[2], 640)) / 2, b[3] - 6), P.h_of((b[0] + min(b[2], 640)) / 2, b[4])) for b in P.BALCONIES]
    ss = np.unique(np.concatenate([ss] + [[h[0], h[1]] for h in holes]))
    ys = np.unique(np.concatenate([ys] + [[h[2], h[3]] for h in holes]))
    for a, b in zip(ss[:-1], ss[1:]):
        for c, d in zip(ys[:-1], ys[1:]):
            mid = ((a + b) / 2, (c + d) / 2)
            if any(h[0] < mid[0] < h[1] and h[2] < mid[1] < h[3] for h in holes):
                continue
            pl.quad([fp(a, c), fp(b, c), fp(b, d), fp(a, d)], [[a, FACADE_H - c], [b, FACADE_H - c], [b, FACADE_H - d], [a, FACADE_H - d]])
    # parapet band with a projecting lip
    wall_box(dark, 0, P.L1 + P.L2, y1 - 1.70, y1 - 1.46, 0, 0.42, grey * .7)
    wall_box(pl, 0, L, y1 - 0.02, y1 + 0.1, -0.3, 0.08, (0.6, 0.52, 0.46))
    # pilasters
    for px in (62, 172, 385, 478, 562):
        s = P.s_of(px)
        wall_box(pl, s - 0.24, s + 0.24, y0, y1 - 1.6, 0, 0.13, (1.04, 1.0, 0.95))
    for px in P.PIPES:
        s = P.s_of(px) + 0.02
        paint.tube([fp(s, 5.2, 0.24), fp(s, y1 - 1.5, 0.24)], 0.075, (0.11, 0.095, 0.09), 7)
        for y in np.arange(6.2, y1 - 1.6, 1.6):
            paint.tube([fp(s, y, 0.24), fp(s, y + 0.12, 0.24)], 0.1, (0.09, 0.08, 0.075), 7)
    # windows: dark reveal, painted leaf, sill
    for x0, yy0, x1, yy1, k in P.WINDOWS:
        s0, s1 = P.s_of(x0), P.s_of(x1)
        xm = (x0 + x1) / 2
        b, t = P.h_of(xm, yy1), P.h_of(xm, yy0)
        wall_box(win, s0, s1, b, t, 0, 0.05, (1, 1, 1), cell_uv(k), 5)
        fr = (0.17, 0.145, 0.13)
        for a0, a1, b0, b1 in ((s0 - .1, s0, b - .05, t + .1), (s1, s1 + .1, b - .05, t + .1), (s0 - .1, s1 + .1, t, t + .1)):
            wall_box(paint, a0, a1, b0, b1, 0, 0.13, fr)
        wall_box(paint, s0 - 0.16, s1 + 0.16, b - 0.14, b, 0, 0.26, (0.21, 0.18, 0.16))
    # sloping concrete sunshades
    for x0, yy0, x1, yy1 in P.CHAJJAS:
        s0, s1 = P.s_of(max(x0, 1)) - (1.5 if x0 == 0 else 0), P.s_of(x1)
        s0 = max(s0, 0)
        t = P.h_of((max(x0, 1) + x1) / 2, yy0) + 0.05
        for a, b in zip(np.linspace(s0, s1, 5)[:-1], np.linspace(s0, s1, 5)[1:]):
            o, h = 0.75, 0.32
            tp = [fp(a, t - h, o), fp(b, t - h, o), fp(b, t, 0), fp(a, t, 0)]
            dark.quad(tp, None or ((a, 1), (b, 1), (b, 0), (a, 0)), grey * .55, (2, 2))
            dark.quad([fp(a, t - h - .13, o), fp(b, t - h - .13, o), fp(b, t - h, o), fp(a, t - h, o)], ((a, .2), (b, .2), (b, 0), (a, 0)), grey * .75)
            dark.quad([fp(a, t - .13, 0), fp(b, t - .13, 0), fp(b, t - h - .13, o), fp(a, t - h - .13, o)], ((a, 1), (b, 1), (b, 0), (a, 0)), grey * 0.5)
        for s, fl in ((s0, 1), (s1, 0)):
            q = [fp(s, t - .13, 0), fp(s, t - .45, .75), fp(s, t - .32, .75), fp(s, t, 0)]
            dark.quad(q if fl else [q[1], q[0], q[3], q[2]], ((0, 1), (1, 1), (1, 0), (0, 0)), grey)
    # balconies: recess with a door, slab, canopy, iron and washing
    white, cream, red, ochre = (0.68, 0.60, 0.54), (0.66, 0.55, 0.44), (0.66, 0.34, 0.28), (0.66, 0.46, 0.22)
    wash = [[(white, 1.0, 0), (white, 1.15, 0), (red, 1.05, 1)], [(cream, .8, 0), (white, 1.0, 0), (ochre, 1.0, 0), (red, 1.35, 1)]]
    for i, b in enumerate(P.BALCONIES):
        s0, s1, lo, hi = holes[i]
        s0 -= 0.12; s1 += 0.12
        dep = 1.1
        # recess: back wall and cheeks
        win.quad([fp(s0, lo, -dep), fp(s1, lo, -dep), fp(s1, hi, -dep), fp(s0, hi, -dep)], [[.754, .496], [.996, .496], [.996, .004], [.754, .004]], (1.5, 1.4, 1.3), (3, 3))
        dark.quad([fp(s0, lo, 0), fp(s0, lo, -dep), fp(s0, hi, -dep), fp(s0, hi, 0)], ((0, 1), (1, 1), (1, 0), (0, 0)), (0.50, 0.34, 0.20), (2, 2))
        dark.quad([fp(s1, lo, -dep), fp(s1, lo, 0), fp(s1, hi, 0), fp(s1, hi, -dep)], ((0, 1), (1, 1), (1, 0), (0, 0)), (0.50, 0.34, 0.20), (2, 2))
        dark.quad([fp(s0, hi, 0), fp(s1, hi, 0), fp(s1, hi, -dep), fp(s0, hi, -dep)][::-1], ((0, 1), (1, 1), (1, 0), (0, 0)), (0.30, 0.20, 0.14))
        top = lo + 0.05
        wall_box(pl, s0 + .1, s1 - .2, lo - 0.42, top, -0.1, 1.05, (0.86, 0.80, 0.74))
        wall_box(dark, s0 + .05, s1 - .15, lo - 0.56, lo - 0.42, -0.1, 1.15, grey)
        wall_box(dark, s0, s1, hi, hi + 0.42, -0.1, 0.95, grey * .75)
        railing(iron, s0 + .15, s1 - .25, top, 1.12, 0.98, (0.085, 0.065, 0.065))
        laundry(S["cloth"], s0 + .10, s1 - .95, top + 1.45 + .15 * i, 1.12, wash[i], i)
    for i, b in enumerate(P.CORNER):
        s0, s1 = P.s_of(b[0]) + 0.2, P.L1 + P.L2 * 0.86
        lo, hi = P.h_of(600, b[3] - 4), P.h_of(600, b[4])
        for a in (s0 + 0.35, s0 + 2.0):
            wall_box(win, a, a + 0.95, lo, hi - 0.1, 0, 0.05, (0.8, 0.75, 0.75), cell_uv(3), 0.5)
        wall_box(pl, s0, s1, lo - 0.45, lo, 0, 0.72, (0.98, 0.88, 0.74), None, 0.45)
        wall_box(dark, s0 - .04, s1 + .04, lo - 0.56, lo - 0.45, 0, 0.78, grey, None, 0.45)
        railing(iron, s0 + .06, s1 - .06, lo, 1.1, 0.68, (0.085, 0.065, 0.065))
    # AC units on brackets
    for x0, yy0, x1, yy1 in P.ACS:
        s0, s1 = max(0, P.s_of(max(x0, 0)) - .45), P.s_of(x1) - .62
        b, t = P.h_of(max(x0, 5), yy1), P.h_of(max(x0, 5), yy0)
        wall_box(win, s0, s1, b, t, 0.0, 0.50, (.84, .80, .78), cell_uv(6), 5)
        for s in (s0 + .1, s1 - .1):
            wall_box(paint, s - .03, s + .03, b - .3, b, 0, .6, (0.14, 0.10, 0.09))
    # bed sheet hung out of the little middle window
    laundry(S["cloth"], P.s_of(428), P.s_of(462), P.h_of(445, 548), 0.35, [((0.50, 0.52, 0.60), 0.95, 1)], 9)
    # shop floor: boards, dark openings, a couple of rolled shutters
    wall_box(dark, 0, L, 5.05, 5.3, 0, 0.5, grey * .6)
    for x0, x1, yt in ((-20, 168, 690), (168, 416, 690), (416, 650, 726)):              # sooty fascia the boards hang on
        a_, b_ = max(0.0, P.s_of(x0)), P.s_of(x1)
        wall_box(dark, a_, b_, 5.05, P.h_of(max(20, (x0 + x1) / 2), yt), 0, .16, (.13, .11, .10))
    for x0, yy0, x1, yy1, k in P.BOARDS:
        s0, s1 = (0.0 if x0 < 0 else P.s_of(x0) - .20), P.s_of(x1) - .24       # they stand proud of the wall
        xm = max(20, (x0 + x1) / 2)
        wall_box(S["boards"], s0, s1, P.h_of(xm, yy1), P.h_of(xm, yy0), 0.16, 0.24, ((.72, .98, .98), (.60, .62, .66), (.52, .66, .74))[k], (0.01, k / 4 + .012, 0.99, (k + 1) / 4 - .012), 5)
    wall_box(dark, 0, P.L1 + P.L2, 0, 5.05, -1.6, -1.5, (0.10, 0.07, 0.075))
    for i, s in enumerate(np.linspace(0.3, P.L1 + 1.4, 6)):
        wall_box(pl, s - .28, s + .28, 0, 5.05, -0.4, 0.1, (0.62, 0.48, 0.40))
    wall_box(dark, 0.6, P.L1 + 1.2, 3.55, 3.7, 0, 1.2, (0.24, 0.16, 0.13))
    for a, b, c in ((3.8, 6.4, (0.36, 0.26, 0.22)), (10.2, 12.8, (0.30, 0.24, 0.24))):
        for y in np.arange(0, 3.4, 0.17):
            wall_box(paint, a, b, y, y + .15, -1.0, -0.94, np.asarray(c) * (0.85 + 0.2 * (int(y / .17) % 2)), None, 3)
    # plain back and side, only seen from the block behind
    b0, b1 = fp(0, 0, -9), fp(P.L1, 0, -9)
    up = V(0, y1, 0)
    e0, e1 = fp(0, 0, 0), fp(P.L1 + P.L2, 0, 0)
    for p, q_ in ((b1, b0), (b0, e0), (e1, b1)):
        w_ = np.linalg.norm(q_ - p)
        pl.quad([p, q_, q_ + up, p + up], ((0, FACADE_H), (w_, FACADE_H), (w_, 0), (0, 0)), (.62, .56, .52), (6, 5))
    # roof slab, TV mast
    n = [fp(s, y1, -0.05) for s in np.linspace(0, L, 40)]
    ctr = fp(4, y1, -6)
    for a, b in zip(n[:-1], n[1:]):
        dark.add([a, ctr, b], [[0, 1, 2]], None, grey)
    m0 = fp(P.s_of(268), y1, -0.3)
    paint.tube([m0 + V(0, -0.3, 0), m0 + V(0, 4.2, 0)], 0.05, (0.12, 0.09, 0.10), 6)
    S.save(dist=1.8, floor=0.36)
    return S


# ------------------------------------------------------------------ stall

CA = math.radians(11.0)                        # counter turned away on the right
CR = V(0.57, 0, -5.0)                          # front right corner
CU = V(math.cos(CA), 0, -math.sin(CA))         # along the front, to the right
CB = V(-math.sin(CA), 0, -math.cos(CA))        # into the stall


def st(x, y, z):
    """Stall space: x metres right along the front from its right corner
    (negative is left), y above the footpath, z back into the stall."""
    return CR + CU * x + CB * z + V(0, P.KERB + y, 0)


SROT = np.stack([CU, V(0, 1, 0), -CB], 1)
CH = 0.95                                      # counter height


def on(px, py, y=CH):
    """Stall (x, z) under a reel pixel on the level y above the footpath."""
    p = at(px, py, (P.EYE - P.KERB - y) * P.F / (py - P.HY)) - CR
    return float(p @ CU), float(p @ CB)


def stall():
    S = Set("stall")
    steel, paint, wood, tarp = S["steel"], S["metal"], S["wood"], S["tarp"]
    D, H = 1.02, 0.95
    W = -min((x for x in np.linspace(-3.2, -1, 900)), key=lambda x: abs(P.CX + P.F * st(x, 0, 0)[0] / -st(x, 0, 0)[2] - 84))      # left corner at reel column 84
    g = lambda x0, x1: ((x0, 1), (x1, 1), (x1, 0), (x0, 0))
    # front, right end, rolled lip, top
    steel.quad([st(-W, 0.05, 0), st(0, 0.05, 0), st(0, H - .1, 0), st(-W, H - .1, 0)], ((-.28, .98), (.97, .98), (.97, .02), (-.28, .02)), (1.78, 1.45, 1.12), (16, 6))
    steel.quad([st(0, 0.05, 0), st(0, 0.05, D), st(0, H - .1, D), st(0, H - .1, 0)], ((.4, .98), (.56, .98), (.56, .3), (.4, .3)), (.62, .6, .62), (6, 6))
    steel.quad([st(-W, 0.05, D), st(-W, 0.05, 0), st(-W, H - .1, 0), st(-W, H - .1, D)], ((.4, .98), (.56, .98), (.56, .3), (.4, .3)), (.42, .38, .38), (6, 6))
    paint.box(st(-W - .03, H - .05, D / 2), (.06, .1, D), (0.40, 0.35, 0.34), SROT, bevel=.018, sub=.25)
    paint.tube([st(-W, .05, -.004), st(-W, H - .1, -.004)], .004, (.66, .54, .45), 5)
    lip = (0.34, 0.285, 0.27)
    paint.box(st(-W / 2 + .03, H - .05, .0), (W + .1, .1, .06), lip, SROT, bevel=.018, sub=.25)
    paint.box(st(.03, H - .05, D / 2), (.06, .1, D), lip, SROT, bevel=.018, sub=.25)
    paint.quad([st(-W, H, 0), st(.05, H, 0), st(.05, H, D), st(-W, H, D)], ((0, 1), (3, 1), (3, 0), (0, 0)), (0.40, 0.345, 0.33), (18, 9))
    for y, z, c in ((H + .002, -.032, (1.0, .86, .72)), (H - .048, -.034, (.34, .29, .28)), (H - .098, -.032, (.86, .68, .54))):
        paint.tube([st(-W, y, z), st(.05, y, z)], .0055, c, 5)
    paint.box(st(-W / 2, .03, .05), (W, .06, .1), (.12, .09, .09), SROT)
    # raised work shelf at the back
    paint.box(st(-2.2, H + .08, D - .2), (1.8, .16, .4), (.36, .30, .29), SROT, bevel=.02, sub=.2)
        # vendors stand on a plank floor
    wood.box(st(-1.5, .1, D + .75), (3.4, .2, 1.4), (.6, .5, .45), SROT, uvm=.6)
    # posts and top rails
    ph = 2.32
    def col(px, z):
        """Stall x of reel column px at stall depth z."""
        xs = np.linspace(-4, 1, 2001)
        q = CR[None] + CU[None] * xs[:, None] + CB * z
        return float(xs[np.argmin(np.abs(P.CX + P.F * q[:, 0] / -q[:, 2] - px))])
    posts = [(col(36, .16), .16), (col(640, 1.0), 1.0), (col(325, D + .9), D + .9), (col(452, D + 1.4), D + 1.4)]
    for i, (x, z) in enumerate(posts):
        h = ph + .05 * (z > .5)
        wood.box(st(x, h / 2, z), (.064, h, .064), ((1.35, 1.25, 1.05), (.52, .47, .46), (.52, .47, .46), (.52, .47, .46))[i], SROT, uvm=.7, bevel=.012, sub=.3)
    for a, b in (((-3.1, ph + .02, D + .9), (-.1, ph - .06, D + .9)), ((-1.95, ph - .05, .1), (-1.95, ph + .05, D + 1)), ((-.30, ph - .1, .1), (-.2, ph, D + 1.4))):
        a, b = st(*a), st(*b)
        wood.box((a + b) / 2, (.07, .07, np.linalg.norm(b - a)), (.15, .13, .15), basis(b - a), uvm=.7)
    # the tarp: high along a ridge over the counter, front valance drooping
    nx, nz = 72, 36
    x0, x1 = -3.6, -.20
    rows, uv = [], []
    for j in range(nz + 1):
        t = j / nz
        r = []
        for i in range(nx + 1):
            f = i / nx
            x = x0 + (x1 - x0) * f
            z = -0.62 + t * 3.3
            ridge = 2.74 - .06 * f - .17 * f ** 3
            if z < .85:
                k = (z + .62) / 1.47
                lo = 2.23 + .36 * (1 - f)
                y = lo + (ridge - lo) * k ** .85
            else:
                y = ridge - .10 * (z - .85) - .03 * math.sin((z - .85) * 2.4)
            y -= .015 * math.sin(math.pi * ((x + .1) % 1.7) / 1.7) * (1 - .6 * abs(2 * t - 1))        # sag between poles
            e = max(0.0, 1 - t * 2.2)
            tri = lambda q: abs((q % 1.0) * 2 - 1) - .5                        # taut sheet: flat facets, hard creases
            y += (.030 + .030 * e) * tri(x * .92 + .30 * z + .2) + .022 * tri(x * 1.7 - .55 * z) - .07 * math.exp(-((x + 2.55 + .25 * z) / .10) ** 2) * (1 - t)      # loose lower edge and one deep fold
            if f > .86:
                y -= .03 * ((f - .86) / .14) ** 1.6                     # right end droops
            if j == 0:
                y -= .10 + .008 * math.sin(x * 7)   # valance
                z += .05
            r.append(st(x, y, z))
            uv.append([f * 1.9, t * 1.6])
        rows.append(r)
    v = np.asarray(rows).reshape(-1, 3)
    t = grid_tris(nz + 1, nx + 1)
    tarp.add(v, t, uv, (1.75, 1.22, 1.20), smooth=True)
    tarp.add(v - V(0, .012, 0), t[:, [0, 2, 1]], uv, (.30, .30, .38), smooth=True)
    u0, u1, u2, u3 = at(-60, 940, 7.3), at(720, 962, 7.3), at(740, 1012, 11.0), at(-60, 1006, 11.0)
    tarp.quad([u1, u0, u3, u2], ((0, 0), (2, 0), (2, 2), (0, 2)), (.42, .40, .50), (12, 10))
    tarp.quad([u0, u1, u2, u3], ((0, 0), (2, 0), (2, 2), (0, 2)), (.9, .7, .7), (6, 5))
    # frying: deep iron karahi on a burner, oil and vadas
    (kx, kz), ky = on(212, 1286, H + .37), H + .37
    KS = .79                                              # karahi scale
    k = st(kx, H, kz)
    iron = (.095, .078, .082)
    KR = np.array([[1, 0, 0], [0, math.cos(.15), -math.sin(.15)], [0, math.sin(.15), math.cos(.15)]])   # tipped to the buyer
    S["iron"].lathe(k, [(a * KS, b * KS) for a, b in ((.03, -.09), (.14, -.075), (.24, -.02), (.31, .07), (.36, .18), (.388, .31), (.40, .45), (.418, .460), (.392, .447), (.365, .36), (.33, .30))], iron, 40, KR)
    S["oil"].lathe(k, [(.366 * KS, .355 * KS), (.2, .356 * KS), (.0, .357 * KS)], (1.0, .66, .26), 28, KR)
    rng = np.random.default_rng(3)
    for i in range(5):
        a, r = rng.random() * 6.28, .24 * math.sqrt(rng.random())
        c = np.array([.90, .58, .20]) * (.75 + .4 * rng.random())
        S["food"].blob(k + KR @ V(r * math.sin(a), .286 + .012 * rng.random(), r * math.cos(a)), (.075, .055, .075), c, 5, 2.2, jitter=.05, seed=i)
    for i in range(190):                                   # froth
        a, r = rng.random() * 6.28, .23 * rng.random() ** .8
        w_ = .014 + .020 * rng.random()
        S["oil"].blob(k + KR @ V(r * math.sin(a), .356 * KS + .003, r * math.cos(a)), (w_, .010, w_), np.array([1.0, .88, .60]) * (.75 + .3 * rng.random()), 4)
    for s in (-1, 1):
        c = k + CU * (.40 * KS * s) + V(0, .45 * KS, 0)
        S["iron"].tube([c + CB * .055 - V(0, .02, 0), c + CU * s * .03 + V(0, .09, 0) + CB * .050, c + CU * s * .04 + V(0, .125, 0), c + CU * s * .03 + V(0, .09, 0) - CB * .050, c - CB * .055 - V(0, .02, 0)], .017, iron, 8)
    S["iron"].box(k + V(0, .05, 0), (.5, .1, .5), (.10, .08, .08), SROT, bevel=.02)
    S["glow_fire"].lathe(k, [(.17, .06), (.12, .13)], (1.0, .45, .12), 16)
    # pav: a pyramid of soft square buns with browned tops
    def bun(p, s, sd, yaw):
        r2 = np.random.default_rng(sd)
        n = 8
        m = Mesh("food")
        m.blob((0, 0, 0), (s, s * .72, s), (1, 1, 1), n, 3.6, RY(yaw))
        v = m.v[0]
        t = np.clip((v[:, 1] / (s * .36) + .05) / 1.0, 0, 1)[:, None]
        e = np.clip(np.hypot(v[:, 0], v[:, 2])[:, None] / (s * .55), 0, 1)
        col = np.array([.97, .88, .70]) * (1 - t) + (np.array([.62, .26, .08]) * (1 - .35 * e) + np.array([.86, .50, .20]) * .35 * e) * t
        S["food"].add(v + p, m.t[0], m.uv[0], col * (.92 + .14 * r2.random()), n=m.n[0])
    i = 0
    px, pz = on(146, 1512)
    px = -W + .27
    for lay, (nx_, nz_) in enumerate(((4, 3), (3, 2), (2, 2))):
        for a in range(nx_):
            for b in range(nz_):
                x = px + .012 * lay + (a - (nx_ - 1) / 2) * .114 + rng.normal(0, .004)
                z = pz + .11 + (b - (nz_ - 1) / 2) * .114 + rng.normal(0, .004)
                bun(st(x, H + .048 + .080 * lay + .02, z), .122, i, CA + rng.normal(0, .07)); i += 1
    paint.box(st(px, H + .008, pz + .11), (.60, .016, .46), (.42, .36, .34), SROT)
    for dx, dz, sx, sz in ((0, -.225, .60, .012), (0, .225, .60, .012), (-.295, 0, .012, .46), (.295, 0, .012, .46)):      # tray lip
        paint.box(st(px + dx, H + .030, pz + .11 + dz), (sx, .030, sz), (.40, .34, .32), SROT)
    # chutney bowl, chilli tray, newspaper, leaf plates
    bx, bz = on(464, 1512)
    b = st(bx, H, bz + .09)
    steel_lathe(paint, b, [(.070, 0), (.096, .03), (.110, .072), (.116, .074), (.104, .068), (.09, .05)], (.56, .49, .45), 26)
    S["food"].lathe(b, [(.10, .060), (.05, .062), (0, .063)], (.30, .33, .10), 20)
    tx, tz = on(520, 1492)
    tz += .13
    paint.box(st(tx, H + .035, tz), (.40, .07, .27), (.24, .19, .18), SROT, bevel=.01)
    for i in range(60):
        p = st(tx + rng.normal(0, .085), H + .075 + .10 * max(0, 1 - i / 60) * rng.random() + .03, tz + rng.normal(0, .06))
        a = rng.normal(0, .45)
        dr = V(math.cos(a), rng.normal(0, .16), math.sin(a)) * .068
        q = np.array([p - dr, p - dr * .3 + V(0, .009, 0), p + dr * .4 + V(0, .006, 0), p + dr])
        S["food"].tube(q, [.007, .014, .011, .002], np.array([.42, .39, .13]) * (.6 + .7 * rng.random()), 5)
    nx1, nz1 = on(610, 1494)
    for i in range(24):
        S["paper"].box(st(nx1 + rng.normal(0, .006), H + .008 + i * .0072, nz1 + .13 + rng.normal(0, .006)), (.27, .0052, .25), np.array([.86, .78, .68]) * (.78 + .25 * (i % 2)), SROT @ RY(rng.normal(0, .03)))
    # tall steel canisters, stacked glasses, kettle, chai glasses with chai
    st_c = (.82, .74, .69)
    for px_, w_, y0_, h in ((547, 58, 1405, .33), (584, 32, 1405, .16), (516, 24, 1412, .12), (606, 26, 1400, .12), (60, 60, 1395, .2)):
        x, z = on(px_, y0_)
        d_ = -(st(x, 0, z)[2]); r = w_ / 2 * d_ / P.F
        c = st(x, H, z)
        steel_lathe(paint, c, [(r, 0), (r, h * .30), (r * 1.05, h * .32), (r, h * .34), (r, h * .64), (r * 1.05, h * .66), (r, h * .68), (r, h - .01), (r * .96, h), (0, h * 1.01)], st_c, 24)
    # tea counter on the right with cut-glass chai
    ty = H + .32
    gx, gz = on(604, 1296, ty)
    paint.box(st(gx + .02, H + .16, gz + .16), (.42, .32, .40), (.40, .33, .31), SROT, bevel=.02, sub=.15)
    for i, dx in enumerate((-.085, -.028, .029, .086)):
        c = st(gx + dx, ty, gz + .02 * (i % 2))
        S["glassy"].lathe(c, [(.022, 0), (.027, .075), (.025, .075), (.022, .012)], (.72, .50, .36), 12)
        S["food"].lathe(c, [(.0, .008), (.024, .008), (.0275, .064), (0, .065)], (.72, .40, .18), 12)
    # tube light under the tarp and the haze behind the stall
    S["glow_tube"].box(at(77, 1032, 7.6), (.22, .022, .022), (.50, .34, .12), SROT)
    S.save(rays=32, dist=.9, floor=0.34)
    return S


# ----------------------------------------------------------------- street

SITE = (-14.0, 22.0, -50.0, 4.0)                 # lane-space ground the lane fills in the map: x0, x1, z0, z1


def street(site=False):
    """The road, footpath and kerb. `site` trims the road to SITE for the map."""
    S = Set("street_site" if site else "street")
    k0, k1 = V(-.93, 0, -3.66), V(.44, 0, -4.06)
    d = unit(k1 - k0)                                   # kerb runs right and away
    n = V(d[2], 0, -d[0])
    n = n if n[2] < 0 else -n                           # toward the stall
    o = k0 + n * .04
    q = lambda a, b, y: o + d * a + n * b + V(0, y, 0)
    tar, pav = S["tar"], S["paving"]
    # tar everywhere, dense near the camera so the shade can sit in it
    for a0, a1, b0, b1, s in ((-14, 14, -10, 14, 24), (-60, 70, 14, 90, 20), (14, 70, -60, 14, 12), (-60, -14, -60, 14, 10), (-14, 14, -60, -10, 8)) if not site else ():
        c = [q(a0, b0, 0), q(a1, b0, 0), q(a1, b1, 0), q(a0, b1, 0)]
        tar.quad(c, [[a0 / 5, -b0 / 5], [a1 / 5, -b0 / 5], [a1 / 5, -b1 / 5], [a0 / 5, -b1 / 5]], (1, 1, 1), (s, s))
    if site:
        x0, x1, z0, z1 = SITE
        uv = [[(p - o) @ d / 5, -(p - o) @ n / 5] for p in (V(x0, 0, z1), V(x1, 0, z1), V(x1, 0, z0), V(x0, 0, z0))]
        tar.quad([V(x0, 0, z1), V(x1, 0, z1), V(x1, 0, z0), V(x0, 0, z0)], uv, (1, 1, 1), (28, 40))
    pw, pr = 4.6, 6.0                                    # the stall's footpath island
    a1 = float((CR - o) @ d) + .12                        # it narrows past the stall
    for x0, x1, dep in ((-14 if not site else -11.5, a1, pw), (a1, pr, .98)):
        pav.quad([q(x0, .11, P.KERB), q(x1, .11, P.KERB), q(x1, dep, P.KERB), q(x0, dep, P.KERB)], [[x0 / 3, -.05], [x1 / 3, -.05], [x1 / 3, -dep / 3], [x0 / 3, -dep / 3]], (.62, .66, .58), (40, 16))
    S["paint"].box((q(a1, .98, P.KERB) + q(pr, .98, P.KERB)) / 2, (.05, .02, pr - a1), (.33, .25, .21), basis(d))
    kb = S["kerb"]
    bl, KT = .237, P.KERB
    px = lambda a: P.CX + P.F * q(a, 0, 0)[0] / -q(a, 0, 0)[2]
    aa = np.linspace(-1, 1, 2001)
    a0 = float(aa[np.argmin([abs(px(a) - 100) for a in aa])])               # a yellow block starts at reel column 100
    for i in range(int(((-11.5 if site else -14) - a0) / bl), int((pr - a0) / bl)):
        a, w = a0 + i * bl, bl - .003
        u0 = 0.5 * ((i + 1) % 2)
        uv = [[u0 + .01, .98], [u0 + .49, .98], [u0 + .49, .02], [u0 + .01, .02]]
        kb.quad([q(a, 0, 0), q(a + w, 0, 0), q(a + w, .012, KT - .008), q(a, .012, KT - .008)], uv, (1, .98, .96), (3, 2))
        kb.quad([q(a, .012, KT - .008), q(a + w, .012, KT - .008), q(a + w, .11, KT + .004), q(a, .11, KT + .004)], uv, (1.0, .98, .95), (3, 1))
    # worn lane lines crossing toward the bus
    line = S["paint"]
    def stripe(p0, p1, w, c, gaps=None):
        p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
        L = np.linalg.norm(p1 - p0); u = (p1 - p0) / L; s = V(-u[2], 0, u[0]) * w / 2
        a = 0.0
        while a < L:
            b = min(L, a + (gaps[0] if gaps else L))
            y = V(0, .012, 0)
            line.quad([p0 + u * a + s + y, p0 + u * b + s + y, p0 + u * b - s + y, p0 + u * a - s + y], ((a, 0), (b, 0), (b, w), (a, w)), c, (6, 1))
            a = b + (gaps[1] if gaps else L)
    G = lambda x, y: at(x, y, P.EYE * P.F / (y - P.HY))
    stripe(G(745, 1200), G(1180, 1264), .16, (.62, .54, .52))
    stripe(G(700, 1248), G(1180, 1385), .13, (.52, .45, .44), (2.2, 1.6))
    stripe(G(840, 1512), G(1040, 1538), .10, (.44, .32, .24))
    # far kerb and footpath in front of the chawl
    for m in (0,):
        pav.quad([fp(-0.0, .15, 3.2), fp(P.L1, .15, 3.2), fp(P.L1, .15, -1.6), fp(0, .15, -1.6)], ((0, 1), (5, 1), (5, 0), (0, 0)), (.9, .85, .85), (12, 3))
        wall_box(kb, 0, P.L1 + 1.0, 0, .16, 3.0, 3.2, (1, 1, 1), (0, .02, 8, .98), 2.0)
    # the foreground lies in deeper shade
    v, n_, uv, c, t = tar.arrays()
    k = np.clip((-v[:, 2] - 3.6) / 2.6, 0, 1)[:, None]
    tar.c = [c * (.70 + .30 * k)]; tar.v, tar.n, tar.uv, tar.t = [v], [n_], [uv], [t]
    S.save(rays=0)
    return S


# ----------------------------------------------------------------- bridge

def viaduct(paint, T, rot, f0, f1, ty):
    """The brick viaduct the train stands on: piers, round arches open right
    through, a stone course along the top. `T(s, o, y)`: along, toward the
    lane, up. The lane sees it behind the station bridge; the streets around
    see it from every side, where a flat wall read as a slab."""
    brick, shade, stone = (.34, .27, .27), (.24, .19, .20), (.55, .46, .40)
    back, front = -1.3, .2
    bays = 9
    step = (f1 - f0) / bays
    pier = 1.0
    top = ty - .35                                       # under the top course
    r = (step - pier) / 2
    spring = top - .45 - r
    for i in range(bays + 1):
        s = f0 + i * step
        paint.box(T(s, (back + front) / 2, spring / 2), (front - back, spring, pier), brick, rot, sub=1.5)
        paint.box(T(s, (back + front) / 2, spring), (front - back + .2, .18, pier + .2), stone, rot)
        paint.box(T(s, (back + front) / 2, (spring + top) / 2), (front - back, top - spring, pier), brick, rot, sub=1.0)
    for i in range(bays):
        mid = f0 + (i + .5) * step
        arc = [(mid - r * math.cos(a), spring + r * math.sin(a)) for a in np.linspace(0, math.pi, 13)]
        for (s0, y0), (s1, y1) in zip(arc, arc[1:]):
            for o, turn, c in ((front, False, brick), (back, True, shade)):
                face = [T(s0, o, y0), T(s1, o, y1), T(s1, o, top), T(s0, o, top)]
                if turn:
                    face = [face[1], face[0], face[3], face[2]]
                paint.quad(face, ((s0 / 3, 1), (s1 / 3, 1), (s1 / 3, 0), (s0 / 3, 0)), c, (1, 2))
            # the underside of the arch, and its ring of stones
            paint.quad([T(s0, back, y0), T(s1, back, y1), T(s1, front, y1), T(s0, front, y0)],
                       ((0, 1), (1, 1), (1, 0), (0, 0)), shade, (2, 1))
            e0, e1 = T(s0, front + .03, y0), T(s1, front + .03, y1)
            paint.box((e0 + e1) / 2, (.08, .2, np.linalg.norm(e1 - e0)), stone, basis(e1 - e0))
    paint.box(T((f0 + f1) / 2, (back + front) / 2, ty - .175), (front - back + .25, .35, f1 - f0 + pier + .3), (.36, .28, .28), rot, sub=2.0)


def bridge():
    S = Set("bridge")
    paint, roof = S["paint"], S["roofsheet"]
    a, b = at(752, 1000, 50), at(1190, 1000, 39)
    a[1] = b[1] = 0
    u = unit(b - a)
    n = V(-u[2], 0, u[0]); n = n if n[2] > 0 else -n     # toward the camera
    q = lambda s, o, y: a + u * s + n * o + V(0, y, 0)
    L = 26.0
    s0 = -5.0
    blue = np.array([.22, .31, .43]); steel_ = np.array([.34, .27, .26]); cream = np.array([.80, .68, .52])
    DY, RYY = 6.35, 9.9
    # deck and fascia
    paint.box(q((L + s0) / 2, -1.6, DY - .2), (L - s0, .4, 3.4), (.26, .20, .20), basis(np.cross(u, (0, 1, 0)) * 1.0), sub=2)
    # roof: two slopes of corrugated sheet
    for sg in (1, -1):
        e = 1.25 if sg > 0 else -4.1
        p = [q(s0, e, RYY - .1), q(L, e, RYY - .1), q(L, -.1, RYY + 1.15), q(s0, -.1, RYY + 1.15)]
        uv = ((s0 / 3.1, 1), (L / 3.1, 1), (L / 3.1, 0), (s0 / 3.1, 0))
        if sg < 0:
            p = [p[1], p[0], p[3], p[2]]
        roof.quad(p, uv if sg > 0 else [uv[1], uv[0], uv[3], uv[2]], (1, 1, 1), (24, 3))
        roof.quad([x - V(0, .05, 0) for x in p][::-1], ((0, 0), (5, 0), (5, 1), (0, 1)), (.30, .28, .32), (24, 3))
    paint.box(q((L + s0) / 2, .92, RYY - .02), (.1, .22, L - s0), blue * .8, basis(u))
    # portal frames, knee braces, truss
    for i, s in enumerate(np.arange(s0 + .4, L, 3.6)):
        for o in (.55, -3.75):
            big = o > 0
            paint.box(q(s, o, RYY / 2), (.30 if big else .2, RYY, .30), blue * (1.0 if big else .6), basis(u), sub=1.0, bevel=.03)
            for sg in (-1, 1):
                e0, e1 = q(s, o, RYY - 1.1), q(s + sg * 1.05, o, RYY - .1)
                paint.box((e0 + e1) / 2, (.09, .09, np.linalg.norm(e1 - e0)), blue * .7, basis(e1 - e0))
        paint.box(q(s, -1.6, RYY - .05), (.12, .16, 4.6), blue * .6, basis(n))
    # railing on the deck
    for o in (.02, -3.2):
        for y in (.35, .75, 1.12):
            paint.box(q((L + s0) / 2, o, DY + y), (.05, .05, L - s0), blue * .75, basis(u))
        for s in np.arange(s0, L, .28):
            paint.box(q(s, o, DY + .56), (.03, 1.12, .03), blue * .7, basis(u))
    # stairs down to the left, solid cream parapet, seen in front of the deck
    t0, t1 = q(5.6, 2.0, DY), q(-3.4, 2.0, 3.2)
    dd = t1 - t0
    for off, cc in ((0.0, cream), (-1.9, cream * .8)):
        w = n * off
        p = [t1 + w + V(0, -.45, 0), t0 + w + V(0, -.45, 0), t0 + w + V(0, .95, 0), t1 + w + V(0, .95, 0)]
        paint.quad(p, ((0, 1), (9, 1), (9, 0), (0, 0)), cc, (12, 2)); paint.quad([p[1], p[0], p[3], p[2]], ((0, 1), (9, 1), (9, 0), (0, 0)), cc * .7, (12, 2))
        e0, e1 = p[3], p[2]
        paint.box((e0 + e1) / 2, (.16, .1, np.linalg.norm(e1 - e0)), cc * 1.05, basis(e1 - e0))
    paint.quad([t1 + V(0, 0, 0), t0, t0 - n * 1.9, t1 - n * 1.9], ((0, 1), (9, 1), (9, 0), (0, 0)), (.32, .26, .25), (9, 1))
    # tube lights
    for s in (8.0,):
        S["glow_tube"].box(q(s, .4, RYY - .75), (.07, .07, 1.5), (1.0, .95, .82), basis(u))
    # the local train standing behind, cream with a purple band
    T = lambda s, o, y: q(s, -9 + o, y)
    ty, th = 7.5, 3.1
    f0, f1 = -13.0, L
    band = lambda y0, y1, c: paint.quad([T(f0, 0, y0), T(f1, 0, y0), T(f1, 0, y1), T(f0, 0, y1)], ((0, 1), (30, 1), (30, 0), (0, 0)), c, (10, 1))
    band(ty, ty + 1.15, (.36, .20, .33)); band(ty + 1.15, ty + 1.28, (.62, .40, .42)); band(ty + 1.28, ty + th, (.84, .70, .52))
    paint.quad([T(f0, 0, ty + th), T(f1, 0, ty + th), T(f1, -1.4, ty + th + .45), T(f0, -1.4, ty + th + .45)], ((0, 1), (30, 1), (30, 0), (0, 0)), (.50, .42, .40), (10, 1))
    for s in np.arange(f0 + .7, f1, 1.35):
        paint.box(T(s, .02, ty + 2.0), (1.0, .98, .05), (.55, .44, .36), basis(n))
        paint.box(T(s, .05, ty + 2.0), (.80, .80, .06), (.13, .11, .14), basis(n), bevel=.02)
    viaduct(paint, T, basis(u), f0, f1, ty)
    # the train is a body from the streets around, not a card: ends and back
    for f, turn in ((f0, False), (f1, True)):
        end = [T(f, -1.4, ty), T(f, 0, ty), T(f, 0, ty + th), T(f, -1.4, ty + th)]
        if turn:
            end = [end[1], end[0], end[3], end[2]]
        paint.quad(end, ((0, 1), (1, 1), (1, 0), (0, 0)), (.62, .50, .42), (2, 3))
    paint.quad([T(f1, -1.4, ty), T(f0, -1.4, ty), T(f0, -1.4, ty + th + .45), T(f1, -1.4, ty + th + .45)],
               ((0, 1), (30, 1), (30, 0), (0, 0)), (.55, .44, .38), (10, 1))
    S.save(rays=20, dist=2.5, floor=.5)
    crowd = []
    rng = np.random.default_rng(8)
    for s in (-3.6, -2.9, -2.3, -1.7, -1.0, -.4, .2, .9, 1.5, 2.2, 2.8, 3.4, 4.1, 7.6, 7.9, 8.6, 9.6, 10.1, 13.5):
        crowd.append([*(q(s + rng.normal(0, .12), -.55 - rng.random() * 1.9, DY)), math.atan2(n[0], n[2]) + rng.normal(0, .6)])
    for f in np.linspace(.17, .72, 34):
        p = t0 + dd * f - n * (.35 + 1.1 * rng.random()) + V(0, .45, 0)
        crowd.append([p[0], p[1], p[2], math.atan2(-dd[0], -dd[2]) + rng.normal(0, .5)])
    return crowd


# ------------------------------------------------------------ green, wires

def leaves(m, ctr, r, count, size, seed, cols, shell=.55):
    """Cloud of small square leaf dabs, lit ones on top."""
    rng = np.random.default_rng(seed)
    d = rng.normal(size=(count, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
    rad = shell + (1 - shell) * rng.random((count, 1)) ** .5
    p = np.asarray(ctr) + d * rad * np.asarray(r)
    for i in range(count):
        z = unit(d[i] * .12 + rng.normal(0, .08, 3) + V(0, 0, 1.0))
        b = basis(z, unit(V(0, 1, 0) + rng.normal(0, .05, 3)))
        s = size * (.6 + .9 * rng.random())
        a, e = b[:, 0] * s, b[:, 1] * s * (.6 + .5 * rng.random())
        k = np.clip(.32 + .40 * d[i][1] + rng.normal(0, .16), 0, 1) if rng.random() > .10 else 1.35
        c = np.asarray(cols[0]) * (1 - k) + np.asarray(cols[1]) * k
        q = np.array([p[i] - a - e, p[i] + a - e, p[i] + a + e, p[i] - a + e])
        n = np.tile(unit(d[i] * .8 + V(0, .4, .3)), (4, 1))
        m.add(q, [[0, 2, 1], [0, 3, 2]], np.array([[0, 1], [1, 1], [1, 0], [0, 0]]) * s, c, n=n)


def beyond():
    """What only the reel's own frame needs: trees, palm and towers behind the bridge."""
    S = Set("beyond")
    lf, bark = S["leaf"], S["paint"]
    # trees and palm beyond the bridge
    far = ((.085, .10, .07), (.22, .225, .14))
    for i, (x, y, rx, ry, d, k) in enumerate(((735, 640, 95, 80, 62, 520), (700, 700, 70, 60, 60, 240), (800, 650, 40, 50, 64, 140), (1165, 560, 65, 85, 60, 420), (1090, 610, 45, 32, 62, 160), (1200, 640, 70, 60, 60, 160))):
        leaves(lf, at(x, y, d), (rx / P.F * d, ry / P.F * d, 2.0), int(k * 5.0), .125, 50 + i, far, .15)
    pc = at(1032, 556, 60)
    bark.tube([V(pc[0] + .3, 0, pc[2]), V(pc[0] + .15, 8, pc[2]), pc], [.28, .2, .17], (.26, .19, .17), 7)
    rng = np.random.default_rng(5)
    for a in np.linspace(0, 6.28, 37)[:-1]:
        dr = V(math.cos(a), 0, math.sin(a) * .6); L = 1.7 + .5 * rng.random(); up = 1.0 + 1.6 * rng.random(); end = rng.uniform(-1.0, 1.1)
        prev = pc
        for j in range(1, 7):
            t = j / 6
            p = pc + dr * L * t + V(0, up * t + (end - up) * t * t, 0)
            w = np.cross(dr, V(0, 1, 0)) * .05 + V(0, .34 * (1 - .6 * t), 0)
            c = np.array([.075, .115, .05]) * (.7 + .8 * rng.random())
            qd = np.array([prev - w, p - w, p + w * .3, prev + w * .3])
            nn = np.tile(unit(V(0, .5, .8)), (4, 1))
            lf.add(qd, [[0, 2, 1], [0, 3, 2]], None, c, n=nn)
            prev = p
    # hazy towers
    tw = S["paint"]; tc = np.array([.60, .78, .82])
    for x0, x1, y, d, c in ((742, 800, 552, 170, (.46, .38, .38)), (788, 824, 572, 172, (.42, .34, .36)), (840, 912, 598, 185, (.48, .39, .39)), (905, 952, 616, 180, (.50, .41, .40))):
        a, b = at(x0, y, d), at(x1, y, d)
        w = b[0] - a[0]
        c = np.asarray(c) * tc
        tw.box(V((a[0] + b[0]) / 2, a[1] / 2, -d), (w, a[1], w), c)
        tw.box(V((a[0] + b[0]) / 2 + w * .1, a[1] + 1, -d), (w * .45, 2, w * .4), np.asarray(c) * .95)
        for yy in np.arange(a[1] - 3, a[1] - 26, -3.2):
            for f in np.linspace(.14, .86, 5):
                tw.box(V(a[0] + w * f, yy, -d + w / 2 + .1), (w * .09, 1.3, .1), np.asarray(c) * .86)
    S.save(rays=0)


def green():
    S = Set("green")
    lf, bark = S["leaf"], S["paint"]
    dk, lt = (.055, .068, .030), (.30, .27, .075)
    # branch over the camera's right shoulder
    D = 7.0
    for i, (x, y, rx, ry, k) in enumerate(((760, 110, 70, 50, 70), (725, 215, 22, 30, 16), (860, 60, 190, 90, 260), (1040, 40, 200, 110, 330), (690, 95, 60, 60, 46), (660, 30, 60, 40, 34), (705, 175, 26, 40, 14), (1150, 170, 110, 120, 200), (1000, 180, 150, 60, 170), (790, 170, 60, 60, 60), (930, 240, 70, 50, 70), (1160, 320, 34, 50, 36), (985, 285, 34, 34, 26), (770, 20, 90, 40, 70), (1130, 60, 120, 120, 200))):
        leaves(lf, at(x, y, D + (i % 3) * .5), (rx / P.F * D, ry / P.F * D, .7), int(k * 5.0), .0195, i, ((.085, .085, .035), (.33, .29, .085)), .1)
    for pts, r in (([(1300, -60), (1120, 40), (960, 70), (820, 60)], (.05, .012)), ([(1120, 40), (1150, 200), (1165, 330)], (.03, .008)), ([(1000, 60), (960, 160), (930, 240)], (.025, .008))):
        bark.tube([at(x, y, D + .2) for x, y in pts], np.linspace(*r, len(pts)), (.10, .07, .06), 7)
    bark.tube([at(1300, -60, D + .2), V(3.5, 4.6, -7.3), V(3.7, 2.0, -7.3), V(3.75, 0, -7.3)], [.05, .09, .11, .16], (.21, .155, .13), 9)      # its trunk stands right of the frame
    bark.tube([V(-4.5, 0, -13.2), V(-4.35, 2.6, -13.1), at(-20, 560, 13)], [.14, .11, .06], (.21, .155, .13), 8)
    # left tree in front of the chawl
    for i, (x, y, rx, ry, k) in enumerate(((10, 520, 75, 75, 260), (-10, 610, 60, 50, 140), (38, 585, 34, 40, 80), (-40, 440, 60, 60, 110))):
        leaves(lf, at(x, y, 13), (rx / P.F * 13, ry / P.F * 13, .8), int(k * 3.2), .055, 30 + i, (dk, (.34, .33, .08)), .2)
    S["paint"].tube([V(-6.35, 0, -20), V(-6.35, 10.2, -20)], [.13, .09], (.20, .15, .13), 8)
    # overhead wires: pole on the left to the chawl and the bridge
    w = S["paint"]
    def wire(a, b, sag, r=.016):
        a, b = np.asarray(a), np.asarray(b)
        t = np.linspace(0, 1, 15)[:, None]
        p = a * (1 - t) + b * t; p[:, 1] -= (4 * sag * t * (1 - t))[:, 0]
        w.tube(p, r, (.055, .042, .05), 4, caps=False)
    for (p0, p1, sag) in (((-30, 280, 20), (580, 455, 33), .5), ((-30, 312, 20), (586, 470, 33), .6), ((-30, 225, 20), (400, 326, 29.5), .35), ((-30, 330, 20), (600, 700, 33), .55),
                          ((0, 372, 20), (640, 706, 34), .9), ((220, 650, 29), (640, 690, 34), .9), ((360, -60, 24), (606, 306, 33), .15), ((636, 660, 34), (735, 790, 47), .1), 
                          ((190, 560, 29), (640, 588, 34), .7), ((0, 420, 24), (172, 560, 28), .1)):
        ends = [at(x, y, -P.wall(P.s_of(x))[0][1] - .05) if d >= 24 and 0 < x < 640 else at(x, y, d) for x, y, d in (p0, p1)]      # ends on the wall
        wire(*ends, sag, .022)
        for q, (x, y, d) in zip(ends, (p0, p1)):
            if d >= 24 and 0 <= x <= 640 and y > 0:
                w.box(q - V(0, .10, .02), (.16, .34, .12), (.10, .085, .08))      # the junction box it runs into
    S.save(rays=0)


# ----------------------------------------------------------------- props

def welded(parts, step=.011, k=.030):
    """One smooth skin round tapered limbs: `parts` are (points, radii). The
    limbs melt into each other over about `k` metres, with no seams."""
    from scipy.interpolate import PchipInterpolator
    from skimage.measure import marching_cubes          # pip install scikit-image
    from paintkit import smooth_normals
    balls = []
    for pts, rad in parts:
        u = np.arange(len(pts)); L = np.linalg.norm(np.diff(np.array(pts, float), axis=0), axis=1).sum()
        q = np.linspace(0, len(pts) - 1, max(3, int(L / .016)))
        balls.append((PchipInterpolator(u, np.array(pts, float))(q), PchipInterpolator(u, np.array(rad, float))(q)))
    lo = np.min([p.min(0) for p, _ in balls], 0) - .16; hi = np.max([p.max(0) for p, _ in balls], 0) + .16
    ax = [np.arange(l, h, step) for l, h in zip(lo, hi)]
    G = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
    f = np.zeros(G.shape[:3])
    for p, r in balls:
        d = np.full(G.shape[:3], 9.0)
        for c, rr in zip(p, r):
            d = np.minimum(d, np.linalg.norm(G - c, axis=-1) - rr)
        f += np.exp(-d / (k * .5))
    v, t, _n, _ = marching_cubes(-k * .5 * np.log(np.maximum(f, 1e-30)), 0.0, spacing=(step,) * 3)
    v = v + lo
    n = smooth_normals(v, t)
    ctr = np.array([np.concatenate([p for p, _ in balls])[np.argmin(np.linalg.norm(np.concatenate([p for p, _ in balls]) - x, axis=1))] for x in v[:200]])
    if ((v[:200] - ctr) * n[:200]).sum() < 0:
        t = t[:, [0, 2, 1]]; n = -n
    return v, t, n


def dog(S, o, yaw, k=.66, c0=(.70, .39, .15), c1=(.90, .76, .58)):
    """Indie street dog, tan with a pale belly, mid step. Nose along +x."""
    r = RY(yaw) * k
    o = np.asarray(o)
    c0, c1 = np.array(c0), np.array(c1)
    lo = lambda q: (q[0] - .02, q[1] - .075 - .12 * max(0, q[0] - .45), *q[2:])      # head low, sniffing
    parts = [
        ([(-.36, .52, 0), (-.28, .53, 0), (-.14, .525, 0), (.02, .515, 0), (.16, .50, 0), (.27, .515, 0)], [.062, .088, .080, .088, .108, .092]),      # trunk
        ([(.26, .53, 0), (.34, .53, 0), lo((.43, .570, 0))], [.078, .058, .052]),                                                                 # neck
        ([lo(q) for q in ((.44, .572, 0), (.49, .578, 0))], [.060, .054]), ([lo(q) for q in ((.50, .570, 0), (.58, .548, 0), (.645, .530, 0))], [.042, .031, .022]),               # skull, muzzle
        ([lo(q) for q in ((.50, .545, 0), (.560, .492, 0), (.592, .458, 0))], [.028, .019, .012]),                                                              # open jaw
        ([(-.34, .55, 0), (-.46, .56, 0), (-.57, .62, 0), (-.62, .70, 0)], [.030, .024, .020, .008])]
    for z, dx in ((.058, .07), (-.058, -.07)):
        parts.append(([(.22, .47, z), (.215 + dx * .5, .33, z), (.255 + dx, .19, z), (.235 + dx, .045, z), (.275 + dx, .022, z)], [.058, .034, .023, .019, .017]))
    for z, dx in ((.060, .10), (-.060, -.04)):
        parts.append(([(-.27, .47, z), (-.20 + dx * .5, .33, z), (-.31 + dx, .20, z), (-.285 + dx, .045, z), (-.245 + dx, .022, z)], [.080, .056, .026, .020, .018]))
    v, t, n = welded(parts)
    p = v
    sm = lambda a, b_, x: (lambda q: q * q * (3 - 2 * q))(np.clip((x - a) / (b_ - a), 0, 1))
    wob = .03 * np.sin(p[:, 0] * 23 + 1.3 * np.sin(p[:, 0] * 51)) + .02 * np.sin(p[:, 0] * 71 + p[:, 1] * 40)
    k_ = sm(.49, .33, p[:, 1] + wob) + .75 * sm(.53, .63, p[:, 0]) * sm(.575, .53, p[:, 1]) + .5 * np.clip(-n[:, 1], 0, 1)
    k_ = np.clip(k_, 0, 1)[:, None]
    mott = 1 - .20 * np.clip(np.sin(p[:, 0:1] * 33 + 2 * np.sin(p[:, 1:2] * 29)) * np.sin(p[:, 1:2] * 41 + p[:, 2:3] * 30), 0, 1)
    coat = (c0 * mott * (1 - k_) + c1 * k_) * (.80 + .22 * n[:, 1:2]) * (1 - .22 * sm(.20, .02, p[:, 1])[:, None])
    S["paint"].add(o + v @ r.T, t, None, coat, n=n @ RY(yaw).T)
    m = S["paint"]
    f = lambda *q: o + r @ V(*q)
    m.blob(f(*lo((.660, .540, 0))), (.022, .020, .024), (.08, .06, .06), 6)
    m.tube([f(*lo(q)) for q in ((.55, .515, 0), (.595, .482, .004), (.622, .455, .008), (.632, .425, .008))], np.array([.010, .014, .013, .007]) * k, (.78, .36, .33), 6, squash=.4)
    for z in (-1, 1):
        m.blob(f(*lo((.532, .598, z * .037))), (.013, .014, .012), (.05, .035, .035), 5)
        # soft ear, folded over and hanging
        e = [(.455, .622, .034), (.432, .632, .052), (.412, .600, .062), (.414, .555, .058)]
        m.tube([f(*lo((x, y, q * z))) for x, y, q in e], np.array([.016, .027, .024, .007]) * k, c0 * .62, 8, squash=.35)


def props():
    """What the people hold, the dog, and the tiffin cycle, all where the
    reel's stall shot has them."""
    S = Set("props")
    steel, ink = (.66, .56, .49), (.10, .08, .085)
    m = S["metal"]
    dog(S, at(28, 2036, 3.95) * V(1, 0, 1) + V(0, P.KERB, 0), math.radians(8))
    # cook: strainer full of vadas
    h, c = at(88, 1186, 5.75), at(243, 1226, 5.62)
    m.tube([h, h + (c - h) * .5, c - unit(c - h) * .11], .009, (.34, .28, .26), 6)
    w = basis(unit(V(.1, .75, .65)))
    for r in (.115, .088, .06, .03):
        a = np.linspace(0, 6.283, 21)
        m.tube([c + w[:, 0] * r * math.cos(t) + w[:, 1] * r * math.sin(t) - w[:, 2] * .035 * (1 - (r / .115) ** 2) for t in a], .005 if r < .1 else .008, (.42, .33, .28), 5, caps=False)
    for a in np.linspace(0, 3.14, 8)[:-1]:
        d = w[:, 0] * math.cos(a) + w[:, 1] * math.sin(a)
        m.tube([c - d * .115, c - w[:, 2] * .034, c + d * .115], .004, (.40, .32, .27), 4)
    rng = np.random.default_rng(2)
    for i in range(6):
        S["food"].blob(c + w[:, 0] * np.clip(rng.normal(.02, .040), -.045, .065) + w[:, 1] * np.clip(rng.normal(-.02, .035), -.055, .05) + w[:, 2] * .03, (.075, .07, .07), np.array([.88, .56, .20]) * (.8 + .3 * rng.random()), 6, jitter=.06, seed=i)
    # tea: tilted steel pot, a long stream, the glass it lands in
    d = 6.0
    p0 = at(562, 1046, d + .28)
    ax = unit(V(.93, -.32, .15))
    rot = basis(ax)
    rot = np.stack([rot[:, 0], rot[:, 2], -rot[:, 1]], 1)
    steel_lathe(m, p0 - ax * .085, [(0, 0), (.066, .002), (.070, .02), (.070, .145), (.076, .15), (.066, .148), (.060, .04), (0, .035)], steel, 22, rot)
    q = [at(576 + 37 * (1 - (1 - t) ** 2.2), 1066 + 210 * t ** 1.3, d + .28 * (1 - t)) for t in np.linspace(0, 1, 18)]
    S["food"].tube(q, np.linspace(.0085, .004, 18), (.90, .66, .38), 8)
    # vada pav in her right hand, the chai glass in her left
    def pav(p, s, yaw=0.0):
        b = RY(yaw)
        b = b @ np.array([[math.cos(.25), -math.sin(.25), 0], [math.sin(.25), math.cos(.25), 0], [0, 0, 1]])
        S["food"].blob(p + b @ V(0, s * .24, 0), (s, s * .56, s * .95), (.90, .62, .30), 10, 4.2, b)
        S["food"].blob(p + b @ V(.012, 0, .016), (s * .72, s * .46, s * .80), (.62, .36, .12), 8, 2.2, b, jitter=.05)
        S["food"].blob(p + b @ V(0, -s * .24, 0), (s, s * .44, s * .95), (.95, .84, .64), 10, 4.2, b)
    pav(at(690, 1392, 4.37), .077, .5)
    g = at(741, 1424, 4.30)
    S["glassy"].lathe(g - V(0, .04, 0), [(.026, 0), (.034, .088), (.031, .088), (.025, .01)], (.80, .62, .48), 14)
    S["food"].lathe(g - V(0, .04, 0), [(0, .008), (.027, .008), (.0325, .062), (0, .063)], (.76, .47, .25), 14)
    pav(at(46, 1312, 4.45), .085, .2)
    # Adi's green chilli
    S["food"].tube([at(462, 1318, 4.02), at(466, 1340, 4.02), at(471, 1366, 4.02)], [.004, .009, .006], (.40, .46, .14), 6)
    # briefcase of the second clerk
    S["leather"].box(at(1018, 1392, 8.55), (.25, .27, .09), ink, RY(-.2), bevel=.02)
    S["leather"].tube([at(1000, 1360, 8.55), at(1004, 1348, 8.55), at(1032, 1348, 8.55), at(1036, 1360, 8.55)], .012, ink, 6)
    # the tiffin cycle at the right edge
    wc = at(1124, 2165, 3.55)
    R_ = wc[1]
    fx = unit(V(.86, 0, -.51))                                      # the cycle's heading, away to the right
    a = np.linspace(0, 6.283, 41)
    for r, t, col in ((R_ - .02, .021, (.09, .075, .08)), (R_ - .046, .010, (.46, .38, .34))):
        S["paint"].tube([wc + fx * r * math.cos(k) + V(0, r * math.sin(k), 0) for k in a], t, col, 8, caps=False)
    for k in np.linspace(0, 6.283, 29)[:-1]:
        m.tube([wc + V(0, 0, .02 * math.cos(k * 14)), wc + fx * (R_ - .05) * math.cos(k) + V(0, (R_ - .05) * math.sin(k), 0)], .0022, (.50, .42, .38), 3)
    m.lathe(wc - V(0, 0, .03), [(0, 0), (.03, 0), (.03, .06), (0, .06)], (.4, .33, .3), 10, np.stack([V(1, 0, 0), V(0, 0, 1), V(0, -1, 0)], 1))
    side = V(-fx[2], 0, fx[0])
    dark = (.12, .09, .09)
    for sg in (-1, 1):
        S["paint"].tube([wc + side * .055 * sg, wc + side * .055 * sg + V(0, R_ + .12, 0) + fx * .05], .011, dark, 6)
    S["paint"].tube([wc, wc + fx * .5 + V(0, .02, 0)], .013, dark, 6)
    S["paint"].tube([wc + V(0, R_ + .1, 0), wc + fx * .62 + V(0, R_ + .22, 0)], .014, dark, 6)
    S["paint"].tube([wc + fx * .5 + V(0, .02, 0), wc + fx * .42 + V(0, R_ + .45, 0)], .014, dark, 6)
    ry = R_ + .03
    rack = basis(fx)
    S["wood"].box(wc + V(0, ry, 0) + fx * .06, (.34, .022, .62), (.24, .20, .20), rack, uvm=.5)
    i = 0
    for u in (-.20, -.02, .16, .34):
        for v in (.13, -.03):
            b = wc + V(0, ry + .02, 0) + fx * u + side * v
            h = .27 + .03 * ((i * 7) % 3 - 1); r = .067; i += 1
            pr = [(r * .96, 0)]
            for t in range(3):
                y0, y1 = h * t / 3, h * (t + 1) / 3
                pr += [(r, y0 + .006), (r, y1 - .012), (r * 1.06, y1 - .009), (r * 1.06, y1 - .002)]
            pr += [(r * .98, h + .004), (r * .3, h + .008), (0, h + .008)]
            steel_lathe(m, b, pr, np.array(steel) * (1.18 + .1 * (i % 2)), 26)
            for t in range(3):
                yb = h * (t + 1) / 3 - .014
                m.lathe(b, [(r * 1.012, yb - .010), (r * 1.03, yb - .008), (r * 1.03, yb), (r * 1.012, yb + .002)], (.13, .10, .10), 26)
            for sg in (-1, 1):
                m.tube([b + side * r * 1.08 * sg, b + side * r * 1.08 * sg + V(0, h, 0)], .006, steel, 5)
            m.tube([b + side * r * 1.08 + V(0, h, 0), b + side * r * .8 + V(0, h + .06, 0), b - side * r * .8 + V(0, h + .06, 0), b - side * r * 1.08 + V(0, h, 0)], .0045, np.array(steel) * .5, 5)
    S.save(rays=24, dist=.35, floor=.4)


def main():
    global OUT, BUILD
    BUILD = os.path.join(sys.argv[1], "build", "lane")
    os.makedirs(BUILD, exist_ok=True)
    OUT = os.path.join(sys.argv[1], "art", "lane")
    only = sys.argv[2:]
    import json
    jobs = {"chawl": chawl, "stall": stall, "street": street, "bridge": bridge, "green": green, "beyond": beyond, "street_site": lambda: street(True), "props": props}
    for k, f in jobs.items():
        if only and k not in only:
            continue
        r = f()
        if k == "bridge":
            json.dump({"bridge_crowd": [[round(float(x), 3) for x in p] for p in r]}, open(os.path.join(OUT, "crowd.json"), "w"))


if __name__ == "__main__":
    main()
