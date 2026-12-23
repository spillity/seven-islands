class_name Gait
extends RefCounted
## How people move on foot. Every walk, run and standing habit in the game is
## computed here from a short list of numbers, so no animation files (and no
## licences) are needed and each build gets steps that fit its own legs.
##
## A walk is built from the feet up: a planted foot travels back at exactly
## walking speed (so it never slides), rolls from heel to toe, then swings
## through; hips and knees are solved to reach it (two-bone IK); the pelvis
## turns, dips and shifts over the standing leg; the chest and arms answer it.
##
## Used two ways: Humanoid turns a style into animation clips, and Crowd bakes
## styles into a small texture its vertex shader reads.
##
## Rig notes: the model faces -Z. "L_" bones sit at +X, which is the person's
## RIGHT hand side, so arm index 0 below is the right hand.
## Rotations: -X on the spine leans forward, +X on a leg or arm swings it
## forward, +Z on the +X limb lifts it outward.

const KEYS := 32           ## poses per loop

const LEG := [[14, 15, 16], [17, 18, 19]]
const ARM := [[7, 8, 9], [11, 12, 13]]
const SIDE: Array[float] = [1.0, -1.0]

## Defaults: an ordinary relaxed walk. Lengths are for a 0.86 m leg and scale
## with the body; angles in degrees.
const WALK := {
	"v": 1.35, "stride": 1.38, "duty": 0.62,
	"width": 0.45, "toe": 7.0, "strike": 17.0, "push": 42.0, "lift": 0.035,
	"crouch": 0.0, "bob": 0.02, "sway": 0.02, "turn": 6.0, "list": 3.5,
	"lean": -3.0, "slump": 0.0, "side": 0.0, "counter": 6.0, "head": 0.0,
	"arm": [22.0, 20.0], "arm_off": 0.0, "elbow": 14.0, "flex": 16.0, "abduct": 5.0, "inward": 10.0,
	"hold": ["", ""], "limp": 0.0, "run": false, "prop": "",
}

