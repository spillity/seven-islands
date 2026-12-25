"""The painted cast: python3 cast.py <repo root> <makehuman checkout> [names].

Each person is a MakeHuman body wearing real garments: shirts, kurtas and
trousers are lofted round the body's outline and hang from chest, seat and
shoulder, with modelled folds that are also painted into the colour. Skinned
to Humanoid's skeleton. Output: build/lane/cast/<name>.pmesh.gz (then run bake_lane.gd)

To add a person, add one entry to CAST."""
import math
import os
import sys

import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

import body as B
from paintkit import Mesh, V, basis, export, grid_tris, smooth_normals, unit

SEG = 64
TH = np.linspace(0, 2 * math.pi, SEG + 1)         # 0 = back (+z), pi/2 = +x (left)


def c8(*c):
    return np.array(c, float) / 255


def vnoise(seed, n=8):
    r = np.random.default_rng(seed)
    ph, fr = r.random((n, 3)) * 6.28, r.normal(0, 1, (n, 3))

    def f(p, s):
        return sum(np.sin(p @ (fr[i] * s) + ph[i, 0]) for i in range(n)) / n ** .5
    return f


class Person:
    def __init__(self, spec, mh):
        self.s = spec
        self.lod = spec.get("level", "_hd")
        self.b = B.Body(spec.get("body", "male"), mh if self.lod == "_hd" else None, self.lod, spec.get("slim", 1.0), spec.get("head", 1.0))
        self.m = {}
        self.hd = self.b.heads
        self.seed = spec.get("seed", 1)
        b = self.b
        if self.lod == "_hd":
            b.express(spec.get("face", {}))
            for side, k in (("L", "curl_l"), ("R", "curl_r")):
                b.curl(side, spec.get(k, .22), thumb=spec.get("thumb", .4))
        b.sample()
        v, d = b.pv, b.pd
        self.torso = np.isin(d, [B.HIPS, B.SPINE, B.CHEST, B.NECK, B.LSH, B.RSH, B.LUL, B.RUL]) | (np.isin(d, [B.LUA, B.RUA]) & (np.abs(v[:, 0]) < abs(self.hd[B.LUA][0]) + .012) & (v[:, 1] > self.hd[B.LUA][1] - .045))
        self.torso_v = self.torso[:len(b.v)]
        self.skin_t = B.Skinner(b, np.isin(b.dom, [B.HIPS, B.SPINE, B.CHEST, B.NECK, B.LSH, B.RSH, B.LUL, B.RUL]) | (np.isin(b.dom, [B.LUA, B.RUA]) & (b.v[:, 1] > self.hd[B.LUA][1] - .06)))
        self.sk = {s: B.Skinner(b, np.isin(b.dom, k)) for s, k in (("L", [B.LSH, B.LUA, B.LLA, B.LH]), ("R", [B.RSH, B.RUA, B.RLA, B.RH]), ("l", [B.HIPS, B.LUL, B.LLL, B.LF]), ("r", [B.HIPS, B.RUL, B.RLL, B.RF]))}
        self.rx = self.surf_tree = cKDTree(b.v)

    def add(self, mat, v, t, uv, c, W, n=None):
        """Skinned triangles: W is a 20-column weight matrix or a bone id."""
        if mat not in self.m:
            self.m[mat] = Mesh(mat); self.m[mat].bw = []
        v = np.asarray(v, float)
        if np.isscalar(W):
            w = np.zeros((len(v), 20)); w[:, W] = 1; W = w
        self.m[mat].add(v, t, uv, c, n=smooth_normals(v, np.asarray(t)) if n is None else n)
        self.m[mat].bw.append(W)

    def prim(self, mat, W, fn):
        """Build with Mesh primitives; W: bone id or function of points."""
        m = Mesh(mat); fn(m)
        v, n, uv, c, t = m.arrays()
        self.add(mat, v, t, uv, c, W(v) if callable(W) else W, n)

    # --------------------------------------------------------- lofts
    def ring_center(self, y):
        b = self.b
        m = self.torso & (np.abs(b.pv[:, 1] - y) < .015)
        z = b.pv[m][:, 2]
        return V(0, (z.min() + z.max()) / 2) if m.sum() else V(0, 0)

    def torso_field(self, y0, y1, step, ease, taper, flare=0.0, over=0.0):
        ys = np.arange(y1, y0 - 1e-6, -step)
        cs = np.array([self.ring_center(max(y, self.hd[B.LUL][1] - .12)) for y in ys])
        cs = np.stack([gaussian_filter(cs[:, k], 3, mode="nearest") for k in range(2)], 1)
        R = []
        prev = None
        lo = self.s.get("taper_lo", taper)                     # below the seat cloth hangs free
        for y, c in zip(ys, cs):
            seat = y < self.hd[B.HIPS][1] - .02
            tp = lo if seat else taper
            r = self.b.slice_r(max(y, .55), c, TH[:-1], self.torso)
            r = prev - tp * step if r is None else r + ease * min(1.0, max(.25, (self.hd[B.NECK][1] - y) / .12)) + over * np.clip((self.hd[B.HIPS][1] + .06 - y) / .08, 0, 1)
            if prev is not None and y < self.hd[B.LUA][1] - .06:
                r = np.maximum(r, prev - tp * step)
                r = r + (flare if seat or "taper_lo" not in self.s else 0) * step
            R.append(r); prev = r
        R = gaussian_filter(np.array(R), (1.3, 1.6), mode=("nearest", "wrap"))
        return ys, cs, R

    def loft_rings(self, ys, cs, R):
        th = TH
        R = np.hstack([R, R[:, :1]])
        P = np.stack([cs[:, :1] + R * np.sin(th), np.repeat(ys[:, None], SEG + 1, 1), cs[:, 1:] + R * np.cos(th)], -1)
        return P

    def emit_loft(self, mat, P, col, shade, W, uvm=.45, flip=True, keep=None, inside=True):
        """P: rings top to bottom (rows, SEG+1, 3)."""
        P, shade = P[::-1], shade[::-1]              # bottom to top for grid_tris
        m, k = P.shape[:2]
        v = P.reshape(-1, 3)
        t = grid_tris(m, k)
        n = smooth_normals(v, t).reshape(m, k, 3)
        e = n[:, 0] + n[:, -1]
        n[:, 0] = n[:, -1] = e / np.maximum(np.linalg.norm(e, axis=1, keepdims=True), 1e-9)
        u = np.concatenate([np.zeros((m, 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=2), 1)], 1)
        uv = np.stack([u, -P[..., 1]], -1).reshape(-1, 2) / uvm
        c = (np.asarray(col) * shade[..., None]).reshape(-1, 3)
        n = n.reshape(-1, 3)
        if keep is not None:                         # signed field, cut clean
            v, (n, uv, c), t = B.clip(v, [n, uv, c], t, keep[::-1].reshape(-1))
        w = W(v)
        self.add(mat, v, t, uv, c, w, n)
        if inside:
            self.add(mat, v - n * .003, t[:, [0, 2, 1]], uv, c * .45, w, -n)

    def fold(self, P, amp_fn, seed):
        """Folds: displace a loft along its normals; returns P and the painted
        shade that goes with them."""
        m, k = P.shape[:2]
        nz = vnoise(seed); nz2 = vnoise(seed + 7)
        v = P.reshape(-1, 3)
        t = grid_tris(m, k)[:, [0, 2, 1]]
        n = smooth_normals(v, t).reshape(m, k, 3)
        d = amp_fn(P, nz, nz2)
        d[:, -1] = d[:, 0]
        blur = gaussian_filter(d, (3, 3), mode=("nearest", "wrap"))
        sh = 1 + np.clip((d - blur) / .006, -1, 1) * .15 + np.clip(d / .012, -1, 1) * .06
        return P + n * d[..., None], sh

    # ------------------------------------------------------- garments
    def shirt(self, col, hem=.80, sleeve=.72, ease=.022, mat="cloth", collar=True, gap=0.0, taper=.12, flare=.02, placket=True, pocket=False, neck=1.0, scoop=0.0, fold=1.0, slit=False, cuffs=False):
        hd, b = self.hd, self.b
        top = hd[B.NECK][1] + .012
        ys, cs, R = self.torso_field(hem, top, .0125, ease, taper, flare, .020 if hem < hd[B.HIPS][1] else 0)
        P = self.loft_rings(ys, cs, R)
        chest = hd[B.CHEST][1]; arm = hd[B.LUA][1]

        def amp(P, nz, nz2):
            y = P[..., 1]; th = np.broadcast_to(TH, y.shape)
            low = np.clip((chest - y) / max(chest - hem, .1), 0, 1)
            a = .0050 * low ** 1.3 * (.6 + .5 * nz2(P, 3.0)) * np.sin(th * 7 + 2.5 * nz(P, 2.2) + 1.6 * nz(P, 6.0) + y * 5)                      # hanging folds
            a += .0038 * np.exp(-((y - (hd[B.SPINE][1] - .02)) / .07) ** 2) * np.sin(y * 95 + 2.4 * nz2(P, 7.0) + np.sin(th * 2) * 2)   # waist creases
            pull = np.exp(-((y - (arm - .13)) / .075) ** 2) * np.abs(np.sin(th)) ** 2
            a += .006 * pull * np.sin((y * 1.0 + np.abs(P[..., 0]) * 1.1) * 88 + 1.5 * nz(P, 9.0))   # armpit pulls
            a += .003 * nz2(P, 16.0) * np.clip((arm - y) / .1, 0, 1)
            return a * fold
        P, sh = self.fold(P, amp, self.seed)
        sh *= .93 + .12 * np.clip((P[..., 1] - hem) / .5, 0, 1)
        sh[-2:] *= .82                                                                               # hem stitch
        W = self.torso_w
        keep = np.ones(P.shape[:2])
        front = np.abs(TH - math.pi)
        if gap:
            keep = np.minimum(keep, front[None] - gap * (1 + .5 * np.clip((chest + .06 - ys) / .4, -.6, 1))[:, None])
        if scoop:
            fr = np.clip(np.cos(TH - math.pi), 0, 1)
            keep = np.minimum(keep, top - scoop * fr[None] ** 2 - .020 - ys[:, None])
        if getattr(self, "slit_y", None):                                                            # open side seams
            side = np.abs(np.abs(TH - math.pi) - math.pi / 2)
            keep = np.minimum(keep, side[None] * .2 - (.030 * np.clip((self.slit_y - ys) / .25, 0, 1) - .001)[:, None])
        self.P, self.ys = P, ys
        self.cover = None if hem > hd[B.HIPS][1] else hem
        self.emit_loft(mat, P, col, sh, W, keep=keep)
        if sleeve > 0:
            for side in "LR":
                self.sleeve(side, col, sleeve, ease, mat, fold, cuffs)
        if collar:
            self.collar(col, gap)
        if placket and not gap:
            self.strip_front(np.asarray(col) * .98, .012, hem + .02, top - .02)
            for y in np.arange(hem + .08, top - .05, .092):
                p = self.on_front(0, y)
                self.prim("cloth", W, lambda m: m.blob(p + V(0, 0, -.003), (.010, .010, .005), np.asarray(col) * .62, 4))
        if pocket:
            c = np.asarray(col)
            sx = .078
            g = [[self.on_front(x, y, .004) for x in np.linspace(sx - .036, sx + .036, 7)] for y in np.linspace(1.22, 1.30, 6)]
            self.patch(g, c * .98, c * .86)

    def torso_w(self, v):
        w = self.skin_t(v)
        y = v[:, 1]
        # cloth under the armpit belongs to the trunk, not the arm
        k = np.clip((self.hd[B.LUA][1] - .03 - y) / .05, 0, 1)
        for a, to in ((B.LUA, B.CHEST), (B.RUA, B.CHEST), (B.LSH, B.CHEST), (B.RSH, B.CHEST)):
            mv = w[:, a] * k; w[:, a] -= mv; w[:, to] += mv
        # below the seat: hang from the hips, follow each thigh a little
        hip = self.hd[B.LUL][1]
        d = np.clip((hip + .02 - y) / .30, 0, 1)
        s = np.clip(v[:, 0] / .10 * .5 + .5, 0, 1); s = s * s * (3 - 2 * s)
        w2 = np.zeros_like(w); w2[:, B.HIPS] = 1 - .72 * d; w2[:, B.LUL] = .72 * d * s; w2[:, B.RUL] = .72 * d * (1 - s)
        m = np.clip((hip + .06 - y) / .08, 0, 1)[:, None]
        return w * (1 - m) + w2 * m

    def on_front(self, x, y, off=.0025):
        """Point on the front of the last lofted garment."""
        i = int(np.argmin(np.abs(self.ys - y)))
        r = self.P[i]
        f = r[r[:, 2] < r[:, 2].mean()]
        o = np.argsort(f[:, 0])
        return V(x, y, np.interp(x, f[o, 0], f[o, 2]) - off)

    def strip_front(self, col, w, y0, y1):
        ys = np.arange(y0, y1, .02)
        g = [[self.on_front(x, y) for x in (-w, 0, w)] for y in ys]
        self.patch(g, col, np.asarray(col) * .8)

    def patch(self, g, col, edge):
        g = np.asarray(g)
        m, k = g.shape[:2]
        c = np.tile(np.asarray(col, float), (m, k, 1))
        c[0] = c[:, 0] = c[:, -1] = edge
        c[-1] = edge
        t = grid_tris(m, k)[:, [0, 2, 1]]            # seen from the front (-z), x runs right to left
        v = g.reshape(-1, 3)
        self.add("cloth", v, t, v[:, :2] / .45, c.reshape(-1, 3), self.torso_w(v))

    def collar(self, col, gap):
        hd = self.hd
        y = hd[B.NECK][1] - .004
        b = self.b
        nk = np.isin(b.pd, [B.NECK, B.HEAD, B.CHEST]) & (np.abs(b.pv[:, 1] - y - .02) < .010)
        q = b.pv[nk]; c = V(0, (q[:, 2].min() + q[:, 2].max()) / 2)
        open_ = .28 if not gap else .55
        th = np.linspace(-(math.pi - open_), math.pi - open_, 40)
        r = B.hull_r(q[:, [0, 2]] - c, th) + .009
        rows = []
        for dy, dr in ((-.02, .006), (.030, .001), (.036, .005), (.030, .009), (.006, .015), (-.008, .018)):
            tip = 1 + .12 * (np.abs(th) / math.pi) ** 6 * (dy < .01)
            dip = -.030 * (np.abs(th) / math.pi) ** 3
            rows.append(np.stack([c[0] + (r + dr) * tip * np.sin(th), np.full_like(th, y + dy) + dip, c[1] + (r + dr) * tip * np.cos(th)], 1))
        g = np.array(rows)
        v = g.reshape(-1, 3)
        t = grid_tris(len(rows), len(th))
        cc = np.repeat(np.array([.75, .85, 1.1, 1.08, .98, .72])[:, None], len(th), 1).reshape(-1, 1) * np.asarray(col)
        for tt, k in ((t, 1.0), (t[:, [0, 2, 1]], .7)):
            self.add("cloth", v, tt, v[:, :2] / .45, cc * k, self.torso_w(v))

    def tube_sleeve(self, side, t0, t1, ease, flare, step=.014):
        """Rings round the arm from t0 to t1 (0 shoulder, 1 elbow, 2 wrist)."""
        b, hd = self.b, self.hd
        J = [hd[B.LUA], hd[B.LLA], hd[B.LH]] if side == "L" else [hd[B.RUA], hd[B.RLA], hd[B.RH]]
        mask = np.isin(b.pd, [B.LUA, B.LLA, B.LH] if side == "L" else [B.RUA, B.RLA, B.RH])
        P, prev = [], None
        s0 = unit(J[1] - J[0]); c0 = J[0] + (J[1] - J[0]) * .30
        z0 = unit(V(0, 0, 1) - s0 * s0[2]); x0 = np.cross(s0, z0)
        q0 = b.pv[mask] - c0; q0 = q0[np.abs(q0 @ s0) < .015]
        thick = float(np.percentile(np.hypot(q0 @ x0, q0 @ z0), 90))        # upper arm radius
        n = int((t1 - t0) * .26 / step) + 2
        for t in np.linspace(t0, t1, n):
            a, e = (J[0], J[1]) if t < 1 else (J[1], J[2])
            f = t if t < 1 else t - 1
            c = a + (e - a) * f
            d = unit(J[1] - J[0]) if t < .85 else unit((J[2] - J[1]) if t > 1.15 else (J[2] - J[0]))
            z = unit(V(0, 0, 1) - d * d[2]); x = np.cross(d, z) * -1
            x = x if x[0] > 0 else -x
            q = b.pv[mask] - c
            near = np.abs(q @ d) < .010
            r = None
            if near.sum() > 8:
                r = B.hull_r(np.stack([q[near] @ x, q[near] @ z], 1), TH[:-1]) + ease
            if r is None or t < .1:
                r = np.full(SEG, thick + .001 + ease) if prev is None else prev
            if prev is not None:
                r = np.maximum(r, prev - .30 * step) + flare * step
            prev = r
            rr = np.append(r, r[0])
            P.append(c + (rr * np.sin(TH))[:, None] * x + (rr * np.cos(TH))[:, None] * z)
        return np.array(P)

    def sleeve(self, side, col, t1, ease, mat, fold, cuffs=False):
        P = self.tube_sleeve(side, -.06, t1, ease * .55, .035 if t1 < 1 else 0)
        # close over the shoulder: the first rings shrink into the yoke
        for i, k in enumerate((.42, .66, .84, .95)):
            c = P[i].mean(0); P[i] = c + (P[i] - c) * k
        el = self.hd[B.LLA][1]; y1 = P[-1][..., 1].mean()

        def amp(P, nz, nz2):
            y = P[..., 1]; th = np.broadcast_to(TH, y.shape)
            a = .0055 * np.clip((1.36 - y) / .16, 0, 1) * np.sin(th * 5 + 2 * nz(P, 8.0))
            a += .0055 * np.exp(-((y - 1.31) / .05) ** 2) * np.sin(y * 105 + 2 * nz2(P, 8.0) + th)
            if t1 > 1:
                a += .007 * np.exp(-((y - el) / .06) ** 2) * np.sin(y * 120 + 2 * nz(P, 9.0) + th)
                a += .005 * np.exp(-((y - y1 - .05) / .05) ** 2) * np.sin(y * 150 + nz2(P, 9.0))
            return a * fold
        P, sh = self.fold(P, amp, self.seed + (3 if side == "L" else 5))
        self.over = getattr(self, "over", []) + [P[: len(P) // 2].reshape(-1, 3)]
        sh[-2:] *= .80
        self.emit_loft(mat, P, col, sh, lambda v: self.sleeve_w(side, v))

    def sleeve_w(self, side, v):
        w = self.sk[side](v)
        ua, sh = (B.LUA, B.LSH) if side == "L" else (B.RUA, B.RSH)
        k = np.clip((v[:, 1] - self.hd[ua][1] + .01) / .05, 0, 1) * .45
        t = np.zeros_like(w); t[:, sh] = 1
        return w * (1 - k[:, None]) + t * k[:, None]

    def trousers(self, col, hem=.09, ease=.016, knee=.082, foot=.088, mat="cloth", cuff=0.0, waist=None, fold=1.0, crease=False, stack=1.0):
        hd, b = self.hd, self.b
        waist = waist or hd[B.HIPS][1] + .10
        crotch = b.v[(np.abs(b.v[:, 0]) < .012) & np.isin(b.dom, [B.HIPS, B.LUL, B.RUL])][:, 1].min()
        cover = getattr(self, "cover", None)            # hem of an untucked top: no cloth far above it
        if cover:
            waist = min(waist, cover + .07)
        ys, cs, R = self.torso_field(min(crotch - .015, waist - .05), waist, .0125, ease * .8, .3)
        P = self.loft_rings(ys, cs, R)
        P, sh = self.fold(P, lambda P, a, c: .004 * np.sin(P[..., 1] * 70 + 2 * a(P, 8.0)) * np.clip((waist - P[..., 1]) / .1, 0, 1) * fold, self.seed + 9)
        self.emit_loft(mat, P, col, sh, self.torso_w, inside=False)
        for side in "lr":
            up, lo, ft = (B.LUL, B.LLL, B.LF) if side == "l" else (B.RUL, B.RLL, B.RF)
            ys = np.arange(min(crotch + .075, waist), hem - 1e-6, -.0125)
            P, prev = [], None
            sx = np.sign(hd[up][0])
            for y in ys:
                m = np.isin(b.pd, [up, lo, B.HIPS]) & (b.pv[:, 0] * sx > -.004) & (np.abs(b.pv[:, 1] - max(y, .13)) < .012)
                q = b.pv[m]
                c = V((q[:, 0].min() + q[:, 0].max()) / 2, (q[:, 2].min() + q[:, 2].max()) / 2)
                r = B.hull_r(q[:, [0, 2]] - c, TH[:-1]) + ease
                f = np.clip((crotch - y) / (crotch - hd[lo][1]), 0, 1); g = np.clip((hd[lo][1] - y) / (hd[lo][1] - hem), 0, 1)
                want = (knee * f + .086 * (1 - f)) * (1 - g) + foot * g
                r = np.maximum(r, want * f)
                P.append(np.stack([c[0] + np.append(r, r[0]) * np.sin(TH), np.full(SEG + 1, y), c[1] + np.append(r, r[0]) * np.cos(TH)], 1))
            P = np.array(P)
            P = gaussian_filter(P, (2.2, 0, 0), mode="nearest")
            P[..., 1] = ys[:, None]
            kn = hd[lo][1]

            def amp(P, nz, nz2):
                y = P[..., 1]; th = np.broadcast_to(TH, y.shape)
                back = .5 + .5 * np.cos(th)
                a = .0045 * np.exp(-((y - kn) / .075) ** 2) * (.35 + back) * np.sin(y * 85 + 2.2 * nz(P, 7.0) + th * sx)
                a += .0042 * stack * np.exp(-((y - hem - .06) / .07) ** 2) * np.sin(y * 105 + 2.2 * nz2(P, 9.0) + 1.5 * np.sin(th))
                a += .006 * np.exp(-((y - crotch + .03) / .07) ** 2) * np.sin(y * 70 + np.abs(P[..., 0]) * 60 + nz(P, 8.0))
                a += .0030 * np.sin(th * 4 + 1.4 * nz2(P, 4.0) + y * 3) * np.clip((kn + .1 - y) / .2, .3, 1)
                if crease:
                    a += .006 * (np.exp(-((np.abs(np.angle(np.exp(1j * th)) ) ) / .12) ** 2) + np.exp(-((np.abs(np.angle(np.exp(1j * (th - math.pi)))) / .12) ** 2)))
                return a * fold * .6
            P, sh = self.fold(P, amp, self.seed + (11 if side == "l" else 13))
            sh[-2:] *= .85
            wf = lambda v, s=side, u=up: self.leg_w(s, u, v, crotch)
            self.emit_loft(mat, P, col, sh, wf)
            if cuff:
                q = P[-int(cuff / .0125) - 1:].copy()
                ctr = q.mean(1, keepdims=True)
                q = ctr + (q - ctr) * 1.10; q[..., 1] = P[-int(cuff / .0125) - 1:][..., 1] - .004
                s2 = np.ones(q.shape[:2]); s2[0] = .7; s2[-1] = .8
                self.emit_loft(mat, q, np.clip(np.asarray(col) * 1.18 + .02, 0, 1), s2, wf)

    def leg_w(self, side, up, v, crotch):
        w = self.sk[side](v)
        k = np.clip((v[:, 1] - crotch + .02) / .09, 0, 1) * .5
        t = np.zeros_like(w); t[:, B.HIPS] = 1
        return w * (1 - k[:, None]) + t * k[:, None]

    # ------------------------------------------------------------ feet
    def shoes(self, col, sole=(.9, .88, .84), kind="sneaker"):
        b = self.b
        for ft in (B.LF, B.RF):
            m = (b.pd == ft) | ((b.pd == (B.LLL if ft == B.LF else B.RLL)) & (b.pv[:, 1] < .10))
            q = b.pv[m]
            z0, z1 = q[:, 2].min(), q[:, 2].max()
            zs = np.linspace(z1 + .006, z0 - .012, 22)
            cx = np.array([q[np.abs(q[:, 2] - np.clip(z, z0 + .008, z1 - .008)) < .016][:, 0].mean() for z in zs])
            cx = gaussian_filter(cx, 2, mode="nearest")
            rows, rows2 = [], []
            th = np.linspace(0, 2 * math.pi, 33)
            for z, x in zip(zs, cx):
                zz = np.clip(z, z0 + .012, z1 - .012)
                s = q[np.abs(q[:, 2] - zz) < .016]
                hw = (s[:, 0].max() - s[:, 0].min()) / 2 + .007
                ht = np.clip(s[:, 1].max(), .035, .098) + .008
                end = min((z1 + .008 - z), (z - z0 + .014)) / .03
                k = math.sqrt(1 - (1 - np.clip(end, .02, 1)) ** 2)
                hw *= k; ht = .03 + (ht - .03) * (k ** .6)
                sg = lambda a, p: np.sign(a) * np.abs(a) ** p
                rows.append(np.stack([x + hw * sg(np.sin(th), .8), .020 + (ht - .020) * (.5 - .5 * sg(np.cos(th), .75)), np.full(33, z)], 1))
                rows2.append(np.stack([x + (hw + .006) * sg(np.sin(th), .35), .0 + .030 * (.5 - .5 * sg(np.cos(th), .3)), np.full(33, z)], 1))
            W = lambda v, f=ft: self.foot_w(f, v)
            c = np.asarray(col)
            for r, cc, mt in ((rows, c, "leather"), (rows2, np.asarray(sole), "leather")):
                g = np.array(r)
                v = g.reshape(-1, 3)
                t = grid_tris(len(r), 33)
                n = smooth_normals(v, t)
                ctr = np.repeat(g.mean(1), 33, 0)
                if ((v - ctr) * n).sum() < 0:
                    t = t[:, [0, 2, 1]]; n = -n
                sh = np.clip(.72 + .35 * n[:, 1:2] + .1, .6, 1.05)
                self.add(mt, v, t, v[:, [0, 2]] / .3, cc * sh, W(v), n)
                for e, z_ in ((g[0], 1), (g[-1], -1)):               # close toe and heel
                    cv = np.vstack([e, e.mean(0)]); ct = np.array([[i, i + 1, 33] for i in range(32)])
                    for tt in (ct, ct[:, [0, 2, 1]]):
                        self.add(mt, cv, tt, cv[:, :2], cc * .8, W(cv), np.tile(V(0, 0, z_), (34, 1)))
            if kind == "sneaker":
                for i in range(5):
                    z = z0 + .095 + i * .018
                    j = int(np.argmin(np.abs(zs - z)))
                    y = rows[j][:, 1].max() + .002
                    self.prim("leather", W, lambda m: m.tube([V(cx[j] - .022, y - .004, z), V(cx[j], y + .002, z - .004), V(cx[j] + .022, y - .004, z)], .0032, c * 1.04, 5))

    def foot_w(self, ft, v):
        w = np.zeros((len(v), 20)); k = np.clip((v[:, 1] - .06) / .06, 0, .7)
        w[:, ft] = 1 - k; w[:, ft - 1] = k
        return w

    def sandals(self, col=(.30, .16, .09)):
        b = self.b
        for ft in (B.LF, B.RF):
            q = b.pv[(b.pd == ft) & (b.pv[:, 1] < .05)][:, [0, 2]]
            c = q.mean(0); th = np.linspace(0, 2 * math.pi, 37)[:-1]
            r = B.hull_r(q - c, th) + .006
            o = np.stack([c[0] + r * np.sin(th), np.zeros(36), c[1] + r * np.cos(th)], 1)
            self.prim("leather", ft, lambda m: (m.loft([np.vstack([o, o[:1]]) + V(0, -.012, 0), np.vstack([o, o[:1]]) + V(0, .004, 0)], col), m.fan(o + V(0, .004, 0), np.asarray(col) * 1.2), m.fan((o + V(0, -.012, 0))[::-1], col)))
            z0 = q[:, 1].min()
            for z, lift in ((z0 + .062, 0), (z0 + .125, .0)):
                self.strap(ft, z, .010, col)
            y = .075
            m = (np.abs(b.pv[:, 1] - y) < .01) & np.isin(b.pd, [ft, ft - 1])
            p = b.pv[m][:, [0, 2]]; cc = p.mean(0); rr = B.hull_r(p - cc, TH) + .004
            self.prim("leather", ft, lambda m: m.tube(np.stack([cc[0] + rr * np.sin(TH), np.full_like(TH, y), cc[1] + rr * np.cos(TH)], 1), .0055, col, 5, caps=False))

    def strap(self, ft, z, w, col):
        b = self.b
        s = b.pv[(b.pd == ft) & (np.abs(b.pv[:, 2] - z) < .010)]
        c = V(s[:, 0].mean(), .0)
        th = np.linspace(-math.pi / 2, math.pi / 2, 15)
        r = B.hull_r(np.stack([s[:, 0] - c[0], s[:, 1]], 1), th) + .004
        pts = np.stack([c[0] + r * np.sin(th), np.maximum(r * np.cos(th), .002), np.full(15, z)], 1)
        self.prim("leather", ft, lambda m: m.tube(pts, w, col, 6, caps=False, squash=.35))

    # ------------------------------------------------------------ skin
    def skin(self, col, show):
        """Body skin that shows; `show(p, dom)` gives a signed field (> 0
        visible) so cuffs and necklines cut cleanly."""
        b = self.b
        n = b.n
        c = np.tile(np.asarray(col, float), (len(b.v), 1))
        head = np.isin(b.dom, [B.HEAD, B.NECK])
        # painted light: planes facing up and forward are warmer, undersides red-brown
        up = n[:, 1:2]; fr = -n[:, 2:3]
        k = np.clip(.5 + .34 * up + .16 * fr, 0, 1)
        c = c * (np.array([.66, .62, .62]) * (1 - k) + np.array([1.20, 1.24, 1.20]) * k)
        if self.lod == "_hd":
            c = self.paint_face(c, col)
        hand = np.isin(b.dom, [B.LH, B.RH])
        c[hand] *= [1.03, .98, .95]
        f = show(b.v, b.dom)
        v, (nn, uv, cc, w), t = B.clip(b.v, [n, b.uv, c, b.W], b.t, f)
        nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
        self.add("skin", v, t, uv, cc, w, nn)

    def masks(self):
        from PIL import Image
        im = np.asarray(Image.open(os.path.join(B.ROOT, "tools/art/people/skin_masks.png")).convert("RGBA"), float) / 255
        h, w = im.shape[:2]
        u = self.b.uv
        x = np.clip((u[:, 0] * w).astype(int), 0, w - 1); y = np.clip(((1 - u[:, 1]) * h).astype(int), 0, h - 1)
        im = np.stack([gaussian_filter(im[..., k], 1.0) for k in range(4)], -1)
        return im[y, x]

    def paint_face(self, c, col):
        b = self.b; s = self.s
        m = self.masks()
        head = b.dom == B.HEAD
        self.lipm = m[:, 0] * head
        lips = np.where(self.lipm > .45)[0]
        self.lip = b.v[lips] if len(lips) else None
        lipc = np.asarray(s.get("lip", c8(150, 78, 62)))
        k = np.clip((self.lipm - s.get("lip_edge", 0)) * 1.4, 0, 1)[:, None] * .75
        c = c * (1 - k) + lipc * k
        cav = np.clip(m[:, 3:4] * 2, .92, 1.05)
        c = np.where(head[:, None], c * cav, c)
        self.browm = m[:, 1] * head
        bw = np.clip(m[:, 1:2] * 1.5, 0, 1) * head[:, None] * .45 * min(1, s.get("brow", 1.0))
        c = c * (1 - bw) + np.asarray(s.get("hair", (.045, .035, .033))) * bw
        # stubble shadow, blush, darker sockets and eyeliner
        st = m[:, 2] * head
        near = cKDTree(b.v).query(b.v, 24, distance_upper_bound=.016)[1]
        for _ in range(3):                                   # it thins out towards the cheeks
            st = np.append(st, 0)[near].mean(1)
        st = st[:, None] * s.get("stubble", .0)
        c = c * (1 - st * .45) + np.array([.22, .16, .14]) * st * .45
        eye = [e.mean(0) for e in b.eyes]
        self.eye = eye
        er = [np.linalg.norm(e - e.mean(0), axis=1).max() for e in b.eyes]
        for e, r in zip(eye, er):
            d = np.linalg.norm(b.v - e, axis=1)
            sock = np.clip(1 - (d - r) / .020, 0, 1)[:, None] * head[:, None]
            c = c * (1 - .05 * sock)
            lid = np.clip(1 - np.abs(d - r) / .0014, 0, 1)[:, None] * (b.v[:, 1:2] > e[1] + .001) * head[:, None]
            c = c * (1 - .7 * lid)
            ck = np.exp(-(np.linalg.norm(b.v - (e + V(np.sign(e[0]) * .010, -.036, -.012)), axis=1) / .020) ** 2)[:, None]
            c = c * (1 + ck * np.array([.06, -.01, -.03]))
        return c

    def face_parts(self):
        b, s = self.b, self.s
        # eyeballs, looking where the head looks
        for e, pts in zip(self.eye, b.eyes):
            r = np.linalg.norm(pts - e, axis=1).max()
            a = [0, .20, .201, .46, .461, .52, .521, 1.0, 1.5]
            iris = np.asarray(s.get("iris", (.13, .07, .05)))
            cols = [(.02, .015, .015)] * 2 + [iris, iris * 1.2] + [(.05, .03, .03)] * 2 + [s.get("sclera", (.80, .74, .68))] + [np.multiply(s.get("sclera", (.80, .74, .68)), .85)] * 2
            tilt = B._rot(V(1, 0, 0), s.get("look_y", 0.0)) @ B._rot(V(0, 1, 0), s.get("look_x", 0.0))
            rings = [e + (np.stack([np.sin(TH[::4]) * math.sin(q) * r, np.cos(TH[::4]) * math.sin(q) * r, np.full(17, -math.cos(q) * r)], 1)) @ tilt.T for q in a]
            g = np.array(rings); v = g.reshape(-1, 3); t = grid_tris(len(a), 17); n = (v - e) / r
            if (smooth_normals(v, t) * n).sum() < 0:
                t = t[:, [0, 2, 1]]
            self.add("eye", v, t, None, np.repeat(np.array(cols), 17, 0), B.HEAD, n)
        for i, (p, t) in enumerate(b.teeth or []):
            if i == 1:                                   # lower teeth stay behind the lip
                continue
            if s.get("laugh") and i == 0:
                p = p * V(.90, 1, 1) + V(0, *s.get("teeth", (-.0030, .0010)))
            col = (.92, .87, .79) if i < 2 else (.27, .08, .07)
            n = smooth_normals(p, t)
            self.add("skin", p, t, None, np.tile(col, (len(p), 1)), B.HEAD, n)
        # brows: short tapered strokes along the brow line
        hair = np.asarray(s.get("hair", (.045, .035, .033)))
        br = s.get("brow", 1.0) * 1.45
        for e in self.eye:
            sx = np.sign(e[0])
            bm = (self.browm > .30) & (b.v[:, 0] * sx > .004)
            q = b.v[bm]
            xs = np.linspace(*np.percentile(np.abs(q[:, 0]), [4, 96]), 6)
            pts = [self.face_pt(sx * x, float(np.average(q[:, 1], weights=np.exp(-((np.abs(q[:, 0]) - x) / .004) ** 2) + 1e-9)) + s.get("brow_in", .0022) * (1 - i / 2.5), .0008) for i, x in enumerate(xs)]
            self.prim("brow", B.HEAD, lambda m: m.tube(pts, np.array([.0022, .0036, .0038, .0034, .0024, .0006]) * br, hair, 7, squash=.5))
            if s.get("body", "male").startswith("female"):
                arc = ((-.014, -.0055), (-.005, -.0035), (.006, -.0035), (.0165, -.0065)) if s.get("laugh") else ((-.013, .0035), (-.004, .0078), (.006, .0070), (.0150, .0045))
                if s.get("laugh"):                   # shut eyes: one dark line resting on the lid
                    r = max(np.linalg.norm(p - q.mean(0), axis=1).max() for q in b.eyes for p in [q]) + .0030
                    lash = [e + V(sx * dx, dy, -math.sqrt(max(r * r - dx * dx - dy * dy, 1e-6))) for dx, dy in arc]
                else:
                    lash = [self.face_pt(e[0] + sx * dx, e[1] + dy, .0010) for dx, dy in arc]
                self.prim("brow", B.HEAD, lambda m: m.tube(lash, np.array([.0006, .0014, .0016, .0008]) * (2.1 if s.get("laugh") else 1.2), hair * .5, 5))
        if s.get("moustache") and self.lip is not None:
            top = self.lip[:, 1].max(); k = s["moustache"]
            for sx in (-1, 1):
                pts = [self.face_pt(sx * x, top + y, .0006) for x, y in ((0, .0068), (.010, .0072), (.020, .0040), (.029, -.0035), (.034, -.0100))]
                self.prim("brow", B.HEAD, lambda m: m.tube(pts, np.array([.0048, .0062, .0058, .0040, .0010]) * k, hair, 8, squash=.6))
        if s.get("earrings"):
            for sx in (-1, 1):
                m = (b.dom == B.HEAD) & (b.v[:, 0] * sx > np.abs(b.v[b.dom == B.HEAD][:, 0]).max() - .012)
                p = b.v[m]; lobe = p[p[:, 1].argmin()]
                self.prim("metal", B.HEAD, lambda m: m.lathe(lobe + V(sx * .003, -.034, 0), [(.012, 0), (.011, .008), (.007, .015), (.002, .019), (.002, .032)], (.86, .74, .52), 12))

    def face_pt(self, x, y, off):
        """Front-most skin point at (x, y) on the head."""
        b = self.b
        m = (b.dom == B.HEAD) & (b.n[:, 2] < .15) & (b.v[:, 2] < self.hd[B.HEAD][2] - .02)
        v = b.v[m]
        d2 = (v[:, 0] - x) ** 2 + (v[:, 1] - y) ** 2
        i = np.argsort(d2)[:10]
        w = 1 / (d2[i] + 1e-6)
        z = (v[i, 2] * w).sum() / w.sum()
        return V(x, y, z - off)

    # ------------------------------------------------------------ hair
    def hair_cap(self, style):
        """Hair grown off the scalp: a clean hairline, volume on top, and
        combed locks that break the silhouette."""
        b, s = self.b, self.s
        col = np.asarray(s.get("hair", (.045, .035, .033)))
        head = np.isin(b.dom, [B.HEAD, B.NECK])
        ctr = V(0, self.hd[B.HEAD][1] + .055, self.hd[B.HEAD][2] + .0)
        hv = b.v[b.dom == B.HEAD]
        top = hv[:, 1].max(); ey = self.eye_y; zf, zb = hv[:, 2].min(), hv[:, 2].max()
        zc = (zf + zb) / 2
        female = style in ("braid", "bun", "pony", "loose", "bob")
        v = b.v
        fz = (zc - v[:, 2]) / ((zb - zf) / 2)                     # 1 forehead .. -1 back
        ax = np.abs(v[:, 0]) / .078
        # height of the hairline: forehead, temple, over the ear, nape
        fore = ey + (.070 if female else s.get("forehead", .060))
        side = ey + (.012 if female else .020) - .030 * np.clip(-fz + .15, 0, 1)
        nape = self.hd[B.HEAD][1] - (.02 if female else -.012)
        line = np.where(fz > .30, fore - (.060 * np.clip(ax - .12, 0, 1) ** 1.3 if female else .011 * np.clip(ax - .45, 0, 1) ** 1.2), 0)
        temple = np.clip((.30 - fz) / .22, 0, 1)
        line = np.where(fz > .30, line, (fore - (.034 if female else .012)) * (1 - temple) + side * temple)
        back = np.clip((-.12 - fz) / .35, 0, 1)
        line = line * (1 - back) + nape * back
        # sideburn in front of the ear
        if not female:
            burn = np.exp(-((fz - .16) / .10) ** 2) * (ax > .72)
            line = line - .034 * burn
        if style == "fringe":                                     # bald on top, hair round the back and sides
            line = np.where(fz > .30, 9.0, line)
        ear = (np.abs(v[:, 0]) > .0735) & (np.abs(fz + .02) < .32) & (v[:, 1] < ey + .018)
        f = np.where(head, v[:, 1] - line, -1.0)
        f = np.where(ear, -.01, f)
        if style == "fringe":
            f = np.minimum(f, ey + .050 + .012 * np.clip(-fz, 0, 1) - v[:, 1])
        nrm = b.n
        if self.lod == "_hd":
            near = f[b.t].max(1) > -.012
            use, inv = np.unique(b.t[near], return_inverse=True)
            v, (nrm, f), ht = B.subdivide(v[use], [b.n[use], f[use]], inv.reshape(-1, 3), 1, 3)
            nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
            fz = (zc - v[:, 2]) / ((zb - zf) / 2)
        else:
            ht = b.t
        vol = s.get("volume", .020 if not female else .008)
        h = np.clip((v[:, 1] - ey) / (top - ey), 0, 1)
        grow = .0035 + np.clip(f / .02, 0, 1) * (.004 + vol * h ** 1.4)
        if style == "quiff":
            grow += .016 * np.clip(fz, 0, 1) ** 1.2 * np.clip((h - .55) / .3, 0, 1)
        nz = vnoise(self.seed + 40)
        grow *= 1 + .16 * nz(v, 55.0)
        d = nrm * .75 + V(0, .25, 0) * h[:, None] + (V(0, .1, -.55) * np.clip(fz, 0, 1)[:, None] * h[:, None] if style == "quiff" else 0)
        p = v + d * grow[:, None]
        streak = .75 + .45 * np.sin(v[:, 0] * 260 + 3 * nz(v, 30.0)) ** 2
        cc = col * streak[:, None]
        pp, (nn, cc2), t = B.clip(p, [nrm, cc], ht, f)
        nn = smooth_normals(pp, t)
        self.add("hair", pp, t, pp[:, :2] / .2, cc2, B.HEAD, nn)
        if style in ("bald", "crowd", "fringe"):
            return
        rng = np.random.default_rng(self.seed + 70)
        tree = cKDTree(p[f > 0]); pf, nf = p[f > 0], nrm[f > 0]
        hh, zz = h[f > 0], fz[f > 0]
        if female:
            self.long_hair(style, col, pf, ey, top, zc, rng)
            return
        cand = np.where((hh > .45) | (zz > .3) & (hh > .3))[0]
        for i in rng.choice(cand, s.get("locks", 0)):
            q = pf[i].copy(); pts = [q - nf[i] * .004]
            sd = 1 if q[0] > -.01 else -1
            flow = unit(V(.55 * sd, .05, .75)) if zz[i] < .55 or style != "quiff" else unit(V(.35 * sd + .25, .75, -.10))
            L = .024 + .018 * rng.random()
            for j in range(4):
                q = q + flow * L / 4
                k = tree.query(q)[1]
                tn = nf[k]
                want = pf[k] + tn * (.0035 + .004 * rng.random())
                q = q * .35 + want * .65 if zz[i] < .55 or style != "quiff" else q * .8 + want * .2
                pts.append(q.copy())
                flow = unit(flow + V(0, -.10, .30) * (zz[i] > .4) + rng.normal(0, .05, 3))
            r = (.0055 + .0035 * rng.random()) * np.array([.7, 1, .95, .6, .12])
            c = col * (.7 + 1.0 * rng.random())
            self.prim("hair", B.HEAD, lambda m: m.tube(pts, r, c, 5, squash=.5))

    def long_hair(self, style, col, pf, ey, top, zc, rng):
        """Centre parting swept back over the ears into a braid."""
        hd = self.hd
        side = self.s.get("braid_side", 1)
        nape = V(.0, hd[B.HEAD][1] + .015, zc + .075)
        skull = cKDTree(pf)
        for sx in (-1, 1):
            for i in range(26):
                t = i / 25
                a = V(sx * .004, ey + .062 + .045 * min(1, t * 1.6), 0)
                a[2] = zc - .085 + .15 * t
                k = skull.query(a)[1]; a = pf[k] + V(0, .004, 0)
                mid = V(sx * (.080 + .004 * rng.random()), ey + .035 - .030 * (1 - t) - .01, zc - .040 + .085 * t)
                m2 = V(sx * .066, ey - .018 + .02 * t, zc + .035 + .02 * t)
                pts = []
                for u in np.linspace(0, 1, 9):
                    p = (1 - u) ** 3 * a + 3 * (1 - u) ** 2 * u * mid + 3 * (1 - u) * u * u * m2 + u ** 3 * nape
                    q = pf[skull.query(p)[1]]
                    if np.linalg.norm(p - V(0, ey + .02, zc)) < np.linalg.norm(q - V(0, ey + .02, zc)) + .004:
                        p = q + unit(q - V(0, ey + .02, zc)) * .005
                    pts.append(p)
                self.prim("hair", B.HEAD, lambda m: m.tube(pts, np.array([.004, .008, .0095, .010, .010, .0095, .009, .008, .007]), col * (.7 + .8 * rng.random()), 6, squash=.55))
        if style == "bun":
            self.prim("hair", B.HEAD, lambda m: m.blob(nape + V(0, .02, .03), (.085, .075, .07), col, 10))
            return
        # braid: three strands that wind round each other
        ch = hd[B.CHEST][1]
        sh = V(side * .085, hd[B.NECK][1] - .005, .055)
        P = [nape, V(side * .035, hd[B.NECK][1] + .05, zc + .085), sh, V(side * .118, ch + .07, -.080), V(side * .118, ch - .06, -.110), V(side * .116, ch - .22, -.100), V(side * .114, ch - .30, -.100), V(side * .112, ch - .36, -.100)]
        if self.s.get("braid_back"):
            P = [nape, V(0, hd[B.NECK][1] + .02, zc + .09), V(.0, ch + .09, .135), V(0, ch - .05, .14), V(0, ch - .2, .125), V(0, ch - .34, .13)]
        P = np.array(P)
        u = np.linspace(0, len(P) - 1, 90)
        c = np.stack([np.interp(u, range(len(P)), P[:, k]) for k in range(3)], 1)
        c = np.stack([gaussian_filter(c[:, k], 4, mode="nearest") for k in range(3)], 1)
        if getattr(self, "P", None) is not None and not self.s.get("braid_back"):
            g = self.P.reshape(-1, 3); g = g[g[:, 2] < 0]
            tr = cKDTree(g[:, :2])
            for i in range(22, len(c)):
                q = g[tr.query(c[i, :2])[1]]
                c[i, 2] = min(c[i, 2], q[2] - .016)
            c[14:, 2] = gaussian_filter(c[14:, 2], 3, mode="nearest")
        s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
        r = np.interp(s, [0, .1, s[-1] - .06, s[-1] - .045, s[-1]], [.019, .021, .016, .010, .015])
        d = np.gradient(c, axis=0)
        for k in range(3):
            ph = s * 78 + k * 2.094
            pts = []
            for i in range(len(c)):
                bs = basis(d[i], (0, 0, 1) if abs(unit(d[i])[1]) > .7 else (0, 1, 0))
                pts.append(c[i] + bs[:, 0] * r[i] * .62 * math.sin(ph[i]) + bs[:, 1] * r[i] * .42 * math.sin(2 * ph[i]))
            self.prim("hair", self.torso_w_hair, lambda m: m.tube(pts, r * .66, col * (.9 + .5 * k / 2), 7))

    def torso_w_hair(self, v):
        w = np.zeros((len(v), 20)); hd = self.hd
        a = np.clip((v[:, 1] - hd[B.NECK][1]) / .08, 0, 1)
        lo = np.clip((hd[B.CHEST][1] - .05 - v[:, 1]) / .15, 0, 1) * (1 - a)
        w[:, B.HEAD] = a; w[:, B.SPINE] = lo; w[:, B.CHEST] = 1 - a - lo
        return w

    @property
    def eye_y(self):
        return float(np.mean([e[:, 1].mean() for e in self.b.eyes]))

    # ------------------------------------------------------------ bags
    def backpack(self, col=(.115, .100, .105)):
        c = np.asarray(col); ch = self.hd[B.CHEST]
        back = max(self.b.v[(self.b.dom == B.CHEST)][:, 2]) + .012
        o = V(0, ch[1] - .075, back)
        W = B.CHEST
        seam = c * 1.9

        def bag(m):
            m.blob(o + V(0, 0, .050), (.27, .47, .090), c, 14, 5.0)
            m.blob(o + V(0, -.085, .125), (.235, .25, .075), c * 1.12, 12, 5.5)            # front pocket
            m.blob(o + V(0, .150, .062), (.265, .165, .110), c * 1.25, 12, 4.5)            # flap
            m.tube([o + V(-.135, .072, .10), o + V(-.13, .068, .142), o + V(0, .062, .152), o + V(.13, .068, .142), o + V(.135, .072, .10)], .0045, seam, 5)
            m.tube([o + V(-.11, .034, .165), o + V(.11, .034, .165)], .004, seam, 5)
            for q in ((-.032, -.055, .032, -.055), (-.032, -.115, .032, -.115), (-.032, -.055, -.032, -.115), (.032, -.055, .032, -.115)):
                m.tube([o + V(q[0], q[1], .171), o + V(q[2], q[3], .171)], .004, c * 3.4, 5)     # buckle
            for sx in (-1, 1):
                m.tube([o + V(sx * .075, .07, .150), o + V(sx * .072, -.02, .172), o + V(sx * .070, -.10, .168)], .008, c * 1.6, 5, squash=.4)
            m.tube([o + V(-.03, .225, .05), o + V(0, .262, .05), o + V(.03, .225, .05)], .009, c * 1.3, 6)
        self.prim("leather", W, bag)
        for sx in (-1, 1):
            pts = [V(sx * .085, ch[1] + .15, back), V(sx * .098, self.hd[B.NECK][1] - .012, .03), V(sx * .104, self.hd[B.NECK][1] - .035, -.045), V(sx * .115, ch[1] + .05, -.115),
                   V(sx * .150, ch[1] - .02, -.075), V(sx * .165, ch[1] - .10, .0), V(sx * .150, ch[1] - .20, .06), V(sx * .125, ch[1] - .27, back + .03)]
            pts = self.hug(pts, .010)
            pts[-2:] = [o + V(sx * .125, -.17, .012), o + V(sx * .125, -.195, .045)]        # sewn to the bag
            self.ribbon(pts, .019, c * 1.15)

    def ribbon(self, pts, w, c, mat="strap", thick=.004):
        """Flat strap lying on the garment: its broad side faces outward."""
        P = np.asarray(pts); d = np.gradient(P, axis=0)
        ctr = np.stack([np.zeros(len(P)), np.minimum(P[:, 1], self.hd[B.LUA][1] - .04), np.zeros(len(P))], 1)
        rings = []
        for p, t, o in zip(P, d, P - ctr):
            t = unit(t); n = unit(o - t * (o @ t)); s = np.cross(t, n)
            rings.append([p + s * w * a + n * thick * b for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1))])
        self.prim(mat, self.torso_w, lambda m: (m.loft(rings, c), m.loft([r[::-1] for r in rings], np.asarray(c) * .8)))

    def hug(self, pts, off, n=26, pull=0):
        """Resample a strap path and push it just outside the garment."""
        P = np.array(pts); u = np.linspace(0, len(P) - 1, n)
        c = np.stack([gaussian_filter(np.interp(u, range(len(P)), P[:, k]), 1.5, mode="nearest") for k in range(3)], 1)
        if getattr(self, "P", None) is not None:
            g = np.vstack([self.P.reshape(-1, 3)] + getattr(self, "over", [])); t = cKDTree(g)
            for i in range(n):
                q = g[t.query(c[i])[1]]
                a = V(0, c[i][1], .0)
                rq, rc = np.linalg.norm((q - a)[[0, 2]]), np.linalg.norm((c[i] - a)[[0, 2]])
                if rc < rq + off or i < pull:
                    c[i] = a + (c[i] - a) * ((rq + off) / max(rc, .01)) if c[i][1] < self.hd[B.LUA][1] else V(c[i][0], max(c[i][1], q[1] + off), c[i][2])
            c = gaussian_filter(c, (1.4, 0), mode="nearest")          # no kinks from thread to thread
        return c

    def sling(self, col, side=1, drop=.0, bag=(.34, .26, .10), back=.03):
        """Office bag: strap from one shoulder across to the other hip.
        `back` moves the bag behind the hip."""
        c = np.asarray(col); hd = self.hd
        hip = V(side * (.215 - (.155 if back > .1 else 0)), hd[B.HIPS][1] - .03 - drop, back - (.012 if back > .1 else 0))
        sh = V(-side * .105, hd[B.NECK][1] - .020, .0)
        ch = hd[B.CHEST][1]
        for z in (-1, 1):
            end = hip + V(-.01 * side, bag[1] / 2 - .02, (.11 if z > 0 else -.09))
            pts = [sh, V(-side * .075, ch + .09, .13 * z), V(side * .03, ch - .08, .15 * z), V(side * .13, ch - .22, .14 * z), end]
            pts = self.hug(pts, .016, n=34, pull=24)
            pts[-1] = end
            self.ribbon(pts, .026, c * 1.1)
        q = -1.0 if back > .1 else 0.0                 # carried behind the hip it lies flat on the back
        R = np.array([[math.cos(q), 0, math.sin(q)], [0, 1, 0], [-math.sin(q), 0, math.cos(q)]], float)
        R = R if side < 0 else R.T
        if back > .1:                                  # and hangs a little askew
            R = np.array([[math.cos(.16), -side * math.sin(.16), 0], [side * math.sin(.16), math.cos(.16), 0], [0, 0, 1]]) @ R
        self.prim("leather", B.HIPS, lambda m: (m.blob(hip, (bag[2], bag[1], bag[0]), c, 14, 14, R), m.blob(hip + R @ V(side * .02, .045, 0), (bag[2] * .9, bag[1] * .62, bag[0] * 1.02), c * 1.3, 14, 14, R)))

    def tote(self, col=(.88, .76, .57), side=1, sz=.80):
        c = np.asarray(col); hd = self.hd
        o = V(side * .240, hd[B.HIPS][1] + .035, .0)
        g, uv, cc = [], [], []
        for sgn in (1, -1):
            v, k = [], []
            for y in np.linspace(-.19, .19, 9) * sz:
                for z in np.linspace(-.16, .16, 9) * sz:
                    bul = .050 * (1 - (z / .17) ** 4) * (1 - ((y + .05) / .26) ** 2)
                    v.append(o + V(sgn * side * max(.004, bul), y, z * (1 - .06 * (y / .19)))); k.append(.82 + .25 * (y + .19) / .38 + .05 * math.sin(z * 60 + y * 20))
            v = np.array(v); t = grid_tris(9, 9)
            n = smooth_normals(v, t)
            if n[40][0] * sgn * side < 0:
                t = t[:, [0, 2, 1]]
            self.add("cloth", v, t, v[:, [2, 1]] / .45, c * np.array(k)[:, None], B.HIPS)
        for z in (-1, 1):                             # one loop over the shoulder, inside the arm, into the bag
            top = V(side * .128, hd[B.NECK][1] - .020, 0)
            pts = [top, V(side * .140, hd[B.LUA][1] - .01, .095 * z), V(side * .168, hd[B.CHEST][1] - .06, .110 * z), V(side * .205, hd[B.HIPS][1] + .26, .085 * z)]
            pts = np.vstack([self.hug(pts, .024, n=18, pull=12), o + V(0, .19 * sz + .02, .070 * z), o + V(0, .19 * sz - .05, .070 * z)])
            self.ribbon(pts, .017, c * 1.02)

    def vest(self, col, dry=False):
        """Banian: a shell off the body itself with cut armholes and scoop."""
        b, hd = self.b, self.hd
        v = b.v
        top = hd[B.NECK][1]
        ax = np.abs(v[:, 0])
        f = np.where(self.torso_v & (b.dom != B.NECK), .5, -.5)
        arm = np.where(v[:, 1] > hd[B.LUA][1] - .115, .130 - .030 * np.clip((v[:, 1] - hd[B.LUA][1] + .115) / .13, 0, 1) - ax, .05)
        fr = v[:, 2] < hd[B.CHEST][2] - .02
        scoop = np.where(ax < .075, np.where(fr, top - .135 + .125 * (ax / .075) ** 3.0, top - .07 + .06 * (ax / .075) ** 3) - v[:, 1], .05)
        hem = v[:, 1] - (hd[B.HIPS][1] + .055)
        g = np.minimum(np.minimum(np.where(f > 0, arm, -.02), scoop), hem)
        self.vest_g = g
        if dry:
            return
        nz = vnoise(self.seed)
        p = v + b.n * (.009 + .003 * np.sin(v[:, 1:2] * 70 + 2 * nz(v, 9.0)[:, None]))
        sh = 1 + .10 * np.sin(v[:, 1] * 70 + 2 * nz(v, 9.0)) + .06 * b.n[:, 1]
        pp, (cc, w), t = B.clip(p, [np.asarray(col) * sh[:, None], b.W], b.t, g)
        self.add("cloth", pp, t, pp[:, :2] / .45, cc, w)

    def apron(self, col, hem=.55):
        c = np.asarray(col)
        g = [[None] * 13 for _ in range(18)]
        ys = np.linspace(hem, self.hd[B.HIPS][1] + .10, 18)
        for i, y in enumerate(ys):
            for j, a in enumerate(np.linspace(-1.05, 1.05, 13)):
                r = .185 + .02 * math.sin(a * 7 + y * 4)
                g[i][j] = V(r * math.sin(a), y, -.02 - r * math.cos(a) * .92)
        self.patch(np.array(g)[:, ::1], c, c * .8)

    def towel(self, col, side=1):
        c = np.asarray(col); hd = self.hd
        rows, k = [], []
        path = [V(side * .115, hd[B.CHEST][1] - .10, -.140), V(side * .115, hd[B.CHEST][1] + .05, -.142), V(side * .110, hd[B.NECK][1] - .055, -.075), V(side * .110, hd[B.NECK][1] - .018, .0), V(side * .11, hd[B.NECK][1] - .05, .10), V(side * .11, hd[B.CHEST][1] - .03, .15)]
        path = self.hug(path, .012, 22)
        for i, p in enumerate(path):
            for j in np.linspace(-1, 1, 7):
                rows.append(p + V(j * .042, .004 * math.sin(j * 6 + i), .0)); k.append(1.0 if int((j + 1) * 3) % 2 else .72)
        t = grid_tris(22, 7)
        v = np.array(rows)
        cc = c * np.array(k)[:, None]
        self.add("cloth", v, t, v[:, :2] / .45, cc, self.torso_w(v)); self.add("cloth", v, t[:, [0, 2, 1]], v[:, :2] / .45, cc, self.torso_w(v))

    def cap(self, col=(.90, .86, .78)):
        """Gandhi cap."""
        b = self.b; hv = b.pv[b.pd == B.HEAD]
        ey = self.eye_y
        m = np.abs(hv[:, 1] - ey - .06) < .012
        c = V(0, (hv[m][:, 2].min() + hv[m][:, 2].max()) / 2)
        r = B.hull_r(hv[m][:, [0, 2]] - c, TH) + .012
        rows, sh = [], []
        for y, kx, kz, s in ((.045, 1, 1, .72), (.050, 1.02, 1.02, 1), (.095, .98, 1.02, 1.0), (.130, .62, 1.0, 1.05), (.142, .12, .92, .9)):
            tip = .018 * np.cos(TH - math.pi) * (y > .09)
            rows.append(np.stack([c[0] + r * kx * np.sin(TH), ey + y + tip, c[1] + r * kz * np.cos(TH)], 1)); sh.append(s)
        self.prim("cloth", B.HEAD, lambda m: m.loft(rows, np.array(sh)[:, None] * np.asarray(col), uvm=.45))

    # ---------------------------------------------------------- output
    def save(self, path):
        ms = []
        for m in self.m.values():
            W = np.vstack(m.bw)
            m.bones, m.weights = B.top4(W)
            a = m.arrays()
            m.v, m.n, m.uv, m.c, m.t = ([x] for x in a)
            ms.append(m)
        n = export(path, ms, {"heads": self.hd.tolist(), "body": self.s.get("body", "male")})
        print("%-10s %6d triangles" % (os.path.basename(path).split(".")[0], n))


