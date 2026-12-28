class_name SportPose
extends SkeletonModifier3D
## Bat, bowl, throw, kick, tackle, dive and cheer, on top of whatever the body
## was doing. A move is a few key poses; the hands go to where they should be
## by inverse kinematics, so both of them stay on the bat whatever the body.
##
## Body space here: x to the person's right, y up from the feet, z ahead. (The
## rig's "L_" bones are the ones on that right-hand side.)

enum { NONE, STANCE, BACKLIFT, SWING, LOFT, CARRY, BOWL, THROW, CATCH, CHEER, SAD, READY, KICK, TACKLE, DIVE_L, DIVE_R, HOLD, HOLD_UP, STRIKE, DRUM,
	KITE = 40, KITE_PULL, CARROM, FLICK, ROD, CAST, REEL, SHOW, HANG = 60, HANG_OUT, HANG_IN }      ## 17 to 39 belong to Holi and dahi handi

const LOOPS := [STANCE, BACKLIFT, CARRY, READY, HOLD, HOLD_UP, KITE, CARROM, ROD, REEL, HANG, HANG_OUT, HANG_IN]
const ARM := [[7, 8, 9], [11, 12, 13]]       ## right, left: upper, lower, hand
const LEG := [[14, 15, 16], [17, 18, 19]]
const FADE := 0.10

