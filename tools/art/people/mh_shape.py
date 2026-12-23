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
ETHNIC = {"caucasian": 0.78, "african": 0.06, "asian": 0.16}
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
    verts, uvs, faces, fuv, groups = [], [], [], [], []
    g = None
    for line in open(path):
        if line.startswith("v "):
            verts.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("vt "):
            uvs.append([float(x) for x in line.split()[1:3]])
        elif line.startswith("g "):
            g = line.split()[1]
        elif line.startswith("f "):
            ps = [p.split("/") for p in line.split()[1:]]
            faces.append([int(p[0]) - 1 for p in ps])
            fuv.append([int(p[1]) - 1 if len(p) > 1 and p[1] else 0 for p in ps])
            groups.append(g)
    return np.array(verts), faces, groups, np.array(uvs), fuv


# Face shape per body type, so the eight bodies are eight different people
# rather than one face at eight weights: MakeHuman CC0 detail targets
# (name, weight). "-incr"/"-decr" pairs: positive weight picks the first name.
FACES = {
    "male":         [("nose/nose-scale-horiz-incr", 0.25), ("nose/nose-hump-incr", 0.3), ("chin/chin-prominent-incr", 0.3),
                     ("mouth/mouth-lowerlip-volume-incr", 0.3), ("eyebrows/eyebrows-trans-down", 0.3), ("cheek/l-cheek-bones-incr", 0.2), ("cheek/r-cheek-bones-incr", 0.2)],
    "male_thin":    [("nose/nose-scale-vert-incr", 0.45), ("nose/nose-point-width-decr", 0.4), ("chin/chin-width-decr", 0.5),
                     ("cheek/l-cheek-volume-decr", 0.6), ("cheek/r-cheek-volume-decr", 0.6), ("mouth/mouth-scale-horiz-incr", 0.3)],
    "male_heavy":   [("nose/nose-flaring-incr", 0.6), ("nose/nose-scale-horiz-incr", 0.5), ("chin/chin-width-incr", 0.6),
                     ("mouth/mouth-upperlip-volume-incr", 0.4), ("eyes/l-eye-bag-incr", 0.5), ("eyes/r-eye-bag-incr", 0.5)],
    "male_strong":  [("chin/chin-jaw-drop-incr", 0.3), ("chin/chin-width-incr", 0.4), ("nose/nose-greek-incr", 0.4),
                     ("eyebrows/eyebrows-angle-down", 0.5), ("mouth/mouth-scale-horiz-decr", 0.2)],
    "male_old":     [("nose/nose-point-down", 0.6), ("nose/nose-scale-vert-incr", 0.4), ("mouth/mouth-angles-down", 0.6),
                     ("mouth/mouth-laugh-lines-in", 0.8), ("eyes/l-eye-bag-incr", 0.8), ("eyes/r-eye-bag-incr", 0.8), ("cheek/l-cheek-volume-decr", 0.4), ("cheek/r-cheek-volume-decr", 0.4)],
    "female":       [("nose/nose-scale-horiz-decr", 0.3), ("nose/nose-point-up", 0.3), ("mouth/mouth-lowerlip-volume-incr", 0.5),
                     ("mouth/mouth-upperlip-volume-incr", 0.3), ("chin/chin-width-decr", 0.3), ("eyes/l-eye-scale-incr", 0.25), ("eyes/r-eye-scale-incr", 0.25), ("mouth/mouth-angles-up", 0.3)],
    "female_heavy": [("nose/nose-flaring-incr", 0.4), ("cheek/l-cheek-volume-incr", 0.6), ("cheek/r-cheek-volume-incr", 0.6),
                     ("chin/chin-width-incr", 0.4), ("mouth/mouth-angles-up", 0.4)],
    "female_old":   [("nose/nose-point-down", 0.4), ("mouth/mouth-laugh-lines-in", 0.7), ("mouth/mouth-angles-down", 0.3),
                     ("eyes/l-eye-bag-incr", 0.7), ("eyes/r-eye-bag-incr", 0.7), ("cheek/l-cheek-volume-decr", 0.5), ("cheek/r-cheek-volume-decr", 0.5)],
}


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
    v, faces, groups, _uv, _fuv = load_obj(os.path.join(base, "3dobjs", "base.obj"))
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
    for name, w in FACES.get(spec_name(spec), []):
        add(os.path.join(base, "targets", name + ".target"), w)
    # joints: centre of each joint-* helper group
    joints = {}
    for gname in set(groups):
        if gname and gname.startswith("joint-"):
            ids = sorted({k for f, g in zip(faces, groups) if g == gname for k in f})
            joints[gname[6:]] = v[ids].mean(0)
    return v, faces, groups, joints


def spec_name(spec):
    for k, s in BODIES.items():
        if s == spec:
            return k
    return ""


def to_godot(p):
    # MakeHuman: decimetres, y up, faces +Z. Godot: metres, faces -Z.
    q = p * 0.1
    return np.stack([-q[..., 0], q[..., 1], -q[..., 2]], -1)


def main():
    mh, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for body, spec in BODIES.items():
        if len(sys.argv) > 3 and body not in sys.argv[3:]:
            continue
        v, faces, groups, joints = shape(mh, spec)
        v = to_godot(v)
        jn = {k: to_godot(p) for k, p in joints.items()}
        ground = v[[k for f, g in zip(faces, groups) if g == "body" for k in f]][:, 1].min()
        v[:, 1] -= ground
        for k in jn:
            jn[k] = jn[k] - np.array([0, ground, 0])
        _, _, _, uvs, fuv = load_obj(os.path.join(mh, "makehuman", "data", "3dobjs", "base.obj"))
        parts = {}
        uv_tris = []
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
            if name == "body":
                # per-corner MakeHuman UVs for the body (skin masks, see face_masks.py)
                for f, g, fu in zip(faces, groups, fuv):
                    if g != name:
                        continue
                    uv_tris.append([fu[0], fu[1], fu[2]])
                    if len(fu) == 4:
                        uv_tris.append([fu[0], fu[2], fu[3]])
        np.savez(os.path.join(out, "%s.npz" % body),
                 **{"%s_v" % k: p[0] for k, p in parts.items()},
                 **{"%s_f" % k: p[1] for k, p in parts.items()},
                 body_uv=uvs, body_ft=np.array(uv_tris),
                 joint_names=np.array(list(jn.keys())), joint_pos=np.array(list(jn.values())))
        h = parts["body"][0][:, 1].max()
        print(body, "height %.3f m" % h, {k: (len(p[0]), len(p[1])) for k, p in parts.items()})


if __name__ == "__main__":
    main()
