#!/usr/bin/env python3
"""Place the 38 landmarks on the half-scale map: data/landmarks/sites.json.

    python3 tools/landmarks/place_landmarks.py <repo root>

For each landmark: project its real position (OSM centroid where OSM has the
building, else research coordinates) with the same projection as
tools/osm/build_map.py, turn its front (+Z) towards the street, the sea or
the shore, then nudge it (up to 70 m) so its footprint covers no carriageway,
rail or sea. Writes the clear rects that remove generated street-front
buildings from under it, and the safe-zone circles. Real names stay here in
comments; the game shows only `name`. Deterministic.
"""
import json
import math
import os
import struct
import sys
import zlib

import numpy as np

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", ".."))
G_SEA, G_LAND, G_SAND, G_GRASS, G_RAIL, G_WATER, G_PITCH, G_ROAD, G_WALK, G_PROM = range(10)

# id: (name, lat, lon, face, placement, zone, zone_r, district_override)
#   face: "road" (front to the nearest street), "sea", "shore" (islet: front to
#         the mainland), "north", or degrees (yaw, +Z rotated)
#   placement: "map" on the playable map, "skyline" set piece beyond the map
#         edge (always drawn), "linear" repeated along a path, "later" waits
#         for its district (not placed yet)
SITES = {
    # --- Colaba (August)
    "darya_darwaza": ("Darya Darwaza", 18.92196, 72.83456, "sea", "map", "", 0),          # Gateway of India
    "sagar_mahal_hotel": ("Sagar Mahal Hotel", 18.92205, 72.83313, "sea", "map", "memorial", 48),  # Taj Mahal Palace
    "kulaba_bazaar_road": ("Kulaba Bazaar Road", 18.9180, 72.8312, "road", "map", "", 0),  # Colaba Causeway
    "panther_cafe": ("Panther Cafe", 18.92274, 72.83174, "road", "map", "memorial", 20),   # Leopold Cafe
    "st_judes_by_the_sea": ("St Jude's by the Sea", 18.90647, 72.81622, "road", "map", "sacred", 32),  # Afghan Church
    "machhi_bandar": ("Machhi Bandar", 18.91188, 72.82618, "sea", "map", "", 0),            # Sassoon Docks
    "royal_talkies": ("Royal Talkies", 18.92466, 72.8325, "road", "map", "", 0),            # Regal Cinema
    # --- Fort / Kala Ghoda / Nariman Point (July)
    "rajgad_museum": ("Rajgad Museum", 18.92685, 72.83263, "road", "map", "", 0),           # CSMVS
    "kaala_ashwa_chowk": ("Kaala Ashwa Chowk", 18.9274, 72.83171, "road", "map", "", 0),    # Kala Ghoda / Jehangir
    "chandni_clock_tower": ("Chandni Clock Tower", 18.92965, 72.83003, "road", "map", "", 0),  # Rajabai Tower
    "nyay_bhavan": ("Nyay Bhavan", 18.9310, 72.8300, "road", "map", "", 0),                 # Bombay High Court
    "anda_maidan": ("Anda Maidan", 18.92933, 72.82909, 90.0, "map", "", 0),                 # Oval Maidan
    "pari_fountain": ("Pari Fountain", 18.93249, 72.8315, "road", "map", "", 0),            # Flora Fountain
    "town_hall_library": ("Town Hall Library", 18.9318, 72.83626, "west", "map", "", 0),    # Asiatic Society Town Hall
    "bazaar_exchange_tower": ("Bazaar Exchange Tower", 18.92978, 72.83316, "road", "map", "", 0),  # BSE tower
    "the_terminus": ("The Terminus", 18.9399, 72.83532, "road", "map", "memorial", 58),     # CSMT
    "nagar_mahal": ("Nagar Mahal", 18.9393, 72.8340, "road", "map", "", 0),                 # BMC HQ
    "bada_maidan": ("Bada Maidan", 18.9385, 72.8318, "road", "map", "", 0),                 # Azad Maidan
    "neon_talkies": ("Neon Talkies", 18.94286, 72.82909, "road", "map", "", 0),             # Metro cinema
    "lohar_mandai": ("Lohar Mandai", 18.94767, 72.83473, "road", "map", "", 0),             # Crawford Market
    "hawai_tower": ("Hawai Tower and Kala Kendra", 18.92883, 72.82217, "road", "map", "", 0),  # Air India + NCPA
    "sagar_stadium": ("Sagar Stadium", 18.93849, 72.82552, "road", "map", "", 0),           # Wankhede
    # --- Girgaon / Marine Drive / Malabar Hill (June, the opening)
    "sea_curve": ("Sea Curve", 18.9440, 72.8230, "sea", "linear", "", 0),                   # Marine Drive
    "sea_curve_beach": ("Sea Curve Beach", 18.95484, 72.81300, "road", "map", "", 0),       # Girgaum Chowpatty
    "pahadi_mandir": ("Pahadi Mandir", 18.95871, 72.80852, "road", "map", "sacred", 28),    # Babulnath
    "joota_bagh": ("Joota Bagh", 18.9548, 72.805, "road", "map", "", 0),                    # Hanging Gardens / Kamala Nehru Park
    "baan_talao": ("Baan Talao", 18.9456, 72.7947, "road", "map", "sacred", 36),            # Banganga (moved on to the map's west edge)
    "shanti_ghar": ("Shanti Ghar", 18.95991, 72.8115, "road", "map", "", 0),                # Mani Bhavan
    "khau_galli": ("Khau Galli", 18.95445, 72.83318, "road", "map", "sacred", 30),          # Minara Masjid / Mohammed Ali Rd
    "chor_gully": ("Chor Gully", 18.9604, 72.8290, "road", "map", "", 0),                   # Chor Bazaar
    # --- Mills / Mahalaxmi / Worli (September)
    "dariya_peer_dargah": ("Dariya Peer Dargah", 18.98282, 72.80897, "shore", "map", "sacred", 44),  # Haji Ali
    "kapda_ghat": ("Kapda Ghat", 18.98289, 72.82523, "road", "map", "", 0),                 # Dhobi Ghat
    "turf_ground": ("Turf Ground", 18.98405, 72.81953, "road", "map", "", 0),               # Racecourse
    "sky_mansion": ("", 18.96806, 72.8095, "road", "map", "private", 26),                   # private home: never named
    "tara_ghar": ("Tara Ghar", 18.99012, 72.81475, "road", "map", "", 0),                   # Nehru Planetarium
    # --- later districts
    "sagar_setu": ("Sagar Setu", 19.0380, 72.8170, 200.0, "skyline", "", 0),             # Bandra-Worli Sea Link
    "vighnaharta_mandir": ("Vighnaharta Mandir", 19.0169, 72.8302, "road", "later", "sacred", 30),  # Siddhivinayak
    "pathar_dweep": ("Pathar Dweep", 18.9633, 72.9315, "west", "skyline", "", 0),           # Elephanta
}

