class_name FishingMatch
extends GroundMatch
## A fishing contest off the quay: three minutes, the heaviest basket wins.
## Cast (hold for how far), wait for the float to go under and not just
## twitch, strike, then bring the fish in without tearing the line. Bubbles on
## the water show where the fish are, and they move.
##
## Everybody fishes on their own computer: what bites is theirs to roll, and
## they tell the others where their float is (LINE) and what they landed
## (LANDED). The umpire keeps the baskets and fishes for the computer players.
## Nobody gets into the water, so the shore stays as closed as it was.

enum { LINE = 10, LANDED }
enum { COUNT = 1, PLAY, RESULT }
enum { READY = 0, CAST, WAIT, BITE, FIGHT, SHOW }      ## what somebody's line is doing

const LENGTH := 180.0
const COUNT_IN := 3.6
const GAP := 1.9                       ## m between two rods
const NEAREST := 7.0
const FARTHEST := 25.0
const FLOAT_Y := BlockGenerator.WATER_Y
const STRIKE_IN := 0.95                ## s the float stays under
const SHOAL_R := 3.6
const SHOAL_FOR := 28.0
const ROD := 2.5
const COLOURS := KiteMatch.COLOURS
## [name on the map, near which point of the shore, which way the water is (yaw)]
const SPOTS := [
	["Darya Darwaza", Vector3(1975.0, 0.0, 5938.0), -PI / 2.0],
	["Sea Curve", Vector3(1163.2, 0.0, 4470.9), 2.214],
	["Machhi Bandar", Vector3(1611.6, 0.0, 6512.2), -2.642],
]
## name, lightest and heaviest in kg, how often, how hard it fights 0..1, colours of back and belly
const FISH := [
	["Bombil", 0.2, 0.6, 20, 0.10, Color(0.86, 0.72, 0.66), Color(0.96, 0.90, 0.86)],
	["Bangda", 0.3, 0.8, 20, 0.22, Color(0.20, 0.42, 0.52), Color(0.86, 0.88, 0.86)],
	["Paplet", 0.4, 1.4, 14, 0.30, Color(0.62, 0.66, 0.72), Color(0.92, 0.93, 0.95)],
	["Kekda", 0.4, 1.3, 9, 0.18, Color(0.70, 0.30, 0.14), Color(0.90, 0.62, 0.38)],
	["Rawas", 1.5, 5.0, 10, 0.55, Color(0.66, 0.62, 0.50), Color(0.94, 0.90, 0.80)],
	["Surmai", 2.0, 8.0, 7, 0.75, Color(0.18, 0.30, 0.46), Color(0.84, 0.87, 0.90)],
	["Golden ghol", 9.0, 22.0, 2, 1.0, Color(0.84, 0.60, 0.16), Color(0.98, 0.86, 0.48)],
	["Somebody's chappal", 0.2, 0.3, 6, 0.03, Color(0.16, 0.36, 0.66), Color(0.90, 0.88, 0.80)],
]
const GHOL := 6
const CHAPPAL := 7


class Rod:
	var does := READY
	var at := Vector3.ZERO             ## the float, in the ground's metres
	var since := 0.0                   ## when that began
	var pull := 0.0                    ## how tight the line is
	var fish := 0
	var kg := 0.0
	var total := 0.0
	var count := 0
	var best := 0.0
	var best_fish := 0
	var seen := Vector3.ZERO
	var bob: MeshInstance3D
	var ripple: MeshInstance3D
	var mind := {}


var spot_no := 0
var rods: Array[Rod] = []
var ev := [0, 0, 0.0, 0.0]             ## the last catch: who, which fish, kg, when
var _quays := {}                       ## how far out each place stands, for each spot
## mine
var _power := -1.0
var _aim := 0.0
var _next := 0.0                       ## when the float does the next thing
var _twitches := 0
var _far := 0.0                        ## m of line still out
var _tired := 0.0
var _side := 0.0                       ## where the fish pulls, -1..1
var _runs := false                     ## it is running off, or having a rest
var _until := 0.0                      ## for this long
var _red := 0.0
var _slack := 0.0
var _says := ""
var _says_t := -9.0
var _bad := false
var _dirty := 0.0
var _phase_seen := -1
var _ev_seen := 0.0
var _shoals: Array[MeshInstance3D] = []
var _reel_t := 0.0


func _ready() -> void:
	title = "Fishing contest"


func shirt_of(i: int) -> Color:
	return COLOURS[i]


func grounds() -> Array:
	return SPOTS.map(func(s: Array) -> Array: return [s[1], "Fishing: " + s[0]])


func is_near(p: Vector3, r: float) -> bool:
	return near_spot(p, r) >= 0


static func near_spot(p: Vector3, r: float) -> int:
	for n in SPOTS.size():
		if Vector2(p.x - SPOTS[n][1].x, p.z - SPOTS[n][1].z).length() < r:
			return n
	return -1


