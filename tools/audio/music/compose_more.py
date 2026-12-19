"""Exploration/tension loops, the three radio stations and their idents.
Imported by compose.py (which owns the render/encode pipeline)."""
import numpy as np

import instruments as I
from score import (Key, chord, mel, shift, play_legato, play_plucks, play_pattern, play_chords,
                   bassline, SCALES, pc_of)


def _vox(*a, **k):
    from compose import vox
    return vox(*a, **k)


def arp(*a, **k):
    from compose import arp as _arp
    return _arp(*a, **k)


# ------------------------------------------------------- melody generator
RHYTHMS = [
    [1, .5, .5, 1, 1], [.5, .5, .5, .5, 2], [1.5, .5, 1, 1], [.5, .5, 1, .5, .5, 1],
    [1, 1, .5, .5, 1], [.75, .75, .5, 1, 1], [.5, 1, .5, 1, 1], [2, .5, .5, 1], [1, .5, .5, 2],
]


def gen_melody(key, prog, seed, octave=1, lo=-3, hi=9, vel=0.85, density=None):
    """Original 8-bar (or len(prog)) phrase: motif, sequence, half cadence, answer, full cadence."""
    r = np.random.default_rng(seed)
    pool = RHYTHMS if density is None else [x for x in RHYTHMS if len(x) >= density] or RHYTHMS
    r1 = pool[r.integers(len(pool))]
    r2 = pool[r.integers(len(pool))]
    scale = key.scale

    def pitch(d):
        o, i = divmod(d, 7)
        return key.tonic + 12 * (o + octave) + scale[i]

    def chord_degs(sym):
        ns, _ = chord(sym, 60)
        pcs = {n % 12 for n in ns}
        return [d for d in range(lo, hi + 1) if (pitch(d) % 12) in pcs]

    out = []
    cur = 4
    beat = 0.0
    motif = None
    last = None
    for b, sym in enumerate(prog):
        if sym in ("-", "N"):
            sym = last or "C"
        last = sym
        cds = chord_degs(sym) or list(range(lo, hi))
        pos = b % 4
        rh = [r1, r2, r1, [2, 1, 1] if b < len(prog) - 1 else [1, 3]][pos] if len(prog) >= 4 else r1
        if pos == 3 and b == len(prog) - 1:
            rh = [1, 1, 2]
        t = 0.0
        if pos == 2 and motif is not None:
            # sequence of bar 1, starting on the nearest chord tone
            st = min(cds, key=lambda d: abs(d - motif[0]))
            degs = [st + (d - motif[0]) for d in motif]
            degs = [min(max(d, lo), hi) for d in degs]
            for k, du in enumerate(rh):
                out.append((beat + t, du, pitch(degs[k % len(degs)]), vel, False))
                t += du
            cur = degs[-1]
            beat += 4
            continue
        degs = []
        for k, du in enumerate(rh):
            strong = (t % 2 == 0)
            if k == len(rh) - 1 and pos == 3:
                target = [0, 7, -7] if b == len(prog) - 1 else [4, 1, -3]
                cand = [d for d in target if lo <= d <= hi]
                d = min(cand, key=lambda d: abs(d - cur))
            elif strong:
                d = min(cds, key=lambda d: abs(d - cur) + r.uniform(0, 2.5))
            else:
                step = r.choice([-1, 1, -1, 1, 2, -2, 0])
                d = int(np.clip(cur + step, lo, hi))
            degs.append(d)
            out.append((beat + t, du * (0.92 if du <= .5 else 1.0), pitch(d), vel * (1.08 if strong else 0.92),
                        False))
            cur = d
            t += du
        if pos == 0:
            motif = degs
        beat += 4
    return out


def dur_bars(bpm, bars, beats=4):
    return bars * beats * 60.0 / bpm


# ============================================================ LOOP: TENSION
def loop_tension():
    bpm = 90.0
    spb = 60 / bpm
    BAR = 4 * spb
    bars = 20
    K = Key(48, "bhairavi")  # C phrygian-ish, low and sneaky
    m = I.Mix(bars * BAR, loop=True, tail=3.0, rt60=1.8)
    # low drone strings
    for b in range(0, bars, 4):
        m.add(I.strings_chord([36, 43, 48], 4 * BAR - 0.2, 0.8, b, 0.15, attack=1.2, release=1.0), b * BAR, 0.9, 0,
              0.3)
    # sneaky plucked bass in 8ths with chromatic creep
    line = "1:.5 r:.5 1:.5 2b:.5 r:.5 5,:.5 r:.5 1:.5 | 1:.5 r:.5 3b:.5 2b:.5 r:.5 1:.5 7b,:.5 r:.5"
    bassn = mel(line, K, -1, 0.9)
    for b in range(0, bars, 2):
        play_plucks(m, shift(bassn, b * 4), 0, bpm, "pbass", 0.9, 0, 0.08, seed=b)
    # tabla: bayan slides, sparse dayan ticks
    kit = {"S": ("tb_ghe_slide:261.6", 0.45, -0.1), "G": ("tb_ge:261.6", 0.3, -0.1), "t": ("tb_ti:261.6", 0.14, 0.25),
           "k": ("tb_ka:261.6", 0.2, 0.0), "n": ("tb_na:261.6", 0.18, 0.3)}
    for b in range(bars):
        sec = b // 8
        pat = "S.....G.t.k...t." if sec == 0 else "S..t..G.t.kt.nt." if sec == 1 else "S.......G.....t."
        play_pattern(m, pat, kit, b * BAR, bpm, 1, seed=b, rev=0.2)
    hk = {"h": ("hat", 0.12, 0.4), "H": ("hat", 0.18, 0.4)}
    for b in range(4, 16):
        play_pattern(m, "H.h.H.h.H.h.H.hh", hk, b * BAR, bpm, 1, seed=50 + b, rev=0.1)
    # sitar question in section B, answered by low shehnai
    q = mel("5:.5 6b:.5 5:1 r:.5 3b:.5 2b:.5 1:.5 | 2b:3 r:1", K, 1, 0.8)
    for b in (8, 12):
        play_plucks(m, shift(q, b * 4), 0, bpm, "sitar", 0.7, 0.35, 0.4, seed=b)
    ans = mel("1:1 2b~:1 3b:1.5 2b:.5 | 1:4", K, 0, 0.7)
    play_legato(m, shift(ans, 10 * 4), 0, bpm, "shehnai", 0.55, -0.3, 0.4, seed=3)
    play_legato(m, shift(ans, 14 * 4), 0, bpm, "shehnai", 0.55, -0.3, 0.4, seed=4)
    for b in (16, 18):
        m.add(I.riser(2 * BAR * 0.9, 100, 1500, b), b * BAR, 0.18, 0, 0.2)
    return m.render(), dict(loop=True, rms=-19.0)


