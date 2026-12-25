"""Gun and bullet one-shots for src/combat/: four guns, dry click, reload,
draw, bullet hits on bodies and walls, a whiz past the ear, glass bottles.
All original synthesis like gen_sfx.py (shaped noise, modal resonators, a
gully-wall echo) -- no recordings.

    python3 tools/audio/sfx/gen_guns.py
"""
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


def main():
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


if __name__ == "__main__":
    main()
