class_name TransitPeople
extends Node3D
## People at bus stops and on station platforms near the player: they wait
## (standing with their own idle habit, a few sitting on the bench), walk to
## the bus door or the nearest train doorway when one pulls in and get on,
## and others get off and walk away. Waiting crowds refill from the street
## or the station stairs. Animated Humanoids from one pool, so it only costs
## anything where the player can see it.

const POOL := 72
const STOP_R := 95.0
const PLATFORM_R := 170.0
const WALK := 1.35
const HURRY := 2.4

class Person:
	var h: Humanoid
	var site := ""                ## "stop:12" or "plat:sea:girgaon_halt:1"
	var mode := "idle"            ## idle, wait, to_board, leave, arrive
	var target := Vector3.ZERO
	var t := 0.0
	var sitting := false

var net: TransitNet
var buses: BusService
var trains: TrainService
var people: Array[Person] = []
var focus := Vector3.ZERO
var _sites := {}                  ## site -> {target, spawn_t, kind, ...}
var _rng := RandomNumberGenerator.new()
var _scan_t := 0.0


func setup(bus_service: BusService, train_service: TrainService) -> void:
	name = "TransitPeople"
	net = TransitNet.get_net()
	buses = bus_service
	trains = train_service
	_rng.seed = 4242
	buses.arrived.connect(_on_bus_arrived)


func _person() -> Person:
	for p in people:
		if p.mode == "idle":
			return p
	if people.size() >= POOL:
		return null
	var p := Person.new()
	p.h = Humanoid.create(_rng.randi() % Humanoid.VARIANTS)
	p.h.lighten_far()
	p.h.name = "Commuter_%d" % people.size()
	add_child(p.h)
	p.h.visible = false
	people.append(p)
	return p


func _free(p: Person) -> void:
	p.mode = "idle"
	p.site = ""
	p.h.visible = false
	p.h.set_state("loco")
	p.sitting = false


## Somebody knocked this one down: he waits here no more.
func leave_for_good(h: Humanoid) -> void:
	for p in people:
		if p.h == h:
			_free(p)


func _count(site: String) -> int:
	var n := 0
	for p in people:
		if p.site == site and (p.mode == "wait" or p.mode == "arrive"):
			n += 1
	return n


# ------------------------------------------------------------------ sites

func _stop_frame(i: int) -> Array:
	var st: Dictionary = net.stops[i]
	var face: Vector3 = st.face
	return [st.pos as Vector3, face, Vector3.UP.cross(face).normalized()]


## A waiting spot at a site, and whether it is a seat.
func _wait_spot(site: String) -> Array:
	var parts := site.split(":")
	if parts[0] == "stop":
		var fr := _stop_frame(int(parts[1]))
		var p: Vector3 = fr[0]
		var face: Vector3 = fr[1]
		var along: Vector3 = fr[2]
		if _rng.randf() < 0.35:
			return [p - face * 0.6 + along * _rng.randf_range(-1.4, 1.4), true]
		return [p + face * _rng.randf_range(-0.1, 0.9) + along * _rng.randf_range(-4.5, 4.5), false]
	var l := net.line(parts[1])
	var st := l.station(parts[2])
	var side := float(parts[3])
	var s := float(st.s) + _rng.randf_range(-80.0, 80.0)
	var fr := TransitWorld.line_frame(l, s)
	var lat := _rng.randf_range(TransitNet.PLATFORM_EDGE + 1.2, maxf(TransitNet.PLATFORM_EDGE + 1.3, TransitWorld.platform_edge(l, st, s, side) - 1.4))
	return [fr[0] + fr[2] * side * lat + Vector3(0, TransitWorld.PLAT_Y, 0), false]


## Where people come from to reach a site (the street, the station stairs).
func _entry(site: String) -> Vector3:
	var parts := site.split(":")
	if parts[0] == "stop":
		var fr := _stop_frame(int(parts[1]))
		return fr[0] + fr[2] * (16.0 if _rng.randf() < 0.5 else -16.0)
	var l := net.line(parts[1])
	var st := l.station(parts[2])
	var side := float(parts[3])
	var s := TransitWorld.stairs(l, st, side).x
	var fr := TransitWorld.line_frame(l, s)
	return fr[0] + fr[2] * side * (TransitWorld.platform_edge(l, st, s, side) - 1.0) + Vector3(0, TransitWorld.PLAT_Y, 0)


