class_name PoliceChase
extends Node3D
## Police jeeps that come after Adi while he is wanted: one per heat level.
## Each jeep is a kinematic body that drives the road graph toward him
## (A* on MapData, re-planned every couple of seconds) and cuts straight at
## him over the last stretch when it can see him. A jeep close by while he
## is stopped for a moment means he is caught. When the heat is gone they
## switch the lights off and drive away. A jeep whose crew is out (stopped
## next to him) can be stolen at heat 2 or more.

const SPEED := 15.0
const TURN_RATE := 2.2           ## rad/s
const SEE_R := 100.0
const CATCH_R := 7.0
const CATCH_HOLD := 1.5          ## seconds stopped near a jeep before he is caught
const DIRECT_R := 28.0
const LEAVE_AFTER := 12.0
const MAX_JEEPS := 4             ## heat 5 (Encounter Squad) adds armed men, not a fifth jeep

signal caught
signal rammed(heading: Vector3)     ## a car with `ram` has just hit him

## Pinto's men drive the same way in their own cars, without lights: while he
## moves they ram and drop back, once he stops they box him in (StoryPlay).
var car := "police_jeep"
var ram := false

class Unit:
	var body: AnimatableBody3D
	var lights: PoliceLights
	var heading := Vector3.FORWARD
	var speed := 0.0
	var path := PackedVector3Array()
	var wi := 0
	var replan := 0.0
	var leaving := false
	var leave_t := 0.0
	var back_off := 0.0
	var audio: VehicleAudio


var units: Array[Unit] = []
var target := Vector3.ZERO       ## Adi (or his vehicle)
var target_speed := 0.0
var target_len := 2.0            ## of what he drives, for ramming
var view_dir := Vector3.ZERO
var month := 12
var seen := false                ## some jeep can see him this frame
var _catch_t := 0.0
var _map: MapData
var _rng := RandomNumberGenerator.new()
var _wanted := 0
var _ray_t := 0.0


func _ready() -> void:
	name = "Police"
	_map = MapData.get_map()
	_rng.seed = 77


## Heat level changed: bring in or send away jeeps so there is one per level.
func set_level(level: int) -> void:
	_wanted = level
	level = mini(level, MAX_JEEPS)
	var active := units.filter(func(u): return not u.leaving)
	while active.size() < level:
		var u := _spawn()
		if u == null:
			break
		active.append(u)
	if level == 0:
		for u in units:
			_leave(u)
		_catch_t = 0.0
	else:
		while active.size() > level:
			_leave(active.pop_back())


func stand_down() -> void:
	set_level(0)


func chasing() -> int:
	return units.filter(func(u): return not u.leaving).size()


func _leave(u: Unit) -> void:
	u.leaving = true
	u.leave_t = 0.0
	u.lights.on = false
	u.audio.set_siren(false)


func _spawn() -> Unit:
	var at := _spawn_point()
	if at.is_empty():
		return null
	var u := Unit.new()
	u.body = AnimatableBody3D.new()
	u.body.name = "PoliceJeep%d" % units.size()
	u.body.sync_to_physics = true
	u.body.collision_layer = 2
	u.body.collision_mask = 0
	u.body.set_meta("goon" if ram else "police", true)
	var size := VehicleMeshes.size_of(car) if ram else Vector3(1.7, 1.9, 4.2)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	u.body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = VehicleMeshes.get_mesh(car, 0)
	u.body.add_child(mi)
	var roof := mi.mesh.get_aabb().end.y if mi.mesh != null and mi.mesh.get_surface_count() > 0 else 1.6
	u.lights = PoliceLights.make(roof, -0.2)
	u.lights.visible = not ram
	u.body.add_child(u.lights)
	var au := VehicleAudio.new()
	au.setup("horn_air", true)
	u.body.add_child(au)
	u.audio = au
	add_child(u.body)
	if not ram:
		au.set_siren(true)
	u.heading = at.dir
	_put(u, at.pos)
	u.body.reset_physics_interpolation()
	units.append(u)
	return u


## A lane point 120-190 m from Adi, behind the camera where possible.
func _spawn_point() -> Dictionary:
	var r := 190.0
	var edges := _map.edges_in_rect(Rect2(target.x - r, target.z - r, r * 2.0, r * 2.0))
	if edges.is_empty():
		return {}
	var fallback := {}
	for attempt in 60:
		var e: int = edges[_rng.randi() % edges.size()]
		if _map.e_rank[e] > 3:
			continue
		var s := _rng.randf_range(0.0, _map.edge_length(e))
		var dir := 1 if _map.e_oneway[e] or _rng.randf() < 0.5 else -1
		var p := _map.lane_point(e, dir, 0, s)
		if not _map.is_land_at(p) or not _map.district_open(p, month):
			continue
		var d := p.distance_to(Vector3(target.x, 0, target.z))
		if d < 110.0 or d > r:
			continue
		var f: Vector2 = _map.edge_frame(e, s)[1] * float(dir)
		var res := {"pos": p, "dir": Vector3(f.x, 0, f.y)}
		var to := (p - target)
		to.y = 0.0
		if view_dir != Vector3.ZERO and to.normalized().dot(view_dir) > 0.2:
			fallback = res
			continue
		return res
	return fallback


func _put(u: Unit, p: Vector3) -> void:
	u.body.global_transform = Transform3D(Basis.looking_at(u.heading, Vector3.UP), Vector3(p.x, 0.0, p.z))