# ======================================================== LOOP: EXPLORE DAY
def loop_explore_day():
    bpm = 96.0
    spb = 60 / bpm
    BAR = 4 * spb
    bars = 20
    K = Key(67, "major")  # G major, sunny
    m = I.Mix(bars * BAR, loop=True, tail=3.0, rt60=1.6)
    A = ["G", "Em", "C", "D", "G", "Bm", "C", "D7"]
    C = ["C", "D", "Em", "D"]
    prog = A + A + C
    play_chords(m, prog, 0, bpm, "epiano", 4, 0.5, 64, 0.25,
                pattern=[(0, 1.5), (1.5, 1.0), (2.5, 1.5)])
    play_chords(m, prog, 0, bpm, "strings", 4, 0.35, 60, 0.35, bright=0.3)
    play_plucks(m, arp(prog, 79, [0, 2, 1, 3, 2, 4, 3, 5], 0.5, 4, 0.45), 0, bpm, "santoor", 0.65, 0.35, 0.3, seed=2)
    play_plucks(m, bassline(prog, [(0, 1.4, 0), (1.5, 0.5, 7), (2, 1.4, 0), (3.5, 0.5, 12)], 4, 31), 0, bpm, "pbass",
                0.9, 0, 0.05)
    dk = {"g": ("dk_ga", 0.32, -0.2), "t": ("dk_ta", 0.2, -0.25), "i": ("dk_ti", 0.14, -0.3)}
    sh = {"s": ("shaker", 0.25, 0.4)}
    for b in range(bars):
        play_pattern(m, "g..i.tg.g.ti.t.i", dk, b * BAR, bpm, 1, seed=b, swing=0.15)
        play_pattern(m, ".s.s.s.s.s.s.s.s", sh, b * BAR, bpm, 1, seed=40 + b, swing=0.15)
    tune = mel("5:1 3:.5 5:.5 6:1 5:1 | 3:1.5 2:.5 1:2 | 4:1 3:.5 4:.5 5:1 4:1 | 3:1 2:1 5,:2 |"
               " 5:1 3:.5 5:.5 1':1 7:1 | 6:.5 7:.5 6:.5 5:.5 3:2 | 4:1 3:.5 2:.5 1:1 2:1 | 2:4", K, 0)
    play_legato(m, shift(tune, 8 * 4), 0, bpm, "bansuri", 0.65, 0.1, 0.35, seed=5)
    return m.render(), dict(loop=True, rms=-18.0)


# ====================================================== LOOP: EXPLORE NIGHT
def loop_explore_night():
    bpm = 78.0
    spb = 60 / bpm
    BAR = 4 * spb
    bars = 16
    K = Key(57, "kafi")  # A Kafi (Dorian), lo-fi night
    m = I.Mix(bars * BAR, loop=True, tail=3.0, rt60=2.0)
    prog = ["Am9", "D9", "Em7", "Gmaj7"] * 4
    play_chords(m, prog, 0, bpm, "epiano", 4, 0.55, 62, 0.3, bus="keys",
                pattern=[(0, 2.5), (2.5, 1.5)])
    play_plucks(m, bassline(prog, [(0, 1.8, 0), (2.5, 0.5, 7), (3.0, 0.9, 12, 0.7)], 4, 33), 0, bpm, "bass", 0.55,
                0, 0.05, bus="keys")
    kit = {"k": ("boom", 0.5, 0), "s": ("snare", 0.3, 0.05, 0.2), "h": ("hat", 0.16, 0.3), "o": ("ohat", 0.1, 0.3)}
    for b in range(bars):
        pat = "k.h.s.h.h.k.s.hh" if b % 4 != 3 else "k.h.s.h.h.kks.ho"
        play_pattern(m, pat, kit, b * BAR, bpm, 1, seed=b, swing=0.22, bus="drums")
    # sitar melody (sections 2-4), tabla chops on top
    sit = mel("5:.5 7b:.5 1':1 7b:.5 6:.5 5:1 | 4:.5 3b:.5 4:.5 5:.5 3b:2 | 5:.5 4:.5 3b:.5 2:.5 1:1 2:1 | 3b:3 r:1 |"
              " 1':.5 2':.5 3b':1 2':.5 1':.5 7b:1 | 6:.5 7b:.5 6:.5 5:.5 4:2 | 3b:.5 4:.5 5:.5 7b:.5 6:1 5:1 | 5:3 r:1",
              K, 0, 0.85)
    play_plucks(m, shift(sit, 4 * 4), 0, bpm, "sitar", 0.75, 0.25, 0.4, seed=7, bus="sitar")
    tk = {"n": ("tb_na:220", 0.18, -0.3), "t": ("tb_ti:220", 0.12, -0.3), "g": ("tb_ge:220", 0.2, -0.2)}
    for b in range(8, 16):
        play_pattern(m, "..n.t...g.n.t.n.", tk, b * BAR, bpm, 1, seed=90 + b, swing=0.22, bus="drums")
    m.add(I.crackle(bars * BAR + 3, 1), 0, 0.5, 0, 0.0, bus="vinyl")
    lofi = lambda x: I.lp(x, 6500)  # noqa: E731
    return m.render({"drums": lofi, "keys": lambda x: I.lp(x, 5000)}), dict(loop=True, rms=-18.0)


