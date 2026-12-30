class_name Crashes
extends Node3D
## Crashes in the game world. Traffic and police run on rails; the moment one
## is hit hard it comes off them: a real Vehicle with the same body, colour
## and driver takes its place in the same frame, so it is shoved, spun and
## dented by its weight. Afterwards a driver whose car still runs pulls back
## into the traffic; wrecks stay until nobody is looking.
##
## Also here: Adi and other riders thrown from their bikes, what a crash does
## to Adi's health, and glass, sparks and scrape sounds.

const LOOSE_AT := 2.5            ## m/s closing speed that knocks a car off its rails
const THROWN_AT := 7.0           ## m/s of sudden change that unseats a rider
const HURT_AT := 9.0             ## m/s before it costs Adi health
const FLOOR_HP := 15.0           ## a crash alone never puts him in hospital
const REJOIN_AFTER := 4.0
const REJOIN_FOR := 14.0         ## seconds a driver tries to get back in lane
const STAY := 45.0               ## a wreck stays at least this long unless far away
const SEEN_R := 70.0

class Wreck:
	var v: Vehicle
	var kind := ""                ## traffic's name for it, and its colour, to go back as
	var variant := 0
	var driver: Humanoid
	var police := false
	var age := 0.0
	var trying := 0.0             ## seconds spent getting back in lane


var world: Node
var fx: CrashFx
var wrecks: Array[Wreck] = []
var max_wrecks := 9
var carts: Array[LooseCart] = []
var max_carts := 4
var adi_down := 0.0              ## seconds until Adi is back on his feet, 0 = up
var adi_out := false             ## and then only when told
var _adi: Ragdoll
var _adi_up := false
var _eye: Node3D
var _police_t := 0.0
var _goon_t := 0.0
var _ghosts: Array = []          ## [body, ticks] recycled traffic bodies still in flight


func setup(w: Node) -> void:
	world = w
	name = "Crashes"
	if OS.has_feature("mobile") or w.cfg.smart_npcs <= 10:
		max_wrecks = 3
		max_carts = 1
	fx = CrashFx.new()
	add_child(fx)
	_eye = Node3D.new()
	_eye.top_level = true
	add_child(_eye)
	_warm_up.call_deferred()


## Compiles the damaged-vehicle shaders now, out of sight, so the first crash
## does not stutter.
func _warm_up() -> void:
	if DisplayServer.get_name() == "headless" or world.cam == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = VehicleMeshes.get_mesh("hatch", 0)
	world.cam.camera.add_child(mi)
	mi.position = Vector3(0, 0, -100)
	mi.scale = Vector3.ONE * 0.001
	VehicleDamage.of(mi).hit(mi.global_position, Vector3.BACK, 10.0)
	await get_tree().create_timer(0.5).timeout
	if is_instance_valid(mi):
		mi.queue_free()


## Every drivable Vehicle in the world goes through here once.
func watch(v: Vehicle) -> void:
	v.stand_in = _loosen
	v.struck.connect(_on_struck.bind(v))
	v.scraped.connect(_on_scraped.bind(v))


# ------------------------------------------------------------------ off the rails

## `me` ran into something on rails. Returns the loose Vehicle now standing
## in its place, or null when it is too heavy, too gently hit, or there are
## too many wrecks already (then it is only knocked and dented).
func _loosen(me: Vehicle, other: Node, closing: float) -> Vehicle:
	if world.online != null and world.online.owns(other):
		return world.online.loosen(me, other, closing)
	var c: RoadTraffic.Car = world.traffic._by_body.get(other)
	if c != null:
		var kind := VehicleRoster.drive_kind(c.kind)
		# handcarts and the like have no physics of their own: only shoved
		var own: bool = kind == VehicleRoster.LEGACY.get(c.kind, c.kind)
		if own and closing >= LOOSE_AT and _drivable(kind) and _room():
			return _take_car(c, kind)
		if c.walker and closing >= LOOSE_AT:
			_take_cart(c, me._hit_v)
			# a hundred kilos of planks do not stop a car
			me.linear_velocity = me._hit_v * me.mass / (me.mass + LooseCart.KG)
			return null
		world.traffic.on_hit(other, me._hit_v, closing)
	elif _goon(other) != null:
		# one of Pinto's cars: knocked clear, or a car stopped across his nose
		# would hold even a bus
		var g := _goon(other)
		var kind := VehicleRoster.drive_kind(world.extras.goons.car)
		var bump := closing * me.mass / (me.mass + VehicleProfile.for_kind(kind).mass)
		if bump > 1.5 and _room():
			return _take_goon(g, kind)
		g.speed = 0.0
	elif world.police.is_police(other):
		for u: PoliceChase.Unit in world.police.units:
			if u.body == other:
				var share := me.mass / (me.mass + VehicleProfile.for_kind("police_jeep").mass)
				if closing * share > 4.0 and _room():
					return _take_jeep(u)
				u.speed = 0.0
	else:
		_jolt(other, closing, me.mass)
	_dent(other, me, closing)
	return null


