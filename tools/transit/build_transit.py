#!/usr/bin/env python3
"""Builds the public transport network from the game map.

Reads data/map/map.json and data/map/ground.bin (made by tools/osm/build_map.py)
and writes data/transit/transit.json:

  lines    three local-train lines on the real OSM rail corridors, each a
           smoothed centre line (game metres, x east, z south) with its
           stations (distance along the line) and level crossings.
  routes   SBT (Saat Bet Transport) bus routes on the road graph: one closed
           loop each (out and back), as a dense kerb-lane polyline the buses
           follow, with the stops they call at.
  stops    bus stops with shelters on the footpath, shared between routes.

Every name the player sees is invented (rename list): stations, lines, routes
and stops. Real station names are only used here to find their positions.
Deterministic: same map in, same file out. Usage: python3 tools/transit/build_transit.py
"""
import gzip
import heapq
import json
import math
import os
import random
import struct
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MAP = os.path.join(ROOT, "data", "map")
OUT = os.path.join(ROOT, "data", "transit")

FOOT = 2.6                       # footpath width (MapData.FOOT)
SETBACK = 1.5                    # RoadTraffic.SETBACK
CLASSES = {"sea": 0, "land": 1, "sand": 2, "grass": 3, "rail": 4, "water": 5, "pitch": 6, "road": 7, "walk": 8, "prom": 9}
RANK = {"trunk": 0, "primary": 0, "secondary": 1, "tertiary": 2, "trunk_link": 1, "primary_link": 1,
        "secondary_link": 2, "tertiary_link": 3, "unclassified": 3, "residential": 3, "living_street": 4}

# ------------------------------------------------------------------ trains
# Lines south to north. Each station: OSM name (position only) -> game name, Devanagari.
LINES = [
    {"id": "sea", "name": "Sea Line", "name_hi": "सागर लाइन", "color": [0.12, 0.55, 0.62], "phase": 0.0,
     "stations": [("Churchgate", "Oval End", "ओवल एंड"), ("Marine Lines", "Market Lane", "मार्केट लेन"),
                  ("Charni Road", "Girgaon Halt", "गिरगाव हॉल्ट"), ("Grant Road", "Bhuleshwar Road", "भुलेश्वर रोड"),
                  ("Mumbai Central", "Lalwadi", "लालवाडी"), ("Mahalaxmi", "Dhulai Ghat", "धुलाई घाट"),
                  ("Lower Parel", "Mill Gate", "मिल गेट"), ("Prabhadevi", "Kinara Road", "किनारा रोड"),
                  ("Dadar", "Phool Galli", "फूल गल्ली")]},
    {"id": "mill", "name": "Mill Line", "name_hi": "मिल लाइन", "color": [0.66, 0.16, 0.14], "phase": 0.0,
     "stations": [("Mumbai CSMT", "The Terminus", "टर्मिनस"), ("Masjid", "Minar Road", "मीनार रोड"),
                  ("Sandhurst Road", "Nal Bazaar", "नळ बाजार"), ("Byculla", "Baag Road", "बाग रोड"),
                  ("Chinchpokli", "Chinchwadi", "चिंचवाडी"), ("Currey Road", "Kapda Mill", "कपडा मिल"),
                  ("Parel", "Bhoiwada Road", "भोईवाडा रोड")]},
    {"id": "dock", "name": "Dock Line", "name_hi": "गोदी लाइन", "color": [0.42, 0.24, 0.58], "phase": 0.5,
     "stations": [("Mumbai CSMT", "The Terminus", "टर्मिनस"), ("Masjid", "Minar Road", "मीनार रोड"),
                  ("Sandhurst Road", "Nal Bazaar", "नळ बाजार"), ("Dockyard Road", "Godi Road", "गोदी रोड"),
                  ("Reay Road", "Rassi Bunder", "रस्सी बंदर"), ("Cotton Green", "Kapas Green", "कपास ग्रीन"),
                  ("Sewri", "Khadi Naka", "खाडी नाका")]},
]
SMOOTH_WIN = 18.0                # metres either side for the centre-line average
PLATFORM_LEN = 190.0             # fits a 9-car rake of 20.4 m cars

