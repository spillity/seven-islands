#!/usr/bin/env python3
"""Generates the city texture atlas (art/city_atlas.png) and its tile map
(src/art/atlas_tiles.gd).

Style rules (see the art bible): 32 px tiles, nearest-filtered in the engine,
hand-painted look, warm grime. Wall, ground and cloth tiles are near-white
and greyscale so the generator's vertex colour tints them; windows, signs,
faces and vehicle parts carry their own colour (drawn with a white vertex
colour). Deterministic: same seed, same atlas.

Needs Pillow and numpy:  python3 tools/art/gen_atlas.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
T = 32            # tile size in pixels
N = 16            # tiles per side (512 px atlas)
rng = np.random.default_rng(1947)
atlas = Image.new("RGBA", (T * N, T * N), (255, 255, 255, 255))
tiles = {}        # name -> (x, y, w, h) in tiles
_cursor = [0, 0, 0]  # x, y, row height


def place(name, img, w=1, h=1):
    """Pack a w x h tile image left to right, top to bottom."""
    x, y, rh = _cursor
    if x + w > N:
        x, y, rh = 0, y + rh, 0
    atlas.paste(img, (x * T, y * T))
    tiles[name] = (x, y, w, h)
    _cursor[:] = [x + w, y, max(rh, h)]


def noise(w, h, scale, amp):
    small = rng.random((max(1, h // scale), max(1, w // scale)))
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
    return (np.asarray(im).astype(np.float32) - 128.0) * amp / 128.0


def to_img(a, alpha=None):
    a = np.clip(a, 0, 255).astype(np.uint8)
    im = Image.fromarray(a, "RGB").convert("RGBA")
    if alpha is not None:
        im.putalpha(Image.fromarray(alpha.astype(np.uint8)))
    return im


def flat(rgb, amp=0.0, scale=2, w=T, h=T):
    a = np.zeros((h, w, 3), np.float32) + np.array(rgb, np.float32)
    if amp:
        n = noise(w, h, scale, amp) + noise(w, h, 1, amp * 0.4)
        a += n[:, :, None]
    return a


# ------------------------------------------------------------------ basics
place("white", to_img(flat((255, 255, 255))))
place("black", to_img(flat((18, 16, 15))))

# ------------------------------------------------------------------ walls
# One tile = one bay wide x one floor high. The window sits in the middle at
# about v 0.25..0.72 (generator places it there); mould streaks run down from
# the sill and from the floor slab. Near-white so the wall colour tints it.
for i in range(6):
    a = flat((236, 230, 222), 0)
    a += (noise(T, T, 8, 16) + noise(T, T, 3, 7) + noise(T, T, 1, 4))[:, :, None]
    stain = np.zeros((T, T), np.float32)
    cx = 16 + rng.integers(-2, 3)
    # streak under the sill (sill at y ~ 23 of 32, top of tile = top of floor)
    if rng.random() < 0.85:
        w = int(rng.integers(6, 13))
        x0 = cx - w // 2 + int(rng.integers(-2, 3))
        L = int(rng.integers(5, 10))
        for yy in range(23, min(T, 23 + L)):
            k = 1.0 - (yy - 23) / L
            stain[yy, x0:x0 + w] = np.maximum(stain[yy, x0:x0 + w], k * rng.uniform(0.25, 0.45))
    # streaks from the slab at the top of the floor
    for s in range(int(rng.integers(1, 4))):
        x0 = int(rng.integers(0, T - 4)); w = int(rng.integers(2, 6)); L = int(rng.integers(6, 22))
        for yy in range(0, L):
            stain[yy, x0:x0 + w] = np.maximum(stain[yy, x0:x0 + w], (1 - yy / L) * rng.uniform(0.2, 0.4))
    # damp patch
    if i % 2 == 1:
        px, py = int(rng.integers(0, 24)), int(rng.integers(0, 24))
        stain[py:py + 8, px:px + 8] = np.maximum(stain[py:py + 8, px:px + 8], 0.18)
    st = np.asarray(Image.fromarray((stain * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.9))).astype(np.float32) / 255
    st *= 0.8 + 0.4 * rng.random((T, T))
    mould = np.array([70, 74, 52], np.float32)
    a = a * (1 - st[:, :, None]) + mould * st[:, :, None]
    # slab line
    a[T - 2:T] *= 0.78
    place("wall_%d" % i, to_img(a))

side_x = []
# side and back walls: plaster with one framed, shuttered window per bay,
# under a sunshade, with its rain marks
for i in range(3):
    a = flat((236, 230, 222), 0)
    a += (noise(T, T, 8, 16) + noise(T, T, 3, 7))[:, :, None]
    x0 = 11 + int(rng.integers(-3, 4)); y0 = 9
    c3 = lambda *c: np.array(c, np.float32)
    a[y0 - 1:y0 + 13, x0 - 1:x0 + 11] = c3(84, 74, 68)              # frame
    if i == 0:                                                        # louvred leaves, one ajar
        a[y0:y0 + 12, x0:x0 + 10] = c3(96, 104, 88)
        a[y0:y0 + 12:2, x0:x0 + 10] = c3(62, 68, 58)
        a[y0:y0 + 12, x0 + 5:x0 + 8] = c3(34, 30, 34)
    elif i == 1:                                                      # panes behind bars, a curtain
        a[y0:y0 + 12, x0:x0 + 10] = c3(58, 62, 72)
        a[y0:y0 + 9, x0:x0 + 4] = c3(150, 96, 74)
        a[y0:y0 + 12, [x0 + 4, x0 + 7]] = c3(84, 74, 68)
        a[y0 + 4, x0:x0 + 10] = c3(84, 74, 68)
    else:                                                             # wooden leaves, upper lights open
        a[y0:y0 + 12, x0:x0 + 10] = c3(122, 88, 62)
        a[y0:y0 + 4, x0:x0 + 10] = c3(40, 36, 42)
        a[y0 + 5:y0 + 12:2, x0:x0 + 10] = c3(92, 64, 46)
        a[y0:y0 + 12, x0 + 5] = c3(56, 46, 42)
    a[y0 - 4:y0 - 2, x0 - 3:x0 + 13] = c3(206, 196, 182)             # sunshade and its shadow
    a[y0 - 2:y0, x0 - 2:x0 + 12] *= 0.62
    a[y0 + 13:y0 + 14, x0 - 2:x0 + 12] = c3(208, 198, 184)
    st = np.zeros((T, T), np.float32)
    for yy in range(y0 + 14, T):
        st[yy, x0:x0 + 10] = (1 - (yy - y0 - 14) / (T - y0 - 14)) * 0.5
    for s2 in range(2):
        xx = int(rng.integers(0, T - 3)); L = int(rng.integers(8, 26))
        for yy in range(L):
            st[yy, xx:xx + 3] = np.maximum(st[yy, xx:xx + 3], (1 - yy / L) * 0.3)
    a = a * (1 - st[:, :, None]) + np.array([70, 74, 52], np.float32) * st[:, :, None]
    a[T - 2:T] *= 0.8
    place("side_%d" % i, to_img(a))
    side_x.append(x0)

# plain plaster for parapets, sides and backs
a = flat((238, 232, 224), 10, 4)
place("plaster", to_img(a))

# ------------------------------------------------------------------ windows (own colour)
def window(kind, seed):
    r = np.random.default_rng(seed)
    im = Image.new("RGB", (T, T), (52, 40, 32))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, T - 1, T - 1], outline=(70, 56, 44))
    d.rectangle([1, 1, T - 2, T - 2], outline=(96, 78, 60))
    if kind == "shutter":
        col = [(70, 102, 78), (66, 98, 122), (128, 76, 46), (150, 120, 70)][seed % 4]
        d.rectangle([2, 2, 15, 29], fill=col); d.rectangle([16, 2, 29, 29], fill=col)
        dark = tuple(int(c * 0.62) for c in col)
        for yy in range(3, 29, 2):
            d.line([3, yy, 14, yy], fill=dark); d.line([17, yy, 28, yy], fill=dark)
        d.line([15, 2, 15, 29], fill=(40, 30, 24))
    elif kind == "half":
        col = [(70, 102, 78), (128, 76, 46)][seed % 2]
        d.rectangle([2, 2, 29, 29], fill=(30, 26, 28))
        d.rectangle([2, 2, 12, 29], fill=col)
        for yy in range(3, 29, 2):
            d.line([3, yy, 11, yy], fill=tuple(int(c * 0.62) for c in col))
        cc = tuple(int(v) for v in r.integers(110, 220, 3))
        d.rectangle([20, 2, 29, 29], fill=cc)
    elif kind == "grille":
        d.rectangle([2, 2, 29, 29], fill=(30, 30, 36))
        d.rectangle([3, 3, 14, 14], fill=(44, 50, 60))
        for xx in range(3, 30, 4):
            d.line([xx, 2, xx, 29], fill=(16, 16, 16))
        for yy in (10, 20):
            d.line([2, yy, 29, yy], fill=(16, 16, 16))
    elif kind == "curtain":
        d.rectangle([2, 2, 29, 29], fill=(38, 28, 24))
        cc = tuple(int(v) for v in r.integers(100, 230, 3))
        d.rectangle([2, 2, 11, 29], fill=cc)
        d.rectangle([22, 2, 29, 29], fill=tuple(int(v * 0.85) for v in cc))
        for xx in range(3, 11, 3):
            d.line([xx, 2, xx, 29], fill=tuple(int(v * 0.75) for v in cc))
    # sill
    d.rectangle([0, 29, T - 1, 31], fill=(150, 138, 120))
    return im.convert("RGBA")


for k, kind in enumerate(["shutter", "shutter", "shutter", "shutter", "half", "half", "grille", "grille", "curtain", "curtain"]):
    place("win_%d" % k, window(kind, k))

# ------------------------------------------------------------------ shop fronts
im = Image.new("RGB", (T, T), (122, 118, 110)); d = ImageDraw.Draw(im)
for yy in range(0, T, 2):
    d.line([0, yy, T, yy], fill=(96, 92, 86))
d.rectangle([0, 28, T, 31], fill=(70, 66, 60))
arr = np.asarray(im).astype(np.float32) + noise(T, T, 4, 10)[:, :, None]
place("shutter", to_img(arr))
for k in range(4):
    r = np.random.default_rng(100 + k)
    im = Image.new("RGB", (T, T), (34, 26, 20)); d = ImageDraw.Draw(im)
    for shelf in (8, 16, 24):
        d.line([0, shelf, T, shelf], fill=(90, 66, 44))
        x = 1
        while x < T - 3:
            w = int(r.integers(2, 5)); h = int(r.integers(3, 7))
            goods = [(170, 140, 96), (196, 170, 120), (150, 60, 44), (120, 120, 90), (210, 190, 150), (90, 110, 130), (200, 120, 50), (230, 220, 200)]
            d.rectangle([x, shelf - h, x + w - 1, shelf - 1], fill=goods[int(r.integers(0, len(goods)))])
            x += w + 1
    d.rectangle([0, 26, T, 31], fill=(150, 140, 126))   # counter
    place("shop_%d" % k, im.convert("RGBA"))

# ------------------------------------------------------------------ signs (2x1 tiles, own colour)
SIGNS = [
    ("SHREE SAI", (176, 40, 30), (250, 232, 180)),
    ("KAKA CHAI", (222, 170, 40), (60, 30, 20)),
    ("NEW LAXMI", (40, 70, 140), (240, 240, 240)),
    ("MEDICAL", (40, 110, 70), (250, 240, 200)),
    ("JAI HIND", (210, 90, 30), (255, 245, 220)),
    ("PATEL CO", (110, 30, 90), (250, 220, 120)),
    ("OM TAILOR", (236, 232, 220), (160, 30, 30)),
    ("SAI MART", (30, 120, 150), (250, 250, 230)),
]
try:
    font = ImageFont.load_default(size=11)
except TypeError:
    font = ImageFont.load_default()
for k, (text, bg, fg) in enumerate(SIGNS):
    im = Image.new("RGB", (64, 16), bg); d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 63, 15], outline=tuple(int(c * 0.55) for c in bg))
    tw = d.textlength(text, font=font)
    d.text(((64 - tw) / 2, 1), text, fill=fg, font=font)
    im = im.resize((64, 32), Image.NEAREST)
    arr = np.asarray(im).astype(np.float32) + noise(64, 32, 4, 8)[:, :, None]
    place("sign_%d" % k, to_img(arr), 2, 1)

# ------------------------------------------------------------------ ground (tinted)
a = flat((228, 226, 224), 14, 4)
for _ in range(5):
    x, y = rng.integers(0, T, 2); w, h = rng.integers(2, 5, 2)
    a[y:y + h, x:x + w] *= 0.86
place("asphalt", to_img(a))
im = Image.new("RGB", (T, T), (236, 228, 218)); d = ImageDraw.Draw(im)
for y in range(0, T, 8):
    d.line([0, y, T, y], fill=(200, 190, 178))
    off = 4 if (y // 8) % 2 else 0
    for x in range(off, T, 8):
        d.line([x, y, x, y + 7], fill=(200, 190, 178))
arr = np.asarray(im).astype(np.float32) + noise(T, T, 2, 12)[:, :, None]
place("paving", to_img(arr))
a = flat((230, 222, 208), 18, 3)
place("dust", to_img(a))
# sea: painted ripple bands (static; PS2-style water is a texture, not a sim)
a = flat((72, 118, 122), 6, 3)
for y in range(0, T, 4):
    for x in range(T):
        if (x + (y // 4) * 5) % 11 < 4:
            a[y, x] = a[y, x] * 1.22 + 10
        if (x + (y // 4) * 7) % 13 == 0:
            a[min(y + 1, T - 1), x] = a[y, x] * 0.82
place("water", to_img(a))
a = flat((206, 182, 142), 16, 2)
for _ in range(24):
    x, y = rng.integers(0, T, 2)
    a[y, x] *= 0.84
place("sand", to_img(a))
a = flat((104, 128, 72), 20, 3) + noise(T, T, 2, 14)[:, :, None] * np.array([0.6, 1.0, 0.4])
for _ in range(10):
    x, y = rng.integers(0, T - 3, 2)
    a[y:y + 3, x:x + 3] = (172, 150, 110)
place("grass", to_img(a))
a = flat((150, 140, 128), 30, 1)
place("ballast", to_img(a))
im = Image.new("RGB", (T, T), (110, 92, 72)); d = ImageDraw.Draw(im)
d.rectangle([0, 0, 31, 3], fill=(80, 66, 52)); d.rectangle([0, 28, 31, 31], fill=(80, 66, 52))
arr = np.asarray(im).astype(np.float32) + noise(T, T, 2, 10)[:, :, None]
place("sleeper", to_img(arr))
im = Image.new("RGB", (T, T), (196, 186, 170)); d = ImageDraw.Draw(im)
for y in range(0, T, 8):
    d.line([0, y, T, y], fill=(150, 140, 126))
    off = 8 if (y // 8) % 2 else 0
    for x in range(off, T, 16):
        d.line([x, y, x, y + 7], fill=(150, 140, 126))
arr = np.asarray(im).astype(np.float32) + noise(T, T, 2, 14)[:, :, None]
arr[24:, :] *= 0.72   # wet line at the foot
place("stone", to_img(arr))
im = Image.new("RGB", (T, T), (222, 178, 40)); d = ImageDraw.Draw(im)
d.rectangle([16, 0, 31, 31], fill=(28, 26, 24))
arr = np.asarray(im).astype(np.float32) + noise(T, T, 2, 10)[:, :, None]
place("kerb", to_img(arr))

# ------------------------------------------------------------------ props and cloth (tinted)
a = flat((240, 240, 240), 0)
for x in range(0, T, 6):
    a[:, x:x + 2] *= 0.82
a += noise(T, T, 3, 10)[:, :, None]
place("tarp", to_img(a))
a = flat((236, 234, 230), 6, 2)
place("cloth", to_img(a))
a = flat((240, 240, 240), 0)
for i in range(0, T, 8):
    a[:, i:i + 4] *= 0.7
    a[i:i + 4, :] *= 0.8
a += noise(T, T, 1, 8)[:, :, None]
place("plaid", to_img(a))
a = flat((236, 236, 240), 0) + noise(T, T, 1, 18)[:, :, None]
a[:, ::3] *= 0.9
place("denim", to_img(a))
a = flat((226, 220, 214), 0)
for x in range(0, T, 3):
    a[:, x] *= 0.75
a += noise(T, T, 2, 8)[:, :, None]
place("metal", to_img(a))
im = Image.new("RGB", (T, T), (214, 210, 200)); d = ImageDraw.Draw(im)
d.rectangle([3, 4, 28, 27], fill=(90, 90, 92))
for y in range(5, 27, 2):
    d.line([4, y, 27, y], fill=(60, 60, 62))
place("ac", im.convert("RGBA"))
a = flat((150, 110, 80), 0)
for x in range(0, T, 4):
    a[:, x:x + 1] *= 0.7
a += noise(T, T, 2, 18)[:, :, None]
place("bark", to_img(a))

# railing: bars with alpha (cutout material)
alpha = np.zeros((T, T), np.float32)
alpha[0:3, :] = 255; alpha[T - 3:, :] = 255
for x in range(1, T, 4):
    alpha[:, x:x + 1] = 255
alpha[14:16, :] = 255
place("railing", to_img(flat((60, 60, 58), 6, 2), alpha))

# leaves are drawn large at the foot of the atlas (see "leaves" near the end);
# their old places stay empty so that no other tile moves
_cursor[0] += 2

# laundry pieces (own colour, small)
for k, c in enumerate([(210, 60, 70), (60, 100, 200), (240, 200, 60), (236, 236, 230), (80, 160, 100), (220, 130, 170)]):
    a = flat(c, 10, 2)
    if k % 2:
        a[:, ::6] *= 0.75   # stripes
    place("laundry_%d" % k, to_img(a))

# ------------------------------------------------------------------ people (own colour)
SKIN = (240, 232, 226)   # near-white: tinted by each person's skin colour

def face(kind):
    """Front of the head: painted brows, eyes, nose and a smile."""
    im = Image.new("RGB", (T, T), SKIN); d = ImageDraw.Draw(im)
    hair = (24, 20, 20)
    d.rectangle([0, 0, 31, 6], fill=hair)              # hairline
    d.rectangle([6, 11, 12, 12], fill=hair); d.rectangle([19, 11, 25, 12], fill=hair)  # brows
    d.rectangle([7, 14, 11, 16], fill=(240, 236, 228)); d.rectangle([20, 14, 24, 16], fill=(240, 236, 228))
    d.rectangle([9, 14, 10, 16], fill=(30, 22, 18)); d.rectangle([21, 14, 22, 16], fill=(30, 22, 18))
    d.rectangle([15, 15, 16, 21], fill=(196, 172, 160))  # nose shadow
    if kind == "mo":
        d.rectangle([10, 22, 21, 24], fill=hair)       # moustache
        d.rectangle([12, 25, 19, 26], fill=(120, 60, 50))
    elif kind == "f":
        d.rectangle([11, 24, 20, 26], fill=(150, 60, 60))
        d.point([(10, 24), (21, 24)], fill=(130, 70, 60))
        d.rectangle([0, 0, 4, 31], fill=hair); d.rectangle([27, 0, 31, 31], fill=hair)
    else:
        d.rectangle([11, 24, 20, 26], fill=(240, 236, 228))   # open smile, teeth
        d.line([11, 24, 20, 24], fill=(110, 50, 44)); d.line([11, 26, 20, 26], fill=(110, 50, 44))
    arr = np.asarray(im).astype(np.float32) + noise(T, T, 2, 6)[:, :, None]
    return to_img(arr)

for k in ["m", "mo", "f"]:
    place("face_" + k, face(k))


def face_painted(kind):
    """Face paint for the modelled heads (eyes are real geometry): brows,
    nose shade, lips and moustache over skin. Mapped from brow to chin."""
    im = Image.new("RGB", (T, T), SKIN); d = ImageDraw.Draw(im)
    hair = (30, 24, 22)
    d.rectangle([4, 3, 12, 5], fill=hair); d.rectangle([19, 3, 27, 5], fill=hair)        # brows
    d.rectangle([7, 8, 12, 9], fill=(200, 176, 164)); d.rectangle([19, 8, 24, 9], fill=(200, 176, 164))  # lid shade
    d.rectangle([14, 11, 17, 19], fill=(214, 190, 178))                                  # nose bridge shade
    d.rectangle([13, 19, 18, 20], fill=(176, 146, 134))                                  # nostrils
    if kind == "mo":
        d.rectangle([9, 21, 22, 23], fill=hair)
        d.rectangle([11, 24, 20, 25], fill=(150, 82, 74))
    elif kind == "f":
        d.rectangle([11, 23, 20, 24], fill=(176, 70, 72)); d.rectangle([12, 25, 19, 26], fill=(150, 60, 62))
    else:
        d.rectangle([11, 24, 20, 25], fill=(160, 96, 86))
    if kind == "stubble":
        pass
    arr = np.asarray(im).astype(np.float32) + noise(T, T, 2, 5)[:, :, None]
    return to_img(arr)


for k in ["m", "mo", "f"]:
    place("face2_" + k, face_painted(k))
place("skin", to_img(flat(SKIN, 6, 2)))
place("hair", to_img(flat((26, 22, 22), 6, 1)))
place("hair_back", to_img(flat((22, 18, 18), 0) + np.tile(np.arange(T)[None, :, None] % 3 == 0, (T, 1, 3)) * 10))
a = flat((240, 240, 236), 0)
a[20:24, :] *= 0.6
place("shoe", to_img(a))

# ------------------------------------------------------------------ vehicles (own colour)
im = Image.new("RGB", (T, T), (22, 22, 22)); d = ImageDraw.Draw(im)
d.ellipse([2, 2, 29, 29], fill=(30, 30, 30)); d.ellipse([9, 9, 22, 22], fill=(150, 150, 146)); d.ellipse([13, 13, 18, 18], fill=(60, 60, 60))
place("wheel", im.convert("RGBA"))
a = flat((52, 62, 74), 0)
for i in range(T):
    a[i, max(0, i - 10):i] += 26     # sky reflection band
place("glass", to_img(a))
im = Image.new("RGB", (T, T), (20, 20, 20)); d = ImageDraw.Draw(im)
d.rectangle([2, 8, 9, 22], fill=(236, 230, 200)); d.rectangle([22, 8, 29, 22], fill=(236, 230, 200))
for x in range(12, 21, 2):
    d.line([x, 10, x, 22], fill=(150, 150, 146))
d.rectangle([0, 26, 31, 30], fill=(180, 178, 172))
place("car_front", im.convert("RGBA"))
im = Image.new("RGB", (T, T), (20, 20, 20)); d = ImageDraw.Draw(im)
d.rectangle([2, 6, 8, 20], fill=(200, 40, 30)); d.rectangle([23, 6, 29, 20], fill=(200, 40, 30))
d.rectangle([2, 14, 8, 20], fill=(230, 140, 40)); d.rectangle([23, 14, 29, 20], fill=(230, 140, 40))
d.rectangle([11, 10, 20, 18], fill=(222, 170, 20))
d.rectangle([0, 25, 31, 29], fill=(180, 178, 172))
place("car_rear", im.convert("RGBA"))
a = flat((236, 236, 236), 6, 2)
a[24:, :] *= 0.75     # road dirt along the bottom of every panel
a[28:, :] *= 0.8
place("panel", to_img(a))
im = Image.new("RGB", (T * 2, T), (180, 36, 28)); d = ImageDraw.Draw(im)
for x in range(2, 62, 8):
    d.rectangle([x, 3, x + 6, 13], fill=(40, 34, 36)); d.rectangle([x, 18, x + 6, 27], fill=(40, 34, 36))
d.rectangle([0, 15, 63, 16], fill=(232, 204, 150)); d.rectangle([0, 29, 63, 31], fill=(90, 24, 20))
place("bus_side", im.convert("RGBA"), 2, 1)


# ------------------------------------------------------------------ street kits (StreetKit)
# Appended after everything else so the rng order, and so every older tile,
# stays exactly as it was. Ground tiles near-white (tinted per district).
srng = np.random.default_rng(2611)


def snoise(w, h, scale, amp):
    small = srng.random((max(1, h // scale), max(1, w // scale)))
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
    return (np.asarray(im).astype(np.float32) - 128.0) * amp / 128.0


def sflat(rgb, amp=0.0, scale=2):
    a = np.zeros((T, T, 3), np.float32) + np.array(rgb, np.float32)
    if amp:
        a += (snoise(T, T, scale, amp) + snoise(T, T, 1, amp * 0.4))[:, :, None]
    return a


# fresh dark tar, fine aggregate
a = sflat((200, 200, 202), 10, 1)
place("asphalt_new", to_img(a))
# old faded tar: lighter, cracks
a = sflat((242, 240, 236), 16, 3)
for _ in range(3):
    x, y = srng.integers(0, T, 2)
    for k in range(10):
        a[(y + k) % T, (x + srng.integers(-1, 2) + k // 3) % T] *= 0.7
place("asphalt_faded", to_img(a))
# patched tar: rectangles of newer, darker tar with seams
a = sflat((232, 230, 228), 14, 3)
for _ in range(3):
    x, y = srng.integers(0, T - 8, 2); w, h = srng.integers(6, 14, 2)
    a[y:y + h, x:x + w] *= 0.88
    a[y:y + h, x:x + 1] *= 0.9; a[y:y + 1, x:x + w] *= 0.9
place("asphalt_patch", to_img(a))
# white-topped concrete road: panels with dark joints
a = sflat((246, 244, 238), 8, 2)
a[:, 0:1] *= 0.8; a[0:1, :] *= 0.8
a[srng.integers(4, 28), :] *= 0.9
place("concrete_road", to_img(a))
# basalt setts (Fort lanes)
im = Image.new("RGB", (T, T), (150, 148, 150)); d = ImageDraw.Draw(im)
for y in range(0, T, 6):
    off = 3 if (y // 6) % 2 else 0
    for x in range(-off, T, 7):
        c = int(srng.integers(178, 222))
        d.rectangle([x + 1, y + 1, x + 5, y + 4], fill=(c, c - 2, c - 6))
arr = np.asarray(im).astype(np.float32) + snoise(T, T, 1, 10)[:, :, None]
place("cobble", to_img(arr))
# interlocking paver blocks, two greys
im = Image.new("RGB", (T, T), (150, 146, 140)); d = ImageDraw.Draw(im)
for y in range(0, T, 8):
    for x in range(0, T, 8):
        c = 226 if ((x + y) // 8) % 2 else 200
        d.polygon([(x + 1, y + 2), (x + 4, y + 1), (x + 7, y + 2), (x + 7, y + 6), (x + 4, y + 7), (x + 1, y + 6)], fill=(c, c - 4, c - 10))
arr = np.asarray(im).astype(np.float32) + snoise(T, T, 2, 8)[:, :, None]
place("pavers", to_img(arr))
# terracotta and cream checker tiles (shop fronts, Girgaon) - own colour
im = Image.new("RGB", (T, T), (120, 80, 64)); d = ImageDraw.Draw(im)
for y in range(0, T, 8):
    for x in range(0, T, 8):
        col = (176, 84, 58) if ((x + y) // 8) % 2 else (216, 196, 160)
        d.rectangle([x, y, x + 6, y + 6], fill=col)
arr = np.asarray(im).astype(np.float32) + snoise(T, T, 2, 10)[:, :, None]
for _ in range(4):
    x, y = srng.integers(0, T - 4, 2)
    arr[y:y + 4, x:x + 4] *= 0.75     # chipped, dirty tiles
place("tiles_red", to_img(arr))
# Shahabad stone slabs: big yellow-grey slabs, worn smooth
im = Image.new("RGB", (T, T), (150, 142, 120)); d = ImageDraw.Draw(im)
for y in range(0, T, 16):
    off = 8 if (y // 16) % 2 else 0
    for x in range(-off, T, 16):
        c = int(srng.integers(214, 238))
        d.rectangle([x + 1, y + 1, x + 15, y + 15], fill=(c, c - 6, c - 26))
arr = np.asarray(im).astype(np.float32) + snoise(T, T, 3, 10)[:, :, None]
place("shahabad", to_img(arr))
# plain footpath concrete with joints
a = sflat((236, 232, 226), 12, 2)
a[0:1, :] *= 0.72
a[16:17, :] *= 0.72
place("concrete_foot", to_img(a))
# beaten earth (mill district edges)
a = sflat((214, 190, 160), 22, 3)
for _ in range(30):
    x, y = srng.integers(0, T, 2)
    a[y, x] *= 0.8
place("mud", to_img(a))
# kerb paints, own colour, striped along the kerb
for name, c1, c2 in [("kerb_wb", (232, 230, 222), (30, 30, 30)), ("kerb_rw", (196, 52, 40), (232, 228, 220)),
                     ("kerb_plain", (176, 170, 160), (164, 158, 150))]:
    im = Image.new("RGB", (T, T), c1); d = ImageDraw.Draw(im)
    d.rectangle([16, 0, 31, 31], fill=c2)
    arr = np.asarray(im).astype(np.float32) + snoise(T, T, 2, 10)[:, :, None]
    arr[26:, :] *= 0.7     # road grime along the foot
    place(name, to_img(arr))
# decals (cutout, alpha-tested): manhole, pothole, oil, paan, puddle, grate
im = Image.new("RGBA", (T, T), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.ellipse([1, 1, 30, 30], fill=(70, 68, 66, 255)); d.ellipse([4, 4, 27, 27], fill=(96, 92, 88, 255))
for k in range(5, 27, 4):
    d.line([5, k, 26, k], fill=(70, 66, 62, 255))
place("manhole", im)
al = np.zeros((T, T), np.float32)
yy, xx = np.mgrid[0:T, 0:T]
r = np.hypot(xx - 15.5, (yy - 15.5) * 1.3) + snoise(T, T, 3, 6)
al = (r < 13).astype(np.float32) * 255
a = sflat((60, 56, 52), 18, 2)
a[r > 10] = (120, 112, 104)
place("pothole", to_img(a, al))
r = np.hypot(xx - 15.5, yy - 15.5) + snoise(T, T, 4, 9)
al = np.clip((14 - r) * 60, 0, 255) * (srng.random((T, T)) < np.clip((14 - r) / 6, 0, 1))
place("oil_stain", to_img(sflat((86, 78, 84), 8, 2), al))
al = np.zeros((T, T)); 
for _ in range(9):
    cx, cy = srng.integers(6, 26, 2); rr = srng.integers(1, 5)
    al[np.hypot(xx - cx, yy - cy) < rr] = 255
place("paan_stain", to_img(sflat((150, 36, 30), 10, 2), al))
r = np.hypot((xx - 15.5) * 0.8, yy - 15.5) + snoise(T, T, 4, 7)
al = (r < 13).astype(np.float32) * 255
a = sflat((176, 150, 172), 8, 3)          # the evening sky in it
a[(r > 10.5)] *= 0.6
place("puddle", to_img(a, al))
im = Image.new("RGBA", (T, T), (26, 24, 22, 255)); d = ImageDraw.Draw(im)
for x in range(2, T, 4):
    d.line([x, 2, x, 29], fill=(96, 92, 86, 255), width=2)
place("grate", im)
# open gutter: dark wet channel
a = sflat((70, 66, 60), 14, 2)
a[:, 0:3] *= 1.6; a[:, 29:] *= 1.6
place("gutter", to_img(a))

# ------------------------------------------------------------------ areas
# Building parts for the area facades (src/world/facades). All near-white, so
# the vertex colour (wall, trim, wood or roof colour of the area) tints them;
# glass and openings are dark enough to stay dark under any tint. New tiles go
# at the end of this block, so no earlier tile ever moves.
arng = np.random.default_rng(1995)


def aflat(v, amp=0.0, scale=2):
    a = np.zeros((T, T, 3), np.float32) + (np.array(v, np.float32) if hasattr(v, "__len__") else float(v))
    small = arng.random((T // scale, T // scale))
    n = np.asarray(Image.fromarray((small * 255).astype(np.uint8)).resize((T, T), Image.BILINEAR)).astype(np.float32) - 128.0
    return a + (n * amp / 128.0)[:, :, None]


def apic(v, amp=8.0):
    im = Image.fromarray(np.clip(aflat(v, amp), 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    return im, ImageDraw.Draw(im)


GLASS, GLASS2, HOLE = (52, 62, 70, 255), (92, 108, 116, 255), (34, 30, 30, 255)

# Mangalore tiles: rows of rounded tiles, each row shading the next
a = aflat(236, 22, 2)
for y in range(T):
    a[y] *= [0.62, 0.86, 1.0, 1.04, 1.0, 0.96, 0.9, 0.8][y % 8]
for x in range(T):
    a[:, x] *= [0.78, 0.98, 1.04, 0.98][x % 4]
place("roof_tile", to_img(a))
# brick in running bond
a = aflat(222, 34, 1)
for y in range(T):
    for x in range(T):
        if y % 4 == 3 or (x + (4 if (y // 4) % 2 else 0)) % 8 == 7:
            a[y, x] = 250
place("brick", to_img(a))
# dressed stone blocks
a = aflat(238, 20, 2)
for y in range(T):
    for x in range(T):
        if y % 8 == 7 or (x + (8 if (y // 8) % 2 else 0)) % 16 == 15:
            a[y, x] *= 0.74
        elif y % 8 == 0:
            a[y, x] *= 1.05
place("ashlar", to_img(a))


def bay(draw_window):
    """One wall bay with its window: what a facade shows from far away."""
    im, d = apic(244, 10)
    draw_window(d)
    arr = np.asarray(im).astype(np.float32)[:, :, :3]
    arr[24:27, 9:23] *= 0.9      # damp under the sill
    return to_img(arr)


def w_plain(d):
    d.rectangle([9, 8, 22, 22], fill=(206, 202, 194, 255)); d.rectangle([10, 9, 21, 21], fill=GLASS)
    d.line([15, 9, 15, 21], fill=(150, 146, 138, 255)); d.line([8, 7, 23, 7], fill=(196, 192, 184, 255))


def w_arch(d):
    d.pieslice([8, 4, 23, 19], 180, 360, fill=(252, 250, 244, 255)); d.rectangle([8, 11, 23, 24], fill=(252, 250, 244, 255))
    d.pieslice([10, 6, 21, 17], 180, 360, fill=GLASS); d.rectangle([10, 11, 21, 23], fill=GLASS)
    d.line([15, 6, 15, 23], fill=(170, 160, 146, 255)); d.line([10, 12, 21, 12], fill=(170, 160, 146, 255))


def w_band(d):
    d.rectangle([2, 8, 29, 10], fill=(255, 255, 252, 255)); d.rectangle([3, 11, 28, 21], fill=GLASS)
    for x in (9, 15, 22):
        d.line([x, 11, x, 21], fill=(196, 192, 184, 255))
    d.line([3, 11, 28, 11], fill=(30, 32, 34, 255)); d.rectangle([2, 22, 29, 22], fill=(214, 210, 202, 255))


def w_louvre(d):
    d.rectangle([8, 6, 23, 28], fill=(200, 194, 184, 255))
    for x0 in (9, 16):
        d.rectangle([x0, 7, x0 + 6, 27], fill=(150, 140, 126, 255))
        for y in range(8, 27, 2):
            d.line([x0, y, x0 + 6, y], fill=(96, 88, 78, 255))


place("bay_plain", bay(w_plain))
place("bay_arch", bay(w_arch))
place("bay_band", bay(w_band))
place("bay_louvre", bay(w_louvre))
# close-up windows: fill the whole tile, frame takes the tint
im, d = apic(244, 6)                       # deco: wide steel casement, three lights
d.rectangle([2, 3, 29, 28], fill=GLASS)
for x0, c in ((3, GLASS2), (12, GLASS), (21, GLASS2)):
    d.rectangle([x0, 4, x0 + 7, 27], fill=c)
for x in (2, 11, 20, 29):
    d.line([x, 2, x, 29], fill=(238, 236, 230, 255), width=1)
for y in (3, 11, 19, 28):
    d.line([2, y, 29, y], fill=(238, 236, 230, 255))
place("win_deco", im)
im = Image.new("RGBA", (T, T), (0, 0, 0, 255)); im.paste(apic(248, 8)[0]); d = ImageDraw.Draw(im)   # arched, stone head
d.pieslice([4, 1, 27, 24], 180, 360, fill=(206, 196, 178, 255)); d.pieslice([6, 3, 25, 22], 180, 360, fill=GLASS)
d.rectangle([6, 12, 25, 30], fill=GLASS); d.rectangle([5, 12, 5, 30], fill=(206, 196, 178, 255)); d.rectangle([26, 12, 26, 30], fill=(206, 196, 178, 255))
for x in (11, 16, 21):
    d.line([x, 13, x, 30], fill=(150, 128, 104, 255))
d.rectangle([6, 12, 25, 13], fill=(150, 128, 104, 255)); d.line([6, 21, 25, 21], fill=(150, 128, 104, 255))
d.line([16, 3, 16, 12], fill=(150, 128, 104, 255)); d.rectangle([14, 0, 18, 3], fill=(255, 252, 244, 255))
place("win_arch", im)
im, d = apic(232, 10)                      # tall louvred double door
for x0 in (2, 17):
    d.rectangle([x0, 2, x0 + 12, 30], fill=(214, 210, 202, 255))
    for y in range(4, 29, 2):
        d.line([x0 + 2, y, x0 + 10, y], fill=(132, 126, 118, 255))
    d.rectangle([x0 + 1, 15, x0 + 11, 16], fill=(222, 218, 210, 255))
d.line([15, 1, 15, 31], fill=(40, 34, 30, 255), width=2)
place("win_louvre", im)
im, d = apic(238, 6)                       # sliding aluminium window, one pane open
d.rectangle([2, 3, 29, 28], fill=GLASS); d.rectangle([3, 4, 15, 27], fill=GLASS2); d.rectangle([17, 4, 28, 27], fill=HOLE)
d.rectangle([18, 5, 22, 27], fill=(150, 120, 110, 255)); d.line([16, 3, 16, 28], fill=(236, 234, 230, 255), width=2)
place("win_slide", im)
# tower and office skins: one tile is one floor and one bay
a = aflat((150, 196, 204), 16, 4)
a[:12] *= 1.1; a[24:28] *= 0.62; a[28:] *= 0.8
a[:, 15:16] *= 0.66; a[:, 31:] *= 0.66
place("curtain", to_img(a))
im, d = apic(238, 8)                       # concrete frame, ribbon window under a fin
d.rectangle([0, 9, 31, 22], fill=GLASS); d.rectangle([0, 9, 31, 11], fill=(28, 30, 34, 255))
for x in (0, 8, 16, 24):
    d.line([x, 10, x, 22], fill=(176, 174, 168, 255))
d.rectangle([12, 14, 15, 22], fill=GLASS2); d.rectangle([0, 6, 31, 8], fill=(255, 255, 252, 255))
place("ribbon", im)
im, d = apic(236, 8)                       # flats: balcony bay beside a window bay
d.rectangle([2, 5, 17, 27], fill=HOLE); d.rectangle([4, 7, 9, 26], fill=GLASS2); d.rectangle([2, 19, 17, 27], fill=(214, 224, 226, 255))
d.line([2, 19, 17, 19], fill=(150, 150, 148, 255)); d.rectangle([21, 9, 29, 21], fill=GLASS); d.line([25, 9, 25, 21], fill=(200, 198, 192, 255))
d.rectangle([0, 28, 31, 30], fill=(205, 202, 194, 255))
place("flats", im)
im, d = apic(222, 10)                      # parking podium: open slots
for y in (6, 20):
    d.rectangle([0, y, 31, y + 7], fill=(44, 42, 42, 255))
for x in (0, 16):
    d.rectangle([x, 0, x + 1, 31], fill=(196, 192, 184, 255))
place("podium", im)

# cutouts: deco railing with a wave, palm frond, carved timber eave board
im = Image.new("RGBA", (T, T), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.rectangle([0, 1, 31, 3], fill=(235, 233, 226, 255)); d.rectangle([0, 28, 31, 30], fill=(235, 233, 226, 255))
for x in range(T):
    y = int(15 + 7 * np.sin(x / 32.0 * 2 * np.pi))
    d.rectangle([x, y, x, y + 2], fill=(235, 233, 226, 255))
for x in (0, 8, 16, 24):
    d.rectangle([x, 3, x, 28], fill=(210, 208, 200, 255))
place("rail_deco", im)
_cursor[0] += 1      # the palm frond is drawn large at the foot of the atlas
im = Image.new("RGBA", (T, T), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.rectangle([0, 0, 31, 12], fill=(238, 234, 226, 255))
for x in range(0, T, 8):
    d.pieslice([x, 4, x + 7, 24], 0, 180, fill=(238, 234, 226, 255)); d.ellipse([x + 2, 6, x + 5, 9], fill=(0, 0, 0, 0))
place("eave", im)

# ------------------------------------------------------------------ leaves
# A clump of pointed leaves on twigs for the cutout cards, 2 variants. The
# cards are metres across, so these tiles are 128 px: at 32 px a leaf was a
# square block. Drawn four times over size and scaled down for clean edges.
def leaf_clump(k):
    r = np.random.default_rng(10 + k)
    S = 4 * 128
    base = np.array([[104, 108, 47], [75, 92, 43]][k], np.float32)
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def leaf(cx, cy, ang, ln, wd, shade):
        ax = np.array([np.cos(ang), np.sin(ang)]); sd = np.array([-ax[1], ax[0]])
        c = np.array([cx, cy])
        col = base * shade
        half = [(-0.5, 0.0), (-0.3, 0.36), (-0.05, 0.5), (0.22, 0.36), (0.5, 0.0)]
        for sign, lit_side in ((1.0, 1.08), (-1.0, 0.86)):       # folded along the midrib
            pts = [tuple(c + ax * u * ln + sd * v * wd * sign) for u, v in half]
            d.polygon(pts, fill=tuple(int(v) for v in np.clip(col * lit_side, 0, 255)) + (255,))
        d.line([tuple(c - ax * ln * 0.45), tuple(c + ax * ln * 0.3)],
               fill=tuple(int(v) for v in np.clip(col * 1.28, 0, 255)) + (255,), width=3)

    # three layers, dark and deep first, lit leaves last and higher up
    for layer, (count, reach, tone, lift) in enumerate(((70, 0.33, 0.62, 0.03), (80, 0.37, 0.88, 0.0), (55, 0.35, 1.14, -0.05))):
        for i in range(count):
            a = r.random() * 2 * np.pi
            rad = np.sqrt(r.random()) * reach * S
            x = S / 2 + np.cos(a) * rad
            y = S / 2 + np.sin(a) * rad + lift * S
            ang = a + r.uniform(-0.9, 0.9) if rad > 0.2 * S else r.random() * 2 * np.pi
            ln = r.uniform(0.13, 0.19) * S
            shade = tone * r.uniform(0.85, 1.18) * (1.14 - 0.3 * y / S)
            leaf(x, y, ang, ln, ln * r.uniform(0.46, 0.6), shade)
    # loose leaves standing out of the rim, so the edge of a crown is feathery
    for i in range(34):
        a = i * 2 * np.pi / 34 + r.uniform(-0.1, 0.1)
        rad = r.uniform(0.37, 0.43) * S
        ln = r.uniform(0.12, 0.16) * S
        leaf(S / 2 + np.cos(a) * rad, S / 2 + np.sin(a) * rad, a + r.uniform(-0.5, 0.5), ln, ln * r.uniform(0.42, 0.55),
             r.uniform(0.7, 1.1))
    im = im.resize((128, 128), Image.LANCZOS)
    px = np.asarray(im).astype(np.float32)
    al = px[:, :, 3]
    # colour under the holes too, or the smaller mips get dark fringes
    rgb = np.where(al[:, :, None] > 8, px[:, :, :3], (px[:, :, :3][al > 200]).mean(axis=0))
    return to_img(rgb, al)


for k in range(2):
    atlas.paste(leaf_clump(k), (k * 4 * T, 12 * T))
    tiles["leaves_%d" % k] = (k * 4, 12, 4, 4)


def palm_frond():
    """A coconut frond, its point to the left: a rib and slender leaflets."""
    r = np.random.default_rng(12)
    W, H = 4 * 128, 4 * 64
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    mid = H / 2
    for i in range(27):
        x = 22 + i * 18.0
        reach = (mid - 6) * (0.22 + 0.78 * np.sin((x + 40) / (W + 80) * np.pi))
        for side in (-1, 1):
            tip = (x - reach * 0.55 + r.uniform(-6, 6), mid + side * reach * r.uniform(0.86, 1.0))
            g = r.uniform(0.82, 1.14) * (1.1 if side < 0 else 0.9)
            col = tuple(int(min(255, v * g)) for v in (84, 124, 44)) + (255,)
            d.polygon([(x - 5, mid), (x + 11, mid), ((x + tip[0]) / 2 + 9, (mid + tip[1]) / 2), tip,
                       ((x + tip[0]) / 2 - 7, (mid + tip[1]) / 2)], fill=col)
    d.line([2, mid, W, mid], fill=(128, 136, 62, 255), width=9)
    px = np.asarray(im.resize((128, 64), Image.LANCZOS)).astype(np.float32)
    al = px[:, :, 3]
    rgb = np.where(al[:, :, None] > 8, px[:, :, :3], (px[:, :, :3][al > 200]).mean(axis=0))
    return to_img(rgb, al)


def blossom():
    """Gulmohar in flower: a clump of small five-petalled heads, pale so the tree tints it."""
    r = np.random.default_rng(13)
    S = 4 * 128
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    for i in range(230):
        a = r.random() * 2 * np.pi
        rad = np.sqrt(r.random()) * 0.42 * S
        x, y = S / 2 + np.cos(a) * rad, S / 2 + np.sin(a) * rad
        tone = r.uniform(0.55, 1.05) * (1.12 - 0.3 * y / S)
        col = np.array([255, 236, 224] if r.random() < 0.88 else [255, 255, 130], np.float32) * tone
        col = tuple(int(v) for v in np.clip(col, 0, 255)) + (255,)
        spin, p = r.random() * 7.0, r.uniform(10, 15)
        for k in range(5):
            b = spin + k * 2 * np.pi / 5
            cx, cy = x + np.cos(b) * p, y + np.sin(b) * p
            d.ellipse([cx - p * 0.68, cy - p * 0.68, cx + p * 0.68, cy + p * 0.68], fill=col)
    px = np.asarray(im.resize((128, 128), Image.LANCZOS)).astype(np.float32)
    al = px[:, :, 3]
    rgb = np.where(al[:, :, None] > 8, px[:, :, :3], (px[:, :, :3][al > 200]).mean(axis=0))
    return to_img(rgb, al)


def produce():
    """A heap seen close: round things lit from above with shade between. Pale,
    so the stall's own colour makes it limes, onions, flour balls or blooms."""
    r = np.random.default_rng(14)
    S = 4 * 64
    im = Image.new("RGB", (S, S), (118, 108, 104)); d = ImageDraw.Draw(im)
    step, p = S // 4, S // 8 + 5
    for j in range(4):
        for i in range(4):
            x = i * step + (j % 2) * step // 2 + int(r.integers(-4, 5))
            y = j * step + int(r.integers(-4, 5))
            t = r.uniform(0.86, 1.05)
            for dx in (-S, 0, S):                   # it repeats
                for dy in (-S, 0, S):
                    for k, (k_r, lum, off) in enumerate(((1.0, 196, 0.0), (0.72, 238, 0.18), (0.24, 255, 0.45))):
                        q = p * k_r
                        cx, cy = x + dx - p * off * 0.6, y + dy - p * off
                        v = int(min(255, lum * t))
                        d.ellipse([cx - q, cy - q, cx + q, cy + q], fill=(v, v, v))
    return im.resize((64, 64), Image.LANCZOS).convert("RGBA")


