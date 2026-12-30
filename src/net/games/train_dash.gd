class_name TrainDash
extends RoamMatch
## A dash along one real local, by the timetable that everybody's clock keeps:
## when it stops, run up the platform and get into as far forward a coach as
## you dare; ride in the open door, leaning in for the poles and out for the
## vada pav, on the beat; hop off at the second stop to get further forward, or
## stay; and at the third jump before it has stopped, and run for the exit at
## the front end. Miss the train and an auto takes you to the next station, at
## the back of the queue.
##
## Runs are measured in metres along the line from the back end of the first
## platform (Run.s), and across it from the middle of the track (Run.lat).
## Seats are door numbers, 0 at the back of the train. The umpire gives them out.

const RUN_P := 1
enum { BOARD = 10, OFF, LEAP, DONE, SHOVE, DOWN }         ## ops
const LEAN_IN := 0
const LEAN_OUT := 1
const HOLD_ON := 2

const HALF := 95.0                 ## m, half a platform
const LINE_X := -90.0              ## where they line up, and where the auto puts you
## Platforms with a building across them: nobody could run through.
const SHUT := ["sea dhulai_ghat -1", "mill kapda_mill 1", "dock godi_road 1", "dock kapas_green -1"]
## And two with one across the back end only: these begin past it.
const LATE := {"sea girgaon_halt 1": -45.0, "sea dhulai_ghat 1": -45.0}
const KERB := 0.7                  ## m from an edge, and nobody goes nearer by just running on
const EXIT_X := 91.0               ## the finish, on the last platform
const EDGE := TransitNet.PLATFORM_EDGE
const Q_MOST := 20                 ## the coaches in front of this door are first class, and full
const HOP_ON := 5.5                ## m/s the train may go while somebody still gets on
const PACE := 5.2
const DASH_PACE := 7.7             ## on dum
const DUM_LASTS := 5.0             ## s of dashing in a full meter
const CLEAN := 6.5                 ## m/s: jump off slower than this and run on
const ROUGH := 10.0                ## and faster than this is a tumble
const PERFECT := 0.12              ## s
const GOOD := 0.27
const STREAK := 8                  ## in a row, and you swing one door forward
const YARD_MOST := 16              ## coaches standing about beside a platform
const SHOVE_R := 1.7
const CREW := 6

var li := 0                        ## the train
var k := 0
var dir := 1
var st0 := 0                       ## number of the first station on its line
var doors := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])   ## door + 1, 0 = on their feet
var dum := 0.0
var streak := 0
var _said_door := [0, -1.0]        ## what I have done about my seat, until the umpire has caught up
var _seat_was := 0
var _slow_t := 0.0                 ## still picking myself up until then
var _slow_most := 0.0
var _hold_t := 0.0                 ## the auto is on its way
var _at := 0                       ## the platform I am on or heading for
var _notes: Array = []             ## [{t, kind, done}] of this ride
var _notes_leg := -1
var _lean := 0.0                   ## what my body is doing: -1 in, 1 out
var _lean_to := 0.0
var _lean_t := -9.0
var _dip := 0.0
var _keys := [false, false, false]
var _hit_things := {}
var _cups := {}
var _shove_t := -9.0
var _heads := Vector3.ZERO         ## which way the platform went under me a moment ago
var _stuck := 0.0                  ## s of running on the spot
var _round := 0.0
var _told_missed := -1
var _nodes: Array = []             ## what stands on the platform I am on
var _dressed_at := -1
var _coolies: Array = []           ## [Humanoid, lat phase]
var _poles: Array = []
var _treats: Array = []
var _bod := {}                     ## place -> Humanoid of a computer player
var _lifted := {}                  ## bodies I am carrying along with the train
var _things := {}                  ## platform -> what lies about on it
var _bodies_t := -9.0


func set_up(g: Node, what: int, at: Transform3D, ball_r: float, ball_mat: Material) -> void:
	super(g, what, at, ball_r, ball_mat)
	title = "Local train dash"
	on_the_way = "On the way to the station"
	var tw: Variant = world.transit.get("world") if "transit" in world and world.transit != null else null
	if tw != null:                       # at the foot of a station's stairs
		var l: TransitNet.Line = TransitNet.get_net().lines[0]
		var st := l.point(l.stations[2].s)
		for f: Vector3 in tw._feet:
			if home == Vector3.INF or f.distance_to(st) < home.distance_to(st):
				home = f


func crew() -> int:
	return CREW


func gather_secs() -> float:
	return 14.0 if not online.friends.is_empty() else 9.0


func at_most() -> float:
	return 330.0


func _begin() -> void:
	super()
	doors.fill(0)
	_things = {}


# ------------------------------------------------------------------ the train and the line

func _trains() -> TrainService:
	return world.transit.trains


func _line() -> TransitNet.Line:
	return _trains().profiles[li].line


func _station(j: int) -> Dictionary:
	return _line().stations[clampi(st0 + dir * j, 0, _line().stations.size() - 1)]


## Seconds on the room's clock when the train stops at platform j, and leaves it.
func arr(j: int) -> float:
	return _call(j)[0]


func dep(j: int) -> float:
	return _call(j)[1]


func _call(j: int) -> Array:
	var tr := _trains()
	var a: Array = tr.profiles[li].arrivals["%s:%d" % [_station(j).id, dir]]
	var t0 := tr.dep_time(li, k) - 3600.0
	return [t0 + float(a[0]), t0 + minf(float(a[1]), float(a[0]) + TrainService.DWELL)]


## Metres of a run at x on platform j.
func dist(j: int, x: float) -> float:
	return absf(float(_station(j).s) - float(_station(0).s)) + x + HALF


func platform_of(s: float) -> int:
	var best := 0
	for j in 3:
		if absf(s - dist(j, 0.0)) < absf(s - dist(best, 0.0)):
			best = j
	return best


func x_of(s: float, j: int) -> float:
	return s - dist(j, -HALF) - HALF


func _train(t: float) -> Dictionary:
	return _trains().state(li, k, t + 3600.0)


## [physical car, the door's z in it] of door q.
func door(q: int) -> Array:
	var f := q / 3
	return [f if dir > 0 else TrainService.CARS - 1 - f, -dir * (q % 3 - 1) * 6.6]


## Metres of a run at which door q is at time t.
func door_dist(q: int, t: float) -> float:
	var st := _train(t)
	if not st.active:
		return -999.0
	var back := float(st.front) * dir - TrainService.TRAIN_LEN      # along the way it goes
	return back + (q / 3) * TrainService.PITCH + TrainService.PITCH * 0.5 + (q % 3 - 1) * 6.6 - float(_station(0).s) * dir + HALF


func train_speed(t: float) -> float:
	var st := _train(t)
	return st.speed if st.active else 0.0


## Where the open part of platform j begins.
func start_x(j: int) -> float:
	return LATE.get("%s %s %d" % [_line().id, _station(j).id, dir], LINE_X)


