"""Ambience: stereo seamless beds (32 kHz) and mono one-shots for random
placement (22.05 kHz).  Crowd / TV / PA murmur is built from many lines of
Kokoro TTS (Apache-2.0 model, run locally) that are pitch-shifted, layered,
low-passed and drowned in synthetic reverb until they are unintelligible.
Everything else is synthesis (see synth.py).

    python3 tools/audio/sfx/gen_ambience.py            # all
    python3 tools/audio/sfx/gen_ambience.py bed_sea crow  # only matching names

Kokoro renders are cached in $BTA_AUDIO_CACHE (default /tmp/bta_audio_cache).
Without kokoro_onnx installed, the murmur falls back to formant-noise babble.
"""
import os
import sys

import numpy as np

import synth as S

SRA = 32000   # beds
SRO = 22050   # one-shots
A = S.AMB_DIR
R = np.random.default_rng(1661)
ONLY = sys.argv[1:]


def want(name):
    return not ONLY or any(o in name for o in ONLY)


def N(sec, sr=SRA):
    return int(sec * sr)


# ====================================================================== voice
CACHE = os.environ.get("BTA_AUDIO_CACHE", "/tmp/bta_audio_cache")
KOKORO = ("/home/user/tts/kokoro-v1.0.onnx", "/home/user/tts/voices-v1.0.bin")

CHATTER = [
    "अरे भाई, कितने का दिया? थोड़ा कम करो ना।",
    "हाँ हाँ, कल मिलते हैं, शाम को आना पक्का।",
    "चल ना यार, देर हो रही है, बस निकल जाएगी।",
    "उसने बोला था कि वो आएगा, पर अभी तक नहीं आया।",
    "मम्मी ने बोला है जल्दी घर आना, बारिश होने वाली है।",
    "ये वाला दिखाओ, नहीं नहीं, वो नीला वाला।",
    "आज बहुत भीड़ है, कल आते तो अच्छा था।",
    "अरे सुनो, तुम्हारा फ़ोन बज रहा है।",
    "काम कैसा चल रहा है? सब ठीक है ना?",
    "मैं तो बोल रहा हूँ, ये सौदा अच्छा है।",
    "पैसे बाद में दे देना, कोई बात नहीं।",
    "क्या बात कर रहे हो, सच में? मुझे पता ही नहीं था।",
    "ज़रा साइड दो भाई, सामान भारी है।",
    "चाय पियोगे? चलो कटिंग लेते हैं।",
    "बाजू हो जाओ, गाड़ी आ रही है।",
    "कितना टाइम लगेगा? आधा घंटा? ठीक है।",
    "अरे वाह, बहुत बढ़िया, एकदम मस्त।",
    "उधर मत जाओ, उधर बहुत ट्रैफ़िक है।",
]
HAWKER = [
    "ताज़ा सब्ज़ी ले लो, आलू प्याज़ टमाटर, सस्ता सस्ता!",
    "दस का दो, दस का दो, ले लो ले लो!",
    "केला ले लो, मीठा केला, चालीस रुपये दर्जन!",
    "गरम गरम वड़ा पाव, गरम गरम!",
    "चाय चाय, गरम चाय, कटिंग चाय!",
    "आओ आओ, देख लो, बढ़िया माल, सस्ता माल!",
]
KIDS = [
    "अरे इधर आ, पकड़ो पकड़ो!",
    "मेरी बारी है, अब मेरी बारी!",
    "आउट! तू आउट है!",
    "भागो भागो, वो आ गया!",
    "बॉल फेंक ना, जल्दी!",
]
TV = [
    "और अब देखिए आज की बड़ी खबर, शहर में भारी बारिश की चेतावनी।",
    "तुमने ऐसा क्यों किया? मैंने तुम पर भरोसा किया था!",
    "मैं इस घर की बहू हूँ, और मैं चुप नहीं रहूँगी।",
    "मौसम विभाग के अनुसार अगले दो दिन तेज़ हवाएँ चलेंगी।",
    "माँ जी, आप चिंता मत कीजिए, सब ठीक हो जाएगा।",
    "ब्रेक के बाद हम फिर लौटेंगे, देखते रहिए।",
]
PA = [
    "कृपया ध्यान दें। प्लेटफ़ॉर्म नंबर तीन पर आने वाली धीमी लोकल, बारह डिब्बों की है।",
    "यात्रियों से निवेदन है कि पटरी पार न करें। कृपया पुल का प्रयोग करें।",
    "प्लेटफ़ॉर्म नंबर एक पर आने वाली तेज़ लोकल, कुछ ही समय में पहुँचेगी।",
]
VOICES_M = ["hm_omega", "hm_psi"]
VOICES_F = ["hf_alpha", "hf_beta"]
_kok = None


def tts(text, voice, speed=1.0):
    """Kokoro line at SRA (cached)."""
    global _kok
    os.makedirs(CACHE, exist_ok=True)
    key = f"{S.hash_str(text + voice + str(speed)):08x}.npy"
    p = os.path.join(CACHE, key)
    if os.path.exists(p):
        return np.load(p)
    try:
        if _kok is None:
            from kokoro_onnx import Kokoro
            _kok = Kokoro(*KOKORO)
        x, sr = _kok.create(text, voice=voice, speed=speed, lang="hi")
        x = np.asarray(x, float)
        x = S.resample(x, sr / SRA)
    except Exception as e:  # fallback: formant-shaped noise syllables
        print("  (kokoro unavailable, using noise babble:", type(e).__name__, ")")
        x = fake_speech(len(text) * 0.07, voice.startswith("hf"))
    np.save(p, x)
    return x


