class_name RoadTraffic
extends Node3D
## AI traffic on the real-street road graph (MapData). Each vehicle is a
## kinematic body that follows its lane along an edge's polyline, keeps its
## distance from whatever is ahead, yields at busy junctions and turns onto
## a connected edge with a smooth curve. Lanes keep left (India).
##
## Vehicles live between SPAWN_MIN and RADIUS of the player: they are placed
## out past the fog (and preferably behind the camera), never in view, and
## recycled when they fall behind. A car the player hits stops, is shoved
## aside and honks; it does not drive through the player.

const RADIUS := 230.0
const SPAWN_MIN := 135.0           ## the fog starts at 120 m
const SETBACK := 1.5               ## metres short of the junction disc where a turn starts

class Car:
	var kind := "car"
	var body: AnimatableBody3D
	var e := 0
	var dir := 1
	var lane := 0
	var s := 0.0
	var speed := 0.0
	var max_speed := 11.0
	var pull_away := 2.5          ## m/s² from rest
	var length := 4.0
	var turning := false
	var t := 0.0
	var turn_len := 1.0
	var p0 := Vector3.ZERO
	var pc := Vector3.ZERO
	var p1 := Vector3.ZERO
	var ne := 0
	var nd := 1
	var ns := 0.0
	var stuck := 0.0
	var hit_t := 0.0              ## seconds left stopped after a knock
	var shove := Vector3.ZERO     ## how far off its lane a knock has pushed it
	var knock := Vector3.ZERO     ## speed of that push, m/s, dying away
	var variant := 0
	var pull := 0.0               ## 0..1 edged over to the kerb for a siren
	var driver: Humanoid          ## seated driver or rider, or the man pushing a cart
	var walker := false           ## the driver walks (handcart, thela)
	var roster := false           ## kind is re-picked from the roster at each spawn
	var mesh: MeshInstance3D
	var shape: BoxShape3D
	var shape_node: CollisionShape3D


var cars: Array[Car] = []
var focus := Vector3.ZERO
var view_dir := Vector3.ZERO      ## camera forward (flat); spawns avoid what's in front
var obstacles: Array = []         ## [{pos, vel, radius}] the player and parked vehicles
var month := 12
var allow_autos := true           ## old fixed mix only: the roster mix has its own rule
var hour := 18.5                  ## time of day for the roster mix (golden hour by default)
var drivers := true               ## people at the wheel, on the saddle, behind the carts
var honked := 0                   ## horn events, for the HUD / audio
var sirens: Array = []            ## [{pos, fwd}] police with the siren on; traffic ahead pulls over
var _rng := RandomNumberGenerator.new()
var _map: MapData
var _by_body := {}


## n_cars + n_small slots of roster traffic (data/vehicles/roster.json):
## each slot picks an archetype for the district and hour where it spawns,
## so South Bombay fills with kaali-peelis and no autos, Girgaon with
## two-wheelers and handcarts, the mills with goods trucks. n_buses adds
## old-style random buses (the game uses the transit timetable instead).
## With use_roster off the old fixed car / taxi / bike / auto mix is used.
func setup(n_cars: int, n_buses: int, n_small: int, seed_value: int, start_focus: Vector3, use_roster := true) -> void:
	name = "Traffic"
	_map = MapData.get_map()
	_rng.seed = seed_value
	focus = start_focus
	var kinds: Array[String] = []
	for i in n_cars: kinds.append("car" if i % 3 != 2 else "taxi")
	for i in n_buses: kinds.append("bus")
	for i in n_small:
		var k := "bike"
		if allow_autos and i % 3 == 1:
			k = "auto"
		kinds.append(k)
	for i in kinds.size():
		var c := Car.new()
		c.kind = kinds[i]
		c.variant = i
		c.roster = use_roster and kinds[i] != "bus"
		c.body = AnimatableBody3D.new()
		c.body.name = "traffic_%d" % i
		c.body.sync_to_physics = true
		c.body.collision_layer = 2
		c.body.collision_mask = 0
		c.shape_node = CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape_node.shape = c.shape
		c.body.add_child(c.shape_node)
		c.mesh = MeshInstance3D.new()
		c.body.add_child(c.mesh)
		add_child(c.body)
		cars.append(c)
		_by_body[c.body] = c
		_dress(c, c.kind)
		_spawn(c, 25.0, false)