# ================================================================== RADIO
def _filmi_drums(m, t0, bpm, bars, seed, style="pop", fill_every=4, kick=True):
    BAR = 4 * 60 / bpm
    dk = {"g": ("dk_ga", 0.4, -0.15), "t": ("dk_ta", 0.26, -0.2), "i": ("dk_ti", 0.17, -0.25), "k": ("dk_ka", 0.2, -0.1)}
    kk = {"K": ("kick", 0.5, 0), "c": ("clap", 0.3, 0.05), "s": ("shaker", 0.2, 0.35)}
    tb = {"D": ("tb_dha", 0.4, 0.1), "N": ("tb_na", 0.3, 0.15), "T": ("tb_ti", 0.22, 0.15), "K": ("tb_ka", 0.25, 0.05)}
    for b in range(bars):
        t = t0 + b * BAR
        if fill_every and b % fill_every == fill_every - 1:
            play_pattern(m, "g..i.tg.TKTKDNDN", {**dk, **tb}, t, bpm, 1, seed=seed + b, swing=0.1)
        else:
            play_pattern(m, "g..i.tg.g.ti.tki" if b % 2 else "g..i.tg.k.ti.t.i", dk, t, bpm, 1, seed=seed + b,
                         swing=0.1)
        if kick:
            play_pattern(m, "K...c...K.K.c..." if style == "pop" else "K..K..c.K..K..c.", kk, t, bpm, 1,
                         seed=seed + 300 + b)
            play_pattern(m, "s.s.s.s.s.s.s.s.", kk, t, bpm, 1, seed=seed + 600 + b, swing=0.1)


BAMBAI = [
    dict(bpm=112, key=(64, "major"), verse=["E", "C#m", "A", "B"] * 2,
         chorus=["A", "B", "G#m", "C#m", "A", "B", "E", "E"],
         hook="6:1.5 5:.5 4:1 6:1 | 7:.5 1':.5 2':.5 1':.5 7:2 | 5:1.5 4:.5 3:1 5:1 | 6:.5 5:.5 3:.5 1:.5 3:2 |"
              " 6:1.5 5:.5 4:1 6:1 | 7:.5 1':.5 2':.5 3':.5 2':2 | 1':1 7:.5 6:.5 5:1 3:1 | 1:3 r:1",
         hook_t="shehnai", verse_t="bansuri", oct=0, seed=11),
    dict(bpm=96, key=(57, "asavari"), verse=["Am", "F", "G", "Em"] * 2,
         chorus=["F", "G", "Am", "Am", "F", "G", "E", "E"],
         hook="6:1 5:.5 6:.5 1':1.5 7:.5 | 7:1 6:.5 5:.5 4:2 | 3:1 4:.5 5:.5 1':1 7:1 | 5:3 r:1 |"
              " 6:1 5:.5 6:.5 1':1 2':1 | 3':1.5 2':.5 1':1 7:1 | 5:.5 7#:.5 2':1 1':.5 7#:.5 6:1 | 5:3 r:1",
         hook_t="voice_aa", verse_t="bansuri", oct=1, seed=12),
    dict(bpm=124, key=(62, "khamaj"), verse=["D", "C", "G", "D"] * 2,
         chorus=["G", "A", "D", "Bm", "G", "A", "D", "D"],
         hook="4:.5 4:.5 6:.5 4:.5 2':1 1':1 | 7#:.5 1':.5 7#:.5 6:.5 5:2 | 3:.5 5:.5 1':1 6:.5 5:.5 3:1 |"
              " 2:.5 3:.5 4:.5 3:.5 2:1 1:1 | 4:.5 4:.5 6:.5 4:.5 2':1 1':1 | 7#:.5 1':.5 2':.5 3':.5 2':2 |"
              " 1':1 6:.5 5:.5 3:.5 2:.5 7b,:1 | 1:3 r:1",
         hook_t="lead", verse_t="shehnai", oct=0, seed=13),
]


