class_name Baraat
extends CityRace
## A wedding procession in a hurry, everybody on one side. One friend drives a
## pickup with the groom and a five-tier cake on the back; the rest ride ahead
## on motorbikes and clear the way: horn for the cows, straight through the
## barricades, sweets for the relatives who dance in the road, and the horn
## again when crows come down on the cake. There by the lucky hour, with as much
## of the cake as possible.
##
## The driver's computer works out the cake; road blocks stand in the same
## places everywhere, so only who cleared which goes on the line.

enum { CLEAR = 20, LOST_TIER, WOBBLE, SHOO }      ## ops, after CityRace's
enum { COWS, BARRIER, DANCERS }
const TIERS := 5
const TOP := 14.0                  ## m/s of the pickup with a cake on it
const EVERY := 150.0               ## m from one road block to the next
const HONK := 0.8                  ## s of horn before cows go
const HONK_R := 12.0               ## m
const LADOOS := 3
const LADOO_R := 12.0
const WAIT_MOST := 9.0             ## s the pickup stands there before they move by themselves
const RAID := 9.0                  ## s from the first crow to a tier gone
const SHOO_R := 16.0
const AHEAD := 105.0               ## m computer escorts ride ahead, so that there is something to see
const PER_M := 8.0                 ## m/s that is just in time
# the cake: a spring
const OMEGA := 4.0
const DAMP := 0.25
const PULL := 0.45                 ## rad/s2 for every m/s2
const FALLS := 0.42                ## rad
const GRACE := 1.5                 ## s after a tier fell

var driver := -1                   ## place
var tiers := TIERS
var cleared := PackedByteArray()   ## for each block: 0 it stands, 1 + place, 100 by itself
var tilt := Vector2.ZERO           ## of the cake, right and back
var crow_t := 0.0                  ## when the crows came, 0: none
var _drove := -1                   ## the umpire's: who drove last
var _next_raid := 0.0
var _save_at := 0.0                ## when a computer escort will shoo them, 0: none will
var _stood := 0.0
var _cart_v := 0.0                 ## m/s of the pickup along the road
var _cart_s := 0.0
var _driver_was := -1
var _sway := Vector2.ZERO
var _v_was := Vector3.INF
var _fell_t := -9.0
var fell_by := Vector2.ZERO        ## what the pickup did when the last tier went, for the bots
var _wob_t := 0.0
var _honked := 0.0
var _thrown := 0
var _throw_t := 0.0
var _shooed := 0.0
var _asked := {}                   ## blocks I have told the umpire about
var _raid_was := 0.0
var _tiers_was := TIERS
var _done_was := 0
var _cake: Node3D
var _cake_on: Vehicle
var _groom: Humanoid
var _through := {}                 ## ids of the bikes my pickup does not bump into
var _wall: StaticBody3D            ## only in front of the pickup
var _wall_no := -1
var _nodes := {}                   ## block -> Node3D
var _gone_at := {}                 ## block -> when I first saw it cleared
var _folk: Array[Humanoid] = []
var _flock: Node3D
var _fx: PartyFx
var _paper: CPUParticles3D
var _tune: AudioStreamPlayer


func set_up(g: Node, what: int, at: Transform3D, ball_r: float, ball_mat: Material) -> void:
	super(g, what, at, ball_r, ball_mat)
	title = "Baraat Express"
	on_the_way = "The band is tuning up"
	home = Vector3(RaceCourse.BARAAT[0].via[0][0], 0, RaceCourse.BARAAT[0].via[0][1])


func _begin() -> void:
	super()
	driver = -1
	tiers = TIERS
	cleared = PackedByteArray()
	tilt = Vector2.ZERO
	crow_t = 0.0


func crew() -> int: return 4
func course_of(no: int) -> RaceCourse: return RaceCourse.get_course(no, RaceCourse.BARAAT)
func course_list() -> Array: return RaceCourse.BARAAT
func ride_of(i: int) -> String: return "bail_pickup" if i == driver else "motorbike"
func finish_text() -> String: return "SHAADI"
func at_most() -> float: return limit() * 2.0


## The pickup last, the escort in front of it.
func grid_no(i: int) -> int:
	var on_bikes := players().filter(func(k: int) -> bool: return k != driver)
	return on_bikes.size() / 2 * 2 + 2 if i == driver else on_bikes.find(i)


## s from the off to the lucky hour.
func limit() -> float:
	return (course.finish if course != null else 1500.0) / PER_M + 15.0


# ------------------------------------------------------------------ the road blocks

## [[s, what]]: the same on every computer.
static func blocks_of(c: RaceCourse) -> Array:
	var out: Array = []
	var s := RaceCourse.START + 95.0
	var k := c.title.length()
	while s < c.finish - 70.0:
		var best := s
		for o: float in [-20.0, -10.0, 10.0, 20.0]:     # where one sees them coming
			if absf(c.bend_at(s + o)) + absf(c.bend_at(s + o - 18.0)) < absf(c.bend_at(best)) + absf(c.bend_at(best - 18.0)) - 0.01:
				best = s + o
		out.append([best, k % 3])
		k += 1
		s += EVERY
	return out


var _blocks: Array = []
var _blocks_for := ""


func blocks() -> Array:
	if course != null and _blocks_for != course.title:
		_blocks = blocks_of(course)
		_blocks_for = course.title
	return _blocks


