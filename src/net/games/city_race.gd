class_name CityRace
extends RoamMatch
## A race through the city: vote for a course while it gathers, line up in the
## same vehicle, go through the gates. Sliding, sitting in a rival's wind and
## slipping past traffic fill the chai meter; Shift drinks it. A dabba on the
## road holds one thing to use on the others: E or left mouse.
##
## Everybody's own computer drives them and says when they crossed the line;
## where friends are is read off the places they send anyway (RoamMatch.runs).

const GRID := 1
const RACE := 2
enum { VOTE = 10, READY, DONE, DROP, HORN, SLIPPED }      ## ops
const NOTHING := 0
const CHAI := 1
const KELA := 2
const HORN_OK := 3
const ITEMS := ["", "Cutting chai", "Kela", "Horn OK please"]

const COUNT := 4.0                 ## s of 3, 2, 1
const PATIENCE := 40.0             ## s the others get after the first friend is in
const BURN := 0.42                 ## of the meter a second
const FASTER := 1.30               ## top speed on chai
const HORN_REACH := 26.0
const PEEL_R := 1.5
const PEELS := 10
const CRATE_BACK := 7.0
const LOST := 18.0                 ## m beside the road that is no longer the course

var course_no := 0
var course: RaceCourse
var votes := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
var peels: Array = []              ## [number, where]
var chai := 0.0                    ## 0..1
var item := NOTHING
var gate := 0                      ## the next one
var burning := false
var _burst := 0.0                  ## s of speed for free
var _ready_in := {}                ## the umpire's: places that are on the grid
var _peel_no := 0
var _said_ready := false
var _mine: Vehicle                 ## what I was given
var _was_top := 0.0
var _was_accel := 0.0
var _pressed := 0.0                ## when the gas went down
var _choked := 0.0
var _lost_t := 0.0
var _off_t := 0.0
var _crates := {}                  ## [row, which] -> when it is there again
var _cars := {}                    ## place -> Vehicle of a computer player
var _tow := 0.0                    ## in somebody's wind
var _wrong_t := 0.0
var _closes := 0
var _slipped := {}                 ## peels I have told about
var _beep := -1
var _gate_nodes: Array = []
var _arrows: MultiMeshInstance3D
var _crate_nodes: Array = []
var _peel_nodes: Array = []
var _rank := 0


func set_up(g: Node, what: int, at: Transform3D, ball_r: float, ball_mat: Material) -> void:
	super(g, what, at, ball_r, ball_mat)
	title = "City race"
	on_the_way = "On the way to the start"
	home = Vector3(RaceCourse.ALL[0].via[0][0], 0, RaceCourse.ALL[0].via[0][1])


func _begin() -> void:
	super()
	votes.fill(0)
	peels = []
	_ready_in = {}


func result_phase() -> int:
	return 90


func gather_secs() -> float:
	return 14.0 if not online.friends.is_empty() else 9.0


# ------------------------------------------------------------------ what another game on the road may change

func course_of(no: int) -> RaceCourse: return RaceCourse.get_course(no)
func course_list() -> Array: return RaceCourse.ALL                    ## to vote for
func how_many() -> int: return course_list().size()
func ride_of(_i: int) -> String: return course.ride
func finish_text() -> String: return "FINISH"
func grid_no(i: int) -> int: return players().find(i)                ## 0 stands in front


# ------------------------------------------------------------------ the umpire

func _told(i: int, op: int, a: Vector3, _b: Vector3, t: float, n: int) -> void:
	match op:
		VOTE:
			if phase == GATHER and n <= how_many():
				votes[i] = n
		READY:
			_ready_in[i] = true
		DONE:
			if phase == RACE and now_playing(i):
				runs[i].fin = clampf(t, go_t + 1.0, age() + 1.0)
		DROP:
			if phase == RACE:
				_drop_peel(a)
		HORN:
			if phase == RACE:
				_blow(i)
		SLIPPED:
			_slip(i, n)


func _drop_peel(at: Vector3) -> void:
	_peel_no = _peel_no % 250 + 1
	peels.append([_peel_no, at])
	if peels.size() > PEELS:
		peels.pop_front()


func _slip(i: int, n: int) -> void:
	for p: Array in peels:
		if p[0] == n:
			peels.erase(p)
			_knock(i, -1)
			return


## Everybody near whoever leant on the horn.
func _blow(i: int) -> void:
	for k: int in players():
		if k != i and absf(runs[k].s - runs[i].s) < HORN_REACH:
			_knock(k, i)


func _chosen() -> int:
	var n := []
	n.resize(how_many())
	n.fill(0)
	for i in PLACES:
		if places[i].who > 0 and votes[i] > 0:
			n[votes[i] - 1] += 1
	var most: int = n.max()
	var best := range(n.size()).filter(func(k: int) -> bool: return n[k] == most)
	if best.size() > 1:                  # not the one they have just had
		best.erase(course_no)
	return best[_rng.randi() % best.size()]


