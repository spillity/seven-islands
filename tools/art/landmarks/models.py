"""The 38 landmark models. Each function builds into lkit.M (front faces +Z).

Real-place notes are for the team only; the game never shows a real name.
"""
import math
import random

from lkit import (arch_panel, arch_wall, balustrade, band, bench, boat, box, cart, chhatri, clock_face,  # noqa: F401
                  column, cone, crenels, cyl, deco_block, dome, facade_ring, flag, gable, gable_x, gothic_block,
                  gothic_tower, hip, jaali, lamp, lathe, laundry_line, minaret, ngon, paving_grid, pinnacle,
                  plane_y, plaza, prism, quad_xy, railing, rect, rose_window, saracenic_bay, saracenic_block,
                  sign_board, sphere, spire, stall, statue, steps, tetrapod, tree, tube, window_grid)
import lkit

REGISTRY = {}


def landmark(lid, tier):
    def deco(fn):
        REGISTRY[lid] = (fn, tier)
        return fn
    return deco


def m():
    return lkit.M


# ================================================================ Colaba

@landmark("darya_darwaza", "A")
def darya_darwaza():
    """Sea Gate (Gateway of India, 1924, public domain): basalt triumphal
    arch, four octagonal corner turrets with domed tops, side halls with
    arched openings, harbour steps down to the water. L1."""
    W, D, H = 19.0, 11.0, 14.5
    plaza(44, 34, "stone_grey", 0.15)
    paving_grid(44, 34, 0.15, 2.0)
    y0 = 0.15
    with m().at((0, y0, 0)):
        box((0, 0.5, 0), (W + 2, 1.0, D + 2), "basalt_dk", col=True)
        with m().at((0, 1.0, 0)):
            # main arch: front and back faces with a real opening
            for zf, yaw in ((D / 2 - 0.6, 0.0), (-D / 2 + 0.6, math.pi)):
                with m().at((0, 0, zf), yaw):
                    arch_wall(W, H, 1.2, 7.0, 4.2, 6.6, "pointed", "basalt", "basalt_dk")
            # side walls of the hall with a smaller crossing arch each
            for sx in (-1, 1):
                with m().at((sx * (W / 2 - 0.6), 0, 0), sx * math.pi / 2):
                    arch_wall(D - 2.4, H, 1.2, 4.0, 2.6, 4.6, "pointed", "basalt", "basalt_dk")
            # vault ceiling inside the arch
            box((0, H - 1.4, 0), (W - 2.4, 0.6, D - 2.4), "basalt_dk")
            # front decoration: frames round the arch, string courses, jaali bands
            for zf, yaw in ((D / 2, 0.0), (-D / 2, math.pi)):
                with m().at((0, 0, 0), yaw):
                    z = D / 2
                    for y in (H * 0.48, H * 0.86):
                        box((0, y, z), (W + 0.2, 0.35, 0.4), "basalt_dk")
                    # flanking blind arches with balconies
                    for sx in (-1, 1):
                        with m().at((sx * 6.6, 1.4, z)):
                            saracenic_bay(2.4, 4.6, 0.0, "pointed", "basalt", "basalt_dk", True, False)
                        with m().at((sx * 6.6, 8.0, z)):
                            saracenic_bay(1.6, 2.6, 0.0, "cusped", "basalt", "basalt_dk", True, True)
                    jaali(-3.0, 3.0, H * 0.88, H - 0.3, z + 0.02, "basalt", "basalt_dk", 0.4)
                    for k in range(-4, 5):
                        box((k * 2.0, H * 0.9, z + 0.25), (0.25, 0.25, 0.5), "basalt_dk")
            crenels(W, D, H, 0.9, "basalt", 0.9)
            box((0, H + 0.05, 0), (W - 1, 0.1, D - 1), "basalt_dk")
            # the four corner turrets
            for sx in (-1, 1):
                for sz in (-1, 1):
                    x, z = sx * (W / 2 - 0.2), sz * (D / 2 - 0.2)
                    prism(ngon(1.5, 8, None, x, z), -0.2, H + 1.0, "basalt", col=True)
                    for y in (H * 0.48, H * 0.86, H + 1.0):
                        prism(ngon(1.7, 8, None, x, z), y - 0.3, y, "basalt_dk")
                    for y in (3.0, 9.0):
                        with m().at((x + sx * 0.0, y, z + sz * 1.42), 0.0 if sz > 0 else math.pi):
                            arch_panel(0, 0, 0, 0.7, 1.8, "cusped", "void", "basalt_dk")
                    # open pavilion and dome
                    chhatri((x, H + 1.0, z), 1.45, 4.2, "basalt", "basalt", 8, "round")
            # central dome hidden behind the parapet, as on the real one
            dome((0, H, 0), 3.2, 2.2, "basalt", "flat", 16, finial=None)
        # side halls (lower wings)
        for sx in (-1, 1):
            with m().at((sx * (W / 2 + 4.6), 0, 0)):
                box((0, 0.5, 0), (8.6, 1.0, D - 1), "basalt_dk", col=True)
                with m().at((0, 1.0, D / 2 - 1.0)):
                    arch_wall(8.4, 7.0, 0.8, 3.0, 1.9, 3.3, "pointed", "basalt", "basalt_dk")
                with m().at((0, 1.0, -D / 2 + 1.0), math.pi):
                    arch_wall(8.4, 7.0, 0.8, 3.0, 1.9, 3.3, "pointed", "basalt", "basalt_dk")
                with m().at((sx * 4.0, 1.0, 0), sx * math.pi / 2):
                    arch_wall(D - 2.8, 7.0, 0.6, 2.4, 1.4, 3.0, "pointed", "basalt", "basalt_dk")
                box((0, 8.2, 0), (8.6, 0.4, D - 1.2), "basalt_dk")
                crenels(8.4, D - 1.6, 8.4, 0.6, "basalt", 0.7)
                for sz in (-1, 1):
                    chhatri((sx * 3.6, 8.4, sz * (D / 2 - 1.6)), 0.9, 2.8, "basalt", "basalt", 6, "round")
    # harbour steps down to the sea (front, +Z) and the sea wall
    with m().at((0, 0, 17.0)):
        for i in range(6):
            box((0, -0.25 - i * 0.28, i * 0.7 + 0.35), (16, 0.28, 0.7), "basalt_dk", col=(i < 3))
    for sx in (-1, 1):
        box((sx * 14.5, -0.3, 18.5), (13, 1.2, 1.0), "basalt_dk", col=True)
    # lamps and a couple of carts on the plaza
    for x in (-18, -9, 9, 18):
        lamp((x, 0.15, 14.0), 5.2)
    for x in (-18, 18):
        lamp((x, 0.15, -14.0), 5.2)
    cart((-12, 0.15, 9), 0.4, "saffron", 1)
    cart((13, 0.15, 10), -0.6, "red", 2)


@landmark("sagar_mahal_hotel", "A")
def sagar_mahal_hotel():
    """Sea palace hotel, INSPIRED by the harbour palace hotel (its facade is a
    registered trademark, so: one grey-green central dome instead of the red
    one, fewer bays, plain gables, no signature turrets). The plain 1970s
    tower stands behind. L2. 26/11 memorial zone."""
    W, D, F, FH = 58.0, 18.0, 6, 3.4
    H = F * FH
    plaza(W + 10, D + 22, "stone_grey", 0.15)
    with m().at((0, 0.15, 0)):
        # main block in banded cream stone with red-brown trim
        prism(rect(W, D), 0, H, "plaster_c", col=True)
        band(W, D, 0, 1.2, 0.2, "stone_dk")
        for f in range(1, F + 1):
            band(W, D, f * FH - 0.3, 0.3, 0.16, "stone_red" if f % 2 else "stone_dk")
        # front bays: projecting blocks with arcaded balconies
        for bx in (-22.0, -9.0, 9.0, 22.0):
            with m().at((bx, 0, D / 2)):
                prism(rect(8.0, 2.0, 0, 1.0), 0, H + 1.2, "plaster_c", col=True)
                for f in range(1, F):
                    with m().at((0, f * FH, 2.0)):
                        for k in (-2.6, 0.0, 2.6):
                            with m().at((k, 0.4, 0)):
                                arch_panel(0, 0, 0, 1.4, 2.4, "round", "void", "stone_red", 0.12)
                    box((0, f * FH + 0.1, 2.5), (7.6, 0.18, 1.0), "stone_dk")
                    balustrade((-3.8, 2.95), (3.8, 2.95), f * FH + 0.2, 0.9, "plaster_w", 0.35)
                gable((0, H + 1.2, 1.0), 8.0, 2.0, 3.0, "roof_red", "plaster_c")
        # windows between bays
        for sx in (-15.5, -2.0, 2.0, 15.5):
            with m().at((sx, 0, D / 2)):
                window_grid(-2.0, 2.0, 1.0, F, FH, 0.0, 2, "round", 1.0, 2.0, "void", "stone_red")
        for s in (1, 2, 3):
            with m().at((0, 0, 0), [0, math.pi / 2, math.pi, -math.pi / 2][s]):
                L = W if s == 2 else D
                Dd = D if s == 2 else W
                window_grid(-L / 2 + 1, L / 2 - 1, 1.0, F, FH, Dd / 2, int(L / 3.0), "round", 1.0, 2.0, "void", "stone_red")
        # hipped red roofs and the corner towers
        hip((0, H, 0), W, D, 4.5, "roof_red", ridge=W - D)
        for sx in (-1, 1):
            for sz in (-1, 1):
                x, z = sx * (W / 2 - 2.5), sz * (D / 2 - 2.5)
                prism(rect(6, 6, x, z), 0, H + 4.0, "plaster_c", col=True)
                prism(rect(6.4, 6.4, x, z), H + 3.6, H + 4.0, "stone_red")
                dome((x, H + 4.0, z), 2.6, 3.6, "dome_grey", "round", 14, drum=0.8)
        # the single central dome on a tall drum
        prism(ngon(6.0, 12), H, H + 6.0, "plaster_c")
        with m().at((0, H, 0)):
            for k in range(8):
                a = 2 * math.pi * k / 8
                with m().at((0, 0, 0), a):
                    arch_panel(0, 1.2, 6.0, 1.4, 3.0, "round", "void", "stone_red")
        dome((0, H + 6.0, 0), 6.4, 8.0, "dome_grey", "round", 20, ribs=True)
        for k in range(4):
            a = 2 * math.pi * k / 4 + math.pi / 4
            chhatri((7.6 * math.cos(a), H + 0.0, -7.6 * math.sin(a)), 1.2, 4.2, "plaster_c", "dome_grey", 6, "round")
        # porch over the entrance
        with m().at((0, 0, D / 2 + 3.0)):
            for x in (-4.0, -1.3, 1.3, 4.0):
                column((x, 0, 2.0), 0.35, 4.6, "plaster_w")
            box((0, 4.9, 0.5), (10, 0.6, 5.5), "stone_red", col=False)
            balustrade((-5, 3.2), (5, 3.2), 5.2, 0.8, "plaster_w", 0.35)
        # the tower wing behind: a plain modern slab
        with m().at((6.0, 0, -D / 2 - 9.0)):
            TH = 48.0
            prism(rect(30, 12), 0, TH, "concrete", col=True)
            for f in range(1, 16):
                box((0, f * 3.0, 6.2), (30.4, 0.35, 0.6), "plaster_w")
                box((0, f * 3.0, -6.2), (30.4, 0.35, 0.6), "plaster_w")
                M_ = m()
                M_.face([(-14.5, f * 3.0 - 2.4, 6.02), (14.5, f * 3.0 - 2.4, 6.02), (14.5, f * 3.0 - 0.6, 6.02), (-14.5, f * 3.0 - 0.6, 6.02)], "glass")
            for x in range(-14, 15, 3):
                box((x, TH / 2, 6.35), (0.25, TH, 0.4), "plaster_w")
            box((0, TH + 1.0, 0), (31, 2.0, 13), "plaster_w")
            hip((0, TH + 2.0, 0), 31, 13, 2.5, "roof_red", ridge=18)
    for x in (-30, -15, 15, 30):
        lamp((x, 0.15, D / 2 + 9.5), 5.0)
    for x in (-27, 27):
        tree((x, 0.15, D / 2 + 6.0), 7, 3, "palm", seed=int(x))


