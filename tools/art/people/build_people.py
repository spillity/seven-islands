#!/usr/bin/env python3
"""Stage 2 of the people pipeline: decimate, rig, pose and export.

Runs Blender headless as a Python module (`pip install bpy`). For each body
from mh_shape.py it decimates the MakeHuman mesh to a phone budget, builds an
armature with the game's 20 bone names, skins it with Blender's bone-heat
automatic weights, poses arms and legs straight down (the game's rest pose)
and bakes that in, then writes tools/art/people/bodies/<body>.json.gz, which
tools/art/reel/body.py dresses (build_looks.py makes the game meshes).

    python3 build_people.py <npz dir> <repo root>

Output per body: verts, normals, tris, bones (top 4 index + weight per vertex),
region per vertex (skin, top, bottom, shoes, hair, eye), and the bone heads.
"""
import gzip
import json
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix, kdtree

# body, skirt, hair, eye triangles per level:
#   _hd    PC tier: Adi, his friend and the mission givers (MakeHuman's full
#          26.7k-triangle body, hair cap subdivided for a smooth silhouette)
#   ""     PC street NPCs, phone heroes
#   _lite  phone street NPCs, PC crowd
#   _crowd phone crowd
LEVELS = {"_hd": (40000, 1368, 1600, 140), "": (5200, 400, 400, 140)}
# Slimmer below the chin and a slightly smaller head than MakeHuman's average:
# (width and depth, head size). Same for everybody on a body, because walks,
# seats and crowd poses all share the body's bone positions.
TRIM = {"male": (.90, .95), "male_thin": (.93, .96), "male_heavy": (.94, .97), "male_strong": (.92, .95), "male_old": (.93, .96),
        "female": (.92, .95), "female_heavy": (.95, .97), "female_old": (.94, .97)}

# game bone list: name, parent, (head joint, tail joint or offset)
BONES = [
    ("Root", -1, None, None),
    ("Hips", 0, "pelvis", "spine-3"),
    ("Spine", 1, "spine-3", "spine-1"),
    ("Chest", 2, "spine-1", "neck"),
    ("Neck", 3, "neck", "head"),
    ("Head", 4, "head", "head-2"),
    ("L_Shoulder", 3, "r-clavicle", "r-shoulder"),
    ("L_UpperArm", 6, "r-shoulder", "r-elbow"),
    ("L_LowerArm", 7, "r-elbow", "r-hand"),
    ("L_Hand", 8, "r-hand", "r-hand-3"),
    ("R_Shoulder", 3, "l-clavicle", "l-shoulder"),
    ("R_UpperArm", 10, "l-shoulder", "l-elbow"),
    ("R_LowerArm", 11, "l-elbow", "l-hand"),
    ("R_Hand", 12, "l-hand", "l-hand-3"),
    ("L_UpperLeg", 1, "r-upper-leg", "r-knee"),
    ("L_LowerLeg", 14, "r-knee", "r-ankle"),
    ("L_Foot", 15, "r-ankle", "r-foot-2"),
    ("R_UpperLeg", 1, "l-upper-leg", "l-knee"),
    ("R_LowerLeg", 17, "l-knee", "l-ankle"),
    ("R_Foot", 18, "l-ankle", "l-foot-2"),
]
REGION = {"skin": 0, "top": 1, "bottom": 2, "shoes": 3, "hair": 4, "eye": 5, "skirt": 6}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_obj(name, v, f, uv=None, ft=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in v], [], [tuple(t) for t in f])
    if uv is not None:
        # per-corner MakeHuman UVs (skin masks); from_pydata keeps face order
        lay = me.uv_layers.new(name="mh")
        corner = np.asarray(uv)[np.asarray(ft)].reshape(-1, 2)
        lay.data.foreach_set("uv", corner.ravel())
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def select_only(obs, active):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active


def decimate(ob, tris, symmetric=True):
    # merge the MakeHuman seams first so decimation keeps one surface
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bm.to_mesh(ob.data)
    bm.free()
    n = len(ob.data.polygons)
    if n <= tris:
        return
    m = ob.modifiers.new("dec", "DECIMATE")
    m.ratio = tris / n
    m.use_symmetry = symmetric
    m.symmetry_axis = "X"
    select_only([ob], ob)
    bpy.ops.object.modifier_apply(modifier="dec")