## Puts a kind's mesh, collision box, cruising speed and driver on a slot.
func _dress(c: Car, kind: String) -> void:
	var same := kind == c.kind and c.mesh.mesh != null
	c.kind = kind
	var size := VehicleMeshes.size_of(kind)
	c.length = size.z
	c.shape.size = size
	c.shape_node.position.y = size.y * 0.5
	c.max_speed = cruise_speed(kind, _rng)
	c.pull_away = pull_of(kind)
	if same:
		return
	c.mesh.mesh = VehicleMeshes.get_mesh(kind, c.variant)
	var big := size.z > 6.0
	c.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if c.driver:
		c.driver.queue_free()
		c.driver = null
	if drivers:
		_seat_driver(c)


## City cruising speed (m/s) for a kind: nobody does the profile's top
## speed on these streets.
static func cruise_speed(kind: String, rng: RandomNumberGenerator) -> float:
	match kind:
		"bus", "sbt_single", "sbt_thanda": return 9.0
		"bike": return rng.randf_range(11.0, 13.5)
		"auto": return 8.5
		"car": return rng.randf_range(10.0, 13.0)
	var e := VehicleRoster.entry(kind)
	match str(e.get("class", "car")):
		"handcart": return rng.randf_range(1.0, 1.4)
		"thela": return rng.randf_range(0.8, 1.1)
		"cycle": return rng.randf_range(4.0, 5.5)
		"trike": return rng.randf_range(2.8, 3.6)
		"moped": return rng.randf_range(8.0, 9.5)
		"scooter": return rng.randf_range(10.0, 12.0)
		"bike": return rng.randf_range(11.0, 14.0) * (1.15 if kind == "naag" else 1.0)
		"goods3w", "auto": return rng.randf_range(7.5, 8.5)
		"truck": return rng.randf_range(7.0, 9.0) if float(e.dims.L) > 6.0 else rng.randf_range(9.0, 11.0)
		"bus": return 9.0
		"van": return rng.randf_range(9.0, 11.0)
	return rng.randf_range(10.0, 13.0) * (1.08 if e.get("role", "") == "luxury" else 1.0)


## How briskly a kind pulls away: bikes jump the queue, trucks lumber.
static func pull_of(kind: String) -> float:
	match str(VehicleRoster.entry(kind).get("class", "bus" if kind == "bus" else "car")):
		"scooter", "bike": return 3.2
		"moped", "car", "van": return 2.4
		"auto", "goods3w": return 1.7
		"truck", "bus": return 1.1
	return 0.8


## Kerb-lane kinds: slow or narrow things that keep to the left edge.
static func kerb_kind(kind: String) -> bool:
	if kind in ["bus", "auto"]:
		return true
	return str(VehicleRoster.entry(kind).get("class", "")) in ["handcart", "thela", "cycle", "trike", "goods3w", "bus",
		"moped"]


## Pedal and push carts only go where there is a lane to pass them.
func _edge_fits(kind: String, e: int) -> bool:
	var e_r := VehicleRoster.entry(kind)
	var cls := str(e_r.get("class", ""))
	if cls in ["handcart", "thela", "cycle", "trike"] and lanes_of(e) < 2:
		return false
	if (cls == "bus" or kind == "bus" or float(e_r.get("dims", {}).get("L", 0.0)) > 7.0) and _map.e_rank[e] > 1:
		return false
	return true


func _seat_driver(c: Car) -> void:
	var h := Humanoid.create(c.variant * 7 + 3)
	var seat := driver_seat(c.kind)
	var cls := str(VehicleRoster.entry(c.kind).get("class", ""))
	c.walker = cls in ["handcart", "thela"]
	h.position = Vector3(seat.x, seat.y - (0.0 if c.walker else h.seat_height()), seat.z)
	if cls == "thela":
		pass        # pushed from behind, facing the way it goes
	h.set_state("loco" if c.walker else driver_pose(c.kind))
	c.body.add_child(h)
	c.driver = h


