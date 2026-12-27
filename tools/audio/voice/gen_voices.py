"""Voices every story line and NPC bark with Kokoro-82M TTS (Apache-2.0).

Story lines: scans src/ for ["Speaker", "text"] pairs (talk and cutscene
steps) and quoted choice texts ("text": "\"...\""), which Adi says. Each
line becomes art/audio/voice/<key>.ogg, key = md5("Speaker|text")[:12], the
same key VoiceBank computes in game. The words
spoken come from data/audio/spoken.json when it has the line (Bombay Hindi);
the English text stays as the subtitle. Lines with format codes (%d) are
skipped: VoiceBank plays a short bark for those instead.
Barks: tools/audio/voice/barks.py -> art/audio/barks/<cat>_<i>_<voice>.ogg
plus data/audio/barks.json (text, level, file list) for the game.

Needs: pip install kokoro-onnx soundfile; model files from
https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0
(set KOKORO_DIR, default ~/tts). ffmpeg with rubberband and libvorbis.
Cached: only lines without an .ogg are rendered.  python3 tools/audio/voice/gen_voices.py [--force]
"""
import hashlib, json, os, re, subprocess, sys, tempfile
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
sys.path.insert(0, os.path.dirname(__file__))
from barks import BARKS, GROUPS  # noqa: E402

VOICE_DIR = os.path.join(ROOT, "art", "audio", "voice")
BARK_DIR = os.path.join(ROOT, "art", "audio", "barks")
KOKORO = os.environ.get("KOKORO_DIR", "/home/user/tts" if os.path.isdir("/home/user/tts") else os.path.expanduser("~/tts"))
SR_OUT = 22050

# voice: (kokoro voice or [(voice, weight)...], pitch semitones, speed, fx)
CAST = {
    "Adi": ("hm_psi", 0.0, 1.08, ""),
    "Aai": ("hf_beta", -1.5, 1.0, ""),
    "Tanvi": ("hf_alpha", 1.5, 1.1, ""),
    "Juhi": ([("hf_alpha", 0.8), ("bf_emma", 0.2)], 0.0, 1.08, ""),
    "Pandu-kaka": ("hm_omega", -2.0, 0.92, ""),
    "Bhau": ([("hm_omega", 0.75), ("am_fenrir", 0.25)], -3.0, 1.0, ""),
    "Pinto": ([("hm_psi", 0.7), ("am_puck", 0.3)], 0.5, 1.15, ""),
    "Havaldar Shinde": ("hm_omega", -1.0, 0.95, ""),
    "Rhea": ([("hf_beta", 0.65), ("af_bella", 0.35)], 1.0, 1.12, ""),
    "Salim-chacha": ("hm_omega", -3.5, 0.88, ""),
    "Mehta-sir": ([("hm_psi", 0.8), ("am_eric", 0.2)], -1.0, 1.2, ""),
    "ZipZap": ("hf_alpha", 0.5, 1.05, "phone"),
    "Raju": ([("hm_psi", 0.8), ("am_onyx", 0.2)], -2.5, 1.0, ""),
    "Builder's son": ([("hm_psi", 0.6), ("am_puck", 0.4)], 1.0, 1.15, ""),
    "Radio": ("hm_psi", 1.0, 1.15, "radio"),
    "Runaway Bride": ([("hf_alpha", 0.6), ("hf_beta", 0.4)], 0.5, 1.2, ""),
    "Doorman": ([("hm_omega", 0.6), ("bm_george", 0.4)], -2.0, 0.9, ""),
    "Red File Man": ([("hm_omega", 0.8), ("am_onyx", 0.2)], -1.5, 1.0, ""),
    "Dhobi-mama": ([("hm_omega", 0.85), ("am_fenrir", 0.15)], -2.0, 1.05, ""),
    "Kit Man": ([("hm_psi", 0.55), ("bm_george", 0.45)], 1.5, 1.05, ""),
    "Captain": ([("bm_george", 0.6), ("hm_omega", 0.4)], -1.0, 0.98, ""),
    "Team Manager": ([("bm_george", 0.5), ("hm_psi", 0.5)], 1.0, 1.12, ""),
    "Crowd": ("hm_omega", -1.0, 1.0, "crowd"),
    # one-offs and crowd voices
    "street_m1": ("hm_omega", 0.5, 1.05, ""),
    "street_m2": ("hm_psi", -1.5, 1.0, ""),
    "street_m3": ([("hm_omega", 0.7), ("am_michael", 0.3)], 1.5, 1.1, ""),
    "street_f1": ("hf_alpha", -0.5, 1.05, ""),
    "street_f2": ("hf_beta", 1.0, 1.1, ""),
    "driver_m1": ([("hm_omega", 0.8), ("am_fenrir", 0.2)], -1.0, 1.05, ""),
    "driver_m2": ("hm_psi", -3.0, 1.0, ""),
    "cop_m1": ("hm_omega", -1.0, 0.95, ""),
    "hawker_m1": ("hm_psi", 1.0, 1.0, ""),
    "hawker_m2": ("hm_omega", 2.0, 1.0, ""),
    "auntie_f1": ("hf_beta", -2.0, 0.98, ""),
    "elder_m": ("hm_omega", -3.0, 0.9, ""),
    "foreign_f": ([("af_heart", 0.7), ("hf_beta", 0.3)], 0.5, 1.0, ""),
}
FEMALE = {"Auntie", "Old Lady", "Banker", "Fruitwala"}
ALIAS = {"Havaldar": "cop_m1", "Constable": "cop_m1", "Rikshawala": "driver_m1",
         "Taxiwala": "driver_m2", "Driver": "driver_m1", "Biker": "street_m3",
         "Rider": "street_m1", "Green Rider": "street_m1", "Uncle": "elder_m", "Old Lady": "auntie_f1",
         "Auntie": "auntie_f1", "Foreigner Aunty": "foreign_f", "Watchman": "elder_m",
         "Fruitwala": "street_f2", "Banker": "street_f1"}
