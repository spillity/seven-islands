"""Shared DSP helpers for the sound-effect and ambience generators.

Everything here is plain numpy/scipy synthesis: noise shaping, biquads,
modal (damped-sine) resonators, synthetic reverb impulses and a BS.1770-style
loudness meter.  Loops are built *circularly* (events wrap around the end,
filters run over a pre-roll copy, convolution is circular) so they cycle with
no seam.  Code: MIT.  Sounds made with it: CC BY-SA 4.0 (see LICENSE-ART.md).
"""
import os
import subprocess
import tempfile

import numpy as np
from scipy import signal
from scipy.io import wavfile

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SFX_DIR = os.path.join(ROOT, "art", "audio", "sfx")
AMB_DIR = os.path.join(ROOT, "art", "audio", "amb")


# ---------------------------------------------------------------- basics
def rng_for(name, seed=0):
    return np.random.default_rng(abs(hash_str(name)) + seed)


def hash_str(s):
    h = 2166136261
    for c in s.encode():
        h = ((h ^ c) * 16777619) & 0xFFFFFFFF
    return h


def secs(n, sr):
    return np.arange(n) / sr


def white(n, rng):
    return rng.standard_normal(n)


def spectral_noise(n, sr, mag_fn, rng):
    """Noise with an arbitrary magnitude response; periodic in n (loop-safe)."""
    f = np.fft.rfftfreq(n, 1 / sr)
    spec = (rng.standard_normal(len(f)) + 1j * rng.standard_normal(len(f))) * mag_fn(np.maximum(f, 1e-3))
    spec[0] = 0
    x = np.fft.irfft(spec, n)
    return x / (np.std(x) + 1e-12)


def pink(n, sr, rng, lo=20.0):
    return spectral_noise(n, sr, lambda f: 1 / np.sqrt(np.maximum(f, lo)), rng)


def brown(n, sr, rng, lo=10.0):
    return spectral_noise(n, sr, lambda f: 1 / np.maximum(f, lo), rng)


def smooth_rand(n, sr, max_hz, rng, periodic=True):
    """Slow random control signal in about [-1, 1]; periodic over n."""
    m = n if periodic else 2 * n
    x = spectral_noise(m, sr, lambda f: np.exp(-(f / max_hz) ** 2), rng)[:n]
    return x / (np.max(np.abs(x)) + 1e-12)


