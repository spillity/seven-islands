class_name RoadTraffic
extends Node3D
## AI traffic on the real-street road graph (MapData). Each vehicle is a
## kinematic body that drives along its own smooth path: a lane, a curve
## through the junction, the next lane. It follows whatever is in that path,
## waits its turn at junctions, swings out to pass slower things and lets
## two-wheelers slip through. Lanes keep left (India).
##
## Vehicles live between SPAWN_MIN and RADIUS of the player: they are placed
## out past the fog (and preferably behind the camera), never in view and
## never on top of another, and recycled when they fall behind. A slot with no
## free spot waits, hidden. A car the player hits stops, is shoved aside and
## honks; it does not drive through the player.
##
## `Car.at` / `Car.fwd` are where the car really is; use them, not the body.

const RADIUS := 230.0
const SPAWN_MIN := 135.0           ## the fog starts at 120 m
const SETBACK := 1.5               ## metres short of the junction disc where a turn starts
const LOOK := 28.0                 ## how far down its path a driver watches, m
const PLAN := 40.0                 ## path kept planned ahead of each car, m
const THINK_M := 45.0               ## beyond this a driver looks at the road ahead every third tick
const PERSONAL := 0.25             ## spare room kept at each side, m
const COLOURS := 6                 ## paint jobs per kind, so meshes get reused
const RAIL := "rail_vehicle"       ## group of the other kinematic vehicles (see join_rail)

static var current: RoadTraffic    ## the street's traffic, for those vehicles

## One piece of a car's path: a stretch of lane, or the curve across a node.
class Seg:
	var pts := PackedVector3Array()
	var cum := PackedFloat32Array()
	var u0 := 0.0                 ## path distance where it starts
	var length := 0.0
	var turn := false
	var e := 0
	var dir := 1
	var lane := 0
	var d0 := 0.0                 ## lane: metres along the edge, in travel direction
	var d1 := 0.0
	var node := -1                ## lane: node it runs into; curve: node it crosses
	var vmax := 99.0              ## curve: speed it can be taken at

	func add(p: Vector3) -> void:
		if pts.is_empty():
			cum.append(0.0)
		else:
			var d := pts[pts.size() - 1].distance_to(p)
			if d < 0.01:
				return
			length += d
			cum.append(length)
		pts.append(p)

	func at(d: float) -> Vector3:
		var n := pts.size()
		if n == 1:
			return pts[0]
		var i := 0
		while i < n - 2 and cum[i + 1] < d:
			i += 1
		return pts[i].lerp(pts[i + 1], (d - cum[i]) / (cum[i + 1] - cum[i]))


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
	var size := Vector3(1.8, 1.5, 4.0)       ## of its box, kept here: asking the shape is slow
	var turning := false
	var path: Array[Seg] = []
	var u := 0.0                  ## distance travelled along the path
	var at := Vector3.ZERO        ## where the car is now
	var fwd := Vector3.FORWARD
	var side := 0.0               ## metres right of its path, to pass something
	var side_want := 0.0
	var holding: Seg              ## the junction curve it has been let onto
	var holding_node := -1
	var wait := 0.0               ## seconds spent waiting at a junction
	var asking: Seg               ## the junction curve it is waiting to be let onto
	var turn_only := false        ## refused only for the traffic crossing: could go
	var ghost := 0                ## ticks left untouchable after a teleport
	var gen := 0                  ## goes up when the slot becomes another car (Online)
	var parked := false           ## no free spot yet: hidden until one opens
	var stuck := 0.0
	var blocker: Car              ## the car it is queued behind
	var bumped: Car               ## the last one it nearly drove into
	var bumped_t := 0.0           ## seconds that still counts
	var ahead := {}               ## what _gap_ahead last said
	var think := 0                ## ticks left going by that
	var backing := 0.0            ## seconds left reversing out of a tangle
	var yielding := 0.0           ## then seconds left waiting for the other to go
	var no_reverse := 0.0         ## seconds left not trying that again: it didn't fit
	var jammed := 0.0             ## seconds since it last really moved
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

	func kind_name() -> String:
		var k := VehicleRoster.drive_kind(kind)
		if not ResourceLoader.exists("res://data/vehicles/%s.tres" % k):
			return "vehicle"
		return VehicleProfile.for_kind(k).label


var cars: Array[Car] = []
var focus := Vector3.ZERO
var view_dir := Vector3.ZERO      ## camera forward (flat); spawns avoid what's in front
var obstacles: Array = []         ## [{pos, vel, radius}] the player and parked vehicles
var limit := 9999                 ## Online shares the traffic between friends: only this many are mine
var share := 1.0                  ## part of the mix a slow computer keeps on the road
var month := 12
var allow_autos := true           ## old fixed mix only: the roster mix has its own rule
var hour := 18.5                  ## time of day for the roster mix (golden hour by default)
var drivers := true               ## people at the wheel, on the saddle, behind the carts
var backoffs := 0                 ## tangles reversed out of in view
var _rails: Array[Car] = []       ## stand-ins for the buses, jeeps and the rest
var _rail_of := {}                ## body -> its stand-in
var honked := 0                   ## horn events, for the HUD / audio
var sirens: Array = []            ## [{pos, fwd}] police with the siren on; traffic ahead pulls over
var _rng := RandomNumberGenerator.new()
var _map: MapData
var _by_body := {}
var _junctions := {}              ## node -> cars let onto it
var _retry := 0.0
var _next_parked := 0
var _made := 0                    ## cars in the mix, once setup is done
var _dead := {}                   ## Vector2i(edge, dir): one-way roads that lead nowhere


