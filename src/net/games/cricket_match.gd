class_name CricketMatch
extends GroundMatch
## Gully cricket in the stadium: four a side, three overs each, tennis ball.
## Everybody bats and bowls, nobody faces more than an over in a row, a catch
## off the first bounce with one hand is out, and there is no LBW because
## nobody would ever agree on one.
##
## The batter's wicket is at z = -8 and the bowler comes from +z. A delivery and
## the shot after it are BallFlights: the batter's own computer decides whether
## bat met ball, the umpire's does the fielding and the score.

enum { BOWL = 10, HIT, RUN_ON, THROW_IN }
enum { SETUP = 1, READY, RUNUP, PLAY, CALL, BREAK, RESULT }
enum Call { NONE, DOT, RUNS, FOUR, SIX, WIDE, BOWLED, CAUGHT, ONE_TIP, RUN_OUT }

const OVERS := 3
const LONGEST := 6                 ## balls in a row before somebody else has a go
const STUMPS := 8.0
const CREASE := 6.9
const MEETS := -6.4                ## z where bat meets ball
const ROPE := Vector2(48.0, 40.0)  ## m from the middle, square and straight: the stands begin 4 m on
const RUNUP_T := 1.15
const SWING_T := 0.10              ## s from the press to the bat being there
const RUN_T := 2.3
const REACH_X := 0.95              ## m either side: past it is a wide
const FULL_T := 0.9                ## s of holding for all the power there is
const HANGS_ON := 0.11             ## s late: a bat still held back comes down by itself
const IN_THE_AIR := 0.6            ## power from which the ball goes up
## Where a ball lands: left, middle or right on the batter's screen, which is
## +x to -x. A, S and D. The middle one is between these two.
const LANES := [0.33, -0.20]
const LANE_KEYS := ["A", "S", "D"]
const LANE_X := [0.64, 0.065, -0.52]
const TOP := [12.0, 17.5]          ## m/s, slowest and quickest ball
const SAID := {Call.DOT: "NO RUN", Call.FOUR: "FOUR!", Call.SIX: "SIX!", Call.WIDE: "WIDE", Call.BOWLED: "BOWLED!",
	Call.CAUGHT: "CAUGHT!", Call.ONE_TIP: "ONE TIP, ONE HAND! OUT!", Call.RUN_OUT: "RUN OUT!"}

var innings := 0
var batting := 0
var score := [0, 0]
var wkts := [0, 0]
var balls := [0, 0]
var striker := 0
var partner := 2
var bowler := 1
var keeper := 3
var out := 0                       ## one bit for each place
var made := [0, 0, 0, 0, 0, 0, 0, 0]
var faced := [0, 0, 0, 0, 0, 0, 0, 0]
var runs := 0                      ## off this ball
var run_t := 0.0                   ## when they set off, 0 while they stand
var more := false                  ## and another after this one
var hit := false                   ## bat met this ball
var call := Call.NONE
var call_n := 0
var winner := -1                   ## team, 2 for a tie
## the umpire's own notes
var _queue: Array = []             ## who bats next
var _overs_by := {}
var _plan := {}                    ## what a computer batter means to do with this ball
var _throw_t := 0.0
var _throw_end := 0.0
var _tried := {}                   ## place -> when it last had a go at the ball
var _ready_in := 1.0
var _hit_t := 0.0
var _chase_t := 0.0
var _chaser := -1
var _judged := false
var _rope_t := INF                 ## when this hit reaches the rope
## what is on my screen
var _aim := Vector2(0.12, -3.4)    ## where I mean to pitch it: x, z
var _pull := -1.0                  ## how long I have held the button, bowling
var _held_back := -1.0             ## 0..1 power in the bat, -1 while I do not hold it
var _pick := 0                     ## the side I mean to play: -1 left, 0 middle, 1 right
var _strips: Array[MeshInstance3D] = []
var _swung := 0                    ## seq of the ball I last swung at
var _said := ""                    ## how my timing was
var _said_t := -99.0
var _spot: MeshInstance3D
var _spot2: MeshInstance3D
var _call_seen := 0
var _phase_seen := -1
var _eye_to := Vector3.ZERO
var _heard_bat := 0


static func bat() -> MeshInstance3D:
	var m := MeshBuilder.new()
	var wood := Color(0.80, 0.62, 0.38)
	m.box(Vector3(0, -0.10, 0), Vector3(0.034, 0.30, 0.034), Color(0.16, 0.30, 0.55))
	m.box(Vector3(0, -0.29, 0), Vector3(0.08, 0.10, 0.04), wood)
	m.box(Vector3(0, -0.58, 0), Vector3(0.112, 0.50, 0.045), wood)
	m.box(Vector3(0, -0.58, 0.03), Vector3(0.05, 0.42, 0.02), wood.darkened(0.12))
	m.box(Vector3(0, -0.44, -0.0235), Vector3(0.085, 0.12, 0.002), Color(0.80, 0.16, 0.12))
	var mi := MeshInstance3D.new()
	mi.name = "Bat"
	mi.mesh = m.build(GroundSet.paint())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _ready() -> void:
	title = "Gully cricket"
	lowest = 0.055
	paint_y = 0.055
	_spot = flat_disc(0.45, Color(0.92, 0.12, 0.08, 0.95), 0.26)
	_spot2 = flat_disc(0.2, Color(0.92, 0.12, 0.08, 0.8))
	add_child(_spot)
	add_child(_spot2)
	for k in 3:
		var strip := flat_disc(0.1, Color.WHITE)
		var quad := PlaneMesh.new()
		quad.size = Vector2(0.5, 5.6)
		strip.mesh = quad
		strip.position = Vector3(LANE_X[k], 0.062, -2.9)
		add_child(strip)
		_strips.append(strip)


func _ball_rules() -> Dictionary:
	return {"radius": 0.07, "bounce": 0.6, "drag": 8.0, "grip": 0.84}