func start_or_join() -> void:
	if not on():
		go_to_spot(maxi(near_spot((world.player as Player).global_position, games.NEAR[kind]), 0))
	super()


func go_to_spot(n: int) -> void:
	if spot_no == n and is_equal_approx(rotation.y, SPOTS[n][2]):
		return
	spot_no = n
	_grounded = false
	transform = Transform3D(Basis(Vector3.UP, SPOTS[n][2]), SPOTS[n][1])


func _begin() -> void:
	for r in rods:
		for n: Node in [r.bob, r.ripple]:
			if n != null:
				n.queue_free()
	rods = []
	for i in PLACES:
		rods.append(Rod.new())
	ev = [0, 0, 0.0, 0.0]
	_ev_seen = 0.0
	_phase_seen = -1
	_power = -1.0
	_aim = 0.0
	_says_t = -9.0


## The edge of the water is not a straight line: each stands where theirs is.
func spot(i: int) -> Vector3:
	if not _quays.has(spot_no):
		var out: Array = []
		var map := MapData.get_map()
		var xf := Transform3D(Basis(Vector3.UP, SPOTS[spot_no][2]), SPOTS[spot_no][1])
		for k in PLACES:
			var x := (k - 3.5) * GAP
			var z := 8.0
			while z > -14.0 and map.is_land_at(xf * Vector3(x, 0, z)):
				z -= 0.25
			out.append(Vector3(x, 0, z + 1.9))
		_quays[spot_no] = out
	return _quays[spot_no][i]


func stand(i: int) -> Dictionary:
	return {"pos": spot(i), "yaw": -_aim if i == my_place() else 0.0, "exact": true}


func settle_height() -> void:
	if _grounded:
		return
	var by := global_transform * (spot(3) + Vector3(0, 0, 0.3))
	var y := Footing.height(get_world_3d().direct_space_state, by)
	if y != by.y:
		global_position.y = y
		_grounded = true


func _line_up() -> void:
	for i in PLACES:
		places[i].pos = spot(i)
		places[i].yaw = 0.0


func time_left() -> float:
	return LENGTH - (age() - phase_t)


func is_water(p: Vector3) -> bool:
	return not MapData.get_map().is_land_at(global_transform * p)


# ------------------------------------------------------------------ where the fish are

## Two shoals off each spot, the same for everybody: by the clock.
func shoal(k: int, t: float) -> Vector3:
	var n := floori(t / SHOAL_FOR + k * 0.5)
	var h := hash([n, k, spot_no])
	for tries in 12:
		var p := Vector3(-8.0 + float(h % 1000) / 1000.0 * 16.0, FLOAT_Y - position.y, -10.0 - float((h / 1000) % 1000) / 1000.0 * 12.0)
		if is_water(p):
			return p
		h = hash(h)
	return Vector3(0, FLOAT_Y - position.y, -16.0)


func in_shoal(p: Vector3, t: float) -> bool:
	return range(2).any(func(k: int) -> bool: return Vector2(p.x - shoal(k, t).x, p.z - shoal(k, t).z).length() < SHOAL_R)


## What bites: [which, kg]. In a shoal the good ones are three times as likely.
static func bites(rng: RandomNumberGenerator, shoal_here: bool) -> Array:
	var odds: Array = FISH.map(func(f: Array) -> float: return float(f[3]) * (3.0 if shoal_here and f[4] > 0.5 else (0.3 if shoal_here and f[4] < 0.05 else 1.0)))
	var pick := rng.randf() * float(odds.reduce(func(a: float, b: float) -> float: return a + b))
	for n in FISH.size():
		pick -= odds[n]
		if pick <= 0.0:
			return [n, lerpf(FISH[n][1], FISH[n][2], pow(rng.randf(), 1.6))]
	return [0, 0.3]


# ------------------------------------------------------------------ the umpire

func _to(what: int) -> void:
	phase = what
	phase_t = age()


func _rule(_delta: float) -> void:
	var t := age()
	for i in PLACES:
		places[i].pos = spot(i)
		places[i].yaw = 0.0
	match phase:
		GATHER:
			if t - phase_t > (12.0 if not online.friends.is_empty() else 5.0):
				_to(COUNT)
		COUNT:
			if t - phase_t > COUNT_IN:
				_to(PLAY)
		PLAY:
			for i in PLACES:
				if places[i].who == 0:
					_computer(i, t)
			if time_left() <= 0.0:
				for i in PLACES:
					rods[i].does = READY
					do_act(i, SportPose.CHEER if i in best() else SportPose.SAD)
				_to(RESULT)
		RESULT:
			if t - phase_t > 9.0:
				_to(OVER)
		OVER:
			if t - phase_t > 1.0:
				close()


func best() -> Array:
	var top: float = rods.map(func(r: Rod) -> float: return r.total).max()
	return range(PLACES).filter(func(i: int) -> bool: return top > 0.0 and is_equal_approx(rods[i].total, top))


