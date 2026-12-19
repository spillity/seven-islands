"""Synthesised instruments and a tiny mixer for the Bombay Tera Adda score.

Everything here is generated from maths (numpy/scipy): no samples, no
soundfonts. Original work of the project, CC BY-SA 4.0 like the rest of art/.

Conventions: SR = 32000, mono notes are 1-D float arrays, stereo is (2, n).
Every note is rendered once as a whole array and mixed in; there are no
per-sample Python loops.
"""
import functools
import os
import subprocess

import numpy as np
from scipy import signal
from scipy.io import wavfile
from scipy.ndimage import maximum_filter1d, uniform_filter1d

SR = 32000
NYQ = SR / 2


def mtof(m):
    return 440.0 * 2.0 ** ((np.asarray(m, dtype=float) - 69.0) / 12.0)


def tarr(dur):
    return np.arange(int(round(dur * SR))) / SR


def rng_for(*key):
    h = 0
    for k in key:
        for ch in str(k):
            h = (h * 131 + ord(ch)) % (2 ** 31 - 1)
    return np.random.default_rng(h)


# ---------------------------------------------------------------- filters
@functools.lru_cache(maxsize=512)
def _sos(kind, f1, f2=None, order=2):
    if kind == "bp":
        lo = max(20.0, f1)
        hi = min(f2, NYQ * 0.95)
        return signal.butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    f1 = min(max(f1, 15.0), NYQ * 0.95)
    return signal.butter(order, f1, btype=kind, fs=SR, output="sos")


def lp(x, fc, order=2):
    return signal.sosfilt(_sos("low", float(fc), None, order), x, axis=-1)


def hp(x, fc, order=2):
    return signal.sosfilt(_sos("high", float(fc), None, order), x, axis=-1)


def bp(x, f1, f2, order=2):
    return signal.sosfilt(_sos("bp", float(f1), float(f2), order), x, axis=-1)


def fade(x, fin=0.002, fout=0.01):
    n = x.shape[-1]
    a = min(n, int(fin * SR))
    b = min(n, int(fout * SR))
    x = x.copy()
    if a > 0:
        x[..., :a] *= np.linspace(0, 1, a)
    if b > 0:
        x[..., n - b:] *= np.linspace(1, 0, b)
    return x


def noise(n, seed):
    return np.random.default_rng(seed).standard_normal(n)


# ------------------------------------------------------------- wavetables
TABN = 4096


