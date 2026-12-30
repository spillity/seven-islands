#!/usr/bin/env python3
"""Everybody who walks, drives or talks in the game, one entry each.

    python3 looks.py <repo root> <makehuman checkout> [names or prefixes]

Writes build/people/<name>.pmesh.gz; then
    godot --headless --path . -s res://tools/art/people/bake_looks.gd [-- names]
makes art/people/<name>.res (close up, with levels of detail), _mid.res (near
crowd) and _far.res (far crowd). Colours are the outfit's, see dress.py.

To add a person: one entry in L, rebuild, and name it in Wardrobe.OUTFITS (street)
or PeopleLooks.STORY."""
import gzip
import json
import os
import sys
from multiprocessing import Pool

import numpy as np
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dress as D  # noqa: E402
from dress import ACCENT, B, BOTTOM, FIXED, HAIR, KINDS, SHOES, TOP, W1, V  # noqa: E402
from levels import Part, lighter  # noqa: E402
from paintkit import b64  # noqa: E402

STREET, MID, FAR = 9000, 4200, 620            # triangles from 4 m on, and in the crowd close by and further off
GAIN = .70          # vertex colours are stored at this strength so folds can go brighter than 1

# ---------------------------------------------------------------- clothes
# Each is (slot, method, options); `cut` says what skin stays: sleeve end
# (0 shoulder, 1 elbow, 2 wrist), how low the neck is open, bare below `leg`.


def shirt(tuck=False, long=False, mat="cloth", pocket=True, **k):
    s = 1.92 if long else k.pop("sleeve", .74)
    top = [(TOP, "tucked", dict(sleeve=s, mat=mat, pocket=pocket, **k))] if tuck else [(TOP, "shirt", dict(col=W1, hem=k.pop("hem", .82), sleeve=s, mat=mat, pocket=pocket, **k))]
    return dict(on=top + ([(TOP, "cuffs", {})] if long else []) + [(TOP, "collar_v", {})], after=[(FIXED, "belt", {})] if tuck else [], sleeve=s, neck=.035)


def tee(**k):
    return dict(on=[(TOP, "tee", k)], sleeve=k.get("sleeve", .62), neck=.040)


def kurta(long=True, hem=.52, neck="band", **k):
    s = k.pop("sleeve", 1.90 if long else .70)
    return dict(on=[(TOP, "kurta", dict(hem=hem, sleeve=s, neck=neck, **k))], sleeve=s, neck=.035 if neck == "band" else .10)


def saree(sleeve=.55, hem=.045):
    return dict(on=[(TOP, "saree", dict(sleeve=sleeve, hem=hem))], sleeve=sleeve, neck=.11, midriff=True, leg=hem + .05, bottoms=[])


def pants(mat="cloth", hem=.072, **k):
    return [(BOTTOM, "trousers", dict(col=W1, hem=hem, mat=mat, **{"ease": .012, "knee": .074, "foot": .090, "crease": mat == "cloth", "fold": .8, **k}))]


JEANS = pants("denim", .085, knee=.070, foot=.074, fold=.9)
SLIM = pants("cloth", .085, knee=.056, foot=.056, crease=False, stack=1.6)       # churidar, pyjama
LOOSE = pants("cloth", .075, knee=.086, foot=.080, crease=False, ease=.018)      # salwar
SHORTS = pants("cloth", .47, knee=.090, foot=.094, crease=False)
LUNGI = [(BOTTOM, "skirt", dict(hem=.13, kind="lungi", mat="plaid"))]
LUNGI_UP = [(BOTTOM, "skirt", dict(hem=.42, kind="lungi", mat="plaid"))]
DHOTI = [(BOTTOM, "skirt", dict(hem=.20, kind="lungi", ease=.008))]

# ---------------------------------------------------------------- faces
SOFT = {"mouth-corner-puller": .22, "eye-left-closure": .04, "eye-right-closure": .04}
GRIN = {"mouth-corner-puller": .50, "eye-left-closure": .10, "eye-right-closure": .10, "eye-left-slit": .2, "eye-right-slit": .2}
HARD = {"eye-left-closure": .14, "eye-right-closure": .14, "eye-left-slit": .25, "eye-right-slit": .25, "eyebrows-left-down": .35, "eyebrows-right-down": .35}
WEARY = {"eye-left-closure": .20, "eye-right-closure": .20, "eyebrows-left-inner-up": .3, "eyebrows-right-inner-up": .3}