func _land(i: int, which: int, kg: float) -> void:
	var r := rods[i]
	kg = snappedf(clampf(kg, 0.1, FISH[which][2]), 0.1)      # as the table shows it, so nobody loses by a hidden gram
	r.total = snappedf(r.total + kg, 0.1)
	r.count += 1
	if kg > r.best:
		r.best = kg
		r.best_fish = which
	ev = [i, which, kg, age()]


## A computer player: patient, lucky now and then, slower than a person who tries.
func _computer(i: int, t: float) -> void:
	var r := rods[i]
	if t < float(r.mind.get("until", 0.0)):
		return
	match r.does:
		READY, SHOW:
			if not r.mind.has("until"):
				r.mind.until = t + _rng.randf_range(0.5, 4.0)
				return
			var to := spot(i) + Vector3(_rng.randf_range(-4.0, 4.0), 0, -_rng.randf_range(9.0, 20.0))
			to.y = FLOAT_Y - position.y
			if not is_water(to):
				return
			r.at = to
			do_act(i, SportPose.CAST)
			_does(r, CAST, t, 0.9)
		CAST:
			_does(r, WAIT, t, _rng.randf_range(6.0, 17.0))
		WAIT:
			var b := bites(_rng, false)
			r.fish = b[0]
			r.kg = b[1]
			_does(r, FIGHT, t, 3.0 + FISH[r.fish][4] * 12.0)
		FIGHT:
			if _rng.randf() < 0.72 - FISH[r.fish][4] * 0.35:
				_land(i, r.fish, r.kg)
				_does(r, SHOW, t, 2.6)
			else:
				_does(r, READY, t, 1.5)


func _does(r: Rod, what: int, t: float, secs: float) -> void:
	r.does = what
	r.since = t
	r.mind.until = t + secs


func _told(i: int, op: int, a: Vector3, b: Vector3, t: float, n: int) -> void:
	_overheard(i, op, a, b, t, n)
	if op == LANDED and phase == PLAY and age() - float(rods[i].mind.get("landed", -9.0)) > 2.0:
		rods[i].mind.landed = age()
		_land(i, clampi(n, 0, FISH.size() - 1), a.x)


func _overheard(i: int, op: int, a: Vector3, b: Vector3, _t: float, n: int) -> void:
	if op != LINE or i == my_place():
		return
	var r := rods[i]
	r.at = Vector3(clampf(a.x, -40, 40), FLOAT_Y - position.y, clampf(a.z, -40, 10))
	if r.does != n:
		r.since = age()
	r.does = clampi(n, 0, SHOW)
	r.pull = clampf(b.x, 0.0, 1.2)
	r.fish = clampi(int(b.y), 0, FISH.size() - 1)
	r.kg = clampf(b.z, 0.0, FISH[r.fish][2])


# ------------------------------------------------------------------ me

func _i_am(what: int) -> void:
	var r := rods[my_place()]
	r.does = what
	r.since = age()
	_dirty = 0.0


func _tell(what: String, bad := false) -> void:
	_says = what
	_says_t = age()
	_bad = bad


func power() -> float:
	return 0.0 if _power < 0.0 else 1.0 - absf(fposmod(_power / 1.0, 2.0) - 1.0)


func _play(delta: float, inp: PlayerInput) -> void:
	if phase != PLAY and phase != COUNT:
		_power = -1.0
		return
	var t := age()
	var me := my_place()
	var r := rods[me]
	delta = minf(delta, 0.2)
	if r.does in [READY, SHOW]:
		_aim = clampf(_aim + inp.look.x * 0.6 + inp.move.x * 0.8 * delta, -0.6, 0.6)
	if phase == COUNT:
		return
	match r.does:
		READY:
			if inp.fire_pressed:
				_power = 0.0
			elif _power >= 0.0 and inp.fire:
				_power += delta
			elif _power >= 0.0:
				_cast(power())
				_power = -1.0
		CAST:
			if t - r.since > 0.95:
				sfx("splash_small", r.at, -2.0)
				_i_am(WAIT)
				_twitches = _rng.randi_range(0, 2)
				_next = t + _rng.randf_range(1.6, 3.6) * (0.55 if in_shoal(r.at, t) else 1.5)
		WAIT:
			if inp.aim:
				_i_am(READY)
			elif inp.fire_pressed:
				if t - r.since > 0.4:
					_tell("Too soon! Wait until it goes right under", true)
					_i_am(READY)
			elif t > _next:
				if _twitches > 0:
					_twitches -= 1
					r.mind.twitch = t
					sfx("wash_dip", r.at, -10.0)
					_next = t + _rng.randf_range(0.9, 2.2)
				else:
					var b := bites(_rng, in_shoal(r.at, t))
					r.fish = b[0]
					r.kg = b[1]
					sfx("splash_small", r.at, 3.0)
					_i_am(BITE)
		BITE:
			if inp.fire_pressed:
				_far = Vector2(r.at.x - spot(me).x, r.at.z - spot(me).z).length()
				_tired = 0.0
				_side = 0.0
				_runs = false
				_until = t + 0.8
				_red = 0.0
				_slack = 0.0
				r.pull = 0.45
				_tell("HOOKED!")
				_i_am(FIGHT)
			elif t - r.since > STRIKE_IN:
				_tell("It took the bait and left", true)
				_i_am(READY)
		FIGHT:
			_fight(r, me, t, delta, inp)
		SHOW:
			if t - r.since > 2.4 or t - r.since > 0.6 and inp.fire_pressed:
				_i_am(READY)


