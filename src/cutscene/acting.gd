class_name Acting
extends SkeletonModifier3D
## Acts on top of whatever a Humanoid's body is doing: hand gestures, held
## poses, head and back movement and the mouth. Hands are placed by inverse
## kinematics from the shoulder, so a gesture fits every body, standing,
## walking or seated, and springs carry the hands between key positions so
## nothing snaps.
##
## A hand position is [reach, elbow, wrist]: `reach` from the shoulder in arm
## lengths as (inward, up, forward), `elbow` the way the elbow points as
## (outward, up, forward), `wrist` an optional turn of the hand in degrees.

const UPPER := [7, 11]
const LOWER := [8, 12]
const HAND := [9, 13]
const SIDE: Array[float] = [1.0, -1.0]

const LOWP := Vector3(0.5, -1.0, -0.3)

## Held until changed. r and l are the person's right and left hand, h the
## head and s the back as (pitch, yaw, roll) degrees, + pitch looks up.
const POSES := {
	"": {},
	"phone": {"r": [Vector3(0.24, -0.34, 0.50), Vector3(0.35, -1.0, -0.2)], "h": Vector3(-24, 0, 0), "s": Vector3(-4, 0, 0)},
	"call": {"r": [Vector3(0.00, 0.23, 0.15), Vector3(0.6, -1.0, 0.6)], "h": Vector3(-3, 0, -6)},
	"film": {"r": [Vector3(0.22, 0.10, 0.72), Vector3(0.5, -1.0, 0.0)], "l": [Vector3(0.30, 0.04, 0.68), Vector3(0.5, -1.0, 0.0)]},
	"hips": {"r": [Vector3(-0.02, -0.72, 0.02), Vector3(1.0, 0.0, -0.6)], "l": [Vector3(-0.02, -0.72, 0.02), Vector3(1.0, 0.0, -0.6)]},
	"hip": {"l": [Vector3(-0.02, -0.72, 0.02), Vector3(1.0, 0.0, -0.6)]},
	"cross": {"r": [Vector3(0.52, -0.42, 0.40), Vector3(0.5, -1.0, 0.1)], "l": [Vector3(0.50, -0.50, 0.34), Vector3(0.5, -1.0, 0.1)], "s": Vector3(2, 0, 0)},
	"back": {"r": [Vector3(0.34, -0.74, -0.38), Vector3(1.0, 0.0, -0.4)], "l": [Vector3(0.34, -0.84, -0.38), Vector3(1.0, 0.0, -0.4)], "s": Vector3(2, 0, 0)},
	"clasp": {"r": [Vector3(0.34, -0.56, 0.40), Vector3(0.7, -0.8, -0.5)], "l": [Vector3(0.36, -0.58, 0.36), Vector3(0.7, -0.8, -0.5)]},
	"pocket": {"l": [Vector3(-0.02, -0.86, 0.10), Vector3(0.7, 0.0, -1.0)]},
	"hold": {"r": [Vector3(0.10, -0.42, 0.44), Vector3(0.5, -1.0, -0.2)]},              # a cup, a corn cob
	"carry": {"r": [Vector3(0.10, -0.42, 0.56), Vector3(0.5, -1.0, -0.2)], "l": [Vector3(0.10, -0.42, 0.56), Vector3(0.5, -1.0, -0.2)], "s": Vector3(3, 0, 0)},
	"dance_a": {"r": [Vector3(-0.35, 0.75, 0.15), Vector3(1.0, -0.2, 0.0)], "l": [Vector3(-0.30, -0.10, 0.55), LOWP], "h": Vector3(2, 0, 10), "s": Vector3(0, 0, 8)},
	"dance_b": {"l": [Vector3(-0.35, 0.75, 0.15), Vector3(1.0, -0.2, 0.0)], "r": [Vector3(-0.30, -0.10, 0.55), LOWP], "h": Vector3(2, 0, -10), "s": Vector3(0, 0, -8)},
	"drum_a": {"r": [Vector3(-0.04, -0.34, 0.42), Vector3(0.9, -0.5, -0.4)], "l": [Vector3(-0.10, -0.52, 0.40), Vector3(0.9, -0.5, -0.4)], "s": Vector3(4, 0, 0)},
	"drum_b": {"r": [Vector3(-0.10, -0.52, 0.40), Vector3(0.9, -0.5, -0.4)], "l": [Vector3(-0.04, -0.34, 0.42), Vector3(0.9, -0.5, -0.4)], "s": Vector3(-2, 0, 0)},
	"sad": {"h": Vector3(-20, 0, 4), "s": Vector3(-7, 0, 0), "r": [Vector3(0.36, -0.62, 0.30), LOWP], "l": [Vector3(0.36, -0.66, 0.28), LOWP]},
	"cry": {"h": Vector3(-22, 0, 0), "s": Vector3(-9, 0, 0), "r": [Vector3(0.36, 0.26, 0.34), Vector3(0.5, -1.0, 0.2)], "l": [Vector3(0.40, -0.50, 0.30), LOWP]},
	"strap": {"l": [Vector3(0.10, -0.22, 0.30), Vector3(0.4, -1.0, 0.0)]},
	"umbrella": {"r": [Vector3(0.14, -0.20, 0.42), Vector3(0.5, -1.0, -0.1)]},
}