def fft_filter(x, sr, mag_fn, circular=False):
    """Zero-phase filter by an arbitrary magnitude response."""
    n = len(x)
    m = n if circular else int(2 ** np.ceil(np.log2(n + sr // 2)))
    f = np.fft.rfftfreq(m, 1 / sr)
    y = np.fft.irfft(np.fft.rfft(x, m) * mag_fn(np.maximum(f, 1e-3)), m)
    return y[:n]


# ---------------------------------------------------------------- filters
def _sos(kind, f, sr, order=2):
    f = np.clip(np.asarray(f, float), 10, sr / 2 * 0.95)
    return signal.butter(order, f, btype=kind, fs=sr, output="sos")


def biquad(kind, f0, q, sr, gain_db=0.0):
    """RBJ cookbook biquad as sos."""
    f0 = min(f0, sr * 0.45)
    A = 10 ** (gain_db / 40)
    w = 2 * np.pi * f0 / sr
    al = np.sin(w) / (2 * q)
    c = np.cos(w)
    if kind == "peak":
        b = [1 + al * A, -2 * c, 1 - al * A]
        a = [1 + al / A, -2 * c, 1 - al / A]
    elif kind == "bp":
        b = [al, 0, -al]
        a = [1 + al, -2 * c, 1 - al]
    elif kind == "lp":
        b = [(1 - c) / 2, 1 - c, (1 - c) / 2]
        a = [1 + al, -2 * c, 1 - al]
    elif kind == "hp":
        b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]
        a = [1 + al, -2 * c, 1 - al]
    elif kind == "hs":
        sq = 2 * np.sqrt(A) * al
        b = [A * ((A + 1) + (A - 1) * c + sq), -2 * A * ((A - 1) + (A + 1) * c), A * ((A + 1) + (A - 1) * c - sq)]
        a = [(A + 1) - (A - 1) * c + sq, 2 * ((A - 1) - (A + 1) * c), (A + 1) - (A - 1) * c - sq]
    else:
        raise ValueError(kind)
    b = np.array(b) / a[0]
    a = np.array(a) / a[0]
    return np.concatenate([b, a])[None, :]


def run(sos, x, circular=False):
    if circular:
        n = len(x)
        y = signal.sosfilt(sos, np.concatenate([x, x], axis=0), axis=0)
        return y[n:]
    return signal.sosfilt(sos, x, axis=0)


def lp(x, f, sr, order=2, circular=False):
    return run(_sos("low", f, sr, order), x, circular)


def hp(x, f, sr, order=2, circular=False):
    return run(_sos("high", f, sr, order), x, circular)


def bp(x, lo, hi, sr, order=2, circular=False):
    return run(_sos("band", [lo, hi], sr, order), x, circular)


def reson(x, f0, q, sr, circular=False):
    return run(biquad("bp", f0, q, sr), x, circular)


def peq(x, f0, q, gain_db, sr, circular=False):
    return run(biquad("peak", f0, q, sr, gain_db), x, circular)


def tv_bandpass(x, fc, q, sr):
    """Time-varying resonant band-pass (state-variable filter), vectorised in
    blocks: the cutoff is held per 32-sample block."""
    y = np.zeros_like(x)
    blk = 32
    zi = np.zeros((1, 2))
    for i in range(0, len(x), blk):
        f = float(np.clip(fc[min(i, len(fc) - 1)], 30, sr * 0.45))
        sos = biquad("bp", f, q, sr)
        y[i:i + blk], zi = signal.sosfilt(sos, x[i:i + blk], zi=zi)
    return y


def tv_lowpass(x, fc, sr, q=0.707):
    y = np.zeros_like(x)
    blk = 32
    zi = np.zeros((1, 2))
    for i in range(0, len(x), blk):
        f = float(np.clip(fc[min(i, len(fc) - 1)], 30, sr * 0.45))
        sos = biquad("lp", f, q, sr)
        y[i:i + blk], zi = signal.sosfilt(sos, x[i:i + blk], zi=zi)
    return y


# ---------------------------------------------------------------- envelopes / sources
def env_exp(n, sr, decay, attack=0.001):
    t = secs(n, sr)
    a = np.minimum(1, t / max(attack, 1e-5))
    return a * np.exp(-t / decay)


def env_ar(n, sr, attack, release, hold=0.0):
    t = secs(n, sr)
    e = np.minimum(1, t / max(attack, 1e-5))
    e = np.where(t > attack + hold, np.exp(-(t - attack - hold) / release), e)
    return e


def fades(x, sr, fin=0.002, fout=0.01):
    x = x.copy()
    n = len(x)
    a = int(fin * sr)
    b = int(fout * sr)
    if a:
        x[:a] *= np.linspace(0, 1, a)[:, None] if x.ndim == 2 else np.linspace(0, 1, a)
    if b:
        x[n - b:] *= np.linspace(1, 0, b)[:, None] if x.ndim == 2 else np.linspace(1, 0, b)
    return x


def modal(n, sr, freqs, decays, amps, rng=None, phase_rand=True):
    """Sum of exponentially decaying sines (struck object)."""
    t = secs(n, sr)[None, :]
    f = np.asarray(freqs, float)[:, None]
    d = np.asarray(decays, float)[:, None]
    a = np.asarray(amps, float)[:, None]
    ph = (rng.uniform(0, 2 * np.pi, f.shape) if (phase_rand and rng is not None) else 0)
    keep = f[:, 0] < sr * 0.47
    y = (a * np.exp(-t / d) * np.sin(2 * np.pi * f * t + ph))[keep].sum(0)
    return y


def phase_from_freq(freq, sr, loop=False):
    ph = np.cumsum(freq) / sr
    if loop:  # bend the phase so the loop holds a whole number of cycles
        n = len(freq)
        tgt = max(1, round(ph[-1]))
        ph = ph + (tgt - ph[-1]) * np.arange(1, n + 1) / n
    return 2 * np.pi * ph


def harmonic_osc(freq, sr, amps, loop=False, phase=None):
    ph = phase_from_freq(freq, sr, loop) if phase is None else phase
    y = np.zeros(len(freq))
    for k, a in enumerate(amps, 1):
        if a:
            y += a * np.sin(k * ph) * (k * np.asarray(freq) < sr * 0.47)
    return y


def place(buf, ev, pos, gain=1.0, circular=False):
    """Add event ev (1-D or 2-D) into buf at sample pos (wraps if circular)."""
    n = len(buf)
    pos = int(pos)
    m = len(ev)
    if circular:
        pos %= n
        done = 0
        while done < m:
            s = (pos + done) % n
            k = min(m - done, n - s)
            buf[s:s + k] += ev[done:done + k] * gain
            done += k
    else:
        if pos >= n:
            return buf
        s = max(pos, 0)
        e = min(n, pos + m)
        if e > s:
            buf[s:e] += ev[s - pos:e - pos] * gain
    return buf


def resample(x, ratio):
    """Speed change by ratio (>1 = higher/shorter)."""
    n = int(len(x) / ratio)
    src = np.arange(n) * ratio
    return np.interp(src, np.arange(len(x)), x)


def conv(x, ir):
    if x.ndim == 1 and ir.ndim == 1:
        return signal.fftconvolve(x, ir)[: len(x) + len(ir) - 1]
    if x.ndim == 1:
        x = np.stack([x, x], 1)
    return np.stack([signal.fftconvolve(x[:, c], ir[:, c]) for c in range(ir.shape[1])], 1)


def conv_circ(x, ir):
    """Circular convolution (for loops). x (n,) or (n,c); ir (m,) or (m,c)."""
    n = len(x)
    def fold(h):
        k = int(np.ceil(len(h) / n))
        h = np.pad(h, (0, k * n - len(h)))
        return h.reshape(k, n).sum(0)
    if x.ndim == 1 and ir.ndim == 1:
        return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(fold(ir)), n)
    if x.ndim == 1:
        x = np.stack([x] * ir.shape[1], 1)
    if ir.ndim == 1:
        ir = np.stack([ir] * x.shape[1], 1)
    return np.stack([np.fft.irfft(np.fft.rfft(x[:, c]) * np.fft.rfft(fold(ir[:, c])), n)
                     for c in range(x.shape[1])], 1)


def make_ir(sr, rt60, rng, predelay=0.005, damp_hz=4000, stereo=False, early=6, lo_cut=80, size=1.0):
    """Synthetic room/street impulse: sparse early reflections + a filtered,
    frequency-dependent exponentially decaying noise tail."""
    n = int(sr * (predelay + rt60 * 1.1))
    ch = 2 if stereo else 1
    out = np.zeros((n, ch))
    t = secs(n, sr)
    for c in range(ch):
        nz = white(n, rng)
        lo = lp(nz, damp_hz, sr, 2)
        hi = nz - lo
        tail = lo * np.exp(-6.9 * t / rt60) + 0.6 * hi * np.exp(-6.9 * t / (rt60 * 0.45))
        tail = hp(tail, lo_cut, sr, 2)
        tail *= np.minimum(1, t / (predelay + 0.02 * size + 1e-4))
        h = tail * 0.25
        for _ in range(early):
            d = int(sr * (predelay + rng.uniform(0.002, 0.03 * size)))
            if d < n:
                h[d] += rng.uniform(0.3, 0.8) * rng.choice([-1, 1])
        h[int(predelay * sr * 0.5)] += 0.0
        out[:, c] = h
    out /= np.sqrt((out ** 2).sum(0)).max()
    return out[:, 0] if ch == 1 else out


def wet_dry(x, ir, wet, circular=False):
    y = conv_circ(x, ir) if circular else conv(x, ir)
    if y.ndim == 2 and x.ndim == 1:
        x = np.stack([x, x], 1)
    out = y * wet
    out[: len(x)] += x * (1 - wet)
    return out


def pan(x, p):
    """Equal-power pan, p in [-1, 1] (scalar or array)."""
    a = (np.asarray(p) + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], 1)