def fake_speech(dur, female):
    n = N(dur)
    t = S.secs(n, SRA)
    f0 = (210 if female else 120) * (1 + 0.15 * S.smooth_rand(n, SRA, 2, R, False))
    syl = 0.5 + 0.5 * np.sin(2 * np.pi * 4.5 * t + 3 * S.smooth_rand(n, SRA, 1, R, False))
    src = S.harmonic_osc(f0, SRA, [1 / k for k in range(1, 25)]) * syl ** 2
    y = sum(S.tv_bandpass(src, fc * (1 + 0.3 * S.smooth_rand(n, SRA, 4, R, False)), 5, SRA)
            for fc in (550, 1500, 2500))
    return y / (np.max(np.abs(y)) + 1e-9) * 0.5


def voice_bank(lines, voices, speeds=(0.9, 1.0, 1.1)):
    bank = []
    for i, line in enumerate(lines):
        v = voices[i % len(voices)]
        sp = speeds[i % len(speeds)]
        x = tts(line, v, sp)
        bank.append(x / (np.max(np.abs(x)) + 1e-9))
    return bank


def babble_layer(n, bank, count, rng, dist=(8, 40), pitch=(0.85, 1.2), pan_w=1.0, lp_base=6000):
    """Many overlapping, pitch-shifted lines in three distance buses."""
    buses = [np.zeros((n, 2)) for _ in range(3)]
    for _ in range(count):
        x = bank[rng.integers(len(bank))]
        x = S.resample(x, rng.uniform(*pitch))
        d = rng.uniform(*dist)
        b = 0 if d < dist[0] + (dist[1] - dist[0]) / 3 else (1 if d < dist[0] + 2 * (dist[1] - dist[0]) / 3 else 2)
        st = S.pan(x, rng.uniform(-pan_w, pan_w)) / (1 + d / 6)
        S.place(buses[b], st, rng.integers(n), circular=True)
    out = np.zeros((n, 2))
    for b, cut in enumerate([lp_base, lp_base * 0.55, lp_base * 0.3]):
        out += S.lp(buses[b], cut, SRA, 2, circular=True)
    return out


# ====================================================================== sources
def horn(kind, dur, sr, rng):
    n = int(dur * sr)
    t = S.secs(n, sr)
    if kind == "car":
        fs, harm, form = [rng.uniform(400, 440), rng.uniform(490, 530)], 10, [(1100, 2, 8), (2400, 3, 6)]
    elif kind == "bike":
        fs, harm, form = [rng.uniform(1400, 1600), rng.uniform(1800, 1950)], 4, [(3000, 2, 4)]
    elif kind == "scooter":
        fs, harm, form = [rng.uniform(1900, 2200)], 4, [(3500, 2, 4)]
    elif kind == "auto":
        fs, harm, form = [rng.uniform(1150, 1300)], 6, [(2600, 3, 6)]
    elif kind == "taxi":
        fs, harm, form = [rng.uniform(320, 345), rng.uniform(405, 425)], 12, [(900, 2, 8), (2000, 3, 5)]
    else:  # bus / truck air horn chord
        fs, harm, form = [rng.uniform(180, 190), rng.uniform(230, 236), rng.uniform(275, 280)], 18, [(700, 1.5, 6), (1500, 2, 4)]
    y = np.zeros(n)
    for f in fs:
        fr = f * (1 + 0.003 * np.sin(2 * np.pi * rng.uniform(4, 7) * t)) * (1 - 0.02 * np.exp(-t / 0.03))
        ph = S.phase_from_freq(fr, sr)
        y += S.softclip(np.sin(ph) * 3, 3) + 0.2 * np.sin(2 * ph)
    for fo, q, g in form:
        y = S.peq(y, fo, q, g, sr)
    y = S.lp(y, min(9000, fs[0] * harm), sr)
    env = np.minimum(1, t / 0.012) * np.minimum(1, (dur - t) / 0.03).clip(0)
    return y * env / len(fs)


def horn_pattern(kind, sr, rng):
    pat = rng.choice(["one", "two", "long", "three", "lean"], p=[.25, .3, .2, .15, .1])
    segs = {"one": [0.25], "two": [0.12, 0.2], "long": [0.9], "three": [0.1, 0.1, 0.25], "lean": [1.8]}[pat]
    out = []
    for i, d in enumerate(segs):
        out.append(horn(kind, d * rng.uniform(0.8, 1.3), sr, rng))
        out.append(np.zeros(int(sr * rng.uniform(0.06, 0.12))))
    return np.concatenate(out)


def distant(x, sr, d, rng):
    """Air absorption + spreading loss for a source at d metres."""
    cut = 9000 / (1 + d / 60)
    y = S.lp(x, max(cut, 500), sr, 2)
    return y / (1 + d / 15)


def place_st(buf, x, pos, p, gain=1.0, circular=True, itd=True):
    st = S.pan(x, p) * gain
    if itd:  # tiny interaural delay toward the far ear
        dl = int(abs(p) * 0.0005 * SRA)
        if dl:
            ch = 1 if p < 0 else 0
            st[:, ch] = np.concatenate([np.zeros(dl), st[:-dl, ch]])
    S.place(buf, st, pos, circular=circular)


def crow_call(sr, rng, caws=3, size=1.0):
    out = []
    for i in range(caws):
        dur = rng.uniform(0.28, 0.42)
        n = int(dur * sr)
        t = S.secs(n, sr)
        f0 = rng.uniform(560, 680) / size * (1 + 0.12 * np.sin(np.pi * t / dur) - 0.05 * t / dur)
        jit = 1 + 0.04 * S.smooth_rand(n, sr, 300, rng, False)
        ph = S.phase_from_freq(f0 * jit, sr)
        src = sum(np.sin(k * ph) / k ** 0.8 for k in range(1, 14) if k * 650 < sr * 0.45)
        src *= 1 + 0.5 * np.sin(ph / 2)                           # period-doubling rasp
        src += S.white(n, rng) * 0.5 * (1 + np.sin(ph))           # hoarse breath
        y = sum(S.reson(src, fc, q, sr) * g for fc, q, g in [(1250, 4, 1), (2150, 5, .8), (3400, 6, .4)])
        env = np.minimum(1, t / 0.02) * np.minimum(1, (dur - t) / 0.07).clip(0) * (0.8 + 0.2 * np.exp(-t / 0.05))
        out += [y * env, np.zeros(int(sr * rng.uniform(0.25, 0.5)))]
    return np.concatenate(out)