func is_clear(k: int) -> bool:
	return k < cleared.size() and cleared[k] != 0


## The first block from s on that still stands, -1 if the road is free.
func next_block(s: float) -> int:
	var b := blocks()
	for k in b.size():
		if not is_clear(k) and b[k][0] > s:
			return k
	return -1


func _clear_block(k: int, by: int) -> void:
	if k >= 0 and k < cleared.size() and cleared[k] == 0:
		cleared[k] = 100 if by < 0 else by + 1


func helped(i: int) -> int:
	return cleared.count(i + 1)


# ------------------------------------------------------------------ the cake

## [tilt, how fast it changes] a moment later: `acc` is the pickup's, to the
## right and to the back. The cake leans the other way.
static func swing(at: Vector2, speed: Vector2, acc: Vector2, delta: float) -> Array:
	var v := speed + (-acc * PULL - at * OMEGA * OMEGA - speed * 2.0 * DAMP * OMEGA) * delta
	return [at + v * delta, v]


static func stars(arrived: bool, in_time: bool, left: int) -> int:
	if not arrived:
		return 0
	return 1 + int(in_time) + int(left >= TIERS - 1)


func in_time() -> bool:
	return driver >= 0 and runs[driver].fin > 0.0 and runs[driver].fin <= go_t + limit()


func arrived() -> bool:
	return driver >= 0 and runs[driver].fin > 0.0 and runs[driver].fin < go_t + at_most()


# ------------------------------------------------------------------ the umpire

func _pick_field() -> void:
	super()
	var people := range(PLACES).filter(func(i: int) -> bool: return places[i].who > 0)
	driver = people[0]
	for i: int in people:                # the next one after whoever drove last
		if i > _drove:
			driver = i
			break
	_drove = driver
	tiers = TIERS
	cleared = PackedByteArray()
	cleared.resize(blocks_of(course_of(course_no)).size())
	crow_t = 0.0
	_next_raid = 0.0
	_stood = 0.0


func _let_go(id: int) -> void:
	var i := place_of(id)
	var was := driver
	super(id)
	if i < 0 or i != was or phase == GATHER or phase >= result_phase():
		return
	for k: int in players():             # somebody else climbs in where it stands
		if places[k].who > 0:
			driver = k
			_drove = k
			runs[k].s = runs[i].s
			break


func _told(i: int, op: int, a: Vector3, b: Vector3, t: float, n: int) -> void:
	match op:
		CLEAR:
			if phase == RACE:
				_clear_block(n, i)
		LOST_TIER:
			if phase == RACE and i == driver:
				tiers = mini(tiers, n)
		WOBBLE:
			if i == driver:
				tilt = Vector2(a.x, a.z)
		SHOO:
			if phase == RACE and i != driver:
				crow_t = 0.0
		DROP, HORN, SLIPPED: pass
		DONE:
			if i == driver:
				super(i, op, a, b, t, n)
		_: super(i, op, a, b, t, n)


func _run_it(delta: float) -> void:
	super(delta)
	if phase != RACE or driver < 0 or age() < go_t:
		return
	var s := runs[driver].s
	_cart_v = lerpf(_cart_v, clampf((s - _cart_s) / maxf(delta, 0.001), 0.0, 25.0), 0.08)
	_cart_s = s
	# whoever blocks the road for long enough gets bored
	var k := next_block(s)
	_stood = _stood + delta if k >= 0 and blocks()[k][0] - s < 16.0 else 0.0
	if _stood > WAIT_MOST:
		_clear_block(k, -1)
	# crows
	if _next_raid == 0.0:
		_next_raid = go_t + _rng.randf_range(20.0, 28.0)
	if crow_t > 0.0:
		if _save_at > 0.0 and age() > _save_at:
			crow_t = 0.0
		elif age() > crow_t + RAID:
			crow_t = 0.0
			tiers = maxi(tiers - 1, 0)
	elif age() > _next_raid and tiers > 0 and runs[driver].fin == 0.0 and s < course.finish - 60.0:
		_next_raid = age() + _rng.randf_range(27.0, 38.0)
		crow_t = age()
		var alone := _escorts(true).is_empty()
		var luck := 0.75 if alone else 0.25
		_save_at = age() + _rng.randf_range(3.5, 6.0) if not _escorts(false).is_empty() and _rng.randf() < luck else 0.0


## Those on motorbikes: friends, or computer players.
func _escorts(friends: bool) -> Array:
	return players().filter(func(i: int) -> bool: return i != driver and (places[i].who > 0) == friends)


func _all_done(_patience: float) -> bool:
	if driver < 0 or not in_it(driver) or places[driver].who == 0:
		return true
	return runs[driver].fin > 0.0 and age() > runs[driver].fin + 3.0 or age() > go_t + at_most()