@landmark("kulaba_bazaar_road", "C")
def kulaba_bazaar_road():
    """Arcaded causeway shopping street: a 3-storey colonial row whose
    ground floor is a colonnade, with stalls under it. L3."""
    L, D, F, FH = 52.0, 10.0, 3, 3.4
    rng = random.Random(3)
    x = -L / 2
    i = 0
    while x < L / 2 - 1:
        w = rng.choice([8.0, 10.0, 12.0])
        w = min(w, L / 2 - x)
        cx = x + w / 2
        mat = rng.choice(["plaster_c", "plaster_w", "deco_yellow", "deco_mint", "deco_peach"])
        with m().at((cx, 0, 0)):
            prism(rect(w, D - 3.0, 0, -1.5), 0, F * FH, mat, col=True)
            box((0, FH + 0.2, 1.3), (w, 0.4, 3.2), mat)          # arcade roof slab
            prism(rect(w, 3.0, 0, 1.5), FH + 0.4, F * FH, mat)   # upper floors over the arcade
            M_ = m()
            for k in range(int(w / 3.0)):
                ax = -w / 2 + 1.5 + k * 3.0
                column((ax, 0, 2.8), 0.22, FH, "plaster_w", 6)
            band(w, D, F * FH, 0.5, 0.15, "stone_dk")
            window_grid(-w / 2 + 0.5, w / 2 - 0.5, FH + 1.2, F - 1, FH, 3.0, int(w / 2.5), "flat", 0.9, 1.8, "void", "wood")
            for k in range(int(w / 2.5)):
                box((-w / 2 + 1.25 + k * 2.5, FH + 1.0, 3.35), (1.6, 0.12, 0.6), "wood")
            sign_board((0, FH - 0.5, -0.05), w * 0.8, 0.7, rng.choice(["red", "blue", "green", "yellow"]), "white", 0.0, 7, i)
            # shop fronts at the back of the arcade
            M_.face([(-w / 2 + 0.3, 0.2, 0.01), (w / 2 - 0.3, 0.2, 0.01), (w / 2 - 0.3, 2.6, 0.01), (-w / 2 + 0.3, 2.6, 0.01)], "void")
        x += w
        i += 1
    # pavement stalls along the arcade front
    for k in range(7):
        stall((-L / 2 + 5 + k * 7.0, 0, 5.2), 0.0, ["red", "blue", "saffron", "green"][k % 4], ["yellow", "pink", "white"][k % 3], k)


@landmark("panther_cafe", "C")
def panther_cafe():
    """Old corner café: a 2-storey corner building, open arched front,
    ceiling fans, little tables. No logo or name echo. L3. 26/11 memorial."""
    W, D = 14.0, 10.0
    prism(rect(W, D), 0, 7.4, "plaster_c", col=False)
    m().solid((0, 3.7, -1.5), (W, 7.4, D - 3))
    with m().at((0, 0, D / 2)):
        arch_wall(W, 3.8, 0.4, 2.6, 1.0, 2.6, "round", "plaster_c", col=False)
    for sx in (-1, 1):
        with m().at((sx * W / 2, 0, 0), sx * math.pi / 2):
            arch_wall(D, 3.8, 0.4, 2.6, 1.0, 2.6, "round", "plaster_c", col=False)
    box((0, 3.9, 0), (W + 0.6, 0.3, D + 0.6), "wood")
    window_grid(-W / 2 + 1, W / 2 - 1, 4.6, 1, 3.2, D / 2, 4, "flat", 1.2, 1.8, "void", "wood")
    box((0, 7.6, 0), (W + 0.4, 0.4, D + 0.4), "stone_red")
    sign_board((0, 4.4, D / 2 + 0.3), 9.0, 0.9, "black", "yellow", 0.0, 8, 4)
    for x in (-4, 0, 4):
        for z in (-2, 1.5):
            cyl((x, 0, z), 0.04, 0.72, "metal", 4)
            cyl((x, 0.72, z), 0.45, 0.04, "marble", 8)
            box((x, 3.6, z), (0.06, 0.4, 0.06), "metal")
            box((x, 3.38, z), (1.2, 0.03, 0.12), "wood_lt")
            box((x, 3.38, z), (0.12, 0.03, 1.2), "wood_lt")


@landmark("st_judes_by_the_sea", "B")
def st_judes_by_the_sea():
    """Gothic garrison church with a tall spire, the southern skyline mark
    (St John's Afghan Church, 1858, public domain). L1. Sacred zone."""
    with m().at((0, 0, -6)):
        H, rh = gothic_block(12.0, 30.0, 1, 10.0, "stone", "stone_dk", "roof_grey", "pointed", 1, 7, 6.0, True, 0, False)
        for z in range(-12, 13, 4):
            for sx in (-1, 1):
                box((sx * 6.4, 4.5, z), (0.9, 9.0, 0.9), "stone")
                pinnacle((sx * 6.4, 9.0, z), 0.3, 1.8, "stone")
        with m().at((0, 0, -15.0), math.pi):
            rose_window((0, 7.0, 0.05), 2.0)
    # west tower and spire at the front
    with m().at((0, 0, 11.0)):
        gothic_tower(3.6, 22.0, "stone", "stone_dk", 4, 22.0, "stone_grey", False, True, True)
        with m().at((0, 0, 3.6)):
            arch_panel(0, 0, 0.02, 2.0, 4.0, "pointed", "wood", "stone_dk", 0.2, sill=False)
    for z in (-20, 0, 18):
        for sx in (-14, 14):
            tree((sx, 0, z), 8, 3.5, seed=z + sx)
    railing((-16, 24), (16, 24), 0, 1.4)


@landmark("machhi_bandar", "C")
def machhi_bandar():
    """Fishing dock: long open sheds, ice and fish crates, a quay edge and
    painted trawlers moored at the front (+Z, the water). L3."""
    plaza(60, 30, "concrete_dk", 0.15)
    for k, x in enumerate((-18, 0, 18)):
        with m().at((x, 0.15, -3)):
            for cx in (-7, 0, 7):
                for cz in (-6, 6):
                    cyl((cx, 0, cz), 0.18, 5.0, "metal", 6)
            gable((0, 5.0, 0), 16, 14, 2.4, "roof_grey" if k % 2 else "rust")
            m().solid((0, 3.0, 0), (1.0, 6.0, 1.0))
    rng = random.Random(6)
    for i in range(40):
        c = rng.choice(["blue", "red", "yellow", "white", "concrete"])
        box((rng.uniform(-26, 26), 0.15 + 0.3 + 0.6 * (i % 2), rng.uniform(-2, 10)), (1.2, 0.6, 0.8), c)
    box((0, -0.6, 15.5), (60, 1.6, 1.0), "concrete_dk", col=True)
    for x in range(-27, 28, 6):
        cyl((x, 0.15, 14.8), 0.25, 0.6, "metal", 6)
    for k, x in enumerate((-20, -9, 3, 14, 24)):
        boat((x, -1.1, 22 + (k % 2) * 3), 0.05 * (k - 2), 11.0, ["blue", "red", "green", "blue", "yellow"][k],
             ["yellow", "white", "yellow", "red", "blue"][k], True, True)


@landmark("royal_talkies", "B")
def royal_talkies():
    """1930s Art Deco cinema on a fountain circle (Regal, 1933): a stepped
    corner tower, sign fin, marquee. The small domed fountain sits in front.
    L1 for the massing; the name and lettering are invented."""
    with m().at((0, 0, -6)):
        H = deco_block(28.0, 20.0, 4, 3.6, "deco_peach", "plaster_w", True, True, True, (0, 1), True, True)
        # corner tower and vertical sign fin
        with m().at((-10.5, 0, 6.5)):
            cyl((0, 0, 0), 4.0, H + 6.0, "deco_peach", 16, smooth=True)
            for k in range(5):
                cyl((0, H - 2 + k * 1.6, 0), 4.2, 0.25, "plaster_w", 16)
            box((0, H + 4.0, 4.3), (0.5, 12.0, 1.4), "red")
            for k in range(7):
                box((0.0, H + 9.0 - k * 1.5, 5.05), (0.6, 1.0, 0.1), "glow")
        box((2, 4.2, 10.6), (22, 0.5, 2.6), "plaster_w")       # marquee canopy
        for k in range(10):
            box((-8 + k * 2.2, 3.95, 11.9), (1.6, 0.4, 0.05), "glow_w")
        M_ = m()
        M_.face([(-6, 0.15, 10.02), (10, 0.15, 10.02), (10, 3.8, 10.02), (-6, 3.8, 10.02)], "void")
    # fountain in front
    with m().at((10, 0, 12)):
        lathe((0, 0, 0), [(3.0, 0), (3.0, 0.7), (2.7, 0.7), (2.7, 0.2), (0, 0.2)], 16, "stone_grey", smooth=False)
        cyl((0, 0.2, 0), 2.6, 0.35, "water", 16)
        for k in range(6):
            a = 2 * math.pi * k / 6
            column((1.4 * math.cos(a), 0.2, -1.4 * math.sin(a)), 0.15, 3.0, "stone", 6, False, True)
        dome((0, 3.2, 0), 1.8, 1.6, "stone", "round", 12)
        m().solid((0, 1.6, 0), (4, 3.2, 4))


