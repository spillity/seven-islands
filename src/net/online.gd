class_name Online
extends Node
## Friends in the same city. One of these hangs in the game world when it was
## started from an Online room; ONLINE.md explains the whole thing.
##
## Everybody's computer runs its own player, the vehicles they last used and a
## share of the people and traffic near them, tells the others where those are,
## and shows what the others say about theirs. Nobody is in charge, so anybody
## can leave at any time. Whoever is hit decides what the hit did to them.

const RATE := 15.0                 ## packets a second
const STREET_EVERY := 3            ## people and traffic go in every third
const PEOPLE := 24                 ## smart NPCs in all, shared out
const CARS := 22                   ## and traffic
const SEE_PEOPLE := 75.0           ## m from a friend: further off they are not told
const SEE_CARS := 175.0
const SEE_RIDES := 260.0
const BACK_AFTER := 4.0            ## s on the ground
const SAFE_FOR := 3.0
const WALKER_R := 0.4              ## m from the middle of a friend that a shot still hits
const RIDER_R := 0.5
const THROUGH := 3.0               ## m of a friend's own vehicle that a shot goes through
const FADE := 3.0                  ## s without news before a thing is cleared away
const GUNS := ["pistol", "revolver", "machhar", "donali", "dhamaka", "sarkari", "teen_patti", "doorbeen", "ladi", "rocket"]
const LOOKS := ["Adi", "Juhi", "Bhau", "Tanvi", "Pandu-kaka", "Raju", "Rhea", "Aai"]
const COLOURS := [Color(0.25, 0.8, 0.76), Color(1.0, 0.62, 0.25), Color(0.98, 0.42, 0.5), Color(0.62, 0.85, 0.35),
	Color(0.7, 0.55, 1.0), Color(1.0, 0.86, 0.3), Color(0.4, 0.68, 1.0), Color(0.95, 0.6, 0.85)]

signal ended(why: String)          ## the room is gone: back to the title
signal friend_down(id: int, by: int)

var world: Node
var link: NetLink
var hud: OnlineHud
var cheats: Cheats
var chai := RoadChai.new()         ## driving with style, and what it is good for
var chalo: Chalo                   ## driving to a game together
var games: GroundGames             ## cricket and football (src/net/games/)
var friends := {}                  ## id -> NetPlayer
var rides := {}                    ## Vector2i(owner, id) -> Ride
var cars := {}                     ## Vector3i(owner, slot, gen) -> NetCar
var people := {}                   ## Vector3i -> NetPerson
var kills := 0
var downs := 0
var dead := 0.0                    ## seconds until back on his feet
var safe := 0.0
var _hit_by := 0                   ## who hurt me last, and with what
var _hit_with := ""
var _hit_t := 99.0
var _push := Vector3.ZERO
var _out := NetPack.Writer.new()   ## events waiting for the next packet
var _t := 0.0
var _n := 0
var _next_ride := 1
var _mine := {}                    ## net id -> my Vehicle
var _taken := {}                   ## Vector3i of things of theirs now mine -> until
var _claims: Array = []            ## [Vehicle, owner, what, slot, gen]: taken, not yet disputed
var _seated := {}                  ## friend -> their last vehicle
var _found := false                ## put beside a friend after joining
var _joined_t := 0.0
var _rng := RandomNumberGenerator.new()
var _budget := 0                   ## new people and cars this tick
var _ride_budget := 0              ## and parked vehicles: traffic must not use these up


## One of a friend's vehicles.
class Ride:
	var v: Vehicle
	var id := 0
	var owner_id := 0
	var track := NetTrack.new()
	var quiet := 0.0
	var flags := 0
	var nudge := Vector3.ZERO           ## I ran into it: how it sets off, until its owner's word is here
	var nudge_t := 9.0


const R_USED := 1
const R_DRIVER := 2
const R_SIREN := 4
const R_HORN := 8
const R_FALLEN := 16


static func outfit(look: int) -> Dictionary:
	var who: String = LOOKS[posmod(look, LOOKS.size())]
	return Humanoid.adi_outfit() if who == "Adi" else SceneCast.outfit(who)


static func colour(id: int) -> Color:
	return COLOURS[posmod(id - 1, COLOURS.size())]


func setup(w: Node, on: NetLink, ui: CanvasLayer) -> void:
	world = w
	link = on
	name = "Online"
	process_physics_priority = -5      # their things are in place before ours move
	_rng.randomize()
	hud = OnlineHud.new()
	hud.online = self
	ui.add_child(hud)
	cheats = Cheats.new()
	add_child(cheats)
	cheats.setup(self, ui)
	link.packet.connect(_got)
	link.peer_joined.connect(_on_joined)
	link.peer_left.connect(_on_left)
	link.joined.connect(func() -> void: hud.say("You are back in the room."))
	link.broken.connect(func() -> void: hud.say("Lost the line. Trying again..."))
	link.refused.connect(func(why: String) -> void: ended.emit(why))
	world.npcs.fell.connect(_on_fell)
	games = GroundGames.new()
	add_child(games)
	games.setup(self)
	chai.online = self
	chalo = Chalo.new()
	chalo.setup(self, ui)
	for g: String in GUNS:
		world.combat.arsenal.give(g, 0)
	world.combat.arsenal.endless = true
	world.combat.arsenal.last = "pistol"
	world.combat.arsenal.holster()
	for id: int in link.peers:
		_on_joined(id)
	_share_out()


## Where to begin: outside Adi's building, each a few steps from the next.
static func start_place(id: int) -> Vector3:
	return Places.pos("adi_chawl") + Vector3((id % 4) * 1.2 - 1.8, 0.2, (id / 4) * 1.2)


# ------------------------------------------------------------------ who is here

func _on_joined(id: int) -> void:
	_on_left(id, true)
	var p: Dictionary = link.peers[id]
	var f := NetPlayer.new()
	f.setup(self, id, str(p.name), outfit(int(p.look)))
	world.add_child(f)
	friends[id] = f
	hud.say("%s is here." % p.name)
	_share_out()


func _on_left(id: int, quietly := false) -> void:
	if not friends.has(id):
		return
	var f: NetPlayer = friends[id]
	if not quietly:
		hud.say("%s left." % f.who)
	var on: Vehicle = world.player.in_vehicle
	if on != null and on.puppet and _owner_of(on) == id:
		world.player.exit_vehicle()
	cheats.forget(id)
	f.queue_free()
	friends.erase(id)
	games.gone(id)
	chalo.gone(id)
	for k: Vector2i in rides.keys():
		if k.x == id:
			_drop_ride(k)
	for k: Vector3i in cars.keys():
		if k.x == id:
			_drop(cars, k)
	for k: Vector3i in people.keys():
		if k.x == id:
			_drop(people, k)
	for k: Vector3i in _taken.keys():
		if k.x == id:
			_taken.erase(k)
	_share_out()


## The more friends, the fewer people and cars each computer looks after.
func _share_out() -> void:
	var n := friends.size() + 1
	world.npcs.limit = ceili(float(PEOPLE) / n)
	world.traffic.limit = ceili(float(CARS) / n)


