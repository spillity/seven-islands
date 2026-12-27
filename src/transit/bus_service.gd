class_name BusService
extends Node3D
## SBT (Saat Bet Transport) buses on their routes. Each bus follows its
## route's kerb-lane loop (TransitNet.Route), keeps its distance from traffic,
## other buses, the player and parked vehicles, pulls in at every stop on the
## way, opens its door, lets people off and on, and lays over at both ends.
##
## All buses are simulated all the time, those out of sight only every FAR_EVERY
## frames; only those near the player have a visible body, which is kinematic
## so it shoves whatever it hits like the traffic does.

signal arrived(bus: Bus, stop_i: int)     ## stopped at a stop, door open
signal departing(bus: Bus, stop_i: int)

const SPACING := 850.0          ## metres of loop per bus
const VMAX := 9.5
const NEAR := 420.0
const FAR_EVERY := 10         ## frames between looks at a bus out of sight
const HAZY := 200.0           ## m, past this one in the haze moves every third frame
const DWELL := 9.0
const LAYOVER := 28.0
const DOOR := Vector3(-1.3, 0.0, -3.6)    ## local door point (left side, front); bus faces -Z
const STUCK_UNSEEN := 8.0       ## seconds held up by vehicles before it goes on, out of view
const STUCK_SEEN := 20.0        ## and in view: a pop is better than a depot locked solid

class Bus:
	var id := 0
	var route: TransitNet.Route
	var s := 0.0
	var speed := 0.0
	var next_k := 0               ## index into route.stops of the next stop
	var dwell := 0.0
	var at_stop := -1             ## stop index while stopped there
	var body: AnimatableBody3D
	var board: Label3D
	var near := false
	var xf := Transform3D()
	var hold := 0.0               ## extra dwell asked for (someone running for it)
	var owed := 0.0               ## seconds not driven yet, while out of sight
	var skip_stops := false       ## Adi asked to fast-forward
	var stuck := 0.0              ## seconds held up by other vehicles

var net: TransitNet
var traffic: RoadTraffic
var buses: Array[Bus] = []
var focus := Vector3.ZERO
var month := 12
var _tick := 0
var _rng := RandomNumberGenerator.new()
var _font: Font
var _map: MapData


func setup(road_traffic: RoadTraffic, seed_value := 31, running := true) -> void:
	name = "Buses"
	net = TransitNet.get_net()
	traffic = road_traffic
	_map = MapData.get_map()
	_rng.seed = seed_value
	_font = UiFonts.main()
	var id := 0
	for rt in net.routes:
		if not running:
			break
		var n := maxi(2, int(rt.length / SPACING))
		for i in n:
			var b := Bus.new()
			b.id = id
			b.route = rt
			b.s = rt.length * float(i) / n + _rng.randf_range(0.0, 60.0)
			b.next_k = _next_stop_k(rt, b.s)
			b.speed = VMAX * 0.6
			_make_body(b)
			buses.append(b)
			id += 1


func _make_body(b: Bus) -> void:
	var body := AnimatableBody3D.new()
	body.name = "SBT_%s_%d" % [b.route.number, b.id]
	body.sync_to_physics = false
	body.collision_layer = 2
	body.collision_mask = 0
	var size := VehicleMeshes.size_of("bus")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	RoadTraffic.join_rail(body, size)
	var mi := MeshInstance3D.new()
	mi.mesh = VehicleMeshes.get_mesh("bus", b.id)
	body.add_child(mi)
	# the painted boards are blank: the route writes its own on them
	b.board = _board_label(body, Vector3(0, 2.45, -5.30), PI, 26)
	_board_label(body, Vector3(0, 3.25, 5.30), 0.0, 38).text = b.route.number
	for s: float in [-1.0, 1.0]:
		var side := _board_label(body, Vector3(s * 1.266, 1.75, -2.0 * s), s * PI * 0.5, 30)
		side.name = "SideNumber" if s < 0.0 else "SideNumberOff"
		side.text = b.route.number
	var eye := Node3D.new()
	eye.name = "RideCam"            # the ride camera hangs back from here
	eye.position = Vector3(0, 0.6, size.z * 0.5)
	body.add_child(eye)
	add_child(body)
	body.visible = false
	body.global_position = Vector3(0, -300, 0)
	b.body = body
	_update_board(b)


func _board_label(body: Node3D, at: Vector3, yaw: float, size: int) -> Label3D:
	var l := Label3D.new()
	l.font = _font
	l.font_size = size
	l.pixel_size = 0.006
	l.modulate = Color(0.08, 0.06, 0.05)
	l.outline_size = 0
	l.double_sided = false
	l.visibility_range_end = 80.0
	l.position = at
	l.rotation = Vector3(0, yaw, 0)
	body.add_child(l)
	return l


func _update_board(b: Bus) -> void:
	var to := b.route.heading_to(b.s)
	b.board.text = "%s  %s" % [b.route.number, to.to_upper()]
	# a long name is written smaller, to stay on the board
	var wide := _font.get_string_size(b.board.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.board.font_size).x
	b.board.pixel_size = minf(0.006, 1.6 / maxf(wide, 1.0))