# =================================================================== Fort

@landmark("rajgad_museum", "B")
def rajgad_museum():
    """Indo-Saracenic museum (1922, public domain): a great white ribbed dome
    on a drum over a basalt hall, wings with chhatris, a garden in front. L1."""
    plaza(70, 54, "grass", 0.05, col=True)
    with m().at((0, 0.05, -6)):
        H = saracenic_block(56.0, 22.0, 3, 4.2, "basalt", "basalt_dk", "cusped", True, True)
        # central projecting entrance block
        with m().at((0, 0, 11)):
            prism(rect(16, 6, 0, 0), 0, H + 3.0, "basalt", col=True)
            with m().at((0, 0, 3.0)):
                arch_wall(16, H + 3.0, 0.8, 6.0, 3.0, 5.0, "cusped", "basalt", "basalt_dk", col=False)
            crenels(16, 6, H + 3.0, 0.7, "basalt", 0.8)
            for sx in (-1, 1):
                minaret((sx * 7.6, H + 3.0, 2.6), 0.7, 4.0, "basalt", 1, "dome_white")
        # drum and the big ribbed dome
        prism(ngon(9.0, 16), H, H + 5.0, "basalt", col=False)
        with m().at((0, H, 0)):
            for k in range(8):
                with m().at((0, 0, 0), 2 * math.pi * k / 8):
                    arch_panel(0, 1.0, 9.0, 1.6, 3.2, "cusped", "void", "basalt_dk")
        dome((0, H + 5.0, 0), 9.4, 11.0, "dome_white", "bulb", 24, ribs=True)
        for sx in (-1, 1):
            for sz in (-1, 1):
                chhatri((sx * 25.5, H + 0.7, sz * 8.5), 1.6, 5.0, "basalt", "dome_white", 8, "onion")
    for x in (-26, -14, 14, 26):
        tree((x, 0.05, 18), 7, 3.2, seed=x)
    for x in (-8, 8):
        tree((x, 0.05, 22), 9, 1.8, "palm", seed=x)
    with m().at((0, 0.05, 20)):
        lathe((0, 0, 0), [(2.2, 0), (2.2, 0.5), (2.0, 0.5), (2.0, 0.1), (0, 0.1)], 12, "stone", smooth=False)
        cyl((0, 0.1, 0), 1.9, 0.3, "water", 12)


@landmark("kaala_ashwa_chowk", "C")
def kaala_ashwa_chowk():
    """Art-district chowk: a low row of heritage galleries and a library,
    a black horse statue on a tall plinth (an invented riderless horse). L2."""
    rng = random.Random(9)
    x = -24
    for k, w in enumerate((10, 14, 12, 12)):
        mat = ["stone", "plaster_w", "stone_grey", "plaster_c"][k]
        with m().at((x + w / 2, 0, -6)):
            if k == 1:
                deco_block(w, 10, 2, 3.8, "plaster_w", "stone_dk", False, False, True, (0,), True, True)
            else:
                prism(rect(w, 10), 0, 8.0, mat, col=True)
                band(w, 10, 7.6, 0.4, 0.2, "stone_dk")
                window_grid(-w / 2 + 0.8, w / 2 - 0.8, 1.0, 2, 3.8, 5.0, int(w / 2.6), "round" if k % 2 == 0 else "flat",
                            1.0, 2.2, "void", "stone_dk")
                hip((0, 8.0, 0), w, 10, 2.0, "roof_red", ridge=w - 6)
        x += w
    # murals: bright painted panels on a wall
    for k in range(5):
        box((-20 + k * 4.0, 2.2, 5.1 - 6 + 0.02), (3.4, 2.6, 0.05), rng.choice(["pink", "blue", "yellow", "green", "saffron"]))
    # the horse statue
    with m().at((6, 0, 8)):
        box((0, 1.6, 0), (2.4, 3.2, 4.0), "stone_grey", col=True)
        box((0, 3.3, 0), (2.8, 0.2, 4.4), "stone_dk")
        with m().at((0, 3.4, 0)):
            box((0, 1.6, 0), (0.9, 1.0, 2.6), "black")
            for sx in (-0.3, 0.3):
                for sz in (-1.0, 1.0):
                    box((sx, 0.6, sz), (0.22, 1.2, 0.22), "black")
            tube([(0, 2.0, 1.2), (0, 2.8, 1.7)], 0.3, "black", 6)
            box((0, 2.85, 2.05), (0.35, 0.4, 0.8), "black")
            tube([(0, 1.9, -1.3), (0, 1.2, -1.8)], 0.08, "black", 4)
    for k in range(3):
        bench((-10 + k * 6, 0, 6), 0.0)


@landmark("chandni_clock_tower", "A")
def chandni_clock_tower():
    """The clock tower of the university (Rajabai, 1878, public domain): a
    tall square Gothic shaft turning octagonal, clock faces, an open lantern
    and spire, with the library wing at its foot. L1. 85 m real, 68 m here."""
    # library wing
    with m().at((-14, 0, -1)):
        gothic_block(26.0, 12.0, 2, 5.0, "blue_stone", "stone", "roof_grey", "pointed", 7, 3, 5.0, True, 3, True)
    # tower: square base, banded, then octagon
    with m().at((4, 0, 0)):
        prism(rect(8.5, 8.5), 0, 30.0, "blue_stone", col=True)
        for y in (6, 12, 18, 24, 30):
            band(8.5, 8.5, y - 0.4, 0.4, 0.2, "stone")
        for s in range(4):
            with m().at((0, 0, 0), s * math.pi / 2):
                for y in (2.0, 13.0, 19.0):
                    arch_panel(0, y, 4.25, 1.8, 4.0, "pointed", "void", "stone", 0.15)
                arch_panel(0, 0.2, 4.27, 2.6, 4.6, "pointed", "wood", "stone", 0.2, sill=False)
        for sx in (-1, 1):
            for sz in (-1, 1):
                pinnacle((sx * 4.3, 30.0, sz * 4.3), 0.45, 4.0, "stone")
        with m().at((0, 30.0, 0)):
            prism(ngon(3.9, 8), 0, 14.0, "blue_stone", col=True)
            prism(ngon(4.1, 8), 4.6, 5.0, "stone")
            for s in range(4):
                with m().at((0, 0, 0), s * math.pi / 2 + math.pi / 8):
                    pass
            for s in range(4):
                with m().at((0, 0, 0), s * math.pi / 2):
                    clock_face((0, 9.4, 3.62), 2.2)
                    arch_panel(0, 1.0, 3.62, 1.2, 3.0, "pointed", "void", "stone", 0.12)
            prism(ngon(4.2, 8), 13.6, 14.0, "stone")
            # open lantern with corner statues (invented figures)
            with m().at((0, 14.0, 0)):
                for k in range(8):
                    a = 2 * math.pi * (k + 0.5) / 8
                    cyl((3.3 * math.cos(a), 0, -3.3 * math.sin(a)), 0.3, 6.0, "blue_stone", 6)
                    pinnacle((3.9 * math.cos(a), 6.0, -3.9 * math.sin(a)), 0.25, 2.0, "stone")
                    statue((3.9 * math.cos(a), 0, -3.9 * math.sin(a)), 1.4, "stone", "stone", 0.0)
                prism(ngon(3.6, 8), 6.0, 6.6, "stone")
                spire((0, 6.6, 0), 3.4, 12.0, "roof_grey", 8, "stone")
                sphere((0, 18.8, 0), 0.3, "gilt", 6, 3)
    for x in (-22, -6, 14):
        tree((x, 0, 10), 8, 3.6, seed=x)
    railing((-28, 13), (14, 13), 0, 1.4)


@landmark("nyay_bhavan", "B")
def nyay_bhavan():
    """The high court (1878, public domain): a long Gothic block in grey
    basalt with cream banding, a tall central tower and two octagonal stair
    towers. L1."""
    with m().at((0, 0, 0)):
        gothic_block(70.0, 16.0, 4, 4.2, "blue_stone", "stone", "roof_grey", "pointed", 22, 5, 6.0, True, 5, True)
        for sx in (-1, 1):
            with m().at((sx * 14.0, 0, 8.6)):
                gothic_tower(2.4, 22.0, "blue_stone", "stone", 8, 6.0, "roof_grey", False, False, True)
        with m().at((0, 0, 3.0)):
            prism(rect(12, 12), 0, 26.0, "blue_stone", col=True)
            for y in (8.4, 16.8, 25.6):
                band(12, 12, y, 0.4, 0.2, "stone")
            with m().at((0, 0, 6.0)):
                arch_panel(0, 0.2, 0.02, 4.0, 6.0, "pointed", "wood", "stone", 0.25, sill=False)
                arch_panel(0, 9.0, 0.02, 3.0, 6.5, "pointed", "glass", "stone")
                rose_window((0, 20.5, 0.03), 2.2)
            for sx in (-1, 1):
                for sz in (-1, 1):
                    pinnacle((sx * 6.0, 26.0, sz * 6.0), 0.5, 4.0, "stone")
            gable((0, 26.0, 0), 12, 12, 7.0, "roof_grey", "blue_stone")
            statue((0, 33.0, 0), 1.6, "stone", "stone", 0.0)
    for x in range(-30, 31, 12):
        tree((x, 0, 15), 8, 3.4, seed=x)


@landmark("anda_maidan", "B")
def anda_maidan():
    """The oval maidan: a long grass oval with several cricket strips, sight
    screens, a little tiled pavilion, a railing and trees round the edge.
    The Gothic and Deco fronts on either side are the city's own blocks. L2."""
    a, b = 70.0, 26.0
    n = 48
    pts = [(a * math.cos(2 * math.pi * k / n), -b * math.sin(2 * math.pi * k / n)) for k in range(n)]
    prism(pts, -0.3, 0.06, "grass", col=False)
    for k in range(n):
        if k % 6 == 0:
            continue
        p, q = pts[k], pts[(k + 1) % n]
        railing(p, q, 0.06, 1.1, "iron_green", 2.5)
    for k in range(-3, 4):
        if k == 0:
            continue
        x = k * 18.0
        box((x, 0.07, 0), (2.6, 0.04, 18.0), "grass_dry")
        for sz in (-1, 1):
            for dx in (-0.25, 0, 0.25):
                cyl((x + dx, 0.06, sz * 9.0), 0.04, 0.75, "white", 4)
    for sx in (-1, 1):
        box((sx * 66.0, 2.0, 0), (0.3, 3.6, 8.0), "white")
    with m().at((0, 0.06, -20.0)):
        box((0, 1.6, 0), (10, 3.2, 5), "plaster_w", col=True)
        for x in (-4.5, -1.5, 1.5, 4.5):
            column((x, 0, 3.0), 0.2, 3.2, "wood", 6, False, False)
        hip((0, 3.2, 0.8), 11, 7, 2.2, "tile_red", ridge=5)
        flag((5.5, 5.0, 0), 4.0)
    for k in range(18):
        ang = 2 * math.pi * k / 18
        tree(((a + 6) * math.cos(ang), 0, -(b + 6) * math.sin(ang)), 9, 3.6, "rain", seed=k)


