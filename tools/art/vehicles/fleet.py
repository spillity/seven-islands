"""The rest of the 50-vehicle fleet (data/vehicles/roster.json), built from a
few parametric hulls so each archetype keeps its own proportions, face and
kit without a hand-written function per vehicle:

    car()        hatch, tall-boy, sedan, MPV, SUV, boxy SUV, off-roader, van,
                 old sedan, luxury sedan and SUV, taxis and app cabs
    truck()      pickup, light truck, water tanker, painted truck, garbage
                 compactor, prime mover with a container
    bus_single() single-decker and the AC electric single-decker
    scooter_v(), bike_v(), moped(), cycle(), cargo_trike(), handcart(),
    thela(), goods3w()

Sizes (length, width, height, wheelbase, half-track, wheel radius) come from
the roster so the drivable profiles and the models agree; the looks live in
STYLE below. All names, badges and liveries are invented (rename list):
the roster's "ref" column is only the size class a modeller aims at.

Called by build_vehicles.py, which owns finishing (AO bake, JSON export).
"""
import json
import math
import os
import zlib

import vlib
from vlib import (arc, arch_cut, blob, boolean, cyl, front_plane, lathe, plate, profile, rbox, rear_plane, ring,
                  rrect, seam, side_plane, side_u, steering, strokes, tbox, text, tube, wheel, Plane, mirror_garland)

ROSTER_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "data", "vehicles",
                           "roster.json")
_roster = None


def roster():
    global _roster
    if _roster is None:
        with open(ROSTER_PATH) as f:
            _roster = {e["id"]: e for e in json.load(f)["vehicles"]}
    return _roster


def bv():
    import build_vehicles
    return build_vehicles


# ------------------------------------------------------------ plates

SERIES = "ABCDEFGHJKLMNPRSTUVWXYZ"


def plate_text(vid):
    """Invented Mumbai-style registration, stable per vehicle: MH 01..03
    (island city RTOs), a two-letter series and four digits."""
    h = zlib.crc32(vid.encode())
    rto = 1 + h % 3
    s = SERIES[(h >> 3) % len(SERIES)] + SERIES[(h >> 8) % len(SERIES)]
    return "MH %02d %s %04d" % (rto, s, 1000 + (h >> 13) % 9000)


def ink_of(e):
    return "decal_white" if e.get("plate") == "green" else "decal_dark"


def plates(e, zf, yf, zr, yr, w=0.46, h=0.11, rear_rows=False, front=True):
    txt = plate_text(e["id"])
    ink = ink_of(e)
    if front:
        _plate("plate_f", front_plane(zf, yf), w, h, txt, ink)
    if rear_rows:
        a = " ".join(txt.split()[:2])
        b = " ".join(txt.split()[2:])
        _plate("plate_r", rear_plane(zr, yr), w * 0.66, h * 1.35, "", ink, rows=[(a, h * 0.42, h * 0.27),
                                                                                (b, h * 0.48, -h * 0.25)])
    else:
        _plate("plate_r", rear_plane(zr, yr), w, h, txt, ink)


def _plate(name, pl, w, h, txt, ink, rows=None):
    plate(name, pl, w, h, txt, ink, rows=rows)
    if not vlib.lite():
        for sx in (-1, 1):
            cyl(name + "_scr%d" % sx, pl.p(sx * w * 0.42, h * 0.3, 0.014), 0.007, 0.006, "z", "chrome", 6)


# ------------------------------------------------------------- cars

# Body shapes. belt = waist height / H, nose = bonnet drop below the belt at the
# front, bon = bonnet length, ws = windscreen run, boot = boot length (0 = a
# tailgate), rs = rear screen run, tail = rear deck drop below the belt,
# roof = roof taper, bev = body bevel, lift = extra ground clearance.
SHAPES = {
    "tiny": dict(belt=0.58, nose=0.15, bon=0.6, ws=0.72, boot=0.0, rs=0.5, tail=0.08, roof=0.8, bev=0.1, lift=0.0),
    "tallboy": dict(belt=0.55, nose=0.13, bon=0.6, ws=0.74, boot=0.0, rs=0.26, tail=0.04, roof=0.84, bev=0.11, lift=0.0),
    "sedan": dict(belt=0.61, nose=0.15, bon=0.95, ws=0.86, boot=0.6, rs=0.66, tail=-0.02, roof=0.8, bev=0.14, lift=0.0),
    "longsedan": dict(belt=0.62, nose=0.14, bon=1.1, ws=0.92, boot=0.8, rs=0.72, tail=-0.02, roof=0.8, bev=0.15, lift=0.0),
    "luxsedan": dict(belt=0.63, nose=0.13, bon=1.25, ws=0.98, boot=0.88, rs=0.8, tail=-0.03, roof=0.8, bev=0.16, lift=0.0),
    "oldsedan": dict(belt=0.6, nose=0.08, bon=1.08, ws=0.58, boot=0.84, rs=0.5, tail=-0.02, roof=0.88, bev=0.08, lift=0.02),
    "mpv": dict(belt=0.57, nose=0.15, bon=0.85, ws=0.96, boot=0.0, rs=0.32, tail=0.03, roof=0.84, bev=0.14, lift=0.02),
    "bigmpv": dict(belt=0.57, nose=0.12, bon=0.98, ws=0.9, boot=0.0, rs=0.22, tail=0.02, roof=0.87, bev=0.13, lift=0.05),
    "csuv": dict(belt=0.63, nose=0.08, bon=0.92, ws=0.76, boot=0.0, rs=0.4, tail=0.04, roof=0.82, bev=0.14, lift=0.06),
    "suv": dict(belt=0.63, nose=0.07, bon=1.0, ws=0.82, boot=0.0, rs=0.36, tail=0.04, roof=0.84, bev=0.14, lift=0.06),
    "boxsuv":  dict(belt=0.58, nose=0.03, bon=1.02, ws=0.4, boot=0.0, rs=0.04, tail=0.0, roof=0.95, bev=0.06, lift=0.1),
    "offroad": dict(belt=0.56, nose=0.04, bon=1.0, ws=0.2, boot=0.0, rs=0.0, tail=0.0, roof=0.97, bev=0.07, lift=0.14),
    "luxsuv":  dict(belt=0.6, nose=0.05, bon=1.18, ws=0.6, boot=0.0, rs=0.12, tail=0.0, roof=0.92, bev=0.12, lift=0.1),
    "van":     dict(belt=0.5, nose=0.06, bon=0.36, ws=0.5, boot=0.0, rs=0.05, tail=0.0, roof=0.93, bev=0.08, lift=0.0),
    "bigvan":  dict(belt=0.44, nose=0.04, bon=0.62, ws=0.6, boot=0.0, rs=0.03, tail=0.0, roof=0.95, bev=0.12, lift=0.04),
}

# Per vehicle looks. lamps: swept / round / square / led / twin_round;
# grille: slats / big / slim / mesh / bars; bumper: body / chrome / black;
# tails: box / wrap / bar / tall; rims: alloy5 / steel / steel_cap.
STYLE = {
    "chhotu": dict(shape="tiny", lamps="square", grille="slim", bumper="black", tails="box", rims="steel_cap",
                   badge="CHHOTU", rows=2),
    "dabba": dict(shape="tallboy", lamps="swept", grille="slats", bumper="body", tails="tall", rims="steel_cap",
                  badge="DABBA", rows=2),
    "peeli_gilli": dict(shape="tallboy", lamps="swept", grille="slats", bumper="body", tails="tall", rims="steel",
                        badge="DABBA", rows=2, taxi=True, cng=True, curtains=True),
    "shaan": dict(shape="sedan", lamps="swept", grille="big", bumper="body", tails="wrap", rims="alloy5",
                  badge="SHAAN", rows=2, chrome_belt=True),
    "bulao_sedan": dict(shape="sedan", lamps="swept", grille="big", bumper="body", tails="wrap", rims="steel_cap",
                        badge="SHAAN", rows=2, app="BULAO", cng=True),
    "shaan_royale": dict(shape="longsedan", lamps="led", grille="big", bumper="body", tails="wrap", rims="alloy5",
                         badge="SHAAN ROYALE", rows=2, chrome_belt=True),
    "lamba": dict(shape="mpv", lamps="swept", grille="big", bumper="body", tails="tall", rims="alloy5", badge="LAMBA",
                  rows=3, rails=True),
    "bulao_xl": dict(shape="mpv", lamps="swept", grille="big", bumper="body", tails="tall", rims="steel_cap",
                     badge="LAMBA", rows=3, rails=True, app="BULAO XL", cng=True),
    "thanda_cab": dict(shape="mpv", lamps="swept", grille="big", bumper="body", tails="tall", rims="steel_cap",
                       badge="LAMBA", rows=3, roof_sign="COOL CAB", cng=True),
    "raja": dict(shape="bigmpv", lamps="swept", grille="big", bumper="body", tails="tall", rims="alloy5",
                 badge="RAJA", rows=3, chrome_belt=True, tint=True),
    "pahadi": dict(shape="boxsuv", lamps="square", grille="bars", bumper="black", tails="tall", rims="alloy5",
                   badge="PAHADI", rows=3, step=True, cladding=True, spare=True, bullbar=True, tint=True),
    "chabi": dict(shape="csuv", lamps="led", grille="mesh", bumper="black", tails="wrap", rims="alloy5", badge="CHABI",
                  rows=2, rails=True, cladding=True, two_tone=True),
    "shehzada": dict(shape="suv", lamps="led", grille="big", bumper="black", tails="bar", rims="alloy5",
                     badge="SHEHZADA", rows=2, rails=True, cladding=True, sunroof=True),
    "patthar": dict(shape="offroad", lamps="twin_round", grille="bars", bumper="black", tails="box", rims="alloy5",
                    badge="PATTHAR", rows=2, spare=True, cladding=True, soft_top=True),
    "bada_sahab": dict(shape="luxsedan", lamps="led", grille="big", bumper="body", tails="bar", rims="alloy5",
                       badge="BADA SAHAB", rows=2, chrome_belt=True, tint=True, sunroof=True),
    "nawab": dict(shape="luxsuv", lamps="led", grille="big", bumper="body", tails="wrap", rims="alloy5", badge="NAWAB",
                  rows=3, step=True, rails=True, chrome_belt=True, tint=True),
    "dibba_van": dict(shape="van", lamps="square", grille="slim", bumper="black", tails="tall", rims="steel",
                      badge="DIBBA", rows=2, sliding=True),
    "purana_sahab": dict(shape="oldsedan", lamps="round", grille="slats", bumper="chrome", tails="box",
                         rims="steel_cap", badge="SAHAB", rows=2, chrome_belt=True, old=True),
    "yatri": dict(shape="bigvan", lamps="square", grille="slats", bumper="black", tails="tall", rims="steel",
                  badge="YATRI", rows=4, roof_rack=True, sliding=True),
}


