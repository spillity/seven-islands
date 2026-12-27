"""Cuts real Mumbai field recordings into the game's loops and one-shots.

Every source is CC0, public domain, CC BY or CC BY-SA, checked on its own page
(23 and 27 Dec 2026). Put the downloaded files in one folder under the names in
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
    "fs180429.mp3": ("Kurla local train station Mumbai (1)", "sankalp", "CC BY 4.0", "https://freesound.org/s/180429/"),
    "fs180430.mp3": ("Kurla local train station Mumbai (2)", "sankalp", "CC BY 4.0", "https://freesound.org/s/180430/"),
    "fs181118.mp3": ("Ambience near Kharghar station Mumbai", "sankalp", "CC BY 4.0", "https://freesound.org/s/181118/"),
    "fs566506.mp3": ("SFX platform & train PA + wheels (Churchgate)", "chhavi", "CC0", "https://freesound.org/s/566506/"),
    "fs338318.mp3": ("taxiride: door, engine, go", "chhavi", "CC0", "https://freesound.org/s/338318/"),
    "fs453005.mp3": ("Mumbai - Market", "Lenguaverde", "CC0", "https://freesound.org/s/453005/"),
    "fs817955.mp3": ("Mumbai city - waves and traffic", "mad_ad13", "CC BY 4.0", "https://freesound.org/s/817955/"),
    "babulnath.mp3": ("Mumbai, Babulnath temple, Malabar Hill", "Nicolas Durand", "CC BY-SA 3.0", "https://archive.org/details/aporee_30701_35311"),
    "fs451337.mp3": ("street vendor, welcome to Mumbai", "kyles", "CC0", "https://freesound.org/s/451337/"),
    "fs451501.mp3": ("covered street market, people and vendors, India", "kyles", "CC0", "https://freesound.org/s/451501/"),
    "fs451528.mp3": ("street market hall, India", "kyles", "CC0", "https://freesound.org/s/451528/"),
    "fs508473.mp3": ("bus hawkers, pani water (Delhi to Jaipur)", "SoundEnsemble", "CC0", "https://freesound.org/s/508473/"),
    "fs508875.mp3": ("bus stops at junction and hawkers come (Delhi to Jaipur)", "SoundEnsemble", "CC0", "https://freesound.org/s/508875/"),
    "fs576489.mp3": ("India, train, vendors passing through", "TRP", "CC0", "https://freesound.org/s/576489/"),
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
    # a second take of each street bed (and the causeway's own), mono to stay small: the game
    # changes take while Adi stays in one place
    "bed_market_crowd_b": ("fs451501.mp3", 40, 50, 1, 3.0, -22, 60),
    "bed_station_b": ("fs566506.mp3", 72, 50, 1, 3.0, -22, 60),
    "bed_city_traffic_b": ("fs181118.mp3", 8, 50, 1, 3.0, -23, 50),
    "bed_chawl_b": ("babulnath.mp3", 24, 50, 1, 3.0, -25, 90),
    "bed_sea_b": ("fs817955.mp3", 40, 50, 1, 3.0, -23, 60),
    "bed_causeway": ("fs451528.mp3", 18, 50, 1, 3.0, -22, 60),
}

# Real people heard in the street, five to a kind of place: call_<place>_<n>: (source, from s, to s)
CALLS = {
    "station": [("fs180429.mp3", 1.6, 6.3), ("fs180429.mp3", 13.1, 19.0), ("fs180430.mp3", 1.1, 6.9),
                ("fs180430.mp3", 9.3, 14.1), ("fs566506.mp3", 30.4, 36.9)],
    "market": [("crawford_meat.mp3", 95.7, 100.7), ("crawford_meat.mp3", 141.4, 146.8), ("crawford_meat.mp3", 148.2, 152.0),
               ("crawford_meat.mp3", 457.9, 460.3), ("fs453005.mp3", 32.2, 35.0)],
    "taxi": [("dadar_taxis.mp3", 25.5, 28.0), ("dadar_taxis.mp3", 157.1, 162.0), ("dadar_taxis.mp3", 225.5, 228.4),
             ("dadar_taxis.mp3", 251.0, 253.7), ("fs338318.mp3", 4.1, 6.6)],
    "seafront": [("fs508875.mp3", 145.5, 149.4), ("fs508875.mp3", 65.0, 68.8), ("fs508875.mp3", 150.0, 154.0),
                 ("fs508473.mp3", 35.2, 39.8), ("fs508473.mp3", 53.7, 55.5)],
    "bazaar": [("fs576489.mp3", 70.3, 73.1), ("fs576489.mp3", 45.1, 47.6), ("fs576489.mp3", 162.6, 165.6),
               ("fs576489.mp3", 624.9, 627.6), ("fs576489.mp3", 66.8, 70.0)],
    "causeway": [("fs451337.mp3", 2.0, 8.0), ("fs451337.mp3", 19.8, 27.0), ("fs451501.mp3", 11.6, 15.2),
                 ("fs451501.mp3", 132.2, 136.1), ("fs576489.mp3", 155.6, 160.1)],
    "lanes": [("fs471832.mp3", 35.9, 38.6), ("fs471832.mp3", 40.6, 43.4), ("fs576489.mp3", 731.9, 737.8),
              ("fs576489.mp3", 47.6, 52.9), ("fs576489.mp3", 57.7, 61.3)],
}


def read(path, ch, clean=""):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, *(["-af", clean] if clean else []), "-ac", str(ch), "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True).stdout          # a cut-off download still decodes up to the cut
    return np.frombuffer(raw, np.float32).reshape(-1, ch).copy()


def soft_limit(x, ceiling=0.8):
    a = np.abs(x)
    over = a > ceiling * 0.6
    k = ceiling * 0.4
    x[over] = np.sign(x[over]) * (ceiling * 0.6 + k * np.tanh((a[over] - ceiling * 0.6) / k))
    return x


def call(folder, name, src, start, end, cache={}):
    """One person calling or talking: hiss and rumble taken down, all at one loudness."""
    if src not in cache:
        cache[src] = read(os.path.join(folder, src), 1, "highpass=f=180,lowpass=f=7000,afftdn=nr=12:nf=-35")
    x = cache[src][int(start * SR):int(end * SR)].copy()
    if len(x) < int((end - start - 0.1) * SR):
        raise SystemExit("%s: %s is too short" % (name, src))
    x *= 10 ** (-19 / 20) / np.sqrt((x ** 2).mean())
    x = soft_limit(x)
    i, o = int(0.15 * SR), int(0.35 * SR)
    x[:i] *= np.linspace(0, 1, i)[:, None]
    x[-o:] *= np.linspace(1, 0, o)[:, None]
    return write(name, x, 1, 2)


def write(name, x, ch, q):
    path = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-", "-c:a", "libvorbis",
                    "-q:a", str(q), path], input=x.astype(np.float32).tobytes(), check=True)
    return os.path.getsize(path)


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
    return write(name, x, ch, 3 if ch == 2 else 2)


def credits():
    out = ["# Real recordings", "", "Cut, filtered and levelled by `tools/audio/field/cut_field.py`. Each cut keeps its source's licence.", ""]
    for src, (title, who, lic, url) in SOURCES.items():
        used = [n for n in CUTS if CUTS[n][0] == src]
        used += ["call_%s_%d" % (p, i + 1) for p in CALLS for i, c in enumerate(CALLS[p]) if c[0] == src]
        used = ", ".join(used)
        out.append('- %s: "%s" by %s, %s, %s' % (used, title, who, lic, url))
    with open(os.path.join(OUT, "CREDITS.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for name in CUTS:
        total += cut(sys.argv[1], name)
        print(name)
    for place, takes in CALLS.items():
        for i, (src, start, end) in enumerate(takes):
            total += call(sys.argv[1], "call_%s_%d" % (place, i + 1), src, start, end)
    credits()
    print("%.1f MB" % (total / 1e6))