def make_table(amps, phases=None):
    amps = np.asarray(amps, dtype=float)
    spec = np.zeros(TABN // 2 + 1, dtype=complex)
    k = min(len(amps), TABN // 2 - 1)
    ph = np.zeros(k) if phases is None else np.asarray(phases)[:k]
    spec[1:k + 1] = -1j * amps[:k] * np.exp(1j * ph) * TABN / 2
    tab = np.fft.irfft(spec, TABN)
    return np.append(tab, tab[0])


def osc(table, phase):
    p = np.mod(phase, 1.0) * TABN
    i = p.astype(np.int64)
    fr = p - i
    return table[i] * (1.0 - fr) + table[i + 1] * fr


def harm_amps(f0, tilt=1.0, formants=(), fmax=13000.0, nmax=200, odd=1.0):
    kmax = int(max(1, min(nmax, fmax // max(f0, 1.0))))
    k = np.arange(1, kmax + 1, dtype=float)
    a = k ** (-tilt)
    if odd != 1.0:
        a[1::2] *= odd  # scale even harmonics
    if formants:
        g = np.ones_like(k) * 0.15
        for fc, bw, gain in formants:
            g += gain / (1.0 + ((k * f0 - fc) / bw) ** 2)
        a *= g
    return a / np.sqrt(np.sum(a ** 2))


def phase_from_freq(freq):
    return np.cumsum(freq) / SR


# ------------------------------------------------------------- envelopes
def env_adsr(n, a=0.01, d=0.1, s=0.7, r=0.1, hold=None):
    """hold = seconds until release starts (default: n - r)."""
    t = np.arange(n) / SR
    if hold is None:
        hold = n / SR - r
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    rel = np.clip((t - hold) / max(r, 1e-4), 0, 1)
    return e * (1 - rel) ** 2


def smooth(x, tau):
    if tau <= 0:
        return x
    a = np.exp(-1.0 / (tau * SR))
    y = signal.lfilter([1 - a], [1, -a], x)
    return y


# ----------------------------------------------------------------- drums
def membrane(f0, dur, modes, bend=0.0, bend_tau=0.04, noise_amt=0.0,
             noise_band=(200, 4000), noise_tau=0.01, seed=0, drive=0.0, click=0.0):
    """modes: list of (ratio, decay_s, amp). Pitch starts at f0*(1+bend)."""
    t = tarr(dur)
    out = np.zeros_like(t)
    bendc = 1.0 + bend * np.exp(-t / bend_tau)
    for ratio, dec, amp in modes:
        f = f0 * ratio * bendc
        if f[0] >= NYQ:
            continue
        out += amp * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / dec)
    if noise_amt:
        nz = bp(noise(len(t), seed), *noise_band) * np.exp(-t / noise_tau)
        out += noise_amt * nz / (np.std(nz[: max(64, int(noise_tau * SR))]) + 1e-9) * 0.3
    if click:
        c = hp(noise(len(t), seed + 7), 2000) * np.exp(-t / 0.0015)
        out += click * c * 0.5
    if drive:
        out = np.tanh(out * (1 + drive)) / np.tanh(1 + drive)
    return fade(out, 0.0005, 0.02)


DRUM_MODES = [1.0, 1.594, 2.136, 2.296, 2.653, 2.918, 3.156, 3.501]


def _hitvar(seed, v):
    r = np.random.default_rng(seed * 17 + v)
    return 1 + r.uniform(-0.015, 0.015), r.uniform(0.9, 1.1)


@functools.lru_cache(maxsize=None)
def dhol_dha(v=0, pitch=68.0):
    fm, dm = _hitvar(1, v)
    modes = [(r, d * dm, a) for r, d, a in zip(
        DRUM_MODES, [0.36, 0.2, 0.15, 0.12, 0.1, 0.08, 0.07, 0.05],
        [1.0, 0.55, 0.35, 0.3, 0.2, 0.15, 0.1, 0.08])]
    x = membrane(pitch * fm, 1.2, modes, bend=0.6, bend_tau=0.03, noise_amt=0.6,
                 noise_band=(80, 1800), noise_tau=0.012, seed=11 + v, drive=1.5, click=0.3)
    return x


@functools.lru_cache(maxsize=None)
def dhol_tin(v=0, pitch=310.0):
    fm, dm = _hitvar(2, v)
    modes = [(r, d * dm, a) for r, d, a in zip(
        DRUM_MODES, [0.16, 0.1, 0.08, 0.07, 0.05, 0.04, 0.03, 0.03],
        [1.0, 0.7, 0.5, 0.45, 0.35, 0.25, 0.2, 0.15])]
    x = membrane(pitch * fm, 0.45, modes, bend=0.08, bend_tau=0.01, noise_amt=1.3,
                 noise_band=(1500, 9000), noise_tau=0.008, seed=21 + v, click=1.0)
    return x


@functools.lru_cache(maxsize=None)
def tasha(v=0, accent=False):
    fm, dm = _hitvar(3, v)
    modes = [(r, d * dm, a) for r, d, a in zip(
        DRUM_MODES, [0.07, 0.05, 0.04, 0.035, 0.03, 0.03],
        [1.0, 0.8, 0.6, 0.6, 0.4, 0.3])]
    x = membrane(640 * fm, 0.3, modes, bend=0.05, bend_tau=0.005,
                 noise_amt=2.4 if accent else 1.8, noise_band=(1800, 11000),
                 noise_tau=0.035 if accent else 0.022, seed=31 + v, click=1.2)
    return x * (1.0 if accent else 0.6)


@functools.lru_cache(maxsize=None)
def dholak(stroke="ga", v=0):
    fm, dm = _hitvar(4, v)
    if stroke == "ga":  # bass side, palm, slight upward bend
        t = tarr(0.7)
        f = 105 * fm * (1 + 0.25 * (1 - np.exp(-t / 0.08)))
        x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (0.32 * dm))
        x += 0.3 * np.sin(2 * np.pi * np.cumsum(f * 2.1) / SR) * np.exp(-t / 0.1)
        x += 0.2 * lp(noise(len(t), 41 + v), 900) * np.exp(-t / 0.01)
        return fade(np.tanh(x * 1.6), 0.0005, 0.02)
    if stroke == "ka":  # muted bass slap
        modes = [(1, 0.04, 1.0), (1.6, 0.03, 0.5)]
        return membrane(140 * fm, 0.2, modes, noise_amt=0.8, noise_band=(300, 2500),
                        noise_tau=0.01, seed=43 + v)
    if stroke == "ta":  # treble ring
        modes = [(r, d * dm, a) for r, d, a in zip(
            [1, 1.52, 2.0, 2.48, 3.0], [0.14, 0.09, 0.07, 0.05, 0.04], [1, 0.6, 0.5, 0.3, 0.2])]
        return membrane(430 * fm, 0.4, modes, noise_amt=1.0, noise_band=(1500, 7000),
                        noise_tau=0.006, seed=45 + v, click=0.6)
    # "ti": muted treble tap
    modes = [(1, 0.03, 1), (1.5, 0.02, 0.6), (2.1, 0.02, 0.4)]
    return 0.6 * membrane(480 * fm, 0.15, modes, noise_amt=1.2, noise_band=(2000, 8000),
                          noise_tau=0.005, seed=47 + v, click=0.5)


TABLA_SA = 277.0  # dayan tuned to C#4-ish, retuned per piece with tabla(..., sa=)


@functools.lru_cache(maxsize=None)
def tabla(stroke="na", v=0, sa=TABLA_SA):
    fm, dm = _hitvar(5, v)
    t = None

    def dayan(amps, decs, click=0.6, nz=0.5, dur=1.0):
        modes = [(k, d * dm, a) for k, d, a in zip([1, 2, 3, 4, 5, 6], decs, amps)]
        return membrane(sa * fm, dur, modes, bend=0.01, bend_tau=0.005, noise_amt=nz,
                        noise_band=(1500, 8000), noise_tau=0.004, seed=51 + v, click=click)

    def bayan(glide=0.35, dec=0.55, dur=1.0, f0=95.0):
        tt = tarr(dur)
        f = f0 * fm * (1 + glide * (1 - np.exp(-tt / 0.12)))
        x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / (dec * dm))
        x += 0.25 * np.sin(2 * np.pi * np.cumsum(f * 1.98) / SR) * np.exp(-tt / (dec * 0.4))
        x += 0.15 * lp(noise(len(tt), 53 + v), 700) * np.exp(-tt / 0.008)
        return fade(np.tanh(1.3 * x), 0.0008, 0.03)

    if stroke == "na":
        return dayan([0.35, 1.0, 0.6, 0.45, 0.25, 0.1], [0.12, 0.45, 0.3, 0.22, 0.15, 0.1])
    if stroke == "tin":
        return dayan([1.0, 0.45, 0.25, 0.12, 0.05, 0.02], [0.55, 0.35, 0.2, 0.1, 0.06, 0.04], click=0.3)
    if stroke == "tun":
        return dayan([1.0, 0.2, 0.05, 0, 0, 0], [0.7, 0.2, 0.1, 0.1, 0.1, 0.1], click=0.2, nz=0.3)
    if stroke == "ti":
        return 0.7 * dayan([0.6, 0.5, 0.4, 0.3, 0.2, 0.1], [0.03, 0.025, 0.02, 0.02, 0.015, 0.01],
                           click=0.8, nz=1.0, dur=0.15)
    if stroke == "ge":
        return bayan()
    if stroke == "ghe_slide":
        return bayan(glide=0.7, dec=0.8, dur=1.2)
    if stroke == "ka":
        tt = tarr(0.12)
        x = lp(noise(len(tt), 55 + v), 1200) * np.exp(-tt / 0.012)
        x += np.sin(2 * np.pi * 120 * tt) * np.exp(-tt / 0.02)
        return 0.6 * fade(x / np.max(np.abs(x)), 0.0005, 0.01)
    if stroke == "dha":
        a, b = tabla("na", v, sa), tabla("ge", v, sa)
        return _sum(a, 0.9 * b)
    if stroke == "dhin":
        a, b = tabla("tin", v, sa), tabla("ge", v, sa)
        return _sum(a, 0.9 * b)
    raise ValueError(stroke)


def _sum(a, b):
    n = max(len(a), len(b))
    out = np.zeros(n)
    out[: len(a)] += a
    out[: len(b)] += b
    return out


@functools.lru_cache(maxsize=None)
def manjira(v=0):
    t = tarr(1.4)
    fm, _ = _hitvar(6, v)
    x = np.zeros_like(t)
    for f, d, a in [(2310, 0.9, 1), (3720, 0.6, 0.7), (5180, 0.45, 0.5), (6630, 0.3, 0.35), (8090, 0.2, 0.2)]:
        x += a * np.sin(2 * np.pi * f * fm * t + v) * np.exp(-t / d)
    x *= 1 + 0.2 * np.sin(2 * np.pi * 6 * t)  # two cups beating
    x += 0.3 * hp(noise(len(t), 61 + v), 4000) * np.exp(-t / 0.004)
    return 0.35 * fade(x, 0.0003, 0.05)


@functools.lru_cache(maxsize=None)
def jhanj(v=0, open_=True, dur=None):
    """Big hand cymbal used in dhol-tasha pathaks / generic crash."""
    d = dur or (1.6 if open_ else 0.18)
    t = tarr(d)
    fm, _ = _hitvar(7, v)
    metal = np.zeros_like(t)
    for f in [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]:
        metal += np.sign(np.sin(2 * np.pi * f * 2.3 * fm * t + f))
    x = hp(metal, 5000) * 0.25 + hp(noise(len(t), 71 + v), 3500)
    tau = 0.55 if open_ else 0.05
    x *= np.exp(-t / tau) * (1 - np.exp(-t / 0.002))
    return 0.25 * fade(x, 0.0005, 0.05)


# 808 / hip-hop kit
@functools.lru_cache(maxsize=None)
def kick808(v=0, dec=0.55, punch=1.0):
    t = tarr(dec * 2.2)
    f = 48 + 130 * punch * np.exp(-t / 0.028)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / dec)
    x += 0.15 * hp(noise(len(t), 81 + v), 1500) * np.exp(-t / 0.002)
    return fade(np.tanh(1.8 * x) / np.tanh(1.8), 0.0005, 0.03)


@functools.lru_cache(maxsize=None)
def kick_boom(v=0):
    t = tarr(0.5)
    f = 55 + 90 * np.exp(-t / 0.02)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.2)
    x += 0.35 * lp(noise(len(t), 83 + v), 3000) * np.exp(-t / 0.004)
    return fade(np.tanh(2.2 * x) / np.tanh(2.2), 0.0005, 0.03)


