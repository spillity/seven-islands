#!/usr/bin/env python3
"""Skin masks for the modelled people, painted in MakeHuman's own UV layout.

Every body type shares the MakeHuman base topology and UVs, so one texture
serves all of them: tools/art/people/skin_masks.png (1024 px, RGBA)
    R  lips             (from the CC0 lip-volume targets, so it hugs the real lips)
    G  eyebrows         (an arched band above each eye, thinner at the tail)
    B  beard / stubble  (upper lip, chin, jaw and cheeks below the cheekbone)
    A  tone, 0.5 = none: lower darkens (eye sockets, lid line, nostrils,
       ears, lips' corners), higher lightens (palms, soles, nails)
The people shader (src/art/people.gdshader) tints the skin colour with these,
per person: lip colour, brow and beard darkness come from the outfit.

    python3 face_masks.py <makehuman checkout> <repo root>
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

S = 1024


def load(mh):
    base = os.path.join(mh, "makehuman", "data")
    v, vt, faces, uvf, normals_acc = [], [], [], [], None
    g = None
    for line in open(os.path.join(base, "3dobjs", "base.obj")):
        if line.startswith("v "):
            v.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("vt "):
            vt.append([float(x) for x in line.split()[1:3]])
        elif line.startswith("g "):
            g = line.split()[1]
        elif line.startswith("f ") and g == "body":
            p = [q.split("/") for q in line.split()[1:]]
            faces.append([int(a[0]) - 1 for a in p])
            uvf.append([int(a[1]) - 1 for a in p])
    v = np.array(v)
    # vertex normals (for palms and soles)
    n = np.zeros_like(v)
    for f in faces:
        a, b, c = v[f[0]], v[f[1]], v[f[2]]
        fn = np.cross(b - a, c - a)
        for k in f:
            n[k] += fn
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
    return base, v, n, np.array(vt), faces, uvf


def target(base, name, nv):
    out = np.zeros(nv)
    for line in open(os.path.join(base, "targets", name)):
        if line[:1].isdigit():
            p = line.split()
            out[int(p[0])] = np.linalg.norm([float(x) for x in p[1:4]])
    return out


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def fields(base, v, n):
    """Per-vertex mask values on the base mesh (MakeHuman decimetres, y up, face +Z)."""
    nv = len(v)
    x, y, z = v[:, 0], v[:, 1], v[:, 2]
    ax = np.abs(x)
    eye_y, eye_z, eye_x = 7.284, 1.245, 0.308
    head = (y > 5.9)
    front = smooth(z, 0.55, 1.0)

    lips = np.maximum(target(base, "mouth/mouth-upperlip-volume-incr.target", nv) / 0.0297,
                      target(base, "mouth/mouth-lowerlip-volume-incr.target", nv) / 0.0479)
    lips = smooth(lips, 0.18, 0.55) * (y > 6.4) * (y < 6.75)

    # brows: an arch over each eye, highest a little outside the pupil,
    # tail thinning and dropping towards the temple
    u = ax - 0.06                       # 0 at the inner end
    arch = eye_y + 0.235 + 0.06 * np.sin(np.clip(u / 0.52, 0, 1) * np.pi * 0.85) - 0.05 * np.clip(u - 0.38, 0, 1)
    thick = 0.055 * (1.0 - 0.55 * np.clip(u / 0.55, 0, 1))
    brow = (1.0 - smooth(np.abs(y - arch), thick * 0.55, thick)) * smooth(u, -0.01, 0.06) * (1.0 - smooth(u, 0.5, 0.6))
    brow *= smooth(z, 0.9, 1.15)

    # beard / stubble: below the nose and cheekbones, down the jaw to under the chin
    nose_base = 6.80
    beard = smooth(nose_base - y, 0.0, 0.08) * smooth(y, 5.95, 6.15)
    beard *= 1.0 - smooth(ax, 0.62, 0.78) * smooth(y, 6.35, 6.55)     # cheeks thin out at the sides
    beard *= smooth(z, -0.1, 0.35)                                     # stops before the ears
    beard *= 1.0 - lips
    # moustache sits right under the nose, clear of the philtrum's centre a little
    beard = np.maximum(beard, smooth(nose_base - y, 0.02, 0.06) * (1.0 - smooth(y, 6.72, 6.79)) * (ax < 0.32) * front)
    beard *= head

    # tone: darker in the sockets, lid line, nostrils, mouth corners, ears; lighter palms and soles
    ed = np.sqrt((ax - eye_x) ** 2 + ((y - eye_y) * 1.25) ** 2)
    socket = (1.0 - smooth(ed, 0.12, 0.26)) * smooth(ed, 0.07, 0.11) * front * head
    lid = (1.0 - smooth(np.abs(ed - 0.118), 0.0, 0.022)) * smooth(z, 1.1, 1.3) * head
    nostril = target(base, "nose/nose-flaring-incr.target", nv)
    nostril = smooth(nostril / (nostril.max() + 1e-9), 0.4, 0.9) * (y < 6.95)
    corner = (1.0 - smooth(np.hypot(ax - 0.24, y - 6.6), 0.0, 0.07)) * front * head
    ear = smooth(ax, 0.78, 0.86) * head * (y > 6.7) * (y < 7.6) * smooth(-z, -0.4, 0.1)
    dark = np.clip(0.5 * socket + 0.9 * lid + 0.6 * nostril + 0.45 * corner + 0.15 * ear, 0, 1)
    hand = (y > 6.0) * 0 + (ax > 2.6)       # MakeHuman T-pose: hands are past 2.6 dm out
    palm = hand * smooth(-n[:, 1], 0.3, 0.8)
    sole = (y < 0.25) * smooth(-n[:, 1], 0.5, 0.9)
    light = np.clip(palm + sole, 0, 1)
    tone = 0.5 - 0.5 * dark + 0.35 * light
    return np.stack([lips, brow, beard, tone], 1)


def raster(vt, faces, uvf, val):
    """Rasterise per-vertex values into UV space (barycentric), then grow islands."""
    out = np.zeros((S, S, 4), np.float32)
    out[..., 3] = 0.5
    cov = np.zeros((S, S), bool)
    for f, t in zip(faces, uvf):
        for tri in ([0, 1, 2], [0, 2, 3]) if len(f) == 4 else ([0, 1, 2],):
            P = np.array([[vt[t[i]][0] * S, (1.0 - vt[t[i]][1]) * S] for i in tri])
            Vv = np.array([val[f[i]] for i in tri])
            x0, y0 = np.floor(P.min(0)).astype(int)
            x1, y1 = np.ceil(P.max(0)).astype(int)
            x0, y0 = max(x0, 0), max(y0, 0)
            x1, y1 = min(x1, S - 1), min(y1, S - 1)
            if x1 < x0 or y1 < y0:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            (ax_, ay), (bx, by), (cx, cy) = P
            den = (by - cy) * (ax_ - cx) + (cx - bx) * (ay - cy)
            if abs(den) < 1e-9:
                continue
            w0 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / den
            w1 = ((cy - ay) * (xs - cx) + (ax_ - cx) * (ys - cy)) / den
            w2 = 1.0 - w0 - w1
            m = (w0 >= -0.01) & (w1 >= -0.01) & (w2 >= -0.01)
            if not m.any():
                continue
            vals = w0[..., None] * Vv[0] + w1[..., None] * Vv[1] + w2[..., None] * Vv[2]
            sub = out[y0:y1 + 1, x0:x1 + 1]
            sub[m] = vals[m]
            cov[y0:y1 + 1, x0:x1 + 1] |= m
    # grow each island 8 px so mips and bilinear filtering never pull in black
    img = out.copy()
    filled = cov.copy()
    for _ in range(8):
        acc = np.zeros_like(img)
        cnt = np.zeros((S, S), np.float32)
        for dy, dx in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            sh = np.roll(np.roll(img, dy, 0), dx, 1)
            sf = np.roll(np.roll(filled, dy, 0), dx, 1)
            acc += sh * sf[..., None]
            cnt += sf
        grow = (~filled) & (cnt > 0)
        img[grow] = acc[grow] / cnt[grow][:, None]
        filled |= grow
    return img


def main():
    mh, root = sys.argv[1], sys.argv[2]
    base, v, n, vt, faces, uvf = load(mh)
    val = fields(base, v, n)
    img = raster(vt, faces, uvf, val)
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGBA")
    # a touch of blur so the masks have soft edges like real skin
    r, g, b, a = im.split()
    r = r.filter(ImageFilter.GaussianBlur(1.2))
    g = g.filter(ImageFilter.GaussianBlur(0.8))
    b = b.filter(ImageFilter.GaussianBlur(2.0))
    a = a.filter(ImageFilter.GaussianBlur(1.5))
    out = os.path.join(root, "tools", "art", "people", "skin_masks.png")
    Image.merge("RGBA", (r, g, b, a)).save(out)
    print("wrote", out)


if __name__ == "__main__":
    main()
