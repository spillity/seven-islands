class_name NetBot
extends DriveBot
## Plays Online by itself, to test several real copies of the game against each
## other (tools/net/try_online.py starts them and reads what they wrote).
## `--net-bot=ROLE,PLAYERS` with `--net-log=FILE`; ROLE is "driver", "shooter",
## "rider" or "watcher". Once everybody is in sight they go through one plan:
## the driver waits in a taxi, the rider gets in, they drive about, the shooter
## goes to the driver, shoots them, takes the taxi and runs the rider over.
## "biker" and "gunner" are a plan of their own (try_online.py --ride): the
## biker gets on the scooter they began with and rides about, now and then in
## another vehicle, while the gunner stands by the road and shoots at them as
## they pass. "cricketer" and "footballer" play one whole match and note the
## score they see (try_online.py --match), and so do "kiter", "caromer",
## "angler", "racer", "dasher", "autoballer" and "baraati". `--net-stall=EVERY,SECONDS` freezes that copy again and again, as
## a browser does while it loads a street.
## "caster" and "mark" (try_online.py --players caster,mark) try the cheat
## codes: the caster uses each one, the mark stands there and takes it, and at
## the end types NAACHO key by key.
## "tripper", "tripper1", "tripper2"... (try_online.py --players
## tripper,tripper1,tripper2): the second runs its car into the first one's,
## the third gets in with the first, then the first calls "Chalo!" and all go to
## a game together, the third shooting from the car (--net-trip=KIND).

const SPOT := 6.0
const CHEAT_SHOTS := [6.0, 8.2, 15.6, 16.3, 17.0, 27.0, 31.0, 47.0, 52.0, 68.0, 69.6]

var role := ""
var players := 2
var log_file: FileAccess
var online: Online
var _start_t := -1.0               ## room age when all were here
var _wait := 0.0
var _doing := ""
var _since := 0.0
var _tick := 0
var _shots := {}
var _stall := Vector2.ZERO
var _next_stall := 0.0
var _unseen := 0.0                 ## seconds a friend was riding something I could not see
var gun := "pistol"                ## --net-gun=NAME: what the shooter fires
var skip := 0.0                    ## --net-from=SECONDS: begin that far into the plan


func _init(g: Node, shots: String) -> void:
	super(g, shots)
	name = "DriveBot"                 # the game reads no keyboard beside one
	keys = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--net-bot="):
			role = a.substr(10).get_slice(",", 0)
			players = int(a.get_slice(",", 1))
		elif a.begins_with("--net-stall="):
			_stall = Vector2(float(a.get_slice("=", 1).get_slice(",", 0)), float(a.get_slice(",", 1)))
		elif a.begins_with("--net-gun="):
			gun = a.substr(10)
		elif a.begins_with("--net-course="):
			course = int(a.substr(13))
		elif a.begins_with("--net-from="):
			skip = float(a.substr(11))
		elif a.begins_with("--net-log="):
			log_file = FileAccess.open(a.substr(10), FileAccess.WRITE)


func _ready() -> void:
	online = game.online
	online.link.joined.connect(func() -> void: note("rejoined"))
	online.link.broken.connect(func() -> void: note("broken"))
	online.ended.connect(func(why: String) -> void: note("ended " + why))


func note(what: String) -> void:
	if OS.has_feature("web"):
		print("[bot] %s: %s" % [role, what])       # no log file there: the page's console
	_write({"note": what})


func _write(d: Dictionary) -> void:
	d.t = Time.get_unix_time_from_system()
	if log_file:
		log_file.store_line(JSON.stringify(d))
		log_file.flush()


func _physics_process(delta: float) -> void:
	_tick += 1
	_wait += delta
	if _tick % 3 == 0:
		_write(_state())
	var inp: PlayerInput = game.input
	if _start_t < 0.0:
		var seen: int = online.friends.values().filter(func(f: NetPlayer) -> bool: return f.visible).size()
		if seen >= players - 1:
			_start_t = online.link.room_age
			note("all here")
		elif _wait > 240.0:
			note("nobody came")
			game.quit_game(4)
		return
	inp.clear()
	for f: NetPlayer in online.friends.values():
		if f.flags & (NetPlayer.DRIVING | NetPlayer.PASSENGER) and f.ride == null:
			_unseen += delta
	if _stall.x > 0.0 and online.link.room_age > _next_stall:
		_next_stall = online.link.room_age + _stall.x + _stall.y
		OS.delay_msec(int(_stall.y * 1000.0))
	var t := online.link.room_age - _start_t + skip
	call("_be_" + role.rstrip("0123456789"), t, delta)
	for at: float in (CHEAT_SHOTS if role in ["caster", "mark"] else [4.0, 11.0, 24.0, 44.5, 46.5, 47.5, 48.5, 50.0, 64.0, 66.8, 67.6, 68.4, 70.0]):
		if t > at and not _shots.has(at):
			_shots[at] = true
			if out_dir != "" and DisplayServer.get_name() != "headless":
				DirAccess.make_dir_recursive_absolute(out_dir)
				game.get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out_dir, role, at])
				if role in ["caster", "mark"]:
					note("picture %d: giant %.1f %s dance %.1f" % [at, game.player.body.skeleton.scale.x, str(online.friends.values().map(func(f: NetPlayer) -> float: return f.big)), online.cheats.dance_t])
	if OS.has_feature("web") and _tick % 150 == 0:
		note("hp %d fell %d, vehicle unseen %.1f s, fps %d" % [int(game.combat.hp), online.downs, _unseen, Engine.get_frames_per_second()])
	if role.rstrip("0123456789") in ["cricketer", "footballer", "reveller", "govinda", "kiter", "caromer", "angler", "racer", "dasher", "autoballer", "baraati", "tripper"]:
		return                      # done when the match is
	if t > (97.0 if role == "gunner" else 85.0):     # the room is on the gunner's computer
		note("done")
		game.quit_game(0)


