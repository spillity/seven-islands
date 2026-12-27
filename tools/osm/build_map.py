#!/usr/bin/env python3
"""Builds the game's South Bombay map from the OpenStreetMap extract.

Reads data/osm/{roads,features}[_<part>].json[.gz] and writes:
  data/map/map.json    road graph, rail, stations and place anchors (game metres)
  data/map/ground.bin  ground classes at GROUND_RES m per pixel (see CLASSES):
                       u32 width, u32 height, then gzip of width*height bytes
  data/map/minimap.png small colour map for the HUD

The city is compressed: every position is scaled by SCALE about the map
origin, so distances and block sizes shrink but roads keep real widths. Minor
streets are thinned so a compressed block still has room for buildings, and
junctions closer than MERGE_R are merged. North is -Z, east is +X.

Map data (c) OpenStreetMap contributors, ODbL 1.0. See data/osm/LICENSE.txt.
Usage: python3 tools/osm/build_map.py
"""
import glob
import gzip
import json
import math
import os
import sys
from collections import defaultdict

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OSM = os.path.join(ROOT, "data", "osm")
OUT = os.path.join(ROOT, "data", "map")

SCALE = 0.5                 # game metres per real metre
LAT0, LON0 = 18.94, 72.83   # projection centre
CROP = (18.893, 72.800, 19.02694, 72.860)  # south, west, north, east. The game's z
                            # counts from the north edge: 18.998 moved every z by 1600
MARGIN = 150.0              # game metres of sea around the crop
GROUND_RES = 2.0            # game metres per ground pixel
MERGE_R = 7.0               # junctions closer than this merge
THIN_R = 17.0               # a minor street this close to a kept road is a duplicate

CLASSES = {"sea": 0, "land": 1, "sand": 2, "grass": 3, "rail": 4, "water": 5, "pitch": 6, "road": 7, "walk": 8, "prom": 9}
FOOT = 2.6                  # footpath width each side of a road
# story districts by latitude band, north to south (month the district opens)
DISTRICTS = [("mill", 9, 18.968, 90.0), ("girgaon", 6, 18.942, 18.968), ("fort", 7, 18.925, 18.942), ("colaba", 8, 0.0, 18.925)]
STYLES = ["chawl", "art_deco", "colonial", "shop_house", "mill", "tower", "timber", "office", "apartment", "cottage",
          "theatre", "twin_towers", "cottage_lane", "chawl_block", "koli_house", "sea_fort", "ribbed_tower", "plaster_chawl"]
AREAS = os.path.join(ROOT, "data", "map", "areas.json")   # what each area looks like
AREA_RES = 20.0             # game metres per area grid square

# road classes: game width (kerb to kerb), lanes per direction, rank
ROAD = {
    "trunk": (16.0, 2, 0), "primary": (14.0, 2, 0), "secondary": (11.0, 1, 1),
    "tertiary": (9.0, 1, 2), "unclassified": (7.5, 1, 3), "residential": (7.0, 1, 3),
    "living_street": (5.5, 1, 4), "trunk_link": (8.0, 1, 1), "primary_link": (8.0, 1, 1),
    "secondary_link": (7.5, 1, 2), "tertiary_link": (7.0, 1, 3),
}
# one side of a dual carriageway: width and lanes (all the same way). Half the
# real gap is left between the two sides, so full-width sides would overlap.
DUAL = {"trunk": (10.2, 3), "primary": (9.6, 3), "secondary": (7.2, 2), "tertiary": (6.4, 2)}
MEDIAN = 1.4                # clear ground kept between the two sides
SPLIT_GAP = 0.8             # and between any two other roads side by side
RAIL_BRIDGE_MAX = 400.0     # real metres: a longer bridge is a flyover and stays out
MINOR = 3   # rank from which streets get thinned

# Real places -> game anchor ids (game names live in MapLayout; these are only positions)
ANCHORS = {
    "chowpatty": (18.9547, 72.8143),        # beach
    "marine_drive_mid": (18.9440, 72.8232),
    "nariman_point": (18.9256, 72.8230),
    "sea_curve": (18.9488, 72.8195),
    "girgaon_chawls": (18.9545, 72.8195),
    "girgaon_maidan": (18.9530, 72.8215),
    "kalbadevi_market": (18.9500, 72.8300),
    "market_hall": (18.9473, 72.8343),       # Crawford Market
    "the_terminus": (18.9400, 72.8355),      # CSMT
    "fort_fountain": (18.9322, 72.8313),     # Flora Fountain
    "oval_maidan": (18.9295, 72.8280),
    "azad_maidan": (18.9388, 72.8318),
    "colaba_causeway": (18.9160, 72.8290),
    "waterfront_palace": (18.9217, 72.8332), # Taj / Gateway
    "colaba_tip": (18.9010, 72.8120),
    "grant_road": (18.9630, 72.8170),
    "tardeo": (18.9700, 72.8130),
    "racecourse": (18.9825, 72.8195),
    "haji_ali": (18.9827, 72.8089),
    "byculla": (18.9770, 72.8330),
    "mills": (18.9950, 72.8290),             # Lower Parel mills
    "malabar_hill": (18.9530, 72.8030),
    "worli_seaface": (19.0060, 72.8155),
    "worli_village": (19.0205, 72.8168),
}


def project(lat, lon):
    x = (lon - LON0) * math.cos(math.radians(LAT0)) * 111320.0
    z = -(lat - LAT0) * 110574.0
    return x * SCALE, z * SCALE


def load_osm(name):
    """data/osm/<name>.json plus any later download <name>_<part>.json.gz.
    A way in both is taken from the later one."""
    els = {}
    for el in json.load(open(os.path.join(OSM, name + ".json")))["elements"]:
        els[(el["type"], el["id"])] = el
    for path in sorted(glob.glob(os.path.join(OSM, name + "_*.json.gz"))):
        with gzip.open(path, "rt", encoding="utf-8") as f:
            for el in json.load(f)["elements"]:
                els[(el["type"], el["id"])] = el
    return list(els.values())