def two(name, w):
    return {name % "l": w, name % "r": w}


F = {                                                            # features, mixed freely
    "hero": {"chin/chin-prominent-incr": .25, "chin/chin-width-incr": .15, "nose/nose-greek-incr": .2, "eyebrows/eyebrows-trans-down": .25, **two("cheek/%s-cheek-bones-incr", .3)},
    "hook": {"nose/nose-hump-incr": .7, "nose/nose-scale-vert-incr": .35, "nose/nose-point-down": .3},
    "broad": {"nose/nose-scale-horiz-incr": .55, "nose/nose-flaring-incr": .35, "mouth/mouth-scale-horiz-incr": .3},
    "narrow": {"head/head-scale-horiz-decr": .4, "nose/nose-scale-horiz-decr": .35, "chin/chin-width-decr": .35, **two("cheek/%s-cheek-volume-decr", .5)},
    "round": {"head/head-round": .55, **two("cheek/%s-cheek-volume-incr", .6), "chin/chin-width-incr": .2},
    "square": {"head/head-square": .5, "chin/chin-width-incr": .5, "chin/chin-jaw-drop-incr": .25},
    "long": {"head/head-scale-vert-incr": .35, "nose/nose-scale-vert-incr": .3, "chin/chin-height-incr": .4},
    "oval": {"head/head-oval": .5, **two("eyes/%s-eye-scale-incr", .25)},
    "heart": {"head/head-invertedtriangular": .4, **two("eyes/%s-eye-scale-incr", .35), "nose/nose-scale-horiz-decr": .3, "mouth/mouth-lowerlip-volume-incr": .3},
    "lips": {"mouth/mouth-upperlip-volume-incr": .35, "mouth/mouth-lowerlip-volume-incr": .35},
    "bags": {**two("eyes/%s-eye-bag-incr", .7), "mouth/mouth-laugh-lines-in": .6},
    "jowl": {"neck/neck-double-incr": .7, **two("cheek/%s-cheek-volume-incr", .5)},
    "brow": {"eyebrows/eyebrows-trans-down": .6, "forehead/forehead-nubian-decr": .2},
    "snub": {"nose/nose-point-up": .5, "nose/nose-scale-vert-decr": .35},
    "gaunt": {**two("cheek/%s-cheek-volume-decr", .9), **two("cheek/%s-cheek-bones-incr", .5)},
}


def face(mood, *f):
    out = dict(mood)
    for k in f:
        for n, w in F[k].items():
            out[n] = out.get(n, 0) + w
    return out


FEM_ON = dict(earrings=True)
BACKPACK = (ACCENT, "backpack", dict(col=W1 * .9))
TOTE = (ACCENT, "tote", dict(col=W1, side=1))
LANYARD = (ACCENT, "lanyard", {})
TOWEL = (ACCENT, "shoulder_towel", {})
SLING = (ACCENT, "sling", dict(col=W1 * .9, side=1, back=.155, drop=-.11, bag=(.32, .26, .06)))


def P(body, top, bottom=(), feet="shoe", hair="side", face=SOFT, extra=(), **k):
    return dict(body=body, top=top, bottom=list(top.get("bottoms", bottom)), feet=feet, style=hair, face=face, extra=list(extra), **k)