func _state() -> Dictionary:
	var p: Player = game.player
	var fr := {}
	for id: int in online.friends:
		var f: NetPlayer = online.friends[id]
		if f.visible:
			var at := f.here()
			fr[f.who] = [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), f.hp, int(f.is_down()), int(f.ride != null), snappedf(f.clock.delay, 0.001)]
	var at: Vector3 = game._focus()
	var rides := {}
	for k: Vector2i in online.rides:
		var r: Online.Ride = online.rides[k]
		rides["%s/%d" % [online.link.name_of(k.x), k.y]] = [snappedf(r.v.global_position.x, 0.01), snappedf(r.v.global_position.z, 0.01), r.v.kind]
	var mine := {}
	for v: Vehicle in game.vehicles:
		mine["%d" % online.number_of(v)] = [snappedf(v.global_position.x, 0.01), snappedf(v.global_position.z, 0.01), v.kind]
	return {"pos": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)], "hp": int(game.combat.hp), "down": int(online.dead > 0.0),
		"in": p.in_vehicle.kind if p.in_vehicle else "", "beside": int(p.passenger), "friends": fr, "rides": rides, "mine": mine,
		"unseen": snappedf(_unseen, 0.01), "kills": online.kills, "downs": online.downs, "out": online.link.sent_bytes, "inb": online.link.got_bytes,
		"hit_by_code": online.cheats.last_hit, "crows": snappedf(online.cheats.crows_t, 0.1), "splats": online.cheats.box.splats.size(),
		"giant": snappedf(game.player.body.skeleton.scale.x, 0.01), "dance": snappedf(online.cheats.dance_t, 0.1),
		"big": online.friends.values().map(func(f: NetPlayer) -> float: return snappedf(f.big, 0.01)),
		"npcs": game.npcs.npcs.filter(func(n: Npc) -> bool: return n.visible).size(), "cars": game.traffic.cars.filter(func(c: RoadTraffic.Car) -> bool: return not c.parked).size(),
		"their_npcs": online.people.size(), "their_cars": online.cars.size(), "fps": Engine.get_frames_per_second()}


## True once, when `what` first becomes the thing to do.
func _begin(what: String, delta: float) -> bool:
	_since += delta
	if _doing == what:
		return false
	_doing = what
	_since = 0.0
	note(what)
	return true


func _friend(who: String) -> NetPlayer:
	for f: NetPlayer in online.friends.values():
		if f.who == who:
			return f
	return null


func _walk_to(p: Vector3, run := false) -> float:
	var to: Vector3 = p - game.player.global_position
	to.y = 0.0
	game.cam.yaw = atan2(-to.x, -to.z)
	game.input.move = Vector2(0, 1) if to.length() > 0.6 else Vector2.ZERO
	game.input.sprint = run
	return to.length()


## Goes where there is something to see and looks at it, for pictures.
func _be_watcher(t: float, delta: float) -> void:
	var who := "driver"
	if t > 60.0:
		who = "shooter" if t < 65.0 else "rider"
	var f := _friend(who)
	if f == null:
		return
	if _begin("watch %s %d" % [who, int(t / 7.0)], delta) or f.here().distance_to(game.player.global_position) > 30.0:
		var ahead: Vector3 = f.ride.net_v * 3.0 if f.ride != null else Vector3.ZERO
		game._teleport(_clear_spot(f.here() + ahead, 6.0))
	var to: Vector3 = f.here() + Vector3(0, 0.6, 0) - game.cam.camera.global_position
	game.cam.yaw = atan2(-to.x, -to.z)
	game.cam.pitch = -0.1


## Somewhere `r` metres from `p` with nothing in between.
func _clear_spot(p: Vector3, r: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	for i in 16:
		var at := p + Vector3(r, 0, 0).rotated(Vector3.UP, i * TAU / 16.0)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.3, 0), at + Vector3(0, 1.3, 0), 1 | 2)
		if game._spot_ok(at) and space.intersect_ray(q).is_empty():
			return at + Vector3(0, 0.3, 0)
	return p + Vector3(0, 0.3, r)


## Cheat codes. The mark stands still; the caster looks at them from 9 m.
func _be_caster(t: float, delta: float) -> void:
	var m := _friend("mark")
	if m == null:
		return
	if _begin("stand by", delta):
		game._teleport(_clear_spot(m.here(), 9.0))
	var to: Vector3 = m.here() + Vector3(0, 1.0, 0) - game.cam.camera.global_position
	game.cam.yaw = atan2(-to.x, -to.z)
	game.cam.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	for step: Array in [[5.0, Cheats.UPARSE], [15.0, Cheats.CHAPPAL], [25.0, Cheats.KAUWA], [44.0, Cheats.VADAPAV]]:
		if t > step[0] and not _shots.has(step[1]):
			_shots[step[1]] = true
			if step[1] == Cheats.CHAPPAL:
				note("chappal straight away: " + online.cheats.why_not(step[1], m.id))
				online.cheats.last_hit = 0       # the rule is noted; on with the codes
			elif step[1] == Cheats.KAUWA:
				online.cheats.last_hit = 0
			if step[1] != Cheats.UPARSE:
				game._teleport(_clear_spot(m.here(), 7.0))     # the mark has been moved about
			game.combat.arsenal.holster()
			note("%s %s" % [Cheats.CODES[step[1]].word, online.cheats.cast(step[1], m.id if Cheats.CODES[step[1]].aimed else 0)])


func _be_mark(t: float, delta: float) -> void:
	_begin("stand", delta)
	var c := _friend("caster")
	if c != null:
		var to: Vector3 = c.here() + Vector3(0, 1.2 * c.big, 0) - game.cam.camera.global_position
		game.cam.yaw = atan2(-to.x, -to.z)
		game.cam.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	if t > 66.0 and not _shots.has("typed"):
		_shots["typed"] = true
		game.combat.arsenal.current = "pistol"
		for key: Key in [KEY_ENTER, KEY_N, KEY_A, KEY_A, KEY_C, KEY_H, KEY_O, KEY_ENTER]:
			var ev := InputEventKey.new()
			ev.keycode = key
			ev.physical_keycode = key
			ev.pressed = true
			Input.parse_input_event(ev)
		note("typed NAACHO")


func _be_driver(t: float, delta: float) -> void:
	if t < 6.0:
		if _begin("walk", delta):
			_last = game.player.global_position
		_walk_to(_last + Vector3(0, 0, -20.0 if t < 3.0 else 20.0))
	elif t < 14.0:
		if _begin("wait in taxi", delta):
			_path = _wander(MapData.get_map(), MapData.get_map().nearest_road(game.player.global_position, 80.0).e)
			_k = 0
			var a := _aim_from(4.0)
			_v = game._add_borrowed("taxi", 1, Transform3D(Basis.looking_at((_aim_from(8.0) - a).normalized(), Vector3.UP), a + Vector3(0, 0.3, 0)))
			_v.crashed.connect(func(_s: float, _o: Node) -> void: _hits += 1)
			game.player.enter(_v)
			_last = _v.global_position
		game.input.handbrake = true
	elif t < 36.0:
		_begin("drive", delta)
		if game.player.in_vehicle == _v and _v != null:
			_steer(delta)
	elif t < 42.0:
		_begin("stop", delta)
		game.input.brake = 1.0 if _v != null and is_instance_valid(_v) and _v.speed() > 0.5 else 0.0
		game.input.handbrake = true
		if _since > 3.0 and game.player.in_vehicle:
			game.player.exit_vehicle()
			game._teleport(_clear_spot(_v.global_position, 9.0))     # out in the open, to be shot at
			note("got off")
	else:
		_begin("stand", delta)