def car(vid, body_only):
    e = roster()[vid]
    st = STYLE[vid]
    sh = dict(SHAPES[st["shape"]])
    d = e["dims"]
    L, W, H, wb, tr, r = d["L"], d["W"], d["H"], d["wb"], d["track"], d["r"]
    lt = vlib.lite()
    hw = W * 0.5 - 0.02
    z0, z1 = -L * 0.5, L * 0.5
    # front overhang is longer than the rear on most cars
    shift = (L - wb) * 0.06 if sh["boot"] > 0 else (L - wb) * 0.03
    wf, wr = -wb * 0.5 + shift, wb * 0.5 + shift
    ys = r * 0.86 + sh["lift"]
    belt = H * sh["belt"]
    yf = belt - sh["nose"]
    za = z0 + sh["bon"]
    zb = za + sh["ws"]
    if sh["boot"] > 0:
        zd = z1 - sh["boot"]
        zc = zd - sh["rs"]
        deck = belt + 0.02 - sh["tail"]
    else:
        zd = z1 - 0.1
        zc = zd - sh["rs"]
        deck = belt - sh["tail"]
    bv_ = bv()
    # ---- body
    pts = [(z0 + 0.06, ys), (z0 - 0.0, ys + (yf - ys) * 0.45), (z0 + 0.08, yf), (za, belt)]
    if sh["boot"] > 0:
        pts += [(zd, belt + 0.02), (z1 - 0.06, deck), (z1 + 0.0, ys + (deck - ys) * 0.5), (z1 - 0.05, ys)]
    else:
        pts += [(zd, belt + 0.02), (z1 - 0.02, deck - 0.04), (z1 + 0.01, ys + (deck - ys) * 0.45), (z1 - 0.04, ys)]
    body = profile("body", pts, hw * 2, "paint", bev=sh["bev"], segs=2 if lt else 3)
    arch_cut(body, [(0, r, wf), (0, r, wr)], r + 0.05, 2 * W)
    bv_.hollow(body, za - 0.02, (zd - 0.06) if sh["boot"] > 0 else (z1 - 0.2), hw - 0.07, ys + 0.08)
    # ---- glass house
    top = H
    xw = bv_.greenhouse("cab", [(za, belt), (zb, top), (zc, top - 0.01), (zd, belt + 0.02)], hw * 2 - 0.08, sh["roof"],
                        "paint2" if st.get("taxi") or st.get("two_tone") else "paint", "dark" if not st.get("old") else "paint",
                        bz=(za + zd) * 0.5 - (0.1 if st["rows"] <= 2 else 0.3), quarter=bool(st.get("old")),
                        gutter_mat="dark" if not st.get("old") else "chrome",
                        belt_mat="chrome" if st.get("chrome_belt") or st.get("old") else "trim", pillar_r=0.036)
    if st["rows"] >= 3:
        # D pillar ahead of the third-row glass
        for s in (-1, 1):
            zq = zc - (zc - zb) * 0.22
            tube("pil_q%d" % s, [(s * xw(belt) * 0.995, belt, zq), (s * xw(top) * 0.995, top, zq + 0.05)], 0.032, "dark")
    if st.get("sliding"):
        for s in (-1, 1):
            tube("slide_rail%d" % s, [(s * (xw(belt + 0.1) + 0.005), belt + 0.1, za + 0.9), (s * (xw(belt + 0.1) + 0.005),
                                                                                          belt + 0.1, zd - 0.2)],
                 0.008, "dark", 4)
    # ---- roof kit
    if st.get("rails") and not st.get("roof_rack"):
        for s in (-1, 1):
            x = s * xw(top) * 0.78
            tube("rail%d" % s, [(x, top + 0.0, zb + 0.15), (x, top + 0.06, zb + 0.25), (x, top + 0.06, zc - 0.25),
                                (x, top + 0.0, zc - 0.12)], 0.016, "trim", 6)
    if st.get("roof_rack"):
        for s in (-1, 1):
            x = s * xw(top) * 0.85
            tube("rack%d" % s, [(x, top, zb + 0.2), (x, top + 0.14, zb + 0.3), (x, top + 0.14, zc - 0.2), (x, top, zc - 0.1)],
                 0.018, "dark", 6)
        for k in range(6):
            zz = zb + 0.35 + (zc - zb - 0.7) * k / 5
            tube("rack_x%d" % k, [(-xw(top) * 0.85, top + 0.14, zz), (xw(top) * 0.85, top + 0.14, zz)], 0.012, "dark", 4)
        if not lt:
            for k in range(3):
                rbox("bag%d" % k, (-0.4 + k * 0.42, top + 0.3, zb + 0.8 + (k % 2) * 0.5), (0.36, 0.3, 0.55),
                     "canopy" if k != 1 else "wood", 0.06, 2)
    if st.get("taxi"):
        rbox("sign_foot", (0, top + 0.03, (zb + zc) * 0.5), (0.3, 0.04, 0.1), "dark", 0.01, 1)
        rbox("sign", (0, top + 0.12, (zb + zc) * 0.5), (0.5, 0.14, 0.16), "light", 0.04, 2)
        text("sign_f", front_plane((zb + zc) * 0.5 - 0.082, top + 0.12), "TAXI", 0.07, "decal_dark")
        text("sign_r", rear_plane((zb + zc) * 0.5 + 0.082, top + 0.12), "TAXI", 0.07, "decal_dark")
    if st.get("roof_sign"):
        rbox("rsign", (0, top + 0.1, (zb + zc) * 0.5), (0.9, 0.16, 0.18), "light", 0.04, 2)
        text("rsign_f", front_plane((zb + zc) * 0.5 - 0.092, top + 0.1), st["roof_sign"], 0.07, "decal_blue")
        text("rsign_r", rear_plane((zb + zc) * 0.5 + 0.092, top + 0.1), st["roof_sign"], 0.07, "decal_blue")
    if st.get("sunroof") and not lt:
        rbox("sunroof", (0, top + 0.006, zb + 0.4), (0.7, 0.01, 0.6), "glass", 0.0)
        tube("sunroof_f", [(-0.36, top + 0.012, zb + 0.09), (0.36, top + 0.012, zb + 0.09), (0.36, top + 0.012, zb + 0.71),
                           (-0.36, top + 0.012, zb + 0.71)], 0.008, "rubber", 4, cyclic=True)
    if st.get("soft_top"):
        rbox("roll_bar", (0, top - 0.02, (zb + zc) * 0.5), (hw * 2 - 0.2, 0.05, 0.08), "dark", 0.02, 1)
    # ---- front face
    lamp_y = yf - 0.06
    gr_h = max(0.1, (yf - ys) * 0.42)
    _car_front(st, hw, z0, ys, yf, lamp_y, gr_h)
    # ---- rear face
    _car_rear(st, e, hw, z1, ys, deck, belt)
    # ---- sides
    for s in (-1, 1):
        x = s * hw
        bv_.handle("hdl_f%d" % s, x, belt - 0.08, za + 0.85, "trim" if not st.get("old") else "chrome")
        if st["rows"] >= 2 and not st.get("soft_top"):
            bv_.handle("hdl_r%d" % s, x, belt - 0.07, za + 1.75 if not st.get("sliding") else zd - 0.45,
                       "trim" if not st.get("old") else "chrome")
        bv_.wing_mirror("mirror%d" % s, s * (hw - 0.04), belt + 0.08, za + 0.2,
                        "chrome" if st.get("old") else ("dark" if st["bumper"] == "black" else "paint"),
                        door=not st.get("old"))
        bv_.indicator("rep%d" % s, x, belt - 0.12, wf - r * 0.3, "right" if s > 0 else "left", 0.06, 0.03)
        if st.get("cladding"):
            for zz in (wf, wr):
                tube("clad%d%.2f" % (s, zz), arc((s * (hw + 0.012), r, zz), r + 0.09, -0.08, math.pi + 0.08,
                                                  8 if lt else 12), 0.03, "dark", 4)
            rbox("sill_clad%d" % s, (s * (hw + 0.005), ys + 0.06, (wf + wr) * 0.5), (0.03, 0.12, wr - wf - 2 * r - 0.2),
                 "dark", 0.01, 1)
        else:
            bv_.arch_lip("lip_%d" % s, hw, (0, r, wf), r + 0.06, "trim" if not st.get("old") else "chrome")
            bv_.arch_lip("lipr_%d" % s, hw, (0, r, wr), r + 0.06, "trim" if not st.get("old") else "chrome")
        if st.get("step"):
            rbox("step%d" % s, (s * (hw + 0.07), ys - 0.02, (wf + wr) * 0.5), (0.14, 0.04, wr - wf - 2 * r - 0.1),
                 "metal", 0.012, 1)
        if not lt and not st.get("old"):
            seam("crease%d" % s, [(s * (hw + 0.0015), belt - 0.16, z0 + 0.35), (s * (hw + 0.0015), belt - 0.13, zd + 0.1)],
                 0.004, "paint")
        if st.get("old"):
            tube("moul%d" % s, [(s * (hw + 0.006), belt - 0.22, z0 + 0.1), (s * (hw + 0.006), belt - 0.22, z1 - 0.1)],
                 0.01, "chrome", 4)
        if st.get("app") and not lt:
            rbox("app%d" % s, (s * (hw + 0.002), belt - 0.18, za + 1.0), (0.004, 0.1, 0.24), "decal_yellow", 0.0)
            text("app_t%d" % s, side_plane(s * (hw + 0.005), belt - 0.18), st["app"].split()[0], 0.04, "decal_dark",
                 side_u(s, za + 1.0), 0.0, off=0.001)
        if st.get("taxi") or st.get("roof_sign"):
            text("permit%d" % s, side_plane(s * (hw + 0.004), belt - 0.18), "MUMBAI TAXI", 0.045, "decal_yellow"
                 if st.get("taxi") else "decal_white", side_u(s, za + 1.25), 0.0, off=0.002)
    zs = [(za + 0.02, ys + 0.06, belt + 0.02), ((za + zd) * 0.5 - 0.05, ys + 0.03, belt + 0.04)]
    if not st.get("soft_top"):
        zs.append((zd - 0.02, ys + 0.18, belt + 0.02) if sh["boot"] > 0 else ((za + zd) * 0.5 + 0.85, ys + 0.1,
                                                                             belt + 0.02))
    bv_.side_lines(hw, zs, ys, belt, sill=(ys + 0.03, za, zd - 0.1))
    bv_.top_lines("bonnet", hw * 0.78, z0 + 0.12, za - 0.08, bv_.lerp_y(pts[2:4]))
    bv_.wipers(belt, za, (hw * 0.6, -0.04), min(0.5, hw * 0.6))
    if st.get("cng") and not lt:
        cyl("cng_tank", (0, deck - 0.12, z1 - 0.45), 0.13, hw * 1.4, "x", "cng", 14)
    if st.get("curtains") and not lt:
        for s in (-1, 1):
            rbox("curtain%d" % s, (s * (xw(belt + 0.2) - 0.03), belt + 0.2, zc - 0.3), (0.01, 0.22, 0.35), "decal_red",
                 0.0)
    if st.get("tint"):
        pass  # runtime: the roster's "glass" colour
    # ---- interior
    if not lt:
        bv_.dash(za + 0.02, za + 0.2, belt + 0.06, hw - 0.08, 0.36, "dash", "classic" if st.get("old") else "modern")
        steering(0.36, belt + 0.06, za + 0.3)
        y_floor = ys + 0.08
        y_cush = y_floor + (0.2 if st["shape"] in ("tiny", "sedan", "longsedan", "luxsedan", "oldsedan") else 0.24)
        z = za + 0.62
        bv_.seat("drv", 0.36, z, y_cush, y_floor, w=0.5, d=0.5, back_h=0.56, tilt=0.2)
        bv_.seat("pas", -0.36, z, y_cush, y_floor, w=0.5, d=0.5, back_h=0.56, tilt=0.2)
        for k in range(1, min(st["rows"], 4)):
            zz = z + 0.86 * k
            if zz > zd - 0.2:
                break
            bv_.seat("row%d" % k, 0, zz, y_cush + 0.02, y_floor, w=hw * 2 - 0.22, d=0.46, back_h=0.5, tilt=0.22,
                     headrest=k == 1)
        rbox("console", (0, y_floor + 0.1, za + 0.6), (0.18, 0.16, 0.6), "trim", 0.03, 1)
        bv_.gear_lever(0, y_floor + 0.12, za + 0.48, 0.2)
        bv_.door_cards(hw - 0.07, [(za + 0.1, (za + zd) * 0.5 - 0.1), ((za + zd) * 0.5, zd - 0.1)], belt - 0.1)
        bv_.sun_visors(top - 0.06, zb + 0.06, (-0.36, 0.36))
        mirror_garland("rvm", 0, top - 0.1, zb + 0.08, 0.12)
    else:
        steering(0.36, belt + 0.06, za + 0.3)
        rbox("dash", (0, belt - 0.04, za + 0.1), (hw * 2 - 0.16, 0.2, 0.16), "dash", 0.02)
        y_floor = ys + 0.08
        y_cush = y_floor + 0.22
        bv_.seat("drv", 0.36, za + 0.62, y_cush, y_floor, w=0.5, d=0.5, back_h=0.56, tilt=0.2, headrest=False,
                 bolster=False)
        bv_.seat("pas", -0.36, za + 0.62, y_cush, y_floor, w=0.5, d=0.5, back_h=0.56, tilt=0.2, headrest=False,
                 bolster=False)
    if not body_only:
        segs, blocks = (20, 16) if lt else (24, 18)
        for z in (wf, wr):
            for x in (-tr, tr):
                wheel("w%s%s" % (x, z), (x, r, z), r, 0.19 + 0.02 * (W > 1.75), st["rims"], segs=segs, blocks=blocks)
        if st.get("spare"):
            bv_.spare_z("spare", (0, deck - 0.2, z1 + 0.12), r * 0.95, 0.2, "rim")


def _car_front(st, hw, z0, ys, yf, lamp_y, gr_h):
    bv_ = bv()
    lamps = st["lamps"]
    lx = hw * 0.68
    for s in (-1, 1):
        x = s * lx
        if lamps == "swept":
            blob("head%d" % s, (x, lamp_y + 0.02, z0 + 0.1), (0.2, 0.07, 0.07), "light", 2)
            blob("head_in%d" % s, (x + s * 0.06, lamp_y + 0.03, z0 + 0.05), (0.05, 0.035, 0.02), "chrome", 1)
        elif lamps == "led":
            rbox("head%d" % s, (x, lamp_y + 0.04, z0 + 0.07), (0.3, 0.06, 0.06), "light", 0.02, 1)
            tube("drl%d" % s, [(x - s * 0.15, lamp_y + 0.0, z0 + 0.05), (x + s * 0.15, lamp_y + 0.02, z0 + 0.06)], 0.009,
                 "light", 4)
        elif lamps == "square":
            rbox("head%d" % s, (x, lamp_y, z0 + 0.03), (0.22, 0.13, 0.05), "light", 0.02, 1)
            tube("head_f%d" % s, [(x - 0.11, lamp_y - 0.065, z0 + 0.01), (x + 0.11, lamp_y - 0.065, z0 + 0.01),
                                  (x + 0.11, lamp_y + 0.065, z0 + 0.01), (x - 0.11, lamp_y + 0.065, z0 + 0.01)], 0.008,
                 "chrome", 4, cyclic=True)
        elif lamps in ("round", "twin_round"):
            bv_.round_lamp("head%d" % s, x, lamp_y, z0 + 0.02, 0.09, hood=False)
            if lamps == "round" and st.get("old"):
                bv_.round_lamp("head2%d" % s, x - s * 0.2, lamp_y, z0 + 0.01, 0.065, hood=False)
        bv_.indicator("ind_f%d" % s, s * (hw - 0.1), lamp_y - 0.14, z0 + 0.05, "front", 0.09, 0.04)
        cyl("fog%d" % s, (s * (hw - 0.22), ys + 0.12, z0 + 0.02), 0.035, 0.03, "z", "light", 10)
    g = st["grille"]
    gw = lx * 2 - 0.42 if lamps not in ("round", "twin_round") else lx * 2 - 0.3
    if g == "slats":
        bv_.grille_slats("grille", 0, lamp_y, z0 + 0.03, gw, gr_h, 4, "chrome", 0.007)
    elif g == "big":
        bv_.grille_slats("grille", 0, lamp_y - gr_h * 0.3, z0 + 0.03, gw * 0.9, gr_h * 1.6, 6, "chrome", 0.008)
    elif g == "slim":
        rbox("grille", (0, lamp_y, z0 + 0.03), (gw, gr_h * 0.6, 0.03), "dark", 0.01, 1)
    elif g == "mesh":
        rbox("grille", (0, lamp_y - gr_h * 0.4, z0 + 0.04), (gw, gr_h * 1.3, 0.03), "dark", 0.02, 1)
        for k in range(5):
            tube("mesh%d" % k, [(-gw * 0.45, lamp_y - gr_h * 0.9 + k * gr_h * 0.25, z0 + 0.02),
                                (gw * 0.45, lamp_y - gr_h * 0.9 + k * gr_h * 0.25, z0 + 0.02)], 0.006, "trim", 4)
    elif g == "bars":
        rbox("grille", (0, lamp_y, z0 + 0.03), (gw, gr_h * 1.4, 0.03), "seam", 0.01, 1)
        for k in range(4):
            yy = lamp_y - gr_h * 0.55 + k * gr_h * 0.37
            tube("bar%d" % k, [(-gw * 0.48, yy, z0 + 0.012), (gw * 0.48, yy, z0 + 0.012)], 0.012, "chrome", 4)
    blob("badge_f", (0, lamp_y + (0.0 if g != "big" else -gr_h * 0.3), z0 + 0.005), (0.05, 0.03, 0.012), "chrome", 1)
    b = st["bumper"]
    bm = {"body": "paint", "chrome": "chrome", "black": "dark"}[b]
    rbox("bumper_f", (0, ys + 0.12, z0 + 0.04), (hw * 2, 0.2 if b != "chrome" else 0.1, 0.14), bm, 0.05)
    if b == "body":
        rbox("bumper_f_lo", (0, ys + 0.02, z0 + 0.06), (hw * 1.7, 0.08, 0.1), "dark", 0.03, 1)
    if st.get("bullbar"):
        for x in (-0.5, 0.5):
            tube("bb%.1f" % x, [(x, ys, z0 - 0.06), (x, lamp_y + 0.05, z0 - 0.1)], 0.028, "metal", 8)
        tube("bb_top", [(-0.5, lamp_y + 0.05, z0 - 0.1), (0.5, lamp_y + 0.05, z0 - 0.1)], 0.028, "metal", 8)
    zf = z0 - 0.04 if b != "chrome" else z0 - 0.02
    return zf


