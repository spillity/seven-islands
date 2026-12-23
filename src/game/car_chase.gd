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
var _body: AnimatableBody3D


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
	var size := VehicleMeshes.size_of(CAR)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	_body.add_child(cs)
	var mesh := MeshInstance3D.new()
	mesh.mesh = VehicleMeshes.get_mesh(CAR, VehicleMeshes.GETAWAY_RED)
	_body.add_child(mesh)
	var h := Humanoid.create(3, [Color(0.5, 0.35, 0.25), Color(0.75, 0.7, 0.9), Color(0.1, 0.1, 0.12), Color(0.05, 0.05, 0.05), Color(0.15, 0.1, 0.08)])
	var seat := RoadTraffic.driver_seat(CAR)
	h.position = Vector3(seat.x, seat.y - h.seat_height(), seat.z)
	h.set_state("drive")
	_body.add_child(h)
	add_child(_body)
	_place()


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
	if gap > 90.0:
		return 4.0             # boxed in behind a bus: Adi's chance to catch up
	if gap > 50.0:
		return 9.0
	var v := BURST if _burst > 0.0 else lerpf(CRUISE, TIRED, clampf((_t - TIRE_AFTER) / 30.0, 0.0, 1.0))
	# brake for corners
	var a := point_at(_s + 2.0) - point_at(_s)
	var b := point_at(_s + 16.0) - point_at(_s + 12.0)
	a.y = 0.0
	b.y = 0.0
	if a.length() > 0.1 and b.length() > 0.1:
		v *= lerpf(1.0, 0.55, clampf(a.angle_to(b) / 1.3, 0.0, 1.0))
	return v


func _physics_process(delta: float) -> void:
	if path.size() < 2:
		return
	if target:
		gap = Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
	_wait += delta
	if not player_ready and _wait < WAIT_MAX:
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
	_s = minf(_s + speed * delta, length())
	if _s >= length():
		finished = true
		speed = 0.0
	_place()


func _place() -> void:
	var p := point_at(_s)
	var ahead := point_at(_s + 4.0) - point_at(_s - 2.0)
	ahead.y = 0.0
	global_position = p - Vector3(0, CityLayout.KERB_H, 0)
	if ahead.length() > 0.1:
		_body.global_transform = Transform3D(Basis.looking_at(ahead.normalized(), Vector3.UP), global_position)
	else:
		_body.global_position = global_position