def main():
    roads = load_osm("roads")
    feats = load_osm("features")
    s, w, n, e = CROP
    x0, z0 = project(n, w)
    x1, z1 = project(s, e)
    off = (-x0 + MARGIN, -z0 + MARGIN)
    size = (x1 - x0 + 2 * MARGIN, z1 - z0 + 2 * MARGIN)

    def P(pt):
        x, z = project(pt["lat"], pt["lon"])
        return (x + off[0], z + off[1])

    def in_crop(pt):
        return s <= pt["lat"] <= n and w <= pt["lon"] <= e

    # ------------------------------------------------------------- roads
    ways = []
    crossings = crossing_bridges(roads, feats)
    for el in roads:
        t = el.get("tags", {})
        hw = t.get("highway")
        if hw not in ROAD:
            continue
        if is_bridge(t) and el["id"] not in crossings:
            continue            # flyovers: no ramps yet
        if t.get("tunnel") == "yes" or t.get("layer", "0").startswith("-"):
            continue
        geom = el["geometry"]
        if not any(in_crop(p) for p in geom):
            continue
        keys = [(round(p["lat"], 7), round(p["lon"], 7)) for p in geom]
        pts = [P(p) for p in geom]
        ways.append({"bridge": is_bridge(t), "street": t.get("name", ""), "cls": hw, "rank": ROAD[hw][2], "keys": keys, "pts": pts,
                     "oneway": t.get("oneway") in ("yes", "1", "-1"), "rev": t.get("oneway") == "-1",
                     "len": sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))})
    print("road ways in crop:", len(ways), file=sys.stderr)

    # thin minor streets: longest first, drop one that mostly runs within
    # THIN_R of roads already kept
    cell = 10.0
    occ = defaultdict(list)

    def add_occ(pts):
        for a, b in zip(pts, pts[1:]):
            L = math.dist(a, b)
            for k in range(int(L / 4.0) + 1):
                t = k * 4.0 / L if L > 0 else 0
                p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                occ[(int(p[0] // cell), int(p[1] // cell))].append(p)

    def near_kept(p):
        cx, cz = int(p[0] // cell), int(p[1] // cell)
        r = int(THIN_R // cell) + 1
        for dx in range(-r, r + 1):
            for dz in range(-r, r + 1):
                for q in occ.get((cx + dx, cz + dz), ()):
                    if (q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2 < THIN_R * THIN_R:
                        return True
        return False

    def interior_samples(pts, skip=12.0):
        total = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
        out, acc = [], 0.0
        for a, b in zip(pts, pts[1:]):
            L = math.dist(a, b)
            k = 0
            while k * 3.0 < L:
                d = acc + k * 3.0
                if skip < d < total - skip:
                    t = k * 3.0 / L
                    out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
                k += 1
            acc += L
        return out

    kept = []
    major = [wy for wy in ways if wy["rank"] < MINOR or wy["bridge"]]
    minor = sorted([wy for wy in ways if wy["rank"] >= MINOR and not wy["bridge"]], key=lambda wy: -wy["len"])
    for wy in major:
        kept.append(wy)
        add_occ(wy["pts"])
    dropped = 0
    for wy in minor:
        samp = interior_samples(wy["pts"])
        if wy["len"] < 14.0:
            dropped += 1
            continue
        if samp:
            near = sum(1 for p in samp if near_kept(p))
            if near / len(samp) > 0.35:
                dropped += 1
                continue
        kept.append(wy)
        add_occ(wy["pts"])
    print("kept", len(kept), "dropped", dropped, file=sys.stderr)

    # graph: split at shared OSM nodes
    use = defaultdict(int)
    for wy in kept:
        for i, k in enumerate(wy["keys"]):
            use[k] += 2 if i in (0, len(wy["keys"]) - 1) else 1
    node_id = {}
    nodes = []

    def nid(k, p):
        if k not in node_id:
            node_id[k] = len(nodes)
            nodes.append(list(p))
        return node_id[k]

    edges = []
    for wy in kept:
        keys, pts = wy["keys"], wy["pts"]
        if wy["rev"]:
            keys, pts = keys[::-1], pts[::-1]
        start = 0
        for i in range(1, len(keys)):
            if i == len(keys) - 1 or use[keys[i]] >= 2:
                a = nid(keys[start], pts[start])
                b = nid(keys[i], pts[i])
                if a != b:
                    edges.append({"a": a, "b": b, "pts": [list(p) for p in pts[start:i + 1]],
                                  "cls": wy["cls"], "oneway": wy["oneway"], "bridge": wy["bridge"], "street": wy["street"]})
                start = i
    join_bridges(nodes, edges)

    # merge close junctions (union-find) so compressed crossings don't overlap
    parent = list(range(len(nodes)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    grid = defaultdict(list)
    for i, p in enumerate(nodes):
        grid[(int(p[0] // MERGE_R), int(p[1] // MERGE_R))].append(i)
    deg = defaultdict(int)
    for ed in edges:
        deg[ed["a"]] += 1
        deg[ed["b"]] += 1
    for i, p in enumerate(nodes):
        cx, cz = int(p[0] // MERGE_R), int(p[1] // MERGE_R)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in grid.get((cx + dx, cz + dz), ()):
                    if j > i and math.dist(p, nodes[j]) < MERGE_R:
                        parent[find(j)] = find(i)
    groups = defaultdict(list)
    for i in range(len(nodes)):
        groups[find(i)].append(i)
    newpos = {}
    for r, members in groups.items():
        xs = [nodes[m][0] for m in members]
        zs = [nodes[m][1] for m in members]
        newpos[r] = [sum(xs) / len(xs), sum(zs) / len(zs)]
    merged = []
    seen = set()
    for ed in edges:
        a, b = find(ed["a"]), find(ed["b"])
        if a == b:
            continue
        pts = ed["pts"]
        pts[0] = newpos[a]
        pts[-1] = newpos[b]
        key = (min(a, b), max(a, b), round(sum(p[0] for p in pts) / len(pts)))
        if key in seen:
            continue
        seen.add(key)
        merged.append(dict(ed, a=a, b=b, pts=pts))
    # contract degree-2 nodes into one polyline (same class and direction)
    adj = defaultdict(list)
    for i, ed in enumerate(merged):
        adj[ed["a"]].append(i)
        adj[ed["b"]].append(i)
    alive = [True] * len(merged)
    for nd, es in list(adj.items()):
        es = [i for i in es if alive[i]]
        if len(es) != 2:
            continue
        i, j = es
        A, B = merged[i], merged[j]
        if A["cls"] != B["cls"] or A["oneway"] != B["oneway"] or i == j:
            continue
        # orient A ending at nd and B starting at nd
        if A["b"] != nd:
            if A["oneway"]:
                continue
            A["a"], A["b"], A["pts"] = A["b"], A["a"], A["pts"][::-1]
        if B["a"] != nd:
            if B["oneway"]:
                continue
            B["a"], B["b"], B["pts"] = B["b"], B["a"], B["pts"][::-1]
        if A["a"] == B["b"]:
            continue
        A["pts"] = A["pts"] + B["pts"][1:]
        A["street"] = A["street"] or B["street"]
        A["b"] = B["b"]
        alive[j] = False
        adj[B["b"]] = [i if x == j else x for x in adj[B["b"]]]
        adj[nd] = []
    final = [ed for k, ed in enumerate(merged) if alive[k]]

    # drop tiny dead-end stubs
    for _ in range(2):
        deg = defaultdict(int)
        for ed in final:
            deg[ed["a"]] += 1
            deg[ed["b"]] += 1
        final = [ed for ed in final if not ((deg[ed["a"]] == 1 or deg[ed["b"]] == 1) and plen(ed["pts"]) < 18.0)]

    used = sorted({ed["a"] for ed in final} | {ed["b"] for ed in final})
    remap = {old: k for k, old in enumerate(used)}
    out_nodes = [[round(c, 2) for c in newpos[old]] for old in used]
    out_edges = []
    streets = {}        # one number per real street, so its look runs on past each junction
    for ed in final:
        # keep the real curve: light simplification, then round every bend
        # (Chaikin corner cutting, ends fixed) so a curve is a curve and not
        # three straight roads stitched together
        pts = dp_simplify(smooth(dp_simplify(ed["pts"], 0.3), 3), 0.06)
        wdt, lanes, rank = ROAD[ed["cls"]]
        st = streets.setdefault(ed["street"], len(streets)) if ed["street"] else -1
        out_edges.append({"st": st, "a": remap[ed["a"]], "b": remap[ed["b"]], "cls": ed["cls"], "w": wdt,
                          "lanes": lanes, "oneway": ed["oneway"],
                          "pts": [[round(p[0], 2), round(p[1], 2)] for p in pts]})
    part_roads(out_nodes, out_edges)
    print("graph nodes", len(out_nodes), "edges", len(out_edges),
          "km", round(sum(plen(e["pts"]) for e in out_edges) / 1000, 1), file=sys.stderr)

    # ------------------------------------------------------------- ground
    W = int(math.ceil(size[0] / GROUND_RES))
    H = int(math.ceil(size[1] / GROUND_RES))
    img = Image.new("L", (W, H), CLASSES["land"])
    dr = ImageDraw.Draw(img)

    def pix(p):
        return (p[0] / GROUND_RES, p[1] / GROUND_RES)

    BARRIER = 200
    coast = [el for el in feats if el["type"] == "way" and el.get("tags", {}).get("natural") == "coastline"]
    for el in coast:
        pts = [pix(P(p)) for p in el["geometry"]]
        dr.line(pts, fill=BARRIER, width=2)
    # the crop's own edge is a barrier too: past it is margin sea, filled later
    c0 = pix((MARGIN, MARGIN))
    c1 = pix((size[0] - MARGIN, size[1] - MARGIN))
    dr.rectangle([c0[0] - 1, c0[1] - 1, c1[0] + 1, c1[1] + 1], outline=BARRIER, width=2)
    seeds = [(18.930, 72.801), (18.894, 72.830), (18.900, 72.858), (18.990, 72.801), (19.012, 72.801), (19.0255, 72.812),
             (19.0262, 72.826)]
    for la, lo in seeds:
        sp = pix(P({"lat": la, "lon": lo}))
        sp = (int(sp[0]), int(sp[1]))
        if 0 <= sp[0] < W and 0 <= sp[1] < H and img.getpixel(sp) == CLASSES["land"]:
            ImageDraw.floodfill(img, sp, CLASSES["sea"], border=BARRIER)
    # sea margin outside the crop
    a = np.array(img)
    mx, mz = int(MARGIN / GROUND_RES), int(MARGIN / GROUND_RES)
    edge_sea = a.copy()
    a[a == BARRIER] = CLASSES["land"]
    img = Image.fromarray(a)
    dr = ImageDraw.Draw(img)

    def poly(el, cls, only_land=True):
        g = el.get("geometry")
        if not g or len(g) < 3:
            return
        pts = [pix(P(p)) for p in g]
        if pts[0] != pts[-1]:
            return
        dr.polygon(pts, fill=cls)

    for el in feats:
        t = el.get("tags", {})
        if el["type"] != "way":
            continue
        if t.get("natural") in ("sand", "beach"):
            poly(el, CLASSES["sand"])
        elif t.get("leisure") in ("park", "garden") or t.get("landuse") in ("grass", "recreation_ground") or t.get("natural") in ("wood", "scrub"):
            poly(el, CLASSES["grass"])
        elif t.get("leisure") in ("pitch", "stadium"):
            poly(el, CLASSES["pitch"])
        elif t.get("landuse") == "railway":
            poly(el, CLASSES["rail"])
    for el in feats:
        t = el.get("tags", {})
        if el["type"] == "way" and (t.get("natural") == "water" or t.get("waterway") == "dock"):
            poly(el, CLASSES["water"])
    a = np.array(img)
    sea = np.array(edge_sea) == CLASSES["sea"]
    a[sea] = CLASSES["sea"]
    # everything outside the crop is sea
    a[:mz + 2, :] = CLASSES["sea"]
    a[H - mz - 2:, :] = CLASSES["sea"]
    a[:, :mx + 2] = CLASSES["sea"]
    a[:, W - mx - 2:] = CLASSES["sea"]
    # the crop's north and east edges cut through land: make them land so the
    # map has no fake coast; the game walls them off instead
    print("ground", W, "x", H, "sea %.0f%%" % (100.0 * (a == 0).mean()), file=sys.stderr)

    open_sea_side(a, out_edges, streets, P)

    # roads only where there is land
    def on_land(p):
        x, z = int(p[0] / GROUND_RES), int(p[1] / GROUND_RES)
        return 0 <= x < W and 0 <= z < H and a[z, x] != CLASSES["sea"]

    out_edges = [ed for ed in out_edges if sum(on_land(p) for p in ed["pts"]) >= max(1, len(ed["pts"]) // 2)]

    # roads and footpaths into the ground classes (land only)
    rimg = Image.new("L", (W, H), 0)
    rd = ImageDraw.Draw(rimg)
    for ed in sorted(out_edges, key=lambda e: e["w"]):
        pts = [pix(p) for p in ed["pts"]]
        rd.line(pts, fill=8, width=max(1, int(round((ed["w"] + 2 * FOOT) / GROUND_RES))), joint="curve")
    for ed in out_edges:
        pts = [pix(p) for p in ed["pts"]]
        rd.line(pts, fill=7, width=max(1, int(round(ed["w"] / GROUND_RES))), joint="curve")
    r = np.array(rimg)
    landish = a != CLASSES["sea"]
    # a street over a canal is a low bridge: solid ground, the water stops at it
    a[(r == 8) & landish] = CLASSES["walk"]
    a[(r == 7) & landish] = CLASSES["road"]

    # sea front promenade: land within 18 m of the sea and beside a major road
    mimg = Image.new("L", (W, H), 0)
    md_ = ImageDraw.Draw(mimg)
    for ed in out_edges:
        if ROAD[ed["cls"]][2] <= 1:
            md_.line([pix(p) for p in ed["pts"]], fill=1, width=int((ed["w"] + 70.0) / GROUND_RES))
    near_major = np.array(mimg) == 1
    sea_m = a == CLASSES["sea"]
    ns = sea_m.copy()
    for _ in range(int(18.0 / GROUND_RES)):
        g = ns.copy()
        g[1:, :] |= ns[:-1, :]
        g[:-1, :] |= ns[1:, :]
        g[:, 1:] |= ns[:, :-1]
        g[:, :-1] |= ns[:, 1:]
        ns = g
    prom = ns & near_major & ((a == CLASSES["land"]) | (a == CLASSES["walk"]) | (a == CLASSES["grass"]))
    a[prom] = CLASSES["prom"]

    areas, area_grid = load_areas(size, P, out_edges, streets)
    buildings = place_buildings(a, out_edges, areas, area_grid, load_specials(P))
    print("buildings", len(buildings), file=sys.stderr)

    # ------------------------------------------------------------- rail
    rail = []
    for el in feats:
        t = el.get("tags", {})
        if el["type"] == "way" and t.get("railway") == "rail" and t.get("service") not in ("yard", "siding", "spur", "crossover"):
            g = el["geometry"]
            if not any(in_crop(p) for p in g):
                continue
            if t.get("layer", "0") not in ("0", "") or t.get("bridge") == "yes":
                pass
            rail.append(dp_simplify([P(p) for p in g], 1.0))
    stations = []
    seen_st = set()
    for el in feats:
        t = el.get("tags", {})
        if el["type"] == "node" and t.get("railway") == "station" and t.get("station") != "subway" and "Metro" not in t.get("name", ""):
            pt = {"lat": el["lat"], "lon": el["lon"]}
            if not in_crop(pt):
                continue
            nm = t.get("name", "")
            if nm in seen_st:
                continue
            seen_st.add(nm)
            stations.append({"real": nm, "pos": [round(c, 1) for c in P(pt)]})

    anchors = {k: [round(c, 1) for c in P({"lat": la, "lon": lo})] for k, (la, lo) in ANCHORS.items()}

    os.makedirs(OUT, exist_ok=True)
    dz = []
    for name, month, la0, la1 in DISTRICTS:
        zn = project(min(la1, 89.0), LON0)[1] + off[1]
        zs = project(la0, LON0)[1] + off[1]
        dz.append({"id": name, "month": month, "z0": round(max(0.0, zn), 1), "z1": round(min(size[1], zs), 1)})
    meta = {"scale": SCALE, "districts": dz, "styles": STYLES, "size": [round(size[0], 1), round(size[1], 1)], "ground_res": GROUND_RES,
            "classes": CLASSES, "lat0": LAT0, "lon0": LON0, "offset": [round(off[0], 2), round(off[1], 2)],
            "crop": CROP, "attribution": "Map data (c) OpenStreetMap contributors, ODbL 1.0"}
    with open(os.path.join(OUT, "map.json"), "w") as f:
        json.dump({"meta": meta, "nodes": out_nodes, "edges": out_edges,
                   "rail": [[[round(p[0], 1), round(p[1], 1)] for p in r] for r in rail],
                   "stations": stations, "anchors": anchors,
                   "areas": {"res": AREA_RES, "w": area_grid.shape[1], "h": area_grid.shape[0], "ids": [r["id"] for r in areas],
                             "rows": ["".join(chr(65 + v) for v in row) for row in area_grid]},
                   "buildings": buildings}, f, separators=(",", ":"))
    import struct
    with open(os.path.join(OUT, "ground.bin"), "wb") as f:
        f.write(struct.pack("<II", W, H))
        f.write(gzip.compress(a.astype(np.uint8).tobytes(), 9, mtime=0))

    draw_minimap(a, out_edges, rail, buildings)
    print("wrote", OUT, file=sys.stderr)


def draw_minimap(a, edges, rail, buildings):
    """The colour map for the HUD and the map screen, one pixel per ground pixel.
    Every building is on it, so that what looks like a way through is one."""
    pal = {9: (214, 200, 176), 7: (188, 172, 146), 8: (188, 172, 146), 0: (38, 74, 92), 1: (188, 172, 146), 2: (226, 205, 160), 3: (122, 150, 84), 4: (150, 132, 112), 5: (52, 92, 108), 6: (138, 160, 90)}
    rgb = np.zeros(a.shape + (3,), np.uint8)
    for k, c in pal.items():
        rgb[a == k] = c
    mm = Image.fromarray(rgb)
    md = ImageDraw.Draw(mm)
    px = lambda x, z: (x / GROUND_RES, z / GROUND_RES)
    for x, z, yaw, w, depth in (b[:5] for b in buildings):
        ax, az = math.cos(yaw), -math.sin(yaw)     # along the front
        ox, oz = math.sin(yaw), math.cos(yaw)      # out towards the street
        md.polygon([px(x + ax * u + ox * v, z + az * u + oz * v)
                    for u, v in ((-w / 2, 0), (w / 2, 0), (w / 2, -depth), (-w / 2, -depth))], fill=(128, 104, 88))
    for ed in edges:
        col = (255, 240, 196) if ROAD[ed["cls"]][2] <= 1 else (244, 236, 218)
        md.line([px(*p) for p in ed["pts"]], fill=col, width=max(2, int(round(ed["w"] / GROUND_RES))), joint="curve")
    for r in rail:
        md.line([px(*p) for p in r], fill=(96, 76, 68), width=2)
    # the landmarks last: where one stands over a street, it is in the way
    for poly in landmark_walls():
        md.polygon([px(*p) for p in poly], fill=(128, 104, 88))
    mm.save(os.path.join(OUT, "minimap.png"), optimize=True)


def landmark_walls():
    """Ground outlines [(x, z) x 4] of the walls of the placed landmarks."""
    with open(os.path.join(ROOT, "data", "landmarks", "sites.json")) as f:
        sites = json.load(f)["sites"]
    with open(os.path.join(ROOT, "art", "landmarks", "index.json")) as f:
        index = json.load(f)
    for site in sites:
        if site["placement"] == "skyline":
            continue
        solids = index.get(site["id"], {}).get("solids", [])
        cs, sn = math.cos(site["yaw"]), math.sin(site["yaw"])
        for (x, y, z), (w, h, d), yaw in (s[:3] for s in solids):
            if h < 0.5 or y - h / 2 > 2.5:
                continue
            c, s_ = math.cos(yaw), math.sin(yaw)
            poly = []
            for u, v in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)):
                lx, lz = x + u * c + v * s_, z - u * s_ + v * c      # turned about +Y, as Godot does
                poly.append((site["x"] + lx * cs + lz * sn, site["z"] - lx * sn + lz * cs))
            yield poly


def is_bridge(t):
    return t.get("bridge", "no") != "no" and t.get("layer", "0") not in ("0", "")


def crossing_bridges(roads, feats):
    """Ids of the bridges that carry a street over the railway (or a drain)
    and come straight down again. They are kept at ground level, as level
    crossings where they meet the track; long flyovers stay out."""
    segs = []
    for el in feats:
        if el["type"] == "way" and el.get("tags", {}).get("railway") == "rail":
            g = [project(p["lat"], p["lon"]) for p in el["geometry"]]
            segs += list(zip(g, g[1:]))
    br = [el for el in roads if is_bridge(el.get("tags", {})) and el["tags"].get("highway") in ROAD]
    owner, group = {}, list(range(len(br)))

    def find(i):
        while group[i] != i:
            i = group[i]
        return i

    for i, el in enumerate(br):
        for p in el["geometry"]:
            k = (p["lat"], p["lon"])
            if k in owner:
                group[find(i)] = find(owner[k])
            else:
                owner[k] = i
    length, over = defaultdict(float), defaultdict(bool)
    for i, el in enumerate(br):
        g = [project(p["lat"], p["lon"]) for p in el["geometry"]]
        length[find(i)] += plen(g) / SCALE
        over[find(i)] |= any(seg_cross(a, b, c, d) for a, b in zip(g, g[1:]) for c, d in segs)
    return {el["id"] for i, el in enumerate(br)
            if length[find(i)] < (RAIL_BRIDGE_MAX if over[find(i)] else 100.0)}


def seg_cross(a, b, c, d):
    """Where segment ab crosses cd, or None."""
    rx, rz, sx, sz = b[0] - a[0], b[1] - a[1], d[0] - c[0], d[1] - c[1]
    den = rx * sz - rz * sx
    if abs(den) < 1e-9:
        return None
    t = ((c[0] - a[0]) * sz - (c[1] - a[1]) * sx) / den
    u = ((c[0] - a[0]) * rz - (c[1] - a[1]) * rx) / den
    return (a[0] + rx * t, a[1] + rz * t) if 0 < t < 1 and 0 < u < 1 else None


def join_bridges(nodes, edges):
    """A bridge brought down to the ground meets the streets it used to pass
    over: put a junction where they cross."""
    work = [i for i, ed in enumerate(edges) if ed["bridge"]]
    while work:
        i = work.pop()
        for j in range(len(edges)):
            A, B = edges[i], edges[j]
            if i == j or {A["a"], A["b"]} & {B["a"], B["b"]}:
                continue
            hit = next(((k, m, x) for k in range(len(A["pts"]) - 1) for m in range(len(B["pts"]) - 1)
                        for x in [seg_cross(A["pts"][k], A["pts"][k + 1], B["pts"][m], B["pts"][m + 1])] if x), None)
            if not hit:
                continue
            n = len(nodes)
            nodes.append(list(hit[2]))
            for ed, k in ((A, hit[0]), (B, hit[1])):
                edges.append(dict(ed, a=n, pts=[list(hit[2])] + ed["pts"][k + 1:]))
                ed["b"], ed["pts"] = n, ed["pts"][:k + 1] + [list(hit[2])]
            work += [i, len(edges) - 2]
            break


def part_roads(nodes, edges):
    """Slide roads that run side by side apart until their carriageways clear.

    Halving the map halves the gap between the two sides of a dual road but
    not their widths, so they would lie on top of each other. Each side of a
    dual road takes its DUAL width; then every pair of parallel roads pushes
    apart sideways, a little per pass, the smaller road giving way more. Roads
    that share a junction part gradually from it."""
    STEP = 4.0
    P, T, S, E = [], [], [], []
    first = []
    for i, ed in enumerate(edges):
        pts, L = ed["pts"], plen(ed["pts"])
        n = max(2, int(L / STEP) + 1)
        first.append(len(P))
        k, acc = 0, 0.0
        for j in range(n):
            s = L * j / (n - 1)
            while k < len(pts) - 2 and acc + math.dist(pts[k], pts[k + 1]) < s:
                acc += math.dist(pts[k], pts[k + 1])
                k += 1
            seg = math.dist(pts[k], pts[k + 1]) or 1e-9
            ux, uz = (pts[k + 1][0] - pts[k][0]) / seg, (pts[k + 1][1] - pts[k][1]) / seg
            P.append((pts[k][0] + ux * (s - acc), pts[k][1] + uz * (s - acc)))
            T.append((ux, uz))
            S.append(s)
            E.append(i)
    first.append(len(P))
    P0, T, S, E = np.array(P), np.array(T), np.array(S), np.array(E)
    na = np.array([ed["a"] for ed in edges])
    nb = np.array([ed["b"] for ed in edges])
    LEN = np.array([plen(ed["pts"]) for ed in edges])
    # candidate pairs: other roads within 24 m running the same line
    grid = defaultdict(list)
    for i, p in enumerate(P0):
        grid[(int(p[0] // 24), int(p[1] // 24))].append(i)
    I, J = [], []
    for (cx, cz), here in sorted(grid.items()):
        near = np.array([q for dx in (-1, 0, 1) for dz in (-1, 0, 1) for q in grid.get((cx + dx, cz + dz), ())])
        for i in here:
            d = P0[near] - P0[i]
            ok = (E[near] != E[i]) & ((d ** 2).sum(1) < 576) & (np.abs((T[near] * T[i]).sum(1)) > 0.8)
            I += [i] * int(ok.sum())
            J += near[ok].tolist()
    I, J = np.array(I), np.array(J)
    # dual sides: one-way roads with an opposite one-way road beside them
    oneway = np.array([ed["oneway"] for ed in edges])
    opp = oneway[E[I]] & oneway[E[J]] & ((T[I] * T[J]).sum(1) < -0.8)
    paired = np.zeros(len(P0), bool)
    paired[I[opp]] = True
    dual = np.zeros(len(edges), bool)
    for i, ed in enumerate(edges):
        if ed["oneway"] and ed["cls"] in DUAL and paired[first[i]:first[i + 1]].mean() > 0.4:
            dual[i] = True
            ed["w"], ed["lanes_way"] = DUAL[ed["cls"]]
    w = np.array([ed["w"] for ed in edges])
    rank = np.array([ROAD[ed["cls"]][2] for ed in edges], float)
    gap = (w[E[I]] + w[E[J]]) * 0.5 + np.where(dual[E[I]] & dual[E[J]], MEDIAN, SPLIT_GAP)
    # part gradually from a shared junction
    for x, sx in ((na, S), (nb, LEN[E] - S)):
        for y, sy in ((na, S), (nb, LEN[E] - S)):
            same = x[E[I]] == y[E[J]]
            gap = np.where(same, np.minimum(gap, gap * np.clip((np.minimum(sx[I], sy[J]) - 5.0) / 22.0, 0.0, 1.0)), gap)
    share = (rank[E[I]] + 1.0) / (rank[E[I]] + rank[E[J]] + 2.0)
    side0 = np.sign(T[I][:, 0] * (P0[J] - P0[I])[:, 1] - T[I][:, 1] * (P0[J] - P0[I])[:, 0])
    normal = np.stack([-T[I][:, 1], T[I][:, 0]], 1)
    D = np.zeros_like(P0)
    ends = [[] for _ in nodes]
    for i, ed in enumerate(edges):
        ends[ed["a"]].append(first[i])
        ends[ed["b"]].append(first[i + 1] - 1)
    inner = np.ones(len(P0), bool)
    for q in ends:
        inner[q] = False
    for _ in range(140):
        d = P0[J] + D[J] - P0[I] - D[I]
        along = np.abs((d * T[I]).sum(1))
        lat = (d * normal).sum(1) * side0
        need = np.where(along < STEP * 0.75, gap - lat, 0.0)
        need = np.clip(need, 0.0, 2.0) * share * 0.5
        # the strongest push from each side wins
        push = np.zeros((2, len(P0)))
        for k, sg in enumerate((1.0, -1.0)):
            m = side0 == sg
            np.maximum.at(push[k], I[m], need[m])
        D += np.stack([-T[:, 1], T[:, 0]], 1) * (push[1] - push[0])[:, None]
        for q in ends:
            if q:
                D[q] = D[q].mean(0)
        # keep the shift smooth along each road
        sm = D.copy()
        sm[1:-1] = D[1:-1] * 0.5 + (D[:-2] + D[2:]) * 0.25
        D = np.where(inner[:, None], sm, D)
        far = np.hypot(D[:, 0], D[:, 1])
        D *= (np.minimum(far, 14.0) / np.maximum(far, 1e-9))[:, None]
    for i, ed in enumerate(edges):
        a, b = first[i], first[i + 1]
        if np.abs(D[a:b]).max() > 0.02:
            pts = [tuple(p) for p in (P0[a:b] + D[a:b]).tolist()]
            ed["pts"] = [[round(p[0], 2), round(p[1], 2)] for p in dp_simplify(smooth(pts, 1), 0.05)]
    for n, q in enumerate(ends):
        if q:
            nodes[n] = [round(float(c), 2) for c in (P0[q[0]] + D[q[0]])]
    for ed in edges:
        ed["pts"][0], ed["pts"][-1] = list(nodes[ed["a"]]), list(nodes[ed["b"]])


def open_sea_side(a, edges, streets, P):
    """Sea right up to the sea wall beside the `sea_side` roads of areas.json:
    whatever lies further west (new land, a motorway on it) is water, so the
    drive looks the way people know it. `walk` is the promenade's width."""
    for sp in json.load(open(AREAS)).get("sea_side", []):
        st = streets.get(sp["street"])
        z0, z1 = P({"lat": sp["north"], "lon": LON0})[1], P({"lat": sp["south"], "lon": LON0})[1]
        for gz in range(int(z0 / GROUND_RES), int(z1 / GROUND_RES)):
            z = (gz + 0.5) * GROUND_RES
            west = None
            for ed in edges:
                if ed["st"] != st:
                    continue
                for p, q in zip(ed["pts"], ed["pts"][1:]):
                    if p[1] != q[1] and min(p[1], q[1]) <= z <= max(p[1], q[1]):
                        x = p[0] + (q[0] - p[0]) * (z - p[1]) / (q[1] - p[1])
                        # the road may run at a slant: measure across it
                        slant = math.dist(p, q) / abs(q[1] - p[1])
                        x -= (ed["w"] * 0.5 + FOOT + sp["walk"]) * min(slant, 2.0)
                        west = x if west is None else min(west, x)
            if west is not None:
                a[gz, :max(0, int(west / GROUND_RES))] = CLASSES["sea"]


def load_specials(P):
    """The one-off buildings of areas.json with `near` in game metres."""
    out = []
    for sp in json.load(open(AREAS)).get("specials", []):
        out.append(dict(sp, near=P({"lat": sp["near"][0], "lon": sp["near"][1]})))
    return out


def load_areas(size, P, edges, streets):
    """The area rules with defaults and parents filled in, and the grid that
    says which area each AREA_RES square is in: the nearest seed, then the
    strips along an area's own streets on top."""
    spec = json.load(open(AREAS))
    by_id = {}
    areas = []
    for raw in spec["areas"]:
        rules = dict(spec["defaults"])
        rules.update({k: v for k, v in by_id.get(raw.get("parent"), {}).items() if k not in ("seeds", "streets", "reach", "within")})
        rules.update(raw)
        by_id[raw["id"]] = rules
        areas.append(rules)
    W, H = int(math.ceil(size[0] / AREA_RES)), int(math.ceil(size[1] / AREA_RES))
    zz, xx = np.mgrid[0:H, 0:W]
    px, pz = (xx + 0.5) * AREA_RES, (zz + 0.5) * AREA_RES
    best = np.full((H, W), 1e12)
    grid = np.zeros((H, W), np.uint8)
    for i, ar in enumerate(areas):
        for la, lo in ar["seeds"]:
            x, z = P({"lat": la, "lon": lo})
            d = (px - x) ** 2 + (pz - z) ** 2
            grid[d < best] = i
            best = np.minimum(best, d)
    for i, ar in enumerate(areas):
        ids = {streets[n] for n in ar.get("streets", []) if n in streets}
        if not ids:
            continue
        near = np.zeros((H, W), bool)
        for ed in edges:
            if ed["st"] not in ids:
                continue
            for a, b in zip(ed["pts"], ed["pts"][1:]):
                n = max(1, int(math.dist(a, b) / 8.0))
                for k in range(n + 1):
                    x, z = a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n
                    near |= (px - x) ** 2 + (pz - z) ** 2 < ar["reach"] ** 2
        if "within" in ar:
            s, w, n, e = ar["within"]
            x0, z0 = P({"lat": n, "lon": w})
            x1, z1 = P({"lat": s, "lon": e})
            near &= (px > x0) & (px < x1) & (pz > z0) & (pz < z1)
        grid[near] = i
    return areas, grid


def pick(rnd, weights):
    r = rnd.random() * sum(weights.values())
    for k, v in weights.items():
        r -= v
        if r < 0:
            return k
    return next(iter(weights))


def place_buildings(a, edges, areas, area_grid, specials=()):
    """Street-front buildings along every road side, major roads first, each
    from its own area's rules (areas.json).

    Returns [x, z, yaw, width, depth, floors, style, seed, set]: front-centre,
    yaw so local +Z faces the street, and `set`, the metres of front yard
    between the building and its compound wall (0: the front is on the
    footpath, -1: it stands behind the front row, so only its outline is drawn). Neighbours in a joined row share their corners, so an old
    street is one unbroken wall that bends with the road.
    """
    import random
    H, W = a.shape
    occ = np.zeros_like(a, dtype=bool)
    free = (a == CLASSES["land"])
    # keep the sea front open: promenades, sea walls and rocks, no buildings
    near_sea = a == CLASSES["sea"]
    for _ in range(int(22.0 / GROUND_RES)):
        g = near_sea.copy()
        g[1:, :] |= near_sea[:-1, :]
        g[:-1, :] |= near_sea[1:, :]
        g[:, 1:] |= near_sea[:, :-1]
        g[:, :-1] |= near_sea[:, 1:]
        near_sea = g
    free &= ~near_sea
    # The 2 m ground is too coarse to keep a wall off the footpath round a
    # corner or on the inside of a bend, so walls are checked at 0.5 m too.
    fine = 0.5
    paved = Image.new("L", (int(W * GROUND_RES / fine), int(H * GROUND_RES / fine)), 0)
    pd = ImageDraw.Draw(paved)
    for ed in edges:
        r = (ed["w"] * 0.5 + FOOT - 0.35) / fine
        pl = [(x / fine, z / fine) for x, z in ed["pts"]]
        pd.line(pl, fill=1, width=max(1, int(round(r * 2))))
        for x, z in pl:
            pd.ellipse((x - r, z - r, x + r, z + r), fill=1)
    paved = np.asarray(paved)
    rnd = random.Random(71995)
    out = []

    def on_path(cx, cz, ux, uz, w, d):
        nx, nz = uz, -ux
        rim = [(-w / 2 + w * i / 12, v) for i in range(13) for v in (0.0, d)]
        rim += [(u, d * i / 12) for i in range(13) for u in (-w / 2, w / 2)]
        for u, v in rim:
            gx = int((cx + ux * u + nx * v) / fine)
            gz = int((cz + uz * u + nz * v) / fine)
            if 0 <= gx < paved.shape[1] and 0 <= gz < paved.shape[0] and paved[gz, gx]:
                return True
        return False

    def area_at(x, z):
        gx = min(max(int(x / AREA_RES), 0), area_grid.shape[1] - 1)
        gz = min(max(int(z / AREA_RES), 0), area_grid.shape[0] - 1)
        return areas[area_grid[gz, gx]]

    def ok_rect(cx, cz, ux, uz, w, d):
        # sample the footprint at 1.5 m: all free land, none taken. The rim
        # may share its ground pixel with a neighbour or the footpath.
        nx, nz = uz, -ux  # into the lot, away from the street
        rim = min(1.3, w * 0.2)
        steps_w = max(2, int(w / 1.5))
        steps_d = max(2, int(d / 1.5))
        cells = []
        for i in range(steps_w + 1):
            for j in range(steps_d + 1):
                u, v = -w / 2 + w * i / steps_w, d * j / steps_d
                px, pz = cx + ux * u + nx * v, cz + uz * u + nz * v
                gx, gz = int(px / GROUND_RES), int(pz / GROUND_RES)
                if abs(u) > w / 2 - rim or v < rim:
                    if 0 <= gx < W and 0 <= gz < H:
                        cells.append((gz, gx))
                    continue
                if not (0 <= gx < W and 0 <= gz < H) or not free[gz, gx] or occ[gz, gx]:
                    return None
                cells.append((gz, gx))
        return None if on_path(cx, cz, ux, uz, w, d) else cells

    def add(cx, cz, yaw, w, d, style, ar, set_back):
        lo, hi = ar["floors"].get(style, (2, 4))
        out.append([round(cx, 2), round(cz, 2), round(yaw, 4), round(w, 2), round(d, 2), rnd.randint(lo, hi),
                    STYLES.index(style), rnd.randrange(1 << 30), round(set_back, 2)])

    # one-off buildings first: the free frontage nearest to the real place
    for sp in specials:
        sx, sz = sp["near"]
        best = None
        for ed in edges:
            for (ax, az), (bx, bz) in zip(ed["pts"], ed["pts"][1:]):
                seg = math.dist((ax, az), (bx, bz))
                if seg < 1.0 or min(math.dist((ax, az), (sx, sz)), math.dist((bx, bz), (sx, sz))) > 400.0:
                    continue
                ux, uz = (bx - ax) / seg, (bz - az) / seg
                for side in (1, -1):
                    nx, nz = uz * side, -ux * side
                    back = ed["w"] * 0.5 + FOOT + sp.get("yard", 0.0) + 0.2
                    for k in range(int(seg / 4.0) + 1):
                        cx, cz = ax + ux * k * 4.0 + nx * back, az + uz * k * 4.0 + nz * back
                        far = math.dist((cx, cz), (sx, sz))
                        if best is not None and far >= best[0]:
                            continue
                        got = ok_rect(cx, cz, -nz, nx, sp["w"], sp["d"])
                        if got:
                            best = (far, cx, cz, math.atan2(-nx, -nz), got)
        if best is None:
            raise SystemExit("no room for %s" % sp["style"])
        far, cx, cz, yaw, got = best
        for c in got:
            occ[c] = True
        out.append([round(cx, 2), round(cz, 2), round(yaw, 4), sp["w"], sp["d"], sp["floors"],
                    STYLES.index(sp["style"]), rnd.randrange(1 << 30), sp.get("yard", 0.0)])
        print("special %-13s (%.0f, %.0f), %.0f m from the real place" % (sp["style"], cx, cz, far))

    order = sorted(range(len(edges)), key=lambda i: (ROAD[edges[i]["cls"]][2], -plen(edges[i]["pts"])))
    for ei in order:
        ed = edges[ei]
        pts = ed["pts"]
        rank = ROAD[ed["cls"]][2]
        cum = [0.0]
        for p, q in zip(pts, pts[1:]):
            cum.append(cum[-1] + math.dist(p, q))
        total = cum[-1]
        if total < 8.0:
            continue

        def front(s, side, back):
            """Point `back` metres off the centre line at arc length s; the
            normal is averaged over 5 m, so a row turns smoothly."""
            def at(t):
                t = min(max(t, 0.0), total)
                k = 0
                while k < len(cum) - 2 and cum[k + 1] < t:
                    k += 1
                f = (t - cum[k]) / max(1e-6, cum[k + 1] - cum[k])
                p, q = pts[k], pts[k + 1]
                return p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f
            p, q = at(s - 2.5), at(s + 2.5)
            m = at(s)
            L = max(1e-6, math.dist(p, q))
            ux, uz = (q[0] - p[0]) / L, (q[1] - p[1]) / L
            return m[0] + uz * side * back, m[1] - ux * side * back

        for side in (1, -1):
            t = 2.0
            while t < total - 4.0:
                ax, az = front(t + 4.0, side, ed["w"] * 0.5 + FOOT + 6.0)
                ar = area_at(ax, az)
                if ar["open"] and rnd.random() < ar["open"] * 0.5:
                    t += rnd.uniform(6.0, 16.0)      # trees and garden here
                    continue
                style = pick(rnd, ar["main"] if rank <= 1 and "main" in ar else ar["mix"])
                yard = ar["compound"].get(style, 0.0)
                want = rnd.uniform(*ar["w"])
                if style == "tower":
                    want = min(want, 24.0)
                if style == "cottage":
                    want = rnd.uniform(6.0, 9.0)
                want = min(want, total - t - 1.0)
                if want < 5.0:
                    break
                depth = rnd.uniform(*ar["d"])
                got = None
                for ww, dd, yy in ((want, depth, yard), (want, depth * 0.7, yard), (want * 0.6, depth, yard * 0.6), (want * 0.6, 7.0, 0.0), (5.6, 7.0, 0.0)):
                    if ww < 5.0:
                        continue
                    back = ed["w"] * 0.5 + FOOT + ar["set"] + yy
                    A = front(t, side, back)
                    B = front(t + ww, side, back)
                    w = math.dist(A, B)
                    if w < 4.5 or w > ww * 1.6:
                        continue
                    ux, uz = (B[0] - A[0]) / w, (B[1] - A[1]) / w
                    nx, nz = uz * side, -ux * side
                    cx, cz = (A[0] + B[0]) / 2, (A[1] + B[1]) / 2
                    got = ok_rect(cx, cz, -nz, nx, w, dd)
                    if got:
                        break
                if not got:
                    t += 1.5
                    continue
                for c in got:
                    occ[c] = True
                small = ww < 9.0 and style in ("tower", "office", "mill", "apartment")
                if small:      # no room for a big building: the area's usual small one
                    style = pick(rnd, ar["back"] if "back" in ar else ar["mix"])
                    if style in ("tower", "office", "mill", "apartment"):
                        style = "art_deco" if ar["balcony"] > 0.6 else "shop_house"
                add(cx, cz, math.atan2(-nx, -nz), w, dd, style, ar, yy if yy > 1.0 else 0.0)
                t += ww
                if rnd.random() > ar["join"]:
                    t += rnd.uniform(1.6, 4.5)
    # villages: small houses packed close behind the front row, all drawn in
    # full because their lanes run right past them
    step = 9.5
    for j in range(int(H * GROUND_RES / step)):
        for i in range(int(W * GROUND_RES / step)):
            cx, cz = (i + 0.5) * step, (j + 0.5) * step
            ar = area_at(cx, cz)
            if not ar.get("packed"):
                continue
            cx, cz = cx + rnd.uniform(-1, 1), cz + rnd.uniform(-1, 1)
            yaw = rnd.choice([0.0, math.pi * 0.5, math.pi, -math.pi * 0.5]) + rnd.uniform(-0.12, 0.12)
            bx, bz = math.cos(yaw), -math.sin(yaw)
            nx, nz = -math.sin(yaw), -math.cos(yaw)
            for w, d in ((7.6, 7.0), (6.0, 6.0)):
                fx, fz = cx - nx * d / 2, cz - nz * d / 2
                got = ok_rect(fx, fz, bx, bz, w, d)
                if got:
                    for c in got:
                        occ[c] = True
                    add(fx, fz, yaw, w, d, pick(rnd, ar["mix"]), ar, 0.0)
                    break
    # back rows: fill block interiors so no street looks onto empty ground.
    # Each faces away from the nearest taken frontage, on a 16 m lattice.
    step = 16.0
    nz_ = int(H * GROUND_RES / step)
    nx_ = int(W * GROUND_RES / step)
    for j in range(nz_):
        for i in range(nx_):
            cx = (i + 0.5) * step + rnd.uniform(-2, 2)
            cz = (j + 0.5) * step + rnd.uniform(-2, 2)
            gx, gz = int(cx / GROUND_RES), int(cz / GROUND_RES)
            if not free[gz, gx] or occ[gz, gx]:
                continue
            ar = area_at(cx, cz)
            if rnd.random() < ar["open"]:
                continue
            yaw = rnd.choice([0.0, math.pi * 0.5, math.pi, -math.pi * 0.5]) + rnd.uniform(-0.05, 0.05)
            bx, bz = math.cos(yaw), -math.sin(yaw)
            nx, nz = -math.sin(yaw), -math.cos(yaw)
            for w, d in ((13.0, 12.0), (10.0, 10.0), (7.0, 8.0)):
                fx, fz = cx - nx * d / 2, cz - nz * d / 2
                got = ok_rect(fx, fz, bx, bz, w, d)
                if got:
                    for c in got:
                        occ[c] = True
                    add(fx, fz, yaw, w, d, pick(rnd, ar.get("back", ar["mix"])), ar, -1.0)
                    break
    return out


def smooth(pts, iterations):
    """Chaikin corner cutting with fixed ends; bends of under 4 degrees and
    segments shorter than 1 m are left alone."""
    for _ in range(iterations):
        if len(pts) < 3:
            return pts
        out = [pts[0]]
        for i in range(1, len(pts) - 1):
            a, b, c = pts[i - 1], pts[i], pts[i + 1]
            ab = math.atan2(b[1] - a[1], b[0] - a[0])
            bc = math.atan2(c[1] - b[1], c[0] - b[0])
            turn = abs((bc - ab + math.pi) % (2 * math.pi) - math.pi)
            if turn < math.radians(4):
                out.append(b)
                continue
            # cut a quarter of each neighbouring segment, at most 25 m
            la, lc = math.dist(a, b), math.dist(b, c)
            ka = min(0.25 * la, 25.0) / max(la, 1e-6)
            kc = min(0.25 * lc, 25.0) / max(lc, 1e-6)
            out.append((b[0] + (a[0] - b[0]) * ka, b[1] + (a[1] - b[1]) * ka))
            out.append((b[0] + (c[0] - b[0]) * kc, b[1] + (c[1] - b[1]) * kc))
        out.append(pts[-1])
        pts = out
    return pts


def plen(pts):
    return sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def dp_simplify(pts, eps):
    if len(pts) < 3:
        return pts
    a, b = pts[0], pts[-1]
    dx, dz = b[0] - a[0], b[1] - a[1]
    L = math.hypot(dx, dz) or 1e-9
    best, bi = -1.0, 0
    for i in range(1, len(pts) - 1):
        d = abs((pts[i][0] - a[0]) * dz - (pts[i][1] - a[1]) * dx) / L
        if d > best:
            best, bi = d, i
    if best <= eps:
        return [a, b]
    return dp_simplify(pts[:bi + 1], eps)[:-1] + dp_simplify(pts[bi:], eps)


if __name__ == "__main__":
    main()
