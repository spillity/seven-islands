class_name TrainService
extends Node3D
## Local trains on the Sea, Mill and Dock lines, run off a timetable rather
## than simulated: a train's place is a pure function of the transit clock,
## its line and its departure number, so it is cheap, deterministic and the
## same after a save and load.
##
## One cycle per departure: the train comes in from off the north edge of the
## map on the down track, calls at every station to the southern terminus,
## lays over, crosses over to the up track and runs back north, calling
## everywhere, until it leaves the map. A departure every HEADWAY seconds.
## Only trains near the player get bodies (9 cars each, kinematic, so they
## shove whatever is on the track). Level-crossing barriers drop before a
## train and traffic waits at them.

const CARS := 9
const PITCH := 20.6                   ## car length plus the gangway
const TRAIN_LEN := CARS * PITCH
const VMAX := 18.0
const ACCEL := 0.9
const DECEL := 1.0
const DWELL := 22.0
const LAYOVER := 50.0
const HEADWAY := 240.0
const POOL := 8
const NEAR := 750.0
const HAZY := 250.0              ## m, further off than this nobody sees a train skip a frame
const GATE_WARN := 230.0              ## barriers drop when a train is this close
const CROSSOVER := 70.0               ## metres after the terminus to change track

class Phase:
	var t0 := 0.0
	var t1 := 0.0
	var moving := false
	var s0 := 0.0                     ## train front
	var s1 := 0.0
	var dir := 1
	var station := ""                 ## dwell: the station id
	var vpeak := 0.0

class Profile:
	var line: TransitNet.Line
	var phases: Array[Phase] = []
	var length := 0.0                 ## cycle seconds
	var arrivals := {}                ## "station:dir" -> [arrival t, departure t]
	var term_s := 0.0                 ## front at the terminus (up direction start)

class Train:
	var root: Node3D
	var cars: Array[AnimatableBody3D] = []
	var line_i := -1
	var k := 0                        ## departure number
	var used := false

var net: TransitNet
var world: TransitWorld
var clock := 0.0                      ## seconds; jumps forward when Adi dozes off
var profiles: Array[Profile] = []
var trains: Array[Train] = []
var focus := Vector3.ZERO
var month := 12
var _gate_t := 0.0
var _board_t := 0.0
var _crowds := []                     ## per-line crowd level per car, for meshes


func setup(transit_world: TransitWorld, start_clock := 0.0) -> void:
	name = "Trains"
	net = TransitNet.get_net()
	world = transit_world
	clock = start_clock
	for l in net.lines:
		profiles.append(_build_profile(l))
	for i in POOL:
		trains.append(_make_train(i))


# ------------------------------------------------------------------ timetable

static func _run_time(d: float) -> Array:
	## [seconds, peak speed] for a stop-to-stop run of d metres.
	var da := VMAX * VMAX / (2.0 * ACCEL)
	var db := VMAX * VMAX / (2.0 * DECEL)
	if d >= da + db:
		return [VMAX / ACCEL + VMAX / DECEL + (d - da - db) / VMAX, VMAX]
	var vp := sqrt(2.0 * d * ACCEL * DECEL / (ACCEL + DECEL))
	return [vp / ACCEL + vp / DECEL, vp]


## Distance covered t seconds into a run of d metres with peak speed vp.
static func _run_pos(d: float, vp: float, t: float) -> float:
	var ta := vp / ACCEL
	var tb := vp / DECEL
	var cruise := maxf(0.0, (d - vp * vp / (2.0 * ACCEL) - vp * vp / (2.0 * DECEL)) / vp)
	if t <= ta:
		return 0.5 * ACCEL * t * t
	if t <= ta + cruise:
		return vp * vp / (2.0 * ACCEL) + vp * (t - ta)
	var u := minf(t - ta - cruise, tb)
	return vp * vp / (2.0 * ACCEL) + vp * cruise + vp * u - 0.5 * DECEL * u * u


