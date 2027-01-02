#!/usr/bin/env python3
"""Starts several real copies of the game in one Online room and checks that
they agree: tools/net/try_online.py [--players driver,shooter,rider]
[--lag 80,40] [--shots DIR] [--kill rider@30] [--url ws://...]

Each copy has its own throwaway user folder, so nobody's save is touched.
"""
import argparse, json, math, os, re, shutil, signal, socket, subprocess, sys, tempfile, time

ap = argparse.ArgumentParser()
ap.add_argument("--players", default="driver,shooter,rider")
ap.add_argument("--lag", default="", help="ms,jitter each way, for every copy")
ap.add_argument("--shots", default="", help="ROLE:FOLDER: that copy draws, and saves pictures (needs xvfb-run). Slow without a graphics card, so only one does")
ap.add_argument("--kill", default="", help="ROLE@SECONDS: that copy is killed then")
ap.add_argument("--url", default="", help="a room server that is already running")
ap.add_argument("--port", type=int, default=8123)
ap.add_argument("--start", default="", help="begin this many seconds into the bots' plan")
ap.add_argument("--ride", type=int, nargs="?", const=1, default=0, help="the other plan: this many ride about, one more shoots at the first")
ap.add_argument("--match", default="", help="cricket, football, holi, handi, kites, carrom, fishing, race, dash, autofootball or baraat: this many --players (names do not matter) play one match to the end")
ap.add_argument("--course", type=int, default=0, help="with --match race or baraat: which course the bots vote for, from 0")
ap.add_argument("--stall", default="", help="ROLE:EVERY,SECONDS: that copy freezes again and again, like a browser loading streets")
ap.add_argument("--gun", default="pistol", help="what the shooter fires, a name from weapon_defs.gd")
ap.add_argument("--godot", default="godot")
o = ap.parse_args()

root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
tmp = tempfile.mkdtemp(prefix="online_")
roles = ["gunner", "biker"] + ["biker%d" % i for i in range(2, o.ride + 1)] if o.ride else o.players.split(",")
if o.match:
    roles = [{"cricket": "cricketer", "football": "footballer", "holi": "reveller", "handi": "govinda", "kites": "kiter", "carrom": "caromer", "fishing": "angler", "race": "racer", "dash": "dasher", "autofootball": "autoballer", "baraat": "baraati"}[o.match] + (str(i) if i else "") for i in range(len(roles))]
procs = {}
for i, r in enumerate(roles):
    home = os.path.join(tmp, "home_" + r)
    os.makedirs(home)
    cmd = [o.godot, "--path", root]
    draws = o.shots.startswith(r + ":")
    if draws:
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 800x450x24"] + cmd + ["--resolution", "800x450", "--audio-driver", "Dummy"]
    else:
        cmd.append("--headless")
    where = "--online-join=" + (o.url or "127.0.0.1:%d" % o.port) if o.url or i else "--online-host=%d" % o.port
    cmd += ["--", where, "--name=" + r, "--look=%d" % i, "--net-bot=%s,%d" % (r, len(roles)), "--net-gun=" + o.gun, "--net-log=" + os.path.join(tmp, r + ".jsonl")]
    if draws:
        cmd += ["--shots-out=" + os.path.abspath(o.shots.split(":", 1)[1]), "--quality=low"]
    if o.match in ("race", "baraat"):
        cmd.append("--net-course=%d" % o.course)
    if o.lag:
        cmd.append("--net-lag=" + o.lag)
    for st in o.stall.split() if o.stall else []:
        if st.startswith(r + ":"):
            cmd.append("--net-stall=" + st.split(":")[1])
    if o.start:
        cmd.append("--net-from=" + o.start)
    out = open(os.path.join(tmp, r + ".log"), "w")
    procs[r] = subprocess.Popen(cmd, env=dict(os.environ, XDG_DATA_HOME=home, HOME=home), stdout=out, stderr=subprocess.STDOUT, start_new_session=True)
    if i == 0 and not o.url:             # the others can knock once the first has opened the room
        for _ in range(120):
            time.sleep(0.5)
            try:
                socket.create_connection(("127.0.0.1", o.port), 0.5).close()
                time.sleep(8)           # and it is still loading the city, deaf to the door
                break
            except OSError:
                pass
    else:
        time.sleep(0.3)