func _begin() -> void:
	innings = 0
	batting = 0
	score = [0, 0]
	wkts = [0, 0]
	balls = [0, 0]
	made = [0, 0, 0, 0, 0, 0, 0, 0]
	faced = [0, 0, 0, 0, 0, 0, 0, 0]
	striker = 0
	partner = 2
	bowler = 1
	keeper = 3
	out = 0
	runs = 0
	run_t = 0.0
	more = false
	hit = false
	call = Call.NONE
	winner = -1
	_overs_by = {}
	_swung = 0
	_pull = -1.0


func _line_up() -> void:
	for i in PLACES:
		var h := _home(i)
		places[i].pos = h.pos
		places[i].yaw = h.yaw


func balls_left() -> int:
	return OVERS * 6 - balls[batting]


func target() -> int:
	return score[1 - batting] + 1


func batting_side(i: int) -> bool:
	return team(i) == batting


func spot(i: int) -> Vector3:
	return _home(i).pos


func _busy_place(i: int) -> bool:
	return phase in [RUNUP, PLAY] and i in [striker, partner, bowler]


## Friends first, then whoever has waited longest.
func _batting_order() -> Array:
	var mine := range(PLACES).filter(func(i: int) -> bool: return batting_side(i) and not is_out(i))
	mine.sort_custom(func(a: int, b: int) -> bool:
		var ha := places[a].who > 0
		var hb := places[b].who > 0
		return ha if ha != hb else a < b)
	return mine


func is_out(i: int) -> bool:
	return out & (1 << i) != 0


# ------------------------------------------------------------------ where they stand

func _home(i: int) -> Dictionary:
	if i == striker:
		return {"pos": Vector3(0.45, 0, -CREASE), "yaw": PI}
	if i == partner:
		return {"pos": Vector3(-1.3, 0, CREASE), "yaw": 0.0}
	if batting_side(i):
		var k := 0
		for j in PLACES:
			if j < i and batting_side(j) and j != striker and j != partner:
				k += 1
		return {"pos": Vector3(25.0, 0, -5.0 - k * 1.4), "yaw": PI * 0.5}
	if i == bowler:
		return {"pos": Vector3(0.5, 0, 14.0), "yaw": 0.0}
	if i == keeper:
		return {"pos": Vector3(0.15, 0, -12.0), "yaw": PI}
	var rest := range(PLACES).filter(func(j: int) -> bool: return not batting_side(j) and j != bowler and j != keeper)
	var p := Vector3(23.0, 0, 6.0) if rest.find(i) == 0 else Vector3(-21.0, 0, 15.0)
	return {"pos": p, "yaw": yaw_to(-p)}


## The two batters while they run: `k` 0 the striker, 1 the partner.
func _running(k: int, t: float) -> Dictionary:
	var a := [Vector3(0.45, 0, -CREASE), Vector3(-1.3, 0, CREASE)]
	var b := [Vector3(1.0, 0, CREASE), Vector3(-1.0, 0, -CREASE)]
	if runs % 2 == 1:
		var was := a
		a = b
		b = was
	var u := clampf((t - run_t) / RUN_T, 0.0, 1.0) if run_t > 0.0 else 0.0
	var to := yaw_to(b[k] - a[k]) if u > 0.0 else yaw_to(Vector3(0, 0, 0) - a[k])
	return {"pos": (a[k] as Vector3).lerp(b[k], u), "yaw": to, "exact": run_t > 0.0 or runs > 0, "speed": CREASE * 2.0 / RUN_T if u > 0.0 and u < 1.0 else 0.0}


func stand(i: int) -> Dictionary:
	if phase in [GATHER, BREAK, RESULT, OVER]:
		return {} if phase != GATHER else _home(i)
	if i == striker or i == partner:
		if phase in [PLAY, CALL] and (hit or run_t > 0.0 or runs > 0) and call != Call.BOWLED:
			return _running(0 if i == striker else 1, age())
		return _home(i)
	if batting_side(i):
		return _home(i)
	if i == bowler and phase in [SETUP, READY]:
		return _home(i)
	if i == bowler and phase == RUNUP:
		return _run_up()
	return {} if phase in [PLAY, CALL, SETUP] else {}


func _run_up() -> Dictionary:
	var u := clampf(1.0 - (_goes_at() - age()) / RUNUP_T, 0.0, 1.0)
	return {"pos": Vector3(0.5, 0, lerpf(14.0, 7.4, u)), "yaw": 0.0, "exact": true, "speed": 6.0}


func _goes_at() -> float:
	return flight.t0 if flight != null else phase_t + RUNUP_T


# ------------------------------------------------------------------ bowling and batting, worked out

## A ball that pitches at `x`, `z` and gets there at `pace` 0..1, swinging `swing` -1..1.
static func delivery(t: float, x: float, z: float, pace: float, swing: float, rules: Dictionary) -> BallFlight:
	var from := Vector3(0.5, 2.05, 7.2)
	var to := Vector3(clampf(x, -1.6, 1.6), 0.07, clampf(z, -6.0, 2.0))
	var speed := lerpf(TOP[0], TOP[1], clampf(pace, 0.0, 1.0))
	var v := BallFlight.lob(from, to, speed)
	var T := (to.z - from.z) / v.z
	var ax := clampf(swing, -1.0, 1.0) * 2.4
	v.x -= ax * T * 0.5              # it still lands on the spot
	return BallFlight.make(t, from, v, rules.merged({"curve": ax, "turn": ax * 0.35}, true))


## Which side of the pitch a ball lands on, as the batter sees it: -1 left,
## 0 middle, 1 right.
static func lane_of(b: BallFlight) -> int:
	var x := _lands(b)
	return -1 if x > LANES[0] else (1 if x < LANES[1] else 0)


static func _lands(b: BallFlight) -> float:
	return b.at(b.t0 + b.first_bounce).x if b.first_bounce < INF else b.p0.x


