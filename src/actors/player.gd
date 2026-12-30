class_name Player
extends CharacterBody3D
## The player on foot: CharacterBody3D with the same rig as the NPCs.
## Movement is relative to the camera yaw. Adi has weight: he takes a moment
## to get up to speed and to stop, turns through an arc instead of snapping
## round, always moves the way he faces (so he never slides), leans into turns
## and looks where he is about to go. Gets on and off any Vehicle: seated and
## visible in every vehicle.

const WALK := 2.2
const SPRINT := 6.0
const GRAVITY := 18.0
const JUMP := 5.6               ## m/s off the ground: up 0.87 m, 0.62 s in the air
const AIR := 3.5                ## m/s2 of steering in the air
const ACCEL := 9.0              ## m/s2 getting going
const BRAKE := 13.0             ## m/s2 letting go of the stick
const TURN_WALK := 11.0         ## rad/s on the spot or walking
const TURN_RUN := 6.0           ## rad/s flat out

## With a gun out he moves like the hero of an arcade shooter: at a run
## whichever way, there at once, steering in the air.
const GUN_RUN := 5.0
const GUN_SPRINT := 6.6
const GUN_ACCEL := 38.0
const GUN_AIR := 16.0

const STEP := 0.3               ## m, the highest kerb or stair he walks up without a jump
const STEP_ON := 1.2            ## m/s he at least keeps moving onto it

signal landed(speed: float)        ## back on the ground, falling this fast

var input := PlayerInput.new()
var camera_yaw := 0.0
var body: Humanoid
var in_vehicle: Vehicle = null
var _lean := Vector2.ZERO       ## pitch, roll now
var _jump_t := 0.0              ## a press waits this long for his feet to touch down
var _ground_t := 0.0            ## and still counts this long after running off a kerb
var _air_t := 0.0
var _fall := 0.0                ## how fast he was dropping last tick
var _step := Vector3.ZERO       ## the way onto the kerb he is stepping up; zero when he isn't
var _step_t := 0.0
var aiming := false            ## combat: gun up, facing the crosshair
var aim_pitch := 0.0
var gun_pace := 1.0            ## how the gun in hand changes his speed
var _thrown := 0.0             ## s left of flying off a blast, without brakes
var outfit := {}               ## who to look like, before he enters the tree; {} = Adi
var seat_no := 0               ## and in which seat (Companion.friend_seat)
var passenger := false         ## Online: riding along in a friend's vehicle
var foot_pace := 0.0           ## m/s a game has him run at, 0 = as he likes (TrainDash)
var held := false              ## a match says where he stands (GroundMatch)


func _ready() -> void:
	name = "Player"
	process_physics_priority = 10    # after the vehicle has moved and leaned this tick
	collision_layer = 16
	collision_mask = 1 | 2 | 8 | 32
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	# Adi: teal shirt and backpack (art thread)
	body = Humanoid.create_adi() if outfit.is_empty() else Humanoid.create(0, outfit)
	body.set_shadows(true)
	add_child(body)


## Jump now, or as soon as he lands if he is about to.
func jump() -> void:
	if in_vehicle == null:
		_jump_t = 0.14