## Where a traffic driver's hips go, in model space (origin on the ground).
static func driver_seat(kind: String) -> Vector3:
	var e := VehicleRoster.entry(kind)
	if e.has("seat"):
		return Vector3(e.seat[0], e.seat[1], e.seat[2])
	var id: String = VehicleRoster.LEGACY.get(kind, kind)
	var path := "res://data/vehicles/%s.tres" % id
	if ResourceLoader.exists(path):
		var p := VehicleProfile.for_kind(id)
		var n := 0
		for a in p.axles:
			n += 1 if a.x < 0.01 else 2
		var ride := float(Vehicle.RIDE_HEIGHT.get(id, p.wheel_r - Vehicle.G / (maxi(n, 1) * Vehicle.SPRING_PER_KG)))
		return p.seat + Vector3(0, ride, 0)
	return Vector3(0.36, 0.6, 0.0)


static func driver_pose(kind: String) -> String:
	var id: String = VehicleRoster.LEGACY.get(kind, kind)
	match id:
		"motorbike": return "ride_bike"
		"scooter", "auto": return "ride"
	var path := "res://data/vehicles/%s.tres" % id
	if ResourceLoader.exists(path):
		var p := VehicleProfile.for_kind(id)
		if p.pose != "":
			return p.pose
	return "drive"


func lanes_of(e: int) -> int:
	return _map.e_way[e]


func _edge_ok(c: Car, e: int) -> bool:
	if _map.e_rank[e] > 3:
		return false
	if (c.kind == "bus" or c.length > 7.0) and _map.e_rank[e] > 1:
		return false
	var mid := _map.edge_point(e, _map.edge_length(e) * 0.5)
	return _map.district_open(mid, month) and _map.is_land_at(mid)


## Puts a car on a free lane point between min_r and RADIUS from the focus,
## out of the camera's view where it can.
func _spawn(c: Car, min_r: float, hide := true) -> void:
	var edges := _map.edges_in_rect(Rect2(focus.x - RADIUS, focus.z - RADIUS, RADIUS * 2.0, RADIUS * 2.0))
	if edges.is_empty():
		c.body.visible = false
		return
	c.body.visible = true
	for attempt in 40:
		var e: int = edges[_rng.randi() % edges.size()]
		if not _edge_ok(c, e) and attempt < 39:
			continue
		var L := _map.edge_length(e)
		if L < 12.0 and attempt < 39:
			continue
		var dir := 1 if _map.e_oneway[e] or _rng.randf() < 0.5 else -1
		var kind := c.kind
		if c.roster:
			var district := str(_map.district_at(_map.edge_point(e, L * 0.5)).id)
			for k in 4:
				kind = VehicleRoster.pick(district, hour, _rng)
				if _edge_fits(kind, e):
					break
			if not _edge_fits(kind, e):
				kind = "hatch"
		var lane := _rng.randi() % lanes_of(e)
		if kerb_kind(kind):
			lane = 0
		var s := _rng.randf_range(6.0, maxf(6.5, L - 6.0))
		var p := _map.lane_point(e, dir, lane, s)
		var d := p.distance_to(Vector3(focus.x, 0, focus.z))
		if (d < min_r or d > RADIUS) and attempt < 39:
			continue
		if hide and view_dir != Vector3.ZERO and attempt < 30:
			var to := (p - focus)
			to.y = 0.0
			if to.normalized().dot(view_dir) > 0.3 and d < 190.0:
				continue
		if not _clear_at(p, c, 10.0) and attempt < 39:
			continue
		if kind != c.kind or c.mesh.mesh == null:
			_dress(c, kind)
		c.e = e
		c.dir = dir
		c.lane = lane
		c.s = s
		c.speed = c.max_speed * 0.6
		c.turning = false
		c.stuck = 0.0
		c.hit_t = 0.0
		c.shove = Vector3.ZERO
		c.knock = Vector3.ZERO
		_apply(c, p, _fwd(c))
		c.body.reset_physics_interpolation()
		return


