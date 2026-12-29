#!/usr/bin/env python3
"""Cuts the filmed shots into vertical reels: tools/promo/cut.py RAW_DIR OUT_DIR [REEL...]

RAW_DIR holds NAME.avi and NAME.log from tools/promo/director.gd. Each reel is
a list of (shot, seconds after PROMO START, length, caption) in reels.json."""
import json, os, re, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

raw, out = sys.argv[1], sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
fonts = os.path.join(here, "..", "art", "fonts")
reels = json.load(open(os.path.join(here, "reels.json")))
W, H, FPS = 1080, 1920, 30
YELLOW, WHITE, INK = (255, 208, 40), (255, 255, 255), (20, 12, 10)
tmp = tempfile.mkdtemp(prefix="reels_")
os.makedirs(out, exist_ok=True)


def font(size):
    return ImageFont.truetype(os.path.join(fonts, "Anton.ttf"), size)


def text(d, y, s, size, fill):
    """One centred line, shrunk to fit, with a dark edge. Returns the next y."""
    while font(size).getlength(s) > W - 120:
        size -= 2
    d.text((W / 2, y), s, font=font(size), fill=fill, anchor="ma", stroke_width=max(4, size // 11), stroke_fill=INK)
    return y + int(size * 1.3)


def caption(lines, path):
    im = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(im)
    y = 260                       # below Instagram's own top bar
    for i, s in enumerate(lines):
        y = text(d, y, s, 84, YELLOW if i == len(lines) - 1 and len(lines) > 1 else WHITE)
    im.save(path)


def end_card(lines, path):
    im = Image.new("RGBA", (W, H), (20, 12, 10, 150))
    d = ImageDraw.Draw(im)
    y = 560
    y = text(d, y, "BOMBAY", 210, YELLOW)
    y = text(d, y - 20, "TERA ADDA", 180, WHITE)
    y += 90
    for s in lines:
        y = text(d, y, s, 76, WHITE)
    text(d, y + 60, "LINK IN BIO", 104, YELLOW)
    im.save(path)


def shout(lines, path):
    """A big word over a held frame, with smaller lines under it."""
    im = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(im)
    y = text(d, 270, lines[0], 230, YELLOW)
    for s in lines[1:]:
        y = text(d, y, s, 84, WHITE)
    im.save(path)


def start_of(shot):
    log = open(os.path.join(raw, shot + ".log"), errors="replace").read()
    return int(re.search(r"PROMO START (\d+)", log).group(1)) / FPS


def ff(*args):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


only = sys.argv[3:]                # names of the reels to cut, or all of them
for name, reel in reels.items():
    if only and name not in only:
        continue
    parts = []
    for i, seg in enumerate(reel):
        shot, at, secs = seg["shot"], seg["at"], seg["secs"]
        png = os.path.join(tmp, "%s_%d.png" % (name, i))
        (end_card if seg.get("end") else shout if seg.get("shout") else caption)(seg["text"], png)
        part = os.path.join(tmp, "%s_%d.mkv" % (name, i))
        ss = str(start_of(shot) + at)
        # a shot with next to no sound of its own (the camera high over the city) borrows a street's
        sound = seg.get("sound", shot)
        sss = str(start_of(sound) + seg.get("sat", at if sound == shot else 0))
        video = ["-ss", ss, "-t", str(secs), "-i", os.path.join(raw, shot + ".avi")]
        base = "[0:v]"
        chain = ""
        if seg.get("freeze"):            # one held frame, pushing in a little
            still = os.path.join(tmp, "%s_%d.jpg" % (name, i))
            ff("-ss", ss, "-i", os.path.join(raw, shot + ".avi"), "-frames:v", "1", "-q:v", "2", still)
            video = ["-loop", "1", "-framerate", str(FPS), "-t", str(secs), "-i", still]
            chain = "[0:v]scale=%d:%d,zoompan=z='1+0.12*min(on/%d,1)':x='(iw-iw/zoom)*%.2f':y='(ih-ih/zoom)*%.2f':d=1:s=%dx%d:fps=%d[z];" % (
                W * 2, H * 2, int(secs * FPS), seg.get("fx", 0.5), seg.get("fy", 0.5), W, H, FPS)
            base = "[z]"
        elif seg.get("speed"):           # slow motion: `secs` of screen time
            video = ["-ss", ss, "-t", "%.3f" % (secs * seg["speed"]), "-i", os.path.join(raw, shot + ".avi")]
            chain = "[0:v]setpts=(PTS-STARTPTS)/%s,fps=%d[z];" % (seg["speed"], FPS)
            base = "[z]"
        ff(*video, "-i", png,
           "-ss", sss, "-t", str(secs), "-i", os.path.join(raw, sound + ".avi"),
           "-filter_complex", chain + "%s[1:v]overlay,format=yuv420p[v];[2:a]afade=in:d=0.04,afade=out:st=%.2f:d=0.08,apad[a]" % (base, secs - 0.08),
           "-map", "[v]", "-map", "[a]", "-t", str(secs), "-r", str(FPS),
           "-c:v", "libx264", "-crf", "17", "-preset", "veryfast", "-c:a", "pcm_s16le", "-ar", "48000", part)
        parts.append(part)
    lst = os.path.join(tmp, name + ".txt")
    open(lst, "w").write("".join("file '%s'\n" % p for p in parts))
    dest = os.path.join(out, name + ".mp4")
    ff("-f", "concat", "-safe", "0", "-i", lst, "-c:v", "libx264", "-crf", "20", "-preset", "slow", "-pix_fmt", "yuv420p",
       "-af", "loudnorm=I=-15:TP=-1.5:LRA=11", "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-movflags", "+faststart", dest)
    print(dest, "%.1f s" % sum(s["secs"] for s in reel), "%.1f MB" % (os.path.getsize(dest) / 1e6))