## Is `side` the right key for it? On the line between two, either will do.
static func reads(b: BallFlight, side: int) -> bool:
	var x := _lands(b)
	return lane_of(b) == side or side <= 0 and side + lane_of(b) == -1 and absf(x - LANES[0]) < 0.06 \
		or side >= 0 and side + lane_of(b) == 1 and absf(x - LANES[1]) < 0.06


## Bat meets ball, or not. `t` is when the bat was let go, `side` the key held
## (-1 left, 0 middle, 1 right), `power` 0..1. The right side sends it that way
## off the middle of the bat, the next one along edges it, the far one misses.
## {q: 0 missed .. 1 perfect, late: seconds, flight}
static func strike(b: BallFlight, t: float, side: int, power: float, luck: float, rules: Dictionary) -> Dictionary:
	var meets := b.passes_z(MEETS)
	if meets == INF:
		return {"q": 0.0, "late": 0.0}
	var late := t + SWING_T - meets
	var at := b.at(meets)
	var e := absf(late)
	var right := reads(b, side)
	if e > 0.20 or absf(at.x) > (REACH_X + 0.4 if right else REACH_X) or at.y > 2.0 or not right and absi(side - lane_of(b)) > 1:
		return {"q": 0.0, "late": late}
	# a big swing has to be better timed
	var q := 1.0 if e < lerpf(0.055, 0.04, power) else (0.82 if e < 0.085 else (0.55 if e < 0.14 else 0.2))
	if not right:
		q = 0.2
	# early drags it to the left, late slices it to the right
	var way := side * 46.0 + late * 260.0 + luck * 7.0
	var v: Vector3
	if q < 0.3:
		way = (150.0 if late > 0.0 else -150.0) + luck * 20.0     # off the edge
		v = Vector3(0, 3.2 + luck, 8.0 + power * 4.0)
	else:
		# bad timing takes the pace off it, not the height
		v = Vector3(0, 0.8 + power * power * 10.4 + (1.0 - q) * 2.5, (7.0 + power * 16.6) * lerpf(0.2, 1.0, q))
	v = v.rotated(Vector3.UP, -deg_to_rad(way)) * (1.0 + luck * 0.04)
	at.y = maxf(at.y, 0.2)
	return {"q": q, "late": late, "flight": BallFlight.make(maxf(meets, t), at, v, rules)}


## Only looks at the ball itself: does it hit the stumps if nobody touches it?
static func hits_stumps(b: BallFlight) -> float:
	var t := b.passes_z(-STUMPS)
	if t == INF:
		return INF
	var at := b.at(t)
	return t if absf(at.x) < 0.19 and at.y < 0.80 else INF


# ------------------------------------------------------------------ the umpire

func _go(to: int) -> void:
	phase = to
	phase_t = age()


func _rule(delta: float) -> void:
	var t := age()
	match phase:
		GATHER:
			if t - phase_t > (12.0 if not online.friends.is_empty() else 5.0):
				_new_innings(0)
		SETUP:
			if t - phase_t > 2.4:
				_ready_in = _rng.randf_range(0.7, 1.6)
				_go(READY)
		READY:
			var b := places[bowler]
			if b.who == 0 and t - phase_t > _ready_in:
				_computer_bowls()
			elif b.who > 0 and t - phase_t > 14.0:
				_computer_bowls()              # the umpire has a home to go to
		RUNUP:
			if flight == null:
				_go(READY)
			elif t >= flight.t0:
				_go(PLAY)
		PLAY:
			_rule_play(t)
		CALL:
			if t - phase_t > 2.0:
				_after_ball()
		BREAK:
			if t - phase_t > 6.0:
				_new_innings(1)
		RESULT:
			if t - phase_t > 9.0:
				_go(OVER)
		OVER:
			if t - phase_t > 1.0:
				close()
				return
	_move_computers(delta)


func _new_innings(n: int) -> void:
	innings = n
	batting = _rng.randi() % 2 if n == 0 else 1 - batting
	if n == 0:                       # a friend on their own bats first
		var side := humans().map(func(h: int) -> int: return team(place_of(h)))
		if side.count(0) != side.count(1):
			batting = 0 if side.count(0) > side.count(1) else 1
	out = 0
	_overs_by = {}
	_queue = _batting_order()
	striker = _queue.pop_front()
	partner = _queue.pop_front()
	_next_bowler()
	_next_ball()


func _next_bowler() -> void:
	var side := range(PLACES).filter(func(i: int) -> bool: return not batting_side(i))
	side.sort_custom(func(a: int, b: int) -> bool:
		var na: int = _overs_by.get(a, 0) + (0 if places[a].who > 0 else 1)
		var nb: int = _overs_by.get(b, 0) + (0 if places[b].who > 0 else 1)
		return na < nb if na != nb else a < b)
	if side[0] == bowler:
		side.push_back(side.pop_front())
	bowler = side[0]
	_overs_by[bowler] = _overs_by.get(bowler, 0) + 1
	side.erase(bowler)
	side.sort_custom(func(a: int, b: int) -> bool: return places[a].who < places[b].who or places[a].who == places[b].who and a < b)
	keeper = side[0]                 # a computer player if there is one


func _next_ball() -> void:
	runs = 0
	run_t = 0.0
	more = false
	hit = false
	call = Call.NONE
	_plan = {}
	_tried = {}
	_judged = false
	_throw_t = 0.0
	_chaser = -1
	give_ball(bowler)
	_go(SETUP)
	for i in PLACES:
		do_act(i, SportPose.NONE)


func _computer_bowls() -> void:
	var x: float = LANE_X[_rng.randi() % 3] + _rng.randf_range(-0.13, 0.13)
	_bowl(x, _rng.randf_range(-5.2, -1.8), _rng.randf_range(0.1, 0.8), _rng.randf_range(-0.4, 0.4))


