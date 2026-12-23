"""Synthesises the vehicle horns and the police siren as small mono WAVs in
art/audio/ (original sounds, CC BY-SA 4.0 with the rest of the art).
Standard library only:  python3 tools/audio/gen_horns.py"""
import math, os, struct, wave, random

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "audio")


def tone(freqs, dur, buzz=0.3, vib=0.0, vib_hz=6.0):
    """A horn note: summed partials, soft-clipped for the reed buzz."""
    n = int(dur * RATE)
    out = []
    ph = [0.0] * len(freqs)
    for i in range(n):
        t = i / RATE
        s = 0.0
        for k, f in enumerate(freqs):
            ff = f * (1.0 + vib * math.sin(2 * math.pi * vib_hz * t))
            ph[k] += 2 * math.pi * ff / RATE
            # square-ish wave rounded by tanh: horns are rich in odd partials
            s += math.tanh(math.sin(ph[k]) * (1.0 + buzz * 6.0))
        s /= len(freqs)
        a = min(1.0, i / (0.012 * RATE), (n - i) / (0.02 * RATE))
        out.append(s * a)
    return out


def bell(dur):
    """A struck steel bell: inharmonic partials, fast attack, long ring."""
    n = int(dur * RATE)
    parts = [(2350, 1.0), (3410, 0.6), (5120, 0.35), (6900, 0.2)]
    out = []
    for i in range(n):
        t = i / RATE
        s = sum(a * math.sin(2 * math.pi * f * t) * math.exp(-t * (6 + f / 900)) for f, a in parts)
        out.append(s * min(1.0, i / (0.002 * RATE)))
    return out


def silence(dur):
    return [0.0] * int(dur * RATE)


def write(name, samples, gain=0.7):
    peak = max(1e-6, max(abs(x) for x in samples))
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(x / peak * gain * 32767)) for x in samples))
    print(path, len(samples) / RATE, "s")


def main():
    os.makedirs(OUT, exist_ok=True)
    # thin "titi" of scooters and bikes
    write("horn_scooter", tone([2100], 0.09, 0.2) + silence(0.05) + tone([2100], 0.14, 0.2))
    write("horn_bike", tone([1500, 1880], 0.32, 0.35))
    # the auto's nasal bulb-and-electric beep
    write("horn_auto", tone([1250], 0.08, 0.5) + silence(0.04) + tone([1250], 0.08, 0.5) + silence(0.04) + tone([1250], 0.16, 0.5))
    # car: twin-tone disc horns; taxi: the older, buzzier pair
    write("horn_car", tone([420, 510], 0.45, 0.35))
    write("horn_taxi", tone([330, 415], 0.5, 0.6, 0.004))
    # tempo: the musical horn, a little tune
    tune = []
    for f, d in [(523, 0.13), (659, 0.13), (784, 0.13), (659, 0.13), (880, 0.3)]:
        tune += tone([f, f * 2.01], d, 0.25) + silence(0.02)
    write("horn_truck", tune)
    # deep air horn for buses and the SUV
    write("horn_air", tone([185, 233, 277], 0.7, 0.5))
    # tiny car: one thin beep pair; cycles: a thumb bell, two struck rings
    write("horn_small", tone([620, 740], 0.12, 0.3) + silence(0.05) + tone([620, 740], 0.2, 0.3))
    write("bell", bell(0.45) + bell(0.6), 0.6)
    # two-tone police siren, one loopable cycle (hi-lo)
    write("siren", tone([960], 0.5, 0.15, 0.01) + tone([720], 0.5, 0.15, 0.01), 0.55)


if __name__ == "__main__":
    main()
