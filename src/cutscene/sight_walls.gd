class_name SightWalls
extends StaticBody3D
## What a camera cannot see through. Leaves, hedges, awnings, garden walls
## and shop goods have no collision of their own, so a scene would be staged
## behind them. This takes the triangles that are really drawn round a place
## and makes them solid on a layer only the scene camera asks about.

const LAYER := 1024
const R := 16.0              ## metres round the stage
const TOP := 7.0             ## nothing above this matters
const FLOOR := 0.35          ## kerbs, mats and road paint are not in the way

var triangles := 0


## Everything drawn under `roots` within reach of `at` (world).
static func round(at: Vector3, roots: Array[Node]) -> SightWalls:
	var s := SightWalls.new()
	s.name = "SightWalls"
	s.collision_layer = LAYER
	s.collision_mask = 0
	var faces := PackedVector3Array()
	for r in roots:
		_gather(r, at, faces)
	s.triangles = faces.size() / 3
	if not faces.is_empty():
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = sh
		s.add_child(cs)
	return s


static func _gather(n: Node, at: Vector3, out: PackedVector3Array) -> void:
	if n is Skeleton3D or n is CharacterBody3D or n is RigidBody3D or n is SceneStage or n is CanvasItem or n is CanvasLayer:
		return
	if n is Node3D and not (n as Node3D).visible:
		return
	var nm := String(n.name)
	if n is MeshInstance3D and nm != "Ground" and not nm.begins_with("Life"):
		_take(n, at, out)
	for c in n.get_children():
		_gather(c, at, out)


static func _take(mi: MeshInstance3D, at: Vector3, out: PackedVector3Array) -> void:
	if mi.mesh == null:
		return
	var xf := mi.global_transform
	var near := AABB(at - Vector3(R, 0.0, R), Vector3(R * 2.0, TOP, R * 2.0))
	near.position.y += FLOOR
	if not (xf * mi.get_aabb()).intersects(near):
		return
	var f := xf * mi.mesh.get_faces()
	var lo := near.position
	var hi := near.end
	for i in range(0, f.size() - 2, 3):
		var a := f[i]
		var b := f[i + 1]
		var c := f[i + 2]
		if (a.x < lo.x and b.x < lo.x and c.x < lo.x) or (a.x > hi.x and b.x > hi.x and c.x > hi.x) \
				or (a.z < lo.z and b.z < lo.z and c.z < lo.z) or (a.z > hi.z and b.z > hi.z and c.z > hi.z) \
				or (a.y < lo.y and b.y < lo.y and c.y < lo.y) or (a.y > hi.y and b.y > hi.y and c.y > hi.y):
			continue
		out.append(a)
		out.append(b)
		out.append(c)