L = {}
# ------------------------------------------------------------ the street, by body and Wardrobe outfit
m = "male"
L[m + ".clerk"] = P(m, shirt(True, True), pants(), face=face(SOFT, "long"), extra=[SLING, LANYARD], moustache=.8, stubble=.4, locks=8)
L[m + ".local"] = P(m, shirt(mat="plaid"), pants(), "sandals", face=face(SOFT, "broad", "square"), moustache=1.15, stubble=.5)
L[m + ".student"] = P(m, tee(), JEANS, "sneaker", "quiff", face(GRIN, "oval"), [BACKPACK], locks=20, stubble=.2, volume=.022)
L[m + ".lawyer"] = P(m, dict(on=[(TOP, "tucked", dict(sleeve=0, pocket=False, collar=False))], sleeve=1.92, neck=.040), pants(), face=face(SOFT, "hook"), extra=[(ACCENT, "coat", {}), (FIXED, "bands", {})], stubble=.2)
L[m + ".guard"] = P(m, shirt(True), pants(), hair="crop", face=face(HARD, "square", "brow"), extra=[(ACCENT, "peak_cap", dict(kind="police"))], moustache=1.3, stubble=.4)
L[m + ".runner"] = P(m, tee(sleeve=.5), SHORTS, "sneaker", "crop", face(SOFT, "narrow"), leg=.50, stubble=.4)
L[m + ".kurta_cap"] = P(m, kurta(hem=.48), SLIM, "sandals", "crop", face(SOFT, "long", "hook"), [(ACCENT, "skullcap", {})], beard=1.0)
L[m + ".visitor"] = P(m, tee(), SHORTS, "sneaker", "crop", face(GRIN, "oval"), [BACKPACK, (ACCENT, "peak_cap", {})], leg=.50, stubble=.5)
m = "male_heavy"
L[m + ".uncle"] = P(m, shirt(), pants(), "sandals", face=face(SOFT, "round", "bags"), moustache=1.3, stubble=.4, forehead=.075)
L[m + ".manager"] = P(m, shirt(True, True), pants(), face=face(SOFT, "jowl", "broad"), extra=[LANYARD], glasses=True, forehead=.078)
L[m + ".trader"] = P(m, kurta(hem=.50), SLIM, "sandals", "fringe", face(SOFT, "round", "jowl"), moustache=1.0)
L[m + ".shopkeeper"] = P(m, dict(on=[(TOP, "banian", {})], sleeve=0, neck=.2, vest=True), LUNGI, "sandals", "fringe", face(WEARY, "round"), [TOWEL], leg=.16, moustache=1.4, stubble=.5)
L[m + ".kurta_cap"] = P(m, kurta(hem=.48), SLIM, "sandals", "crop", face(SOFT, "round", "broad"), [(ACCENT, "skullcap", {})], beard=1.3)
L[m + ".walker"] = P(m, tee(hem=.80), SHORTS, "sneaker", "side", face(WEARY, "jowl", "hook"), leg=.50, forehead=.08, moustache=.9)
m = "male_thin"
L[m + ".student"] = P(m, tee(), JEANS, "sneaker", "quiff", face(SOFT, "narrow"), [BACKPACK], locks=18, volume=.026)
L[m + ".porter"] = P(m, dict(on=[(TOP, "banian", {})], sleeve=0, neck=.2, vest=True), LUNGI_UP, "sandals", "crop", face(HARD, "gaunt"), [TOWEL], leg=.45, moustache=1.0, stubble=.7)
L[m + ".tiffin"] = P(m, kurta(False, .62, slits=True), SLIM, "sandals", "crop", face(SOFT, "gaunt", "hook"), [(ACCENT, "cap", dict(col=W1))], moustache=1.1)
L[m + ".schoolboy"] = P(m, shirt(True), SHORTS, "shoe", "side", face(GRIN, "round", "snub"), [BACKPACK, (BOTTOM, "tie", {})], leg=.50, locks=8)
L[m + ".labourer"] = P(m, shirt(False, True, hem=.80), pants(foot=.08), "sandals", "side", face(WEARY, "gaunt", "broad"), [TOWEL], stubble=.9, moustache=.9, locks=10)
L[m + ".junior"] = P(m, shirt(True, True), pants(), hair="side", face=face(SOFT, "oval"), extra=[LANYARD, BACKPACK], stubble=.3)
L[m + ".runner"] = P(m, tee(sleeve=.45), SHORTS, "sneaker", "crop", face(SOFT, "long"), leg=.50)
L[m + ".lad"] = P(m, shirt(mat="cloth", hem=.80), JEANS, "sandals", "quiff", face(GRIN, "narrow", "lips"), locks=26, volume=.028, stubble=.35)
m = "male_old"
L[m + ".topi"] = P(m, kurta(hem=.50), SLIM, "sandals", "side", face(SOFT, "hook", "bags"), [(ACCENT, "cap", dict(col=W1))], moustache=1.3)
L[m + ".dhoti"] = P(m, kurta(False, .66, ease=.040), DHOTI, "sandals", "fringe", face(WEARY, "gaunt"), [TOWEL], leg=.23, moustache=1.2, stubble=.5)
L[m + ".pensioner"] = P(m, shirt(True), pants(), "sandals", "fringe", face(SOFT, "hook", "bags"), glasses=True)
L[m + ".walker"] = P(m, tee(hem=.80), pants(crease=False), "sneaker", "side", face(SOFT, "long", "bags"), [(ACCENT, "peak_cap", {})], moustache=1.0)
L[m + ".kurta_cap"] = P(m, kurta(hem=.46), SLIM, "sandals", "crop", face(SOFT, "long", "hook"), [(ACCENT, "skullcap", {})], beard=1.8)
m = "female"
L[m + ".salwar"] = P(m, kurta(False, .52, "round"), LOOSE, "sandals", "braid", face(SOFT, "oval"), [(ACCENT, "dupatta", {})], braid_back=True, bindi=True, **FEM_ON)
L[m + ".saree"] = P(m, saree(), feet="sandals", hair="bun", face=face(SOFT, "heart"), bindi=True, **FEM_ON)
L[m + ".office"] = P(m, kurta(True, .56, "round", sleeve=1.5), SLIM, "sandals", "pony", face(SOFT, "long"), [LANYARD, TOTE], **FEM_ON)
L[m + ".college"] = P(m, tee(hem=.86, ease=.012, taper=.30), JEANS, "sneaker", "loose", face(GRIN, "heart"), [BACKPACK])
L[m + ".burqa"] = P(m, dict(on=[(TOP, "shirt", dict(col=W1, hem=.05, sleeve=1.94, ease=.030, collar=False, placket=False, flare=.05))], sleeve=1.94, neck=.0), [], "sandals", "none", face(SOFT, "oval"), [(ACCENT, "hijab", {})], leg=.09)
L[m + ".schoolgirl"] = P(m, shirt(True, pocket=False), [(BOTTOM, "skirt", dict(hem=.47, kind="pleat", flare=.35))], "shoe", "braid", face(GRIN, "round", "snub"), [BACKPACK, (BOTTOM, "tie", {})], braid_back=True, leg=.50)
L[m + ".runner"] = P(m, tee(hem=.84, ease=.011, taper=.3), SLIM, "sneaker", "pony", face(SOFT, "narrow"))
m = "female_heavy"
L[m + ".saree"] = P(m, saree(), feet="sandals", hair="bun", face=face(SOFT, "round"), bindi=True, **FEM_ON)
L[m + ".salwar"] = P(m, kurta(False, .50, "round"), LOOSE, "sandals", "bun", face(SOFT, "round", "lips"), [(ACCENT, "dupatta", {})], bindi=True, **FEM_ON)
L[m + ".burqa"] = P(m, dict(on=[(TOP, "shirt", dict(col=W1, hem=.05, sleeve=1.94, ease=.030, collar=False, placket=False, flare=.05))], sleeve=1.94, neck=.0), [], "sandals", "none", face(SOFT, "round"), [(ACCENT, "hijab", {})], leg=.09)
L[m + ".fisherwoman"] = P(m, saree(hem=.36), feet="sandals", hair="bun", face=face(HARD, "broad", "square"), bindi=True, **FEM_ON)
L[m + ".office"] = P(m, kurta(True, .56, "round", sleeve=1.5), SLIM, "sandals", "pony", face(SOFT, "round"), [LANYARD, TOTE], glasses=True, **FEM_ON)
m = "female_old"
L[m + ".saree"] = P(m, saree(.75), feet="sandals", hair="bun", face=face(SOFT, "hook", "bags"), bindi=True, **FEM_ON)
L[m + ".pale_saree"] = P(m, saree(.80), feet="sandals", hair="bun", face=face(WEARY, "long", "bags"), glasses=True)
L[m + ".salwar"] = P(m, kurta(True, .48, "round"), LOOSE, "sandals", "bun", face(SOFT, "round", "bags"), [(ACCENT, "dupatta", {})], glasses=True)
L[m + ".burqa"] = P(m, dict(on=[(TOP, "shirt", dict(col=W1, hem=.05, sleeve=1.94, ease=.030, collar=False, placket=False, flare=.05))], sleeve=1.94, neck=.0), [], "sandals", "none", face(WEARY, "hook"), [(ACCENT, "hijab", {})], leg=.09)
L[m + ".vendor"] = P(m, saree(.7, .34), feet="sandals", hair="bun", face=face(WEARY, "broad", "gaunt"), bindi=True, **FEM_ON)