## A computer escort: ahead to a block that nobody is at, clear it, wait there
## for the pickup to come up, on to the next. Cows it leaves to the friends:
## the driver has a horn too.
func _drive(i: int, delta: float) -> void:
	var r := runs[i]
	if r.mind.is_empty():
		r.mind = {"lane": r.lat, "busy": 0.0}
	if age() < go_t or driver < 0:
		return
	var p := VehicleProfile.for_kind("motorbike")
	var cart := runs[driver].s
	var no := _escorts(false).find(i)
	var jobs: Array = []
	var b := blocks()
	for k in b.size():
		if not is_clear(k) and b[k][1] != COWS and b[k][0] > r.s - 2.0 and b[k][0] < cart + AHEAD:
			jobs.append(k)
	var to := cart + 16.0 + 9.0 * no
	var cows := next_block(r.s - 1.0)
	if cows >= 0 and b[cows][1] == COWS:      # nor does it ride through them
		to = minf(to, b[cows][0] - 4.0)
		jobs = jobs.filter(func(k: int) -> bool: return k < cows)
	if not jobs.is_empty():
		var k: int = jobs[no % jobs.size()]
		to = b[k][0] - 5.0 - 2.5 * no
		if b[k][1] == BARRIER:                # that one it rides through
			to = b[k][0] + 6.0
			if r.s > b[k][0] - 1.0:
				_clear_block(k, i)
		elif to - r.s < 3.0:
			r.mind.busy += delta
			var near_friend := _escorts(true).any(func(f: int) -> bool: return absf(runs[f].s - b[k][0]) < 70.0)
			if r.mind.busy > (6.5 if near_friend else 2.6):
				_clear_block(k, i)
				r.mind.busy = 0.0
	if runs[driver].fin > 0.0:
		to = course.length - 6.0 - 4.0 * no
	to = minf(to, course.length - 4.0)
	var want := sqrt(2.0 * 4.0 * maxf(to - r.s, 0.0))
	if jobs.is_empty() and runs[driver].fin == 0.0:      # just ahead of the pickup, as fast as it goes
		want = maxf(_cart_v + (to - r.s) * 0.6, 0.0)
		if cows >= 0 and b[cows][1] == COWS:
			want = minf(want, sqrt(2.0 * 4.0 * maxf(b[cows][0] - 4.0 - r.s, 0.0)))
	want = minf(want, minf(p.top_speed * 0.72, course.pace(r.s, p.grip_cap * 0.55, p.brake * 0.45)))
	var half := maxf(course.half_at(r.s) - 1.2, 0.8)
	var side := clampf((no % 3 - 1) * half * 0.6, -half, half)
	if r.s - cart < 30.0:                     # out of its way
		side = half if no % 2 == 0 else -half
	if (Engine.get_physics_frames() + i) % 5 == 0:
		r.mind.go = _way_round(i, side, half) if r.v > 1.0 else r.lat
	r.lat = move_toward(r.lat, clampf(r.mind.get("go", r.lat), -half - 0.8, half + 0.8), clampf(r.v * 0.22, 0.0, 3.2) * delta)
	if r.mind.get("stop", false):
		want = minf(want, 4.0)
	r.v = move_toward(r.v, want, (p.accel if want > r.v else p.brake * 0.8) * delta)
	r.s = minf(r.s + r.v * delta, course.length - 1.0)


# ------------------------------------------------------------------ me

func _new_phase(was: int) -> void:
	super(was)
	if phase == GRID:
		_driver_was = driver
		_raid_was = 0.0
		_tiers_was = TIERS
		_done_was = 0
		_asked = {}
		_gone_at = {}
	if phase == result_phase() and course != null and my_place() >= 0 and arrived():
		_throw_paper()


func _line_me_up(me: int) -> void:
	super(me)
	online.cheats.off = "Not at a wedding."


func _give_vehicle(at: Vector3, fwd: Vector3) -> void:
	super(at, fwd)
	_through = {}
	_v_was = Vector3.INF
	_sway = Vector2.ZERO
	if my_place() == driver:
		tilt = Vector2.ZERO
		_mine.spec.top_speed = TOP
		_was_top = TOP
		_mine.set_meta("cam", "cake")


func _left() -> void:
	_no_wall()
	if _was_in >= 0:
		_strip()
	super()


func back_on_the_road() -> void:
	var me := my_place()
	if me != driver and driver >= 0 and absf(runs[me].s - runs[driver].s) > 40.0:
		runs[me].s = minf(runs[driver].s + 20.0, course.finish - 10.0)      # beside the pickup, whichever side of it I was
	_v_was = Vector3.INF
	_sway = Vector2.ZERO
	if me == driver:
		tilt = Vector2.ZERO
	super()


func _put_me(me: int, delta: float) -> void:
	if phase in [GRID, RACE] and course != null and in_it(me) and driver != _driver_was:
		_driver_was = driver
		if me == driver:                       # whoever drove has left
			shout("You drive now!")
			if world.player.in_vehicle:
				world.player.exit_vehicle()
			var g := free_near(runs[me].s)
			world._teleport((g[0] as Vector3) + Vector3(0, 0.1, 0), false)
			_give_vehicle(g[0], g[1])
			world.cam.yaw = atan2(-(g[1] as Vector3).x, -(g[1] as Vector3).z)
			world.cam.snap()
	super(me, delta)


func _on_course(me: int, v: Vehicle, delta: float) -> void:
	if (Engine.get_physics_frames() + me) % 60 == 0:
		VehicleDamage.clean(v.body_mesh)
	if me != driver:
		chai = minf(chai + 0.05 * delta, 1.0)
		_meter(me, v, delta)
		_escort(me, v, delta)
		return
	_carry(v, delta)
	_drive_up(me, v, delta)
	if runs[me].s >= course.finish:
		runs[me].fin = age()
		_no_wall()
		ask(DONE, Vector3.ZERO, Vector3.ZERO, age())
		shout("The groom is here!")
		ui("sting_mission_pass")


