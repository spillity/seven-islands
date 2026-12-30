"""Gameplay one-shots: crashes, skids, doors, horns, footsteps, punches, UI,
phone, money, police whistle and dhol/tasha.  All original synthesis
(modal resonators, shaped noise, FM) -- see synth.py.

    python3 tools/audio/sfx/gen_sfx.py
"""
import numpy as np

import synth as S

SR = 22050
D = S.SFX_DIR
R = np.random.default_rng(2026)


def N(sec):
    return int(sec * SR)


def burst(n, decay, lo, hi, attack=0.0005):
    return S.bp(S.white(n, R) * S.env_exp(n, SR, decay, attack), lo, hi, SR)


def metal_hit(n, base, spread=6, decay=0.15, bright=1.0):
    """Inharmonic sheet-metal impact."""
    fr = base * np.sort(R.uniform(1, spread, 9)) * R.uniform(0.97, 1.03, 9)
    dc = decay * R.uniform(0.3, 1.0, 9) / (fr / base) ** 0.3
    am = R.uniform(0.3, 1, 9) * (fr / base) ** (-0.3 * (2 - bright))
    y = S.modal(n, SR, fr, dc, am, R)
    return y + burst(n, 0.004, 800, 8000) * 0.6


def thump(n, f0=90, f1=45, decay=0.08):
    t = S.secs(n, SR)
    f = f1 + (f0 - f1) * np.exp(-t / 0.03)
    return np.sin(S.phase_from_freq(f, SR)) * S.env_exp(n, SR, decay, 0.001)


def glass(n, count=30, t0=0.0, spread=0.35):
    y = np.zeros(n)
    for _ in range(count):
        k = N(0.12)
        fr = R.uniform(2500, 9000, 3)
        s = S.modal(k, SR, fr, R.uniform(0.01, 0.05, 3), R.uniform(0.3, 1, 3), R)
        S.place(y, s * R.uniform(0.2, 1), (t0 + R.exponential(spread / 3)) * SR)
    y += S.hp(S.white(n, R), 3000, SR) * S.env_exp(n, SR, 0.08) * 0.3 * (S.secs(n, SR) >= t0)
    return y


def street_ir():
    return S.make_ir(SR, 0.6, R, predelay=0.004, damp_hz=3500, early=8, size=1.5)


IR_ST = None


def street(y, wet=0.18):
    return S.wet_dry(y, IR_ST, wet)[: len(y) + N(0.4)]


# ------------------------------------------------------------------ vehicles
def tyre_skid():
    n = N(1.0)
    t = S.secs(n, SR)
    y = np.zeros(n)
    # stick-slip squeal: a few wobbling partials, loop-safe
    for f0, a in [(1150, 1), (1720, .6), (2450, .35), (3300, .2)]:
        f = f0 * (1 + 0.03 * S.smooth_rand(n, SR, 9, R) + 0.01 * S.smooth_rand(n, SR, 40, R))
        am = 0.6 + 0.4 * S.smooth_rand(n, SR, 15, R)
        y += a * np.sin(S.phase_from_freq(f, SR, loop=True)) * am
    rub = S.bp(S.white(n, R), 600, 4500, SR, circular=True) * (0.7 + 0.3 * S.smooth_rand(n, SR, 20, R))
    road = S.lp(S.white(n, R), 300, SR, circular=True) * 2
    y = S.softclip(y * 0.6 + rub * 0.25 + road * 0.15, 1.5)
    S.save(D, "tyre_skid", y, SR, -15, loop=True)


