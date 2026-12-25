#!/usr/bin/env python3
"""Writes data/vehicles/roster.json, the 50 vehicle archetypes (research/
vehicles/top50.md): invented names, size classes, spawn shares, palettes,
plate colours, wheel models and driver seats (from fleet.py's builders).
Edit the tables here, then run (needs bpy, like build_vehicles.py):

    python3 tools/art/vehicles/make_roster.py
    python3 tools/art/vehicles/build_vehicles.py .
    godot --headless --path . -s res://tools/make_vehicle_profiles.gd
"""
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
import json
# id, num, name, class, role, model-dims, share, group, plate, paint palette, extra
P = {
 "car_common": [[0.90,0.90,0.88],[0.92,0.92,0.90],[0.66,0.67,0.69],[0.44,0.45,0.47],[0.16,0.16,0.18],[0.56,0.10,0.10],[0.20,0.30,0.52],[0.70,0.62,0.50],[0.42,0.12,0.14],[0.86,0.86,0.84]],
 "car_old": [[0.80,0.78,0.70],[0.55,0.14,0.12],[0.86,0.86,0.82],[0.30,0.40,0.50],[0.62,0.60,0.52],[0.36,0.30,0.24]],
 "suv": [[0.90,0.90,0.88],[0.12,0.12,0.13],[0.60,0.61,0.63],[0.40,0.40,0.42],[0.50,0.12,0.10],[0.22,0.28,0.36],[0.86,0.86,0.84]],
 "luxury": [[0.08,0.08,0.09],[0.12,0.12,0.14],[0.70,0.71,0.73],[0.92,0.92,0.92],[0.20,0.22,0.28]],
 "power_suv": [[0.06,0.06,0.07],[0.92,0.92,0.90],[0.08,0.08,0.09]],
 "white_fleet": [[0.92,0.92,0.90],[0.90,0.90,0.88],[0.86,0.86,0.84]],
 "kaali_peeli": [[0.09,0.09,0.10]],
 "cool_cab": [[0.42,0.66,0.86],[0.40,0.62,0.82]],
 "scooter": [[0.88,0.86,0.82],[0.16,0.16,0.18],[0.66,0.12,0.10],[0.24,0.38,0.62],[0.58,0.60,0.62],[0.36,0.12,0.16],[0.30,0.52,0.46],[0.90,0.76,0.36]],
 "sport_scooter": [[0.36,0.37,0.38],[0.10,0.10,0.11],[0.80,0.80,0.80],[0.14,0.30,0.64]],
 "ev_scooter": [[0.92,0.92,0.92],[0.20,0.24,0.28],[0.18,0.48,0.62],[0.90,0.50,0.12]],
 "bike": [[0.10,0.10,0.11],[0.60,0.08,0.08],[0.14,0.28,0.58],[0.40,0.40,0.42],[0.12,0.34,0.20]],
 "sport_bike": [[0.10,0.10,0.11],[0.70,0.10,0.08],[0.12,0.26,0.62],[0.92,0.92,0.92],[0.26,0.26,0.28]],
 "bullet": [[0.08,0.08,0.09],[0.42,0.10,0.10],[0.20,0.26,0.20],[0.52,0.50,0.44]],
 "naag": [[0.92,0.42,0.06],[0.10,0.10,0.11],[0.86,0.86,0.86]],
 "moped": [[0.18,0.28,0.50],[0.12,0.12,0.13],[0.50,0.12,0.12]],
 "cycle": [[0.06,0.06,0.07],[0.07,0.07,0.08],[0.30,0.12,0.10]],
 "wood": [[0.46,0.32,0.20],[0.40,0.28,0.18],[0.52,0.38,0.24]],
 "auto": [[0.13,0.42,0.22]],
 "goods_blue": [[0.20,0.40,0.62],[0.86,0.84,0.80],[0.30,0.50,0.32],[0.70,0.16,0.12]],
 "goods_white": [[0.90,0.90,0.88],[0.80,0.80,0.78],[0.24,0.40,0.62]],
 "truck_cab": [[0.92,0.60,0.10],[0.20,0.46,0.66],[0.70,0.16,0.12],[0.20,0.46,0.30]],
 "tanker": [[0.20,0.42,0.72],[0.90,0.90,0.88]],
 "garbage": [[0.16,0.46,0.22]],
 "prime_mover": [[0.86,0.86,0.84],[0.70,0.16,0.12],[0.20,0.36,0.62]],
 "sbt": [[0.74,0.13,0.10]],
 "sbt_ac": [[0.80,0.80,0.80]],
 "police": [[0.90,0.90,0.88]],
 "van": [[0.92,0.92,0.90],[0.46,0.12,0.14],[0.60,0.61,0.63]],
}
D = lambda L, W, H, wb, tr, r: {"L": L, "W": W, "H": H, "wb": wb, "track": tr, "r": r}
R = []
def add(num, id, name, cls, role, dims, share, group, plate, paint, **kw):
    e = {"num": num, "id": id, "name": name, "class": cls, "role": role, "dims": dims, "share": share,
         "group": group, "plate": plate, "paint": paint}
    e.update(kw)
    R.append(e)
