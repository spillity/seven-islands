class_name LookModifier
extends SkeletonModifier3D
## Turns neck and head (and a little chest) on top of the playing animation,
## so people can glance at things. Off when there is nothing to look at.

const NECK := 4
const HEAD := 5
const CHEST := 3

var want := Vector2.ZERO:       ## yaw (+ left), pitch (+ up), radians
	set(v):
		want = v
		if v != Vector2.ZERO:
			active = true
var _now := Vector2.ZERO


func _init() -> void:
	name = "Look"
	active = false


func _process_modification_with_delta(delta: float) -> void:
	_now = _now.lerp(want, 1.0 - exp(-6.0 * delta))
	if want == Vector2.ZERO and _now.length() < 0.004:
		_now = Vector2.ZERO
		active = false
		return
	var sk := get_skeleton()
	for pair in [[CHEST, 0.2], [NECK, 0.35], [HEAD, 0.45]]:
		var q := Quaternion(Vector3.UP, _now.x * pair[1]) * Quaternion(Vector3.RIGHT, _now.y * pair[1])
		sk.set_bone_pose_rotation(pair[0], q * sk.get_bone_pose_rotation(pair[0]))
