#!/usr/bin/env python3
"""Turns real walks from the CMU motion capture database into data/anim/walks.json.

  python3 tools/anim/cmu_walks.py --cache /tmp/cmu

The data (mocap.cs.cmu.edu, BVH conversion by B. Hahne) is free for any use,
commercial included; see data/anim/README.md. For each take: find the strides
walked straight at a steady speed, average them into one loop, and store it in
numbers that do not depend on the actor's size (leg lengths, angles), in the
game's axes: the person faces -Z, +X is their right-hand side. Gait (src/actors/
gait.gd) puts each body's own legs on it with IK, so feet stay planted.
"""
import argparse, json, os, sys, urllib.request
import numpy as np

URL = "https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/master/data/%s/%s.bvh"
KEYS = 32
# the takes Gait.STYLES uses
TAKES = ['07_01', '07_12', '09_01', '104_02', '12_01', '16_15', '29_01', '32_01', '35_01', '37_01', '38_01', '39_01', '69_01', '82_11', '91_22', '91_27', '91_31']


def load(take, cache):
    path = os.path.join(cache, take + ".bvh")
    if not os.path.exists(path):
        urllib.request.urlretrieve(URL % (take.split("_")[0].zfill(3), take), path)
    names, parent, offset, stack = [], [], [], []
    lines = open(path).read().split("\n")
    i = 0
    end = False
    while not lines[i].startswith("MOTION"):
        w = lines[i].split()
        if w and w[0] in ("ROOT", "JOINT"):
            names.append(w[1]); parent.append(stack[-1] if stack else -1); offset.append(None); cur = len(names) - 1
        elif w and w[0] == "End":
            end = True
        elif w and w[0] == "{":
            stack.append(-9 if end else cur)
        elif w and w[0] == "}":
            if stack.pop() == -9:
                end = False
        elif w and w[0] == "OFFSET" and not end:
            offset[cur] = [float(x) for x in w[1:4]]
        i += 1
    dt = float(lines[i + 2].split()[-1])
    data = np.array([[float(x) for x in l.split()] for l in lines[i + 3:] if l.strip()])[1:]    # frame 0 is the T-pose
    n = len(data)
    pos, rot = {}, {}
    c = 3
    for j, nm in enumerate(names):
        z, y, x = np.radians(data[:, c]), np.radians(data[:, c + 1]), np.radians(data[:, c + 2])
        c += 3
        r = rz(z) @ ry(y) @ rx(x)
        if parent[j] < 0:
            rot[j], pos[j] = r, data[:, :3]
        else:
            p = parent[j]
            rot[j] = rot[p] @ r
            pos[j] = pos[p] + np.einsum("nij,j->ni", rot[p], np.array(offset[j]))
    return {nm: pos[j] for j, nm in enumerate(names)}, {nm: rot[j] for j, nm in enumerate(names)}, dt


def _m(a, rows):
    out = np.zeros((len(a), 3, 3))
    for i in range(3):
        for j in range(3):
            out[:, i, j] = rows[i][j]
    return out


def rx(a): c, s = np.cos(a), np.sin(a); return _m(a, [[1, 0, 0], [0, c, -s], [0, s, c]])
def ry(a): c, s = np.cos(a), np.sin(a); return _m(a, [[c, 0, s], [0, 1, 0], [-s, 0, c]])
def rz(a): c, s = np.cos(a), np.sin(a); return _m(a, [[c, -s, 0], [s, c, 0], [0, 0, 1]])


def euler(r):
    """Godot's YXZ order, degrees: r = Ry Rx Rz."""
    x = np.arcsin(np.clip(-r[:, 1, 2], -1, 1))
    y = np.arctan2(r[:, 0, 2], r[:, 2, 2])
    z = np.arctan2(r[:, 1, 0], r[:, 1, 1])
    return np.degrees(np.stack([x, y, z], 1))


def smooth(a, w):
    k = np.hanning(w + 2)[1:-1]; k /= k.sum()
    pad = np.concatenate([np.repeat(a[:1], w, 0), a, np.repeat(a[-1:], w, 0)])
    return np.apply_along_axis(lambda v: np.convolve(v, k, "same"), 0, pad)[w:-w]


