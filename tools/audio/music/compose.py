"""Bombay Tera Adda - original score generator.

    python3 tools/audio/music/compose.py            # render everything
    python3 tools/audio/music/compose.py title_theme loop_chase   # just these

Writes Ogg Vorbis files to art/audio/music/. Deterministic (fixed seeds).
All instruments are synthesised in instruments.py; no samples are used.
Original compositions by the project, CC BY-SA 4.0.
"""
import multiprocessing as mp
import os
import sys
import time

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import instruments as I  # noqa: E402
from score import (Key, chord, mel, shift, play_legato, play_plucks, play_pattern,  # noqa: E402
                   play_chords, bassline)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "art", "audio", "music")
VERBOSE = os.environ.get("MUSIC_VERBOSE") == "1"


def arp(prog, center, seq, step=0.5, beats=4, vel=0.6, dur=None):
    """Arpeggiate chord symbols: seq indexes into chord tones (+octaves)."""
    out = []
    b = 0.0
    last = None
    for sym in prog:
        if sym != "-":
            last = sym
        if last and last != "N":
            ns, _ = chord(last, center)
            ext = ns + [n + 12 for n in ns] + [n + 24 for n in ns]
            for i in range(int(beats / step)):
                idx = seq[i % len(seq)]
                if idx is None:
                    continue
                out.append((b + i * step, dur or step, ext[idx], vel, False))
        b += beats
    return out


def stem_report(name, mix):
    if not VERBOSE:
        return
    for k, b in mix.buses.items():
        r = np.sqrt(np.mean(b ** 2))
        print(f"   {name}:{k:10s} rms {20*np.log10(r+1e-9):6.1f} dB  peak {np.max(np.abs(b)):.2f}")