atlas.paste(produce(), (8 * T, 14 * T))
tiles["produce"] = (8, 14, 2, 2)
atlas.paste(palm_frond(), (8 * T, 12 * T))
tiles["frond"] = (8, 12, 4, 2)
atlas.paste(blossom(), (12 * T, 12 * T))
tiles["blossom"] = (12, 12, 4, 4)

# ------------------------------------------------------------------ write
os.makedirs(os.path.join(ROOT, "art"), exist_ok=True)
# ------------------------------------------------------------------ depth
# Panes that sit back in the wall: alpha 160 tells city.gdshader to look into
# them. (Still above 0.5, so the cutout material draws them as solid.)
def sunk(name, *shapes):
    x, y, w, h = tiles[name]
    m = Image.new("L", (T * w, T * h), 0); d = ImageDraw.Draw(m)
    for kind, box in shapes:
        if kind == "arch":
            d.pieslice(box, 180, 360, fill=255)
        else:
            d.rectangle(box, fill=255)
    px = np.asarray(atlas).copy()
    part = px[y * T:(y + h) * T, x * T:(x + w) * T]
    part[np.asarray(m) > 0, 3] = 160
    atlas.paste(Image.fromarray(px, "RGBA"))


for i in range(3):
    sunk("side_%d" % i, ("rect", [side_x[i], 9, side_x[i] + 9, 20]))