@functools.lru_cache(maxsize=None)
def snare(v=0, tone=190.0, snappy=1.0, dec=0.16):
    t = tarr(0.45)
    x = 0.6 * np.sin(2 * np.pi * tone * t) * np.exp(-t / 0.05)
    x += 0.3 * np.sin(2 * np.pi * tone * 1.73 * t) * np.exp(-t / 0.03)
    nz = bp(noise(len(t), 85 + v), 1200, 9000) * np.exp(-t / dec)
    x += snappy * 0.7 * nz / np.max(np.abs(nz))
    return 0.8 * fade(x, 0.0005, 0.03)


@functools.lru_cache(maxsize=None)
def clap(v=0):
    t = tarr(0.4)
    e = np.zeros_like(t)
    for k, d in enumerate([0, 0.011, 0.023]):
        e += np.where(t >= d, np.exp(-(t - d) / 0.006), 0) * (0.8 + 0.1 * k)
    e += np.where(t >= 0.03, np.exp(-(t - 0.03) / 0.12), 0) * 0.6
    x = bp(noise(len(t), 87 + v), 900, 3200) * e
    return 0.6 * fade(x / np.max(np.abs(x)), 0.0003, 0.03)


@functools.lru_cache(maxsize=None)
def hat(v=0, open_=False):
    d = 0.5 if open_ else 0.08
    t = tarr(d)
    metal = np.zeros_like(t)
    for f in [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]:
        metal += np.sign(np.sin(2 * np.pi * f * 1.7 * t + f))
    x = hp(metal, 7000, 4) * 0.5 + hp(noise(len(t), 89 + v), 8000) * 0.5
    x *= np.exp(-t / (0.12 if open_ else 0.018))
    return 0.35 * fade(x / np.max(np.abs(x)), 0.0003, 0.01)