func _target_count(site: String) -> int:
	var h := absi(hash(site))
	if site.begins_with("stop:"):
		return 2 + h % 5
	return 12 + h % 12


func _scan() -> void:
	var want := {}
	for i in net.stops.size():
		var p: Vector3 = net.stops[i].pos
		if Vector2(p.x - focus.x, p.z - focus.z).length() < STOP_R and MapData.get_map().district_open(p, buses.month):
			want["stop:%d" % i] = true
	for l in net.lines:
		for st in l.stations:
			if st.has("shared") and st.shared != l.id:
				continue
			var c := l.point(float(st.s))
			if Vector2(c.x - focus.x, c.z - focus.z).length() < PLATFORM_R and MapData.get_map().district_open(c, trains.month):
				want["plat:%s:%s:1" % [l.id, st.id]] = true
				want["plat:%s:%s:-1" % [l.id, st.id]] = true
	for site in _sites.keys():
		if not want.has(site):
			_sites.erase(site)
			for p in people:
				if p.site == site:
					_free(p)
	for site in want:
		if not _sites.has(site):
			_sites[site] = {"spawn_t": 0.0}
			# a site that comes into range is already busy: place them waiting
			for n in _target_count(site):
				_spawn_waiting(site)


func _spawn_waiting(site: String) -> void:
	var p := _person()
	if p == null:
		return
	var spot := _wait_spot(site)
	p.site = site
	p.mode = "wait"
	p.h.visible = true
	p.sitting = spot[1]
	p.h.global_position = spot[0] + (Vector3(0, 0.47 - p.h.seat_height(), 0) if p.sitting else Vector3.ZERO)
	p.target = spot[0]
	p.h.set_state("sit" if p.sitting else "loco")
	p.h.set_speed(0.0)
	var face := _site_face(site)
	if face != Vector3.ZERO:
		p.h.look_at(p.h.global_position + face.rotated(Vector3.UP, _rng.randf_range(-0.8, 0.8)), Vector3.UP)
	p.t = _rng.randf_range(0.0, 10.0)


func _site_face(site: String) -> Vector3:
	var parts := site.split(":")
	if parts[0] == "stop":
		return _stop_frame(int(parts[1]))[1]
	var l := net.line(parts[1])
	var st := l.station(parts[2])
	var fr := TransitWorld.line_frame(l, float(st.s))
	return -(fr[2] as Vector3) * float(parts[3])


func _spawn_arriving(site: String) -> void:
	var p := _person()
	if p == null:
		return
	var spot := _wait_spot(site)
	p.site = site
	p.mode = "arrive"
	p.h.visible = true
	p.h.global_position = _entry(site)
	p.target = spot[0]
	p.sitting = false
	p.h.set_state("loco")


# ------------------------------------------------------------------ events

func _on_bus_arrived(b: BusService.Bus, stop_i: int) -> void:
	var site := "stop:%d" % stop_i
	if not _sites.has(site):
		return
	var door := buses.door_point(b)
	var fr := _stop_frame(stop_i)
	# some get off
	for n in _rng.randi_range(0, 3):
		var p := _person()
		if p == null:
			break
		p.site = site
		p.mode = "leave"
		p.h.visible = true
		p.h.set_state("loco")
		p.h.global_position = door + fr[2] * _rng.randf_range(-0.3, 0.3)
		p.target = fr[0] + fr[1] * -0.5 + fr[2] * _rng.randf_range(-20.0, 20.0)
		p.t = n * 0.9
	# most of those waiting get on
	for p in people:
		if p.site == site and p.mode == "wait" and _rng.randf() < 0.75:
			p.mode = "to_board"
			p.target = door
			p.t = _rng.randf_range(0.0, 1.5)
			if p.sitting:
				p.sitting = false
				p.h.set_state("loco")