## Walking styles. Each lists only what differs from WALK.
const STYLES := {
	# Adi: loose, a bit of spring, thumbs never quite still
	"adi": {"v": 1.5, "stride": 1.46, "bob": 0.024, "arm": [25.0, 21.0], "counter": 8.0, "turn": 7.0, "toe": 9.0},
	"adi_brisk": {"v": 2.2, "stride": 1.84, "duty": 0.58, "strike": 21.0, "push": 50.0, "bob": 0.028, "lean": -6.0,
		"arm": [32.0, 29.0], "elbow": 26.0, "flex": 24.0, "counter": 10.0, "turn": 9.0},
	"adi_jog": {"run": true, "v": 3.05, "stride": 2.1, "duty": 0.37, "strike": 6.0, "push": 46.0, "lift": 0.13, "bob": 0.026,
		"lean": -7.0, "arm": [30.0, 28.0], "elbow": 72.0, "flex": 18.0, "counter": 12.0, "turn": 8.0, "width": 0.3, "inward": 22.0, "crouch": 0.008},
	"adi_run": {"run": true, "v": 6.0, "stride": 3.2, "duty": 0.27, "strike": 2.0, "push": 52.0, "lift": 0.24, "bob": 0.026,
		"lean": -13.0, "arm": [46.0, 44.0], "elbow": 84.0, "flex": 16.0, "counter": 16.0, "turn": 11.0, "width": 0.2, "inward": 20.0, "crouch": 0.01},
	# everyone else
	"easy": {},
	"office": {"v": 1.6, "stride": 1.52, "lean": -5.0, "arm": [20.0, 26.0], "push": 47.0, "strike": 20.0, "bob": 0.024},
	"rush": {"v": 1.95, "stride": 1.66, "duty": 0.59, "lean": -9.0, "arm": [30.0, 28.0], "elbow": 34.0, "flex": 26.0, "head": -3.0, "push": 50.0},
	"pockets": {"v": 1.15, "stride": 1.28, "hold": ["pocket", "pocket"], "slump": 7.0, "head": -4.0, "sway": 0.028, "list": 4.5, "toe": 11.0},
	"one_pocket": {"v": 1.25, "stride": 1.34, "hold": ["", "pocket"], "slump": 3.0, "arm": [18.0, 0.0], "sway": 0.024},
	"swagger": {"v": 1.2, "stride": 1.40, "width": 0.95, "toe": 16.0, "sway": 0.04, "list": 6.0, "counter": 15.0, "turn": 8.0, "lean": 3.0,
		"arm": [28.0, 24.0], "abduct": 15.0, "elbow": 24.0, "inward": 24.0, "bob": 0.03, "head": 3.0},
	"bouncy": {"v": 1.45, "stride": 1.40, "bob": 0.042, "push": 56.0, "arm": [32.0, 30.0], "flex": 30.0, "counter": 9.0, "head": 2.0},
	"slouch": {"v": 1.05, "stride": 1.18, "slump": 15.0, "head": -7.0, "arm": [9.0, 11.0], "crouch": 0.022, "lift": 0.012, "strike": 9.0, "push": 32.0,
		"elbow": 8.0, "flex": 6.0, "toe": 12.0},
	"phone": {"v": 0.95, "stride": 1.10, "hold": ["phone", ""], "slump": 8.0, "head": -26.0, "arm": [0.0, 9.0], "strike": 11.0, "push": 33.0,
		"counter": 3.0, "turn": 4.0, "prop": "phone"},
	"call": {"v": 1.2, "stride": 1.30, "hold": ["ear", ""], "side": 2.0, "arm": [0.0, 17.0], "counter": 4.0, "prop": "phone_ear"},
	"straps": {"v": 1.4, "stride": 1.40, "hold": ["strap", "strap"], "lean": -7.0, "counter": 4.0, "bob": 0.026},
	"shopping": {"v": 1.1, "stride": 1.16, "arm": [5.0, 14.0], "side": -4.0, "abduct": 8.0, "elbow": 5.0, "flex": 2.0, "list": 5.0, "counter": 3.0,
		"prop": "bag"},
	"headload": {"v": 1.3, "stride": 1.22, "hold": ["load", ""], "bob": 0.008, "lean": 1.0, "counter": 2.0, "turn": 8.0, "crouch": 0.03, "arm": [0.0, 24.0],
		"strike": 11.0, "sway": 0.012, "list": 5.0, "prop": "basket"},
	"heavy": {"v": 1.0, "stride": 1.12, "width": 1.15, "toe": 17.0, "sway": 0.042, "list": 5.0, "lean": 5.0, "arm": [17.0, 15.0], "abduct": 17.0,
		"inward": 18.0, "elbow": 20.0, "counter": 9.0, "head": -4.0, "strike": 12.0, "push": 34.0},
	"heavy_back": {"v": 0.85, "stride": 1.0, "width": 1.1, "toe": 18.0, "sway": 0.038, "lean": 6.0, "hold": ["back", "back"], "counter": 5.0,
		"strike": 11.0, "push": 30.0, "head": -3.0},
	"heavy_hot": {"v": 0.9, "stride": 1.02, "width": 1.1, "toe": 15.0, "sway": 0.05, "lean": -5.0, "slump": 8.0, "arm": [12.0, 14.0], "abduct": 14.0,
		"list": 6.5, "head": -6.0, "strike": 9.0, "push": 28.0},
	# women's bodies: narrower steps, more hip; the leg is shorter so steps scale
	"w_easy": {"v": 1.3, "stride": 1.40, "width": 0.2, "list": 6.0, "turn": 8.0, "toe": 4.0, "arm": [18.0, 22.0], "abduct": 8.0, "sway": 0.022, "counter": 5.0},
	"w_brisk": {"v": 1.6, "stride": 1.58, "width": 0.18, "list": 6.0, "turn": 9.0, "toe": 3.0, "arm": [10.0, 27.0], "hold": ["strap", ""], "lean": -5.0,
		"push": 48.0, "strike": 19.0},
	"w_phone": {"v": 0.95, "stride": 1.14, "width": 0.25, "list": 5.0, "hold": ["phone", "clutch"], "slump": 6.0, "head": -25.0, "toe": 5.0,
		"prop": "phone", "push": 34.0, "strike": 11.0},
	"w_bag": {"v": 1.1, "stride": 1.22, "width": 0.3, "list": 6.5, "arm": [4.0, 18.0], "side": -4.0, "elbow": 6.0, "flex": 4.0, "abduct": 8.0, "prop": "bag"},
	"saree": {"v": 0.95, "stride": 0.98, "width": 0.25, "list": 5.5, "turn": 9.0, "toe": 7.0, "hold": ["pallu", ""], "arm": [0.0, 15.0], "strike": 9.0,
		"push": 28.0, "lift": 0.012, "bob": 0.011, "abduct": 8.0},
	"saree_load": {"v": 1.05, "stride": 1.0, "width": 0.25, "list": 6.5, "turn": 9.0, "hold": ["load", ""], "arm": [0.0, 20.0], "strike": 8.0, "push": 28.0,
		"bob": 0.005, "crouch": 0.02, "lean": 1.0, "prop": "basket"},
	# old people
	"old_back": {"v": 0.8, "stride": 0.92, "crouch": 0.03, "lean": -10.0, "slump": 10.0, "head": 5.0, "hold": ["back", "back"], "strike": 8.0, "push": 24.0,
		"lift": 0.012, "bob": 0.009, "toe": 15.0, "width": 0.75, "counter": 2.0, "turn": 4.0},
	"old_stick": {"v": 0.65, "stride": 0.78, "crouch": 0.045, "lean": -13.0, "slump": 12.0, "head": 8.0, "hold": ["stick", ""], "arm": [0.0, 9.0], "strike": 5.0,
		"push": 20.0, "lift": 0.01, "bob": 0.008, "toe": 13.0, "width": 0.8, "counter": 2.0, "limp": 0.5, "prop": "stick"},
	"old_shuffle": {"v": 0.7, "stride": 0.72, "crouch": 0.05, "lean": -9.0, "slump": 14.0, "head": 6.0, "arm": [8.0, 6.0], "elbow": 34.0, "flex": 5.0, "strike": 3.0,
		"push": 16.0, "lift": 0.006, "bob": 0.006, "width": 0.7, "counter": 2.0, "sway": 0.03},
	"old_walk": {"v": 0.95, "stride": 1.06, "crouch": 0.025, "lean": -7.0, "slump": 7.0, "head": 4.0, "arm": [13.0, 10.0], "elbow": 22.0, "strike": 9.0, "push": 28.0,
		"toe": 13.0, "width": 0.7, "bob": 0.011},
	"old_w_waddle": {"v": 0.75, "stride": 0.80, "crouch": 0.035, "lean": -8.0, "slump": 10.0, "head": 6.0, "hold": ["", "hip"], "arm": [10.0, 0.0], "abduct": 10.0,
		"sway": 0.045, "list": 7.0, "width": 0.95, "toe": 14.0, "strike": 5.0, "push": 20.0, "lift": 0.01, "bob": 0.008},
	"limp": {"v": 0.9, "stride": 0.86, "crouch": 0.03, "lean": -8.0, "limp": 1.0, "hold": ["", "hip"], "arm": [18.0, 0.0], "strike": 7.0, "push": 26.0, "abduct": 10.0},
	# hurrying away
	"run": {"run": true, "v": 4.5, "stride": 2.7, "duty": 0.31, "strike": 3.0, "push": 48.0, "lift": 0.18, "bob": 0.026, "lean": -11.0,
		"arm": [42.0, 38.0], "elbow": 80.0, "flex": 16.0, "counter": 14.0, "turn": 10.0, "width": 0.3, "inward": 20.0, "crouch": 0.01},
	"run_w": {"run": true, "v": 4.0, "stride": 2.5, "duty": 0.38, "strike": 3.0, "push": 46.0, "lift": 0.13, "bob": 0.034, "lean": -9.0, "arm": [24.0, 24.0],
		"elbow": 98.0, "flex": 10.0, "abduct": 15.0, "counter": 16.0, "turn": 11.0, "width": 0.2, "inward": 28.0, "crouch": 0.01},
	"run_heavy": {"run": true, "v": 3.4, "stride": 1.9, "duty": 0.44, "strike": 6.0, "push": 36.0, "lift": 0.07, "bob": 0.04, "lean": -3.0, "arm": [28.0, 28.0],
		"elbow": 85.0, "flex": 12.0, "abduct": 22.0, "counter": 14.0, "turn": 8.0, "width": 0.9, "inward": 26.0, "crouch": 0.01, "sway": 0.03},
	"run_old": {"run": true, "v": 2.4, "stride": 1.3, "duty": 0.5, "strike": 4.0, "push": 26.0, "lift": 0.03, "bob": 0.016, "lean": -14.0, "slump": 8.0, "head": 8.0,
		"arm": [16.0, 14.0], "elbow": 75.0, "flex": 8.0, "abduct": 12.0, "counter": 6.0, "width": 0.7, "crouch": 0.05},
}