# =================================================================== TITLE
def title_theme():
    bpm = 80.0
    spb = 60 / bpm
    BAR = 4 * spb
    K = Key(62, "yaman")  # D Yaman (Lydian): golden hour
    SA = "293.7"
    m = I.Mix(30 * BAR, loop=True, tail=4.0, rt60=2.0)

    intro = ["D", "-", "D", "-", "E/D", "-", "D", "-"]
    A = ["D", "-", "E/D", "-", "Bm", "-", "E", "-", "D", "-", "E/D", "-", "Bm", "-", "A", "D"]
    B = ["Bm", "-", "A", "-", "E", "-", "D", "-", "Bm", "-", "F#m", "-", "E", "-", "A", "-"]
    outro = ["D", "-", "D", "-"]
    prog = intro + A + B + A + outro  # in half bars (2 beats each)

    # harmonium chords throughout + drone
    play_chords(m, prog, 0, bpm, "harmonium", beats=2, gain=0.32, center=62, rev=0.25, bus="harm")
    for b in range(0, 30, 2):
        m.add(I.harmonium_note(50, 2 * BAR - 0.05, 0.7, 3), b * BAR, 0.28, -0.2, 0.2, bus="harm")
    # strings: soft in intro/A, fuller in B
    for start, sec, g in [(0, intro, 0.35), (4, A, 0.5), (12, B, 0.95), (20, A, 0.7), (28, outro, 0.4)]:
        play_chords(m, sec, start * BAR, bpm, "strings", beats=2, gain=g, center=57, rev=0.35,
                    bus="strings", bright=0.35)
    # wordless voices in B
    play_chords(m, B, 12 * BAR, bpm, "voice", beats=2, gain=0.35, center=64, rev=0.5, bus="voice")

    # santoor arpeggios: intro, outro and in A'
    seq = [0, 2, 3, 4, 5, 4, 3, 2]
    play_plucks(m, arp(intro, 74, seq, 0.5, 2, 0.55), 0, bpm, "santoor", 1.2, 0.3, 0.3, seed=1, bus="santoor")
    play_plucks(m, arp(outro, 74, seq, 0.5, 2, 0.5), 28 * BAR, bpm, "santoor", 1.2, 0.3, 0.3, seed=2, bus="santoor")
    play_plucks(m, arp(B, 74, [0, None, 2, None, 3, 2, None, 1], 0.5, 2, 0.35), 12 * BAR, bpm,
                "santoor", 0.8, 0.4, 0.3, seed=3, bus="santoor")

    # bansuri melodies
    alaap = mel("r:1 3^:2 2^:.5 1^:.5 | 7,:2 2:1 3:1 | 5~:3 4:1 | 3:3 r:1", K, 1, 0.7)
    melA = mel("5:1 3:.5 5:.5 6:1 5:1 | 4:.5 3:.5 2:.5 4:.5 6:2 | 6:1 7:.5 1':.5 7:1 6:.5 5:.5 |"
               " 3:1 2:.5 3:.5 2:2 | 5:1 3:.5 5:.5 6:1 5:1 | 4:.5 3:.5 2:.5 4:.5 6:1 7:1 |"
               " 1':1.5 7:.5 6:.5 5:.5 4:.5 3:.5 | 2:1 7,:.5 2:.5 1:2", K, 1)
    melB = mel("6:2 1':1 2':1 | 3':1.5 2':.5 1':1 7:1 | 2':2 7:1 6:1 | 1':3 r:1 |"
               " 6:1 7:1 1':1 2':1 | 3':1 2':.5 1':.5 7:1 6:1 | 7:1 6~:.5 5:.5 4:1 2:1 | 3:3 r:1", K, 1)
    lead = alaap + shift(melA, 16) + shift(melB, 48) + shift(melA, 80)
    play_legato(m, lead, 0, bpm, "bansuri", gain=0.75, pan=0.05, rev=0.35, seed=4, bus="bansuri")
    # santoor shadows the melody an octave down in A'
    play_plucks(m, shift(melA, 80), 0, bpm, "santoor", 0.8, -0.35, 0.3, seed=5, transpose=-12, bus="santoor")

    # percussion: tabla keherwa from A, dholak in B and A'
    kit = {"D": (f"tb_dha:{SA}", 0.42, 0.1), "G": (f"tb_ge:{SA}", 0.3, 0.1), "N": (f"tb_na:{SA}", 0.3, 0.15),
           "T": (f"tb_ti:{SA}", 0.22, 0.15), "K": (f"tb_ka:{SA}", 0.25, 0.05), "H": (f"tb_dhin:{SA}", 0.38, 0.1),
           "t": (f"tb_tin:{SA}", 0.3, 0.15)}
    theka = "D.G.N.T.N.K.H.N."
    fill = "D.G.N.TTN.KTH.NN"
    for b in range(4, 28):
        pat = fill if b % 4 == 3 else theka
        play_pattern(m, pat, kit, b * BAR, bpm, 1, seed=b, bus="tabla", rev=0.15)
    play_pattern(m, "D.G.N.T.N.K.H.N.", kit, 28 * BAR, bpm, 0.5, seed=60, bus="tabla")
    play_pattern(m, "tND..tND..tN", kit, 28 * BAR + 4 * spb, bpm, 1, steps_per_beat=3, seed=61, bus="tabla")
    m.add(I.hit(f"tb_dha:{SA}", 1), 30 * BAR, 0.5, 0.1, 0.3, bus="tabla")  # sam lands on the loop point
    dk = {"g": ("dk_ga", 0.4, -0.2), "t": ("dk_ta", 0.22, -0.25), "i": ("dk_ti", 0.18, -0.3)}
    for b in range(12, 28):
        play_pattern(m, "g..i.tg.g.ti.t.i" if b % 2 else "g..i.tg...ti.ti.", dk, b * BAR, bpm, 1,
                     seed=100 + b, swing=0.12, bus="dholak")
    for b in range(12, 28):
        for beat in (1, 3):
            m.add(I.hit("manjira", b % 3), b * BAR + beat * spb, 0.12, 0.4, 0.3, bus="perc")
    stem_report("title", m)
    return m.render(), dict(loop=True, rms=-17.0)