## key: [second, {hip: shift, yaw: degrees the body turns left, lean: (forward, , to the right),
## head: degrees left, r l: hands, bat: the way it points, rl ll: (thigh, shin, out)}]
const SIDE_ON := {"hip": Vector3(0, -0.10, 0), "yaw": -72.0, "lean": Vector3(16, 0, 0), "head": 62.0, "rl": Vector3(26, -34, 9), "ll": Vector3(26, -34, 9)}
const MOVES := {
	STANCE: [[0.0, {"r": Vector3(0.10, 0.80, 0.34), "l": Vector3(0.08, 0.88, 0.33), "bat": Vector3(0.15, -1.0, 0.12)}]],
	BACKLIFT: [[0.0, {"r": Vector3(0.24, 1.10, 0.28), "l": Vector3(0.18, 1.12, 0.33), "bat": Vector3(0.75, 0.75, -0.15)}]],
	SWING: [
		[0.0, {"r": Vector3(0.30, 1.14, 0.22), "l": Vector3(0.22, 1.12, 0.30), "bat": Vector3(0.8, 0.7, -0.2)}],
		[0.10, {"yaw": -46.0, "r": Vector3(-0.08, 0.86, 0.46), "l": Vector3(-0.14, 0.93, 0.44), "bat": Vector3(-0.12, -0.95, 0.35), "ll": Vector3(44, -30, 12), "rl": Vector3(-6, -34, 8)}],
		[0.20, {"yaw": -14.0, "r": Vector3(-0.28, 1.16, 0.44), "l": Vector3(-0.32, 1.22, 0.36), "bat": Vector3(-0.75, 0.25, 0.6), "ll": Vector3(40, -24, 12), "rl": Vector3(-14, -30, 8)}],
		[0.34, {"yaw": 6.0, "lean": Vector3(6, 0, 0), "head": 0.0, "r": Vector3(-0.30, 1.50, 0.22), "l": Vector3(-0.36, 1.48, 0.12), "bat": Vector3(-0.4, 0.3, -0.9), "ll": Vector3(34, -20, 12), "rl": Vector3(-14, -30, 8)}],
		[0.62, {"yaw": 0.0, "lean": Vector3(4, 0, 0), "head": 0.0, "r": Vector3(-0.28, 1.46, 0.22), "l": Vector3(-0.34, 1.44, 0.12), "bat": Vector3(-0.4, 0.3, -0.9), "ll": Vector3(20, -14, 8), "rl": Vector3(-10, -20, 8)}],
	],
	LOFT: [
		[0.0, {"r": Vector3(0.34, 1.22, 0.14), "l": Vector3(0.26, 1.18, 0.24), "bat": Vector3(0.6, 0.75, -0.5)}],
		[0.10, {"yaw": -40.0, "lean": Vector3(8, 0, 6), "r": Vector3(-0.08, 0.84, 0.48), "l": Vector3(-0.14, 0.91, 0.46), "bat": Vector3(-0.15, -0.85, 0.55), "ll": Vector3(40, -14, 12), "rl": Vector3(-4, -44, 8)}],
		[0.22, {"yaw": 0.0, "lean": Vector3(-8, 0, 0), "head": 0.0, "r": Vector3(-0.18, 1.52, 0.46), "l": Vector3(-0.22, 1.58, 0.38), "bat": Vector3(-0.4, 0.9, 0.35), "ll": Vector3(30, -8, 10), "rl": Vector3(-18, -30, 8)}],
		[0.42, {"yaw": 22.0, "lean": Vector3(-12, 0, 0), "head": -16.0, "r": Vector3(-0.24, 1.72, 0.12), "l": Vector3(-0.30, 1.68, 0.02), "bat": Vector3(-0.3, -0.2, -0.95), "ll": Vector3(24, -6, 10), "rl": Vector3(-22, -26, 8)}],
		[0.75, {"yaw": 14.0, "lean": Vector3(-6, 0, 0), "head": -10.0, "r": Vector3(-0.24, 1.66, 0.14), "l": Vector3(-0.30, 1.62, 0.04), "bat": Vector3(-0.3, -0.1, -0.95), "ll": Vector3(16, -6, 8), "rl": Vector3(-14, -18, 8)}],
	],
	HANG: [[0.0, {"r": Vector3(0.34, 1.72, 0.06), "l": Vector3(-0.36, 1.05, 0.14), "head": 10.0, "rl": Vector3(4, -10, 4), "ll": Vector3(14, -26, 10)}]],
	HANG_OUT: [[0.0, {"r": Vector3(0.44, 1.78, 0.02), "l": Vector3(-0.72, 1.62, 0.34), "head": 22.0, "lean": Vector3(4, 0, -14), "rl": Vector3(2, -8, 4), "ll": Vector3(-14, -24, 34)}]],
	HANG_IN: [[0.0, {"hip": Vector3(0.10, -0.12, 0), "r": Vector3(0.20, 1.50, 0.16), "l": Vector3(0.10, 1.44, 0.24), "head": -14.0, "lean": Vector3(14, 0, 12), "rl": Vector3(28, -48, 4), "ll": Vector3(24, -46, 2)}]],
	CARRY: [[0.0, {"r": Vector3(0.32, 0.92, 0.26), "bat": Vector3(-0.1, -0.35, 0.95)}]],
	BOWL: [      # 1.15 s of run-up; the ball goes at the end of it
		[0.0, {}], [0.78, {"r": Vector3(0.16, 1.24, 0.30), "l": Vector3(0.0, 1.24, 0.34)}],
		[0.94, {"hip": Vector3(0, 0.14, 0), "lean": Vector3(-14, 0, 0), "r": Vector3(0.36, 0.95, -0.42), "l": Vector3(-0.10, 1.96, 0.26), "ll": Vector3(62, -50, 4), "rl": Vector3(-8, -22, 4)}],
		[1.06, {"hip": Vector3(0, 0.0, 0), "lean": Vector3(-6, 0, 0), "r": Vector3(0.40, 1.80, -0.36), "l": Vector3(-0.20, 1.50, 0.50), "ll": Vector3(42, -8, 4), "rl": Vector3(-26, -20, 4)}],
		[1.15, {"hip": Vector3(0, -0.04, 0), "lean": Vector3(12, 0, -8), "r": Vector3(0.18, 2.06, 0.20), "l": Vector3(-0.30, 1.00, 0.16), "ll": Vector3(26, -4, 4), "rl": Vector3(-30, -26, 4)}],
		[1.32, {"hip": Vector3(0, -0.14, 0), "lean": Vector3(46, 0, 0), "r": Vector3(-0.22, 0.86, 0.60), "l": Vector3(-0.32, 0.96, -0.24), "ll": Vector3(36, -34, 4), "rl": Vector3(-22, -46, 4)}],
		[1.62, {"lean": Vector3(12, 0, 0)}],
	],
	THROW: [
		[0.0, {"yaw": -40.0, "lean": Vector3(-8, 0, 0), "head": 30.0, "r": Vector3(0.52, 1.56, -0.24), "l": Vector3(-0.20, 1.42, 0.46), "ll": Vector3(26, -10, 6), "rl": Vector3(-14, -20, 6)}],
		[0.14, {"yaw": 10.0, "lean": Vector3(12, 0, 0), "r": Vector3(0.22, 1.72, 0.42), "l": Vector3(-0.24, 1.10, 0.10), "ll": Vector3(28, -14, 6), "rl": Vector3(-24, -24, 6)}],
		[0.30, {"yaw": 24.0, "lean": Vector3(22, 0, 0), "r": Vector3(-0.16, 1.02, 0.46), "l": Vector3(-0.30, 1.0, -0.1), "ll": Vector3(24, -14, 6), "rl": Vector3(-20, -24, 6)}],
		[0.5, {}],
	],
	CATCH: [[0.0, {"head": 0.0, "lean": Vector3(-4, 0, 0), "r": Vector3(0.10, 1.52, 0.42), "l": Vector3(-0.10, 1.52, 0.42)}],
		[0.22, {"lean": Vector3(8, 0, 0), "r": Vector3(0.10, 1.18, 0.30), "l": Vector3(-0.08, 1.18, 0.30)}], [0.7, {}]],
	CHEER: [
		[0.0, {"r": Vector3(0.34, 1.95, 0.08), "l": Vector3(-0.34, 1.95, 0.08), "lean": Vector3(-8, 0, 0)}],
		[0.22, {"hip": Vector3(0, 0.26, 0), "r": Vector3(0.38, 2.10, 0.06), "l": Vector3(-0.38, 2.10, 0.06), "lean": Vector3(-10, 0, 0), "rl": Vector3(20, -46, 6), "ll": Vector3(8, -30, 6)}],
		[0.44, {"r": Vector3(0.34, 1.88, 0.10), "l": Vector3(-0.34, 1.88, 0.10), "lean": Vector3(-4, 0, 0)}],
		[0.66, {"hip": Vector3(0, 0.24, 0), "r": Vector3(0.38, 2.10, 0.06), "l": Vector3(-0.38, 2.10, 0.06), "lean": Vector3(-10, 0, 0), "ll": Vector3(20, -46, 6), "rl": Vector3(8, -30, 6)}],
		[0.88, {"r": Vector3(0.36, 1.92, 0.10), "l": Vector3(-0.36, 1.92, 0.10), "lean": Vector3(-6, 0, 0)}],
		[1.7, {"r": Vector3(0.36, 1.90, 0.10), "l": Vector3(-0.36, 1.90, 0.10), "lean": Vector3(-6, 0, 0)}]],
	SAD: [[0.0, {"r": Vector3(0.14, 1.70, 0.04), "l": Vector3(-0.14, 1.70, 0.04), "lean": Vector3(10, 0, 0)}],
		[1.6, {"r": Vector3(0.14, 1.68, 0.04), "l": Vector3(-0.14, 1.68, 0.04), "lean": Vector3(16, 0, 0)}]],
	READY: [[0.0, {"hip": Vector3(0, -0.22, -0.06), "lean": Vector3(34, 0, 0), "r": Vector3(0.16, 0.62, 0.44), "l": Vector3(-0.16, 0.62, 0.44), "rl": Vector3(56, -72, 12), "ll": Vector3(56, -72, 12)}]],
	KICK: [
		[0.0, {"lean": Vector3(4, 0, 0), "r": Vector3(0.46, 1.10, -0.10), "l": Vector3(-0.42, 1.24, 0.30), "rl": Vector3(-46, -70, 6), "ll": Vector3(12, -18, 4)}],
		[0.09, {"lean": Vector3(-6, 0, 0), "r": Vector3(0.40, 1.10, -0.24), "l": Vector3(-0.40, 1.24, 0.34), "rl": Vector3(38, -12, 4), "ll": Vector3(2, -14, 4)}],
		[0.24, {"hip": Vector3(0, 0.03, 0), "lean": Vector3(-10, 0, 0), "r": Vector3(0.42, 1.06, -0.30), "l": Vector3(-0.38, 1.26, 0.38), "rl": Vector3(82, -14, 2), "ll": Vector3(-8, -8, 4)}],
		[0.48, {}],
	],
	TACKLE: [
		[0.0, {"hip": Vector3(0, -0.12, 0.05), "lean": Vector3(8, 0, 0), "rl": Vector3(40, -20, 4), "ll": Vector3(10, -50, 6), "r": Vector3(0.44, 1.0, -0.1), "l": Vector3(-0.42, 1.0, 0.1)}],
		[0.16, {"hip": Vector3(0, -0.52, 0.18), "lean": Vector3(-34, 0, 0), "rl": Vector3(86, -6, 4), "ll": Vector3(70, -112, 14), "r": Vector3(0.46, 0.50, -0.36), "l": Vector3(-0.44, 0.56, -0.20)}],
		[0.42, {"hip": Vector3(0, -0.50, 0.18), "lean": Vector3(-30, 0, 0), "rl": Vector3(82, -8, 4), "ll": Vector3(70, -112, 14), "r": Vector3(0.46, 0.50, -0.36), "l": Vector3(-0.44, 0.56, -0.20)}],
		[0.78, {}],
	],
	DIVE_R: [
		[0.0, {"hip": Vector3(0.10, -0.16, 0), "lean": Vector3(10, 0, 20), "r": Vector3(0.5, 1.2, 0.3), "l": Vector3(0.2, 1.3, 0.3), "rl": Vector3(40, -60, 12), "ll": Vector3(10, -20, 12)}],
		[0.22, {"hip": Vector3(0.45, -0.30, 0), "roll": 72.0, "r": Vector3(0.12, 2.05, 0.12), "l": Vector3(-0.08, 2.0, 0.16), "rl": Vector3(20, -40, 4), "ll": Vector3(-10, -30, 14)}],
		[0.55, {"hip": Vector3(0.55, -0.66, 0), "roll": 84.0, "r": Vector3(0.12, 2.02, 0.12), "l": Vector3(-0.08, 1.98, 0.16), "rl": Vector3(24, -46, 4), "ll": Vector3(-4, -30, 10)}],
		[0.95, {"hip": Vector3(0.3, -0.4, 0), "lean": Vector3(20, 0, 10), "rl": Vector3(70, -110, 8), "ll": Vector3(60, -90, 8)}],
		[1.25, {}],
	],
	HOLD: [[0.0, {"r": Vector3(0.14, 1.12, 0.32), "l": Vector3(-0.06, 1.14, 0.34)}]],
	HOLD_UP: [[0.0, {"lean": Vector3(6, 0, 0), "r": Vector3(0.62, 1.46, 0.06), "l": Vector3(-0.62, 1.46, 0.06), "rl": Vector3(8, -14, 9), "ll": Vector3(8, -14, 9)}]],
	STRIKE: [      # both hands over the head and down onto the pot
		[0.0, {"lean": Vector3(-10, 0, 0), "r": Vector3(0.12, 1.98, -0.10), "l": Vector3(-0.08, 1.98, -0.10)}],
		[0.16, {"lean": Vector3(14, 0, 0), "r": Vector3(0.10, 1.78, 0.52), "l": Vector3(-0.10, 1.78, 0.52)}],
		[0.34, {"lean": Vector3(20, 0, 0), "r": Vector3(0.10, 1.30, 0.55), "l": Vector3(-0.10, 1.30, 0.55)}],
		[0.6, {}],
	],
	DRUM: [        # a dhol at the hip; played round and round (SportPose.show_act with the time wrapped)
		[0.0, {"r": Vector3(0.36, 1.22, 0.30), "l": Vector3(-0.30, 0.94, 0.30)}],
		[0.15, {"lean": Vector3(8, 0, 0), "r": Vector3(0.22, 0.96, 0.32), "l": Vector3(-0.38, 1.10, 0.30)}],
		[0.30, {"r": Vector3(0.36, 1.10, 0.30), "l": Vector3(-0.30, 1.24, 0.28)}],
		[0.45, {"lean": Vector3(8, 0, 0), "r": Vector3(0.26, 1.00, 0.32), "l": Vector3(-0.24, 0.94, 0.32)}],
		[0.60, {"r": Vector3(0.36, 1.22, 0.30), "l": Vector3(-0.30, 0.94, 0.30)}],
	],
	KITE: [[0.0, {"lean": Vector3(-9, 0, 0), "r": Vector3(0.10, 1.42, 0.44), "l": Vector3(-0.14, 1.06, 0.30)}]],
	KITE_PULL: [      # hand over hand
		[0.0, {"lean": Vector3(-6, 0, 0), "r": Vector3(0.08, 1.56, 0.50), "l": Vector3(-0.14, 1.06, 0.26)}],
		[0.16, {"lean": Vector3(-14, 0, 0), "r": Vector3(0.24, 1.08, 0.16), "l": Vector3(-0.08, 1.50, 0.50)}],
		[0.32, {"lean": Vector3(-14, 0, 0), "r": Vector3(0.08, 1.56, 0.50), "l": Vector3(-0.24, 1.06, 0.16)}]],
	CARROM: [[0.0, {"lean": Vector3(24, 0, 0), "r": Vector3(0.10, 0.93, 0.50), "l": Vector3(-0.30, 0.92, 0.42)}]],
	FLICK: [
		[0.0, {"lean": Vector3(24, 0, 0), "r": Vector3(0.10, 0.93, 0.44), "l": Vector3(-0.30, 0.92, 0.42)}],
		[0.08, {"lean": Vector3(27, 0, 0), "r": Vector3(0.08, 0.95, 0.60), "l": Vector3(-0.30, 0.92, 0.42)}],
		[0.40, {"lean": Vector3(24, 0, 0), "r": Vector3(0.10, 0.96, 0.52), "l": Vector3(-0.30, 0.92, 0.42)}]],
	ROD: [[0.0, {"r": Vector3(0.14, 1.04, 0.32), "l": Vector3(0.02, 0.96, 0.22), "bat": Vector3(-0.05, 0.62, 0.80)}]],
	CAST: [
		[0.0, {"lean": Vector3(-10, 0, 0), "r": Vector3(0.22, 1.52, 0.02), "l": Vector3(0.10, 1.40, 0.10), "bat": Vector3(0.1, 0.70, -0.75)}],
		[0.18, {"lean": Vector3(12, 0, 0), "r": Vector3(0.12, 1.36, 0.50), "l": Vector3(0.02, 1.22, 0.38), "bat": Vector3(-0.05, 0.45, 0.90)}],
		[0.55, {"lean": Vector3(4, 0, 0), "r": Vector3(0.14, 1.04, 0.36), "l": Vector3(0.02, 0.96, 0.26), "bat": Vector3(-0.05, 0.55, 0.85)}]],
	REEL: [[0.0, {"hip": Vector3(0, -0.10, 0), "lean": Vector3(-16, 0, 0), "r": Vector3(0.12, 1.20, 0.34), "l": Vector3(0.0, 1.02, 0.24), "bat": Vector3(-0.05, 0.66, 0.75), "rl": Vector3(28, -34, 10), "ll": Vector3(14, -26, 10)}]],
	SHOW: [[0.0, {"r": Vector3(0.20, 1.16, 0.42), "l": Vector3(-0.20, 1.16, 0.42), "bat": Vector3(-1.0, 0.0, 0.0)}],
		[3.0, {"r": Vector3(0.20, 1.24, 0.42), "l": Vector3(-0.20, 1.24, 0.42), "bat": Vector3(-1.0, 0.0, 0.0)}]],
}