## Standing habits. `period` seconds per loop; `weight` how far the hips go
## over one leg; `look` head turn; `spread` feet; `step` one foot ahead.
const STAND := {"period": 6.0, "weight": 0.022, "bias": 0.0, "look": 14.0, "head": 0.0, "slump": 2.0, "lean": 0.0,
	"spread": 1.0, "step": 0.03, "toe": 10.0, "crouch": 0.006, "hold": ["", ""], "talk": 0.0, "abduct": 6.0, "elbow": 11.0, "prop": "",
	"back": 0.0, "act": ""}
const IDLES := {
	"idle": {},
	"idle_phone": {"hold": ["phone", ""], "head": -27.0, "slump": 7.0, "look": 4.0, "bias": 0.6, "period": 7.0, "prop": "phone"},
	"idle_call": {"hold": ["ear", "hip"], "look": 24.0, "bias": 0.4, "period": 6.5, "prop": "phone_ear"},
	"idle_hips": {"hold": ["hip", "hip"], "look": 30.0, "spread": 1.4, "lean": 2.0, "period": 7.0},
	"idle_cross": {"hold": ["fold", "fold_in"], "look": 20.0, "bias": 0.5, "period": 7.5},
	"idle_back": {"hold": ["back", "back"], "look": 24.0, "lean": 4.0, "spread": 1.2, "weight": 0.012, "period": 8.0},
	"idle_shift": {"weight": 0.045, "look": 18.0, "step": 0.06, "period": 5.0, "hold": ["", "pocket"]},
	"idle_bag": {"look": 18.0, "bias": -0.5, "abduct": 8.0, "elbow": 5.0, "period": 6.5, "prop": "bag"},
	"idle_stick": {"hold": ["stick", ""], "lean": -10.0, "slump": 10.0, "head": 6.0, "crouch": 0.03, "weight": 0.01, "period": 7.0, "prop": "stick"},
	"idle_load": {"hold": ["load", "hip"], "look": 10.0, "weight": 0.014, "period": 6.0, "prop": "basket"},
	"idle_talk": {"talk": 1.0, "look": 9.0, "bias": 0.3, "period": 4.2},
	"idle_listen": {"hold": ["", "pocket"], "look": 6.0, "head": -2.0, "bias": -0.5, "period": 5.5},
	# things people do in the street. `act` moves the free or holding hand:
	# sip lifts the cup now and then, reach picks things over, sweep, wave, what
	"do_sip": {"hold": ["cup", "pocket"], "act": "sip", "look": 16.0, "bias": 0.4, "period": 7.0, "prop": "cup"},
	"do_browse": {"hold": ["reach", "hip"], "act": "reach", "head": -20.0, "slump": 6.0, "lean": -8.0, "look": 20.0, "bias": 0.3, "period": 6.0},
	"do_wall": {"hold": ["fold", "fold_in"], "lean": 7.0, "back": 0.15, "look": 26.0, "weight": 0.012, "period": 8.0},
	"do_squat": {"hold": ["knee", "knee"], "crouch": 0.52, "back": 0.17, "lean": -38.0, "spread": 1.7, "toe": 26.0, "step": 0.0, "weight": 0.004, "head": 10.0,
		"look": 26.0, "period": 8.0},
	"do_sweep": {"hold": ["broom", "knee"], "act": "sweep", "lean": -50.0, "slump": 8.0, "crouch": 0.09, "back": 0.10, "head": 6.0, "look": 8.0, "spread": 1.5,
		"step": 0.09, "period": 3.0, "prop": "broom"},
	"do_wave": {"hold": ["wave", ""], "act": "wave", "look": 4.0, "head": 2.0, "bias": 0.3, "period": 3.2},
	"do_what": {"hold": ["ask", "ask"], "act": "what", "look": 3.0, "lean": -4.0, "period": 2.6},
}