# ===================================================================== STINGS
def _sting(dur, rt=1.8):
    return I.Mix(dur, loop=False, tail=2.0, rt60=rt)


def sting_mission_start():
    bpm = 120.0
    spb = 0.5
    K = Key(62, "yaman")
    m = _sting(3.2)
    kit = {"t": ("tb_ti:293.7", 0.35, 0.2), "k": ("tb_ka:293.7", 0.3, -0.1), "n": ("tb_na:293.7", 0.4, 0.1),
           "D": ("tb_dha:293.7", 0.6, 0.0)}
    play_pattern(m, "tktktktkn.D.", kit, 0, bpm, 0.75, steps_per_beat=4, seed=1)
    m.add(I.hit("dha", 1), 1.5, 0.7, 0, 0.2)
    m.add(I.hit("manjira", 0), 1.5, 0.3, 0.3, 0.3)
    m.add(I.strings_chord([62, 66, 69, 76], 1.6, 1.0, 1, 0.6, attack=0.08), 1.5, 0.9, 0, 0.4)
    m.add(I.harmonium_note(50, 1.6, 0.8), 1.5, 0.4, 0, 0.3)
    notes = mel("5:.25 6:.25 7:.25 1':1.25", K, 1)
    play_legato(m, notes, 0.25 + 0.0, bpm * 1.0, "bansuri", gain=1.2, rev=0.4)
    play_plucks(m, mel("1:.25 3:.25 5:.25 1':.25 3':1", K, 1, 0.6), 1.5, bpm, "santoor", 0.4, 0.3, 0.4)
    return m.render(), dict(rms=-16.0)


def sting_mission_pass():
    bpm = 132.0
    spb = 60 / bpm
    K = Key(62, "major")
    m = _sting(4.2)
    kit = {"D": ("dha", 0.7, -0.1), "t": ("tin", 0.45, 0.15), "T": ("TASHA", 0.4, 0.3), "s": ("tasha", 0.3, 0.3)}
    play_pattern(m, "D.tDt.tD tTtTsTsT", kit, 0, bpm, 1, seed=3)
    t_hit = 4 * spb
    m.add(I.hit("dha", 2), t_hit, 0.9, 0, 0.3)
    m.add(I.hit("tin", 2), t_hit, 0.5, 0, 0.3)
    m.add(I.hit("jhanj", 0), t_hit, 0.5, 0.2, 0.4)
    m.add(I.hit("kick", 0), t_hit, 0.6, 0, 0.1)
    # brass + shehnai flourish
    flour = mel("5,:.25 1:.25 3:.25 5:.25 1':.5 7:.25 1':.25 2':.25 3'!:2", K, 1)
    play_legato(m, flour, 0.5 * spb, bpm, "shehnai", gain=1.1, rev=0.35)
    play_legato(m, mel("5,:.25 1:.25 3:.25 5:.25 5:.5 5:.25 5:.25 7:.25 1'!:2", K, 0), 0.5 * spb, bpm, "brass",
                gain=0.9, pan=-0.3, rev=0.3)
    m.add(I.brass_chord([62, 66, 69, 74], 1.6, 1.0, 2), t_hit, 0.9, 0, 0.35)
    m.add(I.strings_chord([50, 57, 62, 66, 69], 1.8, 1.0, 2, 0.7, attack=0.05), t_hit, 0.7, 0, 0.4)
    m.add(I.bass_note(38, 1.4, 1.0), t_hit, 0.8, 0, 0.05)
    play_pattern(m, "D.t.D.D.", kit, t_hit + 2 * spb, bpm, 0.5, seed=5)
    return m.render(), dict(rms=-15.0, max_len=5.0)


