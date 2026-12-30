#!/usr/bin/env python3
"""Paints the street-furniture atlas: bus-stop ad posters, the Island Bus
stop boards, a newspaper rack, stall boards and wall posters.

Writes art/street_atlas.png (1024 x 1024, a 16 x 16 grid of 64 px units, the
same layout rules as the sign atlas so WorldMaterials draws it with the sign
shader) and src/art/street_tiles.gd. Every brand, paper, film and slogan is
invented: no real companies, logos or titles. Fonts: tools/art/fonts (OFL).

    python3 tools/art/gen_street.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FONTS = os.path.join(os.path.dirname(__file__), "fonts")
UNIT = 64
N = 16
S = 2            # supersample
rng = np.random.default_rng(2611)
tiles = {}       # name -> (x, y, w, h) in units
atlas = Image.new("RGB", (N * UNIT, N * UNIT), (128, 128, 128))


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), max(8, int(size)), layout_engine=ImageFont.Layout.RAQM)


def fit(d, text, fname, bw, bh, lang=None):
    size = int(bh)
    while size > 8:
        f = font(fname, size)
        bb = d.textbbox((0, 0), text, font=f, language=lang)
        if bb[2] - bb[0] <= bw and bb[3] - bb[1] <= bh:
            return f, bb
        size -= 2
    f = font(fname, 8)
    return f, d.textbbox((0, 0), text, font=f, language=lang)


def text(d, s, fname, cx, cy, bw, bh, fill, lang=None, shadow=None):
    f, bb = fit(d, s, fname, bw, bh, lang)
    x = cx - (bb[0] + bb[2]) / 2
    y = cy - (bb[1] + bb[3]) / 2
    if shadow is not None:
        d.text((x + 3 * S, y + 3 * S), s, font=f, fill=shadow, language=lang)
    d.text((x, y), s, font=f, fill=fill, language=lang)


def gradient(w, h, top, bottom):
    t = np.linspace(0, 1, h)[:, None, None]
    a = np.array(top, np.float32) * (1 - t) + np.array(bottom, np.float32) * t
    return Image.fromarray(np.repeat(a, w, axis=1).astype(np.uint8), "RGB")


def weather(im, fade=(0.0, 0.25), streaks=(3, 9)):
    a = np.asarray(im).astype(np.float32)
    h, w = a.shape[:2]
    f = rng.uniform(*fade)
    a = a * (1 - f) + np.array([236, 226, 206]) * f
    for _ in range(rng.integers(*streaks)):
        x = rng.integers(0, w)
        ww = rng.integers(1, 4)
        top = rng.integers(0, h // 2)
        a[top:, x:x + ww] *= rng.uniform(0.75, 0.92)
    a += rng.normal(0, 4, a.shape)
    a[:2, :] *= 0.6
    a[-2:, :] *= 0.6
    a[:, :2] *= 0.6
    a[:, -2:] *= 0.6
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def put(name, im, x, y, w, h):
    im = im.resize((w * UNIT, h * UNIT), Image.LANCZOS)
    atlas.paste(weather(im), (x * UNIT, y * UNIT))
    tiles[name] = (x, y, w, h)


# ------------------------------------------------------------------ ads, 4 x 6 units (portrait)
AW, AH = 4 * UNIT * S, 6 * UNIT * S


def ad_tea():
    im = gradient(AW, AH, (196, 40, 32), (120, 18, 20)); d = ImageDraw.Draw(im)
    d.ellipse([AW * 0.18, AH * 0.30, AW * 0.82, AH * 0.62], fill=(250, 214, 120))
    d.rectangle([AW * 0.32, AH * 0.38, AW * 0.68, AH * 0.58], fill=(236, 236, 228))       # glass
    d.rectangle([AW * 0.34, AH * 0.44, AW * 0.66, AH * 0.57], fill=(176, 104, 46))         # chai
    for k in range(3):
        x = AW * (0.40 + 0.1 * k)
        d.arc([x - 20 * S, AH * 0.22, x + 20 * S, AH * 0.36], 200, 340, fill=(255, 240, 220), width=4 * S)
    text(d, "TAPRI GOLD", "Anton.ttf", AW / 2, AH * 0.12, AW * 0.86, AH * 0.13, (255, 222, 90), None, (70, 10, 10))
    text(d, "EK CUP. POORA DIN.", "Oswald.ttf", AW / 2, AH * 0.71, AW * 0.86, AH * 0.06, (255, 246, 230))
    text(d, "एक कप, पूरा दिन", "NotoSansDevanagari-Black.ttf", AW / 2, AH * 0.80, AW * 0.8, AH * 0.07, (255, 222, 90), "hi")
    d.rectangle([0, AH * 0.9, AW, AH], fill=(40, 10, 10))
    text(d, "STRONG LEAF TEA  250g  ₹95", "Oswald.ttf", AW / 2, AH * 0.95, AW * 0.86, AH * 0.05, (255, 230, 200))
    return im


def ad_mobile():
    im = gradient(AW, AH, (24, 40, 92), (60, 20, 110)); d = ImageDraw.Draw(im)
    d.rounded_rectangle([AW * 0.28, AH * 0.24, AW * 0.72, AH * 0.68], radius=18 * S, fill=(20, 20, 26))
    d.rounded_rectangle([AW * 0.31, AH * 0.27, AW * 0.69, AH * 0.65], radius=10 * S, fill=(80, 220, 200))
    for k in range(4):
        r = (k + 1) * 26 * S
        d.arc([AW * 0.5 - r, AH * 0.46 - r, AW * 0.5 + r, AH * 0.46 + r], 220, 320, fill=(250, 250, 255), width=5 * S)
    text(d, "BIJLI", "Anton.ttf", AW / 2, AH * 0.11, AW * 0.7, AH * 0.13, (255, 214, 0), None, (10, 10, 40))
    text(d, "FAST LIKE THE 8:14 FAST", "Oswald.ttf", AW / 2, AH * 0.75, AW * 0.9, AH * 0.06, (255, 255, 255))
    d.rectangle([AW * 0.12, AH * 0.82, AW * 0.88, AH * 0.93], fill=(255, 214, 0))
    text(d, "UNLIMITED ₹199", "Anton.ttf", AW / 2, AH * 0.875, AW * 0.7, AH * 0.08, (24, 20, 60))
    return im


def ad_film():
    im = gradient(AW, AH, (250, 150, 60), (150, 30, 70)); d = ImageDraw.Draw(im)
    d.ellipse([AW * 0.15, AH * 0.18, AW * 0.85, AH * 0.55], fill=(255, 210, 110))           # sunset
    d.rectangle([0, AH * 0.47, AW, AH * 0.62], fill=(60, 30, 70))                             # sea wall
    for k in range(9):                                                                       # necklace lamps
        x = AW * (0.06 + k * 0.11)
        d.ellipse([x - 5 * S, AH * 0.465 - 5 * S, x + 5 * S, AH * 0.465 + 5 * S], fill=(255, 250, 200))
    # two silhouettes on the wall
    for cx, hh in ((0.40, 0.17), (0.58, 0.155)):
        x = AW * cx
        d.ellipse([x - 16 * S, AH * (0.47 - hh) - 14 * S, x + 16 * S, AH * (0.47 - hh) + 18 * S], fill=(40, 16, 40))
        d.rounded_rectangle([x - 26 * S, AH * (0.47 - hh) + 14 * S, x + 26 * S, AH * 0.48], radius=12 * S, fill=(40, 16, 40))
    text(d, "DIL KI LOCAL", "Anton.ttf", AW / 2, AH * 0.70, AW * 0.9, AH * 0.12, (255, 244, 220), None, (70, 10, 40))
    text(d, "दिल की लोकल", "Yatra.ttf", AW / 2, AH * 0.81, AW * 0.7, AH * 0.07, (255, 210, 110), "hi")
    text(d, "IN CINEMAS THIS FRIDAY", "Oswald.ttf", AW / 2, AH * 0.91, AW * 0.8, AH * 0.05, (255, 255, 255))
    text(d, "A NEW GIRGAON TALKIES PICTURE", "Oswald.ttf", AW / 2, AH * 0.07, AW * 0.86, AH * 0.035, (255, 240, 220))
    return im


def ad_oil():
    im = gradient(AW, AH, (250, 246, 226), (196, 226, 170)); d = ImageDraw.Draw(im)
    # coconut palm and a bottle
    d.rectangle([AW * 0.20, AH * 0.25, AW * 0.24, AH * 0.70], fill=(120, 80, 40))
    for a in range(0, 360, 45):
        r = np.radians(a)
        d.line([AW * 0.22, AH * 0.25, AW * 0.22 + np.cos(r) * 70 * S, AH * 0.25 + np.sin(r) * 40 * S], fill=(40, 130, 60), width=9 * S)
    d.rounded_rectangle([AW * 0.48, AH * 0.30, AW * 0.80, AH * 0.70], radius=20 * S, fill=(30, 120, 170))
    d.rectangle([AW * 0.58, AH * 0.24, AW * 0.70, AH * 0.31], fill=(240, 240, 240))
    d.rectangle([AW * 0.50, AH * 0.42, AW * 0.78, AH * 0.56], fill=(255, 255, 240))
    text(d, "SAMUDRA", "Anton.ttf", AW * 0.64, AH * 0.49, AW * 0.26, AH * 0.08, (30, 120, 170))
    text(d, "SAMUDRA", "Anton.ttf", AW / 2, AH * 0.10, AW * 0.8, AH * 0.11, (30, 100, 150), None, (200, 230, 240))
    text(d, "PURE COCONUT OIL", "Oswald.ttf", AW / 2, AH * 0.19, AW * 0.8, AH * 0.05, (60, 90, 50))
    text(d, "शुद्ध खोबरेल तेल", "NotoSansDevanagari-Bold.ttf", AW / 2, AH * 0.80, AW * 0.8, AH * 0.08, (40, 90, 40), "mr")
    text(d, "FOR HAIR. FOR COOKING. FOR AAJI.", "Oswald.ttf", AW / 2, AH * 0.91, AW * 0.9, AH * 0.045, (60, 60, 50))
    return im


def ad_honk():
    im = gradient(AW, AH, (255, 214, 0), (250, 180, 0)); d = ImageDraw.Draw(im)
    d.ellipse([AW * 0.2, AH * 0.22, AW * 0.8, AH * 0.62], fill=(255, 255, 255), outline=(200, 20, 20), width=16 * S)
    # a horn, crossed out
    d.polygon([(AW * 0.34, AH * 0.38), (AW * 0.52, AH * 0.36), (AW * 0.66, AH * 0.30), (AW * 0.66, AH * 0.54),
               (AW * 0.52, AH * 0.48), (AW * 0.34, AH * 0.46)], fill=(30, 30, 30))
    d.line([AW * 0.29, AH * 0.29, AW * 0.71, AH * 0.55], fill=(200, 20, 20), width=16 * S)
    text(d, "DON'T HONK", "Anton.ttf", AW / 2, AH * 0.11, AW * 0.86, AH * 0.12, (30, 30, 30))
    text(d, "THE CITY IS LISTENING", "Oswald.ttf", AW / 2, AH * 0.71, AW * 0.86, AH * 0.06, (30, 30, 30))
    text(d, "हॉर्न नको", "NotoSansDevanagari-Black.ttf", AW / 2, AH * 0.82, AW * 0.6, AH * 0.09, (200, 20, 20), "mr")
    text(d, "A SEVEN ISLANDS CIVIC MESSAGE", "Oswald.ttf", AW / 2, AH * 0.93, AW * 0.86, AH * 0.035, (60, 40, 0))
    return im


def ad_delivery():
    im = gradient(AW, AH, (255, 90, 40), (230, 40, 90)); d = ImageDraw.Draw(im)
    # a scooter with a box on the back
    d.ellipse([AW * 0.18, AH * 0.52, AW * 0.36, AH * 0.64], fill=(20, 20, 20))
    d.ellipse([AW * 0.62, AH * 0.52, AW * 0.80, AH * 0.64], fill=(20, 20, 20))
    d.polygon([(AW * 0.24, AH * 0.55), (AW * 0.70, AH * 0.55), (AW * 0.74, AH * 0.42), (AW * 0.62, AH * 0.42), (AW * 0.52, AH * 0.50), (AW * 0.30, AH * 0.48)], fill=(255, 255, 255))
    d.rectangle([AW * 0.18, AH * 0.33, AW * 0.40, AH * 0.48], fill=(255, 214, 0))
    text(d, "Z", "Anton.ttf", AW * 0.29, AH * 0.405, AW * 0.15, AH * 0.12, (230, 40, 90))
    text(d, "ZIPZAP", "Anton.ttf", AW / 2, AH * 0.12, AW * 0.86, AH * 0.13, (255, 255, 255), None, (120, 10, 40))
    text(d, "ANYTHING. ANYWHERE. 10 MIN.", "Oswald.ttf", AW / 2, AH * 0.72, AW * 0.9, AH * 0.055, (255, 255, 255))
    text(d, "RIDERS WANTED - APPLY AT THE HUB", "Oswald.ttf", AW / 2, AH * 0.85, AW * 0.9, AH * 0.045, (255, 230, 150))
    return im


def ad_soap():
    im = gradient(AW, AH, (120, 200, 240), (40, 120, 200)); d = ImageDraw.Draw(im)
    for _ in range(26):
        x, y, r = rng.uniform(0.1, 0.9) * AW, rng.uniform(0.18, 0.66) * AH, rng.uniform(8, 34) * S
        d.ellipse([x - r, y - r, x + r, y + r], outline=(255, 255, 255), width=3 * S)
    d.rounded_rectangle([AW * 0.25, AH * 0.36, AW * 0.75, AH * 0.54], radius=30 * S, fill=(255, 255, 255))
    text(d, "CHAMAK", "Anton.ttf", AW / 2, AH * 0.45, AW * 0.4, AH * 0.08, (40, 120, 200))
    text(d, "CHAMAK", "Anton.ttf", AW / 2, AH * 0.11, AW * 0.8, AH * 0.12, (255, 255, 255), None, (20, 60, 120))
    text(d, "MONSOON-PROOF WHITE", "Oswald.ttf", AW / 2, AH * 0.74, AW * 0.86, AH * 0.06, (255, 255, 255))
    text(d, "चमकदार सफेदी", "NotoSansDevanagari-Black.ttf", AW / 2, AH * 0.84, AW * 0.7, AH * 0.07, (255, 240, 120), "hi")
    return im


def ad_bank():
    im = gradient(AW, AH, (20, 90, 70), (10, 50, 40)); d = ImageDraw.Draw(im)
    d.ellipse([AW * 0.3, AH * 0.25, AW * 0.7, AH * 0.52], fill=(240, 200, 90))
    text(d, "₹", "NotoSansDevanagari-Black.ttf", AW / 2, AH * 0.385, AW * 0.3, AH * 0.17, (20, 90, 70))
    text(d, "MAHAPUR", "Anton.ttf", AW / 2, AH * 0.09, AW * 0.8, AH * 0.1, (240, 200, 90))
    text(d, "CO-OPERATIVE BANK", "Oswald.ttf", AW / 2, AH * 0.17, AW * 0.8, AH * 0.05, (230, 230, 210))
    text(d, "SAVE A LITTLE.", "Oswald.ttf", AW / 2, AH * 0.62, AW * 0.8, AH * 0.06, (255, 255, 255))
    text(d, "DREAM A LOT.", "Oswald.ttf", AW / 2, AH * 0.70, AW * 0.8, AH * 0.06, (240, 200, 90))
    text(d, "थोडी बचत, मोठी स्वप्नं", "NotoSansDevanagari-Bold.ttf", AW / 2, AH * 0.82, AW * 0.86, AH * 0.06, (230, 230, 210), "mr")
    return im


ADS = [ad_tea, ad_mobile, ad_film, ad_oil, ad_honk, ad_delivery, ad_soap, ad_bank]
for i, fn in enumerate(ADS):
    put("ad_%d" % i, fn(), (i % 4) * 4, (i // 4) * 6, 4, 6)


# ------------------------------------------------------------------ boards, 4 x 1 units
BW, BH = 4 * UNIT * S, UNIT * S


def stop_board(variant):
    im = Image.new("RGB", (BW, BH), (180, 30, 28) if variant == 0 else (230, 230, 225)); d = ImageDraw.Draw(im)
    fg = (255, 255, 255) if variant == 0 else (180, 30, 28)
    d.rounded_rectangle([6 * S, 8 * S, 52 * S, BH - 8 * S], radius=6 * S, fill=fg)
    # a little bus pictogram
    bg = (180, 30, 28) if variant == 0 else (230, 230, 225)
    d.rounded_rectangle([12 * S, 18 * S, 46 * S, 42 * S], radius=4 * S, fill=bg)
    d.rectangle([15 * S, 21 * S, 43 * S, 29 * S], fill=fg)
    d.ellipse([15 * S, 39 * S, 23 * S, 47 * S], fill=bg)
    d.ellipse([35 * S, 39 * S, 43 * S, 47 * S], fill=bg)
    text(d, "ISLAND BUS STOP", "Anton.ttf", BW * 0.6, BH * 0.36, BW * 0.7, BH * 0.4, fg)
    text(d, "बस थांबा", "NotoSansDevanagari-Black.ttf", BW * 0.6, BH * 0.75, BW * 0.5, BH * 0.32, fg, "mr")
    return im


def routes_board():
    im = Image.new("RGB", (BW, BH), (24, 24, 28)); d = ImageDraw.Draw(im)
    cols = [(220, 40, 30), (240, 170, 20), (30, 140, 80), (40, 110, 200), (220, 40, 30), (150, 60, 160)]
    nums = ["1", "3", "7L", "26", "103", "C11"]
    x = 8 * S
    for n, c in zip(nums, cols):
        w = (34 + 10 * len(n)) * S
        d.rounded_rectangle([x, 10 * S, x + w, BH - 10 * S], radius=6 * S, fill=c)
        text(d, n, "Anton.ttf", x + w / 2, BH / 2, w - 8 * S, BH * 0.5, (255, 255, 255))
        x += w + 8 * S
    return im


def stall_board(en, dv, bg, fg):
    im = Image.new("RGB", (BW, BH), bg); d = ImageDraw.Draw(im)
    d.rectangle([4 * S, 4 * S, BW - 5 * S, BH - 5 * S], outline=fg, width=2 * S)
    text(d, en, "Anton.ttf", BW / 2, BH * 0.36, BW * 0.86, BH * 0.44, fg)
    text(d, dv, "NotoSansDevanagari-Bold.ttf", BW / 2, BH * 0.76, BW * 0.7, BH * 0.3, fg, "mr")
    return im


put("stop_0", stop_board(0), 0, 12, 4, 1)
put("stop_1", stop_board(1), 4, 12, 4, 1)
put("paan", stall_board("MOHAN PAAN BHANDAR", "मोहन पान भांडार", (30, 110, 60), (255, 240, 180)), 8, 12, 4, 1)
put("fruit", stall_board("FRESH FRUITS DAILY", "ताजी फळे रोज", (240, 190, 40), (120, 30, 20)), 12, 12, 4, 1)
put("routes", routes_board(), 4, 14, 4, 1)
put("chai", stall_board("CUTTING CHAI  ₹12", "कटिंग चहा", (120, 30, 24), (255, 230, 170)), 4, 13, 4, 1)

# newspaper rack front, 4 x 2: papers hung in a row, headlines invented
NW, NH = 4 * UNIT * S, 2 * UNIT * S
im = Image.new("RGB", (NW, NH), (60, 50, 40)); d = ImageDraw.Draw(im)
papers = [("ISLAND HERALD", "MONSOON EARLY THIS YEAR"), ("SAGAR VARTA", "लोकल पुन्हा उशिरा"),
          ("THE EVENING LAMP", "SEA LINK TOLL CUT?"), ("MID-CITY DAILY", "KAKA'S CHAI WINS POLL"),
          ("NAVA KAAL", "गणपती तयारी सुरू"), ("CRICKET WEEKLY", "MAIDAN BOYS DO IT AGAIN")]
pw = NW / 3
for k, (name, head) in enumerate(papers):
    x0 = (k % 3) * pw + 4 * S
    y0 = (k // 3) * NH / 2 + 4 * S
    d.rectangle([x0, y0, x0 + pw - 8 * S, y0 + NH / 2 - 8 * S], fill=(238, 234, 222))
    d.rectangle([x0, y0, x0 + pw - 8 * S, y0 + 22 * S], fill=(200, 30, 30) if k % 2 == 0 else (30, 30, 30))
    text(d, name, "Anton.ttf", x0 + (pw - 8 * S) / 2, y0 + 11 * S, pw - 16 * S, 18 * S, (255, 255, 255))
    lang = "mr" if any(ord(ch) > 0x900 for ch in head) else None
    text(d, head, "NotoSansDevanagari-Black.ttf" if lang else "Oswald.ttf", x0 + (pw - 8 * S) / 2, y0 + 36 * S, pw - 16 * S, 18 * S, (20, 20, 20), lang)
    for ln in range(3):
        d.rectangle([x0 + 6 * S, y0 + (48 + ln * 4) * S, x0 + pw - 16 * S, y0 + (49 + ln * 4) * S], fill=(120, 120, 110))
put("news", im, 0, 13, 4, 2)

# wall posters, 2 x 3 units: invented films, a political rally, a tuition class, a circus
PW, PH = 2 * UNIT * S, 3 * UNIT * S


def poster(title, sub, bg, fg, art):
    im = gradient(PW, PH, bg[0], bg[1]); d = ImageDraw.Draw(im)
    art(d)
    text(d, title, "Anton.ttf", PW / 2, PH * 0.72, PW * 0.9, PH * 0.14, fg, None, (20, 10, 10))
    lang = "mr" if any(ord(ch) > 0x900 for ch in sub) else None
    text(d, sub, "NotoSansDevanagari-Black.ttf" if lang else "Oswald.ttf", PW / 2, PH * 0.88, PW * 0.9, PH * 0.08, fg, lang)
    return im


def art_face(d):
    d.ellipse([PW * 0.25, PH * 0.12, PW * 0.75, PH * 0.52], fill=(200, 140, 100))
    d.rectangle([PW * 0.25, PH * 0.10, PW * 0.75, PH * 0.22], fill=(30, 20, 20))
    d.rectangle([PW * 0.33, PH * 0.30, PW * 0.67, PH * 0.34], fill=(20, 20, 20))


def art_flag(d):
    d.polygon([(PW * 0.2, PH * 0.1), (PW * 0.8, PH * 0.2), (PW * 0.2, PH * 0.4)], fill=(255, 140, 20))
    d.rectangle([PW * 0.18, PH * 0.08, PW * 0.22, PH * 0.58], fill=(80, 50, 30))


def art_books(d):
    for k in range(5):
        d.rectangle([PW * (0.15 + 0.14 * k), PH * (0.2 + 0.03 * k), PW * (0.27 + 0.14 * k), PH * 0.55], fill=[(220, 40, 40), (40, 120, 200), (40, 160, 80), (240, 180, 20), (120, 60, 160)][k])


def art_tent(d):
    d.polygon([(PW * 0.5, PH * 0.08), (PW * 0.9, PH * 0.55), (PW * 0.1, PH * 0.55)], fill=(220, 40, 40))
    d.polygon([(PW * 0.5, PH * 0.08), (PW * 0.62, PH * 0.55), (PW * 0.38, PH * 0.55)], fill=(255, 230, 120))


put("poster_0", poster("TOOFANI RAJA", "NOW SHOWING", ((40, 20, 60), (200, 40, 40)), (255, 220, 80), art_face), 8, 13, 2, 3)
put("poster_1", poster("JAN SABHA", "रविवार, संध्या ६ वा.", ((255, 230, 180), (255, 170, 60)), (120, 20, 10), art_flag), 10, 13, 2, 3)
put("poster_2", poster("TOPPER CLASSES", "SSC  HSC  CET", ((240, 240, 230), (180, 220, 240)), (20, 40, 120), art_books), 12, 13, 2, 3)
put("poster_3", poster("GRAND CIRCUS", "AZAD MAIDAN", ((30, 30, 80), (90, 20, 60)), (255, 230, 120), art_tent), 14, 13, 2, 3)

# plain white: the other faces of a board box (MeshBuilder front_only) use it
put("white", Image.new("RGB", (UNIT * S, UNIT * S), (255, 255, 255)), 0, 15, 1, 1)

# zebra-crossing-free ground decals live in the city atlas; nothing else here

atlas.save(os.path.join(ROOT, "art", "street_atlas.png"))
lines = [
    "class_name StreetTiles",
    "extends RefCounted",
    "## Generated by tools/art/gen_street.py. Do not edit by hand.",
    "## Street furniture art on art/street_atlas.png: rects in 64 px units (x, y, w, h).",
    "## Every brand, paper and film on it is invented.",
    "",
    "const GRID := %d" % N,
    "const ADS := %d" % len(ADS),
    "const RECTS := {",
]
for k, (x, y, w, h) in tiles.items():
    lines.append('\t"%s": Vector4i(%d, %d, %d, %d),' % (k, x, y, w, h))
lines.append("}")
with open(os.path.join(ROOT, "src", "art", "street_tiles.gd"), "w") as f:
    f.write("\n".join(lines) + "\n")
print("street atlas: %d pieces" % len(tiles))