## A train is standing at a platform side: send people to its doorways, and
## let some off. Called by Transit when a train starts its dwell near Adi.
func train_dwell(li: int, k: int, station: String, side: int) -> void:
	var l := trains.profiles[li].line
	var site := "plat:%s:%s:%d" % [l.id, station, side]
	var st := l.station(station)
	if st.get("shared", l.id) != l.id:
		site = "plat:%s:%s:%d" % [st.shared, station, side]
	if not _sites.has(site):
		return
	var tr := trains.train_body(li, k)
	if tr == null:
		return
	var doors: Array[Vector3] = []
	for car in tr.cars:
		var xf := car.global_transform
		for dz: float in TransitMeshes.DOORS:
			var local := Vector3(float(side) * 0.0, 0, dz)
			var w := xf * local
			# the doorway on the platform side
			var fr := TransitWorld.line_frame(l, TransitNet.poly_project(l.pts, l.cum, Vector2(w.x, w.z)).x)
			doors.append(w + (fr[2] as Vector3) * float(side) * (TransitMeshes.CAR_W * 0.5 + 0.35) + Vector3(0, TransitWorld.PLAT_Y - TransitWorld.RAIL_Y, 0))
	if doors.is_empty():
		return
	for n in _rng.randi_range(4, 10):
		var p := _person()
		if p == null:
			break
		var d: Vector3 = doors[_rng.randi() % doors.size()]
		p.site = site
		p.mode = "leave"
		p.h.visible = true
		p.h.set_state("loco")
		p.h.global_position = d
		p.target = _entry(site) + Vector3(_rng.randf_range(-2.0, 2.0), 0, _rng.randf_range(-2.0, 2.0))
		p.t = _rng.randf_range(0.0, 3.0)
	for p in people:
		if p.site == site and p.mode == "wait" and _rng.randf() < 0.8:
			var best := doors[0]
			for d in doors:
				if d.distance_squared_to(p.h.global_position) < best.distance_squared_to(p.h.global_position):
					best = d
			p.mode = "to_board"
			p.target = best
			p.t = _rng.randf_range(0.0, 1.0)


# ------------------------------------------------------------------ tick

func update(delta: float, new_focus: Vector3) -> void:
	focus = new_focus
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 1.0
		_scan()
		for site in _sites:
			var s: Dictionary = _sites[site]
			s.spawn_t -= 1.0
			if s.spawn_t <= 0.0 and _count(site) < _target_count(site):
				s.spawn_t = _rng.randf_range(2.0, 6.0) if site.begins_with("stop") else _rng.randf_range(0.6, 2.0)
				_spawn_arriving(site)
	for p in people:
		if p.mode == "idle":
			continue
		if p.t > 0.0:
			p.t -= delta
			if p.mode != "wait":
				p.h.set_speed(0.0)
				continue
		match p.mode:
			"wait":
				p.h.set_speed(0.0)
			"arrive":
				if _walk(p, WALK, delta):
					p.mode = "wait"
					p.h.set_speed(0.0)
					p.h.look_at(p.h.global_position + _site_face(p.site), Vector3.UP)
			"to_board":
				if _walk(p, HURRY, delta):
					_free(p)
			"leave":
				if _walk(p, WALK, delta) or p.h.global_position.distance_to(focus) > PLATFORM_R + 20.0:
					_free(p)


## Steps p toward its target; true when there.
func _walk(p: Person, speed: float, delta: float) -> bool:
	var pos := p.h.global_position
	var to := p.target - pos
	var flat := Vector3(to.x, 0, to.z)
	if flat.length() < 0.4:
		p.h.global_position = p.target
		return true
	var dir := flat.normalized()
	var step := minf(flat.length(), speed * delta)
	var np := pos + dir * step
	np.y = lerpf(pos.y, p.target.y, clampf(step / maxf(flat.length(), 0.01), 0.0, 1.0))
	p.h.global_position = np
	p.h.look_at(np + dir, Vector3.UP)
	p.h.set_speed(speed)
	return false
