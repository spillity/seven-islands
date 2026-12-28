class_name CarromMatch
extends GroundMatch
## Carrom for four round a big board in the yard beside Adi's building, by the
## rules everybody plays at home: whatever you pot is yours. Black 10, white 20,
## the queen 50 if you pot another coin with her or straight after, or else she
## goes back. Pot and you go again; pot the striker and you lose 10 and the turn.
##
## The strike is what goes over the line; every computer rolls the same coins
## from it (CarromSim), and the umpire's board counts once they lie still.

enum { AIM = 10, STRIKE }
enum { TURN = 1, SHOT, RESULT }
enum Call { NONE, POT, QUEEN, COVERED, BACK, FOUL }

const SEATS := 4
const TOP := 0.84                      ## m: the board above the ground
const LINE := 0.468                    ## the line one strikes from, off the middle
const SLIDE := 0.40                    ## how far to the side along it
const STANDS := 1.10
const PATIENCE := 22.0                 ## s, then a computer strikes for you
const LENGTH := 600.0
const WIDEST := 1.25                   ## radians off straight ahead
const COLOURS := [Color(0.13, 0.66, 0.63), Color(0.95, 0.50, 0.16), Color(0.86, 0.26, 0.42), Color(0.45, 0.45, 0.90)]
const WORTH := {"queen": 50, "white": 20, "black": 10}

var coins := PackedVector2Array()      ## INF: potted
var points := [0, 0, 0, 0]
var turn := 0
var owing := false                     ## whoever's turn it is has the queen and must cover her
var strike_x := 0.0                    ## where the striker lies on the line, in the seat's own sense
var strike_v := Vector2.ZERO
var call := Call.NONE
var call_n := 0
var began := 0.0
## the umpire's
var _think_t := 0.0
var _plan := {}
## every screen's
var sim := CarromSim.new()
var _sim_of := -1                      ## the strike `sim` belongs to, by its time
var _aims := {}                        ## place -> [x, way, power, when], as friends move the striker about
var _my_x := 0.0
var _my_way := 0.0
var _pull := -1.0
var _sent := -1.0                      ## when I struck, until the umpire has said so
var _discs: Array[MeshInstance3D] = []
var _drawn := PackedVector2Array()
var _falls := {}                       ## disc -> [when, where]: going down a pocket
var _phase_seen := -1.0
var _tick := 0
var _laid := false
var _aim_told := []


func _ready() -> void:
	title = "Carrom"
	_table()


func seats() -> int:
	return SEATS


func colour_of(i: int) -> Color:
	return COLOURS[i % SEATS]


func _order_in(t: int) -> Array:
	return [t, t + 2]


## Beside the table: in the middle is the table itself.
func settle_height() -> void:
	if _grounded:
		return
	var by := global_position + Vector3(0, 0, 1.5)
	var y := Footing.height(get_world_3d().direct_space_state, by)
	if y != by.y:
		global_position.y = y
		_grounded = true


func _begin() -> void:
	coins = CarromSim.opening()
	points = [0, 0, 0, 0]
	turn = 0
	owing = false
	strike_x = 0.0
	call = Call.NONE
	call_n = 0
	_plan = {}
	_aims = {}
	_my_x = 0.0
	_my_way = 0.0
	_pull = -1.0
	_sent = -1.0
	_sim_of = -1
	_falls = {}
	_drawn = coins.duplicate()
	_drawn.append(Vector2(0, LINE))
	_phase_seen = -1.0


## Round the table, everybody looking at the middle.
func spot(i: int) -> Vector3:
	var p := turned(Vector2(0.0, STANDS), i)
	return Vector3(p.x, 0, p.y)


func stand(i: int) -> Dictionary:
	return {"pos": spot(i), "yaw": yaw_to(-spot(i)), "exact": true}


func _line_up() -> void:
	for i in PLACES:
		places[i].pos = spot(i)
		places[i].yaw = yaw_to(-spot(i))


