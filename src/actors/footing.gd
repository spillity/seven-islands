class_name Footing
extends RefCounted
## The height people stand at: the real top of whatever is under them. The
## map only knows "kerb" or "road"; near junctions the kerb ends a little
## earlier or later than it says, which left people floating or ankle deep.

const REACH_UP := 0.6            ## tallest step that still counts as ground
const REACH_DOWN := 0.8


## Walking height at world position `p` (its y is the best guess so far).
## Returns `p.y` when there is no ground to be found, such as in a cell that
## has not loaded. One ray: call it every few frames for people near the
## player and ease towards the answer.
static func height(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	if space == null:
		return p.y
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, REACH_UP, 0), p - Vector3(0, REACH_DOWN, 0), 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit.normal.y < 0.7:
		return p.y
	return hit.position.y