# ------------------------------------------------------------ the story
L["adi"] = P("male", dict(on=[(TOP, "shirt", dict(col=W1, hem=.835, sleeve=.80, ease=.024, mat="plaid", gap=.34, fold=1.0, flare=.05, taper=.14)), (FIXED, "undertee", {})], sleeve=.80, neck=.045),
             pants("denim", .118, knee=.068, foot=.070, cuff=.05, ease=.008), "sneaker", "quiff", face(SOFT, "hero"), [(ACCENT, "backpack", dict(col=W1 * .9)), (FIXED, "watch", {})], locks=34, volume=.026, stubble=.30, leg=.15)
L["juhi"] = P("female", kurta(False, .66, "round", slits=True, flare=.09), pants("cloth", .13, knee=.052, foot=.064, ease=.004, stack=0), "sandals", "braid", face(GRIN, "heart", "lips"), [(ACCENT, "tote", dict(col=W1, side=1))], leg=.17, braid_side=-1, **FEM_ON)
LONG_TEE = dict(on=[(TOP, "shirt", dict(col=W1, hem=.82, sleeve=1.90, collar=False, placket=False, scoop=.0)), (TOP, "neckband", dict(scoop=0, w=.012, tall=.020))], sleeve=1.90, neck=.035)
CHAIN = (FIXED, "chain", {})
CAP = (ACCENT, "peak_cap", {})
STIFF_CAP = (ACCENT, "peak_cap", dict(kind="police"))
STOLE = (ACCENT, "stole", {})
SASH = (ACCENT, "sash", {})
VEST = dict(on=[(TOP, "banian", {})], sleeve=0, neck=.2, vest=True)
FAT, THIN, STRONG, OLD = "male_heavy", "male_thin", "male_strong", "male_old"

