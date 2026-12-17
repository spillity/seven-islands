class_name Taxi
extends RigidBody3D
## The player's taxi: a RigidBody3D with four raycast wheels (spring-damper
## suspension, lateral grip, rear-wheel drive). Tuned for 30 physics ticks
## a second on Jolt. Front faces -Z.

const TOP_SPEED := 22.2          ## 80 km/h
const ENGINE_FORCE := 5200.0
const BRAKE_FORCE := 9000.0
const REVERSE_SPEED := 5.0
const MAX_STEER := deg_to_rad(32.0)
const MIN_STEER := deg_to_rad(7.0)
const SUSPENSION_REST := 0.45
const SPRING := 32000.0
const DAMPER := 3200.0
const GRIP := 5200.0             ## N per m/s of sideways slip, per wheel
const FRICTION := 1.05
const WHEEL_R := 0.32
const WHEELS := [
	# local mount position, front?
	[Vector3(-0.72, 0.45, -1.3), true],
	[Vector3(0.72, 0.45, -1.3), true],
	[Vector3(-0.72, 0.45, 1.3), false],
	[Vector3(0.72, 0.45, 1.3), false],
]

var input := PlayerInput.new()
var occupied := false
var steer_angle := 0.0
var _wheel_nodes: Array[MeshInstance3D] = []
var _wheel_spin := 0.0
var _compress := [0.0, 0.0, 0.0, 0.0]
var _grounded := 0


func _ready() -> void:
	name = "Taxi"
	mass = 1150.0
	collision_layer = 8
	collision_mask = 1 | 2 | 4
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.35, 0.1)
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 1.5
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	can_sleep = false
	continuous_cd = true
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 0.9, 4.1)
	cs.shape = box
	cs.position = Vector3(0, 0.85, 0)
	add_child(cs)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = VehicleMeshes.get_mesh("taxi_body")
	add_child(body)
	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = WHEEL_R
	wheel_mesh.bottom_radius = WHEEL_R
	wheel_mesh.height = 0.22
	wheel_mesh.radial_segments = 10
	wheel_mesh.rings = 1
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.07, 0.07, 0.07)
	wheel_mesh.material = wm
	for w in WHEELS:
		var mi := MeshInstance3D.new()
		mi.mesh = wheel_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_wheel_nodes.append(mi)


func speed() -> float:
	return -linear_velocity.dot(global_transform.basis.z)


func _physics_process(delta: float) -> void:
	var xf := global_transform
	var fwd := -xf.basis.z
	var right := xf.basis.x
	var up := xf.basis.y
	var v_fwd := linear_velocity.dot(fwd)
	var throttle := input.throttle if occupied else 0.0
	var brake := input.brake if occupied else 0.6
	var steer_in := input.steer if occupied else 0.0
	var speed_t := clampf(absf(v_fwd) / TOP_SPEED, 0.0, 1.0)
	var max_angle := lerpf(MAX_STEER, MIN_STEER, speed_t)
	steer_angle = move_toward(steer_angle, -steer_in * max_angle, 2.2 * delta)

	var space := get_world_3d().direct_space_state
	_grounded = 0
	for i in WHEELS.size():
		var mount: Vector3 = xf * WHEELS[i][0]
		var is_front: bool = WHEELS[i][1]
		var q := PhysicsRayQueryParameters3D.create(mount, mount - up * (SUSPENSION_REST + WHEEL_R), 1)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		var wheel_basis := xf.basis
		if is_front:
			wheel_basis = xf.basis * Basis(Vector3.UP, steer_angle)
		var w_fwd := -wheel_basis.z
		var w_right := wheel_basis.x
		if hit.is_empty():
			_compress[i] = 0.0
			continue
		_grounded += 1
		var dist: float = (mount - hit.position).length() - WHEEL_R
		var compression := clampf(SUSPENSION_REST - dist, 0.0, SUSPENSION_REST)
		var point_vel := linear_velocity + angular_velocity.cross(mount - global_position)
		var spring_v := point_vel.dot(up)
		var fz := maxf(0.0, compression * SPRING - spring_v * DAMPER)
		_compress[i] = compression
		var force := up * fz
		# sideways grip, capped by friction
		var lat_v := point_vel.dot(w_right)
		var f_lat := clampf(-lat_v * GRIP, -FRICTION * fz, FRICTION * fz)
		force += w_right * f_lat
		# drive and brakes along the wheel
		var long_v := point_vel.dot(w_fwd)
		var f_long := 0.0
		if not is_front:
			if throttle > 0.0 and v_fwd < TOP_SPEED:
				f_long += throttle * ENGINE_FORCE * 0.5 * (1.0 - 0.6 * speed_t)
			if brake > 0.0 and v_fwd < 0.5 and throttle <= 0.0 and occupied:
				if v_fwd > -REVERSE_SPEED:
					f_long -= brake * ENGINE_FORCE * 0.35 * 0.5
		if brake > 0.0 and v_fwd > 0.5:
			f_long -= brake * BRAKE_FORCE * 0.25
		elif not occupied and absf(long_v) < 0.5:
			f_long -= long_v * 800.0
		# rolling resistance
		f_long -= long_v * 8.0
		f_long = clampf(f_long, -FRICTION * fz, FRICTION * fz)
		force += w_fwd * f_long
		apply_force(force, mount - global_position)
	# air drag
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.45)
	_update_wheels(delta, v_fwd)


func _update_wheels(delta: float, v_fwd: float) -> void:
	_wheel_spin += v_fwd / WHEEL_R * delta
	for i in _wheel_nodes.size():
		var mount: Vector3 = WHEELS[i][0]
		var is_front: bool = WHEELS[i][1]
		var y: float = mount.y - (SUSPENSION_REST - _compress[i])
		var b := Basis(Vector3.UP, steer_angle if is_front else 0.0) * Basis(Vector3.RIGHT, -_wheel_spin) * Basis(Vector3.FORWARD, PI * 0.5)
		_wheel_nodes[i].transform = Transform3D(b, Vector3(mount.x, y, mount.z))


func is_grounded() -> bool:
	return _grounded >= 3


## Puts the taxi upright at `pos` facing `forward`, at rest.
func place(pos: Vector3, forward: Vector3) -> void:
	global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), pos + Vector3(0, 0.1, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