## From a seat's own view (y towards the player) to the board's, and back.
static func turned(p: Vector2, seat: int) -> Vector2:
	match seat % 4:
		1: return Vector2(p.y, -p.x)
		2: return -p
		3: return Vector2(-p.y, p.x)
	return p


static func from_seat(p: Vector2, seat: int) -> Vector2:
	return turned(p, 4 - seat % 4)


static func worth(coin: int) -> int:
	return WORTH.queen if coin == 0 else (WORTH.white if coin % 2 == 1 else WORTH.black)


# ------------------------------------------------------------------ the umpire

func _to(what: int) -> void:
	phase = what
	phase_t = age()


func _rule(_delta: float) -> void:
	var t := age()
	for i in PLACES:
		places[i].pos = spot(i)
		places[i].yaw = yaw_to(-spot(i))
	match phase:
		GATHER:
			if t - phase_t > (12.0 if not online.friends.is_empty() else 5.0):
				began = t
				_next(_rng.randi() % SEATS)
		TURN:
			if places[turn].who == 0:
				if _plan.is_empty():
					_plan = plan(coins, turn, _rng)
					_think_t = t + _rng.randf_range(1.5, 2.6)
				strike_x = move_toward(strike_x, _plan.x, _delta * 0.6)
				if t > _think_t and is_equal_approx(strike_x, _plan.x):
					_strike(turn, _plan.x, _plan.v, t)
			elif t - phase_t > PATIENCE:
				var p := plan(coins, turn, _rng)
				_strike(turn, p.x, p.v, t)
		SHOT:
			if _sim_of == BallFlight.ms(phase_t) and not sim.moving and t - phase_t > 0.5 + sim.steps * CarromSim.DT:
				_settle()
		RESULT:
			if t - phase_t > 10.0:
				_to(OVER)
		OVER:
			if t - phase_t > 1.0:
				close()


func _next(seat: int) -> void:
	turn = seat
	strike_x = 0.0
	_plan = {}
	_to(TURN)


func _strike(i: int, x: float, v: Vector2, t: float) -> void:
	strike_x = clampf(x, -SLIDE, SLIDE)
	strike_v = v.limit_length(CarromSim.TOP_SPEED)
	do_act(i, SportPose.FLICK)
	phase = SHOT
	phase_t = BallFlight.ms(t) / 1000.0
	_roll()


## What the coins that fell mean.
func _settle() -> void:
	coins = sim.board()
	var got := sim.potted.filter(func(c: int) -> bool: return c != CarromSim.STRIKER)
	var foul := sim.potted.has(CarromSim.STRIKER)
	var others := got.filter(func(c: int) -> bool: return c != 0)
	call = Call.NONE
	call_n = 0
	for c: int in others:
		call_n += worth(c)
	if not others.is_empty():
		call = Call.POT
	var last_one := range(1, CarromSim.STRIKER).all(func(c: int) -> bool: return coins[c] == Vector2.INF)
	if owing or got.has(0):
		if not foul and (not others.is_empty() or last_one):
			call_n += WORTH.queen
			call = Call.COVERED
			owing = false
		elif got.has(0) and not foul:
			owing = true
			call = Call.QUEEN
		else:                              # nobody has covered her: back to the middle
			owing = false
			coins[0] = _free_spot()
			call = Call.BACK
	points[turn] += call_n
	if foul:
		points[turn] = maxi(points[turn] - 10, 0)
		call = Call.FOUL
	if coins.count(Vector2.INF) == CarromSim.STRIKER and not owing or age() - began > LENGTH:
		var top: int = points.max()
		for i in SEATS:
			do_act(i, SportPose.CHEER if points[i] == top else SportPose.SAD)
		_to(RESULT)
		return
	_next(turn if not foul and not got.is_empty() else (turn + 1) % SEATS)