BLACK, DENIM = c8(40, 35, 40), c8(92, 104, 140)
SKIN = c8(188, 118, 62)


def show_std(person, sleeve, hem, neck_drop=.03, ankle=True, top_open=0.0, feet=True):
    """Skin field for a shirt with short sleeves and trousers."""
    hd = person.hd

    def f(v, dom):
        o = np.full(len(v), -.05)
        hn = np.isin(dom, [B.HEAD, B.NECK, B.CHEST, B.LSH, B.RSH])
        dip = top_open * np.clip(1 - np.abs(v[:, 0]) / .06, 0, 1) * (v[:, 2] < hd[B.CHEST][2])
        o = np.where(hn, v[:, 1] - (hd[B.NECK][1] - neck_drop - dip), o)
        for ua, la, h in ((B.LUA, B.LLA, B.LH), (B.RUA, B.RLA, B.RH)):
            y = hd[ua][1] + (hd[la][1] - hd[ua][1]) * min(sleeve, 1) if sleeve <= 1 else hd[la][1] + (hd[h][1] - hd[la][1]) * (sleeve - 1)
            o = np.where(np.isin(dom, [ua, la, h]), y + .035 - v[:, 1], o)
        if ankle:
            leg = hem + .03 - v[:, 1]
            o = np.where(np.isin(dom, [B.LLL, B.RLL, B.LF, B.RF]), leg if feet else np.minimum(leg, v[:, 1] - .078), o)
        return o
    return f