## The world, `s` metres into the run and `lat` from the middle of the line, on the platform's side.
func spot_at(s: float, lat: float, y := TransitWorld.PLAT_Y) -> Vector3:
	var fr := TransitWorld.line_frame(_line(), clampf(float(_station(0).s) + dir * (s - HALF), 0.0, _line().length))
	return (fr[0] as Vector3) + (fr[2] as Vector3) * dir * lat + Vector3(0, y, 0)


func way(s: float) -> Vector3:
	return (TransitWorld.line_frame(_line(), clampf(float(_station(0).s) + dir * (s - HALF), 0.0, _line().length))[1] as Vector3) * dir


## (s, lat) of somebody in the world.
func measure(p: Vector3) -> Vector2:
	var l := _line()
	var pr := TransitNet.poly_project(l.pts, l.cum, Vector2(p.x, p.z))
	var fr := TransitWorld.line_frame(l, pr.x)
	return Vector2((pr.x - float(_station(0).s)) * dir + HALF, (p - (fr[0] as Vector3)).dot(fr[2] as Vector3) * dir)


## How far from the track platform j goes at x.
func wide(j: int, x: float) -> float:
	var st := _station(j)
	return TransitWorld.platform_edge(_line(), st, float(st.s) + dir * clampf(x, -HALF + 0.5, HALF - 0.5), float(dir))


## The first train in a while that everybody can be there for.
func _pick_train(soon: float) -> bool:
	var tr := _trains()
	var map := MapData.get_map()
	var best := INF
	for i in tr.profiles.size():
		var l := tr.profiles[i].line
		for d: int in [1, -1]:
			for n in l.stations.size():
				var last := n + d * 2
				if last < 0 or last >= l.stations.size() or (n == 0 and d > 0):
					continue
				if not [n, n + d, last].all(func(q: int) -> bool: return map.district_open(l.point(l.stations[q].s), tr.month) and roomy(l, l.stations[q], d)):
					continue
				if LATE.has("%s %s %d" % [l.id, l.stations[last].id, d]):
					continue                     # from the last one everybody has to get off
				var a: Array = tr.profiles[i].arrivals["%s:%d" % [l.stations[n].id, d]]
				var no := ceili((age() + 3600.0 + soon - float(a[0])) / TrainService.HEADWAY - l.phase)
				var t := tr.dep_time(i, no) + float(a[0]) - 3600.0
				if t < best:
					best = t
					li = i
					k = no
					dir = d
					st0 = n
	go_t = best
	return best < INF


## Some platforms are squeezed by a road, with a row of posts in what is left,
## or have a building in the way. And where a branch leaves the line it shares,
## the platform goes on along the other line: no place to run.
static func roomy(l: TransitNet.Line, st: Dictionary, side: int) -> bool:
	if SHUT.has("%s %s %d" % [l.id, st.id, side]):
		return false
	if st.has("shared") and st.shared != l.id:
		var o := TransitNet.get_net().line(st.shared)
		for x: float in [-HALF, HALF]:
			var p: Vector3 = TransitWorld.line_frame(l, clampf(float(st.s) + x, 0.0, l.length))[0]
			if TransitNet.poly_project(o.pts, o.cum, Vector2(p.x, p.z)).y > 1.0:
				return false
	var tight := 0
	for x in range(-92, 95, 5):
		if TransitWorld.platform_edge(l, st, float(st.s) + x, side) - EDGE < 4.0:
			tight += 1
	return tight <= 2


## Whoever waits for the train at the next platform is behind everybody in it.
func _far(i: int) -> float:
	var s := runs[i].s
	if phase == RUN_P and doors[i] == 0:
		var j := platform_of(s)
		if j > 0 and age() < arr(j):
			return minf(s, door_dist(0, age()) - 5.0)
	return s


## What lies about on platform j, the same on every computer:
## {bags: [[x, lat, kind]], cups: [[x, lat]], coolies: [[x, phase]]}.
func things(j: int) -> Dictionary:
	if _things.has(j):
		return _things[j]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([li, k, dir, j])
	var out := {"bags": [], "cups": [], "coolies": []}
	var x := start_x(j) + 13.0
	var n := 0
	while x < EXIT_X - 9.0:
		var hi := wide(j, x) - 1.0
		var lo := EDGE + 0.9
		var lat := rng.randf_range(lo, maxf(hi, lo + 0.2))
		out.bags.append([x, lat, rng.randi() % 3])
		if hi - lo > 3.0 and n % 2 == 1:         # two across, with a way between or round
			out.bags.append([x + rng.randf_range(-1.0, 1.0), lo + fposmod(lat - lo + (hi - lo) * 0.55, hi - lo), rng.randi() % 3])
		if n % 2 == 0:
			out.cups.append([x + 6.0, rng.randf_range(lo, maxf(hi, lo + 0.2))])
		n += 1
		x += rng.randf_range(11.5, 15.0)
	for c in 3:
		out.coolies.append([maxf(-45.0 + c * 42.0 + rng.randf_range(-6.0, 6.0), start_x(j) + 9.0), rng.randf() * TAU])
	_things[j] = out
	return out


func coolie_lat(j: int, c: int) -> float:
	var it: Array = things(j).coolies[c]
	var lo := EDGE + 0.8
	var hi := maxf(wide(j, it[0]) - 0.8, lo + 0.5)
	return lerpf(lo, hi, 0.5 + 0.5 * sin(age() * 0.62 + it[1]))


# ------------------------------------------------------------------ the umpire

func _told(i: int, op: int, _a: Vector3, _b: Vector3, t: float, n: int) -> void:
	if phase != RUN_P:
		return
	match op:
		BOARD:
			_seat(i, n)
		OFF:
			doors[i] = 0
		LEAP:
			_leap(i)
		DONE:
			if now_playing(i):
				runs[i].fin = clampf(t, go_t + 1.0, age() + 1.0)
				doors[i] = 0
		SHOVE:
			if n < PLACES and in_it(n) and doors[n] == 0 and doors[i] == 0:
				_knock(n, i)


func _taken(q: int) -> bool:
	return doors.has(q + 1)


## Door q, or the nearest free one behind it.
func _seat(i: int, q: int) -> void:
	q = clampi(q, 0, Q_MOST)
	if doors[i] > 0 or not now_playing(i):
		return
	for d in range(0, Q_MOST + 1):
		for s: int in [q - d, q + d]:
			if s >= 0 and s <= Q_MOST and not _taken(s):
				doors[i] = s + 1
				return


## One door forward, past whoever hangs in it.
func _leap(i: int) -> void:
	if doors[i] == 0:
		return
	for q in range(doors[i], Q_MOST + 1):        # doors[i] is the number of the next door
		if not _taken(q):
			doors[i] = q + 1
			return


func _run_it(delta: float) -> void:
	if phase == GATHER:
		if age() > phase_t + gather_secs():
			_pick_field()
			_things = {}
			doors.fill(0)
			if not _pick_train(9.0):
				close()
				return
			_to(RUN_P)
		return
	for i: int in players():
		if places[i].who == 0:
			_run_one(i, delta)
		elif doors[i] > 0 and age() > arr(2) + 6.0:
			doors[i] = 0                         # end of the line for whoever is asleep
	if age() > go_t + 3.0 and _all_done(30.0):
		for i: int in players():
			if runs[i].fin > 0.0:
				continue
			if places[i].who > 0:
				runs[i].out = true
			else:
				runs[i].fin = maxf(age(), arr(2)) + maxf(dist(2, EXIT_X) - maxf(runs[i].s, dist(2, 20.0)), 0.5) / PACE
			doors[i] = 0
		_to(result_phase())