@functools.lru_cache(maxsize=None)
def shaker(v=0):
    t = tarr(0.09)
    x = bp(noise(len(t), 91 + v), 3000, 10000) * np.sin(np.pi * t / t[-1]) ** 2
    return 0.25 * x / np.max(np.abs(x))


# ------------------------------------------------------------ plucked
def ks_string(f0, dur, decay=2.0, bright=0.6, pos=0.18, seed=0, damp=0.5):
    """Karplus-Strong with fractional delay (all-pass), via one lfilter call."""
    P = SR / f0
    N = int(P - 0.5)
    frac = P - 0.5 - N
    if frac < 0.1:
        N -= 1
        frac += 1.0
    a = (1 - frac) / (1 + frac)
    g = 10 ** (-3.0 / (decay * f0))
    # loss filter (1-d) + d z^-1 averaging with weight damp
    d = 0.5 * damp
    # A(z) = (1 + a z^-1) - g * [(1-d) + d z^-1] * (a + z^-1) * z^-N
    den = np.zeros(N + 3)
    den[0] = 1.0
    den[1] = a
    loss = np.convolve([1 - d, d], [a, 1.0])  # length 3
    den[N:N + 3] -= g * loss
    num = np.array([1.0, a])
    n = int(dur * SR)
    L = max(2, int(round(P)))
    exc = np.random.default_rng(seed).uniform(-1, 1, L)
    exc = lp(exc, 800 + bright * 9000, 1)
    # pluck position comb
    pdel = max(1, int(pos * L))
    exc[pdel:] -= exc[:-pdel] * 0.9
    x = np.zeros(n)
    x[:L] = exc
    y = signal.lfilter(num, den, x)
    return y / (np.max(np.abs(y[: min(n, 4 * L)])) + 1e-9)


def sitar_note(f0, dur=2.5, v=0, buzz=0.55):
    y = ks_string(f0, dur, decay=2.2, bright=0.9, pos=0.1, seed=101 + v, damp=0.35)
    # jawari: amplitude-dependent bright buzz from the curved bridge
    b = hp(np.sign(y) * y * y, 1500)
    y = y + buzz * b * 1.6
    y = y * (1 - np.exp(-np.arange(len(y)) / (0.0008 * SR)))
    return 0.7 * fade(y, 0.0, 0.05)


def santoor_note(f0, dur=2.5, v=0):
    a = ks_string(f0, dur, decay=2.6, bright=0.8, pos=0.2, seed=111 + v, damp=0.3)
    b = ks_string(f0 * 1.0018, dur, decay=2.4, bright=0.8, pos=0.23, seed=112 + v, damp=0.3)
    t = np.arange(len(a)) / SR
    y = a + b + 0.3 * hp(noise(len(a), 113 + v), 3000) * np.exp(-t / 0.002)
    return 0.45 * fade(y, 0.0, 0.05)


def mandolin_note(f0, dur=0.6, v=0):
    a = ks_string(f0, dur, decay=0.9, bright=0.95, pos=0.12, seed=121 + v, damp=0.25)
    b = ks_string(f0 * 1.0025, dur, decay=0.9, bright=0.95, pos=0.14, seed=122 + v, damp=0.25)
    return 0.4 * fade(a + b, 0.0, 0.03)