## The middle, or as near to it as there is room.
func _free_spot() -> Vector2:
	for ring in 12:
		for k in 12:
			var p := Vector2.from_angle(k * TAU / 12.0) * ring * 0.03
			if not range(1, CarromSim.STRIKER).any(func(c: int) -> bool: return coins[c] != Vector2.INF and coins[c].distance_to(p) < CarromSim.COIN_R * 2.02):
				return p
	return Vector2.ZERO


## The strike a computer player tries: {x, v}, in the seat's own view. It looks
## for a coin with a clear way to a pocket and a clear way to it, and its hand
## is not perfectly steady.
static func plan(at: PackedVector2Array, seat: int, rng: RandomNumberGenerator, shake := 0.022) -> Dictionary:
	var here := PackedVector2Array()
	for p in at:
		here.append(p if p == Vector2.INF else from_seat(p, seat))
	var best := {"x": rng.randf_range(-0.2, 0.2), "good": 0.0, "aim": Vector2.ZERO, "far": 1.6}
	var mid := Vector2.ZERO
	var n := 0
	for p in here:
		if p != Vector2.INF:
			mid += p
			n += 1
	if n > 0:
		best.aim = mid / n
	if n == CarromSim.STRIKER:             # the break
		best.far = 3.2
	for c in here.size():
		if here[c] == Vector2.INF:
			continue
		for k in 4:
			var pk := CarromSim.pocket(k)
			var run := pk - here[c]
			var way := run.normalized()
			var ghost := here[c] - way * (CarromSim.COIN_R + CarromSim.STRIKER_R)
			if ghost.y > LINE - 0.05 or not _way_clear(here, here[c], pk, c, CarromSim.COIN_R):
				continue
			for s in 5:
				var from := Vector2((s - 2) * SLIDE * 0.5, LINE)
				var hit := (ghost - from).normalized()
				var cut := hit.dot(way)
				if cut < 0.35 or absf(hit.angle_to(Vector2.UP)) > WIDEST or not _way_clear(here, from, ghost, c, CarromSim.STRIKER_R):
					continue
				var good := cut * cut / (0.5 + run.length() + from.distance_to(ghost) * 0.6) * (1.25 if c == 0 or c % 2 == 1 else 1.0)
				if good > best.good:
					best = {"x": from.x, "good": good, "aim": ghost, "far": from.distance_to(ghost) + run.length() / (cut * cut) + 0.35}
	var way_to: Vector2 = (best.aim - Vector2(best.x, LINE)).normalized().rotated(rng.randfn(0.0, shake))
	var speed := clampf(sqrt(2.0 * CarromSim.SLOWS * float(best.far)) * rng.randf_range(1.05, 1.3), 1.2, 4.6)
	return {"x": best.x, "v": way_to * speed, "good": best.good}


static func _way_clear(at: PackedVector2Array, a: Vector2, b: Vector2, but: int, r: float) -> bool:
	for i in at.size():
		if i != but and at[i] != Vector2.INF and Geometry2D.get_closest_point_to_segment(at[i], a, b).distance_to(at[i]) < r + CarromSim.COIN_R:
			return false
	return true


func _busy_place(i: int) -> bool:
	return i == turn and phase in [TURN, SHOT]


func _told(i: int, op: int, a: Vector3, _b: Vector3, t: float, _n: int) -> void:
	_overheard(i, op, a, _b, t, _n)
	if op == STRIKE and phase == TURN and i == turn:
		_strike(i, a.x, Vector2(a.y, a.z), clampf(t, age() - 0.6, age()))


func _overheard(i: int, op: int, a: Vector3, _b: Vector3, _t: float, _n: int) -> void:
	if op == AIM:
		_aims[i] = [clampf(a.x, -SLIDE, SLIDE), clampf(a.y, -WIDEST, WIDEST), clampf(a.z, 0.0, 1.0), age()]