# ------------------------------------------------------------------ buses
# Route number, terminal anchors (or [x, z]), colour of the route board.
ROUTES = [
    ("1", "colaba_tip", "the_terminus", [0.80, 0.18, 0.12]),
    ("3", "nariman_point", "byculla", [0.86, 0.46, 0.10]),
    ("7", "chowpatty", "the_terminus", [0.16, 0.46, 0.70]),
    ("21", "sea_curve", "market_hall", [0.20, 0.55, 0.30]),
    ("44", "haji_ali", "fort_fountain", [0.62, 0.20, 0.52]),
    ("66", "grant_road", "waterfront_palace", [0.85, 0.70, 0.10]),
    ("83", "tardeo", "byculla", [0.35, 0.35, 0.75]),
    ("108", "marine_drive_mid", "byculla", [0.10, 0.58, 0.55]),
    ("123", "girgaon_chawls", "colaba_causeway", [0.75, 0.30, 0.25]),
    ("33", "worli_village", "haji_ali", [0.15, 0.40, 0.62]),
    ("56", "worli_seaface", "byculla", [0.70, 0.45, 0.20]),
    ("138", "the_terminus", "nariman_point", [0.45, 0.45, 0.45]),
]
STOP_EVERY = 250.0               # metres between stops, roughly (half scale: ~500 m real)
STOP_MIN = 170.0
STOP_MERGE = 32.0                # a stop this close (same side) is shared
RANK_COST = {0: 1.0, 1: 1.1, 2: 1.5, 3: 2.6}
TERMINALS = {"the_terminus": ("The Terminus Depot", "टर्मिनस डेपो"), "colaba_tip": ("Colaba Depot", "कुलाबा डेपो"),
             "nariman_point": ("Sea Point", "सी पॉइंट"), "byculla": ("Baag Road Depot", "बाग रोड डेपो"),
             "chowpatty": ("Chowpatty", "चौपाटी"), "malabar_hill": ("Hill Top", "हिल टॉप"),
             "kalbadevi_market": ("Kalbadevi", "काळबादेवी"), "haji_ali": ("Dargah Naka", "दर्गा नाका"),
             "fort_fountain": ("Fountain", "फाउंटन"), "grant_road": ("Bhuleshwar Road Stn", "भुलेश्वर रोड स्टेशन"),
             "waterfront_palace": ("Apollo Wharf", "अपोलो धक्का"), "tardeo": ("Tardeo", "ताडदेव"),
             "worli_seaface": ("Lehar Kinara", "लहर किनारा"), "worli_village": ("Jaal Wada", "जाळ वाडा"),
             "mills": ("Mill Gate", "मिल गेट"), "sea_curve": ("Sea Curve", "सी कर्व"),
             "market_hall": ("Market Hall", "मार्केट हॉल"), "marine_drive_mid": ("Queen's Curve", "क्वीन्स कर्व"),
             "girgaon_chawls": ("Girgaon", "गिरगाव"), "colaba_causeway": ("Causeway", "कॉजवे")}
NAME_A = [("Gulmohar", "गुलमोहर"), ("Nariyal", "नारियल"), ("Kesar", "केसर"), ("Chandan", "चंदन"), ("Mogra", "मोगरा"),
          ("Pipal", "पिंपळ"), ("Imli", "इमली"), ("Jamun", "जामुन"), ("Batata", "बटाटा"), ("Kanda", "कांदा"),
          ("Tamba", "तांबा"), ("Pital", "पितळ"), ("Kaagaz", "कागज"), ("Dhaga", "धागा"), ("Chakki", "चक्की"),
          ("Ghadi", "घडी"), ("Kabutar", "कबूतर"), ("Machhi", "मच्छी"), ("Sabzi", "सब्जी"), ("Bangdi", "बांगडी"),
          ("Kothi", "कोठी"), ("Hawa", "हवा"), ("Sagar", "सागर"), ("Lehar", "लहर"), ("Taara", "तारा"),
          ("Chand", "चांद"), ("Suraj", "सूरज"), ("Barkat", "बरकत"), ("Shanti", "शांती"), ("Anand", "आनंद"),
          ("Gaurav", "गौरव"), ("Navrang", "नवरंग"), ("Pathar", "पत्थर"), ("Kumhar", "कुम्हार"), ("Darzi", "दर्जी"),
          ("Lohar", "लोहार"), ("Supari", "सुपारी"), ("Elaichi", "इलायची"), ("Gulab", "गुलाब"), ("Kamal", "कमल")]
NAME_B = [("Chowk", "चौक"), ("Naka", "नाका"), ("Gully", "गल्ली"), ("Wadi", "वाडी"), ("Nagar", "नगर"),
          ("Bazaar", "बाजार"), ("Circle", "सर्कल"), ("Corner", "कॉर्नर"), ("Lane", "लेन"), ("Market", "मार्केट"),
          ("Building", "बिल्डिंग"), ("Galli", "गल्ली"), ("Mandir", "मंदिर"), ("Talao", "तलाव"), ("Baug", "बाग")]