static func _drivable(kind: String) -> bool:
	return ResourceLoader.exists("res://data/vehicles/%s.tres" % kind)


func _room() -> bool:
	if wrecks.size() < max_wrecks:
		return true
	for w in wrecks:
		if not _seen(w.v.global_position):
			_remove(w)
			return true
	return false


func _take_car(c: RoadTraffic.Car, kind: String) -> Vehicle:
	var w := Wreck.new()
	w.kind = c.kind
	w.variant = c.variant
	w.driver = c.driver
	var v := Vehicle.create(kind, c.variant)
	v.skin = c.mesh.mesh
	v.rail_speed = -c.body.global_transform.basis.z * c.speed
	var old := VehicleDamage.existing(c.mesh)
	_place(w, v, c.body.global_transform)
	if old != null:
		old.copy_to(v.body_mesh)
	if w.driver != null:
		c.body.remove_child(w.driver)
		v._shell.add_child(w.driver)
		w.driver.position.y -= v.ride_height()
		w.driver.reset_physics_interpolation()
	VehicleDamage.clean(c.mesh)
	c.driver = null
	if not c.body is AnimatableBody3D or world.traffic._by_body.get(c.body) != c:
		return v                     # a friend's traffic: Online clears that up
	c.mesh.mesh = null               # traffic dresses the slot afresh
	# a body on rails sweeps to its new place, through anything on the way:
	# untouchable until it is there
	c.body.collision_layer = 0
	_ghosts.append([c.body, 3])
	world.traffic.take(c)
	return v


## A cart comes apart from its traffic slot: it tumbles, and the man pushing
## it goes down.
func _take_cart(c: RoadTraffic.Car, push: Vector3) -> LooseCart:
	var cart := LooseCart.from(c)
	world.add_child(cart)
	cart.global_transform = c.body.global_transform.translated(Vector3(0, 0.05, 0))
	cart.linear_velocity = push * 0.75 + Vector3.UP * minf(push.length() * 0.2, 2.5)
	var side := push.cross(Vector3.UP).normalized()
	cart.angular_velocity = -side * minf(push.length() * 0.25, 3.0) + Vector3.UP * randf_range(-1.0, 1.0)
	cart.reset_physics_interpolation()
	carts.append(cart)
	if carts.size() > max_carts:
		var old: LooseCart = carts.pop_front()
		old.queue_free()
	if c.driver != null:
		var at := c.driver.global_transform
		var look := c.driver.outfit_worn
		c.driver.queue_free()
		c.driver = null
		var who: Victim = world.combat._promote(at, look)
		if push.length() > 1.0:
			who.knock_down(clampf((push.length() - 3.0) * 4.0, 4.0, 60.0), push * 12.0 + Vector3.UP * 20.0, at.origin - push)
		else:
			who.flee_from(at.origin - push, 10.0)
	c.mesh.mesh = null
	c.body.collision_layer = 0
	_ghosts.append([c.body, 3])
	world.traffic.take(c)
	_sfx("crash_light", at_of(cart))
	return cart


static func at_of(n: Node3D) -> Vector3:
	return n.global_position + Vector3(0, 0.6, 0)


