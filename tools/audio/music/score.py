"""Notation helpers: scales, melody strings, chord symbols, drum patterns."""
import re

import numpy as np

import instruments as I

SCALES = {
    "major": [0, 2, 4, 5, 7, 9, 11],      # Bilawal
    "yaman": [0, 2, 4, 6, 7, 9, 11],      # Yaman (Lydian)
    "kafi": [0, 2, 3, 5, 7, 9, 10],       # Kafi (Dorian)
    "khamaj": [0, 2, 4, 5, 7, 9, 10],     # Khamaj (Mixolydian)
    "asavari": [0, 2, 3, 5, 7, 8, 10],    # Asavari (natural minor)
    "bhairavi": [0, 1, 3, 5, 7, 8, 10],   # Bhairavi (Phrygian)
    "bhairav": [0, 1, 4, 5, 7, 8, 11],    # Bhairav
    "hijaz": [0, 1, 4, 5, 7, 8, 10],      # Phrygian dominant (Basant Mukhari-ish)
    "harmminor": [0, 2, 3, 5, 7, 8, 11],
}

NOTE_PC = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

CHORD_Q = {
    "": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "m7": [0, 3, 7, 10],
    "maj7": [0, 4, 7, 11], "sus2": [0, 2, 7], "sus4": [0, 5, 7], "dim": [0, 3, 6],
    "add9": [0, 4, 7, 14], "madd9": [0, 3, 7, 14], "m9": [0, 3, 7, 10, 14], "6": [0, 4, 7, 9],
    "5": [0, 7], "m6": [0, 3, 7, 9], "9": [0, 4, 7, 10, 14], "maj9": [0, 4, 7, 11, 14],
}


def pc_of(name):
    pc = NOTE_PC[name[0]]
    for ch in name[1:]:
        pc += 1 if ch == "#" else -1 if ch == "b" else 0
    return pc % 12


def chord(sym, center=60, bass_oct=36):
    """'F#m7/C#' -> (voiced midis around center, bass midi)."""
    m = re.match(r"([A-G][#b]?)([^/]*)(?:/([A-G][#b]?))?$", sym)
    root, q, bass = m.group(1), m.group(2), m.group(3)
    r = pc_of(root)
    ivs = CHORD_Q[q]
    notes = []
    for iv in ivs:
        pc = (r + iv) % 12
        # closest octave to center
        cand = pc + 12 * np.round((center - pc) / 12)
        notes.append(int(cand))
    notes = sorted(set(notes))
    b = pc_of(bass) if bass else r
    bm = bass_oct + ((b - bass_oct) % 12)
    return notes, bm


class Key:
    def __init__(self, tonic, scale):
        self.tonic = tonic  # midi of Sa
        self.scale = SCALES[scale] if isinstance(scale, str) else scale

    def deg(self, d, octv=0, acc=0):
        d0 = d - 1
        o, idx = divmod(d0, 7)
        return self.tonic + 12 * (o + octv) + self.scale[idx] + acc


TOK = re.compile(r"^(r|\d)([#b]?)([',]*)(~?)(!?)(\^?)(?::([\d./]+))?$")


def mel(s, key, octave=0, vel=0.85):
    """Melody string -> list of (beat, dur_beats, midi, vel, slide).

    token: degree 1-7 (or r), optional #/b, ' up / , down an octave,
    ~ = glide into note (meend), ! = accent, ^ = soft; :dur in beats.
    '|' is ignored (bar lines for readability).
    """
    out = []
    beat = 0.0
    dur = 1.0
    for tok in s.replace("|", " ").split():
        m = TOK.match(tok)
        if not m:
            raise ValueError(tok)
        d, acc, oc, sl, ac, soft, du = m.groups()
        if du:
            if "/" in du:
                a_, b_ = du.split("/")
                dur = float(a_) / float(b_)
            else:
                dur = float(du)
        if d != "r":
            o = oc.count("'") - oc.count(",") + octave
            a = 1 if acc == "#" else -1 if acc == "b" else 0
            v = vel * (1.15 if ac else 0.7 if soft else 1.0)
            out.append((beat, dur, key.deg(int(d), o, a), min(v, 1.0), bool(sl)))
        beat += dur
    return out


def mel_len(notes):
    return max(b + d for b, d, *_ in notes)


def shift(notes, beats):
    return [(b + beats, d, *rest) for b, d, *rest in notes]


def play_legato(mix, notes, t0, bpm, timbre, gain=1.0, pan=0.0, rev=0.25, seed=0,
                split_rest=2.0, transpose=0, bus=None):
    """notes in beats; splits into phrases at long rests and renders each legato."""
    spb = 60.0 / bpm
    if not notes:
        return
    phrases = [[notes[0]]]
    for prev, cur in zip(notes, notes[1:]):
        if cur[0] - (prev[0] + prev[1]) >= split_rest:
            phrases.append([cur])
        else:
            phrases[-1].append(cur)
    for k, ph in enumerate(phrases):
        b0 = ph[0][0]
        evs = [((b - b0) * spb, d * spb, m + transpose, v, sl) for b, d, m, v, sl in ph]
        sig = I.legato(evs, timbre, seed=seed * 31 + k)
        mix.add(sig, t0 + b0 * spb, gain, pan, rev, bus=bus)