def load_map():
    d = json.load(open(os.path.join(MAP, "map.json")))
    with open(os.path.join(MAP, "ground.bin"), "rb") as f:
        w, h = struct.unpack("<II", f.read(8))
        g = gzip.decompress(f.read())
    return d, (w, h, g, d["meta"]["ground_res"])


def ground_at(gr, x, z):
    w, h, g, res = gr
    gx, gz = int(x / res), int(z / res)
    if gx < 0 or gz < 0 or gx >= w or gz >= h:
        return CLASSES["sea"]
    return g[gz * w + gx]


def is_land(gr, x, z):
    return ground_at(gr, x, z) not in (CLASSES["sea"], CLASSES["water"])


def plen(pts):
    return sum(math.dist(a, b) for a, b in zip(pts, pts[1:]))


def dp_simplify(pts, eps):
    if len(pts) < 3:
        return list(pts)
    a, b = pts[0], pts[-1]
    ab = (b[0] - a[0], b[1] - a[1])
    L = math.hypot(*ab) or 1e-9
    best, bi = -1.0, 0
    for i in range(1, len(pts) - 1):
        p = pts[i]
        d = abs((p[0] - a[0]) * ab[1] - (p[1] - a[1]) * ab[0]) / L
        if d > best:
            best, bi = d, i
    if best <= eps:
        return [a, b]
    return dp_simplify(pts[:bi + 1], eps)[:-1] + dp_simplify(pts[bi:], eps)


def resample(pts, step):
    out = [pts[0]]
    carry = 0.0
    for a, b in zip(pts, pts[1:]):
        L = math.dist(a, b)
        t = step - carry
        while t <= L:
            out.append((a[0] + (b[0] - a[0]) * t / L, a[1] + (b[1] - a[1]) * t / L))
            t += step
        carry = L - (t - step)
    if math.dist(out[-1], pts[-1]) > 0.01:
        out.append(pts[-1])
    return out


def cumulative(pts):
    cum = [0.0]
    for a, b in zip(pts, pts[1:]):
        cum.append(cum[-1] + math.dist(a, b))
    return cum


def project_onto(pts, cum, p):
    """Distance along the polyline of the point nearest p, and that distance."""
    best = (1e18, 0.0)
    for k, (a, b) in enumerate(zip(pts, pts[1:])):
        ab = (b[0] - a[0], b[1] - a[1])
        L2 = ab[0] ** 2 + ab[1] ** 2 or 1e-9
        t = max(0.0, min(1.0, ((p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1]) / L2))
        c = (a[0] + ab[0] * t, a[1] + ab[1] * t)
        d = math.dist(c, p)
        if d < best[0]:
            best = (d, cum[k] + math.sqrt(L2) * t)
    return best[1], best[0]


def point_at(pts, cum, s):
    s = max(0.0, min(cum[-1], s))
    for k in range(len(pts) - 1):
        if cum[k + 1] >= s:
            L = cum[k + 1] - cum[k] or 1e-9
            t = (s - cum[k]) / L
            a, b = pts[k], pts[k + 1]
            return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
    a, b = pts[-2], pts[-1]
    L = math.dist(a, b) or 1e-9
    return pts[-1], ((b[0] - a[0]) / L, (b[1] - a[1]) / L)


def seg_intersect(p, p2, q, q2):
    r = (p2[0] - p[0], p2[1] - p[1])
    s = (q2[0] - q[0], q2[1] - q[1])
    den = r[0] * s[1] - r[1] * s[0]
    if abs(den) < 1e-9:
        return None
    qp = (q[0] - p[0], q[1] - p[1])
    t = (qp[0] * s[1] - qp[1] * s[0]) / den
    u = (qp[0] * r[1] - qp[1] * r[0]) / den
    if 0 <= t <= 1 and 0 <= u <= 1:
        return t, u
    return None


# ------------------------------------------------------------------ rail lines