## n_cars + n_small slots of roster traffic (data/vehicles/roster.json):
## each slot picks an archetype for the district and hour where it spawns,
## so South Bombay fills with kaali-peelis and no autos, Girgaon with
## two-wheelers and handcarts, the mills with goods trucks. n_buses adds
## old-style random buses (the game uses the transit timetable instead).
## With use_roster off the old fixed car / taxi / bike / auto mix is used.
func setup(n_cars: int, n_buses: int, n_small: int, seed_value: int, start_focus: Vector3, use_roster := true) -> void:
	name = "Traffic"
	current = self
	_map = MapData.get_map()
	_rng.seed = seed_value
	focus = start_focus
	_find_dead_ends()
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
		c.variant = i % COLOURS
		c.roster = use_roster and kinds[i] != "bus"
		c.body = AnimatableBody3D.new()
		c.body.name = "traffic_%d" % i
		c.body.sync_to_physics = false   # so the pose can be read back at once
		c.body.collision_layer = 2
		c.body.collision_mask = 0
		c.shape_node = CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape_node.shape = c.shape
		c.body.add_child(c.shape_node)
		c.mesh = MeshInstance3D.new()
		c.body.add_child(c.mesh)
		add_child(c.body)
		_dress(c, c.kind)
		cars.append(c)
		_by_body[c.body] = c
		c.parked = true
		_spawn(c, 25.0, false)
	_made = cars.size()


## Puts a kind's mesh, collision box, cruising speed and driver on a slot.
func _dress(c: Car, kind: String) -> void:
	var same := kind == c.kind and c.mesh.mesh != null and (c.driver != null or not drivers)
	c.kind = kind
	var size := VehicleMeshes.size_of(kind)
	c.length = size.z
	c.size = size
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
	h.lighten_far()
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
	if (c.kind == "bus" or c.length > 7.0) and _map.e_rank[e] > 1:
		return false
	return _open_edge(e)


## One-way stretches with no way on: a car sent down one could only sit at the
## end while a queue built behind it, so none is.
func _find_dead_ends() -> void:
	_dead.clear()
	var open: Array[bool] = []
	for e in _map.edge_count():
		open.append(_open_edge(e))
	var changed := true
	while changed:
		changed = false
		for e in _map.edge_count():
			if not _map.e_oneway[e] or not open[e] or _dead.has(Vector2i(e, 1)):
				continue
			var way_on := false
			for o: Vector2i in _map.node_out[_map.e_b[e]]:
				if o.x != e and open[o.x] and not _dead.has(o):
					way_on = true
					break
			if not way_on:
				_dead[Vector2i(e, 1)] = true
				changed = true


func _open_edge(e: int) -> bool:
	if _map.e_rank[e] > 3:
		return false
	var mid := _map.edge_point(e, _map.edge_length(e) * 0.5)
	return _map.district_open(mid, month) and _map.is_land_at(mid)


## Puts a car on a free lane point between min_r and RADIUS from the focus,
## out of the camera's view where it can. With nowhere free it waits, hidden.
func _spawn(c: Car, min_r: float, hide := true) -> void:
	_leave_junction(c)
	c.gen += 1
	c.think = 0
	VehicleDamage.clean(c.mesh)
	if cars.size() == _made and cars.find(c) >= _most():
		_park(c, true)
		return
	var edges := _map.edges_in_rect(Rect2(focus.x - RADIUS, focus.z - RADIUS, RADIUS * 2.0, RADIUS * 2.0))
	for attempt in (40 if not edges.is_empty() else 0):
		var e: int = edges[_rng.randi() % edges.size()]
		if not _edge_ok(c, e):
			continue
		var L := _map.edge_length(e)
		if L < 12.0:
			continue
		var dir := 1 if _map.e_oneway[e] or _rng.randf() < 0.5 else -1
		if _dead.has(Vector2i(e, dir)):
			continue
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
		if d < min_r or d > RADIUS:
			continue
		if hide and view_dir != Vector3.ZERO:
			var to := (p - focus)
			to.y = 0.0
			if to.normalized().dot(view_dir) > 0.3 and d < 190.0:
				continue
		var length := VehicleMeshes.size_of(kind).z
		if not _clear_at(p, c, length):
			continue
		if kind != c.kind or c.mesh.mesh == null:
			_dress(c, kind)
		_place(c, e, dir, lane, s if dir > 0 else L - s)
		c.speed = c.max_speed * 0.6
		c.body.reset_physics_interpolation()
		if _gap_ahead(c, c.side).gap < 8.0:
			c.speed = 0.0
		return
	_park(c, true)


## Sets a slot down `d` metres along a lane (in its travel direction), at rest.
func _place(c: Car, e: int, dir: int, lane: int, d: float) -> void:
	_park(c, false)
	c.e = e
	c.dir = dir
	c.lane = lane
	c.s = d if dir > 0 else _map.edge_length(e) - d
	c.path.clear()
	c.path.append(_lane_seg(e, dir, lane, d))
	c.u = 0.0
	c.speed = 0.0
	# a kinematic body moved in one tick sweeps everything on the way, so it
	# is untouchable until it has landed
	c.ghost = 3
	c.body.collision_layer = 0
	c.turning = false
	c.stuck = 0.0
	c.blocker = null
	c.bumped = null
	c.bumped_t = 0.0
	c.backing = 0.0
	c.yielding = 0.0
	c.no_reverse = 0.0
	c.jammed = 0.0
	c.wait = 0.0
	c.asking = null
	c.hit_t = 0.0
	c.side = 0.0
	c.side_want = 0.0
	c.pull = 0.0
	c.shove = Vector3.ZERO
	c.knock = Vector3.ZERO
	_extend(c)
	_apply(c)


func _park(c: Car, on: bool) -> void:
	c.parked = on
	c.body.visible = not on
	c.shape_node.disabled = on
	if on:
		c.speed = 0.0


func _fwd(c: Car) -> Vector3:
	return c.fwd


