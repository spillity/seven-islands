"""Cricket and football for Online: bat on ball, stumps, a boot on a ball, and
eight people cheering (our own "cheer" street voices, layered, with claps).

    python3 tools/audio/sfx/gen_sport.py
"""
import glob
import os
import subprocess

import numpy as np

import synth as S
from gen_sfx import D, N, R, SR, burst, thump


def bat_hit():
    n = N(0.35)
    y = S.modal(n, SR, np.array([410, 980, 1720, 2650, 3900]), np.array([0.05, 0.035, 0.02, 0.012, 0.008]), np.array([1, 0.9, 0.7, 0.4, 0.25]), R)
    y += burst(n, 0.004, 1200, 9000) * 1.2 + thump(n, 210, 120, 0.03) * 0.5
    S.save(D, "bat_hit", S.wet_dry(y, S.make_ir(SR, 0.5, R, predelay=0.02), 0.10), SR, -14, fout=0.08)


def stumps():
    n = N(0.9)
    y = np.zeros(n)
    for k, at in enumerate([0.0, 0.03, 0.075, 0.21, 0.30, 0.42]):
        m = N(0.2)
        f = R.uniform(520, 900)
        s = S.modal(m, SR, f * np.array([1, 2.7, 5.2]), np.array([0.05, 0.03, 0.015]), np.array([1, 0.6, 0.3]), R) + burst(m, 0.004, 900, 7000) * 0.5
        S.place(y, s * (1.0 if k < 3 else 0.35), at * SR)
    S.save(D, "stumps", S.wet_dry(y, S.make_ir(SR, 0.5, R), 0.08), SR, -14, fout=0.1)


def football_kick():
    n = N(0.3)
    y = thump(n, 170, 75, 0.05) + burst(n, 0.012, 300, 2600) * 0.45 + S.modal(n, SR, np.array([230, 390]), np.array([0.05, 0.03]), np.array([0.6, 0.3]), R)
    S.save(D, "football_kick", y, SR, -14, fout=0.08)


def gang_cheer():
    here = os.path.join(D, "..", "barks")
    n = N(2.6)
    y = np.zeros(n)
    files = [f for f in sorted(glob.glob(os.path.join(here, "cheer_*.ogg"))) if os.path.getsize(f) > 1000]
    for k in range(9):
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", files[(k * 5) % len(files)], "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True).stdout
        v = S.resample(np.frombuffer(raw, dtype=np.float32).astype(float), R.uniform(0.93, 1.09))
        S.place(y, v[: N(2.0)] / (np.abs(v).max() + 1e-6) * R.uniform(0.4, 1.0), R.uniform(0.0, 0.45) * SR)
    for _ in range(46):
        m = N(0.05)
        S.place(y, burst(m, 0.008, 700, 4500) * R.uniform(0.1, 0.35), R.uniform(0.15, 2.3) * SR)
    S.save(D, "gang_cheer", S.wet_dry(y, S.make_ir(SR, 0.7, R), 0.15), SR, -14, fout=0.5)


if __name__ == "__main__":
    bat_hit()
    stumps()
    football_kick()
    gang_cheer()