# ------------------------------------------------------------------ the coins, everywhere

## Sets the coins off from the strike as it stands.
func _roll() -> void:
	_sim_of = BallFlight.ms(phase_t)
	sim.start(coins, turned(Vector2(strike_x, LINE), turn), turned(strike_v, turn))


func tick(delta: float) -> void:
	super(delta)
	if on() and phase == SHOT and _sim_of != BallFlight.ms(phase_t):
		_roll()
	if on() and (phase == SHOT or _sent > 0.0) and _sim_of >= 0 and sim.moving:
		sim.run_to(age() - _sim_of / 1000.0, 200)
	if not on() or my_place() < 0:
		return
	_tick += 1
	var now := [snappedf(_my_x, 0.002), snappedf(_my_way, 0.004), snappedf(charge(), 0.02)]
	if my_place() == turn and phase == TURN and _tick % 4 == 0 and now != _aim_told:
		_aim_told = now
		ask(AIM, Vector3(now[0], now[1], now[2]))


# ------------------------------------------------------------------ me

## Held, the power swings up and down: let go at the right moment.
func charge() -> float:
	return 0.0 if _pull < 0.0 else 1.0 - absf(fposmod(_pull / 0.95, 2.0) - 1.0)


static func speed_of(power: float) -> float:
	return 0.75 + (CarromSim.TOP_SPEED - 0.75) * pow(power, 1.7)


func my_turn() -> bool:
	return my_place() == turn and phase == TURN and _sent < 0.0


func _play(delta: float, inp: PlayerInput) -> void:
	if not my_turn():
		_pull = -1.0
		return
	if _pull < 0.0:
		_my_x = clampf(_my_x + inp.move.x * 0.55 * delta, -SLIDE, SLIDE)
	_my_way = clampf(_my_way + inp.look.x * 0.45, -WIDEST, WIDEST)
	if inp.aim:
		_pull = -1.0
	elif inp.fire_pressed:
		_pull = 0.0
	elif _pull >= 0.0 and inp.fire:
		_pull += delta
	elif _pull >= 0.0:
		var v := Vector2.UP.rotated(_my_way) * speed_of(charge())
		_pull = -1.0
		_i_do(SportPose.FLICK)
		var say := Vector3(_my_x, v.x, v.y)       # as it will arrive, to the last digit
		var t := BallFlight.ms(age()) / 1000.0
		ask(STRIKE, say, Vector3.ZERO, t)
		if not ruling():
			_sent = age()
			_sim_of = BallFlight.ms(t)
			sim.start(coins, turned(Vector2(clampf(say.x, -SLIDE, SLIDE), LINE), turn), turned(Vector2(say.y, say.z).limit_length(CarromSim.TOP_SPEED), turn))


func eye(_delta: float) -> Dictionary:
	var me := my_place()
	var at := turned(Vector2(_my_x * 0.25, 1.02), me)
	var to := turned(Vector2(_my_x * 0.08, 0.10), me)
	return {"at": Vector3(at.x, TOP + 1.12, at.y), "to": Vector3(to.x, TOP, to.y), "fov": 56.0}


func _in_hand(_i: int, pose: SportPose) -> void:
	if pose.act == SportPose.NONE:
		pose.show_act(SportPose.CARROM, 0.0)


# ------------------------------------------------------------------ the table

static func _flat(m: MeshBuilder, a: Vector2, b: Vector2, w: float, col: Color, y := 0.002) -> void:
	var side := (b - a).normalized().orthogonal() * w * 0.5
	m.face(Vector3(a.x + side.x, y, a.y + side.y), Vector3(b.x + side.x, y, b.y + side.y), Vector3(b.x - side.x, y, b.y - side.y), Vector3(a.x - side.x, y, a.y - side.y), col, true)


