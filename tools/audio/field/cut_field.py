"""Cuts real Mumbai field recordings into the game's loops and one-shots.

Every source is CC0, public domain, CC BY or CC BY-SA, checked on its own page
on 23 Dec 2026. Put the downloaded files in one folder under the names in
SOURCES and pass that folder. Writes art/audio/real/*.ogg and CREDITS.md; a
file there replaces the synthesised sound with the same name.
python3 tools/audio/field/cut_field.py FOLDER       (needs ffmpeg, numpy, scipy)
"""
import os, subprocess, sys
import numpy as np
from scipy.signal import butter, sosfiltfilt

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "art", "audio", "real")
SR = 32000

# file: (title, author, licence, page)
SOURCES = {
    "crawford_meat.mp3": ("Crawford Meat Market Bombay", "Jean-Francois Cavro", "Public domain", "https://archive.org/details/aporee_55904_63879"),
    "dadar_hall.mp3": ("Mumbai, Dadar Central, queue in the hall", "Francois-Emmanuel Fodere", "CC BY-SA 3.0", "https://archive.org/details/aporee_9977_11915"),
    "dadar_taxis.mp3": ("Mumbai, Dadar Central, taxi station", "Francois-Emmanuel Fodere", "CC BY-SA 3.0", "https://archive.org/details/aporee_12197_14288"),
    "rushhour.mp3": ("Bombay traffic", "pminuss", "CC BY-SA 3.0", "https://archive.org/details/aporee_1914_2736"),
    "fs276676.mp3": ("general ambience Mumbai", "The_Sound_Side", "CC BY 4.0", "https://freesound.org/s/276676/"),
    "fs289657.mp3": ("CROWS in Mumbai", "The_Sound_Side", "CC BY 4.0", "https://freesound.org/s/289657/"),
    "fs240560.mp3": ("mumbai ambience (Marine Drive at high tide)", "dropctuned", "CC0", "https://freesound.org/s/240560/"),
    "fs471832.mp3": ("train local-train_ladies", "chhavi", "CC BY 4.0", "https://freesound.org/s/471832/"),
    "fs353143.mp3": ("Indian Ganpati Drums, Mumbai, Track 1", "loganbking", "CC BY 3.0", "https://freesound.org/s/353143/"),
    "fs261059.mp3": ("Auto rickshaw: start, idle, some revving", "kalhan", "CC BY 4.0", "https://freesound.org/s/261059/"),
    "fs261066.mp3": ("Auto rickshaw: pass by", "kalhan", "CC BY 4.0", "https://freesound.org/s/261066/"),
}
# game sound: (source, start s, length s, channels, loop crossfade s or 0, level dB rms for loops / peak for one-shots, highpass Hz)
CUTS = {
    "bed_market_crowd": ("crawford_meat.mp3", 100, 70, 2, 3.0, -22, 60),
    "bed_station": ("dadar_hall.mp3", 60, 70, 2, 3.0, -22, 60),
    "bed_city_traffic": ("dadar_taxis.mp3", 165, 75, 2, 3.0, -23, 50),
    "bed_chawl": ("fs276676.mp3", 20, 75, 2, 3.0, -25, 90),
    "bed_sea": ("fs240560.mp3", 4, 70, 2, 3.0, -23, 60),
    "loop_festival": ("fs353143.mp3", 4, 64, 2, 1.0, -16, 30),
    "engine_auto_idle": ("fs261059.mp3", 12, 6, 1, 0.5, -19, 40),
    "crow_1": ("fs289657.mp3", 2.6, 2.6, 1, 0, -3, 500),
    "crow_2": ("fs289657.mp3", 11.0, 2.0, 1, 0, -3, 500),
    "crow_3": ("fs289657.mp3", 13.0, 1.8, 1, 0, -3, 500),
    "crow_4": ("fs289657.mp3", 27.3, 3.0, 1, 0, -3, 500),
    "horn_distant_1": ("rushhour.mp3", 0.45, 1.8, 1, 0, -4, 150),
    "horn_distant_2": ("rushhour.mp3", 6.4, 1.4, 1, 0, -4, 150),
    "horn_distant_3": ("rushhour.mp3", 10.4, 1.2, 1, 0, -4, 150),
    "horn_distant_4": ("rushhour.mp3", 26.0, 2.2, 1, 0, -4, 150),
    "train_pass": ("fs471832.mp3", 41, 14, 1, 0, -3, 40),
    "auto_pass": ("fs261066.mp3", 12, 13, 1, 0, -4, 40),
}


def read(path, ch):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", str(ch), "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True).stdout          # a cut-off download still decodes up to the cut
    return np.frombuffer(raw, np.float32).reshape(-1, ch).copy()


def soft_limit(x, ceiling=0.8):
    a = np.abs(x)
    over = a > ceiling * 0.6
    k = ceiling * 0.4
    x[over] = np.sign(x[over]) * (ceiling * 0.6 + k * np.tanh((a[over] - ceiling * 0.6) / k))
    return x


def cut(folder, name):
    src, start, length, ch, seam, level, hp = CUTS[name]
    x = read(os.path.join(folder, src), ch)
    a, n, s = int(start * SR), int(length * SR), int(seam * SR)
    x = x[a:a + n + s]
    if len(x) < n + s:
        raise SystemExit("%s: %s is too short" % (name, src))
    x = sosfiltfilt(butter(2, hp, "highpass", fs=SR, output="sos"), x, axis=0)
    if s:                                              # the overrun fades out under the start, so the loop has no seam
        t = np.linspace(0, np.pi / 2, s)[:, None]
        x[:s] = x[:s] * np.sin(t) + x[n:n + s] * np.cos(t)
        x = x[:n]
        x *= 10 ** (level / 20) / np.sqrt((x ** 2).mean())
        x = soft_limit(x)
    else:
        f = int((0.6 if length > 6 else 0.12) * SR)
        x[: f // 4] *= np.linspace(0, 1, f // 4)[:, None]
        x[-f:] *= np.linspace(1, 0, f)[:, None]
        x *= 10 ** (level / 20) / np.abs(x).max()
    path = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-", "-c:a", "libvorbis",
                    "-q:a", "3", path], input=x.astype(np.float32).tobytes(), check=True)
    return os.path.getsize(path)


def credits():
    out = ["# Real recordings", "", "Cut, filtered and levelled by `tools/audio/field/cut_field.py`. Each cut keeps its source's licence.", ""]
    for src, (title, who, lic, url) in SOURCES.items():
        used = ", ".join(n for n in CUTS if CUTS[n][0] == src)
        out.append('- %s: "%s" by %s, %s, %s' % (used, title, who, lic, url))
    with open(os.path.join(OUT, "CREDITS.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for name in CUTS:
        total += cut(sys.argv[1], name)
        print(name)
    credits()
    print("%.1f MB" % (total / 1e6))
