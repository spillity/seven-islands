"""Puts a bta-voices.zip from the recording booth into the game.

Each take is trimmed, levelled and saved in art/audio/human/. The game plays a
human take instead of the generated voice whenever one exists. The speaker is
added to art/audio/human/CREDITS.md. Several people can record the same street
line; a story line keeps the newest take.
python3 tools/audio/booth/import_takes.py bta-voices.zip
"""
import json, os, re, subprocess, sys, tempfile, zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "art", "audio", "human")
TRIM = "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.05"
CHAIN = "highpass=f=70,%s,areverse,%s,areverse,loudnorm=I=-16:TP=-2:LRA=9,aresample=32000" % (TRIM, TRIM)
STORY = re.compile(r"^[0-9a-f]{12}$")
BARK = re.compile(r"^bark_[a-z_]+_\d\d$")


def main():
    os.makedirs(OUT, exist_ok=True)
    with zipfile.ZipFile(sys.argv[1]) as z:
        who = json.loads(z.read("who.json"))
        if not who.get("agreed"):
            sys.exit("The speaker has not agreed to the licence")
        slug = re.sub(r"[^a-z0-9]+", "", who["name"].lower()) or "voice"
        done = 0
        for info in z.infolist():
            stem, ext = os.path.splitext(info.filename)
            if ext not in (".webm", ".m4a", ".wav") or not (STORY.match(stem) or BARK.match(stem)):
                continue
            name = stem if STORY.match(stem) else "%s_%s" % (stem, slug)
            with tempfile.NamedTemporaryFile(suffix=ext) as t:
                t.write(z.read(info))
                t.flush()
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", t.name, "-af", CHAIN, "-ac", "1",
                                "-c:a", "libvorbis", "-q:a", "3", os.path.join(OUT, name + ".ogg")], check=True)
            done += 1
    with open(os.path.join(OUT, "CREDITS.md"), "a", encoding="utf-8") as f:
        f.write("- %s, %d lines, %s, CC BY-SA 4.0\n" % (who["name"].replace("\n", " "), done, who.get("date", "")))
    print(done, "takes from", who["name"])


if __name__ == "__main__":
    main()