func _aim_from(s: float) -> Vector3:
	var map := MapData.get_map()
	var st := _path[0]
	return map.lane_point(st.x, st.y, 0, s if st.y > 0 else map.edge_length(st.x) - s)


func _be_rider(t: float, delta: float) -> void:
	var d := _friend("driver")
	if t < 8.0 or d == null:
		_begin("look on", delta)
	elif t < 14.0:
		if _begin("get in", delta) or (_since > 1.0 and game.player.in_vehicle == null):
			if d.ride != null:
				game._teleport(d.here() + d.ride.global_basis.x * 2.0)
				game.input.interact = true
				_since = 0.1
	elif t < 60.0:
		_begin("ride along", delta)
	else:
		_begin("stand about", delta)
		if game.player.in_vehicle:
			game.player.exit_vehicle()


func _be_biker(t: float, delta: float) -> void:
	# on and off, and once into something out of the traffic
	if fmod(t, 25.0) > 22.0:
		if _begin("off %d" % int(t / 25.0), delta) and game.player.in_vehicle:
			game.player.exit_vehicle()
		return
	var on: Vehicle = game.player.in_vehicle
	if on == null:
		_begin("get on %d" % int(t / 25.0), delta)
		if online.dead > 0.0 or game.crashes.is_adi_down():
			return
		var v: Vehicle = game.nearest_vehicle(game.player.global_position)
		if v == null and _since > 3.0:
			_since = 0.0
			online.bring_scooter()
			for b: Vehicle in game.vehicles:
				if b.global_position.distance_to(game.player.global_position) < 15.0:
					v = b
			if v != null:
				game._teleport(v.global_position + v.global_basis.x * 1.5)
		elif int(t / 25.0) % 2 == 1:
			var lane: Array = Places.lane_near(game.player.global_position)
			game.player.enter(game._add_borrowed("taxi", 1, Transform3D(Basis.looking_at(lane[1], Vector3.UP), lane[0] + Vector3(0, 0.3, 0))))
		elif v != null and _tick % 10 == 0:
			game.input.interact = true
		return
	if on != _v or _path.is_empty():
		_v = on
		_path = _wander(MapData.get_map(), MapData.get_map().nearest_road(on.global_position, 80.0).e)
		_k = 0
		_last = on.global_position
	_begin("ride %d" % int(t / 25.0), delta)
	_steer(delta)


func _be_gunner(t: float, delta: float) -> void:
	var b := _friend("biker")
	var inp: PlayerInput = game.input
	if t < 5.0 or b == null or b.is_down():
		_begin("look on", delta)
		return
	_begin("shoot", delta)
	game.combat.arsenal.current = "pistol"
	game.combat.arsenal.spare["pistol"] = 60
	if b.here().distance_to(game.player.global_position) > 28.0 and _since > 1.0:
		_since = 0.0
		var ahead: Vector3 = b.ride.net_v * 1.0 if b.ride != null else Vector3.ZERO
		game._teleport(_clear_spot(b.here() + ahead, 5.0))
	# at what is drawn, as a person does
	var chest: Vector3 = b.body.get_global_transform_interpolated().origin + Vector3(0, 1.15, 0)
	var cam: Node3D = game.cam.camera
	var aim: Vector3 = chest - cam.global_position
	game.cam.yaw = atan2(-aim.x, -aim.z)
	game.cam.pitch = atan2(aim.y, Vector2(aim.x, aim.z).length())
	inp.aim = true
	# a slow browser only looks at the last tick of a frame's four
	inp.fire_pressed = _since > 0.3 and _tick % 12 < (4 if OS.has_feature("web") else 1) and not b.safe()
	if inp.fire_pressed:
		var way := (chest - cam.global_position).normalized()
		var off := rad_to_deg(way.angle_to(-cam.global_basis.z))
		var q := PhysicsRayQueryParameters3D.create(game.player.global_position + Vector3(0, 1.4, 0), chest, Combat.SHOT_MASK, [game.player.get_rid()])
		var met: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(q)
		note("fire %d hits %d %s %.0f m/s, %.0f m, aim off %.1f, in the way: %s" % [game.combat.shots, game.combat.hits, b.ride.kind if b.ride else "on foot",
			b.ride.net_v.length() if b.ride else 0.0, aim.length(), off, met.collider.name if not met.is_empty() else "nothing"])


func _be_shooter(t: float, delta: float) -> void:
	var d := _friend("driver")
	var inp: PlayerInput = game.input
	if t < 42.0 or d == null:
		_begin("look on", delta)
	elif t < 45.0:
		if _begin("go to driver", delta):
			online.go_to(d.id)
			game._teleport(_clear_spot(d.here(), 5.0))
	elif t < 62.0 and online.kills == 0:
		if _begin("shoot", delta):
			game.combat.arsenal.current = gun
		var to: Vector3 = d.global_position + Vector3(0, 1.1, 0) - game.player.global_position - Vector3(0, 1.4, 0)
		var far := Vector2(to.x, to.z).length()
		if far > 9.0:
			_walk_to(d.global_position, true)
			return
		if _since > 5.0:                  # something is in the way: from another side
			_since = 0.0
			game._teleport(_clear_spot(d.global_position, _rng.randf_range(3.5, 7.0)))
			return
		var cam: Node3D = game.cam.camera
		var aim: Vector3 = d.global_position + Vector3(0, 1.1, 0) - cam.global_position
		game.cam.yaw = lerp_angle(game.cam.yaw, atan2(-aim.x, -aim.z), 0.5)
		game.cam.pitch = lerpf(game.cam.pitch, atan2(aim.y, Vector2(aim.x, aim.z).length()), 0.5)
		inp.aim = true
		inp.fire_pressed = _since > 1.0 and _tick % 12 == 0
		if inp.fire_pressed:
			var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 30.0, Combat.SHOT_MASK, [game.player.get_rid()])
			var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(q)
			note("fire %d, %s in hand, at %s" % [game.combat.shots, game.combat.arsenal.current, hit.collider.name if not hit.is_empty() else "nothing"])
	elif t < 66.0:
		if _begin("take the taxi", delta) or (_since > 1.0 and game.player.in_vehicle == null):
			for k: Vector2i in online.rides:
				var v: Vehicle = online.rides[k].v
				if v.kind == "taxi" and k.x == d.id:
					game.combat.arsenal.holster()
					game._teleport(v.global_position + v.global_basis.x * 2.0)
					inp.interact = true
					_since = 0.1
					return
	else:
		var r := _friend("rider")
		if _begin("run the rider over", delta) and r != null and game.player.in_vehicle:
			var v: Vehicle = game.player.in_vehicle
			var lane := Places.lane_near(r.global_position)
			var dir: Vector3 = lane[1]
			v.place(r.global_position - dir * 16.0 + Vector3(0, 0.4, 0), dir)
		if _since > 0.5 and _since < 5.0:
			inp.throttle = 1.0
		else:
			inp.handbrake = true


