#!/usr/bin/env python3
"""Paint the shared landmark brush grain: art/landmarks/paint_grain.png.

A tileable 256 px greyscale sheet of short, soft brush strokes (R), a blotchy
wash for weathering (G) and vertical rain streaks for grime (B). The landmark
shader samples it in world space, so every stone wall gets a hand-painted
surface without a unique texture. Deterministic.

    python3 tools/art/landmarks/gen_grain.py <repo root>
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 256


def tile_draw(draw_fn, blur):
    big = Image.new("L", (S * 3, S * 3), 128)
    d = ImageDraw.Draw(big)
    draw_fn(d)
    big = big.filter(ImageFilter.GaussianBlur(blur))
    a = np.asarray(big, dtype=np.float32)
    # fold the 3x3 canvas into one tile so the result wraps seamlessly
    t = np.zeros((S, S), np.float32)
    for i in range(3):
        for j in range(3):
            t += a[i * S:(i + 1) * S, j * S:(j + 1) * S] - 128
    t = t / 3.0 + 128
    return np.clip(t, 0, 255)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    rng = random.Random(42)

    def strokes(d):
        for _ in range(2600):
            x, y = rng.uniform(0, S * 3), rng.uniform(0, S * 3)
            a = rng.gauss(0.0, 0.35)
            L = rng.uniform(6, 22)
            v = int(128 + rng.gauss(0, 34))
            d.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)], fill=v, width=rng.randint(2, 5))

    def wash(d):
        for _ in range(500):
            x, y = rng.uniform(0, S * 3), rng.uniform(0, S * 3)
            r = rng.uniform(8, 40)
            v = int(128 + rng.gauss(0, 30))
            d.ellipse([x - r, y - r * 0.7, x + r, y + r * 0.7], fill=v)

    def streaks(d):
        for _ in range(700):
            x, y = rng.uniform(0, S * 3), rng.uniform(0, S * 3)
            L = rng.uniform(20, 120)
            v = int(128 - abs(rng.gauss(0, 40)))
            d.line([(x, y), (x + rng.uniform(-2, 2), y + L)], fill=v, width=rng.randint(1, 3))

    r = tile_draw(strokes, 1.2)
    g = tile_draw(wash, 6.0)
    b = tile_draw(streaks, 1.5)
    img = Image.fromarray(np.stack([r, g, b], -1).astype(np.uint8), "RGB")
    out = os.path.join(root, "art", "landmarks", "paint_grain.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img.save(out)
    print("wrote", out)


if __name__ == "__main__":
    main()