def crash(heavy):
    n = N(2.2 if heavy else 1.3)
    y = np.zeros(n)
    y += thump(n, 110 if heavy else 150, 40 if heavy else 70, 0.15 if heavy else 0.07) * (2.0 if heavy else 1.0)
    y += burst(n, 0.03 if heavy else 0.015, 100, 7000) * 1.5
    hits = 14 if heavy else 5
    for i in range(hits):
        k = N(0.6)
        h = metal_hit(k, R.uniform(180, 600) if heavy else R.uniform(400, 1200), decay=0.25 if heavy else 0.12)
        S.place(y, h * R.uniform(0.3, 1.0) * (1 if i < 3 else 0.5), R.exponential(0.12 if heavy else 0.05) * SR)
    # crumple: granular crackle
    k = N(0.5 if heavy else 0.25)
    cr = S.bp(S.white(k, R), 500, 6000, SR) * (R.random(k) < 0.03) * 8
    cr = S.lp(cr, 5000, SR) * S.env_exp(k, SR, 0.15 if heavy else 0.06)
    S.place(y, cr, N(0.01))
    y += glass(n, 40 if heavy else 12, 0.02, 0.5 if heavy else 0.25) * (0.7 if heavy else 0.4)
    # debris bits settling
    for _ in range(12 if heavy else 4):
        k = N(0.1)
        b = S.modal(k, SR, R.uniform(900, 4000, 2), [0.02, 0.01], [1, .5], R)
        S.place(y, b * R.uniform(0.05, 0.2), R.uniform(0.3, 1.6 if heavy else 0.9) * SR)
    y = street(S.softclip(y * 0.6, 1.5), 0.22)
    S.save(D, "crash_heavy" if heavy else "crash_light", y, SR, -12, fout=0.1)


def crash_metal_scrape():
    n = N(1.5)
    y = np.zeros(n)
    rub = S.bp(S.white(n, R), 900, 7000, SR, circular=True)
    am = 0.5 + 0.5 * np.abs(S.smooth_rand(n, SR, 25, R))
    y += rub * am * 0.5
    # grinding resonances excited by the rub
    for f in R.uniform(700, 4500, 6):
        y += S.reson(rub * am, f, 40, SR, circular=True) * 3
    # stick-slip screech partial
    f = 2300 * (1 + 0.04 * S.smooth_rand(n, SR, 6, R))
    y += np.sin(S.phase_from_freq(f, SR, loop=True)) * (0.3 + 0.3 * S.smooth_rand(n, SR, 8, R)).clip(0) * 0.4
    # sparks / ticks
    imp = (R.random(n) < 0.004) * R.uniform(0.3, 1, n)
    y += S.conv_circ(imp, S.modal(N(0.02), SR, [5200, 7400], [0.003, 0.002], [1, .5], R)) * 0.6
    S.save(D, "crash_metal_scrape", S.softclip(y, 1.2), SR, -15, loop=True)


def bike_fall():
    n = N(1.6)
    y = thump(n, 120, 55, 0.09) * 1.2 + burst(n, 0.02, 150, 4000)
    for i in range(6):
        k = N(0.5)
        S.place(y, metal_hit(k, R.uniform(350, 900), decay=0.12) * R.uniform(0.3, 0.9), (0.01 + i * R.uniform(0.04, 0.1)) * SR)
    # short slide
    k = N(0.5)
    sl = S.bp(S.white(k, R), 800, 5000, SR) * np.exp(-S.secs(k, SR) / 0.2)
    S.place(y, sl * 0.4, N(0.12))
    # mirror / plastic bits
    for _ in range(5):
        S.place(y, S.modal(N(0.08), SR, R.uniform(1500, 5000, 2), [0.015, 0.01], [1, .6], R) * 0.2, R.uniform(0.2, 1.0) * SR)
    S.save(D, "bike_fall", street(y, 0.15), SR, -13, fout=0.08)


