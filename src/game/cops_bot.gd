class_name CopsBot
extends Node
## Wanted-level test (`--cops-bot --new-game`): commits a crime and then just
## gets away along ordinary streets, with the ordinary controls and no tricks
## (no hiding, no change of ride, no bribes), and reports how it ended. No
## story missions are played.
## `--cops-levels=1,2,3`, `--cops-ways=scooter,taxi,foot`, `--cops-runs=N`
## (each), `--cops-secs=N` before a run counts as never lost,
## `--cops-tricks` tries every way out once instead, `--cops-trace` prints how it is going, `--cops-from=N` moves the starting streets, `--shots-out=DIR` for pictures.

const STARTS := ["tapri", "chowpatty", "sea_flat", "adi_chawl", "grant_road"]

var game: Node
var out_dir := ""
var levels: Array = [1, 2, 3]
var ways: Array = ["scooter", "taxi", "foot"]
var runs := 3
var secs := 240.0
var from := 0
var _todo: Array = []
var _now: Array = []               ## [level, way, run]
var _t := 0.0
var _seen_t := 0.0
var _peak := 0
var _near := 0.0
var _driver: DriveBot
var _walk: Array[Vector3] = []
var _results := {}                 ## "level way" -> Array of [how, seconds, seen, peak]
var _shot_t := 0.0
var _shots := 0
var trace := OS.get_cmdline_user_args().has("--cops-trace")
var _slow := 0
var _unit_t := 0                   ## jeep ticks watched, and those spent inside a house
var _wall_t := 0
var _jam_t := 0


func _init(g: Node, shots: String) -> void:
	game = g
	out_dir = shots
	name = "CopsBot"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cops-levels="):
			levels = Array(a.substr(14).split(",")).map(func(x: String) -> int: return int(x))
		elif a.begins_with("--cops-ways="):
			ways = Array(a.substr(12).split(","))
		elif a.begins_with("--cops-runs="):
			runs = int(a.substr(12))
		elif a.begins_with("--cops-secs="):
			secs = float(a.substr(12))
		elif a.begins_with("--cops-from="):
			from = int(a.substr(12))
	for w in ways:
		for l in levels:
			for r in runs:
				_todo.append([l, w, r])


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--cops-tricks"):
		tricks.call_deferred()


func _physics_process(delta: float) -> void:
	if _now.is_empty():
		if _todo.is_empty():
			_report()
			game.quit_game(0)
			set_physics_process(false)
			return
		_begin(_todo.pop_front())
		return
	_t += delta
	if _t < 0.0:                       # the streets fill up first
		return
	if _t - delta < 0.0:
		game.heat.crime(_now[0])
		while game.heat.level < _now[0]:
			game.heat.crime(_now[0])
	_peak = maxi(_peak, game.heat.level)
	if game.police.seen:
		_seen_t += delta
	for u in game.police.units:
		_unit_t += 1
		_jam_t += int(u.jam > 1.0)
		if MapData.get_map().in_building(u.body.global_position, 0.0):
			_wall_t += 1
		_near = minf(_near, u.body.global_position.distance_to(game._focus()))
	if game.heat.level == 0:
		_end("lost")
	elif game.dialogue.is_open():
		game.dialogue.hush()
		game._dialog_cb = Callable()
		_end("caught")
	elif _t > secs:
		_end("never")
	elif _now[1] == "foot":
		_run()
	else:
		var v: Vehicle = _driver._v
		if game.player.in_vehicle != v and not game.crashes.is_adi_down():
			game.player.enter(v)
		_driver._t += delta
		_driver._steer(delta)
	if trace and not _now.is_empty() and int(_t / 4.0) != int((_t - delta) / 4.0):
		print("  %3d s at %s going %.1f m/s, mode %d, seen %s, clock %.1f, hold %.1f, tired %.1f; jeeps %s; on foot %s" % [_t, game._focus().round(),
			game.police.target_speed, game.heat.mode, game.police.seen, game.heat.cool_t, game.police.hold, game.police.tiredness(),
			game.police.units.map(func(u: PoliceChase.Unit) -> String: return "%.0f m %.0f m/s%s" % [u.body.global_position.distance_to(game._focus()), u.speed, " leaving" if u.leaving else ""]),
			game.combat.hostiles.map(func(v: Victim) -> String: return "%.0f m pace %.1f got %.1f" % [v.global_position.distance_to(game._focus()), v.pace, v.velocity.length()])])
	_shot_t -= delta
	if _shot_t <= 0.0 and out_dir != "" and DisplayServer.get_name() != "headless":
		_shot_t = 4.0
		_shots += 1
		DirAccess.make_dir_recursive_absolute(out_dir)
		game.get_viewport().get_texture().get_image().save_png("%s/%02d_L%d_%s_%03ds.png" % [out_dir, _shots, _now[0], _now[1], int(_t)])