## Forgotten again when the bike goes: the engine complains about a freed one at every look.
func _let_through(v: Vehicle, bike: Vehicle) -> void:
	var id := bike.get_instance_id()
	_through[id] = true
	v.add_collision_exception_with(bike)
	bike.tree_exiting.connect(func() -> void:
		_through.erase(id)
		if is_instance_valid(_mine):
			_mine.remove_collision_exception_with(bike), CONNECT_ONE_SHOT)


## The cake on the back of my pickup. The escort never knocks it down.
func _carry(v: Vehicle, delta: float) -> void:
	for i: int in players():
		var bike: Vehicle = _cars.get(i)
		if places[i].who > 0 and i != driver:
			var f: NetPlayer = online.friends.get(places[i].who)
			bike = f.ride if f != null else null
		if is_instance_valid(bike) and not _through.has(bike.get_instance_id()):
			_let_through(v, bike)
	var now := v.linear_velocity
	if _v_was == Vector3.INF or delta <= 0.0:
		_v_was = now
		return
	var dv := v.global_basis.inverse() * (now - _v_was)
	_v_was = now
	var acc := Vector2(dv.x, dv.z) / delta
	if v.global_basis.y.y < 0.7:                    # on its side
		acc.x += 12.0
	var next := swing(tilt, _sway, acc, delta)
	tilt = (next[0] as Vector2).limit_length(0.6)
	_sway = next[1]
	if tilt.length() > FALLS and tiers > 0 and age() > _fell_t + GRACE:
		_fell_t = age()
		fell_by = acc
		_sway *= 0.3
		tilt *= 0.5
		if ruling():
			tiers -= 1
		else:
			tiers -= 1
			ask(LOST_TIER, Vector3.ZERO, Vector3.ZERO, 0.0, tiers)
	_wob_t -= delta
	if _wob_t <= 0.0 and not ruling():
		_wob_t = 0.15
		ask(WOBBLE, Vector3(tilt.x, 0, tilt.y))


## What the pickup meets.
func _drive_up(me: int, v: Vehicle, delta: float) -> void:
	var s := runs[me].s
	var k := next_block(s - 3.0)
	while k >= 0 and _asked.has(k):                 # gone, only nobody has told me yet
		k = _next_after(k)
	if k < 0 or blocks()[k][0] - s > 60.0:
		_no_wall()
		return
	var gap: float = blocks()[k][0] - s
	if gap < 10.0:
		_lost_t = 0.0                                # standing there is all right
	if blocks()[k][1] == BARRIER:
		_no_wall()
		if gap < 3.2:
			var sp := v.linear_velocity.length()
			v.linear_velocity *= 0.55
			_sway.y += minf(sp * 0.17, 1.9)
			_v_was = v.linear_velocity
			world.combat._sfx("crash_light", v.global_position)
			_mine_clear(k)
		return
	_put_wall(k)
	if blocks()[k][1] == COWS:
		_honk_at(k, gap, v, delta)


func _next_after(k: int) -> int:
	for q in range(k + 1, blocks().size()):
		if not is_clear(q):
			return q
	return -1


func _mine_clear(k: int) -> void:
	if _asked.has(k) and age() < _asked[k] + 1.5:
		return
	_asked[k] = age()
	_honked = 0.0
	_thrown = 0
	ask(CLEAR, Vector3.ZERO, Vector3.ZERO, 0.0, k)


func _honk_at(k: int, gap: float, v: Vehicle, delta: float) -> void:
	if absf(gap) < HONK_R and v.input.horn:
		_honked += delta
		if _honked > HONK:
			_mine_clear(k)
	else:
		_honked = maxf(_honked - delta * 0.5, 0.0)


func _escort(me: int, v: Vehicle, delta: float) -> void:
	_throw_t -= delta
	var k := _my_block(me)
	if k >= 0:
		var gap: float = blocks()[k][0] - runs[me].s
		if absf(gap) < 9.0:
			_lost_t = 0.0
		match blocks()[k][1]:
			COWS: _honk_at(k, gap, v, delta)
			BARRIER:
				if absf(gap) < 1.6:
					world.combat._sfx("crash_light", v.global_position)
					world.cam.bump(3.0)
					_mine_clear(k)
	# crows
	if crow_t > 0.0 and v.input.horn and v.global_position.distance_to(racer_at(driver)) < SHOO_R:
		_shooed += delta
		if _shooed > 0.35:
			_shooed = -1.0
			ask(SHOO)
			shout("Crows gone!")
	elif not v.input.horn:
		_shooed = 0.0


## The block I am at, from either side of it.
func _my_block(me: int) -> int:
	var best := -1
	var least := 60.0
	for k in blocks().size():
		var d: float = absf(blocks()[k][0] - runs[me].s)
		if not is_clear(k) and not _asked.has(k) and d < least:
			least = d
			best = k
	return best