## What a bus, a hailed ride or the builder's son does when something hits
## him: too heavy or too dear to the story to come off its rails, but it
## stops or slows, rocks on its springs and lets the street know.
func _jolt(other: Node, blow: float, kg: float) -> bool:
	if blow < 1.0:
		return false
	var home := other.get_parent()
	if home is BusService:
		for b: BusService.Bus in home.buses:
			if b.body == other:
				b.speed = 0.0
				b.dwell = maxf(b.dwell, clampf(blow * 0.5, 1.5, 5.0))
				_sfx("brake_air_hiss", at_of(b.body))
	elif home is CarChase:
		home.speed *= clampf(1.0 - blow * kg / 6000.0, 0.35, 0.95)
	elif home is HailedRide:
		home._speed = 0.0
	else:
		return false
	_rock(other as Node3D, clampf(blow * kg / 12000.0, 0.02, 0.09))
	return true


## The body leans away on its springs and settles.
func _rock(body: Node3D, by: float) -> void:
	var mi := VehicleDamage.body_of(body)
	if mi == null or mi.has_meta("rocking"):
		return
	mi.set_meta("rocking", true)
	var was := mi.rotation.z
	var t := mi.create_tween()
	t.tween_property(mi, "rotation:z", was + by, 0.09)
	t.tween_property(mi, "rotation:z", was - by * 0.6, 0.2).set_trans(Tween.TRANS_SINE)
	t.tween_property(mi, "rotation:z", was + by * 0.25, 0.22).set_trans(Tween.TRANS_SINE)
	t.tween_property(mi, "rotation:z", was, 0.25).set_trans(Tween.TRANS_SINE)
	t.tween_callback(mi.remove_meta.bind("rocking"))


# ------------------------------------------------------------------ bullets and fists

## A bullet met `body` at `at`. Returns false if it is not a vehicle. Riders
## come off, drivers stop and, at the second shot, get out and run.
func shot(body: Object, at: Vector3, dir: Vector3, dmg: float) -> bool:
	var n := body as Node3D
	if body is LooseCart:
		(body as LooseCart).apply_impulse(dir * 60.0, at - n.global_position)
		_sfx("bullet_hit_wall", at)
		return true
	if n == null or not _is_vehicle(n):
		return false
	var mine := body as Vehicle
	_hole(n, at, dir, dmg)
	if mine != null:
		var w := wreck_of(mine)
		if w != null and w.driver != null:
			_put_out(w, mine.is_two_wheeler(), dir * 3.0, dmg)
		return true
	var c: RoadTraffic.Car = world.traffic._by_body.get(n)
	if c != null:
		_shot_at_driver(c, at, dir, dmg)
	elif _goon(n) != null:
		_goon(n).speed *= 0.7
	elif world.police.is_police(n):
		for u: PoliceChase.Unit in world.police.units:
			if u.body == n:
				u.speed *= 0.8
	else:
		_jolt(n, 3.0, 400.0)
	return true


func _shot_at_driver(c: RoadTraffic.Car, at: Vector3, dir: Vector3, dmg: float) -> void:
	var kind := VehicleRoster.drive_kind(c.kind)
	var own: bool = kind == VehicleRoster.LEGACY.get(c.kind, c.kind)
	if c.walker:
		_take_cart(c, dir * 2.0)
		return
	var bike := VehicleRoster.role(c.kind) in ["scooter", "bike", "cycle"]
	var again: bool = Time.get_ticks_msec() - int(c.body.get_meta("shot_at", -99999)) < 12000
	c.body.set_meta("shot_at", Time.get_ticks_msec())
	if own and c.driver != null and (bike or again) and _drivable(kind) and _room():
		var v := _take_car(c, kind)
		v.linear_velocity = v.rail_speed
		var w := wreck_of(v)
		_put_out(w, bike, v.rail_speed * 0.7 + dir * 2.0, dmg)
		if bike:
			v.topple(v.global_transform.basis.x)
		return
	world.traffic.on_hit(c.body, dir, 4.0)
	_shout("panic", at)