func _run_it(delta: float) -> void:
	match phase:
		GATHER:
			if age() > phase_t + gather_secs():
				course_no = _chosen()
				_pick_field()
				_ready_in = {}
				peels = []
				go_t = age() + 600.0
				_to(GRID)
		GRID:
			var people := players().filter(func(i: int) -> bool: return places[i].who > 0)
			if age() > phase_t + 3.0 and people.all(func(i: int) -> bool: return _ready_in.has(i)) or age() > phase_t + 20.0:
				go_t = age() + COUNT
				_to(RACE)
		RACE:
			for i: int in players():
				if places[i].who == 0:
					_drive(i, delta)
			if age() > go_t + 3.0 and _all_done(PATIENCE):
				for i: int in players():
					if runs[i].fin > 0.0:
						continue
					if places[i].who > 0:
						runs[i].out = true
					else:                # they would have been in at about
						runs[i].fin = age() + (course.finish - runs[i].s) / maxf(runs[i].s / (age() - go_t), 4.0)
				_to(result_phase())


## A computer player: along the line as fast as the corners let them, round
## whatever is in the way, never hopelessly far from the friends.
func _drive(i: int, delta: float) -> void:
	var r := runs[i]
	if r.mind.is_empty():
		var k := players().find(i)
		r.mind = {"skill": _rng.randf_range(0.86, 0.99), "lane": r.lat, "chai": _rng.randf_range(4.0, 9.0), "item": _rng.randf_range(12.0, 25.0), "k": k}
	if age() < go_t + 0.15 + 0.1 * (i % 4):
		return
	var m := r.mind
	var p := VehicleProfile.for_kind(ride_of(i))
	var top := p.top_speed * float(m.skill)
	m.chai -= delta
	if m.chai < 0.0:
		top *= 1.22
		if m.chai < -2.0:
			m.chai = _rng.randf_range(7.0, 14.0)
	var gap := _friends_at() - r.s         # friends ahead: hurry; behind: take it easy
	top *= clampf(1.0 + gap / 500.0, 0.84, 1.14)
	var want := minf(top, course.pace(r.s, p.grip_cap * 0.62, p.brake * 0.5))
	if r.fin > 0.0:
		want = 0.0 if r.s > course.length - 14.0 + (i % 4) * 3.0 else minf(want, 8.0)
	if age() < r.hit + HIT:
		want = minf(want, 2.0)
	# round traffic, peels and each other
	var half := maxf(course.half_at(r.s) - 1.2, 0.8)
	m.item -= delta
	if m.item < 0.0:
		m.item = _rng.randf_range(14.0, 30.0)
		if rank(i) == 1:
			_drop_peel(course.at(r.s - 4.0, r.lat)[0])
		elif _rng.randf() < 0.4:
			_blow(i)
	if (Engine.get_physics_frames() + i) % 5 == 0:
		if _rng.randf() < 0.03:
			m.lane = _rng.randf_range(-half, half) * 0.7
		m.go = _way_round(i, clampf(m.lane, -half, half), half)
	var to: float = m.get("go", r.lat)
	r.lat = move_toward(r.lat, clampf(to, -half - 0.8, half + 0.8), clampf(r.v * 0.22, 0.0, 3.2) * delta)
	if m.get("stop", false):
		want = minf(want, 4.0)
	r.v = move_toward(r.v, want, (p.accel * 1.05 if want > r.v else p.brake * 0.8) * delta)
	r.s = minf(r.s + r.v * delta, course.length - 1.0)
	for q: Array in peels:
		if (q[1] as Vector3).distance_to(course.at(r.s, r.lat)[0]) < PEEL_R:
			_slip(i, q[0])
			break
	if r.fin == 0.0 and r.s >= course.finish:
		r.fin = age()


func _friends_at() -> float:
	var sum := 0.0
	var n := 0
	for i: int in players():
		if places[i].who > 0 and not runs[i].out:
			sum = maxf(sum, runs[i].s)
			n += 1
	return sum if n > 0 else 0.0