## A computer player.
func _run_one(i: int, delta: float) -> void:
	var r := runs[i]
	var t := age()
	if r.mind.is_empty():
		var n := players().find(i)
		r.mind = {"skill": _rng.randf_range(0.84, 1.0), "nerve": _rng.randf_range(1.0, 7.0), "lane": 0.5, "leap": t + _rng.randf_range(9.0, 20.0),
			"hop": _rng.randf() < 0.7, "jump": _rng.randf_range(3.0, 8.0), "slow": 0.0, "burst": 0.0, "wait": 0.0, "air": -9.0}
		if r.s <= 0.0:
			var g := grid(n)
			r.s = g.x
			r.lat = g.y
	var m := r.mind
	var lead := _friends_at() - r.s
	if r.fin > 0.0 or r.out:
		r.v = move_toward(r.v, 0.0, 6.0 * delta)
		r.s = minf(r.s + r.v * delta, dist(2, HALF - 1.0))
		return
	if doors[i] > 0:
		var q := doors[i] - 1
		r.s = door_dist(q, t)
		r.v = train_speed(t)
		r.lat = TransitMeshes.CAR_W * 0.5 + TransitNet.TRACK_OFF
		var j := platform_of(r.s)
		var x := x_of(r.s, j)
		if absf(x) > HALF - 4.0:
			if t > m.leap and r.v > 8.0:
				m.leap = t + _rng.randf_range(9.0, 18.0) / m.skill
				if lead > -25.0:
					_leap(i)
			return
		var off: bool = j == 2 and (r.v <= m.jump or t > arr(2)) and t > arr(1) or j == 1 and m.hop and q < 13 and x > off_from(1) and r.v <= m.jump and t < arr(1) + 1.0 and t > dep(0)
		if off:
			doors[i] = 0
			r.lat = EDGE + 0.8
			m.lane = _rng.randf_range(0.1, 0.9)
			if r.v > CLEAN:
				m.slow = t + 1.0
		return
	var j := platform_of(r.s)
	var x := x_of(r.s, j)
	if t < go_t + 0.2 * (i % 3) or t < m.wait:
		r.v = 0.0
		return
	if j < 2 and t > dep(j) + 8.0:             # missed it
		r.s = dist(j + 1, start_x(j + 1))
		m.wait = arr(j + 1) + 1.0
		r.v = 0.0
		return
	m.burst -= delta
	if m.burst < -7.0:
		m.burst = _rng.randf_range(1.0, 2.2)
	var pace := (DASH_PACE if m.burst > 0.0 else PACE) * float(m.skill) * clampf(1.0 + lead / 260.0, 0.93, 1.07)
	if t < m.slow or t < r.hit + HIT:
		pace *= 0.22
	# where to: the exit, or a door
	var lo := EDGE + 0.7
	var hi := wide(j, x) - 0.7
	var to := lerpf(lo, hi, m.lane)
	if j < 2:
		var most := x_of(door_dist(Q_MOST, arr(j) + 1.0), j)
		if x > most - 1.0 or t > dep(j) - m.nerve:
			var q := _door_near(r.s, t)
			if q >= 0 and t > arr(j):
				to = lo
				var gap := door_dist(q, t) - r.s
				if absf(gap) < 0.9 and r.lat < lo + 1.0 and train_speed(t) < HOP_ON:
					doors[i] = q + 1
					m.leap = t + _rng.randf_range(12.0, 22.0)
					m.jump = _rng.randf_range(3.0, 8.0)
					return
				pace = clampf(gap * 3.0, -pace, pace) + train_speed(t) * signf(gap) * 0.5
			elif x > most:
				pace = 0.0
	for b: Array in things(j).bags:
		if b[0] > x and b[0] < x + 4.5 and absf(b[1] - r.lat) < 1.1:
			if b[0] < x + 1.0 and t > m.air + 1.0:
				m.air = t                    # over it
				if _rng.randf() < 0.08:
					m.slow = t + 0.8
			elif t > m.air + 1.0 and _rng.randf() < 0.05:
				m.lane = clampf(m.lane + (0.35 if b[1] < r.lat else -0.35), 0.0, 1.0)
	r.v = move_toward(r.v, pace, 9.0 * delta)
	r.s = clampf(r.s + r.v * delta, dist(j, start_x(j) - 3.0), dist(j, HALF - 1.0))
	r.lat = clampf(move_toward(r.lat, to, 2.4 * delta), lo, maxf(hi, lo))
	if _rng.randf() < 0.012:                 # elbows out
		for o: int in players():
			if o != i and doors[o] == 0 and absf(runs[o].s - r.s - 0.6) < 1.0 and absf(runs[o].lat - r.lat) < 1.0:
				_knock(o, i)
				break
	if j == 2 and x_of(r.s, 2) >= EXIT_X:
		r.fin = t


func _friends_at() -> float:
	var most := 0.0
	for i: int in players():
		if places[i].who > 0 and not runs[i].out:
			most = maxf(most, runs[i].s)
	return most


## The free door nearest to s, -1 if there is none within reach.
func _door_near(s: float, t: float, reach := 30.0) -> int:
	var best := -1
	for q in Q_MOST + 1:
		var d := absf(door_dist(q, t) - s)
		if d < reach and not _taken(q):
			reach = d
			best = q
	return best


## Two rows behind a line at the back end: (s, lat).
func grid(n: int) -> Vector2:
	var from := start_x(0)
	var hi := wide(0, from) - 0.7
	var lo := EDGE + 1.0
	return Vector2(dist(0, from - 1.6 * (n % 2)), lerpf(lo, maxf(hi, lo + 1.0), (n / 2) / 3.0))


# ------------------------------------------------------------------ me

func my_seat() -> int:
	var me := my_place()
	if me < 0:
		return 0
	if age() < _said_door[1]:              # I have jumped, and the umpire has yet to hear of it
		if doors[me] != 0:
			return 0
		_said_door[1] = -1.0
	return doors[me]


func _new_phase(was: int) -> void:
	if phase == GATHER:
		_put_away()
		return
	if phase == RUN_P:
		_put_away()
		_things = {}
		for n in players().size():
			var i: int = players()[n]
			var g := grid(n)
			runs[i].s = g.x
			runs[i].lat = g.y
	var me := my_place()
	if me < 0 or not in_it(me):
		return
	if phase == RUN_P and was < RUN_P:
		_line_me_up(me)
	elif phase == result_phase():
		_get_off(false)
		ui("sting_mission_pass" if order()[0] == me else "sting_cleared")


func _line_me_up(me: int) -> void:
	dum = 0.5
	streak = 0
	_said_door = [0, -1.0]
	_seat_was = 0
	_slow_t = 0.0
	_hold_t = 0.0
	_at = 0
	_notes = []
	_notes_leg = -1
	_hit_things = {}
	_cups = {}
	_told_missed = -1
	if world.player.in_vehicle:
		world.player.exit_vehicle()
	_put_on(runs[me].s, runs[me].lat)
	online.cheats.off = "Not during a dash."


