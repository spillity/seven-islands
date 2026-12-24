"""Clothes, hair and faces for everybody in the game who is not in the painted
lane: Dressed puts more garments on tools/art/reel/cast.py's Person.

Nothing here has a final colour. Every piece belongs to a slot of the outfit
(Humanoid.outfit's `cols`: skin, top, bottom, hair, shoes, accent) and its
vertex colour is only the painting on it: folds, seams, blush, strands. The
shader multiplies the two, so one mesh serves every colour of that outfit."""
import math
import os
import sys

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, dijkstra
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "reel"))
import body as B  # noqa: E402
import cast as C  # noqa: E402
from cast import SEG, TH, vnoise  # noqa: E402
from barber import Barber  # noqa: E402
from tailor import Tailor, grid  # noqa: E402
from paintkit import Mesh, V, bake_ao, grid_tris, smooth_normals, unit  # noqa: E402

FIXED, SKIN, TOP, BOTTOM, HAIR, SHOES, ACCENT = range(7)
KINDS = ["cloth", "denim", "plaid", "skin", "hair", "leather", "eye", "metal", "brow", "strap"]
W1 = np.ones(3)
REF_SKIN = np.array([.70, .50, .38])          # what the face paint is worked out on


class Dressed(Tailor, Barber, C.Person):
    def __init__(self, spec, mh):
        self.slot = FIXED
        self.shell = []                       # [points, normals] of cloth, for things worn over it
        super().__init__(spec, mh)

    # Every mesh piece goes through here: remember its slot, and give things
    # without a cloth pattern a uv in metres for the brush strokes.
    def add(self, mat, v, t, uv, c, W, n=None):
        v = np.asarray(v, float)
        key = (mat, self.slot)
        if n is None:
            n = smooth_normals(v, np.asarray(t))
        if np.isscalar(W):
            w = np.zeros((len(v), 20)); w[:, W] = 1; W = w
        if key not in self.m:
            self.m[key] = Mesh(mat); self.m[key].bw = []; self.m[key].slot = self.slot; self.m[key].jaw = []; self.m[key].per = []
        if mat not in ("cloth", "denim", "plaid", "eye"):
            uv = np.stack([v[:, 0] + v[:, 2], -v[:, 1]], 1)
        self.m[key].add(v, t, uv, c, n=n)
        self.m[key].bw.append(W)
        self.m[key].per.append(np.full(len(v), getattr(self, "_period", 0.0)))      # u of one turn round, for woven pieces
        self.m[key].jaw.append(getattr(self, "_jaw", None) if getattr(self, "_jaw", None) is not None and len(self._jaw) == len(v) else np.zeros(len(v)))

    def emit_loft(self, mat, P, col, shade, W, uvm=.45, flip=True, keep=None, inside=True, lining=None, dark=.42):
        v = P.reshape(-1, 3)
        n = smooth_normals(v, grid_tris(*P.shape[:2])[:, [0, 2, 1]])
        self.shell.append((v, n))
        super().emit_loft(mat, P, col, shade, W, uvm, flip, keep, False)
        if inside:                            # the inside shows only at hems and cuffs, or through an open front
            r = 0 if keep is not None and np.min(keep[len(P) // 2:]) < 0 else max(0, len(P) - (lining or 6))
            v = P[r:].reshape(-1, 3)
            t = grid_tris(*P[r:].shape[:2]); n = smooth_normals(v, t)
            c = (np.asarray(col) * np.asarray(shade)[r:, :, None] * dark).reshape(-1, 3)
            v = v + n * .003
            if keep is not None:
                v, (n, c), t = B.clip(v, [n, c], t, keep[r:].reshape(-1))
            self.add(mat, v, t, v[:, :2] / uvm, c, W(v), n)

    # ------------------------------------------------------------ loose cloth
    def sheet(self, mat, G, col, off, W, freq=5.0, amp=.006, edge=.80, thick=.0035, seed=0, stripes=None, trim=None):
        """A piece of cloth laid over what is worn: a grid of points
        (m, k, 3), pushed clear of the clothes under it and folded lengthwise."""
        G = np.array(G, float)
        pts = np.vstack([a for a, _ in self.shell]); nor = np.vstack([b for _, b in self.shell])
        tree = cKDTree(pts)

        def push(G, off):
            p = G.reshape(-1, 3)
            d, i = tree.query(p, k=5)
            w = 1 / (d + .004) ** 2; w /= w.sum(1, keepdims=True)
            q = np.einsum("nk,nkd->nd", w, pts[i]); n = np.einsum("nk,nkd->nd", w, nor[i])
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            h = ((p - q) * n).sum(1)
            near = np.clip((.20 - d[:, 0]) / .05, 0, 1)
            return (p + n * (np.maximum(off - h, 0) * near)[:, None]).reshape(G.shape)
        for _ in range(4):
            G = push(G, off)
            G = np.stack([gaussian_filter(G[..., a], (1.2, .8), mode="nearest") for a in range(3)], -1)
        G = push(G, off)
        m, k = G.shape[:2]
        nz = vnoise(self.seed + 90 + seed)
        s = np.linspace(-1, 1, k)[None]
        t = grid_tris(m, k)
        n = smooth_normals(G.reshape(-1, 3), t).reshape(m, k, 3)
        ref = push(G, off + .03) - G                                  # which way is out
        if (n * ref).sum() < 0:
            t = t[:, [0, 2, 1]]; n = -n
        f = np.sin(s * freq * math.pi / 2 + 1.6 * nz(G, 4.0)) * (.7 + .4 * nz(G, 7.0))
        G = G + n * (amp * (f + 1))[..., None]
        sh = 1 + .15 * f
        sh = sh * np.where(np.abs(s) > .93, edge, 1.0)
        c = np.asarray(col) * sh[..., None]
        if stripes is not None:
            c = stripes(c, s, np.linspace(0, 1, m)[:, None])
        v = G.reshape(-1, 3); c = c.reshape(-1, 3)
        n = smooth_normals(v, t)
        L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(G[:, k // 2], axis=0), axis=1))])
        wd = np.concatenate([np.zeros((m, 1)), np.cumsum(np.linalg.norm(np.diff(G, axis=1), axis=2), 1)], 1)
        uv = np.stack([wd, np.repeat(L[:, None], k, 1)], -1).reshape(-1, 2) / .45
        w = W(v)
        rim = (t % k >= k - 2).all(1) if trim is not None else np.zeros(len(t), bool)       # a border in another colour
        for tt, slot in ((t[~rim], self.slot), (t[rim], trim)):
            if len(tt):
                old, self.slot = self.slot, slot
                use, inv = np.unique(tt, return_inverse=True); inv = inv.reshape(-1, 3)
                self.add(mat, v[use], inv, uv[use], c[use], w[use], n[use])
                self.add(mat, (v - n * thick)[use], inv[:, [0, 2, 1]], uv[use], c[use] * .55, w[use], -n[use])
                self.slot = old
        self.shell.append((v, n))

    @staticmethod
    def between(A, Z, m, k):
        """Grid between two edges given as polylines of equal length."""
        A, Z = np.array(A, float), np.array(Z, float)
        u = np.linspace(0, len(A) - 1, m); x = np.arange(len(A))
        a, z = PchipInterpolator(x, A)(u), PchipInterpolator(x, Z)(u)
        s = np.linspace(0, 1, k)[None, :, None]
        return a[:, None] * (1 - s) + z[:, None] * s

    # ------------------------------------------------------------ tops
    def tee(self, mat="cloth", hem=.84, sleeve=.62, col=W1, **kw):
        kw = {"ease": .016, "taper": .16, "flare": .01, "fold": .8, **kw}
        self.shirt(col, hem, sleeve, mat=mat, collar=False, placket=False, scoop=.016, **kw)
        self.neckband(.016, .010, col=col)

    def kurta(self, hem=.52, sleeve=1.86, neck="band", slits=True, mat="cloth", **kw):
        fem = self.s["body"].startswith("female")
        kw = {"ease": .015 if fem else .020, "taper": .50 if fem else .16, "flare": .06, "fold": 1.0, **kw}
        self.slit_y = self.hd[B.HIPS][1] - .06 if slits else None
        self.shirt(W1, hem, sleeve, mat=mat, collar=False, placket=False, scoop=kw.pop("scoop", 0.0 if neck == "band" else .05), **kw)
        self.slit_y = None
        if neck == "band":
            self.neckband(0, .012, .016)
            top = self.hd[B.NECK][1]
            self.strip_front(W1 * .97, .013, self.hd[B.CHEST][1] - .12, top - .015)
            for y in np.arange(self.hd[B.CHEST][1] - .09, top - .03, .052):
                p = self.on_front(0, y)
                self.prim("cloth", self.torso_w, lambda m: m.blob(p + V(0, 0, -.003), (.009, .009, .005), W1 * .62, 4))

    def collar_v(self, depth=.062, w=.044):
        """The open top button: a wedge of skin between the collar wings."""
        top = self.hd[B.NECK][1] + .012
        slot, self.slot = self.slot, SKIN
        ys = np.linspace(top - depth, top - .006, 7)
        g = [[self.on_front(x * w * ((y - ys[0]) / (ys[-1] - ys[0])) ** .8, y, .0045) for x in np.linspace(-1, 1, 5)] for y in ys]
        self.patch(g, W1 * 1.04, W1 * .96)
        self.slot = slot

    def coat(self, hem=.80, lapel=True, mat="cloth", ease=.034, sleeve=1.92):
        """Open jacket over whatever top is already on."""
        self.shirt(W1, hem, sleeve, ease, mat, collar=False, gap=.34, taper=.10, flare=.02, fold=.7, placket=False)
        if lapel:
            top, low = self.hd[B.NECK][1] - .015, self.hd[B.CHEST][1] - .10
            for sx in (-1, 1):
                ys = np.linspace(low, top, 12)
                u = (ys - low) / (top - low)
                inner = .030 + .040 * u
                wide = .052 * np.sin(np.clip(u * 1.15, 0, 1) * math.pi * .62) + .006
                g = []
                for y, a, w in zip(ys, inner, wide):
                    row = [self.on_front(sx * (a + w * q), y, .010 + .004 * (1 - q)) for q in np.linspace(0, 1, 4)]
                    g.append(row if sx > 0 else row[::-1])
                self.patch(g, W1 * 1.12, W1 * .7)
            self.collar(W1 * 1.05, .34)

    def tie(self, w=.024, length=.40):
        top = self.hd[B.NECK][1] - .018
        ys = np.linspace(top - length, top - .02, 14)
        u = (ys - ys[0]) / (ys[-1] - ys[0])
        ww = np.where(u < .07, w * u / .07, w * (1 - .45 * u))
        self.patch([[self.on_front(x * a, y, .009) for x in (-1, -.4, .4, 1)] for y, a in zip(ys, ww)], W1, W1 * .78)
        p = self.on_front(0, top - .012, .012)
        self.prim("cloth", B.CHEST, lambda m: m.blob(p, (.030, .030, .016), W1 * .9, 6, 3.0))

    def lanyard(self):
        ch = self.hd[B.CHEST][1]
        top = self.hd[B.NECK][1]
        for sx in (-1, 1):
            pts = [V(sx * .070, top - .010, .03), V(sx * .068, top - .020, -.045), self.on_front(sx * .045, ch + .06, .010), self.on_front(sx * .012, ch - .10, .012)]
            self.ribbon(self.hug(pts, .010), .0055, W1, "strap", .002)
        slot, self.slot = self.slot, FIXED
        y = ch - .155
        g = [[self.on_front(x, yy, .014) for x in (-.031, 0, .031)] for yy in np.linspace(y - .045, y + .045, 4)]
        self.patch(g, V(.88, .87, .82), V(.55, .55, .55))
        g = [[self.on_front(x, yy, .0165) for x in (-.013, .013)] for yy in np.linspace(y - .012, y + .026, 3)]
        self.patch(g, V(.45, .34, .28), V(.40, .30, .26))
        self.slot = slot

    def belt(self, out=.034, y=None):
        slot, self.slot = self.slot, FIXED
        y = y or self.hd[B.HIPS][1] + .072
        c = self.ring_center(y)
        m = self.torso & (np.abs(self.b.pv[:, 1] - y) < .012)
        r = B.hull_r(self.b.pv[m][:, [0, 2]] - c, TH) + out
        self.prim("leather", self.torso_w, lambda m: m.loft([np.stack([c[0] + r * np.sin(TH), np.full_like(TH, y + d), c[1] + r * np.cos(TH)], 1) for d in (-.017, .017)], V(.16, .11, .09)))
        z = c[1] - r[SEG // 2]
        self.prim("metal", B.HIPS, lambda m: m.box(V(0, y, z - .002), (.040, .034, .006), V(.62, .56, .42)))
        self.slot = slot

    def tucked(self, sleeve=.72, collar=True, **kw):
        self.shirt(W1, self.hd[B.HIPS][1] + .080, sleeve, kw.pop("ease", .017), kw.pop("mat", "cloth"), flare=0, taper=.42, collar=collar, cuffs=sleeve > 1, **kw)

    def cuffs(self, side_t=1.93):
        """Shirt cuffs at the wrists."""
        for side in "LR":
            P = self.tube_sleeve(side, side_t - .12, side_t, .010, 0, .012)
            self.emit_loft("cloth", P, W1, np.linspace(.95, .82, len(P))[:, None] * np.ones((1, SEG + 1)), lambda v, s=side: self.sleeve_w(s, v))

    # ------------------------------------------------------------ skirts, sarees
    def skirt_w(self, v):
        """Hips at the top, then the thighs and below the knee the shins."""
        w = self.torso_w(v)
        kn = self.hd[B.LLL][1]
        k = np.clip((kn + .05 - v[:, 1]) / .22, 0, 1) * .62
        for a, z in ((B.LUL, B.LLL), (B.RUL, B.RLL)):
            mv = w[:, a] * k; w[:, a] -= mv; w[:, z] += mv
        return w

    def skirt(self, hem, kind="plain", mat="cloth", waist=None, ease=.018, taper=.06, flare=0.05):
        hd = self.hd
        waist = waist or hd[B.HIPS][1] + .10
        ys, cs, R = self.torso_field(hem, waist, .016, ease, taper, flare)
        P = self.loft_rings(ys, cs, R)
        fr = math.pi

        def amp(P, nz, nz2):
            y = P[..., 1]; th = np.broadcast_to(TH, y.shape)
            low = np.clip((waist - y) / (waist - hem), 0, 1)
            a = .0065 * low ** .8 * np.sin(th * 9 + 1.6 * nz(P, 1.6) + 1.0 * nz2(P, 3.0))
            d = np.angle(np.exp(1j * (th - fr)))
            if kind == "saree":                       # the tucked pleats down the middle
                m = np.exp(-(d / .42) ** 2)
                a = a * (1 - m) + m * (.010 * (.35 + .65 * low) * np.sin(d * 26 + .4 * nz(P, 2.0)) + .012 * low)
                a += .0035 * np.sin(y * 34 + th * 2.4 + 1.5 * nz(P, 3.0)) * (1 - m) * (1 - low * .6)       # wrap creases to the hip
            elif kind == "lungi":                     # wrapped over in front, knotted at the waist
                a += .012 * np.exp(-((d + .35 - .25 * low) / .07) ** 2) + .010 * np.exp(-((y - waist + .03) / .025) ** 2) * (1 + np.sin(th * 15))
            elif kind == "pleat":                     # school frock
                a = .010 * low * np.sin(th * 18)
            return a
        P, sh = self.fold(P, amp, self.seed + 21)
        sh *= .90 + .14 * np.clip((P[..., 1] - hem) / .6, 0, 1)
        sh[-2:] *= .80
        self.P2 = P
        cut = 4 if kind == "saree" else 0
        # a long stride carries one side past the other: the inside must be there, in much the same colour
        body = P[:-cut] if cut else P
        rows = int((body[..., 1].mean(1) < self.hd[B.LLL][1] + .16).sum())
        self.emit_loft(mat, body, W1, sh[:-cut] if cut else sh, self.skirt_w, inside=rows > 0, lining=max(rows, 2), dark=.80)
        if cut:                                       # woven border along the hem
            slot, self.slot = self.slot, ACCENT
            self.emit_loft(mat, P[-cut - 1:], W1, np.array([1.0, .82, 1.0, .82, .9])[:, None] * sh[-cut - 1:], self.skirt_w, dark=.80)
            self.slot = slot

    def saree(self, hem=.045, sleeve=.60, pallu=True):
        hd = self.hd
        self.slot = TOP
        ch = hd[B.CHEST][1]
        self.shirt(W1, ch - .170, sleeve, .007, collar=False, placket=False, scoop=.055, taper=.75, flare=0, fold=.35)
        self.slot = BOTTOM
        self.skirt(hem, "saree", waist=hd[B.HIPS][1] + .110)
        if pallu:
            self.pallu()

    def pallu(self, long=.0, col=W1):
        """From the right hip across the front, over the left shoulder and
        down the back; the person's left is -x."""
        hd = self.hd
        hip, ch, nk, sh = hd[B.HIPS][1], hd[B.CHEST][1], hd[B.NECK][1], hd[B.LUA][1]
        A = [V(.10, hip + .16, .10), V(.165, hip + .17, -.02), V(.085, ch - .075, -.15), V(.020, ch + .055, -.15), V(-.050, nk - .010, -.045), V(-.050, nk + .012, .035), V(-.022, ch + .04, .15), V(-.015, ch - .16, .16), V(-.02, hip - .02, .18), V(-.02, hip - .26 - long, .19)]
        Z = [V(.10, hip + .02, .12), V(.175, hip + .00, -.03), V(.02, hip + .055, -.19), V(-.115, ch - .11, -.15), V(-.148, sh - .015, -.075), V(-.150, sh + .012, .02), V(-.150, ch + .0, .13), V(-.160, ch - .16, .15), V(-.185, hip - .02, .16), V(-.195, hip - .26 - long, .17)]

        def border(c, s, t):
            return c * np.where(np.abs(s) > .86, .74, 1.0)[..., None] * np.where((t > .90) & (np.sin(t * 160) > 0), .72, 1.0)[..., None]
        self.sheet("cloth", self.between(A, Z, 52, 15), col, .010, self.torso_w, freq=6, amp=.0055, seed=1, stripes=border, trim=ACCENT)

    def dupatta(self):
        """Across the chest in a loop, both ends down the back."""
        hd = self.hd
        hip, ch, nk, sh = hd[B.HIPS][1], hd[B.CHEST][1], hd[B.NECK][1], hd[B.LUA][1]
        x0, x1 = .062, .150
        A = [V(-x0, hip + .02, .17), V(-x0, ch - .02, .15), V(-x0 + .01, nk + .004, .035), V(-x0 + .006, nk - .035, -.07), V(-.02, ch + .045, -.13), V(.02, ch + .045, -.13), V(x0 - .006, nk - .035, -.07), V(x0 - .01, nk + .004, .035), V(x0, ch - .02, .15), V(x0, hip + .02, .17)]
        Z = [V(-x1 - .03, hip + .02, .15), V(-x1, ch - .02, .13), V(-x1 + .02, sh + .008, .03), V(-x1 + .035, sh - .03, -.075), V(-.045, ch - .085, -.15), V(.045, ch - .085, -.15), V(x1 - .035, sh - .03, -.075), V(x1 - .02, sh + .008, .03), V(x1, ch - .02, .13), V(x1 + .03, hip + .02, .15)]
        self.sheet("cloth", self.between(A, Z, 64, 9), W1, .011, self.torso_w, freq=4, amp=.005, seed=2)

    def stole(self, low=.0):
        """Round the neck, both ends down the front."""
        hd = self.hd
        ch, nk = hd[B.CHEST][1], hd[B.NECK][1]
        A = [V(-.040, ch - .17 - low, -.15), V(-.036, ch, -.15), V(-.045, nk - .030, -.075), V(-.052, nk + .030, .015), V(-.030, nk + .045, .070), V(.030, nk + .045, .070), V(.052, nk + .030, .015), V(.045, nk - .030, -.075), V(.036, ch, -.15), V(.040, ch - .17 - low, -.15)]
        Z = [V(-.115, ch - .17 - low, -.13), V(-.110, ch, -.13), V(-.105, nk - .045, -.055), V(-.108, nk - .012, .025), V(-.045, nk - .015, .11), V(.045, nk - .015, .11), V(.108, nk - .012, .025), V(.105, nk - .045, -.055), V(.110, ch, -.13), V(.115, ch - .17 - low, -.13)]
        self.sheet("cloth", self.between(A, Z, 54, 8), W1, .012, self.torso_w, freq=4, amp=.006, seed=3)

    def sash(self):
        """A flat band from the left shoulder to the right hip, round the back."""
        hd = self.hd
        ch, nk, hip = hd[B.CHEST][1], hd[B.NECK][1], hd[B.HIPS][1]
        P = [V(-.10, nk - .035, .0), V(-.075, ch + .06, -.14), V(.02, ch - .10, -.15), V(.13, hip + .11, -.10), V(.17, hip + .06, .0), V(.12, hip + .12, .12), V(.0, ch - .06, .15), V(-.08, ch + .08, .13), V(-.10, nk - .035, .0)]
        self.ribbon(self.hug(P, .012, 44), .030, W1, "cloth", .003)

    def shoulder_towel(self, side=-1):
        hd = self.hd
        ch, nk = hd[B.CHEST][1], hd[B.NECK][1]
        x0, x1 = side * .060, side * .148
        ys = [(ch - .13, -.15), (ch + .03, -.15), (nk - .045, -.07), (nk - .004, .005), (nk - .04, .09), (ch + .02, .15), (ch - .14, .16)]
        A = [V(x0, y, z) for y, z in ys]; Z = [V(x1, y - (.02 if -.09 < z < .1 else 0), z) for y, z in ys]

        def stripes(c, s, t):
            return c * np.where((np.sin(s * 11) > .35) | (np.minimum(t, 1 - t) < .06), .70, 1.0)[..., None]
        self.sheet("cloth", self.between(A, Z, 40, 13), W1, .011, self.torso_w, freq=3, amp=.004, seed=4, stripes=stripes)

    # ------------------------------------------------------------ heads
    def head_shell(self, field, off, col=W1, mat="cloth", inside=True, smooth=2, grow=None):
        """A skin-tight piece over the head: caps, scarves and beards."""
        b = self.b
        f = field(b.v)
        near = f[b.t].max(1) > -.02
        use, inv = np.unique(b.t[near], return_inverse=True)
        v, (n, ff), t = B.subdivide(b.v[use], [b.n[use], f[use]], inv.reshape(-1, 3), 1, smooth)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        o = off(v, ff) if callable(off) else np.full(len(v), off)
        p = v + n * o[:, None]
        c = np.tile(np.asarray(col, float), (len(p), 1))
        p, (n, c, ff), t = B.clip(p, [n, c, ff], t, ff)
        c = c * (.72 + .28 * np.clip(ff / .008, 0, 1))[:, None]
        n = smooth_normals(p, t)
        return p, n, c, t

    def hijab(self):
        """Headscarf: close over the head and neck, falling over the shoulders."""
        ey, hd = self.eye_y, self.hd
        zf = hd[B.HEAD][2]

        sk = self.skull()

        def oval(v):
            fx, fy = v[:, 0] / .060, (v[:, 1] - ey + .026) / .086
            return np.where(v[:, 2] < zf + .015, (np.sqrt(fx * fx + fy * fy) - 1) * .06, .05)

        def field(p):
            q, n, h = self.near_skull(p)
            f = oval(q)
            return np.where(np.abs(h) > .06, np.abs(h), h - np.where(f > 0, .013, np.maximum(.013 + f / .004 * .015, -.004)))
        v, t = grid(field, V(-.12, hd[B.NECK][1] - .02, sk["zc"] - sk["zh"] - .03), V(.12, sk["top"] + .03, sk["zc"] + sk["zh"] + .04), .0040)
        q, n, h = self.near_skull(v)
        f = oval(q)
        w = self.on_skull(v, self.neck_w(v))
        c = W1 * (.80 + .20 * np.clip(f / .012, 0, 1))[:, None] * (1 + .06 * np.sin(v[:, 1:2] * 160 + v[:, 0:1] * 60))
        v, (c, w), t = B.clip(v, [c, w], t, np.where(h > .0002, f + .004, -.01))
        self.add("cloth", v, t, v[:, :2] / .45, c, w, smooth_normals(v, t))
        self.shell.append((v, smooth_normals(v, t)))
        c0 = V(0, hd[B.NECK][2] + .0)
        rings, sh = [], []
        for y, rx, rz, s in ((hd[B.HEAD][1] + .035, .070, .082, .8), (hd[B.NECK][1] + .055, .078, .088, .9), (hd[B.NECK][1] + .010, .112, .100, 1.0), (hd[B.LUA][1] + .0, .185, .128, 1.02), (hd[B.LUA][1] - .07, .225, .160, 1.0), (hd[B.CHEST][1] - .02, .232, .178, .96), (hd[B.CHEST][1] - .10, .236, .186, .75)):
            f = 1 + .035 * np.sin(TH * 7 + y * 30) * np.clip((hd[B.NECK][1] - y) / .1, 0, 1)
            rings.append(np.stack([c0[0] + rx * f * np.sin(TH), np.full_like(TH, y), c0[1] - .010 + rz * f * np.cos(TH)], 1)); sh.append(s)
        P = np.array(rings)
        u = np.linspace(0, len(P) - 1, 20)
        P = PchipInterpolator(np.arange(len(P)), P)(u); sh = np.interp(u, np.arange(len(sh)), sh)
        self.emit_loft("cloth", P, W1, sh[:, None] * np.ones((1, SEG + 1)), self.neck_w)

    def neck_w(self, v):
        w = self.torso_w(v)
        k = np.clip((v[:, 1] - self.hd[B.NECK][1] - .02) / .07, 0, 1)
        t = np.zeros_like(w); t[:, B.HEAD] = 1
        n = np.zeros_like(w); n[:, B.NECK] = 1
        a = np.clip(1 - np.abs(k - .4) / .4, 0, 1) * .5
        q = w * (1 - k)[:, None] + t * k[:, None]
        return q * (1 - a)[:, None] + n * a[:, None]

    def peak_cap(self, kind="baseball"):
        """Baseball cap, or the police and doorman's stiff cap."""
        ey = self.eye_y; b = self.b
        hv = b.pv[b.pd == B.HEAD]; m = np.abs(hv[:, 1] - ey - .055) < .012
        c = V(0, (hv[m][:, 2].min() + hv[m][:, 2].max()) / 2)
        r = B.hull_r(hv[m][:, [0, 2]] - c, TH) + .018
        if kind == "baseball":
            prof = ()
        else:
            prof = ((.036, 1.0, .55), (.040, 1.02, .62), (.072, 1.03, .66), (.075, 1.04, .98), (.108, 1.26, 1.05), (.118, 1.24, .92), (.120, .9, 1.0), (.124, .04, 1.0))
        rows, sh = [], []
        if kind == "baseball":
            self.crown(.013, ey + .040, .010, lambda a, y: np.where(np.abs(np.sin(a * 3)) < .06, .80, 1.0) * np.where(y < .010, .80, 1.0))
        for y, k, s in prof if kind != "baseball" else ():
            tip = (.016 * np.cos(TH - math.pi)) * np.clip((y - .07) / .04, 0, 1) if kind != "baseball" else .006 * np.cos(TH)
            rows.append(np.stack([c[0] + r * k * np.sin(TH), ey + y + tip, c[1] + r * k * np.cos(TH)], 1)); sh.append(s)
        cc = np.array(sh)[:, None, None] * np.ones((1, SEG + 1, 1)) * W1
        if rows:
            self.prim("cloth", B.HEAD, lambda m: m.add(np.array(rows).reshape(-1, 3), grid_tris(len(rows), SEG + 1), np.array(rows).reshape(-1, 3)[:, :2] / .3, cc.reshape(-1, 3), n=smooth_normals(np.array(rows).reshape(-1, 3), grid_tris(len(rows), SEG + 1))))
        a = np.linspace(-1, 1, 13)
        rf = np.interp(math.pi + a * .95, TH, r)
        g = []
        for d in np.linspace(0, 1, 5):
            reach = (.074 if kind == "baseball" else .048) * d * np.sqrt(np.clip(1 - (a * .96) ** 2, 0, 1)) ** .8
            g.append(np.stack([c[0] - (rf - .002) * np.sin(a * .95), np.full(13, ey + .043) - (.016 if kind == "baseball" else .026) * d ** 1.2 - .010 * a ** 2, c[1] - (rf - .002) * np.cos(a * .95) - reach], 1))
        g = np.array(g); v = g.reshape(-1, 3); t = grid_tris(5, 13)
        n = smooth_normals(v, t)
        if n[:, 1].sum() < 0:
            t = t[:, [0, 2, 1]]; n = -n
        slot = self.slot
        shade = .92 if kind == "baseball" else 1.0
        if kind != "baseball":
            self.slot = FIXED
        cc = np.tile(W1 * shade if kind == "baseball" else V(.10, .08, .08), (len(v), 1))
        self.add("cloth" if kind == "baseball" else "leather", v, t, v[:, [0, 2]] / .3, cc, B.HEAD, n)
        self.add("cloth" if kind == "baseball" else "leather", v - V(0, .003, 0), t[:, [0, 2, 1]], v[:, [0, 2]] / .3, cc * .5, B.HEAD, -n)
        if kind != "baseball":
            p = V(0, ey + .088, c[1] - r[SEG // 2] * 1.13)
            self.prim("metal", B.HEAD, lambda m: m.blob(p, (.026, .032, .008), V(.78, .62, .30), 6))
        self.slot = slot

    def glasses(self):
        s, self.slot = self.slot, FIXED
        col = V(.09, .07, .07)
        q = np.linspace(0, 2 * math.pi, 17)
        rim = [(e, np.stack([e[0] * 1.03 + .0235 * np.sign(np.cos(q)) * np.abs(np.cos(q)) ** .7, e[1] - .002 + .0185 * np.sign(np.sin(q)) * np.abs(np.sin(q)) ** .7], 1)) for e in self.eye]
        bow = lambda x: .05 * max(abs(x) - .03, 0)             # the frame wraps a little
        z = min(self.face_pt(x, y, .0045)[2] - bow(x) for _, r in rim for x, y in r)      # clear of the cheeks
        for e, r in rim:
            sx = np.sign(e[0])
            self.prim("metal", B.HEAD, lambda m: m.tube([V(x, y, z + bow(x)) for x, y in r], .0020, col, 5, caps=False))
            side = r[np.argmax(np.abs(r[:, 0]))][0]
            self.prim("metal", B.HEAD, lambda m: m.tube([V(side, e[1] + .004, z + bow(side)), V(sx * .0770, e[1] + .004, z + .030), V(sx * .0785, e[1] + .002, max(z + .09, self.hd[B.HEAD][2] - .005))], .0018, col, 5))
        self.prim("metal", B.HEAD, lambda m: m.tube([V(-.011, self.eye_y + .002, z), V(0, self.eye_y + .005, z - .001), V(.011, self.eye_y + .002, z)], .0018, col, 5))
        self.slot = s

    # ------------------------------------------------------------ face and hair
    def part_lips(self):
        """Which skin belongs to the lower lip and chin, told by walking over the
        surface: smiles and full lips move the mouth, but the two lips only ever
        meet at its corners. Sets the height where they part and the half width."""
        b = self.b; lip = self.lip
        my, mz = np.median(lip[:, 1]), lip[:, 2].min()
        near = np.linalg.norm(b.v - V(0, my, mz + .02), axis=1) < .085
        p, at = np.unique(np.round(b.v, 5), axis=0, return_inverse=True)
        at = at.ravel()
        e = at[b.t[near[b.t].all(1)]]
        e = np.vstack([e[:, [0, 1]], e[:, [1, 2]], e[:, [2, 0]]])
        e = np.unique(np.sort(e[e[:, 0] != e[:, 1]], 1), axis=0)
        n = np.zeros(len(p)); n[at] = b.n[:, 2]
        hollow = (np.abs(p[:, 0]) < .036) & (np.abs(p[:, 1] - my) < .020) & (p[:, 2] > mz + .005) & (n > .12)

        n_in = e[hollow[e].all(1)]                            # one hollow behind the lips, not folds in the cheeks
        group = connected_components(coo_matrix((np.ones(len(n_in)), (n_in[:, 0], n_in[:, 1])), (len(p), len(p))), directed=False)[1]
        hollow &= np.isin(group, group[hollow & (np.abs(p[:, 0]) < .006)])

        def walk(e, start):
            g = coo_matrix((np.linalg.norm(p[e[:, 0]] - p[e[:, 1]], axis=1) + 1e-7, (e[:, 0], e[:, 1])), (len(p), len(p))).tocsr()
            return dijkstra(g, directed=False, indices=start, min_only=True)
        face = e[~hollow[e].any(1)]                           # not the short cut through the mouth
        used = np.unique(face); ends = []
        for y in (-.028, .017):                               # the chin, and right under the nose
            m = used[(np.abs(p[used, 0]) < .004) & (np.abs(p[used, 1] - my - y) < .009)]
            ends.append([m[(np.abs(p[m, 1] - my - y) + p[m, 2] * 2).argmin()]])
        lo, up = (walk(face, q) for q in ends)
        lo, up = (np.where(a & ~hollow)[0] for a in (np.isfinite(lo) & (lo < up), np.isfinite(up) & (up <= lo)))
        low = (walk(e, lo) < walk(e, up))[at]                 # and the inside goes with the nearer lip
        front = (np.abs(b.v[:, 0]) < .004) & (b.v[:, 2] < mz + .011) & near & ~hollow[at]
        self.part_y = (b.v[front & low, 1].max() + b.v[front & ~low, 1].min()) / 2
        meet = np.isin(face, lo).any(1) & np.isin(face, up).any(1)          # the corners
        self.part_w = float(np.median(np.sort(np.abs(p[face[meet], 0]).mean(1))[:6]))
        self.low, self.hollow = low, hollow[at] & near

    def jaw_at(self, p):
        """How far each point goes with the chin when the mouth opens."""
        if self.lip is None:
            return np.zeros(len(p))
        low = self.low[cKDTree(self.b.v).query(p)[1]]
        x = np.abs(p[:, 0]); dy = np.maximum(self.part_y - p[:, 1], 0); dz = p[:, 2] - self.lip[:, 2].min()
        st = lambda e0, e1, q: (lambda t: t * t * (3 - 2 * t))(np.clip((q - e0) / np.maximum(e1 - e0, 1e-6), 0, 1))
        w = self.part_w
        side = np.clip(1 - (x / (w + np.clip(dy, 0, .05) * .7)) ** 3, 0, 1) ** (1 + np.clip(dy, 0, .03) / .03)
        return low * side * (1 - st(.03, .075, dz)) * (1 - st(.055, .085, dy))

    def on_skull(self, v, W):
        """Weights with the whole face, chin and all, fixed to the skull.
        The body's own let the lower face follow the neck by half, which slides
        it off the teeth, moustache and beard whenever the head turns. All the
        bending happens in the throat and the nape instead."""
        b = self.b; hd = self.hd
        head, neck = hd[B.HEAD], hd[B.NECK]
        front = b.v[(np.abs(b.v[:, 0]) < .008) & (np.abs(b.v[:, 1] - head[1] + .07) < .035)]
        z = np.quantile(front[:, 2], .02)
        chin = front[front[:, 2] < z + .022, 1].min()
        at = [z, head[2], head[2] + .05]                      # chin, corner of the jaw, nape (where the hair is fixed too)
        edge = np.interp(v[:, 2], at, [chin, chin + .025, neck[1] + .078])
        a = np.clip(1 + (v[:, 1] - edge) / np.interp(v[:, 2], at, [.035, .035, .070]), 0, 1)
        a = (a * a * (3 - 2 * a) * (W[:, [B.HEAD, B.NECK]].sum(1) > .5))[:, None]
        return W * (1 - a) + np.eye(20)[B.HEAD] * a

    def skin_all(self, show):
        """Head, hands and whatever else shows, painted as ratios of skin."""
        self.slot = SKIN
        b = self.b
        col = REF_SKIN
        n = b.n
        c = np.tile(col, (len(b.v), 1))
        k = np.clip(.5 + .34 * n[:, 1:2] - .16 * n[:, 2:3], 0, 1)
        c = c * (V(.76, .70, .70) * (1 - k) + V(1.16, 1.18, 1.16) * k)
        c = self.paint_face(c, col)
        # inside of the mouth
        if self.lip is not None:
            self.part_lips()
            my, mz = self.part_y, self.lip[:, 2].min()
            ins = (np.abs(b.v[:, 0]) < self.part_w * .8) & (np.abs(b.v[:, 1] - my) < .014) & (b.v[:, 2] > mz + .014) & (b.v[:, 2] < mz + .06) & (n[:, 2] > -.35)
            ins = (b.dom == B.HEAD) & (self.hollow | ins)
            c = np.where(ins[:, None], V(.20, .07, .06), c)
        k = (self.scalp_shade(b.v, self.s["style"]) * (b.dom == B.HEAD))[:, None]          # roots showing at the hairline
        c = c * (1 - .86 * k)
        nails = np.isin(b.dom, [B.LH, B.RH])
        c[nails] *= V(1.02, .99, .97)
        self._jaw = self.jaw_at(b.v) * np.isin(b.dom, [B.HEAD, B.NECK])
        jw = self._jaw
        f = show(b.v, b.dom)
        v, (nn, uv, cc, w, jw), t = B.clip(b.v, [n, b.uv, c / col, self.on_skull(b.v, b.W), jw], b.t, f)
        nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
        self._jaw = jw
        self.add("skin", v, t, uv, cc, w, nn)
        self._jaw = None

    def face_parts(self):
        b, s = self.b, self.s
        self.slot = FIXED
        for e, pts in zip(self.eye, b.eyes):                  # the shader draws iris, white and glint from the uv
            r = np.linalg.norm(pts - e, axis=1).max() * .975
            a = np.array([0, .22, .45, .70, .95, 1.25, 1.6])
            g = np.array([e + np.stack([np.sin(TH[::4]) * math.sin(q) * r, np.cos(TH[::4]) * math.sin(q) * r, np.full(17, -math.cos(q) * r)], 1) for q in a])
            v = g.reshape(-1, 3); t = grid_tris(len(a), 17); n = (v - e) / r
            if (smooth_normals(v, t) * n).sum() < 0:
                t = t[:, [0, 2, 1]]
            self.add("eye", v, t, (v - e)[:, :2] / r, np.tile(np.asarray(s.get("iris", (.20, .115, .075))), (len(v), 1)), B.HEAD, n)
        for i, (p, t) in enumerate(b.teeth or []):
            col = (.95, .90, .80) if i < 2 else (.40, .14, .12)
            p = p * V(.88, 1, 1) + (V(0, 0, .0022) if i else V(0, -.0035, .0010))      # the upper row shows when they talk
            if i:
                self._jaw = np.ones(len(p))
            self.add("skin", p, t, None, np.tile(col, (len(p), 1)), B.HEAD, smooth_normals(p, t))
            self._jaw = None
        if self.lip is not None:                              # the dark behind the teeth
            u = np.linspace(-1, 1, 9); mz = self.lip[:, 2].min()
            g = np.array([[V(q * self.part_w * 1.15 * wide, self.part_y + y, mz + .0175 + .012 * q * q + dz) for q in u] for y, dz, wide in ((.012, .001, .9), (0, .003, 1), (-.010, .006, .85), (-.021, .008, .55))])
            v = g.reshape(-1, 3); t = grid_tris(4, 9); n = smooth_normals(v, t)
            if n[:, 2].mean() > 0:
                t = t[:, [0, 2, 1]]; n = -n
            self.add("skin", v, t, None, np.tile((.13, .045, .04), (len(v), 1)), B.HEAD, n)
        self.slot = HAIR
        self.brows()
        fem = s.get("body", "male").startswith("female")
        for e in self.eye:
            sx = np.sign(e[0])
            self.slot = FIXED                                 # upper lashes: they draw the eye
            up = b.v[(b.dom == B.HEAD) & (np.linalg.norm(b.v - e, axis=1) < .0215) & (b.v[:, 1] > e[1] - .002) & (b.v[:, 2] < e[2])]
            arc = []
            for dx in np.linspace(-.0125, .0145, 7):
                near = up[np.abs(up[:, 0] - (e[0] + sx * dx)) < .0022]
                if len(near) == 0:
                    continue
                # the lid's edge is the lowest skin above the ball there
                y = near[:, 1][np.argsort(near[:, 1])[:2]].mean()
                z = near[np.argsort(near[:, 1])[:2]][:, 2].mean()
                arc.append(V(e[0] + sx * dx, y, z - .0012))
            if len(arc) > 3:
                arc = np.array(arc); u = np.linspace(-1, 1, len(arc))
                arc = np.stack([arc[:, 0]] + [np.polyval(np.polyfit(u, arc[:, k], 3), u) for k in (1, 2)], 1)
                rr = np.interp(np.linspace(0, 1, len(arc)), [0, .3, .8, 1], [.0004, .0010, .0013, .0006]) * (1.3 if fem else .7)
                self.prim("brow", B.HEAD, lambda m: m.tube(arc, rr, V(.07, .045, .04), 5))
            self.slot = HAIR
        if s.get("moustache") and self.lip is not None:
            self.moustache(s["moustache"])
        self.slot = FIXED
        if s.get("earrings"):
            for sx in (-1, 1):
                hm = b.v[b.dom == B.HEAD]
                m = hm[hm[:, 0] * sx > np.abs(hm[:, 0]).max() - .012]
                lobe = m[m[:, 1].argmin()]
                self.prim("metal", B.HEAD, lambda m: m.lathe(lobe + V(sx * .002, -.024, 0), [(.009, 0), (.008, .006), (.005, .011), (.0015, .014), (.0015, .023)], (.90, .74, .42), 10))
        if s.get("bindi"):
            p = self.face_pt(0, self.eye_y + .024, .0006)
            self.prim("brow", B.HEAD, lambda m: m.blob(p, (.0085, .0085, .003), s["bindi"] if not s["bindi"] is True else V(.62, .05, .08), 6))

    def loose_hair(self, col, pf, ey, zc, length=.17, part=0.0, back_only=False):
        """Straight hair falling past the jaw to the shoulders or below."""
        hd = self.hd
        rng = np.random.default_rng(self.seed + 71)
        skull = cKDTree(pf)
        o = V(0, ey + .02, zc)
        for i in range(44):
            th = (i + .5) / 44 * 2 - 1                        # -1 one temple .. back .. 1 the other
            a_ = th * 2.02
            sx = np.sign(th)
            dirv = V(math.sin(a_), 0, math.cos(a_))          # +z is the back
            crown = pf[skull.query(V(part + sx * .004, ey + .11, zc + .02 - .070 * abs(th)))[1]]
            side = pf[skull.query(o + dirv * .1 + V(0, .015, 0))[1]]
            r = .078 + .012 * rng.random()
            L = length * (.92 + .16 * rng.random())
            low = V(dirv[0] * r * .98, ey - .045, zc + dirv[2] * (r + .004))
            end = V(dirv[0] * (r + .004), ey - .045 - L, zc + dirv[2] * (r - .006) + .012)
            if end[1] < hd[B.LUA][1] + .06:                   # over the shoulders, behind them
                end[2] = max(end[2], hd[B.NECK][2] + .065) if dirv[2] > -.35 else min(end[2], hd[B.NECK][2] - .095)
                end[0] *= .92
            pts = []
            K = [crown, (crown + side) / 2 + unit((crown + side) / 2 - o) * .010, side + unit(side - o) * .008, low, (low + end) / 2 + V(0, 0, .004), end]
            c = PchipInterpolator(np.arange(6), np.array(K))(np.linspace(0, 5, 12))
            for p in c:
                q = pf[skull.query(p)[1]]
                if p[1] > ey - .03 and np.linalg.norm(p - o) < np.linalg.norm(q - o) + .005:
                    p = q + unit(q - o) * .006
                pts.append(p)
            rr = np.interp(np.linspace(0, 1, 12), [0, .2, .8, 1], [.005, .0105, .0100, .0030])
            self.prim("hair", self.hair_w, lambda m: m.tube(pts, rr, col * (.78 + .5 * rng.random()), 6, squash=.6))

    def hair_w(self, v):
        w = np.zeros((len(v), 20)); hd = self.hd
        a = np.clip((v[:, 1] - hd[B.NECK][1] + .01) / .09, 0, 1)
        w[:, B.HEAD] = a; w[:, B.CHEST] = 1 - a
        return w

    # ------------------------------------------------------------ output
    def finish(self, ao=True):
        ms = list(self.m.values())
        for m in ms:
            m.bones, m.weights = B.top4(np.vstack(m.bw))
            m.jawv = np.concatenate(m.jaw)
            m.period = np.concatenate(m.per)
        if ao:
            bake_ao(ms, rays=12, dist=.085, floor=.42, blur=18)
        return ms

    # ------------------------------------------------------------ small things
    def banian(self, dry=False):
        """Sleeveless vest, tucked into whatever is wrapped round the waist."""
        super().vest(W1, dry)
        if not dry:
            b = self.b
            m = self.torso_v
            self.shell.append((b.v[m] + b.n[m] * .010, b.n[m]))

    def undertee(self, col=V(.90, .87, .80), front=False):
        """The tee in the gap of an open shirt or coat; `front`: what comes
        next (a chain) lies on it, not on the coat."""
        q = C.Person.torso_field(self, self.cover - .012 if self.cover else .80, self.hd[B.NECK][1] - .020, .02, .017, .2)
        G = self.loft_rings(*q)
        P, ys = self.P, self.ys
        self.emit_loft("cloth", G, col, np.ones(G.shape[:2]), self.torso_w, inside=False, keep=np.tile(.80 - np.abs(TH - math.pi), (len(G), 1)))
        self.P, self.ys = (G, q[0]) if front else (P, ys)

    def watch(self):
        w = self.hd[B.LH] + V(0, .030, 0)
        m = np.isin(self.b.dom, [B.LLA, B.LH]) & (np.abs(self.b.v[:, 1] - w[1]) < .010)
        q = self.b.v[m]; c = V((q[:, 0].min() + q[:, 0].max()) / 2, (q[:, 2].min() + q[:, 2].max()) / 2)
        r = B.hull_r(q[:, [0, 2]] - c, TH) + .003
        rows = [np.stack([c[0] + (r + a) * np.sin(TH), np.full_like(TH, w[1] + d), c[1] + (r + a) * np.cos(TH)], 1) for d, a in ((-.010, 0), (-.009, .003), (.009, .003), (.010, 0))]
        self.prim("leather", B.LLA, lambda m: m.loft(rows, V(.10, .08, .08)))
        self.prim("metal", B.LLA, lambda m: m.blob(V(c[0] + r[SEG // 4] + .004, w[1], c[1]), (.010, .036, .036), V(.55, .53, .50), 8, 4.0))

    def chain(self, drop=.10):
        """A gold chain at the open collar."""
        top = self.hd[B.NECK][1]
        xs = np.linspace(-1, 1, 15)
        pts = [self.on_front(x * .052, top - .030 - drop * (1 - abs(x) ** 2.2), .005) for x in xs]
        self.prim("metal", self.torso_w, lambda m: m.tube(pts, .0024, V(.92, .70, .30), 5))

    def bands(self):
        """The two white bands at an advocate's collar."""
        top = self.hd[B.NECK][1] - .020
        for sx in (-1, 1):
            g = [[self.on_front(sx * .004 + sx * (.006 + .010 * u) + x * .011, top - .10 * u, .016) for x in (-1, 0, 1)] for u in np.linspace(1, 0, 5)]
            self.patch(g, V(.93, .92, .87), V(.66, .64, .62))