def _car_rear(st, e, hw, z1, ys, deck, belt):
    bv_ = bv()
    t = st["tails"]
    for s in (-1, 1):
        x = s * (hw - 0.15)
        if t == "box":
            rbox("tail%d" % s, (x, deck - 0.12, z1 - 0.03), (0.18, 0.13, 0.05), "tail", 0.02)
        elif t == "wrap":
            rbox("tail%d" % s, (s * (hw - 0.18), deck - 0.1, z1 - 0.05), (0.3, 0.12, 0.08), "tail", 0.03)
            rbox("tail_w%d" % s, (s * (hw - 0.01), deck - 0.1, z1 - 0.15), (0.03, 0.1, 0.18), "tail", 0.01, 1)
        elif t == "bar":
            pass
        elif t == "tall":
            rbox("tail%d" % s, (s * (hw - 0.06), (deck + ys) * 0.5 + 0.18, z1 - 0.06), (0.1, 0.36, 0.06), "tail", 0.02)
        bv_.indicator("ind_r%d" % s, x, deck - 0.24, z1 - 0.02, "back", 0.14, 0.035)
        rbox("refl%d" % s, (s * (hw - 0.1), ys + 0.12, z1 + 0.03), (0.1, 0.03, 0.008), "reflector", 0.0)
    if t == "bar":
        rbox("tailbar", (0, deck - 0.08, z1 - 0.03), (hw * 2 - 0.1, 0.06, 0.05), "tail", 0.02)
    b = st["bumper"]
    bm = {"body": "paint", "chrome": "chrome", "black": "dark"}[b]
    rbox("bumper_r", (0, ys + 0.12, z1 - 0.02), (hw * 2, 0.2 if b != "chrome" else 0.1, 0.12), bm, 0.05)
    if b == "body":
        rbox("bumper_r_lo", (0, ys + 0.02, z1 - 0.02), (hw * 1.6, 0.08, 0.1), "dark", 0.03, 1)
    text("badge_r", rear_plane(z1 + 0.003, deck - 0.02), st["badge"], 0.032, "chrome", off=0.004)
    plates(e, -e["dims"]["L"] * 0.5 - 0.035, ys + 0.14, z1 + 0.004, deck - 0.3, 0.44, 0.1)
    bv_.exhaust("exhaust", -hw * 0.55, ys - 0.04, z1 - 0.1, 0.18)
    rbox("hatch_handle", (0, deck - 0.2, z1 + 0.005), (0.22, 0.035, 0.03), "chrome", 0.01, 1)


# ------------------------------------------------------------ two-wheelers

SCOOTERS = {
    "scooter": dict(badge="HAWA", face="round", exhaust=True, rims="steel", grab=True),
    "hawa_plus": dict(badge="HAWA PLUS", face="round", exhaust=True, rims="steel", two_tone=True, big_seat=True,
                      glovebox=True),
    "chaska": dict(badge="CHASKA", face="oval_apron", exhaust=True, rims="steel", chrome=True),
    "phurti": dict(badge="PHURTI", face="led_v", exhaust=True, rims="alloy5", sport=True),
    "chingari": dict(badge="CHINGARI", face="led_bar", exhaust=False, rims="alloy5", ev=True),
}


def scooter_v(vid, body_only):
    """Step-through scooter archetypes: apron, floorboard, rear cowl, stepped
    seat, headset; each archetype changes the face (lamp in the bars, oval
    chrome lamp on the apron, sharp LED V, slim EV light bar), trim and
    wheels. Scaled to the roster wheelbase."""
    e = roster()[vid]
    st = SCOOTERS[vid]
    d = e["dims"]
    r = d["r"]
    k = d["wb"] / 1.24
    zf, zr = -d["wb"] * 0.5, d["wb"] * 0.5
    bv_ = bv()
    lt = vlib.lite()
    # floorboard
    profile("floor", [(-0.32 * k, 0.26), (0.28 * k, 0.26), (0.32 * k, 0.34), (-0.3 * k, 0.34)], 0.36, "dark", bev=0.03)
    if not lt:
        for i in range(6):
            rbox("strip%d" % i, (0, 0.345, (-0.24 + i * 0.095) * k), (0.3, 0.012, 0.04), "rubber", 0.004, 1)
    # apron
    ap = [(-0.62 * k, 0.22), (-0.72 * k, 0.6), (-0.66 * k, 1.05), (-0.52 * k, 1.08), (-0.42 * k, 0.62), (-0.36 * k, 0.26)]
    if st.get("sport"):
        ap = [(-0.62 * k, 0.22), (-0.76 * k, 0.55), (-0.7 * k, 0.98), (-0.5 * k, 1.1), (-0.42 * k, 0.62), (-0.36 * k, 0.26)]
    profile("apron", ap, 0.48 if not st.get("ev") else 0.5, "paint", bev=0.07 if not st.get("sport") else 0.04,
            segs=2 if lt else 3, taper=(0.8, 0.7, 1.08))
    zap = -0.71 * k
    if st["face"] == "oval_apron":
        lamp_c = (0, 0.86, zap - 0.01)
        bv_.round_lamp("head", 0, 0.86, zap - 0.01, 0.07, hood=False)
        tube("apron_chrome", [(0, 0.3, zap + 0.08), (0, 0.76, zap + 0.0)], 0.01, "chrome", 4)
    elif st["face"] == "led_v":
        for sx in (-1, 1):
            tube("led%d" % sx, [(sx * 0.03, 0.68, zap - 0.005), (sx * 0.15, 0.86, zap + 0.03)], 0.012, "light", 4)
        rbox("visor", (0, 1.16, -0.6 * k), (0.2, 0.08, 0.04), "glass", 0.01, 1)
    elif st["face"] == "led_bar":
        rbox("ledbar", (0, 0.84, zap - 0.01), (0.22, 0.03, 0.03), "light", 0.01, 1)
    else:
        bv_.grille_slats("horn", 0, 0.82, zap + 0.005, 0.12, 0.1, 4, "chrome", 0.005)
    text("badge_f", front_plane(zap - 0.005, 0.62), st["badge"].split()[0], 0.04, "chrome", off=0.006)
    if st.get("glovebox") or not lt:
        rbox("glovebox", (0, 0.78, -0.42 * k), (0.26, 0.2, 0.06), "paint2" if st.get("two_tone") else "paint", 0.03, 2)
    rbox("hook", (0, 0.92, -0.39 * k), (0.03, 0.04, 0.03), "chrome", 0.0)
    # rear cowl
    blob("cowl", (0, 0.56, 0.45 * k), (0.2, 0.2 if not st.get("sport") else 0.18, 0.42 * k),
         "paint", 2 if lt else 3)
    if st.get("two_tone"):
        blob("cowl_lo", (0, 0.42, 0.45 * k), (0.205, 0.08, 0.38 * k), "paint2", 2)
    if st.get("sport"):
        for sx in (-1, 1):
            tube("decal%d" % sx, [(sx * 0.2, 0.5, 0.15 * k), (sx * 0.19, 0.62, 0.55 * k), (sx * 0.17, 0.66, 0.8 * k)],
                 0.012, "decal_yellow", 4)
    if st.get("chrome"):
        for sx in (-1, 1):
            tube("chr%d" % sx, [(sx * 0.2, 0.45, 0.12 * k), (sx * 0.2, 0.45, 0.7 * k)], 0.008, "chrome", 4)
    for sx in (-1, 1):
        text("side_badge%d" % sx, side_plane(sx * 0.203, 0.6), st["badge"].split()[0], 0.03, "chrome",
             side_u(sx, 0.45 * k), 0.0, off=0.004)
    # seat
    sh = 0.03 if st.get("big_seat") else 0.0
    profile("seat", [(-0.06 * k, 0.7), (-0.04 * k, 0.78 + sh), (0.05 * k, 0.81 + sh), (0.36 * k, 0.8 + sh),
                     (0.44 * k, 0.84 + sh), (0.66 * k, 0.85 + sh), (0.72 * k, 0.9 + sh), (0.78 * k, 0.88), (0.8 * k, 0.72)],
            0.3 + sh, "seat", bev=0.06, segs=2 if lt else 3, taper=(0.76, 0.8, 0.9))
    rbox("seat_base", (0, 0.7, 0.37 * k), (0.28, 0.04, 0.84 * k), "dark", 0.015)
    if st.get("grab", True):
        tube("grab", [(-0.16, 0.74, 0.5 * k), (-0.17, 0.8, 0.78 * k), (-0.1, 0.81, 0.9 * k), (0.1, 0.81, 0.9 * k),
                      (0.17, 0.8, 0.78 * k), (0.16, 0.74, 0.5 * k)], 0.014, "chrome" if not st.get("sport") else "dark", 6)
    # front end
    blob("guard_f", (0, r + 0.13, zf), (0.1, 0.08, 0.2), "paint", 2)
    tube("stem", [(0, 0.95, zf + 0.02), (0, r, zf)], 0.03, "chrome")
    blob("head_cowl", (0, 1.06, zf), (0.17, 0.09, 0.12), "paint", 2)
    if st["face"] == "round":
        bv_.round_lamp("head", 0, 1.06, zf - 0.11, 0.06, hood=False)
    rbox("speedo_pod", (0, 1.11, zf + 0.09), (0.16, 0.06, 0.06), "dark", 0.02, 1)
    cyl("speedo", (0, 1.12, zf + 0.123), 0.038, 0.006, "z", "decal_white" if not st.get("ev") else "decal_dark", 12)
    bv_.bar_controls("bar", 1.08, zf + 0.02, 0.3, 0.06, mirror_h=0.15)
    for sx in (-1, 1):
        blob("ind_f%d" % sx, (sx * 0.16, 1.03, zf - 0.08), (0.03, 0.02, 0.025), "indicator", 1)
        blob("ind_r%d" % sx, (sx * 0.12, 0.66, 0.85 * k), (0.025, 0.018, 0.025), "indicator", 1)
    rbox("tail", (0, 0.66, 0.87 * k), (0.14, 0.05, 0.04), "tail", 0.015)
    t = plate_text(vid).split()
    _plate("plate_r", rear_plane(0.885 * k, 0.5), 0.18, 0.1, "", ink_of(e), rows=[(" ".join(t[:2]), 0.04, 0.025),
                                                                                (" ".join(t[2:]), 0.045, -0.024)])
    if st["exhaust"]:
        cyl("exhaust", (0.16, 0.24, 0.45 * k), 0.035, 0.36, "z", "chrome" if not st.get("sport") else "dark", 10)
        bv_.exhaust("ex_tip", 0.16, 0.24, 0.45 * k + 0.21, 0.06, 0.03)
    else:
        rbox("motor", (0.12, r, zr - 0.05), (0.06, 0.14, 0.18), "metal", 0.02, 1)
        text("ev_t", side_plane(0.205, 0.5), "E", 0.06, "decal_blue", side_u(1, 0.4 * k), 0.0, off=0.003)
    tube("sidestand", [(-0.12, 0.24, 0.05), (-0.16, 0.18, 0.32)], 0.01, "dark", 4)
    bv_.spring("shock_r", (0.12, 0.3, 0.6 * k), (0.12, 0.55, 0.45 * k), 0.022, 6 if not lt else 4)
    if not body_only:
        wheel("wf", (0, r, zf), r, 0.1, st["rims"], 0.66, segs=18, blocks=12)
        wheel("wr", (0, r, zr), r, 0.11, st["rims"], 0.66, segs=18, blocks=12)


BIKES = {
    "motorbike": dict(badge="DAUDH", tank="commuter", rims="spokes", seat="flat", lamp="round"),
    "daudh_lite": dict(badge="DAUDH", tank="slim", rims="spokes", seat="flat", lamp="round", carrier=True,
                       saree_guard=True),
    "toofan": dict(badge="TOOFAN", tank="muscle", rims="alloy5", seat="split", lamp="fairing", disc=True),
    "bijli": dict(badge="BIJLI", tank="shroud", rims="alloy5", seat="split", lamp="angular", disc=True, fat=True,
                  mono=True),
    "garjana": dict(badge="GARJANA", tank="teardrop", rims="spokes", seat="sprung", lamp="big_round", crash_guard=True,
                    chrome=True, long_exhaust=True),
    "naag": dict(badge="NAAG", tank="shroud", rims="alloy5", seat="split", lamp="angular", disc=True, trellis=True,
                 mono=True, fat=True),
}