## The nearest free strip of road for the next second or so.
func _way_round(i: int, like: float, half: float) -> float:
	var r := runs[i]
	var reach := 8.0 + r.v * 1.1
	var fr := course.at(r.s)
	var taken: Array = []               # [lat, half width]
	var see := func(p: Vector3, w: float) -> void:
		var d := p - (fr[0] as Vector3)
		var ahead := d.dot(fr[1])
		if ahead > 1.0 and ahead < reach:
			var on := course.along(p, r.s)
			if on.y < half + 3.0:
				var c := course.at(on.x)
				taken.append([(p - (c[0] as Vector3)).dot(Vector3((c[1] as Vector3).z, 0, -(c[1] as Vector3).x)), w])
	for c: RoadTraffic.Car in world.traffic.cars:
		see.call(c.at, 2.1)
	for k: Vector3i in online.cars:
		see.call(online.cars[k].global_position, 2.1)
	for q: Array in peels:
		see.call(q[1], 1.6)
	for k: int in players():
		if k != i and runs[k].s > r.s and runs[k].s < r.s + 9.0:
			taken.append([runs[k].lat, 1.7])
	r.mind.stop = false
	# posts and stalls, where the street is built
	var space := get_world_3d().direct_space_state
	var shut := []
	for k in 9:
		var la := lerpf(-half - 0.6, half + 0.6, k / 8.0)
		var a: Vector3 = course.at(r.s + 1.5, la)[0]
		var b: Vector3 = course.at(r.s + 7.0 + r.v * 0.4, la)[0]
		var up := Vector3(0, 0.8, 0)
		shut.append(not space.intersect_ray(PhysicsRayQueryParameters3D.create(a + up, b + up, 1)).is_empty())
	if taken.is_empty() and not shut.has(true):
		return like
	var best := r.lat
	var cost := INF
	for k in 9:
		var at := lerpf(-half - 0.6, half + 0.6, k / 8.0)
		var c := absf(at - r.lat) * 0.6 + absf(at - like) * 0.3
		if shut[k]:
			c += 12.0
		elif k > 0 and shut[k - 1] or k < 8 and shut[k + 1]:
			c += 6.0
		for t: Array in taken:
			if absf(t[0] - at) < t[1]:
				c += 20.0 * (1.5 - absf(t[0] - at) / t[1])
		if c < cost:
			cost = c
			best = at
	r.mind.stop = cost > 24.0
	return best


# ------------------------------------------------------------------ me

func _new_phase(was: int) -> void:
	if phase == GATHER:
		_put_away()
		return
	if phase == GRID or course == null:
		_put_away()
		course = course_of(course_no)
		for k in players().size():
			var i: int = players()[k]
			var g := course.grid(grid_no(i))
			var on := course.along(g[0], RaceCourse.START)
			runs[i].s = on.x
			runs[i].lat = 1.5 if grid_no(i) % 2 == 0 else -1.5
			runs[i].v = 0.0
			runs[i].mind = {}
			runs[i].track = NetTrack.new()
	var me := my_place()
	if me < 0 or not in_it(me):
		return
	if phase == GRID and was < GRID:
		_line_me_up(me)
	elif phase == result_phase():
		_unboost()
		var won: bool = order()[0] == me
		ui("sting_mission_pass" if won else "sting_cleared")


func _line_me_up(me: int) -> void:
	chai = 0.25
	item = NOTHING
	gate = 0
	burning = false
	_burst = 0.0
	_pressed = 0.0
	_choked = 0.0
	_crates = {}
	_slipped = {}
	_said_ready = false
	_beep = -1
	_rank = 0
	var g := course.grid(grid_no(me))
	if world.player.in_vehicle:
		world.player.exit_vehicle()
	games.arriving = 0.001 if world._focus().distance_to(g[0]) > 50.0 else 0.0
	world._teleport((g[0] as Vector3) + Vector3(0, 0.1, 0), false)
	_give_vehicle(g[0], g[1])
	world.cam.yaw = atan2(-(g[1] as Vector3).x, -(g[1] as Vector3).z)
	world.cam.snap()
	online._share_out()
	world.traffic.limit = maxi(ceili(world.traffic.limit * 0.6), 3)
	online.cheats.off = "Not during a race."


func _give_vehicle(at: Vector3, fwd: Vector3) -> void:
	if is_instance_valid(_mine) and world.vehicles.has(_mine):
		world._drop_vehicle(_mine)
	_mine = world._add_borrowed(ride_of(my_place()), maxi(my_place(), 0) % 4, Transform3D(Basis.looking_at(fwd, Vector3.UP), at + Vector3(0, 0.3, 0)))
	_was_top = _mine.spec.top_speed
	_was_accel = _mine.spec.accel
	world.player.enter(_mine)


func _unboost() -> void:
	world.cam.rush = 0.0
	if burning:
		burning = false
	if is_instance_valid(_mine) and _was_top > 0.0:
		_mine.spec.top_speed = _was_top
		_mine.spec.accel = _was_accel


func _left() -> void:
	_unboost()
	if is_instance_valid(_mine):
		_mine.freeze = false
	_mine = null
	if _was_in >= 0:
		online.cheats.off = ""
		online._share_out()
	super()


func _gather(inp: PlayerInput) -> void:
	if inp.gun_slot > 0 and inp.gun_slot <= how_many():
		votes[my_place()] = inp.gun_slot
		ask(VOTE, Vector3.ZERO, Vector3.ZERO, 0.0, inp.gun_slot)
		ui("ui_tap")


