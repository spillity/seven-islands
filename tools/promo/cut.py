#!/usr/bin/env python3
"""Cuts the filmed shots into vertical reels: tools/promo/cut.py RAW_DIR OUT_DIR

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


def start_of(shot):
    log = open(os.path.join(raw, shot + ".log"), errors="replace").read()
    return int(re.search(r"PROMO START (\d+)", log).group(1)) / FPS


def ff(*args):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


for name, reel in reels.items():
    parts = []
    for i, seg in enumerate(reel):
        shot, at, secs = seg["shot"], seg["at"], seg["secs"]
        png = os.path.join(tmp, "%s_%d.png" % (name, i))
        (end_card if seg.get("end") else caption)(seg["text"], png)
        part = os.path.join(tmp, "%s_%d.mkv" % (name, i))
        ss = str(start_of(shot) + at)
        # a shot with next to no sound of its own (the camera high over the city) borrows a street's
        sound = seg.get("sound", shot)
        sss = str(start_of(sound) + (at if sound == shot else 0))
        ff("-ss", ss, "-t", str(secs), "-i", os.path.join(raw, shot + ".avi"), "-i", png,
           "-ss", sss, "-t", str(secs), "-i", os.path.join(raw, sound + ".avi"),
           "-filter_complex", "[0:v][1:v]overlay,format=yuv420p[v];[2:a]afade=in:d=0.04,afade=out:st=%.2f:d=0.08,apad[a]" % (secs - 0.08),
           "-map", "[v]", "-map", "[a]", "-t", str(secs), "-r", str(FPS),
           "-c:v", "libx264", "-crf", "17", "-preset", "veryfast", "-c:a", "pcm_s16le", "-ar", "48000", part)
        parts.append(part)
    lst = os.path.join(tmp, name + ".txt")
    open(lst, "w").write("".join("file '%s'\n" % p for p in parts))
    dest = os.path.join(out, name + ".mp4")
    ff("-f", "concat", "-safe", "0", "-i", lst, "-c:v", "libx264", "-crf", "20", "-preset", "slow", "-pix_fmt", "yuv420p",
       "-af", "loudnorm=I=-15:TP=-1.5:LRA=11", "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-movflags", "+faststart", dest)
    print(dest, "%.1f s" % sum(s["secs"] for s in reel), "%.1f MB" % (os.path.getsize(dest) / 1e6))