var act := NONE
var age := 0.0                     ## seconds since the move began
var left_handed := false
var prop: Node3D                   ## the bat, held by both hands or the right one
var _w := 0.0
var _last := {}                    ## the pose it is fading out of
var _shown := NONE


func _init() -> void:
	name = "Sport"
	active = false


static func on(h: Humanoid) -> SportPose:
	var p: SportPose = h.skeleton.get_node_or_null("Sport")
	if p == null:
		p = SportPose.new()
		h.skeleton.add_child(p)
	return p


static func length(what: int) -> float:
	what = DIVE_R if what == DIVE_L else what
	return INF if what in LOOPS else (float(MOVES[what][-1][0]) if MOVES.has(what) else 0.0)


## Called every tick: what they are doing and for how long already.
func show_act(what: int, since: float) -> void:
	if since < 0.0 or since > length(what) + 0.02:
		what = NONE
	act = what
	age = since
	if what != NONE:
		active = true


func give(what: Node3D) -> void:
	if prop == what:
		return
	if prop != null:
		prop.queue_free()
	prop = what
	if what != null:
		get_skeleton().add_child(what)


func key_pose() -> Dictionary:
	var flip := act == DIVE_L
	var keys: Array = MOVES[DIVE_R if flip else act]
	var a: Array = keys[0]
	var b: Array = keys[0]
	for k: Array in keys:
		b = k
		if float(k[0]) >= age:
			break
		a = k
	var u := clampf((age - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u) if act != BOWL else u
	var out := {}
	var pa: Dictionary = a[1]
	var pb: Dictionary = b[1]
	if act in [STANCE, BACKLIFT, SWING, LOFT]:
		pa = SIDE_ON.merged(pa, true)
		pb = SIDE_ON.merged(pb, true)
	# [value, how much it counts]: a part one key leaves out fades to the body's own
	for part: String in ["hip", "yaw", "lean", "head", "roll", "r", "l", "bat", "rl", "ll"]:
		if pa.has(part) and pb.has(part):
			out[part] = [lerp(pa[part], pb[part], u), 1.0]
		elif pa.has(part):
			out[part] = [pa[part], 1.0 - u]
		elif pb.has(part):
			out[part] = [pb[part], u]
	return _mirror(out) if flip else out


static func _mirror(p: Dictionary) -> Dictionary:
	var out := {}
	for k: String in p:
		var v: Variant = p[k][0]
		var to: String = {"r": "l", "l": "r", "rl": "ll", "ll": "rl"}.get(k, k)
		if k in ["r", "l", "hip", "bat"]:
			v = Vector3(-v.x, v.y, v.z)
		elif k == "lean":
			v = Vector3(v.x, -v.y, -v.z)
		elif v is float:
			v = -v
		out[to] = [v, p[k][1]]
	return out


static func _turn(x: float, y := 0.0, z := 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(x), deg_to_rad(y), deg_to_rad(z)))


