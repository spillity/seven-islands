class_name TripBot
extends DriveBot
## Drives from one Online game to the next with real key presses, the way
## somebody in a hurry does: flat out, round whatever is in the way, braking
## late (`--trip-bot --new-game [--trip-kinds=hatch,auto] [--trip-legs=0,2]`). Says how long each trip took, how much of it was at speed, and
## where it was held up. Also the driver of NetBot's "tripper".

const LEGS := [[GroundGames.CARROM, GroundGames.CRICKET], [GroundGames.CRICKET, GroundGames.KITES], [GroundGames.KITES, GroundGames.HANDI],
	[GroundGames.HANDI, GroundGames.CARROM], [GroundGames.CRICKET, GroundGames.FISHING]]

var nav := Navigator.new()
var to := Vector3.ZERO
var first := 0
var legs := LEGS.size()
var _leg := -1
var _slow := 0.0
var _fast := 0.0
var _where := ""
var _blows: Array = []
var _burnt := 0.0
var _sat := 0.0
var _slow_at := {}


func _init(g: Node, shots: String) -> void:
	super(g, shots)
	keys = true
	name = "TripBot"
	kinds = ["hatch"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trip-kinds="):
			kinds = Array(a.get_slice("=", 1).split(","))
		elif a.begins_with("--trip-legs="):              # FIRST,HOW MANY
			first = int(a.get_slice("=", 1).get_slice(",", 0))
			legs = int(a.get_slice(",", 1))


func _physics_process(delta: float) -> void:
	if _v == null or _t > 150.0 or _v.global_position.distance_to(to) < 26.0:
		if _v != null:
			_say()
		_leg += 1
		if _leg >= legs * kinds.size():
			KeyBot.hold_keys(_held, "")
			game.quit_game(0)
			return
		_begin(kinds[_leg / legs], LEGS[first + _leg % legs])
		return
	_t += delta
	if game.player.in_vehicle != _v:
		_sat += delta
		if _sat > 2.0:
			_sat = 0.0
			game.player.enter(_v)
		return
	go(delta)


func _begin(kind: String, leg: Array) -> void:
	for v: Vehicle in game.vehicles.duplicate():
		if v != _v:
			game._drop_vehicle(v)
	if game.player.in_vehicle:
		game.player.exit_vehicle()
	if _v != null and _v in game.vehicles:
		game._drop_vehicle(_v)
	var a := Places.lane_near(GroundGames.AT[leg[0]][0])
	to = Places.lane_near(GroundGames.AT[leg[1]][0])[0]
	game._teleport(a[0])
	take(game._add_borrowed(kind, 0, Transform3D(Basis.looking_at(a[1], Vector3.UP), a[0] + Vector3(0, 0.3, 0))), to)
	_where = "%d to %d" % leg


func take(v: Vehicle, there: Vector3) -> void:
	_v = v
	to = there
	if not _v.crashed.is_connected(_blow):
		_v.crashed.connect(_blow)
	if game.player.in_vehicle != v:
		game.player.enter(_v)
	_t = 0.0
	_dist = 0.0
	_slow = 0.0
	_fast = 0.0
	_stuck = 0.0
	_back = 0.0
	_burnt = 0.0
	_blows = []
	_jams = 0
	_ts = 0
	_slow_at = {}
	_last = _v.global_position


func _blow(s: float, o: Node) -> void:
	_blows.append("%.0f %s" % [s, o.name if o != null else "?"])


## One tick at the wheel.
func go(delta: float) -> void:
	var p := _v.global_position
	var sp := _v.speed()
	_dist += p.distance_to(_last)
	_last = p
	nav.update(p, to, true, 12, delta)
	if sp < 4.0:
		_slow += delta
		var c := Vector2i(roundi(p.x / 10.0) * 10, roundi(p.z / 10.0) * 10)
		_slow_at[c] = _slow_at.get(c, 0.0) + delta
	if sp > _v.profile.top_speed * 0.75:
		_fast += delta
	var fwd := -_v.global_basis.z
	var left := Vector3(fwd.z, 0, -fwd.x)
	var look := nav.ahead(6.0 + maxf(sp, 0.0) * 0.6)
	var line := look - p
	line.y = 0.0
	line = line.normalized()
	# the free side of the street
	var best := 0.0
	var cost := INF
	for side: float in [-1.8, 0.0, 1.8, -3.6, 3.6]:
		var c := absf(side + 1.0) * 0.4 + absf(side) * 0.2
		for q: Array in _in_the_way(p, 8.0 + sp * 1.5):
			var rel: Vector3 = q[0] - p
			var on := rel.dot(line)
			if on > 0.0 and absf(rel.dot(Vector3(-line.z, 0, line.x)) - side) < 2.0:
				c += 30.0 * (1.0 - on / (9.0 + sp * 1.6))
		if c < cost:
			cost = c
			best = side
	look += Vector3(-line.z, 0, line.x) * best
	var d := look - p
	d.y = 0.0
	var err := fwd.signed_angle_to(d.normalized(), Vector3.UP) if d.length() > 0.5 else 0.0
	var inp: PlayerInput = game.input
	inp.steer = clampf(-err * 2.4, -1.0, 1.0)
	# as fast as the sharpest bend within braking distance lets it
	var want := 60.0
	for k in 7:
		var s := 6.0 + k * 7.0
		var a := nav.ahead(s)
		var b := nav.ahead(s + 7.0)
		var c := nav.ahead(s + 14.0)
		var bend := absf((b - a).signed_angle_to(c - b, Vector3.UP)) if (b - a).length() > 1.0 and (c - b).length() > 1.0 else 0.0
		if bend > 0.08:
			var pace := sqrt(_v.profile.grip_cap * 0.8 * 9.0 / bend)
			want = minf(want, sqrt(pace * pace + 2.0 * _v.profile.brake * 0.6 * maxf(s - 4.0, 0.0)))
	if absf(err) > 0.5:
		want = minf(want, 5.0)
	inp.throttle = 1.0 if sp < want else 0.0
	inp.brake = 1.0 if sp > want + 1.0 else 0.0
	_stuck = _stuck + delta if absf(sp) < 0.6 else 0.0
	if _stuck > 1.2 or _back > 0.0:
		if _back <= 0.0:
			_jams += 1
			if _jams % 2 == 0 and game.online != null:
				game.online.back_on_the_road()
				_ts += 1
		_back = 1.6 if _back <= 0.0 else _back - delta
		inp.throttle = 0.0
		inp.brake = 1.0
		inp.steer = -inp.steer
		_stuck = 0.0
	if game.online != null and game.online.chai.level > 0.5 and want > 20.0:
		_burn = 1.2
	_burn -= delta
	if _burn > 0.0:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")
	if keys:
		_type(sp, want)

var _burn := 0.0
var _jams := 0
var _ts := 0


func _in_the_way(p: Vector3, r: float) -> Array:
	var out: Array = []
	for c: RoadTraffic.Car in game.traffic.cars:
		if c.at.distance_to(p) < r + 4.0:
			out.append([c.at])
	for v: Vehicle in game.vehicles:
		if v != _v and v.global_position.distance_to(p) < r:
			out.append([v.global_position])
	for b: BusService.Bus in game.transit.buses.buses:
		if b.near and b.xf.origin.distance_to(p) < r + 8.0:
			for k in 3:
				out.append([b.xf.origin + b.xf.basis.z * (k * 4.0 - 4.0)])
	return out


func _say() -> void:
	var worst := _slow_at.keys()
	worst.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _slow_at[a] > _slow_at[b])
	print("Trip %-9s %s: %4.0f m in %3.0f s, %2.0f km/h average, %2.0f%% at speed, %4.1f s crawling %s, %d knocks, %d times T %s%s" % [_v.kind, _where, _dist, _t,
		_dist / _t * 3.6, _fast / _t * 100.0, _slow, worst.slice(0, 3).map(func(c: Vector2i) -> String: return "%s %.0fs" % [c, _slow_at[c]]),
		_blows.size(), _ts, _blows.slice(0, 8), "" if _v.global_position.distance_to(to) < 30.0 else "  NOT THERE"])