func _fwd(c: Car) -> Vector3:
	var f: Vector2 = _map.edge_frame(c.e, c.s)[1] * float(c.dir)
	return Vector3(f.x, 0, f.y)


func _clear_at(p: Vector3, self_car: Car, r: float) -> bool:
	for o in cars:
		if o != self_car and o.body.global_position.distance_to(p) < r:
			return false
	return true


func _apply(c: Car, p: Vector3, f: Vector3) -> void:
	if f.length_squared() < 0.0001:
		f = Vector3.FORWARD
	var fn := f.normalized()
	var left := Vector3(fn.z, 0, -fn.x)
	c.body.global_transform = Transform3D(Basis.looking_at(fn, Vector3.UP), p + c.shove + left * c.pull * 1.3)


## A siren close behind, coming this way: edge left and crawl.
func _siren_behind(c: Car, pos: Vector3, fwd: Vector3) -> bool:
	for sr in sirens:
		var rel: Vector3 = pos - sr.pos
		var d := rel.length()
		if d < 45.0 and d > 1.0 and rel.dot(sr.fwd) > 0.0 and fwd.dot(sr.fwd) > 0.3 and absf(rel.cross(fwd).y) < 6.0:
			return true
	return false


func _physics_process(delta: float) -> void:
	if _map == null:
		return
	for c in cars:
		if c.body.global_position.distance_to(focus) > RADIUS + 30.0:
			_spawn(c, SPAWN_MIN)
			continue
		_drive(c, delta)


## The player hit this traffic body: it stops for a few seconds, is shoved
## along the hit, and honks.
func on_hit(body: Node, push: Vector3, strength: float) -> void:
	var c: Car = _by_body.get(body)
	if c == null:
		return
	c.hit_t = clampf(strength * 0.5, 2.0, 6.0)
	c.speed = 0.0
	var p := push
	p.y = 0.0
	if p.length() > 0.01:
		c.knock = p.normalized() * clampf(strength * 0.4, 0.6, 4.0)
	honked += 1


## The traffic vehicle (not a bus) nearest `p` within `r`, or null.
func nearest_car(p: Vector3, r: float) -> Car:
	var best: Car = null
	var bd := r
	for c in cars:
		if c.kind == "bus" or not c.body.visible or (VehicleRoster.has(c.kind) and not VehicleRoster.drivable(c.kind)):
			continue
		var d := c.body.global_position.distance_to(p)
		if d < bd:
			bd = d
			best = c
	return best


## Stops a car where it is for `seconds` (someone is talking to its driver).
func hold(c: Car, seconds: float) -> void:
	c.hit_t = maxf(c.hit_t, seconds)
	c.speed = 0.0


func release(c: Car) -> void:
	c.hit_t = minf(c.hit_t, 0.5)


## Takes a car off the road so a drivable Vehicle can stand in its place the
## same frame. The traffic slot respawns out of sight. Returns what the
## stand-in needs: {kind, variant, xform, speed}.
func take(c: Car) -> Dictionary:
	var out := {"kind": c.kind, "variant": c.variant, "xform": c.body.global_transform, "speed": c.speed}
	_spawn(c, SPAWN_MIN)
	return out


## Sends every vehicle within `r` of `p` round the corner, so a scene can be
## played there. Only call it on a cut: they go at once.
func clear_around(p: Vector3, r: float) -> void:
	for c in cars:
		if c.body.global_position.distance_to(p) < r:
			_spawn(c, SPAWN_MIN)


## Vehicles standing inside each other (two that met at a dead end) within `r`:
## one of each pair goes back into the flow elsewhere. For cuts and loads.
func untangle(p: Vector3, r: float) -> void:
	for i in cars.size():
		var a := cars[i]
		var pa: Vector3 = a.body.global_position
		if pa.distance_to(p) > r:
			continue
		for j in i:
			var b := cars[j]
			var rel: Vector3 = b.body.global_position - pa
			var f := -a.body.global_transform.basis.z
			if absf(rel.dot(f)) < (a.length + b.length) * 0.45 and absf(rel.cross(f).y) < 1.5:
				_spawn(a, SPAWN_MIN)
				break


