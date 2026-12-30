class_name TrafficManager
extends Node3D
## AI traffic on the street grid. Each vehicle is a kinematic body that
## follows a lane, keeps its distance from whatever is ahead, stops at red
## signals and turns at junctions. No physics wheels.
##
## Lanes keep left (India). Vehicles stay within RADIUS of the player and are
## moved to a free road spot ahead of the player when they fall behind.

const RADIUS := 170.0
const SPAWN_MIN := 70.0
const TURN_R := 6.0


class Car:
	var kind := "car"
	var body: AnimatableBody3D
	var axis := 0          ## 0 along x, 1 along z
	var line := 0.0        ## fixed coordinate of the road
	var dir := 1           ## +1 / -1 along the axis
	var lane := 0
	var along := 0.0
	var speed := 0.0
	var max_speed := 11.0
	var length := 4.0
	var turning := false
	var turn_t := 0.0
	var turn_len := 1.0
	var p0 := Vector3.ZERO
	var pc := Vector3.ZERO
	var p1 := Vector3.ZERO
	var next_axis := 0
	var next_line := 0.0
	var next_dir := 1
	var next_along := 0.0
	var plan_junction := INF   ## along-coordinate of the junction we have planned for
	var plan_turn := 0         ## 0 straight, -1 left, +1 right
	var stuck := 0.0

	func pos() -> Vector3:
		return CityLayout.lane_point(axis, line, dir, lane, along)

	func fwd() -> Vector3:
		return CityLayout.axis_dir(axis, dir)


var cars: Array[Car] = []
var sim_time := 0.0
var focus := Vector3.ZERO
var obstacles: Array = []        ## [{pos, vel, radius}] from the player, taxi
var month := 12                 ## story month; only open roads get traffic
var allow_autos := true          ## autos are banned in South Bombay; the game turns them off
var _rng := RandomNumberGenerator.new()


func setup(n_cars: int, n_buses: int, n_small: int, seed_value: int, start_focus: Vector3) -> void:
	name = "Traffic"
	_rng.seed = seed_value
	focus = start_focus
	var kinds: Array[String] = []
	for i in n_cars: kinds.append("car")
	for i in n_buses: kinds.append("bus")
	for i in n_small: kinds.append("bike" if i % 2 == 0 or not allow_autos else "auto")
	for i in kinds.size():
		var c := Car.new()
		c.kind = kinds[i]
		var size := VehicleMeshes.size_of(c.kind)
		c.length = size.z
		match c.kind:
			"bus": c.max_speed = 9.0
			"bike": c.max_speed = 12.5
			"auto": c.max_speed = 9.5
			_: c.max_speed = _rng.randf_range(10.0, 13.0)
		c.body = AnimatableBody3D.new()
		c.body.name = "%s_%d" % [c.kind, i]
		c.body.sync_to_physics = true
		c.body.collision_layer = 2
		c.body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position.y = size.y * 0.5
		c.body.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = VehicleMeshes.get_mesh(c.kind, i)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if c.kind == "bus" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.body.add_child(mi)
		if c.kind == "bike":
			# a street rider in the riding pose (lite body, no shadow)
			var rider := Humanoid.create(i)
			rider.position = Vector3(0, 0.87 - rider.seat_height(), 0.2)
			rider.set_state("ride_bike")
			c.body.add_child(rider)
		add_child(c.body)
		cars.append(c)
		_spawn(c, 15.0)


