"""Voices the game's Hindi lines with VoxCPM2 (Apache-2.0), slower but more
natural than Kokoro in gen_voices.py. Files have the same names, so the game
does not change; lines this script has not reached keep their Kokoro voice.

Every character has one designed voice: DESIGN describes a person who does not
exist, the model speaks a sample as them (tools/audio/voice/refs/), and every
line is then spoken in that voice, in the mood that spoken.json gives it.
Street lines are said by strangers (STRANGERS). No real person's voice is copied.

  python3 tools/audio/voice/gen_vox.py --refs            make missing samples
  python3 tools/audio/voice/gen_vox.py --barks           street lines
  python3 tools/audio/voice/gen_vox.py --story [NAME..]  story lines, all or by speaker

Needs: pip install voxcpm soundfile, the openbmb/VoxCPM2 model folder in
VOX_DIR (default ~/hf/vox), 8 GB of memory, ffmpeg. Stops and resumes: finished
files are listed in refs/done.txt with the text they say.
"""
import hashlib, json, os, subprocess, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen_voices as base  # noqa: E402

REFS = os.path.join(HERE, "refs")
DONE = os.path.join(REFS, "done.txt")
VOX = os.environ.get("VOX_DIR", os.path.expanduser("~/hf/vox"))
STEPS = 7

