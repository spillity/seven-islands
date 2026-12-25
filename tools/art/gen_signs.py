#!/usr/bin/env python3
"""Paints the shop-sign atlas: 64 different invented South Bombay shop
boards, English and Devanagari, sun-faded and rain-streaked.

Writes art/sign_atlas.png (1024 x 1024, 16 x 16 grid of 64 px units, each sign
4 x 1 units = 256 x 64 px) and src/art/sign_tiles.gd. Every name is invented
(rename list: no real shops, chains or brands). Fonts: tools/art/fonts (OFL).

    python3 tools/art/gen_signs.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FONTS = os.path.join(os.path.dirname(__file__), "fonts")
W, H = 256, 64          # one sign in the atlas
S = 2                   # supersample
N = 16                  # grid units per side
UNIT = 64
rng = np.random.default_rng(1993)

# (english, devanagari, kind, trade) - kind picks the palette family, trade
# is the open shop front (ShopTiles) this board may hang over
SHOPS = [
    ("SHREE GANESH STORES", "श्री गणेश स्टोर्स", "kirana", "general"),
    ("LAXMI VASTRA BHANDAR", "लक्ष्मी वस्त्र भांडार", "cloth", "cloth"),
    ("NEW BOMBAY MEDICAL", "न्यू बॉम्बे मेडिकल", "medical", "chemist"),
    ("SAI KRUPA HARDWARE", "साई कृपा हार्डवेअर", "hardware", "hardware"),
    ("JAI BHAVANI VADA PAV", "जय भवानी वडा पाव", "food", "snacks"),
    ("HOTEL ANNAPURNA (VEG)", "हॉटेल अन्नपूर्णा", "food", "cafe"),
    ("CAFE DARIUSH & BAKERY", "", "irani", "cafe"),
    ("MEHTA OPTICIANS", "मेहता ऑप्टिशियन्स", "medical", "optician"),
    ("PATIL TV & MOBILE", "पाटील टीव्ही मोबाईल", "hardware", "electronics"),
    ("GUPTA SWEETS & FARSAN", "गुप्ता स्वीट्स", "food", "sweets"),
    ("SHAH & SONS TEXTILES", "शाह अँड सन्स कापड", "cloth", "cloth"),
    ("DELUXE HAIR SALOON", "डीलक्स हेअर सलून", "salon", "salon"),
    ("BOMBAY MOBILE POINT", "बॉम्बे मोबाईल पॉईंट", "mobile", "electronics"),
    ("SAGAR PAN SHOP", "सागर पान शॉप", "pan", "paan"),
    ("KOLHAPURI CHAPPAL GHAR", "कोल्हापुरी चप्पल घर", "cloth", "bags"),
    ("FRESH JUICE CENTRE", "फ्रेश ज्यूस सेंटर", "food", "juice"),
    ("OM SAI TOURS & TRAVELS", "ओम साई टूर्स", "travel", "travel"),
    ("ROYAL TAILORS", "रॉयल टेलर्स", "cloth", "tailor"),
    ("POOJA FLOWER MART", "पूजा फूल भांडार", "flower", "flowers"),
    ("SWAMI SAMARTH KIRANA", "स्वामी समर्थ किराणा", "kirana", "general"),
    ("GANESH FARSAN CORNER", "गणेश फरसाण कॉर्नर", "food", "snacks"),
    ("JOSHI MEDICAL STORES", "जोशी मेडिकल", "medical", "chemist"),
    ("DESAI CHEMIST", "देसाई केमिस्ट", "medical", "chemist"),
    ("PRAKASH BOOK DEPOT", "प्रकाश बुक डेपो", "books", "stationer"),
    ("BHARAT STEEL UTENSILS", "भारत स्टील भांडी", "hardware", "utensils"),
    ("NOOR BIRYANI HOUSE", "नूर बिर्याणी हाऊस", "food", "cafe"),
    ("AL-MADINA STEEL HOUSE", "अल-मदिना भांडी", "meat", "utensils"),
    ("ANAND MOTOR GARAGE", "आनंद मोटर गॅरेज", "lodge", "garage"),
    ("KONKAN MASALA & KIRANA", "कोकण मसाला किराणा", "fish", "general"),
    ("VITHAL DAIRY & SWEETS", "विठ्ठल डेअरी स्वीट्स", "kirana", "sweets"),
    ("MAHALAXMI JEWELLERS", "महालक्ष्मी ज्वेलर्स", "jewel", "jewellery"),
    ("NAVRATNA JEWELLERS", "नवरत्न ज्वेलर्स", "jewel", "jewellery"),
    ("STAR XEROX & STATIONERY", "स्टार झेरॉक्स", "books", "stationer"),
    ("JAI MAHARASHTRA BOOT HOUSE", "जय महाराष्ट्र बूट हाऊस", "cloth", "bags"),
    ("CITY TYRE & PUNCTURE", "सिटी टायर पंक्चर", "hardware", "garage"),
    ("HOTEL SAGAR DARSHAN", "हॉटेल सागर दर्शन", "food", "cafe"),
    ("SURYA PAINTS & HARDWARE", "सूर्या पेंट्स", "hardware", "hardware"),
    ("BOMBAY PAV BHAJI CENTRE", "बॉम्बे पाव भाजी", "food", "snacks"),
    ("KISMAT PAN HOUSE", "किस्मत पान हाऊस", "pan", "paan"),
    ("RAJ RADIO & TV REPAIR", "राज रेडिओ रिपेअर", "mobile", "electronics"),
    ("GIRGAON GENERAL STORES", "गिरगाव जनरल स्टोर्स", "kirana", "general"),
    ("SHIVAM FOOTWEAR", "शिवम फुटवेअर", "cloth", "bags"),
    ("NEW INDIA LAUNDRY", "न्यू इंडिया लॉन्ड्री", "salon", "laundry"),
    ("KHANDELWAL SAREE CENTRE", "खंडेलवाल साडी सेंटर", "cloth", "cloth"),
    ("MORE KIRANA & PROVISIONS", "मोरे किराणा", "kirana", "general"),
    ("SADGURU XEROX", "सद्गुरु झेरॉक्स", "books", "stationer"),
    ("CHOWPATTY JUICE & KULFI", "चौपाटी ज्यूस कुल्फी", "food", "juice"),
    ("SHREE DATTA PHARMACY", "श्री दत्त फार्मसी", "medical", "chemist"),
    ("MARINE HAIR & BEAUTY", "मरीन हेअर अँड ब्युटी", "salon", "salon"),
    ("UNIQUE BAG CORNER", "युनिक बॅग कॉर्नर", "mobile", "bags"),
    ("BHAGYODAYA RESTAURANT", "भाग्योदय रेस्टॉरंट", "food", "cafe"),
    ("ASHOK WATCH & OPTICAL", "अशोक वॉच ऑप्टिकल", "jewel", "optician"),
    ("GOMANTAK BHOJANALAYA", "गोमंतक भोजनालय", "fish", "cafe"),
    ("JANTA SAREE EMPORIUM", "जनता साडी एम्पोरियम", "cloth", "cloth"),
    ("MODERN DRY CLEANERS", "मॉडर्न ड्राय क्लीनर्स", "salon", "laundry"),
    ("NAKODA ELECTRONICS", "नाकोडा इलेक्ट्रॉनिक्स", "mobile", "electronics"),
    ("ISLAND RAIL BOOKING OFFICE", "आयलंड रेल बुकिंग", "travel", "travel"),
    ("SIDDHIVINAYAK FLOWERS", "सिद्धिविनायक फुले", "flower", "flowers"),
    ("KAKA CHAI", "काका चहा", "pan", "cafe"),
    ("TARA LADIES TAILOR", "तारा लेडीज टेलर", "cloth", "tailor"),
    ("PARSI DAIRY & SWEETS", "", "irani", "sweets"),
    ("ZIPZAP DARK STORE", "झिपझॅप", "mobile", "general"),
    ("SHANTI VEGETABLE MART", "शांती भाजी भांडार", "lodge", "vegetables"),
    ("LUCKY FRUIT & VEG", "लकी फळ भाजी", "books", "vegetables"),
]
assert len(SHOPS) == 64, len(SHOPS)

# palettes per kind: (board, main text, second text, trim)
PAL = {
    "kirana":  [((196, 40, 32), (255, 236, 120), (255, 255, 255), (250, 214, 60)),
                ((250, 206, 40), (170, 20, 24), (20, 60, 140), (170, 20, 24))],
    "cloth":   [((120, 24, 60), (255, 220, 120), (255, 255, 255), (230, 190, 90)),
                ((240, 236, 222), (170, 24, 40), (24, 70, 150), (24, 70, 150))],
    "medical": [((24, 120, 70), (255, 255, 255), (230, 250, 230), (255, 255, 255)),
                ((240, 240, 232), (20, 120, 60), (200, 30, 30), (20, 120, 60))],
    "hardware":[((30, 70, 150), (255, 255, 255), (255, 220, 90), (250, 214, 60)),
                ((240, 200, 40), (24, 24, 24), (180, 30, 24), (24, 24, 24))],
    "food":    [((220, 110, 20), (255, 255, 240), (110, 20, 10), (255, 230, 150)),
                ((180, 30, 30), (255, 230, 90), (255, 255, 255), (255, 230, 90)),
                ((40, 120, 60), (255, 240, 160), (255, 255, 255), (255, 240, 160))],
    "irani":   [((236, 228, 206), (40, 70, 60), (140, 40, 30), (40, 70, 60))],
    "salon":   [((24, 24, 30), (240, 60, 120), (255, 255, 255), (240, 60, 120)),
                ((40, 140, 170), (255, 255, 255), (255, 240, 120), (255, 255, 255))],
    "mobile":  [((210, 30, 40), (255, 255, 255), (255, 230, 60), (255, 255, 255)),
                ((20, 90, 190), (255, 255, 255), (255, 210, 40), (255, 210, 40))],
    "pan":     [((30, 110, 60), (255, 240, 120), (255, 255, 255), (255, 240, 120)),
                ((250, 220, 60), (140, 20, 20), (20, 90, 40), (140, 20, 20))],
    "travel":  [((20, 50, 110), (255, 220, 70), (255, 255, 255), (255, 220, 70))],
    "flower":  [((250, 140, 30), (120, 10, 40), (255, 255, 255), (120, 10, 40))],
    "books":   [((248, 244, 230), (30, 40, 120), (190, 30, 30), (30, 40, 120))],
    "meat":    [((30, 120, 60), (255, 255, 255), (255, 255, 255), (255, 255, 255))],
    "lodge":   [((90, 40, 30), (255, 230, 170), (255, 255, 255), (255, 230, 170))],
    "fish":    [((30, 110, 150), (255, 255, 255), (255, 240, 140), (255, 255, 255))],
    "jewel":   [((110, 20, 30), (255, 210, 90), (255, 230, 160), (255, 210, 90))],
}

LATIN = ["Anton.ttf", "Oswald.ttf", "NotoSansDevanagari-Black.ttf"]
DEVA = ["NotoSansDevanagari-Bold.ttf", "NotoSansDevanagari-Black.ttf", "Yatra.ttf", "Rozha.ttf", "NotoSerifDevanagari-Bold.ttf"]


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), size, layout_engine=ImageFont.Layout.RAQM)


def fit_text(d, text, fname, box_w, box_h, lang=None):
    """Largest size of `fname` that fits text in the box; returns (font, bbox)."""
    size = box_h
    while size > 8:
        f = font(fname, size)
        bb = d.textbbox((0, 0), text, font=f, language=lang)
        if bb[2] - bb[0] <= box_w and bb[3] - bb[1] <= box_h:
            return f, bb
        size -= 2
    f = font(fname, 8)
    return f, d.textbbox((0, 0), text, font=f, language=lang)


def draw_centered(d, text, fname, cx, cy, box_w, box_h, fill, lang=None, shadow=None):
    f, bb = fit_text(d, text, fname, box_w, box_h, lang)
    x = cx - (bb[0] + bb[2]) / 2
    y = cy - (bb[1] + bb[3]) / 2
    if shadow is not None:
        d.text((x + 2 * S, y + 2 * S), text, font=f, fill=shadow, language=lang)
    d.text((x, y), text, font=f, fill=fill, language=lang)


def phone(rng):
    return "TEL 23%02d %04d" % (rng.integers(80, 99), rng.integers(1000, 9999))


def paint(i, en, dv, kind):
    pal = PAL[kind][i % len(PAL[kind])]
    board, c1, c2, trim = pal
    w, h = W * S, H * S
    im = Image.new("RGB", (w, h), board)
    d = ImageDraw.Draw(im)
    style = i % 4
    # trim: painted border or a lighter band
    if style in (0, 2):
        d.rectangle([3 * S, 3 * S, w - 4 * S, h - 4 * S], outline=trim, width=2 * S)
    if style == 1:
        d.rectangle([0, h - 12 * S, w, h], fill=tuple(int(c * 0.75) for c in board))
    pad = 10 * S
    if dv and style != 3:
        # two lines: English big on top, Devanagari below (or swapped)
        if i % 3 == 0:
            draw_centered(d, dv, DEVA[i % len(DEVA)], w / 2, h * 0.36, w - 2 * pad, h * 0.52, c1, "mr", tuple(int(c * 0.45) for c in board))
            draw_centered(d, en, LATIN[i % 2], w / 2, h * 0.76, w - 3 * pad, h * 0.26, c2)
        else:
            draw_centered(d, en, LATIN[i % 2], w / 2, h * 0.36, w - 2 * pad, h * 0.46, c1, None, tuple(int(c * 0.45) for c in board))
            draw_centered(d, dv, DEVA[(i + 1) % len(DEVA)], w / 2, h * 0.76, w - 3 * pad, h * 0.3, c2, "mr")
    elif dv:
        # Devanagari only, with the phone number in a side panel
        d.rectangle([w - 58 * S, 0, w, h], fill=trim)
        draw_centered(d, dv, DEVA[i % len(DEVA)], (w - 58 * S) / 2, h * 0.5, w - 58 * S - 2 * pad, h * 0.7, c1, "mr", tuple(int(c * 0.45) for c in board))
        draw_centered(d, phone(rng), "Oswald.ttf", w - 29 * S, h * 0.5, 50 * S, h * 0.3, board)
    else:
        draw_centered(d, en, LATIN[i % 2], w / 2, h * 0.42, w - 2 * pad, h * 0.56, c1, None, tuple(int(c * 0.45) for c in board))
        draw_centered(d, phone(rng), "Oswald.ttf", w / 2, h * 0.82, w * 0.5, h * 0.18, c2)
    im = im.resize((W, H), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32)
    # weathering: sun fade toward a warm white, grime from the top edge,
    # rain streaks running down, a little noise and a dark rim
    fade = rng.uniform(0.0, 0.35)
    a = a * (1 - fade) + np.array([236, 226, 206]) * fade
    yy = np.linspace(0, 1, H)[:, None, None]
    a *= 1.0 - 0.18 * np.clip(1.0 - yy * 4.0, 0, 1)
    for _ in range(rng.integers(4, 12)):
        x = rng.integers(0, W)
        ww = rng.integers(1, 4)
        top = rng.integers(0, H // 2)
        a[top:, x:x + ww] *= rng.uniform(0.72, 0.9)
    a += rng.normal(0, 5, a.shape)
    a[:2, :] *= 0.6
    a[-2:, :] *= 0.6
    a[:, :2] *= 0.6
    a[:, -2:] *= 0.6
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def main():
    atlas = Image.new("RGB", (N * UNIT, N * UNIT), (128, 128, 128))
    lines = [
        "class_name SignTiles",
        "extends RefCounted",
        "## Generated by tools/art/gen_signs.py. Do not edit by hand.",
        "## Shop signs on art/sign_atlas.png: rects in 64 px units (x, y, w, h).",
        "",
        "const GRID := %d" % N,
        "const COUNT := %d" % len(SHOPS),
        "const NAMES := [",
    ]
    rects = []
    for i, (en, dv, kind, trade) in enumerate(SHOPS):
        img = paint(i, en, dv, kind)
        col, row = (i % 4) * 4, i // 4
        atlas.paste(img, (col * UNIT, row * UNIT))
        rects.append((col, row, 4, 1))
        lines.append('\t"%s",' % en.replace('"', ''))
    lines.append("]")
    lines.append("const RECTS := [")
    for r in rects:
        lines.append("\tVector4i(%d, %d, %d, %d)," % r)
    lines.append("]")
    lines.append("## The trade of each board, and the boards of each trade.")
    lines.append("const TRADES := [")
    lines += ['\t"%s",' % t for _, _, _, t in SHOPS]
    lines.append("]")
    lines.append("const BY_TRADE := {")
    for t in sorted({row[3] for row in SHOPS}):
        lines.append('\t"%s": [%s],' % (t, ", ".join(str(i) for i, row in enumerate(SHOPS) if row[3] == t)))
    lines.append("}")
    os.makedirs(os.path.join(ROOT, "art"), exist_ok=True)
    atlas.save(os.path.join(ROOT, "art", "sign_atlas.png"))
    with open(os.path.join(ROOT, "src", "art", "sign_tiles.gd"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("signs:", len(SHOPS))


if __name__ == "__main__":
    main()
