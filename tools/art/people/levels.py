"""Lighter copies of a finished person for the crowd: what nobody can see is
dropped, each piece is simplified with its seams closed, and the paint, folds'
light, skin weights and cloth pattern are copied back from the full model."""
import math

import fast_simplification
import numpy as np
from scipy.spatial import cKDTree

import body as B
from paintkit import smooth_normals

SKIN, HAIR, LEATHER, EYE, METAL, BROW, STRAP = 3, 4, 5, 6, 7, 8, 9
# share of the triangles per square root of area, by kind
SHARE = {SKIN: 1.0, HAIR: .8, LEATHER: .62, EYE: .9, METAL: .5, BROW: 1.2, STRAP: .7}


def weld(v, t):
    key, inv = np.unique(np.round(v * 5000).astype(int), axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    p = np.zeros((len(key), 3)); p[inv] = v
    t = inv[t]
    return p, t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 2] != t[:, 0])]


def areas(v, t):
    return .5 * np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1)


def shrink(v, t, n):
    if len(t) <= n:
        return v, t
    q, f = fast_simplification.simplify(v.astype(np.float32), t.astype(np.int32), target_count=max(int(n), 4), agg=4)
    return np.asarray(q, float), np.asarray(f, int)


def wider(t, m, n, rings):
    """A choice of triangles grown over its edge, so pieces overlap."""
    for _ in range(rings):
        on = np.zeros(n, bool); on[t[m]] = True
        m = on[t].any(1)
    return m


class Part:
    def __init__(self, kind, slot, v, n, uv, c, jaw, bones, weights, t, period):
        self.kind, self.slot, self.period = kind, slot, period
        self.v, self.n, self.uv, self.t = v, n, uv, t
        w = np.zeros((len(v), 20)); np.put_along_axis(w, bones, weights, 1)
        self.w = w
        self.rest = np.hstack([c, jaw[:, None], w])
        self.tree = cKDTree(v)

    def back(self, p, t):
        """Everything but the shape, from the full model."""
        n0 = smooth_normals(p, t)
        d, i = self.tree.query(p, k=min(10, len(self.v)))
        d, i = d.reshape(len(p), -1), i.reshape(len(p), -1)
        face = np.einsum("nd,nkd->nk", n0, self.n[i])
        cost = d + .02 * (1 - face)
        w = 1 / (cost + .002) ** 2 * (cost < cost.min(1, keepdims=True) + .012); w /= w.sum(1, keepdims=True)
        n = np.einsum("nk,nkd->nd", w, self.n[i]); L = np.linalg.norm(n, axis=1, keepdims=True)
        n = np.where(L > .3, n / np.maximum(L, 1e-9), n0)
        r = self.rest[i[np.arange(len(p)), cost.argmin(1)]] if self.kind == EYE else np.einsum("nk,nkd->nd", w, self.rest[i])
        if self.kind != EYE:                                  # the two lips never share their pull
            r[:, 3] = self.rest[i[np.arange(len(p)), cost.argmin(1)], 3]
        uv = self.uv[i[np.arange(len(p)), cost.argmin(1)]]
        if self.kind == EYE:
            uv = np.einsum("nk,nkd->nd", w, self.uv[i])
        if self.period.any():                                 # close the pattern across the seam
            u = uv[t][..., 0]; turn = np.maximum(self.period[i[:, 0]], 1e-6)[t[:, 0]]
            for k in (1, 2):
                off = np.where(turn > .1, np.round((u[:, k] - u[:, 0]) / turn), 0)
                bad = np.nonzero(off)[0]
                if len(bad):
                    j = np.arange(len(bad)) + len(p); s = t[bad, k]
                    t = t.copy(); t[bad, k] = j
                    e = uv[s].copy(); e[:, 0] -= off[bad] * turn[bad]
                    p, n, r, uv = np.vstack([p, p[s]]), np.vstack([n, n[s]]), np.vstack([r, r[s]]), np.vstack([uv, e])
        return p, n, uv, r, t


