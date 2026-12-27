class_name GettingIn
extends Node
## Adi gets into a vehicle by hand: round to the driver's door, pulls out
## whoever is in there, and slides behind the wheel. Two or three seconds in
## which the street can see what he is doing. The bodies of the cars are one
## piece, so the door is heard, not seen, to open.

const PACE := 4.6               ## m/s round the car
const GIVE_UP := 3.0            ## s: blocked on the way, he is simply there
const PULL := 0.42              ## s with his hands on the driver
const OPEN := 0.2
const CLIMB := 0.36

enum Step { NONE, WALK, OPEN, PULL, CLIMB }

var world: Node
var step := Step.NONE
var _car: RoadTraffic.Car        ## still in the traffic
var _gen := 0
var _jeep: PoliceChase.Unit
var _v: Vehicle
var _theft := false
var _t := 0.0
var _way: Array[Vector3] = []    ## corners to round, in the vehicle's own frame
var _from := Transform3D.IDENTITY
var _pulled := false


func _init(w: Node) -> void:
	world = w
	name = "GettingIn"
	process_physics_priority = 11        # after the player


func active() -> bool:
	return step != Step.NONE


## An empty vehicle, or one a crash left standing with its driver.
func board(v: Vehicle, theft: bool) -> void:
	_v = v
	_begin(theft)


func board_car(c: RoadTraffic.Car, theft: bool) -> void:
	world.traffic.hold(c, 8.0)
	_car = c
	_gen = c.gen
	_begin(theft)


func board_jeep(u: PoliceChase.Unit) -> void:
	_jeep = u
	_begin(true)


func _begin(theft: bool) -> void:
	_theft = theft
	_pulled = false
	_t = 0.0
	step = Step.WALK
	var p: Player = world.player
	p.settle()
	p.velocity = Vector3.ZERO
	p.set_physics_process(false)
	p.collision_layer = 0
	p.body.lean(0.0, 0.0)
	_plan()


## Called off: a crash, a caught Adi, a story scene.
func cancel() -> void:
	if step == Step.NONE:
		return
	if _car != null and not _car.parked and _car.gen == _gen:
		world.traffic.release(_car)
	_end()
	var p: Player = world.player
	p.body.basis = Basis(Vector3.UP, p.body.global_basis.get_euler().y)
	p.global_basis = Basis.IDENTITY
	p.body.set_state("loco")
	p.collision_layer = 16
	p.collision_mask = 1 | 2 | 8 | 32


func _end() -> void:
	step = Step.NONE
	_car = null
	_jeep = null
	_v = null
	world.player.set_physics_process(true)


# where things are, whether it is a Vehicle or still a car on its rails

func _frame() -> Transform3D:
	if _v != null:
		return _v.global_transform
	if _car != null:
		return _car.body.global_transform
	return _jeep.body.global_transform


func _gone() -> bool:
	if _v != null:
		return not is_instance_valid(_v) or _v.tipped_over and not _v.fallen
	if _car != null:
		return _car.parked or _car.gen != _gen
	return _jeep == null or not is_instance_valid(_jeep.body)


func _kind() -> String:
	return _v.kind if _v != null else VehicleRoster.drive_kind(_car.kind) if _car != null else "police_jeep"


func _profile() -> VehicleProfile:
	return VehicleProfile.for_kind(_kind())


## Where he stands to get in, in the vehicle's frame: the driver's door is on
## the right in India, bikes are mounted from the left.
func _door() -> Vector3:
	var p := _profile()
	if p.two_wheeler:
		return Vector3(-0.62, 0.0, p.seat.z)
	return Vector3(p.box.x * 0.5 + 0.42, 0.0, p.seat.z)


## Straight to the door if he is on its side, else round the nearer end.
func _plan() -> void:
	_way.clear()
	var door := _door()
	var half := _profile().box * 0.5
	var at := _frame().affine_inverse() * (world.player as Player).global_position
	if at.x * door.x < 0.0 or absf(at.x) < half.x:
		var z := (half.z + 0.5) * (1.0 if at.z > door.z * 0.5 else -1.0)
		if absf(at.x) < half.x + 0.3 and absf(at.z) < half.z + 0.6:
			pass                                # right at the nose or tail already
		else:
			_way.append(Vector3(signf(at.x) * (half.x + 0.42), 0.0, z))
		_way.append(Vector3(signf(door.x) * (half.x + 0.42), 0.0, z))
	_way.append(door)