SKIP_SPEAKERS = {"Hips", "June", "DHA", "DHA!"}


SPOKEN = os.path.join(ROOT, "data", "audio", "spoken.json")


def spoken_lines():
    """key -> what the actor says. The subtitle stays as written in src/;
    this is the same line in spoken Bombay Hindi, all in Devanagari so that
    English words come out in an Indian accent too."""
    if not os.path.exists(SPOKEN):
        return {}
    with open(SPOKEN, encoding="utf-8") as f:
        return {k: v[2] for k, v in json.load(f).items()}


def cast_for(speaker):
    if speaker in CAST:
        return CAST[speaker]
    if speaker in ALIAS:
        return CAST[ALIAS[speaker]]
    pool = ["street_f1", "street_f2"] if speaker in FEMALE else ["street_m1", "street_m2", "street_m3"]
    return CAST[pool[int(hashlib.md5(speaker.encode()).hexdigest(), 16) % len(pool)]]


def key(speaker, text):
    return hashlib.md5(("%s|%s" % (speaker, text)).encode("utf-8")).hexdigest()[:12]


STR = r'"((?:[^"\\]|\\.)*)"'
PAIR = re.compile(r'\[\s*' + STR + r'\s*,\s*' + STR + r'\s*\]')
CHOICE = re.compile(r'"text"\s*:\s*"\\"((?:[^"\\]|\\.)*?)\\""')


def unescape(s):
    return s.replace('\\"', '"').replace("\\n", " ").replace("\\\\", "\\")


def scan_story():
    lines = {}
    for dp, _, files in os.walk(os.path.join(ROOT, "src")):
        for f in files:
            if not f.endswith(".gd") or f == "pause_menu.gd":
                continue
            src = open(os.path.join(dp, f), encoding="utf-8").read()
            for m in PAIR.finditer(src):
                who, text = unescape(m.group(1)), unescape(m.group(2))
                if not who[:1].isupper() or who in SKIP_SPEAKERS or "%" in text:
                    continue
                if len(text) < 2 or not re.search(r"[A-Za-z\u0900-\u097F]", text):
                    continue
                if " " not in text and not re.search(r"[\u0900-\u097F!?.]", text):
                    continue  # bone names, single identifiers
                lines[key(who, text)] = (who, text)
            for m in CHOICE.finditer(src):
                text = unescape(m.group(1)).strip('"')
                if "%" not in text:
                    lines[key("Adi", text)] = ("Adi", text)
    return lines