def koel_call(sr, rng, reps=5):
    out = []
    f1 = rng.uniform(640, 720)
    for i in range(reps):
        f = f1 * (1.06 ** i)
        for dur, a, b in [(0.14, 1.0, 1.0), (0.38, 1.0, 1.38)]:
            n = int(dur * sr)
            t = S.secs(n, sr)
            fr = f * (a + (b - a) * (t / dur) ** 0.7)
            ph = S.phase_from_freq(fr, sr)
            y = np.sin(ph) + 0.12 * np.sin(2 * ph) + 0.04 * np.sin(3 * ph)
            env = np.sin(np.pi * t / dur) ** 0.6
            out += [y * env * (0.6 + 0.08 * i), np.zeros(int(sr * 0.04))]
        out.append(np.zeros(int(sr * rng.uniform(0.35, 0.5))))
    return np.concatenate(out)


def pigeon_coo(sr, rng):
    out = []
    for dur, fa, fb in [(0.25, 330, 420), (0.45, 420, 360), (0.3, 380, 320)]:
        n = int(dur * sr)
        t = S.secs(n, sr)
        fr = (fa + (fb - fa) * t / dur) * rng.uniform(0.95, 1.05)
        ph = S.phase_from_freq(fr, sr)
        y = np.sin(ph) + 0.3 * np.sin(2 * ph) + 0.1 * np.sin(3 * ph)
        y *= 0.6 + 0.4 * np.sin(2 * np.pi * 28 * t)          # throaty warble
        y = S.lp(y, 1200, sr)
        out += [y * np.sin(np.pi * t / dur) ** 0.8, np.zeros(int(sr * 0.05))]
    return np.concatenate(out)


def dog_bark(sr, rng, barks=2, size=1.0):
    out = []
    for i in range(barks):
        dur = rng.uniform(0.13, 0.2) * size
        n = int(dur * sr)
        t = S.secs(n, sr)
        f0 = rng.uniform(380, 520) / size * (1 + 0.35 * np.sin(np.pi * t / dur * 0.8))
        ph = S.phase_from_freq(f0 * (1 + 0.05 * S.white(n, rng) * 0.2), sr)
        src = sum(np.sin(k * ph) / k for k in range(1, 16))
        src = S.softclip(src * 2, 2) + S.white(n, rng) * 0.6
        y = sum(S.reson(src, fc / size ** 0.5, q, sr) * g for fc, q, g in [(700, 3, 1), (1500, 4, .8), (2600, 5, .5)])
        env = np.minimum(1, t / 0.006) * np.exp(-t / (dur * 0.5))
        out += [y * env, np.zeros(int(sr * rng.uniform(0.15, 0.35)))]
    return np.concatenate(out)


BELL = [(0.5, 1.0, 4.0), (1.0, 0.9, 3.0), (1.19, 0.6, 2.2), (1.5, 0.5, 2.0), (2.0, 0.7, 1.6),
        (2.52, 0.4, 1.1), (2.66, 0.35, 1.0), (3.01, 0.3, 0.8), (4.07, 0.2, 0.5), (5.33, 0.1, 0.3)]


def bell(sr, rng, f0, dur, decay_scale=1.0):
    n = int(dur * sr)
    fr, dc, am = [], [], []
    for r, a, d in BELL:
        for det in (1.0, 1.0 + rng.uniform(0.001, 0.004)):  # beating doublets
            fr.append(f0 * r * det)
            dc.append(d * decay_scale)
            am.append(a * 0.5)
    y = S.modal(n, sr, fr, dc, am, rng)
    y += S.bp(S.white(n, rng), 1000, 8000, sr) * S.env_exp(n, sr, 0.004) * 0.3
    return y


def thunder(sr, rng, close):
    n = int((7 if close else 8) * sr)
    t = S.secs(n, sr)
    y = np.zeros(n)
    if close:
        crack = S.hp(S.white(n, rng), 300, sr) * S.env_exp(n, sr, 0.25, 0.002) * (1 + 3 * (rng.random(n) < 0.02))
        y += S.lp(crack, 6000, sr) * 0.9
    roll = S.brown(n, sr, rng) * 0.4 + S.lp(S.white(n, rng), 300, sr) * 2
    rumble_env = np.zeros(n)
    for _ in range(10):
        c = rng.uniform(0.1, 5.5)
        rumble_env += rng.uniform(0.3, 1) * np.exp(-((t - c) / rng.uniform(0.2, 0.8)) ** 2)
    rumble_env *= np.exp(-t / (2.5 if close else 3.5)) * np.minimum(1, t / (0.05 if close else 0.6))
    y += S.lp(roll, 400 if close else 220, sr, 4) * rumble_env * 1.5
    return y