static func _run_speed(d: float, vp: float, t: float) -> float:
	var ta := vp / ACCEL
	var cruise := maxf(0.0, (d - vp * vp / (2.0 * ACCEL) - vp * vp / (2.0 * DECEL)) / vp)
	if t <= ta:
		return ACCEL * t
	if t <= ta + cruise:
		return vp
	return maxf(0.0, vp - DECEL * (t - ta - cruise))


func _build_profile(l: TransitNet.Line) -> Profile:
	var pr := Profile.new()
	pr.line = l
	var half := TRAIN_LEN * 0.5
	var t := 0.0
	# down (southbound, dir -1): from off the north end to the terminus
	var s := l.length
	var down: Array = l.stations.duplicate()
	down.reverse()
	for st in down:
		var stop := float(st.s) - half
		t = _add_move(pr, t, s, stop, -1)
		t = _add_dwell(pr, t, stop, -1, st.id, LAYOVER if st == down[down.size() - 1] else DWELL)
		s = stop
	# up (northbound, dir +1): front starts at the far end of the train
	pr.term_s = s + TRAIN_LEN
	s = pr.term_s
	var first := true
	for st in l.stations:
		var stop := float(st.s) + half
		if first:
			first = false
			# the up train is the same rake leaving the terminus platform
			var ph := pr.phases[pr.phases.size() - 1]
			ph.dir = -1
			s = stop
			pr.arrivals["%s:1" % st.id] = [ph.t0, ph.t1]
			continue
		t = _add_move(pr, t, s, stop, 1)
		t = _add_dwell(pr, t, stop, 1, st.id, DWELL)
		s = stop
	t = _add_move(pr, t, s, l.length + TRAIN_LEN, 1, true)
	pr.length = t
	return pr


func _add_move(pr: Profile, t: float, s0: float, s1: float, dir: int, run_out := false) -> float:
	var d := absf(s1 - s0)
	if d < 0.5:
		return t
	var rt := _run_time(d)
	var ph := Phase.new()
	ph.t0 = t
	ph.t1 = t + float(rt[0]) if not run_out else t + d / VMAX + VMAX / ACCEL * 0.5
	ph.vpeak = rt[1] if not run_out else VMAX
	ph.moving = true
	ph.s0 = s0
	ph.s1 = s1
	ph.dir = dir
	if run_out:
		ph.station = "_out"
	pr.phases.append(ph)
	return ph.t1


func _add_dwell(pr: Profile, t: float, s: float, dir: int, id: String, secs: float) -> float:
	var ph := Phase.new()
	ph.t0 = t
	ph.t1 = t + secs
	ph.s0 = s
	ph.s1 = s
	ph.dir = dir
	ph.station = id
	pr.phases.append(ph)
	pr.arrivals["%s:%d" % [id, dir]] = [ph.t0, ph.t1]
	return ph.t1


## Where train k of line li is at clock time t: {active, front, dir, speed,
## station (dwelling, else ""), lat (track offset sign, -1..1), local_t}.
func state(li: int, k: int, t := -1.0) -> Dictionary:
	if t < 0.0:
		t = clock
	var pr := profiles[li]
	var lt := t - dep_time(li, k)
	if lt < 0.0 or lt > pr.length:
		return {"active": false}
	for ph in pr.phases:
		if lt <= ph.t1:
			var front := ph.s0
			var speed := 0.0
			if ph.moving:
				var u := lt - ph.t0
				var d := absf(ph.s1 - ph.s0)
				if ph.station == "_out":
					var acc_t := VMAX / ACCEL
					var pos := 0.5 * ACCEL * u * u if u < acc_t else 0.5 * ACCEL * acc_t * acc_t + VMAX * (u - acc_t)
					front = ph.s0 + float(ph.dir) * pos
					speed = minf(VMAX, ACCEL * u)
				else:
					front = ph.s0 + float(ph.dir) * _run_pos(d, ph.vpeak, u)
					speed = _run_speed(d, ph.vpeak, u)
			return {"active": true, "front": front, "dir": ph.dir, "speed": speed,
				"station": ph.station if not ph.moving else "", "local_t": lt, "remain": ph.t1 - lt}
	return {"active": false}