var _score := ""
var _over_t := 0.0
var _pressed := false
var _lat := 0.0
var course := 0                    ## --net-course=N: what the racers vote for
var _shot_plan := {}
var _holds := false


## Gets a match up or joins it, and plays to the end.
func _be_cricketer(t: float, delta: float) -> void:
	_play_match(GroundGames.CRICKET, t, delta)


func _be_footballer(t: float, delta: float) -> void:
	_play_match(GroundGames.FOOTBALL, t, delta)


func _be_racer(t: float, delta: float) -> void:
	_play_match(GroundGames.RACE, t, delta)


func _be_dasher(t: float, delta: float) -> void:
	_play_match(GroundGames.DASH, t, delta)


func _be_autoballer(t: float, delta: float) -> void:
	_play_match(GroundGames.AUTO_FOOTBALL, t, delta)


func _be_baraati(t: float, delta: float) -> void:
	_play_match(GroundGames.BARAAT, t, delta)


func _be_kiter(t: float, delta: float) -> void:
	_play_match(GroundGames.KITES, t, delta)


func _be_caromer(t: float, delta: float) -> void:
	_play_match(GroundGames.CARROM, t, delta)


func _be_angler(t: float, delta: float) -> void:
	_play_match(GroundGames.FISHING, t, delta)


func _play_match(kind: int, t: float, delta: float) -> void:
	var m: GroundMatch = online.games.matches[kind]
	_holds = false
	var first := online.link.id == 1 and t < 50.0
	if m.my_place() < 0 and _score == "" and t > 1.0 and (first and not m.on() or m.on()) and _tick % 30 == 0:
		note("asks to play")
		online.games.join(kind)
	if m.my_place() < 0:
		if _score != "":
			_over_t += delta
			if _over_t > 6.0:
				note("done")
				game.quit_game(0)
		elif t > 60.0:
			note("never got in")
			game.quit_game(5)
		return
	var now := _score_of(m)
	if m.phase != GroundMatch.OVER and now != _score:
		_score = now
		note("score %s umpire %d seq place %d" % [now, m.umpire, m.my_place()])
	if out_dir != "" and DisplayServer.get_name() != "headless" and _tick % 90 == 0:
		DirAccess.make_dir_recursive_absolute(out_dir)
		game.get_viewport().get_texture().get_image().save_jpg("%s/%s_%04d.jpg" % [out_dir, role, _tick / 30], 0.85)
	if m is CricketMatch:
		_bat_and_bowl(m)
	elif m is Baraat:
		_wedding(m, delta)
	elif m is CityRace:
		_race(m, delta)
	elif m is AutoFootball:
		_bump_about(m, delta)
	elif m is TrainDash:
		_dash(m)
	elif m is FootballMatch:
		_kick_about(m)
	elif m is KiteMatch:
		_fly_about(m)
	elif m is CarromMatch:
		_strike_coins(m)
	elif m is FishingMatch:
		_fish(m)
	elif m is HoliMatch:
		_pelt(m)
	elif m is HandiMatch:
		_keep_time(m)
	_holds = game.input.fire and (m is KiteMatch or m is CarromMatch or m is FishingMatch)


## A match takes the trigger from the input every frame, a hand on the mouse
## gives it back every frame, and I only think 30 times a second.
func _process(_delta: float) -> void:
	if _holds:
		game.input.fire = true


func _score_of(m: GroundMatch) -> String:
	if m is RoamMatch:
		return _so_far(m)
	if m is CricketMatch:
		return str([m.score, m.wkts, m.balls, m.innings])
	if m is KiteMatch:
		return str(m.kites.map(func(k: KiteMatch.Kite) -> int: return k.points()))
	if m is CarromMatch:
		return str(m.points)
	if m is FishingMatch:
		return str(m.rods.map(func(r: FishingMatch.Rod) -> String: return "%.1f" % r.total))
	if m is HoliMatch:
		return str(m.scores)
	if m is HandiMatch:
		return str(m.level)
	return str(m.goals)


## After the kite nearest to mine, over its string and back.
func _fly_about(m: KiteMatch) -> void:
	var me := m.my_place()
	var inp: PlayerInput = game.input
	var k := m.kites[me]
	var t := m.age()
	var j := (me + 1 + int(t / 12.0) % 7) % 8
	var side := KiteMatch.hand_x(me) - KiteMatch.hand_x(j)
	var to := m.kites[j].p - Vector2(side, 0).limit_length(6.0) * (0.8 + 0.8 * sin(t * 3.0)) - k.p
	inp.move = (to * 0.4).limit_length(1.0)
	inp.fire = m._contact(me) >= 0 and k.wear < 0.7
	inp.aim = k.wear >= 0.7


func _strike_coins(m: CarromMatch) -> void:
	var inp: PlayerInput = game.input
	if not m.my_turn():
		_shot_plan = {}
		return
	if _shot_plan.is_empty():
		_shot_plan = CarromMatch.plan(m.coins, m.turn, _rng)
	var v: Vector2 = _shot_plan.v
	var off: float = _shot_plan.x - m._my_x
	inp.move.x = clampf(off * 20.0, -1.0, 1.0) if m._pull < 0.0 else 0.0
	m._my_way = Vector2.UP.angle_to(v)      # not by the mouse: a look I set here counts once for every frame drawn until my next turn
	if absf(off) < 0.01 and m.age() - m.phase_t > 1.5:
		inp.fire = m._pull < 0.0 or CarromMatch.speed_of(m.charge()) < v.length()
		inp.fire_pressed = m._pull < 0.0        # until a frame has seen it: they can be slow