## Room for a vehicle `length` long at p: nothing else close, moving or not.
func _clear_at(p: Vector3, self_car: Car, length: float) -> bool:
	for o in cars:
		if o != self_car and not o.parked and o.at.distance_to(p) < (o.length + length) * 0.5 + 5.0:
			return false
	for o in _rails:
		# (one standing exactly there is the wreck that is rejoining)
		if o.at.distance_to(p) > 0.5 and o.at.distance_to(p) < (o.length + length) * 0.5 + 5.0:
			return false
	for ob in obstacles:
		if ob.pos.distance_to(p) < ob.radius + length * 0.5 + 3.0:
			return false
	return true


## Puts the body where the car's path says it is.
func _apply(c: Car) -> void:
	var h := clampf(c.length * 0.35, 1.2, 2.0)
	var f := _path_at(c, c.u + h) - _path_at(c, c.u - h)
	f.y = 0.0
	if f.length_squared() < 0.0001:
		f = c.fwd
	f = f.normalized()
	var right := Vector3(-f.z, 0, f.x)
	c.at = _path_at(c, c.u) + right * (c.side - c.pull * 1.3) + c.shove
	c.fwd = f
	# nose a little into a swerve rather than sliding sideways
	var lean := clampf((c.side_want - c.side) * 0.15, -0.2, 0.2) if c.speed > 0.5 else 0.0
	c.body.global_transform = Transform3D(Basis.looking_at((f + right * lean).normalized(), Vector3.UP), c.at)


## The point `u` metres down a car's path (straight on past its ends).
func _path_at(c: Car, u: float) -> Vector3:
	var seg: Seg = c.path[0]
	for s2 in c.path:
		if u < s2.u0:
			break
		seg = s2
	var d := u - seg.u0
	var n := seg.pts.size()
	if n < 2:
		return seg.pts[0]
	if d < 0.0:
		return seg.pts[0] + (seg.pts[1] - seg.pts[0]).normalized() * d
	if d > seg.length:
		return seg.pts[n - 1] + (seg.pts[n - 1] - seg.pts[n - 2]).normalized() * (d - seg.length)
	return seg.at(d)


## Metres of lane before and after a node where the curve across it runs.
func _setback(node: int) -> float:
	return _map.node_radius(node) + SETBACK if _map.node_degree(node) > 1 else 0.5


## A stretch of lane from d0 metres (in travel direction) up to the next node,
## with its bends rounded off.
func _lane_seg(e: int, dir: int, lane: int, d0: float) -> Seg:
	var seg := Seg.new()
	seg.e = e
	seg.dir = dir
	seg.lane = lane
	seg.node = _map.e_b[e] if dir > 0 else _map.e_a[e]
	var L := _map.edge_length(e)
	seg.d0 = clampf(d0, 0.0, L)
	seg.d1 = maxf(L - _setback(seg.node), maxf(L * 0.55, seg.d0 + 0.5))
	# sample the lane and average it, which rounds the bends and irons out the
	# kinks where two short pieces of road meet
	var n := maxi(1, ceili((seg.d1 - seg.d0) / 1.5))
	var raw := PackedVector3Array()
	for i in n + 1:
		var d := lerpf(seg.d0, seg.d1, float(i) / n)
		raw.append(_map.lane_point(e, dir, lane, d if dir > 0 else L - d))
	var along := raw[n] - raw[0]
	for i in n + 1:
		var w := mini(3, mini(i, n - i))
		var p := Vector3.ZERO
		for k in range(i - w, i + w + 1):
			p += raw[k]
		p /= float(2 * w + 1)
		# never double back
		if seg.pts.is_empty() or i == n or (p - seg.pts[seg.pts.size() - 1]).dot(raw[mini(i + 1, n)] - raw[maxi(i - 1, 0)]) > 0.0:
			seg.add(p)
	if seg.pts.size() < 2:
		seg.add(raw[n] + along.normalized() * 0.1)
	return seg


func _curve_seg(p0: Vector3, f0: Vector3, p1: Vector3, f1: Vector3, h0: float, h1: float) -> Seg:
	var seg := Seg.new()
	seg.turn = true
	var c0 := p0 + f0 * h0
	var c1 := p1 - f1 * h1
	for k in 13:
		var t := k / 12.0
		var a := p0.lerp(c0, t).lerp(c0.lerp(c1, t), t)
		var b := c0.lerp(c1, t).lerp(c1.lerp(p1, t), t)
		seg.add(a.lerp(b, t))
	var bend := f0.angle_to(f1)
	if bend > 0.2:
		seg.vmax = clampf(sqrt(2.2 * seg.length / bend), 2.5, 7.0)
	return seg


func _append(c: Car, seg: Seg) -> void:
	var last: Seg = c.path[c.path.size() - 1]
	seg.u0 = last.u0 + last.length
	c.path.append(seg)


static func _end_dir(seg: Seg) -> Vector3:
	var n := seg.pts.size()
	return (seg.pts[n - 1] - seg.pts[n - 2]).normalized() if n > 1 else Vector3.FORWARD


static func _start_dir(seg: Seg) -> Vector3:
	return (seg.pts[1] - seg.pts[0]).normalized() if seg.pts.size() > 1 else Vector3.FORWARD


## Keeps the path planned well ahead of the car.
func _extend(c: Car) -> void:
	for guard in 8:
		var last: Seg = c.path[c.path.size() - 1]
		if last.u0 + last.length - c.u >= PLAN:
			return
		var choice := _pick_exit(c, last)
		if choice.x < 0:
			return
		var ne := choice.x
		var nd := choice.y
		var lane := 0 if kerb_kind(c.kind) else mini(last.lane, lanes_of(ne) - 1)
		var nl := _map.edge_length(ne)
		var next := _lane_seg(ne, nd, lane, minf(_setback(last.node), nl * 0.45))
		var p0 := last.pts[last.pts.size() - 1]
		var p1 := next.pts[0]
		var h := p0.distance_to(p1) * 0.38
		var curve := _curve_seg(p0, _end_dir(last), p1, _start_dir(next), h, h)
		curve.node = last.node
		curve.e = last.e
		curve.dir = last.dir
		curve.lane = last.lane
		_append(c, curve)
		_append(c, next)