# skyline set pieces sit in the sea beyond the playable map: compressed spots
SKYLINE_AT = {"sagar_setu": (880.0, -1450.0), "pathar_dweep": (3600.0, 5300.0)}
# game-metre spots where the projected point lands badly (the maidan's OSM
# polygon is missing, so use the middle of its grass)
AT = {"bada_maidan": (1712.0, 3505.0)}
FIXED_YAW = {"bada_maidan": math.pi / 2}
SEARCH = {"kapda_ghat": 110, "the_terminus": 90, "sagar_mahal_hotel": 120, "khau_galli": 100, "anda_maidan": 90}
# allowed under a landmark footprint
OK = {G_LAND, G_GRASS, G_SAND, G_WALK, G_PITCH, G_PROM, G_WATER}
EDGE = 152.0        # invisible map walls (game_world.gd)


def load():
    meta = json.load(open(os.path.join(ROOT, "data/map/map.json")))
    f = open(os.path.join(ROOT, "data/map/ground.bin"), "rb").read()
    gw, gh = struct.unpack("<II", f[:8])
    g = np.frombuffer(zlib.decompress(f[8:], 47), dtype=np.uint8).reshape(gh, gw)
    return meta, g


def main():
    d, g = load()
    meta = d["meta"]
    off = meta["offset"]
    res = meta["ground_res"]
    size = meta["size"]
    idx = json.load(open(os.path.join(ROOT, "art/landmarks/index.json")))
    lat0, lon0 = meta["lat0"], meta["lon0"]

    def P(lat, lon):
        x = (lon - lon0) * math.cos(math.radians(lat0)) * 111320.0 * meta["scale"] + off[0]
        z = -(lat - lat0) * 110574.0 * meta["scale"] + off[1]
        return x, z

    def cls(x, z):
        gx, gz = int(x / res), int(z / res)
        if 0 <= gx < g.shape[1] and 0 <= gz < g.shape[0]:
            return int(g[gz, gx])
        return G_SEA

    # road polylines for nearest-street queries
    segs = []
    for e in d["edges"]:
        pts = e["pts"]
        for k in range(len(pts) - 1):
            segs.append((pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1], e["w"]))
    S = np.array(segs)

    def nearest_road(x, z):
        ax, az, bx, bz = S[:, 0], S[:, 1], S[:, 2], S[:, 3]
        dx, dz = bx - ax, bz - az
        L2 = np.maximum(dx * dx + dz * dz, 1e-6)
        t = np.clip(((x - ax) * dx + (z - az) * dz) / L2, 0, 1)
        px, pz = ax + t * dx, az + t * dz
        dd = np.hypot(px - x, pz - z) - S[:, 4] * 0.5
        i = int(np.argmin(dd))
        return px[i], pz[i], float(dd[i])

    def nearest_cls(x, z, want, rmin=0.0, rmax=400.0):
        best = None
        for r in np.arange(max(2.0, rmin), rmax, 2.0):
            n = max(8, int(2 * math.pi * r / 2.0))
            for k in range(n):
                a = 2 * math.pi * k / n
                px, pz = x + r * math.cos(a), z + r * math.sin(a)
                if cls(px, pz) in want:
                    return px, pz
        return best

    def footprint_cost(x, z, yaw, mn, mx, pad=0.5):
        c, s = math.cos(yaw), math.sin(yaw)
        bad = 0
        sea = 0
        n = 0
        for u in np.arange(mn[0] + pad, mx[0] - pad, 2.0):
            for v in np.arange(mn[2] + pad, mx[2] - pad, 2.0):
                # local (u, v) -> world: Godot yaw about +Y: x' = c*u + s*v, z' = -s*u + c*v
                wx, wz = x + c * u + s * v, z - s * u + c * v
                k = cls(wx, wz)
                n += 1
                if k in (G_ROAD, G_RAIL):
                    bad += 1
                elif k == G_SEA:
                    sea += 1
                if wx < EDGE + 2 or wx > size[0] - EDGE - 2:
                    bad += 1
        return bad, sea, max(1, n)

    def yaw_towards(x, z, tx, tz):
        # +Z of the model points at (tx, tz): yaw such that basis*(0,0,1) = dir
        return math.atan2(tx - x, tz - z)

    taken = set()

    def cells_of(x, z, yaw, mn, mx, pad=1.0):
        c, s_ = math.cos(yaw), math.sin(yaw)
        out = []
        for u in np.arange(mn[0] - pad, mx[0] + pad, 2.0):
            for v in np.arange(mn[2] - pad, mx[2] + pad, 2.0):
                out.append((int((x + c * u + s_ * v) // 2), int((z - s_ * u + c * v) // 2)))
        return out

    def overlap(x, z, yaw, mn, mx):
        return sum(1 for k in cells_of(x, z, yaw, mn, mx) if k in taken)

    def occupy(x, z, yaw, mn, mx):
        taken.update(cells_of(x, z, yaw, mn, mx, 2.0))

    districts = meta["districts"]

    def district_of(z):
        for dd in districts:
            if dd["z0"] <= z < dd["z1"]:
                return dd
        return districts[0] if z < 0 else districts[-1]

    sites = []
    # heroes keep their real spots: place tier A, then B, then C
    order_ids = sorted(SITES, key=lambda k: {"A": 0, "B": 1, "C": 2}[idx[k]["tier"]])
    for lid in order_ids:
        name, lat, lon, face, placement, zone, zone_r = SITES[lid]
        info = idx[lid]
        mn, mx = info["min"], info["max"]
        x, z = SKYLINE_AT.get(lid, AT.get(lid, P(lat, lon)))
        note = ""
        if lid == "baan_talao":
            # the real tank lies past the map's western crop: put it on the
            # nearest land inside the walls, on the hill's west side
            px, pz = nearest_cls(max(x, EDGE + 40), z, {G_LAND, G_GRASS})
            x, z = px + 25.0, pz
            note = "moved east on to the map (the real tank is past the western crop)"
        # facing
        if isinstance(face, float):
            yaw = math.radians(face)
        elif face == "north":
            yaw = math.pi
        elif face == "west":
            yaw = -math.pi / 2
        elif face == "sea":
            s = nearest_cls(x, z, {G_SEA})
            yaw = yaw_towards(x, z, s[0], s[1])
        elif face == "shore":
            s = nearest_cls(x, z, {G_LAND, G_ROAD, G_WALK, G_PROM}, 70.0)
            yaw = yaw_towards(x, z, s[0], s[1])
        else:
            rx, rz, _ = nearest_road(x, z)
            yaw = yaw_towards(x, z, rx, rz)
        if lid in FIXED_YAW:
            yaw = FIXED_YAW[lid]
            face = "fixed"
        # snap the facing to the street direction for buildings (fronts square to the road)
        moved = 0.0
        if placement == "map" and lid not in ("dariya_peer_dargah",):
            best = None
            for r in range(0, SEARCH.get(lid, 72), 4):
                n = 1 if r == 0 else max(6, int(2 * math.pi * r / 6.0))
                for k in range(n):
                    a = 2 * math.pi * k / n
                    px, pz = x + r * math.cos(a), z + r * math.sin(a)
                    yy = yaw
                    if face == "road":
                        rx, rz, _ = nearest_road(px, pz)
                        yy = yaw_towards(px, pz, rx, rz)
                    bad, sea, nn = footprint_cost(px, pz, yy, mn, mx)
                    bad += 1.2 * overlap(px, pz, yy, mn, mx)
                    allow_sea = lid in ("machhi_bandar", "darya_darwaza", "sea_curve_beach")
                    cost = bad * 10.0 + sea * (0.8 if allow_sea else 3.0) + r * 0.6
                    if best is None or cost < best[0]:
                        best = (cost, px, pz, yy, bad, sea, nn)
                if best[4] == 0 and r >= 8 and best[0] < r * 0.6 + 1:
                    break
            _, nx, nz, yaw, bad, sea, nn = best
            occupy(nx, nz, yaw, mn, mx)
            moved = math.hypot(nx - x, nz - z)
            x, z = nx, nz
            if bad:
                note = (note + "; " if note else "") + "%d%% of the footprint still on street or rail" % round(100 * bad / nn)
        dd = district_of(z)
        site = {"id": lid, "name": name, "tier": info["tier"], "placement": placement,
                "district": "bandra" if lid == "sagar_setu" else ("dadar" if lid == "vighnaharta_mandir" else (
                    "harbour" if lid == "pathar_dweep" else dd["id"])),
                "month": 99 if placement == "later" else (0 if placement == "skyline" else int(dd["month"])),
                "x": round(x, 2), "y": 0.0, "z": round(z, 2), "yaw": round(yaw, 4), "zone": zone,
                "zone_r": zone_r, "moved": round(moved, 1), "clear": [], "zones": []}
        if placement == "map":
            pad = 2.0
            cx = (mn[0] + mx[0]) / 2
            cz = (mn[2] + mx[2]) / 2
            c, s = math.cos(yaw), math.sin(yaw)
            wx, wz = x + c * cx + s * cz, z - s * cx + c * cz
            # Vector2.rotated(yaw) in Godot turns the world offset into model space
            site["clear"].append([round(wx, 2), round(wz, 2), round((mx[0] - mn[0]) / 2 + pad, 2),
                                  round((mx[2] - mn[2]) / 2 + pad, 2), round(yaw, 4)])
        if zone:
            site["zones"].append([round(x, 2), round(z, 2), zone_r])
            if lid == "dariya_peer_dargah":
                # the whole causeway is part of the shrine
                for k in range(1, 7):
                    t = 24 + k * 38.0
                    site["zones"].append([round(x + math.sin(yaw) * t, 2), round(z + math.cos(yaw) * t, 2), 14])
        if note:
            site["note"] = note
        sites.append(site)

    # the sea front path for the repeated Sea Curve module: walk the coast of
    # Marine Drive (Nariman Point to the beach) and keep a point every 24 m
    z0, z1 = P(18.9530, 72.82)[1], P(18.9280, 72.82)[1]
    wall = []
    for zz in np.arange(z0, z1, 2.0):
        # from the road side westwards: first sea pixel after the promenade
        xs = None
        for xx in np.arange(size[0] * 0.55, 160, -2.0):
            if cls(xx, zz) == G_SEA and cls(xx + 2, zz) != G_SEA:
                xs = xx + 2.0
                break
        if xs is not None and (not wall or abs(xs - wall[-1][0]) < 40):
            wall.append((xs, zz))
    path = []
    acc = 0.0
    for i in range(1, len(wall)):
        a, b = wall[i - 1], wall[i]
        acc += math.hypot(b[0] - a[0], b[1] - a[1])
        if acc >= 24.0 or i == 1:
            acc = 0.0
            j0, j1 = max(0, i - 4), min(len(wall) - 1, i + 4)
            tx, tz = wall[j1][0] - wall[j0][0], wall[j1][1] - wall[j0][1]
            nx, nz = -tz, tx              # left normal of a north-to-south walk: west, the sea
            if nx > 0:
                nx, nz = -nx, -nz
            yaw = math.atan2(nx, nz)
            # module origin sits on the promenade, 3 m in from the wall
            L = math.hypot(nx, nz) or 1
            path.append([round(b[0] - nx / L * 3.2, 2), round(b[1] - nz / L * 3.2, 2), round(yaw, 4)])
    for s in sites:
        if s["id"] == "sea_curve":
            s["path"] = path
            # anchor (for the name card and the map) on the June part of the curve
            gz = [q for q in path if district_of(q[1])["id"] == "girgaon"]
            s["x"], s["z"] = gz[len(gz) // 2][0], gz[len(gz) // 2][1]
            s["month"] = 6
            s["district"] = "girgaon"
    order = {"girgaon": 0, "fort": 1, "colaba": 2, "mill": 3, "bandra": 4, "harbour": 5, "dadar": 6}
    sites.sort(key=lambda s: (order.get(s["district"], 9), s["id"]))
    out = os.path.join(ROOT, "data/landmarks/sites.json")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w") as f:
        json.dump({"note": "Built by tools/landmarks/place_landmarks.py. Names are invented (rename list).",
                   "sites": sites}, f, indent=1)
    for s in sites:
        print("%-22s %-8s %-7s (%7.1f, %7.1f) yaw %6.1f moved %4.1f %s" % (
            s["id"], s["district"], s["placement"], s["x"], s["z"], math.degrees(s["yaw"]), s["moved"], s.get("note", "")))
    print(len(path), "sea front modules")


if __name__ == "__main__":
    main()
