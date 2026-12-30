class_name JumpModifier
extends SkeletonModifier3D
## Jump poses on top of whatever Adi was doing: a tuck on the spot or a split
## stride when running, chosen by how fast he is rising or falling, then the
## knees give on landing. Off while his feet are on the ground.
##
## Angles as in Humanoid: +X swings a leg or arm forward, -X on a shin bends
## the knee, +X on a lower arm the elbow. Legs are (thigh, shin, foot).

const LEG_M := 0.86
## rising, at the top, coming down
const TUCK := [Vector3(-6, -14, -34), Vector3(46, -78, -12), Vector3(20, -30, 6)]
const LEAD := [Vector3(72, -84, -6), Vector3(62, -48, 4), Vector3(32, -16, 12)]
const TRAIL := [Vector3(-34, -14, -38), Vector3(-36, -58, -30), Vector3(-8, -62, -14)]
const ARMS := [Vector3(96, 34, 12), Vector3(48, 44, 30), Vector3(24, 38, 34)]       ## upper, elbow, out
const LEAN := [Vector2(-10, 0), Vector2(-14, 0), Vector2(-6, 0)]
const SETTLE := 0.34

var airborne := false
var rise := 0.0                  ## 1 = just left the ground, 0 = the top, -1 = coming down as fast
var stride := 0.0                ## 0 on the spot .. 1 flat out
var _w := 0.0
var _lead := 0                   ## which leg goes first
var _dip := 0.0                  ## how far the knees give, radians
var _dip_t := 0.0


func _init() -> void:
	name = "Jump"
	active = false


func take_off(run: float) -> void:
	stride = run
	airborne = true
	rise = 1.0
	var sk := get_skeleton()
	if sk:
		# the leg already in front leads, so the stride flows into the leap
		var l := sk.get_bone_pose_rotation(Gait.LEG[0][0]) * Vector3.DOWN
		var r := sk.get_bone_pose_rotation(Gait.LEG[1][0]) * Vector3.DOWN
		_lead = 0 if l.z < r.z else 1
	active = true


func touch_down(speed: float) -> void:
	airborne = false
	_dip = clampf(speed / 6.0, 0.3, 1.4) * lerpf(0.75, 0.42, stride)
	_dip_t = SETTLE


static func _at(keys: Array, r: float) -> Variant:
	return lerp(keys[1], keys[0], smoothstep(0.0, 1.0, r)) if r > 0.0 else lerp(keys[1], keys[2], smoothstep(0.0, 1.0, -r))


static func _turn(x: float, z := 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(x), 0.0, deg_to_rad(z)))


func _process_modification_with_delta(delta: float) -> void:
	_w = move_toward(_w, 1.0 if airborne else 0.0, delta / (0.09 if airborne else 0.13))
	_dip_t = maxf(0.0, _dip_t - delta)
	if not airborne and _w == 0.0 and _dip_t == 0.0:
		active = false
		return
	var sk := get_skeleton()
	var w := smoothstep(0.0, 1.0, _w)
	if w > 0.0:
		var r := clampf(rise, -1.0, 1.0)
		var tuck: Vector3 = _at(TUCK, r)
		var arms: Vector3 = _at(ARMS, r)
		for i in 2:
			var split: Vector3 = _at(LEAD if i == _lead else TRAIL, r)
			var leg := tuck.lerp(split, stride)
			for j in 3:
				_mix(sk, Gait.LEG[i][j], _turn(leg[j], 4.0 * Gait.SIDE[i] if j == 0 else 0.0), w)
			# running arms go against the legs
			var swing := lerpf(arms.x, -38.0 if i == _lead else 62.0, stride)
			_mix(sk, Gait.ARM[i][0], _turn(swing, arms.z * Gait.SIDE[i] * lerpf(1.0, 0.6, stride)), w)
			_mix(sk, Gait.ARM[i][1], _turn(lerpf(arms.y, 68.0, stride)), w)
		var lean: Vector2 = _at(LEAN, r)
		_mix(sk, 2, _turn(lean.x), w)
	if _dip_t > 0.0:
		# quick to give, slower to stand up again; the feet stay where they are
		var u := 1.0 - _dip_t / SETTLE
		var a := _dip * (smoothstep(0.0, 0.28, u) if u < 0.28 else 1.0 - smoothstep(0.28, 1.0, u))
		var at := sk.get_bone_pose_position(1)
		sk.set_bone_pose_position(1, at - Vector3(0, LEG_M * (1.0 - cos(a)), 0))
		for i in 2:
			_add(sk, Gait.LEG[i][0], a)
			_add(sk, Gait.LEG[i][1], -2.0 * a)
			_add(sk, Gait.LEG[i][2], a)
		_add(sk, 2, -a * 0.45)


static func _mix(sk: Skeleton3D, bone: int, to: Quaternion, w: float) -> void:
	sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(to, w))


static func _add(sk: Skeleton3D, bone: int, angle: float) -> void:
	sk.set_bone_pose_rotation(bone, Quaternion(Vector3.RIGHT, angle) * sk.get_bone_pose_rotation(bone))