static func _round(m: MeshBuilder, c: Vector2, r: float, w: float, col: Color, y := 0.002, from := 0.0, to := TAU) -> void:
	var n := maxi(int(28.0 * (to - from) / TAU), 6)
	for i in n:
		_flat(m, c + Vector2.from_angle(lerpf(from, to, float(i) / n)) * r, c + Vector2.from_angle(lerpf(from, to, float(i + 1) / n)) * r, w, col, y)


static func _disc_on(m: MeshBuilder, c: Vector2, r: float, col: Color, y: float) -> void:
	for i in 10:                           # two slices a time: a real four-sided face, so it knows which way is up
		var p: Array = range(3).map(func(k: int) -> Vector2: return Vector2.from_angle((i * 2 + k) * TAU / 20.0) * r + c)
		m.face(Vector3(c.x, y, c.y), Vector3(p[2].x, y, p[2].y), Vector3(p[1].x, y, p[1].y), Vector3(p[0].x, y, p[0].y), col, true)


func _table() -> void:
	var m := MeshBuilder.new()
	var h := CarromSim.HALF
	var ply := Color(0.60, 0.40, 0.19)
	var frame_col := Color(0.20, 0.09, 0.05)
	var ink := Color(0.13, 0.08, 0.06)
	var red := Color(0.72, 0.14, 0.10)
	m.box(Vector3(0, -0.02, 0), Vector3(h * 2.0, 0.04, h * 2.0), ply)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * (h + 0.045), 0.0, 0), Vector3(0.09, 0.075, h * 2.0 + 0.18), frame_col)
		m.box(Vector3(0, 0.0, s * (h + 0.045)), Vector3(h * 2.0, 0.075, 0.09), frame_col)
		for z: float in [-1.0, 1.0]:                                   # a trestle under it
			m.beam(Vector3(s * 0.5, -0.04, z * 0.5), Vector3(s * 0.58, -TOP, z * 0.58), 0.06, Color(0.42, 0.28, 0.16))
		m.beam(Vector3(s * 0.55, -0.5, -0.55), Vector3(s * 0.55, -0.5, 0.55), 0.04, Color(0.42, 0.28, 0.16))
	for k in 4:
		var p := CarromSim.pocket(k)
		_disc_on(m, p, CarromSim.POCKET_R, Color(0.02, 0.015, 0.015), 0.004)
		_round(m, p, CarromSim.POCKET_R + 0.004, 0.010, frame_col, 0.006)
		var inward := -p.normalized()
		_flat(m, p + inward * 0.12, p + inward * 0.42, 0.006, ink)
		_round(m, p + inward * 0.42, 0.035, 0.006, ink, 0.002, inward.angle() + 0.6, inward.angle() + TAU - 0.6)
	for seat in 4:
		for off: float in [-CarromSim.STRIKER_R, CarromSim.STRIKER_R]:
			_flat(m, turned(Vector2(-SLIDE, LINE + off), seat), turned(Vector2(SLIDE, LINE + off), seat), 0.008 if off > 0.0 else 0.005, ink)
		for s: float in [-1.0, 1.0]:
			_disc_on(m, turned(Vector2(s * SLIDE, LINE), seat), CarromSim.STRIKER_R * 0.8, red, 0.004)
			_round(m, turned(Vector2(s * SLIDE, LINE), seat), CarromSim.STRIKER_R, 0.006, ink, 0.006)
	_round(m, Vector2.ZERO, 0.150, 0.007, ink)
	_round(m, Vector2.ZERO, 0.160, 0.005, red)
	_disc_on(m, Vector2.ZERO, CarromSim.COIN_R, red, 0.004)
	for k in 8:
		_flat(m, Vector2.from_angle(k * TAU / 8.0) * 0.05, Vector2.from_angle(k * TAU / 8.0) * 0.145, 0.008, red if k % 2 == 0 else ink)
	var mi := MeshInstance3D.new()
	mi.mesh = m.build(GroundSet.paint(true))
	mi.position.y = TOP
	mi.visibility_range_end = 90.0
	add_child(mi)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, TOP, 1.5)
	shape.shape = box
	shape.position.y = TOP * 0.5
	body.add_child(shape)
	add_child(body)
	var looks := [_coin(Color(0.80, 0.10, 0.16), CarromSim.COIN_R), _coin(Color(0.88, 0.74, 0.46), CarromSim.COIN_R),
		_coin(Color(0.07, 0.055, 0.05), CarromSim.COIN_R), _coin(Color(0.30, 0.62, 0.90), CarromSim.STRIKER_R)]
	for i in CarromSim.DISCS:
		var d := MeshInstance3D.new()
		d.mesh = looks[3 if i == CarromSim.STRIKER else (0 if i == 0 else (1 if i % 2 == 1 else 2))]
		d.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.visibility_range_end = 40.0
		add_child(d)
		_discs.append(d)