func _cast(p: float) -> void:
	var me := my_place()
	var r := rods[me]
	var from := spot(me)
	var far := lerpf(NEAREST, FARTHEST, p)
	var way := Vector3(sin(_aim), 0, -cos(_aim))
	while far > 3.0 and not is_water(from + way * far):
		far -= 0.5
	if far <= 3.0:
		_tell("No water there", true)
		return
	r.at = from + way * far
	r.at.y = FLOAT_Y - position.y
	_i_do(SportPose.CAST)
	sfx("whoosh", from + Vector3(0, 1.6, 0), -6.0)
	_i_am(CAST)


## Reel in while the line can take it, let go when the fish runs, and lean
## the rod against the side it pulls to.
func _fight(r: Rod, me: int, t: float, dt: float, inp: PlayerInput) -> void:
	var hard: float = FISH[r.fish][4] * lerpf(0.75, 1.0, r.kg / FISH[r.fish][2])
	var fresh := 1.0 - _tired
	if t > _until:                         # rests, then runs again, shorter each time
		_runs = not _runs
		_until = t + (_rng.randf_range(0.7, 1.3) * maxf(fresh, 0.3) if _runs else _rng.randf_range(0.8, 1.8))
		_side = (-1.0 if _rng.randf() < 0.5 else 1.0) if _runs else 0.0
	var against := clampf(-inp.move.x * _side, -1.0, 1.0) if _runs else 0.0
	var tug := hard * (0.35 + 0.65 * fresh) * (1.0 if _runs else 0.25)
	var want := 0.12 + tug * (0.72 - against * 0.34)
	if inp.fire:
		want += 0.42 + hard * 0.12
	r.pull = move_toward(r.pull, want, dt * (1.25 if want > r.pull else 1.5))
	var good := r.pull > 0.30 and r.pull < 0.86
	if inp.fire:
		_far -= dt * (2.1 - 3.0 * tug)
		if t > _reel_t:
			_reel_t = t + 0.16
			sfx("ui_tap", spot(me) + Vector3(0, 1.2, 0), -12.0)
	else:
		_far += dt * tug * 5.0
	_far = clampf(_far, 0.0, FARTHEST + 4.0)
	_tired = clampf(_tired + dt * (0.20 - hard * 0.17) * ((1.0 + maxf(against, 0.0)) if good else 0.35), 0.0, 1.0)
	var way := (r.at - spot(me))
	way.y = 0.0
	way = way.normalized().rotated(Vector3.UP, -_side * dt * 0.35 * fresh)
	if absf(atan2(way.x, -way.z)) > 0.9:
		way = Vector3(sin(signf(way.x) * 0.9), 0, -cos(0.9))
	var at := spot(me) + way * maxf(_far, 2.0)
	r.at = Vector3(at.x, FLOAT_Y - position.y, at.z)
	_red = _red + dt if r.pull > 0.97 else maxf(0.0, _red - dt)
	_slack = _slack + dt if r.pull < 0.16 else 0.0
	if _red > 0.45:
		sfx("gun_click", spot(me) + Vector3(0, 1.4, 0), 4.0)
		_tell("SNAP!  %s got away" % ("Something big" if hard > 0.5 else "It"), true)
		_i_am(READY)
	elif _slack > 1.6:
		_tell("Too slack: it shook off the hook", true)
		_i_am(READY)
	elif _far < 2.6:
		sfx("splash_big", r.at, -4.0)
		_i_am(SHOW)
		ask(LANDED, Vector3(r.kg, 0, 0), Vector3.ZERO, t, r.fish)
		_i_do(SportPose.SHOW)


func tick(delta: float) -> void:
	super(delta)
	var me := my_place()
	if not on() or me < 0 or phase != PLAY:
		return
	_dirty -= delta
	if _dirty <= 0.0 and not ruling():
		var r := rods[me]
		_dirty = 0.12 if r.does == FIGHT else 0.5
		ask(LINE, r.at, Vector3(r.pull, r.fish, r.kg), age(), r.does)