func _drop(from: Dictionary, k: Vector3i) -> void:
	from[k].queue_free()
	from.erase(k)


func _drop_ride(k: Vector2i) -> void:
	var v: Vehicle = rides[k].v
	if world.player.in_vehicle == v:
		world.player.exit_vehicle()
	v.queue_free()
	rides.erase(k)


# ------------------------------------------------------------------ what is whose

func owns(n: Node) -> bool:
	return n is NetCar or (n is Vehicle and (n as Vehicle).puppet)


func _ride_of(v: Vehicle) -> Ride:
	for k: Vector2i in rides:
		if rides[k].v == v:
			return rides[k]
	return null


func _owner_of(v: Vehicle) -> int:
	var r := _ride_of(v)
	return r.owner_id if r != null else 0


## The vehicle that its owner calls number `id`, as it stands on this computer.
func vehicle_of(owner_id: int, id: int) -> Vehicle:
	if owner_id == link.id:
		var v: Variant = _mine.get(id)
		return v if is_instance_valid(v) else null
	var r: Ride = rides.get(Vector2i(owner_id, id))
	return r.v if r != null else null


## The friend sitting in `v` at the wheel (or anywhere, `any`), or null.
func friend_in(v: Vehicle, any := false) -> NetPlayer:
	for id: int in friends:
		var f: NetPlayer = friends[id]
		if f.ride == v and (any or f.flags & NetPlayer.DRIVING):
			return f
	return null


func number_of(v: Vehicle) -> int:
	if not v.has_meta("net"):
		v.set_meta("net", _next_ride)
		_mine[_next_ride] = v
		v.struck.connect(_on_struck.bind(v))
		_next_ride = _next_ride % 65000 + 1
	return v.get_meta("net")


## A vehicle of a friend's that I could get into from `p`.
func nearest_ride(p: Vector3) -> Vehicle:
	var best: Vehicle = null
	var bd: float = world.ENTER_RANGE
	for k: Vector2i in rides:
		var v: Vehicle = rides[k].v
		var d := v.global_position.distance_to(p)
		if d < bd and not (friend_in(v) != null and _full(v)):
			bd = d
			best = v
	return best


func _full(v: Vehicle) -> bool:
	return riders_in(v) >= Companion.seats(v)


## Friends riding along in `v`, besides its driver and me.
func riders_in(v: Vehicle) -> int:
	return friends.values().filter(func(f: NetPlayer) -> bool: return f.ride == v and f.flags & NetPlayer.PASSENGER != 0).size()


## The first seat nobody has. Two who got in at the same moment both think it
## is theirs: the one with the higher number moves over.
func _find_seat(v: Vehicle) -> int:
	var taken := {}
	for f: NetPlayer in friends.values():
		if f.ride == v and f.flags & NetPlayer.PASSENGER and (f.id < link.id or f.seat != world.player.seat_no or not world.player.passenger):
			taken[f.seat] = true
	if world.player.passenger and not taken.has(world.player.seat_no):
		return world.player.seat_no
	for i in Companion.seats(v):
		if not taken.has(i):
			return i
	return 0


func nearest_car(p: Vector3, r: float) -> NetCar:
	var best: NetCar = null
	for k: Vector3i in cars:
		var c: NetCar = cars[k]
		var d := c.global_position.distance_to(p)
		if d < r and VehicleRoster.has(c.car.kind) and VehicleRoster.drivable(c.car.kind):
			r = d
			best = c
	return best


## E near something of a friend's: ride along if they are at the wheel, take
## it if nobody is. True if there was something to do.
func get_in() -> bool:
	var player: Player = world.player
	var v := nearest_ride(player.global_position)
	if v != null:
		if friend_in(v) != null:
			player.seat_no = _find_seat(v)
			player.enter(v, true)
			hud.say("Riding with %s. Q or a number takes your gun out." % friend_in(v).who)
		else:
			player.enter(_take_ride(_ride_of(v)))
		return true
	var c := nearest_car(player.global_position, world.ENTER_RANGE + 0.5)
	if c != null:
		var real := _take_car(c)
		if real != null:
			world.crashes.claim(real)
			world._shout_thief()
			player.enter(real)
		return true
	return false


func get_in_prompt(p: Vector3) -> String:
	var v := nearest_ride(p)
	if v != null:
		var f := friend_in(v)
		return "E  ·  Ride with %s" % f.who if f != null else "E  ·  Ride the " + v.label().to_lower()
	return "E  ·  Take it" if nearest_car(p, world.ENTER_RANGE + 0.5) != null else ""


## My vehicle hit something of theirs. An empty vehicle or a car in the traffic
## becomes mine, so it can be shoved about at once; a friend's own car is as
## solid as a wall here, and on their screen I run into them.
func loosen(me: Vehicle, other: Node, closing: float) -> Vehicle:
	if closing < Crashes.LOOSE_AT:
		return null
	if other is NetCar:
		return _take_car(other)
	var r := _ride_of(other as Vehicle)
	if r == null or friend_in(r.v, true) != null or world.player.in_vehicle == r.v:
		world.crashes._dent(other, me, closing)
		if r != null and me == world.player.in_vehicle and not world.player.passenger:
			_bump(me, r)
		return null
	var v := _take_ride(r)
	v.rail_speed = r.v.net_v
	return v


func _claim(owner_id: int, what: int, slot: int, gen: int, v: Vehicle) -> void:
	_out.u8(NetPack.CLAIM)
	_out.u8(owner_id)
	_out.u8(what)
	_out.u16(slot)
	_out.u16(gen)
	_taken[Vector3i(owner_id, slot, gen if what == 1 else -1)] = _now() + 6.0
	_claims.append([v, owner_id, what, slot, gen])
	if _claims.size() > 12:
		_claims.pop_front()


func _take_ride(r: Ride) -> Vehicle:
	var old := r.v
	var v: Vehicle = world._add_borrowed(old.kind, old.variant, old.global_transform)
	v.global_transform = old.global_transform
	v.linear_velocity = old.net_v
	v.reset_physics_interpolation()
	var hurt := VehicleDamage.existing(old.body_mesh)
	if hurt != null:
		hurt.copy_to(v.body_mesh)
	_claim(r.owner_id, 0, r.id, 0, v)
	_drop_ride(Vector2i(r.owner_id, r.id))
	return v


func _take_car(c: NetCar) -> Vehicle:
	var kind := VehicleRoster.drive_kind(c.car.kind)
	if not Crashes._drivable(kind) or kind != VehicleRoster.LEGACY.get(c.car.kind, c.car.kind) or not world.crashes._room():
		return null
	var v: Vehicle = world.crashes._take_car(c.car, kind)
	v.linear_velocity = v.rail_speed
	_claim(c.owner_id, 1, c.slot, c.gen, v)
	_drop(cars, Vector3i(c.owner_id, c.slot, c.gen))
	return v