## Picks the next edge at the end of a lane stretch: (edge, dir), or (-1, -1).
## Straight on and bigger roads are likelier; dead ends are left alone.
func _pick_exit(c: Car, from: Seg) -> Vector2i:
	var here := _end_dir(from)
	var options: Array = []
	var weights: Array[float] = []
	for o: Vector2i in _map.node_out[from.node]:
		if o.x == from.e or _dead.has(o) or not _edge_ok(c, o.x):
			continue
		var start_s := 0.0 if o.y > 0 else _map.edge_length(o.x)
		var f2: Vector2 = _map.edge_frame(o.x, start_s)[1] * float(o.y)
		var d := here.dot(Vector3(f2.x, 0, f2.y))
		var w := 1.0 + maxf(d, 0.0) * 2.5
		if d < -0.6:
			w = 0.01        # a hairpin only if there is nothing else
		w *= 1.6 if _map.e_rank[o.x] <= _map.e_rank[from.e] else 0.6
		var far_node := _map.e_b[o.x] if o.y > 0 else _map.e_a[o.x]
		if _map.node_degree(far_node) < 2:
			w *= 0.02       # a dead end
		options.append(o)
		weights.append(w)
	if options.is_empty():
		return Vector2i(-1, -1)
	var total := 0.0
	for w in weights:
		total += w
	var pick := _rng.randf() * total
	for i in options.size():
		pick -= weights[i]
		if pick <= 0.0:
			return options[i]
	return options[0]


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
	_read_rails(delta)
	var recycled := false      # one a frame: a new kind's mesh takes milliseconds
	for c in cars:
		if c.ghost > 0:
			c.ghost -= 1
			if c.ghost == 0:
				c.body.collision_layer = 2
		if c.parked:
			continue
		if c.at.distance_to(focus) <= RADIUS + 30.0:
			_drive(c, delta)
			if _most() < _made and cars.find(c) >= _most() and _unseen(c, 45.0):
				_spawn(c, SPAWN_MIN)       # somebody joined: fewer are mine now
		elif not recycled:
			recycled = true
			_spawn(c, SPAWN_MIN)
	_retry -= delta
	if _retry <= 0.0 and not recycled:
		for i in cars.size():
			_next_parked = (_next_parked + 1) % cars.size()
			if cars[_next_parked].parked:
				_spawn(cars[_next_parked], SPAWN_MIN)
				break
		_retry = 0.1


func _most() -> int:
	return limit if share >= 1.0 else mini(limit, ceili(_made * share))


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
		if c.kind == "bus" or c.parked or not c.body.visible or (VehicleRoster.has(c.kind) and not VehicleRoster.drivable(c.kind)):
			continue
		var d := c.at.distance_to(p)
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
		if not c.parked and c.at.distance_to(p) < r:
			_spawn(c, SPAWN_MIN)