@landmark("pari_fountain", "C")
def pari_fountain():
    """The carved fountain at the old town square (Flora, 1864, public
    domain): stepped basins, a column of carved tiers and a standing figure
    on top (invented). L1."""
    lathe((0, 0, 0), [(6.0, 0), (6.0, 0.6), (5.6, 0.6), (5.6, 0.25), (0, 0.25)], 24, "stone_grey", smooth=False)
    cyl((0, 0.25, 0), 5.5, 0.25, "water", 24)
    m().solid((0, 0.3, 0), (11, 0.6, 11))
    lathe((0, 0.25, 0), [(2.8, 0), (2.8, 1.2), (3.4, 1.4), (3.4, 1.7), (1.6, 1.9), (1.4, 3.2), (2.2, 3.6),
                         (2.2, 3.9), (1.0, 4.1), (0.8, 5.8), (1.3, 6.2), (0, 6.3)], 16, "stone", smooth=True)
    m().solid((0, 3.2, 0), (5, 6.4, 5))
    for k in range(4):
        a = 2 * math.pi * k / 4 + math.pi / 4
        statue((3.0 * math.cos(a), 1.9, -3.0 * math.sin(a)), 1.4, "stone", "stone", -a)
        with m().at((2.9 * math.cos(a), 1.2, -2.9 * math.sin(a)), a):
            lathe((0, 0, 0), [(0.5, 0), (0.7, 0.3), (0.2, 0.5), (0, 0.5)], 8, "stone_dk")
    statue((0, 6.3, 0), 2.6, "stone", "stone", 0.0)
    for k in range(6):
        a = 2 * math.pi * k / 6
        lamp((7.6 * math.cos(a), 0, -7.6 * math.sin(a)), 4.6)


@landmark("town_hall_library", "B")
def town_hall_library():
    """Neo-classical town hall and library (1833, public domain) facing the
    round garden: a long Doric portico on a high podium with a grand flight
    of steps, the city's favourite hangout. L1."""
    W, D = 56.0, 22.0
    with m().at((0, 0, -4)):
        box((0, 1.5, 0), (W, 3.0, D), "stone", col=True)
        prism(rect(W - 2, D - 2), 3.0, 16.0, "plaster_w", col=True)
        band(W - 2, D - 2, 9.0, 0.4, 0.15, "stone")
        band(W - 2, D - 2, 15.4, 0.8, 0.25, "stone")
        facade_ring(W - 2, D - 2, 3.0, 2, 6.0, 14, 5, "flat", 1.1, 2.6, "void", "stone", (1, 2, 3))
        # portico
        with m().at((0, 3.0, D / 2 - 1.0)):
            for k in range(8):
                x = -12.25 + k * 3.5
                column((x, 0, 3.0), 0.75, 11.0, "plaster_w", 12, True, True, "stone")
            box((0, 11.6, 3.0), (29, 1.2, 6.5), "stone")
            with m().at((0, 12.2, 3.0)):
                M_ = m()
                M_.face([(-14.5, 0, 3.2), (14.5, 0, 3.2), (0, 4.0, 3.2)], "plaster_w")
                gable_x((0, 0, 0), 29, 6.5, 4.0, "stone", "plaster_w")
            window_grid(-11, 11, 1.0, 2, 5.0, 0.0, 6, "flat", 1.4, 3.0, "void", "stone")
        # grand steps down to the garden
        steps((0, 0, D / 2 + 9.0), 30, 10, 0.3, 0.9, "stone", 0.0, True)
        hip((0, 16.8, 0), W - 2, D - 2, 2.4, "roof_grey", ridge=W - D)
    for x in (-24, 24):
        lamp((x, 0, 16), 4.8)
    for x in (-27, -20, 20, 27):
        tree((x, 0, 13), 9, 3.2, seed=x)


@landmark("bazaar_exchange_tower", "C")
def bazaar_exchange_tower():
    """Exchange tower, INSPIRED by the 1970s brutalist stock-exchange tower:
    a concrete shaft with deep floor bands, a cantilevered crown and a podium.
    No bull, no logo. L2."""
    with m().at((0, 0, -2)):
        box((0, 4.0, 0), (34, 8.0, 24), "concrete", col=True)
        for x in range(-15, 16, 3):
            box((x, 4.0, 12.2), (0.5, 8.0, 0.5), "concrete_dk")
        TH = 92.0
        prism(rect(18, 18), 8.0, TH, "concrete", col=True)
        for f in range(4, int(TH / 3.2)):
            y = f * 3.2
            for s in range(4):
                with m().at((0, 0, 0), s * math.pi / 2):
                    m().face([(-8.6, y - 2.4, 9.02), (8.6, y - 2.4, 9.02), (8.6, y - 0.6, 9.02), (-8.6, y - 0.6, 9.02)], "glass")
                    box((0, y, 9.25), (18.6, 0.5, 0.5), "concrete")
        for sx in (-1, 1):
            for sz in (-1, 1):
                box((sx * 9.3, (8 + TH) / 2, sz * 9.3), (1.6, TH - 8, 1.6), "concrete_dk")
        box((0, TH + 2.0, 0), (24, 4.0, 24), "concrete", col=True)
        for x in range(-11, 12, 2):
            box((x, TH + 2.0, 12.05), (0.4, 3.6, 0.1), "concrete_dk")
        box((0, TH + 6.0, 0), (8, 4.0, 8), "concrete_dk")
        cyl((0, TH + 8.0, 0), 0.2, 8.0, "metal", 6)
        sphere((0, TH + 16.2, 0), 0.4, "glow_red", 6, 3)


@landmark("the_terminus", "A")
def the_terminus():
    """The great Gothic railway terminus (1888, UNESCO, public domain for
    the massing): a U of banded wings round a forecourt, gabled bays, corner
    turrets, the tall central dome with a figure on top. Railway crest and
    figure are invented. L1 massing, L2 details. 26/11 memorial zone."""
    plaza(70, 46, "stone_grey", 0.15)
    paving_grid(70, 46, 0.15, 3.0)
    with m().at((0, 0.15, -6)):
        # central block with the dome
        gothic_block(26.0, 18.0, 3, 5.0, "stone", "stone_red", "roof_grey", "pointed", 7, 5, 6.0, True, 2, False)
        with m().at((0, 0, 9.2)):
            for x in (-8, 0, 8):
                arch_panel(x, 0, 0.02, 4.0, 6.5, "pointed", "void", "stone_red", 0.25, sill=False)
            rose_window((0, 11.2, 0.04), 2.6)
        prism(ngon(7.0, 8), 15.0, 22.0, "stone", col=True)
        with m().at((0, 15, 0)):
            for k in range(8):
                with m().at((0, 0, 0), 2 * math.pi * k / 8 + math.pi / 8):
                    arch_panel(0, 1.0, 6.4, 1.6, 4.6, "pointed", "void", "stone_red")
        for k in range(8):
            a = 2 * math.pi * k / 8 + math.pi / 8
            pinnacle((7.2 * math.cos(a), 22.0, -7.2 * math.sin(a)), 0.4, 3.4, "stone", "gilt")
        dome((0, 22.0, 0), 6.8, 12.5, "dome_green", "round", 20, finial=None, ribs=True)
        statue((0, 34.0, 0), 4.0, "stone", "stone", 0.0)
        cyl((0.9, 37.0, 0), 0.12, 2.2, "stone", 6)
        sphere((0.9, 39.4, 0), 0.4, "glow", 6, 3)
        # side wings forward round the forecourt
        for sx in (-1, 1):
            with m().at((sx * 24.0, 0, 2.0)):
                gothic_block(22.0, 14.0, 3, 4.8, "stone", "stone_red", "roof_grey", "pointed", 6, 4, 5.5, True, 2, True)
            with m().at((sx * 30.0, 0, 16.0)):
                gothic_block(12.0, 18.0, 3, 4.8, "stone", "stone_red", "roof_grey", "pointed", 3, 5, 5.0, True, 1, False)
                with m().at((0, 0, 9.4)):
                    gothic_tower(2.6, 18.0, "stone", "stone_red", 8, 8.0, "dome_green", False, False, True)
            with m().at((sx * 13.5, 0, 9.5)):
                gothic_tower(2.8, 20.0, "stone", "stone_red", 8, 6.0, "dome_green", False, True, True)
    for x in (-30, -18, 18, 30):
        lamp((x, 0.15, 21), 5.4)
    for x in (-8, 8):
        tree((x, 0.15, 18), 8, 1.8, "palm", seed=x)


@landmark("nagar_mahal", "B")
def nagar_mahal():
    """The city corporation building (1893, public domain) facing the
    terminus: a Gothic block on the corner with a 56 m domed tower, lancet
    windows and figure pinnacles. L1."""
    with m().at((0, 0, -4)):
        gothic_block(40.0, 22.0, 3, 5.0, "stone", "blue_stone", "roof_grey", "pointed", 11, 6, 6.0, True, 3, True)
    with m().at((-10, 0, 5)):
        prism(rect(12, 12), 0, 28.0, "stone", col=True)
        for y in (5, 10, 15, 20, 27.6):
            band(12, 12, y, 0.4, 0.2, "blue_stone")
        for s in range(4):
            with m().at((0, 0, 0), s * math.pi / 2):
                arch_panel(0, 0.2, 6.02, 3.4, 5.2, "pointed", "wood", "blue_stone", 0.2, sill=False)
                arch_panel(0, 11.0, 6.02, 2.6, 7.0, "pointed", "void", "blue_stone")
                arch_panel(0, 21.0, 6.02, 2.0, 5.0, "pointed", "void", "blue_stone")
        for sx in (-1, 1):
            for sz in (-1, 1):
                with m().at((sx * 5.6, 28, sz * 5.6)):
                    cyl((0, 0, 0), 1.2, 6.0, "stone", 8)
                    dome((0, 6.0, 0), 1.3, 2.4, "dome_green", "onion", 10)
        prism(ngon(5.6, 8), 28, 34.0, "stone")
        with m().at((0, 28, 0)):
            for k in range(8):
                with m().at((0, 0, 0), 2 * math.pi * k / 8 + math.pi / 8):
                    arch_panel(0, 1.0, 5.1, 1.2, 4.0, "pointed", "void", "blue_stone")
        dome((0, 34.0, 0), 5.6, 13.0, "dome_green", "onion", 20, ribs=True)
        statue((0, 46.5, 0), 2.6, "stone", "stone", 0.0)
    for x in (4, 16):
        tree((x, 0, 12), 8, 3, seed=x)