def softclip(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


# ---------------------------------------------------------------- loudness / output
def _kweight(x, sr):
    s1 = biquad("hs", 1681.97, 0.7072, sr, 4.0)
    s2 = biquad("hp", 38.135, 0.5003, sr)
    return signal.sosfilt(np.vstack([s1, s2]), x, axis=0)


def lufs(x, sr):
    if x.ndim == 1:
        x = x[:, None]
    y = _kweight(x, sr)
    blk = int(0.4 * sr)
    hop = int(0.1 * sr)
    if len(y) < blk:
        y = np.pad(y, ((0, blk - len(y)), (0, 0)))
    starts = np.arange(0, len(y) - blk + 1, hop)
    ms = np.array([(y[s:s + blk] ** 2).mean(0).sum() for s in starts])
    L = -0.691 + 10 * np.log10(ms + 1e-12)
    g = ms[L > -70]
    if len(g) == 0:
        return -70.0
    rel = -0.691 + 10 * np.log10(g.mean()) - 10
    g = ms[(L > -70) & (L > rel)]
    return float(-0.691 + 10 * np.log10(g.mean()))


def normalise(x, sr, target_lufs=-14.0, peak_db=-3.0, max_squash_db=6.0):
    """Gain to the loudness target; transients above the peak ceiling are
    soft-limited (tanh), giving up at most max_squash_db of extra drive."""
    x = x - np.mean(x, axis=0)
    lim = 10 ** (peak_db / 20)
    g = 10 ** ((target_lufs - lufs(x, sr)) / 20)
    base = g
    for _ in range(6):
        y = x * g
        pk = np.max(np.abs(y))
        if pk > lim:
            k = 0.9 * lim  # knee
            a = np.abs(y)
            over = a > k
            y = np.where(over, np.sign(y) * (k + (lim - k) * np.tanh((a - k) / (lim - k))), y)
        err = target_lufs - lufs(y, sr)
        if abs(err) < 0.3 or g / base > 10 ** (max_squash_db / 20):
            break
        g *= 10 ** (err / 20)
    return y


def write_ogg(path, x, sr, q=3):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.clip(x, -1, 1)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    try:
        wavfile.write(tmp, sr, (x * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis",
                        "-q:a", str(q), "-ar", str(sr), path], check=True)
    finally:
        os.unlink(tmp)
    return path


def save(folder, name, x, sr, target=-14.0, peak=-3.0, loop=False, q=3, fin=0.001, fout=0.02):
    if not loop:  # trim the inaudible reverb tail, then fade
        a = np.abs(x) if x.ndim == 1 else np.abs(x).max(1)
        last = np.nonzero(a > a.max() * 10 ** (-54 / 20))[0][-1]
        x = x[: min(len(x), last + int(0.03 * sr))]
        x = fades(x, sr, fin, fout)
    x = normalise(x, sr, target, peak)
    p = write_ogg(os.path.join(folder, name + ".ogg"), x, sr, q)
    print(f"{name:32s} {len(x)/sr:6.2f}s {'st' if x.ndim == 2 else 'mo'} {lufs(x, sr):6.1f} LUFS "
          f"pk {20*np.log10(np.max(np.abs(x))+1e-9):5.1f} dB  {os.path.getsize(p)/1024:6.1f} KB", flush=True)
    return p