## Vehicles standing inside each other within `r`: one of each pair goes back
## into the flow elsewhere. For cuts and loads.
func untangle(p: Vector3, r: float) -> void:
	for i in cars.size():
		var a := cars[i]
		if a.parked or a.at.distance_to(p) > r:
			continue
		for j in i:
			var b := cars[j]
			if b.parked:
				continue
			var rel := b.at - a.at
			if absf(rel.dot(a.fwd)) < (a.length + b.length) * 0.45 and absf(rel.cross(a.fwd).y) < 1.5:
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
			var from := c.at
			c.at += c.shove - was
			if _blocking(c, Transform2D(_flat(c.fwd), Vector2(-c.fwd.z, c.fwd.x), Vector2(from.x, from.z))):
				c.at = from
				c.shove = was
				c.knock = Vector3.ZERO
			c.body.global_position = c.at
		return
	c.shove = c.shove.move_toward(Vector3.ZERO, c.speed * 0.15 * delta)   # eases back into its lane
	_extend(c)
	var yielding := not sirens.is_empty() and _siren_behind(c, c.at, c.fwd)
	var was_pull := c.pull
	c.pull = move_toward(c.pull, 1.0 if yielding else 0.0, delta * 0.8)
	var target := c.max_speed
	if yielding:
		target = minf(target, 2.5)
	# slow for the curves and crossings coming up
	var stop := INF
	var front := c.u + c.length * 0.5
	for seg in c.path:
		if not seg.turn or seg.u0 + seg.length < c.u:
			continue
		var to := maxf(0.0, seg.u0 - c.u)
		var junction := _map.node_degree(seg.node) > 2 if seg.node >= 0 else false
		var vt := minf(seg.vmax, 7.0) if junction else seg.vmax
		target = minf(target, sqrt(vt * vt + 4.0 * to))
		if junction and seg != c.holding and c.holding == null:
			var line := seg.u0 - front     # the stop line, ahead of the bumper
			if line < 12.0 and line > -1.0:
				if _may_enter(c, seg):
					_enter(c, seg)
				else:
					stop = maxf(0.0, line) + 0.4
					c.wait += delta
					c.asking = seg
			elif line >= 12.0 and line < LOOK:
				stop = line + 0.4
		if to > LOOK:
			break
	var ahead := c.ahead
	if c.think > 0 and stop == INF and c.speed > 1.0 and absf(c.side - c.side_want) < 0.01:
		c.think -= 1
		ahead.gap = maxf(0.0, ahead.gap - (c.speed - ahead.speed) * delta)      # further off: as it was, moved on
	else:
		ahead = _gap_ahead(c, c.side_want)
		c.think = 2 if c.at.distance_squared_to(focus) > THINK_M * THINK_M else 0
	if c.holding == null or not c.turning:
		ahead = _steer_round(c, ahead, delta)
	c.ahead = ahead
	c.bumped_t -= delta
	# the path ahead can miss a car the bodywork still swings into
	c.blocker = ahead.car if ahead.car != null or c.bumped_t <= 0.0 else c.bumped
	var gap: float = ahead.gap
	var lead: float = ahead.speed
	if stop < gap:
		gap = stop
		lead = 0.0
	# Intelligent Driver Model: ease up behind, never run into
	var a_max := c.pull_away
	var v := c.speed
	var acc := a_max * (1.0 - pow(v / maxf(target, 0.5), 4.0)) if v < target else -minf(6.0, (v - target) * 3.0)
	if gap < INF:
		var want := 1.0 + maxf(0.0, v * 0.8 + v * (v - lead) / (2.0 * sqrt(a_max * 3.0)))
		acc = minf(acc, a_max * (1.0 - pow(want / maxf(gap, 0.3), 2.0)))
	c.speed = maxf(0.0, v + clampf(acc, -9.0, a_max) * delta)
	if gap < 0.5 and lead < 0.5:
		c.speed = 0.0
	var step := c.speed * delta
	if gap < INF:
		step = minf(step, maxf(0.0, gap - 0.3))
	var last: Seg = c.path[c.path.size() - 1]
	var room := last.u0 + last.length - c.u
	step = minf(step, maxf(0.0, room))
	if c.backing > 0.0:
		c.backing -= delta
		c.speed = 0.0
		step = -1.5 * delta
	elif c.yielding > 0.0:
		c.yielding -= delta
		c.speed = 0.0
		step = 0.0
	var side := move_toward(c.side, c.side_want, minf(1.6, c.speed * 0.3) * delta)
	var was_u := c.u
	var was_side := c.side
	var was := Transform2D(Vector2(c.fwd.x, c.fwd.z), Vector2(-c.fwd.z, c.fwd.x), Vector2(c.at.x, c.at.z))
	c.u += step
	c.side = side
	_apply(c)
	# the last word: never drive into a car it wasn't already touching
	var hit := _blocking(c, was)
	if hit:
		c.u = was_u
		c.side = was_side
		c.pull = was_pull
		if c.backing > 0.0:
			c.backing = 0.0       # its tail swings into something: let another try
			c.yielding = 0.0
			c.no_reverse = 8.0
		c.speed = 0.0
		c.blocker = hit
		c.bumped = hit
		c.bumped_t = 1.5
		_apply(c)
	_follow(c)
	if c.speed < 0.2:
		c.stuck += delta
	elif c.speed > minf(1.0, c.max_speed * 0.6):     # not just nudging and stopping
		c.stuck = 0.0
		if c.holding == null:
			c.wait = 0.0
	c.no_reverse -= delta
	c.jammed = 0.0 if c.speed > minf(1.0, c.max_speed * 0.6) else c.jammed + delta
	# whatever else fails, no jam lasts: out of sight first, then well away
	if (c.jammed > 20.0 and _unseen(c, 25.0)) or (c.jammed > 45.0 and c.at.distance_to(focus) > 35.0) \
			or (c.jammed > 40.0 and _unseen(c, 8.0)):
		_spawn(c, SPAWN_MIN)
		return
	if room < 0.3 and not c.turning and c.backing <= 0.0:
		# the end of the road: go round, or out of sight start somewhere else
		if c.at.distance_to(focus) > 120.0:
			_spawn(c, SPAWN_MIN)
		elif c.stuck > 2.0 or not _map.e_oneway[c.e]:
			_start_u_turn(c)
		return
	if c.stuck > 3.0:
		_untie(c)
	if c.stuck > 6.0:
		_leave_junction(c)     # whatever is wrong, don't hold the others up
	if c.stuck > 12.0:
		if _unseen(c, 45.0):
			_spawn(c, SPAWN_MIN)


## Cars each waiting on the next, round in a ring (crossed paths at a bend or a
## dead end), or up against a bus or jeep that can't move for them, would sit
## for ever. One goes back into the flow if it can unseen; else it reverses.
func _untie(c: Car) -> void:
	var b := c.blocker
	if b == null:
		return
	if not _rails.has(b):
		var ring: Array[Car] = [c]
		while b != null and b != c and ring.size() < 6:
			if b.parked or b.speed > 0.2:
				return       # it will move
			ring.append(b)
			b = b.blocker
		if b != c:
			return
		for o in ring:
			if o.backing > 0.0 or o.yielding > 0.0:
				return       # another of the ring is seeing to it
	if _unseen(c, 40.0):
		_spawn(c, SPAWN_MIN)
		return
	# reverse; if somebody is on our bumper, the tail of that queue goes first
	var o := c
	for n in 8:
		if o.no_reverse > 0.0:
			return
		var behind := _behind(o)
		if behind == null:
			backoffs += 1
			o.backing = 2.5
			o.yielding = 3.5
			o.stuck = 0.0
			_leave_junction(o)
			return
		if _rails.has(behind) or behind == c:
			return
		o = behind


## Who stops `c` reversing a couple of metres, or null.
func _behind(c: Car) -> Car:
	var p := c.at - c.fwd * 2.0
	var f := _flat(c.fwd)
	var was := Transform2D(f, Vector2.ZERO, Vector2(c.at.x, c.at.z))
	for list: Array[Car] in [cars, _rails]:
		for o in list:
			if o != c and not o.parked and _meets_more(Vector2(p.x, p.z), f, was, c.size, o):
				return o
	return null


