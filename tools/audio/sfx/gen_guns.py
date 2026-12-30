"""Gun and bullet one-shots for src/combat/: eleven guns, a rocket's bang, dry click, reload,
draw, bullet hits on bodies and walls, a whiz past the ear, glass bottles.
All original synthesis like gen_sfx.py (shaped noise, modal resonators, a
gully-wall echo) -- no recordings.

    python3 tools/audio/sfx/gen_guns.py [--new]
"""
import sys

import numpy as np

import synth as S

SR = 22050
D = S.SFX_DIR
R = np.random.default_rng(1947)


def N(sec):
    return int(sec * SR)


def burst(n, decay, lo, hi, attack=0.0003):
    return S.bp(S.white(n, R) * S.env_exp(n, SR, decay, attack), lo, hi, SR)


def thump(n, f0, f1, decay):
    t = S.secs(n, SR)
    f = f1 + (f0 - f1) * np.exp(-t / 0.015)
    return np.sin(S.phase_from_freq(f, SR)) * S.env_exp(n, SR, decay, 0.0005)


def gully_ir(rt=1.1):
    """Narrow street between old buildings: early slap-back off the facing
    walls, then a darker tail."""
    return S.make_ir(SR, rt, R, predelay=0.012, damp_hz=2600, early=10, size=2.2)


def shot(name, body_hz, crack, decay, boom, tail_wet, rt, length=1.6, sub=60.0):
    n = N(length)
    y = burst(n, 0.0025, 1500, 9500) * crack          # supersonic crack / blast edge
    y += burst(n, decay, 150, 2600) * 3.2              # muzzle blast
    y += thump(n, body_hz * 2.2, sub, decay * 2.4) * boom
    y += burst(n, decay * 4.0, 60, 500) * 1.4         # low rumble
    y = S.softclip(y * 1.6, 2.5)
    y = S.wet_dry(y, gully_ir(rt), tail_wet)[: n + N(0.6)]
    S.save(D, name, y, SR, -11, peak=-1.0, fout=0.25)


def click():
    n = N(0.15)
    y = S.modal(n, SR, [2300, 3900, 6100], [0.008, 0.005, 0.003], [1, .6, .4], R)
    y += burst(n, 0.002, 3000, 9000) * 0.5
    S.save(D, "gun_click", y, SR, -20)


def reload():
    n = N(0.9)
    y = np.zeros(n)
    for t0, f, g in [(0.02, 1800, 0.7), (0.33, 1200, 1.0), (0.38, 2400, 0.5), (0.7, 900, 0.9)]:
        k = N(0.12)
        ev = S.modal(k, SR, [f, f * 1.73, f * 2.6], [0.02, 0.012, 0.008], [1, .5, .3], R)
        ev += burst(k, 0.004, 1500, 8000) * 0.4
        S.place(y, ev * g, t0 * SR)
    S.save(D, "gun_reload", y, SR, -19)


def draw():
    n = N(0.4)
    t = S.secs(n, SR)
    env = np.exp(-((t - 0.12) / 0.06) ** 2)
    y = S.bp(S.white(n, R), 900, 5000, SR) * env * 0.6    # cloth and leather
    k = N(0.1)
    S.place(y, S.modal(k, SR, [1600, 2700], [0.015, 0.01], [1, .5], R) * 0.6, 0.22 * SR)
    S.save(D, "gun_draw", y, SR, -22)


def hit_body():
    n = N(0.3)
    y = thump(n, 160, 70, 0.05) * 0.8 + burst(n, 0.02, 200, 1800) * 2.5
    S.save(D, "bullet_hit_body", S.softclip(y, 1.5), SR, -16)


def hit_wall():
    n = N(0.5)
    y = burst(n, 0.006, 1200, 9000) * 1.2 + burst(n, 0.03, 300, 3000) * 0.8
    y += S.modal(n, SR, [1900, 3100, 4700], [0.02, 0.015, 0.01], [0.4, 0.3, 0.2], R)   # chip of plaster
    t = S.secs(n, SR)
    y += S.bp(S.white(n, R), 1500, 6000, SR) * np.exp(-t / 0.15) * (t > 0.03) * 0.2   # grit falling
    S.save(D, "bullet_hit_wall", y, SR, -18)


def whiz():
    n = N(0.35)
    t = S.secs(n, SR)
    env = np.exp(-((t - 0.1) / 0.035) ** 2)
    fc = 2600 + 2600 * np.exp(-t / 0.08)
    y = S.tv_bandpass(S.white(n, R), fc, 6.0, SR) * env
    S.save(D, "bullet_whiz", y, SR, -20)


def glass_bottle():
    n = N(0.9)
    y = np.zeros(n)
    for _ in range(24):
        k = N(0.15)
        fr = R.uniform(2200, 8500, 3)
        s = S.modal(k, SR, fr, R.uniform(0.01, 0.06, 3), R.uniform(0.3, 1, 3), R)
        S.place(y, s * R.uniform(0.2, 1), R.exponential(0.08) * SR)
    y += S.modal(n, SR, [1450, 3320], [0.08, 0.05], [0.8, 0.4], R)   # the bottle's ring as it goes
    y += burst(n, 0.004, 2000, 9000) * 0.8
    S.save(D, "glass_break", y, SR, -16)


