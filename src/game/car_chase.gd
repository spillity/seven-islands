class_name CarChase
extends Node3D
## The builder's son in his dad's fast car (chai mission). Drives a fixed
## street route: quick enough to feel like a getaway, a few short bursts when
## Adi gets close, but traffic holds him up when Adi drops back and his nerve
## goes over time, so he can always be caught.

const CAR := "bada_sahab"    ## the sleek sedan, in loud red
const WAIT_MAX := 10.0         ## he pulls out after this even if Adi dawdles
const CRUISE := 15.0           ## m/s; the slowest bike Adi can have does 25
const BURST := 21.0
const BURST_S := 2.5
const BURST_EVERY := 9.0
const BURSTS := 3
const TIRE_AFTER := 45.0       ## seconds of driving before he starts to crack
const TIRED := 9.0

var car := CAR
var who := "Builder's son"     ## who sits in it (SceneCast); "" = a driver off the street
var pace := 0.0                ## m/s: a race, driven at this speed with no bursts or nerves
var lead := 0.0                ## race: metres he is in front of Adi
var path: Array = []
var target: Node3D             ## Adi (or what he is driving)
var speed := 0.0
var gap := 0.0                 ## metres to Adi
var stopped := false           ## caught: pulled over for good
var player_ready := false      ## the world sets this once Adi is on wheels
var finished := false          ## end of the route: stuck in a jam there
var _len := PackedFloat32Array()
var _s := 12.0                 ## metres along the route
var _t := 0.0
var _wait := 0.0
var _burst := 0.0
var _burst_cool := 0.0
var _bursts := 0
var _off := 0.0                ## metres right of the route, round something
var _body: AnimatableBody3D
var driver: Humanoid           ## the son at the wheel


func setup(points: Array, chaser: Node3D) -> void:
	path = points
	target = chaser
	_len = PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		_len.append(_len[i - 1] + path[i - 1].distance_to(path[i]))


func _ready() -> void:
	name = "CarChase"
	_body = AnimatableBody3D.new()
	_body.sync_to_physics = false
	_body.collision_layer = 2
	_body.collision_mask = 0
	var size := VehicleMeshes.size_of(car)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	_body.add_child(cs)
	RoadTraffic.join_rail(_body, size)
	var mesh := MeshInstance3D.new()
	mesh.mesh = VehicleMeshes.get_mesh(car, VehicleMeshes.GETAWAY_RED if car == CAR else 1)
	_body.add_child(mesh)
	var h := SceneCast.create(who) if who != "" else Humanoid.create(7)
	var seat := RoadTraffic.driver_seat(car)
	h.position = Vector3(seat.x, seat.y - h.seat_height(), seat.z)
	h.set_state(RoadTraffic.driver_pose(car))
	driver = h
	_body.add_child(h)
	add_child(_body)
	_place()


## Where on the route he waits for the start, and how far to the right.
func begin_at(s: float, off: float) -> void:
	_s = s
	_off = off


func along() -> float:
	return _s


func length() -> float:
	return _len[_len.size() - 1] if not _len.is_empty() else 0.0


## Point `s` metres along the route.
func point_at(s: float) -> Vector3:
	var i := clampi(_len.bsearch(s) - 1, 0, path.size() - 2)
	var seg := _len[i + 1] - _len[i]
	return path[i].lerp(path[i + 1], clampf((s - _len[i]) / maxf(seg, 0.01), 0.0, 1.0))


## The way he is pointing, flat.
func heading() -> Vector3:
	var f := point_at(_s + 4.0) - point_at(_s)
	f.y = 0.0
	return f.normalized()


func stop() -> void:
	stopped = true


## Speed he wants now, from how close Adi is and how rattled he is.
func wanted_speed() -> float:
	if stopped or finished:
		return 0.0
	if pace > 0.0:
		# he eases off when far in front and tries harder from behind
		return pace * clampf(1.12 - lead / 200.0, 0.8, 1.3) * _for_corner()
	if gap > 90.0:
		return 4.0             # boxed in behind a bus: Adi's chance to catch up
	if gap > 50.0:
		return 9.0
	var v := BURST if _burst > 0.0 else lerpf(CRUISE, TIRED, clampf((_t - TIRE_AFTER) / 30.0, 0.0, 1.0))
	return v * _for_corner()


## Slower into a bend.
func _for_corner() -> float:
	var a := point_at(_s + 2.0) - point_at(_s)
	var b := point_at(_s + 16.0) - point_at(_s + 12.0)
	a.y = 0.0
	b.y = 0.0
	if a.length() > 0.1 and b.length() > 0.1:
		return lerpf(1.0, 0.55, clampf(a.angle_to(b) / 1.3, 0.0, 1.0))
	return 1.0


func _physics_process(delta: float) -> void:
	if path.size() < 2:
		return
	if target:
		gap = Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
	_wait += delta
	if not player_ready and (_wait < WAIT_MAX or pace > 0.0):
		return
	_t += delta
	_burst -= delta
	_burst_cool -= delta
	if gap < 18.0 and _burst_cool <= 0.0 and _bursts < BURSTS and _t > 3.0 and not stopped:
		_burst = BURST_S
		_burst_cool = BURST_EVERY
		_bursts += 1
	var want := wanted_speed()
	speed = move_toward(speed, want, (7.0 if want > speed else 12.0) * delta)
	var s := minf(_s + speed * delta, length())
	# never through another vehicle: weave round it, or wait
	var moved := false
	for aim: float in [0.0, _off, 2.4, -2.4]:
		var off := move_toward(_off, aim, maxf(speed, 3.0) * 0.4 * delta)
		if RoadTraffic.may_move(_body, _xf_at(s, off)):
			_s = s
			_off = off
			moved = true
			break
	if not moved:
		speed = 0.0
	if _s >= length():
		finished = true
		speed = 0.0
	_place()


## Where he is `s` metres along the route, `off` metres to the right of it.
func _xf_at(s: float, off: float) -> Transform3D:
	var ahead := point_at(s + 4.0) - point_at(s - 2.0)
	ahead.y = 0.0
	var basis := _body.global_basis
	var right := basis.x
	if ahead.length() > 0.1:
		basis = Basis.looking_at(ahead.normalized(), Vector3.UP)
		right = basis.x
	return Transform3D(basis, point_at(s) - Vector3(0, CityLayout.KERB_H, 0) + right * off)


func _place() -> void:
	var xf := _xf_at(_s, _off)
	global_position = xf.origin
	_body.global_transform = xf