# ------------------------------------------------------------------ every tick

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _physics_process(delta: float) -> void:
	if world == null:
		return
	_budget = 1
	_ride_budget = 2
	_joined_t += delta
	_hit_t += delta
	safe = maxf(0.0, safe - delta)
	_keep_time()
	_follow(delta)
	_tick_dead(delta)
	_join_friends()
	if world.player.passenger and world.player.in_vehicle != null:
		world.player.seat_no = _find_seat(world.player.in_vehicle)
	chalo.tick(delta)
	chai.tick(delta, world.input.sprint and dead <= 0.0, chalo.going() and chalo.place(link.id) > 1)
	_mend(delta)
	_t += delta
	var every := 1.0 / RATE if not friends.is_empty() else 2.0
	if _t >= every:
		_t = fmod(_t, every)
		_send()
	world.hud.givers = friends.values().filter(func(f: NetPlayer) -> bool: return f.visible).map(
		func(f: NetPlayer) -> Dictionary: return {"pos": f.here(), "title": f.who, "colour": colour(f.id)})
	world.hud.givers.append_array(games.pins())


## The hour and the trains go by the room's clock, also after this copy froze
## for a while. Not while somebody rides: the train would jump under them.
func _keep_time() -> void:
	world.weather.light.clock = link.room_age
	if not world.transit.riding() and absf(world.transit.trains.clock - 3600.0 - link.room_age) > 0.25:
		world.transit.trains.clock = 3600.0 + link.room_age


func _follow(delta: float) -> void:
	for k: Vector2i in rides.keys():
		var r: Ride = rides[k]
		var f: NetPlayer = friends.get(k.x)
		# a browser that is loading a street says nothing for seconds: only a
		# vehicle its owner leaves out while talking is gone
		if f != null and f.quiet < 0.5:
			r.quiet += delta
		if f == null or r.quiet > FADE:
			_drop_ride(k)
			continue
		var a := r.track.at(f.then())
		if a.is_empty():
			continue
		var s: Dictionary = a.s
		var v := r.v
		var far := v.global_position.distance_to(a.pos) > NetTrack.JUMP
		v.occupied = s.flags & R_USED != 0
		v.fallen = s.flags & R_FALLEN != 0
		r.nudge_t += delta
		v.follow(Transform3D(Basis(a.rot), a.pos + nudged(r.nudge, r.nudge_t)), a.vel, s.steer, s.lean, delta)
		if far:
			v.reset_physics_interpolation()
		v.input.throttle = clampf((a.vel as Vector3).length() / 8.0, 0.0, 0.7) if v.occupied else 0.0
		if s.flags & R_HORN and r.flags & R_HORN == 0:
			v.honk()
		if v.siren != (s.flags & R_SIREN != 0):
			v.set_siren(s.flags & R_SIREN != 0)
		r.flags = s.flags
	for from: Dictionary in [cars, people]:
		for k: Vector3i in from.keys():
			var f: NetPlayer = friends.get(k.x)
			var n: Node = from[k]
			if f == null or (n.quiet > FADE and (n is NetCar or n.gone <= 0.0)) or (n is NetPerson and n.gone < 0.0):
				_drop(from, k)
				continue
			n.follow(f.then(), delta)
			if n is NetPerson and n.gone < 0.0:
				_drop(from, k)
	for k: Vector3i in _taken.keys():
		if _taken[k] < _now():
			_taken.erase(k)


## The others' vehicles are in the way of my traffic, and may knock my people
## about: added to the lists the world keeps for its own.
func add_obstacles(out: Array) -> void:
	var at: Vector3 = world._focus()
	for k: Vector2i in rides:
		var v: Vehicle = rides[k].v
		if v.global_position.distance_to(at) < 120.0:
			out.append({"pos": v.global_position, "vel": v.net_v, "radius": 1.2})
	for id: int in friends:
		var f: NetPlayer = friends[id]
		if f.visible and f.ride == null and not f.is_down():
			out.append({"pos": f.global_position, "vel": Vector3.ZERO, "radius": 0.6})
	games.add_obstacles(out)


func add_threats(out: Array) -> void:
	for k: Vector2i in rides:
		var v: Vehicle = rides[k].v
		if v.net_v.length() > 4.0:
			out.append({"pos": v.global_position, "vel": v.net_v, "radius": 10.0})


## Newcomers appear beside a friend, wherever the friends have got to.
func _join_friends() -> void:
	if _found or _joined_t > 6.0 or friends.is_empty() or games.mine() != null:
		return
	for id: int in friends:
		var f: NetPlayer = friends[id]
		if f.visible:
			_found = true
			if f.here().distance_to(world._focus()) > 90.0:
				go_to(id)
			return


## Pause menu: beside a friend, with something to ride.
func go_to(id: int) -> void:
	if not friends.has(id) or dead > 0.0:
		return
	games.leave()
	var f: NetPlayer = friends[id]
	if world.player.in_vehicle:
		world.player.exit_vehicle()
	world._teleport(_street_near(f.here(), 8.0, 30.0))
	safe = SAFE_FOR
	bring_scooter()


func bring_scooter() -> void:
	var lane: Array = Places.lane_near(world.player.global_position)
	lane[0] += lane[1] * (((link.id - 1) % 8) * 1.8 - 6.3)      # all start here: a row of them, not a heap
	for v: Vehicle in world.vehicles:
		if v.global_position.distance_to(world.player.global_position) < 15.0 and not v.occupied:
			return
	world._add_borrowed("scooter", link.id % 4, Transform3D(Basis.looking_at(lane[1], Vector3.UP), lane[0] + Vector3(0, 0.3, 0)))


## A spot on a footpath between `near` and `far` metres from `p`.
func _street_near(p: Vector3, near: float, far: float) -> Vector3:
	var map := MapData.get_map()
	var best := Vector3.INF
	for i in 30:
		var pick := map.random_walk_edge(p, far, _rng, world.state.month())
		if pick.is_empty():
			continue
		var at := map.walk_pos(pick[0], pick[1], _rng.randf() * map.edge_length(pick[0]), 0.0)
		var d := Vector2(at.x - p.x, at.z - p.z).length()
		if not world._spot_ok(at):
			continue
		if d >= near and d <= far:
			return at + Vector3(0, 0.2, 0)
		if best == Vector3.INF or absf(d - near) < absf(best.distance_to(p) - near):
			best = at + Vector3(0, 0.2, 0)
	return best if best != Vector3.INF else start_place(link.id)


# ------------------------------------------------------------------ going down

## My health ran out.
func go_down() -> void:
	if dead > 0.0:
		return
	downs += 1
	dead = BACK_AFTER
	var by := _hit_by if _hit_t < 8.0 and friends.has(_hit_by) else 0
	var how := _hit_with if by > 0 else ""
	var push := _push if _hit_t < 0.5 else Vector3.UP
	world.crashes.knock_adi(push + Vector3.UP * 1.5, true)
	_out.u8(NetPack.DOWN)
	_out.u8(by)
	_out.u8(maxi(NetPack.GUNS.find(how), 0))
	_out.vec(push)
	world.hud.big_title = "KHALLAS"
	world.hud.big_sub = "%s got you" % friends[by].who if by > 0 else "That one was on you"
	world.hud.big_t = BACK_AFTER
	hud.down(by, link.id, how)