func _put_me(me: int, delta: float) -> void:
	if phase == GATHER or course == null or not in_it(me):
		return
	var player: Player = world.player
	var v := player.in_vehicle
	if phase == GRID or phase == RACE and age() < go_t:
		if v == null or v != _mine:
			return
		v.freeze = games.arriving > 0.0       # no road under it yet
		if games.arriving <= 0.0 and not _said_ready:
			_said_ready = true
			ask(READY)
		return
	if phase != RACE or not now_playing(me):
		return
	var at: Vector3 = world._focus()
	var on := course.along(at, runs[me].s)
	var away := on.y > course.half_at(on.x) + LOST or v != null and v.global_basis.y.y < 0.35
	if not away:
		runs[me].s = on.x
	if v == null:
		_off_t += delta
		if _off_t > (2.2 if world.crashes.is_adi_down() else 1.0):
			back_on_the_road()
		return
	_off_t = 0.0
	# up against something with the gas down counts as lost too
	var wedged := v.input.throttle > 0.4 and v.linear_velocity.length() < 0.8 and age() > go_t + 3.0
	_lost_t = _lost_t + delta if away or wedged else 0.0
	if _lost_t > 3.0:
		back_on_the_road()
	_on_course(me, v, delta)


## Every tick that I am driving it.
func _on_course(me: int, v: Vehicle, delta: float) -> void:
	_gates(me)
	_crate(v)
	_peel(v)
	_meter(me, v, delta)


## Where the last gate was, or as far as I had come since.
func back_on_the_road() -> void:
	_lost_t = 0.0
	_off_t = 0.0
	var g := free_near(maxf(runs[my_place()].s - 6.0, RaceCourse.START))
	if world.crashes.is_adi_down():
		world.crashes.lift_adi()
	if world.player.in_vehicle == null:
		_unboost()
		_give_vehicle(g[0], g[1])
	else:
		world.player.in_vehicle.place((g[0] as Vector3) + Vector3(0, 0.3, 0), g[1])
	world.cam.yaw = atan2(-(g[1] as Vector3).x, -(g[1] as Vector3).z)
	world.cam.snap()
	VehicleDamage.clean(world.player.in_vehicle.body_mesh)


## Room for a vehicle on the road at s, or the first there is further on.
func free_near(s: float) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.0, 7.0)
	q.shape = box
	q.collision_mask = _mine.collision_mask if is_instance_valid(_mine) else 1
	if is_instance_valid(_mine):
		q.exclude = [_mine.get_rid()]
	for k in 8:
		for lat: float in [0.0, 2.0, -2.0]:
			var g := course.at(minf(s + k * 4.0, course.finish - 2.0), lat)
			q.transform = Transform3D(Basis.looking_at(g[1], Vector3.UP), (g[0] as Vector3) + Vector3(0, 1.1, 0))
			if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
				return g
	return course.at(s)


func _gates(me: int) -> void:
	if gate >= course.gates.size() or runs[me].s < course.gates[gate]:
		return
	gate += 1
	if gate == course.gates.size():
		var t := age()
		runs[me].fin = t
		ask(DONE, Vector3.ZERO, Vector3.ZERO, t)
		_unboost()
		shout("%s!" % nth(rank(me)))
		ui("sting_mission_pass" if rank(me) == 1 else "checkpoint")
		return
	ui("checkpoint")
	chai = minf(chai + 0.08, 1.0)
	VehicleDamage.clean(world.player.in_vehicle.body_mesh)    # a race is no place for a dying engine


func _crate_at(row: int, k: int) -> Vector3:
	var s: float = course.crates[row]
	return course.at(s, (k - 1) * minf(course.half_at(s) * 0.62, 3.2))[0]


func _crate(v: Vehicle) -> void:
	for row in course.crates.size():
		if absf(course.crates[row] - runs[my_place()].s) > 8.0:
			continue
		for k in 3:
			if age() > _crates.get(row * 3 + k, 0.0) and _near(v, _crate_at(row, k), 1.5):
				_crates[row * 3 + k] = age() + CRATE_BACK
				ui("coins")
				if item == NOTHING:
					item = pull(rank(my_place()), players().size(), _rng.randf())
				else:
					chai = minf(chai + 0.2, 1.0)
	return


## What is in the dabba: the leader gets a peel to drop, the last ones chai.
static func pull(place: int, of: int, luck: float) -> int:
	var behind := float(place - 1) / maxf(of - 1, 1)
	if luck < lerpf(0.65, 0.15, behind):
		return KELA
	return CHAI if luck < lerpf(0.85, 0.72, behind) else HORN_OK


static func _near(v: Vehicle, p: Vector3, r: float) -> bool:
	var at := v.global_transform.affine_inverse() * p
	var half := v.profile.box * 0.5
	return absf(at.x) < half.x + r * 0.5 and absf(at.z) < half.z + r * 0.5


func _peel(v: Vehicle) -> void:
	for p: Array in peels:
		if not _slipped.has(p[0]) and _near(v, p[1], 0.9) and age() > runs[my_place()].hit + HIT + 1.5:
			_slipped[p[0]] = true
			ask(SLIPPED, Vector3.ZERO, Vector3.ZERO, 0.0, p[0])