## Where a held hand goes, from the shoulder, in arm lengths: [inward, up,
## forward], then which way the elbow points: [outward, up, forward].
const HOLDS := {
	"phone": [Vector3(0.24, -0.36, 0.50), Vector3(0.35, -1.0, -0.2)],
	"ear": [Vector3(0.20, 0.40, 0.10), Vector3(0.7, -0.8, 0.5)],
	"pocket": [Vector3(-0.02, -0.86, 0.10), Vector3(0.7, 0.0, -1.0)],
	"back": [Vector3(0.34, -0.74, -0.38), Vector3(1.0, 0.0, -0.4)],
	"strap": [Vector3(0.10, -0.22, 0.30), Vector3(0.4, -1.0, 0.0)],
	"load": [Vector3(0.12, 0.80, 0.02), Vector3(1.0, 0.0, 0.4)],
	"hip": [Vector3(-0.02, -0.72, 0.02), Vector3(1.0, 0.0, -0.6)],
	"fold": [Vector3(0.52, -0.44, 0.40), Vector3(0.5, -1.0, 0.1)],
	"fold_in": [Vector3(0.50, -0.50, 0.34), Vector3(0.5, -1.0, 0.1)],
	"pallu": [Vector3(0.26, -0.34, 0.30), Vector3(0.6, -1.0, -0.2)],
	"clutch": [Vector3(0.30, -0.52, 0.36), Vector3(0.5, -0.8, -0.6)],
	"stick": [Vector3(-0.12, -0.70, 0.36), Vector3(0.4, -0.3, -1.0)],
	"cup": [Vector3(0.18, -0.34, 0.42), Vector3(0.5, -1.0, -0.2)],
	"reach": [Vector3(0.05, -0.38, 0.62), Vector3(0.6, -1.0, -0.2)],
	"knee": [Vector3(0.10, -0.42, 0.62), Vector3(1.0, -0.4, 0.0)],
	"broom": [Vector3(0.10, -0.70, 0.52), Vector3(0.8, 0.2, -0.8)],
	"wave": [Vector3(-0.30, 0.60, 0.26), Vector3(1.0, -0.5, 0.0)],
	"ask": [Vector3(-0.16, -0.36, 0.50), Vector3(0.6, -1.0, -0.3)],
}

## Which styles suit which body; the first is the most typical.
const WALKS_FOR := {
	"male": ["office", "phone", "pockets", "easy", "swagger", "call", "shopping", "rush", "one_pocket"],
	"male_thin": ["bouncy", "slouch", "rush", "phone", "straps", "pockets", "call", "headload"],
	"male_strong": ["swagger", "headload", "easy", "one_pocket", "shopping"],
	"male_heavy": ["heavy", "heavy_back", "heavy_hot", "call", "shopping", "phone"],
	"male_old": ["old_back", "old_stick", "old_walk", "old_shuffle"],
	"female": ["w_easy", "w_brisk", "w_phone", "w_bag", "call", "saree"],
	"female_heavy": ["heavy_hot", "saree", "w_bag", "heavy"],
	"female_old": ["old_w_waddle", "saree", "saree_load", "old_walk", "w_bag"],
}
const STANDS_FOR := {
	"phone": "idle_phone", "w_phone": "idle_phone", "call": "idle_call", "shopping": "idle_bag", "w_bag": "idle_bag",
	"headload": "idle_load", "saree_load": "idle_load", "old_stick": "idle_stick", "old_back": "idle_back",
	"heavy_back": "idle_back", "pockets": "idle_shift", "one_pocket": "idle_shift", "swagger": "idle_hips",
	"heavy": "idle_hips", "slouch": "idle_shift",
}


## Things done on an errand, in the order they sit in the crowd's pose texture.
const DOINGS := ["do_sip", "do_browse", "do_wall", "do_squat", "do_sweep", "do_wave", "do_what"]

static var _prep := {}      ## "body/style" -> solved numbers


static func style(name: String) -> Dictionary:
	var s := WALK.duplicate()
	s.merge(STYLES.get(name, {}), true)
	return s


static func idle(name: String) -> Dictionary:
	var s := STAND.duplicate()
	s.merge(IDLES.get(name, {}), true)
	return s


static func run_for(body: String) -> String:
	if body.ends_with("_old"):
		return "run_old"
	if body.ends_with("_heavy"):
		return "run_heavy"
	return "run_w" if body.begins_with("female") else "run"


static func stand_for(walk: String) -> String:
	return STANDS_FOR.get(walk, "idle")