## A turned wooden coin: a rim, a groove and a paler middle.
static func _coin(col: Color, r: float) -> ArrayMesh:
	var m := MeshBuilder.new()
	var high := 0.017
	var rings := [[r, 0.0, col.darkened(0.45)], [r, high * 0.8, col.darkened(0.2)], [r * 0.9, high, col], [r * 0.66, high, col.darkened(0.35)],
		[r * 0.58, high * 0.9, col.lightened(0.12)], [0.0, high * 0.95, col.lightened(0.05)]]
	for k in rings.size() - 1:
		for i in 18:
			var a := Vector3(cos(i * TAU / 18.0), 0, sin(i * TAU / 18.0))
			var b := Vector3(cos((i + 1) * TAU / 18.0), 0, sin((i + 1) * TAU / 18.0))
			var lo := Vector3(0, rings[k][1], 0)
			var hi := Vector3(0, rings[k + 1][1], 0)
			m.face(b * rings[k][0] + lo, a * rings[k][0] + lo, a * rings[k + 1][0] + hi, b * rings[k + 1][0] + hi, rings[k + 1][2], true)
	return m.build(GroundSet.paint(true))


func frame(delta: float) -> void:
	super(delta)
	if world._focus().distance_to(global_position) < SEEN and not _grounded and is_inside_tree():
		settle_height()
	if on():
		_laid = false
	elif not _laid:                        # laid out for whoever comes by
		_laid = true
		var at := CarromSim.opening()
		at.append(Vector2(0, LINE))
		for i in CarromSim.DISCS:
			_discs[i].visible = true
			_discs[i].position = Vector3(at[i].x, TOP + 0.007, at[i].y)


## Where the striker lies while somebody makes up their mind.
func _striker_now() -> Vector2:
	var x := strike_x
	if turn == my_place():
		x = _my_x
	elif places[turn].who > 0 and _aims.has(turn):
		x = _aims[turn][0]
	return turned(Vector2(x, LINE), turn)