# two-wheelers
add(1, "scooter", "Hawa 110", "scooter", "scooter", D(1.8, .7, 1.15, 1.24, 0, .23), 9, "two_wheeler", "white", "scooter", built=True, ref="110cc family scooter")
add(2, "hawa_plus", "Hawa Plus", "scooter", "scooter", D(1.85, .7, 1.16, 1.27, 0, .24), 4, "two_wheeler", "white", "scooter", ref="110cc scooter, big seat, glovebox, two-tone")
add(3, "chaska", "Chaska 125", "scooter", "scooter", D(1.85, .7, 1.16, 1.27, 0, .25), 3, "two_wheeler", "white", "scooter", ref="125cc retro scooter, oval chrome lamp")
add(4, "phurti", "Phurti 125", "scooter", "scooter", D(1.85, .72, 1.15, 1.29, 0, .25), 2, "two_wheeler", "white", "sport_scooter", ref="sporty 125 scooter, sharp LED face", time={"21-24": 1.5})
add(5, "motorbike", "Daudh 100", "bike", "bike", D(2.0, .72, 1.1, 1.4, 0, .30), 7, "two_wheeler", "white", "bike", built=True, ref="100cc commuter bike", tags=["delivery"])
add(6, "daudh_lite", "Daudh Lite", "bike", "bike", D(1.95, .7, 1.08, 1.3, 0, .30), 3, "two_wheeler", "white", "bike", ref="budget 100cc bike, rear carrier", time={"6-9": 2})
add(7, "toofan", "Toofan 150", "bike", "bike", D(2.05, .75, 1.12, 1.36, 0, .31), 3, "two_wheeler", "white", "sport_bike", ref="150cc sports commuter")
add(8, "bijli", "Bijli 155", "bike", "bike", D(2.0, .78, 1.1, 1.34, 0, .31), 2, "two_wheeler", "white", "sport_bike", ref="155cc streetfighter, fat rear tyre", tags=["delivery"])
add(9, "garjana", "Garjana 350", "bike", "bike", D(2.15, .8, 1.12, 1.4, 0, .33), 2, "two_wheeler", "white", "bullet", ref="350cc classic single, round lamp, chrome")
add(10, "naag", "Naag 250", "bike", "bike", D(2.0, .8, 1.1, 1.36, 0, .30), 0.5, "two_wheeler", "white", "naag", ref="250cc naked, trellis frame", time={"21-24": 4, "0-3": 3})
add(11, "kaka_moped", "Kaka Moped", "moped", "bike", D(1.8, .65, 1.05, 1.23, 0, .28), 1.5, "two_wheeler", "white", "moped", ref="100cc moped, loaded rear rack", time={"6-9": 3})
add(12, "chingari", "Chingari E", "scooter", "scooter", D(1.85, .7, 1.15, 1.3, 0, .24), 0.5, "two_wheeler", "green", "ev_scooter", ref="electric scooter")
# non-motorised
add(13, "cycle", "Chalti Roadster", "cycle", "cycle", D(1.8, .6, 1.1, 1.12, 0, .35), 2, "cart", "none", "cycle", ref="black roadster cycle with dabba rack", time={"6-9": 2, "11-13": 2})
add(14, "handcart", "Hathgaadi", "handcart", "cart", D(2.8, 1.2, 0.9, 0, .55, .5), 2, "cart", "none", "wood", drivable=False, ref="wooden two-wheel handcart", time={"13-17": 1.5}, only={"mill": 1, "girgaon": 1.5})
add(15, "cargo_trike", "Teen-Pahiya", "trike", "cycle", D(2.4, 1.0, 1.1, 1.25, .42, .3), 1, "cart", "none", "goods_blue", ref="pedal cargo tricycle")
add(16, "thela", "Thela", "thela", "cart", D(2.0, 1.0, 2.1, 1.2, .42, .16), 0.4, "cart", "none", "goods_blue", drivable=False, ref="four-wheel food stall cart")
# three-wheelers
add(17, "auto", "Rikku", "auto", "auto", D(2.6, 1.3, 1.75, 1.95, .62, .24), 18, "auto", "yellow", "auto", built=True, ref="CNG autorickshaw (suburbs only)")
add(18, "bail_3w", "Bail 3W", "goods3w", "goods", D(3.1, 1.4, 1.75, 2.1, .62, .27), 1.5, "goods", "yellow", "goods_blue", ref="goods three-wheeler")
# taxis
add(19, "taxi", "Pankhudi Deluxe", "taxi", "taxi", D(4.1, 1.6, 1.7, 2.6, .72, .32), 3, "taxi", "yellow", "kaali_peeli", built=True, ref="Padmini kaali-peeli")
add(20, "peeli_gilli", "Peeli Gilli", "car", "taxi", D(3.6, 1.62, 1.68, 2.43, .69, .29), 9, "taxi", "yellow", "kaali_peeli", ref="tall-boy hatch kaali-peeli, CNG")
add(21, "thanda_cab", "Thanda Cab", "car", "taxi", D(4.4, 1.73, 1.69, 2.74, .74, .31), 1.5, "taxi", "yellow", "cool_cab", ref="blue AC cab MPV")
add(22, "bulao_sedan", "Bulao Sedan", "car", "cab", D(4.0, 1.7, 1.5, 2.45, .73, .30), 5, "taxi", "yellow", "white_fleet", ref="white app-cab compact sedan", time={"9-13": 1.3})
add(23, "bulao_xl", "Bulao XL", "car", "cab", D(4.4, 1.73, 1.69, 2.74, .74, .31), 1.5, "taxi", "yellow", "white_fleet", ref="white app-cab 7-seat MPV")
# private cars
add(24, "chhotu", "Chhotu 800", "car", "car", D(3.4, 1.49, 1.43, 2.17, .62, .27), 3, "car", "white", "car_old", ref="tiny 800cc hatch")
add(25, "dabba", "Dabba", "car", "car", D(3.6, 1.62, 1.68, 2.43, .69, .29), 4, "car", "white", "car_common", ref="tall-boy hatch")
add(26, "hatch", "Gilli GX", "car", "car", D(3.7, 1.62, 1.5, 2.3, .68, .30), 5, "car", "white", "car_common", built=True, ref="premium small hatch")
add(27, "shaan", "Shaan", "car", "car", D(4.0, 1.7, 1.5, 2.45, .73, .30), 5, "car", "white", "car_common", ref="compact sedan")
add(28, "shaan_royale", "Shaan Royale", "car", "car", D(4.5, 1.74, 1.48, 2.6, .75, .31), 2, "car", "white", "car_common", ref="mid-size sedan")
add(29, "lamba", "Lamba", "car", "car", D(4.4, 1.73, 1.69, 2.74, .74, .31), 2, "car", "white", "car_common", ref="7-seat MPV")
add(30, "raja", "Raja", "car", "car", D(4.7, 1.82, 1.8, 2.75, .77, .33), 2, "car", "white", "white_fleet", ref="big MPV, corporate driver")
add(31, "pahadi", "Pahadi", "car", "car", D(4.5, 1.82, 1.95, 2.68, .76, .36), 1.5, "car", "white", "power_suv", ref="boxy ladder-frame SUV")
add(32, "chabi", "Chabi", "car", "car", D(4.0, 1.8, 1.62, 2.5, .76, .33), 4, "car", "white", "suv", ref="compact SUV")
add(33, "shehzada", "Shehzada", "car", "car", D(4.3, 1.79, 1.64, 2.61, .77, .34), 2.5, "car", "white", "suv", ref="mid-size SUV")
add(34, "patthar", "Patthar", "car", "car", D(4.0, 1.82, 1.9, 2.45, .76, .37), 0.5, "car", "white", "power_suv", ref="short off-roader", time={"18-24": 2})
add(35, "bada_sahab", "Bada Sahab", "car", "luxury", D(4.9, 1.85, 1.46, 2.95, .79, .33), 2, "luxury", "white", "luxury", ref="luxury sedan with chauffeur")
add(36, "nawab", "Nawab", "car", "luxury", D(4.8, 1.88, 1.85, 2.75, .8, .37), 1, "luxury", "white", "power_suv", ref="big luxury SUV")
add(37, "dibba_van", "Dibba Van", "car", "car", D(3.7, 1.48, 1.82, 2.35, .64, .28), 2, "car", "white", "van", ref="box van, school and catering", time={"6-9": 3, "13-15": 2})
add(38, "purana_sahab", "Purana Sahab", "car", "car", D(4.3, 1.66, 1.55, 2.47, .70, .31), 0.5, "car", "white", "car_old", ref="80s boxy old sedan", only={"girgaon": 3, "fort": 1.5, "colaba": 1, "mill": 0.5})
# light commercial
add(39, "tempo", "Bail 4W", "tempo", "goods", D(4.6, 1.7, 2.3, 3.0, .8, .36), 3, "goods", "yellow", "goods_blue", built=True, ref="mini truck")
add(40, "bail_pickup", "Bail Pickup", "truck", "goods", D(5.0, 1.72, 1.9, 3.0, .76, .36), 1.5, "goods", "yellow", "goods_white", ref="pickup with long bed")
add(41, "bail_bada", "Bail Bada", "truck", "goods", D(5.8, 2.0, 2.8, 3.2, .82, .42), 1, "goods", "yellow", "goods_blue", ref="light truck with high sides")
add(42, "yatri", "Yatri", "van", "car", D(5.5, 2.0, 2.55, 3.35, .85, .37), 1, "goods", "yellow", "white_fleet", ref="tall 12-seat van")
add(43, "paani_tanker", "Paani Tanker", "truck", "goods", D(6.5, 2.3, 2.8, 3.6, .95, .48), 0.5, "goods", "yellow", "truck_cab", ref="water tanker", time={"22-24": 4, "0-6": 4})
# heavy
add(44, "hathi", "Hathi", "truck", "truck", D(8.0, 2.5, 3.4, 4.6, 1.0, .52), 3, "heavy", "yellow", "truck_cab", ref="painted medium truck", time={"6-22": 0, "22-24": 1, "0-6": 1})
add(45, "safai_truck", "Safai Truck", "truck", "truck", D(7.0, 2.4, 3.1, 3.9, 1.0, .50), 1.5, "heavy", "yellow", "garbage", ref="municipal garbage compactor", time={"0-5": 0, "5-10": 1, "10-24": 0})
add(46, "godi_trailer", "Godi Trailer", "truck", "truck", D(12.0, 2.5, 3.9, 3.4, 1.0, .5), 1.5, "heavy", "yellow", "prime_mover", drivable=False, ref="prime mover with 20 ft container (docks road)", time={"6-22": 0, "22-24": 1, "0-6": 1}, only={"mill": 1})
# buses and service
add(47, "sbt_single", "SBT Single", "bus", "bus", D(11.0, 2.6, 3.2, 5.8, 1.0, .5), 2, "bus", "yellow", "sbt", drivable=False, ref="city single-decker")
add(48, "bus", "SBT Double", "bus", "bus", D(10.5, 2.5, 4.4, 6.5, 1.0, .5), 0.5, "bus", "yellow", "sbt", built=True, drivable=False, ref="red double-decker")
add(49, "sbt_thanda", "SBT Thanda", "bus", "bus", D(12.0, 2.6, 3.3, 6.2, 1.0, .5), 0.5, "bus", "green", "sbt_ac", drivable=False, ref="AC electric single-decker")
add(50, "police_jeep", "Police jeep", "car", "police", D(4.0, 1.7, 1.95, 2.6, .72, .33), 1, "police", "white", "police", built=True, ref="patrol jeep", time={"0-6": 2})
sys.path.insert(0, HERE)
EXTRA = {
 "hawa_plus": {"paint2": [[0.92,0.9,0.86]]},
 "bail_3w": {"paint2": [[0.2,0.4,0.62],[0.86,0.84,0.8]], "canopy": [0.16,0.3,0.55]},
 "bail_bada": {"paint2": [[0.86,0.62,0.12],[0.2,0.42,0.66],[0.7,0.16,0.12]], "canopy": [0.18,0.34,0.62]},
 "paani_tanker": {"paint2": [[0.2,0.42,0.72],[0.92,0.92,0.9]]},
 "hathi": {"paint2": [[0.95,0.62,0.1],[0.2,0.5,0.7],[0.75,0.15,0.12]], "canopy": [0.2,0.32,0.18], "wood": [0.62,0.42,0.22]},
 "safai_truck": {"paint2": [[0.95,0.8,0.15]]},
 "godi_trailer": {"paint2": [[0.6,0.24,0.12],[0.16,0.3,0.55],[0.82,0.5,0.14],[0.3,0.45,0.3]]},
 "sbt_single": {"paint2": [[0.95,0.88,0.7]]},
 "bail_pickup": {"paint2": [[0.9,0.9,0.88]]},
 "chabi": {}, "raja": {"tint": True}, "pahadi": {"tint": True}, "bada_sahab": {"tint": True}, "nawab": {"tint": True},
 "thela": {"canopy": [0.2,0.42,0.7]},
 "tempo": {}, "taxi": {}, "hatch": {},
}
WHEEL = {"scooter": "wheel", "hawa_plus": "wheel_steel", "chaska": "wheel_steel", "phurti": "wheel", "chingari": "wheel",
 "motorbike": "wheel_spoke", "daudh_lite": "wheel_spoke", "toofan": "wheel", "bijli": "wheel", "garjana": "wheel_spoke",
 "naag": "wheel", "kaka_moped": "wheel_spoke", "cycle": "wheel_spoke", "cargo_trike": "wheel_spoke", "bail_3w": "wheel_steel",
 "purana_sahab": "wheel_steel", "auto": "wheel_steel", "taxi": "wheel_steel", "hatch": "wheel", "tempo": "wheel_steel", "police_jeep": "wheel_steel"}
