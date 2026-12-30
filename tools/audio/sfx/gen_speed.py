"""What speed sounds like from the driver's seat: a high-revs loop per engine
(engine_<name>_high) and an off-the-gas one (engine_<name>_over) to blend with
the idle and drive loops, wind round the bodywork and tyres on tar. All loops.

    python3 tools/audio/sfx/gen_speed.py
"""
import copy

import numpy as np

import gen_engines as E
import synth as S

SR = E.SR


def noise(secs, lo, hi, tilt, wobble, rng):
    n = int(secs * SR)
    x = S.spectral_noise(n, SR, lambda f: (f > 5) / np.maximum(f, 20.0) ** tilt / (1 + (lo / np.maximum(f, 1.0)) ** 4) / (1 + (f / hi) ** 4), rng)
    x = x / np.max(np.abs(x))
    return x * (1.0 + wobble * S.smooth_rand(n, SR, 1.4, rng))


def main():
    rng = np.random.default_rng(88)
    base = copy.deepcopy(E.ENGINES)
    for name, sp in base.items():
        for tag, revs, load in (("high", 1.55, 1.0), ("over", 1.0, 0.12)):
            q = copy.deepcopy(sp)
            q["lp"] = sp["lp"] * (1.45 if tag == "high" else 0.75)
            q["intake"] = sp["intake"] * (1.5 if tag == "high" else 0.3)
            t, a, n, rpm = E.firing_times_loop(sp["drive"] * revs, sp["Ldrive"], sp["cyl"], q, rng)
            y = E.render(t, a, n, q, rng, rpm, True, load)
            S.save(S.SFX_DIR, f"engine_{name}_{tag}", y, SR, -14 if tag == "high" else -18, -3, loop=True)
            print("  base rpm", name, tag, round(rpm))
    S.save(S.SFX_DIR, "wind_rush", noise(5.0, 180, 1500, 0.5, 0.35, rng), SR, -18, -3, loop=True)
    S.save(S.SFX_DIR, "tyre_roll", noise(3.0, 60, 620, 0.7, 0.12, rng), SR, -18, -3, loop=True)


if __name__ == "__main__":
    main()