func _tick_dead(delta: float) -> void:
	if dead <= 0.0:
		return
	dead -= delta
	if dead > 0.0:
		return
	world.crashes.lift_adi()
	world._teleport(_street_near(world._focus(), 45.0, 110.0))
	world.combat.hp = Combat.MAX_HP
	world.combat.arsenal.fill()
	_hit_by = 0
	safe = SAFE_FOR
	bring_scooter()


func hurt_by(from: int, dmg: float, with: String, push: Vector3) -> void:
	if dead > 0.0 or safe > 0.0 or world.crashes.adi_out:
		return
	_hit_by = from
	_hit_with = with
	_hit_t = 0.0
	_push = push
	var f: NetPlayer = friends.get(from)
	world.combat.damage_player(dmg, f.here() if f != null else world._focus())


# ------------------------------------------------------------------ hitting them

## A pellet of mine met `col`. False if it is nobody of theirs.
func shot_at(col: Object, at: Vector3, dir: Vector3, dist: float, gun: String) -> bool:
	var combat: Combat = world.combat
	if col is NetPlayer:
		_hit_friend(col, gun, WeaponDefs.part_at((at.y - (col as NetPlayer).global_position.y) / (col as NetPlayer).big), dist, dir)
	elif col is NetPerson:
		if (col as NetPerson).is_kid():
			return true
		var part := WeaponDefs.part_at(at.y - (col as NetPerson).global_position.y)
		var dmg := WeaponDefs.damage(gun, dist, part)
		_hit_person(col, dmg, dir * float(WeaponDefs.get_def(gun).push) * 1.2)
		combat.felt(col, dmg, at, part == "head", false)
	elif col is Vehicle and (col as Vehicle).puppet:
		return false                 # just a hole in the bodywork: see `along`
	else:
		return false
	_flesh(at, (col as Node3D).global_position.y, dir)
	return true


func _flesh(at: Vector3, ground: float, dir: Vector3) -> void:
	var combat: Combat = world.combat
	combat._sfx("bullet_hit_body", at, -2.0)
	if combat.blood:
		combat.fx.splat(Vector3(at.x, ground, at.z) + dir * 0.4, 0.3)


## The first friend a shot from `from` meets within `dist`, as {friend, pos, t}.
## Goes by where they are drawn as well as where they are: somebody riding past
## is up to half a metre ahead of their picture. `stopped_by` is what the shot
## ran into; a friend's own vehicle does not shield whoever sits in it.
func along(from: Vector3, dir: Vector3, dist: float, stopped_by: Object) -> Dictionary:
	var best := {}
	var me: Player = world.get("player")
	for id: int in friends:
		var f: NetPlayer = friends[id]
		if not f.visible or f.is_down() or f.ride != null and me != null and f.ride == me.in_vehicle:
			continue                      # nobody shoots who they ride with
		var riding := f.ride != null and is_instance_valid(f.ride)
		var reach := dist + (THROUGH if riding and stopped_by == f.ride else 0.0)
		for xf: Transform3D in [f.get_global_transform_interpolated(), f.global_transform]:
			var up := xf.basis.y.normalized()
			var p := Geometry3D.get_closest_points_between_segments(from, from + dir * reach,
				xf.origin + up * (0.7 if riding else 0.2), xf.origin + up * 1.65 * f.big)
			var t := from.distance_to(p[0])
			if p[0].distance_to(p[1]) < (RIDER_R if riding else WALKER_R * f.big) and t < float(best.get("t", INF)):
				best = {"friend": f, "pos": p[0], "t": t}
	return best


func shot_friend(f: NetPlayer, at: Vector3, dir: Vector3, dist: float, gun: String) -> void:
	var part := WeaponDefs.part_at((at.y - f.global_position.y) / f.big)
	if f.ride != null and not f.ride.is_two_wheeler():
		part = "car"
	_hit_friend(f, gun, part, dist, dir)
	_flesh(at, f.global_position.y, dir)


func _hit_friend(f: NetPlayer, gun: String, part: String, dist: float, dir: Vector3) -> void:
	if f.is_down() or f.safe():
		return
	safe = 0.0
	_out.u8(NetPack.HIT)
	_out.u8(f.id)
	_out.u8(NetPack.GUNS.find(gun))
	_out.u8(NetPack.PARTS.find(part))
	_out.small(dist)
	_out.vec(dir)
	if gun == "fist":
		world.combat.hud.hit_marker(false)
	else:
		world.combat.felt(f, _dealt(gun, part, dist), f.head() - Vector3(0, 0.4, 0), part == "head", false)


## What a friend's game will take off them for it.
static func _dealt(gun: String, part: String, dist: float) -> float:
	return WeaponDefs.damage(gun, dist, "body" if part == "car" else part) * (0.6 if part == "car" else 1.0)


## Friends a shot can be meant for.
func in_play() -> Array:
	return friends.values().filter(func(f: NetPlayer) -> bool: return f.visible and not f.is_down() and not f.safe())


## Friends and their people round a bang: [{who, pos}], pos their middle.
func near_blast(at: Vector3, r: float) -> Array:
	var out: Array = []
	for f: NetPlayer in in_play():
		out.append({"who": f, "pos": f.global_position + Vector3(0, 0.9, 0)})
	for n: NetPerson in people.values():
		if n.gone == 0.0 and not n.is_kid():
			out.append({"who": n, "pos": n.global_position + Vector3(0, 0.9, 0)})
	return out.filter(func(o: Dictionary) -> bool: return (o.pos as Vector3).distance_to(at) < r + 0.5)


## A bang of mine beside one of them. `dist` is how far from it they stood.
func blast_hit(who: Node3D, gun: String, dist: float, dir: Vector3) -> void:
	if who is NetPlayer:
		var f := who as NetPlayer
		_hit_friend(f, gun, "car" if f.ride != null and not f.ride.is_two_wheeler() else "body", dist, dir)
	else:
		var dmg := WeaponDefs.damage(gun, dist)
		_hit_person(who, dmg, dir * 30.0)
		world.combat.felt(who, dmg, who.global_position + Vector3(0, 1.4, 0), false, false)


func _hit_person(p: NetPerson, dmg: float, push: Vector3) -> void:
	_out.u8(NetPack.PERSON_HIT)
	_out.u8(p.owner_id)
	_out.u8(p.slot)
	_out.u16(p.gen)
	_out.u8(roundi(clampf(dmg, 0.0, 250.0)))
	_out.vec(push.limit_length(60.0))


## A bullet of mine flew: the others see and hear it.
func fired(from: Vector3, to: Vector3, gun: String) -> void:
	safe = 0.0
	_out.u8(NetPack.SHOT)
	_out.pos(from)
	_out.pos(to)
	_out.u8(NetPack.GUNS.find(gun))