## Whether a vehicle at `p` could vanish or appear without being seen to.
func unseen(p: Vector3, near: float) -> bool:
	var to := p - focus
	to.y = 0.0
	if to.length() > 120.0:
		return true
	return view_dir != Vector3.ZERO and to.length() > near and to.normalized().dot(view_dir) < -0.2


## Far away, or behind the camera and at least `near` metres off.
func _unseen(c: Car, near: float) -> bool:
	return unseen(c.at, near)


## Whoever `c` has just moved into, or further into, coming from pose `was`.
func _blocking(c: Car, was: Transform2D) -> Car:
	var at := Vector2(c.at.x, c.at.z)
	var f := _flat(c.fwd)
	var size := c.size
	for list: Array[Car] in [cars, _rails]:
		for o in list:
			# most are nowhere near: say so without a call each
			var reach := (o.length + size.z) * 0.5 + 1.5
			if absf(o.at.x - at.x) > reach or absf(o.at.z - at.y) > reach or o == c or o.parked:
				continue
			if _meets_more(at, f, was, size, o):
				return o
	return null


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z).normalized()


## Into o's box, and either newly or deeper: a pair already touching may part.
static func _meets_more(at: Vector2, f: Vector2, was: Transform2D, size: Vector3, o: Car) -> bool:
	var there := Vector2(o.at.x, o.at.z)
	if at.distance_squared_to(there) > pow((o.length + size.z) * 0.5 + 1.5, 2.0):
		return false
	if not boxes_meet(at, f, size, o, 0.0):
		return false
	return not boxes_meet(was.origin, was.x, size, o, 0.0) or at.distance_to(there) < was.origin.distance_to(there) - 0.001


## Whether a box of `size` at `at` facing `f` (on the ground) cuts into o's.
static func boxes_meet(at: Vector2, f: Vector2, size: Vector3, o: Car, margin: float) -> bool:
	var g := Vector2(o.fwd.x, o.fwd.z)
	var d := Vector2(o.at.x, o.at.z) - at
	var r := Vector2(-f.y, f.x)
	var q := Vector2(-g.y, g.x)
	for n: Vector2 in [f, r, g, q]:
		var mine := size.z * 0.5 * absf(n.dot(f)) + size.x * 0.5 * absf(n.dot(r))
		var theirs := o.size.z * 0.5 * absf(n.dot(g)) + o.size.x * 0.5 * absf(n.dot(q))
		if absf(d.dot(n)) > mine + theirs + margin:
			return false
	return true


## Keeps e / dir / lane / s / turning in step with the path, and drops what
## is behind.
func _follow(c: Car) -> void:
	while c.path.size() > 1 and c.u >= c.path[1].u0:
		var done: Seg = c.path[0]
		if done == c.holding and c.u - c.length * 0.5 < done.u0 + done.length:
			break
		c.path.pop_front()
	var seg: Seg = c.path[0]
	for s2 in c.path:
		if c.u < s2.u0:
			break
		seg = s2
	c.turning = seg.turn
	if not seg.turn:
		c.e = seg.e
		c.dir = seg.dir
		c.lane = seg.lane
		var d := lerpf(seg.d0, seg.d1, clampf((c.u - seg.u0) / maxf(seg.length, 0.01), 0.0, 1.0))
		c.s = d if seg.dir > 0 else _map.edge_length(seg.e) - d
	if c.holding and c.u - c.length * 0.5 > c.holding.u0 + c.holding.length:
		_leave_junction(c)


func _enter(c: Car, seg: Seg) -> void:
	c.holding = seg
	c.stuck = 0.0
	c.asking = null
	c.holding_node = seg.node
	c.wait = 0.0
	if not _junctions.has(seg.node):
		_junctions[seg.node] = []
	_junctions[seg.node].append(c)


func _leave_junction(c: Car) -> void:
	if c.holding == null:
		return
	_junctions.get(c.holding_node, []).erase(c)
	c.holding = null
	c.holding_node = -1


## Whether nobody let onto the node is crossing the way this curve goes, and
## there is room to get off it the other side.
func _may_enter(c: Car, seg: Seg) -> bool:
	c.turn_only = false
	var exit_p := seg.pts[seg.pts.size() - 1]
	for o in cars:
		if o != c and not o.parked and o.speed < 1.0 and o.at.distance_to(exit_p) < (o.length + c.length) * 0.5 + 1.0 \
				and o.fwd.dot(_end_dir(seg)) > 0.0:
			return false       # don't block the box
	# somebody stopped with a nose or a tail in the way we would sweep
	for o in cars:
		if o == c or o.parked or o.speed > 0.5 or o.at.distance_squared_to(exit_p) > 900.0 or o.fwd.dot(_end_dir(seg)) > 0.7:
			continue
		for i in range(1, seg.pts.size(), 2):
			var p := seg.pts[i]
			var f := p - seg.pts[i - 1]
			if boxes_meet(Vector2(p.x, p.z), Vector2(f.x, f.z).normalized(), c.size, o, 0.1):
				return false
	for o: Car in _junctions.get(seg.node, []):
		if o != c and o.holding and _cross(c, seg, o, o.holding):
			c.turn_only = true
			return false
	# whoever has waited longest goes first
	for o in cars:
		var other := o.asking
		if o != c and not o.parked and other and other.node == seg.node and o.turn_only \
				and o.wait > maxf(3.0, c.wait) and _cross(c, seg, o, other):
			c.turn_only = true
			return false
	return true


## Whether two cars' curves across a junction get in each other's way.
func _cross(a: Car, sa: Seg, b: Car, sb: Seg) -> bool:
	if sa.e == sb.e and sa.dir == sb.dir:
		return false           # following the car in front is the gap's job
	var room := (a.size.x + b.size.x) * 0.5 + 0.4
	for p in sa.pts:
		for q in sb.pts:
			if p.distance_squared_to(q) < room * room:
				return true
	return false