def wave_crash(sr, rng, dur=6.0, big=1.0):
    n = int(dur * sr)
    t = S.secs(n, sr)
    pk = rng.uniform(1.6, 2.2)
    swell = np.exp(-((t - pk) / 0.9) ** 2) * (t < pk) + (t >= pk) * np.exp(-(t - pk) / 0.25)
    y = S.tv_lowpass(S.white(n, rng), 200 + 1200 * swell, sr) * swell * 0.8
    crash_env = (t >= pk) * np.exp(-(t - pk) / (0.35 * big)) * np.minimum(1, (t - pk).clip(0) / 0.03)
    y += S.bp(S.white(n, rng), 150, 9000, sr) * crash_env * 1.2
    y += np.sin(2 * np.pi * 45 * t) * crash_env * 0.6 * big  # body hitting the tetrapods
    fizz = (t >= pk + 0.1) * np.exp(-(t - pk - 0.1).clip(0) / 1.6) * np.minimum(1, (t - pk - 0.1).clip(0) / 0.3)
    crackle = S.hp(S.white(n, rng), 2500, sr) * (0.4 + (rng.random(n) < 0.05) * 3)
    y += S.lp(crackle, 10000, sr) * fizz * 0.35
    # back-wash gurgle between the stones
    for _ in range(int(40 * big)):
        k = int(0.05 * sr)
        tt = S.secs(k, sr)
        f = rng.uniform(300, 1500) * (1 + 3 * tt)
        b = np.sin(S.phase_from_freq(f, sr)) * np.exp(-tt / 0.012)
        S.place(y, b * rng.uniform(0.02, 0.1), (pk + 0.5 + rng.exponential(1.0)) * sr)
    return y


def kettle_whistle(sr, rng):
    n = int(3.0 * sr)
    t = S.secs(n, sr)
    rise = np.minimum(1, t / 1.2)
    f = 1500 + 900 * rise + 40 * S.smooth_rand(n, sr, 8, rng, False)
    tone = np.sin(S.phase_from_freq(f, sr)) * (0.3 + 0.7 * rise)
    tone *= 0.8 + 0.2 * S.smooth_rand(n, sr, 25, rng, False)
    hiss = S.tv_bandpass(S.white(n, rng), f, 8, sr) * 0.6 + S.hp(S.white(n, rng), 3000, sr) * 0.1
    env = np.minimum(1, t / 0.4) * np.minimum(1, (3.0 - t) / 0.4)
    return (tone * 0.6 + hiss) * env


def pressure_cooker(sr, rng):
    n = int(3.2 * sr)
    t = S.secs(n, sr)
    env = np.minimum(1, t / 0.25) * np.minimum(1, (3.2 - t) / 0.5).clip(0)
    f = 2300 * (1 + 0.04 * S.smooth_rand(n, sr, 6, rng, False)) * (1 + 0.08 * np.minimum(1, t / 0.4))
    jig = 0.5 + 0.5 * np.abs(S.smooth_rand(n, sr, 35, rng, False))     # weight dancing
    tone = np.sin(S.phase_from_freq(f, sr)) * 0.5 + np.sin(S.phase_from_freq(f * 1.5, sr)) * 0.15
    steam = S.tv_bandpass(S.white(n, rng), f, 6, sr) * 1.2 + S.hp(S.white(n, rng), 2500, sr) * 0.35
    rattle = S.bp(S.white(n, rng), 1500, 6000, sr) * (rng.random(n) < 0.01) * 4
    y = (tone + steam) * jig * env + S.lp(rattle, 6000, sr) * env * jig
    return y


def train_horn(sr, rng):
    n = int(2.6 * sr)
    t = S.secs(n, sr)
    y = np.zeros(n)
    for f, a, t0, t1 in [(494, 1.0, 0.0, 0.5), (415, 1.0, 0.45, 2.4), (494, 0.7, 0.45, 2.4)]:
        on = ((t >= t0) & (t < t1)).astype(float)
        on = S.lp(on, 25, sr)
        fr = f * (1 + 0.004 * S.smooth_rand(n, sr, 4, rng, False))
        ph = S.phase_from_freq(fr, sr)
        saw = sum(np.sin(k * ph) / k for k in range(1, 20) if k * f < sr * 0.45)
        y += saw * on * a
    y = S.peq(y, 1300, 1.5, 8, sr)
    y = S.peq(y, 2800, 2, 4, sr)
    y = S.softclip(y * 0.6, 1.5)
    return y


def rail_clicks(n, sr, times, rng, amp=1.0, bright=1.0):
    imp = np.zeros(n)
    idx = (np.asarray(times) * sr).astype(int)
    ok = (idx >= 0) & (idx < n)
    np.add.at(imp, idx[ok], amp * rng.uniform(0.7, 1.0, ok.sum()))
    k = int(0.15 * sr)
    kern = S.modal(k, sr, [95, 240, 610, 1400, 2900 * bright], [0.05, 0.03, 0.02, 0.01, 0.005], [0.6, .9, 1.0, .7, .5], rng)
    kern += S.white(k, rng) * S.env_exp(k, sr, 0.006) * 0.8
    return imp, kern


def axle_times(v, coaches, t_start, joint_pos=0.0):
    """Times at which every axle of a train crosses a fixed rail joint."""
    ax = []
    for c in range(coaches):
        base = c * 20.0
        ax += [base + 2.0, base + 4.5, base + 15.5, base + 18.0]
    return t_start + (np.array(ax) + joint_pos) / v


def train_pass(sr, rng):
    dur = 8.0
    n = int(dur * sr)
    t = S.secs(n, sr)
    v = 22.0
    coaches = 9
    t_front = 1.4
    length = coaches * 20.0
    t_end = t_front + length / v
    # loudness envelope: approach, body, recede
    env = np.clip((t - (t_front - 1.4)) / 1.4, 0, 1) ** 2
    env *= np.where(t > t_end, np.exp(-(t - t_end) / 0.8), 1)
    rumble = S.lp(S.brown(n, sr, rng) * 0.5 + S.white(n, rng) * 0.2, 500, sr, 2)
    roar = S.bp(S.white(n, rng), 300, 4000, sr) * 0.35
    whine_f = 620 * np.where(t < t_front + 0.6, 1.05, 0.95)  # small doppler step
    whine = S.harmonic_osc(S.lp(whine_f, 3, sr), sr, [1, .5, .3, .2]) * 0.06
    y = (rumble * 0.6 + roar * 1.3) * env + whine * env
    # joint clatter: two nearby joints
    times = np.concatenate([axle_times(v, coaches, t_front), axle_times(v, coaches, t_front, 13.0)])
    imp, kern = rail_clicks(n, sr, times, rng, 1.0)
    y += S.conv(imp, kern)[:n] * 1.2
    # wind buffet as each coach gap passes
    for c in range(coaches + 1):
        tc = t_front + c * 20.0 / v
        g = np.exp(-((t - tc) / 0.08) ** 2)
        y += S.lp(S.white(n, rng), 1500, sr) * g * 0.15
    return y


