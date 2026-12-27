class_name AimModifier
extends SkeletonModifier3D
## Turns the upper body on top of the aim pose: against the hips, so the gun
## stays on the crosshair while the legs run elsewhere, up and down with the
## view, a jolt back when it fires and down while it is reloaded.

const SPINE := 2
const CHEST := 3

var twist := 0.0:                  ## rad, + to his left
	set(v):
		twist = v
		_wake()
var pitch := 0.0:                  ## rad, + up
	set(v):
		pitch = v
		_wake()
var low := 0.0:                    ## 0..1: the gun lowered
	set(v):
		low = v
		_wake()
var _kick := 0.0
var _pitch := 0.0
var _low := 0.0


func _init() -> void:
	name = "Aim"
	active = false


## The gun went off, `deg` of recoil.
func jolt(deg: float) -> void:
	_kick = minf(_kick + deg_to_rad(deg) * 1.3, 0.22)
	_wake()


func _wake() -> void:
	if not active and (twist != 0.0 or pitch != 0.0 or low != 0.0 or _kick != 0.0):
		active = true


func _process_modification_with_delta(delta: float) -> void:
	_pitch = lerpf(_pitch, pitch, 1.0 - exp(-30.0 * delta))
	_low = lerpf(_low, low, 1.0 - exp(-12.0 * delta))
	_kick *= exp(-14.0 * delta)
	if twist == 0.0 and pitch == 0.0 and low == 0.0 and absf(_pitch) + _low + _kick < 0.004:
		_kick = 0.0
		active = false
		return
	var sk := get_skeleton()
	var half := Quaternion(Vector3.UP, twist * 0.5)
	sk.set_bone_pose_rotation(SPINE, half * sk.get_bone_pose_rotation(SPINE))
	sk.set_bone_pose_rotation(CHEST, half * Quaternion(Vector3.RIGHT, _pitch + _kick - _low * 0.55) * sk.get_bone_pose_rotation(CHEST))