def bike_v(vid, body_only):
    """Motorbike archetypes: one frame and engine layout, with each
    archetype's tank (commuter, slim, muscular, shrouded, teardrop), seat,
    headlamp (round, fairing, angular, big chrome), wheels and kit (crash
    guard, carrier, saree guard, trellis frame, mono shock)."""
    e = roster()[vid]
    st = BIKES[vid]
    d = e["dims"]
    r = d["r"]
    k = d["wb"] / 1.4
    zf, zr = -d["wb"] * 0.5, d["wb"] * 0.5
    bv_ = bv()
    lt = vlib.lite()
    ty = r + 0.56 * (r / 0.3)
    tk = st["tank"]
    size = {"commuter": (0.15, 0.1, 0.27), "slim": (0.12, 0.085, 0.25), "muscle": (0.19, 0.12, 0.3),
            "shroud": (0.17, 0.12, 0.28), "teardrop": (0.16, 0.12, 0.3)}[tk]
    blob("tank", (0, ty, -0.25 * k), size, "paint", 2 if lt else 3)
    cyl("tank_cap", (0, ty + size[1] * 0.95, -0.32 * k), 0.035, 0.02, "y", "chrome", 10)
    if tk == "shroud":
        for sx in (-1, 1):
            tbox("shroud%d" % sx, (sx * 0.17, ty - 0.08, -0.38 * k), (0.03, 0.2, 0.26), "paint", (0.0, 0.0, sx * 0.2),
                 0.01, 1)
            tbox("shroud_d%d" % sx, (sx * 0.185, ty - 0.08, -0.4 * k), (0.008, 0.12, 0.18), "decal_white" if vid != "naag"
                 else "dark", (0.0, 0.0, sx * 0.2), 0.0)
    if tk == "teardrop":
        for sx in (-1, 1):
            blob("tank_chrome%d" % sx, (sx * 0.14, ty, -0.24 * k), (0.02, 0.06, 0.16), "chrome", 1)
    for sx in (-1, 1):
        text("tank_badge%d" % sx, side_plane(sx * (size[0] + 0.002), ty), st["badge"], 0.03, "chrome" if tk != "shroud"
             else "decal_white", side_u(sx, -0.3 * k), 0.0, off=0.004)
        blob("side_panel%d" % sx, (sx * 0.1, ty - 0.2, 0.12 * k), (0.035, 0.09, 0.15), "paint", 1)
    # seat
    if st["seat"] == "split":
        blob("seat", (0, ty - 0.03, 0.12 * k), (0.13, 0.05, 0.18), "seat", 2)
        blob("seat_p", (0, ty + 0.03, 0.42 * k), (0.11, 0.045, 0.14), "seat", 2)
        blob("tailpanel", (0, ty - 0.06, 0.5 * k), (0.1, 0.07, 0.24), "paint", 2)
    elif st["seat"] == "sprung":
        blob("seat", (0, ty - 0.02, 0.05 * k), (0.13, 0.04, 0.14), "seat", 2)
        for sx in (-1, 1):
            bv_.spring("seat_spring%d" % sx, (sx * 0.06, ty - 0.12, 0.14 * k), (sx * 0.06, ty - 0.05, 0.14 * k), 0.015, 4,
                       0.004, "chrome")
        blob("seat_p", (0, ty - 0.04, 0.42 * k), (0.11, 0.04, 0.12), "seat", 1)
        blob("guard_r_big", (0, r + 0.22, zr), (0.09, 0.08, 0.3), "paint", 2)
    else:
        blob("seat", (0, ty - 0.04, 0.25 * k), (0.13, 0.05, 0.32), "seat", 2)
        blob("tailpanel", (0, ty - 0.14, 0.42 * k), (0.11, 0.08, 0.26), "paint", 2)
    if st.get("carrier"):
        for sx in (-1, 1):
            tube("carr%d" % sx, [(sx * 0.12, ty - 0.08, 0.4 * k), (sx * 0.12, ty - 0.02, 0.75 * k)], 0.01, "dark", 4)
        for i in range(4):
            tube("carr_x%d" % i, [(-0.12, ty - 0.03, (0.5 + i * 0.08) * k), (0.12, ty - 0.03, (0.5 + i * 0.08) * k)],
                 0.008, "dark", 4)
    else:
        tube("grab", [(-0.12, ty - 0.06, 0.35 * k), (-0.13, ty - 0.04, 0.55 * k), (0, ty - 0.03, 0.62 * k),
                      (0.13, ty - 0.04, 0.55 * k), (0.12, ty - 0.06, 0.35 * k)], 0.012, "chrome", 6)
    # engine
    big = 1.25 if vid in ("garjana", "naag") else (1.1 if vid in ("toofan", "bijli") else 1.0)
    rbox("engine", (0, r + 0.12, -0.12 * k), (0.24 * big, 0.24 * big, 0.34 * big), "metal" if vid != "naag" else "dark",
         0.06)
    cyl("cyl_head", (0, r + 0.3, -0.28 * k), 0.07 * big, 0.2, "x", "metal", 10)
    for i in range(5 if not lt else 3):
        cyl("fin%d" % i, (0, r + 0.23 + i * 0.035, (-0.29 + i * 0.012) * k), 0.1 * big, 0.012, "y", "metal", 12)
    bv_.lathe("cover_r", [(0.0, 0.0), (0.11, 0.0), (0.1, 0.025), (0.06, 0.04), (0.0, 0.04)], (0.12 * big, r + 0.1, -0.08 * k),
              "chrome", 14, "x")
    if st.get("trellis"):
        for sx in (-1, 1):
            tube("trellis%d" % sx, [(sx * 0.1, ty + 0.02, -0.52 * k), (sx * 0.12, ty - 0.12, -0.2 * k), (sx * 0.1, r + 0.1, 0.05 * k),
                                    (sx * 0.12, ty - 0.12, -0.2 * k), (sx * 0.11, ty - 0.06, 0.25 * k)], 0.014, "decal_red"
                 if False else "paint", 4)
    tube("frame", [(0, ty + 0.0, -0.52 * k), (0, r + 0.18, -0.36 * k), (0, r + 0.02, 0.05 * k), (0, ty - 0.12, 0.6 * k)],
         0.025, "dark")
    # fork, lamp
    for sx in (-1, 1):
        tube("fork%d" % sx, [(sx * 0.07, ty + 0.12, zf + 0.1), (sx * 0.07, r, zf)], 0.022 if not st.get("disc") else 0.026,
             "chrome" if vid in ("motorbike", "daudh_lite", "garjana") else "dark", 6)
    blob("guard_f", (0, r + 0.2, zf), (0.07, 0.05, 0.22), "paint", 2)
    lamp = st["lamp"]
    hy = ty + 0.12
    if lamp == "round":
        blob("head", (0, hy, zf + 0.04), (0.11, 0.11, 0.09), "paint", 2)
        bv_.round_lamp("lamp", 0, hy, zf - 0.04, 0.07, hood=False)
    elif lamp == "big_round":
        bv_.round_lamp("lamp", 0, hy, zf - 0.04, 0.095, hood=True)
        blob("nacelle_c", (0, hy + 0.05, zf + 0.06), (0.1, 0.05, 0.1), "chrome", 1)
    elif lamp == "fairing":
        tbox("fairing", (0, hy, zf + 0.02), (0.3, 0.26, 0.12), "paint", (-0.35, 0, 0), 0.04, 2)
        rbox("lamp", (0, hy - 0.02, zf - 0.04), (0.16, 0.07, 0.04), "light", 0.02, 1)
        tbox("screen", (0, hy + 0.15, zf + 0.06), (0.24, 0.12, 0.01), "glass", (-0.5, 0, 0), 0.0)
    elif lamp == "angular":
        for sx in (-1, 1):
            tbox("lamp%d" % sx, (sx * 0.045, hy, zf - 0.03), (0.07, 0.11, 0.04), "light", (0, 0, sx * 0.3), 0.01, 1)
        tbox("cowl", (0, hy + 0.04, zf + 0.03), (0.22, 0.18, 0.1), "paint", (-0.3, 0, 0), 0.03, 1)
    bv_.bar_controls("bar", hy + 0.06, zf + 0.14, 0.32 if vid != "garjana" else 0.36, 0.1, mirror_h=0.16)
    for sx in (-1, 1):
        blob("ind_f%d" % sx, (sx * 0.16, hy - 0.03, zf + 0.04), (0.03, 0.02, 0.025), "indicator", 1)
        blob("ind_r%d" % sx, (sx * 0.14, ty - 0.16, zr - 0.04), (0.03, 0.02, 0.025), "indicator", 1)
        tube("peg%d" % sx, [(sx * 0.1, r + 0.02, 0.02 * k), (sx * 0.24, r + 0.02, 0.02 * k)], 0.015, "rubber", 6)
        if not st.get("mono"):
            bv_.spring("shock%d" % sx, (sx * 0.11, r + 0.04, zr - 0.1), (sx * 0.11, ty - 0.14, 0.38 * k), 0.022,
                       7 if not lt else 4, 0.006, "chrome" if vid in ("garjana",) else "decal_red")
        if st.get("crash_guard"):
            tube("guard%d" % sx, [(sx * 0.1, ty - 0.02, -0.5 * k), (sx * 0.28, r + 0.15, -0.3 * k), (sx * 0.12, r - 0.02, -0.15 * k)],
                 0.016, "chrome", 6)
    if st.get("mono"):
        bv_.spring("mono", (0, r + 0.1, 0.15 * k), (0, ty - 0.12, 0.3 * k), 0.025, 6, 0.007, "decal_red")
    if st.get("saree_guard"):
        for i in range(4):
            tube("saree%d" % i, [(-0.14, r + 0.25 - i * 0.05, zr - 0.25), (-0.14, r + 0.25 - i * 0.05, zr + 0.1)], 0.006,
                 "chrome", 4)
    ex = [(0.04, r + 0.25, -0.3 * k), (0.12, r + 0.04, -0.25 * k), (0.16, r, 0.1 * k), (0.17, r + 0.08, 0.62 * k)]
    if st.get("long_exhaust"):
        ex[-1] = (0.18, r + 0.02, 0.82 * k)
    if vid in ("bijli", "naag"):
        ex = [(0.04, r + 0.25, -0.3 * k), (0.1, r - 0.06, -0.1 * k), (0.15, r + 0.05, 0.3 * k), (0.17, ty - 0.2, 0.52 * k)]
    tube("exhaust", ex, 0.032 if not st.get("long_exhaust") else 0.04, "chrome" if vid not in ("bijli", "naag") else "metal",
         8)
    bv_.exhaust("ex_tip", ex[-1][0], ex[-1][1], ex[-1][2] + 0.04, 0.06, 0.03)
    cyl("sprocket_r", (-0.1, r, zr), 0.09, 0.01, "x", "metal", 14)
    tube("chain", [(-0.105, r + 0.08, 0.0), (-0.1, r + 0.09, zr)], 0.007, "dark", 4)
    tube("swing", [(0.08, r + 0.04, 0.08 * k), (0.08, r, zr)], 0.022, "dark")
    tube("swing_l", [(-0.08, r + 0.04, 0.08 * k), (-0.08, r, zr)], 0.022, "dark")
    if st.get("disc"):
        bv_.disc_brake("disc", 0.07, (0, r, zf), r * 0.36)
    tube("sidestand", [(-0.1, r - 0.02, 0.05 * k), (-0.13, r - 0.05, 0.32 * k)], 0.01, "dark", 4)
    blob("guard_r", (0, r + 0.28, zr - 0.02), (0.06, 0.04, 0.16), "paint", 1)
    rbox("tail", (0, ty - 0.14, zr - 0.02), (0.1, 0.05, 0.04), "tail", 0.015)
    t = plate_text(vid).split()
    _plate("plate_r", rear_plane(zr + 0.01, ty - 0.26), 0.18, 0.1, "", ink_of(e), rows=[(" ".join(t[:2]), 0.04, 0.025),
                                                                                     (" ".join(t[2:]), 0.045, -0.024)])
    if not body_only:
        rr = 0.82 if st["rims"] == "spokes" else 0.7
        wheel("wf", (0, r, zf), r, 0.1 if not st.get("fat") else 0.11, st["rims"], rr, segs=20, blocks=14)
        wheel("wr", (0, r, zr), r, 0.11 if not st.get("fat") else 0.15, st["rims"], rr, segs=20, blocks=14)