## The chai meter: what fills it, and what it does.
func _meter(me: int, v: Vehicle, delta: float) -> void:
	var sp := v.linear_velocity.length()
	var gain := 0.012
	if world.chaos.drift.sliding or v.is_two_wheeler() and v.tyres.skid > 0.4 and sp > 6.0:
		gain += 0.24
	_tow = move_toward(_tow, 1.0 if _in_wind(me, v, sp) else 0.0, delta * 3.0)
	gain += 0.20 * _tow
	if world.chaos.last.begins_with("Close") and world.chaos.points > _closes:
		chai += 0.16
	_closes = world.chaos.points
	chai = minf(chai + gain * delta, 1.0)
	_burst = maxf(_burst - delta, 0.0)
	_choked = maxf(_choked - delta, 0.0)
	var on: bool = _burst > 0.0 or burning and chai > 0.0
	if burning and _burst <= 0.0:
		chai = maxf(chai - BURN * delta, 0.0)
	world.cam.rush = move_toward(world.cam.rush, 1.0 if on else 0.0, delta * 2.5)
	var k := 1.0 if age() > runs[me].hit + HIT else 0.3
	v.spec.top_speed = _was_top * (FASTER if on else 1.0 + 0.06 * _tow)
	v.spec.accel = (_was_accel + (3.4 if on else 0.6 * _tow)) * (0.35 if _choked > 0.0 else 1.0) * k


## Close behind a rival at speed.
func _in_wind(me: int, v: Vehicle, sp: float) -> bool:
	if sp < 8.0:
		return false
	for i: int in players():
		if i == me:
			continue
		var d := racer_at(i) - v.global_position
		var fwd := -v.global_basis.z
		var ahead := d.dot(fwd)
		if ahead > 3.0 and ahead < 17.0 and (d - fwd * ahead).length() < 2.0:
			return true
	return false


func racer_at(i: int) -> Vector3:
	if places[i].who == 0:
		return _cars[i].global_position if _cars.has(i) else course.at(runs[i].s, runs[i].lat)[0]
	if places[i].who == link.id:
		return world._focus()
	var f: NetPlayer = online.friends.get(places[i].who)
	return f.here() if f != null else Vector3(0, -99, 0)


func _i_am_hit(by: int) -> void:
	var v: Vehicle = world.player.in_vehicle
	if v == null or phase != RACE:
		return
	v.linear_velocity *= 0.45
	if not v.is_two_wheeler():
		v.angular_velocity.y = 5.5 * (1.0 if _rng.randf() < 0.5 else -1.0)
		v._loose = 0.9
	world.cam.bump(6.0)
	_burst = 0.0
	chai = maxf(chai - 0.15, 0.0)
	world.combat._sfx("tyre_skid", v.global_position)
	shout("Kela!" if by < 0 else "%s: HORN OK!" % called(by), Color(1.0, 0.62, 0.25))


func _play(_delta: float, inp: PlayerInput) -> void:
	var me := my_place()
	if phase == result_phase():
		if inp.interact:
			ask(START)
		return
	if not in_it(me) or _held_at_the_line(inp):
		return
	if phase != RACE or not now_playing(me):
		return
	if _pressed >= 0.0:                 # the first moment of the race
		_launch(go_t - _pressed if _pressed > 0.0 else -1.0)
		_pressed = -1.0
	burning = inp.sprint and chai > (0.0 if burning else 0.06)
	if inp.talk:
		back_on_the_road()
	if (inp.interact or inp.fire_pressed) and item != NOTHING:
		use_item()


## Before the off nothing moves, but the gas is noted.
func _held_at_the_line(inp: PlayerInput) -> bool:
	if phase == GRID or phase == RACE and age() < go_t:
		if inp.throttle > 0.3:
			_pressed = age() if _pressed == 0.0 else _pressed
		else:
			_pressed = 0.0
		inp.throttle = 0.0
		inp.brake = 0.0
		inp.steer = 0.0
		inp.handbrake = true
		burning = false
		return true
	return false


## The gas pressed `early` seconds before the off.
func _launch(early: float) -> void:
	if early >= 0.0 and early < 0.75:
		_burst = 1.5
		shout("Perfect start!")
		ui("checkpoint")
	elif early >= 2.0:
		_choked = 1.1
		shout("Wheels spinning!", Color(1.0, 0.62, 0.25))


func use_item() -> void:
	var what := item
	item = NOTHING
	var v: Vehicle = world.player.in_vehicle
	if v == null:
		return
	match what:
		CHAI:
			_burst = 2.2
			ui("whoosh")
		KELA:
			ask(DROP, v.global_position + v.global_basis.z * (v.profile.box.z * 0.5 + 1.6))
			ui("ui_tap")
		HORN_OK:
			ask(HORN)
			world.combat._sfx("horn_air", v.global_position, 6.0)


# ------------------------------------------------------------------ everybody's vehicles

