#!/usr/bin/env python3
"""Stage 1 of the people pipeline: shape the MakeHuman base mesh (CC0).

Reads makehuman/data/3dobjs/base.obj and the macrodetail targets from a
MakeHuman checkout, blends a young South Asian adult (male or female), converts
to Godot space (metres, feet on y = 0, facing -Z) and writes an intermediate
.npz with the body, hair cap, skirt and eye meshes plus joint centres.

    python3 mh_shape.py <makehuman checkout> <out dir>
"""
import os
import sys
import numpy as np

# ethnic blend for the macro targets (MakeHuman's three ethnic sliders)
ETHNIC = {"caucasian": 0.5, "african": 0.3, "asian": 0.2}
# Body types: sex, age (0 young ~25, 1 MakeHuman "old" ~90), weight, muscle and
# height in -1..1 (MakeHuman's height targets are strong: keep it small). Variety in build is most of what makes a street read as people.
BODIES = {
    "male":         ("male", 0.0, 0.0, 0.0, 0.0),
    "male_thin":    ("male", 0.0, -0.8, -0.2, 0.06),
    "male_heavy":   ("male", 0.25, 0.85, 0.0, -0.02),
    "male_strong":  ("male", 0.1, 0.2, 0.9, 0.0),
    "male_old":     ("male", 0.55, 0.2, -0.3, 0.0),
    "female":       ("female", 0.0, 0.0, 0.0, 0.0),
    "female_heavy": ("female", 0.3, 0.8, 0.0, 0.0),
    "female_old":   ("female", 0.6, 0.3, -0.3, 0.0),
}
KEEP = ["body", "helper-hair", "helper-skirt", "helper-l-eye", "helper-r-eye"]


def load_obj(path):
    verts, faces, groups = [], [], []
    g = None
    for line in open(path):
        if line.startswith("v "):
            verts.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("g "):
            g = line.split()[1]
        elif line.startswith("f "):
            idx = [int(p.split("/")[0]) - 1 for p in line.split()[1:]]
            faces.append(idx)
            groups.append(g)
    return np.array(verts), faces, groups


def load_target(path):
    d = []
    for line in open(path):
        if line[:1].isdigit():
            p = line.split()
            d.append((int(p[0]), float(p[1]), float(p[2]), float(p[3])))
    if not d:   # the average-muscle, average-weight target is empty
        return np.zeros(0, int), np.zeros((0, 3))
    a = np.array(d)
    return a[:, 0].astype(int), a[:, 1:]


def _levels(x):
    """Weights over (min, average, max) for a value in -1..1."""
    if x >= 0:
        return {"min": 0.0, "average": 1.0 - x, "max": x}
    return {"min": -x, "average": 1.0 + x, "max": 0.0}


def shape(mh, spec):
    sex, age, weight, muscle, height = spec
    base = os.path.join(mh, "makehuman", "data")
    v, faces, groups = load_obj(os.path.join(base, "3dobjs", "base.obj"))
    v = v.copy()
    tdir = os.path.join(base, "targets", "macrodetails")
    ages = {"young": 1.0 - age, "old": age}

    def add(path, w):
        if w <= 1e-4:
            return
        i, d = load_target(path)
        v[i] += d * w

    for ag, aw in ages.items():
        for eth, w in ETHNIC.items():
            add(os.path.join(tdir, "%s-%s-%s.target" % (eth, sex, ag)), w * aw)
        for mu, mw in _levels(muscle).items():
            for we, ww in _levels(weight).items():
                add(os.path.join(tdir, "universal-%s-%s-%smuscle-%sweight.target" % (sex, ag, mu, we)), aw * mw * ww)
        hk = "max" if height > 0 else "min"
        add(os.path.join(tdir, "height", "%s-%s-averagemuscle-averageweight-%sheight.target" % (sex, ag, hk)), aw * abs(height))
    # joints: centre of each joint-* helper group
    joints = {}
    for gname in set(groups):
        if gname and gname.startswith("joint-"):
            ids = sorted({k for f, g in zip(faces, groups) if g == gname for k in f})
            joints[gname[6:]] = v[ids].mean(0)
    return v, faces, groups, joints


def to_godot(p):
    # MakeHuman: decimetres, y up, faces +Z. Godot: metres, faces -Z.
    q = p * 0.1
    return np.stack([-q[..., 0], q[..., 1], -q[..., 2]], -1)


def main():
    mh, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for body, spec in BODIES.items():
        v, faces, groups, joints = shape(mh, spec)
        v = to_godot(v)
        jn = {k: to_godot(p) for k, p in joints.items()}
        ground = v[[k for f, g in zip(faces, groups) if g == "body" for k in f]][:, 1].min()
        v[:, 1] -= ground
        for k in jn:
            jn[k] = jn[k] - np.array([0, ground, 0])
        parts = {}
        for name in KEEP:
            fl = [f for f, g in zip(faces, groups) if g == name]
            ids = sorted({k for f in fl for k in f})
            remap = {o: n for n, o in enumerate(ids)}
            tris = []
            for f in fl:
                ff = [remap[k] for k in f]
                tris.append([ff[0], ff[1], ff[2]])
                if len(ff) == 4:
                    tris.append([ff[0], ff[2], ff[3]])
            parts[name] = (v[ids], np.array(tris))
        np.savez(os.path.join(out, "%s.npz" % body),
                 **{"%s_v" % k: p[0] for k, p in parts.items()},
                 **{"%s_f" % k: p[1] for k, p in parts.items()},
                 joint_names=np.array(list(jn.keys())), joint_pos=np.array(list(jn.values())))
        h = parts["body"][0][:, 1].max()
        print(body, "height %.3f m" % h, {k: (len(p[0]), len(p[1])) for k, p in parts.items()})


if __name__ == "__main__":
    main()
