class_name NetBot
extends DriveBot
## Plays Online by itself, to test several real copies of the game against each
## other (tools/net/try_online.py starts them and reads what they wrote).
## `--net-bot=ROLE,PLAYERS` with `--net-log=FILE`; ROLE is "driver", "shooter",
## "rider" or "watcher". Once everybody is in sight they go through one plan:
## the driver waits in a taxi, the rider gets in, they drive about, the shooter
## goes to the driver, shoots them, takes the taxi and runs the rider over.

const SPOT := 6.0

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
var skip := 0.0                    ## --net-from=SECONDS: begin that far into the plan


func _init(g: Node, shots: String) -> void:
	super(g, shots)
	name = "DriveBot"                 # the game reads no keyboard beside one
	keys = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--net-bot="):
			role = a.substr(10).get_slice(",", 0)
			players = int(a.get_slice(",", 1))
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
	var t := online.link.room_age - _start_t + skip
	call("_be_" + role, t, delta)
	for at: float in [4.0, 11.0, 24.0, 44.5, 46.5, 47.5, 48.5, 50.0, 64.0, 66.8, 67.6, 68.4, 70.0]:
		if t > at and not _shots.has(at):
			_shots[at] = true
			if out_dir != "" and DisplayServer.get_name() != "headless":
				DirAccess.make_dir_recursive_absolute(out_dir)
				game.get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out_dir, role, at])
	if t > 85.0:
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
		"kills": online.kills, "downs": online.downs, "out": online.link.sent_bytes, "inb": online.link.got_bytes,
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
			game.combat.arsenal.current = "pistol"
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