def moped(vid, body_only):
    """Kaka Moped: step-through tube frame, flat footboard, small engine,
    long single seat, big rear rack loaded with milk cans."""
    e = roster()[vid]
    d = e["dims"]
    r = d["r"]
    zf, zr = -d["wb"] * 0.5, d["wb"] * 0.5
    bv_ = bv()
    tube("frame", [(0, 1.0, zf + 0.06), (0, 0.42, -0.25), (0, 0.4, 0.2), (0, 0.78, 0.35)], 0.035, "paint")
    profile("board", [(-0.35, 0.36), (0.15, 0.36), (0.18, 0.4), (-0.33, 0.4)], 0.32, "dark", bev=0.02)
    blob("leg_shield", (0, 0.72, -0.42), (0.17, 0.2, 0.05), "paint", 2)
    rbox("engine", (0, 0.36, 0.2), (0.18, 0.18, 0.24), "metal", 0.04)
    blob("tank", (0, 0.66, 0.28), (0.1, 0.08, 0.16), "paint", 2)
    profile("seat", [(0.12, 0.8), (0.14, 0.86), (0.6, 0.87), (0.64, 0.8)], 0.26, "seat", bev=0.04)
    # rack with milk cans
    for sx in (-1, 1):
        tube("rack%d" % sx, [(sx * 0.16, 0.78, 0.55), (sx * 0.2, 0.84, 0.95), (sx * 0.2, 0.55, 0.95), (sx * 0.12, 0.45, zr)],
             0.012, "dark", 4)
    for i in range(4):
        tube("rack_x%d" % i, [(-0.2, 0.84, 0.62 + i * 0.1), (0.2, 0.84, 0.62 + i * 0.1)], 0.01, "dark", 4)
    if not vlib.lite() or True:
        for sx in (-1, 1):
            lathe("can%d" % sx, [(0.0, 0.0), (0.12, 0.0), (0.13, 0.22), (0.08, 0.3), (0.05, 0.34), (0.0, 0.34)],
                  (sx * 0.3, 0.58, 0.8), "metal", 12, "y")
            cyl("can_lid%d" % sx, (sx * 0.3, 0.93, 0.8), 0.055, 0.03, "y", "chrome", 10)
    tube("fork", [(0, 1.0, zf + 0.06), (0, r, zf)], 0.022, "chrome", 6)
    blob("guard_f", (0, r + 0.12, zf), (0.06, 0.04, 0.18), "paint", 1)
    bv_.round_lamp("lamp", 0, 0.98, zf - 0.04, 0.06, hood=True)
    bv_.bar_controls("bar", 1.04, zf + 0.12, 0.3, 0.08, mirror_h=0.14)
    tube("exhaust", [(0.1, 0.3, 0.1), (0.14, 0.24, 0.5), (0.15, 0.3, 0.8)], 0.026, "chrome", 6)
    rbox("tail", (0, 0.6, zr + 0.02), (0.08, 0.05, 0.04), "tail", 0.01)
    t = plate_text(vid).split()
    _plate("plate_r", rear_plane(zr + 0.05, 0.5), 0.16, 0.09, "", ink_of(e), rows=[(" ".join(t[:2]), 0.035, 0.022),
                                                                                (" ".join(t[2:]), 0.04, -0.022)])
    bv_.spring("shock_r", (0.1, r + 0.05, zr - 0.05), (0.1, 0.7, 0.45), 0.02, 5)
    if not body_only:
        wheel("wf", (0, r, zf), r, 0.08, "spokes", 0.84, segs=18, blocks=12)
        wheel("wr", (0, r, zr), r, 0.09, "spokes", 0.84, segs=18, blocks=12)


def cycle(vid, body_only):
    """Black roadster cycle: diamond frame, rod brakes, chain case, sprung
    saddle, front basket and a carrier with a dabba crate."""
    e = roster()[vid]
    d = e["dims"]
    r = d["r"]
    zf, zr = -d["wb"] * 0.5, d["wb"] * 0.5
    bv_ = bv()
    head = (0, 0.95, zf + 0.12)
    seat_t = (0, 0.92, 0.15)
    bb = (0, 0.32, 0.0)
    for nm, a, b in (("top", head, seat_t), ("down", (0, 0.88, zf + 0.15), bb), ("seat", seat_t, bb),
                     ("down2", (0, 0.82, zf + 0.15), (0, 0.42, 0.02))):
        tube(nm, [a, b], 0.018, "paint", 6)
    for sx in (-1, 1):
        tube("chain_stay%d" % sx, [bb, (sx * 0.06, r, zr)], 0.012, "paint", 6)
        tube("seat_stay%d" % sx, [(0, 0.88, 0.17), (sx * 0.06, r, zr)], 0.012, "paint", 6)
        tube("fork%d" % sx, [(sx * 0.04, 0.95, zf + 0.1), (sx * 0.05, r + 0.05, zf - 0.03), (sx * 0.05, r, zf)], 0.012,
             "paint", 6)
        tube("rod%d" % sx, [(sx * 0.24, 1.08, zf + 0.22), (sx * 0.03, 1.0, zf + 0.15), (sx * 0.03, 0.9, zr - 0.2)], 0.005,
             "chrome", 4)
    tube("stem", [(0, 0.95, zf + 0.12), (0, 1.08, zf + 0.15)], 0.016, "chrome", 6)
    tube("bar", [(-0.28, 1.08, zf + 0.3), (-0.2, 1.1, zf + 0.15), (0.2, 1.1, zf + 0.15), (0.28, 1.08, zf + 0.3)], 0.012,
         "chrome", 6)
    for sx in (-1, 1):
        tube("grip%d" % sx, [(sx * 0.28, 1.08, zf + 0.3), (sx * 0.3, 1.07, zf + 0.4)], 0.018, "rubber", 6)
    profile("chaincase", [(-0.1, 0.26), (zr - 0.1, 0.28), (zr - 0.04, 0.34), (zr - 0.1, 0.4), (-0.1, 0.42), (-0.14, 0.34)],
            0.02, "paint", bev=0.0, x0=0.07)
    cyl("chainring", (0.06, 0.32, 0.0), 0.09, 0.01, "x", "metal", 14)
    for sx in (-1, 1):
        tube("crank%d" % sx, [(sx * 0.08, 0.32, 0.0), (sx * 0.1, 0.32 + sx * 0.15, sx * 0.05)], 0.01, "chrome", 4)
        rbox("pedal%d" % sx, (sx * 0.15, 0.32 + sx * 0.15, sx * 0.05), (0.09, 0.02, 0.05), "rubber", 0.005, 1)
    tube("post", [seat_t, (0, 1.0, 0.18)], 0.012, "chrome", 4)
    blob("saddle", (0, 1.04, 0.2), (0.1, 0.03, 0.13), "seat", 1)
    for sx in (-1, 1):
        bv_.spring("saddle_sp%d" % sx, (sx * 0.05, 0.99, 0.26), (sx * 0.05, 1.03, 0.26), 0.012, 3, 0.003, "chrome")
    # carrier and dabba crate, front basket
    for sx in (-1, 1):
        tube("carr%d" % sx, [(sx * 0.1, 0.92, 0.2), (sx * 0.1, 0.9, zr + 0.12), (sx * 0.06, r, zr)], 0.008, "paint", 4)
    rbox("carrier", (0, 0.9, zr - 0.05), (0.22, 0.02, 0.4), "paint", 0.004, 1)
    rbox("crate", (0, 1.03, zr - 0.05), (0.44, 0.24, 0.4), "wood", 0.02, 1)
    for i in range(3):
        cyl("tiffin%d" % i, (-0.12 + i * 0.12, 1.2, zr - 0.05), 0.05, 0.12, "y", "metal", 10)
    rbox("basket", (0, 0.92, zf - 0.08), (0.3, 0.18, 0.22), "rope", 0.02, 1)
    tube("guard_f", vlib.arc((0, r, zf), r + 0.04, 0.3, math.pi * 0.6, 8, "yz"), 0.02, "paint", 4)
    tube("guard_r", vlib.arc((0, r, zr), r + 0.04, math.pi * 0.35, math.pi * 0.95, 8, "yz"), 0.02, "paint", 4)
    bv_.round_lamp("lamp", 0, 0.88, zf - 0.04, 0.04, hood=False)
    cyl("bell", (0.16, 1.12, zf + 0.15), 0.025, 0.02, "y", "chrome", 10)
    rbox("refl", (0, 0.86, zr + 0.16), (0.06, 0.03, 0.008), "reflector", 0.0)
    if not body_only:
        for z in (zf, zr):
            wheel("w%.2f" % z, (0, r, z), r, 0.045, "spokes", 0.9, segs=24, blocks=0 or 1)


def cargo_trike(vid, body_only):
    """Teen-Pahiya: pedal tricycle, rider on a cycle front, flat wooden bed
    over two rear wheels, piled with vegetable crates and water cans."""
    e = roster()[vid]
    d = e["dims"]
    r, tr = d["r"], d["track"]
    zf, zr = -d["wb"] * 0.6, d["wb"] * 0.4
    bv_ = bv()
    tube("down", [(0, 0.95, zf + 0.12), (0, 0.32, -0.1)], 0.022, "paint", 6)
    tube("seat_t", [(0, 0.92, 0.05), (0, 0.32, -0.1)], 0.022, "paint", 6)
    tube("top", [(0, 0.95, zf + 0.12), (0, 0.9, 0.05)], 0.02, "paint", 6)
    for sx in (-1, 1):
        tube("fork%d" % sx, [(sx * 0.04, 0.95, zf + 0.1), (sx * 0.05, r, zf)], 0.012, "paint", 6)
    tube("bar", [(-0.26, 1.08, zf + 0.3), (-0.2, 1.1, zf + 0.15), (0.2, 1.1, zf + 0.15), (0.26, 1.08, zf + 0.3)], 0.012,
         "chrome", 6)
    tube("stem", [(0, 0.95, zf + 0.12), (0, 1.1, zf + 0.15)], 0.016, "chrome", 6)
    blob("saddle", (0, 1.0, 0.07), (0.1, 0.03, 0.13), "seat", 1)
    tube("post", [(0, 0.92, 0.05), (0, 0.98, 0.07)], 0.012, "chrome", 4)
    for sx in (-1, 1):
        rbox("pedal%d" % sx, (sx * 0.15, 0.32 + sx * 0.15, -0.1), (0.09, 0.02, 0.05), "rubber", 0.005, 1)
    rbox("bed_frame", (0, 0.58, zr), (tr * 2 + 0.2, 0.05, 1.1), "dark", 0.01, 1)
    tube("beam", [(0, 0.32, -0.1), (0, 0.55, zr - 0.5)], 0.02, "paint", 6)
    rbox("bed", (0, 0.62, zr), (tr * 2 + 0.24, 0.04, 1.14), "wood", 0.01, 1)
    for sx in (-1, 1):
        rbox("side%d" % sx, (sx * (tr + 0.12), 0.72, zr), (0.03, 0.18, 1.14), "wood", 0.005, 1)
    rbox("back", (0, 0.72, zr + 0.57), (tr * 2 + 0.24, 0.18, 0.03), "wood", 0.005, 1)
    for i, (x, z, m) in enumerate(((-0.25, zr - 0.25, "decal_red"), (0.22, zr - 0.25, "garland"),
                                   (-0.22, zr + 0.25, "wood"), (0.22, zr + 0.22, "decal_red"))):
        rbox("crate%d" % i, (x, 0.82, z), (0.4, 0.3, 0.42), "wood", 0.01, 1)
        for j in range(5):
            blob("veg%d%d" % (i, j), (x - 0.12 + j * 0.06, 0.99, z + (j % 2) * 0.08 - 0.04), (0.05, 0.04, 0.05), m, 0)
    cyl("water", (0, 1.15, zr), 0.12, 0.34, "y", "decal_blue", 12)
    if not body_only:
        wheel("wf", (0, r, zf), r, 0.045, "spokes", 0.9, segs=22, blocks=1)
        for x in (-tr, tr):
            wheel("wr%s" % x, (x, r, zr), r, 0.05, "spokes", 0.9, segs=22, blocks=1)