def sting_mission_fail():
    bpm = 100.0
    spb = 0.6
    m = _sting(3.6)
    # comic deflate: 'wah wah wah waaaah' on brass+shehnai, last one slides down
    notes = [(0.0, 0.5, 67, 0.9, False), (0.6, 0.5, 66, 0.85, False), (1.2, 0.5, 65, 0.8, False),
             (1.8, 0.4, 64, 0.85, False), (2.2, 1.2, 57, 0.7, True)]
    for tb, g, p in [("brass", 0.9, -0.2), ("shehnai", 0.45, 0.2)]:
        ev = [(s, d, mm, v, sl) for s, d, mm, v, sl in notes]
        sig = I.legato(ev, tb, seed=9, legato_frac=0.8)
        # wah: tremolo on each note
        tt = np.arange(len(sig)) / I.SR
        sig *= 0.75 + 0.25 * np.sin(2 * np.pi * 7 * tt) * (tt > 2.4)
        m.add(sig, 0.05, g, p, 0.3)
    # bayan boing down + soft dhol thud
    t = I.tarr(1.0)
    f = 160 * np.exp(-t / 0.35) + 60
    boing = np.sin(2 * np.pi * np.cumsum(f) / I.SR) * np.exp(-t / 0.5)
    m.add(I.fade(boing, 0.002, 0.05), 2.25, 0.5, 0, 0.2)
    m.add(I.hit("dha_lo", 0), 2.25, 0.5, 0, 0.2)
    for k, s in enumerate([0.0, 0.6, 1.2, 1.8]):
        m.add(I.hit("tb_ka:277", k), s, 0.3, 0.1, 0.1)
    return m.render(), dict(rms=-17.0)


def sting_wanted():
    m = _sting(2.8, 1.2)
    bpm = 140.0
    spb = 60 / bpm
    # accelerating tasha roll
    t = 0.0
    k = 0
    gap = 0.11
    while t < 1.35:
        m.add(I.hit("TASHA" if k % 4 == 0 else "tasha", k % 4), t, 0.25 + 0.4 * t, 0.25 * (-1) ** k, 0.1)
        t += gap
        gap = max(0.045, gap * 0.92)
        k += 1
    m.add(I.riser(1.4, 300, 4000), 0.0, 0.5, 0, 0.1)
    hit_t = 1.4
    for nm, g in [("dha_lo", 1.0), ("TASHA", 0.7), ("kick", 0.6), ("jhanj", 0.4)]:
        m.add(I.hit(nm, 1), hit_t, g, 0, 0.25)
    m.add(I.strings_chord([50, 51, 57, 62, 63], 1.1, 1.0, 4, 0.9, attack=0.01, release=0.4), hit_t, 1.0, 0, 0.3)
    m.add(I.stab([38, 50, 51], 0.6, 1.0), hit_t, 0.8, 0, 0.1)
    m.add(I.hit("dha_lo", 2), hit_t + 2 * spb, 0.6, 0, 0.2)
    m.add(I.hit("dha_lo", 3), hit_t + 2.5 * spb, 0.5, 0, 0.2)
    return m.render(), dict(rms=-14.5)


def sting_cleared():
    m = _sting(3.4, 2.2)
    K = Key(62, "major")
    bpm = 90.0
    m.add(I.strings_chord([50, 57, 62, 66, 71, 74], 2.6, 1.0, 6, 0.4, attack=0.25), 0.0, 1.0, 0, 0.45)
    m.add(I.harmonium_note(62, 2.4, 0.7), 0.0, 0.3, -0.2, 0.3)
    m.add(I.harmonium_note(66, 2.4, 0.7), 0.0, 0.25, 0.2, 0.3)
    play_legato(m, mel("3':.5 2':.5 1':.5 6:.5 1':2", K, 0), 0.3, bpm, "bansuri", gain=1.3, rev=0.45)
    m.add(I.hit("manjira", 0), 0.0, 0.25, 0.3, 0.4)
    m.add(I.hit("manjira", 1), 1.65, 0.2, -0.3, 0.4)
    m.add(I.hit("tb_tin:293.7", 0), 1.65, 0.35, 0.1, 0.3)
    return m.render(), dict(rms=-17.0)