func _process_modification_with_delta(delta: float) -> void:
	if act != NONE:
		_last = key_pose()
		_shown = act
	_w = move_toward(_w, 1.0 if act != NONE else 0.0, delta / FADE)
	if _w <= 0.0:
		# a skeleton may update with no time gone by: a move that has only just
		# begun is no reason to stop
		active = prop != null or act != NONE
		if prop != null:
			_hang_prop()
		return
	var sk := get_skeleton()
	var p := _last
	var w := smoothstep(0.0, 1.0, _w)
	if p.has("hip"):
		var h: Vector3 = p.hip[0] * w * p.hip[1]
		sk.set_bone_pose_position(1, sk.get_bone_pose_position(1) + Vector3(h.x, h.y, -h.z))
	if p.has("yaw") or p.has("roll"):
		var yaw: float = p.yaw[0] * p.yaw[1] if p.has("yaw") else 0.0
		var roll: float = p.roll[0] * p.roll[1] if p.has("roll") else 0.0
		_add(sk, 1, _turn(0.0, yaw * w, -roll * w))
	if p.has("lean"):
		var l: Vector3 = p.lean[0] * w * p.lean[1]
		for b: int in [2, 3]:
			_add(sk, b, _turn(-l.x * 0.5, l.y * 0.5, -l.z * 0.5))
	if p.has("head"):
		for b: int in [4, 5]:
			_add(sk, b, _turn(0.0, p.head[0] * 0.5 * w * p.head[1]))
	for i in 2:
		var leg := "rl" if i == 0 else "ll"
		if p.has(leg):
			var a: Vector3 = p[leg][0]
			var lw: float = w * p[leg][1]
			_mix(sk, LEG[i][0], _turn(a.x, 0.0, a.z * (1.0 if i == 0 else -1.0)), lw)
			_mix(sk, LEG[i][1], _turn(a.y), lw)
			_mix(sk, LEG[i][2], _turn(-(a.x + a.y) * 0.7), lw)
	# hands are given in the space of the turned body, standing where the hips are
	var hips := sk.get_bone_global_pose(1)
	var rest := sk.get_bone_global_rest(1).origin
	var space := Transform3D(hips.basis.orthonormalized(), hips.origin) * Transform3D(Basis.IDENTITY, -rest)
	for i in 2:
		var hand := "r" if i == 0 else "l"
		if p.has(hand):
			var t: Vector3 = p[hand][0]
			_reach(sk, i, space * Vector3(t.x, t.y, -t.z), space.basis, w * p[hand][1])
	if prop != null:
		if p.has("bat"):
			var d: Vector3 = p.bat[0]
			_place_prop(sk, (space.basis * Vector3(d.x, d.y, -d.z)).normalized(), space.basis)
		else:
			_hang_prop()