func _hole(n: Node3D, at: Vector3, dir: Vector3, dmg: float) -> void:
	var mi := VehicleDamage.body_of(n)
	if mi != null:
		VehicleDamage.of(mi).hit(at, dir, 3.0 + dmg * 0.03)
	fx.scrape(at, -dir)
	var up := (n.global_transform.affine_inverse() * at).y
	if mi != null and up > 0.55 * mi.mesh.get_aabb().end.y and mi.mesh.get_aabb().size.x > 1.2:
		fx.crash(at, -dir, 5.5, n.global_position.y)
		_sfx("glass_break", at)
	else:
		_sfx("bullet_hit_wall", at)


## Adi's fist (or boot) on a vehicle. False if there is none there.
func thumped(body: Object, at: Vector3, dir: Vector3) -> bool:
	var n := body as Node3D
	if body is LooseCart:
		(body as LooseCart).apply_impulse(dir * 160.0, at - n.global_position)
		_sfx("crash_light", at)
		return true
	if n == null or not _is_vehicle(n):
		return false
	var mi := VehicleDamage.body_of(n)
	if mi != null:
		VehicleDamage.of(mi).hit(at, dir, 3.1)
	_sfx("crash_light", at, -4.0)
	var v := body as Vehicle
	if v != null:
		if v.is_two_wheeler() and not v.occupied:
			v.freeze = false
			v.topple(dir)
		else:
			_rock(v, 0.025)
		return true
	var c: RoadTraffic.Car = world.traffic._by_body.get(n)
	if c != null:
		world.traffic.on_hit(n, dir, 1.0)
		_rock(n, 0.025)
		_shout("bump", at)
	else:
		_rock(n, 0.015)
	return true


func _is_vehicle(n: Node) -> bool:
	return n is Vehicle or n is NetCar or world.traffic._by_body.has(n) or _goon(n) != null or world.police.is_police(n) \
		or n.get_parent() is BusService or n.get_parent() is CarChase or n.get_parent() is HailedRide


func _shout(what: String, at: Vector3) -> void:
	if has_node("/root/Audio"):
		get_node("/root/Audio").bark(what, at + Vector3(0, 0.6, 0), 1.5, 0.6)


func _take_jeep(u: PoliceChase.Unit) -> Vehicle:
	var w := Wreck.new()
	w.police = true
	w.kind = "police_jeep"
	var v := Vehicle.create("police_jeep", 0)
	v.rail_speed = u.heading * u.speed
	_place(w, v, world.police.take(u))
	v.set_meta("police", true)
	v.set_siren(true)
	_police_t = 12.0                 # another one is sent
	return v


func _goon(body: Node) -> PoliceChase.Unit:
	for u: PoliceChase.Unit in world.extras.goons.units:
		if u.body == body:
			return u
	return null


func _take_goon(u: PoliceChase.Unit, kind: String) -> Vehicle:
	var w := Wreck.new()
	w.kind = world.extras.goons.car
	var v := Vehicle.create(kind, 0)
	v.rail_speed = u.heading * u.speed
	_place(w, v, world.extras.goons.take(u))
	_goon_t = 5.0                   # Pinto has more cars
	return v


func _place(w: Wreck, v: Vehicle, xf: Transform3D) -> void:
	w.v = v
	world.add_child(v)
	v.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0, v.ride_height(), 0))
	v.reset_physics_interpolation()
	v.crashed.connect(world._on_vehicle_crashed.bind(v))
	watch(v)
	world.vehicles.append(v)
	wrecks.append(w)


## Something that stays on its rails still shows the blow.
func _dent(other: Node, me: Vehicle, closing: float) -> void:
	var mi := VehicleDamage.body_of(other)
	if mi == null or closing < 2.5:
		return
	var hit := me._touch()
	if not hit.is_empty():
		VehicleDamage.of(mi).hit(hit.at, -hit.normal, closing * 0.7, hit.spread)


# ------------------------------------------------------------------ afterwards

func wreck_of(v: Vehicle) -> Wreck:
	for w in wrecks:
		if w.v == v:
			return w
	return null