def door(open_):
    n = N(0.9)
    y = np.zeros(n)
    latch = S.modal(N(0.06), SR, [1800, 2900, 4300, 6200], [0.01, 0.008, 0.005, 0.003], [1, .8, .6, .4], R)
    latch += burst(N(0.06), 0.003, 1500, 8000) * 0.5
    if open_:
        S.place(y, latch * 0.8, N(0.02))
        S.place(y, latch * 0.4, N(0.07))
        # hinge creak: scraped resonance, rising slightly
        k = N(0.45)
        t = S.secs(k, SR)
        pulses = (np.sin(2 * np.pi * (38 + 10 * t) * t) > 0.92).astype(float)
        cr = S.conv(pulses, S.modal(N(0.03), SR, [620, 1150, 1730], [0.006, 0.005, 0.004], [1, .7, .5], R))[:k]
        cr *= np.sin(np.pi * t / t[-1]) ** 0.5
        S.place(y, cr * 0.25, N(0.12))
        S.place(y, burst(N(0.3), 0.08, 150, 900) * 0.2, N(0.1))  # door swing air/seal
    else:
        th = thump(N(0.4), 150, 70, 0.05) * 0.8 + S.modal(N(0.4), SR, [110, 240, 410, 760, 1180], [0.07, 0.05, 0.035, 0.02, 0.012], [.6, .8, .9, .6, .4], R) * 0.9
        th += burst(N(0.4), 0.01, 200, 3000) * 0.5
        S.place(y, th, N(0.01))
        S.place(y, latch * 0.7, N(0.018))
        rattle = S.modal(N(0.2), SR, [1300, 2600], [0.03, 0.02], [1, .5], R)
        S.place(y, rattle * 0.1, N(0.05))
    y = S.wet_dry(y, S.make_ir(SR, 0.25, R, damp_hz=3000), 0.1)
    S.save(D, "door_open" if open_ else "door_close", y, SR, -14, fout=0.05)


def bulb_horn():
    """Rubber bulb + brass reed: nasal reed tone, slight downward bend, two squeezes."""
    n = N(0.85)
    y = np.zeros(n)
    for t0, dur, f0 in [(0.0, 0.26, 392), (0.34, 0.38, 380)]:
        k = N(dur)
        t = S.secs(k, SR)
        f = f0 * (1 + 0.06 * np.exp(-t / 0.03) - 0.04 * t / dur) * (1 + 0.006 * np.sin(2 * np.pi * 7 * t))
        ph = S.phase_from_freq(f, SR)
        reed = np.sign(np.sin(ph)) * np.abs(np.sin(ph)) ** 0.3   # reed beating: squarish
        reed += 0.4 * np.sin(2 * ph)
        env = np.minimum(1, t / 0.015) * np.minimum(1, (dur - t) / 0.06) * (0.85 + 0.15 * np.exp(-t / 0.05))
        s = reed * env
        for fo, q, g in [(780, 3, 9), (1600, 4, 7), (2700, 5, 4)]:
            s = S.peq(s, fo, q, g, SR)
        s = S.lp(s, 4000, SR)
        s += S.bp(S.white(k, R), 1000, 5000, SR) * env * 0.08
        S.place(y, s, t0 * SR)
    y = street(y, 0.12)
    S.save(D, "auto_bulb_horn_pom", y, SR, -14)


def brake_air_hiss():
    n = N(1.6)
    t = S.secs(n, SR)
    env = np.minimum(1, t / 0.01) * (0.25 + 0.75 * np.exp(-t / 0.18)) * np.exp(-t / 0.7)
    y = S.hp(S.white(n, R), 1800, SR) * env
    y = S.peq(y, 4200, 1.5, 6, SR)
    pop = burst(N(0.1), 0.01, 300, 3000)
    S.place(y, pop * 2, 0)
    y = S.peq(y, 7000 * 0.9, 2, 3, SR)
    S.save(D, "brake_air_hiss", y, SR, -15, fout=0.2)


def gear_clunk():
    n = N(0.35)
    y = S.modal(n, SR, [160, 410, 980, 2300, 3700], [0.05, 0.03, 0.015, 0.008, 0.004], [.6, 1, .8, .5, .3], R)
    y += burst(n, 0.004, 1000, 6000) * 0.5
    y += thump(n, 90, 50, 0.04) * 0.6
    S.save(D, "gear_clunk", y, SR, -16, fout=0.05)