func _physics_process(delta: float) -> void:
	if in_vehicle:
		# seated and visible in every vehicle: on the saddle, the auto's front
		# seat or behind the wheel (right-hand drive)
		var seat := in_vehicle.seat_transform()
		if passenger:
			seat.origin += seat.basis * Companion.friend_seat(in_vehicle, seat_no)
		global_transform = Transform3D(seat.basis, seat.origin - seat.basis.y * body.seat_height())
		if passenger:
			body.sit_and_aim(camera_yaw - seat.basis.get_euler().y, aim_pitch, aiming)
		return
	if held:
		return
	if input.jump:
		input.jump = false
		jump()
	var grounded := on_ground()
	var m := input.move
	var basis_yaw := Basis(Vector3.UP, camera_yaw)
	var wish := basis_yaw * Vector3(m.x, 0, -m.y)
	var spd := SPRINT if input.sprint else WALK
	if m.length() > 0.95 and not input.sprint:
		spd = lerpf(WALK, SPRINT, 0.25)
	if foot_pace > 0.0:
		spd = foot_pace
	if aiming:
		spd = (GUN_SPRINT if input.sprint else GUN_RUN) * gun_pace
	var was := Vector3(velocity.x, 0, velocity.z)
	var hv: Vector3
	var turned := 0.0
	var look := 0.0
	if aiming:
		# face where the crosshair is, legs walk whichever way
		hv = was.move_toward(wish * spd, (GUN_AIR if not grounded else GUN_ACCEL) * (0.12 if _thrown > 0.0 else 1.0) * delta)
	elif _thrown > 0.0:
		hv = was
	else:
		# speed along the way he faces; the facing turns towards the stick
		var yaw := body.basis.get_euler().y
		var speed := was.length()
		var goal := 0.0
		if m.length() > 0.05:
			var off := angle_difference(yaw, atan2(-wish.x, -wish.z))
			var rate := lerpf(TURN_WALK, TURN_RUN, clampf(speed / SPRINT, 0.0, 1.0)) * (1.0 if grounded else 0.35)
			turned = clampf(off * minf(1.0, 14.0 * delta), -rate * delta, rate * delta)
			yaw += turned
			look = off - turned
			# big changes of direction: plant, swing round, then go
			goal = spd * minf(m.length(), 1.0) * clampf(cos(off - turned) * 1.15 + 0.1, 0.0, 1.0)
			body.basis = Basis(Vector3.UP, yaw)
		speed = move_toward(speed, goal, (AIR if not grounded else ACCEL if goal > speed else BRAKE) * delta)
		hv = Vector3(-sin(yaw), 0, -cos(yaw)) * speed
	velocity.x = hv.x
	velocity.z = hv.z
	if _step != Vector3.ZERO:
		_keep_stepping(hv, delta)
	elif grounded:
		_step_up(hv * delta)
	_thrown = 0.0 if grounded and _thrown < 0.9 else maxf(0.0, _thrown - delta)
	_jump_t -= delta
	_ground_t = 0.1 if grounded else _ground_t - delta
	if _jump_t > 0.0 and _ground_t > 0.0:
		_jump_t = 0.0
		_ground_t = 0.0
		_step = Vector3.ZERO
		velocity.y = JUMP
		floor_snap_length = 0.0
		body.jumper().take_off(clampf((hv.length() - 1.0) / 3.5, 0.0, 1.0) if not aiming else 0.0)
	elif _step != Vector3.ZERO:
		velocity.y = 0.0
		floor_snap_length = 0.0
	elif grounded and _thrown <= 0.0:
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	_fall = -velocity.y
	move_and_slide()
	_in_air(delta)
	body.position.y = move_toward(body.position.y, 0.0, clampf(hv.length() * 0.5, 1.0, 2.4) * delta)
	var flat := Vector3(velocity.x, 0, velocity.z)
	var sp := flat.length()
	if aiming:
		body.aim_along(camera_yaw, aim_pitch, flat, delta)
	else:
		body.aim_done()
		body.set_speed(sp)
	# weight: tip forward to push off, back to stop, into the turn when quick
	var push := (sp - was.length()) / delta
	var want := Vector2(-push * 0.010, 0.0) if not aiming else Vector2.ZERO
	want.y = turned / delta * sp * 0.012
	_lean = _lean.lerp(want.clamp(Vector2(-0.10, -0.24), Vector2(0.10, 0.24)), 1.0 - exp(-9.0 * delta))
	body.lean(_lean.x, _lean.y)
	body.look(look * 0.7 if sp > 0.3 else 0.0)


## Thrown by a blast: off his feet and through the air.
func throw(v: Vector3) -> void:
	if in_vehicle != null:
		return
	_step = Vector3.ZERO
	floor_snap_length = 0.0
	velocity = Vector3(velocity.x + v.x, maxf(velocity.y, 0.0) + v.y, velocity.z + v.z)
	_thrown = 1.0
	body.jumper().take_off(0.0)


## Feet on something, or half way up a kerb.
func on_ground() -> bool:
	return is_on_floor() or _step != Vector3.ZERO


## Done with any kerb at once: for when something else takes him over.
func settle() -> void:
	_step = Vector3.ZERO
	body.position.y = 0.0


