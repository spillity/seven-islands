"""Report duration, peak, RMS and loop-seam jump for every .ogg in art/audio/music.

    python3 tools/audio/music/check_music.py
"""
import glob
import os
import subprocess

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "art", "audio", "music")


def decode(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", "32000", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).T


def main():
    tot = 0
    for p in sorted(glob.glob(os.path.join(OUT, "*.ogg"))):
        x = decode(p)
        sz = os.path.getsize(p)
        tot += sz
        pk = 20 * np.log10(np.max(np.abs(x)) + 1e-9)
        rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-9)
        # seam: sample jump end->start relative to typical sample-to-sample step
        d = np.abs(np.diff(x, axis=1)).mean()
        seam = np.abs(x[:, 0] - x[:, -1]).max() / (d + 1e-9)
        # short-term loudness either side of the seam (250 ms)
        w = 8000
        e1 = 20 * np.log10(np.sqrt(np.mean(x[:, -w:] ** 2)) + 1e-9)
        e0 = 20 * np.log10(np.sqrt(np.mean(x[:, :w] ** 2)) + 1e-9)
        print(f"{os.path.basename(p):26s} {x.shape[1]/32000:6.2f}s {sz/1024:7.1f}KB pk {pk:5.1f} rms {rms:6.1f}"
              f"  seam x{seam:5.1f} end {e1:6.1f} start {e0:6.1f}")
    print(f"total {tot/1e6:.2f} MB")


if __name__ == "__main__":
    main()