for i in range(10):
    sunk("win_%d" % i, ("rect", [2, 2, 29, 28]))
sunk("bay_plain", ("rect", [10, 9, 21, 21]))
sunk("bay_arch", ("arch", [10, 6, 21, 17]), ("rect", [10, 11, 21, 23]))
sunk("bay_band", ("rect", [3, 11, 28, 21]))
sunk("bay_louvre", ("rect", [9, 7, 22, 27]))
sunk("win_deco", ("rect", [3, 4, 28, 27]))
sunk("win_arch", ("arch", [6, 3, 25, 22]), ("rect", [6, 12, 25, 30]))
sunk("win_louvre", ("rect", [2, 2, 29, 30]))
sunk("win_slide", ("rect", [3, 4, 28, 27]))
sunk("ribbon", ("rect", [0, 9, 31, 22]))
sunk("flats", ("rect", [2, 5, 17, 18]), ("rect", [21, 9, 29, 21]))
sunk("podium", ("rect", [2, 6, 15, 13]), ("rect", [18, 6, 31, 13]), ("rect", [2, 20, 15, 27]), ("rect", [18, 20, 31, 27]))

# ---- goods on the stands in front of shops, two tiles wide
def goods(name, draw):
    im = Image.new("RGB", (T * 2, T), (52, 44, 40))
    draw(ImageDraw.Draw(im), np.random.default_rng(len(name) * 7 + ord(name[-1])))
    place(name, im.convert("RGBA"), 2, 1)