def build(name, s, mh, out):
    p = Person(s, mh)
    skin = np.asarray(s.get("skin", SKIN))
    kind = s["wear"]
    hem = s.get("trouser_hem", .075)
    sl = s.get("sleeve", .72)
    sandal = s.get("feet") == "sandals"
    if kind == "vest":
        hd = p.hd
        p.vest(s["top"], True)                       # no skin under the vest, so none pokes through
        p.skin(skin, lambda v, d: np.where(p.vest_g > .012, -.05, np.where(np.isin(d, [B.LUL, B.RUL, B.LLL, B.RLL, B.LF, B.RF, B.HIPS]), -.05, np.where(np.isin(d, [B.LUA, B.LLA, B.LH, B.RUA, B.RLA, B.RH]), .05, v[:, 1] - hd[B.HIPS][1] - .06))))
        p.vest(s["top"])
    else:
        p.skin(skin, show_std(p, sl, hem, .10 if s.get("scoop") else .035, sandal or s.get("ankle", False), s.get("open", .05), sandal))
    if kind == "shirt":
        p.shirt(s["top"], s.get("hem", .80), sl, s.get("ease", .022), s.get("top_mat", "cloth"), gap=s.get("gap", 0), pocket=s.get("pocket", False), fold=s.get("fold", 1.0), flare=s.get("flare", .02), taper=s.get("taper", .12))
        if s.get("gap"):
            P, ys = p.P, p.ys
            q = Person.torso_field(p, s.get("hem", .8) - .035, p.hd[B.NECK][1] - .03, .02, .010, .2)
            L = p.loft_rings(*q)
            p.emit_loft("cloth", L, (.88, .82, .72), np.ones(L.shape[:2]), p.torso_w, inside=False, keep=np.tile(.75 - np.abs(TH - math.pi), (len(L), 1)))
    elif kind == "tucked":
        p.shirt(s["top"], p.hd[B.HIPS][1] + .045, sl, s.get("ease", .020), "cloth", flare=0, taper=.45, pocket=s.get("pocket", False), cuffs=sl > 1)
    elif kind == "kurta":
        p.shirt(s["top"], s.get("hem", .66), sl, s.get("ease", .016), "cloth", collar=False, placket=False, taper=s.get("taper", .30), flare=s.get("flare", .085), scoop=s.get("scoop", .055))
    p.trousers(s["bottom"], hem, s.get("t_ease", .014), s.get("knee", .078), s.get("foot", .092), s.get("bottom_mat", "cloth"), s.get("cuff", 0), crease=s.get("crease", False), waist=s.get("waist"), stack=s.get("stack", 1.0), fold=s.get("t_fold", .7))
    if kind in ("tucked", "vest"):
        y = p.hd[B.HIPS][1] + .075
        r = B.hull_r(p.b.pv[p.torso & (np.abs(p.b.pv[:, 1] - y) < .012)][:, [0, 2]] - p.ring_center(y), TH) + (.034 if kind == "tucked" else .014)
        c = p.ring_center(y)
        p.prim("leather", p.torso_w, lambda m: m.loft([np.stack([c[0] + r * np.sin(TH), np.full_like(TH, y + d), c[1] + r * np.cos(TH)], 1) for d in (-.018, .018)], c8(34, 24, 22)))
    if sandal:
        p.sandals(s.get("shoe", (.30, .16, .09)))
    else:
        p.shoes(s.get("shoe", (.12, .10, .10)), s.get("sole", (.10, .09, .09)), s.get("feet", "shoe"))
    if p.lod == "_hd":
        p.face_parts()
    else:
        p.eye = [e.mean(0) for e in p.b.eyes]
    p.hair_cap(s.get("style", "side"))
    for k, a in s.get("extra", {}).items():
        getattr(p, k)(**a)
    p.save(os.path.join(out, name + ".pmesh.gz"))