func _bowl(x: float, z: float, pace: float, swing: float) -> void:
	flight = delivery(age() + RUNUP_T, x, z, pace, swing, _ball_rules())
	before = null
	holder = NOBODY
	seq += 1
	do_act(bowler, SportPose.BOWL)
	_go(RUNUP)
	if places[striker].who == 0:
		_plan_shot()


## A computer batter makes up its mind, not always well.
func _plan_shot() -> void:
	var meets := flight.passes_z(MEETS)
	var at := flight.at(meets)
	if meets == INF or absf(at.x) > REACH_X:
		return
	var need := float(target() - score[batting]) / maxf(balls_left(), 1.0) if innings == 1 else 1.4
	var big := _rng.randf() < clampf(0.12 + need * 0.12, 0.12, 0.7)
	var side := lane_of(flight)
	if _rng.randf() < 0.12:
		side = _rng.randi_range(-1, 1)
	_plan = {"t": meets - SWING_T + _rng.randfn(0.0, 0.066), "side": side, "power": _rng.randf_range(0.7, 1.0) if big else _rng.randf_range(0.2, 0.65), "luck": _rng.randf_range(-1.0, 1.0)}


func _told(i: int, op: int, a: Vector3, b: Vector3, t: float, n: int) -> void:
	match op:
		BOWL:
			if phase == READY and i == bowler:
				_bowl(a.x, a.z, a.y, b.x)
		HIT:
			if i == striker and phase in [RUNUP, PLAY] and not hit:
				do_act(i, SportPose.LOFT if n & 1 else SportPose.SWING, t)
				if n & 2 and flight != null and absf(a.z - MEETS) < 1.0 and absf(a.x) < 1.4:
					_struck(BallFlight.make(clampf(t + SWING_T, flight.t0, age() + 0.5), a.clamp(Vector3(-2, 0.05, -8), Vector3(2, 2.4, -5)), b.limit_length(28.0), _ball_rules()))
		RUN_ON:
			if i == striker or i == partner and places[striker].who == 0:
				_run()
		THROW_IN:
			if holder == i and phase == PLAY:
				_throw(i, signf(a.z) if a.z != 0.0 else 1.0)


func _struck(f: BallFlight) -> void:
	before = flight
	flight = f
	holder = NOBODY
	hit = true
	_hit_t = f.t0
	seq += 1
	_tried = {}


func _run() -> void:
	if phase != PLAY or not hit or age() < _hit_t or age() > _hit_t + 14.0:
		return
	if run_t > 0.0:
		more = true
	elif runs < 3:
		run_t = age()


func _rule_play(t: float) -> void:
	# the computer batter's swing
	if not _plan.is_empty() and t >= _plan.t:
		var s := strike(flight, _plan.t, _plan.side, _plan.power, _plan.luck, _ball_rules())
		do_act(striker, SportPose.LOFT if _plan.power >= IN_THE_AIR else SportPose.SWING, _plan.t)
		_plan = {}
		if s.has("flight"):
			_struck(s.flight)
	if not hit:
		if flight == null:
			_call(Call.DOT)
			return
		var down := hits_stumps(flight)
		if down < INF:
			if t > down + (0.25 if places[striker].who > 0 and places[striker].who != link.id else 0.02):
				_wicket(striker, Call.BOWLED)
			return
		var past := flight.passes_z(-11.6)
		if t > (past if past < INF else flight.t0 + flight.stops) + 0.1:
			var by := flight.passes_z(-CREASE)
			if by < INF and absf(flight.at(by).x) > REACH_X:
				score[batting] += 1
				_call(Call.WIDE)
			else:
				_call(Call.DOT)
			give_ball(keeper)
		return
	if t < _hit_t:
		return
	# running
	if run_t > 0.0 and t - run_t >= RUN_T:
		runs += 1
		run_t = t if more and runs < 4 else 0.0
		more = false
	if holder == NOBODY and _throw_t == 0.0:
		if not _judged:
			_rope_t = flight.when(func(p: Vector3) -> bool: return (Vector2(p.x, p.z) / ROPE).length() > 1.0)
			_judged = true
		if t >= _rope_t:
			var six := t - _hit_t < flight.first_bounce
			run_t = 0.0
			runs = 0
			score[batting] += 6 if six else 4
			made[striker] += 6 if six else 4
			_call(Call.SIX if six else Call.FOUR)
			return
		_field(t)
	elif holder == NOBODY:
		if t >= _throw_t:
			_thrown_in(t)
	elif places[holder].who == 0:
		if t - held_t > 0.35:
			if run_t > 0.0:
				_throw(holder, _worse_end())
			elif t - held_t > 0.8:
				_ball_over()
	elif t - held_t > (3.0 if run_t > 0.0 else 1.6):
		if run_t > 0.0:
			_throw(holder, _worse_end())
		else:
			_ball_over()
	if phase == PLAY and places[striker].who == 0 and run_t == 0.0 and holder == NOBODY and _throw_t == 0.0 and t > _hit_t + 0.35:
		if _worth_running(t):
			_run()
	if phase == PLAY and t > _hit_t + 16.0:
		_ball_over()


## Seconds until somebody has it: [place, room time].
func _first_there(t: float, only_computers: bool) -> Array:
	var best := [-1, INF]
	for i in PLACES:
		if batting_side(i) or only_computers and places[i].who > 0:
			continue
		var from := where(i)
		var u := maxf(t, _hit_t)
		var wait := 0.5 if i == keeper or i == bowler else 0.0
		while u < minf(best[1], t + 9.0):
			var p := flight.at(u)
			if p.y < 1.9 and Vector2(p.x - from.x, p.z - from.z).length() < maxf(u - t - 0.15, 0.0) * RUN * 0.95 + 0.7:
				if u + wait < best[1]:
					best = [i, u + wait]
				break
			u += 0.1
	return best