L["aai"] = P("female_heavy", saree(.70), feet="sandals", hair="bun", face=face(SOFT, "oval", "lips"), bindi=True, **FEM_ON)
L["pandu"] = P("male", VEST, LUNGI, "sandals", "side", face(SOFT, "long", "bags"), [TOWEL], leg=.16, moustache=1.4, stubble=.5, forehead=.074)
L["tanvi"] = P("female", tee(hem=.86, ease=.012, taper=.30), JEANS, "sneaker", "pony", face(GRIN, "round", "snub"), [TOTE], **FEM_ON)
L["bhau"] = P("male", kurta(hem=.50), SLIM, "sandals", "side", face(GRIN, "square", "broad"), [STOLE], moustache=1.4, stubble=.6, locks=8)
L["zipzap"] = P("male", tee(), pants(), "sneaker", "crop", face(SOFT, "narrow"), [CAP, BACKPACK], stubble=.5)
L["rider"] = P("male", tee(), JEANS, "sneaker", "quiff", face(SOFT, "square"), [BACKPACK], locks=16, volume=.02, stubble=.7)
L["pinto"] = P(THIN, dict(on=[(TOP, "coat", {}), (FIXED, "undertee", dict(col=V(.085, .075, .085), front=True))], sleeve=1.92, neck=.045), pants(), "shoe", "side", face(GRIN, "hook", "narrow"), [(FIXED, "chain", {})], moustache=.75, volume=.018, stubble=.4)
L["raju"] = P(STRONG, dict(on=[(TOP, "coat", dict(hem=.86, lapel=False, ease=.030)), (TOP, "collar", dict(col=W1 * .9, gap=.34)), (FIXED, "undertee", {})], sleeve=1.92, neck=.040), JEANS, "sneaker", "crop", face(HARD, "square", "broad"), stubble=1.0, moustache=1.0)
L["shinde"] = P(FAT, shirt(True), pants(), "shoe", "crop", face(HARD, "jowl", "bags"), [STIFF_CAP], moustache=1.5, stubble=.5)
L["constable"] = P("male", shirt(True), pants(), "shoe", "crop", face(HARD, "long", "brow"), [STIFF_CAP], moustache=1.1, stubble=.4)
L["rhea"] = P("female", tee(hem=.88, sleeve=.5, ease=.011, taper=.4), pants(crease=False, hem=.09), "sneaker", "loose", face(GRIN, "heart", "lips"), **FEM_ON)
L["salim"] = P(OLD, kurta(hem=.50), SLIM, "sandals", "crop", face(SOFT, "oval", "bags"), [(ACCENT, "skullcap", {})], beard=1.9)
L["mehta"] = P(FAT, tee(), pants(crease=False, knee=.082), "shoe", "crop", face(HARD, "round", "jowl"), [CAP, STOLE], beard=1.0, glasses=True)
L["uncle"] = P(OLD, VEST, LUNGI, "sandals", "fringe", face(SOFT, "round", "bags"), leg=.16, glasses=True, moustache=1.0)
L["casting"] = P(FAT, shirt(mat="plaid"), pants(), "shoe", "side", face(WEARY, "broad", "jowl"), [LANYARD], stubble=1.0, forehead=.078)
L["builder_son"] = P(THIN, shirt(False, True, hem=.84), pants(knee=.066, foot=.066), "shoe", "quiff", face(GRIN, "oval", "lips"), [CHAIN], locks=26, volume=.028, stubble=.3)
L["jeweller"] = P(FAT, kurta(hem=.50), SLIM, "sandals", "fringe", face(SOFT, "round", "hook"), [CHAIN], moustache=1.2, glasses=True)
L["ramesh"] = P(THIN, shirt(), pants(), "sandals", "side", face(SOFT, "long", "gaunt"), moustache=.8, stubble=.5)
L["peon"] = P(OLD, shirt(True), pants(), "sandals", "side", face(WEARY, "gaunt", "hook"), moustache=1.3)
L["spotboy"] = P(THIN, tee(), JEANS, "sandals", "crop", face(SOFT, "round", "snub"), stubble=.25, volume=.012)
L["banker"] = P("female", shirt(True, True, pocket=False), pants(crease=True), "shoe", "bun", face(SOFT, "narrow"), [TOTE], glasses=True, **FEM_ON)
L["foreigner"] = P("female_heavy", tee(sleeve=.4, ease=.014), pants(crease=False, hem=.10), "sandals", "bob", face(GRIN, "long", "snub"), [TOTE], glasses=True)
L["old_lady"] = P("female_old", saree(.80), feet="sandals", hair="bun", face=face(SOFT, "round", "bags"), bindi=True, glasses=True, **FEM_ON)
L["auntie"] = P("female_heavy", saree(.60), feet="sandals", hair="bun", face=face(HARD, "round", "jowl"), bindi=True, **FEM_ON)
L["fruitwala"] = P("female", saree(.60, .36), feet="sandals", hair="bun", face=face(SOFT, "broad", "long"), bindi=True, **FEM_ON)
L["watchman"] = P(OLD, shirt(True), pants(), "shoe", "crop", face(WEARY, "gaunt", "long"), [STIFF_CAP], moustache=1.3)
L["official"] = P(FAT, shirt(False, hem=.80), pants(), "shoe", "side", face(HARD, "hook", "jowl"), moustache=1.1, glasses=True, forehead=.076)
L["tourist"] = P("female", tee(hem=.86, ease=.010, taper=.3), JEANS, "sneaker", "pony", face(GRIN, "oval", "snub"), [TOTE, CAP])
L["red_file"] = P(THIN, shirt(True, True), pants(), "shoe", "side", face(WEARY, "oval", "narrow"), moustache=.7)
L["bride"] = P("female", saree(.95), feet="sandals", hair="bun", face=face(SOFT, "heart", "lips"), extra=[CHAIN], bindi=True, lip=(.70, .10, .12), **FEM_ON)
L["doorman"] = P(FAT, kurta(hem=.46), pants(), "shoe", "crop", face(SOFT, "broad", "square"), [SASH, STIFF_CAP], moustache=1.8, stubble=.4)
L["kitman"] = P(FAT, LONG_TEE, pants(crease=False), "sneaker", "crop", face(SOFT, "round", "broad"), [CAP], stubble=.9)
L["dhobi"] = P(STRONG, VEST, LUNGI, "sandals", "fringe", face(HARD, "square"), leg=.16, moustache=1.5, stubble=.6)
L["captain"] = P(STRONG, kurta(hem=.58), pants(), "shoe", "side", face(HARD, "square", "hook"), [SASH], beard=.7, locks=8)
L["team_manager"] = P(FAT, kurta(hem=.58), pants(), "shoe", "crop", face(WEARY, "jowl", "bags"), [SASH, STIFF_CAP], moustache=1.1)