def sting_chapter():
    m = _sting(7.5, 2.4)
    bpm = 100.0
    spb = 0.6
    K = Key(62, "yaman")
    kit = {"D": ("dha", 0.7, -0.1), "d": ("dha", 0.45, -0.1), "t": ("tin", 0.4, 0.15), "T": ("TASHA", 0.35, 0.3),
           "s": ("tasha", 0.25, 0.3)}
    play_pattern(m, "D..t..D.t.D.tsts D.tsD.tsDtDtTsTs", kit, 0, bpm, 2, seed=7)
    m.add(I.riser(2.0, 200, 5000, 3), 2.8, 0.4, 0, 0.1)
    big = 8 * spb  # 4.8 s
    for nm, g in [("dha", 1.0), ("dha_lo", 0.8), ("TASHA", 0.6), ("jhanj", 0.6), ("kick", 0.5)]:
        m.add(I.hit(nm, 3), big, g, 0, 0.35)
    m.add(I.strings_chord([50, 57, 62, 66, 68, 73], 2.8, 1.0, 8, 0.6, attack=0.04, release=1.2), big, 1.0, 0, 0.5)
    m.add(I.brass_chord([50, 57, 62, 66, 69], 2.0, 1.0, 8), big, 0.8, 0, 0.45)
    m.add(I.bass_note(38, 2.2, 1.0), big, 0.8, 0, 0.1)
    m.add(I.harmonium_note(50, 2.6, 0.9), 0.0, 0.3, 0, 0.3)
    m.add(I.harmonium_note(57, 4.6, 0.7), 0.2, 0.2, 0.2, 0.3)
    m.add(I.strings_chord([50, 57], 4.6, 0.7, 9, 0.2, attack=1.5), 0.0, 0.6, 0, 0.4)
    she = mel("3:1 4~:.5 5:.5 7:1.5 6:.5 | 5~:2 r:1 1'!:3", K, 0, 0.9)
    play_legato(m, she, 0.0, bpm, "shehnai", gain=1.0, pan=0.1, rev=0.45)
    return m.render(), dict(rms=-15.5, max_len=8.0, fade=1.8)


# ================================================================ PRACTICE
def dhol_practice_100():
    bpm = 100.0
    spb = 0.6
    BAR = 2.4
    lead = 2.0
    m = I.Mix(lead + 8 * BAR, loop=True, tail=2.0, rt60=1.2, loop_start=lead)
    kit = {"T": ("TASHA", 0.3, 0.3), "s": ("tasha", 0.16, 0.3), "x": ("tasha", 0.1, 0.35)}
    for b in range(8):
        pat = "T.s.x.s.T.s.xxs." if b % 4 != 3 else "T.s.x.s.T.sxT.TT"
        play_pattern(m, pat, kit, lead + b * BAR, bpm, 1, seed=b, human=0.002)
        for beat in range(4):
            nm = "jhanj" if beat == 0 and b % 4 == 0 else "jhanj_c"
            m.add(I.hit(nm, beat), lead + b * BAR + beat * spb, 0.22 if beat % 2 else 0.3, -0.3, 0.15)
    stem_report("practice", m)
    return m.render(), dict(loop=True, rms=-20.0, lead_in=lead)