## Leg length of a body over the reference leg: steps and pace scale with it.
static func leg_scale(heads: Array[Vector3]) -> float:
	return ((heads[14] - heads[15]).length() + (heads[15] - heads[16]).length()) / 0.86


## Metres walked per loop of the style (two steps).
static func stride(name: String, heads: Array[Vector3]) -> float:
	return float(style(name).stride) * leg_scale(heads)


static func pace(name: String, heads: Array[Vector3]) -> float:
	return float(style(name).v) * sqrt(leg_scale(heads))


## Pose of a walk or run at `ph` 0..1 (0 = the +X foot lands):
## {bone name: local rotation, "_pos": hips offset from rest}.
static func walk_pose(ph: float, name: String, heads: Array[Vector3]) -> Dictionary:
	var s := style(name)
	var k := leg_scale(heads)
	var key := "%s/%.4f/%.4f" % [name, k, heads[16].z]
	if not _prep.has(key):
		_prep[key] = _pelvis_height(s, k, heads)
	var c := cos(TAU * ph)
	var sn := sin(TAU * ph)
	var limp: float = s.limp
	var feet := [_foot(ph, s, k, heads, 0), _foot(ph, s, k, heads, 1)]
	var pel := Vector3(float(s.sway) * k * sn, float(_prep[key]) + _bob(ph, s, k), 0.0)
	var pel_rot := Vector3(0.0, float(s.turn) * c, float(s.list) * sin(TAU * (ph - 0.02)))
	if limp > 0.0:
		pel_rot.z += 4.0 * limp * maxf(0.0, sn)
	var lean: float = s.lean
	var slump: float = s.slump
	var twist := -(float(s.turn) + float(s.counter)) * cos(TAU * (ph - 0.02))
	var spine := Vector3(lean * 0.55 - slump * 0.35, twist * 0.45, -pel_rot.z * 0.75 + float(s.side) * 0.5)
	var chest := Vector3(lean * 0.45 - slump * 0.65 - 0.8 * cos(TAU * 2.0 * (ph - 0.1)), twist * 0.55, -pel_rot.z * 0.35 + float(s.side) * 0.5)
	if limp > 0.0:
		spine.x -= 5.0 * limp * maxf(0.0, sn)
	# the head stays level and facing the way they are going
	var up := -(spine + chest)
	var neck := Vector3(up.x * 0.45 + float(s.head) * 0.4, float(s.counter) * c * 0.45, up.z * 0.2)
	var head := Vector3(up.x * 0.4 + float(s.head) * 0.6 + 1.0 * cos(TAU * 2.0 * (ph - 0.18)), float(s.counter) * c * 0.45, up.z * 0.2)
	var arms := []
	for i in 2:
		var hold: String = s.hold[i]
		var f := -SIDE[i] * cos(TAU * (ph - 0.035))       # 1 = this arm fully forward
		if hold != "":
			var jig := 0.012 * cos(TAU * 2.0 * (ph - 0.1))
			var fwd := 0.02 * f if hold != "stick" else 0.16 * f
			arms.append({"hold": hold, "off": Vector3(0, jig, fwd)})
			continue
		var a: float = s.arm[i]
		var fe: float = 0.5 - 0.5 * SIDE[i] * cos(TAU * (ph - 0.08))
		var swing := a * (f * 0.95 - 0.05) - (6.0 if not s.run else 14.0) + float(s.arm_off) - (spine.x + chest.x) * 0.8
		arms.append({"upper": Vector3(swing, float(s.inward) * SIDE[i] * 0.3, (float(s.abduct) + a * 0.05 * absf(f)) * SIDE[i]),
			"lower": Vector3(float(s.elbow) + float(s.flex) * fe * fe, float(s.inward) * SIDE[i] * (0.2 + 0.6 * fe), 0.0),
			"hand": Vector3(4.0 - 7.0 * SIDE[i] * cos(TAU * (ph - 0.16)), 0, 0)})
	return _compose(heads, pel, pel_rot, feet, spine, chest, neck, head, arms)