## Puts a car on a random free lane point between min_r and RADIUS from the focus.
func _spawn(c: Car, min_r: float) -> void:
	for attempt in 30:
		var axis := _rng.randi() % 2
		var ext := CityLayout.world_extent(axis)
		var lines := CityLayout.road_count(axis)
		var fl := clampi(int(roundf((focus.z if axis == 0 else focus.x) / CityLayout.ROAD_SPACING)) + _rng.randi_range(-1, 1), 0, lines - 1)
		var line := fl * CityLayout.ROAD_SPACING
		var dir := 1 if _rng.randf() < 0.5 else -1
		var lane := 1 if c.kind == "bus" or c.kind == "auto" else _rng.randi() % 2
		if c.kind == "bike":
			lane = _rng.randi() % 2
		var center := focus.x if axis == 0 else focus.z
		var along := clampf(center + _rng.randf_range(-RADIUS, RADIUS), 2.0, ext - 2.0)
		# keep clear of junction boxes
		var j := CityLayout.nearest_road(along)
		if absf(along - j) < CityLayout.STOP_BACK + 2.0:
			along = j + signf(along - j + 0.01) * (CityLayout.STOP_BACK + 3.0)
		along = clampf(along, 12.0, ext - 12.0)
		if not MapLayout.road_open(axis, line, along, month) and attempt < 29:
			continue
		var p := CityLayout.lane_point(axis, line, dir, lane, along)
		var d := p.distance_to(focus)
		if (d < min_r or d > RADIUS) and attempt < 29:
			continue
		if not _clear_at(p, c, 12.0) and attempt < 29:
			continue
		c.axis = axis
		c.line = line
		c.dir = dir
		c.lane = lane
		c.along = along
		c.speed = c.max_speed * 0.6
		c.turning = false
		c.plan_junction = INF
		c.stuck = 0.0
		_apply(c, p, c.fwd())
		c.body.reset_physics_interpolation()
		return


func _clear_at(p: Vector3, self_car: Car, r: float) -> bool:
	for o in cars:
		if o != self_car and o.body.global_position.distance_to(p) < r:
			return false
	return true


func _apply(c: Car, p: Vector3, f: Vector3) -> void:
	c.body.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), p)


func _physics_process(delta: float) -> void:
	sim_time += delta
	for c in cars:
		if c.body.global_position.distance_to(focus) > RADIUS + 20.0:
			_spawn(c, SPAWN_MIN)
			continue
		_drive(c, delta)


func _drive(c: Car, delta: float) -> void:
	var target := c.max_speed
	var pos := c.body.global_position
	var fwd := -c.body.global_transform.basis.z
	# gap to anything ahead in our corridor
	var gap := _gap_ahead(c, pos, fwd)
	if gap < INF:
		target = minf(target, maxf(0.0, (gap - 3.0) * 0.9))
	if not c.turning:
		var stop := _distance_to_stop(c)
		if stop < INF:
			target = minf(target, maxf(0.0, (stop - 0.5) * 0.7))
	if c.turning:
		target = minf(target, 6.0)
	var acc := 2.5 if target > c.speed else 7.0
	c.speed = move_toward(c.speed, target, acc * delta)
	if c.speed < 0.2 and target < 0.2:
		c.stuck += delta
	else:
		c.stuck = 0.0
	if c.stuck > 25.0:
		_spawn(c, SPAWN_MIN)
		return
	var step := c.speed * delta
	if c.turning:
		c.turn_t += step / c.turn_len
		if c.turn_t >= 1.0:
			c.turning = false
			c.axis = c.next_axis
			c.line = c.next_line
			c.dir = c.next_dir
			c.along = c.next_along + (c.turn_t - 1.0) * c.turn_len * c.dir
			c.plan_junction = INF
			_apply(c, c.pos(), c.fwd())
		else:
			var t := c.turn_t
			var p := c.p0.lerp(c.pc, t).lerp(c.pc.lerp(c.p1, t), t)
			var tan := ((c.pc - c.p0) * (1.0 - t) + (c.p1 - c.pc) * t).normalized()
			_apply(c, p, tan)
		return
	c.along += step * c.dir
	_plan_turn(c)
	if c.plan_junction < INF and c.plan_turn != 0:
		var trigger := c.next_line - c.dir * TURN_R   # along-coordinate where the arc starts
		if (c.along - trigger) * c.dir >= 0.0:
			_start_turn(c)
			return
	if c.along < 1.0 or c.along > CityLayout.world_extent(c.axis) - 1.0 or not MapLayout.road_open(c.axis, c.line, c.along, month):
		_spawn(c, SPAWN_MIN)
		return
	_apply(c, c.pos(), c.fwd())