func _play(_delta: float, inp: PlayerInput) -> void:
	var me := my_place()
	if driver >= 0 and runs[driver].fin > 0.0 and phase >= RACE:      # everybody stops at the wedding
		inp.throttle = 0.0
		inp.brake = 0.7 if world.player.in_vehicle != null and world.player.in_vehicle.speed() > 0.5 else 0.0
	if phase == result_phase():
		if inp.interact:
			ask(START)
		return
	if not in_it(me) or _held_at_the_line(inp):
		return
	if phase != RACE or not now_playing(me):
		return
	if inp.talk:
		back_on_the_road()
	if me == driver:
		return
	burning = inp.sprint and chai > (0.0 if burning else 0.06)
	if inp.interact or inp.fire_pressed:
		_throw(me)


func _throw(me: int) -> void:
	var k := _my_block(me)
	if k < 0 or blocks()[k][1] != DANCERS or absf(blocks()[k][0] - runs[me].s) > LADOO_R or _throw_t > 0.0:
		return
	_throw_t = 0.3
	_thrown += 1
	ui("coins")
	world.combat._sfx("whoosh", world._focus())
	if _fx != null:
		_fx.splash(course.at(blocks()[k][0], _rng.randf_range(-2.0, 2.0))[0] + Vector3(0, 1.7, 0), Color(0.98, 0.72, 0.2), 0.5)
	if _thrown >= LADOOS:
		_mine_clear(k)


## Nothing gets past while a block stands, as far as my pickup is concerned.
func _put_wall(k: int) -> void:
	if _wall_no == k:
		return
	_no_wall()
	_wall_no = k
	var s: float = blocks()[k][0]
	_wall = StaticBody3D.new()
	_wall.collision_layer = 32
	_wall.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(course.half_at(s) * 2.0 + 9.0, 3.0, 1.0)
	cs.shape = box
	_wall.add_child(cs)
	world.add_child(_wall)
	var fr := course.at(s - 1.6)
	_wall.global_transform = Transform3D(Basis.looking_at(fr[1], Vector3.UP), (fr[0] as Vector3) + Vector3(0, 1.5, 0))


func _no_wall() -> void:
	_wall_no = -1
	if is_instance_valid(_wall):
		_wall.queue_free()
	_wall = null


# ------------------------------------------------------------------ what is to be seen

## The pickup with the cake, whoever drives it; null while it is not here.
func cart() -> Vehicle:
	if driver < 0:
		return null
	if places[driver].who == link.id:
		return _mine if is_instance_valid(_mine) else null
	var f: NetPlayer = online.friends.get(places[driver].who)
	return f.ride if f != null and is_instance_valid(f.ride) and f.ride.kind == "bail_pickup" else null


func add_obstacles(out: Array) -> void:
	super(out)
	if phase != RACE or course == null:
		return
	for k: int in _nodes:
		if not is_clear(k):
			out.append({"pos": course.at(blocks()[k][0])[0], "vel": Vector3.ZERO, "radius": 2.0})


func _strip() -> void:
	if is_instance_valid(_cake):
		_cake.queue_free()
	if is_instance_valid(_groom):
		_groom.queue_free()
	if is_instance_valid(_cake_on):
		_cake_on.remove_meta("cam")
	_cake = null
	_groom = null
	_cake_on = null


func _put_away() -> void:
	super()
	_strip()
	_no_wall()
	for k: int in _nodes:
		_nodes[k].queue_free()
	_nodes = {}
	_gone_at = {}
	for h in _folk:
		h.queue_free()
	_folk = []
	if _flock != null:
		_flock.queue_free()
		_flock = null
	if _tune != null:
		PartyFx.music(_tune, false, "", 0.0)


func dressed() -> bool:
	return super() and (cart() == null or _cake_on != null)


func _show(delta: float) -> void:
	super(delta)
	if course == null or phase == GATHER:
		return
	var here: Vector3 = world._focus()
	if my_place() < 0 and here.distance_to(course.at(_nearest_s())[0]) > 200.0:
		return
	if _fx == null:
		_fx = PartyFx.new()
		world.add_child(_fx)
		_paper = AutoGround.confetti()
		world.add_child(_paper)
		_tune = AudioStreamPlayer.new()
		add_child(_tune)
	PartyFx.music(_tune, my_place() >= 0, "loop_festival", -13.0)
	_show_cake(delta)
	_show_blocks(here, delta)
	_show_crows()
	_tell()


func _show_cake(delta: float) -> void:
	var v := cart()
	if v == null:
		_strip()
		return
	if _cake_on != v or not is_instance_valid(_cake):
		_strip()
		_cake_on = v
		_cake = BaraatProps.cake()
		v._shell.add_child(_cake)
		v.set_meta("cam", "cake")        # for a friend riding along as well: over the groom, not into his legs
		_cake.position = BaraatProps.BED
		_groom = Humanoid.create(0, Humanoid.outfit(Color(0.62, 0.42, 0.30), Color(0.95, 0.88, 0.70), Color(0.95, 0.88, 0.70)))
		_groom.set_state("wave")
		v._shell.add_child(_groom)
		_groom.position = BaraatProps.BED + Vector3(0, 0.02, -1.28)
		var hat := PartyFx.part(_groom, PartyFx.cylinder(0.15, 0.16, 0.17), Color(0.80, 0.14, 0.22), Vector3(0, 1.77, 0.0))
		hat.name = "Pagdi"
		PartyFx.part(hat, PartyFx.ball(0.05), Color(0.98, 0.80, 0.20), Vector3(0, 0.05, -0.16))
	var want := tilt
	var is_mine := places[driver].who == link.id
	var shown: Vector2 = want if is_mine else (_cake.get_meta("tilt", Vector2.ZERO) as Vector2).lerp(want, 1.0 - exp(-10.0 * delta))
	_cake.set_meta("tilt", shown)
	BaraatProps.bend(_cake, tiers, shown)
	if tiers < _tiers_was:
		_tiers_was = tiers
		_fx.splash(_cake.global_transform * Vector3(0, BaraatProps.TIER_H * tiers + 0.2, 0), BaraatProps.ICING[clampi(tiers, 0, 4)], 0.9)
		world.combat._sfx("splash_small", v.global_position, 3.0)
		shout("%s gone!" % ("A tier is" if tiers > 0 else "The whole cake is"), Color(1.0, 0.55, 0.45))