func _fish(m: FishingMatch) -> void:
	var inp: PlayerInput = game.input
	var r := m.rods[m.my_place()]
	match r.does:
		FishingMatch.READY:
			var to := m.shoal(0, m.age()) - m.spot(m.my_place())
			inp.move.x = clampf((atan2(to.x, -to.z) - m._aim) * 5.0, -1.0, 1.0)
			var want := clampf((Vector2(to.x, to.z).length() - FishingMatch.NEAREST) / (FishingMatch.FARTHEST - FishingMatch.NEAREST), 0.05, 0.95)
			inp.fire = m.age() - r.since > 1.0 and m.power() < want
			inp.fire_pressed = inp.fire and m._power < 0.0
		FishingMatch.BITE:
			inp.fire = m.age() - r.since > 0.25
			inp.fire_pressed = inp.fire
		FishingMatch.FIGHT:
			inp.fire = r.pull < 0.75
			inp.move.x = -m._side


func _be_reveller(t: float, delta: float) -> void:
	_play_match(GroundGames.HOLI, t, delta)


func _be_govinda(t: float, delta: float) -> void:
	_play_match(GroundGames.HANDI, t, delta)


var _wound := 0.0


## Holi: walk up to the nearest of the others and let fly; empty, run to a drum.
func _pelt(m: HoliMatch) -> void:
	if m.phase != HoliMatch.PLAY:
		return
	var inp: PlayerInput = game.input
	var me := m.my_place()
	var at := m.where(me)
	var foe := Vector3.INF
	for i in GroundMatch.PLACES:
		if GroundMatch.team(i) != GroundMatch.team(me) and at.distance_to(m.where(i)) < at.distance_to(foe):
			foe = m.where(i)
	if m.ammo[me] <= 0 and not m.matka_full[me]:
		var tub: Vector3 = HoliMatch.TUBS[0]
		for p: Vector3 in HoliMatch.TUBS:
			if at.distance_to(p) < at.distance_to(tub):
				tub = p
		_walk_to(m.global_transform * tub, true)
		_wound = 0.0
		return
	if at.distance_to(foe) > 10.0 and _wound == 0.0:
		_walk_to(m.global_transform * foe, true)
		return
	game.cam.yaw = m.global_rotation.y + GroundMatch.yaw_to(foe - at)
	_wound += 1.0 / Engine.physics_ticks_per_second
	inp.fire = _wound < 0.55
	if _wound > 1.1:
		_wound = 0.0


func _keep_time(m: HandiMatch) -> void:
	if m._beat != null:
		m._beat.autoplay = true
	if m.phase != HandiMatch.PLAY:
		return
	var inp: PlayerInput = game.input
	var me := m.my_place()
	if m.at_top(GroundMatch.team(me)) and m.smasher(GroundMatch.team(me)) == me:
		inp.jump = absf(HandiMatch.swing_at(m.age() - m.phase_t)) < 0.15
	else:
		inp.interact = m.pots[me] > 0 and _tick % 90 == 0


## Nothing until it is over: then who came where, which all must agree on.
func _so_far(m: RoamMatch) -> String:
	if m.phase != m.result_phase():
		return _score
	if m is Baraat:
		var b := m as Baraat
		return str([b.called(b.driver) if b.driver == b.my_place() else "@", snappedf(b.runs[b.driver].fin - b.go_t, 0.1), b.tiers, b.cleared]).replace("@", b.called(b.driver))
	return str(m.order().map(func(i: int) -> Array: return [m.called(i), "out" if m.runs[i].out else snappedf(m.runs[i].fin - m.go_t, 0.1)]))


## Drives the course as somebody with a keyboard would, with real physics.
func _race(m: CityRace, delta: float) -> void:
	var inp: PlayerInput = game.input
	var me := m.my_place()
	if m.phase == RoamMatch.GATHER:
		inp.gun_slot = course + 1 if m.votes[me] == 0 else 0
		return
	if m.course == null or m.phase == m.result_phase() or not m.in_it(me):
		return
	inp.throttle = 1.0 if m.phase == CityRace.RACE and m.age() > m.go_t - 0.4 else 0.0
	var v: Vehicle = game.player.in_vehicle
	if not m.started() or v == null or not m.now_playing(me):
		return
	var s := m.runs[me].s
	var sp := v.speed()
	var half := maxf(m.course.half_at(s) - 1.2, 0.8)
	if _tick % 5 == 0:
		m.runs[me].v = sp
		m.runs[me].lat = _lat
		_lat = m._way_round(me, clampf(_lat * 0.9, -half, half), half)
	var to: Vector3 = (m.course.at(s + 5.0 + sp * 0.5, _lat)[0] as Vector3) - v.global_position
	to.y = 0.0
	var err := (-v.global_basis.z).signed_angle_to(to.normalized(), Vector3.UP)
	inp.steer = clampf(-err * 2.4, -1.0, 1.0)
	var want := m.course.pace(s, v.profile.grip_cap * 0.55, v.profile.brake * 0.45)
	if m.runs[me].mind.get("stop", false):
		want = minf(want, 5.0)
	inp.throttle = 1.0 if sp < want else 0.0
	inp.brake = 1.0 if sp > want + 1.5 else 0.0
	inp.sprint = m.chai > 0.5 or m.burning and want > sp
	inp.interact = m.item != CityRace.NOTHING and _tick % 45 == 0
	_stuck = _stuck + delta if absf(sp) < 1.0 else 0.0
	if _stuck > 2.5:
		_stuck = 0.0
		inp.talk = true
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = BoxShape3D.new()
		q.shape.size = Vector3(3.0, 1.0, 7.0)
		q.collision_mask = v.collision_mask
		q.exclude = [v.get_rid()]
		q.transform = v.global_transform.translated(Vector3(0, 0.6, 0))
		note("stuck at %d m, %.1f off the line, wants %.1f, heading off %.1f, stop %s, %s, against %s" % [s, m.course.along(v.global_position, s).y, want, err, m.runs[me].mind.get("stop", false), str(v.global_position.round()), str(game.get_world_3d().direct_space_state.intersect_shape(q).map(func(h: Dictionary) -> String: return str(h.collider.name)))])
	if _tick % 150 == 0:
		note("racing %d m, %.0f m/s, chai %.2f, place %d, others %s" % [s, sp, m.chai, m.rank(me), str(m.players().map(func(i: int) -> int: return int(m.runs[i].s)))])


