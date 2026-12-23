class_name Player
extends CharacterBody3D
## The player on foot: CharacterBody3D with the same rig as the NPCs.
## Movement is relative to the camera yaw. Gets on and off any Vehicle:
## seated and visible in every vehicle.

const WALK := 2.2
const SPRINT := 6.0
const GRAVITY := 18.0

var input := PlayerInput.new()
var camera_yaw := 0.0
var body: Humanoid
var in_vehicle: Vehicle = null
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


func _physics_process(delta: float) -> void:
	if in_vehicle:
		# seated and visible in every vehicle: on the saddle, the auto's front
		# seat or behind the wheel (right-hand drive)
		var seat := in_vehicle.seat_transform()
		global_transform = Transform3D(seat.basis, seat.origin - seat.basis.y * body.seat_height())
		return
	var m := input.move
	var basis_yaw := Basis(Vector3.UP, camera_yaw)
	var wish := basis_yaw * Vector3(m.x, 0, -m.y)
	var spd := SPRINT if input.sprint else WALK
	if m.length() > 0.95 and not input.sprint:
		spd = lerpf(WALK, SPRINT, 0.25)
	if aiming:
		spd = minf(spd, WALK * 1.05)
	var hv := wish * spd
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	var flat := Vector3(velocity.x, 0, velocity.z)
	if aiming:
		# face where the crosshair is, legs walk whichever way
		body.basis = body.basis.slerp(Basis(Vector3.UP, camera_yaw), 0.4).orthonormalized()
	elif flat.length() > 0.3:
		var target := Basis.looking_at(flat.normalized(), Vector3.UP)
		body.basis = body.basis.slerp(target, 0.25).orthonormalized()
	body.set_speed(flat.length())


func enter(v: Vehicle) -> void:
	in_vehicle = v
	v.set_occupied(true)
	visible = true
	body.basis = Basis.IDENTITY     # sit facing the way the vehicle points, not the way he walked up
	body.set_speed(0.0)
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