## Pose of a standing habit at `ph` 0..1 of its loop. Feet stay planted.
static func idle_pose(ph: float, name: String, heads: Array[Vector3]) -> Dictionary:
	var s := idle(name)
	var k := leg_scale(heads)
	# weight settles on one leg, holds, then moves over: flattened sine
	var w := clampf(sin(TAU * ph) * 1.6, -1.0, 1.0)
	w = w * (1.5 - 0.5 * w * w) * (1.0 - absf(s.bias)) + float(s.bias)
	var breath := sin(TAU * 2.0 * ph)
	var pel := Vector3(float(s.weight) * k * w, -(float(s.crouch) + 0.004 * absf(w)) * k, 0.004 * breath + float(s.back) * k)
	var pel_rot := Vector3(0.0, 2.5 * w, 70.0 * float(s.weight) * w)
	var feet := []
	for i in 2:
		var a := heads[LEG[i][2]]
		a.x = SIDE[i] * (absf(heads[LEG[i][0]].x) * float(s.spread))
		a.z += float(s.step) * k * (-1.0 if i == 0 else 1.0)
		feet.append({"at": a, "pitch": 0.0, "yaw": -float(s.toe) * SIDE[i]})
	var tk: float = s.talk
	var g := sin(TAU * 3.0 * ph) * tk
	var spine := Vector3(float(s.lean) * 0.5 - float(s.slump) * 0.35, -1.5 * w, -pel_rot.z * 0.7)
	var chest := Vector3(float(s.lean) * 0.5 - float(s.slump) * 0.65 + 0.9 * breath, 3.0 * g, -pel_rot.z * 0.4)
	var up := -(spine + chest)
	# the head turns, stays, and comes back rather than sweeping like a fan
	var lk := clampf(sin(TAU * (ph + 0.17)) * 2.2, -1.0, 1.0) * (0.75 + 0.25 * sin(TAU * 2.0 * ph))
	var neck := Vector3(up.x * 0.45 + float(s.head) * 0.4, float(s.look) * lk * 0.4, 0.0)
	var head := Vector3(up.x * 0.4 + float(s.head) * 0.6 + 2.5 * g * cos(TAU * 5.0 * ph), float(s.look) * lk * 0.6, 1.5 * w)
	var arms := []
	for i in 2:
		var hold: String = s.hold[i]
		if tk > 0.0:
			var lift := maxf(0.0, sin(TAU * (ph * 2.0 + 0.5 * i))) * tk
			arms.append({"upper": Vector3(8.0 + 22.0 * lift, 14.0 * SIDE[i], 7.0 * SIDE[i]),
				"lower": Vector3(28.0 + 62.0 * lift, (20.0 - 34.0 * lift) * SIDE[i], 0.0), "hand": Vector3(10.0 * g, 0, 0)})
		elif hold != "":
			arms.append({"hold": hold, "off": Vector3(0, 0.006 * breath, 0) + _act(s.act, ph, i)})
		else:
			arms.append({"upper": Vector3(2.0 - (spine.x + chest.x) * 0.8, 6.0 * SIDE[i], (float(s.abduct) + breath * 0.6) * SIDE[i]),
				"lower": Vector3(float(s.elbow) + 1.5 * w, 10.0 * SIDE[i], 0.0), "hand": Vector3(5.0, 0, 0)})
	return _compose(heads, pel, pel_rot, feet, spine, chest, neck, head, arms)


## What the hand is up to at `ph`: an offset like HOLDS, [inward, up, forward].
static func _act(act: String, ph: float, i: int) -> Vector3:
	match act:
		"sip":
			var up := smoothstep(0.12, 0.24, ph) * (1.0 - smoothstep(0.36, 0.48, ph)) if i == 0 else 0.0
			return Vector3(0.10, 0.56, -0.06) * up
		"reach":
			var go := maxf(0.0, sin(TAU * 2.0 * ph)) if i == 0 else 0.0
			return Vector3(-0.22 * sin(TAU * ph), 0.05, 0.18) * go
		"sweep":
			return Vector3(-0.34 * sin(TAU * 2.0 * ph), 0.05 * absf(cos(TAU * 2.0 * ph)), 0.0) if i == 0 else Vector3.ZERO
		"wave":
			return Vector3(0.20 * sin(TAU * 4.0 * ph), 0.0, 0.0) if i == 0 else Vector3.ZERO
		"what":
			var jab := maxf(0.0, sin(TAU * 2.0 * ph))
			return Vector3(-0.10, 0.10, 0.06) * jab
	return Vector3.ZERO


# ------------------------------------------------------------------ feet

static func _bob(ph: float, s: Dictionary, k: float) -> float:
	# walking vaults over the standing leg (highest mid-stance); running
	# sinks into it and is highest in the air
	var b := float(s.bob) * k * cos(TAU * 2.0 * (ph - float(s.duty) * 0.5))
	return -b if s.run else b


## Where a foot is at phase `ph`: ankle position in model space, pitch
## (+ = toes up) and yaw. The sole's contact point moves back exactly
## `stride` metres per loop while planted.
static func _foot(ph: float, s: Dictionary, k: float, heads: Array[Vector3], i: int) -> Dictionary:
	var limp: float = s.limp
	var t := fposmod(ph - (0.5 - 0.05 * limp) * i, 1.0)
	var duty: float = float(s.duty) + (0.05 * limp if i == 1 else -0.05 * limp)
	var rest := heads[LEG[i][2]]
	var hip_x := absf(heads[LEG[i][0]].x)
	var out := {"yaw": -float(s.toe) * SIDE[i]}
	var span: float = float(s.stride) * k
	var x: float = SIDE[i] * hip_x * float(s.width)
	var centre := rest.z + (0.045 if not s.run else 0.10) * k
	var pos: Vector3
	var pitch: float
	if t < duty:
		pitch = _stance_pitch(t / duty, s)
		pos = _roll(pitch, rest, k) + Vector3(0, 0, centre - rest.z + span * (t - duty * 0.5))
	else:
		var w := (t - duty) / (1.0 - duty)
		var pa := _stance_pitch(1.0, s)
		var pb := _stance_pitch(0.0, s)
		var a := _roll(pa, rest, k) + Vector3(0, 0, centre - rest.z + span * duty * 0.5)
		var b := _roll(pb, rest, k) + Vector3(0, 0, centre - rest.z - span * duty * 0.5)
		var belt := span * (1.0 - duty) * 0.7
		pos = Vector3(0, 0, _hermite(a.z, b.z, belt, belt, w))
		var lift: float = float(s.lift) * k
		pos.y = lerpf(a.y, b.y, smoothstep(0.0, 1.0, w)) + lift * pow(sin(PI * pow(w, 0.72)), 1.3)
		pitch = pa * (1.0 - smoothstep(0.0, 0.55, w)) + pb * smoothstep(0.45, 0.95, w)
		# toes must clear the ground on the way through
		var toe_y := pos.y - rest.y * cos(deg_to_rad(pitch)) + 0.17 * k * sin(deg_to_rad(pitch))
		pos.y += maxf(0.0, 0.012 * sin(PI * w) - toe_y)
		x += SIDE[i] * 0.012 * sin(PI * w)
	pos.x = x
	out["at"] = pos
	out["pitch"] = pitch
	return out


