class_name DriveBot
extends Node
## Street driving test (`--drive-bot --new-game [--shots-out=DIR]`): drives
## one vehicle of each class along real streets with the ordinary controls,
## keeping to its lane and braking for corners, and reports how it went.
## No story missions are played. `--drive-secs=N` per vehicle (default 40),
## `--drive-kinds=scooter,taxi` for only those. `--drive-keys` drives the way
## a person at a keyboard does: keys fully down or up, a fifth of a second
## late, through the game's own input.

const REACTION := 5       ## ticks

var kinds: Array = ["scooter", "motorbike", "naag", "auto", "taxi", "hatch", "raja", "tempo", "hathi"]

var game: Node
var out_dir := ""
var secs := 40.0
var _i := -1
var _t := 0.0
var _v: Vehicle
var _path: Array[Vector2i] = []
var _k := 0
var _dist := 0.0
var _last := Vector3.ZERO
var _off := 0.0
var _hits := 0
var _stuck := 0.0
var _back := 0.0
var _bad := 0
var _shot := false
var _rng := RandomNumberGenerator.new()
var keys := false
var _held := ""
var _late: Array[String] = []
var _presses := 0
var _weave := 0.0
var _ticks := 0


func _init(g: Node, shots: String) -> void:
	game = g
	out_dir = shots
	keys = OS.get_cmdline_user_args().has("--drive-keys")
	name = "DriveBotKeys" if keys else "DriveBot"      # the game reads no keyboard beside a DriveBot
	_rng.seed = 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--drive-secs="):
			secs = float(a.substr(13))
		elif a.begins_with("--drive-kinds="):
			kinds = Array(a.substr(14).split(","))


func _physics_process(delta: float) -> void:
	if game.dialogue.is_open():
		game.dialogue.advance()
	if _v == null or _t > secs:
		if _v != null:
			_report()
		_i += 1
		if _i >= kinds.size():
			game.quit_game(1 if _bad > 0 else 0)
			return
		_start(kinds[_i])
		return
	_t += delta
	if game.player.in_vehicle != _v:       # thrown off: get back on
		game.player.enter(_v)
	_steer(delta)
	var turning := absf(_v.lean) > 0.3 or absf(_v._roll) > 0.05
	if not _shot and _t > 2.0 and (turning or _t > secs * 0.9):
		_shot = true
		_save()


func _start(kind: String) -> void:
	if _i == 0:                            # the parked story vehicles would block the lane
		for v: Vehicle in game.vehicles.duplicate():
			game._drop_vehicle(v)
	game.heat.clear()
	if game.player.in_vehicle:
		game.player.exit_vehicle()
	if _v != null and _v in game.vehicles:
		game._drop_vehicle(_v)
	var map := MapData.get_map()
	_path = _wander(map, map.nearest_road(Places.pos("tapri"), 80.0).e)
	_k = 0
	var st := _path[0]
	var L := map.edge_length(st.x)
	var a := map.lane_point(st.x, st.y, 0, 4.0 if st.y > 0 else L - 4.0)
	var b := map.lane_point(st.x, st.y, 0, minf(8.0, L) if st.y > 0 else maxf(L - 8.0, 0.0))
	_v = game._add_borrowed(kind, _i, Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), a + Vector3(0, 0.3, 0)))
	_v.crashed.connect(func(_s: float, _o: Node) -> void: _hits += 1)
	game.player.enter(_v)
	_t = 0.0
	_dist = 0.0
	_off = 0.0
	_hits = 0
	_stuck = 0.0
	_shot = false
	_presses = 0
	_weave = 0.0
	_ticks = 0
	_last = _v.global_position