static func _next_stop_k(rt: TransitNet.Route, s: float) -> int:
	for k in rt.stops.size():
		if float(rt.stops[k][1]) > s + 1.0:
			return k
	return 0


## Loop distance from s forward to stop k.
static func ahead(rt: TransitNet.Route, s: float, k: int) -> float:
	return fposmod(float(rt.stops[k][1]) - s, rt.length)


func transform_at(b: Bus) -> Transform3D:
	var fr := b.route.frame(b.s)
	var p: Vector2 = fr[0]
	# face along a short chord so turns look smooth
	var q: Vector2 = b.route.frame(b.s + 4.0)[0]
	var r: Vector2 = b.route.frame(b.s - 4.0)[0]
	var f := q - r
	if f.length_squared() < 0.0001:
		f = fr[1]
	f = f.normalized()
	return Transform3D(Basis.looking_at(Vector3(f.x, 0, f.y), Vector3.UP), Vector3(p.x, 0, p.y))


func door_point(b: Bus) -> Vector3:
	return b.xf * DOOR + Vector3(0, MapData.KERB_H, 0)


func update(delta: float, new_focus: Vector3) -> void:
	var jumped := focus.distance_squared_to(new_focus) > 1600.0
	focus = new_focus
	_tick += 1
	for b in buses:
		b.owed += delta
		var every := 1
		if not b.near:
			every = FAR_EVERY
		elif b.xf.origin.distance_squared_to(focus) > HAZY * HAZY:
			every = 3
		if not jumped and (_tick + b.id) % every != 0:
			continue
		var dt := b.owed
		b.owed = 0.0
		var p := b.route.point(b.s)
		var d := Vector2(p.x - focus.x, p.z - focus.z).length()
		var was := b.near
		b.near = d < NEAR and _map.district_open(p, month)
		_drive(b, dt)
		if b.near:
			b.xf = transform_at(b)
			b.body.global_transform = b.xf
			if not was:
				b.body.visible = true
				b.body.reset_physics_interpolation()
				_update_board(b)
		elif was:
			b.body.visible = false
			b.body.global_position = Vector3(0, -300, 0)


func _drive(b: Bus, delta: float) -> void:
	var rt := b.route
	if b.dwell > 0.0:
		b.dwell -= delta
		b.speed = 0.0
		if b.dwell <= 0.0:
			if b.hold > 0.0:
				b.dwell = b.hold
				b.hold = 0.0
				return
			var left := b.at_stop
			b.at_stop = -1
			b.next_k = (b.next_k + 1) % rt.stops.size()
			if b.near:
				departing.emit(b, left)
				_update_board(b)
		return
	var to_stop := ahead(rt, b.s, b.next_k)
	var target := VMAX
	# slow for bends: compare the heading now and 14 m on
	var f0: Vector2 = rt.frame(b.s)[1]
	var f1: Vector2 = rt.frame(b.s + 14.0)[1]
	var bend := absf(f0.angle_to(f1))
	if bend > 0.35:
		target = minf(target, lerpf(7.0, 3.5, clampf((bend - 0.35) / 0.9, 0.0, 1.0)))
	# brake for the stop
	target = minf(target, maxf(1.2, sqrt(maxf(0.0, to_stop - 0.5) * 2.0 * 1.4)))
	if b.near:
		var gap := _gap_ahead(b)
		if gap < INF:
			target = minf(target, maxf(0.0, (gap - 3.0) * 0.8))
	var acc := 1.4 if target > b.speed else 3.5
	b.speed = move_toward(b.speed, target, acc * delta)
	var step := b.speed * delta
	if to_stop <= step + 0.05 or to_stop < 0.6:
		b.s = fposmod(b.s + to_stop, rt.length)
		b.speed = 0.0
		var stop_i := int(rt.stops[b.next_k][0])
		b.at_stop = stop_i
		var term := b.next_k == 0 or absf(float(rt.stops[b.next_k][1]) - rt.turn_s) < 80.0
		b.dwell = LAYOVER if term else DWELL + _rng.randf_range(-2.0, 4.0)
		if b.skip_stops:
			b.dwell = 0.6
		if b.near:
			arrived.emit(b, stop_i)
		return
	if b.near and step > 0.0 and not _may_advance(b, step):
		b.speed = 0.0
		_held_up(b, delta)
		return
	b.s = fposmod(b.s + step, rt.length)
	if b.speed > 1.0:
		b.stuck = 0.0
	elif b.near and target < 0.1:
		_held_up(b, delta)


## Two buses turning across each other each wait for the other for ever, and
## the whole depot queues behind them. One that has been held too long by
## vehicles (never by Adi or his ride) goes on to the next clear bit of road.
func _held_up(b: Bus, delta: float) -> void:
	if _adi_in_way(b):
		b.stuck = 0.0
		return
	b.stuck += delta
	var seen := not traffic.unseen(b.xf.origin, 25.0)
	if b.stuck > (STUCK_SEEN if seen else STUCK_UNSEEN):
		_go_on(b)