def train_clatter_loop(sr, rng):
    v = 15.0
    joint = 13.0
    L = 4 * joint / v  # four rail lengths
    n = int(round(L * sr))
    L = n / sr
    times = []
    for j in range(4):
        tj = j * joint / v
        # our coach's 4 axles plus the neighbour coach's rear bogie (quieter)
        for off, a in [(0.0, 1.0), (2.5, 1.0), (13.0 - 2.5 - 2.5, 0.0), (15.5, 0.7), (18.0, 0.7)]:
            if a:
                times.append(((tj + off / v) % L, a))
    imp = np.zeros(n)
    for tt, a in times:
        imp[int(tt * sr) % n] += a * rng.uniform(0.85, 1.0)
    k = int(0.2 * sr)
    kern = S.modal(k, sr, [80, 190, 470, 1100, 2400], [0.07, 0.04, 0.025, 0.012, 0.006], [0.6, .9, 1.0, .8, .5], rng)
    kern += S.lp(S.white(k, rng), 2500, sr) * S.env_exp(k, sr, 0.01) * 0.7
    y = S.conv_circ(imp, kern) * 1.3
    rum = S.lp(S.brown(n, sr, rng), 250, sr, 2, circular=True) * 0.25
    roar = S.bp(S.white(n, rng), 200, 2500, sr, circular=True) * 0.12
    # body / window rattle triggered by the clicks
    rat = S.conv_circ(imp, S.modal(int(0.1 * sr), sr, [1200, 1900, 3100], [0.02, 0.015, 0.01], [1, .7, .4], rng))
    fan = S.harmonic_osc(np.full(n, 100.0), sr, [0.3, 0.2, .1], loop=True) * 0.05
    sway = 1 + 0.15 * S.smooth_rand(n, sr, 0.8, rng)
    return (y + rum + roar * sway + rat * 0.12 + fan)


def brake_squeal(sr, rng):
    n = int(3.2 * sr)
    t = S.secs(n, sr)
    env = np.minimum(1, t / 0.4) * np.minimum(1, (3.2 - t) / 0.3).clip(0)
    y = np.zeros(n)
    for f0, a in [(2850, 1), (4100, .5), (3420, .35)]:
        f = f0 * (1 + 0.015 * S.smooth_rand(n, sr, 3, rng, False) + 0.03 * t / 3.2)
        am = (0.5 + 0.5 * S.smooth_rand(n, sr, 5, rng, False)).clip(0.05)
        y += np.sin(S.phase_from_freq(f, sr)) * am * a
    y += S.bp(S.white(n, rng), 800, 6000, sr) * 0.25
    y += S.lp(S.white(n, rng), 300, sr) * 0.4 * np.exp(-t / 2)
    return y * env


# ====================================================================== beds
def street_ir():
    return S.make_ir(SRA, 1.4, R, predelay=0.01, damp_hz=3000, stereo=True, early=10, size=3)


def traffic_layer(n, rng, horns=45, passes=22, horn_d=(30, 250), level=1.0):
    ir = street_ir()
    sl = S.smooth_rand(n, SRA, 0.15, rng)
    out = np.zeros((n, 2))
    for c in range(2):
        rum = S.lp(S.brown(n, SRA, rng), 160, SRA, 2, circular=True)
        roar = S.bp(S.pink(n, SRA, rng), 200, 2500, SRA, 2, circular=True)
        out[:, c] = S.hp(rum, 35, SRA, 2, circular=True) * 0.22 + roar * 0.5 * (0.8 + 0.2 * sl)
    # passing vehicles: engine buzz + tyre noise, moving across
    send = np.zeros((n, 2))
    for _ in range(passes):
        dur = rng.uniform(2.5, 5)
        k = N(dur)
        t = S.secs(k, SRA)
        g = np.exp(-((t - dur / 2) / (dur / 5)) ** 2)
        f = rng.uniform(25, 110) * (1 + 0.04 * np.tanh((dur / 2 - t) * 2))
        eng = S.harmonic_osc(f, SRA, [1, .7, .5, .35, .25, .15, .1]) * (0.7 + 0.3 * np.sin(2 * np.pi * f * 0.5 * t))
        tyre = S.bp(S.white(k, rng), 300, 3000, SRA)
        x = (S.lp(eng, 1500, SRA) * rng.uniform(0.2, 0.6) + tyre * 0.3) * g
        d = rng.uniform(10, 60)
        x = distant(x, SRA, d, rng)
        p0 = rng.choice([-1, 1])
        pos = rng.integers(n)
        place_st(out, x, pos, np.clip(np.linspace(p0, -p0, k), -1, 1) * 0.9, 1.0, itd=False)
        S.place(send, S.pan(x, 0) * 0.5, pos, circular=True)
    kinds = ["car", "car", "bike", "scooter", "auto", "auto", "taxi", "bus"]
    for _ in range(horns):
        x = horn_pattern(rng.choice(kinds), SRA, rng)
        d = rng.uniform(*horn_d)
        x = distant(x, SRA, d, rng) * rng.uniform(0.4, 1)
        pos = rng.integers(n)
        p = rng.uniform(-0.9, 0.9)
        place_st(out, x * 0.5, pos, p)
        S.place(send, S.pan(x, p), pos, circular=True)
    out += S.conv_circ(send, ir) * 0.6
    return out * level