func _show_blocks(here: Vector3, delta: float) -> void:
	var b := blocks()
	for k in b.size():
		var fr := course.at(b[k][0])
		var near: bool = here.distance_to(fr[0]) < 130.0
		if not _nodes.has(k):
			if near and not is_clear(k):
				_nodes[k] = _build(k, fr)
			continue
		var n: Node3D = _nodes[k]
		if not near and is_clear(k):
			if b[k][1] == DANCERS:
				for h in _folk:
					h.visible = false
			n.queue_free()
			_nodes.erase(k)
			continue
		if is_clear(k) and not _gone_at.has(k):
			_gone_at[k] = age()
			(n.get_node("Solid") as StaticBody3D).process_mode = Node.PROCESS_MODE_DISABLED
		_move(n, k, age() - _gone_at[k] if _gone_at.has(k) else -1.0, delta)
	if phase == result_phase() or driver >= 0 and course.finish - runs[driver].s < 90.0:
		_at_the_door()


func _build(k: int, fr: Array) -> Node3D:
	var n := Node3D.new()
	world.add_child(n)
	n.global_transform = Transform3D(Basis.looking_at(fr[1], Vector3.UP), fr[0])
	var half := course.half_at(blocks()[k][0])
	var solid := StaticBody3D.new()
	solid.name = "Solid"
	solid.collision_layer = 1
	solid.collision_mask = 0
	match blocks()[k][1]:
		COWS:
			var many := clampi(int(half / 1.35), 2, 4)
			for i in many:
				var c := BaraatProps.cow(k + i)
				c.name = "c%d" % i
				c.position = Vector3(lerpf(-half, half, (i + 0.5) / many), 0, 0.7 * sin(i * 2.1 + k))
				c.rotation.y = PI * 0.5 * (1.0 if (i + k) % 2 == 0 else -1.0) + 0.35 * sin(i * 3.0)
				n.add_child(c)
				_box(solid, c.position + Vector3(0, 0.8, 0), Vector3(2.0, 1.6, 0.7))
		BARRIER:
			var many := maxi(2, int(half * 2.0 / 1.8))
			for i in many:
				var c := BaraatProps.barrier()
				c.name = "c%d" % i
				c.position = Vector3(lerpf(-half, half, (i + 0.5) / many), 0, 0.15 * sin(i * 2.0))
				n.add_child(c)
		DANCERS:
			for i in 5:
				_box(solid, Vector3(lerpf(-half, half, (i + 0.5) / 5.0), 0.9, 0.0), Vector3(0.5, 1.8, 0.5))
	n.add_child(solid)
	return n


static func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = at
	body.add_child(cs)


## `since` it was cleared, -1 while it stands.
func _move(n: Node3D, k: int, since: float, delta: float) -> void:
	var half := course.half_at(blocks()[k][0])
	match blocks()[k][1]:
		COWS:
			for c: Node in n.get_children():
				if not c is MeshInstance3D:
					continue
				var m := c as MeshInstance3D
				if since < 0.0:
					m.rotation.x = 0.02 * sin(age() * 1.3 + m.position.x)
					continue
				var side := 1.0 if m.position.x > 0.0 else -1.0
				var to := side * (half + 1.3)
				m.rotation.y = lerp_angle(m.rotation.y, -side * PI * 0.5, 1.0 - exp(-5.0 * delta))
				if absf(m.position.x) < absf(to):
					m.position.x = move_toward(m.position.x, to, 3.4 * delta)
					m.position.y = 0.05 * absf(sin(age() * 11.0))
		BARRIER:
			if since < 0.0 or since > 2.0:
				return
			for i in n.get_child_count():
				var c := n.get_child(i) as Node3D
				if c is MeshInstance3D:
					var h := i * 1.7 + k
					c.position += Vector3(sin(h) * 3.0, 0, -5.0 - 2.0 * sin(h * 2.0)) * delta * clampf(1.6 - since, 0.0, 1.0)
					c.position.y = maxf(0.05, (4.2 + sin(h)) * since - 5.0 * since * since)
					c.rotation = Vector3(-minf(since * 5.0, PI * 0.5), sin(h) * since, 0)
		DANCERS:
			_hire()
			for i in _folk.size():
				var x := lerpf(-half, half, (i + 0.5) / 5.0)
				if since >= 0.0:
					x = lerpf(x, (1.0 if i % 2 == 0 else -1.0) * (half + 0.9 + 0.3 * i), smoothstep(0.0, 1.4, since))
				var h := _folk[i]
				h.visible = true
				h.global_position = n.global_transform * Vector3(x, 0, 0.5 * sin(i * 2.0) + (i / 2) * 0.9 * clampf(since, 0.0, 1.0))
				h.rotation.y = n.global_rotation.y + sin(age() * 0.9 + i) * 0.8 + (PI if since < 0.0 else 0.0)
				_dance(h, i)