func _bodies() -> void:
	if course == null or phase == GATHER:
		return
	var delta := get_physics_process_delta_time()
	for i: int in players():
		var r := runs[i]
		if places[i].who > 0:
			if places[i].who != link.id:
				var f: NetPlayer = online.friends.get(places[i].who)
				if f != null and f.visible:
					var on := course.along(f.here(), r.s)
					if on.y < course.half_at(on.x) + LOST:
						r.s = on.x
			continue
		if not ruling():
			_follow_word(i)
		_show_car(i, r, delta)
	for i: int in _cars.keys():
		if not in_it(i) or places[i].who > 0:
			_cars[i].queue_free()
			_cars.erase(i)


func dressed() -> bool:
	return course != null and players().all(func(i: int) -> bool: return places[i].who > 0 or _cars.has(i))


func _show_car(i: int, r: Run, delta: float) -> void:
	var fr := course.at(r.s, r.lat)
	var at: Vector3 = fr[0]
	var near: bool = world._focus().distance_to(at) < 260.0
	if not _cars.has(i):
		if _dressed_f == Engine.get_physics_frames() or not near:
			return
		_dressed_f = Engine.get_physics_frames()
		var v := Vehicle.create(ride_of(i), i % 4)
		v.puppet = true
		v.transform = Transform3D(Basis.looking_at(fr[1], Vector3.UP), at + Vector3(0, 0.25, 0))
		world.add_child(v)
		v.name = "Racer_%d" % i
		v.occupied = true
		var h := Humanoid.create(0, outfit(i))
		h.set_state(RoadTraffic.driver_pose(ride_of(i)))
		v._shell.add_child(h)
		h.position = (v.spec.seat as Vector3) - Vector3(0, h.seat_height(), 0)
		v.set_meta("y", 0.0)
		v.set_meta("yaw", 0.0)
		v.reset_physics_interpolation()
		_cars[i] = v
	var v: Vehicle = _cars[i]
	v.visible = near
	if not near:
		v.global_position = at + Vector3(0, -40, 0)
		return
	var ahead := course.at(r.s + 2.0, r.lat)
	var fwd: Vector3 = fr[1]
	var was := v.global_position
	if was.distance_to(at) < 6.0 and r.v > 1.5 and v.has_meta("was"):
		# point the way it is really going, lane changes and all
		var went := at - (v.get_meta("was") as Vector3)
		went.y = 0.0
		if went.length() > 0.01:
			fwd = (fwd + went.normalized()).normalized()
	v.set_meta("was", at)
	if (Engine.get_physics_frames() + i) % 3 == 0:
		v.set_meta("y", Footing.height(get_world_3d().direct_space_state, Vector3(at.x, 0.1, at.z)))
	var y := lerpf(was.y - v.ride_height(), v.get_meta("y"), 0.35) if was.distance_to(at) < 6.0 else float(v.get_meta("y"))
	var spin := 0.0
	if age() < r.hit + HIT and r.hit > 0.0 and not v.is_two_wheeler():
		spin = smoothstep(0.0, 1.0, (age() - r.hit) / HIT) * TAU
	var yaw := lerp_angle(v.get_meta("yaw"), atan2(-fwd.x, -fwd.z), 0.4) if was.distance_to(at) < 6.0 else atan2(-fwd.x, -fwd.z)
	v.set_meta("yaw", yaw)
	var b := course.bend_at(r.s + 1.0)
	var tilt := clampf(-atan(r.v * r.v * b / 9.8), -0.6, 0.6) if v.is_two_wheeler() else 0.0
	var smooth := lerpf(v.lean, tilt, 0.2)
	v.follow(Transform3D(Basis(Vector3.UP, yaw + spin), Vector3(at.x, y + v.ride_height(), at.z)), (ahead[1] as Vector3) * r.v, clampf(b * 2.4, -0.5, 0.5), smooth, delta)
	v.input.throttle = clampf(r.v / 8.0, 0.0, 0.8)
	if was.distance_to(at) > 12.0:
		v.reset_physics_interpolation()


func add_obstacles(out: Array) -> void:
	for i: int in _cars:
		if _cars[i].visible:
			out.append({"pos": _cars[i].global_position, "vel": _cars[i].net_v, "radius": 1.2})


func _put_away() -> void:
	for i: int in _cars:
		_cars[i].queue_free()
	_cars = {}
	for n: Node in _gate_nodes + _crate_nodes + _peel_nodes:
		n.queue_free()
	_gate_nodes = []
	_crate_nodes = []
	_peel_nodes = []
	if _arrows != null:
		_arrows.queue_free()
		_arrows = null
	course = null


# ------------------------------------------------------------------ what stands on the road