## Me, on a platform, looking up it.
func _put_on(s: float, lat: float) -> void:
	var p := spot_at(s, lat) + Vector3(0, 0.05, 0)
	games.arriving = 0.001 if world._focus().distance_to(p) > 90.0 else 0.0
	world._teleport(p, false)
	_heads = Vector3.ZERO
	var f := way(s)
	world.cam.yaw = atan2(-f.x, -f.z)
	world.cam.pitch = -0.12
	world.cam.snap()
	(world.player as Player).body.basis = Basis(Vector3.UP, world.cam.yaw)


func _left() -> void:
	_get_off(false)
	(world.player as Player).foot_pace = 0.0
	if _was_in >= 0:
		online.cheats.off = ""
	super()


func _put_me(me: int, delta: float) -> void:
	var player: Player = world.player
	if phase != RUN_P or not in_it(me):
		player.foot_pace = 0.0
		player.held = games.arriving > 0.0
		return
	var t := age()
	var seat := my_seat()
	if seat != _seat_was:
		if seat > 0 and _seat_was == 0:
			_get_on()
		elif seat == 0:
			_get_off(true)
		_seat_was = seat
	if seat > 0:
		_ride(me, seat - 1, t, player)
		return
	var at := measure(player.global_position)
	if _hold_t > 0.0 and t < _hold_t or t < go_t or games.arriving > 0.0:
		player.held = true
		player.velocity = Vector3.ZERO
		player.body.set_speed(0.0)
		runs[me].s = at.x
		return
	player.held = false
	if not now_playing(me):
		player.foot_pace = 0.0
		return
	_at = platform_of(at.x)
	var x := x_of(at.x, _at)
	runs[me].s = at.x
	runs[me].lat = at.y
	if _at < 2 and t > dep(_at) + 3.0 and x_of(door_dist(0, t), _at) > x + 4.0 and _told_missed != _at:
		_told_missed = _at                     # its tail has gone by
		shout("You missed it!", Color(1.0, 0.5, 0.3))
		_hold_t = maxf(arr(_at + 1) + 1.0, t + 1.0)
		_at += 1
		_put_on(dist(_at, start_x(_at)), EDGE + 2.0)
		return
	if player.global_position.y < TransitWorld.PLAT_Y - 0.5:
		_trip(1.0, "Off the edge!")
		var hi := wide(_at, x)
		world._teleport(spot_at(clampf(at.x, dist(_at, -HALF + 1.0), dist(_at, HALF - 1.0)), clampf(at.y, EDGE + 0.9, hi - 0.8)) + Vector3(0, 0.05, 0), false)
		return
	_keep_on(at, x, player, delta)
	_run_into(x, at.y, player)
	if _at == 2 and x >= EXIT_X:
		runs[me].fin = t
		ask(DONE, Vector3.ZERO, Vector3.ZERO, t)
		shout("%s!" % nth(rank(me)))
		ui("sting_mission_pass" if rank(me) == 1 else "checkpoint")
		return
	var pace := PACE
	if world.input.sprint and dum > 0.0 and t > _slow_t and player.velocity.length() > 1.0:
		dum = maxf(dum - delta / DUM_LASTS, 0.0)
		pace = DASH_PACE
	else:
		dum = minf(dum + 0.02 * delta, 1.0)
	if t < _slow_t:
		pace = lerpf(PACE, 1.2, clampf((_slow_t - t) / maxf(_slow_most, 0.1) * 1.6, 0.0, 1.0))
	player.foot_pace = pace


## Platforms bend, some by thirty degrees, so the view turns with them: holding
## forward goes on up the platform. Off the edge is only for somebody who heads
## for the track, not for a runner who comes a little close.
func _keep_on(at: Vector2, x: float, player: Player, delta: float) -> void:
	var f := spot_at(at.x + 4.0, 0.0) - spot_at(at.x - 1.0, 0.0)
	if f.length() < 1.0:
		return
	f = f.normalized()
	if _heads != Vector3.ZERO:
		world.cam.yaw += _heads.signed_angle_to(f, Vector3.UP)
	_heads = f
	var side := (spot_at(at.x, 1.0) - spot_at(at.x, 0.0)).normalized()
	var inp: PlayerInput = world.input
	var wish := Basis(Vector3.UP, world.cam.yaw) * Vector3(inp.move.x, 0, -inp.move.y)
	var lo := EDGE + KERB
	var hi := maxf(minf(wide(_at, x), wide(_at, x + 2.0)) - KERB, lo)
	var push := 0.0
	if at.y < lo and wish.dot(side) > -0.8:
		push = minf(lo - at.y, 6.0 * delta)
	elif at.y > hi:
		push = -minf(at.y - hi, 6.0 * delta)
	# head on into a post or a bench: round it, on the side with more room
	if wish.dot(f) > 0.85 and player.velocity.length() < 1.5 and age() > _slow_t:
		_stuck += delta
		if _stuck > 0.25:
			if _round == 0.0:
				_round = 1.0 if at.y < (lo + hi) * 0.5 else -1.0
			push = _round * 3.0 * delta
			if at.y + push < lo or at.y + push > hi:
				_round = -_round
				push = 0.0
	else:
		_stuck = 0.0
		_round = 0.0
	player.global_position += side * push


## Luggage, coolies and chai.
func _run_into(x: float, lat: float, player: Player) -> void:
	var up := player.global_position.y - TransitWorld.PLAT_Y
	var here := things(_at)
	for n in here.bags.size():
		var b: Array = here.bags[n]
		if absf(b[0] - x) < 0.5 and absf(b[1] - lat) < 0.85 and up < 0.34 and not _hit_things.has(_at * 100 + n):
			_hit_things[_at * 100 + n] = true
			_trip(0.9, "Mind the luggage!")
	for n in here.coolies.size():
		var c: Array = here.coolies[n]
		if absf(c[0] - x) < 0.6 and absf(coolie_lat(_at, n) - lat) < 0.65 and age() > _slow_t + 1.0:
			_trip(1.1, "Arre, side!")
	for n in here.cups.size():
		var c: Array = here.cups[n]
		if absf(c[0] - x) < 0.9 and absf(c[1] - lat) < 0.9 and not _cups.has(_at * 100 + n):
			_cups[_at * 100 + n] = true
			dum = minf(dum + 0.3, 1.0)
			ui("coins")


func _trip(secs: float, why := "") -> void:
	_slow_t = age() + secs
	_slow_most = secs
	var player: Player = world.player
	player.velocity *= 0.25
	world.cam.bump(4.0 + secs * 2.0)
	world.combat._sfx("punch_2", player.global_position)
	if why != "":
		shout(why, Color(1.0, 0.62, 0.25))


func _i_am_hit(by: int) -> void:
	if phase == RUN_P and my_seat() == 0:
		_trip(1.0, "%s shoves you!" % called(by))


# ------------------------------------------------------------------ in the door

