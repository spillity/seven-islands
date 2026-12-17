class_name Player
extends CharacterBody3D
## The player on foot: CharacterBody3D with the same rig as the NPCs.
## Movement is relative to the camera yaw. Enters and leaves the taxi.

const WALK := 2.2
const SPRINT := 6.0
const GRAVITY := 18.0

var input := PlayerInput.new()
var camera_yaw := 0.0
var body: Humanoid
var in_vehicle: Taxi = null


func _ready() -> void:
	name = "Player"
	collision_layer = 16
	collision_mask = 1 | 2 | 8
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	# Vicky placeholder colours: white shirt, khaki trousers (driver's uniform)
	body = Humanoid.create(0, [Color(0.5, 0.34, 0.24), Color(0.95, 0.95, 0.9), Color(0.55, 0.47, 0.32), Color(0.05, 0.05, 0.05), Color(0.2, 0.15, 0.1)])
	body.set_shadows(true)
	add_child(body)


func _physics_process(delta: float) -> void:
	if in_vehicle:
		global_position = in_vehicle.global_position
		return
	var m := input.move
	var basis_yaw := Basis(Vector3.UP, camera_yaw)
	var wish := basis_yaw * Vector3(m.x, 0, -m.y)
	var spd := SPRINT if input.sprint else WALK
	if m.length() > 0.95 and not input.sprint:
		spd = lerpf(WALK, SPRINT, 0.25)
	var hv := wish * spd
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() > 0.3:
		var target := Basis.looking_at(flat.normalized(), Vector3.UP)
		body.basis = body.basis.slerp(target, 0.25).orthonormalized()
	body.set_speed(flat.length())


func enter(taxi: Taxi) -> void:
	in_vehicle = taxi
	taxi.occupied = true
	visible = false
	collision_layer = 0
	collision_mask = 0


func exit_vehicle() -> void:
	var taxi := in_vehicle
	if taxi == null:
		return
	in_vehicle = null
	taxi.occupied = false
	var side := taxi.global_transform.basis.x * -1.6   # driver's side is the right in India
	side = taxi.global_transform.basis.x * 1.6
	global_position = taxi.global_position + side + Vector3(0, 0.2, 0)
	velocity = Vector3.ZERO
	visible = true
	collision_layer = 16
	collision_mask = 1 | 2 | 8
	reset_physics_interpolation()