func _adi_in_way(b: Bus) -> bool:
	var pos := b.xf.origin
	var fwd := -b.xf.basis.z
	for ob in traffic.obstacles:
		if ob.get("transit", false):
			continue
		var rel: Vector3 = ob.pos - pos
		if rel.dot(fwd) > 0.0 and rel.dot(fwd) < 12.0 and absf(rel.cross(fwd).y) < 1.5 + float(ob.radius):
			return true
	return false


func _go_on(b: Bus) -> void:
	var rt := b.route
	var was := b.s
	for k in range(3, 41):
		b.s = fposmod(was + k * 5.0, rt.length)
		var xf := transform_at(b)
		if not _spot_clear(b, xf):
			continue
		b.xf = xf
		b.body.global_transform = xf
		b.body.reset_physics_interpolation()
		b.next_k = _next_stop_k(rt, b.s)
		b.stuck = 0.0
		b.speed = 0.0
		return
	b.s = was
	b.stuck = 0.0      # nowhere free yet: ask again in a while


## Room for a whole bus at `xf`: no vehicle, bus or person of interest there.
func _spot_clear(b: Bus, xf: Transform3D) -> bool:
	var p := xf.origin
	var f := Vector2(-xf.basis.z.x, -xf.basis.z.z).normalized()
	var at := Vector2(p.x, p.z)
	var size := VehicleMeshes.size_of("bus")
	for o in traffic.cars:
		if not o.parked and RoadTraffic.boxes_meet(at, f, size, o, 0.5):
			return false
	for o in buses:
		if o != b and o.near and o.xf.origin.distance_to(p) < size.z + 1.0:
			return false
	for ob in traffic.obstacles:
		if not ob.get("transit", false) and ob.pos.distance_to(p) < float(ob.radius) + size.z * 0.5 + 2.0:
			return false
	return true


## Whether `step` metres further on is clear of other vehicles.
func _may_advance(b: Bus, step: float) -> bool:
	var s := b.s
	b.s = fposmod(s + step, b.route.length)
	var to := transform_at(b)
	b.s = s
	return RoadTraffic.may_move(b.body, to)


func _gap_ahead(b: Bus) -> float:
	var pos := b.xf.origin
	var fwd := -b.xf.basis.z
	var half := 5.25
	var best := INF
	for c in traffic.cars:
		if c.parked:
			continue       # hidden, waiting for a place
		var rel := c.body.global_position - pos
		var ahead_d := rel.dot(fwd)
		if ahead_d <= 0.0 or ahead_d > 30.0 or absf(rel.cross(fwd).y) > 2.0:
			continue
		best = minf(best, ahead_d - half - c.length * 0.5)
	for o in buses:
		if o == b or not o.near:
			continue
		var rel := o.xf.origin - pos
		var ahead_d := rel.dot(fwd)
		if ahead_d <= 0.0 or ahead_d > 30.0 or absf(rel.cross(fwd).y) > 2.0:
			continue
		best = minf(best, ahead_d - half * 2.0)
	for ob in traffic.obstacles:
		if ob.get("transit", false):
			continue
		var rel: Vector3 = ob.pos - pos
		var ahead_d := rel.dot(fwd)
		if ahead_d <= 0.0 or ahead_d > 30.0 or absf(rel.cross(fwd).y) > 1.5 + float(ob.radius):
			continue
		best = minf(best, ahead_d - half - float(ob.radius))
	return best


## Near buses as obstacles for road traffic (cars queue behind a bus at a stop).
func add_obstacles(out: Array) -> void:
	for b in buses:
		if not b.near:
			continue
		var c := b.xf.origin
		var fwd := -b.xf.basis.z
		# three discs along the bus so the whole length blocks
		for z: float in [-3.6, 0.0, 3.6]:
			out.append({"pos": c + fwd * z, "vel": fwd * b.speed, "radius": 1.6, "transit": true})


## A bus of `rt` standing at stop_i with its door open, or null.
func bus_at(stop_i: int) -> Bus:
	for b in buses:
		if b.at_stop == stop_i and b.dwell > 1.0:
			return b
	return null


## Seconds until the next bus of route rt reaches stop k (route.stops index), roughly.
func eta(rt: TransitNet.Route, k: int) -> float:
	var best := INF
	for b in buses:
		if b.route != rt:
			continue
		var d := ahead(rt, b.s, k)
		var stops_between := 0
		var kk := b.next_k
		while kk != k and stops_between < rt.stops.size():
			stops_between += 1
			kk = (kk + 1) % rt.stops.size()
		best = minf(best, d / (VMAX * 0.7) + stops_between * DWELL + maxf(b.dwell, 0.0))
	return best


## Fast-forward: puts the bus just short of stop k and lets it roll in.
func jump_to(b: Bus, k: int) -> void:
	b.dwell = 0.0
	b.at_stop = -1
	b.next_k = k
	b.s = fposmod(float(b.route.stops[k][1]) - 18.0, b.route.length)
	b.speed = 4.0
	b.xf = transform_at(b)
	b.body.global_transform = b.xf
	b.body.reset_physics_interpolation()
	_update_board(b)