def lit(c, k):
    return tuple(int(max(0, min(255, v * k))) for v in c)


def g_fruit(d, r):
    cols = [(226, 128, 30), (196, 40, 34), (92, 140, 44), (230, 186, 48), (120, 44, 74), (210, 96, 40)]
    for row in range(2):
        for k in range(4):
            c = cols[(k + row * 3) % 6]
            x0, y0 = k * 16 + 1, row * 16 + 1
            d.rectangle([x0, y0, x0 + 13, y0 + 13], fill=lit(c, 0.55))
            for yy in range(3):
                for xx in range(3):
                    x, y = x0 + xx * 5 + (yy % 2) - 1, y0 + yy * 4 + 1
                    d.ellipse([x, y, x + 4, y + 4], fill=lit(c, 0.82 + 0.2 * r.random()))
                    d.point([x + 1, y + 1], fill=lit(c, 1.35))


def g_tins(d, r):
    cols = [(206, 52, 40), (238, 196, 60), (44, 96, 160), (232, 224, 206), (50, 128, 84), (222, 120, 40)]
    for row in range(4):
        x = 0
        while x < 64:
            w = int(r.integers(4, 8))
            c = cols[int(r.integers(6))]
            d.rectangle([x, row * 8, x + w - 2, row * 8 + 6], fill=lit(c, 0.9))
            d.line([x, row * 8, x + w - 2, row * 8], fill=lit(c, 1.25))
            d.line([x + 1, row * 8 + 3, x + w - 3, row * 8 + 3], fill=lit((236, 226, 200), 0.95))
            x += w