func _drive(c: Car, delta: float) -> void:
	if c.walker and c.driver:
		c.driver.set_speed(c.speed)
	if c.hit_t > 0.0:
		c.hit_t -= delta
		c.speed = 0.0
		if c.knock != Vector3.ZERO:
			var was := c.shove
			c.shove = (c.shove + c.knock * delta).limit_length(1.6)
			c.knock = c.knock.move_toward(Vector3.ZERO, 7.0 * delta)
			c.body.global_position += c.shove - was
		return
	c.shove = c.shove.move_toward(Vector3.ZERO, c.speed * 0.15 * delta)   # eases back into its lane
	var target := c.max_speed
	var pos := c.body.global_position
	var fwd := -c.body.global_transform.basis.z
	var yielding := not sirens.is_empty() and _siren_behind(c, pos, fwd)
	c.pull = move_toward(c.pull, 1.0 if yielding else 0.0, delta * 0.8)
	if yielding:
		target = minf(target, 2.5)
	var gap := _gap_ahead(c, pos, fwd)
	if gap < INF:
		target = minf(target, maxf(0.0, (gap - 2.5) * 0.9))
	if not c.turning:
		var L := _map.edge_length(c.e)
		var to_end := (L - c.s) if c.dir > 0 else c.s
		var node := _map.e_b[c.e] if c.dir > 0 else _map.e_a[c.e]
		var rad := _map.node_radius(node) + SETBACK
		if to_end < rad + 14.0 and _map.node_degree(node) > 2:
			target = minf(target, 7.0)
			if _junction_busy(c, node) and to_end > rad - 0.5:
				target = minf(target, maxf(0.0, (to_end - rad) * 0.8))
	else:
		target = minf(target, 6.5 if c.ne != c.e else 2.5)
	var acc := c.pull_away if target > c.speed else 7.0
	c.speed = move_toward(c.speed, target, acc * delta)
	if c.speed < 0.2 and target < 0.2:
		c.stuck += delta
	else:
		c.stuck = 0.0
	if c.stuck > 20.0:
		var far := c.body.global_position.distance_to(focus) > 120.0
		if far:
			_spawn(c, SPAWN_MIN)
			return
		c.stuck = 12.0   # in view: wait it out rather than vanish
	var step := c.speed * delta
	if c.turning:
		c.t += step / c.turn_len
		if c.t >= 1.0:
			c.turning = false
			c.e = c.ne
			c.dir = c.nd
			c.s = c.ns
			c.lane = mini(c.lane, lanes_of(c.e) - 1)
			_apply(c, _map.lane_point(c.e, c.dir, c.lane, c.s), _fwd(c))
		else:
			var t := c.t
			var p := c.p0.lerp(c.pc, t).lerp(c.pc.lerp(c.p1, t), t)
			var tan := ((c.pc - c.p0) * (1.0 - t) + (c.p1 - c.pc) * t)
			_apply(c, p, tan)
		return
	c.s += step * c.dir
	var L2 := _map.edge_length(c.e)
	var end_node := _map.e_b[c.e] if c.dir > 0 else _map.e_a[c.e]
	var trig := _map.node_radius(end_node) + SETBACK if _map.node_degree(end_node) > 1 else 0.5
	var left := (L2 - c.s) if c.dir > 0 else c.s
	if left <= trig:
		if not _start_turn(c, end_node, trig):
			# dead end or closed district: turn round out of sight, else wait
			if c.body.global_position.distance_to(focus) > 120.0:
				_spawn(c, SPAWN_MIN)
			elif _map.e_oneway[c.e]:
				c.speed = 0.0
				c.s = clampf(c.s, 0.0, L2)
			else:
				_start_u_turn(c)
			return
		return
	_apply(c, _map.lane_point(c.e, c.dir, c.lane, c.s), _fwd(c))


func _junction_busy(c: Car, node: int) -> bool:
	var np: Vector2 = _map.node_pos[node]
	var r := _map.node_radius(node) + 1.0
	for o in cars:
		if o == c or not o.turning:
			continue
		var p := o.body.global_position
		if Vector2(p.x, p.z).distance_to(np) < r:
			return true
	return false