## The nearest thing in the car's way, `side` metres right of its path:
## {gap: from the front bumper, speed: its speed along our way, car}.
func _gap_ahead(c: Car, side: float) -> Dictionary:
	var out := {"gap": INF, "speed": 0.0, "car": null}
	var near: Array[Car] = []
	for list: Array[Car] in [cars, _rails]:
		for o in list:
			# anything level with us or behind never counts as ahead
			var rel := o.at - c.at
			if rel.dot(c.fwd) > 0.0 and o != c and not o.parked and rel.length_squared() < pow(LOOK + o.length, 2.0):
				near.append(o)
	var mine := c.size.x * 0.5
	var half := c.length * 0.5
	var near_obs: Array = []
	for ob in obstacles:
		if (ob.pos - c.at).dot(c.fwd) > 0.0 and ob.pos.distance_squared_to(c.at) < pow(LOOK + ob.radius + half, 2.0):
			near_obs.append(ob)
	if near.is_empty() and near_obs.is_empty():
		return out
	# no use looking closer than the first of them can be: the path is never
	# shorter than the straight line (5 m: lanes, swerves and knocks)
	var first := INF
	for o in near:
		first = minf(first, o.at.distance_to(c.at) - o.length * 0.5 - o.size.x)
	for ob in near_obs:
		first = minf(first, ob.pos.distance_to(c.at) - ob.radius)
	first -= half + mine + 5.0
	var d := 0.3
	while d < LOOK:
		if d < first:
			d += 1.0 if d < 8.0 else 1.5
			continue
		var u := c.u + half + d
		var p := _path_at(c, u)
		var f := _path_at(c, u + 0.5) - p
		f = f.normalized() if f.length_squared() > 0.0001 else c.fwd
		var blend := clampf((d + half) / 5.0, 0.0, 1.0)
		p += Vector3(-f.z, 0, f.x) * (lerpf(c.side, side, blend) - c.pull * 1.3)
		for o in near:
			var rel := p - o.at
			var along := rel.dot(o.fwd)
			var across := absf(rel.x * o.fwd.z - rel.z * o.fwd.x)
			# oncoming cars pass closer than we would sit beside one going our way
			var spare := -0.1 if o.fwd.dot(f) < -0.7 else PERSONAL
			if absf(along) < o.length * 0.5 + 0.2 and across < o.size.x * 0.5 + mine + spare:
				out.gap = d - 0.2
				out.speed = maxf(0.0, o.speed * o.fwd.dot(f))
				out.car = o
				return out
		for ob in near_obs:
			var rel: Vector3 = p - ob.pos
			rel.y = 0.0
			if rel.length() < ob.radius + mine:
				out.gap = d
				var vel: Vector3 = ob.get("vel", Vector3.ZERO)
				out.speed = maxf(0.0, vel.dot(f))
				return out
		d += 1.0 if d < 8.0 else 1.5
	return out


## Swings out round something slow or stopped when the road has room, and
## comes back when the way in is clear. Returns what is ahead either way.
func _steer_round(c: Car, ahead: Dictionary, _delta: float) -> Dictionary:
	if absf(c.side_want) > 0.01:
		if _beside_clear(c, 0.0):
			var back := _gap_ahead(c, 0.0)
			if back.gap > 16.0:
				c.side_want = 0.0
				return back
		return ahead
	var nimble := c.size.x < 1.2
	var slow: bool = ahead.speed < c.max_speed * (0.75 if nimble else 0.45)
	if ahead.gap > (12.0 if nimble else 9.0) or not slow or c.turning or c.kind == "bus":
		return ahead
	var round_it: bool = ahead.car != null and _rails.has(ahead.car) and c.stuck > 3.0   # it may never move
	# only go round a queue at a junction if we are small enough to filter
	var seg: Seg = c.path[0]
	var to_node := seg.u0 + seg.length - c.u
	if not nimble and not round_it and (to_node < 25.0 or (ahead.car == null and ahead.speed > 0.5)):
		return ahead
	var o: Car = ahead.car
	var need := (c.size.x + (o.size.x if o else 1.2)) * 0.5 + PERSONAL + 0.35
	var tries: Array[float] = [need]
	if nimble:
		tries.append(-need)
	for want in tries:
		if not _on_road(c, want) or not _beside_clear(c, want):
			continue
		var out := _gap_ahead(c, want)
		if out.gap > ahead.gap + 8.0:
			c.side_want = want
			return out
	return ahead


## Whether a car `side` metres right of its lane is still on its own road,
## and, past the middle of a two-way street, has nothing coming.
func _on_road(c: Car, side: float) -> bool:
	var w: float = _map.e_w[c.e]
	var oneway := _map.e_oneway[c.e]
	var lw := (w if oneway else w * 0.5) / float(lanes_of(c.e))
	var from_left := lw * (mini(c.lane, lanes_of(c.e) - 1) + 0.5) + side
	var half := c.size.x * 0.5
	if from_left - half < 0.1 or from_left + half > w - 0.1:
		return false
	if oneway or from_left + half <= w * 0.5:
		return true
	for o in cars:
		if o != c and not o.parked and o.fwd.dot(c.fwd) < -0.5:
			var rel := o.at - c.at
			if rel.dot(c.fwd) > 0.0 and rel.dot(c.fwd) < 45.0 and absf(rel.cross(c.fwd).y) < w:
				return false
	return true


## Nothing alongside where the car would be at `side`.
func _beside_clear(c: Car, side: float) -> bool:
	var right := Vector3(-c.fwd.z, 0, c.fwd.x)
	var p := c.at + right * (side - c.side)
	for o in cars + _rails:
		if o == c or o.parked:
			continue
		var rel := o.at - p
		if absf(rel.dot(c.fwd)) < (c.length + o.length) * 0.5 + 0.8 \
				and absf(rel.dot(right)) < (c.size.x + o.size.x) * 0.5 + 0.15:
			return false
	return true