# ------------------------------------------------------------------ water
def bubbles(n, count, fmin, fmax, t_spread, t0=0.0):
    y = np.zeros(n)
    for _ in range(count):
        k = N(0.06)
        t = S.secs(k, SR)
        f0 = R.uniform(fmin, fmax)
        f = f0 * (1 + 2.5 * t)  # resonance rises as the bubble surfaces
        b = np.sin(S.phase_from_freq(f, SR)) * np.exp(-t / R.uniform(0.008, 0.02))
        S.place(y, b * R.uniform(0.2, 1), (t0 + R.exponential(t_spread)) * SR)
    return y


def splash(big):
    n = N(2.2 if big else 1.0)
    t = S.secs(n, SR)
    y = thump(n, 70 if big else 160, 35 if big else 80, 0.12 if big else 0.04) * (1.2 if big else 0.4)
    sp = S.white(n, R) * (np.minimum(1, t / 0.006) * np.exp(-t / (0.35 if big else 0.12)))
    sp = S.bp(sp, 400, 9000, SR)
    y += sp * 1.2
    y += bubbles(n, 120 if big else 35, 500, 2600, 0.35 if big else 0.12, 0.02) * 0.9
    # droplets falling back
    y += bubbles(n, 60 if big else 15, 1500, 4000, 0.4 if big else 0.2, 0.25 if big else 0.1) * 0.5
    S.save(D, "splash_big" if big else "splash_small", y, SR, -13 if big else -15, fout=0.2)


def wash(slap):
    """The dhobi's stone: wet cloth slapped on it, then dipped in the tank."""
    n = N(0.5 if slap else 0.6)
    t = S.secs(n, SR)
    if slap:
        y = thump(n, 190, 70, 0.05) * 1.3
        y += S.bp(S.white(n, R), 700, 6500, SR) * np.exp(-t / 0.022) * 1.6
        y += S.bp(S.white(n, R), 1800, 7000, SR) * np.minimum(1, t / 0.02) * np.exp(-t / 0.09) * 0.35
        y += bubbles(n, 10, 1500, 4000, 0.10, 0.05) * 0.35
    else:
        y = thump(n, 120, 55, 0.06) * 0.7
        y += S.bp(S.white(n, R), 300, 3200, SR) * np.minimum(1, t / 0.03) * np.exp(-t / 0.13) * 0.9
        y += bubbles(n, 40, 350, 1500, 0.12, 0.03) * 0.9
    S.save(D, "wash_slap" if slap else "wash_dip", y, SR, -12 if slap else -14, fout=0.1)


# ------------------------------------------------------------------ bodies
def footsteps():
    for i in range(4):
        n = N(0.3)
        heel = burst(n, 0.012, 80, 2500) + thump(n, 120, 70, 0.02) * 0.6
        grit = S.hp(S.white(n, R), 2500, SR) * S.env_exp(n, SR, 0.02) * (R.random(n) < 0.3) * 0.5
        toe = burst(n, 0.008, 300, 5000) * 0.6
        y = heel + grit
        S.place(y, toe, R.uniform(0.05, 0.08) * SR)
        y = S.peq(y, R.uniform(700, 1400), 1.5, R.uniform(2, 6), SR)
        S.save(D, f"footstep_concrete_{i+1}", y, SR, -18, fout=0.05)
    for i in range(4):
        n = N(0.4)
        y = burst(n, 0.012, 80, 2000) * 0.7 + thump(n, 110, 60, 0.02) * 0.4
        slap = S.bp(S.white(n, R), 1500, 9000, SR) * S.env_exp(n, SR, 0.04, 0.001)
        y += slap * 0.8
        y += bubbles(n, 10, 1200, 3500, 0.05, 0.01) * 0.4
        lift = S.bp(S.white(n, R), 2000, 7000, SR) * S.env_ar(n, SR, 0.05, 0.05) * 0.2
        S.place(y, lift[: N(0.25)], N(0.12))
        S.save(D, f"footstep_wet_{i+1}", y, SR, -18, fout=0.05)