def convert(take, cache):
    P, R, dt = load(take, cache)
    unit = lambda v: v / np.linalg.norm(v, axis=-1, keepdims=True)
    hip = (P["LeftUpLeg"] + P["RightUpLeg"]) * 0.5
    leg = np.mean([np.linalg.norm(P[s + "Leg"] - P[s + "UpLeg"], axis=1).mean() + np.linalg.norm(P[s + "Foot"] - P[s + "Leg"], axis=1).mean() for s in ("Left", "Right")])
    # heel strikes of the right foot: furthest ahead of the hips
    vel = np.gradient(smooth(hip, 41), dt, axis=0); vel[:, 1] = 0
    head = unit(vel)
    ahead = np.einsum("ni,ni->n", P["RightFoot"] - hip, head)
    w = int(0.2 / dt)
    hits = [i for i in range(w, len(ahead) - w) if ahead[i] == ahead[i - w:i + w + 1].max() and ahead[i] > 0.12 * leg]
    strides = []
    for a, b in zip(hits, hits[1:]):
        if not 0.45 < (b - a) * dt < 1.8:
            continue
        d = hip[b] - hip[a]; d[1] = 0
        turn = np.degrees(np.arccos(np.clip(head[a:b] @ unit(d), -1, 1))).max()
        strides.append([a, b, np.linalg.norm(d) / ((b - a) * dt), turn])
    if not strides:
        return None
    med = np.median([s[2] for s in strides])
    good = [s for s in strides if abs(s[2] - med) < 0.1 * med and s[3] < 14.0] or [min(strides, key=lambda s: s[3])]
    acc = []
    for a, b, v, _t in good[:6]:
        n = b - a
        idx = np.linspace(a, b, KEYS + 1)
        at = lambda arr: np.stack([np.interp(idx, np.arange(len(arr)), arr[:, k]) for k in range(arr.shape[1])], 1)
        d = hip[b] - hip[a]; d[1] = 0
        f = unit(d); right = np.cross(f, [0, 1, 0])
        M = np.stack([right, [0, 1, 0], -f])
        Q = np.diag([-1.0, 1.0, -1.0])
        t = np.linspace(0, 1, KEYS + 1)[:, None]
        ref = hip[a] * [1, 0, 1] + d * t
        mid = (at(hip) - ref) @ M.T
        ref = ref + (M.T @ (mid[:-1].mean(0) * [1, 0, 1]))
        loc = lambda nm: (at(P[nm]) - ref) @ M.T / leg
        g = {}
        for nm in ("Hips", "Spine", "Spine1", "Neck1", "Head"):
            r = R[nm]
            m = np.stack([np.interp(idx, np.arange(len(r)), r[:, i, j]) for i in range(3) for j in range(3)], 1).reshape(-1, 3, 3)
            u_, _, vt = np.linalg.svd(m)
            g[nm] = M @ (u_ @ vt) @ Q.T
        row = {"pel": (at(hip) - ref) @ M.T / leg, "speed": v / leg, "secs": n * dt}
        tr = lambda x: np.transpose(x, (0, 2, 1))
        row["rot"] = np.concatenate([euler(g["Hips"]), euler(tr(g["Hips"]) @ g["Spine"]), euler(tr(g["Spine"]) @ g["Spine1"]),
                                     euler(tr(g["Spine1"]) @ g["Neck1"]), euler(tr(g["Neck1"]) @ g["Head"])], 1)
        for k, s in enumerate(("Right", "Left")):
            row["ank%d" % k] = loc(s + "Foot")
            row["knee%d" % k] = loc(s + "Leg") - loc(s + "UpLeg")
            row["toe%d" % k] = loc(s + "ToeBase") - loc(s + "Foot")
            row["ua%d" % k] = unit(loc(s + "ForeArm") - loc(s + "Arm"))
            row["fa%d" % k] = unit(loc(s + "Hand") - loc(s + "ForeArm"))
        acc.append(row)
    A = {k: np.mean([r[k] for r in acc], 0) for k in acc[0]}
    ramp = np.linspace(0, 1, KEYS + 1)[:, None]
    for k in A:                       # close the loop
        if np.ndim(A[k]) == 2:
            A[k] = (A[k] - (A[k][-1] - A[k][0]) * (ramp - 0.5))[:-1]
    out = {"take": take, "strides": len(good), "speed": float(A["speed"]), "secs": float(A["secs"]), "leg_in": float(leg)}
    keys = []
    pitch = []
    for k in range(2):
        t = A["toe%d" % k]
        p = np.degrees(np.arctan2(t[:, 1], np.hypot(t[:, 0], t[:, 2])))
        yaw = np.degrees(np.arctan2(-t[:, 0], -t[:, 2]))
        a = A["ank%d" % k]
        st = [i for i in range(KEYS) if 0.10 < ((i / KEYS - 0.5 * k) % 1) < 0.35]
        p = p - np.median(p[st])
        a[:, 1] -= np.median(a[st, 1])       # height over the standing ankle
        A["ank%d" % k], pitch = a, pitch + [p]
        A["yaw%d" % k] = np.full(KEYS, np.median(yaw[st]))
    # hip height over the standing ankle, in legs
    h = A["pel"][:, 1]
    st0 = np.mean([np.median([ (hip[i, 1] - min(P["LeftFoot"][i, 1], P["RightFoot"][i, 1])) for i in range(a, b)]) for a, b, *_ in good[:6]]) / leg
    h = h - h.mean() + st0
    A["pel"][:, 1] = h - 1.0
    rot = A["rot"]
    out["mean_rot"] = rot.mean(0).round(1).tolist()
    rot = rot - rot.mean(0)
    for i in range(KEYS):
        r3 = lambda v, d=4: [round(float(x), d) for x in v]
        keys.append(r3(A["pel"][i]) + r3(rot[i], 2)
            + sum([r3(A["ank%d" % k][i]) + [round(float(pitch[k][i]), 1), round(float(A["yaw%d" % k][i]), 1)] + r3(A["knee%d" % k][i], 3) for k in range(2)], [])
            + sum([r3(A["ua%d" % k][i], 3) + r3(A["fa%d" % k][i], 3) for k in range(2)], []))
    out["keys"] = keys
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", default="/tmp/cmu"); ap.add_argument("--out", default="data/anim/walks.json");
    a = ap.parse_args()
    os.makedirs(a.cache, exist_ok=True); os.makedirs(os.path.dirname(a.out), exist_ok=True)
    res = {}
    for name in TAKES:
        c = convert(name, a.cache)
        if c is None:
            print(name, "no strides"); continue
        res[name] = c
        K = np.array(c["keys"])
        print("%-7s n%d speed %.2f m/s cad %3.0f/min stride %.2f bob %.3f sway %.3f back %.2f front %.2f yaw %4.0f %4.0f pel_y %.3f arm %3.0f %3.0f abd %3.0f %3.0f elbow %3.0f %3.0f" % (name, c["strides"], c["speed"] * .86, 120 / c["secs"],
            c["speed"] * c["secs"] * .86, np.ptp(K[:, 1]) * .86, np.ptp(K[:, 0]) * .86, K[:, 20].max(), -K[:, 20].min(), K[0, 22], K[0, 30], K[:, 1].mean(),
            *[np.degrees(np.ptp(np.arctan2(-K[:, 34 + 6 * k + 2], -K[:, 34 + 6 * k + 1]))) for k in range(2)],
            *[np.degrees(np.mean(np.arcsin(K[:, 34 + 6 * k] * (1 - 2 * k)))) for k in range(2)],
            *[np.degrees(np.mean(np.arccos(np.clip((K[:, 34 + 6 * k:37 + 6 * k] * K[:, 37 + 6 * k:40 + 6 * k]).sum(1), -1, 1)))) for k in range(2)]))
    json.dump({"source": "CMU Graphics Lab Motion Capture Database, mocap.cs.cmu.edu", "clips": res}, open(a.out, "w"), separators=(",", ":"))


main()
