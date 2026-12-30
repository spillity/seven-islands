#!/usr/bin/env python3
"""Build the 38 Mumbai landmarks of Bombay Tera Adda in headless Blender.

    pip install bpy==5.3.1
    python3 tools/art/landmarks/build_landmarks.py <repo root> [ids...]

Every landmark is modelled from the kit in lkit.py (Gothic, Indo-Saracenic,
Art Deco and props) plus one to three signature pieces of its own. Models are
in game metres: heights about 0.8x real, footprints squeezed to fit the
half-scale map. Names are invented (rename list); modern and trademarked
buildings are only "inspired by" (likeness levels in
research/landmarks/landmarks.md). Output:

    art/landmarks/<id>.glb        mesh, vertex colour = palette x baked AO
    art/landmarks/index.json      tris, bounds and collision boxes per id

Front of every model faces +Z; tools/landmarks/place_landmarks.py turns it
towards the street, the sea or the maidan.
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402,F401  (bpy first)

import lkit  # noqa: E402
import lexport  # noqa: E402
import models  # noqa: E402


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    ids = sys.argv[2:] or list(models.REGISTRY)
    out_dir = os.path.join(root, "art", "landmarks")
    os.makedirs(out_dir, exist_ok=True)
    idx_path = os.path.join(out_dir, "index.json")
    index = json.load(open(idx_path)) if os.path.exists(idx_path) else {}
    for lid in ids:
        fn, tier = models.REGISTRY[lid]
        t0 = time.time()
        lkit.reset(abs(hash(lid)) % 9973)
        fn()
        m = lkit.M
        info = lexport.finish(m, lid, os.path.join(out_dir, lid + ".glb"))
        info["tier"] = tier
        info["solids"] = m.solids
        index[lid] = info
        print("%-16s tier %s %7d tris  %5.1fs  size %s" % (lid, tier, info["tris"], time.time() - t0,
              [round(info["max"][k] - info["min"][k], 1) for k in range(3)]), flush=True)
    with open(idx_path, "w") as f:
        json.dump(dict(sorted(index.items())), f, indent=1)


if __name__ == "__main__":
    main()