## My fist. True if it met a friend or one of their people.
func punched(p: Vector3, fwd: Vector3) -> bool:
	var all: Array = friends.values().filter(func(f: NetPlayer) -> bool:
		return f.visible and not f.is_down() and (f.ride == null or f.ride.is_two_wheeler()))
	all.append_array(people.values().filter(func(n: NetPerson) -> bool: return n.gone == 0.0 and not n.is_kid()))
	for n: Node3D in all:
		var to := n.global_position - p
		if absf(to.y) > 1.0:
			continue
		to.y = 0.0
		if to.length() < Combat.PUNCH_R and to.normalized().dot(fwd) > 0.3:
			if n is NetPlayer:
				_hit_friend(n, "fist", "body", to.length(), fwd)
			else:
				_hit_person(n, _rng.randf_range(12.0, 20.0), fwd * 4.0)
			world.combat._sfx("punch_1", n.global_position)
			return true
	return false


## Whoever of theirs is in front of my bumper. Returns how many.
func run_over(v: Vehicle) -> int:
	var sp := v.linear_velocity.length()
	if sp < Combat.HIT_SPEED:
		return 0
	var n := 0
	for id: int in friends:
		var f: NetPlayer = friends[id]
		if f.visible and f.ride == null and not f.is_down() and not f.safe() and v.covers(f.global_position) \
				and f.get_meta("run_over", -9.0) < _now() - 1.0:
			f.set_meta("run_over", _now())
			_out.u8(NetPack.RUN_OVER)
			_out.u8(id)
			_out.vec(v.linear_velocity)
			n += 1
	for k: Vector3i in people:
		var p: NetPerson = people[k]
		if p.gone == 0.0 and not p.is_kid() and v.covers(p.global_position) and p.get_meta("run_over", -9.0) < _now() - 1.0:
			p.set_meta("run_over", _now())
			_hit_person(p, clampf((sp - 3.0) * 6.5, 4.0, 130.0), v.linear_velocity * 0.75 + Vector3.UP * minf(sp * 0.16, 2.2))
			n += 1
	if n > 0:
		world.combat._sfx("bullet_hit_body", v.global_position)
		v.lose_momentum(Combat.BODY_KG * n)
	return n


func _on_struck(at: Vector3, normal: Vector3, speed: float, _other: Node, v: Vehicle) -> void:
	if speed < 3.0 or friends.is_empty():
		return
	_out.u8(NetPack.DENT)
	_out.u16(number_of(v))
	_out.vec(v.global_transform.affine_inverse() * at)
	_out.vec(-normal)
	_out.small(speed)


# ------------------------------------------------------------------ saying it

func _near_a_friend(p: Vector3, r: float) -> bool:
	for id: int in friends:
		var f: NetPlayer = friends[id]
		if f.visible and f.here().distance_squared_to(p) < r * r:
			return true
	return false


func _send() -> void:
	_n += 1
	var w := NetPack.Writer.new()
	_say_player(w)
	if not friends.is_empty():
		_say_rides(w)
		if _n % STREET_EVERY == 0:
			_say_cars(w)
		elif _n % STREET_EVERY == 1:
			_say_people(w)
	var data := w.bytes()
	data.append_array(_out.bytes())
	_out = NetPack.Writer.new()
	var last := NetPack.Writer.new()     # last: a copy too old to know them stops reading here
	games.say_all(last)
	if world.player.passenger or _n % 5 == 0:
		last.u8(NetPack.MORE)
		var more := NetPack.Writer.new()
		more.u8(world.player.seat_no)
		chalo.say(more)
		last.chunk(more.bytes())
	data.append_array(last.bytes())
	link.send(data)


func _say_player(w: NetPack.Writer) -> void:
	var player: Player = world.player
	var v := player.in_vehicle
	var fl := 0
	if world.combat.aiming: fl |= NetPlayer.AIMING
	if v == null and not player.on_ground(): fl |= NetPlayer.AIRBORNE
	if world.crashes.is_adi_down() and not world.crashes._adi_up or dead > 0.0: fl |= NetPlayer.DOWN
	if v != null: fl |= NetPlayer.PASSENGER if player.passenger else NetPlayer.DRIVING
	if safe > 0.0: fl |= NetPlayer.SAFE
	if player.body.get_state() == "strike": fl |= NetPlayer.PUNCHING
	w.u8(NetPack.PLAYER)
	w.u32(Time.get_ticks_msec())
	w.u8(fl)
	w.pos(v.global_position if v != null else player.global_position)
	w.angle(player.camera_yaw if player.aiming and (v == null or player.passenger) else player.body.global_rotation.y)
	w.unit(world.cam.pitch / 1.5)
	w.vec((v.net_v if v.puppet else v.linear_velocity) if v != null else player.velocity)
	w.u8(maxi(NetPack.GUNS.find(world.combat.arsenal.current), 0))
	w.u8(ceili(world.combat.hp))
	w.u8(kills)
	w.u8(downs)
	var r := _ride_of(v) if v != null and v.puppet else null
	w.u8(link.id if r == null else r.owner_id)
	w.u16(0 if v == null else (number_of(v) if r == null else r.id))


func _say_rides(w: NetPack.Writer) -> void:
	for k: int in _mine.keys():
		if not is_instance_valid(_mine[k]) or not world.vehicles.has(_mine[k]):
			_mine.erase(k)
	var list: Array = []
	for v: Vehicle in world.vehicles:
		var id := number_of(v)
		var still := v.freeze or v.linear_velocity.length() < 0.2
		if v != world.player.in_vehicle:
			if (_n + id) % (int(RATE) if still else 2) != 0 or not _near_a_friend(v.global_position, SEE_RIDES):
				continue
		list.append(v)
	w.u8(NetPack.VEHICLES)
	w.u8(list.size())
	for v: Vehicle in list:
		var wr: Crashes.Wreck = world.crashes.wreck_of(v)
		var fl := 0
		if v.occupied: fl |= R_USED
		if wr != null and wr.driver != null: fl |= R_DRIVER
		if v.siren: fl |= R_SIREN
		if v == world.player.in_vehicle and world.input.horn: fl |= R_HORN
		if v.tipped_over: fl |= R_FALLEN
		w.u16(number_of(v))
		w.u8(NetPack.kind_no(v.kind))
		w.u8(NetPack.kind_no(wr.kind) + 1 if wr != null and v.skin != null else 0)
		w.u8(v.variant)
		w.u8(fl)
		w.pos(v.global_position)
		w.quat(v.global_transform.basis.get_rotation_quaternion())
		w.vec(v.linear_velocity if not v.freeze else Vector3.ZERO)
		w.unit(v.steer_angle)
		w.unit(v.lean)


func _say_cars(w: NetPack.Writer) -> void:
	var list: Array = []
	var all: Array[RoadTraffic.Car] = world.traffic.cars
	for i in mini(all.size(), 255):
		if not all[i].parked and _near_a_friend(all[i].at, SEE_CARS):
			list.append(i)
	w.u8(NetPack.CARS)
	w.u8(list.size())
	for i: int in list:
		var c := all[i]
		w.u8(i)
		w.u16(c.gen)
		w.u8(NetPack.kind_no(c.kind))
		w.u8(c.variant)
		w.f32(c.at.x)
		w.f32(c.at.z)
		w.angle(atan2(-c.fwd.x, -c.fwd.z))
		w.u8(roundi(c.speed * 10.0))