## Heel lands toes-up, the foot flattens, then the heel peels off.
static func _stance_pitch(u: float, s: Dictionary) -> float:
	return float(s.strike) * (1.0 - smoothstep(0.0, 0.2, u)) - float(s.push) * pow(smoothstep(0.42, 1.0, u), 1.6)


## Ankle position when the foot is pitched about its heel (toes up) or its
## ball (heel up), the contact point staying where it is on the ground.
static func _roll(pitch: float, rest: Vector3, k: float) -> Vector3:
	var pivot := Vector3(0, 0, rest.z + (0.05 if pitch > 0.0 else -0.115) * k)
	return pivot + Basis(Vector3.RIGHT, deg_to_rad(pitch)) * (Vector3(0, rest.y, rest.z) - pivot)


static func _hermite(a: float, b: float, ta: float, tb: float, w: float) -> float:
	var w2 := w * w
	var w3 := w2 * w
	return a * (2.0 * w3 - 3.0 * w2 + 1.0) + ta * (w3 - 2.0 * w2 + w) + b * (3.0 * w2 - 2.0 * w3) + tb * (w3 - w2)


## Hips height offset that lets every planted foot reach the ground.
static func _pelvis_height(s: Dictionary, k: float, heads: Array[Vector3]) -> float:
	var best := 0.0
	for n in 32:
		var ph := n / 32.0
		for i in 2:
			var limp: float = s.limp
			var t := fposmod(ph - (0.5 - 0.05 * limp) * i, 1.0)
			# a runner is already up on the toes by the end: only the landing counts
			if t > (float(s.duty) * 0.7 if s.run else float(s.duty) - 0.05):
				continue
			var hip := heads[LEG[i][0]]
			var reach := ((heads[LEG[i][1]] - hip).length() + (heads[LEG[i][2]] - heads[LEG[i][1]]).length()) * 0.997
			var at: Vector3 = _foot(ph, s, k, heads, i).at
			var dx := at.x - hip.x - float(s.sway) * k * sin(TAU * ph)
			var dz: float = at.z - hip.z + SIDE[i] * absf(hip.x) * sin(deg_to_rad(float(s.turn))) * cos(TAU * ph)
			var top := at.y + sqrt(maxf(reach * reach - dx * dx - dz * dz, 0.01)) - hip.y
			best = minf(best, top - _bob(ph, s, k))
	return best - float(s.crouch) * k


# ------------------------------------------------------------------ solving

static func _e(v: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z)))


## Rotations [upper, lower] (both in the parent's space) that put the end of a
## two-bone limb at `d` from its root, the middle joint bulging towards `pole`.
## `flip` -1 for knees (they bend back), +1 for elbows.
static func _solve(d: Vector3, r1: Vector3, r2: Vector3, pole: Vector3, flip: float) -> Array[Basis]:
	var l1 := r1.length()
	var l2 := r2.length()
	var dist := clampf(d.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.9995)
	var dir := d.normalized()
	d = dir * dist
	var f := (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var mid := dir * l1 * ca + f * l1 * sqrt(1.0 - ca * ca)
	var axis := dir.cross(f).normalized() * -flip
	return [_frame(mid / l1, axis) * _frame(r1 / l1, Vector3.RIGHT).transposed(),
		_frame((d - mid) / l2, axis) * _frame(r2 / l2, Vector3.RIGHT).transposed()]


static func _frame(down: Vector3, x: Vector3) -> Basis:
	var ax := (x - down * x.dot(down)).normalized()
	return Basis(ax, -down, ax.cross(-down))


static func _compose(heads: Array[Vector3], pel: Vector3, pel_rot: Vector3, feet: Array, spine: Vector3, chest: Vector3,
		neck: Vector3, head: Vector3, arms: Array) -> Dictionary:
	var rp := _e(pel_rot)
	var inv := rp.transposed()
	var out := {"_pos": pel, "Hips": rp.get_rotation_quaternion(), "Spine": _e(spine).get_rotation_quaternion(),
		"Chest": _e(chest).get_rotation_quaternion(), "Neck": _e(neck).get_rotation_quaternion(), "Head": _e(head).get_rotation_quaternion()}
	var hips := heads[1]
	for i in 2:
		var p: String = "L_" if i == 0 else "R_"
		var hip := heads[LEG[i][0]]
		var knee := heads[LEG[i][1]]
		var ank := heads[LEG[i][2]]
		var ft: Dictionary = feet[i]
		var yaw := deg_to_rad(ft.yaw)
		var d := inv * (Vector3(ft.at) - hips - pel) - (hip - hips)
		var pole := inv * (Basis(Vector3.UP, yaw) * Vector3(0, 0, -1))
		var q := _solve(d, knee - hip, ank - knee, pole, -1.0)
		out[p + "UpperLeg"] = q[0].get_rotation_quaternion()
		out[p + "LowerLeg"] = (q[0].transposed() * q[1]).get_rotation_quaternion()
		var fb := inv * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(ft.pitch))
		out[p + "Foot"] = (q[1].transposed() * fb).get_rotation_quaternion()
		# arms
		var a: Dictionary = arms[i]
		if a.has("hold"):
			var sh := heads[ARM[i][0]]
			var el := heads[ARM[i][1]]
			var wr := heads[ARM[i][2]]
			var arm_l := (el - sh).length() + (wr - el).length()
			var to: Vector3 = HOLDS[a.hold][0]
			var po: Vector3 = HOLDS[a.hold][1]
			var off: Vector3 = a.off
			if a.hold == "back" and i == 1:
				off.y -= 0.10      # one hand holds the other wrist
			var hd := Vector3(-SIDE[i] * (to.x + off.x), to.y + off.y, -(to.z + off.z)) * arm_l
			var q2 := _solve(hd, el - sh, wr - el, Vector3(SIDE[i] * po.x, po.y, -po.z), 1.0)
			out[p + "UpperArm"] = q2[0].get_rotation_quaternion()
			out[p + "LowerArm"] = (q2[0].transposed() * q2[1]).get_rotation_quaternion()
			# a stick is held upright; anything else follows the forearm
			out[p + "Hand"] = (rp * _e(spine) * _e(chest) * q2[1]).transposed().get_rotation_quaternion() if a.hold in ["stick", "broom"] else Quaternion.IDENTITY
		else:
			out[p + "UpperArm"] = _e(a.upper).get_rotation_quaternion()
			out[p + "LowerArm"] = _e(a.lower).get_rotation_quaternion()
			out[p + "Hand"] = _e(a.hand).get_rotation_quaternion()
	return out