def skin_field(p, s):
    """Signed field over the body: where skin is on show."""
    hd, top = p.hd, s["top"]
    sl, leg = top["sleeve"], s.get("leg", top.get("leg", 0))
    bare_feet = s["feet"] == "sandals"

    def f(v, dom):
        o = np.full(len(v), -.05)
        o = np.where(np.isin(dom, [B.HEAD, B.NECK, B.CHEST, B.LSH, B.RSH]), np.minimum(v[:, 1] - (hd[B.NECK][1] - top["neck"]), np.where(np.isin(dom, [B.HEAD, B.NECK]), .05, .062 + top["neck"] * .5 - np.abs(v[:, 0]))), o)
        if s["style"] == "none":                               # scarf: only the face
            o = np.where(np.isin(dom, [B.HEAD, B.NECK]), np.minimum(v[:, 1] - p.eye_y + .135, .05), -.05)
        for ua, la, h in ((B.LUA, B.LLA, B.LH), (B.RUA, B.RLA, B.RH)):
            y = hd[ua][1] + (hd[la][1] - hd[ua][1]) * min(sl, 1) if sl <= 1 else hd[la][1] + (hd[h][1] - hd[la][1]) * (sl - 1)
            o = np.where(np.isin(dom, [ua, la, h]), y + .035 - v[:, 1], o)
        if top.get("vest"):
            o = np.where(p.vest_g > .012, -.05, np.where(np.isin(dom, [B.LUA, B.LLA, B.LH, B.RUA, B.RLA, B.RH]), .05, np.where(np.isin(dom, [B.HEAD, B.NECK, B.CHEST, B.SPINE, B.LSH, B.RSH]), v[:, 1] - hd[B.HIPS][1] - .06, -.05)))
        if top.get("midriff"):
            y = v[:, 1]
            o = np.where(np.isin(dom, [B.HIPS, B.SPINE, B.CHEST]), np.maximum(o, np.minimum(y - hd[B.HIPS][1] - .05, hd[B.CHEST][1] - .125 - y)), o)
        hem = leg if leg else (.10 if bare_feet else 0)
        if hem:
            q = hem + .03 - v[:, 1]
            o = np.where(np.isin(dom, [B.LLL, B.RLL, B.LF, B.RF, B.LUL, B.RUL]), q if bare_feet else np.minimum(q, v[:, 1] - .070), o)
        return o
    return f