def radio_bambai(i):
    c = BAMBAI[i]
    bpm = c["bpm"]
    spb = 60 / bpm
    BAR = 4 * spb
    K = Key(*c["key"])
    lay = [("intro", 4), ("verse", 8), ("chorus", 8), ("inter", 4), ("verse", 8), ("chorus", 8), ("outro", 4)]
    total = sum(b for _, b in lay)
    if total * BAR > 100:
        lay = [x for x in lay if x[0] != "inter"]
        total = sum(b for _, b in lay)
    m = I.Mix(total * BAR, tail=3.5, rt60=1.7)
    hook = mel(c["hook"], K, c["oct"])
    verse_mel = gen_melody(K, c["verse"], c["seed"], octave=c["oct"], lo=-2, hi=7)
    pos = 0
    vcount = 0
    tabla_sa = f"{float(I.mtof(K.tonic)):.1f}"
    for name, nb in lay:
        t0 = pos * BAR
        if name == "intro":
            play_chords(m, c["chorus"][:4], t0, bpm, "strings", 4, 0.7, 60, 0.4, bright=0.5)
            play_plucks(m, hook[:12], t0, bpm, "sitar" if i != 2 else "santoor", 0.8, 0.2, 0.4, seed=i,
                        transpose=0)
            _filmi_drums(m, t0 + 2 * BAR, bpm, 2, c["seed"], kick=False, fill_every=2)
        elif name in ("verse", "chorus"):
            prog = c[name]
            inst = "harmonium" if i == 1 else "epiano"
            if inst == "harmonium":
                play_chords(m, prog, t0, bpm, "harmonium", 4, 0.28, 60, 0.3)
            else:
                play_chords(m, prog, t0, bpm, "epiano", 4, 0.45, 62, 0.25,
                            pattern=[(0, 0.75), (1.5, 0.5), (2.0, 0.75), (3.5, 0.5)])
            play_chords(m, prog, t0, bpm, "strings", 4, 0.55 if name == "verse" else 0.9, 60, 0.4,
                        bright=0.4 if name == "verse" else 0.7)
            bp_ = [(0, 0.9, 0), (1.5, 0.4, 0), (2, 0.9, 7), (3.5, 0.4, 12)]
            play_plucks(m, bassline(prog, bp_, 4, 33), t0, bpm, "bass", 0.5, 0, 0.0)
            _filmi_drums(m, t0, bpm, nb, c["seed"] + pos, style="pop" if i != 2 else "dance")
            if name == "verse":
                play_legato(m, shift(verse_mel, 0), t0, bpm, c["verse_t"], 0.7, 0.05, 0.35, seed=pos)
                vcount += 1
            else:
                play_legato(m, hook, t0, bpm, c["hook_t"], 0.8 if c["hook_t"] != "voice_aa" else 1.0, 0.0, 0.35,
                            seed=pos)
                if c["hook_t"] != "voice_aa":
                    play_legato(m, hook, t0, bpm, "voice_aa", 0.35, -0.2, 0.5, seed=pos + 1, transpose=-12)
                else:
                    play_legato(m, hook, t0, bpm, "bansuri", 0.35, 0.25, 0.4, seed=pos + 1, transpose=12)
                play_pattern(m, "J" + "." * 63, {"J": ("jhanj", 0.25, 0.2)}, t0, bpm, nb, seed=pos)
        elif name == "inter":
            prog = c["chorus"][:4]
            play_chords(m, prog, t0, bpm, "strings", 4, 0.9, 62, 0.4, bright=0.7)
            solo = gen_melody(K, prog, c["seed"] + 100, octave=c["oct"] + 1, lo=-2, hi=6)
            play_plucks(m, solo, t0, bpm, "sitar", 0.8, 0.2, 0.4, seed=9)
            _filmi_drums(m, t0, bpm, nb, c["seed"] + 77, kick=True)
            play_plucks(m, bassline(prog, [(0, 1.8, 0), (2, 1.8, 7)], 4, 33), t0, bpm, "bass", 0.5, 0, 0.0)
        elif name == "outro":
            last = c["chorus"][-1]
            play_chords(m, [last] * 2, t0, bpm, "strings", 4, 0.8, 60, 0.5)
            play_plucks(m, hook[-6:] if len(hook) > 6 else hook, t0 - hook[-6][0] * spb, bpm, "santoor", 0.0)
            play_plucks(m, shift(hook[:6], -hook[0][0]), t0, bpm, "sitar", 0.7, 0.2, 0.45, seed=4)
            _filmi_drums(m, t0, bpm, 1, c["seed"] + 500, kick=False, fill_every=1)
            m.add(I.hit(f"tb_dha:{tabla_sa}", 1), t0 + BAR, 0.5, 0, 0.4)
            _, root = chord(last, 60, 33)
            m.add(I.bass_note(root, 2.5), t0 + BAR, 0.5, 0, 0.1)
            m.add(I.hit("jhanj", 1), t0 + BAR, 0.3, 0.2, 0.5)
        pos += nb
    return m.render(), dict(rms=-15.5, q=2, fade=2.5)


# ------------------------------------------------------------ Gully Signal
GULLY = [
    dict(bpm=90, key=(49, "bhairavi"), style="boom", prog=["C#m", "C#m", "D", "C#m"],
         riff="1:.5 2b:.5 1:.5 5,:1 r:.5 4,:.5 5,:.5 | 1:.5 2b:.5 3b:.5 2b:.5 1:2",
         riff_t="sitar", hook="गली गली में शोर है, अपना सिग्नल ज़ोर है", hv="hm_psi",
         lines=["सुबह की लोकल, सपनों का बोझ", "चाय की टपरी, यारों की फ़ौज", "मेहनत अपनी, रास्ता अपना",
                "मुंबई का बच्चा, सच्चा सपना"], lv="hm_omega", seed=21),
    dict(bpm=140, key=(53, "asavari"), style="trap", prog=["Fm", "Db", "Bbm", "C"],
         riff="5:.75 3:.75 1:.5 5:.75 6:.75 5:.5 | 3:.75 2:.75 1:.5 7b,:1 1:1",
         riff_t="lead", hook="रुकना नहीं, झुकना नहीं, सपना है बड़ा", hv="hm_omega",
         lines=["रात की बारिश, सड़क पे रोशनी", "दिल में आग है, आँखों में ख़ामोशी", "हर मोड़ पे, नया सबक़",
                "अपनी गली, अपना हक़"], lv="hf_alpha", seed=22),
    dict(bpm=84, key=(55, "kafi"), style="boom", prog=["Gm7", "C7", "Gm7", "D7"],
         riff="1':.5 7b:.5 5:1 4:.5 3b:.5 4:1 | 5:.5 3b:.5 1:1 2:.5 3b:.5 1:1",
         riff_t="shehnai", hook="समंदर किनारे, बातें हज़ार", hv="hf_beta",
         lines=["मरीन ड्राइव पे, ठंडी हवा", "दोस्तों के साथ, हर ग़म दवा", "छोटा सा कमरा, बड़े अरमान",
                "इसी शहर में, अपनी पहचान"], lv="hm_psi", seed=23),
]


