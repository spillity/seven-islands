"""Clothes and hair cut from solids: a garment is the body grown outward,
blended with the hang of the cloth and with sleeve or leg tubes, meshed in one
piece. So shoulders, armpits and seats are continuous cloth, and hair is one
soft shape with a clean hairline.

Garments are built with the arms and legs held away from the body (as a tailor
would lay them out) and then brought back down with the same skin weights the
game uses, so sleeves never melt into the sides."""
import math
from types import SimpleNamespace

import numpy as np
from scipy.interpolate import LinearNDInterpolator, NearestNDInterpolator, RegularGridInterpolator
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes

import body as B
from cast import vnoise
from paintkit import V, smooth_normals

TAU = 2 * math.pi


def step01(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def grid(f, lo, hi, step):
    """Mesh of f < 0 inside a box, wound the way smooth_normals likes."""
    ax = [np.arange(a, b + step, step) for a, b in zip(lo, hi)]
    P = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
    F = f(P.reshape(-1, 3)).reshape(P.shape[:3])
    v, t, n, _ = marching_cubes(F.astype(np.float32), 0.0, spacing=(step,) * 3)
    v = v + np.array(lo)
    t = t.astype(int)
    mid = v[t].mean(1)
    g = RegularGridInterpolator(ax, F, bounds_error=False, fill_value=None)
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    flip = (g(mid + fn * step * .5) < g(mid - fn * step * .5)).mean() > .5
    out = fn * (-1 if flip else 1)
    sn = smooth_normals(v, t)
    if (sn[t[:, 0]] * out).sum() < 0:
        t = t[:, [0, 2, 1]]
    return v, t


class Graph:
    """Averages over a mesh's edges."""

    def __init__(self, n, t):
        e = np.unique(np.sort(np.vstack([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1), axis=0)
        self.a, self.b, self.n = e[:, 0], e[:, 1], n
        self.k = np.maximum(np.bincount(e.reshape(-1), minlength=n), 1)

    def mean(self, x, times=1):
        y = x.reshape(self.n, -1)
        for _ in range(times):
            s = np.stack([np.bincount(self.a, y[self.b, i], self.n) + np.bincount(self.b, y[self.a, i], self.n) for i in range(y.shape[1])], 1)
            y = .5 * y + .5 * s / self.k[:, None]
        return y.reshape(x.shape)


class Lay:
    """The body with its arms and legs held out."""

    def __init__(self, p, arm=.80, leg=.12):
        b, hd = p.b, p.hd
        self.M, self.o = np.tile(np.eye(3), (20, 1, 1)), np.zeros((20, 3))
        for chain, j, a in (((B.LUA, B.LLA, B.LH), B.LUA, arm), ((B.RUA, B.RLA, B.RH), B.RUA, arm), ((B.LUL, B.LLL, B.LF), B.LUL, leg), ((B.RUL, B.RLL, B.RF), B.RUL, leg)):
            R = B._rot(V(0, 0, 1), a * np.sign(hd[j][0]))
            for k in chain:
                self.M[k] = R; self.o[k] = hd[j] - R @ hd[j]
        self.v = self.out(b.v, b.W)
        self.hd = np.array([self.M[i] @ hd[i] + self.o[i] for i in range(20)])
        keep = ~np.isin(b.dom, [B.HEAD, B.LH, B.RH, B.LF, B.RF])
        tt = b.t[keep[b.t].all(1)]
        v, (w,), t = B.subdivide(self.v, [b.W], tt, 1, 0)
        n = np.zeros_like(v)
        use = np.unique(t)
        n0 = b.n.copy(); f = -np.cross(self.v[b.t[:, 1]] - self.v[b.t[:, 0]], self.v[b.t[:, 2]] - self.v[b.t[:, 0]])
        acc = np.zeros((b.twin.max() + 1, 3))
        for k in range(3):
            np.add.at(acc, b.twin[b.t[:, k]], f)
        n0 = acc[b.twin]; n0 /= np.maximum(np.linalg.norm(n0, axis=1, keepdims=True), 1e-12)
        _, (n,), _ = B.subdivide(self.v, [n0], tt, 1, 0)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        self.p, self.n = v[use], n[use]
        self.tree = cKDTree(self.p)
        dom = b.dom
        top = np.isin(dom, [B.HIPS, B.SPINE, B.CHEST, B.NECK, B.LSH, B.RSH, B.LUL, B.RUL])
        S = lambda m: B.Skinner(SimpleNamespace(v=self.v, W=b.W), m)
        self.w_torso = S(top)
        self.w_arm = {1: S(np.isin(dom, [B.LSH, B.LUA, B.LLA, B.LH])), -1: S(np.isin(dom, [B.RSH, B.RUA, B.RLA, B.RH]))}
        self.w_low = S(np.isin(dom, [B.HIPS, B.SPINE, B.LUL, B.LLL, B.LF, B.RUL, B.RLL, B.RF]))

    def mats(self, w):
        return np.einsum("nb,bij->nij", w, self.M), w @ self.o

    def out(self, v, w):
        M, o = self.mats(w)
        return np.einsum("nij,nj->ni", M, v) + o

    def back(self, v, w):
        M, o = self.mats(w)
        return np.linalg.solve(M, (v - o)[..., None])[..., 0]

    def sd(self, p):
        """Signed distance to the skin, good near it."""
        d, i = self.tree.query(p, k=4)
        w = 1 / (d + .003) ** 2; w /= w.sum(1, keepdims=True)
        h = np.einsum("nk,nkd,nkd->n", w, p[:, None] - self.p[i], self.n[i])
        far = d[:, 0] > .035
        return np.where(far, np.sign(h) * d[:, 0], h)


def bone_param(p, A, Z):
    """Along (0 at A, 1 at Z) and distance from a bone's line."""
    d = Z - A; L = np.linalg.norm(d); d = d / L
    s = (p - A) @ d
    return s / L, np.linalg.norm(p - A - s[:, None] * d, axis=1), L


class Tailor:
    """Mixed into dress.Dressed."""

    @property
    def lay(self):
        if not hasattr(self, "_lay"):
            self._lay = Lay(self)
        return self._lay

    # ------------------------------------------------------------ a mesh of cloth
    def cloth(self, mat, v, t, d, w, uvs, cuts, col, seam=None, rim=.05, inner=True, shade=None, under=None):
        """d: fold height per vertex (laid out); uvs: [(field or None, uv)];
        cuts: signed fields, kept where > 0; under: tuck in what is above this
        height below the garments made so far."""
        G = Graph(len(v), t)
        self._period = TAU * self._uvk[0]
        n = smooth_normals(v, t)
        dip = d - G.mean(d, 14)
        sh = 1 + np.clip(dip / .0045, -1, 1) * .16 + np.clip(d / .012, -1, 1) * .06
        if shade is not None:
            sh = sh * shade
        w = G.mean(w, 5)
        w /= w.sum(1, keepdims=True)
        v = self.lay.back(v + n * d[:, None], w)
        n = smooth_normals(v, t)
        if under is not None and self.shell:
            sv, sn = (np.vstack([a[k] for a in self.shell]) for k in (0, 1))
            i = np.where(v[:, 1] > under)[0]
            for _ in range(2):
                j = cKDTree(sv).query(v[i])[1]
                v[i] -= sn[j] * np.maximum(((v[i] - sv[j]) * sn[j]).sum(1) + .006, 0)[:, None]
        keep = np.min(cuts, 0)
        sh = sh * np.where(keep < .012, .80 + .10 * np.clip(keep / .012, 0, 1), 1.0)     # stitched edge
        if seam is not None:
            sh = sh * (1 - .20 * np.exp(-(seam / .0035) ** 2))
        c = np.asarray(col) * sh[:, None]
        out = []
        for field, uv in uvs:
            f = keep if field is None else np.minimum(keep, field)
            q, (nn, u, cc, ww, k), tt = B.clip(v, [n, uv, c, w, keep], t, f)
            if not len(tt):
                continue
            wrap = np.ptp(u[tt][..., 0], axis=1) > 3.0                         # the pattern's seam down the back
            if wrap.any():
                low = tt[wrap]; mv = u[low][..., 0] < 0
                src = low[mv]; new = np.arange(len(src)) + len(q)
                low = low.copy(); low[mv] = new
                tt = np.vstack([tt[~wrap], low])
                q, nn, cc, ww, k = (np.concatenate([a, a[src]]) for a in (q, nn, cc, ww, k))
                u2 = u[src].copy(); u2[:, 0] += TAU
                u = np.vstack([u, u2])
            u = u * self._uvk
            nn = nn / np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
            self.add(mat, q, tt, u, cc, ww, nn)
            out.append((q, nn))
            if inner:                                                          # what shows inside hems, cuffs and open fronts
                near = (k[tt] < rim).any(1)
                if near.any():
                    use, inv = np.unique(tt[near], return_inverse=True)
                    self.add(mat, q[use] - nn[use] * .0025, inv.reshape(-1, 3)[:, [0, 2, 1]], u[use], cc[use] * .75, ww[use], -nn[use])
        q = np.vstack([a for a, _ in out]); nn = np.vstack([b for _, b in out])
        self.shell.append((q, nn))
        self._period = 0
        return q, nn

    def set_front(self, q, n):
        """Lets on_front and hug find this garment."""
        m = (n[:, 2] < -.15) & (np.abs(q[:, 0]) < .19)
        a = q[m]
        self._front = LinearNDInterpolator(a[:, :2], a[:, 2]), NearestNDInterpolator(a[:, :2], a[:, 2])
        self.P = q[:, None]; self.ys = q[:, 1]

    def on_front(self, x, y, off=.004):
        if not hasattr(self, "_front"):
            return super().on_front(x, y, off)
        z = float(self._front[0](x, y))
        if z != z:
            z = float(self._front[1](x, y))
        return V(x, y, z - off)

    # ------------------------------------------------------------ tops
    def shirt(self, col, hem=.80, sleeve=.72, ease=.022, mat="cloth", collar=True, gap=0.0, taper=.12, flare=.02, placket=True, pocket=False, neck=1.0, scoop=0.0, fold=1.0, slit=False, cuffs=False, slim_arm=None):
        L, hd = self.lay, self.hd
        top = hd[B.NECK][1] + .012
        chest, arm = hd[B.CHEST][1], hd[B.LUA][1]
        ys, cs, R = self.torso_field(hem - .03, top, .0125, ease, taper, flare, .012 if hem < hd[B.HIPS][1] else 0)
        cy = lambda y: np.stack([np.interp(y, ys[::-1], cs[::-1, k]) for k in range(2)], 1)
        RI = RegularGridInterpolator((ys[::-1], np.linspace(0, TAU, R.shape[1] + 1)), np.hstack([R, R[:, :1]])[::-1], bounds_error=False, fill_value=None)
        J = {s: (L.hd[a], L.hd[f], L.hd[h]) for s, a, f, h in ((1, B.LUA, B.LLA, B.LH), (-1, B.RUA, B.RLA, B.RH))}
        s0, r0, _ = bone_param(L.p, J[1][0], J[1][1])
        s1, r1, _ = bone_param(L.p, J[1][1], J[1][2])
        band = lambda s, r, a: np.percentile(r[(np.abs(s - a) < .06) & (L.p[:, 0] > 0) & (r < .12)], 82)
        up, el, wr = band(s0, r0, .62), band(s0, r0, .97), band(s1, r1, .90)
        e = max(ease * .55, .005)
        prof = ([-.4, .2, .7, 1.0, 1.5, 1.93, 2.2], [up + e * .2, up + e * .8, up + e + .004, max(el + e, up * .9), (el + wr) / 2 + e, wr + e * .8 + .003, wr + e * .8 + .003])
        if sleeve <= 1.0:                                                     # short sleeves stand off a little
            prof = ([-.4, .2, sleeve, 1.2], [up + e * .2, up + e * .8, up + e + .010, up + e + .012])

        def torso(p):
            c = cy(p[:, 1]); q = p[:, [0, 2]] - c
            th = np.arctan2(q[:, 0], q[:, 1]) % TAU
            y = np.clip(p[:, 1], ys[-1], ys[0])
            lim = np.minimum(y, arm - .085)
            return np.hypot(q[:, 0], q[:, 1]) - RI(np.stack([lim, th], 1)), th

        def tube(p):
            best = np.full(len(p), 9.0); along = np.zeros(len(p)); side = np.zeros(len(p))
            for s, (a, b_, c_) in J.items():
                k0, d0, _ = bone_param(p, a, b_)
                k1, d1, _ = bone_param(p, b_, c_)
                k = np.where(k0 < 1, k0, 1 + np.clip(k1, 0, 1.4))
                d = np.where(k0 < 1, d0, np.where(k1 < 0, np.linalg.norm(p - b_, axis=1), d1))
                d = d - np.interp(k, *prof)
                m = (p[:, 0] * s > 0) & (d < best)
                best = np.where(m, d, best); along = np.where(m, k, along); side = np.where(m, s, side)
            return best, along, side

        def field(p):
            dt, _ = torso(p)
            low = np.maximum(dt, p[:, 1] - (arm - .075))
            near = ease * (.30 + .45 * step01(top - .02, arm - .06, p[:, 1]))
            f = smin(L.sd(p) - near, low, .035)
            if sleeve > 0:
                da, k, _ = tube(p)
                da = np.maximum(da, (.02 - k) * .25)
                f = smin(f, da, .022)
            return f
        reach = (J[1][2][0] if sleeve > 1 else J[1][0][0] + (J[1][1][0] - J[1][0][0]) * (sleeve + .2)) + .07
        zs = L.p[:, 2]
        v, t = grid(field, (-reach, hem - .025, zs.min() - .07), (reach, top + .02, zs.max() + .07), .0095)
        dt, th = torso(v); da, k, side = tube(v)
        # where sleeve meets body: a seam from the shoulder point round the armpit
        a0 = np.array([J[1][0] if s >= 0 else J[-1][0] for s in side])
        ax = np.array([(J[1][1] - J[1][0]) if s >= 0 else (J[-1][1] - J[-1][0]) for s in side])
        ax = ax / np.linalg.norm(ax, axis=1, keepdims=True)
        plane = ((v - a0) * (ax * V(1, .55, 1))).sum(1) + .012
        armf = np.minimum(plane, dt - da * .6 - .004) if sleeve > 0 else np.full(len(v), -1.0)
        aw = step01(-.022, .022, armf)
        nz, nz2 = vnoise(self.seed), vnoise(self.seed + 7)
        y = v[:, 1]
        low = np.clip((chest - y) / max(chest - hem, .1), 0, 1)
        a = .0062 * low ** 1.2 * (.6 + .5 * nz2(v, 3.0)) * np.sin(th * 7 + 2.5 * nz(v, 2.2) + 1.2 * nz(v, 6.0) + y * 5)
        a += .0042 * np.exp(-((y - (hd[B.SPINE][1] - .02)) / .07) ** 2) * np.sin(y * 85 + 2.4 * nz2(v, 7.0) + np.sin(th * 2) * 2)
        pull = np.exp(-((y - (arm - .13)) / .075) ** 2) * np.abs(np.sin(th)) ** 2
        a += .0055 * pull * np.sin((y + np.abs(v[:, 0]) * 1.1) * 80 + 1.5 * nz(v, 9.0))
        a += .0022 * nz2(v, 14.0) * np.clip((arm - y) / .1, 0, 1)
        q = v - a0
        phi = np.arctan2((q * np.cross(ax, V(0, 0, 1))).sum(1), q[:, 2]) % TAU
        el_ = np.exp(-((k - 1.0) / .22) ** 2) if sleeve > 1 else 0
        s = .0045 * np.clip((k - .25) / .3, 0, 1) * np.sin(phi * 4 + 2 * nz(v, 8.0) + k * 3)
        s += .0050 * np.exp(-((k - .30) / .16) ** 2) * np.sin(k * 26 + 2 * nz2(v, 8.0) + phi)
        s += .0065 * el_ * np.sin(k * 30 + 2 * nz(v, 9.0) + phi)
        if sleeve > 1:
            s += .0045 * np.exp(-((k - sleeve + .18) / .16) ** 2) * np.sin(k * 40 + 2 * nz2(v, 9.0))
        d = (a * (1 - aw) + s * aw) * fold
        w = L.w_torso(v)
        if sleeve > 0:
            wa = np.where((v[:, 0] > 0)[:, None], L.w_arm[1](v), L.w_arm[-1](v))
            w = w * (1 - aw)[:, None] + wa * aw[:, None]
        # below the seat: the back hangs from the hips, the front lies on the thighs
        hip = hd[B.LUL][1]
        fr = step01(.03, -.03, v[:, 2] - hd[B.LUL][2])
        g = np.clip((hip + .02 - y) / .30, 0, 1) * (1 - fr) + fr * 1.34 * np.clip((hip + .03 - y) / .13, 0, 1)
        x = step01(-.10, .10, v[:, 0])
        w2 = np.zeros_like(w); w2[:, B.HIPS] = 1 - .72 * g; w2[:, B.LUL] = .72 * g * x; w2[:, B.RUL] = .72 * g * (1 - x)
        m = np.clip((hip + .06 - y) / .08, 0, 1)[:, None]
        hang = w * (1 - m) + w2 * m
        # cuts, in the laid-out pose
        front = np.abs(th - math.pi)
        c0 = cy(np.full(1, hd[B.NECK][1]))[0]
        fr = np.clip(-(v[:, 2] - c0[1]) / .075, -1, 1)
        nk = top - .016 - .020 * np.clip(fr, 0, 1) ** 1.5
        if not scoop:                                         # at the back it goes up under the collar
            nk = nk + .016 * step01(0, -.6, fr)
        if scoop:
            u = np.clip(1 - (np.abs(v[:, 0]) / (.055 + scoop * .55)) ** 2.2, 0, 1)
            nk = nk - scoop * np.where(fr > 0, u, .25 * u)
        cuts = [v[:, 1] - hem, np.where(np.abs(v[:, 0]) < .13, nk - v[:, 1], .05)]
        if sleeve > 0:
            cuts.append(np.where(aw > .5, (sleeve - k) * .26, .05))
        else:                                                                 # sleeveless: cut at the shoulder seam
            cuts.append(np.minimum(.05, -.010 - np.minimum(plane, dt - da * .6 - .004)))
        if gap:
            open_ = gap * .17 * (1 + .30 * np.clip((chest + .06 - y) / .4, -.8, 1))
            cuts.append(np.where((fr > 0) & (aw < .5), np.abs(v[:, 0]) - open_, .05))
        if getattr(self, "slit_y", None):
            sd = np.abs(front - math.pi / 2)
            cuts.append(np.where(y < self.slit_y, sd * .2 - .026 * np.clip((self.slit_y - y) / .25, 0, 1), .05))
        self._uvk = np.array([.17, .17]) / .45
        shade = .94 + .10 * np.clip((y - hem) / .5, 0, 1)
        # the wrap test wants whole turns, so sleeves keep their seam on the inside
        self.cover = None if hem > hd[B.HIPS][1] + .06 else hem
        q, n = self._cloth_two(mat, v, t, d, hang, armf, th - math.pi, -y, phi, k, cuts, col, shade)
        self.set_front(q, n)
        if collar:
            self.collar(col, gap)
        if placket and not gap:
            self.strip_front(np.asarray(col) * .98, .013, hem + .012, top - .035)
            for yy in np.arange(hem + .06, top - .06, .088):
                p = self.on_front(0, yy, .001)
                self.prim("cloth", self.torso_w, lambda m: m.blob(p, (.010, .010, .005), np.asarray(col) * .62, 4))
        if pocket:
            c = np.asarray(col); y0 = chest - .015
            g = [[self.on_front(x, yy, .003) for x in np.linspace(-.105, -.040, 7)] for yy in np.linspace(y0 - .075, y0, 6)]
            self.patch(g, c * 1.0, c * .84)

    def _cloth_two(self, mat, v, t, d, w, armf, th, my, phi, k, cuts, col, shade):
        """Body and sleeves as two charts, each with its own cloth direction."""
        q = []
        self._uvk = np.array([.17, 1.0]) / .45
        a = self.cloth(mat, v, t, d, w, [(-armf, np.stack([th, my], 1))], cuts, col, seam=armf, shade=shade)
        q.append(a); self.shell.pop()
        if (armf > 0).any():
            self._uvk = np.array([.055, 1.0]) / .45
            b = self.cloth(mat, v, t, d, w, [(armf, np.stack([phi - math.pi, k * .26], 1))], cuts, col, seam=armf, shade=shade)
            self.shell.pop(); q.append(b)
        n = np.vstack([x[1] for x in q]); p = np.vstack([x[0] for x in q])
        self.shell.append((p, n))
        return p, n

    # ------------------------------------------------------------ trousers
    def trousers(self, col, hem=.09, ease=.016, knee=.074, foot=.074, mat="cloth", cuff=0.0, waist=None, fold=1.0, crease=False, stack=1.0):
        L, hd, b = self.lay, self.hd, self.b
        waist = waist or hd[B.HIPS][1] + .10
        cover = getattr(self, "cover", None)
        crotch = b.v[(np.abs(b.v[:, 0]) < .012) & np.isin(b.dom, [B.HIPS, B.LUL, B.RUL])][:, 1].min()
        if cover:                                       # no cloth far above the hem of an untucked top
            waist = min(waist, max(cover + .030, crotch + .07)) if cover < crotch else min(waist, cover + .030)
        J = {1: (L.hd[B.LUL], L.hd[B.LLL], L.hd[B.LF]), -1: (L.hd[B.RUL], L.hd[B.RLL], L.hd[B.RF])}
        kn = hd[B.LLL][1]
        ys, cs, R = self.torso_field(crotch - .02, waist + .03, .0125, ease * .8, .30)
        RI = RegularGridInterpolator((ys[::-1], np.linspace(0, TAU, R.shape[1] + 1)), np.hstack([R, R[:, :1]])[::-1], bounds_error=False, fill_value=None)
        end = 1 + (kn - hem) / (kn - hd[B.LF][1])

        def legs(p):
            best = np.full(len(p), 9.0); along = np.zeros(len(p)); side = np.sign(p[:, 0]) + (p[:, 0] == 0)
            ph = np.zeros(len(p))
            for s, (a, m_, c_) in J.items():
                k0, d0, _ = bone_param(p, a, m_); k1, d1, _ = bone_param(p, m_, c_)
                k = np.where(k0 < 1, k0, 1 + np.maximum(k1, 0))
                d = np.where(k0 < 1, d0, np.where(k1 < 0, np.linalg.norm(p - m_, axis=1), d1))
                want = np.interp(k, [.15, .45, 1.0, end], [.060, .086 * .5 + knee * .5, knee, foot])
                m = side == s
                best = np.where(m, d - want, best); along = np.where(m, k, along)
                mid = np.where((k0 < 1)[:, None], a + k0[:, None] * (m_ - a), m_ + k1[:, None] * (c_ - m_))
                ph = np.where(m, np.arctan2(p[:, 0] - mid[:, 0], p[:, 2] - mid[:, 2]), ph)
            return best, along, side, ph

        def field(p):
            y = np.clip(p[:, 1], ys[-1], ys[0])
            q = p[:, [0, 2]] - np.stack([np.interp(y, ys[::-1], cs[::-1, i]) for i in range(2)], 1)
            seat = np.hypot(q[:, 0], q[:, 1]) - RI(np.stack([y, np.arctan2(q[:, 0], q[:, 1]) % TAU], 1))
            seat = np.maximum(seat, (crotch + .085) - p[:, 1])
            dl, k, _, _ = legs(p)
            dl = np.maximum(dl, (.10 - k) * .4)
            tuck = .016 * step01(cover - .025, cover - .005, p[:, 1]) if cover else 0      # flat under the top
            return smin(smin(L.sd(p) - ease * .75, seat, .030), dl, .030) + tuck
        x1 = np.abs(L.p[:, 0][L.p[:, 1] < crotch]).max() + .06
        zs = L.p[:, 2][L.p[:, 1] < waist]
        v, t = grid(field, (-max(x1, .26), hem - .03, zs.min() - .06), (max(x1, .26), waist + .02, zs.max() + .06), .0095)
        dl, k, side, ph = legs(v)
        nz, nz2 = vnoise(self.seed + 11), vnoise(self.seed + 13)
        y = v[:, 1]; back = .5 + .5 * np.cos(ph)
        a = .0050 * np.exp(-((y - kn) / .075) ** 2) * (.35 + back) * np.sin(y * 80 + 2.0 * nz(v, 7.0) + ph * side)
        a += .0050 * stack * np.exp(-((y - hem - .05) / .06) ** 2) * np.sin(y * 105 + 2.0 * nz2(v, 9.0) + 1.5 * np.sin(ph))
        a += .0050 * np.exp(-((y - crotch + .01) / .06) ** 2) * np.sin(y * 70 - np.abs(v[:, 0]) * 75 + nz(v, 8.0))
        a += .0028 * np.sin(ph * 4 + 1.4 * nz2(v, 4.0) + y * 3) * np.clip((kn + .1 - y) / .2, .3, 1)
        a *= fold * .75
        if cover:
            a *= 1 - step01(cover - .03, cover - .01, y)
        if crease:
            low = np.clip((crotch - .02 - y) / .1, 0, 1)
            a += .0045 * low * (np.exp(-(ph / .16) ** 2) + np.exp(-((np.abs(ph) - math.pi) / .16) ** 2))
        w = L.w_low(v)
        cutoff = [y - hem, waist - y]
        self._uvk = np.array([.095, 1.0]) / .45
        shade = np.where(y > crotch - .3, 1 - .10 * np.exp(-(v[:, 0] / .012) ** 2) * (y > crotch - .02), 1.0)     # fly and seat seam
        q, n = self.cloth(mat, v, t, a, w, [(None, np.stack([ph, -y], 1))], cutoff, col, shade=shade, inner=True, under=cover - .012 if cover else None)
        if cuff:
            G = a + .006
            self.cloth(mat, v, t, G, w, [(None, np.stack([ph, -y], 1))], [y - hem + .004, hem + cuff - y], np.clip(np.asarray(col) * 1.22 + .02, 0, 1.3))
        self.trouser_front = q, n

    # ------------------------------------------------------------ necks
    def neck_r(self):
        """Radius of the neck by height and direction, round a leaning axis."""
        if hasattr(self, "_neck"):
            return self._neck
        b, y0 = self.b, self.hd[B.NECK][1]
        ys = np.arange(-.06, .075, .009)
        cs, rs = [], []
        th = np.linspace(-math.pi, math.pi, 49)
        for d in ys:
            m = np.isin(b.pd, [B.NECK, B.HEAD, B.CHEST, B.LSH, B.RSH]) & (np.abs(b.pv[:, 1] - y0 - d) < .008)
            q = b.pv[m][:, [0, 2]]
            q = q[np.abs(q[:, 0]) < .070]
            c = V(0, np.median(q[:, 1]))
            cs.append(c); rs.append(q)
        up = ys > .010
        k = np.polyfit(ys[up & (ys < .05)], [(q[:, 1].min() + q[:, 1].max()) / 2 for q, u in zip(rs, up & (ys < .05)) if u], 1)
        axis = lambda d: k[1] + k[0] * np.clip(d, -.03, .06)
        R = []
        for d, q in zip(ys, rs):
            R.append(np.minimum(B.hull_r(q - V(0, axis(d)), th), .078))
        R = gaussian_filter(np.array(R), (1.0, 1.0), mode=("nearest", "wrap"))
        f = RegularGridInterpolator((ys, th), R, bounds_error=False, fill_value=None)
        self._neck = lambda d, t: f(np.stack([np.clip(d, ys[0], ys[-1]), (t + math.pi) % TAU - math.pi], -1)), axis
        return self._neck

    def ring_band(self, rows, th, dip, push=()):
        """Rows of (height, off the neck) round the neck; `dip` lowers the
        front, rows in `push` are kept clear of the shirt."""
        r, axis = self.neck_r()
        y0 = self.hd[B.NECK][1]
        tree = None
        b = self.b
        m = np.isin(b.dom, [B.NECK, B.HEAD, B.CHEST, B.LSH, B.RSH]) & (np.abs(b.v[:, 1] - y0) < .09)
        sv0, sn0 = b.v[m], b.n[m]; skin = cKDTree(sv0)
        G = []
        for i, (dy, off) in enumerate(rows):
            d = np.full_like(th, dy) + dip(th)
            rr = r(d, th) + off
            z = axis(d)
            p = np.stack([rr * np.sin(th), y0 + d, z + rr * np.cos(th)], 1)
            for _ in range(3):                                # never into the nape or the slope of the shoulders
                dd, k = skin.query(p, k=5)
                h = np.einsum("nkd,nkd->nk", p[:, None] - sv0[k], sn0[k]).mean(1)
                p = p + sn0[k].mean(1) * np.maximum(max(off, .003) - h, 0)[:, None]
            if i in push:
                if tree is None:
                    sv = np.vstack([a for a, _ in self.shell[1:]]); sn = np.vstack([b for _, b in self.shell[1:]]); tree = cKDTree(sv)
                for _ in range(2):
                    dd, k = tree.query(p, k=4)
                    h = np.einsum("nkd,nkd->nk", p[:, None] - sv[k], sn[k]).mean(1)
                    p = p + sn[k].mean(1) * np.maximum(push[i] - h, 0)[:, None]
            G.append(p)
        return np.array(G)

    def collar(self, col, gap):
        open_ = .20 if not gap else .60
        th = np.linspace(-(math.pi - open_), math.pi - open_, 44)
        a = np.abs(th) / math.pi
        tip = a ** 7
        dip = lambda t: .012 - .044 * (np.abs(t) / math.pi) ** 1.7
        rows = [(-.012, .004), (.018, .0035), (.024, .0055), (.020, .0095), (.002, .0155), (-.014, .021)]
        g = self.ring_band(rows, th, dip, {4: .004, 5: .0045})
        g[5] += np.stack([np.sign(th) * -.004 * tip, -.026 * tip, -.006 * tip], 1)
        g[4] += np.stack([np.zeros_like(th), -.010 * tip, -.002 * tip], 1)
        if gap:
            g[:, :, 0] += np.sign(th) * .010 * tip
        from paintkit import grid_tris
        v = g.reshape(-1, 3); t = grid_tris(len(rows), len(th))
        cc = np.repeat(np.array([.70, .88, 1.10, 1.08, 1.0, .84])[:, None], len(th), 1)
        cc[:, [0, -1]] *= .86
        cc = cc.reshape(-1, 1) * np.asarray(col)
        n = smooth_normals(v, t)
        ctr = v.mean(0)
        if (n[len(th) * 4:] * (v[len(th) * 4:] - ctr)).sum() < 0:
            t = t[:, [0, 2, 1]]; n = -n
        w = self.torso_w(v)
        self.add("cloth", v, t, v[:, :2] / .45, cc, w, n)
        self.add("cloth", v - n * .0015, t[:, [0, 2, 1]], v[:, :2] / .45, cc * .86, w, -n)
        self.shell.append((v, n))

    def neckband(self, scoop, w, tall=0.0, col=np.ones(3)):
        if tall:
            th = np.linspace(-(math.pi - .06), math.pi - .06, 44)
            dip = lambda t: .010 - .034 * (np.abs(t) / math.pi) ** 1.7
            rows = [(-.012, .005), (.0, .006), (tall + w - .002, .0055), (tall + w, .0035), (tall + w - .003, .002), (.0, .001)]
        else:
            th = np.linspace(-math.pi, math.pi, 48)
            dip = lambda t: .004 - (.030 + scoop) * (np.abs(t) / math.pi) ** 1.8
            rows = [(-.016, .010), (-.010, .0105), (.0, .008), (.002, .005), (-.006, .002)]
        g = self.ring_band(rows, th, dip, {0: .002, 1: .003} if not tall else {0: .002})
        c4 = np.interp(np.arange(len(rows)), [0, 1, 2, len(rows) - 1], [.80, 1.0, 1.08, .55])[:, None]
        self.prim("cloth", self.torso_w, lambda m: m.loft(g, c4 * np.asarray(col), uvm=.45))
