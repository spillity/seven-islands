class_name Vehicle
extends RigidBody3D
## One arcade driving controller for every drivable vehicle (scooter,
## motorbike, taxi, hatchback, tempo). RigidBody3D with four raycast wheels:
## spring-damper suspension, lateral grip, rear drive, brake-then-reverse.
## Forces scale with mass so one set of ratios tunes every vehicle. Two
## wheelers lock roll and pitch and lean the body visually instead, which
## keeps them stable at 30 physics ticks. Front faces -Z.

const SPECS := {
	"scooter": {
		"label": "Scooter", "mass": 190.0, "top_speed": 16.7, "accel": 5.2, "brake": 9.0,
		"max_steer": 34.0, "min_steer": 9.0, "half_track": 0.22, "half_base": 0.62, "wheel_r": 0.23,
		"rest": 0.32, "box": Vector3(0.7, 1.0, 1.8), "two_wheeler": true, "mesh": "scooter_body",
		"seat": Vector3(0, 0.69, 0.15), "reverse": 2.5, "drag": 0.08,
	},
	"motorbike": {
		"label": "Motorbike", "mass": 230.0, "top_speed": 25.0, "accel": 6.0, "brake": 9.5,
		"max_steer": 30.0, "min_steer": 6.0, "half_track": 0.22, "half_base": 0.7, "wheel_r": 0.3,
		"rest": 0.34, "box": Vector3(0.7, 1.1, 2.0), "two_wheeler": true, "mesh": "motorbike_body",
		"seat": Vector3(0, 0.66, 0.2), "reverse": 2.5, "drag": 0.06,
	},
	"taxi": {
		"label": "Taxi", "mass": 1150.0, "top_speed": 22.2, "accel": 4.52, "brake": 7.83,
		"max_steer": 32.0, "min_steer": 7.0, "half_track": 0.72, "half_base": 1.3, "wheel_r": 0.32,
		"rest": 0.45, "box": Vector3(1.6, 0.9, 4.1), "two_wheeler": false, "mesh": "taxi_body",
		"seat": Vector3(0.35, 0.5, 0.0), "reverse": 5.0, "drag": 0.45,
	},
	"hatch": {
		"label": "Hatchback", "mass": 950.0, "top_speed": 25.0, "accel": 5.0, "brake": 8.5,
		"max_steer": 33.0, "min_steer": 7.0, "half_track": 0.68, "half_base": 1.15, "wheel_r": 0.3,
		"rest": 0.42, "box": Vector3(1.6, 0.9, 3.7), "two_wheeler": false, "mesh": "hatch_body",
		"seat": Vector3(0.35, 0.5, 0.0), "reverse": 5.0, "drag": 0.4,
	},
	"tempo": {
		"label": "Delivery tempo", "mass": 1700.0, "top_speed": 16.7, "accel": 3.0, "brake": 6.5,
		"max_steer": 30.0, "min_steer": 9.0, "half_track": 0.8, "half_base": 1.5, "wheel_r": 0.36,
		"rest": 0.5, "box": Vector3(1.8, 1.6, 4.6), "two_wheeler": false, "mesh": "tempo_body",
		"seat": Vector3(0.4, 0.8, -1.2), "reverse": 4.0, "drag": 0.6,
	},
}

const SPRING_PER_KG := 27.8
const DAMPER_PER_KG := 2.78
const GRIP_PER_KG := 4.52
const FRICTION := 1.05
## Arcade handling: the steering angle is capped so the turn never asks the
## tyres for more sideways grip than A_LAT, and a grip assist bleeds off
## sideways slide. Mobile players steer with thumbs; they should never skid.
const A_LAT := 7.0
const A_LAT_TWO := 6.0
const GRIP_ASSIST := 3.0
const STEER_IN := 2.4         ## rad/s toward the wanted angle
const STEER_OUT := 4.5        ## rad/s back to centre
const PARK_AFTER := 0.6       ## seconds still before an empty vehicle parks

signal crashed(strength: float, other: Node)

var kind := "taxi"
## Settled height of the origin above the road per kind (measured headless).
const RIDE_HEIGHT := {"scooter": 0.14, "motorbike": 0.21, "taxi": 0.23, "hatch": 0.21, "tempo": 0.27}

var spec: Dictionary
var input := PlayerInput.new()
var occupied := false
var steer_angle := 0.0
var lean := 0.0
var body_node: Node3D
var _wheels: Array = []          ## [mount: Vector3, front: bool]
var _wheel_nodes: Array[MeshInstance3D] = []
var _wheel_spin := 0.0
var _wheel_scale := Vector3.ONE
var _wheel_axis := Basis.IDENTITY   ## modelled wheels spin about x already
var _compress := [0.0, 0.0, 0.0, 0.0]
var _grounded := 0
var _still_t := 0.0
var _prev_v := Vector3.ZERO
var _crash_cool := 0.0