@landmark("bada_maidan", "C")
def bada_maidan():
    """The big flat maidan by the terminus: cricket nets, a shamiana protest
    tent with a little stage, a gymkhana pavilion. Free-roam hub. L3."""
    plane_y(-60, -30, 60, 30, 0.05, "grass_dry")
    rng = random.Random(18)
    for k in range(5):
        with m().at((-40 + k * 7.0, 0.05, -18)):
            for x in (-1.6, 1.6):
                for z in (-10, 0, 10):
                    cyl((x, 0, z), 0.05, 3.2, "metal", 4)
            m().face([(-1.6, 0, 10), (-1.6, 0, -10), (-1.6, 3.2, -10), (-1.6, 3.2, 10)], "white")
            m().face([(1.6, 0, -10), (1.6, 0, 10), (1.6, 3.2, 10), (1.6, 3.2, -10)], "white")
            box((0, 0.03, 0), (2.4, 0.04, 18), "earth")
    with m().at((22, 0.05, 6)):
        for x in range(-8, 9, 4):
            for z in (-5, 5):
                cyl((x, 0, z), 0.08, 3.6, "wood", 4)
        hip((0, 3.6, 0), 17, 11, 1.6, "saffron", ridge=10)
        box((0, 0.5, -3.5), (8, 1.0, 3), "wood", col=True)
        for i in range(20):
            box((rng.uniform(-7, 7), 0.25, rng.uniform(-1, 4.5)), (0.5, 0.5, 0.5), "red" if i % 2 else "blue")
        sign_board((0, 2.4, -4.9), 7, 0.9, "white", "red", 0.0, 9, 5)
    with m().at((-20, 0.05, 20)):
        box((0, 1.6, 0), (14, 3.2, 6), "plaster_w", col=True)
        hip((0, 3.2, 0), 15, 7, 2.0, "tile_red", ridge=8)
        for x in range(-6, 7, 3):
            column((x, 0, 3.6), 0.18, 3.2, "wood", 6, False, False)
    for k in range(8):
        tree((-56 + k * 16, 0.05, 28), 8, 3.4, seed=k)


@landmark("neon_talkies", "C")
def neon_talkies():
    """Art Deco corner cinema with a tall vertical sign fin and marquee,
    INSPIRED by the 1938 Deco cinemas (name and brand invented). L2."""
    with m().at((0, 0, -5)):
        H = deco_block(26.0, 18.0, 4, 3.5, "deco_yellow", "plaster_w", True, False, True, (0, 1), True, True)
        with m().at((-8, 0, 9.4)):
            box((0, H / 2 + 3.0, 0.6), (2.0, H + 6.0, 0.8), "plaster_w")
            for k in range(9):
                box((0, H + 3.0 - k * 1.6, 1.05), (1.5, 1.1, 0.1), "glow" if k % 2 else "glow_red")
        box((2, 4.0, 10.4), (20, 0.5, 2.2), "red")
        for k in range(9):
            box((-6 + k * 2.0, 3.6, 11.5), (1.4, 0.4, 0.05), "glow_w")
        m().face([(-6, 0, 9.02), (10, 0, 9.02), (10, 3.6, 9.02), (-6, 3.6, 9.02)], "void")
        for k in range(4):
            box((-4 + k * 4.0, 2.0, 9.15), (2.2, 3.0, 0.1), ["pink", "blue", "saffron", "green"][k])


@landmark("lohar_mandai", "B")
def lohar_mandai():
    """The Norman-Gothic market hall (Crawford, 1869, public domain): a long
    gabled hall in buff stone with a clock tower over the arched entrance and
    stalls spilling out. L1."""
    with m().at((0, 0, -6)):
        for sx in (-1, 1):
            with m().at((sx * 17, 0, 0)):
                gothic_block(26.0, 24.0, 2, 4.5, "stone", "stone_red", "tile_red", "round", 7, 6, 7.0, True, 3, False)
        with m().at((0, 0, 3)):
            prism(rect(9, 9), 0, 26.0, "stone", col=False)
            m().solid((-4.0, 13, 0), (1.0, 26, 9))
            m().solid((4.0, 13, 0), (1.0, 26, 9))
            with m().at((0, 0, 4.5)):
                arch_wall(9.0, 9.0, 0.3, 4.6, 2.3, 4.0, "round", "stone", "stone_dk", col=False)
            for y in (9, 15, 21, 25.6):
                band(9, 9, y, 0.4, 0.2, "stone_red")
            for s in range(4):
                with m().at((0, 0, 0), s * math.pi / 2):
                    clock_face((0, 18.5, 4.52), 1.9)
                    arch_panel(0, 10.0, 4.52, 1.4, 3.6, "round", "void", "stone_red")
            hip((0, 26.0, 0), 9.4, 9.4, 6.0, "tile_red")
            cyl((0, 32.0, 0), 0.08, 2.5, "metal", 4)
    for k in range(8):
        stall((-24 + k * 7, 0, 10), 0.0, ["red", "green", "blue", "saffron"][k % 4], ["yellow", "red", "green"][k % 3], k)


@landmark("hawai_tower", "B")
def hawai_tower():
    """Nariman Point pair, INSPIRED by the 1970s airline tower and the
    performing-arts centre: a 23-floor slab with vertical ribs and a box sign
    (no airline name or mascot), and a low theatre with a shallow dome. L2."""
    with m().at((0, 0, -4)):
        TH = 72.0
        prism(rect(36, 15), 0, TH, "plaster_w", col=True)
        for x in [-17.5 + 1.25 * k for k in range(29)]:
            box((x, TH / 2, 7.65), (0.35, TH, 0.3), "concrete")
            box((x, TH / 2, -7.65), (0.35, TH, 0.3), "concrete")
        m().face([(-17.8, 3, 7.51), (17.8, 3, 7.51), (17.8, TH - 2, 7.51), (-17.8, TH - 2, 7.51)], "glass")
        m().face([(17.8, 3, -7.51), (-17.8, 3, -7.51), (-17.8, TH - 2, -7.51), (17.8, TH - 2, -7.51)], "glass")
        box((0, TH + 3.0, 0), (14, 6.0, 4), "red")
        for k in range(5):
            box((-5 + k * 2.5, TH + 3.0, 2.05), (1.6, 3.4, 0.1), "glow_w")
        box((0, 2.0, 9.5), (20, 0.5, 4), "concrete_dk")
    # theatre beside it, toward +x
    with m().at((34, 0, 4)):
        cyl((0, 0, 0), 11.0, 8.0, "stone", 20)
        m().solid((0, 4, 0), (20, 8, 20))
        dome((0, 8.0, 0), 11.0, 4.0, "concrete", "flat", 24, finial=None)
        for k in range(16):
            a = 2 * math.pi * k / 16
            cyl((11.8 * math.cos(a), 0, -11.8 * math.sin(a)), 0.3, 8.0, "plaster_w", 6)
        m().face([(-4, 0, 11.03), (4, 0, 11.03), (4, 4, 11.03), (-4, 4, 11.03)], "glass")
    for x in (-14, 14, 46):
        tree((x, 0, 14), 9, 1.8, "palm", seed=x)


def stadium_gate(a, b, n, k, wide=5.0, high=3.6):
    """One piece of the stadium's ring with a tunnel to the field through it."""
    t0, t1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
    c0, c1 = (math.cos(t0), -math.sin(t0)), (math.cos(t1), -math.sin(t1))
    mouth = 0.78 + 0.22 * (high - 1.0) / 15.0        # where the seats are as high as the tunnel

    def p(u, s, y):
        x0, z0, x1, z1 = a * s * c0[0], b * s * c0[1], a * s * c1[0], b * s * c1[1]
        return (x0 + (x1 - x0) * u, y, z0 + (z1 - z0) * u)
    chord = math.dist(p(0, 1.0, 0), p(1, 1.0, 0))
    g0, g1 = 0.5 - wide / chord * 0.5, 0.5 + wide / chord * 0.5
    seat = ["blue", "white", "yellow"][k % 3] if k % 5 else "concrete"
    for u0, u1 in ((0, g0), (g1, 1)):
        m().face([p(u0, 0.78, 1), p(u1, 0.78, 1), p(u1, 1, 16), p(u0, 1, 16)][::-1], seat)
        m().face([p(u0, 1, 0), p(u1, 1, 0), p(u1, 1, 22), p(u0, 1, 22)], "concrete")
        m().face([p(u0, 0.78, 0), p(u0, 0.78, 1), p(u1, 0.78, 1), p(u1, 0.78, 0)], "white")
    m().face([p(g0, mouth, high), p(g1, mouth, high), p(g1, 1, 16), p(g0, 1, 16)][::-1], seat)
    m().face([p(g0, 1, high), p(g1, 1, high), p(g1, 1, high + 2.6), p(g0, 1, high + 2.6)], "blue")
    m().face([p(g0, 1, high + 2.6), p(g1, 1, high + 2.6), p(g1, 1, 22), p(g0, 1, 22)], "concrete")
    side = lambda u: [p(u, 1, 0), p(u, 1, high), p(u, mouth, high), p(u, 0.78, 1), p(u, 0.78, 0)]
    m().face(side(g0), "white")
    m().face(side(g1)[::-1], "white")
    m().face([p(g0, 1, high), p(g1, 1, high), p(g1, mouth, high), p(g0, mouth, high)], "concrete")
    r0, r1 = p(0, 0.82, 25), p(1, 0.82, 25)
    o0, o1 = p(0, 1, 22), p(1, 1, 22)
    m().face([o0, o1, r1, r0], "white")
    m().face([r0, r1, o1, o0], "white")
    ax, az = p(1, 0.89, 0)[0] - p(0, 0.89, 0)[0], p(1, 0.89, 0)[2] - p(0, 0.89, 0)[2]
    yaw = math.atan2(-az, ax)
    deep = math.dist(p(0.5, 0.78, 0), p(0.5, 1, 0))
    for u0, u1 in ((-0.03, g0), (g1, 1.03)):
        m().solid(p((u0 + u1) / 2, 0.89, 11), (math.hypot(ax, az) * (u1 - u0), 22, deep), yaw)
    m().solid(p(0.5, 0.93, (22 + high) / 2), (wide + 1.0, 22 - high, deep * 0.6), yaw)


