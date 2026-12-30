"""Repaints the eyebrows (G) of tools/art/people/skin_masks.png per texel.

face_masks.py works per vertex, and the forehead has too few vertices for a
clean arch, so brows came out as a zig-zag that shows in close-ups. This
rasterises the body mesh's positions into UV space and draws the arch there.

    python3 tools/art/people/brows.py <repo root>
"""
import json
import os
import sys

import numpy as np
from PIL import Image


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def main(root):
    png = os.path.join(root, "tools/art/people/skin_masks.png")
    im = np.array(Image.open(png))
    S = im.shape[0]
    d = json.load(open(os.path.join(root, "art/people/male_hd.json")))["parts"]
    body = d["body"]
    v = np.array(body["verts"])
    uv = np.array(body["uvs"])
    eye = np.array(d["eye_l"]["verts"]).mean(0)
    ex, ey = abs(eye[0]), eye[1]
    pos = np.full((S, S, 3), np.nan)
    near = (np.abs(v[:, 1] - ey - 0.02) < 0.05) & (v[:, 2] < eye[2] + 0.06)
    for t in body["tris"]:
        if not near[t].all():
            continue
        P = uv[t] * [S, -S] + [0, S]
        x0, y0 = np.floor(P.min(0)).astype(int) - 1
        x1, y1 = np.ceil(P.max(0)).astype(int) + 1
        if x1 - x0 > 200 or y1 - y0 > 200:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        a, b, c = P
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9:
            continue
        w0 = ((b[1] - c[1]) * (gx + .5 - c[0]) + (c[0] - b[0]) * (gy + .5 - c[1])) / den
        w1 = ((c[1] - a[1]) * (gx + .5 - c[0]) + (a[0] - c[0]) * (gy + .5 - c[1])) / den
        w2 = 1 - w0 - w1
        ok = (w0 > -.02) & (w1 > -.02) & (w2 > -.02)
        pos[np.clip(gy[ok], 0, S - 1), np.clip(gx[ok], 0, S - 1)] = (
            w0[ok, None] * v[t[0]] + w1[ok, None] * v[t[1]] + w2[ok, None] * v[t[2]])
    ax, y = np.abs(pos[..., 0]), pos[..., 1] - ey
    u = np.clip((ax - (ex - 0.021)) / 0.047, -1, 2)          # 0 inner end, 1 tail
    arch = 0.0185 + 0.0055 * np.sin(np.clip(u, 0, 1) * np.pi * 0.8) - 0.004 * np.clip(u - 0.7, 0, 1) / 0.3
    thick = 0.0042 * (1.0 - 0.6 * np.clip(u, 0, 1) ** 1.5)
    g = (1 - smooth(np.abs(y - arch), thick * 0.5, thick * 1.15)) * smooth(u, -0.04, 0.08) * (1 - smooth(u, 0.9, 1.04))
    im[..., 1] = np.nan_to_num(g * 255).astype(np.uint8)
    Image.fromarray(im).save(png, optimize=True)
    print("brow texels:", int((im[..., 1] > 60).sum()))


main(sys.argv[1] if len(sys.argv) > 1 else ".")