## The relatives, one a frame.
func _hire() -> void:
	if _folk.size() < 5 and _dressed_f != Engine.get_physics_frames():
		_dressed_f = Engine.get_physics_frames()
		var h := Humanoid.create(_folk.size() * 3 + 1)
		world.add_child(h)
		h.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_folk.append(h)


func _dance(h: Humanoid, i: int) -> void:
	var beat := age() * 2.2 + i * 0.37
	h.skeleton.position.y = absf(sin(beat * PI)) * 0.14
	h.acting().pose = "dance_a" if int(beat) % 2 == 0 else "dance_b"


## Everybody waits for the groom at the end of the road.
func _at_the_door() -> void:
	_hire()
	for i in _folk.size():
		var side := 1.0 if i % 2 == 0 else -1.0
		var fr := course.at(course.finish + 3.0 + i * 1.6)
		var out := Vector3((fr[1] as Vector3).z, 0, -(fr[1] as Vector3).x)
		var h := _folk[i]
		h.visible = true
		h.global_position = (fr[0] as Vector3) + out * side * (course.half_at(course.finish) + 0.2)
		h.rotation.y = atan2(-out.x * side, -out.z * side) + PI + sin(age() + i) * 0.4
		_dance(h, i)


func _throw_paper() -> void:
	if _paper != null:
		_paper.global_position = (course.at(course.finish)[0] as Vector3) + Vector3(0, 2.5, 0)
		_paper.restart()


func _show_crows() -> void:
	var v := cart()
	if crow_t > 0.0 and v != null and age() > crow_t:
		if _flock == null:
			_flock = Cheats.flock()
			world.add_child(_flock)
		_flock.visible = true
		var in_reach := smoothstep(0.0, 2.0, age() - crow_t)
		_flock.global_position = v._shell.global_transform * BaraatProps.BED + Vector3(0, lerpf(9.0, -0.8, in_reach), 0)
		Cheats.flap(_flock, age() - crow_t)
		if int(age() * 1.8) != int((age() - get_process_delta_time()) * 1.8):
			world.combat._sfx("crow_%d" % (1 + randi() % 4), _flock.global_position, 3.0)
	elif _flock != null:
		_flock.visible = false


## Words for what has just happened.
func _tell() -> void:
	if my_place() < 0 or phase != RACE:
		return
	if crow_t > _raid_was:
		_raid_was = crow_t
		shout("Crows on the cake!", Color(1.0, 0.62, 0.25))
	var n := cleared.size() - cleared.count(0)
	if n > _done_was:
		_done_was = n
		ui("checkpoint")


# ------------------------------------------------------------------ on the line

func _say_more(w: NetPack.Writer) -> void:
	super(w)
	w.u8(driver + 1)
	w.u8(tiers)
	w.unit(tilt.x)
	w.unit(tilt.y)
	w.u32(BallFlight.ms(crow_t))
	w.u8(cleared.size())
	for c in cleared:
		w.u8(c)


func _hear_more(r: NetPack.Reader) -> void:
	super(r)
	var d := r.u8() - 1
	var left := r.u8()
	var lean := Vector2(r.unit(), r.unit())
	var crows := r.u32() / 1000.0
	var list := PackedByteArray()
	for k in mini(r.u8(), 40):
		list.append(r.u8())
	if r.bad:
		return
	if d >= 0 and driver >= 0 and d != driver and d < PLACES and driver < PLACES and phase in [GRID, RACE]:
		runs[d].s = runs[driver].s          # where it was left
	driver = d if d < PLACES else -1
	_drove = driver
	if driver < 0 or places[driver].who != link.id:
		tilt = lean
		tiers = mini(left, TIERS)
	elif age() > _fell_t + GRACE:           # my own cake: the crows may have had some
		tiers = mini(left, TIERS)
	crow_t = crows
	cleared = list


# ------------------------------------------------------------------ on the screen