def build(npz_path, out_path, body_tris, skirt_tris, hair_tris, eye_tris):
    clear()
    d = np.load(npz_path)
    jn = [str(x) for x in d["joint_names"]]
    jp = {k: d["joint_pos"][i] for i, k in enumerate(jn)}
    has_uv = "body_uv" in d.files
    body = make_obj("body", d["body_v"], d["body_f"], d["body_uv"] if has_uv else None, d["body_ft"] if has_uv else None)
    decimate(body, body_tris)
    skirt = make_obj("skirt", d["helper-skirt_v"], d["helper-skirt_f"])
    decimate(skirt, skirt_tris)
    hair = make_obj("hair", d["helper-hair_v"], d["helper-hair_f"])
    if hair_tris > len(hair.data.polygons) * 2:
        sub = hair.modifiers.new("sub", "SUBSURF")
        sub.levels = 1
        select_only([hair], hair)
        bpy.ops.object.modifier_apply(modifier="sub")
    decimate(hair, hair_tris)
    eyes = [make_obj("eye_l", d["helper-l-eye_v"], d["helper-l-eye_f"]),
            make_obj("eye_r", d["helper-r-eye_v"], d["helper-r-eye_f"])]
    for e in eyes:
        decimate(e, eye_tris, symmetric=False)

    # armature from the joint centres
    arm_data = bpy.data.armatures.new("rig")
    arm = bpy.data.objects.new("rig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    select_only([arm], arm)
    bpy.ops.object.mode_set(mode="EDIT")
    ebs = []
    for name, parent, h, t in BONES:
        eb = arm_data.edit_bones.new(name)
        if h is None:
            eb.head, eb.tail = Vector((0, 0, 0)), Vector((0, 0.1, 0))
            eb.use_deform = False
        else:
            eb.head = Vector(jp[h])
            tail = Vector(jp[t])
            if name.endswith("Hand"):
                tail = eb.head + (tail - eb.head).normalized() * 0.09
            if name == "Head":
                tail = eb.head + Vector((0, 0.2, 0))
            eb.tail = tail
        if parent >= 0:
            eb.parent = ebs[parent]
        ebs.append(eb)
    bpy.ops.object.mode_set(mode="OBJECT")

    # bone-heat automatic weights on the body
    select_only([body, arm], arm)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    # accessories copy the body's weights (nearest surface), eyes ride the head
    for ob in [skirt, hair]:
        for g in body.vertex_groups:
            ob.vertex_groups.new(name=g.name)
        dt = ob.modifiers.new("dt", "DATA_TRANSFER")
        dt.object = body
        dt.use_vert_data = True
        dt.data_types_verts = {"VGROUP_WEIGHTS"}
        dt.vert_mapping = "POLYINTERP_NEAREST"
        dt.layers_vgroup_select_src = "ALL"
        dt.layers_vgroup_select_dst = "NAME"
        select_only([ob], ob)
        bpy.ops.object.modifier_apply(modifier="dt")
    for ob in eyes:
        g = ob.vertex_groups.new(name="Head")
        g.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
    for ob in [skirt, hair] + eyes:
        m = ob.modifiers.new("arm", "ARMATURE")
        m.object = arm
        ob.parent = arm

    # pose: arms hang straight down a little out from the hips, legs straight
    # with feet under the hips; then bake it in as the rest pose
    select_only([arm], arm)
    bpy.ops.object.mode_set(mode="POSE")

    def aim(bone, target_dir):
        pb = arm.pose.bones[bone]
        bpy.context.view_layer.update()
        cur = (pb.tail - pb.head).normalized()
        rot = cur.rotation_difference(Vector(target_dir).normalized()).to_matrix()
        m = pb.matrix.to_3x3()
        local = m.inverted() @ rot @ m
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = local.to_quaternion() @ pb.rotation_quaternion
        bpy.context.view_layer.update()

    for side, sx in [("L", 1.0), ("R", -1.0)]:
        aim(side + "_UpperArm", (0.13 * sx, -1.0, 0.02))
        aim(side + "_LowerArm", (0.06 * sx, -1.0, -0.06))
        aim(side + "_Hand", (0.02 * sx, -1.0, 0.0))
        aim(side + "_UpperLeg", (0.02 * sx, -1.0, 0.0))
        aim(side + "_LowerLeg", (0.0, -1.0, 0.02))
    bpy.ops.object.mode_set(mode="OBJECT")
    meshes = {"body": body, "skirt": skirt, "hair": hair, "eye_l": eyes[0], "eye_r": eyes[1]}
    for ob in meshes.values():
        select_only([ob], ob)
        for m in list(ob.modifiers):
            if m.type == "ARMATURE":
                bpy.ops.object.modifier_apply(modifier=m.name)
    select_only([arm], arm)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply()
    bpy.ops.object.mode_set(mode="OBJECT")

    # a smoothed copy of the posed body: clothes drape over it instead of
    # shrink-wrapping every muscle (PeopleMesh blends towards it on cloth)
    smooth = smoothed_coords(body, int(min(120, max(4, len(body.data.polygons) * 0.004))))
    names = [n for n, _, _, _ in BONES]
    heads = [list(arm.data.bones[n].head_local) for n in names]
    out = {"bones": names, "heads": heads, "parts": {}}
    for key, ob in meshes.items():
        idx = {g.index: names.index(g.name) for g in ob.vertex_groups if g.name in names}
        ob.data.calc_loop_triangles() if hasattr(ob.data, "calc_loop_triangles") else None
        verts, normals, wb, ww = [], [], [], []
        if key == "body" and ob.data.uv_layers:
            out["parts"][key] = export_uv(ob, idx, smooth)
            continue
        for v in ob.data.vertices:
            gs = sorted(((g.weight, idx[g.group]) for g in v.groups if g.group in idx and g.weight > 0.002), reverse=True)[:4]
            tot = sum(w for w, _ in gs) or 1.0
            gs = [(w / tot, b) for w, b in gs] + [(0.0, 0)] * (4 - len(gs))
            if not any(w > 0 for w, _ in gs):
                gs = [(1.0, 5 if key != "skirt" else 1)] + [(0.0, 0)] * 3
            verts.append([round(c, 4) for c in v.co])
            normals.append([round(c, 3) for c in v.normal])
            wb.append([b for _, b in gs])
            ww.append([round(w, 3) for w, _ in gs])
        out["parts"][key] = {"verts": verts, "normals": normals, "tris": tris_of(ob).tolist(),
                             "bones": wb, "weights": ww}
    out["parts"].pop("skirt"), out["parts"].pop("hair")
    out["parts"]["body"].pop("smooth", None)
    trim(out, *TRIM.get(os.path.basename(npz_path)[:-4], (1.0, 1.0)))
    with open(out_path, "wb") as f:
        f.write(gzip.compress(json.dumps(out, separators=(",", ":")).encode(), 9, mtime=0))
    print(os.path.basename(out_path), {k: (len(p["verts"]), len(p["tris"])) for k, p in out["parts"].items()})


def trim(out, slim, head):
    """Scale the trunk and limbs sideways, and the head about the neck."""
    heads = np.array(out["heads"], float)
    neck_y, o = heads[4][1], heads[5].copy()
    for part in [out] + list(out["parts"].values()):
        a = np.array(part["heads"] if part is out else part["verts"], float)
        k = 1 - (1 - slim) * np.clip((neck_y + .03 - a[:, 1]) / .10, 0, 1)
        a[:, 0] *= k
        a[:, 2] *= k
        h = np.clip((a[:, 1] - o[1] + .06) / .07, 0, 1)[:, None]
        a += (a - o) * (head - 1) * h
        part["heads" if part is out else "verts"] = np.round(a, 5).tolist()


def _skin(v, idx, key):
    gs = sorted(((g.weight, idx[g.group]) for g in v.groups if g.group in idx and g.weight > 0.002), reverse=True)[:4]
    tot = sum(w for w, _ in gs) or 1.0
    gs = [(w / tot, b) for w, b in gs] + [(0.0, 0)] * (4 - len(gs))
    if not any(w > 0 for w, _ in gs):
        gs = [(1.0, 5 if key != "skirt" else 1)] + [(0.0, 0)] * 3
    return [b for _, b in gs], [round(w, 3) for w, _ in gs]


def smoothed_coords(ob, iterations):
    m = ob.modifiers.new("sm", "SMOOTH")
    m.factor = 0.9
    m.iterations = iterations
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    co = [tuple(v.co) for v in ev.data.vertices]
    ob.modifiers.remove(m)
    return co


def export_uv(ob, idx, smooth=None):
    """Body with MakeHuman UVs: one output vertex per (vertex, uv) pair, so
    UV seams stay sharp and everything else stays welded."""
    me = ob.data
    lay = me.uv_layers.active.data
    remap = {}
    verts, normals, uvs, wb, ww, tris, sm = [], [], [], [], [], [], []
    for p in me.polygons:
        ids = []
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            u = lay[li].uv
            k = (vi, round(u[0], 4), round(u[1], 4))
            if k not in remap:
                remap[k] = len(verts)
                v = me.vertices[vi]
                verts.append([round(c, 4) for c in v.co])
                normals.append([round(c, 3) for c in v.normal])
                uvs.append([round(u[0], 4), round(u[1], 4)])
                if smooth is not None:
                    sm.append([round(c, 4) for c in smooth[vi]])
                b, w = _skin(v, idx, "body")
                wb.append(b)
                ww.append(w)
            ids.append(remap[k])
        for k in range(1, len(ids) - 1):
            tris.append([ids[0], ids[k], ids[k + 1]])
    out = {"verts": verts, "normals": normals, "uvs": uvs, "tris": tris, "bones": wb, "weights": ww}
    if sm:
        out["smooth"] = sm
    return out


def tris_of(ob):
    out = []
    for p in ob.data.polygons:
        vs = list(p.vertices)
        for k in range(1, len(vs) - 1):
            out.append([vs[0], vs[k], vs[k + 1]])
    return np.array(out, dtype=int)


def main():
    src, root = sys.argv[1], sys.argv[2]
    dst = os.path.join(root, "tools", "art", "people", "bodies")
    os.makedirs(dst, exist_ok=True)
    for npz in sorted(f for f in os.listdir(src) if f.endswith(".npz")):
        body = npz[:-4]
        for suffix, (bt, kt, ht, et) in LEVELS.items():
            build(os.path.join(src, npz), os.path.join(dst, "%s%s.json.gz" % (body, suffix)), bt, kt, ht, et)


if __name__ == "__main__":
    main()