def radio_gully(i):
    c = GULLY[i]
    bpm = c["bpm"]
    trap = c["style"] == "trap"
    spb = 60 / bpm
    beats_bar = 4
    BAR = beats_bar * spb
    K = Key(*c["key"])
    bar_unit = 2 if trap else 1  # trap: count in half-time 2-bar units
    lay = [("intro", 4), ("hook", 8), ("verse", 8), ("hook", 8), ("verse", 8), ("hook", 8), ("outro", 2)]
    if trap:  # half-time feel: 16-bar hooks/verses, one verse
        lay = [("intro", 4), ("hook", 16), ("verse", 16), ("hook", 16), ("outro", 2)]
    total = sum(b for _, b in lay)
    while total * BAR > 98:
        # drop one verse/hook pair from the middle
        lay = lay[:3] + lay[5:]
        total = sum(b for _, b in lay)
    m = I.Mix(total * BAR, tail=3.0, rt60=1.4)
    sa = f"{float(I.mtof(K.tonic + 12)):.1f}"
    tk = {"D": (f"tb_dha:{sa}", 0.32, 0.25), "N": (f"tb_na:{sa}", 0.25, 0.3), "T": (f"tb_ti:{sa}", 0.18, 0.3),
          "G": (f"tb_ge:{sa}", 0.3, 0.1), "S": (f"tb_ghe_slide:{sa}", 0.3, 0.1), "t": (f"tb_tin:{sa}", 0.22, 0.3)}
    if trap:
        kit = {"K": ("kick", 0.0, 0), "S": ("clap", 0.42, 0.0), "s": ("snare", 0.3, 0.05), "h": ("hat", 0.16, 0.3),
               "o": ("ohat", 0.12, -0.3)}
    else:
        kit = {"K": ("boom", 0.55, 0), "S": ("snare", 0.42, 0.0), "h": ("hat", 0.16, 0.3), "o": ("ohat", 0.1, -0.3),
               "c": ("clap", 0.15, 0.1)}
    riff = mel(c["riff"], K, 1 if c["riff_t"] != "lead" else 1, 0.8)
    prog = c["prog"]
    try:
        hook_v = _vox(c["hook"], c["hv"], 1.05)
        lines_v = [_vox(t, c["lv"], 1.1) for t in c["lines"]]
        ad = [_vox(t, c["hv"], 1.0) for t in ("हाँ!", "चल!", "गली सिग्नल")]
    except Exception as e:  # pragma: no cover
        print("gully: no TTS", e)
        hook_v, lines_v, ad = None, [], []
    pos = 0
    kicks = []
    for sec_i, (name, nb) in enumerate(lay):
        t0 = pos * BAR
        # dark pad
        pad_prog = [prog[(b // (2 if trap else 1)) % len(prog)] for b in range(nb)]
        play_chords(m, pad_prog, t0, bpm, "strings", 4, 0.45 if name != "hook" else 0.7, 56, 0.35, bright=0.15)
        if name in ("intro", "outro"):
            for b in range(0, nb, 2):
                play_plucks(m, shift(riff, b * 4), t0, bpm, c["riff_t"] if c["riff_t"] in ("sitar", "santoor") else "sitar",
                            0.6, 0.2, 0.4, seed=b)
            if name == "intro" and ad:
                m.add(ad[2], t0 + (nb - 1) * BAR, 0.55, 0, 0.3)
            pos += nb
            continue
        for b in range(nb):
            tb = t0 + b * BAR
            if trap:
                kp = "K......K..K....." if b % 2 == 0 else "K.....K...K..K.."
                hp_ = "h.h.h.h.h.h.hhhh" if b % 4 == 3 else "h.h.h.h.h.h.h.h."
                play_pattern(m, "........S.......", kit, tb, bpm, 1, seed=b + pos)
                play_pattern(m, hp_, kit, tb, bpm, 1, seed=b + pos + 50, human=0.002)
                if b % 4 == 1:
                    # triplet hat roll
                    for k in range(6):
                        m.add(I.hit("hat", k % 4), tb + 3 * spb + k * spb / 6, 0.12, 0.3, 0.05)
                ks = [tb + j * spb / 4 for j, ch in enumerate(kp) if ch == "K"]
                for kt in ks:
                    m.add(I.hit("kick", 1), kt, 0.45, 0, 0.0)
                kicks += ks
                # 808 bass following kick
                root = chord(pad_prog[b], 60, 29)[1]
                for j, kt in enumerate(ks):
                    nxt = ks[j + 1] if j + 1 < len(ks) else tb + BAR
                    m.add(I.bass808(root + (12 if (b % 4 == 3 and j == len(ks) - 1) else 0), nxt - kt - 0.02, 0.9,
                                    glide_from=root + 5 if j == 0 and b % 2 else None), kt, 0.55, 0, 0.0)
            else:
                kp = "K.....K...K....." if b % 2 == 0 else "K..K..K..K......"
                play_pattern(m, kp + "", kit, tb, bpm, 1, seed=b + pos, swing=0.16)
                play_pattern(m, "....S.......S..c", kit, tb, bpm, 1, seed=b + pos + 20, swing=0.16)
                play_pattern(m, "h.h.h.h.h.h.h.ho", kit, tb, bpm, 1, seed=b + pos + 40, swing=0.16)
                root = chord(pad_prog[b], 60, 33)[1]
                bl = [(0, 1.4, 0), (1.5, 0.4, 0), (2.5, 1.0, 7 if b % 2 else 3), (3.5, 0.4, 12)]
                for bb, dd, iv in bl:
                    m.add(I.bass_note(root + iv, dd * spb, 0.9, bright=0.2), tb + bb * spb, 0.55, 0, 0.0)
            # tabla chops
            tpat = ["D..N.T..G.N.T.t.", "D..N..T.S...N.T.", "..N.T.N.G...D...", "D.T.N.T.G.N.t.T."][(b + sec_i) % 4]
            play_pattern(m, tpat, tk, tb, bpm, 1, seed=b + 700 + pos, swing=0 if trap else 0.16, rev=0.15)
        # riff on top (every 2 bars)
        for b in range(0, nb, 2):
            if name == "hook" or b % 4 == 0:
                inst = c["riff_t"]
                if inst in ("sitar", "santoor"):
                    play_plucks(m, shift(riff, b * 4), t0, bpm, inst, 0.65, 0.25, 0.35, seed=b)
                else:
                    play_legato(m, shift(riff, b * 4), t0, bpm, inst, 0.55, 0.25, 0.3, seed=b,
                                transpose=12 if inst == "lead" else 0)
        # vocals
        if name == "hook" and hook_v is not None:
            step = 4 if trap else 2
            for b in range(0, nb, step):
                m.add(hook_v, t0 + b * BAR + 0.03, 0.75, 0, 0.18)
                m.add(hook_v, t0 + b * BAR + 0.045, 0.3, 0.6, 0.3)  # double
                m.add(ad[0], t0 + (b + step) * BAR - 1.5 * spb, 0.4, -0.5, 0.35)
        elif name == "verse" and lines_v:
            step = 4 if trap else 2
            for j, b in enumerate(range(0, nb, step)):
                m.add(lines_v[j % len(lines_v)], t0 + b * BAR + 0.03, 0.7, 0, 0.15)
                if j % 2 == 1:
                    m.add(ad[1], t0 + (b + step) * BAR - spb, 0.4, 0.5, 0.35)
        pos += nb
    return m.render(), dict(rms=-15.0, q=2, fade=2.5)


# ------------------------------------------------------------ Koliwada FM
def _koli_boat():
    """Boat song in 6/8: shehnai calls, harmonium + mandolin + voices answer."""
    bpm = 76.0  # dotted-quarter pulse
    spb = 60 / bpm
    BAR = 2 * spb
    K = Key(55, "khamaj")  # G Khamaj
    bars = 52
    m = I.Mix(bars * BAR, tail=3.5, rt60=1.8)
    prog = ["G", "G", "F", "G", "C", "G", "D", "G"]
    call1 = "5:1/3 6:1/3 5:1/3 3:2/3 2:1/3 | 1:1/3 2:1/3 3:1/3 5:1"
    resp1 = "6:1/3 7b:1/3 6:1/3 5:2/3 3:1/3 | 2:1/3 3:1/3 2:1/3 1:1"
    call2 = "1':2/3 7b:1/3 6:2/3 5:1/3 | 4:1/3 5:1/3 6:1/3 5:1"
    resp2 = "3:2/3 4:1/3 5:2/3 3:1/3 | 2:1/3 1:1/3 7b,:1/3 1:1"
    dk = {"g": ("dk_ga", 0.42, -0.15), "t": ("dk_ta", 0.26, -0.2), "i": ("dk_ti", 0.17, -0.25), "k": ("dk_ka", 0.2, 0)}
    mj = {"m": ("manjira", 0.14, 0.4)}
    for b in range(bars):
        t = b * BAR
        if b < 2:
            continue
        pat = "g.tgit" if b % 4 != 3 else "g.tgtt"
        play_pattern(m, pat, dk, t, bpm, 1, steps_per_beat=3, beats_per_bar=2, seed=b, swing=0.0)
        play_pattern(m, "m..m..", mj, t, bpm, 1, steps_per_beat=3, beats_per_bar=2, seed=b + 100)
        sym = prog[b % 8]
        notes, root = chord(sym, 60, 43)
        m.add(I.bass_note(root, 0.9 * spb, 0.8, bright=0.1), t, 0.45, 0, 0.0)
        m.add(I.bass_note(root + 7, 0.6 * spb, 0.6, bright=0.1), t + spb, 0.35, 0, 0.0)
    # chords: harmonium pumping on each pulse
    for b in range(bars):
        sym = prog[b % 8]
        notes, _ = chord(sym, 62)
        for p in range(2):
            for k, mm in enumerate(notes):
                m.add(I.harmonium_note(mm, spb * 0.8, 0.7, k), b * BAR + p * spb, 0.22, (k - 1) * 0.2, 0.25)
    # call & response blocks of 8 bars: call(2) resp(2) call(2) resp(2)
    for blk, start in enumerate(range(4, bars - 4, 8)):
        voice_resp = blk % 2 == 1
        for j, (cl, rs) in enumerate([(call1, resp1), (call2, resp2)]):
            tb = start + j * 4
            c_notes = mel(cl, K, 1, 0.85)
            r_notes = mel(rs, K, 1, 0.8)
            play_legato(m, c_notes, tb * BAR, bpm, "shehnai", 0.7, 0.15, 0.35, seed=tb)
            play_plucks(m, r_notes, (tb + 2) * BAR, bpm, "mandolin", 0.7, -0.25, 0.3, seed=tb)
            if voice_resp:
                play_legato(m, r_notes, (tb + 2) * BAR, bpm, "voice_aa", 0.65, -0.1, 0.45, seed=tb, transpose=-12)
                play_legato(m, r_notes, (tb + 2) * BAR, bpm, "voice_oo", 0.4, 0.3, 0.45, seed=tb + 1, transpose=-5)
            else:
                play_legato(m, r_notes, (tb + 2) * BAR, bpm, "bansuri", 0.5, -0.1, 0.4, seed=tb)
    # waves: slow filtered noise swells
    n = int((bars * BAR + 3) * I.SR)
    tt = np.arange(n) / I.SR
    wv = I.lp(I.noise(n, 77), 900) * (0.5 + 0.5 * np.sin(2 * np.pi * tt / 7.0) ** 2) * 0.04
    m.add(wv, 0, 1.0, 0, 0.2)
    m.add(I.hit("manjira", 0), bars * BAR - 2 * BAR, 0.3, 0.3, 0.5)
    return m.render(), dict(rms=-16.0, q=2, fade=3.0)


def _koli_lavani():
    """Lavani-style fast dholki with harmonium lead and ghungroo."""
    bpm = 132.0
    spb = 60 / bpm
    BAR = 4 * spb
    K = Key(57, "khamaj")  # A Khamaj
    bars = 46
    m = I.Mix(bars * BAR, tail=3.0, rt60=1.3)
    progA = ["A", "A", "G", "A", "D", "A", "E", "A"]
    A = mel("5:.5 5:.5 6:.5 5:.5 3:1 5:1 | 6:.5 7b:.5 6:.5 5:.5 6:2 | 7b:.5 6:.5 5:.5 4:.5 5:1 4:1 |"
            " 3:.5 4:.5 3:.5 2:.5 1:2 | 4:.5 4:.5 6:.5 4:.5 1':1 6:1 | 5:.5 6:.5 5:.5 3:.5 5:2 |"
            " 2:.5 3:.5 4:.5 5:.5 7#:1 5:1 | 1':3 r:1", K, 0, 0.85)
    B = mel("1':1 1':.5 7b:.5 6:1 5:1 | 6:.5 5:.5 4:.5 3:.5 5:2 | 4:1 4:.5 3:.5 2:1 4:1 | 3:.5 2:.5 1:.5 7b,:.5 1:2 |"
            " 1':1 2':.5 1':.5 7b:1 6:1 | 5:.5 6:.5 7b:.5 6:.5 5:2 | 2:.5 4:.5 5:.5 6:.5 7#:1 2':1 | 1':3 r:1", K, 0,
            0.85)
    dk = {"g": ("dk_ga", 0.45, -0.15), "t": ("dk_ta", 0.3, -0.2), "i": ("dk_ti", 0.18, -0.25), "k": ("dk_ka", 0.25, 0)}
    gh = {"s": ("shaker", 0.2, 0.45), "S": ("shaker", 0.3, 0.45)}
    sections = [("intro", 4, None), ("A", 8, A), ("B", 8, B), ("A", 8, A), ("brk", 2, None), ("B", 8, B),
                ("A", 8, A)]
    pos = 0
    for k, (name, nb, tune) in enumerate(sections):
        t0 = pos * BAR
        for b in range(nb):
            tb = t0 + b * BAR
            if name == "intro" and b < 2:
                play_pattern(m, "g...g...g...gtgt", dk, tb, bpm, 1, seed=b)
                continue
            if name == "brk":
                play_pattern(m, "gtgtgtgttititigg" if b == 0 else "g.g.g.tttttttttg", dk, tb, bpm, 1, seed=b + pos)
                continue
            pat = "g.tig.tit.g.tgti" if b % 4 != 3 else "g.tig.tittitigtg"
            play_pattern(m, pat, dk, tb, bpm, 1, seed=b + pos, human=0.003)
            play_pattern(m, "SsssSsssSsssSsss", gh, tb, bpm, 1, seed=b + pos + 300, human=0.002)
            for bt in (0, 2):
                m.add(I.hit("manjira", b % 3), tb + bt * spb, 0.12, 0.35, 0.25)
            # tuntuna drone (tonic 8ths)
            for e in range(8):
                f = float(I.mtof(K.tonic + (7 if e % 4 == 2 else 0)))
                sig = I.ks_string(f, 0.5, decay=0.5, bright=0.9, pos=0.08, seed=150 + e % 3, damp=0.2) * 0.2
                m.add(I.fade(sig, 0, 0.02), tb + e * spb / 2, 0.5, -0.4, 0.15)
        if tune is not None:
            prog = progA
            play_plucks(m, tune, t0, bpm, "harmlead", 1.0, 0.1, 0.25, seed=k)
            if name == "B":
                play_legato(m, tune, t0, bpm, "shehnai", 0.45, -0.2, 0.3, seed=k, transpose=12)
            for b in range(nb):
                notes, root = chord(prog[b % 8], 60, 33)
                for bt in (0, 2):
                    m.add(I.bass_note(root + (0 if bt == 0 else 7), 1.6 * spb, 0.8, bright=0.15), t0 + (b * 4 + bt) * spb,
                          0.45, 0, 0.0)
                for bt in (1, 3):
                    for kk, mm in enumerate(notes):
                        m.add(I.harmonium_note(mm, spb * 0.7, 0.6, kk), t0 + (b * 4 + bt) * spb, 0.15, 0.3, 0.2)
        pos += nb
    m.add(I.hit("dk_ga", 1), pos * BAR, 0.6, 0, 0.3)
    m.add(I.hit("jhanj", 1), pos * BAR, 0.35, 0.2, 0.4)
    return m.render(), dict(rms=-15.0, q=2, fade=1.5)


def _koli_dance():
    """Koli dance: dhol + banjo-ish mandolin tremolo + band, voices answer 'aa'."""
    bpm = 112.0
    spb = 60 / bpm
    BAR = 4 * spb
    K = Key(64, "khamaj")  # E Khamaj
    bars = 42
    m = I.Mix(bars * BAR, tail=3.0, rt60=1.5)
    prog = ["E", "D", "E", "E", "A", "E", "B", "E"]
    call = mel("1':.5 1':.5 7b:.5 6:.5 5:1 6:1 | 5:.5 4:.5 3:.5 4:.5 5:2", K, 0)
    resp = mel("3:.5 4:.5 5:.5 6:.5 5:1 3:1 | 2:.5 3:.5 2:.5 7b,:.5 1:2", K, 0)
    call2 = mel("4:1 6:.5 4:.5 1':1 6:1 | 5:.5 6:.5 5:.5 3:.5 5:2", K, 0)
    resp2 = mel("5:.5 4:.5 3:.5 2:.5 3:1 5:1 | 2:.5 3:.5 7#,:.5 2:.5 1:2", K, 0)
    dk = {"D": ("dha", 0.4, -0.2), "d": ("dha", 0.25, -0.2), "t": ("tin", 0.3, 0.15), "T": ("tin", 0.4, 0.15)}
    dl = {"g": ("dk_ga", 0.35, 0.25), "t": ("dk_ta", 0.24, 0.3), "i": ("dk_ti", 0.15, 0.3)}
    for b in range(bars):
        tb = b * BAR
        if b < 2:
            play_pattern(m, "D...D...D..tD.tt", dk, tb, bpm, 1, seed=b)
            continue
        play_pattern(m, "D..tD.t.d.tDt.t." if b % 4 != 3 else "D..tD.t.DtDtTTTT", dk, tb, bpm, 1, seed=b)
        play_pattern(m, "g.tig.tig.tig.ti", dl, tb, bpm, 1, seed=b + 50, swing=0.08)
        m.add(I.hit("jhanj_c", b % 4), tb + spb, 0.25, 0.1, 0.2)
        m.add(I.hit("jhanj_c", (b + 1) % 4), tb + 3 * spb, 0.25, 0.1, 0.2)
        sym = prog[b % 8]
        notes, root = chord(sym, 62, 40)
        for bt, iv in ((0, 0), (1.5, 7), (2, 0), (3.5, 7)):
            m.add(I.bass_note(root + iv, 0.45 * spb, 0.8, bright=0.25), tb + bt * spb, 0.45, 0, 0.0)
        # mandolin tremolo chords (banjo feel) on offbeats
        for e in range(8):
            if e % 2 == 1:
                for kk, mm in enumerate(notes):
                    m.add(I.mandolin_note(float(I.mtof(mm + 12)), 0.25, (e + kk) % 5), tb + e * spb / 2 + 0.006 * kk,
                          0.35, -0.3, 0.2)
    # call/response through the song
    for blk, start in enumerate(range(2, bars - 4, 8)):
        for j, (cl, rs) in enumerate([(call, resp), (call2, resp2)]):
            tb = (start + 4 * j) * 4
            lead_t = "shehnai" if blk % 2 == 0 else "brass"
            play_legato(m, shift(cl, tb), 0, bpm, lead_t, 0.8, 0.1, 0.3, seed=tb)
            play_legato(m, shift(rs, tb + 8), 0, bpm, "voice_aa", 0.9, -0.1, 0.4, seed=tb)
            play_legato(m, shift(rs, tb + 8), 0, bpm, "voice_oo", 0.5, 0.25, 0.4, seed=tb + 3, transpose=-12)
            play_plucks(m, shift(rs, tb + 8), 0, bpm, "mandolin", 0.5, 0.3, 0.3, seed=tb, transpose=12)
    try:
        hoy = [_vox("होय!", v, 1.0) for v in ("hm_omega", "hm_psi", "hf_alpha")]
        for b in range(2, bars - 4, 8):
            for k, s in enumerate(hoy):
                m.add(s, (b + 8) * BAR - spb + 0.03 * k, 0.3, (k - 1) * 0.6, 0.4)
    except Exception as e:  # pragma: no cover
        print("koli: no TTS", e)
    m.add(I.hit("dha", 0), bars * BAR, 0.6, 0, 0.3)
    m.add(I.hit("jhanj", 0), bars * BAR, 0.35, 0.2, 0.4)
    return m.render(), dict(rms=-15.0, q=2, fade=1.5)


# ------------------------------------------------------------------ idents
def _ident(kind):
    m = I.Mix(5.4, tail=2.0, rt60=1.5)
    if kind == "bambai":
        K = Key(64, "major")
        play_plucks(m, mel("1:.25 3:.25 5:.25 1':.75", K, 0), 0.0, 120, "santoor", 0.8, 0.2, 0.4)
        m.add(I.strings_chord([52, 59, 64, 68, 71], 3.8, 1.0, 1, 0.6, attack=0.1), 0.0, 0.7, 0, 0.4)
        play_legato(m, mel("5:.5 6:.5 5:.5 3:.5 1'!:3", K, 1), 2.6, 120, "shehnai", 0.8, 0, 0.4)
        for t, h in [(0.0, "tb_dha:329.6"), (0.25, "tb_na:329.6"), (0.5, "tb_dha:329.6"), (2.6, "tb_dha:329.6")]:
            m.add(I.hit(h, 1), t, 0.4, 0.1, 0.2)
        txt, voice, vt, lang = "Bambai Beat, ninety-eight point three!", "hf_alpha", 0.25, "en-us"
    elif kind == "gully":
        for k, t in enumerate([0, 0.33, 0.66, 1.0, 1.66]):
            m.add(I.hit("boom" if k % 2 == 0 else "snare", k), t, 0.6, 0, 0.1)
        m.add(I.bass808(37, 2.5, 1.0, glide_from=44), 1.0, 0.6, 0, 0)
        play_plucks(m, mel("1:.5 2b:.5 1:.5 5,:1.5", Key(61, "bhairavi"), 0), 0.0, 90, "sitar", 0.6, 0.2, 0.4)
        m.add(I.strings_chord([49, 56, 61, 64], 4.0, 1.0, 2, 0.15, attack=0.3), 0.0, 0.5, 0, 0.3)
        m.add(I.riser(1.0, 400, 5000), 0.0, 0.25, 0, 0.1)
        txt, voice, vt, lang = "Gully Signal, nine one one!", "hm_psi", 0.4, "en-us"
    else:
        K = Key(55, "khamaj")
        play_pattern(m, "g.tgit" * 3, {"g": ("dk_ga", 0.5, -0.1), "t": ("dk_ta", 0.3, -0.1), "i": ("dk_ti", 0.2, -0.1)},
                     0.0, 76, 3, steps_per_beat=3, beats_per_bar=2, seed=3)
        play_legato(m, mel("5:1/3 6:1/3 5:1/3 3:2/3 2:1/3 | 1:1/3 2:1/3 3:1/3 5:2", K, 1), 0.0, 76, "shehnai", 0.8,
                    0.1, 0.4)
        for k, mm in enumerate(chord("G", 62)[0]):
            m.add(I.harmonium_note(mm, 4.0, 0.7, k), 0.0, 0.25, (k - 1) * 0.3, 0.3)
        txt, voice, vt, lang = "कोळीवाडा एफ एम, एकशे चार", "hm_omega", 1.3, "hi"
    try:
        v = _vox(txt, voice, 1.0, lang=lang)
        # duck music under the voice
        n = m.dry.shape[1]
        a = int(vt * I.SR)
        duck = np.ones(n)
        e = min(n, a + len(v) + int(0.2 * I.SR))
        duck[a:e] = 0.45
        duck = I.smooth(duck, 0.05)
        m.dry *= duck
        m.send *= duck
        m.add(v, vt, 1.1, 0, 0.12)
    except Exception as e:  # pragma: no cover
        print("ident: no TTS", e)
    return m.render(), dict(rms=-15.0, q=2.5, max_len=6.0, fade=1.0)


MORE = {
    "loop_tension": loop_tension,
    "loop_explore_day": loop_explore_day,
    "loop_explore_night": loop_explore_night,
    "radio_bambai_1": lambda: radio_bambai(0),
    "radio_bambai_2": lambda: radio_bambai(1),
    "radio_bambai_3": lambda: radio_bambai(2),
    "radio_gully_1": lambda: radio_gully(0),
    "radio_gully_2": lambda: radio_gully(1),
    "radio_gully_3": lambda: radio_gully(2),
    "radio_koli_1": _koli_boat,
    "radio_koli_2": _koli_lavani,
    "radio_koli_3": _koli_dance,
    "ident_bambai": lambda: _ident("bambai"),
    "ident_gully": lambda: _ident("gully"),
    "ident_koli": lambda: _ident("koli"),
}
