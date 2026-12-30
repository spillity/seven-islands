"""Painted textures for the reel lane: python3 lane_textures.py <repo root>.

Every texture is painted here from noise, brush dabs and drips. Nothing is
sampled from the reel or from photos."""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, gaussian_filter1d

from paintkit import dabs, mix, noise, rgb, save

FACADE_L, FACADE_H = 27.0, 16.4            # metres covered by facade.png
FACADE_PX = 76


def grain(h, w, seed, n=None, size=(6, 34), vertical=0.55):
    return dabs(h, w, n or h * w // 130, size, seed, vertical)


def strokes():
    a = grain(512, 512, 1, 9000, (8, 46), 0.6)
    b = dabs(512, 512, 2600, (4, 18), 2, 0.5, 0.6)
    c = noise(512, 512, (6, 6), 3)
    return np.stack([a, b, c], -1)


def drips(h, w, at_row, seed, length, density=0.5, width=5):
    """Dark run-off streaks falling from a row: 0..1 mask."""
    rng = np.random.default_rng(seed)
    base = noise(1, w, (1, max(2, w // 60)), seed, 3)[0]
    fine = noise(1, w, (1, max(2, w // width)), seed + 1, 2)[0]
    ln = length * np.clip(base * 1.2 - (1 - density) * 0.7 + fine * 0.5, 0, 1.6)
    y = np.arange(h)[:, None] - at_row
    m = np.clip(1 - y / np.maximum(ln, 1)[None], 0, 1) * (y >= 0)
    return m ** 0.7 * np.clip(fine[None] * 1.5, 0.15, 1)


def facade(spec):
    """Yellow lime plaster with soot, drips and patches; `spec` gives the
    chajja/slab spans so the dirt starts where water really falls."""
    w, h = int(FACADE_L * FACADE_PX), int(FACADE_H * FACADE_PX)
    n1, n2, n3 = noise(h, w, (5, 9), 1), noise(h, w, (18, 34), 2), noise(h, w, (60, 90), 3)
    g = grain(h, w, 4, h * w // 160, (8, 40), 0.5)
    im = mix(np.ones((h, w, 3), np.float32) * rgb(214, 158, 84), rgb(240, 196, 122), np.clip(n1 * 1.3 - 0.2, 0, 1))
    im = mix(im, rgb(186, 124, 66), np.clip(n2 * 1.8 - 1.1, 0, 1) * 0.7)
    im = mix(im, rgb(250, 220, 160), np.clip(n3 * 2.2 - 1.45, 0, 1) * 0.55)
    im *= (0.86 + 0.28 * g)[..., None]
    soot = np.zeros((h, w), np.float32)
    soot = np.maximum(soot, drips(h, w, 0, 11, h * 0.16, 0.8) * 0.95)
    for i, (s0, s1, y) in enumerate(spec["ledges"]):
        x0, x1 = int(max(0, s0) * FACADE_PX), int(min(FACADE_L, s1) * FACADE_PX)
        row = int((FACADE_H - y) * FACADE_PX)
        d = drips(h, max(8, x1 - x0), row, 20 + i, FACADE_PX * 1.5, 0.75)
        soot[:, x0:x1] = np.maximum(soot[:, x0:x1], d[:, :x1 - x0] * 0.9)
    soot = np.maximum(soot, np.clip(noise(h, w, (10, 40), 7) * 2.4 - 1.75, 0, 1) * 0.8)
    patch = np.clip(noise(h, w, (14, 30), 9, 5, 0.65) * 3.4 - 2.3, 0, 1)
    soot = np.clip(np.maximum(soot, patch * 0.75) * (0.55 + 0.9 * g), 0, 1)
    im = mix(im, rgb(62, 44, 34), soot * 0.86)
    # hairline cracks
    rng = np.random.default_rng(5)
    cr = Image.new("L", (w, h), 0); dr = ImageDraw.Draw(cr)
    for _ in range(46):
        x, y = rng.integers(w), rng.integers(h); pts = [(x, y)]
        for _k in range(rng.integers(4, 11)):
            x += rng.integers(-14, 15); y += rng.integers(6, 26); pts.append((x, y))
        dr.line(pts, fill=150, width=1)
    im = mix(im, rgb(70, 46, 32), np.asarray(cr, np.float32) / 255 * 0.8)
    avg = im.mean((0, 1))
    im = np.clip(avg * np.array([.98, .92, .92]) + (im - avg) * .60, 0, None)
    im = mix(im, np.repeat(im.mean(-1)[..., None], 3, -1) * rgb(268, 250, 226), .16)
    # black monsoon mould: heavy on the parapet, patchy below every ledge
    y = np.arange(h)[:, None] / FACADE_PX
    m = noise(h, w, (12, 40), 5, 5, .65) * 2.7 - 1.76
    m = m + .95 * np.clip(1.9 - y, 0, 1) + .16 * np.clip(1 - np.abs(y - 3.0), 0, 1)
    m = np.clip(m * 1.6, 0, 1) * (.55 + .45 * noise(h, w, (60, 160), 6))
    return mix(im, rgb(64, 45, 36), gaussian_filter(m.astype(np.float32), 1.0) * .90)


def weather():
    """The facade's marks on a tile of their own, for every wall in the city
    (12 m across). R black mould, G how clean or worn the lime is, B rain runs."""
    s = 1024
    g = grain(s, s, 14, s * s // 160, (8, 40), 0.5)
    m = np.clip((noise(s, s, (7, 18), 5, 5, .65) * 2.7 - 1.62) * 1.7, 0, 1) * (.55 + .45 * noise(s, s, (40, 100), 6))
    p = np.clip(noise(s, s, (8, 13), 9, 5, 0.65) * 3.4 - 2.2, 0, 1) * 0.6 * (0.55 + 0.9 * g)
    lime = 0.5 + (noise(s, s, (4, 5), 1) - 0.5) * 0.5 + (noise(s, s, (40, 40), 3) - 0.5) * 0.3 + (g - 0.5) * 0.4
    runs = noise(s, s, (3, 150), 21, 2) * 1.6 - 0.75 + (noise(s, s, (4, 12), 22, 3) - 0.5) * 1.3
    return np.stack([np.clip(np.maximum(m, p), 0, 1), np.clip(lime, 0, 1), np.clip(runs, 0, 1)], -1)


def windows():
    """4 x 2 atlas: wooden shutter pair, casement with curtain, dark grille,
    balcony door, half-open shutter, louvre, AC front, tube-lit room."""
    s = 256
    out = np.zeros((2 * s, 4 * s, 3), np.float32)
    rng = np.random.default_rng(3)

    def cell(i, paint):
        im = Image.new("RGB", (s, s), (24, 18, 18)); paint(ImageDraw.Draw(im), im)
        a = np.asarray(im, np.float32) / 255
        a = a * (0.8 + 0.4 * grain(s, s, 30 + i, 900, (6, 40), 0.8))[..., None]
        out[(i // 4) * s:(i // 4 + 1) * s, (i % 4) * s:(i % 4 + 1) * s] = gaussian_filter(a, (0.6, 0.6, 0))

    frame = (74, 50, 36)

    def louvre(d, x0, x1, y0, y1, col):
        d.rectangle([x0, y0, x1, y1], fill=col)
        for y in range(y0 + 10, y1 - 8, 11):
            d.rectangle([x0 + 8, y, x1 - 8, y + 5], fill=tuple(int(c * 0.5) for c in col))
            d.line([x0 + 8, y - 1, x1 - 8, y - 1], fill=tuple(min(255, int(c * 1.35)) for c in col))

    def shutters(d, im):
        louvre(d, 8, 124, 8, 248, (92, 58, 44)); louvre(d, 132, 248, 8, 248, (84, 52, 40))

    def casement(d, im):
        d.rectangle([0, 0, s, s], fill=frame)
        for x in (12, 92, 172):
            for y, hh in ((12, 60), (82, 76), (168, 76)):
                d.rectangle([x, y, x + 70, y + hh], fill=(40, 36, 44))
        d.rectangle([172, 82, 242, 244], fill=(120, 104, 92)); d.rectangle([12, 82, 40, 244], fill=(150, 126, 100))
        for x in range(178, 242, 12):
            d.line([x, 84, x - 3, 244], fill=(86, 72, 66), width=3)
        d.rectangle([92, 82, 162, 244], fill=(20, 15, 18))

    def grille(d, im):
        d.rectangle([0, 0, s, s], fill=frame); d.rectangle([14, 14, 242, 242], fill=(26, 20, 22))
        d.rectangle([14, 14, 90, 242], fill=(58, 48, 48))
        for x in range(28, 242, 24):
            d.rectangle([x, 14, x + 5, 242], fill=(12, 10, 12))
        for y in (90, 170):
            d.rectangle([14, y, 242, y + 6], fill=(12, 10, 12))

    def door(d, im):
        d.rectangle([0, 0, s, s], fill=(40, 26, 22)); louvre(d, 150, 236, 20, 256, (96, 66, 52))
        d.rectangle([16, 20, 142, 256], fill=(16, 11, 13)); d.rectangle([16, 20, 60, 256], fill=(78, 54, 58))
        for x in range(20, 60, 9):
            d.line([x, 22, x + 2, 256], fill=(52, 34, 40), width=3)

    def half(d, im):
        d.rectangle([0, 0, s, s], fill=frame); d.rectangle([12, 12, 244, 244], fill=(20, 15, 18)); louvre(d, 12, 96, 12, 244, (104, 74, 58))
        d.rectangle([170, 12, 176, 244], fill=frame)

    def glass(d, im):
        d.rectangle([0, 0, s, s], fill=(96, 74, 58))
        for x in (14, 134):
            for y in range(14, 240, 46):
                k = int(rng.integers(30, 74)); d.rectangle([x, y, x + 106, y + 38], fill=(k, k, k + 12))

    def ac(d, im):
        d.rectangle([0, 0, s, s], fill=(206, 188, 160)); d.rectangle([16, 24, 176, 232], fill=(120, 106, 92))
        for y in range(30, 230, 14):
            d.rectangle([20, y, 172, y + 7], fill=(66, 56, 52))
        for x in (70, 122):
            d.rectangle([x, 24, x + 4, 232], fill=(196, 178, 150))
        d.rectangle([192, 24, 240, 232], fill=(182, 162, 134)); d.rectangle([200, 40, 232, 90], fill=(110, 96, 84))

    def lit(d, im):
        d.rectangle([0, 0, s, s], fill=frame); d.rectangle([14, 14, 242, 242], fill=(226, 158, 78))
        d.rectangle([14, 14, 80, 242], fill=(170, 96, 58)); d.rectangle([120, 14, 128, 242], fill=frame)

    for i, p in enumerate((shutters, casement, grille, door, half, glass, ac, lit)):
        cell(i, p)
    return out


def tarp():
    """Blue plastic sheet: sun-faded, scuffed through to pale and ochre weave."""
    h, w = 512, 1024
    g = grain(h, w, 40, 9000, (10, 60), 0.3)
    n = noise(h, w, (5, 9), 41)
    im = mix(np.ones((h, w, 3), np.float32) * rgb(42, 74, 152), rgb(74, 112, 198), np.clip(n * 1.2 - 0.1, 0, 1))
    im = mix(im, rgb(22, 38, 92), np.clip(noise(h, w, (8, 20), 42) * 2 - 1.25, 0, 1) * 0.8)
    im *= (0.84 + 0.32 * g)[..., None]
    worn = np.clip(noise(h, w, (12, 26), 43, 5, 0.7) * 4 - 2.6, 0, 1) * (g > 0.40)
    im = mix(im, rgb(176, 146, 92), gaussian_filter(worn.astype(np.float32), 1.0) * 0.85)
    scuff = np.clip(noise(h, w, (30, 8), 44, 5, 0.7) * 4 - 2.95, 0, 1)
    im = mix(im, rgb(122, 150, 204), scuff * 0.6 * g)
    return im


def steel():
    """Counter sheet: brown-grey steel with painted, smeared warm reflections."""
    h, w = 512, 1024
    g = grain(h, w, 50, 11000, (8, 70), 0.85)
    n = noise(h, w, (3, 12), 51)
    im = mix(np.ones((h, w, 3), np.float32) * rgb(48, 43, 45), rgb(92, 82, 79), n)
    im = mix(im, rgb(166, 134, 112), np.clip(noise(h, w, (3, 26), 56, 3, .5) * 2.6 - 1.6, 0, 1) * .34)          # smeared reflections
    col = gaussian_filter(np.random.default_rng(54).random((1, w)), (0, 2.2), mode='wrap')
    col = .5 + (col - .5) * 2.2
    im *= (0.90 + 0.20 * g)[..., None] * (0.97 + 0.06 * col)[..., None]      # upright brushing
    glow = np.zeros((h, w), np.float32)
    rng = np.random.default_rng(52)
    yy, xx = np.mgrid[0:h, 0:w]
    for cx, cy, rx, ry, a in ((320, 215, 80, 110, 1.0), (385, 330, 60, 80, .6), (715, 200, 60, 130, .8), (735, 330, 24, 80, .5), (930, 170, 26, 100, .4), (520, 330, 40, 90, .22), (60, 200, 40, 100, .5)):
        glow = np.maximum(glow, a * np.exp(-(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)))
    glow = np.clip(glow * (0.70 + 0.25 * grain(h, w, 53, 5000, (10, 60), 0.9) + .8 * (noise(h, w, (5, 60), 57, 3, .6) - .5)), 0, 1)
    im = mix(im, rgb(232, 172, 112), glow * 0.75)
    st = np.clip(noise(h, w, (2, 150), 58, 2, .5) * 3 - 2.1, 0, 1) * np.clip(noise(h, w, (4, 14), 59, 3) * 2 - .8, 0, 1)
    im = mix(im, rgb(248, 190, 130), st * .14)                              # crisp upright glints
    im = mix(im, rgb(30, 22, 24), np.clip((yy / h - 0.72) * 2.2, 0, 0.75))
    for x in (235, 560):
        im[:, x:x + 3] *= 0.55; im[:, x + 3:x + 5] *= 1.25
    return im


def ground(kind):
    s = 1024
    g = grain(s, s, 60, 26000, (8, 60), 0.12)
    n, n2 = noise(s, s, (4, 4), 61), noise(s, s, (22, 14), 62)
    if kind == "tar":
        im = mix(np.ones((s, s, 3), np.float32) * rgb(88, 76, 80), rgb(108, 92, 93), n)
        im = mix(im, rgb(60, 51, 57), np.clip(n2 * 2 - 1.2, 0, 1) * 0.28)
        f = gaussian_filter(np.random.default_rng(63).random((s, s)), (.7, 5), mode='wrap'); f = (f - f.mean()) / f.std()
        return gaussian_filter(im * (0.90 + 0.20 * g + .055 * f)[..., None], (.5, 1.2, 0), mode='wrap')
    im = mix(np.ones((s, s, 3), np.float32) * rgb(96, 70, 66), rgb(134, 100, 86), n)
    im *= (0.86 + 0.28 * g)[..., None]
    im = mix(im, rgb(52, 36, 38), np.clip(n2 * 2.2 - 1.3, 0, 1) * 0.6)
    for i in range(5):                                   # worn slab joints
        k = i * s // 5
        for ax in (0, 1):
            wob = (noise(1, s, (1, 12), 70 + i + ax * 9, 3)[0] * 6).astype(int)
            for d in range(4):
                if ax:
                    im[(k + wob + d) % s, np.arange(s)] *= 0.90
                else:
                    im[np.arange(s), (k + wob + d) % s] *= 0.90
    return im


def kerb():
    """One black block and one yellow block, chipped (tiles along u)."""
    h, w = 128, 512
    g = grain(h, w, 80, 2200, (5, 30), 0.5)
    y = mix(np.ones((h, w, 3), np.float32) * rgb(134, 86, 28), rgb(170, 112, 40), noise(h, w, (3, 8), 81))
    k = np.ones((h, w, 3), np.float32) * rgb(48, 38, 38)
    edge = 256 + (noise(h, 1, (8, 1), 83)[:, 0] * 26 - 13)
    im = mix(k, y, (np.arange(w)[None] > edge[:, None]).astype(np.float32))
    im = mix(im, rgb(104, 84, 74), np.clip(noise(h, w, (2, 70), 82, 4, 0.65) * 3.0 - 1.8, 0, 1) * np.where(np.arange(w) > 256, .75, .30)[None])
    im *= (0.86 + 0.28 * g)[..., None]
    im[-22:] *= np.linspace(1, 0.5, 22)[:, None, None]
    return im


def wood():
    s = 256
    g = gaussian_filter(np.random.default_rng(1).random((s, s)), (14, 0.8), mode="wrap")
    g = (g - g.min()) / (g.max() - g.min())
    im = mix(np.ones((s, s, 3), np.float32) * rgb(88, 54, 34), rgb(168, 112, 66), g)
    return im * (0.75 + 0.5 * grain(s, s, 90, 1400, (6, 50), 0.95))[..., None]


def boards():
    """Three hand-painted shop boards with the lettering worn off (4 rows)."""
    h, w = 1024, 1024
    out = np.zeros((h, w, 3), np.float32)
    for i, (a, b, ink) in enumerate((((150, 44, 38), (176, 66, 52), (206, 120, 92)), ((214, 146, 44), (234, 174, 72), (164, 92, 38)),
                                     ((92, 66, 88), (116, 86, 104), (74, 52, 74)), ((44, 82, 96), (66, 108, 116), (170, 160, 130)))):
        hh = 256
        g = grain(hh, w, 100 + i, 4200, (8, 60), 0.35)
        im = mix(np.ones((hh, w, 3), np.float32) * rgb(*a), rgb(*b), noise(hh, w, (3, 9), 110 + i))
        bars = np.zeros((hh, w), np.float32)
        spans = {0: ((84, 60, 700), (150, 30, 820)), 1: ((104, 330, 860),), 2: (), 3: ((110, 200, 800),)}[i]
        for y, x0, x1 in spans:
            bars[y:y + 34, x0:x1] = 1
        bars = gaussian_filter(bars, 2) * np.clip(noise(hh, w, (6, 24), 120 + i, 4) * 2.2 - 0.1, 0, 1)
        im = mix(im, rgb(*ink), bars * 1.0)
        im = mix(im, rgb(58, 38, 34), drips(hh, w, 0, 130 + i, 120, 0.55) * 0.7)
        im *= (0.92 + 0.16 * g)[..., None]
        im[:9] *= 0.45; im[-9:] *= 0.45
        out[i * 256:(i + 1) * 256] = im
    return out


def roofsheet():
    """Corrugated bridge roof: alternate blue and cream sheets."""
    h, w = 256, 512
    x = np.arange(w)
    im = np.where((x < w // 2)[None, :, None], rgb(74, 104, 142), rgb(214, 190, 158)) * np.ones((h, 1, 1), np.float32)
    im = im * (0.86 + 0.14 * np.sin(x / w * 2 * np.pi * 16))[None, :, None]
    im = mix(im, rgb(96, 62, 48), np.clip(noise(h, w, (10, 40), 140, 5, 0.7) * 3 - 2.1, 0, 1) * 0.7)
    return im * (0.92 + 0.16 * grain(h, w, 141, 3000, (8, 50), 0.8))[..., None]


def cloth(kind):
    """Neutral cloth multiplied over the garment colour (0.5 = unchanged)."""
    s = 512
    g = grain(s, s, 150, 7000, (6, 44), 0.7)
    n = noise(s, s, (5, 5), 151)
    v = 0.465 + 0.045 * g + 0.045 * n
    im = np.repeat(v[..., None], 3, -1)
    if kind == "denim":
        t = dabs(s, s, 9000, (6, 26), 152, 0.75, 0.7)
        im = mix(im * rgb(236, 244, 262), np.float32([0.60, 0.66, 0.76]), np.clip(t * 2 - .95, 0, 1) * 0.60)
        im *= (0.80 + 0.40 * dabs(s, s, 5000, (12, 60), 153, .92, .8))[..., None]
    if kind == "plaid":
        i = np.arange(s)
        band = lambda p, w: ((i % p) < w).astype(np.float32)
        a = band(64, 10) * 0.10 + band(32, 3) * 0.05
        im *= (1.04 - a[None] - a[:, None])[..., None]
    return im


def main():
    out = os.path.join(sys.argv[1], "art", "lane")
    os.makedirs(out, exist_ok=True)
    from lane_plan import facade_spec
    jobs = {"strokes": strokes, "facade": lambda: facade(facade_spec()), "windows": windows, "weather": weather, "tarp": tarp, "steel": steel,
            "tar": lambda: ground("tar"), "paving": lambda: ground("paving"), "kerb": kerb, "wood": wood, "boards": boards,
            "roofsheet": roofsheet, "cloth": lambda: cloth("plain"), "denim": lambda: cloth("denim"), "plaid": lambda: cloth("plaid")}
    only = sys.argv[2:]
    for k, f in jobs.items():
        if not only or k in only:
            save(f(), os.path.join(out, k + ".png"))
            print(k)


if __name__ == "__main__":
    main()