def pluck_bass(f0, dur=1.0, v=0):
    y = ks_string(f0, dur + 0.2, decay=1.2, bright=0.25, pos=0.25, seed=131 + v, damp=0.8)
    y = lp(y, 1200)
    return 0.8 * fade(y[: int(dur * SR)], 0.002, 0.04)


# ------------------------------------------------------------ keys / pads
def harmonium_note(m, dur, vel=1.0, seed=0):
    """Reed organ: two reed banks slightly detuned (beating) + bellows wobble."""
    f0 = float(mtof(m))
    n = int((dur + 0.12) * SR)
    t = np.arange(n) / SR
    amps = harm_amps(f0, tilt=0.75, formants=((900, 500, 1.0), (2600, 900, 0.6)), fmax=9000)
    tab = make_table(amps)
    wob = 1 + 0.0007 * np.sin(2 * np.pi * 0.9 * t + seed)
    x = osc(tab, f0 * wob * t) + 0.8 * osc(tab, f0 * 1.0021 * t + 0.3)
    x += 0.35 * osc(make_table(harm_amps(f0 / 2, tilt=0.9, fmax=5000)), f0 / 2 * 0.9995 * t + 0.1)
    e = env_adsr(n, a=0.05, d=0.3, s=0.85, r=0.1, hold=dur)
    e *= 1 + 0.03 * np.sin(2 * np.pi * 4.3 * t + seed)
    return 0.22 * vel * x * e


def strings_chord(midis, dur, vel=1.0, seed=0, bright=0.5, attack=0.35, release=0.6):
    """Synth string ensemble; returns stereo."""
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    out = np.zeros((2, n))
    rr = np.random.default_rng(seed)
    for m in midis:
        f0 = float(mtof(m))
        amps = harm_amps(f0, tilt=1.0, formants=((600 + 2000 * bright, 1500, 1.0),),
                         fmax=4000 + 7000 * bright)
        tab = make_table(amps)
        for k, det in enumerate([-0.006, -0.0025, 0.0, 0.003, 0.0065]):
            vib = 1 + 0.0025 * np.sin(2 * np.pi * (4.8 + 0.4 * k) * t + rr.uniform(0, 6))
            x = osc(tab, np.cumsum(f0 * (1 + det) * vib) / SR + rr.uniform())
            pan = (k - 2) / 2.2
            out[0] += x * np.cos((pan + 1) * np.pi / 4)
            out[1] += x * np.sin((pan + 1) * np.pi / 4)
    e = env_adsr(n, a=attack, d=0.5, s=0.9, r=release, hold=dur)
    return 0.07 * vel * out * e / np.sqrt(len(midis))


def epiano_note(m, dur, vel=1.0, seed=0):
    f0 = float(mtof(m))
    n = int((dur + 0.6) * SR)
    t = np.arange(n) / SR
    idx = (0.4 + 1.6 * vel) * np.exp(-t / 0.35) + 0.15
    x = np.sin(2 * np.pi * f0 * t + idx * np.sin(2 * np.pi * f0 * t))
    x += 0.12 * vel * np.sin(2 * np.pi * f0 * 7.03 * t) * np.exp(-t / 0.04)
    e = np.exp(-t / (1.2 + 200 / f0)) * (1 - np.exp(-t / 0.002))
    rel = np.clip((t - dur) / 0.25, 0, 1)
    return 0.3 * vel * x * e * (1 - rel)


def bass_note(m, dur, vel=1.0, bright=0.4, sub=0.7):
    f0 = float(mtof(m))
    n = int((dur + 0.05) * SR)
    t = np.arange(n) / SR
    dark = make_table(harm_amps(f0, tilt=1.6, fmax=600))
    brt = make_table(harm_amps(f0, tilt=1.0, fmax=3500))
    ph = f0 * t
    fe = bright * np.exp(-t / 0.08)
    x = (1 - fe) * osc(dark, ph) + fe * osc(brt, ph) + sub * np.sin(2 * np.pi * ph)
    e = env_adsr(n, a=0.004, d=0.25, s=0.75, r=0.05, hold=dur)
    return 0.35 * vel * np.tanh(1.2 * x) * e


def bass808(m, dur, vel=1.0, glide_from=None):
    f0 = float(mtof(m))
    n = int((dur + 0.08) * SR)
    t = np.arange(n) / SR
    f = np.full(n, f0)
    if glide_from is not None:
        f = f0 + (float(mtof(glide_from)) - f0) * np.exp(-t / 0.06)
    f = f * (1 + 0.4 * np.exp(-t / 0.012))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR)
    x = np.tanh(2.0 * x) / np.tanh(2.0)
    e = np.exp(-t / 1.5) * (1 - np.exp(-t / 0.002))
    rel = np.clip((t - dur) / 0.06, 0, 1)
    return 0.5 * vel * x * e * (1 - rel)