def g_cloth(d, r):
    cols = [(190, 40, 66), (232, 158, 44), (46, 112, 128), (228, 214, 190), (116, 52, 120), (58, 128, 74), (214, 92, 116)]
    for k in range(6):
        x = k * 11
        for y in range(0, 32, 4):
            c = cols[int(r.integers(7))]
            d.rectangle([x, y, x + 9, y + 3], fill=c)
            d.line([x, y + 3, x + 9, y + 3], fill=lit(c, 0.6))
            d.line([x, y, x + 9, y], fill=lit(c, 1.2))


def g_steel(d, r):
    for row in range(2):
        for k in range(5):
            x, y = k * 13, row * 16 + 2
            c = (168, 172, 178) if (k + row) % 3 else (190, 134, 74)
            d.ellipse([x, y, x + 11, y + 12], fill=lit(c, 0.62))
            d.ellipse([x + 1, y, x + 10, y + 6], fill=lit(c, 1.15))
            d.ellipse([x + 3, y + 1, x + 8, y + 4], fill=lit(c, 0.4))


def g_sacks(d, r):
    cols = [(226, 190, 120), (196, 88, 40), (238, 222, 180), (150, 98, 50), (214, 160, 50)]
    for row in range(2):
        for k in range(4):
            c = cols[(k * 2 + row) % 5]
            x, y = k * 16, row * 16
            d.rectangle([x, y, x + 14, y + 14], fill=(188, 166, 126))
            d.ellipse([x + 1, y + 1, x + 13, y + 13], fill=lit(c, 0.72))
            d.ellipse([x + 3, y + 1, x + 11, y + 8], fill=c)