MARATHI = re.compile(r"ळ|आहे|काय|नाही|झालं|आयला|तुला|मला|बघ|हळू|डोकं|कसा|आहेस|जोरात|बाजूला|व्हा|एकशे")
DEVA = re.compile(r"[\u0900-\u097F]")


def clean(text, deva):
    t = text.replace("…", ", ").replace("...", ", ").replace("*", "").replace("—", ", ")
    t = re.sub(r"[\U0001F000-\U0001FFFF\u2600-\u27BF]", "", t)
    if deva:
        t = re.sub(r"₹\s*([\d,]+)", r"\1 रुपये", t)
    else:
        t = re.sub(r"₹\s*([\d,]+)", r"\1 rupees", t)
    t = t.replace("₹", "").replace("(", "").replace(")", "")
    return re.sub(r"^[\s,.]+", "", t).strip()


def segments(text):
    """Split into runs of Devanagari and Latin script, each with its lang."""
    parts = re.split(r"(\s+)", text)
    out, cur, cur_d = [], "", None
    for p in parts:
        if not p.strip():
            cur += p
            continue
        d = bool(DEVA.search(p)) if re.search(r"[A-Za-z\u0900-\u097F]", p) else cur_d
        if cur_d is None or d == cur_d:
            cur += p
            cur_d = d if d is not None else cur_d
        else:
            out.append((cur.strip(), cur_d))
            cur, cur_d = p, d
    if cur.strip():
        out.append((cur.strip(), bool(cur_d)))
    res = []
    for seg, d in out:
        lang = ("mr" if MARATHI.search(text) else "hi") if d else "en-us"
        res.append((clean(seg, d), lang))
    return [r for r in res if re.search(r"[A-Za-z\u0900-\u097F0-9]", r[0])]


_k = None
_styles = {}


def kokoro():
    global _k
    if _k is None:
        from kokoro_onnx import Kokoro
        _k = Kokoro(os.path.join(KOKORO, "kokoro-v1.0.onnx"), os.path.join(KOKORO, "voices-v1.0.bin"))
    return _k


def style(v):
    if isinstance(v, str):
        return v
    name = "+".join("%s%.2f" % p for p in v)
    if name not in _styles:
        _styles[name] = sum(kokoro().get_voice_style(n) * w for n, w in v)
    return _styles[name]


def synth(text, voice):
    v, semis, speed, fx = voice
    if text.startswith("(") and text.endswith(")"):
        text = text[1:-1]  # inner thought: finish() adds a soft echo
    text = re.sub(r"\([^)]*\)", " ", text)  # stage directions are not spoken
    audio = []
    for seg, lang in segments(text):
        try:
            s, sr = kokoro().create(seg, voice=style(v), speed=speed, lang=lang)
        except Exception as e:  # odd punctuation can trip the phonemiser
            print("  skip segment", repr(seg), e)
            continue
        audio.append(np.asarray(s, dtype=np.float32))
        audio.append(np.zeros(int(0.06 * sr), np.float32))
    if not audio:
        return None
    return np.concatenate(audio), 24000