func _show(delta: float) -> void:
	var t := age()
	if phase_t != _phase_seen:
		_phase_seen = phase_t
		if phase == TURN:
			_my_x = 0.0
			_my_way = 0.0
			_aims.erase(turn)
			_falls = {}
			if turn == my_place():
				sfx("ui_open", Vector3(0, TOP, 0), -6.0)
			if call in [Call.POT, Call.COVERED]:
				sfx("coins", Vector3(0, TOP, 0), 0.0)
			if call in [Call.COVERED, Call.QUEEN]:
				sfx("gang_cheer", Vector3(0, 1.5, 0), -4.0)
		elif phase == RESULT:
			sfx("gang_cheer", Vector3(0, 1.5, 0), 0.0)
	if _sent > 0.0 and (phase == SHOT or t - _sent > 2.5):
		_sent = -1.0
	var rolling := (phase == SHOT or _sent > 0.0) and _sim_of >= 0
	for i in CarromSim.DISCS:
		var p: Vector2
		if rolling:
			p = sim.pos(i)
			if p == Vector2.INF and _drawn[i] != Vector2.INF and not _falls.has(i) and sim.potted.has(i):
				_falls[i] = [t, _nearest_pocket(_drawn[i])]
				sfx("stumps", Vector3(_drawn[i].x, TOP, _drawn[i].y), -8.0)
			_drawn[i] = p
		else:
			p = _striker_now() if i == CarromSim.STRIKER else coins[i]
			# the umpire's word: slide the last hair instead of jumping
			_drawn[i] = p if p == Vector2.INF or _drawn[i] == Vector2.INF or _drawn[i].distance_to(p) > 0.25 else _drawn[i].lerp(p, 1.0 - exp(-14.0 * delta))
			p = _drawn[i]
		var d := _discs[i]
		if p != Vector2.INF:
			d.visible = i != CarromSim.STRIKER or phase != RESULT
			d.position = Vector3(p.x, TOP + 0.007, p.y)
		elif _falls.has(i) and t - _falls[i][0] < 0.25:
			var u: float = (t - _falls[i][0]) / 0.25
			d.visible = true
			d.position = Vector3(_falls[i][1].x, TOP - u * 0.05, _falls[i][1].y)
		else:
			d.visible = false
	for k: Array in sim.knocks:
		if k[0] > 0.25:
			sfx("ui_tap", Vector3(k[1], TOP, k[2]), clampf(k[0] * 5.0 - 14.0, -14.0, 4.0))
	sim.knocks.clear()


static func _nearest_pocket(p: Vector2) -> Vector2:
	var best := CarromSim.pocket(0)
	for k in 4:
		if CarromSim.pocket(k).distance_to(p) < best.distance_to(p):
			best = CarromSim.pocket(k)
	return best


# ------------------------------------------------------------------ the words

func _on_board(p: Vector2) -> Vector3:
	return global_transform * Vector3(p.x, TOP + 0.02, p.y)


func paint(h: Control, u: float) -> void:
	if phase == GATHER:
		return
	var me := my_place()
	var t := age()
	var vs: Vector2 = h.get_viewport_rect().size
	var gold := Color(0.98, 0.85, 0.45)
	h.table(u, "White 20 Black 10 Queen 50", range(SEATS).map(func(i: int) -> Array: return [("> " if i == turn and phase != RESULT else "") + called(i), str(points[i]), COLOURS[i], i == me]))
	if phase == RESULT:
		var top: int = points.max()
		var who := range(SEATS).filter(func(i: int) -> bool: return points[i] == top)
		h.big("YOU WIN!" if who == [me] else " AND ".join(who.map(func(i: int) -> String: return called(i).to_upper())) + (" WINS!" if who.size() == 1 else " WIN!"), u, gold)
		return
	if me < 0:
		return
	var left := PATIENCE - (t - phase_t)
	if phase == TURN and t - phase_t < 1.8 and call != Call.NONE:
		match call:
			Call.POT: h.mid("+%d" % call_n, u, gold)
			Call.QUEEN: h.mid("THE QUEEN!  Now cover her: pot any coin", u, Color(1.0, 0.45, 0.45))
			Call.COVERED: h.mid("QUEEN COVERED!  +%d" % call_n, u, gold)
			Call.BACK: h.mid("Not covered: the queen goes back", u, GameHud.CREAM)
			Call.FOUL: h.mid("Striker in the pocket: -10", u, Color(0.98, 0.42, 0.28))
	elif my_turn():
		h.mid("Cover the queen!" if owing else ("YOUR TURN" if left > 7.0 else "%d" % ceili(left)), u, Color(1.0, 0.45, 0.45) if owing or left < 7.0 else gold)
	elif phase == TURN:
		h.mid("%s to strike" % called(turn), u, Color(GameHud.CREAM, 0.8))
	if not my_turn():
		return
	_guide(h, u)
	var touch: bool = h.touch
	h.keys([["Stick", "Slide"], ["Drag", "Aim"], ["FIRE", "Hold, let go to strike"]] if touch else
		[["A D", "Slide"], ["Mouse", "Aim"], ["Left mouse", "Hold, let go to strike"], ["Right mouse", "Take it back"]], u)
	if _pull >= 0.0:
		h.power(charge(), u, 0.0, 1.0)


