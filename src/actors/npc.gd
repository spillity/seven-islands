class_name Npc
extends CharacterBody3D
## Smart pedestrian: walks the footpaths, turns off for errands (shops, stalls,
## a wall to lean on: src/world/footways.gd), pauses, minds Adi, and runs from
## a fast car, a gun or the horn. Uses the shared Humanoid rig.

enum State { WANDER, IDLE, FLEE, GO, BUSY, INSIDE }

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
var month := 12
var _hop := 0.0                    ## metres left of a straight bit off the path
var _hop_dir := Vector3.ZERO
var _goal: Footways.Spot = null
var _next := 0.0                   ## seconds until they want something again
var _stuck := 0.0
var _miffed := 0.0                 ## seconds left of telling Adi off
var _calm := 0.0
var _habit := "idle"               ## how they stand by themselves
var _feel := 0                     ## ticks until the ground is felt for again
var _feel_first := true            ## just put here: stand on it at once
var _floor := MapData.KERB_H
var settled := false               ## stands about somewhere instead of walking the streets
var gen := 0                       ## goes up when they are put somewhere else (Online)
var dressed_by := 0                ## the number their colours and size came from
var waiting := false               ## settled, but with no place yet: not on the street
signal jostled(pos: Vector3)       ## Adi walked into them (audio hook)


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
	_dress(variant)


## Clothes, build, walk and load of one of the ready-made people.
func _dress(variant: int) -> void:
	if body != null:
		body.free()
	dressed_by = _rng.randi() & 0xffff
	body = somebody(variant, dressed_by)
	body.add_to_group(ShoulderCamera.BYSTANDERS)
	add_child(body)
	walk_speed = body.walk_pace() * _rng.randf_range(0.9, 1.1)
	_habit = body.idle_style
	run_speed = minf(RUN_SPEED, body.run_pace())
	set_meta("variant", variant)


## The same person on every computer for the same two numbers.
static func somebody(variant: int, look: int) -> Humanoid:
	var r := RandomNumberGenerator.new()
	r.seed = look
	var h := Humanoid.create(variant, Humanoid.recoloured(variant, r))
	h.scale = Vector3.ONE * r.randf_range(0.95, 1.05)
	return h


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


## Look like someone who would be in this area at this hour.
func suit(area: String, hour: float) -> void:
	var now: int = get_meta("variant")
	var want := Wardrobe.suited(now, area, hour, _rng)
	if want != now:
		_dress(want)


## Place on a real-map footpath: edge e, side, distance s.
func place_on_edge(e: int, side_value: float, s: float) -> void:
	_drop()
	gen += 1
	waiting = false
	use_map = true
	edge = e
	wside = side_value
	ws = s
	dir = 1.0 if _rng.randf() < 0.5 else -1.0
	side = _rng.randf_range(0.1, 0.8) * dir * wside
	state = State.WANDER
	_timer = _rng.randf_range(6.0, 20.0)
	_next = _rng.randf_range(0.0, 25.0)
	_hop = 0.0
	global_position = Footways.point(edge, wside, ws, side)[0]
	velocity = Vector3.ZERO
	_feel = 0
	_feel_first = true
	reset_physics_interpolation()


## Start indoors at a shop on that footpath, to come out in a moment.
func place_in_shop(e: int, side_value: float, door: Footways.Spot) -> void:
	place_on_edge(e, side_value, door.s)
	_goal = door
	door.users += 1
	_go_in(_rng.randf_range(0.5, 6.0))


## Already standing at a stall, a shop front or with others, to stay.
func place_standing(e: int, side_value: float, spot: Footways.Spot) -> void:
	place_on_edge(e, side_value, spot.s)
	_goal = spot
	spot.users += 1
	global_position = spot.pos
	rotation.y = spot.yaw
	_arrive()
	body.set_stand(_stand_at(spot.kind))
	reset_physics_interpolation()


func _stand_at(kind: String) -> String:
	if settled and kind != "wall":
		return "idle_listen" if kind == "knot" and _habit == "idle" else _habit
	return {"window": "do_browse", "stall": "do_browse", "wall": "do_wall"}.get(kind, _habit)


## Nowhere to stand yet: off the street until NpcManager finds them a place.
func wait() -> void:
	_drop()
	gen += 1
	waiting = true
	_go_in(INF)
	global_position.y = -50.0