## Adi is getting in: whoever is at the wheel is pulled out and runs, and the
## vehicle is no longer the crash's business. Returns true if there was one.
## `out`: the way he is thrown; zero = he steps out by himself (paid).
func claim(v: Vehicle, out := Vector3.INF) -> bool:
	var w := wreck_of(v)
	if w == null:
		return false
	wrecks.erase(w)
	v.input.clear()
	v.borrowed = true                # tidied like any other borrowed vehicle
	v.stolen = true
	v.wear_own_body()
	var had := w.driver != null
	if had:
		var who := _put_out(w, false)
		if out == Vector3.ZERO:
			who.mind = Victim.Mind.WALK
		elif out != Vector3.INF:
			who.global_position = v.global_position + out * (v.profile.box.x * 0.5 + 1.1)
			who.reel(out * 3.4)
	return had


## The driver leaves the vehicle: thrown off a bike, or out of the door.
func _put_out(w: Wreck, thrown: bool, push := Vector3.ZERO, dmg := 0.0) -> Victim:
	var v := w.v
	var look := w.driver.outfit_worn
	w.driver.queue_free()
	w.driver = null
	var at := v.global_position + (Vector3.ZERO if thrown else v.global_transform.basis.x * 1.7)
	var who: Victim = world.combat._promote(Transform3D(Basis(Vector3.UP, v.global_rotation.y), at), look)
	if thrown:
		who.global_position.y = v.global_position.y + 0.35
		who.velocity = push
		who.knock_down(dmg, push * 8.0 + Vector3.UP * 25.0, v.global_position)
	else:
		who.flee_from(world.player.global_position, 10.0)
	return who


func _physics_process(delta: float) -> void:
	if world == null:
		return
	_tick_adi(delta)
	for g: Array in _ghosts.duplicate():
		g[1] -= 1
		if g[1] <= 0:
			_ghosts.erase(g)
			if is_instance_valid(g[0]):
				g[0].collision_layer = 2
	for k: LooseCart in carts.duplicate():
		k.age += delta
		var off := k.global_position.distance_to(world.player.global_position)
		if off > 150.0 or k.global_position.y < -3.0 or (k.age > STAY and not _seen(k.global_position)):
			carts.erase(k)
			k.queue_free()
	if _police_t > 0.0:
		_police_t -= delta
		if _police_t <= 0.0:
			world.police.set_level(world.heat.level)
	if _goon_t > 0.0:
		_goon_t -= delta
		if _goon_t <= 0.0:
			world.extras.goons.set_level(world.extras.goons._wanted)
	var here: Vector3 = world.player.global_position
	for w: Wreck in wrecks.duplicate():
		var v := w.v
		if not is_instance_valid(v) or v == world.player.in_vehicle:
			wrecks.erase(w)
			continue
		w.age += delta
		var d := v.global_position.distance_to(here)
		if d > 200.0 or v.global_position.y < -3.0 or (w.age > STAY and not _seen(v.global_position)):
			_remove(w)
			continue
		if w.police:
			if world.heat.level == 0:
				v.set_siren(false)
			continue
		if w.driver != null and w.age > REJOIN_AFTER and not v.tipped_over and VehicleDamage.of(v.body_mesh).health > VehicleDamage.STEAM:
			_back_to_lane(w, delta)


func _seen(p: Vector3) -> bool:
	var to: Vector3 = p - world.cam.camera.global_position
	return to.length() < 12.0 or (to.length() < SEEN_R and to.normalized().dot(-world.cam.camera.global_transform.basis.z) > 0.35)


func _remove(w: Wreck) -> void:
	wrecks.erase(w)
	if is_instance_valid(w.v):
		world.vehicles.erase(w.v)
		w.v.queue_free()