func dep_time(li: int, k: int) -> float:
	return (float(k) + profiles[li].line.phase) * HEADWAY


## Departures of line li whose cycle covers time t.
func active_k(li: int, t := -1.0) -> Array[int]:
	if t < 0.0:
		t = clock
	var out: Array[int] = []
	var pr := profiles[li]
	var k_hi := floori(t / HEADWAY - pr.line.phase)
	var k_lo := ceili((t - pr.length) / HEADWAY - pr.line.phase)
	for k in range(k_lo, k_hi + 1):
		out.append(k)
	return out


## Seconds until the next train calling at `station` going `dir` (0 if one
## is there now), and that train's k. dir +1 is up (north), -1 down.
func next_call(li: int, station: String, dir: int) -> Array:
	var pr := profiles[li]
	var key := "%s:%d" % [station, dir]
	if not pr.arrivals.has(key):
		return [INF, 0]
	var arr: Array = pr.arrivals[key]
	var k := ceili((clock - float(arr[1])) / HEADWAY - pr.line.phase)
	var wait := dep_time(li, k) + float(arr[0]) - clock
	return [maxf(0.0, wait), k]


## Train dwelling at a station going `dir`: k, or -999999 when none.
func dwelling(li: int, station: String, dir: int) -> int:
	for k in active_k(li):
		var st := state(li, k)
		if st.active and st.station == station and int(st.dir) == dir and float(st.remain) > 2.0:
			return k
	return -999999


## Seconds of clock from now until train k of li stands at `station`.
func time_to_station(li: int, k: int, station: String, dir: int) -> float:
	var key := "%s:%d" % [station, dir]
	var arr: Array = profiles[li].arrivals.get(key, [INF, INF])
	return dep_time(li, k) + float(arr[0]) - clock


## South end of the train (lowest s) in a given state.
static func south_end(st: Dictionary) -> float:
	return float(st.front) if int(st.dir) < 0 else float(st.front) - TRAIN_LEN


## Transform of physical car p (0 = the south end car). Cars always face up
## the line (+s), so a rake keeps its look when it reverses at the terminus.
func car_xform(li: int, st: Dictionary, p: int) -> Transform3D:
	var l := profiles[li].line
	var dir := int(st.dir)
	var c := south_end(st) + p * PITCH + PITCH * 0.5
	var a := _track(li, c - 7.0, dir)
	var b := _track(li, c + 7.0, dir)
	var fwd := b - a
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	return Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), (a + b) * 0.5 + Vector3(0, TransitWorld.RAIL_Y, 0))


## Which track (-1 down, +1 up) a train going `dir` uses at s: up trains
## leave the terminus on the down track and cross over beyond the platform.
func track_side(li: int, s: float, dir: int) -> float:
	if dir < 0:
		return -1.0
	var pe := profiles[li].term_s + 4.0
	if s <= pe:
		return -1.0
	return clampf(-1.0 + 2.0 * (s - pe) / CROSSOVER, -1.0, 1.0)


func _track(li: int, s: float, dir: int) -> Vector3:
	var l := profiles[li].line
	var lat := track_side(li, s, dir)
	var fr := l.frame(clampf(s, 0.0, l.length))
	var p: Vector2 = fr[0]
	var f: Vector2 = fr[1]
	var q := p + Vector2(f.y, -f.x) * TransitNet.TRACK_OFF * lat
	var out := Vector3(q.x, 0, q.y)
	if s > l.length:
		out += Vector3(f.x, 0, f.y) * (s - l.length)
	elif s < 0.0:
		out += Vector3(f.x, 0, f.y) * s
	return out


# ------------------------------------------------------------------ bodies

