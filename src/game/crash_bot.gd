class_name CrashBot
extends Node
## Collision soak (`--crash-bot --new-game`): puts Adi on one vehicle after
## another and drives it into walkers, smart NPCs, traffic, police, parked
## vehicles and walls at every speed, checking after each hit that the game
## is still sane. No story missions are played. Exits 0 when every hit
## passed, 1 otherwise. `--crash-hits=N` sets how many (default 200).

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


func _init(g: Node) -> void:
	game = g
	name = "CrashBot"
	_rng.seed = 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--crash-hits="):
			hits = int(a.substr(13))


func _physics_process(delta: float) -> void:
	_t -= delta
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
	if _n > 0:
		_check()
	if _n >= hits:
		print("CrashBot: %d people knocked down" % _down)
		print("CrashBot: %d runs, %d crash events, %d bad. By target: %s" % [_n, _crashes, _bad, _seen])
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
	if why != "":
		_bad += 1
		print("CrashBot BAD run %d (%s into %s): %s" % [_n, _v.kind, _what, why])