## The driver shakes his fist and drives on: steers for the lane ahead, and
## once he is in it the car goes back on its rails with its dents.
func _back_to_lane(w: Wreck, delta: float) -> void:
	var v := w.v
	if w.trying >= REJOIN_FOR:
		if v.occupied:
			v.set_occupied(false)
		return
	w.trying += delta
	var fwd := -v.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var map := MapData.get_map()
	var road := map.nearest_road(v.global_position, 40.0)
	if road.is_empty():
		w.trying = REJOIN_FOR
		return
	var dir := 1 if map.e_oneway[road.e] or fwd.dot(road.dir) >= 0.0 else -1
	var way: Vector3 = road.dir * dir
	var side := Vector3.INF
	for k in map.e_way[road.e]:
		var to: Vector3 = map.lane_point(road.e, dir, k, road.s) - v.global_position
		if to.length() < side.length():
			side = to
	side.y = 0.0
	if world.traffic.has_method("rejoin") and side.length() < 1.2 and fwd.dot(way) > cos(deg_to_rad(18.0)):
		var c: RoadTraffic.Car = world.traffic.call("rejoin", w.kind, w.variant,
			Transform3D(v.global_transform.basis, v.global_position - Vector3(0, v.ride_height(), 0)))
		if c != null:
			VehicleDamage.of(v.body_mesh).copy_to(c.mesh)
			_remove(w)
			return
	if not v.occupied:
		v.set_occupied(true)
	var goal := (side + way * 7.0).normalized()
	var ang := fwd.signed_angle_to(goal, Vector3.UP)
	var back := absf(ang) > 1.3 and fmod(w.trying, 4.0) < 1.8     # a three-point turn
	var slow := _blocked(v, fwd if not back else -fwd)
	v.input.steer = clampf(-ang * 1.4, -1.0, 1.0) * (-1.0 if back else 1.0)
	v.input.throttle = 0.0 if back or slow or v.speed() > 4.0 else 0.45
	v.input.brake = 1.0 if (back and not slow) or (slow and v.speed() > 0.6) else 0.0