func _say_people(w: NetPack.Writer) -> void:
	var list: Array = []
	var all: Array[Npc] = world.npcs.npcs
	for i in mini(all.size(), 255):
		if all[i].visible and not all[i].waiting and _near_a_friend(all[i].global_position, SEE_PEOPLE):
			list.append(i)
	w.u8(NetPack.PEOPLE)
	w.u8(list.size())
	for i: int in list:
		var n := all[i]
		w.u8(i)
		w.u16(n.gen)
		w.u8(n.get_meta("variant"))
		w.u16(n.dressed_by)
		w.pos(n.global_position)
		w.angle(n.rotation.y)
		w.unit(n.velocity.length() / 8.0)


# ------------------------------------------------------------------ hearing it

func _got(from: int, data: PackedByteArray) -> void:
	var f: NetPlayer = friends.get(from)
	if f == null:
		return
	var r := NetPack.Reader.new(data)
	var t := 0.0
	while r.left() > 0 and not r.bad:
		match r.u8():
			NetPack.PLAYER: t = _hear_player(r, f)
			NetPack.VEHICLES: _hear_rides(r, f, t)
			NetPack.CARS: _hear_cars(r, f, t)
			NetPack.PEOPLE: _hear_people(r, f, t)
			NetPack.SHOT: _hear_shot(r, f)
			NetPack.HIT: _hear_hit(r, f)
			NetPack.RUN_OVER: _hear_run_over(r, f)
			NetPack.DOWN: _hear_down(r, f)
			NetPack.PERSON_HIT: _hear_person_hit(r, f)
			NetPack.PERSON_FELL: _hear_person_fell(r, f)
			NetPack.CLAIM: _hear_claim(r, f)
			NetPack.DENY: _hear_deny(r, f)
			NetPack.DENT: _hear_dent(r, f)
			Cheats.CAST, Cheats.END, Cheats.LANDED: cheats.hear(r.last, r, f)
			NetPack.GAME: games.hear(r, f, t)
			NetPack.GAME_ASK: games.hear_ask(r, f)
			NetPack.BUMP: _hear_bump(r, f)
			NetPack.MORE:
				var own := r.chunk()
				f.seat = own.u8() % 4
				chalo.hear(own, f)
			_: return


func _hear_player(r: NetPack.Reader, f: NetPlayer) -> float:
	var s := {"t": r.u32() / 1000.0, "flags": r.u8(), "pos": r.pos(), "rot": Quaternion(Vector3.UP, r.angle()),
		"pitch": r.unit() * 1.5, "vel": r.vec(), "gun": r.gun(), "hp": r.u8(), "kills": r.u8(), "downs": r.u8(),
		"ride_of": r.u8(), "ride": r.u16()}
	if not r.bad:
		f.heard(s, _now())
	return s.t


func _hear_rides(r: NetPack.Reader, f: NetPlayer, t: float) -> void:
	for i in r.u8():
		var id := r.u16()
		var kind := r.kind()
		var skin := r.u8()
		var variant := r.u8()
		var s := {"t": t, "flags": r.u8(), "pos": r.pos(), "rot": r.quat(), "vel": r.vec(), "steer": r.unit(), "lean": r.unit()}
		if r.bad or not Crashes._drivable(kind):
			return
		if _taken.has(Vector3i(f.id, id, -1)):
			if not f.at_wheel_of(f.id, id):
				continue
			_taken.erase(Vector3i(f.id, id, -1))     # they were quicker, and will say so
		var k := Vector2i(f.id, id)
		var ride: Ride = rides.get(k)
		if ride != null and ride.v.kind != kind:
			_drop_ride(k)
			ride = null
		if ride == null:
			if s.flags & R_USED == 0 and _ride_budget <= 0:
				continue
			_ride_budget -= 1
			ride = _new_ride(k, kind, NetPack.kinds()[skin - 1] if skin > 0 and skin <= NetPack.kinds().size() else "", variant, s)
		ride.track.add(s)
		ride.quiet = 0.0


func _new_ride(k: Vector2i, kind: String, skin: String, variant: int, s: Dictionary) -> Ride:
	var ride := Ride.new()
	ride.owner_id = k.x
	ride.id = k.y
	var v := Vehicle.create(kind, variant)
	v.puppet = true
	if skin != "":
		v.skin = VehicleMeshes.get_mesh(skin, variant)
	v.transform = Transform3D(Basis(s.rot), s.pos)
	world.add_child(v)
	v.name = "Ride_%d_%d" % [k.x, k.y]
	v.reset_physics_interpolation()
	if s.flags & R_DRIVER:
		var h := Humanoid.create(variant * 7 + 3)
		h.set_state(RoadTraffic.driver_pose(kind))
		v._shell.add_child(h)
		h.position = (v.spec.seat as Vector3) - Vector3(0, h.seat_height(), 0)
	ride.v = v
	rides[k] = ride
	return ride


func _hear_cars(r: NetPack.Reader, f: NetPlayer, t: float) -> void:
	for i in r.u8():
		var slot := r.u8()
		var gen := r.u16()
		var kind := r.kind()
		var variant := r.u8()
		var x := r.f32()
		var z := r.f32()
		var rot := Quaternion(Vector3.UP, r.angle())
		var s := {"t": t, "pos": Vector3(x, 0, z), "rot": rot, "vel": rot * Vector3.FORWARD * (r.u8() / 10.0)}
		if r.bad:
			return
		var k := Vector3i(f.id, slot, gen)
		if _taken.has(k):
			continue
		var c: NetCar = cars.get(k)
		if c == null:
			if _budget <= 0:
				continue
			_budget -= 1
			c = NetCar.new()
			c.setup(world.traffic, f.id, slot, gen, kind, variant % RoadTraffic.COLOURS)
			c.transform = Transform3D(Basis(rot), s.pos)
			world.add_child(c)
			c.reset_physics_interpolation()
			cars[k] = c
		c.track.add(s)
		c.quiet = 0.0


func _hear_people(r: NetPack.Reader, f: NetPlayer, t: float) -> void:
	for i in r.u8():
		var slot := r.u8()
		var gen := r.u16()
		var variant := r.u8()
		var look := r.u16()
		var pos := r.pos()
		var rot := Quaternion(Vector3.UP, r.angle())
		var s := {"t": t, "pos": pos, "rot": rot, "vel": rot * Vector3.FORWARD * absf(r.unit()) * 8.0}
		if r.bad:
			return
		var k := Vector3i(f.id, slot, gen)
		var p: NetPerson = people.get(k)
		if p == null:
			if _budget <= 0:
				continue
			_budget -= 1
			p = NetPerson.new()
			p.setup(f.id, slot, gen, variant, look)
			p.transform = Transform3D(Basis(rot), pos)
			world.add_child(p)
			p.reset_physics_interpolation()
			people[k] = p
		p.track.add(s)
		p.quiet = 0.0