func _worth_running(t: float) -> bool:
	var got := _first_there(t, false)
	if got[0] < 0:
		return true
	var at := flight.at(got[1])
	var back: float = got[1] - t + 0.45 + minf(at.distance_to(Vector3(0, 0, STUMPS)), at.distance_to(Vector3(0, 0, -STUMPS))) / 18.0
	return back > RUN_T * (1.14 if runs == 0 else 1.28) and runs < 3


## Catching it and picking it up.
func _field(t: float) -> void:
	var p := flight.at(t)
	var since := t - _hit_t
	var sp := flight.vel(t).length()
	for i in PLACES:
		if batting_side(i) or t - float(_tried.get(i, -9.0)) < 0.55:
			continue
		var w := where(i)
		var d := Vector2(p.x - w.x, p.z - w.z).length()
		var person := places[i].who > 0
		if d > (1.35 if person else 1.1) or p.y > 2.35 or since < 0.2:
			continue
		_tried[i] = t
		var air := since < flight.first_bounce
		var tip := not air and p.y > 0.35 and flight.at(_hit_t + flight.first_bounce + 0.02).y > 0.0 and _bounces(since) == 1
		var good := 0.96 if person else 0.86
		if air and _rng.randf() < good - maxf(sp - 12.0, 0.0) * 0.02:
			do_act(i, SportPose.CATCH)
			give_ball(i)
			_wicket(striker, Call.CAUGHT)
			return
		if tip and _rng.randf() < (0.8 if person else 0.3):
			do_act(i, SportPose.CATCH)
			give_ball(i)
			_wicket(striker, Call.ONE_TIP)
			return
		if p.y < 1.5 and _rng.randf() < good + 0.1 - maxf(sp - 8.0, 0.0) * 0.03:
			give_ball(i)
			return
		# through his fingers: it goes on, slower
		var v := flight.vel(t) * 0.55
		flight = BallFlight.make(t, p, Vector3(v.x, maxf(v.y, 0.6), v.z), _ball_rules())
		before = null
		_judged = false
		seq += 1
		return


func _bounces(since: float) -> int:
	var n := 0
	for l: Array in flight.legs:
		if l[0] > 0.0 and l[0] <= since:
			n += 1
			if l[3]:
				return 9
	return n


## The end the slower batter is running to.
func _worse_end() -> float:
	var w := where(holder)
	return 1.0 if w.distance_to(Vector3(0, 0, STUMPS)) < w.distance_to(Vector3(0, 0, -STUMPS)) else -1.0


func _throw(i: int, end: float) -> void:
	var from := where(i) + Vector3(0, 1.6, 0)
	var to := Vector3(0, 0.45, end * STUMPS)
	var speed := 20.0 if places[i].who > 0 else 17.0
	do_act(i, SportPose.THROW)
	holder = NOBODY
	before = null
	var go := age() + 0.12
	flight = BallFlight.make(go, from, BallFlight.lob(from, to, speed), _ball_rules())
	seq += 1
	_throw_end = end
	_throw_t = go + maxf(Vector2(to.x - from.x, to.z - from.z).length() / speed, 0.08)


func _thrown_in(t: float) -> void:
	_throw_t = 0.0
	var u := (t - run_t) / RUN_T if run_t > 0.0 else 0.0
	if run_t > 0.0 and u > 0.06 and u < 0.95 and _rng.randf() < 0.85:
		# whoever is running to that end is out
		var to_far := runs % 2 == 0       # the striker is on his way to the bowler's end
		var who := striker if (to_far == (_throw_end > 0.0)) else partner
		_wicket(who, Call.RUN_OUT)
		return
	give_ball(bowler if _throw_end > 0.0 else keeper)
	places[holder].pos = Vector3(0.5, 0, _throw_end * (STUMPS + 0.6)) if places[holder].who == 0 else places[holder].pos


func _ball_over() -> void:
	score[batting] += runs
	made[striker] += runs
	_call(Call.RUNS if runs > 0 else Call.DOT)


func _wicket(i: int, how: int) -> void:
	if how == Call.RUN_OUT:
		score[batting] += runs
		made[striker] += runs
	out |= 1 << i
	wkts[batting] += 1
	_call(how)


func _call(what: int) -> void:
	call = what as Call
	call_n = (call_n + 1) % 250
	if what != Call.WIDE:
		balls[batting] += 1
		faced[striker] += 1
	for i in PLACES:
		var ours := batting_side(i)
		if what in [Call.FOUR, Call.SIX] and ours or what in [Call.BOWLED, Call.CAUGHT, Call.ONE_TIP, Call.RUN_OUT] and not ours:
			do_act(i, SportPose.CHEER)
		elif what in [Call.BOWLED, Call.CAUGHT, Call.ONE_TIP, Call.RUN_OUT] and is_out(i) and i in [striker, partner]:
			do_act(i, SportPose.SAD)
	_go(CALL)


func _after_ball() -> void:
	var odd := runs % 2 == 1 and call == Call.RUNS or runs % 2 == 1 and call == Call.RUN_OUT
	if odd:
		var s := striker
		striker = partner
		partner = s
	var done: bool = innings == 1 and score[batting] >= target()
	for i: int in [striker, partner]:
		if is_out(i):
			if _queue.is_empty():
				done = true
			elif i == striker:
				striker = _queue.pop_front()
			else:
				partner = _queue.pop_front()
	if balls_left() <= 0:
		done = true
	if done:
		if innings == 0:
			_go(BREAK)
		else:
			winner = 2 if score[0] == score[1] else (0 if score[0] > score[1] else 1)
			for i in PLACES:
				do_act(i, SportPose.CHEER if winner == 2 or team(i) == winner else SportPose.SAD)
			_go(RESULT)
		holder = NOBODY
		flight = null
		before = null
		seq += 1
		return
	if faced[striker] > 0 and faced[striker] % LONGEST == 0 and call != Call.WIDE and not _queue.is_empty():
		_queue.append(striker)       # everybody gets a bat
		striker = _queue.pop_front()
	if balls[batting] % 6 == 0 and call != Call.WIDE:
		_next_bowler()
	_next_ball()