# name: (who they are, a line for the voice sample)
DESIGN = {
    "Adi": ("A young man of 21 from Mumbai, casual, warm, easy-going, natural conversational tone, slightly tired", "हाँ यार, आ रहा हूँ। ट्रैफिक में फँसा हूँ, दस मिनट दे मेरे को।"),
    "Aai": ("A woman of 48, Marathi mother from Mumbai, firm but loving, natural speech at home", "तू सबको हाँ बोलता है। वही तो प्रॉब्लम है। चल, पहले खाना खा ले।"),
    "Tanvi": ("A teenage girl of 17 from Mumbai, quick, cheeky, lively, natural", "अरे दादा, रुक ना! सूरज डूबने से पहले रील बनानी है, जल्दी चल!"),
    "Juhi": ("A young woman of 20 from Mumbai, witty, energetic, slightly husky natural voice", "सुन ना, इमरजेंसी है। मतलब असली वाली नहीं, फिल्म वाली इमरजेंसी।"),
    "Pandu-kaka": ("An old man of 70, Marathi tea seller, gentle, raspy, slow and kind", "बैठ बेटा, चाय पी ले। चालीस साल से ये टपरी चला रहा हूँ मैं।"),
    "Bhau": ("A big man of 50, Marathi drum leader, deep, gruff, commanding voice", "पहली बार में कोणी नाही बजाया। बाएँ हाथ से धा, दाएँ से तिन।"),
    "Pinto": ("A man of 45, smooth-talking Mumbai fixer, male voice, cheerful, oily, fast", "अरे बॉस, सिंपल सेटिंग है। इतनी सिंपल कि बोर हो जाएगा तू।"),
    "Havaldar Shinde": ("A man of 55, Mumbai police constable, tired, dry, low male voice", "ए, गाड़ी साइड में लगा। लाइसेंस दिखा। ज़्यादा हीरो मत बन।"),
    "Rhea": ("A young woman of 24, rich Bandra influencer, bright, excited, English-accented Hindi", "ओ माय गॉड गाइज़, ही इज़ डूइंग इट! सच में कर रहा है!"),
    "Salim-chacha": ("An old man of 68, Mumbai taxi driver, warm, deep, slow, nostalgic Urdu-flavoured Hindi", "अड़तीस साल से इसी स्टैंड पे हूँ बेटा। पहले चालीस टैक्सी थी इधर।"),
    "Mehta-sir": ("A man of 50, dramatic film director, irritated, theatrical male voice", "कट! किसने छींका? मेरे इमोशनल शॉट पे किसने छींका?"),
    "ZipZap": ("A cheerful young woman, polished app announcement voice", "नया ऑर्डर! दो मसाला चाय, एक बन मस्का। वादा, दस मिनट।"),
    "Raju": ("A man of 35, small-time loan recovery agent from Mumbai, cocky, nasal male voice", "चालीस हज़ार, हीरो! एक दिन भी लेट नहीं। मैं समझदार राक्षस हूँ।"),
    "Radio": ("A man of 30, excited radio cricket commentator, fast energetic male voice", "आखिरी बॉल! जीत के लिए दो रन चाहिए, और पूरा स्टेडियम खड़ा है!"),
    "Lobo": ("A man of 60, rough gravelly male voice, quiet, dangerous", "सिर्फ़ कैश, रसीद नहीं मिलेगी, और तू इधर कभी आया इच नहीं।"),
    "Jeweller": ("A man of 60, polite Gujarati shopkeeper in Mumbai, soft sing-song male voice", "आओ, आओ बेटा। बैठो। पानी? चाय? क्या दिखाऊँ आपको?"),
    "Doorman": ("A man of 55, very formal five-star hotel doorman, refined low male voice", "गुड ईवनिंग, सर। इस तरफ, सर। सीढ़ी संभाल के, सर।"),
    "street_m1": ("A man of 30, Mumbai street worker, loud, annoyed male voice", "अरे, देख के चला ना! आँखें हैं कि बटन?"),
    "street_m2": ("A man of 45, Mumbai local, rough, sarcastic male voice", "क्या रे, चढ़ेगा क्या ऊपर? जगह नहीं दिख रही?"),
    "street_m3": ("A young man of 19, Mumbai tapori, cocky, fast male voice", "बोले तो एकदम झकास है भिडू, टेंशन नहीं लेने का।"),
    "street_f1": ("A woman of 30 from a Mumbai chawl, sharp, loud", "अरे, धक्का मत दे! सॉरी बोल ना कम से कम।"),
    "street_f2": ("A young woman of 22, Mumbai college student, annoyed", "एक्सक्यूज़ मी? इतनी जल्दी है तो उड़ के जा ना।"),
    "driver_m1": ("A man of 40, angry Mumbai auto driver, shouting, hoarse male voice", "अबे, गाड़ी साइड में ले! बाप का रोड है क्या?"),
    "driver_m2": ("A man of 58, grumpy Mumbai taxi driver, deep male voice", "अरे भाई, इंडिकेटर नाम की चीज़ होती है!"),
    "cop_m1": ("A man of 40, Mumbai police constable, stern, shouting male voice", "रुक! रुक जा! गाड़ी रोक, अभी के अभी!"),
    "hawker_m1": ("A man of 40, Mumbai tea hawker calling out loudly, long stretched sing-song male voice", "चाय! गरम चाय! अदरक वाली चाय!"),
    "hawker_m2": ("An older man, Mumbai vegetable hawker calling out loudly, nasal sing-song male voice", "भाजी घ्या भाजी! ताजी ताजी भाजी!"),
    "auntie_f1": ("A woman of 60, Mumbai housewife, chatty, scolding, warm", "हेल्मेट पहन, बेटा! घर पे माँ है ना?"),
    "elder_m": ("An old man of 72 from a Mumbai chawl, thin, friendly male voice", "उस रात पानी घुटने तक आ गया था। बायको को मत बताना।"),
    # the visitors speak English
    "Captain": ("A British man of 30, cricket captain, calm, friendly, natural conversational English", "Right, lads, shoes off the seats, and somebody tell me where we actually are."),
    "Team Manager": ("A British man of 52, flustered team manager, natural conversational English", "I have rung them four times, and four times they have told me it is on its way."),
    "Kit Man": ("A British man of 63, fussy old kit man, gravelly, natural conversational English", "I fold them, I count them, I put them in the bag, and then I count them again."),
    "Foreigner Aunty": ("An American woman of 64, cheerful chatty tourist, natural conversational English", "Well, we have been on our feet since breakfast, and I would not change a thing!"),
}
# speakers who share a designed voice
SHARE = {"Uncle": "elder_m", "Watchman": "elder_m", "Uncle at the door": "driver_m1", "Red File Man": "street_m2",
         "Dhobi-mama": "Bhau", "Builder's son": "street_m3", "Builder's boy": "street_m3", "Runaway Bride": "street_f2",
         "Tourist girl": "street_f2", "Scooterwali": "street_f2", "Banker": "street_f1", "Fruitwala": "street_f1",
         "Auntie": "auntie_f1", "Old Lady": "auntie_f1", "Rikshawala": "driver_m1", "Truckwala": "driver_m1",
         "Taxiwala": "driver_m2", "Chauffeur": "driver_m2", "Tempowala": "driver_m2", "Driver": "driver_m1",
         "Inspector": "cop_m1", "Constable": "cop_m1", "Havaldar": "cop_m1", "Casting guy": "street_m2",
         "Official": "Doorman", "Rider": "street_m1", "Biker": "street_m3", "Spot boy": "street_m3", "Peon": "elder_m",
         "Ramesh": "street_m1", "Shetty's man": "street_m2", "Builder's man": "street_m1", "Dabbawala": "elder_m",
         "Cab driver": "driver_m2", "Crowd": "street_m1", "Green Rider": "street_m1"}