def sink(skin, cloth, top):
    """Keep skin a little below the cloth over it, or a moving shoulder shows through."""
    cv, cn = (np.vstack([a[k] for a in cloth]) for k in (0, 1))
    d, j = cKDTree(cv).query(skin.v)
    off = ((skin.v - cv[j]) * cn[j]).sum(1)
    faces = (skin.n * cn[j]).sum(1) > .3          # not the inside of a folded collar
    under = faces & (np.sqrt(np.maximum(d * d - off * off, 0)) < .012) & (np.abs(off) < .02) & (skin.v[:, 1] < top) & (skin.w[:, [B.LLA, B.LH, B.RLA, B.RH]].sum(1) < .05)
    skin.v = skin.v - cn[j] * np.where(under, np.maximum(off + .009, 0), 0)[:, None]


def pack(p, v, n, uv, rest, t):
    b, w = B.top4(rest[:, 4:])
    return {"kind": p.kind, "slot": p.slot, "v": b64(v, "<f4"), "n": b64(n, "<f4"), "uv": b64(uv, "<f4"),
            "c": b64(np.clip(np.hstack([rest[:, :3], 1 - rest[:, 3:4]]), 0, 1) * 255 + .5, "u1"), "i": b64(t, "<i4"), "b": b64(b, "<i4"), "w": b64(w, "<f4")}


def whole(p):
    """The full piece; skin comes as face and rest, so each is simplified by its own needs."""
    if p.kind != KINDS.index("skin") or len(p.t) < 2000:
        return [pack(p, p.v, p.n, p.uv, p.rest, p.t)]
    out = []
    head = p.w[p.t].mean(1).argmax(1) == B.HEAD
    for m in (head, ~head):
        use, inv = np.unique(p.t[m], return_inverse=True)
        out.append(pack(p, p.v[use], p.n[use], p.uv[use], p.rest[use], inv.reshape(-1, 3)))
        out[-1]["face"] = bool(m is head)
    return out