def play_plucks(mix, notes, t0, bpm, inst, gain=1.0, pan=0.0, rev=0.25, seed=0, ring=1.6,
                transpose=0, bus=None):
    spb = 60.0 / bpm
    for k, (b, d, m, v, *_) in enumerate(notes):
        f = float(I.mtof(m + transpose))
        dur = max(d * spb, 0.15) + ring
        var = (seed * 7 + k) % 5
        if inst == "sitar":
            sig = I.sitar_note(f, dur, var)
        elif inst == "santoor":
            sig = I.santoor_note(f, dur, var)
        elif inst == "mandolin":
            sig = I.mandolin_note(f, min(dur, 1.0), var)
        elif inst == "epiano":
            sig = I.epiano_note(m + transpose, d * spb, v)
        elif inst == "pbass":
            sig = I.pluck_bass(f, d * spb + 0.1, var)
        elif inst == "bass":
            sig = I.bass_note(m + transpose, d * spb, v)
        elif inst == "harmlead":
            sig = I.harmonium_note(m + transpose, d * spb * 0.95, v, seed + k)
        elif inst == "tuntuna":
            sig = I.ks_string(f, 0.8, decay=0.7, bright=0.9, pos=0.08, seed=150 + var, damp=0.2) * 0.4
            sig = I.fade(sig + 0.5 * I.hp(np.sign(sig) * sig * sig, 1500), 0, 0.03)
        elif inst == "808":
            sig = I.bass808(m + transpose, d * spb, v)
        else:
            raise KeyError(inst)
        mix.add(sig * (v if inst not in ("epiano", "bass", "808") else 1.0), t0 + b * spb, gain, pan, rev,
                bus=bus)


def play_pattern(mix, pat, kit, t0, bpm, bars=1, steps_per_beat=4, gain=1.0, swing=0.0,
                 human=0.004, seed=0, rev=None, bus=None, vel_jitter=0.08, beats_per_bar=4):
    """pat: string of steps (spaces/| ignored). kit: char -> (hitname, gain, pan[, rev]).
    One pattern string may span several bars; it is repeated to fill `bars`."""
    steps = [c for c in pat if c not in " |"]
    spb = 60.0 / bpm
    step_t = spb / steps_per_beat
    n_steps = int(round(bars * beats_per_bar * steps_per_beat))
    r = np.random.default_rng(seed + 977)
    for i in range(n_steps):
        c = steps[i % len(steps)]
        if c == "." or c not in kit:
            continue
        spec = kit[c]
        name, g, pan = spec[0], spec[1], spec[2]
        rv = spec[3] if len(spec) > 3 else (0.12 if rev is None else rev)
        t = t0 + i * step_t
        if swing and (i % 2 == 1):
            t += swing * step_t
        t += r.normal(0, human)
        v = int(r.integers(0, 4))
        if isinstance(name, tuple):
            for nm in name:
                mix.add(I.hit(nm, v), t, g * (1 + r.normal(0, vel_jitter)), pan, rv, bus=bus)
        else:
            mix.add(I.hit(name, v), t, g * (1 + r.normal(0, vel_jitter)), pan, rv, bus=bus)


def play_chords(mix, prog, t0, bpm, inst="harmonium", beats=4, gain=1.0, center=62, rev=0.3,
                bus=None, seed=0, bright=0.5, pan=0.0, pattern=None):
    """prog: list of chord symbols, one per `beats` (use '-' to hold previous, 'N' = none)."""
    spb = 60.0 / bpm
    items = []
    for sym in prog:
        if sym == "-" and items:
            items[-1][1] += beats
        else:
            items.append([sym, beats])
    t = t0
    for sym, bl in items:
        if sym != "N":
            notes, _ = chord(sym, center)
            dur = bl * spb
            if inst == "harmonium":
                for k, m in enumerate(notes):
                    mix.add(I.harmonium_note(m, dur - 0.03, 0.8, seed + k), t, gain, pan + (k - 1) * 0.15,
                            rev, bus=bus)
            elif inst == "strings":
                mix.add(I.strings_chord(notes, dur, 1.0, seed, bright), t, gain, pan, rev, bus=bus)
            elif inst == "brass":
                mix.add(I.brass_chord(notes, dur * 0.9, 1.0, seed), t, gain, pan, rev, bus=bus)
            elif inst == "epiano":
                pat = pattern or [(0, bl)]
                for (pb, pd) in pat:
                    if pb >= bl:
                        continue
                    for k, m in enumerate(notes):
                        mix.add(I.epiano_note(m, min(pd, bl - pb) * spb, 0.7), t + pb * spb + 0.012 * k,
                                gain, pan + (k - 1.5) * 0.2, rev, bus=bus)
            elif inst == "stab":
                pat = pattern or [(0, 0.5)]
                for (pb, pd) in pat:
                    if pb < bl:
                        mix.add(I.stab(notes, pd * spb), t + pb * spb, gain, pan, rev, bus=bus)
            elif inst == "voice":
                for k, m in enumerate(notes):
                    sig = I.legato([(0, dur, m, 0.7)], "voice_aa" if k % 2 == 0 else "voice_oo",
                                   seed=seed + k, t_tail=0.4)
                    mix.add(sig, t, gain, pan + (k - 1) * 0.4, rev, bus=bus)
        t += bl * spb


def bassline(prog, pattern, beats=4, octave=36):
    """pattern: list of (beat, dur, interval_semitones_from_root[, vel]) per chord."""
    notes = []
    b = 0.0
    root = None
    for sym in prog:
        if sym == "N":
            root = None
        elif sym != "-":
            _, root = chord(sym, 60, octave)
        if root is not None:
            for p in pattern:
                pb, pd, iv = p[0], p[1], p[2]
                v = p[3] if len(p) > 3 else 0.9
                if pb < beats:
                    notes.append((b + pb, pd, root + iv, v, False))
        b += beats
    return notes