class RailGraph:
    def __init__(self, rail):
        self.pts = []
        self.adj = {}
        self._grid = {}
        for r in rail:
            prev = None
            for p in r:
                i = self._add(tuple(p))
                if prev is not None and prev != i:
                    w = math.dist(self.pts[prev], self.pts[i])
                    self.adj[prev].append((i, w))
                    self.adj[i].append((prev, w))
                prev = i
        # hop between parallel tracks and broken ways, at a cost
        n = len(self.pts)
        for i in range(n):
            for j in self._near(self.pts[i], 25.0):
                if j > i:
                    d = math.dist(self.pts[i], self.pts[j])
                    self.adj[i].append((j, d * 2 + 2))
                    self.adj[j].append((i, d * 2 + 2))

    def _key(self, p):
        return (int(p[0] // 25), int(p[1] // 25))

    def _near(self, p, r):
        kx, kz = self._key(p)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in self._grid.get((kx + dx, kz + dz), []):
                    if math.dist(self.pts[j], p) < r:
                        yield j

    def _add(self, p):
        for j in self._near(p, 3.0):
            return j
        self.pts.append(p)
        i = len(self.pts) - 1
        self.adj[i] = []
        self._grid.setdefault(self._key(p), []).append(i)
        return i

    def nearest(self, p):
        return min(range(len(self.pts)), key=lambda i: math.dist(self.pts[i], p))

    def dijkstra(self, a, targets=None):
        dist = {a: 0.0}
        prev = {}
        h = [(0.0, a)]
        while h:
            d, n = heapq.heappop(h)
            if d > dist[n]:
                continue
            if targets is not None and n in targets:
                break
            for m, w in self.adj[n]:
                if d + w < dist.get(m, 1e18):
                    dist[m] = d + w
                    prev[m] = n
                    heapq.heappush(h, (d + w, m))
        return dist, prev

    def path(self, a, b):
        dist, prev = self.dijkstra(a, {b})
        if b not in dist:
            return None
        out = [b]
        while out[-1] != a:
            out.append(prev[out[-1]])
        return [self.pts[i] for i in reversed(out)]


def smooth_line(pts):
    dense = resample(pts, 2.0)
    k = int(SMOOTH_WIN / 2.0)
    out = []
    for i in range(len(dense)):
        lo, hi = max(0, i - k), min(len(dense), i + k + 1)
        # shrink the window at the ends so the ends stay put
        r = min(i - lo, hi - 1 - i)
        lo, hi = i - r, i + r + 1
        xs = [p[0] for p in dense[lo:hi]]
        zs = [p[1] for p in dense[lo:hi]]
        out.append((sum(xs) / len(xs), sum(zs) / len(zs)))
    return dp_simplify(out, 0.08)


def build_lines(d, gr, roads):
    graph = RailGraph(d["rail"])
    st_pos = {s["real"]: tuple(s["pos"]) for s in d["stations"]}
    lines = []
    for spec in LINES:
        names = [s[0] for s in spec["stations"]]
        raw = []
        for a, b in zip(names, names[1:]):
            seg = graph.path(graph.nearest(st_pos[a]), graph.nearest(st_pos[b]))
            raw += seg if not raw else seg[1:]
        # run on past the last station to the north edge of the map (trains come from off-map)
        last = graph.nearest(st_pos[names[-1]])
        dist, prev = graph.dijkstra(last)
        lx = st_pos[names[-1]][0]
        cands = [n for n in dist if abs(graph.pts[n][0] - lx) < 450 and dist[n] < 1500 and graph.pts[n][1] < st_pos[names[-1]][1]]
        tail_end = min(cands, key=lambda n: graph.pts[n][1]) if cands else last
        tail = [tail_end]
        while tail[-1] != last:
            tail.append(prev[tail[-1]])
        tail = [graph.pts[i] for i in reversed(tail)]   # last -> edge
        raw += tail[1:]
        # and a short run-out past the southern terminus (buffer stops)
        pts = smooth_line(raw)
        if pts[-1][1] > 4.0:
            # extend straight north off the map so trains enter out of sight
            a, b = pts[-2], pts[-1]
            L = math.dist(a, b) or 1.0
            ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
            ext = (b[1] + 60.0) / max(0.2, -uz) if uz < 0 else 80.0
            pts.append((b[0] + ux * ext, b[1] + uz * ext))
        cum = cumulative(pts)
        stations = []
        for real, name, name_hi in spec["stations"]:
            s, off = project_onto(pts, cum, st_pos[real])
            stations.append({"id": name.lower().replace(" ", "_").replace("'", ""), "name": name, "name_hi": name_hi,
                             "s": round(s, 1)})
        # keep the platform on the line: terminus platforms start a little in
        half = PLATFORM_LEN * 0.5
        stations[0]["s"] = round(max(stations[0]["s"], half + 12.0), 1)
        for st in stations[1:]:
            st["s"] = round(min(max(st["s"], half + 12.0), cum[-1] - half - 12.0), 1)
        crossings = level_crossings(pts, cum, roads)
        # nudge platforms off level crossings
        for st in stations:
            for _ in range(12):
                hit = [c for c in crossings if abs(c["s"] - st["s"]) < half + c["half"] + 3.0]
                if not hit:
                    break
                c = hit[0]
                push = (half + c["half"] + 4.0) - abs(c["s"] - st["s"])
                st["s"] = round(st["s"] + (push if st["s"] >= c["s"] else -push), 1)
        crossings = [c for c in crossings if not any(abs(c["s"] - st["s"]) < half + c["half"] for st in stations)]
        lines.append({"id": spec["id"], "name": spec["name"], "name_hi": spec["name_hi"], "color": spec["color"],
                      "phase": spec["phase"], "pts": [[round(p[0], 2), round(p[1], 2)] for p in pts],
                      "length": round(cum[-1], 1), "stations": stations, "crossings": crossings})
        print(spec["id"], "length %.0f" % cum[-1], "stations", [(s["name"], s["s"]) for s in stations],
              "crossings", len(crossings), file=sys.stderr)
    # a line that shares track with an earlier one (the Dock Line runs on the
    # Mill Line out of the Terminus): note where it leaves, so only one bed is drawn
    for i, ln in enumerate(lines):
        ln["shared_until"] = 0.0
        for other in lines[:i]:
            opts = other["pts"]
            ocum = cumulative(opts)
            pts = ln["pts"]
            cum = cumulative(pts)
            s = 0.0
            while s < cum[-1]:
                p, _ = point_at(pts, cum, s)
                _, off = project_onto(opts, ocum, p)
                if off > 6.0:
                    break
                s += 5.0
            if s > 20.0:
                ln["shared_until"] = round(s, 1)
                ln["shared_with"] = other["id"]
                # stations on the shared stretch are the other line's
                for st in ln["stations"]:
                    if st["s"] < s:
                        o = next((x for x in other["stations"] if x["id"] == st["id"]), None)
                        if o:
                            p, _ = point_at(opts, ocum, o["s"])
                            st["s"] = round(project_onto(pts, cum, p)[0], 1)
                            st["shared"] = other["id"]
    return lines


def level_crossings(pts, cum, roads):
    out = []
    for e in roads:
        if RANK.get(e["cls"], 3) > 4:
            continue
        rp = e["pts"]
        for k, (a, b) in enumerate(zip(pts, pts[1:])):
            for q, q2 in zip(rp, rp[1:]):
                hit = seg_intersect(a, b, q, q2)
                if hit is None:
                    continue
                t, _ = hit
                s = cum[k] + math.dist(a, b) * t
                da = ((b[0] - a[0]) / (math.dist(a, b) or 1), (b[1] - a[1]) / (math.dist(a, b) or 1))
                L2 = math.dist(q, q2) or 1
                dq = ((q2[0] - q[0]) / L2, (q2[1] - q[1]) / L2)
                sin = abs(da[0] * dq[1] - da[1] * dq[0])
                half = (e["w"] * 0.5 + FOOT) / max(sin, 0.35)
                if not any(abs(c["s"] - s) < 4.0 for c in out):
                    out.append({"s": round(s, 1), "half": round(half, 1), "w": e["w"]})
    out.sort(key=lambda c: c["s"])
    return out


# ------------------------------------------------------------------ roads (mirror of MapData)

class Roads:
    def __init__(self, d):
        self.pos = [tuple(n) for n in d["nodes"]]
        self.edges = d["edges"]
        self.out = [[] for _ in self.pos]
        self.touch = [[] for _ in self.pos]
        self.cum = []
        for i, e in enumerate(self.edges):
            e["rank"] = RANK.get(e["cls"], 3)
            self.cum.append(cumulative(e["pts"]))
            self.out[e["a"]].append((i, 1))
            if not e["oneway"]:
                self.out[e["b"]].append((i, -1))
            self.touch[e["a"]].append(i)
            self.touch[e["b"]].append(i)
            xs, zs = [p[0] for p in e["pts"]], [p[1] for p in e["pts"]]
            e["x0"], e["x1"], e["z0"], e["z1"] = min(xs), max(xs), min(zs), max(zs)

    def length(self, e):
        return self.cum[e][-1]

    def node_radius(self, n):
        return max(self.edges[e]["w"] * 0.5 for e in self.touch[n])

    def degree(self, n):
        return len(self.touch[n])

    def frame(self, e, s):
        return point_at(self.edges[e]["pts"], self.cum[e], s)

    def off_road(self, p, f, margin=0.6):
        """Room for a shelter at p, along unit direction f: no carriageway under it."""
        for k in (-2.6, 0.0, 2.6):
            q = (p[0] + f[0] * k, p[1] + f[1] * k)
            for ed in self.edges:
                lim = ed["w"] * 0.5 + margin
                if not (ed["x0"] - lim <= q[0] <= ed["x1"] + lim and ed["z0"] - lim <= q[1] <= ed["z1"] + lim):
                    continue
                for a, b in zip(ed["pts"], ed["pts"][1:]):
                    dx, dz = b[0] - a[0], b[1] - a[1]
                    t = max(0.0, min(1.0, ((q[0] - a[0]) * dx + (q[1] - a[1]) * dz) / (dx * dx + dz * dz or 1.0)))
                    if math.dist(q, (a[0] + dx * t, a[1] + dz * t)) < lim:
                        return False
        return True

    def lanes(self, e):
        ed = self.edges[e]
        return ed.get("lanes_way", ed["lanes"] * (2 if ed["oneway"] else 1))

    def lane_w(self, e):
        ed = self.edges[e]
        half = ed["w"] * 0.5
        return (ed["w"] if ed["oneway"] else half) / self.lanes(e)

    def lane_point(self, e, d, lane, s):
        """MapData.lane_point: lanes keep left of the travel direction."""
        p, f = self.frame(e, s)
        f = (f[0] * d, f[1] * d)
        left = (f[1], -f[0])
        half = self.edges[e]["w"] * 0.5
        lw = self.lane_w(e)
        off = half - lw * (min(lane, self.lanes(e) - 1) + 0.5)
        return (p[0] + left[0] * off, p[1] + left[1] * off), f, left

    def nodes_near(self, p, max_rank=2, count=12):
        """Road nodes on a bus-wide road (rank <= max_rank), nearest first."""
        found = []
        for n, q in enumerate(self.pos):
            if not any(self.edges[e]["rank"] <= max_rank and self.edges[e]["w"] >= 7.0 for e in self.touch[n]):
                continue
            found.append((math.dist(p, q), n))
        found.sort()
        return [n for _, n in found[:count]]

    def route(self, a, b, gr, min_w=7.0):
        goal = self.pos[b]
        g = {a: 0.0}
        came = {}
        h = [(math.dist(self.pos[a], goal), a)]
        while h:
            _, n = heapq.heappop(h)
            if n == b:
                break
            for e, d in self.out[n]:
                ed = self.edges[e]
                if ed["rank"] > 3 or ed["w"] < min_w:
                    continue
                m = ed["b"] if d > 0 else ed["a"]
                mid, _ = self.frame(e, self.length(e) * 0.5)
                if not is_land(gr, *mid):
                    continue
                gm = g[n] + self.length(e) * RANK_COST[ed["rank"]] + 6.0
                if gm < g.get(m, 1e18):
                    g[m] = gm
                    came[m] = (e, d)
                    heapq.heappush(h, (gm + math.dist(self.pos[m], goal), m))
        if b not in came:
            return None
        steps = []
        n = b
        while n != a:
            e, d = came[n]
            steps.append((e, d))
            n = self.edges[e]["a"] if d > 0 else self.edges[e]["b"]
        return list(reversed(steps))


def bezier(p0, pc, p1, n):
    out = []
    for i in range(1, n + 1):
        t = i / n
        a = (p0[0] + (pc[0] - p0[0]) * t, p0[1] + (pc[1] - p0[1]) * t)
        b = (pc[0] + (p1[0] - pc[0]) * t, pc[1] + (p1[1] - pc[1]) * t)
        out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def corner(p0, f1, p1, f2):
    den = f1[0] * f2[1] - f1[1] * f2[0]
    if abs(den) > 0.15:
        dx, dz = p1[0] - p0[0], p1[1] - p0[1]
        tt = (dx * f2[1] - dz * f2[0]) / den
        tt = max(0.0, min(30.0, tt))
        return (p0[0] + f1[0] * tt, p0[1] + f1[1] * tt)
    return ((p0[0] + p1[0]) * 0.5, (p0[1] + p1[1]) * 0.5)


def lane_path(R, steps):
    """Kerb-lane polyline along the steps, with curved turns like RoadTraffic.
    Also returns the straight runs [(s0, s1, edge, dir, edge_s0)] usable for stops."""
    pts = []
    runs = []
    prev_f = None
    for i, (e, d) in enumerate(steps):
        L = R.length(e)
        na, nb = (R.edges[e]["a"], R.edges[e]["b"]) if d > 0 else (R.edges[e]["b"], R.edges[e]["a"])
        sa = R.node_radius(na) + SETBACK if R.degree(na) > 1 and i > 0 else 0.0
        sb = R.node_radius(nb) + SETBACK if R.degree(nb) > 1 and i < len(steps) - 1 else 0.0
        sa = min(sa, L * 0.5)
        sb = min(sb, L * 0.5)
        lo, hi = sa, L - sb
        if hi < lo:
            lo = hi = L * 0.5
        # edge distances (a->b) for the run in travel order
        ss = [lo, hi] if d > 0 else [L - lo, L - hi]
        inner = [c for c in R.cum[e] if min(ss) + 0.05 < c < max(ss) - 0.05]
        inner = inner if d > 0 else list(reversed(inner))
        seq = [ss[0]] + inner + [ss[1]]
        p_start, f_start, _ = R.lane_point(e, d, 0, seq[0])
        if pts and prev_f is not None:
            pc = corner(pts[-1], prev_f, p_start, f_start)
            n = max(3, int((math.dist(pts[-1], pc) + math.dist(pc, p_start)) / 2.5))
            pts += bezier(pts[-1], pc, p_start, n)[:-1]
        run_start = plen(pts) if pts else 0.0
        for k, s in enumerate(seq):
            p, f, _ = R.lane_point(e, d, 0, s)
            if pts and math.dist(pts[-1], p) < 0.05:
                continue
            pts.append(p)
        prev_f = R.lane_point(e, d, 0, seq[-1])[1]
        runs.append((run_start, plen(pts), e, d, seq[0]))
    return pts, runs


def build_routes(d, gr, R):
    rng = random.Random(7)
    names = [(a[0] + " " + b[0], a[1] + " " + b[1]) for a in NAME_A for b in NAME_B]
    rng.shuffle(names)
    used_names = set()
    stops = []
    routes = []

    def anchor(a):
        return tuple(d["anchors"][a]) if isinstance(a, str) else tuple(a)

    def stop_name(p, term):
        if term in TERMINALS:
            return TERMINALS[term]
        # near a station: name it after the station
        for ln in LINES_OUT:
            cum = cumulative(ln["pts"])
            for st in ln["stations"]:
                q, _ = point_at(ln["pts"], cum, st["s"])
                if math.dist(q, p) < 90.0:
                    nm = (st["name"] + " Stn", st["name_hi"] + " स्टेशन")
                    if nm not in used_names:
                        used_names.add(nm)
                        return nm
        while names:
            nm = names.pop()
            if nm not in used_names:
                used_names.add(nm)
                return nm
        return ("Stop %d" % len(stops), "स्टॉप %d" % len(stops))

    def find_or_add(p, face, along, term, route_no):
        for i, st in enumerate(stops):
            if math.dist(st["pos"], p) < STOP_MERGE and st["along"][0] * along[0] + st["along"][1] * along[1] > 0.7:
                if route_no not in st["routes"]:
                    st["routes"].append(route_no)
                return i
        nm = stop_name(p, term)
        stops.append({"id": "stop_%d" % len(stops), "name": nm[0], "name_hi": nm[1], "pos": p, "face": face,
                      "along": along, "routes": [route_no]})
        return len(stops) - 1

    for number, a, b, color in ROUTES:
        out = back = None
        for min_w in (7.0, 6.0):
            for na in R.nodes_near(anchor(a), count=8):
                for nb in R.nodes_near(anchor(b), count=8):
                    out = R.route(na, nb, gr, min_w)
                    back = R.route(nb, na, gr, min_w) if out else None
                    if out and back:
                        break
                if out and back:
                    break
            if out and back:
                break
        if not out or not back:
            print("route", number, "has no path", file=sys.stderr)
            continue
        steps = out + back
        pts, runs = lane_path(R, steps)
        # close the loop: curve from the end back to the start
        p0 = pts[-1]
        f1 = (pts[-1][0] - pts[-2][0], pts[-1][1] - pts[-2][1])
        f1 = (f1[0] / (math.hypot(*f1) or 1), f1[1] / (math.hypot(*f1) or 1))
        f2 = (pts[1][0] - pts[0][0], pts[1][1] - pts[0][1])
        f2 = (f2[0] / (math.hypot(*f2) or 1), f2[1] / (math.hypot(*f2) or 1))
        pc = corner(p0, f1, pts[0], f2)
        pts += bezier(p0, pc, pts[0], 6)[:-1]
        pts.append(pts[0])              # closed: the last point is the first
        cum = cumulative(pts)
        half_s = runs[len(out) - 1][1]       # the far terminal is reached here
        stop_list = []
        last_stop = -1e9
        for (r0, r1, e, dd, es0) in runs:
            if r1 - r0 < 30.0:
                continue
            s = max(r0 + 14.0, last_stop + STOP_MIN)
            while s < r1 - 14.0:
                terminal = None
                if not stop_list:
                    terminal = a
                elif abs(s - half_s) < 1.0:
                    terminal = b
                if s - last_stop >= STOP_EVERY or terminal:
                    p, f = point_at(pts, cum, s)
                    left = (f[1], -f[0])
                    lw = R.lane_w(e)
                    off = lw * 0.5 + FOOT * 0.5
                    shelter = (p[0] + left[0] * off, p[1] + left[1] * off)
                    if R.off_road(shelter, f) and is_land(gr, *shelter) and ground_at(gr, *shelter) != CLASSES["rail"]:
                        i = find_or_add((round(shelter[0], 2), round(shelter[1], 2)),
                                        [round(-left[0], 3), round(-left[1], 3)], [round(f[0], 3), round(f[1], 3)],
                                        terminal, number)
                        stop_list.append([i, round(s, 1)])
                        last_stop = s
                        s += STOP_EVERY
                        continue
                s += 10.0
            # the far terminal: make sure a stop lands near the turnaround
            if abs(r1 - half_s) < 1.0 and abs(last_stop - half_s) > 60.0 and r1 - r0 > 20.0:
                s = r1 - 10.0
                p, f = point_at(pts, cum, s)
                left = (f[1], -f[0])
                off = R.lane_w(e) * 0.5 + FOOT * 0.5
                shelter = (p[0] + left[0] * off, p[1] + left[1] * off)
                if R.off_road(shelter, f) and is_land(gr, *shelter):
                    i = find_or_add((round(shelter[0], 2), round(shelter[1], 2)), [round(-left[0], 3), round(-left[1], 3)],
                                    [round(f[0], 3), round(f[1], 3)], b, number)
                    stop_list.append([i, round(s, 1)])
                    last_stop = s
        # project each shared stop back onto this route so the bus halts beside it
        for st in stop_list:
            st[1] = round(project_onto(pts, cum, stops[st[0]]["pos"])[0], 1)
        stop_list.sort(key=lambda x: x[1])
        dedup = []
        for st in stop_list:
            if dedup and (dedup[-1][0] == st[0] or st[1] - dedup[-1][1] < 40.0):
                continue
            dedup.append(st)
        term_names = (TERMINALS.get(a, ("?", "?")), TERMINALS.get(b, ("?", "?")))
        routes.append({"id": "r" + number, "number": number, "color": color,
                       "from": term_names[0][0], "from_hi": term_names[0][1], "to": term_names[1][0], "to_hi": term_names[1][1],
                       "pts": [[round(p[0], 2), round(p[1], 2)] for p in dp_simplify(pts[:-1], 0.05) + [pts[0]]],
                       "length": round(cum[-1], 1), "turn_s": round(half_s, 1), "stops": dedup})
        print("route", number, "loop %.0f m" % cum[-1], "stops", len(dedup), file=sys.stderr)
    for st in stops:
        st["pos"] = [st["pos"][0], st["pos"][1]]
    return routes, stops


LINES_OUT = []


def main():
    d, gr = load_map()
    R = Roads(d)
    lines = build_lines(d, gr, d["edges"])
    LINES_OUT.extend(lines)
    routes, stops = build_routes(d, gr, R)
    os.makedirs(OUT, exist_ok=True)
    out = {"meta": {"source": "tools/transit/build_transit.py", "operator": "SBT", "operator_name": "Saat Bet Transport",
                    "attribution": "Map data (c) OpenStreetMap contributors, ODbL 1.0"},
           "lines": lines, "routes": routes, "stops": stops}
    with open(os.path.join(OUT, "transit.json"), "w") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("stops", len(stops), "routes", len(routes), "lines", len(lines), file=sys.stderr)


if __name__ == "__main__":
    main()