func _get_on() -> void:
	var player: Player = world.player
	player.held = true
	player.velocity = Vector3.ZERO
	player.collision_layer = 0
	player.collision_mask = 0
	_lean = 0.0
	_lean_to = 0.0
	streak = 0
	world.combat._sfx("whoosh", player.global_position)
	var me := my_place()
	shout("Coach %d" % ((my_seat() - 1) / 3 + 1))
	runs[me].v = 0.0


## Off the train; `jump`: on to the platform at the speed it goes.
func _get_off(jump: bool) -> void:
	var player: Player = world.player
	if player.collision_layer == 0 and player.in_vehicle == null:
		player.collision_layer = 16
		player.collision_mask = 1 | 2 | 8 | 32
		player.held = false
	_set_down(player.body)
	games.drop_camera()
	if not jump or _seat_was == 0:
		_seat_was = 0
		return
	var t := age()
	var s := door_dist(_seat_was - 1, t)
	var v := train_speed(t)
	_at = platform_of(s)
	var x := clampf(x_of(s, _at), -HALF + 1.0, HALF - 1.0)
	world._teleport(spot_at(dist(_at, x), EDGE + 0.9) + Vector3(0, 0.1, 0), false)
	_heads = Vector3.ZERO
	var f := way(s)
	player.body.basis = Basis(Vector3.UP, atan2(-f.x, -f.z))
	player.velocity = f * minf(v, 7.0)
	world.cam.yaw = player.body.rotation.y
	world.cam.snap()
	if v > ROUGH:
		_trip(2.2, "Too fast!")
	elif v > CLEAN:
		_trip(1.0, "Bit quick!")
	elif v > 2.5:
		shout("Clean landing!")
		dum = minf(dum + 0.15, 1.0)


func _ride(me: int, q: int, t: float, player: Player) -> void:
	var s := door_dist(q, t)
	runs[me].s = s
	var dr := door(q)
	var car := _trains().car_xform(li, _train(t), dr[0])
	player.held = true
	player.global_position = car * Vector3(-dir * (TransitMeshes.CAR_W * 0.5 + 0.02), TransitMeshes.FLOOR, dr[1])
	player.velocity = way(s) * train_speed(t)
	player.body.set_speed(0.0)
	_at = platform_of(s)
	var leg := 0 if t < arr(1) else 1
	if _notes_leg != leg and t > dep(leg) - 1.0:
		_notes_leg = leg
		_notes = score(leg)
	for n: Dictionary in _notes:
		if not n.done and t > n.t + GOOD:
			n.done = true
			_missed(n)


## What to do on the way from platform j to the next, and when.
func score(j: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([li, k, j, "beat"])
	var out: Array = []
	var t := dep(j) + 13.0
	var last := arr(j + 1) - 11.0
	var beat := 0.5
	var kind := rng.randi() % 3
	while t < last:
		out.append({"t": t, "kind": kind, "done": false, "how": ""})
		kind = (kind + 1 + rng.randi() % 2) % 3 if rng.randf() < 0.75 else kind
		var into := clampf((t - dep(j)) / maxf(last - dep(j), 1.0), 0.0, 1.0)
		t += beat * (3 if rng.randf() > 0.25 + 0.55 * into + 0.1 * j else 2)
	return out


func _strike(kind: int) -> void:
	var t := age()
	_lean_to = [-1.0, 1.0, 0.0][kind]
	_dip = 1.0 if kind == HOLD_ON else 0.0
	_lean_t = t
	var best := {}
	for n: Dictionary in _notes:
		if not n.done and absf(n.t - t) < GOOD and (best.is_empty() or absf(n.t - t) < absf(best.t - t)):
			best = n
	if best.is_empty():
		return
	best.done = true
	if best.kind != kind:
		_missed(best)
		return
	var fine := absf(best.t - t) < PERFECT
	best.how = "Perfect" if fine else "Good"
	streak += 1
	dum = minf(dum + (0.07 if fine else 0.04), 1.0)
	ui("dhol_dha" if kind == HOLD_ON else "dhol_tin")
	if kind == LEAN_OUT:
		ui("coins")
	elif kind == LEAN_IN:
		world.combat._sfx("whoosh", world.player.global_position)
	if streak % STREAK == 0 and my_seat() - 1 < Q_MOST:
		ask(LEAP)
		shout("One door forward!")


func _missed(n: Dictionary) -> void:
	n.how = "Missed"
	streak = 0
	if n.kind == LEAN_IN:                      # the pole
		dum = maxf(dum - 0.2, 0.0)
		world.cam.bump(6.0)
		world.combat._sfx("punch_3", world.player.global_position)
		shout("THAPP!", Color(1.0, 0.45, 0.3))
	elif n.kind == HOLD_ON:
		dum = maxf(dum - 0.1, 0.0)
		world.cam.bump(3.0)


func _play(_delta: float, inp: PlayerInput) -> void:
	var me := my_place()
	if phase == result_phase():
		if inp.interact:
			ask(START)
		return
	if phase != RUN_P or not in_it(me) or not now_playing(me) or age() < go_t or age() < _hold_t:
		return
	var t := age()
	if my_seat() == 0:
		if inp.interact:
			var q := boardable()
			if q >= 0:
				ask(BOARD, Vector3.ZERO, Vector3.ZERO, 0.0, q)
		elif inp.fire_pressed and t > _shove_t + 1.2:
			_shove_t = t
			_shove(me)
		return
	var now := [inp.move.x > 0.4, inp.move.x < -0.4, inp.jump]
	inp.jump = false
	if can_jump():
		if now[2] and not _keys[2] or inp.interact:
			_said_door = [0, t + 6.0]
			ask(OFF)
	else:
		for kind in 3:
			if now[kind] and not _keys[kind]:
				_strike(kind)
	_keys = now


## The door I could get in at now, -1 if none.
func boardable() -> int:
	var me := my_place()
	var t := age()
	if _at >= 2 or t < arr(_at) or train_speed(t) > HOP_ON or t < _slow_t:
		return -1
	if runs[me].lat > EDGE + 2.6:
		return -1
	return _door_near(runs[me].s, t, 2.4)


## From where along platform j somebody can get off on to it.
func off_from(j: int) -> float:
	return start_x(j) if start_x(j) > LINE_X else 2.0 - HALF


## Platform beside my door, and the train slow enough to think about it.
func can_jump() -> bool:
	var t := age()
	var j := 1 if t < dep(1) else 2
	var x := x_of(door_dist(my_seat() - 1, t), j)
	return t > dep(j - 1) + 10.0 and x > off_from(j) and x < HALF - 2.0


func _shove(me: int) -> void:
	var best := -1
	var near := SHOVE_R
	for i: int in players():
		if i == me or doors[i] > 0:
			continue
		var d := Vector2(runs[i].s - runs[me].s, runs[i].lat - runs[me].lat)
		if d.x > -0.5 and d.length() < near:
			near = d.length()
			best = i
	world.player.body.set_state("strike")
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
		if is_instance_valid(world.player) and world.player.body.get_state() == "strike":
			world.player.body.set_state("loco"))
	world.combat._sfx("whoosh", world.player.global_position)
	if best >= 0:
		ask(SHOVE, Vector3.ZERO, Vector3.ZERO, 0.0, best)
		world.combat._sfx("punch_1", world.player.global_position)