def bed_city_traffic():
    n = N(48)
    y = traffic_layer(n, R, horns=60, passes=26)
    # odd bus air-brake hiss far away
    for _ in range(2):
        k = N(1.2)
        h = S.hp(S.white(k, R), 2000, SRA) * S.env_exp(k, SRA, 0.3, 0.01)
        place_st(y, distant(h, SRA, 80, R) * 0.6, R.integers(n), R.uniform(-.8, .8))
    S.save(A, "bed_city_traffic", y, SRA, -19, -4, loop=True)


def bed_market_crowd():
    n = N(46)
    chat = voice_bank(CHATTER, VOICES_M + VOICES_F)
    hawk = voice_bank(HAWKER, VOICES_M, speeds=(0.85, 0.95))
    y = babble_layer(n, chat, 260, R, (6, 45), (0.82, 1.25), 1.0, 5000) * 1.0
    # hawkers: fewer, louder, mid-distance and a bit stretched
    for _ in range(14):
        x = S.resample(hawk[R.integers(len(hawk))], R.uniform(0.9, 1.08))
        x = distant(x, SRA, R.uniform(15, 35), R)
        place_st(y, x * 1.4, R.integers(n), R.uniform(-.9, .9))
    # utensil / scale clinks, coin drops
    for _ in range(40):
        k = N(0.4)
        fr = R.uniform(1800, 5200) * np.array([1, 1.53, 2.31])
        c = S.modal(k, SRA, fr, R.uniform(0.04, 0.2, 3), [1, .6, .3], R)
        place_st(y, distant(c, SRA, R.uniform(5, 30), R) * 0.5, R.integers(n), R.uniform(-1, 1))
    # crowd shuffle and street under it
    for c in range(2):
        y[:, c] += S.bp(S.pink(n, SRA, R), 200, 4000, SRA, circular=True) * 0.05
    y += traffic_layer(n, R, horns=14, passes=6, horn_d=(60, 250), level=0.25)
    y = S.wet_dry(y, street_ir(), 0.25, circular=True)
    S.save(A, "bed_market_crowd", y, SRA, -19, -4, loop=True)


def bed_sea():
    n = N(50)
    y = np.zeros((n, 2))
    # waves on tetrapods: irregular train of crashes, wrapped circularly
    t = 0.0
    while t < 50 - 1:
        sr_ = SRA
        w = wave_crash(sr_, R, 7.0, R.uniform(0.6, 1.2))
        place_st(y, w * R.uniform(0.6, 1.0), int(t * SRA), R.uniform(-.7, .7), itd=False)
        t += R.uniform(6.5, 10.0)
    # constant sea wash
    for c in range(2):
        y[:, c] += S.lp(S.pink(n, SRA, R), 1200, SRA, 2, circular=True) * 0.12
    # wind: slow gusts with a moving band
    gust = 0.5 + 0.5 * S.smooth_rand(n, SRA, 0.12, R)
    for c in range(2):
        wn = S.bp(S.white(n, R), 120, 900, SRA, 2, circular=True)
        y[:, c] += wn * (0.05 + 0.18 * gust)
    y += traffic_layer(n, R, horns=12, passes=10, horn_d=(80, 300), level=0.18)
    S.save(A, "bed_sea", y, SRA, -19, -4, loop=True)


def bed_chawl():
    n = N(48)
    y = np.zeros((n, 2))
    room = S.make_ir(SRA, 0.7, R, stereo=True, damp_hz=3500, size=2)
    # TV murmur through a doorway, mostly left
    tv = voice_bank(TV, VOICES_M + VOICES_F)
    tvb = np.zeros(n)
    t = 0.0
    while t < 48:
        x = tv[R.integers(len(tv))]
        S.place(tvb, x, int(t * SRA), circular=True)
        t += len(x) / SRA + R.uniform(0.2, 1.0)
    tvb = S.bp(tvb, 300, 3200, SRA, 2, circular=True)
    tvb = S.peq(tvb, 1800, 1.5, 4, SRA, circular=True)
    place_st(y, tvb * 0.12, 0, -0.6)
    # utensils: steel clinks, plate set down
    for _ in range(26):
        k = N(0.6)
        base = R.uniform(1500, 3500)
        c = S.modal(k, SRA, base * np.array([1, 1.42, 2.08, 2.75]), R.uniform(0.1, 0.4, 4), [1, .6, .4, .2], R)
        place_st(y, distant(c, SRA, R.uniform(4, 20), R) * 0.35, R.integers(n), R.uniform(-1, 1))
    # kids far off in the compound
    kids = voice_bank(KIDS, VOICES_F, speeds=(1.1, 1.2))
    for _ in range(10):
        x = S.resample(kids[R.integers(len(kids))], R.uniform(1.3, 1.5))
        place_st(y, distant(x, SRA, R.uniform(30, 60), R) * 1.2, R.integers(n), R.uniform(-.8, .8))
    # neighbour's pressure cooker, once
    pc = S.resample(pressure_cooker(SRA, R), 1.0)
    place_st(y, distant(pc, SRA, 15, R) * 0.6, N(20), 0.5)
    # pigeons on the ledge, a crow, a far scooter
    for _ in range(4):
        place_st(y, pigeon_coo(SRA, R) * 0.15, R.integers(n), R.uniform(-1, 1))
    for _ in range(2):
        place_st(y, distant(crow_call(SRA, R, 2), SRA, 40, R) * 0.6, R.integers(n), R.uniform(-1, 1))
    for c in range(2):
        y[:, c] += S.lp(S.pink(n, SRA, R), 900, SRA, 2, circular=True) * 0.01
    y += traffic_layer(n, R, horns=8, passes=4, horn_d=(100, 300), level=0.12)
    y = S.wet_dry(y, room, 0.3, circular=True)
    S.save(A, "bed_chawl", y, SRA, -20, -4, loop=True)