def punches():
    for i in range(3):
        n = N(0.5)
        f0 = [140, 120, 170][i]
        y = thump(n, f0 * 1.5, f0 * 0.6, 0.06) * 0.45
        y += burst(n, 0.035, 200, 1400) * 4.0           # body thud
        y += burst(n, 0.03, 300, 3500) * 0.9           # cloth/jacket slap
        y += burst(n, 0.003, 2000, 9000) * 0.4          # snap transient
        y += S.modal(n, SR, [230 + 30 * i, 520, 840], [0.04, 0.025, 0.015], [0.8, .6, .4], R)
        y = S.softclip(y, 2.0)
        S.save(D, f"punch_{i+1}", S.wet_dry(y, S.make_ir(SR, 0.3, R), 0.08), SR, -13, fout=0.05)


def whoosh():
    n = N(0.6)
    t = S.secs(n, SR)
    env = np.exp(-((t - 0.25) / 0.1) ** 2)
    fc = 500 + 2200 * env
    y = S.tv_bandpass(S.white(n, R), fc, 2.5, SR) * env
    y += S.lp(S.white(n, R), 400, SR) * env * 0.5
    S.save(D, "whoosh", y, SR, -16, fout=0.05)


# ------------------------------------------------------------------ money / phone / UI
def coin_clink(k):
    base = R.uniform(2600, 4200)
    fr = base * np.array([1, 1.51, 2.27, 2.9, 3.6]) * R.uniform(0.98, 1.02, 5)
    return S.modal(k, SR, fr, R.uniform(0.05, 0.25, 5), [1, .7, .5, .35, .2], R)


def coins():
    n = N(0.9)
    y = np.zeros(n)
    t = 0.0
    for i in range(9):
        t += R.exponential(0.06) + 0.012
        S.place(y, coin_clink(N(0.5)) * R.uniform(0.25, 1) * (0.92 ** i), t * SR)
    S.save(D, "coins", y, SR, -16, fout=0.1)
    return y


def cash_register():
    n = N(1.6)
    y = np.zeros(n)
    # keys
    for i in range(3):
        S.place(y, S.modal(N(0.05), SR, [1900, 3100], [0.006, 0.004], [1, .5], R) * 0.4, (0.02 + i * 0.07) * SR)
    # bell 'ching'
    bell = S.modal(N(1.0), SR, [2350, 2350 * 2.76, 2350 * 5.4, 2361], [0.5, 0.25, 0.1, 0.5], [1, .4, .2, .8], R)
    S.place(y, bell * 0.8, N(0.24))
    # drawer slide + stop
    k = N(0.25)
    dr = S.bp(S.white(k, R), 300, 2500, SR) * np.sin(np.pi * S.secs(k, SR) / 0.25) * 0.4
    S.place(y, dr, N(0.25))
    S.place(y, S.modal(N(0.2), SR, [220, 640, 1500], [0.04, 0.02, 0.01], [1, .6, .3], R) * 0.8, N(0.5))
    # coins rattle in the tray
    for i in range(5):
        S.place(y, coin_clink(N(0.4)) * R.uniform(0.15, 0.4), (0.52 + R.uniform(0, 0.25)) * SR)
    # receipt printer: stepper buzz in short bursts
    k = N(0.55)
    t = S.secs(k, SR)
    step = (np.sin(2 * np.pi * 410 * t) > 0.6).astype(float)
    pr = S.bp(step + S.white(k, R) * 0.4, 600, 6000, SR) * (np.sin(2 * np.pi * 9 * t) > -0.6) * 0.15
    S.place(y, pr, N(0.85))
    S.save(D, "cash_register", S.wet_dry(y, S.make_ir(SR, 0.35, R), 0.12), SR, -14, fout=0.1)