func _make_train(i: int) -> Train:
	var tr := Train.new()
	tr.root = Node3D.new()
	tr.root.name = "Train_%d" % i
	add_child(tr.root)
	for c in CARS:
		var body := AnimatableBody3D.new()
		body.name = "Car_%d" % c
		body.sync_to_physics = true
		body.collision_layer = 2
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TransitMeshes.CAR_W, 3.4, TransitMeshes.CAR_LEN)
		cs.shape = box
		cs.position.y = 2.2
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.name = "Mesh"
		body.add_child(mi)
		tr.root.add_child(body)
		tr.cars.append(body)
	tr.root.visible = false
	return tr


func _dress(tr: Train, li: int, k: int) -> void:
	var col := profiles[li].line.color
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d" % [li, k])
	var crowd := rng.randf_range(0.4, 1.0)
	for c in CARS:
		var cab := -1 if c == 0 else (1 if c == CARS - 1 else 0)
		var ladies := c == 2 or c == 6
		var motor := c % 3 == 1
		var mi: MeshInstance3D = tr.cars[c].get_node("Mesh")
		mi.mesh = TransitMeshes.train_car(col, cab, ladies, motor, crowd * rng.randf_range(0.6, 1.0), (k + c) % 4)


## Body of a running train (for the ride camera and passengers), or null.
func train_body(li: int, k: int) -> Train:
	for tr in trains:
		if tr.used and tr.line_i == li and tr.k == k:
			return tr
	return null


const LOOK_EVERY := 0.5               ## seconds between looks through the whole timetable
const LOOK_SPARE := 60.0              ## m a train and Adi may come closer meanwhile
var _hazy := false                    ## nobody is near any train
var _frame := 0
var _placed_from := Vector3(INF, 0, INF)
var _maybe: Array = []                ## trains near enough to matter until the next look
var _looked_at := -INF
var _looked_from := Vector3(INF, 0, INF)


## Adds [distance, line, k, state] to `out` if that train is out within `r`.
func _consider(li: int, k: int, r: float, out: Array) -> void:
	var st := state(li, k)
	if not st.active:
		return
	var l := profiles[li].line
	var mid := l.point(clampf(float(st.front) - float(st.dir) * TRAIN_LEN * 0.5, 0.0, l.length))
	var d := Vector2(mid.x - focus.x, mid.z - focus.z).length()
	if d < r and _map_open(mid):
		out.append([d, li, k, st])


func update(delta: float, new_focus: Vector3) -> void:
	clock += delta
	focus = new_focus
	# which trains need bodies: active and near, nearest first
	var want: Array = []
	if absf(clock - _looked_at) > LOOK_EVERY or focus.distance_squared_to(_looked_from) > 1600.0:
		_looked_at = clock
		_looked_from = focus
		_maybe.clear()
		for li in profiles.size():
			for k in active_k(li):
				_consider(li, k, NEAR + LOOK_SPARE, _maybe)
	# far off in the haze they are moved every third frame, straight to where
	# the timetable has them; close by, every frame
	_frame += 1
	if _hazy and _frame % 3 != 0 and focus.distance_squared_to(_placed_from) < 100.0:
		return
	_placed_from = focus
	for m: Array in _maybe:
		_consider(m[1], m[2], NEAR, want)
	want.sort_custom(func(a, b): return a[0] < b[0])
	_hazy = want.is_empty() or want[0][0] > HAZY
	want = want.slice(0, POOL)
	for tr in trains:
		tr.used = false
	var keep := {}
	for w in want:
		keep["%d:%d" % [w[1], w[2]]] = w
	# keep bodies on the trains they already show
	for tr in trains:
		var key := "%d:%d" % [tr.line_i, tr.k]
		if tr.root.visible and keep.has(key):
			tr.used = true
			_place(tr, keep[key][3])
			keep.erase(key)
	for key in keep:
		var w: Array = keep[key]
		for tr in trains:
			if not tr.used:
				tr.used = true
				tr.line_i = w[1]
				tr.k = w[2]
				_dress(tr, w[1], w[2])
				tr.root.visible = true
				_place(tr, w[3])
				for car in tr.cars:
					car.reset_physics_interpolation()
				break
	for tr in trains:
		if not tr.used and tr.root.visible:
			tr.root.visible = false
			for car in tr.cars:
				car.global_position = Vector3(0, -200, 0)
	_gate_t -= delta
	if _gate_t <= 0.0:
		_gate_t = 0.1
		_update_gates(0.1)
	_board_t -= delta
	if _board_t <= 0.0:
		_board_t = 0.5
		_update_boards()