static func create(vehicle_kind: String) -> Vehicle:
	var v := Vehicle.new()
	v.kind = vehicle_kind
	return v


func _ready() -> void:
	spec = SPECS[kind]
	if name == "" or name.begins_with("@"):
		name = kind.capitalize()
	mass = spec.mass
	collision_layer = 8
	collision_mask = 1 | 2 | 4 | 32
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.35, 0.1)
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 1.5 if not spec.two_wheeler else 3.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	if spec.two_wheeler:
		axis_lock_angular_x = true
		axis_lock_angular_z = true
	var ht: float = spec.half_track
	var hb: float = spec.half_base
	var my: float = spec.rest
	_wheels = [
		[Vector3(-ht, my, -hb), true], [Vector3(ht, my, -hb), true],
		[Vector3(-ht, my, hb), false], [Vector3(ht, my, hb), false],
	]
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bs: Vector3 = spec.box
	box.size = bs
	cs.shape = box
	cs.position = Vector3(0, bs.y * 0.5 + 0.4 * (spec.rest / 0.45), 0)
	add_child(cs)
	body_node = Node3D.new()
	body_node.name = "BodyPivot"
	add_child(body_node)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _body_mesh()
	# modelled bodies sit on y = 0; the rigid body rides this far above the road
	body.position.y = -float(RIDE_HEIGHT.get(kind, 0.0))
	body_node.add_child(body)
	_build_wheels()


func _body_mesh() -> Mesh:
	var m: ArrayMesh = VehicleMeshes.get_mesh(spec.mesh)
	if m != null and m.get_surface_count() > 0:
		return m
	return VehiclePlaceholders.mesh(kind)


func _build_wheels() -> void:
	var r: float = spec.wheel_r
	var wheel_mesh: Mesh = VehicleMeshes.get_mesh("wheel")
	var width := 0.22 if not spec.two_wheeler else 0.12
	_wheel_scale = Vector3(width, r, r)
	if wheel_mesh == null or wheel_mesh.get_surface_count() == 0:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.0
		cyl.bottom_radius = 1.0
		cyl.height = 1.0
		cyl.radial_segments = 10
		cyl.rings = 1
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.07, 0.07, 0.07)
		cyl.material = wm
		wheel_mesh = cyl
		_wheel_axis = Basis(Vector3.FORWARD, PI * 0.5)
	for i in _wheels.size():
		var mi := MeshInstance3D.new()
		mi.mesh = wheel_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# two wheelers draw one wheel per axle, on the centre line
		mi.visible = not spec.two_wheeler or i % 2 == 0
		body_node.add_child(mi)
		_wheel_nodes.append(mi)


func label() -> String:
	return spec.label


func speed() -> float:
	return -linear_velocity.dot(global_transform.basis.z)


func is_two_wheeler() -> bool:
	return spec.two_wheeler


## Where the driver sits, in world space.
func seat_transform() -> Transform3D:
	return global_transform * Transform3D(body_node.basis, spec.seat)


## Parks an empty vehicle: a frozen body cannot be shoved off down the road by
## traffic or roll away. Getting in wakes it.
func set_occupied(on: bool) -> void:
	occupied = on
	_still_t = 0.0
	if on:
		freeze = false
	input.clear()