def brass_chord(midis, dur, vel=1.0, seed=0, bright=0.8):
    n = int((dur + 0.2) * SR)
    t = np.arange(n) / SR
    out = np.zeros((2, n))
    for j, m in enumerate(midis):
        f0 = float(mtof(m))
        dark = make_table(harm_amps(f0, tilt=1.6, fmax=2000))
        brt = make_table(harm_amps(f0, tilt=0.7, formants=((1300, 700, 1.2),), fmax=9000))
        for k, det in enumerate([-0.003, 0.0, 0.0035]):
            vib = 1 + 0.003 * np.sin(2 * np.pi * 5.5 * t + k + j) * np.clip(t / 0.4, 0, 1)
            ph = np.cumsum(f0 * (1 + det) * vib) / SR + 0.37 * k
            fe = np.clip(bright * (0.6 + 0.4 * np.exp(-t / 0.12)) * min(1, vel + 0.2), 0, 1)
            x = (1 - fe) * osc(dark, ph) + fe * osc(brt, ph)
            pan = (k - 1) * 0.5
            out[0] += x * np.cos((pan + 1) * np.pi / 4)
            out[1] += x * np.sin((pan + 1) * np.pi / 4)
    e = env_adsr(n, a=0.03, d=0.2, s=0.8, r=0.15, hold=dur)
    return 0.12 * vel * out * e / np.sqrt(len(midis))


def stab(midis, dur=0.25, vel=1.0):
    """Short supersaw synth stab, stereo."""
    n = int((dur + 0.15) * SR)
    t = np.arange(n) / SR
    out = np.zeros((2, n))
    for m in midis:
        f0 = float(mtof(m))
        brt = make_table(harm_amps(f0, tilt=1.0, fmax=9000))
        for k, det in enumerate([-0.008, -0.003, 0.003, 0.008]):
            x = osc(brt, f0 * (1 + det) * t + 0.21 * k)
            pan = (k - 1.5) / 1.6
            out[0] += x * np.cos((pan + 1) * np.pi / 4)
            out[1] += x * np.sin((pan + 1) * np.pi / 4)
    e = np.exp(-t / (dur * 0.6)) * (1 - np.exp(-t / 0.002))
    return 0.1 * vel * out * e / np.sqrt(len(midis))


# ------------------------------------------------------ legato voices
TIMBRES = {
    # name: (tilt, formants, fmax, vib_rate, vib_depth_semi, glide_s, breath)
    "shehnai": dict(tilt=0.45, formants=((1100, 350, 1.6), (2700, 600, 0.9), (4200, 800, 0.4)),
                    fmax=11000, vib_rate=5.6, vib=0.22, glide=0.05, breath=0.05, odd=0.85,
                    attack=0.03, gain=0.18),
    "bansuri": dict(tilt=2.4, formants=(), fmax=6000, vib_rate=4.6, vib=0.16, glide=0.06,
                    breath=0.35, odd=1.0, attack=0.06, gain=0.3),
    "voice_aa": dict(tilt=1.2, formants=((750, 90, 3.0), (1180, 110, 2.0), (2700, 160, 1.0)),
                     fmax=7000, vib_rate=5.2, vib=0.25, glide=0.08, breath=0.04, odd=1.0,
                     attack=0.12, gain=0.25),
    "voice_oo": dict(tilt=1.4, formants=((380, 70, 3.0), (900, 100, 1.4), (2500, 160, 0.4)),
                     fmax=6000, vib_rate=5.0, vib=0.25, glide=0.08, breath=0.03, odd=1.0,
                     attack=0.15, gain=0.28),
    "lead": dict(tilt=1.0, formants=((1800, 1500, 0.8),), fmax=9000, vib_rate=5.8, vib=0.15,
                 glide=0.03, breath=0.0, odd=0.15, attack=0.008, gain=0.16),
    "brass": dict(tilt=0.8, formants=((1200, 600, 1.2),), fmax=8000, vib_rate=5.3, vib=0.12,
                  glide=0.04, breath=0.02, odd=1.0, attack=0.04, gain=0.18),
}


