class_name HitBot
extends Node
## Hits one of everything (`--hit-bot --new-game`): every kind of person and
## vehicle on the street, with a bumper, a fist and a bullet, and lists what
## did not react. No story missions are played. Exits 0 when everything did.
## `--hit-each=N` tries each pair N times (default 3), `--hit-at=N` stays at
## one of the eleven places, to run them side by side.

const KIND_NAMES := ["walker", "smart NPC", "commuter", "stall/bench person", "painted lane", "story person"]
const HOW := ["car", "fist", "gun"]

var game: Node
var each := 3
var only := -1
var _places: Array[Vector3] = []
var _place := 0
var _t := 4.0
var _todo: Array = []              ## [what, how, StreetFolk.One or body]
var _done := {}                    ## "what by how" -> [reacted, tries]
var _missed: Array[String] = []
var _unreached := 0
var _car: Vehicle
var _aim_at: Variant = null       ## what the car is being driven into
var _target: Node3D
var _met: Node                     ## what it crashed into last
var _reached := true               ## the car got to it
var _felt := false
var _why := ""
var _check := Callable()
var _label := ""


func _init(g: Node) -> void:
	game = g
	name = "HitBot"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hit-each="):
			each = int(a.substr(11))
		elif a.begins_with("--hit-at="):
			only = int(a.substr(9))


func _ready() -> void:
	for id: String in ["tapri", "adi_chawl", "the_terminus", "grant_road", "colaba_tip"]:
		_places.append(Places.pos(id))
	_places.append(ReelSite.ORIGIN + Vector3(3, 0, 3))
	_places.append((PoliceBooths.spots()[0] as Transform3D).origin)
	var net := TransitNet.get_net()
	for i in [0, net.stops.size() / 2]:
		_places.append(net.stops[i].pos)
	for l in net.lines.slice(0, 2):
		_places.append(l.point(float(l.stations[0].s)) + Vector3(0, 1, 0))
	if only >= 0:
		_places = [_places[only]]
	_go()


func _go() -> void:
	if game.player.in_vehicle:
		game.player.exit_vehicle()
	_stand(_places[_place])
	_t = 5.0


func _stand(at: Vector3) -> void:
	game.player.global_position = at + Vector3(0, 0.3, 0)
	game.player.velocity = Vector3.ZERO
	game.player.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	game.combat.hp = 100.0
	game.heat.clear()
	if game.dialogue.is_open():
		game.dialogue.advance()
	_t -= delta
	if _aim_at != null and is_instance_valid(_car):
		_drive_at()
	if _check.is_valid() and not _reached and _label.ends_with("car") and is_instance_valid(_car) and is_instance_valid(_target):
		_reached = _met == _target or _car.covers(_target.global_position, -0.2)
	if _check.is_valid() and not _felt:
		_felt = _check.call()        # it may be over before the time is up
	if _t > 0.0 and not (_felt and _t < 0.9):
		return
	if _check.is_valid():
		_judge()
		return
	if _todo.is_empty():
		_gather()
		if _todo.is_empty():
			_place += 1
			if _place >= _places.size():
				_report()
				return
			_go()
			return
		print("HitBot: place %d, %d hits to try, %d s in" % [_place, _todo.size(), Time.get_ticks_msec() / 1000])
	var job: Array = _todo.pop_back()
	_hit(job[0], job[1], job[2])


## Holds the car on its target, which may be walking or driving off.
func _drive_at() -> void:
	var one := _aim_at as StreetFolk.One
	var at := Vector3.INF
	if one == null:
		if not is_instance_valid(_aim_at):
			_aim_at = null
			return
		at = _aim_at.global_position
	elif one.kind == StreetFolk.WALKER:
		at = game.crowd.walker_xf(one.i).origin
	elif is_instance_valid(one.node):
		at = one.xf.origin if one.kind == StreetFolk.BAKED else one.node.global_position
	var to := at - _car.global_position
	to.y = 0.0
	if to.length() > 30.0:
		_aim_at = null               # gone: hit, or round the corner
		return
	if one != null and _car.covers(at, 0.0) or one == null and to.length() < _half(_aim_at, to.normalized()) + 2.9:
		_reached = one != null       # let it coast in: holding its speed would hide the blow
		_aim_at = null
		_t = 0.8
		return
	_car.linear_velocity = Vector3(to.normalized().x * 11.0, _car.linear_velocity.y, to.normalized().z * 11.0)
	_car.global_basis = Basis.looking_at(to.normalized(), Vector3.UP)


