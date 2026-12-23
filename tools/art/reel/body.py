"""MakeHuman bodies for the painted cast: loading, faces, fingers, slices.

Bodies come from tools/art/people/bodies, already posed with
arms and legs straight down and skinned to Humanoid's 20 bones. Expressions,
teeth and finger joints come from a MakeHuman checkout (CC0 data)."""
import gzip
import json
import math
import os
import sys

import numpy as np
from scipy.spatial import ConvexHull, cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(HERE, "..", "people"))
import mh_shape  # noqa: E402

ROOTB, HIPS, SPINE, CHEST, NECK, HEAD, LSH, LUA, LLA, LH, RSH, RUA, RLA, RH, LUL, LLL, LF, RUL, RLL, RF = range(20)
_base = None


def mh_base(mh):
    global _base
    if _base is None:
        v, f, g, uv, fuv = mh_shape.load_obj(os.path.join(mh, "makehuman/data/3dobjs/base.obj"))
        ids, grp = set(), {}
        for ff, fu, gg in zip(f, fuv, g):
            if gg == "body":
                for a, b in zip(ff, fu):
                    ids.add((a, b))
            grp.setdefault(gg, []).append(ff)
        ids = np.array(sorted(ids))
        _base = (v, (ids[:, 0], uv[ids[:, 1]]), grp)
    return _base