## One-shot moves: [[second, pose part...], ...]; the last key is the length.
const MOVES := {
	# talking with the hands
	"open": [[0.0, {"r": [Vector3(-0.02, -0.38, 0.58), LOWP]}], [0.75, {"r": [Vector3(-0.14, -0.46, 0.56), LOWP]}], [1.25, {}]],
	"open_l": [[0.0, {"l": [Vector3(-0.02, -0.38, 0.56), LOWP]}], [0.75, {"l": [Vector3(-0.14, -0.46, 0.54), LOWP]}], [1.25, {}]],
	"both": [[0.0, {"r": [Vector3(0.08, -0.38, 0.54), LOWP], "l": [Vector3(0.08, -0.38, 0.54), LOWP]}],
		[0.5, {"r": [Vector3(-0.22, -0.40, 0.52), LOWP], "l": [Vector3(-0.22, -0.40, 0.52), LOWP], "h": Vector3(4, 0, 0)}], [1.3, {}]],
	"beat": [[0.0, {"r": [Vector3(0.14, -0.22, 0.52), LOWP]}], [0.28, {"r": [Vector3(0.14, -0.42, 0.56), LOWP], "h": Vector3(-6, 0, 0)}],
		[0.56, {"r": [Vector3(0.12, -0.24, 0.52), LOWP]}], [0.84, {"r": [Vector3(0.12, -0.44, 0.56), LOWP], "h": Vector3(-6, 0, 0)}], [1.2, {}]],
	"count": [[0.0, {"l": [Vector3(0.22, -0.30, 0.44), LOWP], "r": [Vector3(0.30, -0.16, 0.46), LOWP]}], [0.35, {"l": [Vector3(0.22, -0.30, 0.44), LOWP], "r": [Vector3(0.30, -0.26, 0.46), LOWP]}],
		[0.7, {"l": [Vector3(0.22, -0.30, 0.44), LOWP], "r": [Vector3(0.30, -0.16, 0.46), LOWP]}], [1.05, {"l": [Vector3(0.22, -0.30, 0.44), LOWP], "r": [Vector3(0.30, -0.26, 0.46), LOWP]}], [1.5, {}]],
	"point": [[0.0, {"r": [Vector3(0.12, -0.10, 0.90), LOWP], "s": Vector3(-4, 0, 0)}], [1.0, {}]],
	"point_away": [[0.0, {"r": [Vector3(-0.66, 0.04, 0.62), LOWP], "h": Vector3(0, -24, 0)}], [1.3, {}]],
	"point_self": [[0.0, {"r": [Vector3(0.42, -0.24, 0.26), Vector3(1.0, -0.4, 0.0)], "h": Vector3(3, 0, 3)}], [1.1, {}]],
	"finger": [[0.0, {"r": [Vector3(0.08, 0.10, 0.52), LOWP]}], [0.3, {"r": [Vector3(0.02, 0.06, 0.60), LOWP], "h": Vector3(-5, 0, 0)}], [0.6, {"r": [Vector3(0.10, 0.10, 0.54), LOWP]}],
		[0.9, {"r": [Vector3(0.02, 0.05, 0.60), LOWP], "h": Vector3(-5, 0, 0)}], [1.3, {}]],
	"shrug": [[0.0, {"r": [Vector3(-0.30, -0.36, 0.40), LOWP], "l": [Vector3(-0.30, -0.36, 0.40), LOWP], "h": Vector3(2, 0, 9), "s": Vector3(2, 0, 0)}], [1.0, {}]],
	"stop": [[0.0, {"r": [Vector3(0.06, 0.02, 0.72), LOWP, Vector3(60, 0, 0)], "l": [Vector3(0.06, -0.10, 0.66), LOWP, Vector3(60, 0, 0)], "s": Vector3(4, 0, 0)}], [1.1, {}]],
	"chop": [[0.0, {"r": [Vector3(0.20, 0.02, 0.46), LOWP]}], [0.35, {"r": [Vector3(0.20, -0.42, 0.62), LOWP], "s": Vector3(-6, 0, 0), "h": Vector3(-4, 0, 0)}], [0.95, {}]],
	"wave_off": [[0.0, {"r": [Vector3(0.24, -0.04, 0.44), LOWP]}], [0.3, {"r": [Vector3(-0.36, -0.10, 0.58), LOWP], "h": Vector3(0, 10, 0)}], [0.8, {}]],
	"come": [[0.0, {"r": [Vector3(0.0, -0.06, 0.74), LOWP]}], [0.3, {"r": [Vector3(0.18, -0.02, 0.40), LOWP]}], [0.6, {"r": [Vector3(0.0, -0.06, 0.72), LOWP]}], [0.9, {"r": [Vector3(0.18, -0.02, 0.40), LOWP]}], [1.2, {}]],
	# greetings and handling things
	"wave": [[0.0, {"r": [Vector3(-0.16, 0.44, 0.34), LOWP]}], [0.3, {"r": [Vector3(0.06, 0.48, 0.34), LOWP]}], [0.6, {"r": [Vector3(-0.20, 0.46, 0.34), LOWP]}], [0.9, {"r": [Vector3(0.06, 0.48, 0.34), LOWP]}], [1.3, {}]],
	"namaste": [[0.0, {"r": [Vector3(0.40, -0.16, 0.42), Vector3(1.0, -0.6, 0.0), Vector3(50, 0, 0)], "l": [Vector3(0.40, -0.16, 0.42), Vector3(1.0, -0.6, 0.0), Vector3(50, 0, 0)], "h": Vector3(-12, 0, 0), "s": Vector3(-8, 0, 0)}], [1.5, {}]],
	"give": [[0.0, {"r": [Vector3(0.10, -0.34, 0.86), LOWP], "s": Vector3(-6, 0, 0)}], [1.4, {}]],
	"take": [[0.0, {"r": [Vector3(0.10, -0.36, 0.86), LOWP], "s": Vector3(-6, 0, 0)}], [0.8, {"r": [Vector3(0.28, -0.44, 0.36), LOWP]}], [1.3, {}]],
	"snatch": [[0.0, {"r": [Vector3(0.14, -0.20, 0.96), LOWP], "s": Vector3(-14, 0, 0)}], [0.35, {"r": [Vector3(0.10, 0.06, 0.34), LOWP], "s": Vector3(5, 0, 0)}], [1.3, {}]],
	"door": [[0.0, {"r": [Vector3(0.06, -0.46, 0.72), LOWP], "s": Vector3(-6, 0, 0)}], [0.16, {"r": [Vector3(-0.10, -0.42, 0.34), LOWP], "s": Vector3(4, 0, 0)}], [0.5, {}]],
	"yank": [[0.0, {"r": [Vector3(0.10, -0.20, 0.92), LOWP], "l": [Vector3(0.10, -0.24, 0.92), LOWP], "s": Vector3(-20, 0, 0)}],
		[0.2, {"r": [Vector3(-0.30, -0.18, 0.30), LOWP], "l": [Vector3(0.34, -0.20, 0.34), LOWP], "s": Vector3(12, 26, 0)}], [0.55, {}]],
	"eat": [[0.0, {"r": [Vector3(0.38, 0.24, 0.30), LOWP], "h": Vector3(-6, 0, 0)}], [0.9, {"r": [Vector3(0.10, -0.42, 0.44), LOWP]}], [1.2, {}]],
	"clap": [[0.0, {"r": [Vector3(0.10, -0.2, 0.55), LOWP], "l": [Vector3(0.10, -0.2, 0.55), LOWP]}], [0.18, {"r": [Vector3(0.40, -0.2, 0.55), LOWP], "l": [Vector3(0.40, -0.2, 0.55), LOWP]}],
		[0.36, {"r": [Vector3(0.10, -0.2, 0.55), LOWP], "l": [Vector3(0.10, -0.2, 0.55), LOWP]}], [0.54, {"r": [Vector3(0.40, -0.2, 0.55), LOWP], "l": [Vector3(0.40, -0.2, 0.55), LOWP]}], [0.9, {}]],
	# feelings
	"nod": [[0.0, {"h": Vector3(-13, 0, 0)}], [0.22, {"h": Vector3(3, 0, 0)}], [0.44, {"h": Vector3(-10, 0, 0)}], [0.7, {}]],
	"shake": [[0.0, {"h": Vector3(-3, 18, 0)}], [0.24, {"h": Vector3(-3, -18, 0)}], [0.48, {"h": Vector3(-3, 14, 0)}], [0.72, {"h": Vector3(-3, -10, 0)}], [0.95, {}]],
	"wobble": [[0.0, {"h": Vector3(0, 0, 13)}], [0.25, {"h": Vector3(0, 0, -13)}], [0.5, {"h": Vector3(0, 0, 11)}], [0.75, {"h": Vector3(0, 0, -8)}], [1.0, {}]],
	"tilt": [[0.0, {"h": Vector3(2, 0, 12)}], [1.2, {}]],
	"look_up": [[0.0, {"h": Vector3(24, 0, 0), "s": Vector3(4, 0, 0)}], [1.6, {}]],
	"look_down": [[0.0, {"h": Vector3(-24, 0, 0), "s": Vector3(-4, 0, 0)}], [1.6, {}]],
	"look_round": [[0.0, {"h": Vector3(0, 40, 0)}], [0.7, {"h": Vector3(0, -40, 0)}], [1.5, {}]],
	"recoil": [[0.0, {"s": Vector3(12, 0, 0), "h": Vector3(6, 0, 0), "r": [Vector3(0.10, -0.22, 0.42), LOWP], "l": [Vector3(0.10, -0.22, 0.42), LOWP]}], [0.9, {}]],
	"laugh": [[0.0, {"h": Vector3(14, 0, 0), "s": Vector3(7, 0, 0)}], [0.22, {"h": Vector3(8, 0, 3), "s": Vector3(1, 0, 0)}], [0.44, {"h": Vector3(14, 0, 0), "s": Vector3(6, 0, 0)}],
		[0.66, {"h": Vector3(7, 0, -3), "s": Vector3(0, 0, 0)}], [0.88, {"h": Vector3(12, 0, 0), "s": Vector3(5, 0, 0)}], [1.3, {}]],
	"sigh": [[0.0, {"s": Vector3(6, 0, 0), "h": Vector3(8, 0, 0)}], [0.6, {"s": Vector3(-7, 0, 0), "h": Vector3(-14, 0, 0)}], [1.6, {}]],
	"facepalm": [[0.0, {"r": [Vector3(0.42, 0.36, 0.32), Vector3(0.6, -1.0, 0.3)], "h": Vector3(-20, 0, 0), "s": Vector3(-6, 0, 0)}], [1.6, {}]],
	"scratch": [[0.0, {"r": [Vector3(0.16, 0.56, 0.0), Vector3(1.0, 0.0, 0.4)], "h": Vector3(-8, 0, 8)}], [0.3, {"r": [Vector3(0.18, 0.52, 0.0), Vector3(1.0, 0.0, 0.4)], "h": Vector3(-8, 0, 8)}],
		[0.6, {"r": [Vector3(0.16, 0.56, 0.0), Vector3(1.0, 0.0, 0.4)], "h": Vector3(-8, 0, 8)}], [1.1, {}]],
	"think": [[0.0, {"r": [Vector3(0.36, 0.14, 0.32), LOWP], "l": [Vector3(0.46, -0.46, 0.34), LOWP], "h": Vector3(-4, 10, 5)}], [1.8, {}]],
	"heart": [[0.0, {"r": [Vector3(0.40, -0.26, 0.26), Vector3(1.0, -0.5, 0.0)], "h": Vector3(-6, 0, 6)}], [1.5, {}]],
	"wipe": [[0.0, {"r": [Vector3(0.36, 0.32, 0.32), Vector3(0.6, -1.0, 0.2)], "h": Vector3(-10, 0, 0)}], [0.8, {}]],
	"hug": [[0.0, {"r": [Vector3(0.16, -0.06, 0.62), Vector3(1.0, -0.3, 0.0)], "l": [Vector3(0.16, -0.16, 0.62), Vector3(1.0, -0.3, 0.0)], "s": Vector3(-7, 0, 0), "h": Vector3(-4, 0, 10)}], [3.2, {}]],
	"pat": [[0.0, {"r": [Vector3(0.06, 0.00, 0.72), LOWP]}], [0.25, {"r": [Vector3(0.06, -0.06, 0.74), LOWP]}], [0.5, {"r": [Vector3(0.06, 0.00, 0.72), LOWP]}], [0.75, {"r": [Vector3(0.06, -0.06, 0.74), LOWP]}], [1.2, {}]],
	"pant": [[0.0, {"s": Vector3(-20, 0, 0), "h": Vector3(6, 0, 0), "r": [Vector3(0.0, -0.80, 0.36), LOWP], "l": [Vector3(0.0, -0.80, 0.36), LOWP]}], [0.4, {"s": Vector3(-16, 0, 0), "h": Vector3(6, 0, 0), "r": [Vector3(0.0, -0.80, 0.36), LOWP], "l": [Vector3(0.0, -0.80, 0.36), LOWP]}],
		[0.8, {"s": Vector3(-20, 0, 0), "h": Vector3(6, 0, 0), "r": [Vector3(0.0, -0.80, 0.36), LOWP], "l": [Vector3(0.0, -0.80, 0.36), LOWP]}], [1.4, {}]],
	"salute": [[0.0, {"r": [Vector3(0.10, 0.54, 0.24), Vector3(1.0, -0.1, 0.0)], "s": Vector3(3, 0, 0)}], [1.0, {}]],
}