# =================================================================== CHASE
def loop_chase():
    bpm = 140.0
    spb = 60 / bpm
    BAR = 4 * spb
    K = Key(52, "hijaz")  # E phrygian-dominant: urgent, filmi action
    bars = 32
    m = I.Mix(bars * BAR, loop=True, tail=2.0, rt60=1.1)
    prog = ["Em", "Em", "F", "Em", "Em", "Em", "Dm", "E"] * 4
    # driving dhol + tasha
    dk = {"D": ("dha", 0.42, -0.15), "d": ("dha", 0.26, -0.15), "t": ("tin", 0.3, 0.2), "T": ("tin", 0.4, 0.2)}
    ts = {"T": ("TASHA", 0.45, 0.35), "s": ("tasha", 0.3, 0.35), "x": ("tasha", 0.18, 0.4)}
    for b in range(bars):
        sec = b // 8
        dp = "D.tdT.tDd.tDT.tt" if b % 4 != 3 else "D.tdT.tDTtTtDDDD"
        play_pattern(m, dp, dk, b * BAR, bpm, 1, seed=b, bus="dhol")
        if sec != 0 or b >= 4:
            tp = "TsxsTsxsTsxsTxTs" if sec != 2 else "TxsxTxsxTsTsTsss"
            play_pattern(m, tp, ts, b * BAR, bpm, 1, seed=50 + b, bus="tasha")
        kk = {"k": ("kick", 0.5, 0), "c": ("clap", 0.3, 0.05)}
        play_pattern(m, "k...c..k..k.c..." if sec != 2 else "k.......c.......", kk, b * BAR, bpm, 1, seed=90 + b,
                     bus="kit")
        if b % 8 == 0:
            m.add(I.hit("jhanj", b), b * BAR, 0.4, 0.2, 0.3, bus="kit")
    # bass ostinato (16ths with octave jumps)
    bpat = [(i * 0.25, 0.22, 12 if i % 4 == 2 else 0, 1.0 if i % 4 == 0 else 0.75) for i in range(16)]
    play_plucks(m, bassline(prog, bpat, 4, 28), 0, bpm, "bass", 0.55, 0, 0.0, bus="bass")
    # synth stabs on the off-beats
    play_chords(m, prog, 0, bpm, "stab", 4, 1.8, 64, 0.15, bus="synth",
                pattern=[(0.0, 0.3), (0.75, 0.25), (1.5, 0.25), (2.5, 0.3), (3.25, 0.25)])
    # strings sustained in sections C/D
    play_chords(m, prog[16:], 16 * BAR, bpm, "strings", 4, 1.0, 59, 0.3, bus="strings", bright=0.8)
    # shehnai riff (sections B and D)
    riff = mel("1:.5 2b:.5 3:.5 2b:.5 1:.5 7,:.5 1:1 | 5:.75 4:.75 3:.5 2b:.5 3:.5 1:1 |"
               " 1:.5 2b:.5 3:.5 4:.5 5:1 6b~:1 | 5:.5 4:.5 3:.5 2b:.5 1:2", K, 1)
    for start in (8, 12, 24, 28):
        play_legato(m, shift(riff, start * 4), 0, bpm, "shehnai", gain=0.9, pan=0.1, rev=0.25, seed=start, bus="lead")
    # synth lead answering in section C
    ans = mel("5':1.5 4':.5 3':1 2b':1 | 3':4 | 5':1.5 6b':.5 5':1 4':1 | 3':4", K, 0)
    play_legato(m, shift(ans, 16 * 4), 0, bpm, "lead", gain=0.7, pan=-0.15, rev=0.3, bus="lead")
    play_legato(m, shift(ans, 20 * 4), 0, bpm, "lead", gain=0.7, pan=-0.15, rev=0.3, bus="lead")
    stem_report("chase", m)
    return m.render(), dict(loop=True, rms=-14.5)


# ================================================================ FESTIVAL
_VOX = {}


def vox(text, voice, speed=1.0, lang=None):
    """Kokoro-82M TTS phrase (Apache-2.0), cached on disk, resampled to SR."""
    from scipy.signal import resample_poly
    cache = os.path.join("/home/user/scratch_music/tts_cache")
    os.makedirs(cache, exist_ok=True)
    if lang is None:
        lang = "en-us" if voice.startswith(("am_", "af_", "bm_", "bf_")) else "hi"
    key = f"{voice}_{speed}_{lang}_{abs(hash_str(text))}"
    p = os.path.join(cache, key + ".npy")
    if os.path.exists(p):
        return np.load(p)
    from kokoro_onnx import Kokoro
    k = Kokoro("/home/user/tts/kokoro-v1.0.onnx", "/home/user/tts/voices-v1.0.bin")
    s, sr = k.create(text, voice=voice, speed=speed, lang=lang)
    s = np.asarray(s, dtype=float)
    s = resample_poly(s, 4, 3) if sr == 24000 else resample_poly(s, SR_INT, sr)
    # trim silence
    a = np.abs(s)
    idx = np.where(a > 0.02 * a.max())[0]
    s = s[max(0, idx[0] - 160): idx[-1] + 800]
    np.save(p, s)
    return s


