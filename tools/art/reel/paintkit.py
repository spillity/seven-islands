"""Shared kit for the painted look: mesh building, brush textures, AO, export.

Everything the reel look needs that is not Mumbai-specific lives here:

  Mesh        triangle soup with uv + colour, primitives (box, tube, loft, ...)
  Canvas      numpy/PIL painter for brushwork, stains and drips
  bake_ao     ambient occlusion per vertex, whole scene at once
  export      .pmesh.gz, read by src/art/painted_mesh.gd

Space is Godot space: metres, +y up, -z forward. Faces are wound clockwise
seen from outside (Godot's front face); Mesh.fix() derives normals from that.
"""
import base64
import gzip
import json
import math

import numpy as np
from scipy.spatial import cKDTree
from PIL import Image, ImageDraw, ImageFilter

V = lambda *a: np.array(a, float)


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def basis(z, up=(0, 1, 0)):
    """Columns x, y, z with z along the given direction."""
    z = unit(z)
    up = np.asarray(up, float)
    if abs(np.dot(z, up)) > 0.98:
        up = V(1, 0, 0)
    x = unit(np.cross(up, z))
    return np.stack([x, np.cross(z, x), z], 1)


class Mesh:
    """One material. Points are (n,3); tris clockwise from outside."""

    def __init__(self, mat="paint"):
        self.mat = mat
        self.v, self.n, self.uv, self.c, self.t = [], [], [], [], []
        self.count = 0
        self.bones = self.weights = None

    def add(self, v, t, uv=None, c=(1, 1, 1), n=None, smooth=False):
        v = np.asarray(v, float)
        t = np.asarray(t, int).reshape(-1, 3)
        if n is None:
            if smooth:
                n = smooth_normals(v, t)
            else:
                v2 = v[t].reshape(-1, 3)
                uv = None if uv is None else np.asarray(uv, float)[t].reshape(-1, 2)
                c = np.asarray(c, float)
                if c.ndim == 2:
                    c = c[t].reshape(-1, 3)
                fn = -np.cross(v2[1::3] - v2[0::3], v2[2::3] - v2[0::3])
                fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
                n = np.repeat(fn, 3, 0)
                v, t = v2, np.arange(len(v2)).reshape(-1, 3)
        c = np.asarray(c, float)
        if c.ndim == 1:
            c = np.tile(c, (len(v), 1))
        uv = np.zeros((len(v), 2)) if uv is None else np.asarray(uv, float)
        self.v.append(v); self.n.append(np.asarray(n, float)); self.uv.append(uv); self.c.append(c)
        self.t.append(t + self.count)
        self.count += len(v)
        return self

    def arrays(self):
        if not self.v:
            return None
        return [np.concatenate(a) for a in (self.v, self.n, self.uv, self.c, self.t)]

    # ---------------------------------------------------------- primitives
    def quad(self, p, uv=((0, 1), (1, 1), (1, 0), (0, 0)), c=(1, 1, 1), sub=(1, 1)):
        """Corners p: bottom-left, bottom-right, top-right, top-left seen from
        the front. `sub` splits it so vertex AO has somewhere to live."""
        p = np.asarray(p, float); uv = np.asarray(uv, float)
        a, b = sub
        s, r = np.meshgrid(np.linspace(0, 1, a + 1), np.linspace(0, 1, b + 1))
        s, r = s.reshape(-1, 1), r.reshape(-1, 1)
        lerp = lambda q: (q[0] * (1 - s) + q[1] * s) * (1 - r) + (q[3] * (1 - s) + q[2] * s) * r
        t = grid_tris(b + 1, a + 1)
        return self.add(lerp(p), t, lerp(uv), c, smooth=True)

    def box(self, ctr, size, c=(1, 1, 1), rot=None, uvm=1.0, bevel=0.0, taper=1.0, sub=0.0):
        """Box; uv in metres / uvm. bevel rounds the edges with one chamfer."""
        ctr = np.asarray(ctr, float); h = np.asarray(size, float) / 2
        rot = np.eye(3) if rot is None else rot
        axes = np.eye(3)
        b = min(bevel, h.min() * 0.6)
        put = lambda q: ctr + (q * np.where(np.abs(q[:, 1:2]) >= 0, 1, 1) * np.stack([
            np.where(q[:, 1] > 0, taper, 1), np.ones(len(q)), np.where(q[:, 1] > 0, taper, 1)], 1)) @ rot.T
        for a in range(3):
            for s in (1, -1):
                n = axes[a] * s
                u = axes[(a + 2) % 3] if a == 1 else np.cross((0, 1, 0), n)
                if a == 1:
                    u = V(1, 0, 0)
                w = np.cross(n, u)
                hu, hw = abs(u) @ h - b, abs(w) @ h - b
                q = np.array([-u * hu - w * hw, u * hu - w * hw, u * hu + w * hw, -u * hu + w * hw]) + n * (abs(n) @ h)
                uv = np.array([[-hu, hw], [hu, hw], [hu, -hw], [-hu, -hw]]) / uvm
                k = (max(1, int(2 * hu / sub)), max(1, int(2 * hw / sub))) if sub else (1, 1)
                self.quad(put(q), uv, c, k)
        if b > 0:
            self._bevel(put, h, b, c)
        return self

    def _bevel(self, put, h, b, c):
        for a in range(3):
            e = [(a + 1) % 3, (a + 2) % 3]
            for s0 in (1, -1):
                for s1 in (1, -1):
                    q = np.zeros((4, 3))
                    q[:, a] = [-(h[a] - b), h[a] - b, h[a] - b, -(h[a] - b)]
                    q[:2, e[0]] = s0 * h[e[0]]; q[:2, e[1]] = s1 * (h[e[1]] - b)
                    q[2:, e[0]] = s0 * (h[e[0]] - b); q[2:, e[1]] = s1 * h[e[1]]
                    n = np.zeros(3); n[e[0]] = s0; n[e[1]] = s1
                    t = [[0, 1, 2], [0, 2, 3]]
                    fn = -np.cross(q[1] - q[0], q[2] - q[0])
                    if fn @ n < 0:
                        t = [[0, 2, 1], [0, 3, 2]]
                    self.add(put(q), t, None, c)

    def tube(self, path, r, c=(1, 1, 1), sides=8, uvm=1.0, caps=True, squash=1.0):
        """Round tube along a path; r is a number or one per point."""
        path = np.asarray(path, float)
        r = np.broadcast_to(np.asarray(r, float), (len(path),))
        d = np.gradient(path, axis=0)
        up = V(0, 1, 0) if abs(unit(path[-1] - path[0])[1]) < 0.9 else V(1, 0, 0)
        rings, vs, L = [], [], 0.0
        for i, p in enumerate(path):
            b = basis(d[i], up)
            up = b[:, 1]
            a = np.linspace(0, 2 * math.pi, sides + 1)
            rings.append(p + r[i] * (np.cos(a)[:, None] * b[:, 0] + squash * np.sin(a)[:, None] * b[:, 1]))
            if i:
                L += np.linalg.norm(p - path[i - 1])
            vs.append(L)
        self.loft(rings, c, vs, uvm)
        if caps:
            self.fan(rings[0][::-1], c); self.fan(rings[-1], c)
        return self

    def loft(self, rings, c=(1, 1, 1), vs=None, uvm=1.0, smooth=True, close=True):
        """Skin through rings of equal count (first point repeated at the end
        when close). Rings run counter-clockwise seen from the loft's end."""
        rings = np.asarray(rings, float)
        m, k = rings.shape[:2]
        if vs is None:
            vs = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(rings.mean(1), axis=0), axis=1))])
        us = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(rings.mean(0) if m == 1 else rings[m // 2], axis=0), axis=1))])
        uv = np.stack(np.broadcast_arrays(us[None, :], np.asarray(vs)[:, None]), -1).reshape(-1, 2) / uvm
        v = rings.reshape(-1, 3)
        t = grid_tris(m, k)
        n = smooth_normals(v, t)
        if close:
            n = n.reshape(m, k, 3)
            e = n[:, 0] + n[:, -1]
            e /= np.maximum(np.linalg.norm(e, axis=1, keepdims=True), 1e-9)
            n[:, 0] = n[:, -1] = e
            n = n.reshape(-1, 3)
        cc = np.asarray(c, float)
        if cc.ndim == 2 and len(cc) == m:
            cc = np.repeat(cc, k, 0)
        return self.add(v, t, uv, cc, n=n)

    def fan(self, ring, c=(1, 1, 1)):
        ring = np.asarray(ring, float)
        ctr = ring.mean(0)
        k = len(ring)
        v = np.vstack([ring, ctr])
        return self.add(v, [[i, (i + 1) % k, k] for i in range(k)][::1] if False else [[i, k, (i + 1) % k] for i in range(k)], None, c)

    def lathe(self, ctr, prof, c=(1, 1, 1), sides=24, rot=None, uvm=1.0):
        """Profile of (radius, height) pairs turned round a vertical axis."""
        rot = np.eye(3) if rot is None else rot
        a = np.linspace(0, 2 * math.pi, sides + 1)
        rings = [np.asarray(ctr, float) + np.stack([rr * np.sin(a), np.full_like(a, y), rr * np.cos(a)], 1) @ rot.T for rr, y in prof]
        return self.loft(rings, c, None, uvm)

    def blob(self, ctr, size, c=(1, 1, 1), n=10, power=2.0, rot=None, jitter=0.0, seed=0):
        """Superellipsoid: power 2 is an ellipsoid, higher is boxier."""
        rot = np.eye(3) if rot is None else rot
        rng = np.random.default_rng(seed)
        th = np.linspace(-math.pi / 2, math.pi / 2, n + 1)
        ph = np.linspace(0, 2 * math.pi, 2 * n + 1)
        f = lambda x: np.sign(x) * np.abs(x) ** (2.0 / power)
        rings = []
        for t in th:
            p = np.stack([f(math.cos(t)) * f(np.sin(ph)), np.full_like(ph, f(math.sin(t))), f(math.cos(t)) * f(np.cos(ph))], 1)
            if jitter:
                j = rng.normal(0, jitter, len(ph)); j[-1] = j[0]
                p = p * (1 + j[:, None])
            rings.append(np.asarray(ctr, float) + p * np.asarray(size, float) / 2 @ rot.T)
        return self.loft(rings, c)


def grid_tris(m, k):
    """Row-major grid (m rows, k columns), front faces where columns run left
    to right and rows bottom to top."""
    i = np.arange((m - 1) * k).reshape(m - 1, k)[:, :-1].reshape(-1)
    return np.concatenate([np.stack([i, i + k + 1, i + 1], 1), np.stack([i, i + k, i + k + 1], 1)])


def smooth_normals(v, t):
    f = -np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, t[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


# --------------------------------------------------------------------- AO

def bake_ao(meshes, rays=28, dist=1.6, floor=0.42, seed=1, extra=(), blur=0):
    """Multiplies vertex colours by hemisphere occlusion over all meshes.
    blur: neighbours to average over, which hides the noise of few rays."""
    import bpy  # noqa: F401  (makes mathutils importable)
    from mathutils.bvhtree import BVHTree
    pts, tris, base = [], [], 0
    for m in list(meshes) + list(extra):
        a = m.arrays()
        if a is None:
            continue
        pts.append(a[0]); tris.append(a[4] + base); base += len(a[0])
    pts, tris = np.concatenate(pts), np.concatenate(tris)
    tree = BVHTree.FromPolygons(pts.tolist(), tris.tolist())
    rng = np.random.default_rng(seed)
    d = rng.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
    for m in meshes:
        a = m.arrays()
        if a is None:
            continue
        v, n = a[0], a[1]
        key = np.round(np.hstack([v * 200, n * 4])).astype(int)
        uq, idx, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        occ = np.zeros(len(uq))
        for q, i in enumerate(idx):
            nn, p = n[i], v[i] + n[i] * 0.006
            tot = hit = 0.0
            for r in d:
                w = r @ nn
                r2 = r if w > 0 else -r
                w = abs(w)
                h = tree.ray_cast(p.tolist(), r2.tolist(), dist)
                tot += w
                if h[0] is not None:
                    hit += w * (1 - 0.6 * h[3] / dist)
            occ[q] = hit / max(tot, 1e-6) if np.isfinite(tot) else 0.0
        if blur:
            q = np.hstack([v[idx], n[idx] * .02])
            occ = occ[cKDTree(q).query(q, k=min(blur, len(q)))[1].reshape(len(q), -1)].mean(1)
        ao = (1 - (1 - floor) * np.clip(occ * 1.25, 0, 1)) ** .62       # colours are sRGB
        c = a[3] * ao[inv.reshape(-1)][:, None]
        m.c, m.v, m.n, m.uv, m.t = [c], [v], [n], [a[2]], [a[4]]


# ------------------------------------------------------------------ export

def b64(a, dtype):
    return base64.b64encode(np.asarray(a, dtype).tobytes()).decode()


def export(path, meshes, meta=None):
    """meshes: list of (surface name, Mesh)."""
    out = {"meta": meta or {}, "surfaces": []}
    tris = 0
    for m in meshes:
        a = m.arrays()
        if a is None:
            continue
        v, n, uv, c, t = (np.nan_to_num(x) for x in a)
        s = {"mat": m.mat, "v": b64(v, "<f4"), "n": b64(n, "<f4"), "uv": b64(uv, "<f4"),
             "c": b64(np.clip(np.hstack([c, np.ones((len(c), 1))]), 0, 1) * 255 + 0.5, "u1"), "i": b64(t, "<i4")}
        if m.bones is not None:
            s["b"] = b64(m.bones, "<i4"); s["w"] = b64(m.weights, "<f4")
        out["surfaces"].append(s)
        tris += len(t)
    with open(path, "wb") as f:
        f.write(gzip.compress(json.dumps(out).encode(), 9, mtime=0))
    return tris


# ------------------------------------------------------------------- paint

def noise(h, w, cells, seed=0, octaves=4, gain=0.55, tile=True):
    """Smooth value noise 0..1. cells = (rows, columns) of the first octave."""
    from scipy.ndimage import zoom
    rng = np.random.default_rng(seed)
    out, amp, tot = np.zeros((h, w), np.float32), 1.0, 0.0
    cy, cx = cells
    for _ in range(octaves):
        cy2, cx2 = max(1, min(int(cy), h)), max(1, min(int(cx), w))
        g = rng.random((cy2, cx2)).astype(np.float32)
        y = np.arange(h) * cy2 / h; x = np.arange(w) * cx2 / w
        y0, x0 = y.astype(int), x.astype(int)
        fy, fx = y - y0, x - x0
        fy, fx = (fy * fy * (3 - 2 * fy))[:, None], (fx * fx * (3 - 2 * fx))[None]
        y1, x1 = (y0 + 1) % cy2, (x0 + 1) % cx2
        out += amp * ((g[y0][:, x0] * (1 - fx) + g[y0][:, x1] * fx) * (1 - fy) + (g[y1][:, x0] * (1 - fx) + g[y1][:, x1] * fx) * fy)
        tot += amp; amp *= gain; cy *= 2; cx *= 2
    out /= tot
    lo, hi = np.percentile(out, [1, 99])
    return np.clip((out - lo) / (hi - lo), 0, 1)


def dabs(h, w, count, size, seed=0, vertical=0.5, soft=0.8):
    """Square brush dabs, the reel's surface grain: a tiling field around 0.5."""
    rng = np.random.default_rng(seed)
    im = Image.new("L", (w * 3 // 2, h * 3 // 2), 128)
    dr = ImageDraw.Draw(im, "L")
    a = Image.new("L", (w, h), 128)
    arr = np.full((h, w), 0.5, np.float32)
    for _ in range(count):
        l = rng.uniform(*size); t = l * rng.uniform(0.2, 0.5)
        dw, dh = (t, l) if rng.random() < vertical else (l, t)
        x, y = int(rng.integers(w)), int(rng.integers(h))
        dw, dh = max(1, int(dw)), max(1, int(dh))
        ys, xs = np.arange(y, y + dh) % h, np.arange(x, x + dw) % w
        arr[np.ix_(ys, xs)] = arr[np.ix_(ys, xs)] * 0.45 + 0.55 * rng.random()
    if soft:
        from scipy.ndimage import gaussian_filter
        arr = gaussian_filter(arr, soft, mode="wrap")
    return arr


def mix(a, b, t):
    t = np.asarray(t)
    if t.ndim == 2:
        t = t[..., None]
    return a * (1 - t) + np.asarray(b, np.float32) * t


def rgb(*c):
    return np.array(c, np.float32) / 255.0


def save(img, path):
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path)