# ------------------------------------------------------------------ computer players on their feet

func _move_computers(delta: float) -> void:
	var t := age()
	var live := phase == PLAY and hit and t >= _hit_t
	if live and holder == NOBODY and _throw_t == 0.0 and t - _chase_t > 0.25:
		_chase_t = t
		_chaser = _first_there(t, true)[0]
	for i in PLACES:
		var p := places[i]
		if p.who > 0:
			p.pos = Vector3(where(i).x, 0, where(i).z)
			continue
		var s := stand(i)
		if not s.is_empty():
			if s.get("exact", false):
				var d: Vector3 = s.pos - p.pos
				if d.length() > 2.5 and s.get("speed", 0.0) == 0.0:
					steer(p, s.pos, RUN, delta)
				else:
					p.pos = p.pos.move_toward(s.pos, 9.0 * delta)
					p.yaw = lerp_angle(p.yaw, s.yaw, 1.0 - exp(-14.0 * delta))
					p.speed = s.get("speed", 0.0)
			else:
				steer(p, s.pos, RUN, delta, s.pos + facing(s.yaw))
				if phase == GATHER:
					p.pos = s.pos
			continue
		var to: Vector3 = _home(i).pos
		var look := Vector3.ZERO
		if live:
			look = ball_at(t)
			if i == _chaser and holder == NOBODY and _throw_t == 0.0:
				var u := t
				while u < t + 8.0 and Vector2(flight.at(u).x - p.pos.x, flight.at(u).z - p.pos.z).length() > (u - t) * RUN * 0.95 + 0.3:
					u += 0.1
				to = flight.at(u)
			elif holder == i:
				to = p.pos
			elif i == bowler:
				to = Vector3(0.7, 0, STUMPS + 0.7)
			elif i == keeper:
				to = Vector3(0.2, 0, -STUMPS - 0.7)
			else:
				to = p.pos.lerp(ball_at(t), 0.25)
		elif i == bowler and phase in [PLAY, CALL]:
			to = Vector3(0.9, 0, 6.0)
			look = Vector3(0, 0, -8)
		to.y = 0.0
		steer(p, to, RUN, delta, look)


# ------------------------------------------------------------------ what everybody sees

func _held_at(i: int, t: float) -> Vector3:
	if phase == RUNUP and flight != null:
		return hand_of(bowler)
	return super(i, t)


func ball_at(t: float) -> Vector3:
	if flight != null and before == null and not hit and t < flight.t0:
		return hand_of(bowler)
	return super(t)


func _in_hand(i: int, pose: SportPose) -> void:
	var bats := (i == striker or i == partner) and not phase in [GATHER, RESULT, OVER]
	if bats and pose.prop == null:
		pose.give(bat())
	elif not bats and pose.prop != null:
		pose.give(null)
	if pose.act != SportPose.NONE:
		return
	var idle := SportPose.NONE
	if bats:
		var moving := run_t > 0.0 or i != striker or runs > 0
		idle = SportPose.CARRY if moving else (SportPose.BACKLIFT if phase in [RUNUP, PLAY] and not hit else SportPose.STANCE)
		if phase == SETUP and where(i).distance_to(_home(i).pos) > 0.5:
			idle = SportPose.CARRY
	elif not batting_side(i) and phase in [RUNUP, PLAY] and not hit and i != bowler and places[i].speed < 0.3 and places[i].who == 0:
		idle = SportPose.READY
	pose.show_act(idle, 0.0)


func _show(_delta: float) -> void:
	# sounds everybody hears at the right moment on their own clock
	var t := age()
	var b := ball_now()
	var f: BallFlight = b[1]
	if f != null and b[2] != null and phase == PLAY and t >= f.t0 and _heard_bat != seq:
		_heard_bat = seq
		sfx("bat_hit", f.p0, clampf(f.v0.length() * 0.35 - 6.0, -6.0, 3.0))
	if phase != _phase_seen:
		_phase_seen = phase
		var at := my_place()
		if phase == READY and at >= 0 and stand(at).is_empty():      # fielding: look at the batter
			world.cam.yaw = global_rotation.y + yaw_to(Vector3(0, 0, -CREASE) - where(at))
			world.cam.pitch = -0.12
	if call_n != _call_seen:
		_call_seen = call_n
		if call == Call.BOWLED or call == Call.RUN_OUT:
			sfx("stumps", Vector3(0, 0.5, -STUMPS if call == Call.BOWLED else STUMPS), 2.0)
		if call in [Call.FOUR, Call.SIX, Call.BOWLED, Call.CAUGHT, Call.ONE_TIP, Call.RUN_OUT]:
			sfx("gang_cheer", Vector3(0, 2, 0), 2.0 if call != Call.SIX else 5.0)
			games.ground_set(kind).stands.cheer(1.0 if call == Call.SIX else 0.75)
	games.ground_set(kind).stumps_down(phase == CALL and call in [Call.BOWLED, Call.RUN_OUT], call == Call.RUN_OUT)
	var me := my_place()
	var bowling := me >= 0 and me == bowler and phase == READY
	var facing_it: bool = me >= 0 and me == striker and phase in [RUNUP, PLAY] and not hit and flight != null and t < flight.t0 + flight.first_bounce
	_spot.visible = bowling or facing_it
	_spot2.visible = bowling
	if bowling:
		_spot.position = Vector3(_aim.x, 0.07, _aim.y)
		var x := lerpf(0.5, _aim.x, (7.2 + STUMPS) / (7.2 - _aim.y))
		_spot2.position = Vector3(x, 0.07, -STUMPS + 0.3)
	for k in 3:
		_strips[k].visible = me >= 0 and me == striker and (phase in [SETUP, READY] or facing_it)
		(_strips[k].material_override as StandardMaterial3D).albedo_color = Color(TEAM_COLOURS[0], 0.5) if k == _pick + 1 else Color(1, 1, 1, 0.13)
	if facing_it:
		var p := flight.at(flight.t0 + flight.first_bounce)
		_spot.position = Vector3(p.x, 0.07, p.z)


