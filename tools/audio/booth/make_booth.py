"""Builds booth.html: one page where a real person records the game's lines.

Story lines come from data/audio/spoken.json, street lines from
data/audio/barks.json. The page needs no server: open it in Chrome, record,
and "Save my recordings" gives bta-voices.zip for import_takes.py.
python3 tools/audio/booth/make_booth.py [out.html]
"""
import collections, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
STREET = {"near_miss": "nearly hit by a vehicle", "hit": "knocked down", "bump": "someone walks into you",
          "road_rage": "angry driver", "honked_at": "someone honks at you", "carjacked": "your car is stolen",
          "cop_warn": "traffic cop", "cop_chase": "cop chasing", "cop_bribe": "cop taking a bribe",
          "hawker": "calling out to sell", "auntie": "auntie watching the boy go by", "greet": "saying hello",
          "panic": "running from trouble", "cheer": "cheering", "passenger": "taxi passenger"}


def load(name):
    with open(os.path.join(ROOT, "data", "audio", name), encoding="utf-8") as f:
        return json.load(f)


def lines():
    street = collections.OrderedDict()
    for cat, items in load("barks.json").items():
        for i, e in enumerate(items):
            who = "Street: clean" if e["level"] == 0 else "Street: mild swearing" if e["level"] == 1 else "Street: full swearing"
            street.setdefault(who, []).append({"k": "bark_%s_%02d" % (cat, i), "hi": e["text"],
                                               "en": "Scene: " + STREET.get(cat, cat) + (". Try it annoyed, angry and furious" if e.get("tones") else ""), "lv": e["level"]})
    cast = collections.defaultdict(list)
    for k, (who, english, hindi, *mood) in load("spoken.json").items():
        cast[who].append({"k": k, "hi": hindi, "en": english + "".join(" [%s]" % x for x in mood), "lv": 0})
    out = collections.OrderedDict(street)
    for who in sorted(cast, key=lambda w: -len(cast[w])):
        out[who] = cast[who]
    return out


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "booth.html")
    with open(os.path.join(HERE, "booth.template.html"), encoding="utf-8") as f:
        page = f.read()
    data = json.dumps(lines(), ensure_ascii=False).replace("</", "<\\/")
    with open(out, "w", encoding="utf-8") as f:
        f.write(page.replace("/*LINES*/", data))
    print(out)


if __name__ == "__main__":
    main()