var pose := ""                  ## a POSES name, held
var talking := 0.0              ## 0..1 how loud they are right now: opens the mouth
var energy := 0.6               ## how lively the head is while talking
var _move := ""
var _move_t := 0.0
var _arm_w: Array[float] = [0.0, 0.0]
var _arm_wv: Array[float] = [0.0, 0.0]
var _reach := [Vector3(0, -0.8, 0.1), Vector3(0, -0.8, 0.1)]
var _reach_v := [Vector3.ZERO, Vector3.ZERO]
var _elbow := [LOWP, LOWP]
var _wrist := [Vector3.ZERO, Vector3.ZERO]
var _head := Vector3.ZERO
var _head_v := Vector3.ZERO
var _spine := Vector3.ZERO
var _spine_v := Vector3.ZERO
var _t := 0.0
var _jaw := 0.0
var body_mesh: MeshInstance3D


func _init() -> void:
	name = "Acting"


## Start a move (a MOVES name); it takes over from the one playing.
func act(what: String) -> void:
	if not MOVES.has(what):
		push_warning("Acting: no move called " + what)
		return
	_move = what
	_move_t = 0.0


func busy() -> bool:
	return _move != ""


static func length_of(what: String) -> float:
	var k: Array = MOVES[what]
	return k[k.size() - 1][0]