func _show(_delta: float) -> void:
	if course == null or phase == GATHER:
		return
	var me := my_place()
	var s: float = runs[me].s if in_it(me) else course.along(world._focus(), _nearest_s()).x
	if not in_it(me) and world._focus().distance_to(course.at(s)[0]) > 200.0:
		return
	if _gate_nodes.is_empty():
		for k in 2:
			_gate_nodes.append(RaceProps.gate())
			world.add_child(_gate_nodes[k])
		for k in 6:
			_crate_nodes.append(RaceProps.dabba())
			world.add_child(_crate_nodes[k])
		for k in PEELS:
			_peel_nodes.append(RaceProps.peel())
			world.add_child(_peel_nodes[k])
		_arrows = RaceProps.arrows(9)
		world.add_child(_arrows)
	var next := 0
	while next < course.gates.size() and course.gates[next] < s:
		next += 1
	if in_it(me):
		next = gate
	for k in 2:
		var n: Node3D = _gate_nodes[k]
		n.visible = next + k < course.gates.size()
		if n.visible:
			var g: float = course.gates[next + k]
			var fr := course.at(g)
			n.global_transform = Transform3D(Basis.looking_at(fr[1], Vector3.UP), fr[0])
			var last := next + k == course.gates.size() - 1
			RaceProps.dress_gate(n, course.half_at(g) + 0.6, finish_text() if last else "%d" % (next + k + 1), k == 0)
	# the way, painted on the road ahead
	for k in 9:
		var at := (floorf(s / 12.0) + 1.0 + k) * 12.0
		var fr := course.at(at)
		var show := at < course.finish
		var size := 1.0 + clampf(absf(course.bend_at(at)) * 14.0, 0.0, 0.5)
		_arrows.multimesh.set_instance_transform(k, Transform3D(Basis.looking_at(fr[1], Vector3.UP).scaled(Vector3.ONE * (size if show else 0.001)), (fr[0] as Vector3) + Vector3(0, 0.12, 0)))
		_arrows.multimesh.set_instance_color(k, Color(0.25, 0.9, 0.85, clampf(1.0 - (at - s) / 120.0, 0.0, 0.8) * clampf((at - s) / 8.0, 0.0, 1.0)))
	var row := 0
	while row < course.crates.size() and course.crates[row] < s - 6.0:
		row += 1
	var spin := age() * 2.0
	for k in 6:
		var n: Node3D = _crate_nodes[k]
		var rw := row + k / 3
		n.visible = rw < course.crates.size() and course.crates[rw] - s < 130.0 and age() > _crates.get(rw * 3 + k % 3, 0.0)
		if n.visible:
			n.global_transform = Transform3D(Basis(Vector3.UP, spin), _crate_at(rw, k % 3) + Vector3(0, 0.55 + 0.12 * sin(spin + k), 0))
	for k in PEELS:
		_peel_nodes[k].visible = k < peels.size()
		if k < peels.size():
			_peel_nodes[k].global_position = Vector3((peels[k][1] as Vector3).x, 0.1, (peels[k][1] as Vector3).z)
	if in_it(me) and phase in [GRID, RACE]:
		if not started():
			world.hud.clear_toasts()
		_count_down()
		world.hud.route = course.ahead(s, 420.0)


func _nearest_s() -> float:
	var best := 0.0
	for i: int in players():
		best = maxf(best, runs[i].s)
	return best


func _count_down() -> void:
	var left := ceili(go_t - age())
	if phase == RACE and left != _beep and left >= 0 and left <= 3:
		_beep = left
		ui("dhol_tin" if left > 0 else "dhol_dha")
		if left == 0:
			shout("CHALO!")
	var me := my_place()
	var now := rank(me)
	if started() and now_playing(me) and _rank != 0 and now < _rank:
		ui("ui_hit_tick")
	_rank = now


# ------------------------------------------------------------------ on the line

func _say_more(w: NetPack.Writer) -> void:
	w.u8(course_no)
	for i in PLACES:
		w.u8(votes[i])
	w.u8(peels.size())
	for p: Array in peels:
		w.u8(p[0])
		w.pos(p[1])


func _hear_more(r: NetPack.Reader) -> void:
	var no := r.u8()
	var vs := PackedByteArray()
	for i in PLACES:
		vs.append(mini(r.u8(), how_many()))
	var list: Array = []
	for k in mini(r.u8(), PEELS):
		var n := r.u8()
		list.append([n, r.pos()])
	if r.bad:
		return
	course_no = no % how_many()
	votes = vs
	peels = list
	for p: Array in peels:                 # whoever takes over goes on counting from there
		_peel_no = maxi(_peel_no, p[0])


# ------------------------------------------------------------------ on the screen

