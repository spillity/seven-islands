class_name Npc
extends CharacterBody3D
## Smart pedestrian: wanders the footpath loop of a lot, pauses, and runs
## from a fast car or the horn. Uses the shared Humanoid rig.

enum State { WANDER, IDLE, FLEE }

const RUN_SPEED := 4.5
const GLANCE_M := 3.2            ## looks at whoever passes this close

var state := State.WANDER
var lot_min := Vector2.ZERO
var u := 0.0
var dir := 1.0
var side := 0.0
var body: Humanoid
var _timer := 0.0
var walk_speed := 1.4             ## their own pace (Gait style, build)
var run_speed := RUN_SPEED
var _flee_dir := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var use_map := false               ## walk MapData footpaths instead of a grid lot loop
var edge := -1
var wside := 1.0
var ws := 0.0


func setup(variant: int, seed_value: int) -> void:
	name = "Npc%d" % variant
	_rng.seed = seed_value
	collision_layer = 4
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	body = Humanoid.create(variant)
	add_child(body)
	walk_speed = body.walk_pace() * _rng.randf_range(0.9, 1.1)
	run_speed = minf(RUN_SPEED, body.run_pace())
	body.scale = Vector3.ONE * _rng.randf_range(0.95, 1.05)
	set_meta("variant", variant)


func place_on_lot(lot: Vector2, u_value: float) -> void:
	lot_min = lot
	u = u_value
	dir = 1.0 if _rng.randf() < 0.5 else -1.0
	side = _rng.randf_range(-1.2, 1.2)
	state = State.WANDER
	_timer = _rng.randf_range(6.0, 20.0)
	global_position = _loop_pos(u)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


## Place on a real-map footpath: edge e, side, distance s.
func place_on_edge(e: int, side_value: float, s: float) -> void:
	use_map = true
	edge = e
	wside = side_value
	ws = s
	dir = 1.0 if _rng.randf() < 0.5 else -1.0
	side = _rng.randf_range(-0.8, 0.8)
	state = State.WANDER
	_timer = _rng.randf_range(6.0, 20.0)
	global_position = MapData.get_map().walk_pos(edge, wside, ws, side)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func _advance_map(delta: float) -> Vector3:
	var map := MapData.get_map()
	ws += dir * delta * walk_speed
	var L := map.edge_length(edge)
	if ws > L or ws < 0.0:
		var node := map.e_b[edge] if ws > L else map.e_a[edge]
		var nx := map.next_walk(node, edge, _rng)
		if not map.walk_side_ok(nx.x, wside):
			wside = -wside
		edge = nx.x
		dir = float(nx.y)
		ws = 0.0 if nx.y > 0 else map.edge_length(edge)
	return map.walk_pos(edge, wside, ws, side)


func _loop_pos(uu: float) -> Vector3:
	var p := CityLayout.lot_loop_point(lot_min, uu)
	var q := CityLayout.lot_loop_point(lot_min, uu + 0.001)
	var t := (q - p).normalized()
	var right := t.cross(Vector3.UP)
	return p + right * side


## A threat at `pos` moving with `vel` (a car, or the horn). Starts a flee.
func threaten(pos: Vector3, vel: Vector3) -> void:
	if state == State.FLEE:
		return
	var away := global_position - pos
	away.y = 0
	if vel.length() > 1.0:
		# step sideways out of the car's path
		var side_dir := vel.normalized().cross(Vector3.UP)
		away = side_dir * signf(side_dir.dot(away) + 0.001)
	_flee_dir = away.normalized() if away.length() > 0.01 else Vector3.RIGHT
	state = State.FLEE
	_timer = 2.5


func tick(delta: float) -> void:
	_timer -= delta
	var target_vel := Vector3.ZERO
	match state:
		State.WANDER:
			var target: Vector3
			if use_map:
				target = _advance_map(delta if _behind() < 1.2 else 0.0)
			else:
				var loop_len := CityLayout.lot_loop_length()
				if global_position.distance_to(_loop_pos(u)) < 1.2:
					u = fposmod(u + dir * walk_speed * delta / loop_len, 1.0)
				target = _loop_pos(u)
			var to := target - global_position
			to.y = 0
			# follow the point on the path like someone on a loose lead
			target_vel = (to * 2.5).limit_length(walk_speed * 1.3)
			if _timer <= 0.0:
				state = State.IDLE
				_timer = _rng.randf_range(2.0, 6.0)
		State.IDLE:
			if _timer <= 0.0:
				state = State.WANDER
				_timer = _rng.randf_range(8.0, 25.0)
		State.FLEE:
			target_vel = _flee_dir * run_speed
			if _timer <= 0.0:
				# rejoin the nearest point of the loop / footpath
				if use_map:
					var r := MapData.get_map().nearest_road(global_position, 40.0)
					if not r.is_empty():
						edge = r.e
						ws = r.s
				else:
					u = CityLayout.lot_loop_u(lot_min, global_position)
				state = State.WANDER
				_timer = _rng.randf_range(6.0, 20.0)
	velocity = velocity.lerp(target_vel, 1.0 - exp(-(9.0 if state == State.FLEE else 5.0) * delta))
	velocity.y = 0.0
	move_and_slide()
	var p := global_position
	if use_map:
		p.y = MapData.get_map().walk_pos(edge, wside, ws, side).y if state != State.FLEE else p.y
	else:
		p.y = CityLayout.KERB_H if _on_footpath(p) else 0.0
	global_position = p
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() > 0.2:
		var off := angle_difference(rotation.y, atan2(-flat.x, -flat.z))
		var rate := 8.0 if state == State.FLEE else 4.0
		rotation.y += clampf(off * minf(1.0, 9.0 * delta), -rate * delta, rate * delta)
	body.set_speed(flat.length())


## How far the body is from its point on the path.
func _behind() -> float:
	var p := MapData.get_map().walk_pos(edge, wside, ws, side)
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## Glance at someone close by (Adi), as people do; forget them when they pass.
func notice(who: Vector3) -> void:
	var d := who - global_position
	d.y = 0.0
	var yaw := angle_difference(rotation.y, atan2(-d.x, -d.z))
	var near := d.length() < GLANCE_M and d.length() > 0.2 and absf(yaw) < 1.7 and state != State.FLEE
	body.look(clampf(yaw, -0.9, 0.9) if near else 0.0)


static func _on_footpath(p: Vector3) -> bool:
	var dx := absf(p.x - CityLayout.nearest_road(p.x))
	var dz := absf(p.z - CityLayout.nearest_road(p.z))
	var inner := CityLayout.ROAD_HALF
	var outer := CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH
	return (dx >= inner and dx <= outer and dz >= inner) or (dz >= inner and dz <= outer and dx >= inner)