func eye(_delta: float) -> Dictionary:
	var me := my_place()
	var r := rods[me]
	var from := spot(me)
	var way := Vector3(sin(_aim), 0, -cos(_aim))
	if r.does in [WAIT, BITE, FIGHT]:
		way = (r.at - from)
		way.y = 0.0
		way = Vector3(0, 0, -1).slerp(way.normalized(), 0.5)       # half way, so that you see it run
	if r.does == SHOW:                     # round to the front, to see what it is
		return {"at": from + Vector3(1.3, 1.65, -2.3), "to": from + Vector3(-0.1, 1.25, 0), "fov": 50.0}
	var side := Vector3(-way.z, 0, way.x)
	return {"at": from - way * 2.7 + side * 0.95 + Vector3(0, 2.35, 0), "to": from + way * 9.0 + Vector3(0, -0.2, 0), "fov": 52.0 if r.does != FIGHT else 47.0}


# ------------------------------------------------------------------ rods, floats and fish, everywhere

static var _meshes := {}


static func rod_mesh() -> ArrayMesh:
	if not _meshes.has("rod"):
		var m := MeshBuilder.new()
		m.beam(Vector3(0, 0.35, 0), Vector3(0, -0.4, 0), 0.05, Color(0.20, 0.13, 0.09))
		m.beam(Vector3(0, -0.4, 0), Vector3(0, -1.5, 0), 0.030, Color(0.72, 0.52, 0.28))
		m.beam(Vector3(0, -1.5, 0), Vector3(0, -ROD, 0), 0.016, Color(0.86, 0.68, 0.40))
		m.box(Vector3(0, -0.12, 0.07), Vector3(0.07, 0.10, 0.10), Color(0.75, 0.18, 0.14))
		_meshes["rod"] = m.build(GroundSet.paint(true))
	return _meshes["rod"]


## A fish lying along y, its head at the top; crabs and chappals their own way.
static func fish_mesh(which: int) -> ArrayMesh:
	if _meshes.has(which):
		return _meshes[which]
	var m := MeshBuilder.new()
	var back: Color = FISH[which][5]
	var belly: Color = FISH[which][6]
	if which == CHAPPAL:
		m.box(Vector3(0, 0, 0), Vector3(0.10, 0.27, 0.025), back)
		m.beam(Vector3(0, 0.09, 0.02), Vector3(-0.05, -0.02, 0.05), 0.02, belly)
		m.beam(Vector3(0, 0.09, 0.02), Vector3(0.05, -0.02, 0.05), 0.02, belly)
	elif FISH[which][0] == "Kekda":
		m.box(Vector3(0, 0, 0), Vector3(0.20, 0.14, 0.07), back)
		m.box(Vector3(0, 0, 0.03), Vector3(0.14, 0.09, 0.05), belly)
		for s: float in [-1.0, 1.0]:
			for k in 3:
				m.beam(Vector3(s * 0.09, -0.04 + k * 0.035, 0), Vector3(s * 0.19, -0.10 + k * 0.05, 0.02), 0.018, back)
			m.beam(Vector3(s * 0.09, 0.06, 0), Vector3(s * 0.15, 0.15, 0.02), 0.03, back)
			m.box(Vector3(s * 0.13, 0.19, 0.02), Vector3(0.05, 0.09, 0.035), belly)
	else:
		var deep := 0.62 if FISH[which][0] == "Paplet" else (0.20 if FISH[which][0] == "Bombil" else 0.30)
		# along the body: where, half its depth, half its thickness
		var ribs := [[0.25, 0.01, 0.01], [0.19, 0.32, 0.5], [0.08, 0.5, 0.75], [-0.05, 0.46, 0.65], [-0.17, 0.2, 0.3], [-0.22, 0.09, 0.12]]
		for k in ribs.size() - 1:
			for n in 8:
				var pts: Array[Vector3] = []
				for q: Array in [[ribs[k], n], [ribs[k], n + 1], [ribs[k + 1], n + 1], [ribs[k + 1], n]]:
					var a: float = q[1] * TAU / 8.0
					pts.append(Vector3(cos(a) * q[0][1] * deep * 0.5, q[0][0], sin(a) * q[0][2] * 0.075))
				m.face(pts[3], pts[2], pts[1], pts[0], back if cos((n + 0.5) * TAU / 8.0) > 0.0 else belly, true)
		m.face(Vector3(0, -0.21, 0), Vector3(-0.09, -0.32, 0), Vector3(0, -0.27, 0), Vector3(0.09, -0.32, 0), back.darkened(0.15), true)
		m.face(Vector3(deep * 0.24, 0.08, 0), Vector3(deep * 0.24, -0.06, 0), Vector3(deep * 0.42, -0.08, 0), Vector3(deep * 0.34, 0.02, 0), back.darkened(0.2), true)
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(0.015, 0.17, s * 0.032), Vector3(0.022, 0.022, 0.012), Color(0.06, 0.05, 0.05))
	_meshes[which] = m.build(GroundSet.paint(true))
	return _meshes[which]


