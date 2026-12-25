class_name SceneStage
extends Node3D
## Where a scene happens: finds open ground near a story place with room for
## everyone and for the camera, keeps the marks, and brings actors on and off.
##
## The stage has its own directions: x runs from Adi to the person he is
## talking to, z points at the side the camera works from (it never crosses
## to the other side, so people keep looking the same way across the cut).

const SOLID := 1 | 2 | 8 | 32 | SightWalls.LAYER   ## walls, traffic, vehicles, props, leaves and awnings
## Marks in the order people are given them: Adi, the other half of the
## conversation, then a loose half circle behind them, open to the camera.
const MARKS: Array[Vector2] = [Vector2(-0.62, 0.10), Vector2(0.62, 0.0), Vector2(0.12, -0.85), Vector2(1.45, -0.62),
	Vector2(-1.38, -0.72), Vector2(0.86, -1.55), Vector2(-0.66, -1.62), Vector2(2.10, -1.35)]

var center := Vector3.ZERO
var axis := Vector3.RIGHT            ## Adi towards the other person
var cam_side := Vector3.BACK         ## towards the camera
var actors := {}                     ## name -> SceneActor
var vehicles := {}                   ## name -> Node3D parked on the set
var _drives := {}                    ## name -> [to, top speed, leaves, speed now]
var seated := false                  ## everyone is borrowed, in or on a vehicle
var _taken := {}                     ## name -> mark
var _rng := RandomNumberGenerator.new()
var _sight: SightWalls


## Stage direction to world.
func at(x: float, z: float) -> Vector3:
	var p := center + axis * x + cam_side * z
	p.y = ground_y(p)
	return p


## The same, but never through a wall: as far that way as there is open ground.
func reach(from: Vector3, x: float, z: float) -> Vector3:
	var to := at(x, z)
	if not is_inside_tree():
		return to
	var map := MapData.get_map()
	var way := to - from
	var n := maxi(1, ceili(way.length() / 0.4))
	var good := from
	var space := get_world_3d().direct_space_state
	for i in range(1, n + 1):
		var p := from + way * (float(i) / n)
		var q := PhysicsRayQueryParameters3D.create(good + Vector3(0, 1.1, 0), p + Vector3(0, 1.1, 0), 1 | SightWalls.LAYER)
		if (map.in_building(p, 0.55) and not map.in_building(from, 0.55)) or not space.intersect_ray(q).is_empty():
			return good
		good = p
	return to


## Learn what stands round a place before working out where to film. `roots`
## hold the city and its landmarks. `slice`: see SightWalls.round.
func look_round(where: Vector3, roots: Array[Node], slice := 0.0) -> void:
	var t0 := Time.get_ticks_msec()
	var fresh: SightWalls = await SightWalls.round(where, roots, slice)
	if _sight:
		_sight.free()
	_sight = fresh
	add_child(_sight)
	_sight.global_transform = Transform3D.IDENTITY
	if "--shot-log" in OS.get_cmdline_user_args():
		print("SIGHT %d triangles, %d ms" % [_sight.triangles, Time.get_ticks_msec() - t0])