## The key showing at this moment.
func _key() -> Dictionary:
	if _move == "":
		return {}
	var ks: Array = MOVES[_move]
	if _move_t >= float(ks[ks.size() - 1][0]):
		_move = ""
		return {}
	var out: Dictionary = ks[0][1]
	for k in ks:
		if _move_t >= float(k[0]):
			out = k[1]
	return out


static func _spring(x: Vector3, v: Vector3, goal: Vector3, w: float, dt: float) -> Array:
	# a touch under critical damping: hands settle rather than stop dead
	var n := ceili(dt / 0.02)
	var h := dt / n
	for i in n:
		v += ((goal - x) * w * w - v * 1.7 * w) * h
		x += v * h
	return [x, v]


func _process_modification_with_delta(delta: float) -> void:
	var dt := minf(delta, 0.25)
	_t += dt
	var k := _key()
	_move_t += dt
	var p: Dictionary = POSES.get(pose, {})
	var sk := get_skeleton()
	for i in 2:
		var side: String = "r" if i == 0 else "l"
		var want: Array = k.get(side, p.get(side, []))
		var goal_w := 0.0 if want.is_empty() else 1.0
		if not want.is_empty():
			if _arm_w[i] < 0.02:
				_reach[i] = Vector3(0.0, -0.82, 0.12)      # start from hanging, not from wherever it was last
				_reach_v[i] = Vector3.ZERO
			var r: Vector3 = want[0]
			if pose == "" or k.has(side):
				r += Vector3(0.0, sin(_t * 5.3 + i) * 0.012, 0.0)   # never quite still
			var s := _spring(_reach[i], _reach_v[i], r, 11.0, dt)
			_reach[i] = s[0]
			_reach_v[i] = s[1]
			_elbow[i] = (_elbow[i] as Vector3).lerp(want[1], 1.0 - exp(-9.0 * dt))
			var wr: Vector3 = want[2] if want.size() > 2 else Vector3.ZERO
			_wrist[i] = (_wrist[i] as Vector3).lerp(wr, 1.0 - exp(-9.0 * dt))
		_arm_w[i] = lerpf(_arm_w[i], goal_w, 1.0 - exp(-(9.0 if goal_w > 0.0 else 5.0) * dt))
		if _arm_w[i] > 0.01:
			_place_arm(sk, i)
	var h: Vector3 = k.get("h", p.get("h", Vector3.ZERO))
	var b: Vector3 = k.get("s", p.get("s", Vector3.ZERO))
	if talking > 0.02:
		# people nod and sway along with their own words
		h += Vector3(sin(_t * 6.1) * 3.0 + sin(_t * 3.7) * 2.2, sin(_t * 2.3) * 4.0, sin(_t * 1.9) * 2.5) * energy * minf(1.0, talking * 2.0 + 0.3)
		b += Vector3(sin(_t * 2.9) * 1.2, sin(_t * 1.7) * 2.0, 0.0) * energy
	var sh := _spring(_head, _head_v, h, 13.0, dt)
	_head = sh[0]
	_head_v = sh[1]
	var sb := _spring(_spine, _spine_v, b, 8.0, dt)
	_spine = sb[0]
	_spine_v = sb[1]
	_turn(sk, 2, _spine * 0.5)
	_turn(sk, 3, _spine * 0.5)
	_turn(sk, 4, _head * 0.4)
	_turn(sk, 5, _head * 0.6)
	_mouth(sk, dt)