def phone_buzz():
    n = N(1.2)
    t = S.secs(n, SR)
    gate = ((t < 0.4) | ((t > 0.6) & (t < 1.0))).astype(float)
    gate = S.lp(gate, 30, SR)
    f = 175 * (1 + 0.02 * np.sin(2 * np.pi * 3 * t))
    m = S.harmonic_osc(f, SR, [1, .6, .5, .3, .2, .15])
    rattle = S.softclip(m * 3, 3) * 0.3  # phone buzzing on a hard surface
    y = (m * 0.5 + rattle) * gate
    y = S.peq(y, 1200, 1.2, 8, SR)
    S.save(D, "phone_buzz", y, SR, -16, fout=0.03)


def fm_note(k, f, idx=1.5, ratio=3.5, decay=0.25, att=0.003):
    t = S.secs(k, SR)
    env = S.env_exp(k, SR, decay, att)
    mod = idx * np.exp(-t / (decay * 0.4)) * np.sin(2 * np.pi * f * ratio * t)
    return np.sin(2 * np.pi * f * t + mod) * env


def marimba(k, f, decay=0.35):
    return (fm_note(k, f, 1.2, 4.0, decay) + 0.25 * fm_note(k, f * 4.0, 0.5, 1.0, decay * 0.3)) * 0.8