## An auto as the computer players drive theirs, but with keys and real physics.
func _bump_about(m: AutoFootball, delta: float) -> void:
	var inp: PlayerInput = game.input
	var v: Vehicle = game.player.in_vehicle
	if m.phase != AutoFootball.PLAY or v == null:
		_stuck = 0.0
		return
	var go := m._plan(m.my_place(), m.age())
	var to := m.global_transform * (go[0] as Vector3) - v.global_position
	to.y = 0.0
	var err := (-v.global_basis.z).signed_angle_to(to.normalized(), Vector3.UP)
	var sp := v.speed()
	_stuck = _stuck + delta if absf(sp) < 0.7 or _stuck > 1.2 else 0.0
	if _stuck > 1.2:                    # nose to the boards
		inp.brake = 1.0
		inp.steer = clampf(err * 2.0, -1.0, 1.0)
		if _stuck > 2.6:
			_stuck = 0.0
	else:
		inp.steer = clampf(-err * 2.4, -1.0, 1.0)
		inp.throttle = 1.0 if to.length() > 2.0 else 0.0
		inp.brake = 1.0 if absf(err) > 1.3 and sp > 6.0 else 0.0
		inp.sprint = absf(err) < 0.3 and m.chai > 0.3 or m.burning
		inp.interact = _tick % 200 == 0
	if _tick % 300 == 0:
		note("auto at %s, %.0f m/s, ball %s, chai %.2f, last %d" % [str(m.where(m.my_place()).round()), sp, str(m.ball_at(m.age()).round()), m.chai, m._last])


## Drives the cake gently, or rides ahead and clears the road.
func _wedding(m: Baraat, delta: float) -> void:
	var inp: PlayerInput = game.input
	var me := m.my_place()
	if m.phase == RoamMatch.GATHER:
		inp.gun_slot = course + 1 if m.votes[me] == 0 else 0
		return
	var v: Vehicle = game.player.in_vehicle
	if m.course == null or m.phase != CityRace.RACE or not m.in_it(me) or not m.started() or v == null or not m.now_playing(me):
		return
	var s := m.runs[me].s
	var sp := v.speed()
	var half := maxf(m.course.half_at(s) - 1.2, 0.8)
	var driving := me == m.driver
	if _tick % 5 == 0:
		m.runs[me].v = sp
		m.runs[me].lat = _lat
		_lat = m._way_round(me, clampf(_lat * 0.9, -half, half), half)
	var to: Vector3 = (m.course.at(s + 5.0 + sp * 0.5, _lat)[0] as Vector3) - v.global_position
	to.y = 0.0
	var err := (-v.global_basis.z).signed_angle_to(to.normalized(), Vector3.UP)
	inp.steer = clampf(-err * (1.5 if driving else 2.4), -1.0, 1.0)
	var want := minf(m.course.pace(s, 3.0 if driving else v.profile.grip_cap * 0.5, 2.5), 11.0 if driving else 20.0)
	var k := m.next_block(s - 1.0)
	var gap: float = m.blocks()[k][0] - s if k >= 0 else INF
	var what: int = m.blocks()[k][1] if k >= 0 else -1
	if k >= 0:
		if what != Baraat.BARRIER:
			want = minf(want, sqrt(2.0 * 2.0 * maxf(gap - (6.0 if driving else 4.5), 0.0)))
		elif driving:
			want = minf(want, 3.5 + sqrt(2.0 * 2.0 * maxf(gap - 6.0, 0.0)))
		inp.horn = what == Baraat.COWS and gap < 10.0
		inp.interact = what == Baraat.DANCERS and gap < 10.0 and _tick % 12 == 0
	if not driving:
		var ahead := s - m.runs[m.driver].s
		if ahead > 170.0 or k < 0 and ahead > 14.0:
			want = 0.0
		if m.crow_t > 0.0:
			inp.horn = absf(ahead) < Baraat.SHOO_R + 6.0
			inp.talk = absf(ahead) > 45.0 and _tick % 30 == 0
	elif m.runs[me].mind.get("stop", false):
		want = minf(want, 3.0)
	inp.throttle = clampf((want - sp) * (0.4 if driving else 1.0), 0.0, 1.0)
	inp.brake = clampf((sp - want - 0.5) * (0.25 if driving else 1.0), 0.0, 1.0)
	_stuck = _stuck + delta if absf(sp) < 0.6 and want > 2.0 else 0.0
	if _stuck > 3.0:
		_stuck = 0.0
		inp.talk = true
		note("stuck at %d m, wants %.1f, stop %s" % [s, want, m.runs[me].mind.get("stop", false)])
	if _tick % 150 == 0:
		note("%s %d m, %.0f m/s, block %s in %.0f, %d tiers, lean %.2f, last fall %s, crows %s, others %s, fps %d" % ["driving" if driving else "riding", s, sp, str(what), gap, m.tiers, m.tilt.length(), str(m.fell_by.round()), m.crow_t > 0.0, str(m.players().map(func(i: int) -> int: return int(m.runs[i].s))), Engine.get_frames_per_second()])