def bed_night():
    n = N(44)
    y = np.zeros((n, 2))
    # crickets: carrier tone, pulsed in chirps; each insect its own rate/pitch
    for i in range(7):
        fc = R.uniform(3800, 5600)
        rate = R.uniform(25, 45)        # pulses per second within a chirp
        chirp_len = R.integers(3, 7)
        period = R.uniform(0.35, 0.9)
        per = max(1, round(44 / period))
        period = n / SRA / per
        t = S.secs(n, SRA)
        ph_c = (t % period) / period
        within = ph_c * period * rate
        pulse = (within < chirp_len) * (np.sin(np.pi * (within % 1)) ** 2)
        tone = np.sin(S.phase_from_freq(np.full(n, fc), SRA, loop=True))
        dist = R.uniform(4, 25)
        g = 0.4 / (1 + dist / 8) * (0.8 + 0.2 * S.smooth_rand(n, SRA, 0.1, R))
        place_st(y, tone * pulse * g, 0, R.uniform(-1, 1), itd=False)
    # dogs far away
    for _ in range(4):
        x = dog_bark(SRA, R, R.integers(2, 5), R.uniform(0.9, 1.3))
        place_st(y, distant(x, SRA, R.uniform(80, 200), R) * 1.5, R.integers(n), R.uniform(-1, 1))
    y += traffic_layer(n, R, horns=6, passes=4, horn_d=(150, 400), level=0.15)
    S.save(A, "bed_night", y, SRA, -22, -6, loop=True)


def rain_layer(n, rng, density=1.0):
    y = np.zeros((n, 2))
    for c in range(2):
        hiss = S.spectral_noise(n, SRA, lambda f: (f / 1000) ** 0.1 * np.exp(-(f / 7500) ** 2) / (1 + (300 / f) ** 2), rng)
        y[:, c] += hiss * 0.5 * (0.9 + 0.1 * S.smooth_rand(n, SRA, 0.3, rng))
        # individual drops: sparse impulses through a drop-'plip' kernel
        imp = (rng.random(n) < 0.004 * density) * rng.uniform(0.2, 1.0, n)
        k = N(0.03)
        tt = S.secs(k, SRA)
        kern = np.sin(S.phase_from_freq(rng.uniform(1800, 3500) * (1 + 4 * tt), SRA)) * np.exp(-tt / 0.004)
        kern += S.white(k, rng) * np.exp(-tt / 0.002) * 0.5
        y[:, c] += S.conv_circ(imp, kern) * 0.35
        y[:, c] += S.lp(S.brown(n, SRA, rng), 200, SRA, 2, circular=True) * 0.15
    return y


def bed_rain():
    n = N(40)
    y = rain_layer(n, R, 1.5)
    # gutter overflow splatter, one side
    sp = S.bp(S.white(n, R), 300, 3000, SRA, 2, circular=True) * (0.6 + 0.4 * S.smooth_rand(n, SRA, 6, R))
    place_st(y, sp * 0.12, 0, 0.7)
    # far thunder roll once
    th = thunder(SRA, R, False)
    place_st(y, th * 0.3, N(12), -0.4)
    S.save(A, "bed_rain", y, SRA, -19, -4, loop=True)


def bed_rain_tin():
    n = N(36)
    y = rain_layer(n, R, 0.6) * 0.5
    for c in range(2):
        # drops hitting corrugated tin: metallic pings
        imp = (R.random(n) < 0.006) * R.uniform(0.1, 1.0, n) ** 2
        kern = S.modal(N(0.12), SRA, R.uniform(1200, 6000, 8), R.uniform(0.008, 0.04, 8), R.uniform(0.3, 1, 8), R)
        y[:, c] += S.conv_circ(imp, kern) * 0.6
        # dense patter as a modulated metallic noise
        pat = S.conv_circ((R.random(n) < 0.05) * R.uniform(0, 0.3, n),
                          S.modal(N(0.05), SRA, [2100, 3300, 4700], [0.006, 0.004, 0.003], [1, .7, .5], R))
        y[:, c] += pat * 0.6
        # the sheet's low drumming resonance
        y[:, c] += S.reson(S.white(n, R), 140, 3, SRA, circular=True) * 0.06
    # heavy drips from the edge
    for _ in range(30):
        k = N(0.2)
        d = S.modal(k, SRA, R.uniform(900, 2500, 3), [0.03, 0.02, 0.01], [1, .5, .3], R)
        place_st(y, d * 0.4, R.integers(n), R.uniform(-1, 1))
    S.save(A, "bed_rain_tin", y, SRA, -19, -4, loop=True)