func _plan(u: Unit) -> void:
	u.path = PackedVector3Array()
	u.wi = 0
	var a := _map.node_near(u.body.global_position)
	# the nearest node can be on a divided road with no way across; try a
	# few around Adi and take the shortest drive
	var steps: Array[Vector2i] = []
	var best := INF
	for b in _map.nodes_near(target, 90.0, 4):
		var r := _map.route(a, b, month, 3000, true)
		if r.is_empty() and a != b:
			continue
		var cost := _map.route_length(r) + Vector2(target.x, target.z).distance_to(_map.node_pos[b]) * 2.0
		if cost < best:
			best = cost
			steps = r
	for st: Vector2i in steps:
		var L := _map.edge_length(st.x)
		var n := maxi(1, int(L / 8.0))
		for i in range(1, n + 1):
			var s := L * float(i) / float(n)
			u.path.append(_map.lane_point(st.x, st.y, 0, s if st.y > 0 else L - s))
	u.path.append(target)
	# start from the path point nearest the jeep, then aim one past it, so a
	# re-plan never sends it back to a junction it already passed
	var p := u.body.global_position
	var bi := 0
	var bd := INF
	for i in mini(u.path.size(), 12):
		var d := Vector2(u.path[i].x - p.x, u.path[i].z - p.z).length()
		if d < bd:
			bd = d
			bi = i
	u.wi = mini(bi + 1, u.path.size() - 1)


func _physics_process(delta: float) -> void:
	if _map == null:
		return
	seen = false
	_ray_t -= delta
	var check_rays := _ray_t <= 0.0
	if check_rays:
		_ray_t = 0.25
	var near_stopped := false
	for u in units.duplicate():
		var p: Vector3 = u.body.global_position
		var d := Vector2(p.x - target.x, p.z - target.z).length()
		if u.leaving:
			u.leave_t += delta
			if d > 120.0 or u.leave_t > LEAVE_AFTER:
				units.erase(u)
				u.body.queue_free()
				continue
			_drive(u, delta, p + u.heading * 20.0, SPEED * 0.6)
			continue
		if d > 280.0:
			var at := _spawn_point()
			if not at.is_empty():
				u.heading = at.dir
				_put(u, at.pos)
				u.body.reset_physics_interpolation()
				u.path = PackedVector3Array()
			continue
		var sees := d < SEE_R and (_clear(p, target) if check_rays else _was_seen)
		seen = seen or sees
		u.replan -= delta
		var goal: Vector3
		if d < DIRECT_R and sees:
			goal = target
		else:
			if u.replan <= 0.0 or u.wi >= u.path.size():
				u.replan = 3.0
				_plan(u)
			while u.wi < u.path.size() - 1 and Vector2(u.path[u.wi].x - p.x, u.path[u.wi].z - p.z).length() < 4.0:
				u.wi += 1
			goal = u.path[u.wi] if u.wi < u.path.size() else target
		var want := SPEED if d > 30.0 else clampf((d - 5.0) * 0.8, 0.0, SPEED)
		if ram:
			# room to turn round in when he has stopped
			want = _ram_speed(u, d, delta) if target_speed > 2.5 else (SPEED if d > 30.0 else clampf((d - 10.0 - target_len * 0.5) * 0.8, 0.0, SPEED))
		_drive(u, delta, goal, want)
		if d < (14.0 if ram else CATCH_R) and u.speed < 1.0:
			near_stopped = true
	if check_rays:
		_was_seen = seen
	if near_stopped and target_speed < 2.0 and _wanted > 0:
		_catch_t += delta
		if _catch_t >= (8.0 if ram else CATCH_HOLD):
			_catch_t = 0.0
			caught.emit()
	else:
		_catch_t = maxf(0.0, _catch_t - delta)


## Quick when far, a few m/s faster than him when near until it touches, then
## some seconds of dropping back so he gets a chance to swing away.
func _ram_speed(u: Unit, d: float, delta: float) -> float:
	u.back_off = maxf(0.0, u.back_off - delta)
	if u.back_off > 0.0:
		return target_speed * 0.55
	if d < target_len * 0.5 + 2.9:
		u.back_off = 4.5
		rammed.emit(u.heading)
	return minf(target_speed + 4.5, SPEED * 1.35) if d < 40.0 else SPEED * 1.35


var _was_seen := false


func _clear(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.3, 0), to + Vector3(0, 1.0, 0), 1)
	return space.intersect_ray(q).is_empty()


func _drive(u: Unit, delta: float, goal: Vector3, want: float) -> void:
	var p := u.body.global_position
	var to := goal - p
	to.y = 0.0
	if to.length() > 0.5:
		var ang := u.heading.signed_angle_to(to.normalized(), Vector3.UP)
		var turn := clampf(ang, -TURN_RATE * delta, TURN_RATE * delta)
		u.heading = u.heading.rotated(Vector3.UP, turn).normalized()
		if absf(ang) > 1.2:
			want = minf(want, 5.0)
	u.speed = move_toward(u.speed, want, (4.0 if want > u.speed else 9.0) * delta)
	_put(u, p + u.heading * u.speed * delta)


## The jeep Adi could jump into: stopped, within `r`.
func stealable(p: Vector3, r := 3.5) -> Unit:
	for u in units:
		if not u.leaving and u.speed < 1.5 and u.body.global_position.distance_to(p) < r:
			return u
	return null


## Takes a jeep off the road for a drivable police_jeep to stand in for it.
func take(u: Unit) -> Transform3D:
	var xf := u.body.global_transform
	units.erase(u)
	u.body.queue_free()
	return xf


## Jeeps with the siren on, for traffic to pull over: [{pos, fwd}].
func siren_list() -> Array:
	var out := []
	for u in units:
		if not u.leaving:
			out.append({"pos": u.body.global_position, "fwd": u.heading})
	return out


func is_police(body: Node) -> bool:
	return body != null and body.has_meta("police")