static func _turn(sk: Skeleton3D, bone: int, deg: Vector3) -> void:
	if deg.length_squared() < 0.0004:
		return
	var q := Basis.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z))).get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, q * sk.get_bone_pose_rotation(bone))


func _place_arm(sk: Skeleton3D, i: int) -> void:
	var up: int = UPPER[i]
	var lo: int = LOWER[i]
	var ha: int = HAND[i]
	var r1 := sk.get_bone_rest(lo).origin
	var r2 := sk.get_bone_rest(ha).origin
	var arm := r1.length() + r2.length()
	var to: Vector3 = _reach[i]
	var po: Vector3 = _elbow[i]
	var d := Vector3(-SIDE[i] * to.x, to.y, -to.z) * arm
	var q := Gait._solve(d, r1, r2, Vector3(SIDE[i] * po.x, po.y, -po.z), 1.0)
	var w := _arm_w[i]
	sk.set_bone_pose_rotation(up, sk.get_bone_pose_rotation(up).slerp(q[0].get_rotation_quaternion(), w))
	sk.set_bone_pose_rotation(lo, sk.get_bone_pose_rotation(lo).slerp((q[0].transposed() * q[1]).get_rotation_quaternion(), w))
	var wr: Vector3 = _wrist[i]
	var hq := Basis.from_euler(Vector3(deg_to_rad(wr.x), deg_to_rad(wr.y), deg_to_rad(wr.z))).get_rotation_quaternion()
	sk.set_bone_pose_rotation(ha, sk.get_bone_pose_rotation(ha).slerp(hq, w))


## Opens the jaw in the people shader. The vector is where the chin goes, in
## the skeleton's space, so a tilted head still opens its mouth downwards.
func _mouth(sk: Skeleton3D, dt: float) -> void:
	_jaw = lerpf(_jaw, clampf(talking, 0.0, 1.0), 1.0 - exp(-26.0 * dt))
	if body_mesh == null:
		return
	var b := sk.get_bone_global_pose(5).basis
	body_mesh.set_instance_shader_parameter("jaw", b * Vector3(0.0, -0.013, 0.004) * _jaw)