## Picks what to do at the next junction, once, when it comes within 30m.
func _plan_turn(c: Car) -> void:
	var next_j := _next_junction(c)
	if next_j == c.plan_junction or absf(next_j - c.along) > 30.0:
		return
	c.plan_junction = next_j
	var can_straight := MapLayout.road_open(c.axis, c.line, next_j + c.dir * 50.0, month)
	var choices: Array[int] = []
	if can_straight:
		choices.append_array([0, 0, 0])
	for t in [-1, 1]:
		var nd := _turn_dir(c, t)
		var na := c.line + nd * 50.0
		if MapLayout.road_open(1 - c.axis, next_j, na, month):
			choices.append(t)
	if c.kind == "bus" and can_straight:
		choices = [0]
	c.plan_turn = choices[_rng.randi() % choices.size()] if not choices.is_empty() else 0
	if c.plan_turn != 0:
		c.next_axis = 1 - c.axis
		c.next_dir = _turn_dir(c, c.plan_turn)
		# the new road's fixed coordinate is the junction we are reaching
		# next_line holds, until the turn starts, the along-coordinate on the old
		# road where the new lane line crosses it
		var new_pt := CityLayout.lane_point(c.next_axis, next_j, c.next_dir, c.lane, 0.0)
		c.next_line = new_pt.x if c.axis == 0 else new_pt.z
		c.set_meta("junction", next_j)


## Direction sign on the crossing road for a left (-1) or right (+1) turn.
func _turn_dir(c: Car, t: int) -> int:
	var f := c.fwd()
	var left := CityLayout.left_of(f)
	var nd_vec := left if t < 0 else -left
	return int(signf(nd_vec.z if c.axis == 0 else nd_vec.x))


func _start_turn(c: Car) -> void:
	var junction: float = c.get_meta("junction")
	# X: where the old lane line crosses the new lane line
	var x_pt := CityLayout.lane_point(c.axis, c.line, c.dir, c.lane, c.next_line)
	c.next_along = (x_pt.x if c.next_axis == 0 else x_pt.z) + c.next_dir * TURN_R
	c.p0 = c.pos()
	c.pc = x_pt
	c.p1 = CityLayout.lane_point(c.next_axis, junction, c.next_dir, c.lane, c.next_along)
	c.next_line = junction
	c.turn_len = maxf(1.0, c.p0.distance_to(c.pc) + c.pc.distance_to(c.p1)) * 0.9
	c.turn_t = 0.0
	c.turning = true


## Along-coordinate of the next junction centre ahead, ignoring one we are inside.
func _next_junction(c: Car) -> float:
	var s := CityLayout.ROAD_SPACING
	var m := CityLayout.ROAD_HALF + 1.0
	if c.dir > 0:
		return ceilf((c.along + m) / s) * s
	return floorf((c.along - m) / s) * s


## Distance to the stop line of the next junction if its signal is red for us.
func _distance_to_stop(c: Car) -> float:
	var j := _next_junction(c)
	var stop_at := j - c.dir * CityLayout.STOP_BACK
	var d := (stop_at - c.along) * c.dir
	if d < -0.5 or d > 35.0:
		return INF
	var jx := j if c.axis == 0 else c.line
	var jz := c.line if c.axis == 0 else j
	if CityLayout.is_green(c.axis, jx, jz, sim_time):
		return INF
	return maxf(d, 0.0)


func _gap_ahead(c: Car, pos: Vector3, fwd: Vector3) -> float:
	var best := INF
	var half := c.length * 0.5
	for o in cars:
		if o == c:
			continue
		var rel := o.body.global_position - pos
		var ahead := rel.dot(fwd)
		if ahead <= 0.0 or ahead > 30.0:
			continue
		var lateral := absf(rel.cross(fwd).y)
		if lateral > 1.6:
			continue
		best = minf(best, ahead - half - o.length * 0.5)
	for ob in obstacles:
		var rel: Vector3 = ob.pos - pos
		var ahead := rel.dot(fwd)
		if ahead <= 0.0 or ahead > 30.0:
			continue
		if absf(rel.cross(fwd).y) > 1.6 + ob.radius:
			continue
		best = minf(best, ahead - half - ob.radius)
	return best