# ------------------------------------------------------------------ my turn

func _play(delta: float, inp: PlayerInput) -> void:
	var me := my_place()
	var t := age()
	if me == striker and phase in [RUNUP, PLAY] and not hit and _swung != seq and flight != null:
		if absf(inp.move.x) > 0.4:
			_pick = int(signf(inp.move.x))
		elif inp.move.y < -0.4:
			_pick = 0
		var meets := flight.passes_z(MEETS)
		var too_long := meets < INF and t >= meets - SWING_T + HANGS_ON
		if (inp.jump_held or inp.fire) and not too_long:
			_held_back = minf(maxf(_held_back, 0.0) + delta / FULL_T, 1.0)
		elif _held_back >= 0.0:
			if t > flight.t0 - 0.1:
				_swing(t, _pick, _held_back)
			_held_back = -1.0            # let go before the ball was bowled: no harm done
			return
	elif me != striker or phase != PLAY:
		_held_back = -1.0
		_pick = 0
	if phase == PLAY and (me == striker or me == partner and places[striker].who == 0) and hit and (inp.jump or inp.interact or inp.fire_pressed) and t > _hit_shown() + 0.3:
		ask(RUN_ON)
	if me == bowler and phase == READY:
		_aim.x = clampf(_aim.x - inp.move.x * -1.3 * delta, -1.3, 1.3)
		_aim.y = clampf(_aim.y - inp.move.y * 3.2 * delta, -5.8, 1.0)
		if inp.fire and _pull < 0.0 and inp.fire_pressed:
			_pull = 0.0
		elif inp.fire and _pull >= 0.0:
			_pull += delta / 1.1
		elif _pull >= 0.0:
			var power := pingpong(_pull, 1.0)
			_pull = -1.0
			# too greedy and it slips
			var slip := maxf(power - 0.9, 0.0) * 6.0 * (1.0 if _rng.randf() < 0.5 else -1.0)
			_i_do(SportPose.BOWL)
			ask(BOWL, Vector3(_aim.x + slip, power, _aim.y), Vector3(inp.move.x, 0, 0))
	elif me != bowler or phase != READY:
		_pull = -1.0
	if holder == me and phase == PLAY and inp.fire_pressed:
		var look: Vector3 = global_basis.inverse() * -world.cam.camera.global_basis.z
		_i_do(SportPose.THROW)
		ask(THROW_IN, Vector3(0, 0, 1.0 if look.z > 0.0 else -1.0))


func _hit_shown() -> float:
	return flight.t0 if flight != null else 0.0


func _swing(t: float, side: int, power: float) -> void:
	var loft := power >= IN_THE_AIR
	var s := strike(flight, t, side, power, _rng.randf_range(-1.0, 1.0), _ball_rules())
	_swung = seq
	_i_do(SportPose.LOFT if loft else SportPose.SWING, t)
	_said_t = t
	var late: float = s.late
	if not reads(flight, side) and absf(late) < 0.20:
		_said = "WRONG SIDE: THAT WAS %s" % LANE_KEYS[lane_of(flight) + 1]
	elif s.q == 0.0:
		_said = "MISSED: " + ("TOO EARLY" if late < 0.0 else "TOO LATE")
	else:
		_said = "PERFECT!" if s.q == 1.0 else ("A LITTLE " if s.q > 0.7 else "") + ("EARLY" if late < 0.0 else "LATE")
	var n := (1 if loft else 0) | (2 if s.has("flight") else 0)
	var f: BallFlight = s.get("flight")
	if f != null:
		_mine_first({"holder": NOBODY, "flight": f, "before": flight})
	var was := flight
	ask(HIT, f.p0 if f != null else Vector3.ZERO, f.v0 if f != null else Vector3.ZERO, f.t0 - SWING_T if f != null else t, n)
	if ruling():
		_swung = seq
	elif f != null and flight == was:
		pass


## Behind the batter, behind the bowler, or from the side for whoever waits.
func eye(delta: float) -> Dictionary:
	var me := my_place()
	if me < 0 or phase in [GATHER, BREAK, RESULT, OVER]:
		return {}
	var b := ball_at(age())
	if me == striker or me == partner:
		# over the batter's right shoulder, so that he hides none of the three sides
		var at := Vector3(-0.75, 2.75, -11.6) if me == striker else Vector3(-0.15, 2.15, -11.0)
		var want := Vector3(-0.05, 0.2, 5.0)
		if hit and phase in [PLAY, CALL]:
			want = b + Vector3(0, 0.5, 0)
			at = Vector3(-0.15, 4.8, -15.0)
		_eye_to = _eye_to.lerp(want, 1.0 - exp(-7.0 * delta)) if _eye_to.distance_to(want) < 80.0 else want
		if _eye_to.distance_to(at) < 3.0:
			_eye_to = at + (_eye_to - at).normalized() * 3.0
		return {"at": at, "to": _eye_to, "fov": 48.0 if not hit else 56.0}
	if batting_side(me):
		var want := b.lerp(Vector3.ZERO, 0.4)
		_eye_to = _eye_to.lerp(want, 1.0 - exp(-4.0 * delta))
		return {"at": Vector3(23.0, 6.5, -15.0), "to": _eye_to, "fov": 46.0}
	if me == bowler and (phase in [SETUP, READY, RUNUP] or phase == PLAY and not hit):
		_eye_to = Vector3(0, 0.3, -6.5)
		return {"at": Vector3(-0.55, 2.7, 17.6), "to": _eye_to, "fov": 40.0}
	return {}


