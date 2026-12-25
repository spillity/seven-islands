class_name CrashBot
extends Node
## Collision soak (`--crash-bot --new-game`): puts Adi on one vehicle after
## another and drives it into walkers, smart NPCs, traffic, police, parked
## vehicles and walls at every speed, checking after each hit that the game
## is still sane. No story missions are played. Exits 0 when every hit
## passed, 1 otherwise. `--crash-hits=N` sets how many (default 200),
## `--crash-from=N` starts further down the list (to run parts side by side).

const KINDS := ["scooter", "motorbike", "auto", "taxi", "hatch", "tempo", "police_jeep", "naag", "cycle", "hathi", "cargo_trike"]
const WHAT := ["npc", "traffic", "crowd", "police", "parked", "wall"]

var game: Node
var hits := 200
var _n := 0
var _t := 0.0
var _bad := 0
var _v: Vehicle
var _what := ""
var _crashes := 0
var _seen := {}
var _down := 0
var _fell := {}
var _rng := RandomNumberGenerator.new()
var _last := 0
var _loosened := 0
var _thrown := 0
var _up := true
var _slowest := 0.0
var _tick_at := 0


func _init(g: Node) -> void:
	game = g
	name = "CrashBot"
	_rng.seed = 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--crash-hits="):
			hits = int(a.substr(13))
		elif a.begins_with("--crash-from="):
			_n = int(a.substr(13))
			_rng.seed = 7 + _n
	_last = _n + hits


func _physics_process(delta: float) -> void:
	_t -= delta
	# Timed here, tick to tick: the engine's own monitor lags up to a second
	# and blames the crash for the bot's jump to the next street.
	var now := Time.get_ticks_usec()
	var ms := (now - _tick_at) / 1000.0
	_tick_at = now
	if _t < 1.3 and _t > 0.1:      # not the jump itself
		_slowest = maxf(_slowest, ms)
		if ms > 100.0:
			print("CrashBot: slow tick, %.0f ms, %.1f s after the start of run %d (%s)" % [ms, 1.6 - _t, _n, _what])
	if game.crashes.is_adi_down() and _up:
		_thrown += 1
	_up = not game.crashes.is_adi_down()
	for w: Crashes.Wreck in game.crashes.wrecks:
		if not w.v.has_meta("counted"):
			w.v.set_meta("counted", true)
			_loosened += 1
	for w: Victim in game.combat.pool:
		if w.in_use and w.is_out() and not _fell.has(w):
			_fell[w] = true
			_down += 1
		elif not w.in_use or w.is_alive():
			_fell.erase(w)
	if game.dialogue.is_open():
		game.dialogue.advance()
	if _v != null and is_instance_valid(_v) and game.player.in_vehicle == _v:
		_v.input.throttle = 1.0
	if _t > 0.0:
		return
	if _v != null:
		_check()
	if _n >= _last:
		print("CrashBot: %d people knocked down" % _down)
		print("CrashBot: %d knocked off their rails, Adi thrown %d times, slowest tick %.0f ms" % [_loosened, _thrown, _slowest])
		print("CrashBot: %d runs, %d crash events, %d bad. By target: %s" % [hits, _crashes, _bad, _seen])
		game.quit_game(1 if _bad > 0 else 0)
		return
	_next()


func _next() -> void:
	var kind: String = KINDS[_n % KINDS.size()]
	_what = WHAT[_n % WHAT.size()]
	_n += 1
	_t = 1.6
	game.heat.clear()
	if game.player.in_vehicle:
		game.player.exit_vehicle()
	var at := _target_pos()
	var ang := _rng.randf() * TAU
	var dir := Vector3(cos(ang), 0, sin(ang))
	var lane: Dictionary = MapData.get_map().nearest_road(at, 30.0)
	if _what != "wall" and not lane.is_empty():
		dir = lane.dir * (1.0 if _rng.randf() < 0.5 else -1.0)
	var xf := Transform3D(Basis.looking_at(dir, Vector3.UP), at - dir * 7.0 + Vector3(0, 0.3, 0))
	_v = game._add_borrowed(kind, _n, xf)
	_v.crashed.connect(func(_s: float, _o: Node) -> void:
		_crashes += 1
		_seen[_what] = int(_seen.get(_what, 0)) + 1)
	game.player.enter(_v)
	_v.linear_velocity = dir * _rng.randf_range(4.0, _v.profile.top_speed)


func _target_pos() -> Vector3:
	var p: Vector3 = game.player.global_position
	match _what:
		"npc":
			return _nearest(game.npcs.npcs, p)
		"traffic":
			return _nearest(game.traffic.cars.map(func(c: RoadTraffic.Car) -> Node3D: return c.body), p)
		"police":
			game.heat.crime(3)
			return _nearest(game.police.units.map(func(u: Variant) -> Node3D: return u.body), p)
		"parked":
			return _nearest(game.vehicles.filter(func(v: Vehicle) -> bool: return v != _v), p)
		"crowd":
			return game.crowd.walker_xf(_rng.randi() % game.crowd.instance_total()).origin
	return Places.pos("adi_chawl")


func _nearest(list: Array, p: Vector3) -> Vector3:
	var best := Places.pos("tapri")
	var bd := 200.0
	for n: Node3D in list:
		if is_instance_valid(n) and n.global_position.distance_to(p) < bd and n.global_position.y > -5.0:
			bd = n.global_position.distance_to(p)
			best = n.global_position
	return best


func _check() -> void:
	var p: Vector3 = game.player.global_position
	var why := ""
	if not p.is_finite():
		why = "Adi's position is not a number"
	elif p.y < -6.0 or p.y > 60.0:
		why = "Adi is at height %.1f" % p.y
	elif is_instance_valid(_v) and (not _v.global_position.is_finite() or _v.linear_velocity.length() > 60.0):
		why = "vehicle flung at %.0f m/s" % _v.linear_velocity.length()
	for w: Crashes.Wreck in game.crashes.wrecks:
		var wp := w.v.global_position
		if why == "" and (not wp.is_finite() or wp.y > 8.0 or w.v.linear_velocity.length() > 45.0 or w.v.angular_velocity.length() > 20.0):
			why = "a knocked %s went wild at %s" % [w.kind, wp]
	if why != "":
		_bad += 1
		print("CrashBot BAD run %d (%s into %s): %s" % [_n, _v.kind, _what, why])