LAUGH = {"mouth-corner-puller": 1.0, "mouth-open": .62, "mouth-upward-retraction": .35, "eye-left-slit": .5, "eye-right-slit": .5, "eye-left-closure": .85, "eye-right-closure": .85, "eyebrows-left-up": .3, "eyebrows-right-up": .3, "mouth-part-later": .4}
TALK = {"mouth-open": .12, "mouth-corner-puller": .3, "eyebrows-left-up": .3, "eyebrows-right-up": .3}
STERN = {"eye-left-slit": .3, "eye-right-slit": .3, "eye-left-closure": .32, "eye-right-closure": .32}
CAST = {
    "adi": dict(body="male", slim=.88, head=.93, wear="shirt", top=c8(60, 74, 70), bottom=c8(88, 93, 108), bottom_mat="denim", gap=.36, hem=.855, t_ease=.006, sleeve=.86, ease=.026, style="quiff", volume=.024, locks=26, stubble=.4, moustache=.85, sclera=(.62, .52, .46),
                face=TALK, trouser_hem=.135, cuff=.05, knee=.068, foot=.068, feet="sneaker", shoe=c8(222, 204, 184), sole=c8(226, 212, 194), curl_l=.55, curl_r=.12, extra={"backpack": {}}, seed=3, ankle=True, flare=.08, taper=.14, taper_lo=0),
    "friend": dict(laugh=True, teeth=(-.0050, .0030), brow_in=-.0030, body="female", slim=.90, wear="kurta", top=c8(204, 74, 44), bottom=c8(240, 190, 138), hem=.645, sleeve=.62, trouser_hem=.14, knee=.050, foot=.062, t_ease=.004, ease=.010, feet="sandals", style="braid", earrings=True,
                   face=LAUGH, skin=c8(196, 124, 68), lip=c8(160, 62, 50), curl_l=.95, curl_r=.75, extra={"tote": {"side": -1}}, seed=5, braid_side=-1, stack=0, t_fold=.10, crease=True, flare=.12, taper=.30, taper_lo=0, fold=.9),
    "cook": dict(body="male_strong", wear="vest", top=c8(232, 214, 192), bottom=c8(70, 62, 66), style="side", volume=.016, moustache=2.2, face=STERN, skin=c8(168, 104, 58), curl_l=1.15, curl_r=.85, stubble=.5,
                 look_y=-.30, sclera=(.50, .40, .34), extra={"towel": {"col": c8(196, 112, 104), "side": -1}}, seed=7),
    "chai": dict(body="male", slim=.85, wear="shirt", top=c8(228, 176, 124), bottom=c8(88, 74, 66), hem=.80, sleeve=.78, style="side", volume=.020, moustache=1.9, face=STERN, skin=c8(166, 104, 60), curl_l=.75, curl_r=.7, stubble=.5, pocket=True, look_y=-.30, sclera=(.50, .40, .34), seed=9, open=.09),
    "auntie": dict(body="female_heavy", wear="kurta", top=c8(78, 48, 76), bottom=c8(66, 40, 64), hem=.45, sleeve=.8, trouser_hem=.08, foot=.10, feet="sandals", style="braid", braid_back=True, face={"mouth-part-later": .5}, skin=c8(184, 114, 66), curl_l=.6, curl_r=.6, seed=11,
                   extra={"sling": {"col": c8(62, 30, 24), "side": 1, "bag": (.40, .28, .13)}}),
    "clerk_a": dict(body="male", slim=.90, wear="tucked", top=c8(166, 150, 184), bottom=BLACK, sleeve=.80, style="side", seed=13, extra={"sling": {"col": c8(42, 34, 36), "side": -1, "back": .155, "drop": -.11, "bag": (.30, .24, .055)}}, ease=.013, crease=True, curl_l=.4, curl_r=.4, stubble=.4),
    "clerk_b": dict(body="male_thin", wear="tucked", top=c8(228, 206, 172), bottom=BLACK, sleeve=.80, style="side", seed=15, extra={"sling": {"col": c8(38, 30, 32), "side": -1, "back": .155, "drop": -.10, "bag": (.34, .28, .06)}}, ease=.013, crease=True, curl_l=.8, curl_r=.4, moustache=.7, stubble=.4),
    "yellow": dict(body="male_strong", wear="shirt", top=c8(206, 142, 48), bottom=c8(40, 36, 42), hem=.82, sleeve=.80, slim=.9, style="side", seed=17, curl_l=.3, curl_r=.3),
    "dabba": dict(body="male_thin", wear="shirt", top=c8(232, 212, 184), bottom=c8(228, 208, 180), hem=.70, sleeve=.80, ease=.03, style="side", moustache=.9, seed=19, extra={"cap": {}}, feet="sandals", curl_l=.8, curl_r=.8, face=STERN, trouser_hem=.12, skin=c8(166, 98, 62)),
}
for i, (top, bot, bd, w) in enumerate(((c8(222, 204, 178), BLACK, "male", "tucked"), (c8(150, 158, 186), c8(58, 54, 62), "male_thin", "tucked"), (c8(196, 172, 140), c8(84, 70, 64), "male_heavy", "tucked"),
                                       (c8(204, 152, 64), BLACK, "female", "kurta"), (c8(168, 70, 58), c8(200, 178, 150), "female", "kurta"), (c8(110, 128, 150), BLACK, "male_strong", "shirt"))):
    CAST["crowd%d" % i] = dict(body=bd, wear=w, top=top, bottom=bot, level="", sleeve=.8, style="crowd", volume=.02, seed=30 + i, hem=.62 if w == "kurta" else .8, fold=.25, t_fold=.3)


def main():
    root, mh = sys.argv[1], sys.argv[2]
    out = os.path.join(root, "build", "lane", "cast")
    os.makedirs(out, exist_ok=True)
    for k in (sys.argv[3:] or CAST):
        build(k, CAST[k], mh, out)


if __name__ == "__main__":
    main()