## Runs up the platforms, rides on the beat, jumps off as it slows down.
func _dash(m: TrainDash) -> void:
	var inp: PlayerInput = game.input
	var me := m.my_place()
	if m.phase != TrainDash.RUN_P or not m.now_playing(me) or not m.started():
		return
	var t := m.age()
	var seat := m.my_seat()
	var what := "seat %d" % seat if seat > 0 else "on foot at %d" % m._at
	if what != _doing:
		_doing = what
		note("%s, %.0f m, train %.0f m/s, dum %.2f, place %d, others %s seats %s" % [what, m.runs[me].s, m.train_speed(t), m.dum, m.rank(me),
			str(m.players().map(func(i: int) -> int: return int(m.runs[i].s))), str(Array(m.doors))])
	if seat > 0:
		if m.can_jump():
			var last := t > m.dep(1)
			inp.jump = _tick % 4 == 0 and m.train_speed(t) < 6.3 and (last or seat < 14 and t < m.arr(1) + 1.0)
			return
		for n: Dictionary in m._notes:
			if not n.done and absf(n.t - t) < 0.06 and (int(n.t * 2.0) % 9 != 0):
				inp.move.x = [1.0, -1.0, 0.0][n.kind]
				inp.jump = n.kind == TrainDash.HOLD_ON
		return
	if t < m._hold_t:
		return
	var x := m.x_of(m.runs[me].s, m._at)
	if _tick % 90 == 0:
		note("at x %.0f, %.1f across, %s, train leaves in %.0f" % [x, m.runs[me].lat, str(game.player.global_position.round()), m.dep(m._at) - t])
	var lat: float = m.runs[me].lat
	var to := 6.0
	for b: Array in m.things(m._at).bags:
		if b[0] > x and b[0] < x + 2.2 and absf(b[1] - lat) < 1.0:
			inp.jump = _tick % 3 == 0
	inp.sprint = m.dum > 0.3
	var ahead := 6.0
	if m._at < 2 and (m.dep(m._at) - t < 4.0 or m.runs[me].s > m.door_dist(TrainDash.Q_MOST, t) - 1.0):
		to = 5.2
		var q := m._door_near(m.runs[me].s, t)
		if q >= 0:
			ahead = clampf(m.door_dist(q, t) - m.runs[me].s, -3.0, 3.0)
		inp.interact = m.boardable() >= 0
	_walk_to(m.spot_at(m.runs[me].s + ahead, to), inp.sprint)


func _bat_and_bowl(m: CricketMatch) -> void:
	var inp: PlayerInput = game.input
	var me := m.my_place()
	var now := m.age()
	if me == m.striker and m.phase in [CricketMatch.RUNUP, CricketMatch.PLAY] and not m.hit and m.flight != null:
		var at := m.flight.passes_z(CricketMatch.MEETS) - CricketMatch.SWING_T
		var side := CricketMatch.lane_of(m.flight)
		inp.move = Vector2(side, 0.0 if side != 0 else -1.0)
		inp.jump_held = now < at - 0.01 and now > at - [0.35, 0.8, 1.2][m.seq % 3]
	elif me == m.striker and m.hit and m.run_t == 0.0 and m.runs < 1:
		inp.jump = _tick % 20 == 0
	elif me == m.bowler and m.phase == CricketMatch.READY:
		inp.fire = now - m.phase_t > 0.6 and now - m.phase_t < 1.2
		inp.fire_pressed = inp.fire and not _pressed
		_pressed = inp.fire
	elif not m.batting_side(me) and m.phase == CricketMatch.PLAY and m.hit and m.holder == GroundMatch.NOBODY:
		_walk_to(m.global_transform * m.ball_at(now + 0.4), true)


func _kick_about(m: FootballMatch) -> void:
	if m.phase != FootballMatch.PLAY:
		return
	var inp: PlayerInput = game.input
	var me := m.my_place()
	var held: int = m.ball_now()[0]
	var to := m.ball_at(m.age() + 0.3)
	if held == me:
		to = Vector3(0, 0, FootballMatch.attack(GroundMatch.team(me)) * FootballMatch.HALF.y)
	var d := m.global_basis * (to - m.where(me))
	# the match has its own view: the keys go by that
	d = Basis(Vector3.UP, game.cam.yaw).inverse() * d
	inp.move = Vector2(d.x, -d.z).normalized()
	inp.sprint = true
	inp.shoot = held == me and to.distance_to(m.where(me)) < 14.0 and _tick % 30 < 18
	inp.pass_ball = held == me and to.distance_to(m.where(me)) > 22.0 and _tick % 60 < 10
	inp.jump = held != me and held != GroundMatch.NOBODY and GroundMatch.team(held) != GroundMatch.team(me) and to.distance_to(m.where(me)) < 3.0 and _tick % 15 == 0



# ------------------------------------------------------------------ driving to a game together

var _trip: TripBot
var _trip_no := 0
var _trip_kind := GroundGames.KITES
var _car: Vehicle
var _bumped := 0
var _was_going := false
var _in_t := 0.0
var _shot_n := 0
var _sat_as := -1