import ast, re
src = open(os.path.join(HERE, "fleet.py")).read()
for m in re.finditer(r'"(\w+)": dict\(shape=[^\n]*rims="(\w+)"', src):
    WHEEL[m.group(1)] = "wheel" if m.group(2) == "alloy5" else "wheel_steel"
for e in R:
    e.update(EXTRA.get(e["id"], {}))
    if e["id"] in WHEEL:
        e["wheel"] = WHEEL[e["id"]]
    elif e["class"] in ("truck", "bus"):
        e["wheel"] = "wheel_steel"
import bpy  # noqa: E402,F401  (vlib needs it loaded first)
import fleet  # noqa: E402
fleet._roster = {e["id"]: e for e in R}
LEGACY = {"scooter", "motorbike", "taxi", "hatch", "tempo", "auto", "police_jeep", "bus"}
for e in R:
    if e["id"] not in LEGACY and e["id"] not in ("sbt_single", "sbt_thanda"):
        e["seat"] = fleet.seat_of(e["id"])
for e in R:
    e.setdefault("drivable", True)
    e.setdefault("built", False)
    e.pop("built")
out = {
 "_doc": "The 50 vehicle archetypes on Mumbai roads (research/vehicles/top50.md). Invented names; 'ref' is the size class modellers aim at and never ships as a name. share = spawn weight on a busy South Bombay day street; group multipliers per district and 'time' multipliers per hour range adjust it; 'only' replaces the group multiplier per district. Read by tools/art/vehicles/build_vehicles.py (dims), tools/make_vehicle_profiles.gd and VehicleRoster.",
 "districts": {
   "colaba": {"taxi": 1.5, "auto": 0, "luxury": 2, "two_wheeler": 0.8, "cart": 0.7, "goods": 0.6, "heavy": 0.2, "bus": 1.2},
   "fort": {"taxi": 1.5, "auto": 0, "luxury": 2, "two_wheeler": 0.8, "cart": 0.7, "goods": 0.6, "heavy": 0.2, "bus": 1.2},
   "girgaon": {"taxi": 1.2, "auto": 0, "luxury": 0.5, "two_wheeler": 1.4, "cart": 3, "goods": 1.8, "heavy": 0.3, "bus": 1},
   "mill": {"taxi": 1, "auto": 0, "luxury": 1.5, "two_wheeler": 1.1, "cart": 1, "goods": 1, "heavy": 0.7, "bus": 1},
   "docks": {"taxi": 0.6, "auto": 0, "luxury": 0.2, "two_wheeler": 0.8, "cart": 2, "goods": 2.5, "heavy": 4, "bus": 0.7},
   "suburbs": {"taxi": 0.3, "auto": 1, "luxury": 0.7, "two_wheeler": 1.2, "cart": 0.8, "goods": 1, "heavy": 1, "bus": 1}
 },
 "group_time": {
   "two_wheeler": {"17-21": 1.3},
   "taxi": {"9-13": 1.3, "0-6": 1.5},
   "cart": {"13-17": 1.3, "20-24": 0.4, "0-6": 0.1},
   "goods": {"13-17": 1.3, "0-6": 1.5},
   "heavy": {"0-6": 4},
   "police": {"0-6": 2}
 },
 "tag_time": {"delivery": {"21-24": 2}},
 "palettes": P,
 "vehicles": R,
}
assert len(R) == 50 and len({e["id"] for e in R}) == 50 and len({e["name"] for e in R}) == 50
txt = json.dumps(out, indent=1)
txt = re.sub(r"\[\s+([-0-9.,\s]+?)\s+\]", lambda m: "[" + ", ".join(x.strip() for x in m.group(1).split(",")) + "]", txt)
open(os.path.join(ROOT, "data", "vehicles", "roster.json"), "w").write(txt + "\n")
print(len(R))
