"""Where things stand in the lane, measured off the reel's stall shot.

The reel frame is 1180 x 2300 px with the horizon at y = 1032 and a focal
length of 2000 px. at(x, y, d) turns a reel pixel at depth d into metres, so
every object can be placed by reading its pixel off the frame.
Lane space: camera over the origin, looking along -Z, road at y = 0."""
import math

import numpy as np

F, CX, HY = 2000.0, 590.0, 1032.0
KERB = 0.15
EYE = 2.07 + KERB


def at(x, y, d):
    return np.array([(x - CX) / F * d, EYE - (y - HY) / F * d, -d])


# ---- the chawl facade: a wall that ends in a rounded corner
A = np.array([-10.8, -24.2])
C = np.array([0.55, -35.7])
L1 = float(np.linalg.norm(C - A))
DIR = (C - A) / L1
NRM = np.array([-DIR[1], DIR[0]])          # out of the wall, toward the camera
R = 2.2                                    # corner radius
L2 = R * math.radians(100)
L3 = 6.5
ROOF = 16.2


def wall(s, out=0.0):
    """Ground point and outward normal at s metres along the facade."""
    if s <= L1:
        p, n = A + DIR * s, NRM
    else:
        o = C - NRM * R
        a = min(s - L1, L2) / R
        c, k = math.cos(a), math.sin(a)
        n = NRM * c + DIR * k
        p = o + n * R
        if s > L1 + L2:
            t = -NRM * c + DIR * -0.0
            d = np.array([-n[1], n[0]]) * -1
            p = p + d * (s - L1 - L2) if (d @ -NRM) > 0 else p - d * (s - L1 - L2)
    p = p + n * out
    return np.array([p[0], p[1]]), n


def s_of(px):
    """Facade s whose ground point sits at reel column px."""
    ss = np.linspace(0, L1 + L2, 900)
    xs = [CX + F * wall(s)[0][0] / -wall(s)[0][1] for s in ss]
    return float(ss[int(np.argmin(np.abs(np.array(xs) - px)))])


def h_of(px, py):
    """Height on the facade behind reel pixel (px, py)."""
    d = -wall(s_of(px))[0][1]
    return EYE - (py - HY) / F * d


# reel pixel boxes: x0, y0, x1, y1, kind
WINDOWS = [(92, 152, 150, 292, 0), (406, 262, 474, 374, 1), (508, 296, 546, 388, 4), (4, 372, 106, 502, 4), (404, 472, 478, 592, 2),
           (508, 512, 562, 596, 1), (98, 618, 150, 680, 2), (250, 656, 310, 702, 2), (404, 664, 460, 718, 2), (506, 676, 562, 724, 2), (22, 640, 64, 668, 2)]
CHAJJAS = [(388, 456, 520, 478), (0, 352, 156, 384), (0, 594, 160, 612), (392, 652, 572, 670)]
BALCONIES = [(206, 296, 378, 412, 214), (196, 494, 380, 610, 436)]     # x0, rail top, x1, slab top, opening top
CORNER = [(576, 402, 678, 470, 318), (582, 580, 680, 642, 510)]
ACS = [(-6, 166, 62, 232), (126, 444, 190, 504)]
PIPES = [172, 385]
BOARDS = [(-90, 700, 160, 812, 0), (178, 704, 408, 812, 1), (422, 746, 646, 836, 2)]


def facade_spec():
    led = []
    for x0, y0, x1, y1 in CHAJJAS:
        led.append((s_of(x0), s_of(x1), h_of((x0 + x1) / 2, y1)))
    for b in BALCONIES + CORNER:
        led.append((s_of(b[0]) - 0.2, s_of(min(b[2], 640)) + 0.2, h_of((b[0] + min(b[2], 640)) / 2, b[3] + 30)))
    for x0, y0, x1, y1, _k in WINDOWS:
        led.append((s_of(x0) - 0.1, s_of(x1) + 0.1, h_of((x0 + x1) / 2, y1)))
    return {"ledges": led}