def rows(r):
    try:
        return [json.loads(x) for x in open(os.path.join(tmp, r + ".jsonl")) if x.endswith("\n")]
    except FileNotFoundError:
        return []


end = time.time() + (800 if o.match else 330)
killed = ""
while time.time() < end and any(p.poll() is None for r, p in procs.items() if r != killed):
    time.sleep(0.5)
    if any(re.search("Parse Error|Compile Error|refused:", open(os.path.join(tmp, r + ".log")).read(200000)) for r in roles):
        print("it does not even start")
        break
    if o.kill and not killed:
        r, at = o.kill.split("@")
        began = [x["t"] for x in rows(r) if x.get("note") == "all here"]
        if began and time.time() - began[0] > float(at):
            os.killpg(procs[r].pid, signal.SIGKILL)
            killed = r
            print("killed", r)
for r, p in procs.items():
    if p.poll() is None:
        os.killpg(p.pid, signal.SIGKILL)
        print("%s had to be stopped" % r)

bad = []
tally = {}
data = {r: rows(r) for r in roles}
for r in roles:
    txt = open(os.path.join(tmp, r + ".log")).read()
    errs = re.findall(r"^(?:SCRIPT )?ERROR: .*(?:\n.*){0,2}", txt, re.M)
    for e in sorted(set(errs)):
        print("  %s x%d: %s" % (r, errs.count(e), e.replace("\n", " | ")[:300]))
    if any("SCRIPT ERROR" in e for e in errs):
        bad.append(r + " had script errors")
    notes = [(round(x["t"] % 1000, 1), x["note"]) for x in data[r] if "note" in x]
    print(r, "exit", procs[r].returncode, notes)
    if r != killed and procs[r].returncode != 0:
        bad.append(r + " did not finish")
    st = [x for x in data[r] if "pos" in x]
    if st:
        a, b = st[0], st[-1]
        s = max(b["t"] - a["t"], 1)
        print("   sends %.1f KB/s, gets %.1f KB/s, %d fps, people %d + %d of theirs, cars %d + %d of theirs, got %d fell %d" % (
            b["out"] / s / 1024, (b["inb"]) / s / 1024, sorted(x["fps"] for x in st)[len(st) // 2],
            max(x["npcs"] for x in st), max(x["their_npcs"] for x in st), max(x["cars"] for x in st), max(x["their_cars"] for x in st), b["kills"], b["downs"]))


def seg(p, a, b):
    d = [b[i] - a[i] for i in range(3)]
    l2 = sum(x * x for x in d)
    k = 0 if l2 == 0 else max(0, min(1, sum((p[i] - a[i]) * d[i] for i in range(3)) / l2))
    return math.dist(p, [a[i] + d[i] * k for i in range(3)])


# where each saw the others, against where those really were in the last 0.8 s
for me in roles:
    for you in roles:
        if me == you:
            continue
        real = [x for x in data[you] if "pos" in x and not x["down"]]
        off, steps, late = [], [], []
        last = None
        j = 0
        for x in data[me]:
            f = x.get("friends", {}).get(you)
            together = {me: x.get("beside"), you: j < len(real) and real[j].get("beside")}
            if not f or f[4] or any(together.values()):       # in one car, one of them is where the car is
                last = None
                continue
            while j < len(real) and real[j]["t"] < x["t"]:
                j += 1
            win = real[max(0, j - 14):j + 1]
            if len(win) < 4 or max(math.dist(a["pos"], b["pos"]) for a, b in zip(win, win[1:])) > 6:
                last = None
                continue
            d = min(seg(f[:3], a["pos"], b["pos"]) for a, b in zip(win, win[1:]))
            off.append(d)
            late.append(f[6])
            if last:
                steps.append(abs(math.dist(f[:3], last)))
            last = f[:3]
        if steps:
            print("%s saw %s go %.0f m, biggest step in a tenth of a second %.1f m" % (me, you, sum(steps), max(steps)))
        if off:
            off.sort()
            print("%s sees %s: usually %.2f m off its real path, 95%% under %.2f m, worst %.2f m, %.0f ms behind (%d looks)" % (
                me, you, off[len(off) // 2], off[int(len(off) * .95)], off[-1], 1000 * sum(late) / len(late), len(off)))
            if off[int(len(off) * .95)] > 1.0:
                bad.append("%s sees %s in the wrong place" % (me, you))
        else:
            bad.append("%s never saw %s" % (me, you))

if o.match:
    ends = {r: [x["note"].split(" umpire")[0] for x in data[r] if x.get("note", "").startswith("score")][-1:] for r in roles if r != killed}
    print("final word on each computer:", ends)
    if len({str(e) for e in ends.values()}) != 1 or not all(ends.values()):
        bad.append("they do not agree on the score")
if o.ride:
    shots = [n for _, n in [(0, x["note"]) for x in data["gunner"] if "note" in x] if n.startswith("fire")]
    ns = [re.match(r"fire (\d+) hits (\d+) (.*?) (\d+) m/s", n).groups() for n in shots]
    for a, b in zip(ns, ns[1:]):
        tally.setdefault((a[2], "moving" if int(a[3]) > 2 else "still"), [0, 0])
        tally[(a[2], "moving" if int(a[3]) > 2 else "still")][0] += int(b[0]) - int(a[0])
        tally[(a[2], "moving" if int(a[3]) > 2 else "still")][1] += int(b[1]) - int(a[1])
    for k, (n, h) in sorted(tally.items()):
        print("shots at the biker, %s, %s: %d of %d hit" % (*k, h, n))
    gone = [x for x in data["gunner"] if "unseen" in x][-1]["unseen"]
    print("the biker's vehicle was missing for %.1f s; biker fell %s times" % (gone, [x for x in data["biker"] if "pos" in x][-1]["downs"]))
    if gone > 1.0:
        bad.append("the biker's vehicle was missing for %.1f s" % gone)
fin = {r: ([x for x in data[r] if "pos" in x] or [{}])[-1] for r in roles}
if "shooter" in roles and "driver" in roles and killed not in ("driver", "shooter"):
    if fin["shooter"].get("kills", 0) < 1 or fin["driver"].get("downs", 0) < 1:
        bad.append("the shooter never got the driver")
    if not any(x.get("in") == "taxi" for x in data["shooter"]):
        bad.append("the shooter never got the taxi")
    if [v[2] for v in fin["driver"].get("mine", {}).values()].count("taxi"):
        bad.append("the taxi is in two places")
if "rider" in roles and killed != "rider":
    if not any(x.get("beside") for x in data["rider"]):
        bad.append("the rider never got in")
    if not killed and min((x["hp"] for x in data["rider"] if "hp" in x), default=100) > 95:
        bad.append("the rider was never run over")
if "caster" in roles and "mark" in roles:
    mine, theirs = [x for x in data["mark"] if "pos" in x], [x for x in data["caster"] if "pos" in x]
    said = {x["note"] for x in data["caster"] if "note" in x}
    for w in ("UPARSE", "CHAPPAL", "KAUWA", "VADAPAV"):
        if w + " true" not in said:
            bad.append(w + " was refused")
    if not any(x["down"] for x in mine):
        bad.append("the strike did not bring the mark down")
    low = [x["hp"] for x in mine if not x["down"] and x["hp"] < 100]
    if not low:
        bad.append("the chappal never landed")
    if not any(x["splats"] >= 5 for x in mine):
        bad.append("no crows on the mark")
    if not any(x["giant"] > 2.9 for x in theirs) or not any(2.9 in [round(b, 1) for b in x["big"]] or 3.0 in x["big"] for x in mine):
        bad.append("no giant")
    if theirs and theirs[-1]["giant"] != 1.0:
        bad.append("the giant never shrank")
    for r, st in (("caster", theirs), ("mark", mine)):
        if not any(x["dance"] > 0 for x in st):
            bad.append(r + " did not dance")
if killed:
    for r in roles:
        if r != killed and killed in fin[r].get("friends", {}):
            bad.append("%s still sees %s, who is gone" % (r, killed))
print("logs in", tmp)
print("BAD: " + "; ".join(bad) if bad else "ALL GOOD")
sys.exit(1 if bad else 0)