class Body:
    def __init__(self, kind, mh=None, level="_hd", slim=1.0, head=1.0):
        d = json.loads(gzip.open(os.path.join(ROOT, "tools/art/people/bodies", kind + level + ".json.gz")).read())
        b = d["parts"]["body"]
        self.kind = kind
        self.v = np.array(b["verts"], float)
        self.uv = np.array(b["uvs"], float) if "uvs" in b else np.zeros((len(self.v), 2))
        self.t = np.array(b["tris"], int)[:, [0, 2, 1]]            # Godot winding
        self.heads = np.array(d["heads"], float)
        self.W = np.zeros((len(self.v), 20))
        for i, (bs, ws) in enumerate(zip(b["bones"], b["weights"])):
            for k, w in zip(bs, ws):
                self.W[i, int(k)] += w
        self.dom = self.W.argmax(1)
        self.eyes = [np.array(d["parts"][e]["verts"], float) for e in ("eye_l", "eye_r")]
        self.teeth = None
        if slim != 1.0:                                  # narrower below the chin, same height and head
            k = lambda y: 1 - (1 - slim) * np.clip((self.heads[NECK][1] + .03 - y) / .10, 0, 1)
            for a in [self.v, self.heads]:
                q = k(a[:, 1])
                a[:, 0] *= q; a[:, 2] *= q
        if head != 1.0:                                  # smaller head, scaled about the top of the neck
            o = self.heads[HEAD].copy()
            for a in [self.v, self.heads] + self.eyes:
                k = np.clip((a[:, 1] - o[1] + .06) / .07, 0, 1)[:, None]
                a += (a - o) * (head - 1) * k
        self.weld()
        self.normals()
        if mh:
            self.map_base(mh)

    def weld(self):
        """Seam twins (same place, other uv) share one normal and one move."""
        _, inv = np.unique(np.round(self.v * 20000).astype(int), axis=0, return_inverse=True)
        self.twin = inv.reshape(-1)

    def normals(self):
        f = -np.cross(self.v[self.t[:, 1]] - self.v[self.t[:, 0]], self.v[self.t[:, 2]] - self.v[self.t[:, 0]])
        n = np.zeros((self.twin.max() + 1, 3))
        for k in range(3):
            np.add.at(n, self.twin[self.t[:, k]], f)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        self.n = n[self.twin]

    # ------------------------------------------------ MakeHuman extras
    def map_base(self, mh):
        bv, ids, grp = mh_base(mh)
        self.mh = mh
        cand, cuv = ids
        d, i = cKDTree(cuv).query(self.uv, k=4)
        self.bv, self.grp = bv, grp
        self.bid = cand[i[:, 0]]
        self.head_fit = self.fit((self.dom == HEAD) & (d[:, 1] > .0004))
        # some uvs are shared inside the mouth: of the equal ones take the
        # vertex that is nearest once the head is fitted
        w = np.hstack([bv, np.ones((len(bv), 1))]) @ self.head_fit
        gap = np.linalg.norm(w[cand[i]] - self.v[:, None], axis=2) + np.where(d < d[:, :1] + .0002, 0, 9)
        self.bid = np.where(self.dom == HEAD, cand[i][np.arange(len(i)), gap.argmin(1)], self.bid)

    def fit(self, mask):
        """Affine from MakeHuman base space onto this body, over some verts."""
        m = mask & (self.bid >= 0)
        A = np.hstack([self.bv[self.bid[m]], np.ones((m.sum(), 1))])
        X, *_ = np.linalg.lstsq(A, self.v[m], rcond=None)
        return X

    def express(self, face):
        """face: {target unit: weight}. Also places the teeth."""
        M = self.head_fit[:3]
        base = os.path.join(self.mh, "makehuman/data/targets/expression/units/caucasian")
        delta = np.zeros_like(self.bv)
        for name, w in face.items():
            # "nose/nose-hump-incr" is a face shape, a plain name an expression
            i, d = mh_shape.load_target(os.path.join(self.mh, "makehuman/data/targets", name + ".target") if "/" in name else os.path.join(base, name + ".target"))
            delta[i] += d * w
        ok = self.bid >= 0
        mv = np.zeros_like(self.v)
        mv[ok] = delta[self.bid[ok]] @ M
        # a wrongly matched vertex moves unlike its neighbours: pull it back
        e = np.unique(np.sort(np.vstack([self.t[:, [0, 1]], self.t[:, [1, 2]], self.t[:, [2, 0]]]), 1), axis=0)
        e = e[(self.dom[e] == HEAD).all(1)]
        nb = {}
        for a, b in e:
            nb.setdefault(a, []).append(b); nb.setdefault(b, []).append(a)
        for _ in range(3):
            q = mv.copy()
            for a, b in nb.items():
                med = np.median(mv[b], 0)
                if np.linalg.norm(mv[a] - med) > .0035:
                    q[a] = med
            mv = q
        # seam twins without a base match copy their twin's move
        acc = np.zeros((self.twin.max() + 1, 3)); cnt = np.zeros(len(acc))
        np.add.at(acc, self.twin[ok], mv[ok]); np.add.at(cnt, self.twin[ok], 1)
        was = self.v
        self.v = self.v + (acc / np.maximum(cnt, 1)[:, None])[self.twin]
        # skin that would stretch across the open mouth is cut
        el = lambda v: np.stack([np.linalg.norm(v[self.t[:, i]] - v[self.t[:, (i + 1) % 3]], axis=1) for i in range(3)], 1)
        a, b = el(was), el(self.v)
        self.t = self.t[~(((b > .0055) & (b > a * 3.4)).any(1) & (self.dom[self.t[:, 0]] == HEAD))]
        self.teeth = []
        for g in ("helper-upper-teeth", "helper-lower-teeth", "helper-tongue"):
            fs = self.grp[g]
            use = sorted({k for f in fs for k in f}); ix = {k: i for i, k in enumerate(use)}
            p = np.hstack([self.bv[use] + delta[use], np.ones((len(use), 1))]) @ self.head_fit
            t = []
            for f in fs:
                q = [ix[k] for k in f]
                t += [[q[0], q[2], q[1]], [q[0], q[3], q[2]]] if len(q) == 4 else [[q[0], q[2], q[1]]]
            self.teeth.append((p, np.array(t)))
        self.normals()

    def curl(self, side, amount, spread=0.0, thumb=0.5):
        """Bend the fingers of a hand: amount 0 flat .. 1 fist, number or one
        per finger (index first)."""
        hb = LH if side == "L" else RH
        amt = np.broadcast_to(np.asarray(amount, float), (4,))
        mask = self.dom == hb
        X = self.fit(mask)
        J = {}
        for pre in ("l", "r"):
            pts = {}
            for f in range(1, 6):
                for j in range(1, 5):
                    fs = self.grp["joint-%s-finger-%d-%d" % (pre, f, j)]
                    use = sorted({k for q in fs for k in q})
                    pts[(f, j)] = np.append(self.bv[use].mean(0), 1) @ X
            J[pre] = pts
        wrist = self.heads[hb]
        ctr = self.v[mask].mean(0)
        P = min(J.values(), key=lambda q: np.linalg.norm(np.mean(list(q.values()), 0) - ctr))
        idx = np.where(mask)[0]
        v = self.v[idx].copy()
        # which finger and which segment each vertex follows
        segs, own = [], []
        for f in range(1, 6):
            for j in range(1, 4):
                segs.append((P[(f, j)], P[(f, j + 1)])); own.append((f, j))
        D = []
        for a, b in segs:
            ab = b - a
            t = np.clip(((v - a) @ ab) / (ab @ ab), 0, 1.0)
            D.append(np.linalg.norm(v - a - t[:, None] * ab, axis=1))
        D = np.array(D).T
        near = D.argmin(1)
        inward = -1.0 if side == "L" else 1.0
        across = P[(5, 1)] - P[(2, 1)]
        down = P[(3, 1)] - wrist
        palm = np.cross(across, down); palm /= np.linalg.norm(palm)
        if palm[0] * inward < 0:
            palm = -palm
        for f in range(1, 6):
            a = (thumb if f == 1 else amt[f - 2])
            if abs(a) < 1e-3:
                continue
            angs = [0.35 * a, 0.5 * a, 0.4 * a] if f == 1 else [1.25 * a, 1.55 * a, 1.0 * a]
            pj = [P[(f, j)].copy() for j in range(1, 5)]
            dirv = pj[3] - pj[0]; dirv /= np.linalg.norm(dirv)
            ax = np.cross(dirv, palm if f > 1 else np.cross(palm, dirv) * 0.4 + palm); ax /= np.linalg.norm(ax)
            fam = np.array([own[k][0] == f for k in near])
            segn = np.array([own[k][1] for k in near])
            for j in range(3):
                o = pj[j]
                K = _rot(ax, angs[j])
                along = (v - o) @ ((pj[j + 1] - o) / max(np.linalg.norm(pj[j + 1] - o), 1e-6))
                w = np.clip(along / 0.008 + 0.5, 0, 1) * (fam & (segn >= j + 1))
                w = np.where(fam & (segn > j + 1), 1.0, w)
                v = v + ((v - o) @ K.T + o - v) * w[:, None]
                for q in range(j + 1, 4):
                    pj[q] = K @ (pj[q] - o) + o
        self.v[idx] = v
        self.normals()
        return palm

    # --------------------------------------------------------- slices
    def sample(self, step=.012):
        """Points along every edge (pv, with their bone pd), so thin slices
        still find the outline where the mesh has long quads."""
        e = np.unique(np.sort(np.vstack([self.t[:, [0, 1]], self.t[:, [1, 2]], self.t[:, [2, 0]]]), 1), axis=0)
        L = np.linalg.norm(self.v[e[:, 0]] - self.v[e[:, 1]], axis=1)
        pv, pd = [self.v], [self.dom]
        for k in range(1, 8):
            m = L > step * k
            f = (k / (np.floor(L[m] / step) + 1))[:, None]
            pv.append(self.v[e[m, 0]] * (1 - f) + self.v[e[m, 1]] * f)
            pd.append(np.where(f[:, 0] < .5, self.dom[e[m, 0]], self.dom[e[m, 1]]))
        self.pv, self.pd = np.concatenate(pv), np.concatenate(pd)

    def slice_r(self, y, ctr, th, mask, win=0.010):
        """Convex outline radius at height y, about ctr = (x, z)."""
        m = mask & (np.abs(self.pv[:, 1] - y) < win)
        if m.sum() < 6:
            return None
        return hull_r(self.pv[m][:, [0, 2]] - np.asarray(ctr), th)