VOICES_PER_BARK = 2
# how a line is said (4th column of spoken.json): (directions for the model, how hard
# it follows them, pace against the voice's own, loudness in LUFS)
CLEAR = "every word clearly enunciated"
MOODS = {
    "neutral": ("relaxed and conversational", 2.0, 1.0, -16),
    "warm": ("warm, affectionate, smiling", 2.3, 0.97, -16),
    "teasing": ("teasing, playful, amused", 2.5, 1.0, -16),
    "joyful": ("overjoyed, excited, almost laughing", 3.0, 1.08, -15),
    "urgent": ("urgent, hurried, insistent, raised voice", 2.8, 1.12, -15),
    "afraid": ("nervous, scared, breathless", 2.8, 1.08, -16),
    "sad": ("sad, quiet, close to tears, slow", 2.5, 0.9, -18),
    "hushed": ("hushed, secretive, almost whispering", 2.5, 0.95, -19),
    "deadpan": ("dry, deadpan, sarcastic", 2.3, 0.97, -16),
    "annoyed": ("annoyed, irritated, sarcastic, not shouting", 2.5, 1.0, -17),
    "angry": ("angry, shouting, hitting each word hard", 3.0, 1.05, -15),
    "furious": ("in a rage, screaming at the top of the voice, voice cracking", 3.5, 1.1, -13),
    "thoughtful": ("thoughtful, quiet, slow, with small pauses", 2.3, 0.92, -17),
    "weary": ("tired, sighing, worn out", 2.5, 0.92, -17),
    "firm": ("firm, serious, commanding", 2.5, 0.97, -15),
    "surprised": ("surprised, disbelieving, voice rising", 2.8, 1.03, -15),
    "menacing": ("cold, quiet threat, slow and deliberate", 2.8, 0.92, -16),
    "pleading": ("pleading, apologetic, earnest", 2.5, 1.0, -16),
    "proud": ("loud, proud, showing off, theatrical", 2.8, 1.0, -15),
    "sly": ("sly, smooth, persuasive, smiling", 2.5, 0.97, -16),
    "announcer": ("bright, polished announcement", 2.5, 1.0, -16),
    "formal": ("very formal, polite, restrained, slow", 2.5, 0.92, -16),
    "calling": ("calling out loudly across the street, stretching the words", 2.8, 0.95, -15),
}
# strangers on the street are a new person each time, made from words alone: anger comes
# out far stronger that way than when a finished voice is asked to be angry
STRANGERS = {
    "street_m1": "A 30 year old Mumbai man, rough male voice", "street_m2": "A 45 year old Mumbai man, deep male voice",
    "street_m3": "A 19 year old Mumbai boy, street-smart male voice", "street_f1": "A 30 year old Mumbai woman",
    "street_f2": "A 22 year old Mumbai woman, college student", "driver_m1": "A 40 year old Mumbai auto driver, hoarse male voice",
    "driver_m2": "A 58 year old Mumbai taxi driver, deep male voice", "cop_m1": "A 40 year old Mumbai policeman, stern male voice",
    "hawker_m1": "A 40 year old Mumbai tea hawker, sing-song male voice",
    "hawker_m2": "An old Mumbai vegetable hawker, nasal sing-song male voice",
    "auntie_f1": "A 60 year old Mumbai housewife, chatty female voice",
}
STRANGER_MOODS = {
    "annoyed": "irritated, muttering under the breath, low voice",
    "angry": "angry, shouting loudly",
    "furious": "extremely furious, screaming, roaring with rage",
}
TONES = ["annoyed", "angry", "furious"]     # the three tones of a street quarrel
QUARRELS = {"near_miss", "bump", "road_rage", "honked_at"}
BARK_MOODS = {"hit": "angry", "carjacked": "furious", "cop_warn": "firm", "cop_chase": "angry", "cop_bribe": "sly",
              "cop_radio_spot": "angry", "cop_radio_cut": "angry", "cop_radio_block": "angry", "cop_radio_lost": "firm",
              "hawker": "calling", "auntie": "annoyed", "greet": "warm", "panic": "afraid", "cheer": "joyful",
              "passenger": "neutral"}