func _tries(key: String) -> int:
	return _done.get(key, [0, 0])[1]


func _wants(what: String, how: String) -> bool:
	return _tries("%s by %s" % [what, how]) < each


## Who and what is around that has not been hit often enough yet.
func _gather() -> void:
	var p: Vector3 = game.player.global_position
	var picked := {}
	for one: StreetFolk.One in game.combat.folk.near(p, 60.0):
		if absf(one.xf.origin.y - p.y) > 2.5:
			continue               # up on a balcony
		_plan(KIND_NAMES[one.kind] if not one.cop else "havaldar", one, picked)
	var bodies: Array = []
	for c: RoadTraffic.Car in game.traffic.cars:
		bodies.append([VehicleRoster.role(c.kind), c.body])
	for b: BusService.Bus in game.transit.buses.buses:
		bodies.append(["service bus", b.body])
	for v: Vehicle in game.vehicles:
		if v != game.player.in_vehicle and game.crashes.wreck_of(v) == null:
			bodies.append(["parked " + ("two-wheeler" if v.is_two_wheeler() else "car"), v])
	for b: Array in bodies:
		if (b[1] as Node3D).global_position.distance_to(p) < 90.0:
			_plan(b[0], b[1], picked)


func _plan(what: String, who: Object, picked: Dictionary) -> void:
	for how: String in HOW:
		var key := "%s by %s" % [what, how]
		if _wants(what, how) and not picked.has(key) and not picked.has(who):
			picked[key] = true
			picked[who] = true
			_todo.append([what, how, who])


func _hit(what: String, how: String, who: Variant) -> void:
	if not is_instance_valid(who):
		return
	_label = "%s by %s" % [what, how]
	var at: Vector3
	var one := who as StreetFolk.One
	if one != null:
		if one.kind == StreetFolk.WALKER:
			one.xf = game.crowd.walker_xf(one.i)
			if one.xf.origin.y < -10.0:
				return               # he has just left the street
		elif is_instance_valid(one.node) and one.kind != StreetFolk.BAKED:
			one.xf = one.node.global_transform
		at = one.xf.origin
		if not game.combat.folk.near(at, 0.3).any(func(o: StreetFolk.One) -> bool: return o.i == one.i and o.node == one.node):
			return                   # gone indoors or aboard a bus since he was picked
	else:
		at = (who as Node3D).global_position
	var dir := _clear_way(at, 7.0 if how == "car" else 1.3, who)
	if dir == Vector3.ZERO:
		return                       # walled in: nobody could reach them
	_check = _person_down.bind(_state()) if one != null else _body_felt.bind(who)
	_t = 1.4
	_reached = true
	_felt = false
	_met = null
	_why = ""
	match how:
		"car":
			_car = game._add_borrowed("hatch", 1, Transform3D(Basis.looking_at(dir, Vector3.UP), at - dir * 7.0 + Vector3(0, 0.3, 0)))
			_aim_at = who
			_target = who as Node3D
			_car.crashed.connect(func(sp: float, o: Node) -> void: 
				_met = o
				_why += " met %s at %.1f" % [o.name if o else "?", sp])
			_reached = false
			game.player.enter(_car)
			_car.linear_velocity = dir * 11.0
		"fist":
			var gap := 1.2 if one != null else _half(who, dir) + 0.7
			_stand(at - dir * gap - Vector3(0, 0.3, 0))
			game.player.body.global_basis = Basis.looking_at(dir, Vector3.UP)
			var people: Array = game.combat.folk.near(game.player.global_position, 2.0)
			_why = "%d people in reach, him at %s, facing %s" % [people.size(), at, dir]
			_reached = one != null or people.is_empty()     # he hits people before cars
			game.combat.punch()
		"gun":
			_stand(at - dir * 5.0 - Vector3(0, 0.3, 0))
			var eye := at - dir * 5.0 + Vector3(0, 1.3, 0)
			var to := (at + Vector3(0, 1.25 if one != null else 0.7, 0) - eye).normalized()
			var q := PhysicsRayQueryParameters3D.create(eye, eye + to * 8.0, Combat.SHOT_MASK, [game.player.get_rid()])
			var met: Dictionary = game.player.get_world_3d().direct_space_state.intersect_ray(q)
			_why = "%s, line meets %s at %.1f m" % [at, met.collider.name if not met.is_empty() else "nothing", eye.distance_to(met.position) if not met.is_empty() else 0.0]
			if one == null:
				_reached = not met.is_empty() and met.collider == who \
					and game.combat.folk.along(eye, to, 8.0).is_empty() and game.crowd.hit_test(eye, to, 8.0).is_empty()
			else:
				_reached = met.is_empty() or eye.distance_to(met.position) > eye.distance_to(at) - 0.6 or met.collider == one.node
			game.combat._pellet(eye, to, eye, "pistol")