@landmark("sagar_stadium", "B")
def sagar_stadium():
    """The cricket stadium, INSPIRED by the seafront Test ground: an oval bowl
    of stands with a sweeping cantilever roof and six floodlight towers. Two
    gates you can walk through: 31 to the sea road, 19 to the ground behind.
    No league or team branding. L2."""
    a, b = 68.0, 56.0
    n = 40
    for k in range(n):
        if k in (19, 31):
            stadium_gate(a, b, n, k)
            continue
        t0, t1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        p = lambda t, s: (a * s * math.cos(t), -b * s * math.sin(t))
        i0, i1, o0, o1 = p(t0, 0.78), p(t1, 0.78), p(t0, 1.0), p(t1, 1.0)
        # raked seating: a sloped face from inner low to outer high
        m().face([(i0[0], 1.0, i0[1]), (i1[0], 1.0, i1[1]), (o1[0], 16.0, o1[1]), (o0[0], 16.0, o0[1])][::-1],
                 ["blue", "white", "yellow"][k % 3] if k % 5 else "concrete")
        m().face([(o0[0], 0, o0[1]), (o1[0], 0, o1[1]), (o1[0], 22.0, o1[1]), (o0[0], 22.0, o0[1])], "concrete")
        m().face([(i0[0], 0, i0[1]), (i0[0], 1.0, i0[1]), (i1[0], 1.0, i1[1]), (i1[0], 0, i1[1])], "white")
        # roof
        if k % 10 not in (4, 5):
            r0, r1 = p(t0, 0.82), p(t1, 0.82)
            m().face([(o0[0], 22.0, o0[1]), (o1[0], 22.0, o1[1]), (r1[0], 25.0, r1[1]), (r0[0], 25.0, r0[1])], "white")
            m().face([(r0[0], 25.0, r0[1]), (r1[0], 25.0, r1[1]), (o1[0], 22.0, o1[1]), (o0[0], 22.0, o0[1])], "white")
        mid = p((t0 + t1) / 2, 0.92)
        m().solid((mid[0], 11, mid[1]), (2 * math.pi * a / n * 1.05, 22, b * 0.24), -(t0 + t1) / 2 + math.pi / 2)
    pts = [(a * 0.79 * math.cos(2 * math.pi * k / n), -b * 0.79 * math.sin(2 * math.pi * k / n)) for k in range(n)]
    prism(pts, -0.2, 0.05, "turf")
    box((0, 0.07, 0), (3.0, 0.04, 20), "grass_dry")
    for k in range(6):
        t = 2 * math.pi * (k + 0.5) / 6
        x, z = a * 1.05 * math.cos(t), -b * 1.05 * math.sin(t)
        lathe((x, 0, z), [(1.0, 0), (0.6, 44)], 6, "concrete", smooth=False)
        with m().at((x, 44, z), math.atan2(x, z) + math.pi):
            box((0, 2.0, 0), (6.0, 4.0, 0.8), "metal")
            for i in range(3):
                for j in range(5):
                    box((-2.4 + j * 1.2, 0.8 + i * 1.2, -0.45), (0.9, 0.9, 0.1), "glow_w")
        m().solid((x, 22, z), (2, 44, 2))


# ================================================== Girgaon / Marine Drive

@landmark("sea_curve", "A")
def sea_curve():
    """One module of the Queen's-Necklace sea front, repeated every 24 m
    along the promenade by LandmarkLayer: a tall curved street lamp (the
    'necklace' at night), a bench, and tetrapods piled at the sea wall
    (+Z is the sea). L1 for the curve itself, which is the real coast."""
    lamp((0, 0, 1.0), 8.5, "modern", "glow_w")
    bench((7, 0, 0.6), math.pi)
    bench((-7, 0, 0.6), math.pi)
    for i in range(9):
        x = -12 + i * 3.0
        tetrapod((x, -1.4 + (i % 2) * 0.5, 4.0 + (i % 3) * 1.0), 1.4, seed=i)
    box((0, -0.2, 2.6), (24.0, 0.9, 0.5), "stone_grey", col=True)


@landmark("sea_curve_beach", "A")
def sea_curve_beach():
    """The city beach at the end of the sea front (Girgaum Chowpatty): a row
    of bhel and kulfi stalls with bright awnings, benches, a painted beach
    gate, a lifeguard tower and a jetty ramp for the festival immersions. L2."""
    for k in range(10):
        x = -27 + k * 6.0
        stall((x, 0, -4), 0.0, ["red", "blue", "saffron", "green", "pink"][k % 5], ["yellow", "white", "red"][k % 3], k)
        sign_board((x, 3.0, -4.9), 2.4, 0.6, ["yellow", "white", "red"][k % 3], "black", 0.0, 4, k)
    for k in range(6):
        bench((-25 + k * 10, 0, 2.5), 0.0)
    with m().at((0, 0, -9)):
        for sx in (-1, 1):
            box((sx * 5.0, 3.0, 0), (1.2, 6.0, 1.2), "deco_pink", col=True)
            dome((sx * 5.0, 6.0, 0), 0.8, 1.2, "white", "onion", 8)
        box((0, 5.4, 0), (11.2, 1.2, 0.6), "deco_pink")
        sign_board((0, 5.4, 0.4), 8.0, 1.0, "blue", "yellow", 0.0, 10, 99)
    with m().at((24, 0, 10)):
        for sx in (-1, 1):
            for sz in (-1, 1):
                cyl((sx * 1.0, 0, sz * 1.0), 0.08, 4.0, "wood", 4)
        box((0, 4.0, 0), (2.8, 0.2, 2.8), "wood", col=True)
        box((0, 5.2, 0), (2.4, 2.2, 2.4), "red")
        hip((0, 6.3, 0), 3.2, 3.2, 1.0, "white")
    with m().at((-10, 0, 14)):
        for i in range(10):
            box((0, -0.15 - i * 0.12, i * 1.2), (5.0, 0.3, 1.25), "concrete")
    for k in range(5):
        cart((-20 + k * 10, 0, 7), 0.3 * (k - 2), ["saffron", "white", "red", "blue", "pink"][k], k)
    for x in (-32, 32):
        tree((x, 0, -8), 10, 2.0, "palm", seed=x)


@landmark("pahadi_mandir", "C")
def pahadi_mandir():
    """Hill temple, generic and respectful (stands for the hill shrine on the
    ridge): a white curved shikhara spire with a saffron flag on a stepped
    plinth, a pillared hall and a long flight of steps. L3. Sacred zone."""
    box((0, 1.5, -4), (22, 3.0, 20), "stone_grey", col=True)
    steps((0, 0, 14.0), 6.0, 10, 0.3, 0.8, "stone_grey", 0.0, True)
    with m().at((0, 3.0, -6)):
        box((0, 2.0, 0), (10, 4.0, 10), "marble", col=True)
        prof = [(5.0, 0), (4.6, 4), (4.0, 8), (3.0, 11.5), (1.8, 13.5), (0.8, 14.6), (0, 15)]
        with m().at((0, 4.0, 0)):
            lathe((0, 0, 0), prof, 16, "marble", smooth=True)
            for k in range(8):
                a = 2 * math.pi * k / 8
                for r, h in prof[1:-2]:
                    pass
            lathe((0, 15.0, 0), [(0.9, 0), (1.0, 0.4), (0.3, 0.8), (0.5, 1.2), (0, 2.0)], 8, "gilt")
            cyl((0, 15.0, -0.6), 0.04, 5.0, "wood", 4)
            m().face([(0, 19.8, -0.6), (0, 18.8, -0.6), (1.8, 19.3, -0.6)], "saffron")
            m().face([(0, 18.8, -0.6), (0, 19.8, -0.6), (1.8, 19.3, -0.6)], "saffron")
        with m().at((0, 0, 8)):
            for x in (-3, -1, 1, 3):
                for z in (-2.5, 2.5):
                    column((x, 0, z), 0.25, 3.6, "marble", 8)
            box((0, 3.8, 0), (8, 0.4, 6.4), "marble")
            dome((0, 4.0, 0), 2.4, 2.4, "marble", "round", 12)
            for k in range(4):
                lamp((-6 + k * 4, 0, 4), 3.0)


@landmark("joota_bagh", "B")
def joota_bagh():
    """Hilltop garden with topiary animals and the giant shoe house the
    children climb (INSPIRED by the old-woman's-shoe play house on the hill). L2."""
    plane_y(-36, -26, 36, 26, 0.04, "grass")
    rng = random.Random(26)
    # the shoe: a big boot shape built from a lathed toe and a cylinder leg
    with m().at((-8, 0, 0)):
        prism([(-3.5, 4), (6.5, 4), (9.0, 2.5), (9.5, 0), (8.0, -3), (-3.5, -3.5)], 0, 4.0, "red", col=True)
        cyl((-1.0, 0, 0.2), 3.8, 11.0, "red", 16)
        m().solid((-1.0, 5.5, 0.2), (7.2, 11, 7.2))
        lathe((-1.0, 11.0, 0.2), [(4.0, 0), (4.0, 0.6), (3.2, 0.8), (0, 0.8)], 16, "yellow")
        for y in (3.0, 6.0, 9.0):
            with m().at((-1.0, 0, 0.2)):
                arch_panel(0, y, 3.82, 1.0, 1.5, "round", "void", "white")
        for k in range(6):
            box((2 + k * 1.1, 4.1, 0.25), (0.12, 0.12, 6.0), "white")
        steps((3, 0, 7.0), 3.0, 8, 0.4, 0.6, "yellow", 0.0, True)
    for k in range(10):
        x, z = rng.uniform(4, 32), rng.uniform(-22, 22)
        kind = k % 3
        with m().at((x, 0.04, z), rng.uniform(0, 3)):
            if kind == 0:
                box((0, 1.2, 0), (3.0, 1.6, 1.2), "leaf")
                box((1.6, 2.4, 0), (1.0, 1.4, 0.9), "leaf")
                for sx in (-1.0, 1.0):
                    box((sx, 0.3, 0), (0.4, 0.6, 0.8), "leaf_dk")
            elif kind == 1:
                sphere((0, 1.2, 0), 1.2, "leaf", 8, 4)
                sphere((0, 2.9, 0), 0.8, "leaf", 8, 4)
            else:
                box((0, 1.0, 0), (1.6, 2.0, 1.6), "leaf_dk")
                cone((0, 2.0, 0), 1.0, 2.4, "leaf", 8)
    for k in range(10):
        bench((-30 + k * 6.5, 0.04, 22), 0.0)
    for k in range(14):
        tree((rng.uniform(-34, 34), 0.04, rng.uniform(-24, -14)), 8, 3.2, seed=k)
    railing((-36, 26), (36, 26), 0.04, 1.2)