func _hear_shot(r: NetPack.Reader, f: NetPlayer) -> void:
	var from := r.pos()
	var to := r.pos()
	var gun := r.gun()
	var g := WeaponDefs.get_def(gun)
	if r.bad or g.is_empty() or from.distance_to(f.here()) > 20.0:
		return
	var combat: Combat = world.combat
	var drawn := f.muzzle(gun)
	if drawn != Vector3.INF and drawn.distance_to(from) < 4.0:
		from = drawn
	combat.fx.muzzle_flash(from, 0.8 + float(g.recoil) * 0.12)
	if WeaponDefs.is_blast(gun):
		if from.distance_to(to) > 0.2:
			combat.rockets.launch(from, (to - from).normalized(), gun, false, minf(from.distance_to(to), WeaponDefs.reach(gun)))
	else:
		combat.fx.tracer(from, to)
		combat.fx.dust(to)
	combat._sfx(str(g.sfx), from, 2.0)
	if f.heard_t <= 0.0:
		f.heard_t = 0.3
		combat._gunfire_heard(from, float(g.loud))
	var me: Vector3 = world._focus() + Vector3(0, 1.4, 0)
	if Geometry3D.get_closest_point_to_segment(me, from, to).distance_to(me) < 2.0:
		combat._sfx("bullet_whiz", me, -3.0)


func _hear_hit(r: NetPack.Reader, f: NetPlayer) -> void:
	var to := r.u8()
	var gun := r.gun()
	var part := r.part()
	var dist := absf(r.small())
	var dir := r.vec().limit_length(1.0)
	if r.bad or to != link.id:
		return
	if gun == "fist":
		if f.here().distance_to(world._focus()) < 6.0:
			hurt_by(f.id, 16.0, gun, dir * 3.0)
		return
	if WeaponDefs.is_blast(gun) and world.player.in_vehicle == null and dead <= 0.0 and safe <= 0.0:
		world.player.throw(dir * WeaponDefs.BLAST_THROW * 0.8 * clampf(1.0 - 0.6 * dist / float(WeaponDefs.get_def(gun).blast), 0.0, 1.0))
	hurt_by(f.id, _dealt(gun, part, dist), gun, dir * float(WeaponDefs.get_def(gun).get("push", 1.0)) * 1.2)


func _hear_run_over(r: NetPack.Reader, f: NetPlayer) -> void:
	var to := r.u8()
	var vel := r.vec().limit_length(45.0)
	if r.bad or to != link.id or world.player.in_vehicle != null or dead > 0.0 or safe > 0.0:
		return
	if f.here().distance_to(world._focus()) > 25.0:
		return
	hurt_by(f.id, clampf((vel.length() - 3.0) * 6.5, 4.0, 130.0), "", vel * 0.75)
	if dead <= 0.0:
		world.crashes.knock_adi(vel * 0.75 + Vector3.UP * minf(vel.length() * 0.16, 2.2))


func _hear_down(r: NetPack.Reader, f: NetPlayer) -> void:
	var by := r.u8()
	var how := r.gun()
	var push := r.vec().limit_length(30.0)
	if r.bad:
		return
	f.fall(push + Vector3.UP * 1.5)
	if by == link.id:
		kills += 1
		world.combat.felt(f, 0.0, f.global_position, false, true)
	hud.down(by, f.id, how)
	friend_down.emit(f.id, by)


func _hear_person_hit(r: NetPack.Reader, f: NetPlayer) -> void:
	var owner_id := r.u8()
	var slot := r.u8()
	var gen := r.u16()
	var dmg := float(r.u8())
	var push := r.vec().limit_length(60.0)
	if r.bad or owner_id != link.id or slot >= world.npcs.npcs.size():
		return
	var n: Npc = world.npcs.npcs[slot]
	if n.gen & 0xffff != gen or n.waiting or not n.visible:
		return
	var v: Victim = world.combat._promote(n.global_transform, n.body.outfit_worn)
	if push.length() > 6.0 or dmg > 74.0:
		v.knock_down(dmg, push * Combat.BODY_KG * 0.35, f.here())
	else:
		v.hit(dmg, push * 11.0, "Chest", f.here())
	world.npcs.retire_npc(n)


## One of my people is about to be replaced by a body: tell what became of them
## once the blow has landed.
func _on_fell(n: Npc) -> void:
	if not friends.is_empty():
		_tell_fall.call_deferred(world.npcs.npcs.find(n), n.gen & 0xffff, n.global_position)


func _tell_fall(slot: int, gen: int, at: Vector3) -> void:
	var how := 0
	var push := Vector3.ZERO
	for v: Victim in world.combat.pool:
		if v.in_use and v.age < 0.3 and v.global_position.distance_to(at) < 1.5:
			how = 0 if v.is_alive() else (1 if v.life == Victim.Life.DOWNED else 2)
			push = v.global_position - v.threat
	push.y = 0.0
	_out.u8(NetPack.PERSON_FELL)
	_out.u8(slot)
	_out.u16(gen)
	_out.u8(how)
	_out.vec(push.normalized() * 3.0)


func _hear_person_fell(r: NetPack.Reader, f: NetPlayer) -> void:
	var slot := r.u8()
	var gen := r.u16()
	var how := r.u8()
	var push := r.vec().limit_length(20.0)
	var p: NetPerson = people.get(Vector3i(f.id, slot, gen))
	if not r.bad and p != null:
		p.hit(how, push)


## A friend has taken one of my vehicles. The first to ask gets it.
func _hear_claim(r: NetPack.Reader, f: NetPlayer) -> void:
	var owner_id := r.u8()
	var what := r.u8()
	var slot := r.u16()
	var gen := r.u16()
	if r.bad or owner_id != link.id:
		return
	if what == 1:
		var all: Array[RoadTraffic.Car] = world.traffic.cars
		if slot < all.size() and all[slot].gen & 0xffff == gen and not all[slot].parked:
			world.traffic.take(all[slot])
			return
	else:
		var v := vehicle_of(link.id, slot)
		if v != null and v != world.player.in_vehicle and world.vehicles.has(v):
			var wr: Crashes.Wreck = world.crashes.wreck_of(v)
			if wr != null:
				world.crashes._remove(wr)
			else:
				world._drop_vehicle(v)
			_mine.erase(slot)
			return
	_out.u8(NetPack.DENY)
	_out.u8(f.id)
	_out.u8(what)
	_out.u16(slot)
	_out.u16(gen)


## Too late: somebody else has it. Mine goes, unless I am already in it.
func _hear_deny(r: NetPack.Reader, f: NetPlayer) -> void:
	var to := r.u8()
	var what := r.u8()
	var slot := r.u16()
	var gen := r.u16()
	if r.bad or to != link.id:
		return
	for c: Array in _claims.duplicate():
		if c[1] == f.id and c[2] == what and c[3] == slot and c[4] == gen:
			_claims.erase(c)
			_taken.erase(Vector3i(f.id, slot, gen if what == 1 else -1))
			var v: Variant = c[0]
			if is_instance_valid(v) and world.vehicles.has(v):
				if world.player.in_vehicle == v:
					world.player.exit_vehicle()
					hud.say("%s was quicker." % f.who)
				world._drop_vehicle(v)