func paint(h: Control, u: float) -> void:
	var hud := h as MatchHud
	var vs := hud.get_viewport_rect().size
	var me := my_place()
	if phase == GATHER:
		_paint_vote(hud, u)
		return
	if phase == result_phase():
		_paint_end(hud, u)
		return
	if course == null or not in_it(me) or driver < 0 or phase == OVER:
		return
	var middle := Vector2(vs.x * 0.5, vs.y * 0.44)
	var gold := Color(0.98, 0.85, 0.45)
	if not started():
		var left := go_t - age()
		hud.big(str(maxi(ceili(left), 1)) if phase == RACE and left <= 3.0 else course.title.to_upper(), u, gold)
		hud.small(middle, "You drive the groom and the cake. Smoothly!" if me == driver else "You ride ahead and clear the road for %s" % called(driver), u)
	_paint_lines(hud, u)
	var to_go := maxf(course.finish - runs[driver].s, 0.0)
	var spare := go_t + limit() - age()
	hud.board(u, "%s to the lucky hour" % clock(minf(spare, limit())) if spare > 0.0 else "Late by %s" % clock(-spare), "%d m to the wedding" % roundi(to_go), gold if spare > 15.0 else Color(1.0, 0.45, 0.3))
	_paint_cake(hud, u, me == driver)
	_paint_helpers(hud, u)
	if phase != RACE or not started() or runs[driver].fin > 0.0:
		return
	var s := runs[me].s
	var k := next_block(s - 3.0) if me == driver else _my_block(me)
	var gap: float = blocks()[k][0] - s if k >= 0 else INF
	var say := ""
	if absf(gap) < (45.0 if me == driver else 60.0):
		match blocks()[k][1]:
			COWS: say = "Cows! Hold H to honk them off"
			BARRIER: say = "Barricade! Go through it slowly" if me == driver else "Barricade! Ride through it"
			DANCERS: say = "Relatives! Wait for your friends" if me == driver else "Relatives! Press E for sweets, %d more" % maxi(LADOOS - _thrown, 0)
	if crow_t > 0.0 and me != driver:
		say = "Crows! Honk with H beside the cake"
	if _lost_t > 0.4:
		say = "Back to the road!"
	if say != "":
		hud.mid(say, u, gold)
	if me == driver:
		hud.keys([["W A S D", "Drive"], ["H", "Horn"], ["T", "Back on the road"]], u)
	else:
		_paint_chai(hud, u)
		var v := cart()
		if v != null:
			hud.arrow(to_ground(v.global_position), self, u)
		hud.keys([["H", "Horn"], ["E", "Throw sweets"], ["Shift", "Chai boost"], ["T", "Back to the pickup"]], u)


## How much is left of it, and for the driver how far it leans.
func _paint_cake(h: MatchHud, u: float, leaning: bool) -> void:
	var vs := h.get_viewport_rect().size
	var c := Vector2(vs.x - 100 * u, vs.y - 60 * u)
	h.draw_rect(Rect2(c + Vector2(-76, -128) * u, Vector2(152, 150) * u), Color(GameHud.INK, 0.8))
	for k in TIERS:
		var w := (104.0 - k * 18.0) * u
		var x := tilt.x * k * 34.0 * u if leaning else 0.0
		var r := Rect2(c.x - w * 0.5 + x, c.y - (k + 1) * 21 * u, w, 19 * u)
		if k < tiers:
			h.draw_rect(r, BaraatProps.ICING[k])
		else:
			h.draw_rect(r, Color(GameHud.CREAM, 0.25), false, 1.5 * u)
	if leaning:
		var k := clampf(tilt.length() / FALLS, 0.0, 1.0)
		var bar := Rect2(c.x - 62 * u, c.y + 5 * u, 124 * u, 8 * u)
		h.draw_rect(bar, Color(GameHud.CREAM, 0.2))
		h.draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), Color(0.35, 0.72, 0.42).lerp(Color(1.0, 0.3, 0.2), k))


func _paint_helpers(h: MatchHud, u: float) -> void:
	var rows: Array = []
	for i: int in players():
		rows.append([called(i), "driving" if i == driver else str(helped(i)), colour(i), i == my_place()])
	h.table(u, "Road blocks cleared", rows)


func _paint_end(h: MatchHud, u: float) -> void:
	var vs := h.get_viewport_rect().size
	if driver < 0 or course == null:
		return
	var n := stars(arrived(), in_time(), tiers)
	var gold := Color(0.98, 0.85, 0.45)
	h.centred(Vector2(vs.x * 0.5, vs.y * 0.24), ["THE GROOM NEVER CAME", "JUST ABOUT MARRIED", "WHAT A BARAAT!", "PERFECT WEDDING!"][n], int(54 * u), gold)
	for k in 3:
		var c := Vector2(vs.x * 0.5 + (k - 1) * 74 * u, vs.y * 0.31)
		var pts := PackedVector2Array()
		for q in 10:
			var a := -PI * 0.5 + q * TAU / 10.0
			pts.append(c + Vector2(cos(a), sin(a)) * (30.0 if q % 2 == 0 else 13.0) * u)
		h.draw_colored_polygon(pts, gold if k < n else Color(GameHud.INK, 0.75))
	var t := runs[driver].fin - go_t
	var rows := [["There in", clock(t) if arrived() else "not today", gold if arrived() else GameHud.CREAM],
		["The lucky hour", "in time" if in_time() else "missed", gold if in_time() else GameHud.CREAM],
		["Cake", "%d of %d tiers" % [tiers, TIERS], gold if tiers >= TIERS - 1 else GameHud.CREAM]]
	for i: int in players():
		rows.append([called(i), "drove" if i == driver else "%d cleared" % helped(i), colour(i).lightened(0.2)])
	var r := Rect2(vs.x * 0.5 - 220 * u, vs.y * 0.37, 440 * u, (18 + rows.size() * 32) * u)
	h.draw_rect(r, GameHud.INK)
	for k in rows.size():
		var y := r.position.y + (30 + k * 32) * u
		h._text(Vector2(r.position.x + 20 * u, y), rows[k][0], int(20 * u), GameHud.CREAM if k < 3 else rows[k][2])
		h._text(Vector2(r.position.x + 270 * u, y), rows[k][1], int(20 * u), rows[k][2] if k < 3 else GameHud.CREAM)
	if my_place() >= 0:
		h.keys([["E", "Go again, somebody else drives"], ["Esc", "Menu, leave"]], u)