func _in_hand(i: int, pose: SportPose) -> void:
	var r := rods[i]
	var what := "rod" if r.does != SHOW or phase != PLAY else "fish%d" % r.fish
	if phase == RESULT or phase == OVER:
		what = ""
	if (str(pose.prop.get_meta("what", "")) if pose.prop != null else "") != what:
		var p: Node3D = null
		if what != "":
			p = Node3D.new()
			p.set_meta("what", what)
			var mi := MeshInstance3D.new()
			mi.mesh = rod_mesh() if what == "rod" else fish_mesh(r.fish)
			if what != "rod":              # across both hands
				var big := clampf(pow(r.kg / 0.5, 0.36) * 1.15, 0.8, 4.0)
				mi.transform = Transform3D(Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * big), Vector3(0, -0.20, 0))
			p.add_child(mi)
		pose.give(p)
	if pose.act == SportPose.NONE and what != "":
		var act := SportPose.ROD
		if what != "rod":
			act = SportPose.SHOW
		elif r.does == FIGHT:
			act = SportPose.REEL
		pose.show_act(act, 0.0)


func _tip(i: int) -> Vector3:
	var b := body_of(i)
	if b == null or not b.is_inside_tree():
		return Vector3.INF
	var pose := SportPose.on(b)
	if pose.prop == null or pose.prop.get_meta("what", "") != "rod":
		return Vector3.INF
	return b.skeleton.get_global_transform_interpolated() * (pose.prop.transform * Vector3(0, -ROD, 0))


static func _float_mesh() -> ArrayMesh:
	if not _meshes.has("float"):
		var m := MeshBuilder.new()
		m.box(Vector3(0, 0.05, 0), Vector3(0.15, 0.12, 0.15), Color(0.95, 0.94, 0.90))
		m.box(Vector3(0, 0.16, 0), Vector3(0.15, 0.12, 0.15), Color(0.92, 0.16, 0.10))
		m.beam(Vector3(0, 0.2, 0), Vector3(0, 0.44, 0), 0.03, Color(0.98, 0.55, 0.12))
		_meshes["float"] = m.build(GroundSet.paint(true))
	return _meshes["float"]


func frame(delta: float) -> void:
	super(delta)
	var see: bool = on() and world._focus().distance_to(global_position) < SEEN
	for r in rods:
		if r.bob != null and not see:
			r.bob.visible = false
			r.ripple.visible = false
	for s in _shoals:
		s.visible = see and phase in [COUNT, PLAY]


func _show(delta: float) -> void:
	var t := age()
	for i in PLACES:
		_show_rod(i, rods[i], t, delta)
	while _shoals.size() < 6:              # rings that spread and fade over each shoal
		_shoals.append(flat_disc(1.0, Color(0.92, 0.98, 1.0, 0.5), 0.86))
		add_child(_shoals[-1])
	for n in 6:
		var u := fposmod(t * 0.4 + n * 0.37, 1.0)
		var at := shoal(n % 2, t)
		var off := Vector2.from_angle(n * 2.4) * 1.5
		_shoals[n].position = at + Vector3(off.x, 0.05, off.y)
		_shoals[n].scale = Vector3.ONE * (0.25 + u * 1.5)
		(_shoals[n].material_override as StandardMaterial3D).albedo_color.a = (1.0 - u) * 0.6
	if phase != _phase_seen:
		_phase_seen = phase
		if phase == PLAY:
			sfx("whistle_police", Vector3(0, 1.5, 0), -6.0)
		elif phase == RESULT:
			sfx("gang_cheer", Vector3(0, 2, 0), 2.0)
	if ev[3] != _ev_seen:
		_ev_seen = ev[3]
		if t - ev[3] < 2.0 and phase == PLAY:
			sfx("coins", spot(ev[0]) + Vector3(0, 1.2, 0), 0.0 if ev[0] == my_place() else -10.0)
			if ev[1] == GHOL:
				sfx("gang_cheer", spot(ev[0]) + Vector3(0, 1.2, 0), 2.0)


func _show_rod(i: int, r: Rod, t: float, delta: float) -> void:
	if r.bob == null:
		r.bob = MeshInstance3D.new()
		r.bob.mesh = _float_mesh()
		r.bob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.bob.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(r.bob)
		r.ripple = flat_disc(1.0, Color(0.95, 0.99, 1.0, 0.5), 0.8)
		add_child(r.ripple)
	var out := r.does in [CAST, WAIT, BITE, FIGHT] and phase == PLAY
	r.bob.visible = out
	r.ripple.visible = out and r.does != CAST
	if not out:
		r.seen = Vector3.ZERO
		return
	var at := r.at
	var since := t - r.since
	match r.does:
		CAST:
			var u := clampf(since / 0.9, 0.0, 1.0)
			at = (spot(i) + Vector3(0, 2.6, -1.0)).lerp(r.at, u) + Vector3(0, sin(u * PI) * 3.2, 0)
		WAIT:
			var tw: float = t - float(r.mind.get("twitch", -9.0))
			at.y += sin(t * 1.9 + i) * 0.035 - (sin(tw / 0.35 * PI) * 0.12 if tw < 0.35 else 0.0)
		BITE:
			at.y -= 0.34 - 0.05 * sin(t * 30.0)
		FIGHT:
			at += Vector3(sin(t * 9.0 + i), 0, cos(t * 7.0)) * 0.12
			at.y -= 0.06 + 0.10 * absf(sin(t * 8.0))
	if r.seen == Vector3.ZERO or r.does == CAST or i == my_place():
		r.seen = at
	r.seen = r.seen.lerp(at, 1.0 - exp(-10.0 * delta))
	r.bob.position = r.seen
	r.bob.rotation = Vector3(0.7 * r.pull if r.does == FIGHT else sin(t * 1.3) * 0.12, 0, sin(t * 1.7 + i) * 0.1)
	var busy := r.does in [BITE, FIGHT]
	var u := fposmod(t * (1.7 if busy else 0.45) + i * 0.3, 1.0)
	r.ripple.position = Vector3(r.seen.x, FLOAT_Y - position.y + 0.05, r.seen.z)
	r.ripple.scale = Vector3.ONE * (0.15 + u * (1.5 if busy else 0.55))
	(r.ripple.material_override as StandardMaterial3D).albedo_color.a = (1.0 - u) * (0.95 if busy else 0.4)