PACE = 0.9               # playtest note: about 10% slower than the samples in refs/
SLOWEST = 0.8            # the most a take is stretched


def voice_of(who):
    name = SHARE.get(who, who)
    return name if name in DESIGN else ["street_m1", "street_m2"][int(hashlib.md5(who.encode()).hexdigest(), 16) % 2]


def model():
    import torch
    from voxcpm import VoxCPM
    m = VoxCPM.from_pretrained(VOX, load_denoiser=False, optimize=False)
    t = m.tts_model
    if t.device == "cpu":     # the default 8192-token cache is read in full at every step; a line needs far less
        for lm in (t.base_lm, t.residual_lm):
            lm.setup_cache(1, 640, "cpu", next(lm.parameters()).dtype)
        t.config.max_length = 640
    return m


def letters(text):
    return sum(c.isalnum() or "\u0900" <= c <= "\u097F" for c in text)


def rate(text, w, sr):
    """Letters a second, not counting silence at the ends."""
    loud = np.where(np.abs(w) > 0.02 * np.abs(w).max())[0]
    return letters(text) / max(0.1, (loud[-1] - loud[0]) / sr)


def speak(m, text, how="", ref=None, steps=STEPS, follow=2.0):
    """About 14 letters are spoken a second; a take far off that is a bad one, so try again."""
    import torch
    want = max(4, letters(text)) / 14.0
    best, off = None, 1e9
    for seed in (3, 17, 29):
        torch.manual_seed(seed)
        w = m.generate(text="(%s)%s" % (how, text) if how else text, reference_wav_path=ref, cfg_value=follow,
                       inference_timesteps=steps, max_len=int(want * 6.25 * 2.4) + 12, retry_badcase=False)
        r = len(w) / m.tts_model.sample_rate / (want * 1.1 + 0.4)
        miss = max(r, 1 / max(r, 0.01))
        if miss < off:
            best, off = w, miss
        if miss < 1.8:
            break
    return best, m.tts_model.sample_rate


def refs(m):
    import soundfile as sf
    for name, (who, line) in DESIGN.items():
        path = os.path.join(REFS, name + ".flac")
        if not os.path.exists(path):
            w, sr = speak(m, line, who, steps=10)
            sf.write(path + ".wav", w, sr)
            # a quiet sample gives a mumbling voice
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path + ".wav", "-af", "silenceremove=start_periods=1:"
                            "start_threshold=-45dB,loudnorm=I=-18:TP=-2:LRA=11,aresample=48000", path], check=True)
            os.unlink(path + ".wav")
            print("ref", name, flush=True)