func paint(h: Control, u: float) -> void:
	var me := my_place()
	var vs: Vector2 = h.get_viewport_rect().size
	if phase == GATHER:
		return
	var o: int = balls[batting]
	var line := "%s  %d/%d    %d.%d overs" % [TEAMS[batting], score[batting], wkts[batting], o / 6, o % 6]
	var under := ""
	if innings == 1 and winner < 0:
		under = "%d to win off %d" % [maxi(target() - score[batting], 0), balls_left()]
	elif innings == 0:
		under = "%d overs each, everybody bats" % OVERS
	h.board(u, line, under, TEAM_COLOURS[batting])
	if phase in [SETUP, READY, RUNUP, PLAY]:
		h.small(Vector2(vs.x * 0.5, 92 * u), "%s*  %d (%d)     %s  %d (%d)     bowling: %s" % [called(striker), made[striker], faced[striker],
			called(partner), made[partner], faced[partner], called(bowler)], u)
	if phase == CALL and call != Call.NONE:
		var txt: String = SAID.get(call, "%d RUN%s" % [runs, "" if runs == 1 else "S"])
		h.big(txt, u, Color(0.98, 0.85, 0.45) if call in [Call.FOUR, Call.SIX, Call.RUNS] else GameHud.CREAM)
	elif phase == BREAK:
		h.big("%s NEED %d" % [TEAMS[1 - batting], score[batting] + 1], u, TEAM_COLOURS[1 - batting])
	elif phase == RESULT:
		h.big("IT'S A TIE!" if winner == 2 else TEAMS[winner] + " WIN!", u, Color(0.98, 0.85, 0.45) if winner == 2 else TEAM_COLOURS[winner])
		var best := 0
		for i in PLACES:
			if made[i] > made[best]:
				best = i
		h.small(Vector2(vs.x * 0.5, vs.y * 0.44), "Best bat: %s, %d off %d" % [called(best), made[best], faced[best]], u)
	if me < 0:
		return
	if age() - _said_t < 1.1:
		h.mid(_said, u, Color(0.6, 0.95, 0.6) if _said.begins_with("PERFECT") else Color(1.0, 0.8, 0.45))
	var t: bool = h.touch
	if me == striker:
		if phase in [SETUP, READY, RUNUP] or phase == PLAY and not hit:
			h.keys([["Hold JUMP" if t else "Hold Space", "Power. Let go to hit"], ["Stick" if t else "A  S  D", "Left, middle, right: where the ball lands"]], u)
			_paint_lanes(h, u)
		elif phase == PLAY:
			h.keys([["JUMP" if t else "Space", "Run!"]], u)
	elif me == partner:
		h.keys([["JUMP" if t else "Space", "Run!"]] if places[striker].who == 0 and hit else [["", "%s has the strike. You run when they run." % called(striker)]], u)
	elif batting_side(me):
		h.keys([["", "You are out. Shout advice." if is_out(me) else "You bat next. Pads are for cowards."]], u)
	elif me == bowler and phase in [SETUP, READY]:
		h.keys([["Stick" if t else "W A S D", "Where it lands"], ["FIRE" if t else "Left mouse", "Hold for speed, let go to bowl"], ["Stick" if t else "A  D", "Held as you let go: swing"]], u)
		if _pull >= 0.0:
			h.power(pingpong(_pull, 1.0), u, 0.6, 0.9)
	elif holder == me and phase == PLAY:
		h.keys([["FIRE" if t else "Left mouse", "Throw at the stumps you look at"]], u)
	elif phase in [SETUP, READY, RUNUP, PLAY]:
		h.keys([["", "You are fielding. Run to the ball: you catch it if you are under it."]], u)
		if hit and phase == PLAY:
			h.arrow(ball_at(age()), self, u)


## A, S and D at the far end of their strips, and the power while I hold it.
func _paint_lanes(h: Control, u: float) -> void:
	for k in 3:
		var p: Vector2 = h.see(global_transform * Vector3(LANE_X[k], 0.1, 0.15))
		if p != Vector2.INF:
			h.cap(p, "<^>"[k] if h.touch else LANE_KEYS[k], u, k == _pick + 1)
	if _held_back >= 0.0:
		h.power(_held_back, u, IN_THE_AIR, 1.0)


# ------------------------------------------------------------------ on the line

func _say(w: NetPack.Writer) -> void:
	w.u8(innings)
	w.u8(batting)
	for k in 2:
		w.u16(score[k])
		w.u8(wkts[k])
		w.u8(balls[k])
	for x: int in [striker, partner, bowler, keeper, out]:
		w.u8(x)
	for i in PLACES:
		w.u8(made[i])
		w.u8(faced[i])
	w.u8(runs)
	w.u32(BallFlight.ms(run_t))
	w.u8((1 if more else 0) | (2 if hit else 0))
	w.u8(call)
	w.u8(call_n)
	w.u8(winner + 1)


func _hear(r: NetPack.Reader) -> void:
	innings = mini(r.u8(), 1)
	batting = mini(r.u8(), 1)
	for k in 2:
		score[k] = r.u16()
		wkts[k] = r.u8()
		balls[k] = r.u8()
	striker = r.u8() % PLACES
	partner = r.u8() % PLACES
	bowler = r.u8() % PLACES
	keeper = r.u8() % PLACES
	out = r.u8()
	for i in PLACES:
		made[i] = r.u8()
		faced[i] = r.u8()
	runs = r.u8()
	run_t = r.u32() / 1000.0
	var fl := r.u8()
	more = fl & 1 != 0
	hit = fl & 2 != 0
	call = mini(r.u8(), Call.size() - 1) as Call
	call_n = r.u8()
	winner = mini(r.u8(), 3) - 1
	if hit and flight != null:
		_hit_t = flight.t0
	# enough to carry on if the umpire goes
	_queue = _batting_order().filter(func(i: int) -> bool: return i != striker and i != partner)
	_judged = false