def bed_station():
    n = N(50)
    hall = S.make_ir(SRA, 2.4, R, predelay=0.02, stereo=True, damp_hz=2800, early=14, size=4)
    chat = voice_bank(CHATTER, VOICES_M + VOICES_F)
    y = babble_layer(n, chat, 300, R, (5, 50), (0.85, 1.2), 1.0, 4500)
    vend = voice_bank(HAWKER[3:5], VOICES_M, speeds=(0.9,))
    for _ in range(6):
        x = S.resample(vend[R.integers(len(vend))], R.uniform(0.95, 1.05))
        place_st(y, distant(x, SRA, R.uniform(12, 30), R) * 1.2, R.integers(n), R.uniform(-.9, .9))
    # PA: chime + announcement, bandpassed horn speakers, slightly overdriven
    pa = voice_bank(PA, VOICES_F, speeds=(1.0,))
    for i, t0 in enumerate([3.0, 28.0]):
        k = N(1.4)
        chime = np.zeros(k)
        S.place(chime, bell(SRA, R, 1320, 1.0, 0.4) * 0.4, 0)
        S.place(chime, bell(SRA, R, 1050, 1.0, 0.4) * 0.4, N(0.45))
        x = np.concatenate([chime, pa[i % len(pa)]])
        x = S.softclip(S.bp(x, 450, 3500, SRA, 2) * 3, 2)
        place_st(y, x * 0.25, N(t0), -0.3, itd=False)
        place_st(y, np.pad(x, (N(0.07), 0)) * 0.18, N(t0), 0.6, itd=False)  # second speaker down the platform
    # EMU waiting: motor-generator whine, compressor chug
    t = S.secs(n, SRA)
    whine = S.harmonic_osc(np.full(n, 400.0), SRA, [1, .4, .3, .1], loop=True)
    whine *= 0.5 + 0.5 * S.smooth_rand(n, SRA, 0.05, R)
    place_st(y, S.lp(whine, 2000, SRA, circular=True) * 0.012, 0, 0.5, itd=False)
    chug_ph = S.phase_from_freq(np.full(n, 6.0), SRA, loop=True)
    chug = S.lp(S.white(n, R), 400, SRA, circular=True) * (0.5 + 0.5 * np.sin(chug_ph)) ** 4
    chug *= np.clip(S.smooth_rand(n, SRA, 0.04, R), 0, 1)
    place_st(y, chug * 0.08, 0, 0.4, itd=False)
    # shuffling feet / bags
    for c in range(2):
        y[:, c] += S.bp(S.pink(n, SRA, R), 300, 5000, SRA, circular=True) * 0.04
    y = S.wet_dry(y, hall, 0.4, circular=True)
    S.save(A, "bed_station", y, SRA, -19, -4, loop=True)


# ====================================================================== one-shots
def outdoor(x, sr, wet=0.15):
    ir = S.make_ir(sr, 0.9, R, predelay=0.01, damp_hz=3500, early=6, size=3)
    return S.wet_dry(x, ir, wet)


def one_shots():
    sr = SRO
    for i in range(4):
        x = crow_call(sr, R, [2, 3, 1, 4][i], R.uniform(0.92, 1.08))
        if want(f"crow_{i+1}"):
            S.save(A, f"crow_{i+1}", outdoor(x, sr), sr, -16, fout=0.1)
    for i in range(2):
        if want(f"koel_{i+1}"):
            S.save(A, f"koel_{i+1}", outdoor(koel_call(sr, R, [4, 6][i]), sr, 0.2), sr, -17, fout=0.2)
    for i in range(2):
        if want(f"pigeon_coo_{i+1}"):
            x = np.concatenate([pigeon_coo(sr, R), np.zeros(int(sr * 0.3)), pigeon_coo(sr, R) * 0.8]) if i else pigeon_coo(sr, R)
            S.save(A, f"pigeon_coo_{i+1}", outdoor(x, sr, 0.08), sr, -18, fout=0.1)
    for i in range(3):
        if want(f"dog_bark_{i+1}"):
            x = dog_bark(sr, R, [2, 3, 1][i], [1.0, 0.8, 1.35][i])
            S.save(A, f"dog_bark_{i+1}", outdoor(x, sr, 0.2), sr, -15, fout=0.1)
    if want("temple_bell_1"):
        S.save(A, "temple_bell_1", outdoor(bell(sr, R, 420, 5.0), sr, 0.15), sr, -15, fout=0.5)
    if want("temple_bell_2"):
        # hand-held puja ghanti rung by its clapper
        n = int(3.2 * sr)
        y = np.zeros(n)
        for j, tt in enumerate(np.arange(0, 2.2, 0.16)):
            S.place(y, bell(sr, R, 1250 * R.uniform(0.997, 1.003), 1.0, 0.35) * R.uniform(0.6, 1.0), (tt + R.normal(0, 0.01)) * sr)
        S.save(A, "temple_bell_2", outdoor(y, sr, 0.12), sr, -16, fout=0.4)
    kinds = ["car", "bike", "bus", "auto"]
    for i in range(4):
        if want(f"horn_distant_{i+1}"):
            x = horn_pattern(kinds[i], sr, R)
            x = distant(x, sr, 60, R)
            S.save(A, f"horn_distant_{i+1}", outdoor(x, sr, 0.35), sr, -18, fout=0.2)
    if want("pressure_cooker_whistle"):
        S.save(A, "pressure_cooker_whistle", outdoor(pressure_cooker(sr, R), sr, 0.12), sr, -16, fout=0.3)
    if want("train_horn"):
        S.save(A, "train_horn", outdoor(train_horn(sr, R), sr, 0.3), sr, -14, fout=0.4)
    if want("train_pass"):
        S.save(A, "train_pass", outdoor(train_pass(sr, R), sr, 0.15), sr, -13, fout=0.5)
    if want("train_clatter_loop"):
        S.save(A, "train_clatter_loop", train_clatter_loop(sr, R), sr, -16, loop=True)
    if want("train_brake_squeal"):
        S.save(A, "train_brake_squeal", outdoor(brake_squeal(sr, R), sr, 0.2), sr, -16, fout=0.3)
    for i in range(2):
        if want(f"thunder_{i+1}"):
            S.save(A, f"thunder_{i+1}", thunder(sr, R, i == 0), sr, -14, fout=0.5)
    for i in range(2):
        if want(f"wave_crash_{i+1}"):
            S.save(A, f"wave_crash_{i+1}", wave_crash(sr, R, 6.0, [1.0, 0.7][i]), sr, -15, fout=0.5)
    if want("kettle_whistle_tapri"):
        S.save(A, "kettle_whistle_tapri", outdoor(kettle_whistle(sr, R), sr, 0.1), sr, -17, fout=0.3)


def main():
    for name, fn in [("bed_city_traffic", bed_city_traffic), ("bed_market_crowd", bed_market_crowd),
                     ("bed_sea", bed_sea), ("bed_chawl", bed_chawl), ("bed_night", bed_night),
                     ("bed_rain", bed_rain), ("bed_rain_tin", bed_rain_tin), ("bed_station", bed_station)]:
        if want(name):
            fn()
    one_shots()


if __name__ == "__main__":
    main()