def ui_sounds():
    room = S.make_ir(SR, 0.25, R, damp_hz=6000)
    # ZipZap notify: quick 'zip' up-glide then a two-note 'zap' (original motif)
    n = N(0.9)
    y = np.zeros(n)
    k = N(0.09)
    t = S.secs(k, SR)
    zip_ = np.sin(S.phase_from_freq(900 + 9000 * t, SR)) * np.sin(np.pi * t / t[-1]) * 0.3
    S.place(y, zip_, 0)
    S.place(y, marimba(N(0.5), 1318.5), N(0.09))   # E6
    S.place(y, marimba(N(0.6), 1975.5), N(0.2))    # B6
    S.place(y, marimba(N(0.6), 1568.0) * 0.6, N(0.2))  # G6 under it
    S.save(D, "phone_notify", S.wet_dry(y, room, 0.15), SR, -15, fout=0.1)

    # camera shutter: mirror slap + shutter curtain + tiny advance whir
    n = N(0.35)
    y = np.zeros(n)
    c1 = S.modal(N(0.05), SR, [2200, 3900, 6100], [0.006, 0.004, 0.002], [1, .7, .4], R) + burst(N(0.05), 0.003, 1000, 9000) * 0.6
    S.place(y, c1, N(0.005))
    S.place(y, c1 * 0.7, N(0.075))
    k = N(0.12)
    wh = S.bp(S.white(k, R), 1500, 5000, SR) * np.sin(np.pi * S.secs(k, SR) / 0.12) * 0.15
    S.place(y, wh, N(0.11))
    S.save(D, "camera_shutter", y, SR, -16, fout=0.03)

    # taps and blips: soft, rounded, not chiptune
    k = N(0.08)
    tap = fm_note(k, 1800, 0.8, 1.5, 0.012, 0.0008) + burst(k, 0.002, 2000, 8000) * 0.15
    S.save(D, "ui_tap", tap, SR, -20, fout=0.01)
    n = N(0.25)
    y = np.zeros(n)
    S.place(y, marimba(N(0.18), 880, 0.06), 0)
    S.place(y, marimba(N(0.2), 659.3, 0.08), N(0.07))
    S.save(D, "ui_back", y, SR, -20, fout=0.03)
    n = N(0.5)
    t = S.secs(n, SR)
    env = np.exp(-((t - 0.12) / 0.07) ** 2)
    y = S.tv_bandpass(S.white(n, R), 800 + 4000 * t / 0.5, 3, SR) * env * 0.5
    S.place(y, marimba(N(0.35), 1046.5, 0.15) * 0.7, N(0.12))
    S.place(y, marimba(N(0.35), 1568, 0.15) * 0.5, N(0.17))
    S.save(D, "ui_open", S.wet_dry(y, room, 0.12), SR, -18, fout=0.05)
    k = N(0.2)
    sel = fm_note(k, 1318.5, 1.0, 2.0, 0.05) + 0.5 * fm_note(k, 2637, 0.5, 1.0, 0.03)
    S.save(D, "ui_select", sel, SR, -19, fout=0.02)

    # objective ping: two bell strikes, open fifth
    n = N(1.4)
    y = np.zeros(n)
    for t0, f in [(0, 987.8), (0.14, 1480)]:
        b = S.modal(N(1.2), SR, [f, f * 2.0, f * 3.01, f * 4.2], [0.6, 0.3, 0.15, 0.08], [1, .4, .2, .1], R)
        S.place(y, b * 0.6, t0 * SR)
    S.save(D, "objective_ping", S.wet_dry(y, S.make_ir(SR, 1.0, R), 0.25), SR, -16, fout=0.2)
    # checkpoint: bright ding with sparkle
    n = N(1.2)
    y = S.modal(n, SR, [1760, 3520, 5280, 2217], [0.5, 0.25, 0.1, 0.4], [1, .4, .2, .5], R)
    for i in range(6):
        S.place(y, fm_note(N(0.15), 2637 * 2 ** (i / 12 * 2), 0.6, 2, 0.05) * 0.15, (0.03 + i * 0.03) * SR)
    S.save(D, "checkpoint", S.wet_dry(y, S.make_ir(SR, 0.8, R), 0.2), SR, -15, fout=0.2)

    # wanted up: low pulse + rising filtered noise + tense minor-second swell, ends on a hit
    n = N(2.2)
    t = S.secs(n, SR)
    rise = (t / 2.0).clip(0, 1)
    drone = (np.sin(2 * np.pi * 55 * t) + 0.5 * np.sin(2 * np.pi * 58.3 * t)) * rise
    puls = (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * (3 + 7 * rise) * t))) * rise
    nz = S.tv_bandpass(S.white(n, R), 300 + 3500 * rise ** 2, 4, SR) * rise ** 1.5
    tone = S.harmonic_osc(220 * (1 + rise * 0.5), SR, [1, .5, .3, .2]) * 0.2 * rise
    y = drone * 0.5 * (0.6 + 0.4 * puls) + nz * 1.2 + S.lp(tone, 2500, SR)
    y *= np.where(t > 2.0, 0, 1)
    hit = thump(N(0.5), 120, 45, 0.15) * 1.5 + burst(N(0.5), 0.06, 100, 6000) * 0.6
    S.place(y, hit, N(2.0))
    y = np.pad(y, (0, N(0.5)))
    S.save(D, "wanted_up", S.wet_dry(y, S.make_ir(SR, 1.2, R), 0.2), SR, -14, fout=0.3)
    # wanted clear: descending whoosh into a warm major chord
    n = N(2.0)
    t = S.secs(n, SR)
    sw = S.tv_bandpass(S.white(n, R), 4000 * np.exp(-t / 0.3) + 300, 3, SR) * np.exp(-t / 0.4) * 0.5
    chord = sum(S.harmonic_osc(np.full(n, f), SR, [1, .3, .15]) for f in [261.6, 329.6, 392.0, 523.3])
    chord = S.lp(chord, 2500, SR) * S.env_ar(n, SR, 0.25, 0.6, 0.3) * 0.3
    S.save(D, "wanted_clear", S.wet_dry(sw + chord, S.make_ir(SR, 1.2, R), 0.3), SR, -16, fout=0.3)


def whistle_police():
    """Pea whistle: ~2.9 kHz with the pea's fast warble; short-short-long."""
    n = N(1.6)
    y = np.zeros(n)
    for t0, dur in [(0.0, 0.18), (0.27, 0.18), (0.55, 0.85)]:
        k = N(dur)
        t = S.secs(k, SR)
        warble = np.sin(2 * np.pi * 34 * t + R.uniform(0, 6)) * (0.04 + 0.02 * S.smooth_rand(k, SR, 10, R, False))
        f = 2900 * (1 + warble) * (1 - 0.02 * np.exp(-t / 0.02))
        tone = np.sin(S.phase_from_freq(f, SR)) + 0.08 * np.sin(2 * S.phase_from_freq(f, SR))
        am = 0.75 + 0.25 * np.sin(2 * np.pi * 34 * t)
        env = np.minimum(1, t / 0.012) * np.minimum(1, (dur - t) / 0.03)
        breath = S.bp(S.white(k, R), 2000, 6000, SR) * 0.15
        S.place(y, (tone * am + breath) * env, t0 * SR)
    S.save(D, "whistle_police", street(y, 0.2), SR, -14, fout=0.1)