## Pose of any clip name (walk style or standing habit).
static func pose(ph: float, name: String, heads: Array[Vector3]) -> Dictionary:
	return idle_pose(ph, name, heads) if IDLES.has(name) else walk_pose(ph, name, heads)


## Skinning matrices (bone pose x inverse rest) of a pose, in BONES order.
static func matrices(p: Dictionary, heads: Array[Vector3]) -> Array[Transform3D]:
	var glob: Array[Transform3D] = []
	var out: Array[Transform3D] = []
	for i in Humanoid.BONES.size():
		var parent: int = Humanoid.BONES[i][1]
		var local := heads[i] - (heads[parent] if parent >= 0 else Vector3.ZERO)
		if i == 1:
			local += p.get("_pos", Vector3.ZERO)
		var t := Transform3D(Basis(p.get(Humanoid.BONES[i][0], Quaternion.IDENTITY)), local)
		var g := glob[parent] * t if parent >= 0 else t
		glob.append(g)
		out.append(g * Transform3D(Basis.IDENTITY, -heads[i]))
	return out


# ------------------------------------------------------------------ carried things

const PROPS := ["", "phone", "phone_ear", "bag", "basket", "stick", "cup", "broom"]


## Adds a carried thing to a body mesh, fixed to the bone that holds it.
static func add_prop(bb: BodyBuilder, prop: String, hd: Array[Vector3]) -> void:
	var hand := hd[9]
	match prop:
		"phone":
			bb.box(9, hand + Vector3(-0.02, -0.11, -0.045), Vector3(0.07, 0.15, 0.012), 3, "", 0.2, false, Basis(Vector3.RIGHT, -0.5))
		"phone_ear":
			bb.box(9, hand + Vector3(-0.035, -0.08, 0.0), Vector3(0.012, 0.14, 0.066), 3, "", 0.2)
		"bag":
			bb.pillow(9, hand + Vector3(0.0, -0.36, 0.0), Vector3(0.12, 0.32, 0.27), 5, "cloth", 0.2, 0.4, Basis.IDENTITY, 4, 8)
			bb.box(9, hand + Vector3(0.0, -0.16, 0.0), Vector3(0.012, 0.14, 0.11), 5, "", 0.2)
		"basket":
			var top := hd[5] + Vector3(0, 0.155, 0.035)
			bb.loft([BodyBuilder.ring(top, 0.15, 0.15, {5: 1.0}), BodyBuilder.ring(top + Vector3(0, 0.14, 0), 0.24, 0.24, {5: 1.0}),
				BodyBuilder.ring(top + Vector3(0, 0.22, 0), 0.15, 0.15, {5: 1.0})], [5, 1], [["cloth", 0.2], ["cloth", 0.2]], true, true)
		"stick":
			# upright: the hand itself is kept level while leaning on it
			bb.box(9, hand + Vector3(-0.01, -0.09, -0.02), Vector3(0.026, 0.026, 0.13), 3, "", 0.2)
			bb.box(9, hand + Vector3(-0.01, -0.46, -0.02), Vector3(0.022, 0.72, 0.022), 3, "", 0.2)
		"cup":
			# a cutting-chai glass
			bb.box(9, hand + Vector3(-0.03, -0.09, -0.05), Vector3(0.045, 0.045, 0.075), 3, "", 0.2)
		"broom":
			# a jhadu: short handle, a fan of straw, swept in front of the feet
			var tilt := Basis(Vector3.RIGHT, 0.5)
			var down := tilt * Vector3.DOWN
			bb.box(9, hand + down * 0.16, Vector3(0.03, 0.36, 0.03), 5, "", 0.2, false, tilt)
			bb.box(9, hand + down * 0.55, Vector3(0.16, 0.46, 0.035), 1, "cloth", 0.2, false, tilt)
