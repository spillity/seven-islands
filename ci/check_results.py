#!/usr/bin/env python3
"""Check bench summary.json files against the benchmark pass marks.

Usage: check_results.py [--device] DIR [DIR ...]

Without --device (desktop CI on a software renderer) only the marks that do
not depend on the phone are enforced: draw calls, triangles, double loads,
resident blocks, crashes. With --device (Firebase Test Lab results) the
frame-time, memory and heat marks are enforced too.
Writes a Markdown table to $GITHUB_STEP_SUMMARY when set.
"""
import json
import os
import sys

BUDGET = [
    # key, op, limit, label, device_only, routes (None = all)
    ("max_draw_calls", "<=", 250, "Draw calls per frame", False, None),
    # PC first (Aarsh, Dec 19 2026): the gate is the PC budget; the phone tier's
    # 200k is reported for the later scaled-down mobile build
    ("max_triangles", "<=", 1_000_000, "Triangles per frame (PC)", False, None),
    ("max_triangles", "<=", 200_000, "Triangles per frame (phone tier)", True, None),
    ("double_loads", "==", 0, "Blocks loaded twice", False, None),
    ("max_resident_blocks", "<=", 12, "Blocks in memory", False, None),
    ("median_fps", ">=", 29.5, "Median fps (30 cap)", True, ("walk", "drive")),
    ("one_percent_low_fps", ">=", 25, "1% low fps", True, ("walk", "drive")),
    ("share_over_50ms", "<", 0.01, "Frames over 50ms", True, ("walk", "drive")),
    ("mean_frame_ms", "<=", 23.0, "Avg frame, cap off", True, ("headroom",)),
    ("slowest_block_load_ms", "<", 3000, "Slowest block load", True, ("drive",)),
    ("peak_static_mb", "<=", 1200, "Peak engine memory", True, ("soak",)),
    ("late_median_fps", ">=", 29.5, "Median fps, last 5 min", True, ("soak",)),
]
HITCH = {"walk": 0, "drive": 2}


def check(op, v, lim):
    return {"<=": v <= lim, "<": v < lim, ">=": v >= lim, "==": v == lim}[op]


def main(argv):
    device = "--device" in argv
    dirs = [a for a in argv if not a.startswith("--")]
    rows, failed = [], False
    for d in dirs:
        path = os.path.join(d, "summary.json")
        if not os.path.exists(path):
            rows.append((d, "summary.json", "missing (crash or timeout?)", "-", False))
            failed = True
            continue
        s = json.load(open(path))
        route = s.get("route", "?")
        for key, op, lim, label, dev_only, routes in BUDGET:
            if routes and route not in routes:
                continue
            if dev_only and not device:
                if key in s:
                    rows.append((route, label, f"{s[key]:.3g}", f"{op} {lim} (phone only)", None))
                continue
            v = s.get(key)
            ok = v is not None and check(op, v, lim)
            failed |= not ok
            rows.append((route, label, "n/a" if v is None else f"{v:.4g}", f"{op} {lim}", ok))
        if device and route in HITCH:
            v = s.get("hitches_over_100ms", 99)
            ok = v <= HITCH[route]
            failed |= not ok
            rows.append((route, "Hitches over 100ms", str(v), f"<= {HITCH[route]}", ok))
    lines = ["| Route | Metric | Value | Mark | Result |", "|---|---|---|---|---|"]
    for r, label, v, mark, ok in rows:
        res = "info" if ok is None else ("pass" if ok else "**FAIL**")
        lines.append(f"| {r} | {label} | {v} | {mark} | {res} |")
    table = "\n".join(lines)
    print(table)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
            f.write("## Seven Islands bench\n\n" + table + "\n")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