def subdivide(v, attrs, t, times=1, smooth=2):
    """Midpoint subdivision, then a light Laplacian so a coarse scalp rounds
    off. Border vertices stay put."""
    for _ in range(times):
        e = np.sort(np.vstack([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1)
        u, inv = np.unique(e, axis=0, return_inverse=True)
        inv = inv.reshape(-1) + len(v)
        n = len(t)
        ab, bc, ca = inv[:n], inv[n:2 * n], inv[2 * n:]
        v = np.vstack([v, v[u].mean(1)])
        attrs = [np.concatenate([a, a[u].mean(1)]) for a in attrs]
        t = np.vstack([np.stack(x, 1) for x in ((t[:, 0], ab, ca), (ab, t[:, 1], bc), (ca, bc, t[:, 2]), (ab, bc, ca))])
    key, inv = np.unique(np.round(v * 20000).astype(int), axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    p = np.zeros((len(key), 3)); p[inv] = v
    w = inv[t]
    e = np.sort(np.vstack([w[:, [0, 1]], w[:, [1, 2]], w[:, [2, 0]]]), 1)
    u, cnt = np.unique(e, axis=0, return_counts=True)
    border = np.unique(u[cnt == 1])
    for _ in range(smooth):
        a, k = np.zeros_like(p), np.zeros(len(p))
        np.add.at(a, u[:, 0], p[u[:, 1]]); np.add.at(a, u[:, 1], p[u[:, 0]])
        np.add.at(k, u.reshape(-1), 1)
        q = p * .4 + .6 * a / np.maximum(k, 1)[:, None]
        q[border] = p[border]
        p = q
    return p[inv], attrs, t


def _rot(ax, a):
    c, s = math.cos(a), math.sin(a)
    x, y, z = ax
    return np.array([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
                     [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
                     [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])


def hull_r(p, th):
    """Radius of the convex hull of 2D points along directions th, where
    th = 0 is +z (the back) and grows toward +x."""
    h = ConvexHull(p)
    A, b = h.equations[:, :2], h.equations[:, 2]
    d = np.stack([np.sin(th), np.cos(th)], 1)
    den = d @ A.T
    with np.errstate(divide="ignore", invalid="ignore"):
        r = np.where(den > 1e-9, -b[None] / den, np.inf)
    return r.min(1)


def clip(v, attrs, t, field):
    """Cut a mesh along field = 0, keeping field > 0, with clean edges.
    attrs: list of per-vertex arrays carried along."""
    V, A = [v], [[a] for a in attrs]
    f = np.asarray(field, float)
    n = len(v)
    cache, nv, na = {}, [], [[] for _ in attrs]
    out = []

    def cut(a, b):
        nonlocal n
        k = (min(a, b), max(a, b))
        if k not in cache:
            s = f[a] / (f[a] - f[b])
            nv.append(v[a] * (1 - s) + v[b] * s)
            for q, at in zip(na, attrs):
                q.append(at[a] * (1 - s) + at[b] * s)
            cache[k] = n; n += 1
        return cache[k]

    pos = f > 0
    for tri in t:
        s = pos[tri].sum()
        if s == 3:
            out.append(tri)
        elif s:
            a, b, c = tri
            while not (pos[a] and (s == 1 or not pos[c])):
                a, b, c = b, c, a
            if s == 1:
                out.append([a, cut(a, b), cut(a, c)])
            else:                                  # a, b inside, c outside
                bc, ca = cut(b, c), cut(a, c)
                out += [[a, b, bc], [a, bc, ca]]
    vv = np.vstack([v, np.array(nv).reshape(-1, 3)])
    aa = [np.concatenate([a, np.array(q).reshape((-1,) + a.shape[1:])]) for a, q in zip(attrs, na)]
    t2 = np.array(out, int).reshape(-1, 3)
    use, inv = np.unique(t2, return_inverse=True)
    return vv[use], [a[use] for a in aa], inv.reshape(-1, 3)


def top4(W):
    """20-bone weight matrix to 4 indices and normalised weights."""
    b = np.argsort(-W, 1)[:, :4]
    w = np.take_along_axis(W, b, 1)
    w[w < 0.01] = 0
    s = w.sum(1, keepdims=True)
    w = np.where(s > 0, w / np.maximum(s, 1e-9), [[1, 0, 0, 0]])
    return b, w


class Skinner:
    """Copies smooth skin weights from the body to nearby cloth."""

    def __init__(self, body, mask):
        self.W = body.W[mask]
        self.k = cKDTree(body.v[mask])

    def __call__(self, p, k=14):
        d, i = self.k.query(p, k=min(k, self.k.n))
        w = 1 / (d + 0.004) ** 2
        return np.einsum("nk,nkb->nb", w, self.W[i]) / w.sum(1, keepdims=True)