func _hear_dent(r: NetPack.Reader, f: NetPlayer) -> void:
	var id := r.u16()
	var at := r.vec()
	var dir := r.vec().limit_length(1.0)
	var speed := clampf(r.small(), 0.0, 40.0)
	var v := vehicle_of(f.id, id)
	if r.bad or v == null or at.length() > 12.0 or dir.length() < 0.1:
		return
	var where := v.global_transform * at
	VehicleDamage.of(v.body_mesh).hit(where, dir, speed)
	if speed > 5.0:
		world.crashes._sfx("crash_heavy" if speed > 9.0 else "crash_light", where)
		world.crashes.fx.crash(where, -dir, speed, v.global_position.y - v.ride_height(), not v.is_two_wheeler())


# ------------------------------------------------------------------ on the road together

## My car ran into a friend's. On my screen theirs is as solid as a wall, so
## work out what two loose cars would have done: I keep my share and tell them
## theirs.
func _bump(me: Vehicle, r: Ride) -> void:
	var hit := me._touch()
	if hit.is_empty():
		return
	var them := r.v
	var at: Vector3 = hit.at
	var res := CrashMath.exchange(me.mass, CrashMath.yaw_inertia(me.mass, me.profile.box), me._hit_v, me._hit_w.y, at - me.global_position,
		them.mass, CrashMath.yaw_inertia(them.mass, them.profile.box), them.net_v, 0.0, at - them.global_position, hit.normal)
	me.linear_velocity = Vector3(res[0].x, me.linear_velocity.y, res[0].z)
	me.angular_velocity.y = clampf(res[1], -4.0, 4.0)
	# and it is no wall for the moment it takes to get out of the way
	me.add_collision_exception_with(them)
	get_tree().create_timer(0.35).timeout.connect(func() -> void:
		if is_instance_valid(me) and is_instance_valid(them):
			me.remove_collision_exception_with(them))
	var gain: Vector3 = res[2] - them.net_v
	gain.y = 0.0
	if gain.length() < 1.0 or _now() - float(them.get_meta("bumped", -9.0)) < 0.5:
		return
	them.set_meta("bumped", _now())
	r.nudge = gain
	r.nudge_t = 0.0
	_out.u8(NetPack.BUMP)
	_out.u8(r.owner_id)
	_out.u16(r.id)
	_out.vec(gain)
	_out.small(res[3])
	_out.vec(them.global_transform.affine_inverse() * at)


## The line takes a quarter of a second or so there and back: till then the car
## I hit gives way here by itself, then this fades into where it really went.
static func nudged(gain: Vector3, t: float) -> Vector3:
	return gain * minf(t, 0.25) * clampf((0.7 - t) / 0.35, 0.0, 1.0)


## A friend's car ran into mine on their screen.
func _hear_bump(r: NetPack.Reader, f: NetPlayer) -> void:
	var to := r.u8()
	var id := r.u16()
	var gain := (r.vec() * Vector3(1, 0, 1)).limit_length(14.0)
	var spin := clampf(r.small(), -4.0, 4.0)
	var at := r.vec()
	if r.bad or to != link.id or at.length() > 8.0 or not world.vehicles.has(vehicle_of(link.id, id)) or games.mine() != null and games.mine().phase == CityRace.GRID:
		return
	var v := vehicle_of(link.id, id)
	# here their car may have run into mine too: only what that did not give me
	if v._crash_cool > 0.0 or v.freeze and v.occupied or f.here().distance_to(v.global_position) > 25.0:
		return
	v.shoved(gain, spin, v.global_transform * at)
	if v == world.player.in_vehicle:
		world.cam.bump(gain.length())
		hud.say("%s bumped you." % f.who, colour(f.id))


## Dents stay, but an engine gets its breath back: nobody limps to a game.
func _mend(delta: float) -> void:
	var v: Vehicle = world.player.in_vehicle
	if v == null or world.player.passenger:
		return
	var pushing: bool = maxf(world.input.throttle, world.input.brake) > 0.4 and dead <= 0.0 and games.mine() == null
	_jam_t = _jam_t + delta if pushing and v.linear_velocity.length() < 0.8 else 0.0
	var d := VehicleDamage.existing(v.body_mesh)
	if d != null and d.health < 60.0:
		d.health = minf(d.health + 6.0 * delta, 60.0)


var _road_t := -9.0
var _jam_t := 0.0                  ## s with the gas down and nothing happening

func jammed() -> bool:
	return _jam_t > 1.0


## T: back onto the road, pointing the way I am going.
func back_on_the_road() -> void:
	var v: Vehicle = world.player.in_vehicle
	if v == null or world.player.passenger or _now() - _road_t < 4.0 or dead > 0.0:
		return
	var p := v.global_position
	var way: Vector3 = world.waypoint_nav.ahead(12.0) if world.hud.has_waypoint else Vector3.ZERO
	var fwd := -v.global_basis.z
	if way != Vector3.ZERO and Vector2(way.x - p.x, way.z - p.z).length() > 2.0:
		fwd = way - p
	var spot := _free_road(p, fwd, v)
	if spot.is_empty():
		return
	_road_t = _now()
	v.place(spot[0] + Vector3(0, 0.3, 0), spot[1])
	world.cam.yaw = atan2(-(spot[1] as Vector3).x, -(spot[1] as Vector3).z)
	world.cam.snap()


## [place, direction] of the nearest bit of lane with room for a car, going
## as nearly as it can the way `fwd` points.
func _free_road(p: Vector3, fwd: Vector3, v: Vehicle) -> Array:
	var map := MapData.get_map()
	var road := map.nearest_road(p, 150.0)
	if road.is_empty():
		return []
	var way := 1 if fwd.dot(road.dir) >= 0.0 else -1
	var L := map.edge_length(road.e)
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(v.profile.box.x + 0.5, 1.0, v.profile.box.z + 1.0)
	q.shape = box
	q.collision_mask = v.collision_mask
	q.exclude = [v.get_rid()]
	for k in 9:
		var s := clampf(road.s + way * k * 4.0, 0.0, L)
		var at := map.lane_point(road.e, way, 0, s)
		var dir: Vector3 = map.lane_point(road.e, way, 0, clampf(s + way * 1.5, 0.0, L)) - map.lane_point(road.e, way, 0, clampf(s - way * 1.5, 0.0, L))
		dir.y = 0.0
		if dir.length() < 0.2:
			continue
		dir = dir.normalized()
		q.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), at + Vector3(0, 1.1, 0))
		if get_viewport().get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return [at, dir]
	return []


func ui(id: String) -> void:
	if has_node("/root/Audio"):
		get_node("/root/Audio").ui(id)
