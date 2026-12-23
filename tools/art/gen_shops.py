#!/usr/bin/env python3
"""Generates the open shop front atlas (art/shop_atlas.png) and its tile map
(src/art/shop_tiles.gd).

22 open Mumbai shop fronts, seen straight on at dusk, 128 px each on a 5x5
grid. Shapes are painted at 4x size and scaled down, then given soft brush
variation and warm lamp light. No lettering of any kind. Deterministic.

Needs Pillow and numpy:  python3 tools/art/gen_shops.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
T = 128
GRID = 5
S = 4               # supersampling
SEED = 1947

WOOD = (112, 76, 48)
WOOD_D = (70, 46, 32)
WOOD_L = (156, 112, 70)
CREAM = (222, 206, 170)
WHITE = (232, 226, 208)
RED = (160, 52, 42)
ORANGE = (214, 122, 40)
YELLOW = (222, 178, 62)
GREEN = (84, 128, 72)
TEAL = (62, 122, 118)
BLUE = (66, 92, 136)
PINK = (182, 82, 108)
PURPLE = (106, 66, 108)
STEEL = (158, 164, 164)
BRASS = (184, 140, 62)
GOLD = (232, 186, 74)
BLACK = (30, 26, 26)
JUTE = (164, 130, 84)
MIXED = [RED, ORANGE, YELLOW, GREEN, TEAL, BLUE, PINK, PURPLE, CREAM]


def mul(c, f):
    return tuple(int(min(255, max(0, v * f))) for v in c)


class Tile:
    def __init__(self, index, wall, side=None, floor=(94, 74, 58)):
        self.r = np.random.default_rng(SEED + index)
        self.im = Image.new("RGB", (T * S, T * S), wall)
        self.d = ImageDraw.Draw(self.im)
        self.lamps = []
        side = side or mul(wall, 1.25)
        # shell: back wall, ceiling, two side walls, floor
        self.rect(14, 14, 114, 100, mul(wall, 0.95))
        self.poly([(0, 0), (128, 0), (114, 14), (14, 14)], (50, 36, 28))
        self.poly([(0, 0), (14, 14), (14, 100), (0, 120)], side)
        self.poly([(128, 0), (114, 14), (114, 100), (128, 120)], mul(side, 0.8))
        self.poly([(0, 120), (14, 100), (114, 100), (128, 120), (128, 128), (0, 128)], floor)
        self.line([(14, 14), (14, 100), (114, 100), (114, 14)], mul(wall, 0.6))
        self.line([(0, 120), (128, 120)], mul(floor, 1.25))

    # --- primitives, in tile pixels
    def _p(self, pts):
        return [(x * S, y * S) for x, y in pts]

    def poly(self, pts, c):
        self.d.polygon(self._p(pts), fill=c)

    def rect(self, x0, y0, x1, y1, c, rad=0):
        box = [x0 * S, y0 * S, max(x0 * S, x1 * S - 1), max(y0 * S, y1 * S - 1)]
        if rad:
            self.d.rounded_rectangle(box, radius=rad * S, fill=c)
        else:
            self.d.rectangle(box, fill=c)

    def oval(self, cx, cy, rx, ry, c):
        self.d.ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], fill=c)

    def ring(self, cx, cy, rx, ry, c, w):
        self.d.ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], outline=c, width=int(w * S))

    def line(self, pts, c, w=1.0):
        self.d.line(self._p(pts), fill=c, width=max(1, int(w * S)), joint="curve")

    def arc(self, cx, cy, rx, ry, a0, a1, c, w):
        self.d.arc([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], a0, a1, fill=c, width=int(w * S))

    def pick(self, cols):
        return cols[int(self.r.integers(0, len(cols)))]

    def j(self, a):
        return float(self.r.uniform(-a, a))

    # --- shared furniture
    def ball(self, cx, cy, rx, ry, c):
        self.oval(cx, cy, rx, ry, mul(c, 0.66))
        self.oval(cx - rx * 0.1, cy - ry * 0.14, rx * 0.84, ry * 0.82, c)
        self.oval(cx - rx * 0.34, cy - ry * 0.38, rx * 0.3, ry * 0.26, mul(c, 1.3))

    def shelf(self, y, x0=14, x1=114, c=WOOD):
        self.rect(x0, y + 2.5, x1, y + 5, (32, 22, 18))
        self.rect(x0, y, x1, y + 2.5, c)
        self.rect(x0, y, x1, y + 0.8, mul(c, 1.3))

    def counter(self, y=90, c=WOOD, x0=8, x1=120, panels=4):
        self.rect(x0 - 1, 118, x1 + 3, 123, (38, 28, 22))
        self.rect(x0, y, x1, 120, c)
        pw = (x1 - x0) / panels
        for i in range(panels):
            self.rect(x0 + i * pw + 3, y + 9, x0 + (i + 1) * pw - 3, 115, mul(c, 0.76))
            self.rect(x0 + i * pw + 3, y + 9, x0 + (i + 1) * pw - 3, 10 + y, mul(c, 0.55))
        self.rect(x0 - 3, y, x1 + 3, y + 5, mul(c, 1.3))
        self.rect(x0 - 3, y + 5, x1 + 3, y + 6.5, mul(c, 0.5))

    def bulb(self, x=64, y=13, power=1.0):
        self.line([(x, 0), (x, y - 3)], BLACK)
        self.oval(x, y, 3.2, 3.8, (255, 236, 170))
        self.rect(x - 2, y - 6, x + 2, y - 3, (60, 46, 34))
        self.lamps.append((x, y + 4, 52, (255, 186, 96), 0.42 * power))

    def tube(self, x0=36, x1=92, y=10):
        self.rect(x0 - 3, y - 2, x1 + 3, y + 3, (80, 76, 70))
        self.rect(x0, y - 1, x1, y + 2.4, (236, 248, 238), 1.5)
        for x in np.linspace(x0, x1, 4):
            self.lamps.append((float(x), y + 3, 34, (190, 224, 210), 0.2))

    def finish(self):
        a = np.asarray(self.im.resize((T, T), Image.BOX)).astype(np.float32)
        r = self.r

        def noise(w, h):
            small = (r.random((h, w)) * 255).astype(np.uint8)
            return np.asarray(Image.fromarray(small).resize((T, T), Image.BICUBIC)).astype(np.float32) / 255 - 0.5

        # soft brush-like variation: blotches plus short slanted strokes
        stroke = Image.fromarray(((noise(44, 14) + 0.5) * 255).clip(0, 255).astype(np.uint8)).rotate(28, Image.BILINEAR, fillcolor=128)
        v = 1 + noise(12, 12) * 0.16 + (np.asarray(stroke).astype(np.float32) / 255 - 0.5) * 0.13
        a *= v[:, :, None]
        # mute the paint a little and pull it towards warm lamp colours
        grey = (a @ np.array([0.3, 0.59, 0.11], np.float32))[:, :, None]
        a = (a * 0.86 + grey * 0.14) * np.array([1.02, 0.99, 0.94], np.float32)
        yy, xx = np.mgrid[0:T, 0:T].astype(np.float32)
        # dusk: the interior falls off towards the edges, lamps add warmth
        d = np.sqrt(((xx - 64) / 92) ** 2 + ((yy - 62) / 96) ** 2)
        light = np.clip(1.14 - d ** 2 * 0.52, 0.6, 1.12)
        a *= light[:, :, None]
        for x, y, rad, col, p in self.lamps:
            g = np.exp(-(((xx - x) ** 2 + (yy - y) ** 2) / (rad * 0.55) ** 2))[:, :, None]
            a = a * (1 + g * p * 0.55) + g * np.array(col, np.float32) * p * 0.2
        return Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGB")


# ---------------------------------------------------------------- the trades
def cloth(i):
    t = Tile(i, (88, 58, 46))
    cols = [RED, ORANGE, YELLOW, TEAL, BLUE, PINK, PURPLE, GREEN]
    for row, y in enumerate((56, 70, 84)):
        x = 16
        k = row * 3
        while x < 108:
            c = cols[k % len(cols)]; k += 1
            for n in range(2):
                yy = y - n * 6
                t.rect(x, yy, x + 17, yy + 6, c, 3)
                t.rect(x + 1, yy + 0.6, x + 16, yy + 2.2, mul(c, 1.25), 1)
                t.oval(x + 3, yy + 3, 2, 2.6, mul(c, 0.55))
                t.oval(x + 3, yy + 3, 0.8, 1, CREAM)
            x += 19
    t.line([(8, 17), (120, 17)], WOOD_L, 2)
    for k, (x, c) in enumerate(zip((7, 24, 89, 106), (PINK, TEAL, RED, PURPLE))):
        low = 80 + (k % 2) * 7
        t.poly([(x + 3, 17), (x + 12, 17), (x + 16, low), (x - 1, low)], c)
        t.poly([(x + 4, 18), (x + 7, 18), (x + 5, low), (x + 2, low)], mul(c, 1.25))
        t.poly([(x + 9, 18), (x + 11, 18), (x + 13, low), (x + 10, low)], mul(c, 0.68))
        t.rect(x - 1, low - 10, x + 16, low - 6, GOLD)
        t.rect(x - 1, low - 3, x + 16, low - 1.5, GOLD)
    t.counter(92, (130, 88, 58))
    t.rect(8, 88, 120, 93, WHITE)
    # bolts stacked on the counter, one length spilling over the front
    for x, y, c in ((12, 82, ORANGE), (14, 75, TEAL), (86, 82, BLUE), (88, 75, PINK), (84, 68, YELLOW)):
        t.rect(x, y, x + 30, y + 7, c, 3.5)
        t.rect(x + 2, y + 1, x + 28, y + 2.6, mul(c, 1.25), 1)
        t.oval(x + 4, y + 3.5, 2.4, 3, mul(c, 0.55))
        t.oval(x + 4, y + 3.5, 0.9, 1.1, CREAM)
    t.rect(46, 82, 80, 89, RED, 3.5)
    t.poly([(50, 86), (76, 86), (73, 98), (81, 112), (68, 117), (60, 108), (48, 114), (53, 98)], RED)
    t.poly([(57, 88), (63, 88), (60, 100), (66, 110), (60, 108), (55, 100)], mul(RED, 1.22))
    t.line([(81, 112), (68, 117), (60, 108), (48, 114)], GOLD, 2.6)
    t.bulb(64, 10)
    return t


def sweets(i):
    t = Tile(i, (100, 70, 50))
    for y in (33, 49):
        t.shelf(y)
        for k, x in enumerate(range(18, 108, 15)):
            t.rect(x, y - 12, x + 11, y, (150, 160, 148), 3)
            t.rect(x + 1.5, y - 8, x + 9.5, y - 1, (ORANGE, YELLOW, CREAM)[(k + y) % 3], 2)
            t.rect(x + 2, y - 14, x + 9, y - 11, RED)
    # tall glass case
    t.rect(5, 57, 123, 122, WOOD_D)
    t.rect(8, 60, 120, 116, (66, 62, 56))
    for row, y in enumerate((76, 95, 114)):
        for k in range(3):
            x = 10 + k * 37
            kind = (k + row) % 3
            c = [(226, 126, 32), (234, 190, 52), (238, 232, 210)][kind]
            t.rect(x, y - 3, x + 34, y + 2, STEEL)
            t.rect(x, y - 3, x + 34, y - 1.8, WHITE)
            for tier, n in enumerate((5, 4, 3)):
                for m in range(n):
                    cx = x + 17 + (m - (n - 1) / 2) * 6.4
                    cy = y - 5.5 - tier * 4.2
                    if kind == 1:
                        t.poly([(cx - 3.8, cy), (cx, cy - 3), (cx + 3.8, cy), (cx, cy + 3)], c)
                        t.poly([(cx - 2, cy - 0.6), (cx, cy - 2.2), (cx + 2, cy - 0.6), (cx, cy + 0.6)], mul(c, 1.2))
                    else:
                        t.ball(cx, cy, 3.3, 3.1, c)
        t.rect(8, y + 2, 120, y + 3, (190, 196, 186))
    for x in (8, 45, 82, 118):
        t.rect(x, 60, x + 1.5, 116, (186, 176, 150))
    for x in (16, 90):
        t.poly([(x + 8, 60), (x + 14, 60), (x + 2, 80), (x - 4, 80)], (150, 156, 148))
    t.rect(3, 55, 125, 60, WOOD_L)
    t.bulb(40, 11); t.bulb(88, 11)
    return t


def pot(t, cx, cy, r, c):
    t.ball(cx, cy, r, r * 0.85, c)
    t.rect(cx - r * 0.45, cy - r * 1.15, cx + r * 0.45, cy - r * 0.6, mul(c, 0.85))
    t.oval(cx, cy - r * 1.15, r * 0.68, r * 0.22, mul(c, 1.25))
    t.line([(cx - r * 0.55, cy - r * 0.35), (cx - r * 0.65, cy + r * 0.25)], mul(c, 1.55), 1.2)


def utensils(i):
    t = Tile(i, (68, 52, 44))
    for x0 in (14,):
        t.line([(x0, 15), (114, 15)], (40, 30, 24), 2)
    for k, x in enumerate(range(17, 120, 19)):
        y = 30 + (k % 2) * 8
        t.line([(x, 15), (x, y - 8)], (150, 140, 120))
        pot(t, x, y, 8.5, BRASS if k % 2 else STEEL)
    t.shelf(68)
    for k, x in enumerate(range(24, 110, 21)):
        if k % 2 == 0:
            for n in range(9):
                y = 66 - n * 2.2
                t.oval(x, y, 10, 2.2, mul(STEEL, 0.62))
                t.oval(x, y - 0.8, 10, 1.5, mul(STEEL, 1.2))
        else:
            pot(t, x, 58, 10, BRASS)
    t.counter(90, (96, 66, 44))
    for x in (20, 108):
        pot(t, x, 77, 13, BRASS if x < 60 else (172, 112, 70))
    for x, n, c in ((44, 3, STEEL), (66, 5, STEEL), (86, 2, BRASS)):
        for m in range(n):
            y = 87 - m * 6
            t.poly([(x - 9, y - 4), (x + 9, y - 4), (x + 7, y + 3), (x - 7, y + 3)], c)
            t.rect(x - 6, y - 3, x - 3, y + 2, mul(c, 1.4))
            t.oval(x, y - 4, 9.5, 2, mul(c, 1.3))
    pot(t, 64, 109, 11, STEEL); pot(t, 34, 112, 8, BRASS); pot(t, 96, 112, 8, STEEL)
    t.bulb(64, 9)
    return t


def phone(t, x, y, w, h, screen):
    t.rect(x, y, x + w, y + h, (18, 18, 20), 1.8)
    t.rect(x + 1.2, y + 1.8, x + w - 1.2, y + h - 2.4, screen)
    t.poly([(x + 1.2, y + 1.8), (x + w - 1.2, y + 1.8), (x + 1.2, y + h * 0.55)], mul(screen, 1.25))


def electronics(i):
    t = Tile(i, (74, 86, 88), floor=(78, 72, 66))
    scr = [(90, 170, 200), (120, 190, 150), (190, 120, 150), (210, 170, 90), (130, 140, 220)]
    t.rect(17, 19, 78, 68, (168, 166, 150))
    for row in range(2):
        for k in range(5):
            phone(t, 20 + k * 11.5, 22 + row * 23, 9, 19, scr[(k + row * 2) % 5])
    for y, c in ((19, (120, 180, 200)), (45, (190, 150, 110))):
        t.rect(82, y, 112, y + 22, BLACK, 1)
        t.rect(84, y + 2, 110, y + 19, c)
        t.poly([(84, y + 19), (93, y + 8), (100, y + 15), (104, y + 11), (110, y + 19)], mul(c, 0.6))
    for k, x in enumerate((8, 121)):
        for y in (30, 50):
            for n in range(3):
                t.ring(x, y + n * 2, 5.5, 8, (BLACK, WHITE)[(k + (y > 40)) % 2], 1)
    for x, c in ((24, BLACK), (40, WHITE), (56, BLACK), (72, RED)):
        t.line([(x, 68), (x - 3, 76), (x + 2, 82), (x - 1, 89)], c, 1.2)
        t.rect(x - 3, 86, x + 1, 91, c)
    t.counter(88, (80, 76, 74))
    t.rect(11, 95, 117, 113, (130, 176, 180))
    for k, x in enumerate(range(15, 108, 16)):
        phone(t, x, 97, 11, 14, scr[(k + 3) % 5])
    for x in (20, 66):
        t.poly([(x + 20, 95), (x + 27, 95), (x + 13, 113), (x + 6, 113)], (176, 208, 206))
    t.rect(86, 75, 112, 88, (60, 60, 64), 2)
    t.oval(93, 81.5, 4.5, 4.5, BLACK); t.oval(106, 81.5, 3, 3, BLACK)
    t.tube(30, 98, 9)
    return t


def necklace(t, cx, y, w, drop):
    for a in np.linspace(0, np.pi, 17):
        t.oval(cx - np.cos(a) * w, y + np.sin(a) * drop, 1.35, 1.35, GOLD)
    t.oval(cx, y + drop + 2.5, 2.8, 3.2, GOLD)
    t.oval(cx - 0.6, y + drop + 1.8, 1, 1, (255, 240, 180))


def jewellery(i):
    t = Tile(i, (66, 30, 28), side=(104, 38, 36), floor=(88, 54, 44))
    for x in (17, 50, 83):
        t.rect(x, 18, x + 29, 75, BRASS, 2)
        t.rect(x + 2, 20, x + 27, 73, (132, 26, 34), 1)
        necklace(t, x + 14.5, 23, 8, 9)
        necklace(t, x + 14.5, 40, 10.5, 17)
    for x in (7, 121):
        for y in range(22, 90, 7):
            t.ring(x, y, 5, 2.4, GOLD, 1.4)
    t.counter(88, (86, 40, 36))
    t.rect(7, 76, 121, 89, (60, 20, 24), 1)
    t.rect(9, 77, 119, 87, (150, 34, 42))
    for x in range(15, 118, 8):
        t.ring(x, 81, 2.6, 2.6, GOLD, 1.2)
        t.ring(x + 2, 85, 2.6, 1.6, GOLD, 1)
    for x in (30, 64, 98):
        t.poly([(x - 11, 113), (x - 6, 96), (x + 6, 96), (x + 11, 113)], (156, 36, 44))
        necklace(t, x, 98, 5.5, 8)
    for x, y in ((31, 24), (64, 42), (97, 58), (48, 82), (90, 80)):
        t.line([(x - 3, y), (x + 3, y)], (255, 244, 200), 0.8)
        t.line([(x, y - 3), (x, y + 3)], (255, 244, 200), 0.8)
    t.bulb(33, 10, 0.9); t.bulb(95, 10, 0.9); t.bulb(64, 8, 0.7)
    return t


def general(i):
    t = Tile(i, (92, 70, 50))
    for y in (38, 57, 76):
        t.shelf(y)
        x = 17
        while x < 104:
            if t.r.random() < 0.55:
                c = t.pick([YELLOW, RED, (150, 110, 60), CREAM, GREEN])
                t.rect(x, y - 13, x + 10, y, (162, 170, 156), 3)
                t.rect(x + 1.2, y - 9, x + 8.8, y - 1, c, 2)
                t.rect(x + 1, y - 15, x + 9, y - 12, mul(BLUE if y == 57 else RED, 0.9))
                x += 12
            else:
                c = t.pick(MIXED)
                t.rect(x, y - 12, x + 9, y, c)
                t.rect(x + 1, y - 8, x + 8, y - 4, CREAM)
                x += 11
    for k, x in enumerate((12, 26, 98, 112)):
        t.line([(x + 4, 2), (x + 4, 70)], CREAM, 0.7)
        for n in range(7):
            y = 12 + n * 8.6 + (k % 2) * 3
            c = [RED, YELLOW, TEAL, ORANGE][(k + n // 3) % 4]
            t.poly([(x, y), (x + 8, y + 0.6), (x + 8.6, y + 7), (x - 0.4, y + 6.6)], c)
            t.rect(x + 1, y + 1, x + 7, y + 2.4, mul(c, 1.35))
    t.counter(84, (110, 76, 50))
    for x, c in ((21, (196, 58, 36)), (49, (228, 178, 40)), (79, (232, 224, 200)), (107, (132, 144, 72))):
        t.poly([(x - 13, 99), (x + 13, 99), (x + 15, 121), (x + 10, 125), (x - 10, 125), (x - 15, 121)], JUTE)
        t.poly([(x - 13, 101), (x - 7, 101), (x - 9, 122), (x - 14, 120)], mul(JUTE, 1.18))
        t.poly([(x + 7, 101), (x + 13, 101), (x + 14, 121), (x + 9, 123)], mul(JUTE, 0.75))
        t.oval(x, 99, 13.5, 5, mul(JUTE, 1.3))
        t.oval(x, 98.5, 11, 3.8, mul(c, 0.75))
        t.poly([(x - 10, 99), (x - 3, 92), (x + 3, 92), (x + 10, 99)], c)
        t.oval(x, 99, 10, 2.5, c)
    t.bulb(62, 12)
    return t


def chair(t, cx, flip):
    c = (58, 32, 22)
    h = (132, 80, 46)
    for col, w, off in ((c, 3.4, 0), (h, 1.2, -0.5)):
        t.arc(cx + off, 80, 12, 15, 180, 360, col, w)
        t.line([(cx - 11 + off, 80), (cx - 11 + off, 101)], col, w)
        t.line([(cx + 11 + off, 80), (cx + 11 + off, 101)], col, w)
        t.arc(cx + off, 84, 5.5, 13, 180, 360, col, w * 0.8)
        t.line([(cx - 5.5, 84), (cx - 4, 100)], col, w * 0.8)
        t.line([(cx + 5.5, 84), (cx + 4, 100)], col, w * 0.8)
    t.oval(cx, 101, 14, 4.5, c)
    t.oval(cx, 100, 12, 3.2, (150, 100, 58))
    for dx, ex in ((-11, -14), (11, 14), (-5, -6), (5, 6)):
        t.line([(cx + dx, 102), (cx + ex, 124)], c, 2.8)
    t.arc(cx, 113, 10, 4, 0, 180, c, 2)


def cafe(i):
    t = Tile(i, (162, 140, 98), side=(126, 112, 80), floor=(128, 106, 82))
    t.rect(14, 62, 114, 100, (92, 58, 38))
    for x in range(20, 112, 12):
        t.rect(x, 66, x + 7, 96, (74, 46, 32))
    t.rect(27, 17, 101, 58, WOOD_D, 3)
    t.rect(31, 21, 97, 54, (130, 160, 162))
    t.poly([(36, 54), (58, 21), (70, 21), (48, 54)], (176, 198, 192))
    t.poly([(76, 54), (90, 33), (95, 33), (81, 54)], (168, 190, 186))
    t.oval(64, 33, 4, 4, (238, 214, 150))
    for x in (6, 116):
        for y in (32, 50):
            t.rect(x, y, x + 6, y + 13, WOOD_D); t.rect(x + 1.5, y + 2, x + 4.5, y + 11, CREAM)
    t.shelf(66, 18, 110)
    for k, x in enumerate(range(22, 104, 14)):
        t.rect(x, 51, x + 11, 66, (184, 196, 182), 3.5)
        c = [(176, 118, 56), YELLOW, (188, 96, 60), CREAM][k % 4]
        for n in range(3):
            t.oval(x + 3.5 + (n % 2) * 3.5, 62 - n * 3.6, 3, 2, c)
        t.rect(x + 2, 48, x + 9, 52, STEEL)
    chair(t, 20, False); chair(t, 108, True)
    # table with checked cloth
    t.rect(59, 112, 69, 124, WOOD_D)
    t.oval(64, 125, 15, 3, WOOD_D)
    top, bot = 85, 112
    t.poly([(46, top), (82, top), (92, 94), (36, 94)], WHITE)
    t.rect(36, 94, 92, bot, WHITE)
    for row in range(6):
        for col in range(8):
            if (row + col) % 2 == 0:
                x = 36 + col * 7
                y = 85 + row * 4.5
                if y < 94:
                    f = (y - 85) / 9
                    f2 = min(1, (y + 4.5 - 85) / 9)
                    l0, l1 = 46 - 10 * f, 46 - 10 * f2
                    w0, w1 = (36 + 20 * f) / 8, (36 + 20 * f2) / 8
                    t.poly([(l0 + col * w0, y), (l0 + (col + 1) * w0, y), (l1 + (col + 1) * w1, y + 4.5), (l1 + col * w1, y + 4.5)], RED)
                else:
                    t.rect(x, y, x + 7, min(bot, y + 4.5), mul(RED, 0.88))
    for x in (56, 71):
        t.oval(x, 89, 5.5, 1.8, STEEL)
        t.rect(x - 3, 82, x + 3, 89, WHITE, 1.5)
        t.oval(x, 82, 3, 1, (120, 74, 44))
    t.bulb(20, 12, 0.7); t.bulb(108, 12, 0.7)
    return t


def chemist(i):
    t = Tile(i, (188, 196, 182), side=(160, 170, 158), floor=(146, 140, 124))
    boxes = [WHITE, WHITE, (120, 160, 170), (190, 110, 90), (216, 190, 110), (126, 158, 110), (140, 130, 168)]
    for y in (36, 52, 68, 84):
        t.rect(14, y, 114, y + 3, WHITE)
        t.rect(14, y + 3, 114, y + 4.5, (112, 120, 112))
        x = 17
        while x < 108:
            w = int(t.r.integers(5, 9)); h = int(t.r.integers(7, 12))
            c = t.pick(boxes)
            for n in range(2 if w < 7 else 1):
                if y > 36 or x + w < 46 or x > 80:
                    t.rect(x, y - h, x + w, y, c)
                    t.rect(x, y - h * 0.62, x + w, y - h * 0.32, mul(c, 0.72))
            x += w + 1.5
    for x in (45, 81):
        t.rect(x, 17, x + 2, 86, WHITE)
    # green cross
    t.rect(51, 15, 77, 42, (36, 62, 46), 3)
    for col, m in (((70, 176, 96), 0), ((140, 232, 150), 2)):
        t.rect(60 + m * 0.8, 18 + m, 68 - m * 0.8, 39 - m, col)
        t.rect(53.5 + m, 24.5 + m * 0.8, 74.5 - m, 32.5 - m * 0.8, col)
    t.lamps.append((64, 29, 24, (90, 220, 130), 0.3))
    t.counter(90, (196, 194, 176))
    t.rect(8, 100, 120, 105, (80, 146, 100))
    for x in (18, 30):
        t.rect(x, 74, x + 9, 90, (150, 96, 46), 2.5); t.rect(x + 2, 70, x + 7, 75, WHITE)
        t.rect(x + 1.5, 79, x + 7.5, 85, CREAM)
    for k in range(3):
        t.rect(90, 84 - k * 6, 116, 89 - k * 6, boxes[2 + k], 1)
    t.tube(22, 106, 9)
    return t


def marigold(t, x, y, c, r=2.6):
    t.oval(x, y, r, r, mul(c, 0.7))
    t.oval(x - 0.3, y - 0.4, r * 0.76, r * 0.72, c)
    t.oval(x - 0.8, y - 0.9, r * 0.3, r * 0.3, mul(c, 1.28))


def flowers(i):
    t = Tile(i, (56, 70, 48), side=(70, 80, 54))
    orange, yellow, white, red = (232, 124, 26), (240, 188, 34), (234, 230, 208), (176, 40, 52)
    for k, x in enumerate(range(9, 126, 11)):
        c = [orange, orange, yellow, white][k % 4]
        end = 56 + [8, 20, 2, 14][k % 4]
        for n, y in enumerate(np.arange(10, end, 4.4)):
            marigold(t, x + np.sin(n * 0.7 + k) * 0.8, y, red if n % 7 == 6 else c)
        t.poly([(x - 3, end), (x + 3, end), (x, end + 7)], GREEN)
    for cx, a in ((36, 0), (92, 1)):
        for u in np.linspace(-1, 1, 17):
            marigold(t, cx + u * 30, 10 + (1 - u * u) * 15, yellow if a else orange, 3)
    t.counter(94, (108, 76, 48))
    for cx, cy, w, c in ((24, 92, 22, orange), (66, 90, 21, white), (106, 92, 22, yellow), (43, 115, 22, red), (87, 115, 22, orange)):
        t.poly([(cx - w, cy), (cx + w, cy), (cx + w * 0.7, cy + 11), (cx - w * 0.7, cy + 11)], JUTE)
        for n in range(-3, 4):
            t.line([(cx + n * w / 4, cy + 1), (cx + n * w / 5.5, cy + 10)], mul(JUTE, 0.65))
        for tier, n in enumerate((8, 6, 4, 2)):
            for m in range(n):
                marigold(t, cx + (m - (n - 1) / 2) * w / 4.2 + t.j(0.8), cy - tier * 4 + t.j(0.8), c, 3.3)
        t.rect(cx - w - 1, cy + 0.5, cx + w + 1, cy + 3, mul(JUTE, 1.2), 1)
    t.bulb(64, 14)
    return t


def coil(t, cx, cy, r, c):
    for n in range(3):
        t.ring(cx + n * 0.7, cy + n * 1.4, r, r, mul(c, 0.75 + n * 0.2), 1.6)


def tin(t, x, y, w, h, c):
    t.rect(x, y - h, x + w, y, c, 1)
    t.rect(x + 1.5, y - h, x + 3.5, y, mul(c, 1.35))
    t.rect(x, y - h, x + w, y - h + 2, STEEL)
    t.rect(x, y - 1.5, x + w, y, mul(STEEL, 0.8))
    t.rect(x, y - h * 0.6, x + w, y - h * 0.3, CREAM)


def bucket(t, cx, y, c):
    t.arc(cx, y, 10, 11, 180, 360, STEEL, 1)
    t.poly([(cx - 11, y), (cx + 11, y), (cx + 8, y + 18), (cx - 8, y + 18)], c)
    t.poly([(cx - 8, y + 2), (cx - 4, y + 2), (cx - 3, y + 17), (cx - 6, y + 17)], mul(c, 1.3))
    t.oval(cx, y, 11.5, 3, mul(c, 1.2))
    t.oval(cx, y, 9, 2, mul(c, 0.55))


def hardware(i):
    t = Tile(i, (78, 74, 68), floor=(86, 74, 60))
    for k, x in enumerate((26, 50, 74)):
        t.line([(x, 14), (x, 20)], STEEL)
        coil(t, x, 29, 10, [(190, 100, 54), BLACK, (70, 130, 90)][k])
    for y in (59, 77):
        t.shelf(y, 14, 82, (96, 92, 86))
        for k, x in enumerate(range(17, 74, 13)):
            tin(t, x, y, 11, 14, [RED, BLUE, YELLOW, GREEN, WHITE][(k + y) % 5])
    # pipes leaning in the right half
    for k, x in enumerate((87, 93, 99, 105, 111)):
        c = [STEEL, (176, 104, 62), STEEL, (120, 132, 140), (176, 104, 62)][k]
        top = 20 + (k * 7) % 17
        t.line([(x + 3, top), (x, 104)], mul(c, 0.75), 4.6)
        t.line([(x + 2.2, top), (x - 0.8, 104)], mul(c, 1.2), 1.6)
        t.oval(x + 3, top, 2.3, 1.2, BLACK)
    t.rect(83, 66, 118, 70, WOOD_D)
    t.counter(90, (98, 78, 56), x0=8, x1=82, panels=3)
    coil(t, 24, 82, 8, (206, 170, 60))
    for k, x in enumerate((46, 56, 66)):
        tin(t, x, 90, 9, 10, [TEAL, RED, WHITE][k])
    for y in (108, 104, 100):
        bucket(t, 103, y, (110, 136, 150))
    bucket(t, 28, 104, (170, 62, 48)); bucket(t, 55, 106, (72, 120, 92))
    coil(t, 80, 114, 9, BLACK)
    t.tube(34, 94, 8)
    return t


def shirt(t, cx, y, c):
    t.arc(cx, y - 2, 2, 2.5, 160, 40, STEEL, 0.8)
    t.poly([(cx - 3, y), (cx - 10, y + 4), (cx - 14, y + 21), (cx - 9, y + 23), (cx - 7, y + 12), (cx - 8, y + 31),
            (cx + 8, y + 31), (cx + 7, y + 12), (cx + 9, y + 23), (cx + 14, y + 21), (cx + 10, y + 4), (cx + 3, y)], c)
    t.poly([(cx - 4, y), (cx, y + 6), (cx - 6, y + 4)], mul(c, 1.3))
    t.poly([(cx + 4, y), (cx, y + 6), (cx + 6, y + 4)], mul(c, 1.3))
    t.line([(cx, y + 6), (cx, y + 30)], mul(c, 0.65))
    for n in range(4):
        t.oval(cx + 2, y + 9 + n * 5.5, 0.8, 0.8, WHITE if sum(c) < 500 else WOOD_D)


def tailor(i):
    t = Tile(i, (90, 112, 106), side=(84, 98, 90))
    t.line([(10, 17), (118, 17)], WOOD_D, 2)
    for x, c in zip((25, 51, 77, 103), ((224, 218, 200), (90, 116, 170), (180, 82, 64), (206, 170, 92))):
        shirt(t, x, 21, c)
    t.shelf(66, 82, 114)
    for k, x in enumerate(range(86, 112, 7)):
        t.rect(x, 57, x + 5, 66, [RED, TEAL, YELLOW, PURPLE][k]); t.rect(x - 0.5, 56, x + 5.5, 58, WOOD_L); t.rect(x - 0.5, 64.5, x + 5.5, 66, WOOD_L)
    # sewing table and treadle
    t.rect(16, 92, 112, 98, WOOD_L); t.rect(16, 98, 112, 101, WOOD_D)
    for x in (22, 102):
        t.line([(x, 101), (x - 4, 124)], BLACK, 3); t.line([(x, 101), (x + 4, 124)], BLACK, 3)
    t.line([(20, 118), (106, 118)], BLACK, 2)
    t.poly([(44, 117), (78, 114), (80, 120), (46, 123)], (60, 54, 52))
    t.ring(94, 110, 10, 10, BLACK, 2.4)
    t.line([(84, 110), (104, 110)], BLACK); t.line([(94, 100), (94, 120)], BLACK)
    # the machine
    k = (24, 22, 24)
    t.rect(30, 85, 98, 92, k, 2)
    t.rect(80, 62, 94, 87, k, 4)
    t.rect(40, 60, 92, 71, k, 5)
    t.rect(36, 60, 50, 80, k, 4)
    t.line([(43, 79), (43, 86)], STEEL, 1.4)
    t.rect(39, 82, 47, 84, STEEL)
    t.ring(97, 70, 8, 9, k, 3.5)
    t.oval(97, 70, 2.5, 2.5, STEEL)
    t.line([(44, 62.5), (86, 62.5)], (140, 140, 150), 1.4)
    for x in range(56, 80, 5):
        t.oval(x, 67, 1.6, 1.6, GOLD)
    t.rect(66, 53, 72, 60, RED); t.rect(65, 52, 73, 54, WOOD_L)
    t.poly([(12, 91), (20, 86), (56, 88), (60, 92), (32, 93), (28, 110), (14, 108)], (196, 120, 130))
    t.line([(18, 93), (20, 106)], mul((196, 120, 130), 0.7), 2)
    t.bulb(64, 9)
    return t


def vegetables(i):
    t = Tile(i, (60, 58, 42), floor=(90, 72, 52))
    for k, x in enumerate((22, 40, 92, 108)):
        for n in range(5):
            t.ball(x + (n % 2) * 4, 22 + n * 5, 3.5, 4.5, [(198, 172, 90), GREEN][k % 2])
    t.line([(64, 16), (64, 26)], STEEL)
    t.oval(64, 31, 7, 7, STEEL); t.oval(64, 31, 5, 5, WHITE); t.line([(64, 31), (67, 28)], BLACK)
    t.line([(58, 36), (52, 47)], STEEL); t.line([(70, 36), (76, 47)], STEEL)
    t.arc(64, 45, 13, 5, 0, 180, BRASS, 2.4)

    def crate(x, y, w, h, kind):
        t.poly([(x + 3, y), (x + w - 3, y), (x + w, y + h), (x, y + h)], (50, 34, 24))
        c, rx, ry = {"tomato": ((198, 56, 40), 3.8, 3.6), "brinjal": ((108, 56, 116), 3.2, 4.6), "gourd": ((116, 156, 66), 2.6, 5.5),
                     "potato": ((182, 146, 92), 4.2, 3.3), "carrot": ((222, 116, 38), 2.2, 5.5), "cauli": ((230, 224, 190), 5, 4.5),
                     "chilli": ((74, 134, 52), 1.6, 4.5), "onion": ((172, 82, 100), 3.8, 3.8)}[kind]
        yy = y + ry * 0.6
        row = 0
        while yy < y + h - 3:
            xx = x + 4 + rx * 0.5 + (row % 2) * rx
            while xx < x + w - 3 - rx * 0.5:
                if kind == "cauli":
                    t.oval(xx, yy + 1.5, rx + 1.5, ry, (96, 138, 62))
                t.ball(xx + t.j(0.7), yy + t.j(0.7), rx, ry, c)
                xx += rx * 1.8
            yy += ry * 1.35
            row += 1
        t.rect(x - 1, y + h - 2, x + w + 1, y + h + 4, WOOD_L)
        t.line([(x - 1, y + h + 1), (x + w + 1, y + h + 1)], WOOD_D)
        t.line([(x + 3, y), (x, y + h)], WOOD_L, 1.5); t.line([(x + w - 3, y), (x + w, y + h)], WOOD_L, 1.5)

    for y, h, kinds in ((48, 16, ("gourd", "onion", "chilli")), (70, 19, ("cauli", "tomato", "brinjal")), (96, 22, ("potato", "carrot", "tomato"))):
        for k, kind in enumerate(kinds):
            crate(7 + k * 39, y, 36, h, kind)
    t.bulb(30, 12, 0.8); t.bulb(98, 12, 0.8)
    return t


def bag(t, cx, y, w, h, c):
    t.arc(cx, y, w * 0.45, h * 0.55, 180, 360, mul(c, 0.7), 1.8)
    t.poly([(cx - w * 0.75, y), (cx + w * 0.75, y), (cx + w, y + h), (cx - w, y + h)], c)
    t.poly([(cx - w * 0.75, y), (cx + w * 0.75, y), (cx + w * 0.6, y + h * 0.45), (cx - w * 0.6, y + h * 0.45)], mul(c, 1.22))
    t.rect(cx - 1.6, y + h * 0.36, cx + 1.6, y + h * 0.6, GOLD)
    t.rect(cx - w, y + h - 1.5, cx + w, y + h, mul(c, 0.6))


def shoe(t, x, y, c, flip=1):
    t.poly([(x, y), (x, y - 8), (x + 5 * flip, y - 8), (x + 8 * flip, y - 5), (x + 14 * flip, y - 4), (x + 15 * flip, y)], c)
    t.line([(x, y - 0.5), (x + 15 * flip, y - 0.5)], (30, 22, 18), 1.4)
    t.line([(x + 6 * flip, y - 5.5), (x + 12 * flip, y - 3.5)], mul(c, 1.45), 1.2)
    t.oval(x + 3 * flip, y - 8, 2.5, 1.2, BLACK)


def bags(i):
    t = Tile(i, (176, 154, 118), side=(128, 108, 82))
    t.line([(14, 18), (86, 18)], WOOD_D, 2)
    for x, y, c in ((27, 29, (150, 48, 40)), (53, 33, (66, 44, 34)), (76, 28, (60, 100, 104))):
        t.line([(x, 18), (x, y - 8)], WOOD_D)
        bag(t, x, y, 12, 19, c)
    for y in (68, 85):
        t.shelf(y, 14, 86)
        for k, x in enumerate((17, 41, 65)):
            c = [(84, 52, 34), BLACK, (156, 90, 48), (140, 50, 44)][(k + y) % 4]
            shoe(t, x, y, c); shoe(t, x + 4, y + 0.5, mul(c, 1.2))
    t.line([(90, 18), (125, 18)], WOOD_D, 2)
    for k, x in enumerate(range(92, 122, 6)):
        c = [(70, 44, 30), BLACK, (146, 92, 50), (100, 56, 36), BLACK][k]
        end = 72 + (k % 3) * 7
        t.line([(x, 22), (x + 0.5, end)], c, 3.6)
        t.rect(x - 3, 17, x + 3, 25, GOLD, 1); t.rect(x - 1.3, 19, x + 1.3, 23, c)
    t.counter(92, (108, 74, 48))
    bag(t, 26, 101, 14, 22, (182, 124, 66))
    bag(t, 101, 103, 15, 20, (104, 58, 100))
    bag(t, 100, 86, 9, 12, (60, 84, 120))
    shoe(t, 49, 114, (88, 50, 32)); shoe(t, 80, 114, (88, 50, 32), -1)
    shoe(t, 30, 91, BLACK); shoe(t, 70, 91, (160, 96, 52), -1)
    t.bulb(64, 8)
    return t


def globe(t, cx, cy, r):
    t.arc(cx, cy, r + 2, r + 2, 290, 110, BRASS, 1.6)
    t.ball(cx, cy, r, r, (72, 132, 172))
    for dx, dy, rx, ry in ((-0.4, -0.35, 0.32, 0.26), (0.3, 0.05, 0.3, 0.42), (-0.25, 0.45, 0.2, 0.25)):
        t.oval(cx + dx * r, cy + dy * r, rx * r, ry * r, (126, 158, 80))
    t.line([(cx, cy + r + 1), (cx, cy + r + 6)], BRASS, 2)
    t.oval(cx, cy + r + 7, r * 0.7, 2.2, WOOD_D)


def stationer(i):
    t = Tile(i, (108, 84, 62))
    cols = [(176, 60, 50), (64, 100, 150), (88, 132, 82), (214, 170, 66), (130, 80, 120), (206, 112, 52)]
    for y in (38, 57, 76):
        t.shelf(y)
        x = 16
        k = y
        while x < 100:
            c = cols[k % 6]; k += 1
            n = int(t.r.integers(4, 6))
            for m in range(n):
                yy = y - (m + 1) * 3
                off = t.j(1)
                t.rect(x + off, yy, x + 16 + off, yy + 2.4, c)
                t.rect(x + 13 + off, yy + 0.5, x + 16 + off, yy + 2, WHITE)
            x += 19
    globe(t, 24, 76, 12); globe(t, 108, 33, 9)
    t.counter(90, (118, 82, 52))
    for cx in (50, 70):
        for k in range(7):
            x = cx - 6 + k * 2
            tip = 63 + (k * 5) % 9
            t.line([(x, 84), (x + (k - 3) * 1.6, tip)], cols[k % 6], 1.8)
            t.oval(x + (k - 3) * 1.6, tip, 1.2, 1.6, WHITE if k % 2 else BLACK)
        t.rect(cx - 8, 78, cx + 8, 91, (164, 176, 170), 2)
        t.rect(cx - 6, 79, cx - 4, 90, WHITE)
    # open exercise book and upright books
    t.poly([(83, 90), (99, 85), (115, 90), (99, 93)], WHITE)
    t.line([(99, 85), (99, 93)], STEEL)
    for k in range(4):
        t.line([(87, 89.5 - k * 0.9), (96, 87 - k * 0.7)], (120, 140, 170), 0.5)
    for k, x in enumerate(range(14, 58, 8)):
        t.rect(x, 101 + (k % 3) * 2, x + 7, 119, cols[(k + 2) % 6])
        t.rect(x + 1, 106, x + 6, 109, CREAM)
    for k in range(5):
        t.rect(70 - (k % 2) * 2, 115 - k * 4, 104 - (k % 2) * 2, 118.5 - k * 4, cols[k])
        t.rect(100 - (k % 2) * 2, 115.6 - k * 4, 104 - (k % 2) * 2, 118 - k * 4, WHITE)
    t.tube(36, 92, 9)
    return t


def tyre(t, cx, cy, r):
    t.oval(cx, cy, r, r, (28, 26, 28))
    t.ring(cx, cy, r - 1, r - 1, (74, 70, 70), 1.2)
    t.oval(cx, cy, r * 0.52, r * 0.52, (118, 120, 118))
    t.oval(cx, cy, r * 0.36, r * 0.36, (50, 46, 44))
    t.oval(cx, cy, r * 0.13, r * 0.13, STEEL)


def spanner(t, x, y, ln):
    c = (188, 194, 192)
    t.line([(x, y), (x, y + ln)], c, 2.6)
    t.arc(x, y - 1, 3.6, 3.6, 310, 230, c, 2.2)
    t.ring(x, y + ln + 2, 3, 3, c, 1.6)


def garage(i):
    t = Tile(i, (96, 94, 82), side=(80, 76, 66), floor=(64, 58, 52))
    t.rect(46, 20, 110, 66, (130, 96, 62))
    for k, x in enumerate((53, 61, 69, 77)):
        spanner(t, x, 28, 26 - k * 4)
    t.line([(88, 28), (88, 58)], WOOD_L, 3); t.rect(82, 24, 95, 31, (60, 60, 64))
    t.line([(102, 30), (102, 44)], STEEL, 2); t.rect(99, 44, 105, 58, RED, 2)
    for y in (26, 56):
        t.line([(26, y - 18), (26, y - 12)], STEEL)
        tyre(t, 27, y, 15)
    for x, c in ((56, RED), (70, BLUE), (84, YELLOW)):
        tin(t, x, 84, 11, 13, c)
    t.shelf(84, 46, 112, (84, 80, 74))
    # oil stains
    for cx, cy, rx in ((62, 116, 26), (52, 122, 14), (84, 110, 9)):
        t.oval(cx, cy, rx, rx * 0.22, (26, 24, 28))
    t.arc(62, 116, 18, 4, 190, 320, (88, 110, 140), 1.2)
    t.arc(60, 117, 12, 2.5, 200, 330, (130, 96, 130), 1)
    # stacked tyres
    for k in range(5):
        y = 114 - k * 10
        t.rect(5, y - 5, 43, y + 5, (30, 28, 30), 5)
        t.line([(9, y - 2), (39, y - 2)], (80, 76, 76), 1.2)
        for x in range(12, 40, 6):
            t.line([(x, y + 0.5), (x - 2, y + 4)], (62, 58, 58), 1)
    t.oval(24, 69, 17, 4.5, (58, 54, 56)); t.oval(24, 69, 9, 2.2, BLACK)
    tyre(t, 100, 102, 21)
    t.rect(52, 99, 78, 111, (170, 58, 44), 2)
    t.arc(65, 99, 9, 8, 180, 360, STEEL, 1.6)
    t.line([(53, 104), (77, 104)], mul(RED, 0.6))
    t.line([(48, 119), (70, 114)], STEEL, 2.2); t.ring(72, 113.5, 3, 3, STEEL, 1.4)
    t.tube(48, 100, 9)
    return t


def pav(t, x, y, r=5.5):
    t.ball(x, y, r, r * 0.75, (208, 146, 66))
    t.rect(x - r * 0.8, y + r * 0.2, x + r * 0.8, y + r * 0.7, (228, 196, 134), 1)


def snacks(i):
    t = Tile(i, (130, 92, 56), side=(110, 78, 52))
    for y in (34, 52):
        t.shelf(y, 66, 114)
        for k, x in enumerate(range(69, 108, 13)):
            t.rect(x, y - 13, x + 10, y, [STEEL, (178, 130, 60), STEEL][k], 2)
            t.oval(x + 5, y - 13, 5, 1.5, WHITE)
    # glass box full of pav
    t.rect(70, 50, 118, 82, (138, 160, 156))
    for row in range(3):
        for k in range(4 - row % 2):
            pav(t, 77 + k * 11.5 + (row % 2) * 6, 76 - row * 9, 6)
    for x in (70, 116.5):
        t.rect(x, 50, x + 1.6, 82, (206, 196, 164))
    t.rect(68, 47, 120, 51, BRASS); t.line([(76, 72), (90, 54)], (220, 232, 224), 1)
    t.counter(82, (150, 70, 44))
    t.rect(8, 92, 120, 96, YELLOW)
    # round griddle, seen slightly from above, with patties and a kettle of oil
    t.oval(35, 79, 29, 9.5, (20, 18, 18))
    t.oval(35, 77.5, 26, 7.5, (78, 70, 66))
    for x, y in ((21, 76), (32, 73.5), (44, 75), (26, 81), (39, 80.5), (51, 79)):
        t.oval(x, y, 5.2, 2.8, (140, 80, 30))
        t.oval(x, y - 0.8, 4.4, 2, (226, 160, 52))
    # a heap of fried vada on a steel plate, with steam above the griddle
    t.oval(34, 58, 22, 4, STEEL)
    t.rect(32, 58, 36, 72, mul(STEEL, 0.7))
    for tier, n in enumerate((6, 4, 2)):
        for m in range(n):
            t.ball(34 + (m - (n - 1) / 2) * 6.6, 54.5 - tier * 5, 3.8, 3.4, (206, 138, 46))
    for x in (22, 46):
        t.line([(x, 42), (x + 3, 36), (x - 1, 29), (x + 2, 23)], (176, 136, 100), 1.3)
    for x in (80, 92, 104):
        pav(t, x, 87, 6)
        t.oval(x, 85.5, 5, 1.6, (90, 130, 60))
    # stool
    t.line([(91, 106), (86, 126)], WOOD_D, 3.6); t.line([(111, 106), (116, 126)], WOOD_D, 3.6)
    t.line([(101, 106), (101, 122)], WOOD_D, 3)
    t.line([(89, 117), (113, 117)], WOOD_D, 2)
    t.oval(101, 106, 16, 5.5, WOOD_D); t.oval(101, 104, 16, 5, (178, 128, 76))
    t.bulb(36, 14); t.bulb(96, 10, 0.6)
    return t


def optician(i):
    t = Tile(i, (176, 182, 176), side=(150, 156, 150), floor=(120, 108, 92))
    def specs(x, y, c, s=1.0):
        for dx in (-4.2, 4.2):
            t.ring(x + dx * s, y, 3.6 * s, 2.8 * s, c, 1.3)
        t.line([(x - 1 * s, y - 0.6), (x + 1 * s, y - 0.6)], c, 1)
    for row, y in enumerate((48, 62, 76)):
        t.shelf(y + 4, 16, 112, WHITE)
        for k, x in enumerate(range(25, 112, 20)):
            specs(x, y, [BLACK, (140, 80, 40), RED, BLUE, BLACK][(k + row) % 5])
    # clocks on the back wall
    for x, r, c in ((30, 11, WOOD_D), (64, 13, BRASS), (98, 11, BLACK)):
        t.oval(x, 27, r, r, c); t.oval(x, 27, r - 2.5, r - 2.5, WHITE)
        t.line([(x, 27), (x, 20)], BLACK); t.line([(x, 27), (x + 5, 29)], BLACK)
    t.counter(90, (108, 74, 48))
    t.rect(10, 93, 118, 106, (150, 184, 188))
    for k, x in enumerate(range(24, 112, 20)):
        specs(x, 100, BLACK if k % 2 else (130, 70, 40), 0.9)
    t.tube(30, 98, 9)
    return t


def salon(i):
    t = Tile(i, (92, 146, 152), side=(76, 120, 128), floor=(150, 142, 128))
    for x in (20, 70):
        t.rect(x, 22, x + 38, 68, BRASS, 3)
        t.rect(x + 3, 25, x + 35, 65, (170, 204, 208), 2)
        t.poly([(x + 6, 65), (x + 22, 25), (x + 29, 25), (x + 13, 65)], (206, 228, 228))
    t.shelf(72, 16, 112, WHITE)
    for k, x in enumerate(range(20, 108, 10)):
        h = 8 + (k * 5) % 7
        t.rect(x, 72 - h, x + 5, 72, [RED, GREEN, BLUE, PINK, YELLOW][k % 5], 1.5)
        t.rect(x + 1.5, 69 - h, x + 3.5, 72 - h, WHITE)
    # two barber chairs, seen from behind
    for x in (39, 89):
        t.rect(x - 4, 104, x + 4, 120, STEEL)
        t.oval(x, 121, 13, 4, (90, 92, 94))
        t.rect(x - 17, 92, x + 17, 106, (150, 34, 40), 4)
        t.rect(x - 13, 72, x + 13, 96, (176, 46, 50), 7)
        t.rect(x - 9, 76, x + 9, 79, mul(RED, 1.35), 1)
        t.rect(x - 7, 63, x + 7, 71, (150, 34, 40), 3)
        for dx in (-19, 15):
            t.rect(x + dx, 90, x + dx + 4, 96, STEEL, 1.5)
    # striped pole
    t.rect(4, 36, 11, 82, WHITE, 3)
    for y in range(38, 76, 10):
        t.poly([(4, y + 5), (11, y), (11, y + 4), (4, y + 9)], RED if (y // 10) % 2 else BLUE)
    t.tube(30, 98, 9)
    return t


def paan(i):
    t = Tile(i, (58, 96, 66), side=(48, 80, 56))
    # hanging sachet strips
    for k, x in enumerate(range(16, 112, 9)):
        c = [RED, YELLOW, (60, 90, 170), GREEN, ORANGE][k % 5]
        t.line([(x + 3, 10), (x + 3, 18)], STEEL)
        for y in range(18, 40 + (k * 7) % 11, 6):
            t.rect(x, y, x + 6.5, y + 5, c, 1)
            t.rect(x + 1, y + 1, x + 5.5, y + 2.2, WHITE)
    for y in (64, 80):
        t.shelf(y, 14, 114)
        for k, x in enumerate(range(18, 108, 11)):
            c = [WHITE, RED, (40, 60, 130), YELLOW][(k + y) % 4]
            t.rect(x, y - 12, x + 9, y, c, 1); t.rect(x + 1, y - 8, x + 8, y - 5, GOLD)
    t.counter(90, (120, 46, 36))
    # brass tray of betel leaves and pots of fillings
    t.oval(44, 91, 30, 7, BRASS); t.oval(44, 89.5, 26, 5, mul(BRASS, 0.8))
    for k in range(9):
        x = 24 + k * 5; y = 88 + (k % 3) * 1.6
        t.poly([(x - 6, y), (x, y - 4), (x + 6, y), (x, y + 3)], (60, 140, 60) if k % 2 else (84, 162, 70))
        t.line([(x - 5, y), (x + 5, y)], (180, 210, 140), 0.6)
    for x, c in ((82, RED), (96, WHITE), (110, (150, 90, 40))):
        t.rect(x - 6, 78, x + 6, 91, BRASS, 3); t.oval(x, 78, 6, 2.2, c)
    t.bulb(64, 9)
    return t


def juice(i):
    t = Tile(i, (206, 150, 70), side=(176, 120, 56), floor=(120, 92, 64))
    # fruit hung in nets
    for x, c in ((24, ORANGE), (46, (110, 160, 60)), (82, ORANGE), (104, (228, 196, 60))):
        t.line([(x, 8), (x, 20)], CREAM, 0.8)
        for n, row in enumerate((1, 2, 3, 2)):
            for m in range(row):
                t.ball(x + (m - (row - 1) / 2) * 7, 23 + n * 6, 4, 4, c)
    for x in range(20, 112, 15):
        c = [(236, 130, 40), (196, 40, 62), (240, 196, 50), (120, 170, 60)][(x // 15) % 4]
        t.rect(x, 56, x + 11, 76, (206, 220, 214), 2.5)
        t.rect(x + 1.5, 61, x + 9.5, 74.5, c, 2)
        t.line([(x + 7, 50), (x + 5, 62)], WHITE, 1)
    t.shelf(77, 14, 114, WHITE)
    t.counter(90, (60, 110, 84))
    t.rect(8, 98, 120, 103, YELLOW)
    # mixer jars and a heap of oranges on the counter
    for x, c in ((28, (236, 130, 40)), (52, (196, 40, 62))):
        t.rect(x - 7, 82, x + 7, 90, STEEL, 2)
        t.poly([(x - 6, 82), (x - 8, 68), (x + 8, 68), (x + 6, 82)], (200, 216, 212))
        t.poly([(x - 5.5, 81), (x - 6.5, 73), (x + 6.5, 73), (x + 5.5, 81)], c)
        t.rect(x - 6, 65, x + 6, 68, BLACK, 1)
    for tier, n in enumerate((6, 4, 2)):
        for m in range(n):
            t.ball(93 + (m - (n - 1) / 2) * 7.5, 86 - tier * 6, 4.4, 4.2, ORANGE)
    t.tube(34, 94, 6)
    return t


def travel(i):
    t = Tile(i, (196, 186, 160), side=(168, 158, 134), floor=(112, 98, 80))
    # posters of places
    for k, (x, sky, land) in enumerate(((18, (120, 180, 220), (196, 164, 100)), (50, (240, 170, 100), (60, 110, 100)), (82, (150, 190, 230), (90, 140, 70)))):
        t.rect(x, 20, x + 28, 58, WHITE)
        t.rect(x + 2, 22, x + 26, 56, sky)
        if k == 0:
            t.poly([(x + 6, 50), (x + 14, 30), (x + 22, 50)], land)
        elif k == 1:
            t.rect(x + 2, 44, x + 26, 56, land); t.oval(x + 14, 38, 6, 6, YELLOW)
        else:
            t.poly([(x + 2, 56), (x + 12, 32), (x + 20, 46), (x + 26, 38), (x + 26, 56)], land)
            t.poly([(x + 9, 39), (x + 12, 32), (x + 16, 39)], WHITE)
    # a model bus on a shelf
    t.shelf(74, 16, 80)
    t.rect(28, 62, 66, 73, RED, 3)
    for x in range(31, 62, 7):
        t.rect(x, 64, x + 5, 68, (190, 220, 226))
    for x in (35, 59):
        t.oval(x, 73.5, 3, 3, BLACK)
    t.oval(98, 66, 11, 11, (70, 130, 180))
    t.poly([(92, 60), (100, 58), (103, 66), (96, 72), (90, 66)], (100, 150, 80))
    t.rect(94, 77, 102, 82, WOOD_D)
    t.counter(90, (84, 66, 104))
    # ledger, telephone and a desk screen
    t.rect(18, 84, 42, 90, WHITE); t.line([(30, 84), (30, 90)], STEEL)
    t.rect(52, 83, 68, 90, BLACK, 2); t.arc(60, 82, 8, 5, 180, 360, BLACK, 2.6)
    t.rect(84, 66, 112, 86, BLACK, 1.5); t.rect(87, 69, 109, 83, (120, 180, 200)); t.rect(95, 86, 101, 90, BLACK)
    t.tube(30, 98, 9)
    return t


def laundry(i):
    t = Tile(i, (180, 196, 204), side=(150, 166, 176), floor=(126, 118, 106))
    t.line([(10, 18), (118, 18)], STEEL, 2)
    cols = [WHITE, (150, 180, 220), WHITE, (230, 190, 190), (90, 100, 130), WHITE]
    for k, x in enumerate(range(22, 112, 17)):
        shirt(t, x, 22, cols[k])
    t.shelf(72, 14, 114, WHITE)
    for k, x in enumerate(range(18, 104, 24)):
        for n in range(3):
            c = [WHITE, (170, 196, 224), (232, 214, 180), (210, 170, 180)][(k + n) % 4]
            t.rect(x, 66 - n * 5.5, x + 19, 71 - n * 5.5, c, 1.5)
            t.line([(x + 2, 68 - n * 5.5), (x + 17, 68 - n * 5.5)], mul(c, 0.75), 0.6)
    t.counter(92, (96, 110, 130))
    t.rect(8, 88, 120, 93, WHITE)
    # the big iron
    t.poly([(64, 88), (66, 80), (90, 78), (102, 88)], (70, 72, 78))
    t.arc(81, 80, 11, 9, 180, 360, BLACK, 3)
    t.rect(18, 80, 48, 88, (170, 196, 224), 2)
    t.tube(30, 98, 9)
    return t


TRADES = [cloth, sweets, utensils, electronics, jewellery, general, cafe, chemist,
          flowers, hardware, tailor, vegetables, bags, stationer, garage, snacks,
          optician, salon, paan, juice, travel, laundry]


def main():
    atlas = Image.new("RGB", (T * GRID, T * GRID))
    rows = []
    for i, fn in enumerate(TRADES):
        x, y = i % GRID, i // GRID
        atlas.paste(fn(i).finish(), (x * T, y * T))
        rows.append('\t"%s": Vector4i(%d, %d, 1, 1),' % (fn.__name__, x, y))
    atlas.save(os.path.join(ROOT, "art", "shop_atlas.png"), optimize=True)
    with open(os.path.join(ROOT, "src", "art", "shop_tiles.gd"), "w") as f:
        f.write("class_name ShopTiles\nextends RefCounted\n"
                "## Generated by tools/art/gen_shops.py. Do not edit by hand.\n"
                "## Open shop fronts on art/shop_atlas.png: rects in 128 px tiles (x, y, w, h).\n\n"
                "const GRID := %d\nconst RECTS := {\n%s\n}\n" % (GRID, "\n".join(rows)))


if __name__ == "__main__":
    main()