# ------------------------------------------------------------------ dhol / tasha
MEMBRANE = [1.0, 1.59, 2.14, 2.30, 2.65, 2.92, 3.16]


def drum_membrane(k, f0, decay, bend=0.12, bright=0.5, fund=1.0):
    t = S.secs(k, SR)
    y = np.zeros(k)
    for i, r in enumerate(MEMBRANE):
        f = f0 * r * (1 + bend * np.exp(-t / 0.02))
        a = (fund if i == 0 else bright * 0.7 ** i)
        y += a * np.sin(S.phase_from_freq(f, SR) + R.uniform(0, 6)) * np.exp(-t / (decay / (1 + i * 0.6)))
    return y


def dhol():
    hall = S.make_ir(SR, 0.9, R, damp_hz=5000, size=2)
    # dha: bass side struck with the curved dagga: deep boom with a pitch drop
    k = N(1.2)
    y = drum_membrane(k, 92, 0.35, bend=0.35, bright=1.6, fund=0.5) * 1.3
    y += burst(k, 0.012, 200, 3000) * 3.0
    y += drum_membrane(k, 260, 0.06, 0.05, 0.6) * 0.2  # shell / other head
    S.save(D, "dhol_dha", S.wet_dry(y, hall, 0.15), SR, -12, fout=0.2)
    # tin: treble side with the thin cane: tight crack
    k = N(0.5)
    y = drum_membrane(k, 330, 0.08, 0.06, 0.9) * 0.8
    y += burst(k, 0.005, 1500, 9000) * 1.0 + burst(k, 0.002, 3000, 10000) * 0.6
    S.save(D, "dhol_tin", S.wet_dry(y, hall, 0.12), SR, -13, fout=0.1)
    # tasha roll: high, snare-like kettle drum, accelerando + crescendo, two sticks
    n = N(2.4)
    y = np.zeros(n)
    t = 0.0
    i = 0
    while t < 2.1:
        prog = t / 2.1
        rate = 9 + 12 * prog
        amp = (0.35 + 0.65 * prog) * (1.0 if i % 2 == 0 else 0.8) * R.uniform(0.85, 1.1)
        k = N(0.25)
        hit = drum_membrane(k, R.uniform(480, 510), 0.05, 0.05, 1.0) * 0.6
        hit += S.bp(S.white(k, R), 2000, 9000, SR) * S.env_exp(k, SR, 0.03) * 0.9  # snare buzz
        hit += burst(k, 0.002, 3000, 10000) * 0.6
        S.place(y, hit * amp, (t + R.normal(0, 0.003)) * SR)
        t += 1 / rate
        i += 1
    # final accent with both sides
    S.place(y, drum_membrane(N(0.3), 495, 0.08, 0.05, 1.0) * 1.3 + burst(N(0.3), 0.004, 1500, 10000), N(2.12))
    S.save(D, "tasha_roll", S.wet_dry(y, hall, 0.15), SR, -13, fout=0.2)


def main():
    global IR_ST
    IR_ST = street_ir()
    tyre_skid()
    crash(False)
    crash(True)
    crash_metal_scrape()
    bike_fall()
    door(True)
    door(False)
    bulb_horn()
    brake_air_hiss()
    gear_clunk()
    splash(False)
    splash(True)
    wash(True)
    wash(False)
    footsteps()
    punches()
    whoosh()
    coins()
    cash_register()
    phone_buzz()
    ui_sounds()
    whistle_police()
    dhol()


if __name__ == "__main__":
    main()