# ------------------------------------------------------------------ everybody's bodies

func _bodies() -> void:
	if phase == GATHER:
		return
	for i: int in players():
		var r := runs[i]
		if places[i].who > 0:
			if places[i].who != link.id:
				var f: NetPlayer = online.friends.get(places[i].who)
				if doors[i] > 0:
					r.s = door_dist(doors[i] - 1, age())
				elif f != null and f.visible:
					var at := measure(f.here())
					r.s = at.x
					r.lat = at.y
			continue
		if not ruling():
			if doors[i] > 0:
				r.s = door_dist(doors[i] - 1, age())
			else:
				_follow_word(i)
		_walk_body(i, r)
	for i: int in _bod.keys():
		if not in_it(i) or places[i].who > 0:
			_bod[i].queue_free()
			_bod.erase(i)
	for c in _coolies.size():
		var h: Humanoid = _coolies[c]
		var x: float = things(_dressed_at).coolies[c][0]
		var lat := coolie_lat(_dressed_at, c)
		var goes := cos(age() * 0.62 + float(things(_dressed_at).coolies[c][1]))
		var s := dist(_dressed_at, x)
		var side := (spot_at(s, 1.0) - spot_at(s, 0.0)) * signf(goes)
		h.global_transform = Transform3D(Basis.looking_at(side, Vector3.UP), spot_at(s, lat))
		h.set_speed(absf(goes) * 1.6)


func dressed() -> bool:
	return phase == GATHER or players().all(func(i: int) -> bool: return places[i].who > 0 or _bod.has(i))


func _walk_body(i: int, r: Run) -> void:
	if not _bod.has(i):
		if _dressed_f == Engine.get_process_frames():
			return
		_dressed_f = Engine.get_process_frames()
		var h := Humanoid.create(0, outfit(i))
		h.set_shadows(true)
		world.add_child(h)
		_bod[i] = h
	var h: Humanoid = _bod[i]
	if doors[i] > 0:
		h.set_speed(0.0)
		return                                 # _carry has them
	var y := TransitWorld.PLAT_Y
	var up: float = age() - r.mind.get("air", -9.0)
	if up < 0.6:
		y += 0.75 * sin(up / 0.6 * PI)
	var was := h.global_position
	var to := spot_at(r.s, r.lat, y)
	var f := way(r.s)
	var went := to - was
	went.y = 0.0
	if went.length() > 0.03 and went.length() < 1.0:
		f = went.normalized()
	h.global_transform = Transform3D(Basis(Vector3.UP, lerp_angle(h.global_rotation.y, atan2(-f.x, -f.z), 0.3)), to)
	if was.distance_to(to) > 3.0:
		h.reset_physics_interpolation()
	h.set_speed(absf(r.v))
	h.lean(-0.5 if age() < r.hit + HIT and r.hit > 0.0 else 0.0, 0.0)


## Somebody in door q: their body goes with the coach, not with the physics.
func _carry(b: Humanoid, q: int, lean: float, dip: float) -> void:
	var tr := _trains().train_body(li, k)
	if tr == null or b == null:
		return
	if not _lifted.has(b):
		_lifted[b] = b.get_parent()
		b.top_level = true
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var dr := door(q)
	var car: Node3D = tr.cars[dr[0]]
	var roll := 0.16 + 0.40 * maxf(lean, 0.0) + 0.22 * minf(lean, 0.0)
	var turn := Basis(Vector3.UP, 0.0 if dir > 0 else PI) * Basis(Vector3.BACK, roll)
	# at the back post of the doorway: the regulars have the rest of it
	var at := Vector3(-dir * (TransitMeshes.CAR_W * 0.5 + 0.14 - 0.25 * maxf(-lean, 0.0)), TransitMeshes.FLOOR - 0.08 * dip, dr[1] + dir * 0.62)
	b.global_transform = car.get_global_transform_interpolated() * Transform3D(turn, at)
	SportPose.on(b).show_act(SportPose.HANG_OUT if lean > 0.35 else SportPose.HANG_IN if lean < -0.35 or dip > 0.4 else SportPose.HANG, 0.0)


func _set_down(b: Humanoid) -> void:
	if not _lifted.has(b):
		return
	_lifted.erase(b)
	b.top_level = false
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	if b.get_parent() != world:
		b.transform = Transform3D.IDENTITY
	b.reset_physics_interpolation()
	SportPose.on(b).show_act(SportPose.NONE, 0.0)


## How a rider who is not me hangs: on the same beat, near enough.
func _their_lean(i: int) -> Vector2:
	var t := age() - 0.03 * (i % 4)
	var j := 0 if t < arr(1) else 1
	var key := "beat%d" % j
	if not _things.has(key):
		_things[key] = score(j)
	for n: Dictionary in _things[key]:
		var d: float = t - n.t
		if d > -0.22 and d < 0.35:
			var w := smoothstep(-0.22, 0.0, d) * (1.0 - smoothstep(0.15, 0.35, d))
			return Vector2([-1.0, 1.0, 0.0][n.kind] * w, w if n.kind == HOLD_ON else 0.0)
	return Vector2.ZERO


# ------------------------------------------------------------------ what I see

func eye(_delta: float) -> Dictionary:
	if phase != RUN_P or my_seat() == 0:
		return {}
	var tr := _trains().train_body(li, k)
	if tr == null:
		return {}
	var dr := door(my_seat() - 1)
	var car: Transform3D = (tr.cars[dr[0]] as Node3D).get_global_transform_interpolated()
	var ahead := -float(dir)                   # local z of the way it goes
	var side := -float(dir)
	var hw := TransitMeshes.CAR_W * 0.5
	var shake := Vector3(0, sin(age() * 23.0) * 0.008, 0)
	# not through the stalls while there is a platform beside us
	var s := door_dist(my_seat() - 1, age())
	var off := smoothstep(HALF - 4.0, HALF + 14.0, absf(x_of(s, platform_of(s))))
	return {"at": car * (Vector3(side * (hw + lerpf(0.65, 1.25, off) + 0.25 * _lean), TransitMeshes.FLOOR + 1.75, dr[1] - ahead * 3.6) + shake),
		"to": car * Vector3(side * (hw + 0.55), TransitMeshes.FLOOR + 1.15, dr[1] + ahead * 5.0), "fov": 66.0, "hard": true}


func _show(delta: float) -> void:
	if phase == GATHER:
		return
	var me := my_place()
	var t := age()
	_lean = move_toward(_lean, _lean_to if t < _lean_t + 0.34 else 0.0, delta * 9.0)
	_dip = move_toward(_dip, 0.0, delta * 2.5)
	# bodies with the coaches they hang from
	for i: int in players():
		var b: Humanoid = _bod.get(i)
		var mine := places[i].who == link.id
		if places[i].who > 0:
			var f: NetPlayer = online.friends.get(places[i].who)
			b = world.player.body if mine else f.body if f != null and f.visible else null
		if b == null:
			continue
		var seat := my_seat() if mine else doors[i]
		if seat > 0 and phase == RUN_P:
			var how := Vector2(_lean, _dip) if mine else _their_lean(i)
			_carry(b, seat - 1, how.x, how.y)
		else:
			_set_down(b)
	if me < 0 or not in_it(me):
		return
	if _dressed_at != _at and my_seat() == 0 or _dressed_at != 2 and _at == 2 or _dressed_at < 0:
		_dress(_at)
	for c in _nodes.size():
		if _nodes[c].has_meta("cup"):
			_nodes[c].visible = not _cups.has(_nodes[c].get_meta("cup"))
	_signs(t)
	if t < go_t:
		world.hud.clear_toasts()