func _physics_process(delta: float) -> void:
	if freeze:
		return
	_crash_check(delta)
	if not occupied:
		_still_t = _still_t + delta if linear_velocity.length() < 0.3 else 0.0
		if _still_t > PARK_AFTER and _grounded >= 2:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			freeze = true
			return
	var xf := global_transform
	var fwd := -xf.basis.z
	var up := xf.basis.y
	var v_fwd := linear_velocity.dot(fwd)
	var top: float = spec.top_speed
	var m: float = spec.mass
	var engine: float = spec.accel * m
	var brake_f: float = spec.brake * m
	var throttle := input.throttle if occupied else 0.0
	var brake := input.brake if occupied else 0.0
	var steer_in := input.steer if occupied else 0.0
	var speed_t := clampf(absf(v_fwd) / top, 0.0, 1.0)
	var max_angle := lerpf(deg_to_rad(spec.max_steer), deg_to_rad(spec.min_steer), speed_t)
	# cap: wheelbase * a_lat / v^2 is the angle that holds a_lat at this speed
	var a_lat: float = A_LAT_TWO if spec.two_wheeler else A_LAT
	var v2 := maxf(v_fwd * v_fwd, 1.0)
	max_angle = minf(max_angle, atan(2.0 * float(spec.half_base) * a_lat / v2))
	var want := -steer_in * max_angle
	var rate := STEER_OUT if absf(want) < absf(steer_angle) or signf(want) != signf(steer_angle) else STEER_IN
	steer_angle = move_toward(steer_angle, want, rate * delta)
	var spring := SPRING_PER_KG * m
	var damper := DAMPER_PER_KG * m
	var grip := GRIP_PER_KG * m
	var rest: float = spec.rest
	var wr: float = spec.wheel_r

	var space := get_world_3d().direct_space_state
	_grounded = 0
	for i in _wheels.size():
		var mount: Vector3 = xf * _wheels[i][0]
		var is_front: bool = _wheels[i][1]
		var q := PhysicsRayQueryParameters3D.create(mount, mount - up * (rest + wr), 1)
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
		var dist: float = (mount - hit.position).length() - wr
		var compression := clampf(rest - dist, 0.0, rest)
		var point_vel := linear_velocity + angular_velocity.cross(mount - global_position)
		var spring_v := point_vel.dot(up)
		var fz := maxf(0.0, compression * spring - spring_v * damper)
		_compress[i] = compression
		var force := up * fz
		var lat_v := point_vel.dot(w_right)
		var f_lat := clampf(-lat_v * grip, -FRICTION * fz, FRICTION * fz)
		force += w_right * f_lat
		var long_v := point_vel.dot(w_fwd)
		var f_long := 0.0
		if not is_front:
			if throttle > 0.0 and v_fwd < top:
				f_long += throttle * engine * 0.5 * (1.0 - 0.6 * speed_t)
			if brake > 0.0 and v_fwd < 0.5 and throttle <= 0.0 and occupied:
				if v_fwd > -spec.reverse:
					f_long -= brake * engine * 0.35 * 0.5
		if not occupied:
			# handbrake on: stop whichever way it was rolling, forwards or back
			f_long -= clampf(long_v * m * 2.0, -brake_f * 0.25, brake_f * 0.25)
		elif brake > 0.0 and v_fwd > 0.5:
			f_long -= brake * brake_f * 0.25
		f_long -= long_v * m * 0.007
		f_long = clampf(f_long, -FRICTION * fz, FRICTION * fz)
		force += w_fwd * f_long
		apply_force(force, mount - global_position)
	apply_central_force(-linear_velocity * linear_velocity.length() * spec.drag)
	if _grounded >= 2:
		# grip assist: bleed off sideways slide and pull yaw toward what the
		# front wheel angle asks for, so the vehicle goes where it points
		var right := xf.basis.x
		var slide := linear_velocity.dot(right)
		apply_central_force(-right * slide * m * GRIP_ASSIST)
		var want_yaw := v_fwd * tan(steer_angle) / (2.0 * float(spec.half_base))
		var yaw_err := want_yaw - angular_velocity.dot(up)
		apply_torque(up * yaw_err * m * float(spec.half_base) * float(spec.half_base) * 4.0)
	if spec.two_wheeler:
		# visual lean into turns: lean ~ v * yaw rate
		var target_lean := clampf(-angular_velocity.y * v_fwd * 0.06, -0.5, 0.5)
		lean = lerpf(lean, target_lean, 1.0 - exp(-8.0 * delta))
		body_node.basis = Basis(Vector3.FORWARD, lean)
	_update_wheels(delta, v_fwd)


## A sudden loss of speed against something solid is a crash. Emits once per
## hit with the speed lost in m/s.
func _crash_check(delta: float) -> void:
	_crash_cool = maxf(0.0, _crash_cool - delta)
	var v := linear_velocity
	var lost := _prev_v.length() - v.length()
	var dv := (_prev_v - v).length()
	_prev_v = v
	if _crash_cool > 0.0 or dv < 4.0 or lost < 2.5:
		return
	var other: Node = null
	for b in get_colliding_bodies():
		other = b
		break
	if other == null:
		return
	_crash_cool = 0.8
	crashed.emit(dv, other)


func _update_wheels(delta: float, v_fwd: float) -> void:
	var wr: float = spec.wheel_r
	_wheel_spin += v_fwd / wr * delta
	for i in _wheel_nodes.size():
		var mount: Vector3 = _wheels[i][0]
		var is_front: bool = _wheels[i][1]
		var y: float = mount.y - (spec.rest - _compress[i])
		var x := mount.x if not spec.two_wheeler else 0.0
		var b := Basis(Vector3.UP, steer_angle if is_front else 0.0) * Basis(Vector3.RIGHT, -_wheel_spin) * _wheel_axis
		b = b.scaled_local(_wheel_scale) if _wheel_axis == Basis.IDENTITY else b.scaled_local(Vector3(_wheel_scale.y, _wheel_scale.x, _wheel_scale.z))
		_wheel_nodes[i].transform = Transform3D(b, Vector3(x, y, mount.z))


func is_grounded() -> bool:
	return _grounded >= 3


## Puts the vehicle upright at `pos` facing `forward`, at rest.
func place(pos: Vector3, forward: Vector3) -> void:
	global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), pos + Vector3(0, 0.1, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