func _physics_process(delta: float) -> void:
	if step == Step.NONE:
		return
	var p: Player = world.player
	if p.in_vehicle != null:
		_end()                              # something else has seated him
		return
	if _gone() or world.crashes.is_adi_down() or world.scene_running():
		cancel()
		return
	_t += delta
	var xf := _frame()
	match step:
		Step.WALK:
			var to := xf * _way[0] - p.global_position
			to.y = 0.0
			if to.length() < 0.12 or _t > GIVE_UP:
				_way.pop_front()
				if _way.is_empty() or _t > GIVE_UP:
					_reach(p, xf)
				return
			var move := to.limit_length(PACE * delta)
			p.global_position += move
			_ground(p)
			p.body.basis = p.body.basis.slerp(Basis.looking_at(to.normalized(), Vector3.UP), 1.0 - exp(-14.0 * delta)).orthonormalized()
			p.body.set_speed(PACE)
		Step.OPEN:
			_face(p, xf, delta)
			if _t >= OPEN:
				_t = 0.0
				step = Step.PULL if _driver() else Step.CLIMB
				if step == Step.PULL:
					p.body.acting().act("yank")
				else:
					_climb(p)
		Step.PULL:
			_face(p, xf, delta)
			if not _pulled and _t >= PULL * 0.45:
				_pull_out(p)
			if _t >= PULL:
				_climb(p)
		Step.CLIMB:
			var k := smoothstep(0.0, 1.0, minf(1.0, _t / CLIMB))
			var seat := _v.seat_transform()
			var goal := Transform3D(seat.basis.orthonormalized(), seat.origin - seat.basis.y * p.body.seat_height())
			p.global_transform = _from.interpolate_with(goal, k)
			if _t >= CLIMB:
				var v := _v
				_end()
				p.enter(v)
				if not v.is_two_wheeler():
					world.get_node("/root/Audio").sfx("door_close", v.global_position)


func _reach(p: Player, xf: Transform3D) -> void:
	p.global_position = xf * _door()
	_ground(p)
	p.body.set_speed(0.0)
	step = Step.OPEN
	_t = 0.0
	p.body.acting().act("door")
	if not _profile().two_wheeler and not _kind() == "auto":
		world.get_node("/root/Audio").sfx("door_open", p.global_position)


func _face(p: Player, xf: Transform3D, delta: float) -> void:
	var in_ := xf.basis.x * -signf(_door().x)
	in_.y = 0.0
	p.body.basis = p.body.basis.slerp(Basis.looking_at(in_.normalized(), Vector3.UP), 1.0 - exp(-16.0 * delta)).orthonormalized()


func _ground(p: Player) -> void:
	p.global_position.y = lerpf(p.global_position.y, Footing.height(p.get_world_3d().direct_space_state, p.global_position), 0.4)


func _driver() -> bool:
	if _v != null:
		var w = world.crashes.wreck_of(_v)
		return w != null and w.driver != null
	return _car != null and _car.driver != null


## Out he comes: the traffic body becomes a real vehicle and its driver a real
## person, sent stumbling.
func _pull_out(p: Player) -> void:
	_pulled = true
	if _v == null:
		_v = world.take_over(_car, _jeep)
		_car = null
		_jeep = null
	var out := _v.global_transform.basis.x * signf(_door().x)
	if not _theft:
		world.crashes.claim(_v, Vector3.ZERO)
		return
	world.crashes.claim(_v, out)
	world.get_node("/root/Audio").sfx("punch_2", p.global_position)
	world.cam.bump(3.0)
	world.hit_stop(0.04)
	world.stole(_v)


func _climb(p: Player) -> void:
	step = Step.CLIMB
	_t = 0.0
	if _v == null:
		_v = world.take_over(_car, _jeep)
		_car = null
		_jeep = null
	if world.crashes.wreck_of(_v) != null:
		world.crashes.claim(_v)
	if _v.fallen:
		_v._set_upright()
	_v.freeze = false
	_v.linear_velocity = Vector3.ZERO
	# he turns with his body folded into the Player's own basis: hand that over
	_from = Transform3D(p.body.global_basis.orthonormalized(), p.global_position)
	p.global_transform = _from
	p.body.basis = Basis.IDENTITY
	p.body.set_state(p.pose_in(_v))