def quick(name, body_hz, crack, decay, boom, tail_wet, rt, length, sub=70.0, ring=None):
    """A shot meant to be heard ten times a second: the same blast, but short
    and dry, so that a burst stays a row of knocks."""
    n = N(length)
    y = burst(n, 0.002, 1800, 9800) * crack + burst(n, decay, 200, 3200) * 3.0
    y += thump(n, body_hz * 2.0, sub, decay * 2.0) * boom
    if ring:
        y += S.modal(n, SR, [ring, ring * 1.61, ring * 2.7], [0.02, 0.013, 0.008], [0.5, 0.3, 0.2], R)
    y = S.softclip(y * 1.6, 2.5)
    y = S.wet_dry(y, gully_ir(rt), tail_wet)[: n + N(0.18)]
    S.save(D, name, y, SR, -12, peak=-1.0, fout=0.1)


def pump():
    """The Dhamaka: a shot, then the slide back and forward."""
    n = N(1.0)
    y = burst(n, 0.0025, 1300, 9000) * 1.2 + burst(n, 0.045, 140, 2400) * 3.2
    y += thump(n, 210, 46, 0.11) * 1.6
    y = S.softclip(y * 1.6, 2.5)
    for t0, f in [(0.36, 950), (0.52, 1300)]:
        k = N(0.12)
        S.place(y, (S.modal(k, SR, [f, f * 1.7, f * 2.5], [0.025, 0.015, 0.01], [1, .5, .3], R) + burst(k, 0.01, 900, 6000)) * 0.30, t0 * SR)
    y = S.wet_dry(y, gully_ir(1.2), 0.28)[: n + N(0.4)]
    S.save(D, "gun_dhamaka", y, SR, -11, peak=-1.0, fout=0.2)


def rocket():
    """A match-lit whoosh that climbs away."""
    n = N(0.9)
    t = S.secs(n, SR)
    env = np.minimum(t / 0.02, 1.0) * np.exp(-t / 0.33)
    y = S.tv_bandpass(S.white(n, R), 500 + 2600 * t / 0.9, 2.0, SR) * env * 2.0
    y += thump(n, 170, 60, 0.06) * 1.2
    y += np.sin(S.phase_from_freq(1100 + 1500 * t, SR)) * env * 0.10      # the whistle in it
    S.save(D, "gun_rocket", S.softclip(y, 1.6), SR, -14, fout=0.15)


def blast():
    """Down low, then the crackle of the stars."""
    n = N(1.9)
    y = burst(n, 0.004, 900, 8000) * 1.3 + burst(n, 0.12, 60, 1400) * 3.4 + thump(n, 150, 34, 0.3) * 2.2
    y = S.softclip(y * 1.6, 2.5)
    for _ in range(60):
        k = N(0.03)
        S.place(y, burst(k, 0.003, 2500, 9500) * R.uniform(0.1, 0.45), (0.18 + R.exponential(0.32)) * SR)
    y = S.wet_dry(y[:n], gully_ir(1.6), 0.34)[: n + N(0.5)]
    S.save(D, "blast", y, SR, -10, peak=-1.0, fout=0.4)


def marks():
    """What a hit sounds like to whoever fired: a tick, a bell for a head, two
    notes for the last one."""
    n = N(0.09)
    y = S.modal(n, SR, [1750, 3300], [0.012, 0.008], [1, .5], R) + burst(n, 0.002, 2500, 8000) * 0.3
    S.save(D, "ui_hit_tick", y, SR, -21, fout=0.02)
    n = N(0.32)
    y = S.modal(n, SR, [2093, 4190, 6280], [0.07, 0.04, 0.02], [1, .5, .25], R) + burst(n, 0.002, 2500, 9000) * 0.4
    S.save(D, "ui_hit_head", y, SR, -18, fout=0.05)
    n = N(0.42)
    y = np.zeros(n)
    for t0, f in [(0.0, 988), (0.085, 1480)]:
        k = N(0.3)
        S.place(y, S.modal(k, SR, [f, f * 2, f * 3.01], [0.08, 0.04, 0.02], [1, .4, .2], R), t0 * SR)
    S.save(D, "ui_hit_kill", y[:n], SR, -17, fout=0.06)


def new_guns():
    # machhar: small and buzzing; sarkari: a full bark; teen patti: tight and
    # bright; doorbeen: a crack with a long way to roll; ladi: crackers
    quick("gun_machhar", 230, 1.5, 0.010, 0.5, 0.10, 0.5, 0.16, sub=110, ring=1500)
    quick("gun_sarkari", 150, 1.7, 0.020, 1.0, 0.18, 0.8, 0.30)
    quick("gun_teen_patti", 190, 1.9, 0.014, 0.8, 0.14, 0.7, 0.24, ring=2100)
    quick("gun_ladi", 170, 1.6, 0.013, 0.9, 0.12, 0.6, 0.18, sub=80, ring=900)
    shot("gun_doorbeen", 130, 2.2, 0.035, 1.4, 0.36, 1.8, length=2.0, sub=48)
    pump()
    rocket()
    blast()
    marks()


def main():
    if "--new" in sys.argv:          # only the later ones; the first were made before them
        return new_guns()
    # katta: crude, a bit muffled, big low pop; revolver: sharp and heavy;
    # pistol: tighter crack; do-nali: huge boom, long rumble down the lanes
    shot("gun_katta", 120, 0.9, 0.035, 1.3, 0.32, 1.2, sub=55)
    shot("gun_revolver", 150, 1.4, 0.028, 1.0, 0.28, 1.1)
    shot("gun_pistol", 180, 1.6, 0.02, 0.8, 0.26, 1.0)
    shot("gun_donali", 95, 1.2, 0.05, 1.7, 0.36, 1.5, length=2.2, sub=45)
    click()
    reload()
    draw()
    hit_body()
    hit_wall()
    whiz()
    glass_bottle()
    new_guns()


if __name__ == "__main__":
    main()