SR_INT = I.SR


def hash_str(s):
    h = 0
    for ch in s:
        h = (h * 1000003 + ord(ch)) % (2 ** 61 - 1)
    return h


def loop_festival():
    bpm = 104.0
    spb = 60 / bpm
    BAR = 4 * spb
    bars = 24
    K = Key(60, "khamaj")  # C Khamaj: brass-band bright
    m = I.Mix(bars * BAR, loop=True, tail=2.5, rt60=1.5)
    # pathak: several dhols (spread), tashas, jhanj
    dk = {"D": ("dha", 0.42, -0.35), "d": ("dha", 0.27, -0.35), "t": ("tin", 0.32, -0.2), "T": ("tin", 0.44, -0.2)}
    dk2 = {"D": ("dha_lo", 0.36, 0.35), "d": ("dha_lo", 0.24, 0.35), "t": ("tin_hi", 0.28, 0.2), "T": ("tin_hi", 0.4, 0.2)}
    ts = {"T": ("TASHA", 0.48, 0.5), "s": ("tasha", 0.3, 0.5), "x": ("tasha", 0.16, 0.55)}
    ts2 = {"T": ("TASHA", 0.42, -0.5), "s": ("tasha", 0.27, -0.5), "x": ("tasha", 0.15, -0.55)}
    jh = {"J": ("jhanj_c", 0.35, 0.1), "j": ("jhanj_c", 0.2, 0.1), "O": ("jhanj", 0.3, 0.1)}
    grooves = ["D..tD.t.D.tDt.t.", "D..tD.t.D.tDT.TT"]
    groove2 = "d.t.d.tdd.t.d.tT"
    for b in range(bars):
        sec = b // 8
        play_pattern(m, grooves[1 if b % 4 == 3 else 0], dk, b * BAR, bpm, 1, seed=b, bus="dhol")
        play_pattern(m, groove2, dk2, b * BAR, bpm, 1, seed=200 + b, bus="dhol", human=0.007)
        tp = "T.sxT.sxT.sxTsTs" if sec != 1 else "TsxsTsxsTsxsTsTT"
        play_pattern(m, tp, ts, b * BAR, bpm, 1, seed=300 + b, bus="tasha")
        play_pattern(m, "x.T.x.T.x.TsT.T.", ts2, b * BAR, bpm, 1, seed=400 + b, bus="tasha", human=0.006)
        play_pattern(m, "O.j.J.j.J.j.J.jj" if b % 8 == 0 else "J.j.J.j.J.j.J.jj", jh, b * BAR, bpm, 1,
                     seed=500 + b, bus="perc")
    # brass-band melody in section B, harmonium/banjo-ish mandolin in C
    prog = ["C", "C", "F", "C", "C", "Bb", "G", "C"]
    tune = mel("5:1 5:.5 6:.5 5:1 3:1 | 4:.5 5:.5 4:.5 3:.5 2:2 | 4:1 4:.5 5:.5 4:1 2:1 |"
               " 3:.5 4:.5 3:.5 2:.5 1:2 | 5:1 5:.5 6:.5 7b:1 6:1 | 5:.5 6:.5 5:.5 4:.5 3:2 |"
               " 2:1 3:.5 4:.5 5:1 7,:1 | 1:3 r:1", K, 1)
    play_legato(m, shift(tune, 8 * 4), 0, bpm, "brass", gain=1.0, pan=0.0, rev=0.3, bus="band")
    play_legato(m, shift(tune, 8 * 4), 0, bpm, "shehnai", gain=0.55, pan=0.2, rev=0.3, transpose=12, bus="band")
    play_chords(m, prog, 8 * BAR, bpm, "brass", 4, 0.35, 55, 0.3, bus="band")
    play_plucks(m, shift(tune, 16 * 4), 0, bpm, "mandolin", 0.6, -0.2, 0.25, bus="band")
    play_chords(m, prog, 16 * BAR, bpm, "harmonium", 4, 0.3, 60, 0.3, bus="band")
    bp_ = [(0, 0.9, 0), (2, 0.9, 7)]
    play_plucks(m, bassline(prog * 2, bp_, 4, 36), 8 * BAR, bpm, "bass", 0.45, 0, 0.0, bus="band")
    # crowd chant: leader + crowd response (Kokoro TTS voices layered)
    try:
        lead = vox("गणपती बाप्पा", "hm_omega", 1.05)
        resp = [vox("मोरया!", v, 1.0) for v in ("hm_omega", "hm_psi", "hf_alpha", "hf_beta")]
        r = np.random.default_rng(7)
        for b in range(0, bars, 4):
            m.add(lead, b * BAR + 0.02, 0.6, 0.0, 0.3, bus="crowd")
            for k, sresp in enumerate(resp * 2):
                m.add(sresp, b * BAR + 2 * BAR - 2 * spb + r.uniform(0, 0.06), 0.28, r.uniform(-0.8, 0.8), 0.5,
                      bus="crowd")
    except Exception as e:  # TTS optional
        print("festival: no TTS", e)
    stem_report("festival", m)
    return m.render(), dict(loop=True, rms=-14.5)