## The poles and the vada pavs of the next few beats, where my door will be then.
func _signs(t: float) -> void:
	if _poles.is_empty():
		for n in 3:
			_poles.append(RaceProps.pole())
			_treats.append(RaceProps.treat(TransitWorld.RAIL_Y + TransitMeshes.FLOOR + 1.05 - TransitWorld.BED_H))
			world.add_child(_poles[n])
			world.add_child(_treats[n])
	var used := [0, 0]
	if my_seat() > 0:
		var dr := door(my_seat() - 1)
		for n: Dictionary in _notes:
			if n.kind == HOLD_ON or n.t < t - 0.6 or n.t > t + 6.0 or used[n.kind] >= 3 or n.kind == LEAN_OUT and n.how in ["Perfect", "Good"]:
				continue
			var st := _train(n.t)
			if not st.active:
				continue
			var car := _trains().car_xform(li, st, dr[0])
			var out := TransitMeshes.CAR_W * 0.5 + (0.70 if n.kind == LEAN_IN else 1.45)
			var node: Node3D = (_poles if n.kind == LEAN_IN else _treats)[used[n.kind]]
			used[n.kind] += 1
			node.global_transform = Transform3D(car.basis, car * Vector3(-dir * out, TransitWorld.BED_H - TransitWorld.RAIL_Y, dr[1]))
			node.visible = true
	for n in 3:
		if n >= used[0]:
			_poles[n].visible = false
		if n >= used[1]:
			_treats[n].visible = false


func _dress(j: int) -> void:
	_undress_platform()
	_dressed_at = j
	var here := things(j)
	for n in here.bags.size():
		var b: Array = here.bags[n]
		var node := RaceProps.luggage(b[2])
		_stand(node, j, b[0], b[1])
	for n in here.cups.size():
		var c: Array = here.cups[n]
		var node := RaceProps.cup()
		_stand(node, j, c[0], c[1])
		node.scale = Vector3.ONE * 1.5
		node.set_meta("cup", j * 100 + n)
	if j == 2:
		var g := RaceProps.gate()
		_stand(g, j, EXIT_X, 0.0)
		var hi := wide(j, EXIT_X)
		RaceProps.dress_gate(g, (hi - EDGE) * 0.5, "EXIT", true)
		g.global_position = spot_at(dist(j, EXIT_X), (hi + EDGE) * 0.5)
	_fill_yard(j)
	for c in here.coolies.size():
		var h := Humanoid.create(c * 3 + 1)
		world.add_child(h)
		var bag := RaceProps.load_on_head(c)
		h.add_child(bag)
		bag.position = Vector3(0, 1.72, 0)
		_coolies.append(h)


## Some stations look out over an empty rail yard: trains stand there.
func _fill_yard(j: int) -> void:
	var map := MapData.get_map()
	var tw: TransitWorld = world.transit.world
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_station(j).id, dir, "yard"])
	var cols: Array = TransitNet.get_net().lines.map(func(l: TransitNet.Line) -> Color: return l.color)
	var most := 0.0
	for x in range(-90, 91, 10):
		most = maxf(most, wide(j, x))
	var n := 0
	for row in 3:
		var lat := most + 5.0 + row * 5.2
		var col: Color = cols[rng.randi() % cols.size()]
		var gap := rng.randi() % 10
		for c in 10:
			var s := dist(j, -103.0 + c * 22.0 + row * 4.0)
			if c == gap or n >= YARD_MOST:
				continue
			var at := Transform3D(Basis.looking_at(spot_at(s + 5.0, lat) - spot_at(s - 5.0, lat), Vector3.UP), spot_at(s, lat, 0.12))
			var free := true
			for z: float in [-10.0, -5.0, 0.0, 5.0, 10.0]:
				for a: float in [-2.5, 2.5]:
					var p := at * Vector3(a, 0, z)
					if map.ground_at(p.x, p.z) != MapData.G.RAIL or tw._other_line_near(p, "", 6.5) \
							or TransitNet.poly_project(_line().pts, _line().cum, Vector2(p.x, p.z)).y < most + 1.0:       # where it bends
						free = false
			if not free:
				continue
			n += 1
			var car := MeshInstance3D.new()
			car.mesh = TransitMeshes.train_car(col, 0, false, false, 0.0, c % 2)
			car.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(car)
			car.global_transform = at
			_nodes.append(car)


func _stand(n: Node3D, j: int, x: float, lat: float) -> void:
	world.add_child(n)
	var s := dist(j, x)
	n.global_transform = Transform3D(Basis.looking_at(way(s), Vector3.UP), spot_at(s, lat))
	_nodes.append(n)


func _undress_platform() -> void:
	for n: Node in _nodes + _coolies:
		n.queue_free()
	_nodes = []
	_coolies = []
	_dressed_at = -1


func _put_away() -> void:
	for b: Variant in _lifted.keys():
		if is_instance_valid(b):
			_set_down(b)
	_lifted = {}
	_undress_platform()
	for n: Node in _poles + _treats + _bod.values():
		n.queue_free()
	_poles = []
	_treats = []
	_bod = {}


# ------------------------------------------------------------------ on the line

func _say_more(w: NetPack.Writer) -> void:
	w.u8(li)
	w.u32(k)
	w.u8(1 if dir > 0 else 0)
	w.u8(st0)
	for i in PLACES:
		w.u8(doors[i])


func _hear_more(r: NetPack.Reader) -> void:
	var l := r.u8()
	var no := r.u32()
	var d := 1 if r.u8() == 1 else -1
	var s := r.u8()
	var list := PackedByteArray()
	for i in PLACES:
		list.append(mini(r.u8(), Q_MOST + 1))
	if r.bad or l >= _trains().profiles.size():
		return
	var n := _trains().profiles[l].line.stations.size()
	if s >= n or s + d * 2 < 0 or s + d * 2 >= n:
		return
	if l != li or no != k or d != dir or s != st0:
		_things = {}
	li = l
	k = no
	dir = d
	st0 = s
	doors = list


# ------------------------------------------------------------------ on the screen

const GOLD := Color(0.98, 0.85, 0.45)
const DO := ["IN", "OUT", "HOLD"]
const DO_KEYS := ["D", "A", "Space"]
const DO_COLOURS := [Color(0.93, 0.32, 0.26), Color(0.98, 0.72, 0.22), Color(0.20, 0.70, 0.66)]