def legato(notes, timbre="bansuri", t_tail=0.5, seed=0, legato_frac=0.97):
    """Render one continuous monophonic voice.

    notes: list of (t_start_s, dur_s, midi, vel, slide) with times relative to the
    phrase start. slide=True makes the pitch glide (meend) into this note.
    Returns mono signal starting at t=0.
    """
    p = TIMBRES[timbre]
    end = max(s + d for s, d, *_ in notes) + t_tail
    n = int(end * SR)
    t = np.arange(n) / SR
    pitch = np.zeros(n)
    amp = np.zeros(n)
    onset = np.zeros(n, dtype=np.int64)
    first = int(notes[0][0] * SR)
    pitch[:first] = notes[0][2]
    slide_mask = np.zeros(n)
    for i, (s, d, m, vel, *rest) in enumerate(notes):
        a = int(s * SR)
        b = int((s + d) * SR)
        nxt = int(notes[i + 1][0] * SR) if i + 1 < len(notes) else n
        pitch[a:max(b, nxt) if i + 1 < len(notes) else n] = m
        bb = a + int((b - a) * legato_frac)
        amp[a:bb] = vel
        onset[a:] = a
        if rest and rest[0]:
            slide_mask[a:a + int(0.25 * SR)] = 1
    # pitch: quick glide normally, slow meend where requested
    fast = smooth(pitch - pitch[0], p["glide"] * 0.35) + pitch[0]
    slow = smooth(pitch - pitch[0], 0.09) + pitch[0]
    sm = smooth(slide_mask, 0.02)
    pc = fast * (1 - sm) + slow * sm
    since = t - onset / SR
    vdepth = p["vib"] * np.clip((since - 0.18) / 0.35, 0, 1)
    rr = np.random.default_rng(seed)
    vib = vdepth * np.sin(2 * np.pi * p["vib_rate"] * t + rr.uniform(0, 6))
    vib += 0.03 * smooth(rr.standard_normal(n), 0.05) * 3
    freq = mtof(pc + vib)
    env = smooth(amp, p["attack"])
    env = smooth(env, 0.012)
    med = float(mtof(np.median([x[2] for x in notes])))
    dark = make_table(harm_amps(med, tilt=p["tilt"] + 0.6, formants=p["formants"], fmax=p["fmax"] * 0.5, odd=p["odd"]))
    brt = make_table(harm_amps(med, tilt=p["tilt"], formants=p["formants"], fmax=p["fmax"], odd=p["odd"]))
    ph = phase_from_freq(freq)
    w = np.clip(env, 0, 1) ** 1.5
    x = (1 - w) * osc(dark, ph) + w * osc(brt, ph)
    x *= env
    if p["breath"]:
        nz = noise(n, 900 + seed)
        if timbre == "bansuri":
            br = bp(nz, med * 0.8, med * 3.5) * 0.6 + hp(nz, 4000) * 0.25
        else:
            br = bp(nz, 1000, 6000)
        # chiff at onsets
        chiff = np.exp(-np.clip(since, 0, None) / 0.04) * (amp > 0)
        x += p["breath"] * br * (env * 0.5 + chiff * 0.6) * 0.5
    return p["gain"] * fade(x, 0.002, 0.05)


# ------------------------------------------------------------ fx
def riser(dur=2.0, f_start=300, f_end=3000, seed=0):
    t = tarr(dur)
    nz = noise(len(t), 1300 + seed)
    # crossfade 4 bands for a sweeping noise
    bands = np.geomspace(f_start, f_end, 5)
    out = np.zeros_like(t)
    pos = t / dur * (len(bands) - 1)
    for i, f in enumerate(bands):
        w = np.clip(1 - np.abs(pos - i), 0, 1)
        out += w * bp(nz, f * 0.7, f * 1.4)
    tone = np.sin(2 * np.pi * np.cumsum(np.geomspace(f_start / 3, f_end / 3, len(t))) / SR)
    e = (t / dur) ** 2
    return 0.3 * fade((out / (np.std(out) + 1e-9) * 0.3 + 0.2 * tone) * e, 0.01, 0.01)


def crackle(dur, seed=0, density=12):
    n = int(dur * SR)
    r = np.random.default_rng(1400 + seed)
    x = 0.02 * lp(hp(r.standard_normal(n), 300), 5000)
    k = r.poisson(density * dur)
    pos = r.integers(0, n - 50, k)
    for p0, a in zip(pos, r.uniform(0.05, 0.3, k) * r.choice([-1, 1], k)):
        x[p0:p0 + 3] += a * np.array([1, -0.6, 0.3])
    return x


# --------------------------------------------------------------- reverb
@functools.lru_cache(maxsize=8)
def make_ir(rt60=1.6, length=2.4, seed=5, predelay=0.018):
    t = tarr(length)
    r = np.random.default_rng(seed)
    ir = np.zeros((2, len(t)))
    for c in range(2):
        nz = r.standard_normal(len(t))
        bright = lp(nz, 7000)
        darkn = lp(nz, 1800)
        w = np.clip(t / rt60, 0, 1)
        tail = (bright * (1 - w) + darkn * w) * 10 ** (-3 * t / rt60)
        tail *= np.clip(t / 0.04, 0, 1)
        ir[c] = tail
        for d, g in [(0.007, 0.5), (0.013, 0.4), (0.021, 0.35), (0.029, 0.3), (0.037, 0.25)]:
            ir[c, int((d + 0.002 * c) * SR)] += g * r.choice([-1, 1]) * 6
    pd = int(predelay * SR)
    ir = np.concatenate([np.zeros((2, pd)), ir], axis=1)
    return ir / np.sqrt(np.sum(ir ** 2) / 2) * 0.9


def reverb(x, rt60=1.6):
    ir = make_ir(rt60)
    return np.stack([signal.oaconvolve(x[0], ir[0])[: x.shape[1]],
                     signal.oaconvolve(x[1], ir[1])[: x.shape[1]]])


