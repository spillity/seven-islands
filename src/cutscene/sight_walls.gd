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


## Everything drawn under `roots` within reach of `at` (world). With `slice`
## milliseconds given, no frame spends longer than that on it.
static func round(at: Vector3, roots: Array[Node], slice := 0.0) -> SightWalls:
	var s := SightWalls.new()
	s.name = "SightWalls"
	s.collision_layer = LAYER
	s.collision_mask = 0
	var faces := PackedVector3Array()
	var t0 := Time.get_ticks_usec()
	var near := _reach(at)
	for r in roots:
		var tree := r.get_tree()
		for mi: Variant in _near(r, near):      # untyped: it may be freed by now
			if slice > 0.0 and Time.get_ticks_usec() - t0 > slice * 1000.0:
				await tree.process_frame
				t0 = Time.get_ticks_usec()
			if is_instance_valid(mi):
				_take(mi, near, faces)
	s.triangles = faces.size() / 3
	if not faces.is_empty():
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = sh
		s.add_child(cs)
	return s


static func _reach(at: Vector3) -> AABB:
	return AABB(at + Vector3(-R, FLOOR, -R), Vector3(R * 2.0, TOP, R * 2.0))


## The meshes to look at. A list, not typed: some may be gone by their turn.
static func _near(root: Node, near: AABB) -> Array:
	var out := []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not (mi.global_transform * mi.get_aabb()).intersects(near) or not mi.is_visible_in_tree():
			continue
		var nm := String(mi.name)
		if nm != "Ground" and not nm.begins_with("Life") and not _moves(mi, root):
			out.append(mi)
	return out


## Part of a person, a vehicle or the scene itself.
static func _moves(n: Node, root: Node) -> bool:
	while n != null:
		if n is Skeleton3D or n is CharacterBody3D or n is RigidBody3D or n is SceneStage or n is CanvasItem or n is CanvasLayer:
			return true
		if n == root:
			return false
		n = n.get_parent()
	return false


static func _take(mi: MeshInstance3D, near: AABB, out: PackedVector3Array) -> void:
	var f := mi.global_transform * mi.mesh.get_faces()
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
