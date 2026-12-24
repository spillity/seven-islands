class_name HailedRide
extends Node3D
## Adi in the back of a hailed auto or taxi: the traffic vehicle leaves the
## road and this kinematic stand-in drives the road graph to where he asked,
## keeping left and slowing for traffic ahead. The meter runs on distance.
## skip() jumps to the end and charges what the meter would have read.

signal arrived(fare: int)

var kind := "auto"
var body: AnimatableBody3D
var dest := Vector3.ZERO
var meter_m := 0.0
var path := PackedVector3Array()
var traffic: RoadTraffic
var _wi := 0
var _heading := Vector3.FORWARD
var _speed := 0.0
var _top := 11.0
var _done := false
var _route_m := 0.0
var _pos := Vector3.ZERO          ## own copy: a synced body reports its old place until the next tick


func setup(traffic_kind: String, variant: int, xf: Transform3D, to: Vector3, month: int) -> void:
	name = "HailedRide"
	kind = traffic_kind
	dest = to
	_top = 10.0 if VehicleRoster.role(kind) == "auto" else 12.5
	body = AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 2
	body.collision_mask = 0
	var size := VehicleMeshes.size_of(kind)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	RoadTraffic.join_rail(body, size)
	var mi := MeshInstance3D.new()
	mi.mesh = VehicleMeshes.get_mesh(kind, variant)
	body.add_child(mi)
	add_child(body)
	_heading = -xf.basis.z
	_heading.y = 0.0
	_heading = _heading.normalized()
	_pos = Vector3(xf.origin.x, 0.0, xf.origin.z)
	body.global_transform = Transform3D(Basis.looking_at(_heading, Vector3.UP), _pos)
	_plan(xf.origin, month)


func _plan(from: Vector3, month: int) -> void:
	var map := MapData.get_map()
	var a := map.node_near(from)
	var steps: Array[Vector2i] = []
	var best := INF
	var goal_node := -1
	for any in [false, true]:
		for b in map.nodes_near(dest, 120.0, 4):
			var r := map.route(a, b, month, 6000, any)
			if r.is_empty() and a != b:
				continue
			var cost := map.route_length(r) + Vector2(dest.x, dest.z).distance_to(map.node_pos[b]) * 2.0
			if cost < best:
				best = cost
				steps = r
				goal_node = b
		if not steps.is_empty():
			break
	path = PackedVector3Array()
	for st: Vector2i in steps:
		var L := map.edge_length(st.x)
		var n := maxi(1, int(L / 6.0))
		for i in range(1, n + 1):
			var s := L * float(i) / float(n)
			path.append(map.lane_point(st.x, st.y, 0, s if st.y > 0 else L - s))
	# last stretch: along the destination's own street to the kerb
	var r2 := map.nearest_road(dest, 60.0)
	if not r2.is_empty():
		path.append(r2.pos)
	_route_m = 0.0
	var prev := from
	for p in path:
		_route_m += prev.distance_to(p)
		prev = p
	_wi = 0


## Metres still to go along the route (for the skip fare and the HUD).
func remaining() -> float:
	if _wi >= path.size():
		return 0.0
	var r := _pos.distance_to(path[_wi])
	for i in range(_wi, path.size() - 1):
		r += path[i].distance_to(path[i + 1])
	return r


func fare(game_m := -1.0) -> int:
	return Fares.for_game_m(VehicleRoster.role(kind), meter_m if game_m < 0.0 else game_m)


func skip() -> void:
	if _done:
		return
	meter_m += remaining()
	_finish()


func _finish() -> void:
	_done = true
	arrived.emit(fare())


func _physics_process(delta: float) -> void:
	if _done or body == null:
		return
	var p := _pos
	if _wi >= path.size():
		_speed = move_toward(_speed, 0.0, 8.0 * delta)
		if _speed < 0.3:
			_finish()
		_move(p, delta)
		return
	while _wi < path.size() and Vector2(path[_wi].x - p.x, path[_wi].z - p.z).length() < 3.5:
		_wi += 1
	if _wi >= path.size():
		return
	var to := path[_wi] - p
	to.y = 0.0
	var ang := _heading.signed_angle_to(to.normalized(), Vector3.UP)
	_heading = _heading.rotated(Vector3.UP, clampf(ang, -2.0 * delta, 2.0 * delta)).normalized()
	var want := _top
	if absf(ang) > 0.5:
		want = 5.0
	var left := remaining()
	want = minf(want, maxf(2.0, left * 0.6))
	want = minf(want, _gap_speed(p))
	_speed = move_toward(_speed, want, (2.5 if want > _speed else 7.0) * delta)
	_move(p, delta)


func _move(p: Vector3, delta: float) -> void:
	var step := _speed * delta
	var to := Vector3(p.x, 0.0, p.z) + _heading * step
	if step > 0.0 and not RoadTraffic.may_move(body, Transform3D(Basis.looking_at(_heading, Vector3.UP), to)):
		_speed = 0.0
		return
	meter_m += step
	_pos = to
	body.global_transform = Transform3D(Basis.looking_at(_heading, Vector3.UP), _pos)


func position_now() -> Vector3:
	return _pos


## Keeps its distance from traffic ahead in its lane.
func _gap_speed(p: Vector3) -> float:
	if traffic == null:
		return INF
	var best := INF
	for c in traffic.cars:
		var rel := c.body.global_position - p
		var ahead := rel.dot(_heading)
		if ahead <= 0.0 or ahead > 25.0 or absf(rel.cross(_heading).y) > 1.6:
			continue
		best = minf(best, ahead - (c.length + 2.8) * 0.5)
	return INF if best == INF else maxf(0.0, (best - 2.0) * 0.9)