## Loops round onto the other side of the same road, at a dead end in view.
func _start_u_turn(c: Car) -> void:
	var f := _fwd(c)
	c.s = clampf(c.s, 0.0, _map.edge_length(c.e))
	c.p0 = c.body.global_position - c.shove
	c.p1 = _map.lane_point(c.e, -c.dir, c.lane, c.s)
	c.pc = (c.p0 + c.p1) * 0.5 + f * maxf(4.0, c.length * 1.2)
	c.turn_len = c.p0.distance_to(c.pc) + c.pc.distance_to(c.p1)
	c.speed = minf(c.speed, 2.5)
	c.t = 0.0
	c.ne = c.e
	c.nd = -c.dir
	c.ns = c.s
	c.turning = true


## Picks the next edge at `node` and sets up the curve onto it.
func _start_turn(c: Car, node: int, setback: float) -> bool:
	var here: Vector3 = _fwd(c)
	var options: Array = []
	var weights: Array[float] = []
	for o: Vector2i in _map.node_out[node]:
		if o.x == c.e:
			continue
		if not _edge_ok(c, o.x):
			continue
		var start_s := 0.0 if o.y > 0 else _map.edge_length(o.x)
		var f2: Vector2 = _map.edge_frame(o.x, start_s)[1] * float(o.y)
		var d := here.dot(Vector3(f2.x, 0, f2.y))
		if d < -0.6:
			continue        # no hairpins
		var w := 1.0 + maxf(d, 0.0) * 2.5
		w *= 1.6 if _map.e_rank[o.x] <= _map.e_rank[c.e] else 0.6
		options.append(o)
		weights.append(w)
	if options.is_empty():
		return false
	var total := 0.0
	for w in weights:
		total += w
	var pick := _rng.randf() * total
	var choice: Vector2i = options[0]
	for i in options.size():
		pick -= weights[i]
		if pick <= 0.0:
			choice = options[i]
			break
	var ne := choice.x
	var nd := choice.y
	var nlanes := lanes_of(ne)
	var nlane := mini(c.lane, nlanes - 1)
	var nset := _map.node_radius(node) + SETBACK if _map.node_degree(node) > 1 else 0.5
	var nl := _map.edge_length(ne)
	var ns := minf(nset, nl * 0.5) if nd > 0 else maxf(nl - nset, nl * 0.5)
	c.p0 = c.body.global_position - c.shove
	c.p1 = _map.lane_point(ne, nd, nlane, ns)
	var f1 := here
	var f2v: Vector2 = _map.edge_frame(ne, ns)[1] * float(nd)
	var f2 := Vector3(f2v.x, 0, f2v.y)
	# control point: where the two lane lines cross, or the midpoint
	var denom := f1.x * f2.z - f1.z * f2.x
	if absf(denom) > 0.15:
		var d := c.p1 - c.p0
		var tt := (d.x * f2.z - d.z * f2.x) / denom
		c.pc = c.p0 + f1 * clampf(tt, 0.0, 30.0)
	else:
		c.pc = (c.p0 + c.p1) * 0.5
	c.turn_len = maxf(1.0, c.p0.distance_to(c.pc) + c.pc.distance_to(c.p1)) * 0.9
	c.t = 0.0
	c.ne = ne
	c.nd = nd
	c.ns = ns
	c.lane = nlane
	c.turning = true
	return true


func _gap_ahead(c: Car, pos: Vector3, fwd: Vector3) -> float:
	var best := INF
	var half := c.length * 0.5
	for o in cars:
		if o == c:
			continue
		var rel := o.body.global_position - pos
		var ahead := rel.dot(fwd)
		if ahead <= 0.0 or ahead > 30.0:
			continue
		var lateral := absf(rel.cross(fwd).y)
		if lateral > 1.5:
			continue
		best = minf(best, ahead - half - o.length * 0.5)
	for ob in obstacles:
		var rel: Vector3 = ob.pos - pos
		var ahead := rel.dot(fwd)
		if ahead <= 0.0 or ahead > 30.0:
			continue
		if absf(rel.cross(fwd).y) > 1.4 + ob.radius:
			continue
		best = minf(best, ahead - half - ob.radius)
	return best