def g_flowers(d, r):
    for k in range(4):
        x = k * 16
        c = [(236, 128, 28), (242, 190, 36), (236, 232, 212), (186, 40, 56)][k]
        d.ellipse([x, 1, x + 15, 31], fill=(140, 106, 66))
        for _ in range(46):
            px, py = x + int(r.integers(1, 11)), int(r.integers(2, 26))
            d.ellipse([px, py, px + 4, py + 4], fill=lit(c, 0.75 + 0.5 * r.random()))


def g_sweets(d, r):
    cols = [(232, 134, 36), (238, 196, 60), (236, 228, 204), (150, 190, 110)]
    for row in range(2):
        for k in range(2):
            x, y = k * 32, row * 16
            d.rectangle([x, y, x + 30, y + 14], fill=(150, 156, 160))
            c = cols[k * 2 + row]
            for m in range(5):
                for n in range(3):
                    px, py = x + 1 + m * 6, y + 1 + n * 4
                    d.ellipse([px, py, px + 5, py + 4], fill=lit(c, 0.7))
                    d.ellipse([px + 1, py, px + 4, py + 2], fill=c)


def g_bags(d, r):
    cols = [(120, 70, 40), (44, 34, 34), (168, 52, 44), (60, 100, 108), (180, 122, 62)]
    for row in range(2):
        for k in range(4):
            c = cols[(k + row * 2) % 5]
            x, y = k * 16 + 1, row * 16
            d.arc([x + 3, y, x + 11, y + 9], 180, 360, fill=lit(c, 0.6), width=2)
            d.polygon([(x + 2, y + 5), (x + 12, y + 5), (x + 14, y + 14), (x, y + 14)], fill=c)
            d.line([x + 3, y + 7, x + 11, y + 7], fill=lit(c, 1.35))


goods("goods_fruit", g_fruit)
goods("goods_tins", g_tins)
goods("goods_cloth", g_cloth)
goods("goods_steel", g_steel)
goods("goods_sacks", g_sacks)
goods("goods_flowers", g_flowers)
goods("goods_sweets", g_sweets)
goods("goods_bags", g_bags)

atlas.save(os.path.join(ROOT, "art", "city_atlas.png"))
lines = [
    "class_name AtlasTiles",
    "extends RefCounted",
    "## Generated by tools/art/gen_atlas.py. Do not edit by hand.",
    "## Tile rects in tiles (x, y, w, h) on the %d x %d tile city atlas." % (N, N),
    "",
    "const GRID := %d" % N,
    "const TILES := {",
]
for k, (x, y, w, h) in tiles.items():
    lines.append('\t"%s": Vector4i(%d, %d, %d, %d),' % (k, x, y, w, h))
lines.append("}")
os.makedirs(os.path.join(ROOT, "src", "art"), exist_ok=True)
with open(os.path.join(ROOT, "src", "art", "atlas_tiles.gd"), "w") as f:
    f.write("\n".join(lines) + "\n")
print("atlas: %d tiles, rows used %d of %d" % (len(tiles), _cursor[1] + _cursor[2], N))