## Move their aim on by `step` metres and say where it is.
func _advance_map(step: float, delta: float) -> Vector3:
	if _hop > 0.0:
		_hop = maxf(0.0, _hop - step)
	elif state == State.WANDER:
		ws += dir * step
		if _goal != null:
			if (ws - _goal.s) * dir >= -0.4:
				state = State.GO
				_timer = 20.0
				_set_off(_goal.pos)
		else:
			_next -= delta
			if _next <= 0.0:
				_next = 2.5
				_look_for_errand()
			var sp := Footways.span(edge, wside)
			if (ws > sp.y and dir > 0.0) or (ws < sp.x and dir < 0.0):
				var on := Footways.onward(edge, dir, wside, _rng, month)
				edge = int(on.x)
				dir = on.y
				wside = on.z
				side = absf(side) * dir * wside
				sp = Footways.span(edge, wside)
				ws = sp.x if dir > 0.0 else sp.y
				_set_off(Footways.point(edge, wside, ws, side)[0])
	var p: Vector3
	if state == State.GO:
		p = _goal.pos
	else:
		p = Footways.point(edge, wside, ws, Footways.lane(edge, wside, ws, side))[0]
	return p + _hop_dir * _hop


func _set_off(to: Vector3) -> void:
	var d := global_position - to
	d.y = 0.0
	_hop = d.length()
	_hop_dir = d.normalized()


func _look_for_errand() -> void:
	var kinds: Array = Footways.DRAW.keys() if settled else [["door"], ["window", "stall"], ["wall", "sea"], ["door"]][_rng.randi() % 4]
	var list := Footways.spots(edge, wside)
	for k in mini(list.size(), 24):
		var sp: Footways.Spot = list[_rng.randi() % list.size()]
		var ahead := (sp.s - ws) * dir
		if ahead > 1.0 and ahead < 30.0 and sp.users < (3 if sp.kind == "door" else 1) and sp.kind in kinds and not Footways.hidden(edge, wside, sp):
			_goal = sp
			sp.users += 1
			return


func _arrive() -> void:
	match _goal.kind:
		"door":
			_go_in(_rng.randf_range(8.0, 30.0))
			return
		"window", "stall", "chai":
			_timer = _rng.randf_range(8.0, 18.0)
		_:
			_timer = _rng.randf_range(20.0, 60.0)
	if settled:
		_timer = INF
	state = State.BUSY


func _go_in(secs: float) -> void:
	state = State.INSIDE
	_timer = secs
	visible = false
	collision_layer = 0
	velocity = Vector3.ZERO


## Done with the errand: back to the path.
func _back() -> void:
	if state == State.INSIDE:
		global_position = _goal.pos
		rotation.y = _goal.yaw + PI
		_feel = 0
		_feel_first = true
		reset_physics_interpolation()
	_drop()
	state = State.WANDER
	_timer = _rng.randf_range(15.0, 40.0)
	_next = _rng.randf_range(12.0, 50.0)
	_set_off(Footways.point(edge, wside, ws, side)[0])


func _exit_tree() -> void:
	_drop()


func _drop() -> void:
	if _goal != null:
		_goal.users = maxi(0, _goal.users - 1)
	_goal = null
	visible = true
	collision_layer = 4
	if body:
		body.set_stand(_habit)


func _loop_pos(uu: float) -> Vector3:
	var p := CityLayout.lot_loop_point(lot_min, uu)
	var q := CityLayout.lot_loop_point(lot_min, uu + 0.001)
	var t := (q - p).normalized()
	var right := t.cross(Vector3.UP)
	return p + right * side


