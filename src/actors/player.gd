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
var aiming := false            ## combat: gun up, walk slower facing the crosshair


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
	body = Humanoid.create_adi()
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
		global_transform = Transform3D(seat.basis, seat.origin - seat.basis.y * body.seat_height())
		return
	if input.jump:
		input.jump = false
		jump()
	var grounded := is_on_floor()
	var m := input.move
	var basis_yaw := Basis(Vector3.UP, camera_yaw)
	var wish := basis_yaw * Vector3(m.x, 0, -m.y)
	var spd := SPRINT if input.sprint else WALK
	if m.length() > 0.95 and not input.sprint:
		spd = lerpf(WALK, SPRINT, 0.25)
	if aiming:
		spd = minf(spd, WALK * 1.05)
	var was := Vector3(velocity.x, 0, velocity.z)
	var hv: Vector3
	var turned := 0.0
	var look := 0.0
	if aiming:
		# face where the crosshair is, legs walk whichever way
		hv = was.move_toward(wish * spd, (AIR if not grounded else ACCEL if wish.length() > 0.1 else BRAKE) * delta)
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
	_jump_t -= delta
	_ground_t = 0.1 if grounded else _ground_t - delta
	if _jump_t > 0.0 and _ground_t > 0.0:
		_jump_t = 0.0
		_ground_t = 0.0
		velocity.y = JUMP
		floor_snap_length = 0.0
		body.jumper().take_off(clampf((hv.length() - 1.0) / 3.5, 0.0, 1.0) if not aiming else 0.0)
	elif grounded:
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	_fall = -velocity.y
	move_and_slide()
	_in_air(delta)
	var flat := Vector3(velocity.x, 0, velocity.z)
	if aiming:
		body.basis = body.basis.slerp(Basis(Vector3.UP, camera_yaw), 0.4).orthonormalized()
	var fwd := -body.basis.z
	var sp := flat.length()
	# backing away with the gun up: the feet go backwards too
	body.set_speed(-sp if aiming and flat.dot(fwd) < -0.3 * sp else sp)
	# weight: tip forward to push off, back to stop, into the turn when quick
	var push := (sp - was.length()) / delta
	var want := Vector2(-push * 0.010, 0.0) if not aiming else Vector2.ZERO
	want.y = turned / delta * sp * 0.012
	_lean = _lean.lerp(want.clamp(Vector2(-0.10, -0.24), Vector2(0.10, 0.24)), 1.0 - exp(-9.0 * delta))
	body.lean(_lean.x, _lean.y)
	body.look(look * 0.7 if sp > 0.3 else 0.0)


## Poses for being off the ground, and the landing.
func _in_air(delta: float) -> void:
	if is_on_floor():
		if _air_t > 0.0 and body.jumper().airborne:
			body.jumper().touch_down(_fall)
			landed.emit(_fall)
		_air_t = 0.0
		floor_snap_length = 0.3
		return
	_air_t += delta
	var j := body.jumper()
	if not j.airborne and _air_t > 0.16:          # walked off something
		j.take_off(0.0)
	j.rise = velocity.y / JUMP


func enter(v: Vehicle) -> void:
	in_vehicle = v
	_jump_t = 0.0
	_air_t = 0.0
	if body.jumper().airborne:
		body.jumper().touch_down(0.0)
	v.set_occupied(true)
	visible = true
	body.basis = Basis.IDENTITY     # sit facing the way the vehicle points, not the way he walked up
	body.set_speed(0.0)
	body.lean(0.0, 0.0)
	body.look(0.0)
	_lean = Vector2.ZERO
	# seated with hands on the bars (two-wheelers) or the wheel (cars)
	var pose := v.profile.pose if v.profile.pose != "" else "drive"
	match v.kind:
		"motorbike": pose = "ride_bike"
		"scooter", "auto": pose = "ride"   # the auto has a handlebar too
	body.set_state(pose)
	collision_layer = 0
	collision_mask = 0


func exit_vehicle() -> void:
	var taxi := in_vehicle
	if taxi == null:
		return
	in_vehicle = null
	taxi.set_occupied(false)
	body.set_state("loco")
	# driver's side is the right in India; riders step off to the left
	var side := taxi.global_transform.basis.x * (1.6 if not taxi.is_two_wheeler() else -0.9)
	global_position = taxi.global_position + side + Vector3(0, 0.2, 0)
	velocity = Vector3.ZERO
	visible = true
	global_basis = Basis.IDENTITY
	body.basis = Basis(Vector3.UP, taxi.global_transform.basis.get_euler().y)
	collision_layer = 16
	collision_mask = 1 | 2 | 8 | 32
	reset_physics_interpolation()