func _begin(what: Array) -> void:
	_now = what
	_t = -2.0
	_seen_t = 0.0
	_peak = 0
	_near = INF
	var p: Player = game.player
	if p.in_vehicle:
		p.exit_vehicle()
	game.heat.clear()
	for v: Vehicle in game.vehicles.duplicate():
		game._drop_vehicle(v)
	for u in game.police.units.duplicate():
		game.police.units.erase(u)
		u.body.queue_free()
	game.combat.hp = Combat.MAX_HP
	if _driver:
		_driver.free()
	_driver = DriveBot.new(game, "")
	var map := MapData.get_map()
	var n: int = from + int(what[2])
	_driver._rng.seed = 100 + n
	var near: Vector3 = Places.pos(STARTS[n % STARTS.size()])
	_driver._path = _driver._wander(map, map.nearest_road(near, 80.0).e)
	var st := _driver._path[0]
	var L := map.edge_length(st.x)
	var a := map.lane_point(st.x, st.y, 0, 4.0 if st.y > 0 else L - 4.0)
	var b := map.lane_point(st.x, st.y, 0, minf(8.0, L) if st.y > 0 else maxf(L - 8.0, 0.0))
	game._teleport(a + Vector3(0, 0.3, 0))
	if what[1] == "foot":
		_walk.clear()
		for s: Vector2i in _driver._path:
			var len := map.edge_length(s.x)
			var side := 1.0 if map.walk_side_ok(s.x, 1.0) else -1.0
			for k in range(1, maxi(2, int(len / 10.0))):
				var at := minf(k * 10.0, len)
				_walk.append(map.walk_pos(s.x, side, at if s.y > 0 else len - at, 0.0))
		p.global_position = _walk[0] + Vector3(0, 0.3, 0)
		return
	var v: Vehicle = game._add_borrowed(str(what[1]), n, Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), a + Vector3(0, 0.3, 0)))
	_driver._v = v
	_driver._last = v.global_position
	p.enter(v)


## Sprinting down the footpath, round the corners.
func _run() -> void:
	var p: Vector3 = game.player.global_position
	while _walk.size() > 1 and Vector2(_walk[0].x - p.x, _walk[0].z - p.z).length() < 3.0:
		_walk.pop_front()
	# held up by a corner or a parked bike: carry on from the next bit of path
	_slow = _slow + 1 if game.player.velocity.length() < 1.0 else 0
	if _slow > 20 and _walk.size() > 1:
		_slow = 0
		_walk.pop_front()
		game.player.global_position = _walk[0] + Vector3(0, 0.3, 0)
	var to := _walk[0] - p
	game.cam.yaw = atan2(-to.x, -to.z)
	game.input.move = Vector2(0, 1)
	game.input.sprint = true


func _end(how: String) -> void:
	var key := "L%d %s" % [_now[0], _now[1]]
	if not _results.has(key):
		_results[key] = []
	_results[key].append([how, _t, _seen_t, _peak])
	print("CopsBot %-12s run %d: %-6s after %5.1f s, seen for %5.1f s, went up to %d, nearest jeep %.0f m" % [
		key, _now[2], how, _t, _seen_t, _peak, _near])
	_now = []
	game.input.clear()


func _report() -> void:
	print("CopsBot summary: jeeps inside houses %.1f%% of the time, stuck in traffic %.0f%%" % [100.0 * _wall_t / maxi(_unit_t, 1), 100.0 * _jam_t / maxi(_unit_t, 1)])
	for key: String in _results:
		var rows: Array = _results[key]
		var got := rows.filter(func(r: Array) -> bool: return r[0] == "lost")
		var mean := 0.0
		for r: Array in got:
			mean += r[1] / got.size()
		print("CopsBot   %-12s lost them %d of %d, in %.0f s on average; caught %d; never %d" % [key, got.size(), rows.size(), mean,
			rows.filter(func(r: Array) -> bool: return r[0] == "caught").size(), rows.filter(func(r: Array) -> bool: return r[0] == "never").size()])


# ------------------------------------------------------------------ the tricks