func paint(h: Control, u: float) -> void:
	if phase == GATHER:
		return
	var me := my_place()
	var t := age()
	var vs: Vector2 = h.get_viewport_rect().size
	var gold := Color(0.98, 0.85, 0.45)
	if phase == PLAY:
		for i in PLACES:
			_line(h, i, u, i == me)
	var rows := range(PLACES)
	rows.sort_custom(func(a: int, b: int) -> bool: return rods[a].total > rods[b].total if rods[a].total != rods[b].total else a < b)
	h.table(u, "Heaviest basket wins", rows.map(func(i: int) -> Array: return [called(i), "%.1f kg" % rods[i].total, COLOURS[i], i == me]))
	var left := maxf(time_left(), 0.0) if phase == PLAY else (LENGTH if phase == COUNT else 0.0)
	h.centred(Vector2(vs.x * 0.5, 44 * u), "%d:%02d" % [int(left) / 60, int(left) % 60], int(34 * u), GameHud.CREAM if left > 15.0 else Color(0.98, 0.45, 0.25))
	match phase:
		COUNT:
			h.big(str(clampi(ceili(COUNT_IN - (t - phase_t)), 1, 3)), u, GameHud.CREAM)
			if me >= 0:
				h.small(Vector2(vs.x * 0.5, vs.y * 0.44), "Cast into the rings on the water: that is where the big ones are.", u)
		RESULT:
			var top := best()
			if top.is_empty():
				h.big("NOT ONE FISH!", u, GameHud.CREAM)
			else:
				h.big("YOU WIN!" if top == [me] else " AND ".join(top.map(func(i: int) -> String: return called(i).to_upper())) + (" WINS!" if top.size() == 1 else " WIN!"), u, gold)
			var big := 0
			for i in PLACES:
				if rods[i].best > rods[big].best:
					big = i
			if rods[big].best > 0.0:
				h.small(Vector2(vs.x * 0.5, vs.y * 0.44), "Biggest fish: %s, %.1f kg, %s" % [FISH[rods[big].best_fish][0], rods[big].best, called(big)], u)
	if me < 0 or phase != PLAY:
		return
	var r := rods[me]
	if r.does == SHOW:
		h.big(str(FISH[r.fish][0]).to_upper(), u, gold if r.fish != CHAPPAL else GameHud.CREAM)
		h.small(Vector2(vs.x * 0.5, vs.y * 0.25), "%.1f kg" % r.kg if r.fish != CHAPPAL else "Well, it weighs something", u)
	elif r.does == BITE:
		h.big("NOW!", u, Color(1.0, 0.42, 0.2))
	elif t - _says_t < 1.8:
		h.mid(_says, u, Color(0.98, 0.5, 0.35) if _bad else gold)
	elif t - ev[3] < 2.6 and ev[2] > 0.0 and ev[0] != me:
		h.mid("%s: %s, %.1f kg" % [called(ev[0]), FISH[ev[1]][0], ev[2]], u, gold if ev[1] == GHOL else Color(GameHud.CREAM, 0.85))
	var touch: bool = h.touch
	var fire := "FIRE" if touch else "Left mouse"
	match r.does:
		READY:
			h.keys([["Stick" if touch else "A D", "Aim"], [fire, "Hold, let go to cast"]], u)
			if _power >= 0.0:
				h.power(power(), u, 0.0, 1.0)
				var way := Vector3(sin(_aim), 0, -cos(_aim))
				var p: Vector2 = h.see(global_transform * (spot(me) + way * lerpf(NEAREST, FARTHEST, power()) + Vector3(0, FLOAT_Y - position.y, 0)))
				if p != Vector2.INF:
					h.draw_arc(p, 13 * u, 0, TAU, 24, gold, 3 * u, true)
		CAST, WAIT, BITE:
			h.keys([[fire, "Strike when it goes right under"], ["AIM" if touch else "Right mouse", "Cast again"]], u)
		FIGHT:
			_gauge(h, u, r.pull)
			if _runs:
				h.centred(Vector2(h.get_viewport_rect().size.x * 0.5, h.get_viewport_rect().size.y - 142 * u), "<<<  LEAN LEFT" if _side > 0.0 else "LEAN RIGHT  >>>", int(30 * u), Color(0.65, 0.88, 1.0))
			h.keys([[fire, "Reel in. Let go when it is red"], ["Stick" if touch else "A D", "Lean the other way"]], u)