## Something within a few metres of the bumper.
func _blocked(v: Vehicle, way: Vector3) -> bool:
	var from := v.global_position + Vector3(0, 0.7, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + way * (v.profile.box.z * 0.5 + 2.5), 1 | 2 | 8 | 16 | 32, [v.get_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ------------------------------------------------------------------ the blow itself

func _on_struck(at: Vector3, normal: Vector3, speed: float, _other: Node, v: Vehicle) -> void:
	if at.distance_to(world.cam.global_position) < 90.0:
		fx.crash(at, normal, speed, v.global_position.y - v.ride_height(), not v.is_two_wheeler() or speed > 8.0)
		if speed > 8.0:
			_sfx("glass_break", at)
	var push := v._hit_v if v._hit_v.length() > v.linear_velocity.length() else v.linear_velocity
	if v == world.player.in_vehicle:
		if speed > HURT_AT:
			var top: float = world.combat.hp - FLOOR_HP
			if top > 0.0:
				world.combat.damage_player(minf(top, (speed - HURT_AT) * (4.0 if v.is_two_wheeler() else 2.2)), at)
		return
	var w := wreck_of(v)
	if w != null and w.driver != null and v.is_two_wheeler() and speed > 3.5:
		_put_out(w, true, push * 0.8, clampf((speed - 3.0) * 6.0, 4.0, 95.0))


func _on_scraped(at: Vector3, normal: Vector3, speed: float, v: Vehicle) -> void:
	if at.distance_to(world.cam.global_position) > 60.0:
		return
	fx.scrape(at, normal)
	if v == world.player.in_vehicle:
		_sfx("crash_metal_scrape", at, linear_to_db(clampf(speed / 14.0, 0.2, 0.8)))
	if speed > 7.0 and not v.is_two_wheeler():
		v.mark(at, -normal * 0.4, 2.6)


func _sfx(id: String, at: Vector3, db := 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var s := VehicleAudio.stream(id)
	if s == null:
		return
	for c in get_children():
		if c is AudioStreamPlayer3D and c.stream == s and c.playing and c.get_playback_position() < 0.3:
			return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = db
	p.unit_size = 7.0
	p.max_distance = 90.0
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	p.pitch_scale = randf_range(0.93, 1.07)
	add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()


# ------------------------------------------------------------------ Adi comes off

## Throws Adi from what he is riding at the speed he was going. He tumbles,
## lies there a moment and gets up; the bike lies where it fell.
func throw_adi(v: Vehicle) -> void:
	var player: Player = world.player
	var vel := v._hit_v * 0.75 + Vector3.UP * 2.2
	var seat := player.global_transform
	player.exit_vehicle()
	_drop_adi(seat, v.global_rotation.y, vel, 4.5)
	for b in _adi.bones:
		b.add_collision_exception_with(v)
	v.topple(v.global_transform.basis.x if randf() < 0.5 else -v.global_transform.basis.x)


## Off his feet at `at`, facing `yaw`, moving at `vel`: up again when he lies
## still, or after `secs`. `out`: he stays down until lift_adi() (Online).
func _drop_adi(at: Transform3D, yaw: float, vel: Vector3, secs: float, out := false) -> void:
	if world.online:
		world.online.cheats.shrink()     # the ragdoll is man-sized
	var player: Player = world.player
	if _adi == null:
		player.body.anim_tree.active = false
		player.body.skeleton.reset_bone_poses()
		_adi = Ragdoll.build(player.body)
	player.global_position = at.origin + Vector3(0, 0.15, 0)
	player.body.global_basis = Basis(Vector3.UP, yaw)
	player.reset_physics_interpolation()
	player.set_physics_process(false)
	player.settle()
	player.collision_layer = 0
	player.collision_mask = 0
	player.velocity = Vector3.ZERO
	player.body.anim_tree.active = false
	_adi.fall(vel, Vector3.UP * 20.0, "Chest")
	_eye.global_position = player.global_position
	_eye.reset_physics_interpolation()
	adi_down = secs
	_adi_up = false
	adi_out = out


## Knocked over on foot (Online: a friend's bumper, or a friend's bullet).
func knock_adi(vel: Vector3, out := false) -> void:
	var player: Player = world.player
	if is_adi_down():
		adi_out = adi_out or out
		return
	if player.in_vehicle != null:
		player.exit_vehicle()
	_drop_adi(player.global_transform, player.body.global_rotation.y, vel, 4.5, out)


## On his feet again wherever he has been put.
func lift_adi() -> void:
	adi_out = false
	if _adi != null and is_adi_down():
		_stand(world.player, false)


## What the camera follows while he is down.
func eye() -> Node3D:
	return _eye


func is_adi_down() -> bool:
	return adi_down > 0.0


func _tick_adi(delta: float) -> void:
	if adi_down <= 0.0:
		return
	var player: Player = world.player
	if player.in_vehicle != null or world.cutscene.active:
		_stand(player, false)         # moved on by a mission, a teleport or a bot
		return
	if not adi_out:
		adi_down -= delta
	if not _adi_up:
		var hips := _adi.hips_position()
		var ground := _ground_under(hips)
		_eye.global_position = Vector3(hips.x, lerpf(_eye.global_position.y, ground, 0.2), hips.z)
		if hips.y < ground - 3.0 or not hips.is_finite():
			_stand(player, false)
			return
		if not adi_out and (_adi.still_time() > 0.5 or adi_down < 1.2):
			_adi_up = true
			adi_down = 1.1
			player.global_position = _clear_spot(Vector3(hips.x, ground + 0.05, hips.z))
			player.reset_physics_interpolation()
			player.body.anim_tree.active = true
			player.body.set_state("crouch")
			_adi.recover(0.6)
	elif adi_down <= 0.0:
		_stand(player, true)


func _stand(player: Player, smooth: bool) -> void:
	adi_down = 0.0
	if not smooth:
		_adi._stop()
	player.body.anim_tree.active = true
	player.set_physics_process(true)
	if player.in_vehicle == null:
		player.body.set_state("loco")
		player.collision_layer = 16
		player.collision_mask = 1 | 2 | 8 | 32


func _ground_under(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), p + Vector3(0, -6.0, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else world.player.global_position.y


## The nearest place a standing man fits: he may have slid under a car.
func _clear_spot(p: Vector3) -> Vector3:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1 | 2 | 8
	for r: float in [0.0, 0.8, 1.6, 2.6]:
		for k in (1 if r == 0.0 else 8):
			var at := p + Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0)) * r
			q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0))
			if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
				return at
	return p