## A threat at `pos` moving with `vel` (a car, or the horn). Starts a flee.
func threaten(pos: Vector3, vel: Vector3) -> void:
	if state == State.FLEE or state == State.INSIDE:
		return
	_drop()
	_hop = 0.0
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
	_calm = maxf(0.0, _calm - delta)
	if _miffed > 0.0:
		_miffed -= delta
		if _miffed <= 0.0:
			body.set_state("loco")
	var target_vel := Vector3.ZERO
	var face := INF
	match state:
		State.WANDER, State.GO:
			var target: Vector3
			if use_map:
				target = _advance_map(delta * walk_speed if _miffed <= 0.0 and _behind() < 1.2 else 0.0, delta)
				if state == State.GO and _hop <= 0.0:
					body.set_stand(_stand_at(_goal.kind))
					if _flat(target - global_position) < 0.35 or _timer <= 0.0:
						_arrive()
			else:
				var loop_len := CityLayout.lot_loop_length()
				if global_position.distance_to(_loop_pos(u)) < 1.2:
					u = fposmod(u + dir * walk_speed * delta / loop_len, 1.0)
				target = _loop_pos(u)
			var to := target - global_position
			to.y = 0
			# follow the point on the path like someone on a loose lead
			target_vel = (to * 2.5).limit_length(walk_speed * 1.3) if _miffed <= 0.0 else Vector3.ZERO
			_unstick(target_vel, delta)
			if _timer <= 0.0 and state == State.WANDER and _hop <= 0.0:
				state = State.IDLE
				_timer = _rng.randf_range(2.0, 6.0)
		State.IDLE:
			if _timer <= 0.0:
				state = State.WANDER
				_timer = _rng.randf_range(20.0, 60.0)
		State.BUSY:
			var to := _goal.pos - global_position
			to.y = 0.0
			target_vel = to * 2.0 if to.length() > 0.08 else Vector3.ZERO
			face = _goal.yaw
			if _timer <= 0.0:
				_back()
		State.INSIDE:
			if _timer <= 0.0:
				_back()
			return
		State.FLEE:
			target_vel = _flee_dir * run_speed
			if _timer <= 0.0:
				# rejoin the nearest point of the loop / footpath
				if use_map:
					_set_off(Footways.point(edge, wside, ws, side)[0])
				else:
					u = CityLayout.lot_loop_u(lot_min, global_position)
				state = State.WANDER
				_timer = _rng.randf_range(6.0, 20.0)
	velocity = velocity.lerp(target_vel, 1.0 - exp(-(9.0 if state == State.FLEE else 5.0) * delta))
	velocity.y = 0.0
	move_and_slide()
	var p := global_position
	if use_map:
		_feel -= 1
		if _feel < 0:
			_feel = 2
			_floor = Footing.height(get_world_3d().direct_space_state if is_inside_tree() else null, Vector3(p.x, MapData.KERB_H, p.z) + velocity * 0.05)
			if _feel_first:
				p.y = _floor
				_feel_first = false
		p.y = move_toward(p.y, _floor, delta * 2.5)
	else:
		p.y = CityLayout.KERB_H if _on_footpath(p) else 0.0
	global_position = p
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() > 0.2 and face == INF:
		var off := angle_difference(rotation.y, atan2(-flat.x, -flat.z))
		var rate := 8.0 if state == State.FLEE else 4.0
		rotation.y += clampf(off * minf(1.0, 9.0 * delta), -rate * delta, rate * delta)
	elif face != INF:
		var off := angle_difference(rotation.y, face)
		rotation.y += clampf(off * minf(1.0, 6.0 * delta), -3.0 * delta, 3.0 * delta)
	body.set_speed(flat.length())


static func _flat(d: Vector3) -> float:
	return Vector2(d.x, d.z).length()


## Walking on the spot against a cart or a pole: give up the errand and try
## the other half of the path; if that fails too, start from where they are.
func _unstick(want: Vector3, delta: float) -> void:
	if want.length() < 0.4 or velocity.length() > 0.25:
		_stuck = maxf(0.0, _stuck - delta)
		return
	_stuck += delta
	if _stuck > 1.6 and use_map:
		_stuck = 0.0
		if state == State.GO:
			_drop()
			state = State.WANDER
		if side * wside * dir > 0.0 and _hop <= 0.0:
			side = -side
		else:
			side = -side
			dir = -dir
			_set_off(Footways.point(edge, wside, ws, side)[0])


## How far the body is from its point on the path.
func _behind() -> float:
	var p: Vector3 = _goal.pos if state == State.GO else Footways.point(edge, wside, ws, side)[0]
	return _flat(p + _hop_dir * _hop - global_position)


## Glance at someone close by (Adi, moving at `vel`), as people do; forget them
## when they pass. Walked into, stop and tell him so.
func notice(who: Vector3, vel := Vector3.ZERO) -> void:
	if state == State.INSIDE:
		return
	var d := who - global_position
	d.y = 0.0
	var gap := d.length()
	var yaw := angle_difference(rotation.y, atan2(-d.x, -d.z))
	var near := gap < GLANCE_M and gap > 0.2 and absf(yaw) < 1.7 and state != State.FLEE
	body.look(clampf(yaw, -0.9, 0.9) if near else 0.0)
	if gap < 0.8 and _calm <= 0.0 and state != State.FLEE and vel.dot(-d) > 1.0 * maxf(gap, 0.05):
		_calm = 9.0
		_miffed = 2.4
		body.set_state("talk")
		velocity = -d / maxf(gap, 0.05) * 1.8
		jostled.emit(global_position)
	elif _miffed > 0.0:
		rotation.y += clampf(yaw, -4.0 / 60.0, 4.0 / 60.0)


static func _on_footpath(p: Vector3) -> bool:
	var dx := absf(p.x - CityLayout.nearest_road(p.x))
	var dz := absf(p.z - CityLayout.nearest_road(p.z))
	var inner := CityLayout.ROAD_HALF
	var outer := CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH
	return (dx >= inner and dx <= outer and dz >= inner) or (dz >= inner and dz <= outer and dx >= inner)