## The round foot of his capsule meets a kerb as if it were a wall. If what
## stops this tick's motion is a low edge with room to stand on top, go up to
## its height; the body follows smoothly (see body.position.y above).
func _step_up(motion: Vector3) -> void:
	var hit := KinematicCollision3D.new()
	if motion.length() < 0.005 or not test_move(global_transform, motion, hit):
		return
	if not hit.get_collider() is StaticBody3D or hit.get_angle() <= floor_max_angle:
		return
	var onto := -hit.get_normal()
	onto.y = 0.0
	if onto.length() < 0.1 or motion.dot(onto) <= 0.0:
		return
	onto = onto.normalized()
	# how high is the top, just past the edge?
	var feet := global_position.y
	var edge := hit.get_position() + onto * 0.04
	var ray := PhysicsRayQueryParameters3D.create(
			Vector3(edge.x, feet + STEP + 0.02, edge.z), Vector3(edge.x, feet + 0.02, edge.z), collision_mask, [get_rid()])
	var top := get_world_3d().direct_space_state.intersect_ray(ray)
	if top.is_empty() or top.normal.angle_to(Vector3.UP) > floor_max_angle:
		return
	var rise: float = top.position.y - feet + 0.01
	if test_move(global_transform, Vector3.UP * rise):
		return
	if test_move(global_transform.translated(Vector3.UP * rise), onto * 0.3):
		return                                     # a wall right behind the edge
	global_position.y += rise
	body.position.y -= rise
	_step = onto
	_step_t = 0.5


## Up at the height of the kerb: carry on until he stands over it.
func _keep_stepping(hv: Vector3, delta: float) -> void:
	_step_t -= delta
	var at := global_position
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.1, 0), at - Vector3(0, 0.06, 0), collision_mask, [get_rid()])
	if _step_t <= 0.0 or hv.dot(_step) < -0.1 or not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		_step = Vector3.ZERO
		floor_snap_length = 0.3
		return
	var on := hv.dot(_step)
	if on < STEP_ON:
		velocity += _step * (STEP_ON - on)


## Poses for being off the ground, and the landing.
func _in_air(delta: float) -> void:
	if on_ground():
		if _air_t > 0.0 and body.jumper().airborne:
			body.jumper().touch_down(_fall)
			landed.emit(_fall)
		_air_t = 0.0
		if _step == Vector3.ZERO:
			floor_snap_length = 0.3
		return
	_air_t += delta
	var j := body.jumper()
	if not j.airborne and _air_t > 0.16:          # walked off something
		j.take_off(0.0)
	j.rise = velocity.y / JUMP


func enter(v: Vehicle, beside := false) -> void:
	in_vehicle = v
	passenger = beside
	_jump_t = 0.0
	_air_t = 0.0
	if body.jumper().airborne:
		body.jumper().touch_down(0.0)
	v.set_occupied(true)
	visible = true
	settle()
	body.basis = Basis.IDENTITY     # sit facing the way the vehicle points, not the way he walked up
	body.aim_done()
	body.set_speed(0.0)
	body.lean(0.0, 0.0)
	body.look(0.0)
	_lean = Vector2.ZERO
	body.set_state(passenger_pose(v) if beside else pose_in(v))
	collision_layer = 0
	collision_mask = 0


## Seated with hands on the bars (two-wheelers) or the wheel (cars).
static func pose_in(v: Vehicle) -> String:
	match v.kind:
		"motorbike": return "ride_bike"
		"scooter", "auto": return "ride"   # the auto has a handlebar too
	return v.profile.pose if v.profile.pose != "" else "drive"


static func passenger_pose(v: Vehicle) -> String:
	return "ride" if v.is_two_wheeler() else "sit"


func exit_vehicle() -> void:
	var taxi := in_vehicle
	if taxi == null:
		return
	in_vehicle = null
	if not passenger:
		taxi.set_occupied(false)
	body.set_state("loco")
	# driver's side is the right in India; riders step off to the left
	var side := taxi.global_transform.basis.x * (1.6 if not taxi.is_two_wheeler() else -0.9)
	if passenger and not taxi.is_two_wheeler():
		side = -side
	passenger = false
	global_position = taxi.global_position + side + Vector3(0, 0.2, 0)
	velocity = Vector3.ZERO
	visible = true
	global_basis = Basis.IDENTITY
	body.basis = Basis(Vector3.UP, taxi.global_transform.basis.get_euler().y)
	collision_layer = 16
	collision_mask = 1 | 2 | 8 | 32
	reset_physics_interpolation()