def jobs(args):
    """(file, voice, line, thought, effect, mood) still to do."""
    done = set()
    if os.path.exists(DONE):
        with open(DONE, encoding="utf-8") as f:
            done = {line.rstrip("\n") for line in f}
    out = []
    if "--barks" in args:
        index = {}
        for cat, (group, items) in base.BARKS.items():
            index[cat] = []
            pool = base.GROUPS[group]
            for i, (text, level) in enumerate(items):
                e = {"text": text, "level": level, "files": []}
                if cat in QUARRELS:
                    # one file for each tone, by different people
                    for t, mood in enumerate(TONES):
                        v = pool[(i + t * 2) % len(pool)]
                        f = "%s_%02d_%s_%s.ogg" % (cat, i, mood, v)
                        e["files"].append(f)
                        out.append((os.path.join(base.BARK_DIR, f), v, text, False, "", mood))
                    e["tones"] = True
                else:
                    for v in dict.fromkeys(pool[(i + j * 2) % len(pool)] for j in range(VOICES_PER_BARK)):
                        f = "%s_%02d_%s.ogg" % (cat, i, v)
                        e["files"].append(f)
                        out.append((os.path.join(base.BARK_DIR, f), v, text, False, "wireless" if cat.startswith("cop_radio") else "", BARK_MOODS[cat]))
                index[cat].append(e)
        keep = {f for items in index.values() for e in items for f in e["files"]}
        for f in os.listdir(base.BARK_DIR):
            if f.endswith(".ogg") and f not in keep:
                os.unlink(os.path.join(base.BARK_DIR, f))
        with open(os.path.join(base.ROOT, "data", "audio", "barks.json"), "w", encoding="utf-8") as f:
            json.dump(index, f, ensure_ascii=False, indent=1)
    if "--story" in args:
        only = {a for a in args if not a.startswith("--")}
        with open(base.SPOKEN, encoding="utf-8") as f:
            spoken = json.load(f)
        for k, (who, text) in base.scan_story().items():
            say, mood = spoken[k][2:4] if k in spoken and len(spoken[k]) > 3 else (text, "neutral")
            if (only and who not in only) or not (k in spoken or base.DEVA.search(say)):
                continue
            thought = text.startswith("(") and text.endswith(")")
            out.append((os.path.join(base.VOICE_DIR, k + ".ogg"), voice_of(who), say, thought, base.cast_for(who)[3], mood))
    return [j for j in out if stamp(j) not in done or not os.path.exists(j[0])]


def stamp(job):
    return "%s|%s|%s|%s" % (os.path.basename(job[0]), job[1], job[5], job[2])


def main():
    import soundfile as sf
    os.makedirs(REFS, exist_ok=True)
    todo = jobs(sys.argv[1:])
    print(len(todo), "lines to voice", flush=True)
    m = model()
    refs(m)
    own = {}                      # voice -> its pace in the sample
    for name, (_, line) in DESIGN.items():
        own[name] = min(14.5, max(9.5, rate(line, *sf.read(os.path.join(REFS, name + ".flac")))))
    t0 = time.time()
    for n, job in enumerate(todo):
        path, voice, text, thought, fx, mood = job
        how, follow, pace, loud = MOODS[mood]
        say = base.clean(text, True)
        if os.path.dirname(path) == base.BARK_DIR:
            how, ref, usual = "%s. %s" % (STRANGERS[voice], STRANGER_MOODS.get(mood, how)), None, 13.0
            follow = 2.5
        else:
            ref, usual = os.path.join(REFS, voice + ".flac"), own[voice]
            how += "" if mood in ("angry", "furious") else ", " + CLEAR
        if mood == "furious":
            say = say.replace("!", "!!") if "!" in say else say + "!!"
        w, sr = speak(m, say, how, ref, follow=follow)
        tempo = min(1.0, max(SLOWEST, usual * PACE * pace / rate(say, w, sr)))
        base.finish(w, sr, (None, 0.0, 1.0, fx), path, thought, tempo, loud)
        with open(DONE, "a", encoding="utf-8") as f:
            f.write(stamp(job) + "\n")
        if n % 10 == 9:
            print(n + 1, "of", len(todo), "%.0f s each" % ((time.time() - t0) / (n + 1)), flush=True)


if __name__ == "__main__":
    main()