## `--cops-bot --cops-tricks`: tries each way out once in the real city and
## says whether it worked: a crime with only passers-by, a change of ride,
## the crowd, the chowki, being grabbed and bolting.
func tricks() -> void:
	set_physics_process(false)
	var bad := 0
	var p: Player = game.player
	var which: Array = ["witness", "new ride", "booth", "caught", "crowd"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cops-only="):
			which = Array(a.substr(12).split(","))
	if out_dir != "":
		RenderingServer.render_loop_enabled = false
	for name_: String in which:
		_begin([1, "scooter", 0])
		_now = []
		for i in 60:
			await get_tree().physics_frame
		var ok := false
		match name_:
			"witness":
				for i in 300:                 # somewhere with people about
					if game.crowd.count_near(p.global_position, 22.0) > 1:
						break
					await get_tree().physics_frame
				game.commit_crime(1)
				var phoned: bool = game.heat.level == 0 and game.heat.call_t > 0.0
				await _hold(2.0)
				await _snap("1_witness")
				await _hold(7.0)
				ok = phoned and game.heat.level == 1 and game.heat.mode == Heat.Mode.SEARCH
				await _snap("2_search")
			"new ride":
				game.heat.crime(2)
				game.heat.tip = 0.0
				await _hold(0.3)
				p.exit_vehicle()
				await _hold(0.5)
				ok = game.heat.level > 0 and not game.heat.known
				await _snap("3_new_ride")
			"booth":
				p.exit_vehicle()
				var i: int = game.booths.nearest(p.global_position, 2000.0)
				var xf: Transform3D = PoliceBooths.spots()[i]
				game._teleport(xf * Vector3(-0.6, 0.2, -3.2))
				await _hold(2.0)
				var had: int = game.state.money
				game.state.money = 5000
				game.heat.crime(3)
				game.heat.tip = 0.0
				game.cam.yaw = xf.basis.get_euler().y + PI + 0.35
				await _hold(1.0)
				await _snap("4_booth")
				var ready: bool = game.booth_ready(p.global_position) and game._booth_blocked() == ""
				game.input.interact = true
				await _hold(0.3)
				ok = ready and game.heat.level == 0 and game.state.money == 5000 - Heat.BRIBE[3] / 2
				game.state.money = had
			"caught":
				p.exit_vehicle()
				game.heat.crime(1)
				for i in 30 * 40:
					await get_tree().physics_frame
					if i % 30 == 0 and game.combat.hostiles.size() > 0 and _shots < 3:
						_shots += 1
						await _snap("5_havaldar_%d" % _shots)
					if game.dialogue.is_open():
						break
				var asked: bool = game.dialogue.is_open()
				game.dialogue.skip_lines()
				await _hold(0.4)
				await _snap("6_caught")
				if asked:
					game.dialogue.advance(game.dialogue.choices.size() - 1)     # run for it
				ok = asked and game.heat.level == 2 and game.police._stun_t > 0.0 and not game.dialogue.is_open()
			"crowd":
				p.exit_vehicle()
				# stand where the pavement is busiest
				var best := 0
				var at := Vector3.ZERO
				for i in game.crowd.count:
					var q: Vector3 = game.crowd.walker_xf(i).origin
					var n: int = game.crowd.count_near(q, 5.0) if q.y > -10.0 else 0
					if n > best:
						best = n
						at = q
				game._teleport(at + Vector3(0, 0.2, 0))
				game.heat.crime(2)
				game.heat.tip = 0.0
				for i in 60:
					await get_tree().physics_frame
					if game.police.hidden:
						break
				ok = game.police.hidden
				await _snap("7_crowd")
				print("CopsBot   busiest pavement: %d people within 5 m" % best)
		print("CopsBot trick %-9s %s" % [name_, "works" if ok else "FAILED (level %d, mode %d, call %.1f, known %s)" % [game.heat.level, game.heat.mode, game.heat.call_t, game.heat.known]])
		bad += 0 if ok else 1
		if game.dialogue.is_open():
			game.dialogue.hush()
	game.quit_game(bad)


func _hold(seconds: float) -> void:
	for i in int(seconds * 30.0):
		await get_tree().physics_frame


## Draws only the frames it saves: software renderers take seconds for each.
func _snap(label: String) -> void:
	if out_dir == "" or DisplayServer.get_name() == "headless":
		return
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	DirAccess.make_dir_recursive_absolute(out_dir)
	game.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, label])