func _map_open(p: Vector3) -> bool:
	return MapData.get_map().district_open(p, month)


func _place(tr: Train, st: Dictionary) -> void:
	for c in CARS:
		tr.cars[c].global_transform = car_xform(tr.line_i, st, c)


# ------------------------------------------------------------------ crossings and boards

func _update_gates(dt: float) -> void:
	for g in world.gates:
		var li := -1
		for i in profiles.size():
			if profiles[i].line.id == g.line:
				li = i
		var closed := false
		for k in active_k(li):
			var st := state(li, k)
			if not st.active:
				continue
			var front := float(st.front)
			var back := front - float(st.dir) * TRAIN_LEN
			var lo := minf(front, back) - GATE_WARN * 0.4
			var hi := maxf(front, back) + GATE_WARN * 0.4
			# approaching side gets the full warning distance
			if int(st.dir) > 0:
				lo = minf(front, back) - 30.0
				hi = maxf(front, back) + GATE_WARN
			else:
				lo = minf(front, back) - GATE_WARN
				hi = maxf(front, back) + 30.0
			if float(g.s) > lo and float(g.s) < hi:
				closed = true
				break
		g.closed = closed
		for arm: Node3D in g.arms:
			arm.rotation.z = move_toward(arm.rotation.z, 0.0 if closed else 1.4, dt * 0.9)


## Crossing gates that are down, as traffic obstacles: cars wait short of them.
func add_obstacles(out: Array) -> void:
	for g in world.gates:
		if g.get("closed", false) and Vector2(g.pos.x - focus.x, g.pos.z - focus.z).length() < 300.0:
			out.append({"pos": g.pos, "vel": Vector3.ZERO, "radius": 8.5})
	for tr in trains:
		if not tr.used:
			continue
		for car in tr.cars:
			if car.global_position.distance_to(focus) < 200.0:
				out.append({"pos": car.global_position, "vel": Vector3.ZERO, "radius": 3.0})


func _update_boards() -> void:
	for b in world.boards:
		var lab: Label3D = b.label
		var pos := lab.global_position
		if Vector2(pos.x - focus.x, pos.z - focus.z).length() > 120.0:
			continue
		var li := -1
		for i in profiles.size():
			if profiles[i].line.id == b.line:
				li = i
		var dir := int(b.side)
		var nc := next_call(li, b.station, dir)
		var l := profiles[li].line
		var to: String = l.stations[l.stations.size() - 1].name if dir > 0 else l.stations[0].name
		var wait: float = nc[0]
		var when := "NOW" if wait < 1.0 else ("%d min" % ceili(wait / 60.0))
		var text := "%s  9 CAR  SLOW\n%s  %s" % [l.name.to_upper(), to.to_upper(), when]
		if dir > 0 and b.station == l.stations[0].id:
			text = "%s\nTRAINS LEAVE FROM\nPLATFORM 1" % l.name.to_upper()
		lab.text = text
		# the shared stretch: a second line on the same platform
		for oi in profiles.size():
			if oi == li:
				continue
			var ol := profiles[oi].line
			if ol.station_index(b.station) >= 0 and ol.shared_with == l.id:
				var oc := next_call(oi, b.station, dir)
				var oto: String = ol.stations[ol.stations.size() - 1].name if dir > 0 else ol.stations[0].name
				var ow: float = oc[0]
				lab.text += "\n%s  %s" % [oto.to_upper(), "NOW" if ow < 1.0 else "%d min" % ceili(ow / 60.0)]