def build(name, mh, out):
    s = dict(L[name])
    s.setdefault("seed", sum(map(ord, name)) % 97)
    old = s["body"].endswith("_old")
    s.setdefault("volume", {"crop": .005, "fringe": .003, "side": .014, "bun": .006}.get(s["style"], .010))
    s.setdefault("curl_l", .30); s.setdefault("curl_r", .30)
    fem = s["body"].startswith("female")
    if any(fn in ("peak_cap", "cap", "skullcap") for _, fn, _ in s["extra"]):          # hair lies flat under a cap
        s["volume"] = min(s["volume"], .004); s["locks"] = 0; s["style"] = "crop" if s["style"] in ("quiff", "side") else s["style"]
    s.setdefault("stubble", 0 if fem else .25)
    s.setdefault("lip_edge", .30)
    if fem:
        s.setdefault("taper_lo", .12)
        s.setdefault("lip", D.C.c8(158, 70, 62))
    s["hair"] = (.42, .41, .39) if old else (.075, .055, .050)     # only what is painted on the skin
    p = D.Dressed(s, mh)
    b = p.b
    p.shell.append((b.v[p.torso_v], b.n[p.torso_v]))
    if s["top"].get("vest"):
        p.banian(True)
    p.skin_all(skin_field(p, s))
    if s.get("beard"):
        p.slot = HAIR; p.beard(s["beard"])
    for slot, fn, kw in s["top"]["on"]:
        p.slot = slot; getattr(p, fn)(**kw)
    cloth = p.shell[1:]
    top_state = getattr(p, "P", None), getattr(p, "ys", None)
    for slot, fn, kw in s["bottom"]:
        p.slot = slot; getattr(p, fn)(**kw)
    for slot, fn, kw in s["top"].get("after", []):
        p.slot = slot; getattr(p, fn)(**kw)
    p.slot = SHOES
    if s["feet"] == "sandals":
        p.sandals(W1)
    else:
        p.shoes(W1, W1 * (1.0 if s["feet"] == "sneaker" else .55), s["feet"])
    p.face_parts()
    p.slot = HAIR
    if s["style"] != "none":
        hair, s["hair"] = s["hair"], W1
        p.s["hair"] = W1
        p.hair_cap(s["style"])
        p.s["hair"] = hair
    if s.get("glasses"):
        p.glasses()
    p.P, p.ys = top_state
    for slot, fn, kw in s["extra"]:
        p.slot = slot; getattr(p, fn)(**kw)
    full, tris = [], 0
    for m in p.finish():
        v, n, uv, c, t = (np.nan_to_num(x) for x in m.arrays())
        full.append(Part(KINDS.index(m.mat), m.slot, v, n, uv, np.clip(c * GAIN, 0, 1), m.jawv, m.bones, m.weights, t, m.period))
        tris += len(t)
    for q in full:
        if q.kind == KINDS.index("skin") and q.slot == D.SKIN and cloth:
            sink(q, cloth, p.hd[B.NECK][1] + .02)
    light = lighter(p.lay, full, (STREET, MID, FAR), (0, .035, .12))
    d = {"body": s["body"], "heads": p.hd.tolist(),
         "parts": [x for q in full for x in whole(q)], "street": [pack(*r) for r in light[0]], "mid": [pack(*r) for r in light[1]], "far": [pack(*r) for r in light[2]]}
    with gzip.open(os.path.join(out, name + ".pmesh.gz"), "wb", 4) as f:
        f.write(json.dumps(d).encode())
    return "%-28s %6d triangles" % (name, tris)


def _one(a):
    try:
        return build(*a)
    except Exception as e:                                         # say who it was
        import traceback
        return "FAILED %s: %s\n%s" % (a[0], e, traceback.format_exc()[-900:])


def main():
    root, mh, want = sys.argv[1], sys.argv[2], sys.argv[3:]
    out = os.path.join(root, "build", "people")
    os.makedirs(out, exist_ok=True)
    names = [n for n in L if not want or any(n == w or n.startswith(w) for w in want)]
    with Pool(min(4, len(names))) as pool:
        bad = 0
        for r in pool.imap_unordered(_one, [(n, mh, out) for n in names]):
            print(r, flush=True); bad += r.startswith("FAILED")
    sys.exit(bad > 0)


if __name__ == "__main__":
    main()