def many(samples, sr):
    """One voice made into a street full of them: copies at other pitches, a little late."""
    rng = np.random.default_rng(len(samples))
    out = np.zeros(int(len(samples) * 1.25) + sr // 3, np.float32)
    for i in range(14):
        rate = rng.uniform(0.86, 1.32)
        n = int(len(samples) / rate)
        c = np.interp(np.arange(n) * rate, np.arange(len(samples)), samples).astype(np.float32)
        at = int(rng.uniform(0.0, 0.16) * sr)
        out[at:at + n] += c[: len(out) - at] * rng.uniform(0.5, 1.0)
    return out / max(1e-6, float(np.abs(out).max())) * 0.8


def finish(samples, sr, voice, out_path, thought=False, tempo=1.0, loud=-16):
    _, semis, _, fx = voice
    # trim leading/trailing silence
    a = np.abs(samples)
    idx = np.where(a > 0.01)[0]
    if len(idx):
        samples = samples[max(0, idx[0] - 240): idx[-1] + 2400]
    if fx == "crowd":
        samples = many(samples, sr)
    import soundfile as sf
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        sf.write(tf.name, samples, sr)
    filt = []
    if tempo < 0.99:
        filt.append("rubberband=tempo=%.3f" % tempo)
    if abs(semis) > 0.01:
        filt.append("rubberband=pitch=%.4f:formant=preserved" % (2 ** (semis / 12.0)))
    if fx == "phone":
        filt += ["highpass=f=320", "lowpass=f=3400", "acompressor=threshold=0.1:ratio=4"]
    elif fx == "radio":
        filt += ["highpass=f=200", "lowpass=f=5000", "acompressor=threshold=0.1:ratio=3"]
    elif fx == "wireless":      # a police set: thin, crushed, a click at both ends
        filt += ["highpass=f=480", "lowpass=f=2700", "acompressor=threshold=0.05:ratio=8:makeup=4", "acrusher=bits=7:mix=0.35",
                 "aeval=val(0)+0.012*(random(0)-0.5)+0.25*(random(1)-0.5)*(lt(t\\,0.05)):c=same", "adelay=60"]
    if thought:
        filt += ["lowpass=f=6000", "aecho=0.8:0.6:45|90:0.25|0.15"]
    filt += ["loudnorm=I=%d:TP=-2:LRA=7" % loud, "aresample=%d" % SR_OUT]
    # ffmpeg 6.1 hangs for good on a few takes when loudnorm feeds the resampler
    # directly; a stop at 48 kHz in between gets those through
    for chain in (filt, filt[:-1] + ["aresample=48000", filt[-1]]):
        try:
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", tf.name, "-af", ",".join(chain),
                            "-ac", "1", "-c:a", "libvorbis", "-q:a", "1", out_path], check=True, timeout=60)
            break
        except subprocess.TimeoutExpired:
            if chain != filt:
                raise
    os.unlink(tf.name)


def main():
    force = "--force" in sys.argv
    os.makedirs(VOICE_DIR, exist_ok=True)
    os.makedirs(BARK_DIR, exist_ok=True)
    story = scan_story()
    spoken = spoken_lines()
    # --shard=0/4 renders every fourth line, to run several at once
    shard, shards = [int(x) for x in next((a[8:] for a in sys.argv if a.startswith("--shard=")), "0/1").split("/")]
    print("story lines:", len(story), "spoken in Hindi:", len(spoken))
    index = {}
    for i, (k, (who, text)) in enumerate(sorted(story.items())):
        out = os.path.join(VOICE_DIR, k + ".ogg")
        index[k] = [who, text]
        if (os.path.exists(out) and not force) or i % shards != shard:
            continue
        voice = cast_for(who)
        r = synth(spoken.get(k, text), voice)
        if r is None:
            continue
        finish(r[0], r[1], voice, out, text.startswith("(") and text.endswith(")"))
        if i % 25 == 0:
            print(" ", i, who, text[:50])
    if shards > 1:
        return
    # drop voice files whose line no longer exists in the story
    for f in os.listdir(VOICE_DIR):
        if f.endswith(".ogg") and f[:-4] not in story:
            os.unlink(os.path.join(VOICE_DIR, f))
    os.makedirs(os.path.join(ROOT, "data", "audio"), exist_ok=True)
    with open(os.path.join(ROOT, "data", "audio", "voice_lines.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=1, sort_keys=True)
    # the street lines come from gen_vox.py now; --barks makes Kokoro ones instead
    if "--barks" not in sys.argv:
        return
    barks = {}
    for cat, (group, items) in BARKS.items():
        entries = []
        for i, (text, level) in enumerate(items):
            files = []
            for vname in GROUPS[group]:
                fn = "%s_%02d_%s.ogg" % (cat, i, vname)
                out = os.path.join(BARK_DIR, fn)
                files.append(fn)
                if os.path.exists(out) and not force:
                    continue
                r = synth(text, CAST[vname])
                if r:
                    finish(r[0], r[1], CAST[vname], out)
            entries.append({"text": text, "level": level, "files": files})
        barks[cat] = entries
        print("barks", cat, len(entries))
    with open(os.path.join(ROOT, "data", "audio", "barks.json"), "w", encoding="utf-8") as f:
        json.dump(barks, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
