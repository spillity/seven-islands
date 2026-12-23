"""Hair, beards, brows and moustaches. Hair is a solid grown off the skull,
thin at the hairline and thick on top, unioned with locks, buns and braids,
then meshed in one piece."""
import math

import numpy as np
from scipy.interpolate import LinearNDInterpolator, NearestNDInterpolator, PchipInterpolator
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

import body as B
from cast import vnoise
from paintkit import V, basis, smooth_normals, unit
from tailor import TAU, grid, smin, step01

W1 = np.ones(3)
FEMALE = ("braid", "bun", "pony", "loose", "bob")


def balls(C, r):
    """Solid of many overlapping balls: tubes, strands, buns."""
    tree = cKDTree(C); r = np.broadcast_to(r, (len(C),))

    def f(p):
        d, i = tree.query(p, k=min(6, len(C)))
        return (d - r[i]).min(1)
    return f


class Barber:
    """Mixed into dress.Dressed."""

    def skull(self):
        if not hasattr(self, "_skull"):
            b = self.b
            m = np.isin(b.dom, [B.HEAD, B.NECK])
            tt = b.t[m[b.t].all(1)]
            v, (n,), t = B.subdivide(b.v, [b.n], tt, 1, 0)
            use = np.unique(t)
            n = n[use] / np.maximum(np.linalg.norm(n[use], axis=1, keepdims=True), 1e-9)
            v = v[use]
            hv = b.v[b.dom == B.HEAD]
            z0, z1 = hv[:, 2].min(), hv[:, 2].max()
            self._skull = dict(v=v, n=n, tree=cKDTree(v), top=hv[:, 1].max(), zc=(z0 + z1) / 2, zh=(z1 - z0) / 2, wide=np.percentile(np.abs(hv[(np.abs(hv[:, 1] - self.eye_y - .04) < .01)][:, 0]), 98))
        return self._skull

    def near_skull(self, p):
        """Skull point under p, its normal and p's height above it."""
        s = self.skull()
        d, i = s["tree"].query(p, k=5)
        w = 1 / (d + .002) ** 2; w /= w.sum(1, keepdims=True)
        q = np.einsum("nk,nkd->nd", w, s["v"][i]); n = np.einsum("nk,nkd->nd", w, s["n"][i])
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        h = np.einsum("nk,nkd,nkd->n", w, p[:, None] - s["v"][i], s["n"][i])
        far = d[:, 0] > .02
        return q, n, np.where(far, np.sign(h) * d[:, 0], h)

    # ------------------------------------------------------------ where hair grows
    def hairline(self, v, style):
        """Signed field on the head, > 0 where hair grows."""
        sk = self.skull(); ey = self.eye_y; s = self.s
        fem = style in FEMALE
        fz = (sk["zc"] - v[:, 2]) / sk["zh"]                        # 1 forehead .. -1 back
        ax = np.abs(v[:, 0]) / sk["wide"]
        nz = vnoise(self.seed + 31)
        wob = .0022 * nz(v, 60.0)
        # a curve round the head: forehead, temple corner, over the ear, nape
        fore = ey + (.074 if fem else s.get("forehead", .064))
        rec = s.get("recede", .0 if fem else .008)
        front = fore - (.052 * step01(.10, 1.10, ax) if fem else .004 * ax ** 2 - rec * np.exp(-((ax - .62) / .22) ** 2))
        ear = ey + (.004 if fem else .018)
        nape = self.hd[B.HEAD][1] - (.018 if fem else -.006)
        a, bk = step01(.62, .30, fz), step01(-.18, -.62, fz)
        line = front * (1 - a) + ear * a
        line = line * (1 - bk) + nape * bk
        if not fem:                                                 # sideburns, in front of the ear
            line = line - s.get("burn", .030) * np.exp(-((fz - .10) / .085) ** 2) * step01(.70, .85, ax)
        f = v[:, 1] - line + wob
        e = np.sqrt(((fz + .16) / .26) ** 2 + ((v[:, 1] - ey + .022) / .040) ** 2) - 1        # the ear itself
        f = np.where((ax > .86) & (fz < .10), np.minimum(f, e * .03), f)
        if style == "fringe":                                       # bald on top
            f = np.minimum(f, ey + .056 + .020 * np.clip(-fz, 0, 1) - v[:, 1] + wob)
            f = np.where(fz > .34, -.02, f)
        return f, fz, ax

    def scalp_shade(self, v, style):
        """How dark the skin is with hair roots, 0..1."""
        if style == "none":
            return np.zeros(len(v))
        f, fz, ax = self.hairline(v, style)
        nz = vnoise(self.seed + 32)
        return step01(-.0075, .004, f + .0018 * nz(v, 170.0)) * np.where(f > .001, 1.0, .75)

    def hair_cap(self, style):
        sk, s = self.skull(), self.s
        ey, top, zc, zh = self.eye_y, sk["top"], sk["zc"], sk["zh"]
        fem = style in FEMALE
        vol = s.get("volume", .010)
        nz, nz2 = vnoise(self.seed + 40), vnoise(self.seed + 41)
        part = s.get("part", .0 if fem else .030)

        def lay(v, fz):
            """Which way the hair is combed: a coordinate across the strands."""
            ax = np.abs(v[:, 0])
            if style == "quiff":
                return v[:, 0] * 1.0 + .010 * nz(v, 14.0) - .25 * (v[:, 1] - ey) * np.sign(v[:, 0])
            if style in ("side", "fringe"):
                up = step01(ey + .045, ey + .085, v[:, 1])
                return (v[:, 2] * .9 + .35 * v[:, 0]) * up + (v[:, 1] * .8 + v[:, 2] * .5) * (1 - up) + .004 * nz(v, 14.0)
            if fem:
                return np.arctan2(v[:, 1] - ey + .055, v[:, 2] - zc - .085) * .085 + .15 * ax + .004 * nz(v, 14.0)
            return v[:, 0] * .8 + v[:, 1] * .5 + .012 * nz(v, 26.0)

        def thick(q, f, fz):
            h = np.clip((q[:, 1] - ey) / (top - ey), 0, 1)
            g = .0014 + step01(0, .030 if not fem else .018, f) * (.0050 + vol * h ** 1.2)
            if style == "quiff":
                g = g + .013 * step01(.10, .85, fz) * step01(.45, .8, h) + .003 * nz(q, 40.0) * h
            if style == "side":                                     # swept from the parting
                d = q[:, 0] - part
                g = g + (vol * .55 * np.exp(-((d + .030) / .045) ** 2) - .006 * np.exp(-(d / .005) ** 2) * step01(-.1, .3, fz)) * step01(.55, .85, h)
            if fem:                                                 # a parting down the middle
                g = g - .0045 * np.exp(-(q[:, 0] / .0045) ** 2) * step01(-.35, .0, fz)
                g = g + .006 * step01(.15, -.5, fz) * h
            return g * (1 + .06 * nz(q, 30.0)) + (.0011 if fem else .0013) * np.sin(lay(q, fz) * (520 if fem else 620) + 2 * nz2(q, 18.0)) * step01(0, .012, f)

        extra = self.locks(style, part) if not fem else self.gathered(style)

        def field(p):
            q, n, h = self.near_skull(p)
            f, fz, ax = self.hairline(q, style)
            g = np.maximum(thick(q, np.maximum(f, 0), fz), .0006)
            d = h - np.where(f > 0, g, np.maximum(g + f / .0035 * (g + .002), -.004))      # a wall down to the skin at the hairline
            d = np.where(np.abs(h) > .06, np.abs(h), d)
            if extra is not None:
                d = smin(d, extra(p), .004)
            return d
        lo = V(-.115, self.hd[B.NECK][1] + (.02 if fem else .045), zc - zh - .045); hi = V(.115, top + .050, zc + zh + (.085 if fem else .040))
        v, t = grid(field, lo, hi, .0031)
        q, n, h = self.near_skull(v)
        f, fz, ax = self.hairline(q, style)
        keep = np.where(h > .009, .02, np.where(h > .0002, f + .0035, f))
        if extra is not None:
            keep = np.maximum(keep, .004 - extra(v))
        col = np.asarray(s.get("hair", W1))
        y = lay(np.where((h > .035)[:, None], v, q), fz)
        streak = .84 + .20 * np.sin(y * 620 + 2 * nz2(q, 18.0)) + .16 * np.sin(y * 1500 + 3 * nz(q, 30.0)) + .10 * nz(v, 25.0)
        streak *= .72 + .28 * step01(0, .02, np.maximum(keep, 0))
        nn = smooth_normals(v, t)
        streak *= 1 + .35 * np.clip(nn[:, 1], 0, 1) ** 2                            # the crown catches the sky
        v, (cc, w, k), t = B.clip(v, [col * streak[:, None], self.hair_bones(v), keep], t, keep)
        self.edged("hair", v, t, cc, w, k)
        if style in ("braid", "pony"):
            self.tail(style, col)
        elif style in ("loose", "bob"):
            self.loose_hair(col, self.scalp_pts(style), ey, zc, .23 if style == "loose" else .055)

    def edged(self, mat, v, t, c, w, k, rim=.016):
        """Add a shell with an inside along its cut edge (k: distance to it),
        so nobody looks through between hair and skin."""
        n = smooth_normals(v, t)
        self.add(mat, v, t, None, c, w, n)
        near = (k[t] < rim).any(1)
        use, inv = np.unique(t[near], return_inverse=True)
        w = np.broadcast_to(w, (len(v),) + np.shape(w)[1:]) if np.ndim(w) else w
        self.add(mat, v[use] - n[use] * .0006, inv.reshape(-1, 3)[:, [0, 2, 1]], None, c[use] * .6, w[use] if np.ndim(w) else w, -n[use])

    def scalp_pts(self, style):
        sk = self.skull()
        f, fz, _ = self.hairline(sk["v"], style)
        return (sk["v"] + sk["n"] * .010)[f > 0]

    def hair_bones(self, v):
        w = np.zeros((len(v), 20)); w[:, B.HEAD] = 1
        return w

    def locks(self, style, part):
        """Combed clumps that break the outline."""
        n = self.s.get("locks", 0)
        if not n:
            return None
        sk = self.skull(); rng = np.random.default_rng(self.seed + 70)
        ey, top = self.eye_y, sk["top"]
        f, fz, _ = self.hairline(sk["v"], style)
        h = (sk["v"][:, 1] - ey) / (top - ey)
        vol = self.s.get("volume", .010)
        cand = np.where((f > .004) & ((h > .66) & (fz > -.25) | (fz > .45)))[0]
        C, R = [], []
        for i in rng.choice(cand, n):
            q = sk["v"][i] + sk["n"][i] * (.004 + vol * .8 * np.clip(h[i], 0, 1))
            sd = 1 if q[0] > part * -1 else -1
            if style == "quiff":
                flow = unit(V(.35 * sd, .75, -.55)) if fz[i] > .35 else unit(V(.4 * sd, .30, .8))
            else:
                flow = unit(V(-.8 * sd, .15, .35))
            L = (.022 + .016 * rng.random()) * (1.25 if style == "quiff" else .8)
            r = .0052 + .0026 * rng.random()
            for u in np.linspace(0, 1, 9):
                C.append(q.copy()); R.append(r * np.interp(u, [0, .3, .7, 1], [.8, 1, .8, .22]))
                q = q + flow * L / 8
                k = sk["tree"].query(q)[1]
                lift = (q - sk["v"][k]) @ sk["n"][k]
                want = .006 + vol * .9
                q = q + sk["n"][k] * np.clip(want - lift, -.002, .002)
                flow = unit(flow + (V(.10 * sd, -.10, .24) if style == "quiff" else V(-.03 * sd, -.10, .05)) + rng.normal(0, .05, 3))
        return balls(np.array(C), np.array(R))

    def nape(self):
        sk = self.skull()
        return V(0, self.hd[B.HEAD][1] + .022, sk["zc"] + sk["zh"] - .004)

    def gathered(self, style):
        """Bun, or the hair drawn together where a braid or tail begins."""
        o = self.nape()
        if style == "bun":
            o = o + V(0, .014, .026)
            C, R = [], []
            for k in range(3):                                      # coiled round on itself
                for a in np.linspace(0, TAU, 40):
                    rr = .021 - .006 * k
                    C.append(o + V(math.cos(a) * rr * 1.1, math.sin(a) * rr, .004 + .009 * k + .003 * math.sin(a * 2))); R.append(.0165 - .001 * k)
            return balls(np.array(C), np.array(R))
        if style in ("braid", "pony"):
            if style == "pony":
                o = o + V(0, .040, .004)
            return balls(np.array([o + V(0, -.006 * k, .004 * k) for k in range(4)]), np.array([.024, .023, .021, .020]))
        return None

    def tail(self, style, col):
        """Braid or ponytail, hanging down the back or over a shoulder."""
        hd = self.hd; side = self.s.get("braid_side", 1); o = self.nape()
        ch, nk = hd[B.CHEST][1], hd[B.NECK][1]
        if style == "pony":
            o = o + V(0, .040, .004)
            P = [o, o + V(0, -.005, .040), V(0, nk + .02, o[2] + .035), V(0, ch + .06, .125), V(0, ch - .02, .130)]
        elif self.s.get("braid_back"):
            P = [o, V(0, nk + .03, o[2] + .012), V(0, ch + .10, .125), V(0, ch - .05, .135), V(0, ch - .20, .13), V(0, ch - .33, .13)]
        else:
            P = [o, V(side * .040, nk + .045, o[2] - .002), V(side * .088, nk + .006, .045), V(side * .108, nk - .012, -.030), V(side * .112, ch + .05, -.10), V(side * .112, ch - .07, -.12), V(side * .110, ch - .20, -.12), V(side * .108, ch - .32, -.12)]
        c = PchipInterpolator(np.arange(len(P)), np.array(P))(np.linspace(0, len(P) - 1, 150))
        c = np.stack([gaussian_filter(c[:, k], 5, mode="nearest") for k in range(3)], 1)
        pts = np.vstack([a for a, _ in self.shell]); nor = np.vstack([b for _, b in self.shell]); tree = cKDTree(pts)
        for _ in range(4):                                          # lie on the clothes, not in them
            d, i = tree.query(c, k=6)
            n = nor[i].mean(1); h = np.einsum("nkd,nkd->nk", c[:, None] - pts[i], nor[i]).mean(1)
            low = step01(nk + .06, nk + .02, c[:, 1])
            c = c + n * (np.maximum(.021 - h, 0) * low)[:, None]
            c = np.stack([gaussian_filter(c[:, k], 3, mode="nearest") for k in range(3)], 1)
        s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
        c = np.stack([np.interp(np.arange(0, s[-1], .003), s, c[:, k]) for k in range(3)], 1)
        s = np.arange(len(c)) * .003; L = s[-1]
        dr = np.gradient(c, axis=0)
        C, R = [], []
        if style == "pony":
            r = np.interp(s, [0, .03, L * .6, L], [.014, .021, .018, .004])
            for i in range(len(c)):
                C.append(c[i]); R.append(r[i])
            C = np.array(C)
            f = balls(C, np.array(R))
        else:
            r = np.interp(s, [0, .04, L - .07, L - .055, L - .05, L - .03, L], [.017, .019, .0135, .0075, .0085, .012, .004])
            ph = s * 66
            for i in range(len(c)):
                bs = basis(dr[i], (0, 0, 1) if abs(unit(dr[i])[1]) > .7 else (0, 1, 0))
                tail = s[i] > L - .055
                for k in range(3):
                    a = ph[i] + k * TAU / 3
                    C.append(c[i] if tail else c[i] + bs[:, 0] * r[i] * .72 * math.sin(a) + bs[:, 1] * r[i] * .42 * math.sin(2 * a)); R.append(r[i] * (1.0 if tail else .62))
            C = np.array(C)
            f = balls(C, np.array(R))
        v, t = grid(f, C.min(0) - .03, C.max(0) + .03, .0036)
        n = smooth_normals(v, t)
        i = cKDTree(c).query(v)[1]
        out = np.linalg.norm(v - c[i], axis=1) / r[i]
        nz = vnoise(self.seed + 44)
        sh = (.62 + .42 * np.clip(out - .3, 0, 1)) * (1 + .22 * np.sin(v[:, 0] * 900 + v[:, 1] * 500 + 3 * nz(v, 40.0)))
        if style == "braid":                                        # the band near the end
            tie = np.abs(s[i] - (L - .055)) < .006
            sh = np.where(tie, 1.9, sh)
        self.add("hair", v, t, None, col * sh[:, None], self.torso_w_hair(v), n)

    # ------------------------------------------------------------ faces
    def beard_field(self, v):
        """> 0 where a full beard grows."""
        sk = self.skull(); ey = self.eye_y; lip = self.lip
        my = float(np.median(lip[:, 1])); mw = float(np.abs(lip[:, 0]).max())
        fz = (sk["zc"] - v[:, 2]) / sk["zh"]; ax = np.abs(v[:, 0])
        cheek = np.interp(fz, [0, .25, .60, .85, 1.1], [ey - .005, ey - .022, my + .012, my + .020, my + .020])
        f = np.minimum(cheek - v[:, 1], (fz - .02) * .09)
        f = np.minimum(f, v[:, 1] - (my - .078))
        mouth = (np.sqrt((v[:, 0] / (mw * .98)) ** 2 + ((v[:, 1] - my + .0005) / .0085) ** 2) - 1) * .012
        nose = np.where((ax < .017) & (v[:, 1] > my + .012), my + .017 - v[:, 1], .05)
        return np.minimum(np.minimum(f, mouth), nose) + .0012 * vnoise(self.seed + 33)(v, 120.0)

    def beard(self, full=1.0):
        nz, nz2 = vnoise(self.seed + 55), vnoise(self.seed + 56)
        my = float(np.median(self.lip[:, 1])); mz = float(self.lip[:, 2].min())
        sk = self.skull()

        def field(p):
            q, n, h = self.near_skull(p)
            f = self.beard_field(q)
            chin = step01(my - .012, my - .050, q[:, 1]) * step01(.45, .85, (sk["zc"] - q[:, 2]) / sk["zh"])
            g = .0022 + step01(0, .016, f) * (.0035 + .0035 * full + .013 * max(full - .7, 0) * chin)
            g = g * (1 + .10 * nz(q, 45.0)) + .0009 * np.sin(q[:, 0] * 650 + 3 * nz2(q, 25.0)) * step01(0, .01, f)
            d = h - np.where(f > -.004, g, -.004)
            return np.where(np.abs(h) > .045, np.abs(h), d)
        v, t = grid(field, V(-.10, my - .12, mz - .035), V(.10, self.eye_y + .01, sk["zc"] + .02), .0028)
        q, n, h = self.near_skull(v)
        f = self.beard_field(q)
        keep = np.where(h > -.001, f, -.01)
        v = v + V(0, -1, 0) * (.030 * max(full - .9, 0) * step01(my - .03, my - .07, v[:, 1]) * step01(.045, .0, np.abs(v[:, 0])))[:, None]
        sh = .80 + .22 * np.sin(q[:, 0] * 650 + 3 * nz2(q, 25.0)) + .12 * nz(q, 70.0)
        sh *= .70 + .30 * step01(0, .012, f)
        v, (cc, jw), t = B.clip(v, [W1 * sh[:, None], self.jaw_at(q)], t, keep)
        self._jaw = jw
        self.add("hair", v, t, None, cc, B.HEAD, smooth_normals(v, t))
        self._jaw = None

    def face_pt(self, x, y, off):
        """The skin's front at (x, y)."""
        if not hasattr(self, "_face"):
            b = self.b
            m = (b.dom == B.HEAD) & (b.n[:, 2] < .05) & (b.v[:, 2] < self.hd[B.HEAD][2] - .02)
            q = b.v[m]
            cell, i = np.unique(np.round(q[:, :2] / .0012).astype(int), axis=0, return_inverse=True)       # front-most of what overlaps
            z = np.full(len(cell), 9.0); np.minimum.at(z, i.reshape(-1), q[:, 2])
            q = q[np.abs(q[:, 2] - z[i.reshape(-1)]) < .0008]
            self._face = LinearNDInterpolator(q[:, :2], q[:, 2]), NearestNDInterpolator(q[:, :2], q[:, 2])
        z = float(self._face[0](x, y))
        return V(x, y, (z if z == z else float(self._face[1](x, y))) - off)

    def crown(self, off, low, dome, paint, tilt=0.0):
        """A soft cap grown off the skull: `off` clear of it, raised by `dome`
        on top, cut at height `low`. paint(angle, height over the edge)."""
        sk = self.skull(); ey, top = self.eye_y, sk["top"]
        off = off + self.s.get("volume", .010)

        def field(p):
            q, n, h = self.near_skull(p)
            d = h - off - dome * step01(.45, 1.0, (q[:, 1] - ey) / (top - ey))
            return np.where(np.abs(h) > .05, np.abs(h), d)
        v, t = grid(field, V(-.115, low - .035, sk["zc"] - sk["zh"] - .04), V(.115, top + .045, sk["zc"] + sk["zh"] + .04), .0040)
        keep = v[:, 1] - low + tilt * (v[:, 2] - sk["zc"]) / sk["zh"]
        q, n, h = self.near_skull(v)
        a = np.arctan2(v[:, 0], v[:, 2] - sk["zc"])
        c = W1 * paint(a, keep)[:, None]
        v, (c, uv), t = B.clip(v, [c, np.stack([a * .09, -v[:, 1]], 1) / .45], t, np.where(h > 0, keep, -.01))
        self.add("cloth", v, t, uv, c, B.HEAD, smooth_normals(v, t))

    def skullcap(self):
        """Crocheted cap: close round the head, a soft flat crown."""
        sk = self.skull(); ey, top = self.eye_y, sk["top"]
        off = .0105 + self.s.get("volume", .010)
        nz = vnoise(self.seed + 60)

        def field(p):
            q, n, h = self.near_skull(p)
            d = h - off - .010 * step01(.45, 1.0, (q[:, 1] - ey) / (top - ey))
            return np.where(np.abs(h) > .05, np.abs(h), d)
        v, t = grid(field, V(-.115, ey + .035, sk["zc"] - sk["zh"] - .04), V(.115, top + .035, sk["zc"] + sk["zh"] + .04), .0040)
        low = ey + .060 - .020 * (v[:, 2] - sk["zc"]) / sk["zh"]
        keep = v[:, 1] - low
        a = np.arctan2(v[:, 0], v[:, 2] - sk["zc"])
        knit = 1 + .10 * np.sin(a * 44) * np.sin(v[:, 1] * 520) + .04 * nz(v, 60.0)
        knit *= np.where(np.abs(keep - .022) < .0016, .72, 1.0) * np.where(keep < .003, .75, 1.0)
        v, (c, uv), t = B.clip(v, [W1 * knit[:, None], np.stack([a * .09, -v[:, 1]], 1) / .45], t, keep)
        self.add("cloth", v, t, uv, c, B.HEAD, smooth_normals(v, t))

    def strip(self, xs, ys, hs, lift, col, mat="brow", rows=5):
        """A tuft lying on the face: centre line, height and thickness."""
        g, c = [], []
        for u in np.linspace(-1, 1, rows):
            for x, y, h, l in zip(xs, ys, hs, lift):
                p = self.face_pt(x, y + u * h * .5, 0)
                p[2] -= .0006 + (.0010 + l) * (1 - u * u) ** .6
                g.append(p); c.append(1.05 + .35 * math.sin(x * 1500 + u * 1.5) + .12 * u)
        g = np.array(g); k = len(xs)
        from paintkit import grid_tris
        t = grid_tris(rows, k)
        n = smooth_normals(g, t)
        if n[:, 2].sum() > 0:
            t = t[:, [0, 2, 1]]; n = -n
        self.add(mat, g, t, None, np.asarray(col) * np.array(c)[:, None], B.HEAD, n)

    def brows(self):
        fem = self.s.get("body", "male").startswith("female")
        k = self.s.get("brow", 1.0) * (.66 if fem else .86)
        b = self.b
        for e in self.eye:
            sx = np.sign(e[0])
            m = (self.browm > .30) & (b.v[:, 0] * sx > .004)
            q = b.v[m]; ax = np.abs(q[:, 0])
            x = np.linspace(np.percentile(ax, 3) - .001, np.percentile(ax, 97), 11)
            fit = np.polyfit(ax, q[:, 1], 2)
            u = np.linspace(0, 1, 11)
            y = np.polyval(fit, x) - .0030 + self.s.get("brow_in", -.0022) * (1 - u) ** 2
            h = np.interp(u, [0, .12, .5, .8, 1], [.0040, .0074, .0070, .0046, .0010]) * k
            self.strip(sx * x, y, h, np.interp(u, [0, .15, .7, 1], [.0004, .0016, .0014, .0002]), W1)

    def moustache(self, k):
        lip = self.lip
        top = lip[:, 1].max(); w = np.abs(lip[:, 0]).max()
        u = np.linspace(-1, 1, 19); a = np.abs(u)
        # clipped, bushy, turned up or drooping: each man his own
        wide, turn, full = ((1.0, 0, 1.0), (.84, 0, 1.25), (1.10, .0050, .90), (1.02, -.0060, 1.15), (.92, -.0020, .85))[self.seed % 5]
        x = u * w * (1.06 + .20 * min(k, 1.4)) * wide
        h = full * (.0046 + .0040 * k) * np.interp(a, [0, .08, .3, .75, 1], [.62, .86, 1.0, .68, .10])
        y = top + .0012 + h * .5 - np.interp(a, [0, .5, .8, 1], [0, .0003, .0018, .0050 + .002 * k]) + turn * a ** 3
        self.strip(x, y, h, .0012 + .0030 * k * np.interp(a, [0, .06, .3, .8, 1], [.45, .8, 1, .6, .05]), W1, rows=7)
