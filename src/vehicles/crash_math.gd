class_name CrashMath
extends RefCounted
## Two vehicles meeting, on the flat: the momentum each hands the other and
## the spin an off-centre blow gives. Jolt does this itself between two loose
## bodies. This is for when one of them was on rails (traffic) or parked and
## frozen, which Jolt treats as a wall of infinite weight.

const BOUNCE := 0.12
const RUB := 0.35


## Yaw inertia of a box of this size.
static func yaw_inertia(mass: float, box: Vector3) -> float:
	return mass * (box.x * box.x + box.z * box.z) / 12.0


## `n` points from b to a. `ra`, `rb`: contact point from each centre.
## Returns [va, wa, vb, wb] after the hit; w is the yaw rate about +Y.
static func exchange(ma: float, ia: float, va: Vector3, wa: float, ra: Vector3,
		mb: float, ib: float, vb: Vector3, wb: float, rb: Vector3, n: Vector3) -> Array:
	n = Vector3(n.x, 0, n.z).normalized()
	ra.y = 0.0
	rb.y = 0.0
	var rel := (va + Vector3.UP.cross(ra) * wa) - (vb + Vector3.UP.cross(rb) * wb)
	rel.y = 0.0
	var vn := rel.dot(n)
	if vn >= 0.0 or n == Vector3.ZERO:
		return [va, wa, vb, wb]
	var j := -(1.0 + BOUNCE) * vn / _give(ma, ia, ra, mb, ib, rb, n)
	var t := n.cross(Vector3.UP)
	var jt := clampf(-rel.dot(t) / _give(ma, ia, ra, mb, ib, rb, t), -RUB * j, RUB * j)
	var imp := n * j + t * jt
	return [va + imp / ma, wa + ra.cross(imp).y / ia, vb - imp / mb, wb - rb.cross(imp).y / ib]


static func _give(ma: float, ia: float, ra: Vector3, mb: float, ib: float, rb: Vector3, n: Vector3) -> float:
	var ca := ra.cross(n).y
	var cb := rb.cross(n).y
	return 1.0 / ma + 1.0 / mb + ca * ca / ia + cb * cb / ib