@landmark("baan_talao", "B")
def baan_talao():
    """The ancient stone tank on the hill's western tip (Banganga): a deep
    rectangular tank ringed with stepped ghats, a pole in the middle, little
    temple spires and lamp posts round it. L2. Sacred zone."""
    W, D = 44.0, 30.0
    # raised tank: an outer rim wall, then ghats stepping down inside to the water
    prism(rect(W + 2, D + 2), 0, 3.2, "stone_grey", top=False)
    for sx, sz, w, d in ((0, 1, W + 2, 1.0), (0, -1, W + 2, 1.0), (1, 0, 1.0, D + 2), (-1, 0, 1.0, D + 2)):
        m().solid((sx * (W / 2 + 0.5), 1.6, sz * (D / 2 + 0.5)), (w, 3.2, d))
    for i in range(8):
        w0, d0 = W + 2 - i * 2.4, D + 2 - i * 2.4
        w1, d1 = w0 - 2.4, d0 - 2.4
        h0, h1 = 3.2 - i * 0.36, 3.2 - (i + 1) * 0.36
        mat = "stone_dk" if i % 2 else "stone_grey"
        o, n = rect(w0, d0), rect(w1, d1)
        for k in range(4):
            a, b = o[k], o[(k + 1) % 4]
            c, e = n[(k + 1) % 4], n[k]
            m().face([(a[0], h0, a[1]), (b[0], h0, b[1]), (c[0], h0, c[1]), (e[0], h0, e[1])], mat)
            m().face([(e[0], h1, e[1]), (c[0], h1, c[1]), (c[0], h0, c[1]), (e[0], h0, e[1])], mat)
    m().face([(-12, 0.45, 9), (12, 0.45, 9), (12, 0.45, -9), (-12, 0.45, -9)], "water")
    cyl((0, 0.4, 0), 0.25, 9.0, "wood", 6)
    for sx in (-1, 1):
        for sz in (-1, 1):
            with m().at((sx * (W / 2 + 4), 0, sz * (D / 2 + 3))):
                box((0, 1.0, 0), (4, 2.0, 4), "plaster_w", col=True)
                lathe((0, 2.0, 0), [(2.0, 0), (1.7, 2.5), (0.9, 4.2), (0, 5.0)], 8, "plaster_w", smooth=False)
                cyl((0, 7.0, 0), 0.03, 2.0, "wood", 4)
                m().face([(0, 8.9, 0), (0, 8.2, 0), (1.0, 8.5, 0)], "saffron")
    for k in range(10):
        x = -W / 2 + k * W / 9
        lamp((x, 0, D / 2 + 2.6), 3.8)
        lamp((x, 0, -D / 2 - 2.6), 3.8)


@landmark("shanti_ghar", "C")
def shanti_ghar():
    """Quiet museum house of the freedom movement (stands for the old
    two-storey house on the lane): wooden balconies, a tiled roof, a garden
    gate. L3."""
    with m().at((0, 0, -2)):
        box((0, 3.6, 0), (14, 7.2, 10), "plaster_c", col=True)
        for f in (0, 1):
            window_grid(-6, 6, 0.8 + f * 3.6, 1, 3.6, 5.0, 4, "flat", 1.0, 2.0, "wood", "wood")
        box((0, 3.8, 5.6), (14.4, 0.25, 1.4), "wood")
        balustrade((-7, 6.2), (7, 6.2), 3.9, 0.9, "wood", 0.25)
        for x in range(-6, 7, 3):
            cyl((x, 3.9, 6.2), 0.08, 3.2, "wood", 6)
        hip((0, 7.2, 0), 15.6, 12.0, 2.6, "tile_red", ridge=6)
    railing((-9, 7), (-2, 7), 0, 1.4, "black")
    railing((2, 7), (9, 7), 0, 1.4, "black")
    for x in (-7, 7):
        tree((x, 0, 6), 6, 2.4, seed=x)
    flag((0, 7.2, -2), 4.0)


@landmark("khau_galli", "B")
def khau_galli():
    """Night food street under the old minarets (Mohammed Ali Road's
    mosque and stalls): a mosque front with two slender minarets and a
    green dome, and a lamp-lit row of food stalls with hanging bulbs. L2.
    The mosque is a sacred zone."""
    with m().at((0, 0, -10)):
        H = saracenic_block(20.0, 14.0, 2, 4.4, "plaster_w", "green", "cusped", True, True, (0, 1, 3))
        for sx in (-1, 1):
            minaret((sx * 8.4, 0, 7.4), 1.1, 22.0, "plaster_w", 3, "green")
        dome((0, H, 0), 4.6, 5.5, "green", "onion", 18, drum=1.4)
    for k in range(10):
        x = -27 + k * 6.0
        stall((x, 0, 4), math.pi, ["green", "red", "saffron", "white"][k % 4], ["saffron", "red", "yellow"][k % 3], k)
        for j in range(4):
            sphere((x - 0.9 + j * 0.6, 2.6, 4.3), 0.09, "glow", 5, 3)
    tube([(-30, 4.5, 6.0), (30, 4.5, 6.0)], 0.02, "black", 3)
    for k in range(30):
        sphere((-29 + k * 2.0, 4.3, 6.0), 0.1, "glow" if k % 3 else "glow_red", 5, 3)
    for k in range(4):
        box((-24 + k * 16, 1.2, 8), (1.0, 2.4, 1.0), "metal")
        cyl((-24 + k * 16, 2.4, 8), 0.5, 0.2, "metal", 8)


@landmark("chor_gully", "C")
def chor_gully():
    """Antique-and-junk lane: three narrow old shop houses with balconies,
    their wares spilling on to the pavement: cupboards, gramophones, lamps,
    clocks, bicycle wheels. L3."""
    rng = random.Random(30)
    x = -15
    for k, w in enumerate((9, 11, 10)):
        mat = ["plaster_c", "deco_blue", "plaster_w"][k]
        with m().at((x + w / 2, 0, -4)):
            box((0, 6.5, 0), (w, 13.0, 8), mat, col=True)
            window_grid(-w / 2 + 0.6, w / 2 - 0.6, 4.4, 3, 3.0, 4.0, int(w / 2.4), "flat", 1.0, 1.8, "void", "wood")
            for f in range(3):
                box((0, 4.0 + f * 3.0, 4.6), (w, 0.15, 1.2), "wood")
                balustrade((-w / 2, 5.1), (w / 2, 5.1), 4.1 + f * 3.0, 0.8, "black", 0.25)
            m().face([(-w / 2 + 0.4, 0, 4.02), (w / 2 - 0.4, 0, 4.02), (w / 2 - 0.4, 3.4, 4.02), (-w / 2 + 0.4, 3.4, 4.02)], "void")
            sign_board((0, 3.7, 4.2), w * 0.8, 0.6, rng.choice(["yellow", "red", "white"]), "black", 0.0, 6, k)
        x += w
    for i in range(26):
        px, pz = rng.uniform(-14, 14), rng.uniform(1, 5)
        kind = i % 5
        if kind == 0:
            box((px, 1.0, pz), (1.0, 2.0, 0.6), "wood")
        elif kind == 1:
            box((px, 0.4, pz), (0.5, 0.4, 0.5), "wood_lt")
            lathe((px, 0.8, pz), [(0.05, 0), (0.4, 0.5), (0.0, 0.5)], 8, "gilt")
        elif kind == 2:
            lathe((px, 0, pz), [(0.3, 0), (0.08, 0.2), (0.06, 1.2), (0.4, 1.3), (0, 1.7)], 8, "gilt")
        elif kind == 3:
            box((px, 0.8, pz), (0.6, 1.6, 0.3), "wood")
            clock_face((px, 1.2, pz + 0.15), 0.22)
        else:
            with m().at((px, 0.35, pz), rng.uniform(0, 3)):
                tube([(0.35 * math.cos(a), 0.35 * math.sin(a), 0) for a in [k * 0.6 for k in range(12)]], 0.03, "metal", 4)


# ================================================== Mills / Mahalaxmi / Worli

@landmark("dariya_peer_dargah", "A")
def dariya_peer_dargah():
    """The shrine on the islet (INSPIRED by the sea shrine reached by a
    causeway that floods at high tide): white walls, a central white dome,
    a slender minaret, and the long causeway with its low parapet towards
    the shore (+Z). L2. Sacred zone."""
    prism(ngon(26, 14), -2.6, 0.2, "stone_grey", col=True)
    with m().at((0, 0.2, -2)):
        H = saracenic_block(26.0, 18.0, 2, 4.2, "marble", "stone_grey", "cusped", True, True)
        dome((0, H, 0), 5.0, 7.0, "dome_white", "bulb", 20, drum=2.0)
        for sx in (-1, 1):
            for sz in (-1, 1):
                chhatri((sx * 11.0, H + 0.7, sz * 7.0), 1.2, 4.0, "marble", "dome_white", 6, "onion")
        minaret((-14.0, 0, 9.0), 1.2, 26.0, "marble", 3, "dome_white")
        flag((10, H, -6), 4.0, ("green", "green", "white"))
    # causeway to the shore
    L = 230.0
    with m().at((0, 0, 24)):
        box((0, -1.6, L / 2), (5.0, 3.6, L), "concrete", col=True)
        box((0, 0.21, L / 2), (4.2, 0.02, L), "stone_grey")
        for sx in (-1, 1):
            box((sx * 2.4, 0.6, L / 2), (0.25, 0.8, L), "plaster_w", col=True)
        for k in range(12):
            lamp((2.2 if k % 2 else -2.2, 0.2, k * 19.0 + 8), 4.2)
        for k in range(8):
            stall((-1.0 if k % 2 else 1.0, 0.2, 30 + k * 22), math.pi / 2 if k % 2 else -math.pi / 2,
                  ["green", "red", "saffron"][k % 3], "white", k)