## Loops round onto the other side of the same road, at a dead end in view.
func _start_u_turn(c: Car) -> void:
	_leave_junction(c)
	var f := c.fwd
	var L := _map.edge_length(c.e)
	var d := clampf(c.s if c.dir > 0 else L - c.s, 0.0, L)
	var back := _lane_seg(c.e, -c.dir, c.lane, L - d)
	var h := maxf(4.0, c.length * 1.2)
	var curve := _curve_seg(c.at - c.shove, f, back.pts[0], _start_dir(back), h, h)
	curve.vmax = 2.5
	curve.e = c.e
	curve.dir = c.dir
	curve.lane = c.lane
	curve.u0 = c.u
	c.path.clear()
	c.path.append(curve)
	_append(c, back)
	c.speed = minf(c.speed, 2.5)
	c.side = 0.0
	c.side_want = 0.0
	c.pull = 0.0
	c.turning = true


## The traffic slot that owns `body`, or null.
func car_of(body: Node) -> Car:
	return _by_body.get(body)


## A lightly damaged car drives off again: a hidden or far-off slot takes it
## over at `xf`, if that is close to a lane, facing along it, with room.
## The leftover offset eases out like a knock. Returns null if it can't.
func rejoin(kind: String, variant: int, xf: Transform3D) -> Car:
	var p := Vector3(xf.origin.x, 0.0, xf.origin.z)
	var f := -xf.basis.z
	f.y = 0.0
	f = f.normalized()
	var slot: Car = null
	for c in cars:
		if c.kind != "bus" and (c.parked or (c.at.distance_to(focus) > 150.0 and (slot == null or not slot.parked))):
			slot = c
	var road := _map.nearest_road(p, 14.0)
	if slot == null or road.is_empty():
		return null
	var e: int = road.e
	var dir := 1 if f.dot(road.dir) > 0.0 else -1
	if _map.e_oneway[e] and dir < 0:
		return null
	var L := _map.edge_length(e)
	var lane := -1
	var best := 1.2
	for l in lanes_of(e):
		var d := p.distance_to(_map.lane_point(e, dir, l, road.s))
		if d < best:
			best = d
			lane = l
	var length := VehicleMeshes.size_of(kind).z
	if lane < 0 or (f.dot(road.dir * dir)) < cos(deg_to_rad(20.0)) or not _clear_at(p, slot, length - 8.0):
		return null
	_leave_junction(slot)
	slot.gen += 1
	VehicleDamage.clean(slot.mesh)
	slot.variant = variant
	slot.mesh.mesh = null
	_dress(slot, kind)
	_place(slot, e, dir, lane, road.s if dir > 0 else L - road.s)
	slot.speed = 0.0
	slot.shove = p - slot.at
	_apply(slot)
	return slot


# ---- the other vehicles on rails: buses, police and goon jeeps, the getaway car
# and the hailed ride. Traffic treats them as solid and they it.

## `body` (a box `size`, origin on the road) is solid to the street from now on.
static func join_rail(body: Node3D, size: Vector3) -> void:
	body.add_to_group(RAIL)
	body.set_meta("rail_size", size)


## Whether `body` may move to `to` without driving into another vehicle.
static func may_move(body: Node3D, to: Transform3D) -> bool:
	if current == null or not is_instance_valid(current) or not current.is_inside_tree() or not body.is_inside_tree():
		return true
	return current._may_move(body, to)


func _may_move(body: Node3D, to: Transform3D) -> bool:
	var size: Vector3 = body.get_meta("rail_size")
	var from := body.global_transform
	var f := _flat(-to.basis.z)
	var was := Transform2D(_flat(-from.basis.z), Vector2.ZERO, Vector2(from.origin.x, from.origin.z))
	var at := Vector2(to.origin.x, to.origin.z)
	for o in cars:
		var reach := (o.length + size.z) * 0.5 + 1.5
		if absf(o.at.x - at.x) > reach or absf(o.at.z - at.y) > reach or o.parked:
			continue
		if _meets_more(at, f, was, size, o):
			return false
	for other: Node3D in get_tree().get_nodes_in_group(RAIL):
		if other == body or not other.is_visible_in_tree():
			continue
		var there := other.global_position
		var reach := ((other.get_meta("rail_size") as Vector3).z + size.z) * 0.5 + 1.5
		if absf(there.x - at.x) > reach or absf(there.z - at.y) > reach:
			continue
		if _meets_more(at, f, was, size, _stand_in(other)):
			return false
	return true


func _stand_in(body: Node3D) -> Car:
	var o: Car = _rail_of.get(body)
	if o == null:
		o = Car.new()
		o.kind = "rail"
		o.shape = BoxShape3D.new()
		o.size = body.get_meta("rail_size")
		o.shape.size = o.size
		o.length = o.size.z
		o.at = body.global_position
		_rail_of[body] = o
	var was := o.at
	var xf := body.global_transform
	o.at = Vector3(xf.origin.x, 0.0, xf.origin.z)
	o.fwd = Vector3(-xf.basis.z.x, 0.0, -xf.basis.z.z).normalized()
	o.speed = minf(was.distance_to(o.at) * Engine.physics_ticks_per_second, 30.0)
	return o


func _read_rails(_delta: float) -> void:
	_rails.clear()
	for body: Node3D in get_tree().get_nodes_in_group(RAIL):
		if body.is_visible_in_tree():
			_rails.append(_stand_in(body))
	if _rail_of.size() > _rails.size() + 8:
		for body in _rail_of.keys():
			if not is_instance_valid(body):
				_rail_of.erase(body)