def handcart(vid, body_only):
    """Hathgaadi: long wooden bed on two tall wooden spoked wheels, shafts
    out front to push or pull, piled with sacks."""
    e = roster()[vid]
    d = e["dims"]
    r, tr = d["r"], d["track"]
    L = d["L"]
    rbox("bed", (0, r + 0.12, 0.1), (1.05, 0.06, 2.0), "wood", 0.01, 1)
    for i in range(6):
        seam("plank%d" % i, [(-0.52, r + 0.152, -0.85 + i * 0.36), (0.52, r + 0.152, -0.85 + i * 0.36)], 0.004, "dark")
    for sx in (-1, 1):
        rbox("rail%d" % sx, (sx * 0.5, r + 0.2, 0.1), (0.06, 0.1, 2.0), "wood", 0.01, 1)
        tube("shaft%d" % sx, [(sx * 0.45, r + 0.2, -0.9), (sx * 0.35, r + 0.12, -L * 0.5)], 0.03, "wood", 6)
        for k in range(3):
            tube("stake%d%d" % (sx, k), [(sx * 0.5, r + 0.2, -0.5 + k * 0.6), (sx * 0.5, r + 0.5, -0.5 + k * 0.6)], 0.02,
                 "wood", 4)
    tube("crossbar", [(-0.35, r + 0.12, -L * 0.5 + 0.05), (0.35, r + 0.12, -L * 0.5 + 0.05)], 0.025, "wood", 6)
    rbox("axle", (0, r, 0.1), (tr * 2 + 0.1, 0.06, 0.06), "metal", 0.0)
    rbox("leg", (0, r * 0.5, -0.85), (0.06, r, 0.06), "wood", 0.0)
    for i in range(5):
        blob("sack%d" % i, (-0.25 + (i % 2) * 0.5, r + 0.33 + (i // 2) * 0.12, -0.5 + i * 0.3), (0.24, 0.13, 0.3), "rope", 2)
    for sx in (-1, 1):
        c = (sx * tr, r, 0.1)
        ring("rim%d" % sx, c, r, r - 0.05, 0.08, "x", "wood", 24)
        ring("tyre%d" % sx, c, r + 0.012, r - 0.002, 0.07, "x", "metal", 24)
        cyl("hub%d" % sx, c, 0.08, 0.14, "x", "wood", 10)
        for k in range(10):
            a = math.tau * k / 10
            tube("spoke%d%d" % (sx, k), [(c[0], c[1] + 0.07 * math.cos(a), c[2] + 0.07 * math.sin(a)),
                                         (c[0], c[1] + (r - 0.04) * math.cos(a), c[2] + (r - 0.04) * math.sin(a))], 0.018,
                 "wood", 4)


def thela(vid, body_only):
    """Thela: four-wheel food stall cart with a tin roof on poles, steel
    pots and a tawa, glass jar shelf, gas lamp."""
    e = roster()[vid]
    d = e["dims"]
    r, tr = d["r"], d["track"]
    y = 0.85
    rbox("cart", (0, y - 0.2, 0), (1.0, 0.4, 1.9), "paint", 0.02, 1)
    rbox("top", (0, y + 0.02, 0), (1.04, 0.04, 1.94), "metal", 0.01, 1)
    for sx in (-1, 1):
        for sz in (-1, 1):
            tube("pole%d%d" % (sx, sz), [(sx * 0.48, y, sz * 0.9), (sx * 0.48, 2.0, sz * 0.9)], 0.018, "metal", 6)
    profile("roof", [(-1.05, 2.0), (1.05, 2.0), (1.0, 2.1), (-1.0, 2.1)], 1.2, "canopy", bev=0.01)
    rbox("tawa", (0, y + 0.06, -0.4), (0.6, 0.02, 0.6), "dark", 0.01, 1)
    for i in range(3):
        lathe("pot%d" % i, [(0.0, 0.0), (0.12, 0.0), (0.15, 0.1), (0.13, 0.2), (0.0, 0.2)], (-0.25 + i * 0.25, y + 0.04, 0.4),
              "chrome", 12, "y")
    for i in range(4):
        cyl("jar%d" % i, (-0.36 + i * 0.24, y + 0.15, 0.85), 0.07, 0.22, "y", "glass", 10)
    blob("lamp", (0.4, 1.8, -0.85), (0.06, 0.08, 0.06), "light", 1)
    tube("lamp_hook", [(0.48, 1.95, -0.88), (0.4, 1.9, -0.85), (0.4, 1.86, -0.85)], 0.006, "metal", 4)
    text("name_l", side_plane(-0.505, y - 0.2), "PAV BHAJI", 0.12, "decal_yellow", side_u(-1, 0.0), 0.0, off=0.002)
    text("name_r", side_plane(0.505, y - 0.2), "PAV BHAJI", 0.12, "decal_yellow", side_u(1, 0.0), 0.0, off=0.002)
    tube("handle", [(-0.4, y - 0.1, 0.98), (-0.4, y + 0.1, 1.15), (0.4, y + 0.1, 1.15), (0.4, y - 0.1, 0.98)], 0.02,
         "metal", 6)
    for sx in (-1, 1):
        for z in (-0.6, 0.6):
            wheel("w%d%.1f" % (sx, z), (sx * tr, r, z), r, 0.06, "steel", 0.6, segs=14, blocks=1)


def goods3w(vid, body_only):
    """Bail 3W: goods three-wheeler, auto-style nose and handlebar in a hard
    cab with doors open, open steel bed with drop sides and a tarp roll."""
    e = roster()[vid]
    d = e["dims"]
    r, tr = d["r"], d["track"]
    zf, zr = -1.35, 0.85
    bv_ = bv()
    lt = vlib.lite()
    profile("cowl", [(-1.42, 0.3), (-1.52, 0.62), (-1.4, 1.02), (-1.05, 1.12), (-0.62, 1.05), (-0.55, 0.3)], 0.8,
            "paint", bev=0.1, segs=2 if lt else 3, taper=(0.7, 0.85, 1.12))
    profile("cab_floor", [(-1.1, 0.34), (-0.5, 0.34), (-0.5, 0.46), (-1.1, 0.46)], 1.3, "dark", bev=0.02)
    cab = profile("cab", [(-1.15, 1.08), (-1.0, 1.75), (-0.42, 1.78), (-0.4, 0.46), (-0.5, 0.46), (-0.5, 1.68),
                          (-0.98, 1.66), (-1.07, 1.08)], 1.36, "paint", bev=0.03, segs=2)
    del cab
    profile("screen", [(-1.12, 1.1), (-0.99, 1.68), (-0.95, 1.68), (-1.08, 1.1)], 1.2, "glass", bev=0.0)
    rbox("roof", (0, 1.8, -0.75), (1.4, 0.05, 0.85), "paint", 0.02, 1)
    for sx in (-1, 1):
        tube("pillar%d" % sx, [(sx * 0.66, 0.5, -0.45), (sx * 0.66, 1.78, -0.45)], 0.025, "paint")
        tube("pillar_f%d" % sx, [(sx * 0.62, 1.08, -1.1), (sx * 0.66, 1.78, -0.98)], 0.025, "paint")
        bv_.wing_mirror("mirror%d" % sx, sx * 0.62, 1.35, -1.08, "dark", 0.05, 0.2)
    bv_.round_lamp("head", 0, 0.92, -1.52, 0.09, hood=False)
    text("badge_f", front_plane(-1.525, 0.74), "BAIL", 0.045, "chrome", off=0.004)
    tube("bar", [(-0.36, 1.12, -0.85), (-0.2, 1.16, -0.95), (0.2, 1.16, -0.95), (0.36, 1.12, -0.85)], 0.02, "chrome", 6)
    rbox("drv_seat", (0, 0.76, -0.62), (0.56, 0.1, 0.3), "seat", 0.04)
    rbox("drv_back", (0, 1.0, -0.47), (0.6, 0.34, 0.06), "seat", 0.025, 1)
    mirror_garland("rvm", 0, 1.62, -0.95, 0.12)
    # bed
    rbox("chassis", (0, 0.42, zr), (0.9, 0.12, 1.9), "dark", 0.02, 1)
    rbox("bed", (0, 0.58, zr + 0.05), (1.4, 0.06, 1.75), "metal", 0.01, 1)
    for sx in (-1, 1):
        rbox("dside%d" % sx, (sx * 0.7, 0.8, zr + 0.05), (0.03, 0.4, 1.75), "paint2", 0.01, 1)
        for k in range(4):
            seam("rib%d%d" % (sx, k), [(sx * 0.716, 0.62, zr - 0.7 + k * 0.45), (sx * 0.716, 0.98, zr - 0.7 + k * 0.45)],
                 0.008, "dark")
    rbox("tailgate", (0, 0.8, zr + 0.93), (1.4, 0.4, 0.03), "paint2", 0.01, 1)
    text("horn", rear_plane(zr + 0.95, 0.85), "HORN OK PLEASE", 0.06, "decal_yellow", off=0.002)
    cyl("tarp_roll", (0, 1.04, zr - 0.78), 0.08, 1.36, "x", "canopy", 10)
    for i in range(3):
        rbox("box%d" % i, (-0.35 + i * 0.35, 0.8, zr - 0.2 + (i % 2) * 0.4), (0.3, 0.38, 0.4), "wood", 0.02, 1)
    for sx in (-1, 1):
        rbox("tail%d" % sx, (sx * 0.6, 0.55, zr + 0.96), (0.1, 0.08, 0.03), "tail", 0.01)
    plates(e, -1.5, 0.45, zr + 0.97, 0.52, 0.3, 0.08, rear_rows=True)
    tube("fork", [(0, 0.98, -1.25), (0, r, zf)], 0.03, "dark")
    profile("guard", [(-1.5, 0.4), (-1.42, 0.56), (-1.12, 0.56), (-1.02, 0.4)], 0.18, "paint", bev=0.03)
    if not body_only:
        wheel("wf", (0, r, zf), r, 0.14, "steel", segs=18, blocks=12)
        for x in (-tr, tr):
            wheel("wr%s" % x, (x, r, zr), r, 0.15, "steel", segs=18, blocks=12)


# ------------------------------------------------------------- trucks

TRUCKS = {
    "bail_pickup": dict(cab="bonnet", body="bed_low", badge="BAIL PICKUP", dual=False),
    "bail_bada": dict(cab="flat", body="high_sides", badge="BAIL BADA", dual=True),
    "paani_tanker": dict(cab="flat", body="tank", badge="BAIL", dual=True),
    "hathi": dict(cab="painted", body="painted", badge="HATHI", dual=True),
    "safai_truck": dict(cab="flat", body="compactor", badge="NAGAR SAFAI", dual=True),
    "godi_trailer": dict(cab="flat", body="container", badge="GODI", dual=True),
}


def _flat_cab(name, zf, cw, ch, y0, cab_len, deco=False):
    """Forward-control truck cab: rounded box with a big split windscreen,
    doors with windows, grille band, round lamps, step, mirrors on arms."""
    bv_ = bv()
    hw = cw * 0.5
    z1 = zf + cab_len
    profile(name, [(zf + 0.05, y0), (zf, y0 + 0.5), (zf + 0.04, y0 + ch * 0.55), (zf + 0.16, y0 + ch), (z1, y0 + ch),
                   (z1, y0)], cw, "paint", bev=0.1, segs=2)
    wy0, wy1 = y0 + ch * 0.55, y0 + ch - 0.12
    profile(name + "_ws", [(zf + 0.035, wy0), (zf + 0.13, wy1), (zf + 0.1, wy1), (zf + 0.005, wy0)], cw - 0.2, "glass",
            bev=0.0)
    tube(name + "_ws_mid", [(0, wy0, zf + 0.03), (0, wy1, zf + 0.125)], 0.02, "dark", 4)
    for s in (-1, 1):
        rbox(name + "_sw%d" % s, (s * (hw + 0.004), (wy0 + wy1) * 0.5, zf + cab_len * 0.45), (0.01, wy1 - wy0 - 0.05,
                                                                                         cab_len * 0.45), "glass", 0.0)
        seam(name + "_door%d" % s, [(s * (hw + 0.002), y0 + 0.1, zf + 0.25), (s * (hw + 0.002), y0 + ch - 0.05, zf + 0.25),
                                    (s * (hw + 0.002), y0 + ch - 0.05, z1 - 0.1), (s * (hw + 0.002), y0 + 0.1, z1 - 0.1)])
        bv_.handle(name + "_hdl%d" % s, s * hw, y0 + ch * 0.45, z1 - 0.25, "chrome")
        rbox(name + "_step%d" % s, (s * (hw - 0.05), y0 - 0.18, zf + cab_len * 0.5), (0.15, 0.04, 0.4), "metal", 0.01, 1)
        tube(name + "_marm%d" % s, [(s * hw, wy1 - 0.1, zf + 0.25), (s * (hw + 0.2), wy1, zf + 0.2),
                                    (s * (hw + 0.22), wy0, zf + 0.18)], 0.015, "dark", 4)
        rbox(name + "_mirror%d" % s, (s * (hw + 0.24), (wy0 + wy1) * 0.5, zf + 0.17), (0.06, 0.32, 0.16), "dark", 0.02, 1)
        bv_.round_lamp(name + "_head%d" % s, s * (hw - 0.3), y0 + 0.35, zf - 0.01, 0.1, hood=False)
        bv_.indicator(name + "_ind%d" % s, s * (hw - 0.08), y0 + 0.35, zf + 0.01, "front", 0.1, 0.08)
    bv_.grille_slats(name + "_grille", 0, y0 + 0.42, zf - 0.005, cw * 0.38, 0.3, 5, "chrome", 0.01)
    rbox(name + "_bumper", (0, y0 - 0.05, zf - 0.02), (cw + 0.04, 0.2, 0.14), "dark", 0.03, 1)
    if deco:
        # painted truck: sun visor peak, tassels, eyes, garland band
        rbox(name + "_peak", (0, y0 + ch + 0.08, zf + 0.15), (cw + 0.1, 0.06, 0.45), "paint2", 0.02, 1)
        for i in range(9):
            x = -hw + 0.1 + i * (cw - 0.2) / 8
            tube(name + "_tas%d" % i, [(x, y0 + ch + 0.05, zf - 0.07), (x, y0 + ch - 0.12, zf - 0.08)], 0.012,
                 "decal_red" if i % 2 else "garland", 4)
        for s in (-1, 1):
            vlib.blob(name + "_eye%d" % s, (s * 0.35, y0 + ch * 0.48, zf + 0.012), (0.12, 0.06, 0.01), "decal_white", 1)
            vlib.blob(name + "_iris%d" % s, (s * 0.35, y0 + ch * 0.48, zf + 0.004), (0.04, 0.04, 0.01), "decal_dark", 1)
        rbox(name + "_band", (0, y0 + 0.66, zf + 0.012), (cw - 0.1, 0.08, 0.01), "decal_yellow", 0.0)
    # interior: dash, wheel, bench
    if not vlib.lite():
        rbox(name + "_dash", (0, wy0 - 0.08, zf + 0.25), (cw - 0.2, 0.2, 0.18), "dash", 0.03, 1)
        steering(hw - 0.5, wy0 - 0.02, zf + 0.42, 0.9, 0.22)
        bv_.seat(name + "_bench", 0, zf + cab_len - 0.4, y0 + 0.45, y0 + 0.05, w=cw - 0.3, d=0.45, back_h=0.6,
                 headrest=False, tilt=0.1)
        mirror_garland(name + "_rvm", 0, wy1 - 0.05, zf + 0.25, 0.14)
    return z1


def truck(vid, body_only):
    e = roster()[vid]
    st = TRUCKS[vid]
    d = e["dims"]
    L, W, H, wb, tr, r = d["L"], d["W"], d["H"], d["wb"], d["track"], d["r"]
    lt = vlib.lite()
    bv_ = bv()
    z0, z1 = -L * 0.5, L * 0.5
    y0 = r + 0.3                           # chassis top
    if st["cab"] == "bonnet":
        wf = z0 + 0.85
    else:
        wf = z0 + 0.75
    wr = wf + wb
    hw = W * 0.5
    rbox("chassis", (0, r + 0.12, (z0 + z1) * 0.5 + 0.2), (W * 0.55, 0.2, L - 0.6), "dark", 0.02, 1)
    if st["cab"] == "bonnet":
        # pickup: car-like bonneted cab
        cz1 = z0 + 2.3
        body = profile("cab", [(z0 + 0.05, r + 0.05), (z0, r + 0.5), (z0 + 0.08, 1.12), (z0 + 1.05, 1.18), (z0 + 1.15, 1.2),
                               (cz1, 1.2), (cz1, r + 0.05)], W, "paint", bev=0.08, segs=2)
        arch_cut(body, [(0, r, wf)], r + 0.06, 2 * W)
        bv_.hollow(body, z0 + 1.1, cz1 - 0.08, hw - 0.07, r + 0.15)
        bv_.greenhouse("cabg", [(z0 + 1.15, 1.2), (z0 + 1.65, H), (cz1 - 0.12, H), (cz1 - 0.06, 1.2)], W - 0.1, 0.9,
                       "paint", "dark", quarter=False, gutter_mat="dark", belt_mat="trim")
        for s in (-1, 1):
            bv_.round_lamp("head%d" % s, s * (hw - 0.3), 0.95, z0 + 0.03, 0.09, hood=False)
            bv_.handle("hdl%d" % s, s * hw, 1.08, z0 + 1.9, "dark")
            bv_.wing_mirror("mir%d" % s, s * (hw - 0.04), 1.3, z0 + 1.3, "dark", door=True)
        bv_.grille_slats("grille", 0, 0.92, z0 + 0.02, 0.8, 0.22, 4, "chrome", 0.01)
        rbox("bumper_f", (0, r + 0.12, z0 + 0.02), (W, 0.18, 0.14), "dark", 0.04)
        if not lt:
            bv_.dash(z0 + 1.15, z0 + 1.32, 1.24, hw - 0.08, 0.38, "dash", "classic")
            steering(0.38, 1.25, z0 + 1.45)
            bv_.seat("bench", 0, z0 + 1.9, r + 0.5, r + 0.15, w=W - 0.25, d=0.45, back_h=0.55, headrest=True, tilt=0.15)
        bed_z0 = cz1 + 0.05
    else:
        cab_len = 1.6
        _flat_cab("cab", z0 + 0.02, W - 0.08, H * 0.62 if st["body"] != "container" else 2.3, y0, cab_len,
                  deco=st["cab"] == "painted")
        bed_z0 = z0 + cab_len + 0.12
    # ---- rear body
    b = st["body"]
    bl = z1 - bed_z0
    bz = (bed_z0 + z1) * 0.5
    if b == "bed_low":
        rbox("bed", (0, y0 - 0.12, bz), (W, 0.06, bl), "metal", 0.01, 1)
        for s in (-1, 1):
            rbox("side%d" % s, (s * (hw - 0.02), y0 + 0.13, bz), (0.04, 0.44, bl), "paint", 0.01, 1)
            for k in range(4):
                seam("rib%d%d" % (s, k), [(s * hw, y0 - 0.05, bed_z0 + 0.3 + k * bl / 4), (s * hw, y0 + 0.33, bed_z0 + 0.3
                                                                                           + k * bl / 4)], 0.01, "dark")
        rbox("tailgate", (0, y0 + 0.13, z1 - 0.02), (W, 0.44, 0.04), "paint", 0.01, 1)
        for i in range(4):
            rbox("crate%d" % i, (-0.4 + (i % 2) * 0.8, y0 + 0.18, bed_z0 + 0.5 + (i // 2) * 0.8), (0.6, 0.5, 0.6), "wood",
                 0.02, 1)
    elif b == "high_sides":
        rbox("bed", (0, y0 + 0.02, bz), (W, 0.08, bl), "wood", 0.01, 1)
        for s in (-1, 1):
            profile("side%d" % s, [(bed_z0, y0), (z1, y0), (z1, y0 + 1.0), (bed_z0, y0 + 1.0)], 0.05, "paint2", bev=0.0,
                    x0=s * (hw - 0.03))
            for k in range(5):
                seam("plank%d%d" % (s, k), [(s * hw, y0 + 0.15 + k * 0.18, bed_z0), (s * hw, y0 + 0.15 + k * 0.18, z1)], 0.006,
                     "dark")
        rbox("front_w", (0, y0 + 0.6, bed_z0 + 0.03), (W, 1.2, 0.06), "paint2", 0.01, 1)
        rbox("tailgate", (0, y0 + 0.5, z1 - 0.03), (W, 1.0, 0.06), "paint2", 0.01, 1)
        profile("tarp", [(bed_z0 + 0.05, y0 + 0.95), (bed_z0 + 0.1, H - 0.1), (bed_z0 + 0.3, H), (z1 - 0.3, H), (z1 - 0.05, H - 0.1),
                         (z1 - 0.05, y0 + 0.95)], W - 0.1, "canopy", bev=0.12, segs=2)
        for k in range(6):
            zz = bed_z0 + 0.3 + k * (bl - 0.6) / 5
            seam("rope%d" % k, [(-hw + 0.04, y0 + 0.95, zz), (-hw + 0.04, H - 0.1, zz), (hw - 0.04, H - 0.1, zz),
                                (hw - 0.04, y0 + 0.95, zz)], 0.01, "rope")
        text("horn", rear_plane(z1 + 0.002, y0 + 0.5), "HORN OK PLEASE", 0.12, "decal_yellow", off=0.002)
    elif b == "tank":
        tz0, tz1 = bed_z0 + 0.1, z1 - 0.15
        lathe("tank", [(0.0, 0.0), (0.82, 0.0), (0.9, 0.06), (0.9, tz1 - tz0 - 0.06), (0.82, tz1 - tz0), (0.0, tz1 - tz0)],
              (0, y0 + 0.92, tz0), "paint2", 20 if lt else 28, "z")
        for k in range(3):
            tube("band%d" % k, vlib.arc((0, y0 + 0.92, tz0 + 0.6 + k * (tz1 - tz0 - 1.2) / 2), 0.92, 0, math.tau, 20, "xy"),
                 0.02, "paint", 4)
            rbox("saddle%d" % k, (0, y0 + 0.12, tz0 + 0.6 + k * (tz1 - tz0 - 1.2) / 2), (1.5, 0.2, 0.12), "dark", 0.01, 1)
        cyl("manhole", (0, y0 + 1.84, tz0 + 1.0), 0.22, 0.1, "y", "metal", 14)
        for s in (-1, 1):
            text("water%d" % s, side_plane(s * 0.93, y0 + 0.95), "DRINKING WATER", 0.18, "decal_white", side_u(s, (tz0 + tz1) * 0.5),
                 0.0, off=0.002)
            text("water_mr%d" % s, side_plane(s * 0.93, y0 + 0.65), "PINE KA PAANI", 0.11, "decal_white",
                 side_u(s, (tz0 + tz1) * 0.5), 0.0, off=0.002)
        for k in range(7):
            tube("ladder%d" % k, [(0.45, y0 + 0.3 + k * 0.22, z1 - 0.12), (0.75, y0 + 0.3 + k * 0.22, z1 - 0.12)], 0.012, "metal", 4)
        cyl("valve", (0, y0 + 0.3, z1 - 0.05), 0.08, 0.2, "z", "metal", 10)
        blob("drip", (0, y0 + 0.12, z1 - 0.02), (0.03, 0.05, 0.03), "glass", 1)
    elif b == "painted":
        rbox("bed", (0, y0 + 0.02, bz), (W, 0.1, bl), "wood", 0.01, 1)
        for s in (-1, 1):
            profile("side%d" % s, [(bed_z0, y0), (z1, y0), (z1, y0 + 1.55), (bed_z0, y0 + 1.55)], 0.06, "wood", bev=0.0,
                    x0=s * (hw - 0.03))
            for k in range(6):
                seam("plank%d%d" % (s, k), [(s * (hw + 0.002), y0 + 0.1 + k * 0.2, bed_z0), (s * (hw + 0.002), y0 + 0.1 + k * 0.2, z1)],
                     0.006, "dark")
            # painted panels: flowers, a band of colour, the invented carrier's name
            for k in range(4):
                zz = bed_z0 + 0.5 + k * (bl - 1.0) / 3
                rbox("panel%d%d" % (s, k), (s * (hw + 0.004), y0 + 0.75, zz), (0.006, 0.55, 0.7),
                     ["decal_red", "decal_blue", "decal_yellow", "garland"][k], 0.0)
                vlib.blob("flower%d%d" % (s, k), (s * (hw + 0.01), y0 + 0.75, zz), (0.01, 0.15, 0.15), "decal_white", 1)
            text("owner%d" % s, side_plane(s * (hw + 0.012), y0 + 0.3), "JAI MAHARASHTRA ROADWAYS", 0.11, "decal_yellow",
                 side_u(s, bz), 0.0, off=0.002)
            rbox("top_rail%d" % s, (s * (hw - 0.02), y0 + 1.6, bz), (0.08, 0.08, bl), "paint2", 0.01, 1)
        rbox("front_w", (0, y0 + 1.05, bed_z0 + 0.03), (W, 2.1, 0.08), "wood", 0.01, 1)
        rbox("tailgate", (0, y0 + 0.77, z1 - 0.03), (W, 1.55, 0.06), "wood", 0.01, 1)
        rbox("tg_paint", (0, y0 + 0.62, z1 + 0.003), (W - 0.2, 1.0, 0.004), "paint2", 0.0)
        text("horn", rear_plane(z1 + 0.008, y0 + 0.95), "HORN OK PLEASE", 0.14, "decal_red", off=0.002)
        text("dipper", rear_plane(z1 + 0.008, y0 + 0.6), "USE DIPPER AT NIGHT", 0.08, "decal_dark", off=0.002)
        text("ok", rear_plane(z1 + 0.008, y0 + 0.32), "OK TATA BYE BYE", 0.07, "decal_blue", off=0.002)
        vlib.blob("pot", (0, y0 - 0.15, z1 + 0.05), (0.1, 0.12, 0.1), "decal_dark", 1)     # nazar pot
        tube("pot_tie", [(0, y0 - 0.03, z1 + 0.05), (0, y0 + 0.05, z1 + 0.02)], 0.005, "rope", 4)
        if not lt:
            for k in range(5):
                rbox("sack%d" % k, (-0.6 + k * 0.3, y0 + 1.75, bed_z0 + 0.8 + (k % 2) * 1.2), (0.5, 0.35, 0.9), "rope", 0.08, 2)
            profile("tarp", [(bed_z0 + 0.1, y0 + 1.6), (bed_z0 + 0.2, y0 + 2.15), (z1 - 0.3, y0 + 2.15), (z1 - 0.1, y0 + 1.6)],
                    W - 0.1, "canopy", bev=0.15, segs=2)
    elif b == "compactor":
        profile("box", [(bed_z0, y0), (z1 - 0.9, y0), (z1 - 0.8, H - 0.2), (bed_z0 + 0.1, H), (bed_z0, H - 0.1)], W - 0.06,
                "paint", bev=0.12, segs=2)
        profile("hopper", [(z1 - 0.95, y0 - 0.25), (z1 + 0.02, y0 - 0.1), (z1 + 0.05, H - 0.5), (z1 - 0.8, H - 0.15)],
                W - 0.02, "paint2", bev=0.08, segs=2)
        rbox("mouth", (0, y0 + 0.3, z1 + 0.02), (W - 0.4, 0.5, 0.05), "seam", 0.02, 1)
        for s in (-1, 1):
            text("bmc%d" % s, side_plane(s * (hw - 0.02), y0 + 1.1), "NAGAR SAFAI", 0.22, "decal_white", side_u(s, bz - 0.4),
                 0.0, off=0.003)
            text("clean%d" % s, side_plane(s * (hw - 0.02), y0 + 0.65), "SWACHH MUMBAI", 0.13, "decal_yellow",
                 side_u(s, bz - 0.4), 0.0, off=0.003)
            tube("ram%d" % s, [(s * (hw - 0.2), y0 + 0.2, z1 - 0.9), (s * (hw - 0.2), H - 0.4, z1 - 0.6)], 0.05, "metal", 8)
        for k in range(3):
            blob("trash%d" % k, (-0.4 + k * 0.4, y0 + 0.2, z1 + 0.1), (0.15, 0.1, 0.12), ["garland", "decal_blue", "rope"][k], 1)
    elif b == "container":
        rbox("fifth", (0, y0 + 0.05, wf + 3.3), (1.0, 0.1, 0.8), "metal", 0.01, 1)
        cz0 = z1 - 0.15 - 6.06
        rbox("gooseneck", (0, y0 + 0.12, (bed_z0 + cz0) * 0.5 + 0.3), (W * 0.5, 0.16, cz0 - bed_z0 + 0.6), "dark", 0.01, 1)
        cl = 6.06
        cz = cz0 + cl * 0.5
        rbox("trailer", (0, y0 + 0.08, cz), (W - 0.1, 0.2, cl), "dark", 0.01, 1)
        rbox("box", (0, y0 + 0.18 + 1.3, cz), (2.44, 2.59, cl), "paint2", 0.02, 1)
        for s in (-1, 1):
            for k in range(28 if not lt else 14):
                zz = cz0 + 0.15 + k * (cl - 0.3) / (27 if not lt else 13)
                seam("rib%d%d" % (s, k), [(s * 1.225, y0 + 0.3, zz), (s * 1.225, y0 + 2.4, zz)], 0.012, "paint2")
            text("line%d" % s, side_plane(s * 1.235, y0 + 2.0), "SAAT SAMUNDAR LINES", 0.2, "decal_white", side_u(s, cz), 0.0,
                 off=0.002)
            text("cno%d" % s, side_plane(s * 1.235, y0 + 1.6), "SSLU 204417 2", 0.1, "decal_white", side_u(s, cz + 2.2), 0.0,
                 off=0.002)
        for s in (-1, 1):
            for k in range(2):
                tube("bar%d%d" % (s, k), [(s * 0.35 + k * s * 0.5, y0 + 0.3, cz0 + cl + 0.01), (s * 0.35 + k * s * 0.5, y0 + 2.5,
                                                                                             cz0 + cl + 0.01)], 0.02, "metal", 4)
    # ---- rear: lamps, plate, flaps, guard
    for s in (-1, 1):
        rbox("tail%d" % s, (s * (hw - 0.2), y0 - 0.15, z1 + 0.01), (0.18, 0.12, 0.04), "tail", 0.01, 1)
        bv_.indicator("ind_r%d" % s, s * (hw - 0.42), y0 - 0.15, z1 + 0.02, "back", 0.12, 0.08)
        bv_.mud_flap("flap%d" % s, s * (hw - 0.3), wr + r + 0.25, r + 0.25, 0.4, 0.38)
        if st["cab"] == "painted" and not lt:
            for k in range(3):
                tube("ftas%d%d" % (s, k), [(s * (hw - 0.42) + k * 0.12, r - 0.12, wr + r + 0.26),
                                           (s * (hw - 0.42) + k * 0.12, r - 0.3, wr + r + 0.27)], 0.01, "decal_red", 4)
        bv_.mud_flap("flap_f%d" % s, s * (hw - 0.25), wf + r + 0.15, r + 0.3, 0.34, 0.3)
        rbox("guard_r%d" % s, (s * (hw - 0.28), r * 2 + 0.06, wr), (0.42, 0.04, r * 2.4), "dark", 0.01, 1)
    rbox("underrun", (0, r + 0.0, z1 - 0.05), (W - 0.3, 0.1, 0.08), "decal_red", 0.01, 1)
    plates(e, z0 - 0.06, r + 0.22, z1 + 0.02, y0 - 0.05, 0.5, 0.12, rear_rows=st["body"] in ("bed_low", "tank"))
    text("badge", front_plane(z0 + 0.0, y0 + 0.72), st["badge"].split()[0], 0.08, "chrome", off=0.01)
    bv_.exhaust("exhaust", hw - 0.2, r - 0.05, wf + 1.2, 0.3, 0.04)
    if not body_only:
        segs, blocks = (18, 14)
        axles = [wf, wr]
        if vid == "godi_trailer":
            axles = [wf, wf + 3.4, z1 - 1.8, z1 - 0.8]
        for i, z in enumerate(axles):
            for s in (-1, 1):
                if st["dual"] and i > 0:
                    for dx in (-0.14, 0.14):
                        wheel("w%d%d%.2f" % (i, s, dx), (s * (tr - 0.1) + dx, r, z), r, 0.24, "steel", segs=segs, blocks=blocks)
                else:
                    wheel("w%d%d" % (i, s), (s * tr, r, z), r, 0.26, "steel", segs=segs, blocks=blocks)


# ------------------------------------------------------------- buses

BUSES = {
    "sbt_single": dict(ac=False, label="SAAT BET TRANSPORT", fleet="SBT 2231", route="66", dest="66  COLABA"),
    "sbt_thanda": dict(ac=True, label="SAAT BET TRANSPORT", fleet="SBT E 0417", route="A 123", dest="A123  NARIMAN PT"),
}


def bus_single(vid, body_only):
    """Single-decker city bus: hollow saloon seen through the window band,
    two kerb-side folding doors, route and destination boards, a roof AC pod
    and smooth sides on the electric AC bus."""
    e = roster()[vid]
    st = BUSES[vid]
    d = e["dims"]
    L, W, H, r = d["L"], d["W"], d["H"], d["r"]
    hw = W * 0.5
    z0, z1 = -L * 0.5, L * 0.5
    lt = vlib.lite()
    bv_ = bv()
    floor = 0.42 if st["ac"] else 0.75
    body = profile("body", [(z0 + 0.05, 0.3), (z0, 1.6), (z0 + 0.12, H - 0.05), (z0 + 0.35, H), (z1 - 0.3, H), (z1, H - 0.1),
                            (z1 + 0.02, 0.3)], W, "paint", bev=0.16, segs=2)
    wf, wr = z0 + 2.4, z0 + 2.4 + d["wb"]
    arch_cut(body, [(0, r, wf), (0, r, wr)], r + 0.08, 2 * W)
    boolean(body, rbox("saloon", (0, (floor + H - 0.15) * 0.5, 0), (W - 0.14, H - 0.15 - floor, L - 0.4), "interior", 0.0))
    y0w, y1w = floor + 0.85, H - 0.35
    boolean(body, rbox("wcut", (0, (y0w + y1w) * 0.5, 0.2), (W + 0.2, y1w - y0w, L - 1.6), "interior", 0.0))
    boolean(body, rbox("wcut_f", (0, (floor + 0.3 + y1w) * 0.5, z0), (W - 0.3, y1w - floor - 0.3 + 0.1, 0.6), "interior", 0.0))
    profile("band", [(z0 + 0.02, floor + 0.3), (z0 + 0.12, y1w + 0.1), (z1 - 0.1, y1w + 0.1), (z1 - 0.06, y0w),
                     (z0 + 0.8, y0w), (z0 + 0.8, floor + 0.3)], W - 0.02, "glass", bev=0.1, segs=2)
    for s in (-1, 1):
        x = s * (hw - 0.005)
        zz = z0 + 0.9
        step = 1.15 if not st["ac"] else 1.5
        while zz < z1 - 0.6:
            tube("pil%d%.1f" % (s, zz), [(x, y0w, zz), (x, y1w, zz)], 0.04, "paint" if not st["ac"] else "dark", 4)
            zz += step
        tube("wrail%d" % s, [(x, y0w + 0.02, z0 + 0.8), (x, y0w + 0.02, z1 - 0.2)], 0.02, "chrome" if not st["ac"] else "dark", 4)
        if not st["ac"]:
            profile("stripe%d" % s, [(z0 + 0.2, y0w - 0.25), (z1 - 0.1, y0w - 0.25), (z1 - 0.1, y0w - 0.12),
                                     (z0 + 0.2, y0w - 0.12)], 0.02, "paint2", bev=0.0, x0=s * hw)
        text("oper%d" % s, side_plane(s * (hw + 0.012), y0w - 0.42), st["label"], 0.14, "decal_white" if not st["ac"]
             else "decal_red", side_u(s, 0.3), 0.0, off=0.002)
        text("fleet%d" % s, side_plane(s * (hw + 0.012), 0.65), st["fleet"], 0.1, "decal_white" if not st["ac"] else "decal_dark",
             side_u(s, z1 - 1.6), 0.0, off=0.002)
        rbox("route_s%d" % s, (s * (hw + 0.004), y0w + 0.3, z0 + 1.6 if s < 0 else z0 + 1.6), (0.01, 0.26, 0.6), "light", 0.0)
        tube("mir_arm%d" % s, [(s * hw, y1w, z0 + 0.1), (s * (hw + 0.25), y1w + 0.05, z0 - 0.05), (s * (hw + 0.25), y1w - 0.2,
                                                                                               z0 - 0.15)], 0.018, "dark", 4)
        rbox("mirror%d" % s, (s * (hw + 0.25), y1w - 0.35, z0 - 0.15), (0.16, 0.34, 0.05), "dark", 0.02, 1)
    if st["ac"]:
        profile("ac_pod", [(-2.0, H), (-1.85, H + 0.25), (1.6, H + 0.25), (1.8, H)], W - 0.5, "paint", bev=0.08, segs=2)
        for s in (-1, 1):
            profile("green%d" % s, [(z0 + 0.3, 0.45), (z1 - 0.2, 0.45), (z1 - 0.2, 0.58), (z0 + 0.3, 0.58)], 0.02,
                    "decal_blue", bev=0.0, x0=s * (hw + 0.003))
        text("ev", rear_plane(z1 + 0.02, 1.0), "ELECTRIC", 0.14, "decal_blue", off=0.002)
    else:
        bv_.grille_slats("eng", 0, 0.95, z1 + 0.01, 1.5, 0.44, 8, "dark", 0.014, face="back")
        bv_.exhaust("exhaust", -hw + 0.3, 0.3, z1 - 0.2, 0.2, 0.05)
    # kerb-side doors on the left
    for zc in (z0 + 1.0, 1.2):
        boolean(body, rbox("dcut%.1f" % zc, (-hw, (floor + y1w) * 0.5, zc), (0.4, y1w - floor + 0.1, 1.1), "interior", 0.0))
        for k, (za, zb) in enumerate(((zc - 0.54, zc - 0.01), (zc + 0.01, zc + 0.54))):
            rbox("door%.1f%d" % (zc, k), (-hw + 0.03, (floor + y1w) * 0.5, (za + zb) * 0.5), (0.03, y1w - floor, zb - za), "glass", 0.0)
            tube("door_f%.1f%d" % (zc, k), [(-hw + 0.01, floor, za), (-hw + 0.01, y1w, za), (-hw + 0.01, y1w, zb),
                                            (-hw + 0.01, floor, zb)], 0.02, "dark", 4, cyclic=True)
        tube("pole%.1f" % zc, [(-hw + 0.25, floor, zc), (-hw + 0.25, H - 0.2, zc)], 0.022, "chrome", 6)
    # inside
    rbox("floor", (0, floor, 0), (W - 0.16, 0.04, L - 0.5), "dark", 0.0)
    rbox("ceil", (0, H - 0.17, 0), (W - 0.16, 0.04, L - 0.5), "interior", 0.0)
    for k in range(9 if not lt else 7):
        z = z0 + 2.2 + k * (L - 3.4) / (8 if not lt else 6)
        for s in (-1, 1):
            if s < 0 and abs(z - 1.2) < 0.7:
                continue
            rbox("st%d%d" % (k, s), (s * 0.62, floor + 0.45, z), (0.86, 0.1, 0.42), "seat", 0.0)
            rbox("sb%d%d" % (k, s), (s * 0.62, floor + 0.8, z + 0.2), (0.86, 0.62, 0.07), "seat", 0.0)
    for s in (-1, 1):
        tube("rail%d" % s, [(s * 0.3, H - 0.4, z0 + 0.6), (s * 0.3, H - 0.4, z1 - 0.4)], 0.016, "chrome", 4)
    # front
    rbox("dest", (0, y1w + 0.16, z0 + 0.06), (1.8, 0.26, 0.04), "light", 0.02)
    text("dest_t", front_plane(z0 + 0.035, y1w + 0.16), st["dest"], 0.13, "decal_dark" if not st["ac"] else "decal_red", off=0.002)
    for s in (-1, 1):
        bv_.round_lamp("head%d" % s, s * 0.9, 0.75, z0 + 0.0, 0.12, hood=False) if not st["ac"] else \
            rbox("head%d" % s, (s * 0.9, 0.75, z0 + 0.02), (0.36, 0.1, 0.04), "light", 0.02, 1)
        rbox("tail%d" % s, (s * 1.0, 1.0, z1 + 0.0), (0.2, 0.36, 0.05), "tail", 0.03)
    bv_.wipers(floor + 0.35, z0 + 0.03, (0.9, -0.1), 0.7, 0.0)
    rbox("bumper_f", (0, 0.45, z0 + 0.0), (W - 0.1, 0.22, 0.12), "dark", 0.06)
    rbox("bumper_r", (0, 0.42, z1 + 0.0), (W - 0.1, 0.2, 0.12), "dark", 0.06)
    plates(e, z0 - 0.06, 0.45, z1 + 0.06, 0.64, 0.5, 0.12)
    text("badge_f", front_plane(z0 + 0.0, 1.1), "SBT", 0.14, "decal_yellow" if not st["ac"] else "decal_red", off=0.004)
    rbox("route_r", (0, H - 0.5, z1 + 0.0), (0.6, 0.3, 0.04), "light", 0.01)
    text("route_rt", rear_plane(z1 + 0.025, H - 0.5), st["route"], 0.18, "decal_dark", off=0.002)
    if not body_only:
        for z in (wf, wr):
            for s in (-1, 1):
                wheel("w%.1f%d" % (z, s), (s * d["track"], r, z), r, 0.32, "steel", segs=20, blocks=14)


# ------------------------------------------------------------- seats

def seat_of(vid):
    """Driver's hip point in model space (origin on the ground), matching
    the seats the builders above place: Vehicle and the traffic drivers sit
    people here."""
    e = roster()[vid]
    d = e["dims"]
    L, r = d["L"], d["r"]
    if vid in STYLE:
        sh = SHAPES[STYLE[vid]["shape"]]
        ys = r * 0.86 + sh["lift"]
        small = STYLE[vid]["shape"] in ("tiny", "sedan", "longsedan", "luxsedan", "oldsedan")
        za = -L * 0.5 + sh["bon"]
        return [0.36, round(ys + 0.08 + (0.2 if small else 0.24) + 0.05, 3), round(za + 0.6, 3)]
    if vid in SCOOTERS:
        k = d["wb"] / 1.24
        return [0.0, 0.84 + (0.03 if SCOOTERS[vid].get("big_seat") else 0.0), round(0.18 * k, 3)]
    if vid in BIKES:
        k = d["wb"] / 1.4
        ty = r + 0.56 * (r / 0.3)
        z = {"split": 0.1, "sprung": 0.05}.get(BIKES[vid]["seat"], 0.2)
        return [0.0, round(ty + 0.02, 3), round(z * k, 3)]
    if vid in TRUCKS:
        y0 = r + 0.3
        if TRUCKS[vid]["cab"] == "bonnet":
            return [0.38, round(r + 0.57, 3), round(-L * 0.5 + 1.85, 3)]
        return [round(d["W"] * 0.5 - 0.54, 3), round(y0 + 0.52, 3), round(-L * 0.5 + 1.2, 3)]
    return {"kaka_moped": [0.0, 0.89, 0.35], "cycle": [0.0, 1.06, 0.2], "cargo_trike": [0.0, 1.02, 0.07],
            "bail_3w": [0.0, 0.83, -0.62], "handcart": [0.0, 0.0, -1.7], "thela": [0.0, 0.0, 1.35]}.get(vid, [0.36, 0.6, 0.0])


# ------------------------------------------------------------- table

def _builders():
    """Roster id -> builder(vid, body_only)."""
    out = {}
    for vid in STYLE:
        out[vid] = car
    for vid in SCOOTERS:
        out[vid] = scooter_v
    for vid in BIKES:
        if vid != "motorbike":
            out[vid] = bike_v
    out.update({"kaka_moped": moped, "cycle": cycle, "cargo_trike": cargo_trike, "handcart": handcart, "thela": thela,
                "bail_3w": goods3w})
    for vid in TRUCKS:
        out[vid] = truck
    for vid in BUSES:
        out[vid] = bus_single
    return out


def builds():
    """Model name -> build function: '<id>' is the traffic model (lite,
    wheels in), '<id>_body' the drivable body (full interior, no wheels:
    Vehicle spins its own)."""
    out = {}
    for vid, fn in _builders().items():
        e = roster()[vid]
        out[vid] = (lambda f, v: lambda: f(v, False))(fn, vid)
        if e.get("drivable", True):
            out[vid + "_body"] = (lambda f, v: lambda: f(v, True))(fn, vid)
    return out


def lite_kinds():
    return set(_builders().keys())