func paint(h: Control, u: float) -> void:
	var hud := h as MatchHud
	var vs := hud.get_viewport_rect().size
	var me := my_place()
	if phase == GATHER:
		_paint_vote(hud, u)
		return
	if phase == result_phase():
		_paint_result(hud, u)
		return
	if course == null or not in_it(me):
		return
	if phase == GRID:
		hud.big(course.title.to_upper(), u, Color(0.98, 0.85, 0.45))
		hud.small(Vector2(vs.x * 0.5, vs.y * 0.44), "Waiting for everybody to line up", u)
	elif age() < go_t:
		hud.big(str(maxi(ceili(go_t - age()), 1)) if go_t - age() <= 3.0 else course.title.to_upper(), u * (1.4 if go_t - age() <= 3.0 else 1.0), Color(0.98, 0.85, 0.45))
		hud.small(Vector2(vs.x * 0.5, vs.y * 0.44), "Press the gas just before CHALO for a perfect start", u)
	_paint_lines(hud, u)
	_paint_order(hud, u, 190.0)
	var run := runs[me]
	var t := (run.fin if run.fin > 0.0 else age()) - go_t
	hud.board(u, "%s of %d      %s" % [nth(rank(me)), players().size(), clock(t)], "Gate %d of %d" % [mini(gate + 1, course.gates.size()), course.gates.size()], colour(me))
	if run.fin > 0.0:
		hud.small(Vector2(vs.x * 0.5, vs.y * 0.44), "You are in. The others have %d s" % maxi(0, ceili(PATIENCE - (age() - run.fin))), u)
		return
	_paint_chai(hud, u)
	if _lost_t > 0.4:
		hud.mid("Back to the road!", u, Color(1.0, 0.5, 0.3))
	hud.keys([["Shift", "Chai boost"], ["Space", "Drift fills it"], ["E", "Use: " + ITEMS[item] if item != NOTHING else "Pick up a dabba"], ["T", "Back on the road"]], u)


func _paint_chai(h: MatchHud, u: float) -> void:
	var vs := h.get_viewport_rect().size
	var r := Rect2(vs.x * 0.5 - 170 * u, vs.y - 92 * u, 340 * u, 16 * u)
	h.draw_rect(r.grow(3 * u), GameHud.INK)
	h.draw_rect(Rect2(r.position, Vector2(r.size.x * chai, r.size.y)), Color(1.0, 0.55, 0.2) if burning or _burst > 0.0 else Color(0.80, 0.52, 0.28))
	var tell := "Chai"
	if _burst > 0.0:
		tell = "Full speed!"
	elif _tow > 0.5:
		tell = "In their wind"
	elif world.chaos.drift.sliding:
		tell = "Sliding"
	h.centred(Vector2(vs.x * 0.5, r.position.y - 9 * u), tell, int(16 * u), GameHud.CREAM)
	if course.crates.is_empty():
		return
	# what I hold
	var c := Vector2(vs.x * 0.5 + 214 * u, vs.y - 84 * u)
	h.draw_circle(c, 30 * u, GameHud.INK)
	h.draw_arc(c, 30 * u, 0, TAU, 32, Color(0.98, 0.85, 0.45) if item != NOTHING else Color(GameHud.CREAM, 0.3), 3 * u)
	match item:
		CHAI:
			h.draw_colored_polygon(PackedVector2Array([c + Vector2(-10, -13) * u, c + Vector2(10, -13) * u, c + Vector2(7, 14) * u, c + Vector2(-7, 14) * u]), Color(0.80, 0.52, 0.28))
			h.draw_line(c + Vector2(-10, -13) * u, c + Vector2(10, -13) * u, GameHud.CREAM, 2 * u)
		KELA:
			h.draw_arc(c + Vector2(0, -8) * u, 15 * u, 0.4, PI - 0.4, 16, Color(0.98, 0.82, 0.2), 8 * u)
		HORN_OK:
			h.draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -4) * u, c + Vector2(-4, -4) * u, c + Vector2(12, -14) * u, c + Vector2(12, 14) * u, c + Vector2(-4, 4) * u, c + Vector2(-13, 4) * u]), Color(1.0, 0.55, 0.2))


func _paint_vote(h: MatchHud, u: float) -> void:
	var vs := h.get_viewport_rect().size
	h.big(title.to_upper(), u, Color(0.98, 0.85, 0.45))
	var w := 620 * u
	var x := vs.x * 0.5 - w * 0.5
	var y := vs.y * 0.41
	for k in how_many():
		var c: Dictionary = course_list()[k]
		var r := Rect2(x, y + k * 44 * u, w, 40 * u)
		var on := votes[my_place()] == k + 1
		h.draw_rect(r, Color(GameHud.INK, 0.92 if on else 0.7))
		h.draw_rect(Rect2(r.position, Vector2((8 if on else 4) * u, r.size.y)), GameHud.TEAL)
		h._text(r.position + Vector2(20, 27) * u, "%d" % (k + 1), int(20 * u), Color(0.98, 0.85, 0.45))
		h._text(r.position + Vector2(48, 27) * u, c.title, int(20 * u), GameHud.CREAM)
		h._text(r.position + Vector2(262, 26) * u, c.what, int(15 * u), Color(GameHud.CREAM, 0.7))
		var n := 0
		for i in PLACES:
			if places[i].who > 0 and votes[i] == k + 1:
				h.draw_circle(r.position + Vector2(604 - n * 17, 20) * u, 6 * u, colour(i))
				n += 1
	h.small(Vector2(vs.x * 0.5, y + (how_many() * 44 + 26) * u), "%d of 8 here. Starting in %d" % [humans().size(), ceili(games.until_start(self))], u)
	h.keys([["1 to %d" % how_many(), "Vote for a course"], ["E", "Start now"]], u)