# ================================================================= REGISTRY
from compose_more import MORE  # noqa: E402

PIECES = {
    "title_theme": title_theme,
    "sting_mission_start": sting_mission_start,
    "sting_mission_pass": sting_mission_pass,
    "sting_mission_fail": sting_mission_fail,
    "sting_wanted": sting_wanted,
    "sting_cleared": sting_cleared,
    "sting_chapter": sting_chapter,
    "dhol_practice_100": dhol_practice_100,
    "loop_chase": loop_chase,
    "loop_festival": loop_festival,
}
PIECES.update(MORE)


def decode_peak(path):
    import subprocess
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "2", "-"],
                         capture_output=True, check=True).stdout
    return float(np.max(np.abs(np.frombuffer(raw, np.float32)))) if raw else 0.0


def render_one(name):
    t0 = time.time()
    audio, meta = PIECES[name]()
    q = meta.get("q", 2.5)
    x = I.master(audio, target_rms_db=meta.get("rms", -16.0), ceiling_db=-1.8)
    if meta.get("lead_in"):
        x[:, : int(meta["lead_in"] * I.SR)] = 0.0
    if not meta.get("loop"):
        # tidy tail: trim trailing silence, cap length, fade out
        a = np.max(np.abs(x), axis=0)
        idx = np.where(a > 1e-3)[0]
        end = min(x.shape[1], (idx[-1] if len(idx) else x.shape[1]) + int(0.05 * I.SR))
        if meta.get("max_len"):
            end = min(end, int(meta["max_len"] * I.SR))
        x = x[:, :end]
        fl = min(end, int(meta.get("fade", 1.0) * I.SR))
        x[:, end - fl:] *= np.linspace(1, 0, fl) ** 2
        x[:, :96] *= np.linspace(0, 1, 96)
    path = os.path.join(OUT, name + ".ogg")
    for _ in range(4):  # Vorbis can overshoot on sharp transients: keep decoded peak <= -1 dBFS
        I.write_ogg(path, x, q=q)
        pk = decode_peak(path)
        if pk <= 10 ** (-1.0 / 20):
            break
        x = x * (10 ** (-1.15 / 20) / pk)
    return name, x.shape[1] / I.SR, os.path.getsize(path), time.time() - t0


def main():
    names = sys.argv[1:] or list(PIECES)
    with mp.Pool(min(4, len(names)), maxtasksperchild=1) as pool:
        for name, dur, size, el in pool.imap_unordered(render_one, names):
            print(f"{name:24s} {dur:7.2f}s {size/1024:7.1f} KB  ({el:.1f}s)", flush=True)


if __name__ == "__main__":
    main()