## A bat nobody is swinging hangs from the right hand.
func _hang_prop() -> void:
	var sk := get_skeleton()
	_place_prop(sk, (sk.get_bone_global_pose(ARM[0][2]).basis * Vector3(0, -1.0, -0.5)).normalized(), Basis.IDENTITY)


func _place_prop(sk: Skeleton3D, along: Vector3, body: Basis) -> void:
	var palm := sk.get_bone_global_pose(ARM[0][2]) * Vector3(0, -0.07, 0)
	var side := along.cross(body * Vector3.FORWARD)
	if side.length() < 0.05:
		side = body * Vector3.RIGHT
	side = side.normalized()
	prop.transform = Transform3D(Basis(side, -along, side.cross(-along)).orthonormalized(), palm)


## Bend one arm so that the palm is at `to`.
func _reach(sk: Skeleton3D, i: int, to: Vector3, body: Basis, w: float) -> void:
	var up: int = ARM[i][0]
	var low: int = ARM[i][1]
	var hand: int = ARM[i][2]
	var s := sk.get_bone_global_pose(up).origin
	var la := sk.get_bone_rest(low).origin.length()
	var lb := sk.get_bone_rest(hand).origin.length() + 0.05
	var d := to - s
	var far := clampf(d.length(), absf(la - lb) + 0.02, la + lb - 0.005)
	var dir := d.normalized()
	var pole := (body * Vector3(0.7 if i == 0 else -0.7, -1.0, 0.35)).normalized()
	pole = (pole - dir * pole.dot(dir)).normalized()
	var c := (la * la + far * far - lb * lb) / (2.0 * la * far)
	var elbow := s + dir * la * c + pole * la * sqrt(maxf(1.0 - c * c, 0.0))
	_aim(sk, up, low, elbow - s, w)
	_aim(sk, low, hand, s + dir * far - sk.get_bone_global_pose(low).origin, w)


## Turn `bone` so that its child lies along `way`.
static func _aim(sk: Skeleton3D, bone: int, child: int, way: Vector3, w: float) -> void:
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.orthonormalized()
	var want := (parent.inverse() * way).normalized()
	_mix(sk, bone, Quaternion(sk.get_bone_rest(child).origin.normalized(), want), w)


static func _mix(sk: Skeleton3D, bone: int, to: Quaternion, w: float) -> void:
	sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(to, w))


static func _add(sk: Skeleton3D, bone: int, q: Quaternion) -> void:
	sk.set_bone_pose_rotation(bone, q * sk.get_bone_pose_rotation(bone))