## Where the striker would go, what it meets first and where that would go.
func _guide(h: Control, u: float) -> void:
	var from := turned(Vector2(_my_x, LINE), turn)
	var way := turned(Vector2.UP.rotated(_my_way), turn)
	var meets := first_met(coins, from, way)
	var end: Vector2 = from + way * float(meets[0])
	var a: Vector2 = h.see(_on_board(from + way * CarromSim.STRIKER_R))
	var b: Vector2 = h.see(_on_board(end))
	h.draw_dashed_line(a, b, Color(1, 1, 1, 0.85), 2.4 * u, 9.0 * u, true)
	var ring := PackedVector2Array()
	for k in 25:
		ring.append(h.see(_on_board(end + Vector2.from_angle(k * TAU / 24.0) * CarromSim.STRIKER_R)))
	h.draw_polyline(ring, Color(1, 1, 1, 0.8), 1.8 * u, true)
	if meets[1] >= 0:
		var c := coins[meets[1]]
		var off := (c - end).normalized()
		h.draw_line(h.see(_on_board(c)), h.see(_on_board(c + off * (0.06 + 0.16 * maxf(way.dot(off), 0.0)))), Color(0.98, 0.85, 0.45), 3.0 * u, true)


## [how far, which coin or -1 for the edge].
static func first_met(at: PackedVector2Array, from: Vector2, way: Vector2) -> Array:
	var lim := CarromSim.HALF - CarromSim.STRIKER_R
	var far := 3.0
	if absf(way.x) > 1e-5:
		far = minf(far, ((lim if way.x > 0.0 else -lim) - from.x) / way.x)
	if absf(way.y) > 1e-5:
		far = minf(far, ((lim if way.y > 0.0 else -lim) - from.y) / way.y)
	var which := -1
	var reach := CarromSim.STRIKER_R + CarromSim.COIN_R
	for i in at.size():
		if at[i] == Vector2.INF:
			continue
		var d := at[i] - from
		var along := d.dot(way)
		var off := d.length_squared() - along * along
		if along <= 0.0 or off >= reach * reach:
			continue
		var s := along - sqrt(reach * reach - off)
		if s < far and s > 0.0:
			far = s
			which = i
	return [far, which]


# ------------------------------------------------------------------ on the line

func _say(w: NetPack.Writer) -> void:
	for p in coins:
		w.f32(p.x if p != Vector2.INF else 9.0)
		w.f32(p.y if p != Vector2.INF else 9.0)
	for n: int in points:
		w.u16(n)
	w.u8(turn)
	w.u8(1 if owing else 0)
	w.f32(strike_x)
	w.f32(strike_v.x)
	w.f32(strike_v.y)
	w.u8(call)
	w.u8(call_n)
	w.u32(BallFlight.ms(began))


func _hear(r: NetPack.Reader) -> void:
	for i in CarromSim.STRIKER:
		var p := Vector2(r.f32(), r.f32())
		coins[i] = Vector2.INF if absf(p.x) > 1.0 or absf(p.y) > 1.0 else p
	for i in SEATS:
		points[i] = r.u16()
	turn = mini(r.u8(), SEATS - 1)
	owing = r.u8() == 1
	strike_x = clampf(r.f32(), -SLIDE, SLIDE)
	strike_v = Vector2(r.f32(), r.f32()).limit_length(CarromSim.TOP_SPEED)
	call = mini(r.u8(), Call.FOUL) as Call
	call_n = r.u8()
	began = r.u32() / 1000.0