# ----------------------------------------------------------------- mixer
class Mix:
    def __init__(self, dur, loop=False, tail=3.0, rt60=1.6, loop_start=0.0):
        self.dur = dur
        self.loop = loop
        self.loop_start = loop_start
        self.n_body = int(round(dur * SR))
        self.n = self.n_body + int(tail * SR)
        self.dry = np.zeros((2, self.n))
        self.send = np.zeros((2, self.n))
        self.rt60 = rt60
        self.buses = {}

    def bus(self, name):
        if name not in self.buses:
            self.buses[name] = np.zeros((2, self.n))
        return self.buses[name]

    def add(self, sig, t, gain=1.0, pan=0.0, rev=0.15, bus=None):
        sig = np.asarray(sig)
        if sig.ndim == 1:
            th = (np.clip(pan, -1, 1) + 1) * np.pi / 4
            st = np.stack([sig * np.cos(th), sig * np.sin(th)]) * np.sqrt(2)
        else:
            st = sig.copy()
            if pan:
                st[0] *= np.sqrt(max(0.0, 1 - pan))
                st[1] *= np.sqrt(max(0.0, 1 + pan))
        st = st * gain
        i = int(round(t * SR))
        if i < 0:
            if self.loop:
                i = int(round((t + self.dur - self.loop_start) * SR))
            else:
                st = st[:, -i:]
                i = 0
        m = min(st.shape[1], self.n - i)
        if m <= 0:
            return
        target = self.dry if bus is None else self.bus(bus)
        target[:, i:i + m] += st[:, :m]
        if rev:
            self.send[:, i:i + m] += st[:, :m] * rev

    def render(self, bus_fx=None):
        out = self.dry.copy()
        for name, b in self.buses.items():
            out += bus_fx[name](b) if bus_fx and name in bus_fx else b
        out += reverb(self.send, self.rt60)
        if self.loop:
            tail = out[:, self.n_body:]
            ls = int(round(self.loop_start * SR))
            k = min(tail.shape[1], self.n_body - ls)
            out[:, ls:ls + k] += tail[:, :k]
            out = out[:, : self.n_body]
        return out


def sidechain_env(n, times, depth=0.5, rel=0.18):
    """Ducking envelope (array length n) triggered at the given times."""
    e = np.zeros(n)
    for t0 in times:
        i = int(t0 * SR)
        if 0 <= i < n:
            e[i] = 1.0
    a = np.exp(-1.0 / (rel * SR))
    env = signal.lfilter([1.0], [1, -a], e)
    return 1 - depth * np.clip(env, 0, 1)


# ---------------------------------------------------------------- master
def master(x, target_rms_db=-16.0, ceiling_db=-1.5, max_gr_db=6.0, hpf=28.0):
    x = hp(x, hpf, 2)
    rms = np.sqrt(np.mean(x ** 2)) + 1e-12
    peak = np.max(np.abs(x)) + 1e-12
    ceil = 10 ** (ceiling_db / 20)
    g = min(10 ** (target_rms_db / 20) / rms, ceil * 10 ** (max_gr_db / 20) / peak)
    x = x * g
    a = np.max(np.abs(x), axis=0)
    need = np.maximum(a / ceil, 1.0)
    w = int(0.02 * SR) | 1
    gmin = 1.0 / maximum_filter1d(need, size=w)
    gs = uniform_filter1d(gmin, size=w)
    gs = np.minimum(gs, gmin)  # numerical safety
    x = x * gs
    return np.clip(x, -ceil, ceil)


def write_ogg(path, x, q=2.5, sr=SR):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp.wav"
    data = (np.clip(x.T, -1, 1) * 32767).astype(np.int16)
    wavfile.write(tmp, sr, data)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis",
                    "-q:a", str(q), "-ar", str(SR), "-ac", "2", path], check=True)
    os.remove(tmp)


# ------------------------------------------------------- hit normaliser
@functools.lru_cache(maxsize=None)
def hit(name, v=0, **kw):
    """Look up a percussion stroke and normalise its loudness.

    name: 'dha','tin' (dhol), 'tasha','TASHA' (accent), 'dk_ga' ... (dholak),
    'tb_na' ... (tabla), 'manjira','jhanj','jhanj_c' (closed), 'kick','boom',
    'snare','clap','hat','ohat','shaker'.
    """
    kwd = dict(kw)
    if name == "dha":
        x = dhol_dha(v, **kwd)
    elif name == "tin":
        x = dhol_tin(v, **kwd)
    elif name == "dha_lo":
        x = dhol_dha(v, pitch=58.0)
    elif name == "tin_hi":
        x = dhol_tin(v, pitch=360.0)
    elif name == "tasha":
        x = tasha(v, False)
    elif name == "TASHA":
        x = tasha(v, True)
    elif name.startswith("dk_"):
        x = dholak(name[3:], v)
    elif name.startswith("tb_"):
        st, _, sa = name[3:].partition(":")
        x = tabla(st, v, float(sa) if sa else TABLA_SA)
    elif name == "manjira":
        x = manjira(v)
    elif name == "jhanj":
        x = jhanj(v, True)
    elif name == "jhanj_c":
        x = jhanj(v, False)
    elif name == "kick":
        x = kick808(v, **kwd)
    elif name == "boom":
        x = kick_boom(v)
    elif name == "snare":
        x = snare(v, **kwd)
    elif name == "clap":
        x = clap(v)
    elif name == "hat":
        x = hat(v)
    elif name == "ohat":
        x = hat(v, True)
    elif name == "shaker":
        x = shaker(v)
    else:
        raise KeyError(name)
    r = np.sqrt(np.mean(x[: int(0.12 * SR)] ** 2))
    return x / max(np.max(np.abs(x)), 3.5 * r)