## A spot with leaves, cloth or a wall right up against it.
func cramped(p: Vector3, r := 0.3) -> bool:
	if not is_inside_tree():
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = r
	q.shape = ball
	q.transform.origin = p
	q.collision_mask = 1 | SightWalls.LAYER
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func ground_y(p: Vector3) -> float:
	if not is_inside_tree():
		return center.y
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, center.y + 1.6, p.z), Vector3(p.x, center.y - 1.6, p.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else center.y


## Pick the ground. `people` is how many must fit; `keep_off` bodies to ignore
## in the checks (Adi himself).
func find(anchor: Vector3, people: int, ignore: Array[RID] = [], prefer := Vector3.ZERO) -> void:
	var map := MapData.get_map()
	var space := get_world_3d().direct_space_state
	var n := clampi(people, 2, MARKS.size())
	var best := -INF
	var y0 := MapData.KERB_H
	var sun := Vector3(-0.86, 0, 0.45).normalized()
	center = Vector3(anchor.x, y0, anchor.z)
	var rings: Array[float] = [0.0, 1.5, 3.0, 4.5, 6.5, 9.0, 12.0, 16.0]
	for r in rings:
		# far from the marker only if nothing near it works
		if best > 10.0 - r * 0.5:
			break
		var around := 1 if r == 0.0 else 10
		for k in around:
			var c := Vector3(anchor.x, y0, anchor.z) + Vector3(cos(TAU * k / around), 0, sin(TAU * k / around)) * r
			if not map.is_land_at(c) or map.in_building(c, 0.7) or not map.off_road(c, 0.4):
				continue
			for a in 12:
				var ax := Vector3(cos(TAU * a / 12.0), 0, sin(TAU * a / 12.0))
				var cs := Vector3(-ax.z, 0, ax.x)
				var score := _score(map, space, c, ax, cs, n, ignore, sun) - r * 0.45
				if prefer != Vector3.ZERO:
					score += ax.dot(prefer) * 0.8
				if score > best:
					best = score
					center = c
					axis = ax
					cam_side = cs
	center.y = ground_y(center)
	if "--shot-log" in OS.get_cmdline_user_args():
		print("STAGE %s best %.1f, %.1f m from the place" % [center, best, Vector2(center.x - anchor.x, center.z - anchor.z).length()])


func _score(map: MapData, space: PhysicsDirectSpaceState3D, c: Vector3, ax: Vector3, cs: Vector3, n: int, ignore: Array[RID], sun: Vector3) -> float:
	var s := 0.0
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	(ball.shape as SphereShape3D).radius = 0.42
	ball.collision_mask = SOLID
	ball.exclude = ignore
	for i in n:
		var p := c + ax * MARKS[i].x + cs * MARKS[i].y
		# shop fronts stand out from the building line of the map
		ball.transform.origin = p + Vector3(0, 1.3, 0)
		if not space.intersect_shape(ball, 1).is_empty():
			s -= 6.0
		elif map.in_building(p, 1.0):
			s -= 3.5
		if map.in_building(p, 0.35) or not map.is_land_at(p):
			return -100.0
		if not map.off_road(p, 0.2):
			s -= 2.5
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.0, 0), p + Vector3(0, 0.35, 0), SOLID, ignore)
		if not space.intersect_ray(q).is_empty():
			s -= 6.0
	# somebody's front yard: a wall one side, the house the other
	if map.out_of_yard(c).distance_to(c) > 0.3:
		s -= 4.0
	var eye := Vector3(0, 1.5, 0)
	# room for the camera: straight on, over each shoulder, and the wide
	for v: Array in [[Vector2(0.0, 3.6), 2.0], [Vector2(-1.5, 1.3), 2.0], [Vector2(1.5, 1.3), 2.0], [Vector2(1.6, 6.5), 1.0]]:
		var p: Vector3 = c + ax * v[0].x + cs * v[0].y
		if map.in_building(p, 0.3):
			continue
		var q := PhysicsRayQueryParameters3D.create(c + eye, p + eye, SOLID, ignore)
		q.hit_from_inside = true
		if space.intersect_ray(q).is_empty():
			s += v[1]
	# room to come and go at both ends
	for x: float in [-4.5, 4.5]:
		var p: Vector3 = c + ax * x - cs * 0.6
		if map.in_building(p, 0.6):
			continue
		var q := PhysicsRayQueryParameters3D.create(c + eye, p + eye, 1 | SightWalls.LAYER, ignore)
		if space.intersect_ray(q).is_empty():
			s += 1.2
	# something to look at behind them, not a wall at their backs
	var qb := PhysicsRayQueryParameters3D.create(c + eye, c + eye - cs * 14.0, 1 | SightWalls.LAYER)
	var hb := space.intersect_ray(qb)
	s += 1.6 * (1.0 if hb.is_empty() else clampf((hb.position - c).length() / 14.0, 0.0, 1.0))
	# and light on their faces rather than behind their heads
	return s + cs.dot(sun) * 1.8


func get_actor(who: String) -> SceneActor:
	var a: SceneActor = actors.get(who)
	return a if a != null and is_instance_valid(a) and not a.gone else null


func present() -> Array[SceneActor]:
	var out: Array[SceneActor] = []
	for k in actors:
		var a := get_actor(k)
		if a:
			out.append(a)
	return out


func free_mark(who: String) -> Vector2:
	if _taken.has(who):
		return _taken[who]
	var used := _taken.values()
	if who == "Adi":
		return MARKS[0]
	for i in range(1, MARKS.size()):
		if not used.has(MARKS[i]):
			return MARKS[i]
	return Vector2(_rng.randf_range(-2.0, 2.0), -2.2)


## Put someone on. `mark` null takes the next free one; `from` (stage metres)
## has them walk in from there instead of standing there already.
func bring(who: String, mark = null, from = null, run := false) -> SceneActor:
	var a := get_actor(who)
	var m: Vector2 = mark if mark != null else free_mark(who)
	for k in 6:
		if not _taken.keys().any(func(w: String) -> bool: return w != who and get_actor(w) != null and (_taken[w] as Vector2).distance_to(m) < 0.45):
			break
		m += Vector2(0.3, -0.45)       # somebody stands there already
	_taken[who] = m
	if a == null:
		a = SceneActor.make(who)
		add_child(a)
		actors[who] = a
		var start: Vector2 = from if from != null else m
		a.global_position = at(start.x, start.y)
		var to := center - a.global_position
		if to.length() > 0.05:
			a.rotation.y = atan2(-to.x, -to.z)
		if from != null:
			a.global_position = reach(at(m.x, m.y), from.x, from.y)
			a.go(at(m.x, m.y), run)
	elif mark != null and not a.borrowed:
		a.go(at(m.x, m.y), run)
	return a


## Move someone to a mark over a cut, without the walk.
func put(who: String, mark: Vector2) -> void:
	var a := get_actor(who)
	if a == null or a.mount:
		return
	_taken[who] = mark
	a.go(reach(center, mark.x, mark.y))
	a.finish_walk()