func _half(who: Node3D, dir: Vector3) -> float:
	var s := Vector3(1.7, 1.5, 4.0)
	for c in who.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			s = c.shape.size
			break
	var d := who.global_basis.inverse() * dir
	return minf(s.x * 0.5 / maxf(absf(d.x), 0.01), s.z * 0.5 / maxf(absf(d.z), 0.01))


## A direction to come from with nothing solid in the way.
func _clear_way(at: Vector3, far: float, who: Variant) -> Vector3:
	var space: PhysicsDirectSpaceState3D = game.player.get_world_3d().direct_space_state
	var skip: Array[RID] = [game.player.get_rid()]
	if who is CollisionObject3D:
		skip.append(who.get_rid())
	for k in 16:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0)
		var ok := true
		for side: float in [0.0, 0.9, -0.9] if far > 5.0 else [0.0]:
			var off := dir.cross(Vector3.UP) * side
			var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.7, 0) + off, at + Vector3(0, 0.7, 0) + off - dir * maxf(far, 5.0) * 1.3, 1 | 2 | 8, skip)
			ok = ok and space.intersect_ray(q).is_empty()
		if ok:
			return dir
	return Vector3.ZERO


## What there is to notice a change in.
func _state() -> Dictionary:
	return {"hp": game.combat.pool.map(func(v: Victim) -> float: return v.hp),
		"ages": game.combat.pool.map(func(v: Victim) -> float: return v.age if v.in_use else -1.0)}


func _person_down(was: Dictionary) -> bool:
	for k in game.combat.pool.size():
		var v: Victim = game.combat.pool[k]
		if v.in_use and (was.ages[k] < 0.0 or v.age < was.ages[k] or v.hp < was.hp[k]):
			return true
	return false


func _body_felt(who: Variant) -> bool:
	if not is_instance_valid(who):
		return true
	var c: RoadTraffic.Car = game.traffic._by_body.get(who)
	if c != null and (c.hit_t > 0.0 or c.driver == null):
		return true
	if game.crashes.wrecks.any(func(w: Crashes.Wreck) -> bool: return w.age < 1.0):
		return true                  # it came off its rails: this is a new body
	if who is Vehicle and (who.tipped_over or who.linear_velocity.length() > 0.3):
		return true
	return VehicleDamage.existing(VehicleDamage.body_of(who)) != null \
		or (c != null and (c.body.global_position - game.player.global_position).length() > 60.0)


func _judge() -> void:
	var ok := _felt
	_check = Callable()
	_aim_at = null
	if not ok and not _reached:
		_t = 0.1
		_unreached += 1
		if game.player.in_vehicle:
			game.player.exit_vehicle()
		return                       # the bot missed, not the game
	var d: Array = _done.get(_label, [0, 0])
	_done[_label] = [d[0] + int(ok), d[1] + 1]
	if not ok:
		_missed.append("%s at %s %s" % [_label, game.player.global_position.round(), _why])
	if game.player.in_vehicle:
		game.player.exit_vehicle()
	_t = 0.1


func _report() -> void:
	set_physics_process(false)
	var keys := _done.keys()
	keys.sort()
	for k: String in keys:
		print("HitBot: %-34s %d of %d reacted" % [k, _done[k][0], _done[k][1]])
	for m in _missed:
		print("HitBot MISSED ", m)
	print("HitBot: %d kinds of hit tried, %d misses (the bot itself failed to reach %d)" % [keys.size(), _missed.size(), _unreached])
	game.quit_game(1 if not _missed.is_empty() else 0)