## How tight the line is: slack, good, about to tear; and how far out the fish is.
func _gauge(h: Control, u: float, v: float) -> void:
	var vs: Vector2 = h.get_viewport_rect().size
	var w := 340 * u
	var r := Rect2(vs.x * 0.5 - w * 0.5, vs.y - 98 * u, w, 20 * u)
	h.draw_rect(r.grow(3 * u), GameHud.INK)
	for b: Array in [[0.0, 0.16, Color(0.35, 0.55, 0.80, 0.8)], [0.16, 0.30, Color(0.45, 0.62, 0.55, 0.6)], [0.30, 0.86, Color(0.35, 0.72, 0.42, 0.75)], [0.86, 0.97, Color(0.95, 0.62, 0.2, 0.85)], [0.97, 1.1, Color(0.92, 0.22, 0.14, 0.95)]]:
		h.draw_rect(Rect2(r.position.x + w * b[0] / 1.1, r.position.y, w * (b[1] - b[0]) / 1.1, r.size.y), b[2])
	var x := r.position.x + w * clampf(v / 1.1, 0.0, 1.0)
	h.draw_rect(Rect2(x - 4 * u, r.position.y - 6 * u, 8 * u, r.size.y + 12 * u), GameHud.CREAM)
	h.centred(Vector2(vs.x * 0.5, r.position.y - 14 * u), "%d m" % ceili(maxf(_far - 2.6, 0.0)), int(24 * u), GameHud.CREAM)


func _line(h: Control, i: int, u: float, mine: bool) -> void:
	var r := rods[i]
	if r.bob == null or not r.bob.visible:
		return
	var tip := _tip(i)
	if tip == Vector3.INF:
		return
	var to := global_transform * (r.seen + Vector3(0, 0.3, 0))
	var sag := 0.0 if r.does == CAST else (1.0 if r.does != FIGHT else 0.5 * (1.0 - r.pull))
	var pts := PackedVector2Array()
	for n in 9:
		var s := n / 8.0
		var p: Vector2 = h.see(tip.lerp(to, s) - Vector3(0, sin(s * PI) * sag, 0))
		if p != Vector2.INF:
			pts.append(p)
	if pts.size() > 1:
		var col := Color(1, 1, 1, 0.75 if mine else 0.4)
		if r.does == FIGHT:
			col = col.lerp(Color(1.0, 0.2, 0.1, 0.95), smoothstep(0.75, 1.0, r.pull))
		h.draw_polyline(pts, col, (1.6 if mine else 1.0) * u, true)


# ------------------------------------------------------------------ on the line

func _say(w: NetPack.Writer) -> void:
	w.u8(spot_no)
	for r in rods:
		w.small(r.at.x)
		w.small(r.at.z)
		w.u8(r.does)
		w.u8(roundi(clampf(r.pull, 0.0, 1.2) * 200.0))
		w.u8(r.fish)
		w.u16(roundi(r.kg * 100.0))
		w.u16(roundi(r.total * 100.0))
		w.u8(r.count)
		w.u16(roundi(r.best * 100.0))
		w.u8(r.best_fish)
	w.u8(ev[0])
	w.u8(ev[1])
	w.u16(roundi(ev[2] * 100.0))
	w.u32(BallFlight.ms(ev[3]))


func _hear(r: NetPack.Reader) -> void:
	go_to_spot(mini(r.u8(), SPOTS.size() - 1))
	var most := FISH.size() - 1
	for i in PLACES:
		var rod := rods[i]
		var at := Vector3(r.small(), FLOAT_Y - position.y, r.small())
		var does := mini(r.u8(), SHOW)
		var pull := r.u8() / 200.0
		var fish := mini(r.u8(), most)
		var kg := r.u16() / 100.0
		rod.total = r.u16() / 100.0
		rod.count = r.u8()
		rod.best = r.u16() / 100.0
		rod.best_fish = mini(r.u8(), most)
		if places[i].who == link.id or places[i].who > 0 and places[i].who != umpire:
			continue                       # mine is mine, and friends tell me themselves
		if rod.does != does:
			rod.since = age()
		rod.does = does
		rod.at = at
		rod.pull = pull
		rod.fish = fish
		rod.kg = kg
	var e := [mini(r.u8(), PLACES - 1), mini(r.u8(), most), r.u16() / 100.0, r.u32() / 1000.0]
	if not r.bad:
		ev = e