## Take someone off over a cut.
func drop(who: String) -> void:
	var a := get_actor(who)
	if a:
		_taken.erase(who)
		a.sit_on(null)
		a.gone = true
		a.visible = false


func bring_borrowed(who: String, h: Humanoid) -> SceneActor:
	var a := SceneActor.borrow(who, h)
	add_child(a)
	actors[who] = a
	return a


func send_off(who: String, to: Vector2, run := false) -> void:
	var a := get_actor(who)
	if a:
		_taken.erase(who)
		if a.mount:
			a.sit_on(null)
		a.go(reach(a.global_position, to.x, to.y), run, true)


## Stand a vehicle on the set. `deg` 0 points along the stage's x.
func park(name_: String, kind: String, x: float, z: float, deg := 0.0) -> Node3D:
	if vehicles.has(name_):
		return vehicles[name_]
	var v := Node3D.new()
	v.name = "Set_" + name_.validate_node_name()
	v.set_meta("kind", kind)
	var m := MeshInstance3D.new()
	m.mesh = VehicleMeshes.get_mesh(kind, 1)
	v.add_child(m)
	var size := VehicleMeshes.size_of(kind)
	if size.x > 1.2:
		# big enough to hide someone: the camera has to look round it
		var solid := StaticBody3D.new()
		solid.collision_layer = 2
		solid.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		(cs.shape as BoxShape3D).size = size
		cs.position.y = size.y * 0.5
		solid.add_child(cs)
		v.add_child(solid)
	add_child(v)
	var f := axis.rotated(Vector3.UP, deg_to_rad(deg))
	v.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), at(x, z))
	vehicles[name_] = v
	return v


## Put someone in a parked vehicle's saddle; "" gets them off again.
func mount(who: String, name_: String) -> void:
	var a := get_actor(who)
	if a == null:
		return
	if name_ == "" or not vehicles.has(name_):
		a.sit_on(null)
		return
	var kind: String = vehicles[name_].get_meta("kind")
	a.sit_on(vehicles[name_], RoadTraffic.driver_seat(kind), RoadTraffic.driver_pose(kind))


## Ride or drive to a place on the set; with `leave` it is gone from there on.
func drive(name_: String, x: float, z: float, top := 7.0, leave := false) -> void:
	if vehicles.has(name_):
		var v: Node3D = vehicles[name_]
		var to := at(x, z)
		if leave:
			# off down whichever way is open, nearest to the one asked for
			var way := to - v.global_position
			var far := 0.0
			for deg: float in [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 65.0, -65.0, 90.0, -90.0]:
				var w := center + (v.global_position + way.rotated(Vector3.UP, deg_to_rad(deg)) - center)
				var e := reach(v.global_position, (w - center).dot(axis), (w - center).dot(cam_side))
				var d := e.distance_to(v.global_position)
				if d > far + 1.0:
					far = d
					to = e
		_drives[name_] = [to, top, leave, 0.0]
		var audio := get_node_or_null("/root/Audio")
		if audio and v.get_node_or_null("Engine") == null:
			var two := str(v.get_meta("kind")) in ["motorbike", "bike", "scooter"]
			var p := AudioStreamPlayer3D.new()
			p.name = "Engine"
			p.bus = "SFX"
			p.volume_db = -4.0
			p.stream = audio.stream("engine_bike_drive" if two else "engine_car_drive")
			v.add_child(p)
			p.play()


func finish_drives() -> void:
	for k in _drives.keys():
		vehicles[k].global_position = _drives[k][0]
		_arrive(k)


func _arrive(k: String) -> void:
	var leaves: bool = _drives[k][2]
	_drives.erase(k)
	var engine := vehicles[k].get_node_or_null("Engine") as Node3D
	if engine:
		engine.queue_free()
	if not leaves:
		return
	for a in present():
		if a.mount == vehicles[k]:
			a.gone = true
			a.visible = false
			_taken.erase(a.who)
	vehicles[k].visible = false


func _process(delta: float) -> void:
	for k in _drives.keys():
		var v: Node3D = vehicles[k]
		var d: Array = _drives[k]
		var to: Vector3 = d[0] - v.global_position
		var left := to.length()
		if left < 0.08:
			_arrive(k)
			continue
		# pulls away, and brakes for a mark (but not for the edge of the set)
		var top: float = d[1] if d[2] else minf(d[1], left * 1.6 + 0.2)
		d[3] = move_toward(d[3], top, 4.5 * delta)
		v.global_position += to / left * minf(d[3] * delta, left)
		var f := -v.global_basis.z
		var want := to / left
		want.y = 0.0
		if left > 0.6 and want.length() > 0.1:
			var off := f.signed_angle_to(want.normalized(), Vector3.UP)
			v.rotate_y(clampf(off, -2.6 * delta, 2.6 * delta))


func clear() -> void:
	for k in vehicles:
		vehicles[k].queue_free()
	vehicles.clear()
	_drives.clear()
	for k in actors:
		if is_instance_valid(actors[k]):
			actors[k].release()
			actors[k].queue_free()
	actors.clear()
	_taken.clear()
	if _sight:
		_sight.queue_free()
		_sight = null
	seated = false