@landmark("kapda_ghat", "B")
def kapda_ghat():
    """The open-air laundry (Mahalaxmi's dhobi ghat): rows of concrete wash
    pens with flogging stones, laundry lines strung everywhere, tin sheds,
    seen best from the bridge. L2."""
    rng = random.Random(32)
    plane_y(-40, -30, 40, 30, 0.04, "concrete_dk")
    for r in range(6):
        for c in range(10):
            x = -36 + c * 7.6
            z = -26 + r * 9.0
            with m().at((x, 0.04, z)):
                for (a, b2, cx, cz) in ((3.0, 0.3, 0, -1.5), (3.0, 0.3, 0, 1.5), (0.3, 3.0, -1.5, 0), (0.3, 3.0, 1.5, 0)):
                    box((cx, 0.45, cz), (a, 0.9, b2), "concrete")
                m().face([(-1.35, 0.6, 1.35), (1.35, 0.6, 1.35), (1.35, 0.6, -1.35), (-1.35, 0.6, -1.35)], "water")
                box((0, 0.9, -1.2), (1.2, 0.2, 0.6), "stone_grey")
            if c % 3 == 0:
                laundry_line((x - 3.5, z + 3.6), (x + 12.0, z + 3.6), 3.2, 4, seed=r * 10 + c)
                cyl((x - 3.5, 0.04, z + 3.6), 0.05, 3.3, "wood", 4)
                cyl((x + 12.0, 0.04, z + 3.6), 0.05, 3.3, "wood", 4)
    for k in range(5):
        with m().at((-36 + k * 18, 0.04, 30)):
            box((0, 2.0, 0), (8, 4.0, 5), "rust", col=True)
            hip((0, 4.0, 0), 8.6, 5.6, 0.8, "roof_grey", ridge=4)
            laundry_line((-4, 3.0), (4, 3.0), 5.4, 3, seed=k + 70)
    m().solid((0, 0.5, -30), (80, 1.0, 0.5))


@landmark("turf_ground", "B")
def turf_ground():
    """The racecourse grandstand (colonial members' stand on the oval):
    tiered seating under a long pitched roof on iron columns, a clock
    gable and the white running rail. Betting is parody only. L2."""
    with m().at((0, 0, -6)):
        for i in range(8):
            box((0, 0.6 + i * 0.6, -i * 1.0), (60, 0.6, 1.0), "plaster_w" if i % 2 else "concrete", col=(i % 2 == 0))
        box((0, 4.0, -9.5), (60, 8.0, 3.0), "plaster_c", col=True)
        window_grid(-28, 28, 0.8, 1, 3.0, -8.0, 14, "round", 1.4, 2.4, "void", "plaster_w")
        for x in range(-28, 29, 7):
            cyl((x, 0, 2.0), 0.22, 9.0, "iron_green", 6)
        m().face([(-31, 9.0, 3.0), (31, 9.0, 3.0), (31, 11.0, -11), (-31, 11.0, -11)][::-1], "roof_red")
        m().face([(-31, 9.0, 3.0), (31, 9.0, 3.0), (31, 11.0, -11), (-31, 11.0, -11)], "roof_red")
        with m().at((0, 11.0, -4)):
            gable((0, 0, 0), 10, 6, 4.0, "roof_red", "plaster_c")
            clock_face((0, 2.0, 3.05), 1.0)
        for x in (-30, 30):
            flag((x, 11.0, -10), 5.0, ("red", "yellow", "red"))
    for k in range(-11, 12):
        x = k * 4.0
        cyl((x, 0, 12), 0.06, 1.1, "white", 4)
    tube([(-46, 1.1, 12), (46, 1.1, 12)], 0.07, "white", 6)
    plane_y(-46, 13, 46, 30, 0.04, "turf")


@landmark("sky_mansion", "C")
def sky_mansion():
    """A private sky mansion of stacked, cantilevered slabs with hanging
    gardens (stands for the billionaire's tower; never named, no owner).
    L2/L3. Private zone: never a mission target."""
    rng = random.Random(34)
    y = 0.0
    for k in range(14):
        h = rng.choice([4.0, 6.0, 8.0, 10.0])
        w = rng.uniform(18, 26)
        d = rng.uniform(16, 22)
        ox = rng.uniform(-3, 3)
        oz = rng.uniform(-3, 3)
        with m().at((ox, y, oz)):
            box((0, 0.6, 0), (w, 1.2, d), "concrete", col=True)
            m().face([(-w / 2 + 0.5, 1.2, d / 2 - 0.5), (w / 2 - 0.5, 1.2, d / 2 - 0.5), (w / 2 - 0.5, h, d / 2 - 0.5), (-w / 2 + 0.5, h, d / 2 - 0.5)], "glass")
            m().face([(w / 2 - 0.5, 1.2, -d / 2 + 0.5), (-w / 2 + 0.5, 1.2, -d / 2 + 0.5), (-w / 2 + 0.5, h, -d / 2 + 0.5), (w / 2 - 0.5, h, -d / 2 + 0.5)], "glass")
            box((0, h / 2, 0), (w * 0.6, h, d * 0.6), "stone_dk", col=True)
            if k % 3 == 1:
                for i in range(6):
                    sphere((rng.uniform(-w / 2, w / 2), 1.8, d / 2 - 1.0), 1.0, "leaf", 6, 3)
        y += h
    box((0, y + 0.6, 0), (20, 1.2, 18), "concrete")
    cyl((4, y + 1.2, 0), 4.0, 0.1, "white", 12)


@landmark("tara_ghar", "C")
def tara_ghar():
    """The planetarium on the sea face (INSPIRED by the 1977 planetarium): a
    white dome on a drum over a low entrance block, with a garden of
    constellation lamps. L2."""
    with m().at((0, 0, -4)):
        cyl((0, 0, 0), 12.0, 7.0, "plaster_w", 24)
        m().solid((0, 3.5, 0), (22, 7, 22))
        for k in range(24):
            a = 2 * math.pi * k / 24
            box((12.1 * math.cos(a), 3.5, -12.1 * math.sin(a)), (0.4, 7.0, 0.4), "concrete")
        dome((0, 7.0, 0), 12.4, 11.0, "dome_white", "round", 28, finial=None)
        with m().at((0, 0, 12.0)):
            box((0, 2.2, 0), (16, 4.4, 6), "concrete", col=True)
            m().face([(-6, 0.2, 3.02), (6, 0.2, 3.02), (6, 3.8, 3.02), (-6, 3.8, 3.02)], "glass")
            box((0, 4.7, 0.8), (18, 0.4, 8), "plaster_w")
    for k in range(7):
        lamp((-15 + k * 5, 0, 16), 3.6, "classic", "glow_w")


# =================================================== later districts

@landmark("sagar_setu", "A")
def sagar_setu():
    """The cable-stayed sea bridge, INSPIRED by the 2009 sea link: a long
    deck on piers with two tall pylons whose shape we changed (a twin-legged
    'tuning fork' instead of the real inverted Y) and fanned cables. Teaser
    on the northern skyline until the Bandra districts open. L2. +Z = north."""
    L = 700.0
    box((0, 22.0, 0), (24.0, 2.4, L), "concrete", col=True)
    for sx in (-1, 1):
        box((sx * 11.8, 23.8, 0), (0.4, 1.2, L), "plaster_w")
    for k in range(-14, 15):
        z = k * 24.0
        if abs(k) in (0, 1):
            continue
        box((0, 10.0, z), (6.0, 20.0, 4.0), "concrete_dk")
    for zc in (-110.0, 110.0):
        with m().at((0, 0, zc)):
            for sx in (-1, 1):
                prism([(sx * 4.0 - 2.2, -2.0), (sx * 4.0 + 2.2, -2.0), (sx * 4.0 + 1.5, 2.0), (sx * 4.0 - 1.5, 2.0)], 0, 100.0, "concrete", col=False)
            box((0, 60.0, 0), (12.0, 3.0, 3.0), "concrete")
            box((0, 98.0, 0), (12.0, 4.0, 3.0), "concrete")
            m().solid((0, 50, 0), (12, 100, 4))
            for sx in (-1, 1):
                for k in range(1, 11):
                    for dz in (-1, 1):
                        top = (sx * 4.0, 96.0 - k * 2.6, 0)
                        deck = (sx * 10.5, 24.0, dz * (14.0 + k * 9.0))
                        tube([top, deck], 0.18, "white", 4)
            sphere((0, 101, 0), 0.7, "glow_red", 6, 3)
    for k in range(0, 30, 2):
        box((-6.0 if k % 4 else 6.0, 24.4, -L / 2 + 10 + k * 23), (0.15, 0.15, 0.15), "glow_w")


@landmark("vighnaharta_mandir", "C")
def vighnaharta_mandir():
    """Ganesh temple in the Dadar district (generic and respectful, no copy
    of the famous shrine): a marble hall with a gilded dome and a crown of
    small domes, a flower-stall lane in front. L3. Sacred zone. Waits for
    the Dadar district."""
    box((0, 0.6, -4), (24, 1.2, 20), "marble", col=True)
    with m().at((0, 1.2, -6)):
        box((0, 4.0, 0), (16, 8.0, 14), "marble", col=True)
        window_grid(-7, 7, 1.0, 2, 3.6, 7.0, 4, "cusped", 1.2, 2.4, "void", "gilt")
        dome((0, 8.0, 0), 6.0, 7.0, "gilt", "bulb", 20, drum=1.2)
        for sx in (-1, 1):
            for sz in (-1, 1):
                dome((sx * 6.0, 8.0, sz * 5.0), 1.4, 2.4, "gilt", "onion", 10)
        flag((0, 16.5, 0), 3.0, ("saffron", "saffron", "saffron"))
    for k in range(7):
        stall((-18 + k * 6, 0, 12), 0.0, ["saffron", "yellow", "pink", "red"][k % 4], ["saffron", "yellow", "white"][k % 3], k)


@landmark("pathar_dweep", "B")
def pathar_dweep():
    """The cave island across the harbour (INSPIRED by the island of
    rock-cut caves): a forested rocky hill, a landing jetty and the carved
    cave front with pillars and invented carvings. L2. On the eastern
    skyline; the boat trip from the Sea Gate goes here. +Z faces the city."""
    prof = [(160, -3.0), (150, 2.0), (120, 14.0), (85, 30.0), (50, 42.0), (20, 48.0), (0, 50.0)]
    lathe((0, 0, 0), prof, 20, "earth", smooth=True)
    rng = random.Random(38)
    for k in range(90):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(15, 140)
        h = 50.0 - r * 0.33
        tree((r * math.cos(a), max(1.0, h - 3.0), -r * math.sin(a)), rng.uniform(8, 14), rng.uniform(4, 7), seed=k)
    with m().at((0, 14.0, 118)):
        box((0, 4.0, -4.0), (30, 10.0, 8), "stone_dk", col=True)
        for x in range(-12, 13, 4):
            column((x, 0, 0.5), 0.8, 7.0, "stone", 8)
        m().face([(-13, 0, -0.02), (13, 0, -0.02), (13, 7, -0.02), (-13, 7, -0.02)], "void")
        for x in (-8, 0, 8):
            statue((x, 0, -1.0), 3.0, "stone", "stone_dk", 0.0)
    with m().at((0, 0, 160)):
        box((0, 0.3, 20), (6, 1.0, 40), "concrete", col=True)
        steps((0, 0, 0), 8, 14, 1.0, 1.6, "stone_grey", 0.0, False)