## A drive round the open streets from edge `e`, the way traffic picks turns.
func _wander(map: MapData, e: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [Vector2i(e, 1)]
	for n in 80:
		var st := out[-1]
		var node := map.e_b[st.x] if st.y > 0 else map.e_a[st.x]
		var end := map.edge_length(st.x) if st.y > 0 else 0.0
		var f: Vector2 = map.edge_frame(st.x, end)[1] * float(st.y)
		var pick := Vector2i(-1, 1)
		var best := -INF
		for o: Vector2i in map.node_out[node]:
			if o.x == st.x or map.e_rank[o.x] > 2 or not map.district_open(map.edge_point(o.x, map.edge_length(o.x) * 0.5), game.state.month()):
				continue
			var f2: Vector2 = map.edge_frame(o.x, 0.0 if o.y > 0 else map.edge_length(o.x))[1] * float(o.y)
			if f.dot(f2) < -0.5:
				continue
			var score := _rng.randf() - (0.6 if o in out else 0.0) - float(map.e_rank[o.x]) * 0.2
			if score > best:
				best = score
				pick = o
		if pick.x < 0:
			break
		out.append(pick)
	return out


## The lane point `ahead` metres further on along the route.
func _aim(ahead: float) -> Vector3:
	var map := MapData.get_map()
	var k := _k
	var st := _path[k]
	var p := _v.global_position
	var s := _along(st, p) + ahead
	while s > map.edge_length(st.x) and k < _path.size() - 1:
		s -= map.edge_length(st.x)
		k += 1
		st = _path[k]
	var L := map.edge_length(st.x)
	s = clampf(s, 0.0, L)
	return map.lane_point(st.x, st.y, 0, s if st.y > 0 else L - s)


## Sideways step (to the right, traffic keeps left) that takes a rider at `p`
## round a bus standing at a stop ahead, as anyone would ride it.
static func round_bus(world: Node, p: Vector3, fwd: Vector3) -> Vector3:
	for b: BusService.Bus in world.transit.buses.buses:
		if not b.near or b.speed > 3.0:
			continue
		# measured along the bus, not the rider: a rider who is already swinging
		# out must not lose sight of it and swing back in
		var ahead := -b.xf.basis.z
		var right := b.xf.basis.x
		var rel := p - b.xf.origin
		var along := rel.dot(ahead)
		if along > -32.0 and along < 8.0 and absf(rel.dot(right)) < 6.0 and ahead.dot(fwd) > 0.0:
			return right * 3.2
	return Vector3.ZERO


func _along(st: Vector2i, p: Vector3) -> float:
	var map := MapData.get_map()
	var L := map.edge_length(st.x)
	var best := 0.0
	var bd := INF
	for i in 25:
		var s := L * i / 24.0
		var d := map.edge_point(st.x, s).distance_squared_to(p)
		if d < bd:
			bd = d
			best = s
	return best if st.y > 0 else L - best


func _steer(delta: float) -> void:
	var map := MapData.get_map()
	var p := _v.global_position
	var sp := _v.speed()
	_dist += p.distance_to(_last)
	_last = p
	while _k < _path.size() - 1 and map.edge_length(_path[_k].x) - _along(_path[_k], p) < 1.5:
		_k += 1
	if _k >= _path.size() - 1:
		_path.reverse()
		for i in _path.size():
			_path[i] = Vector2i(_path[i].x, -_path[i].y)
		_k = 0
	var fwd := -_v.global_basis.z
	var pull := round_bus(game, p, fwd)
	var look := _aim(5.0 + maxf(sp, 0.0) * 0.55) + pull
	var to := look - p
	to.y = 0.0
	var err := fwd.signed_angle_to(to.normalized(), Vector3.UP) if to.length() > 0.5 else 0.0
	game.input.steer = clampf(-err * 2.4, -1.0, 1.0)
	# slow enough for the bend coming up
	var far := _aim(8.0 + maxf(sp, 0.0) * 1.6) + pull - look
	far.y = 0.0
	var bend := absf(to.angle_to(far)) if far.length() > 1.0 else 0.0
	var want := minf(12.5, _v.profile.top_speed * 0.8)
	want = lerpf(want, 3.6, clampf(bend / 1.1, 0.0, 1.0))
	want = lerpf(want, 3.0, clampf((absf(err) - 0.12) / 0.6, 0.0, 1.0))
	for c in game.traffic.cars:
		var rel: Vector3 = c.body.global_position - p
		var ahead := rel.dot(fwd)
		if ahead > 0.0 and ahead < 6.0 + sp * 1.4 and absf(rel.cross(fwd).y) < 1.6:
			want = minf(want, maxf(0.0, c.speed + (ahead - 6.0) * 0.4))
	# never up against the back of a bus; creep while there is still one in front
	for b: BusService.Bus in game.transit.buses.buses:
		if b.near:
			var rel := b.xf.origin - p
			var ahead := rel.dot(-b.xf.basis.z)
			if ahead > 5.0 and ahead < 16.0 + sp * 1.4 and absf(rel.dot(b.xf.basis.x)) < 1.9:
				want = minf(want, maxf(1.6 if pull != Vector3.ZERO else 0.0, b.speed + (ahead - 11.0) * 0.4))
	game.input.throttle = 1.0 if sp < want else 0.0
	game.input.brake = 1.0 if sp > want + 1.0 and sp > 0.5 else 0.0
	if _stuck > 1.5 and _stuck < 6.0 and pull != Vector3.ZERO or _back > 0.0:
		_back = 3.0 if _back <= 0.0 else _back - delta      # too close behind it to turn out: roll back first
		game.input.throttle = 0.0
		game.input.brake = 1.0
		game.input.steer = clampf(-game.input.steer, -0.4, 0.4)
	if keys:
		_type(sp, want)
	var road := map.nearest_road(p, 40.0)
	if _t > 2.0 and not road.is_empty():
		var here := _aim(0.0)
		var off := here.distance_to(Vector3(p.x, here.y, p.z))
		_off = maxf(_off, off)
		_weave += off * off
		_ticks += 1
	_stuck = _stuck + delta if absf(sp) < 0.4 else 0.0
	if _stuck > 6.0:
		print("DriveBot   %s stuck at %s behind %s, touching %s, wanted %.1f m/s" % [_v.kind, p.round(),
			game.traffic.cars.filter(func(c: RoadTraffic.Car) -> bool: return c.body.global_position.distance_to(p) < 9.0).map(
			func(c: RoadTraffic.Car) -> String: return "%s speed %.1f held %.1f" % [c.kind, c.speed, c.hit_t]), _v.get_colliding_bodies(), want])
	if _stuck > 6.0:                       # nose against something: start again further on
		_k = mini(_k + 1, _path.size() - 1)
		_v.place(_aim(3.0) + Vector3(0, 0.3, 0), (_aim(6.0) - _aim(3.0)).normalized())
		_last = _v.global_position
		_hits += 100
		_stuck = 0.0


## The same wishes as whole key presses, REACTION ticks behind the eye.
func _type(sp: float, want: float) -> void:
	var inp: PlayerInput = game.input
	var s := inp.steer
	var now := ""
	if inp.throttle > 0.0 and (sp < want - 0.8 or _held.contains("W")):
		now += "W"
	elif inp.brake > 0.0:
		now += "S"
	var on := 0.2 if _held.contains("A") or _held.contains("D") else 0.45
	if absf(s) > on:
		now += "D" if s > 0.0 else "A"
	_late.append(now)
	if _late.size() <= REACTION:
		return
	var press: String = _late.pop_front()
	for c in ["A", "D"]:
		if press.contains(c) and not _held.contains(c):
			_presses += 1
	KeyBot.hold_keys(_held, press)
	_held = press


func _save() -> void:
	if out_dir == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	game.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, _v.kind])


func _report() -> void:
	var stuck := _hits / 100
	print("DriveBot %-10s %4.0f m, %2.0f km/h average, furthest off its lane %.1f m, %d knocks, stuck %d times" % [
		_v.kind, _dist, _dist / _t * 3.6, _off, _hits % 100, stuck])
	if keys:
		print("DriveKeys %-10s weave %.2f m, %.0f steering presses a minute" % [_v.kind, sqrt(_weave / maxi(_ticks, 1)), _presses / _t * 60.0])
	if stuck > 1 or _dist < 60.0:
		_bad += 1