def seen(lay, parts, rays=14, dist=.55):
    """Per triangle of each (v, t, w): how open it is with the arms held out."""
    import bpy  # noqa: F401
    from mathutils.bvhtree import BVHTree
    V_, T_, base = [], [], 0
    for v, t, w in parts:
        V_.append(lay.out(v, w)); T_.append(t + base); base += len(v)
    P, T = np.vstack(V_), np.vstack(T_)
    tree = BVHTree.FromPolygons(P.tolist(), T.tolist())
    rng = np.random.default_rng(3)
    d = rng.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
    c = P[T].mean(1)
    n = -np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    o = np.zeros(len(T))
    for i in range(len(T)):
        s = np.sign(d @ n[i]); p = (c[i] + n[i] * .0012).tolist()
        for r, q in zip(d, s):
            if tree.ray_cast(p, (r * q).tolist(), dist)[0] is None:
                o[i] += 1
    o /= rays
    out, k = [], 0
    for _, t, _ in parts:
        out.append(o[k:k + len(t)]); k += len(t)
    return out


def lighter(lay, parts, budgets, small):
    """[[(part, v, n, uv, rest, t)] per budget], coarser and coarser. The first
    is still for people who talk: it keeps the mouth and what is inside it."""
    pre = []
    total = sum(len(p.t) for p in parts)
    first = budgets[0] * 3.2
    for p in parts:
        v, t = weld(p.v, p.t)
        v, t = shrink(v, t, max(first * len(t) / total, 60))
        w = p.w[p.tree.query(v)[1]]
        pre.append((v, t, w))
    open_ = seen(lay, pre)
    out = []
    for k, (budget, little) in enumerate(zip(budgets, small)):
        lv = max(k - 1, 0)
        keep = []
        for p, (v, t, w), o in zip(parts, pre, open_):
            show = o > (.03 if lv == 0 else .16)
            if k == 0 and p.kind == SKIN:
                show |= w[t].mean(1).argmax(1) == B.HEAD
            t = t[wider(t, show, len(v), 2 - lv)]
            if not len(t):
                keep.append(None); continue
            use, inv = np.unique(t, return_inverse=True)
            v, w, t = v[use], w[use], inv.reshape(-1, 3)
            if np.ptp(v, 0).max() < little and p.kind != EYE:
                keep.append(None); continue
            keep.append((v, t, w))
        # skin splits into the face, which gets more, and the rest
        jobs = []
        for p, got in zip(parts, keep):
            if got is None:
                continue
            v, t, w = got
            if p.kind == SKIN and len(t) > 300:
                head = w[t].mean(1).argmax(1) == B.HEAD
                for m, s in ((wider(t, head, len(v), 1), 2.6 if lv == 0 else 1.5), (wider(t, ~head, len(v), 1), .8)):
                    if m.any():
                        jobs.append((p, v, t[m], s))
            else:
                jobs.append((p, v, t, SHARE.get(p.kind, .72)))
        size = np.array([math.sqrt(areas(v, t).sum()) * s for _, v, t, s in jobs])
        count = np.array([len(t) for _, _, t, _ in jobs])
        want = np.zeros(len(jobs)); left, live = budget, np.ones(len(jobs), bool)
        for _ in range(6):                                      # share out what the small pieces cannot use
            w_ = size * live; want = np.where(live, left * w_ / max(w_.sum(), 1e-9), want)
            full = live & (want >= count)
            if not full.any():
                break
            want[full] = count[full]; live &= ~full; left = budget - want[~live].sum()
        res = []
        for (p, v, t, _), n in zip(jobs, want):
            use, inv = np.unique(t, return_inverse=True)
            q, f = shrink(v[use], inv.reshape(-1, 3), max(n, 8))
            if len(f) < 2:
                continue
            r = p.back(q, f)
            res.append((p,) + r)
        out.append(res)
    return out