func paint(h: Control, u: float) -> void:
	var hud := h as MatchHud
	var vs := hud.get_viewport_rect().size
	var me := my_place()
	var t := age()
	if phase == GATHER:
		hud.big("LOCAL TRAIN DASH", u, GOLD)
		hud.small(Vector2(vs.x * 0.5, vs.y * 0.44), "%d of 8 here. Computer players fill up to %d. Starting in %d" % [humans().size(), CREW, ceili(games.until_start(self))], u)
		_rules(hud, u)
		hud.keys([["E", "Start now"]], u)
		return
	if phase == result_phase():
		_paint_result(hud, u)
		return
	if not in_it(me):
		return
	_paint_order(hud, u, 190.0)
	if t < go_t:
		var left := go_t - t
		hud.big(str(ceili(left)) if left < 4.0 else "%s LOCAL" % _line().name.to_upper(), u, GOLD)
		hud.small(Vector2(vs.x * 0.5, vs.y * 0.44), "%s to %s. Run when it stops, in %d" % [_station(0).name, _station(2).name, ceili(left)], u)
		_rules(hud, u)
		return
	_paint_lines(hud, u)
	var run := runs[me]
	var seat := my_seat()
	var under := ""
	if run.fin > 0.0:
		under = "Out of the station"
	elif t < _hold_t:
		under = "In an auto to %s" % _station(_at).name
	elif seat > 0:
		under = "Coach %d, next stop %s" % [(seat - 1) / 3 + 1, _station(1 if t < arr(1) else 2).name]
	elif _at < 2:
		under = "%s: leaves in %d" % [_station(_at).name, maxi(ceili(dep(_at) - t), 0)]
	else:
		under = "%d m to the exit" % maxi(int(dist(2, EXIT_X) - run.s), 0)
	hud.board(u, "%s of %d      %s" % [nth(rank(me)), players().size(), clock((run.fin if run.fin > 0.0 else t) - go_t)], under, colour(me))
	if run.fin > 0.0:
		return
	_paint_dum(hud, u)
	if t < _hold_t:
		hud.mid("The auto drops you at the back. Get ready.", u, GameHud.CREAM)
	elif seat > 0:
		if can_jump():
			_paint_jump(hud, u, t)
		else:
			_paint_beat(hud, u, t)
	else:
		var q := boardable()
		if q >= 0:
			hud.mid("E   Get in, coach %d" % (q / 3 + 1), u, GOLD)
		elif _at < 2 and dep(_at) - t < 6.0:
			hud.mid("It is leaving! Get to a door", u, Color(1.0, 0.5, 0.3))
		var rows := [["Shift", "Dash on dum"], ["Space", "Jump luggage"], ["Click", "Shove"]]
		if _at < 2:
			rows.append(["E", "Get in at a door"])
		hud.keys(rows, u)


func _rules(h: MatchHud, u: float) -> void:
	var vs := h.get_viewport_rect().size
	var rows := ["1.  Run up the platform. The further forward you get in, the better. Do not miss it!",
		"2.  Hang out of the door on the beat. %d in a row and you swing one door forward." % STREAK,
		"3.  At the last stop jump while it brakes, and run to the exit at the front end."]
	for n in rows.size():
		h.small(Vector2(vs.x * 0.5, vs.y * 0.53 + n * 34 * u), rows[n], u)


func _paint_dum(h: MatchHud, u: float) -> void:
	var vs := h.get_viewport_rect().size
	var r := Rect2(vs.x * 0.5 - 150 * u, vs.y - 88 * u, 300 * u, 14 * u)
	h.draw_rect(r.grow(3 * u), GameHud.INK)
	h.draw_rect(Rect2(r.position, Vector2(r.size.x * dum, r.size.y)), Color(0.93, 0.42, 0.22))
	h.centred(Vector2(vs.x * 0.5, r.position.y - 8 * u), "Dum", int(15 * u), GameHud.CREAM)


## The beats come in from the right; hit them in the ring.
func _paint_beat(h: MatchHud, u: float, t: float) -> void:
	var vs := h.get_viewport_rect().size
	var y := vs.y - 160 * u
	var ring := Vector2(vs.x * 0.5 - 190 * u, y)
	h.draw_rect(Rect2(ring.x - 40 * u, y - 34 * u, 460 * u, 68 * u), Color(GameHud.INK, 0.8))
	h.draw_arc(ring, 28 * u, 0, TAU, 32, GameHud.CREAM, 4 * u)
	for n: Dictionary in _notes:
		var d: float = n.t - t
		if d > 2.4 or d < -0.5:
			continue
		var at := ring + Vector2(d * 165 * u, 0)
		if n.how != "":
			h.centred(ring + Vector2(0, (-44 + d * 40) * u), n.how, int(18 * u), Color(GOLD if n.how != "Missed" else Color(1.0, 0.45, 0.3), 1.0 + d * 2.0))
			continue
		h.draw_circle(at, 24 * u, DO_COLOURS[n.kind])
		h.centred(at + Vector2(0, 6 * u), DO[n.kind], int(15 * u), GameHud.CREAM)
	h.centred(Vector2(ring.x + 500 * u, y + 8 * u), "%d of %d" % [streak % STREAK, STREAK], int(22 * u), GOLD if streak > 0 else Color(GameHud.CREAM, 0.6))
	h.keys([["A", "Lean out, grab the vada pav"], ["D", "Lean in, mind the pole"], ["Space", "Hold tight"]], u)


## How fast it goes, and how fast is all right.
func _paint_jump(h: MatchHud, u: float, t: float) -> void:
	var vs := h.get_viewport_rect().size
	var v := train_speed(t)
	var r := Rect2(vs.x * 0.5 - 200 * u, vs.y - 170 * u, 400 * u, 22 * u)
	var most := 18.0
	h.draw_rect(r.grow(4 * u), GameHud.INK)
	h.draw_rect(Rect2(r.position, Vector2(r.size.x * CLEAN / most, r.size.y)), Color(0.30, 0.68, 0.38))
	h.draw_rect(Rect2(r.position + Vector2(r.size.x * CLEAN / most, 0), Vector2(r.size.x * (ROUGH - CLEAN) / most, r.size.y)), Color(0.95, 0.68, 0.22))
	h.draw_rect(Rect2(r.position + Vector2(r.size.x * ROUGH / most, 0), Vector2(r.size.x * (1.0 - ROUGH / most), r.size.y)), Color(0.82, 0.24, 0.20))
	var x := r.position.x + r.size.x * clampf(v / most, 0.0, 1.0)
	h.draw_rect(Rect2(x - 3 * u, r.position.y - 9 * u, 6 * u, r.size.y + 18 * u), GameHud.CREAM)
	var last := t > dep(1)
	var tell := "Not yet, too fast" if v > ROUGH else "You will stumble" if v > CLEAN else "JUMP!" if last else "Jump, and run further forward"
	h.centred(Vector2(vs.x * 0.5, r.position.y - 18 * u), tell, int(24 * u), GOLD if v <= CLEAN else GameHud.CREAM)
	var rows := [["Space", "Jump off"]]
	if not last:
		rows.append(["", "Or stay on. It leaves in %d" % maxi(ceili(dep(1) - t), 0)])
	h.keys(rows, u)