func _be_tripper(t: float, delta: float) -> void:
	var inp: PlayerInput = game.input
	var me := int(role.trim_prefix("tripper")) if role != "tripper" else 0
	if _trip == null:
		_trip = TripBot.new(game, "")
		_trip.keys = false
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--net-trip="):
				_trip_kind = int(a.get_slice("=", 1))
		game.chaos.crashed(0.0)
	var lead: NetPlayer = null
	for f: NetPlayer in online.friends.values():
		if f.who == "tripper":
			lead = f
	var road := Places.lane_near(Places.pos("adi_chawl"))
	road = Places.lane_near(road[0] + road[1] * 30.0)       # clear of the row of scooters all begin with
	var dir: Vector3 = road[1]
	if t > 1.0 and _car == null and me != 2:
		var at: Vector3 = road[0] - dir * (12.0 if me == 1 else (me * 9.0 + 10.0 if me > 1 else 0.0))
		_car = game._add_borrowed("hatch" if me < 2 else "scooter", me, Transform3D(Basis.looking_at(dir, Vector3.UP), at + Vector3(0, 0.3, 0)))
		game.player.enter(_car)
		note("in my car")
	if me == 2 and lead != null and t > 9.0 and game.player.in_vehicle == null and _in_t == 0.0:
		var v := lead.ride
		if v != null:
			game.player.global_position = v.global_position - v.global_basis.x * 1.8 + Vector3(0, 0.3, 0)
			if online.get_in() and game.player.passenger:
				note("got in, seat %d" % game.player.seat_no)
	if t < 9.0:
		if me == 1 and t > 3.0 and _car != null and lead != null and lead.ride != null:
			inp.throttle = 1.0 if _car.global_position.distance_to(lead.ride.global_position) > 2.5 and _bumped == 0 else 0.0
			inp.brake = 1.0 if _bumped > 0 else 0.0
			inp.steer = clampf(_car.global_basis.z.signed_angle_to(_car.global_position - lead.ride.global_position, Vector3.UP) * -2.0, -1.0, 1.0)
			if game.chaos.knocks > 0 and _bumped == 0:
				_bumped = 1
				note("ran into tripper, my speed after %.1f" % _car.linear_velocity.length())
		if me == 0 and _car != null and _bumped == 0 and _car.linear_velocity.length() > 1.5 and t > 3.5:
			_bumped = 1
			note("I was bumped, to %.1f m/s" % _car.linear_velocity.length())
		return
	if me == 0 and t > 14.0 and _trip_no == 0:
		_trip_no = 1
		online.chalo.call_all(_trip_kind)
		note("called")
	if me != 0 and _trip_no == 0 and online.chalo.offered != Vector2i.ZERO:
		_trip_no = 1
		online.chalo.press()
		note("coming along")
	if online.chalo.going():
		_was_going = true
		if game.player.in_vehicle != null and not game.player.passenger:
			if _trip._v != game.player.in_vehicle:
				_trip.take(game.player.in_vehicle, online.chalo.goal)
			if online.chalo.riders[online.link.id].in_t == 0.0:
				_trip.go(delta)
				if online.chai.level > 0.6:
					_sip = 1.5
				_sip -= delta
				inp.sprint = _sip > 0.0
				_sipped += delta if online.chai.burning else 0.0
			else:
				inp.brake = 1.0
			if _trip._stuck > 0.9 or _trip._back > 1.5:
				online.back_on_the_road()
		elif game.player.passenger:
			if game.combat.arsenal.current == "" and _tick % 60 == 0:
				game.combat.arsenal.pick_slot(1)
			inp.fire = _tick % 40 < 6
			inp.fire_pressed = _tick % 40 == 0
			_shot_n = game.combat.shots
			_sat_as = game.player.seat_no
		if online.chalo.riders[online.link.id].in_t > 0.0 and _in_t == 0.0:
			_in_t = online.link.room_age
			note("there, %s, %d m to go for the others" % [RoamMatch.nth(online.chalo.place(online.link.id)), online.chalo.riders.values().reduce(func(a: float, r: Chalo.Rider) -> float: return maxf(a, r.left), 0.0)])
	elif _was_going:
		var m := online.games.mine()
		if m != null and m._was_in >= 0:
			note("playing %s with %d friends, points %d, chai %.0f s, shots %d, seat %d, order %s, notes %s" % [m.title, m.humans().size() - 1, online.chalo.points, _sipped, _shot_n, _sat_as,
				str(online.chalo.card.get("rows", []).map(func(r: Array) -> String: return "%s %d" % [r[0], r[1]])), str(online.chalo.card.get("notes", []))])
			_was_going = false
			_in_t = t
	elif _trip_no == 1 and _in_t > 0.0 and t > _in_t + 5.0:
		KeyBot.hold_keys("", "")
		note("done")
		game.quit_game(0)
	if t > 230.0:
		note("BAD: never got there, %.0f m to go" % (online.chalo.riders[online.link.id].left if online.chalo.going() else -1.0))
		game.quit_game(5)

var _sip := 0.0
var _sipped := 0.0


# ------------------------------------------------------------------ pictures of friends in one vehicle

const POSES := [["scooter", 0.0], ["scooter", 1.4], ["hatch", 0.5], ["hatch", -1.2], ["auto", 0.6], ["auto", 2.6], ["taxi", 2.7]]
var _pose_i := -1
var _pose_t := 0.0

## "poser", alone with --shots-out=DIR: friends made up here sit in my vehicle
## with guns out, one kind after the other, then the list, the call, the trip
## and its end are drawn.
func _be_poser(_t: float, delta: float) -> void:
	if online.friends.is_empty():
		for id: int in [2, 3, 4]:
			online.link.peers[id] = {"name": ["Dana", "Rohan", "Zoya"][id - 2], "look": id}
			online._on_joined(id)
		game.combat.arsenal.give("pistol", 0)
	_pose_t += delta
	var n := POSES.size()
	if _pose_t > 2.5:
		_pose_t = 0.0
		_pose_i += 1
		if _pose_i > 0:
			DirAccess.make_dir_recursive_absolute(out_dir)
			game.get_viewport().get_texture().get_image().save_png("%s/pose_%02d.png" % [out_dir, _pose_i])
		if _pose_i < n:
			var lane := Places.lane_near(Places.pos("adi_chawl"))
			if game.player.in_vehicle:
				game.player.exit_vehicle()
			for v: Vehicle in game.vehicles.duplicate():
				game._drop_vehicle(v)
			_car = game._add_borrowed(POSES[_pose_i][0], 1, Transform3D(Basis.looking_at(lane[1], Vector3.UP), lane[0] + Vector3(0, 0.3, 0)))
			game.player.enter(_car)
		elif _pose_i == n:
			online.chalo.open = true
		elif _pose_i == n + 1:
			online.chalo.open = false
			online.chalo._theirs[2] = Vector2i(5, 2)
			online.chalo.offered = Vector2i(5, 2)
			online.chalo.offered_kind = GroundGames.CRICKET
			online.chalo.offered_t = 60.0
		elif _pose_i == n + 2:
			online.chalo.press()
			for k in 3:
				var r := Chalo.Rider.new()
				r.left = 400.0 + k * 230.0
				r.in_t = online.link.room_age if k == 1 else 0.0
				r.drift = 200 * k
				r.knocks = k * 2
				online.chalo.riders[k + 2] = r
			online.chai.level = 0.7
		elif _pose_i == n + 3:
			for id: int in [2, 4]:
				online.chalo.riders[id].in_t = online.link.room_age + id
			online.chalo.riders[1].in_t = online.link.room_age + 9.0
			online.chalo._finish()
			online.chalo._wait_kind = 0
		else:
			game.quit_game(0)
			return
	if _car == null or not is_instance_valid(_car):
		return
	game.input.look.x = 0.0
	game.cam._manual_t = 1.0
	game.cam.yaw = _car.global_basis.get_euler().y + (POSES[mini(_pose_i, n - 1)][1] if _pose_i < n else 0.0)
	game.cam.pitch = -0.1
	var now := Time.get_ticks_msec() / 1000.0
	for id: int in [2, 3, 4]:
		online.friends[id].seat = id - 2
		var fits := id - 2 < Companion.seats(_car)
		online.friends[id].heard({"t": now, "flags": (NetPlayer.PASSENGER | NetPlayer.AIMING) if fits else 0, "pos": _car.global_position + Vector3(id, 0, 3), "rot": Quaternion(Vector3.UP, _car.global_basis.get_euler().y + [0.3, 1.4, -1.5][id - 2]),
			"pitch": 0.0, "vel": Vector3.ZERO, "gun": ["pistol", "machhar", "sarkari"][id - 2], "hp": 100, "kills": 0, "downs": 0, "ride_of": online.link.id, "ride": online.number_of(_car)}, now)
