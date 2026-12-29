class_name ShoulderCamera
extends Node3D
## Behind-the-shoulder camera on a SpringArm3D. On foot: 2.2m back, 0.6m
## right, 1.6m up, 60 degree FOV. In the taxi it pulls back to 5.8m and
## swings behind the car. "raised" mode is the chase-camera fallback from the
## design plan's risk table.

const FOOT := {"length": 2.2, "height": 1.6, "side": 0.6, "pitch": -0.12}
const CAR := {"length": 5.8, "height": 1.9, "side": 0.0, "pitch": -0.16}
const RAISED := {"length": 4.5, "height": 3.4, "side": 0.0, "pitch": -0.38}
## Two-wheelers: lower and closer, like the reel's street-level shots.
const BIKE := {"length": 3.9, "height": 1.45, "side": 0.0, "pitch": -0.1}
## Per vehicle (VehicleProfile.camera): the auto sits close and low, the
## tempo high and far back so you can see over it.
const AUTO := {"length": 4.7, "height": 1.75, "side": 0.0, "pitch": -0.13}
const TALL := {"length": 7.2, "height": 2.7, "side": 0.0, "pitch": -0.2}
const CAKE := {"length": 8.2, "height": 3.6, "side": 0.0, "pitch": -0.30}     ## over what stands on the back of a pickup
const BUS := {"length": 9.5, "height": 4.0, "side": 0.0, "pitch": -0.17}
const SPORT := {"length": 5.4, "height": 2.2, "side": 0.0, "pitch": -0.17}
const ARMED := {"length": 2.0, "height": 1.62, "side": 0.68, "pitch": -0.05}   ## a gun out: he stays clear of the crosshair
const AIM := {"length": 1.3, "height": 1.6, "side": 0.62, "pitch": -0.05}      ## right mouse button: closer, zoomed in
const SCOPE := {"length": 0.0, "height": 1.62, "side": 0.1, "pitch": 0.0}      ## through a telescope
const ARMED_FOV := 60.0
const FOV := 56.0
const LEAVES_CLEAR := 9.0        ## metres of leaves that thin out round the crosshair
const FOV_FAST := 75.0           ## widens with speed so it feels fast
const FOV_RUSH := 9.0
const FAST := 24.0               ## m/s at which it is widest

## People who are only passing by (and those waiting to give a job): one of
## them right by the lens would fill the frame, so their body is not drawn while
## this camera is the one looking. They stay where they are and bump as ever.
const BYSTANDERS := &"bystanders"
const LENS_M := 1.0              ## over the ground, from the lens to their middle

var target: Node3D
var in_car := false
var on_bike := false
var vehicle_cam := "car"         ## profile camera of the vehicle being driven
var lean := 0.0                  ## of the bike being ridden: the view tips a little with it
var speed_t := 0.0               ## 0..1 of the vehicle's top speed
var rush := 0.0                  ## 0..1, on chai: the view opens up further
var shake := 0.0                ## 0..1, decays; set by crashes
var mode := "shoulder"
var sport := false               ## in a match: further back, to see the ground
var aiming := false              ## combat: gun out, over the shoulder
var zoom := 0.0                  ## combat: field of view of the zoom held, 0 = none
var shoulder := 1.0              ## 1 right shoulder, -1 left (swap button)
var big := 1.0                   ## stands back and up for a giant (Online cheats)
var yaw := 0.0
var pitch := -0.12
var camera: Camera3D
var arm: SpringArm3D
var _pivot: Node3D
var _len := 2.2
var _height := 1.6
var _side := 0.6
var _manual_t := 0.0
var _clear := 0.0
var _buzz := 0.0
var _recoil := Vector2.ZERO      ## yaw, pitch the gun has thrown the view off by
var _throw := Vector2.ZERO       ## and what is still to come


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("leaf_clear", 0.0)
	name = "CameraRig"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	arm = SpringArm3D.new()
	arm.name = "SpringArm3D"
	arm.collision_mask = 1 | CityCell.SHADE_LAYER
	arm.margin = 0.25
	var sphere := SphereShape3D.new()
	sphere.radius = 0.2
	arm.shape = sphere
	_pivot.add_child(arm)
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 56.0
	camera.near = 0.15
	camera.far = 250.0
	camera.current = true
	arm.add_child(camera)


func _process(_delta: float) -> void:
	var eye := camera.global_position
	for who: Node3D in get_tree().get_nodes_in_group(BYSTANDERS):
		var was: bool = who.get_meta(&"at_lens", false)
		var off := eye - who.global_position
		var reach := LENS_M + (0.15 if was else 0.0)       # no flicker at the edge
		var near := camera.current and off.y > -0.5 and off.y < 2.6 and Vector2(off.x, off.z).length_squared() < reach * reach
		if near != was:
			who.set_meta(&"at_lens", near)
			# layers, so that whoever hides or shows them for other reasons is not overruled
			for part: VisualInstance3D in who.find_children("*", "VisualInstance3D", true, false):
				part.layers = 0 if near else 1


func setup(far: float) -> void:
	camera.far = far


## look: radians this frame from touch drag, mouse or bot.
func update_camera(delta: float, look: Vector2) -> void:
	if target == null:
		return
	var p := _profile()
	var going := clampf(absf((target as Vehicle).speed()) / FAST, 0.0, 1.0) if in_car and target is Vehicle else 0.0
	var want_fov := lerpf(FOV, FOV_FAST, going * going * (3.0 - 2.0 * going)) + rush * FOV_RUSH if in_car else (zoom if zooming() else (ARMED_FOV if aiming else FOV))
	camera.fov = lerpf(camera.fov, want_fov, 1.0 - exp(-(18.0 if aiming and not in_car else 3.0 + rush * 4.0) * delta))
	var clear := move_toward(_clear, LEAVES_CLEAR if aiming and not in_car else 0.0, delta * 40.0)
	if clear != _clear:
		_clear = clear
		RenderingServer.global_shader_parameter_set("leaf_clear", clear)
	var rate := 16.0 if aiming else 4.0
	var v := target as Vehicle if in_car else null
	# at speed it hangs back; pulling away stretches it and braking closes it up
	var reach: float = p.length * big
	if v != null:
		reach *= 1.0 - 0.06 * going + clampf(v.tyres.pull * 0.012, -0.08, 0.06)
	_len = lerpf(_len, reach, 1.0 - exp(-rate * delta))
	_height = lerpf(_height, p.height * big, 1.0 - exp(-rate * delta))
	_side = lerpf(_side, p.side, 1.0 - exp(-rate * delta))
	if look.length_squared() > 0.0:
		_manual_t = 1.5
	if zooming():                    # a hand's width of mouse is as many pixels as without
		look *= camera.fov / ARMED_FOV
	yaw -= look.x
	pitch = clampf(pitch - look.y, -1.0, 1.1 if aiming else 0.45)
	# the view jumps when the gun fires and comes back by itself
	var now := _throw * (1.0 - exp(-45.0 * delta))
	_throw -= now
	_recoil = (_recoil + now) * exp(-9.0 * delta)
	_manual_t -= delta
	if in_car and _manual_t <= 0.0 and not aiming:
		# swing behind the car when the player is not steering the camera
		var f := -target.get_global_transform_interpolated().basis.z
		var behind := atan2(-f.x, -f.z)
		if v == null:
			yaw = lerp_angle(yaw, behind, 1.0 - exp(-2.5 * delta))
		else:
			yaw = lerp_angle(yaw, behind + _look_into(v), 1.0 - exp(-lerpf(3.2, 4.6, clampf(v.speed() / 12.0, 0.0, 1.0)) * delta))
		pitch = lerpf(pitch, p.pitch, 1.0 - exp(-2.0 * delta))
	if mode == "raised" and _manual_t <= 0.0:
		pitch = lerpf(pitch, p.pitch, 1.0 - exp(-2.0 * delta))
	var follow := target.get_global_transform_interpolated().origin + Vector3(0, _height, 0)
	global_position = global_position.lerp(follow, 1.0 - exp(-(20.0 if in_car else (30.0 if aiming else 12.0)) * delta)) if global_position.distance_to(follow) < 8.0 else follow
	_pivot.basis = Basis(Vector3.UP, yaw + _recoil.x) * Basis(Vector3.RIGHT, pitch + _recoil.y)
	arm.position = Vector3(_side, 0, 0)
	arm.spring_length = _len
	shake = maxf(0.0, shake - delta * 1.8)
	var k := shake * shake * 0.35
	# flat out the picture trembles a little, like the road through the seat
	_buzz += delta * 31.0
	var hum := maxf(0.0, going - 0.55) * 0.02 + rush * 0.008
	camera.h_offset = randf_range(-k, k) + sin(_buzz) * hum * 0.6
	camera.v_offset = randf_range(-k, k) + sin(_buzz * 1.37) * hum
	camera.rotation.z = lerpf(camera.rotation.z, -lean * 0.18 if in_car else 0.0, 1.0 - exp(-6.0 * delta))


## Where to look besides straight ahead: a little into the bend, and in a slide
## toward where the car is really going, so the road stays in view while the
## tail swings.
func _look_into(v: Vehicle) -> float:
	var u := v.speed()
	if u < 2.0:
		return 0.0
	var k := clampf((u - 2.0) / 4.0, 0.0, 1.0)
	var drift := atan2(-v.linear_velocity.dot(v.global_basis.x), u)
	return clampf(v.angular_velocity.y * 0.12, -0.16, 0.16) * k + clampf(drift, -1.1, 1.1) * 0.6 * k


## A knock: strength in m/s of speed lost.
func bump(strength: float) -> void:
	shake = clampf(maxf(shake, strength / 12.0), 0.0, 1.0)


## A shot: the view jumps up `deg` degrees, and a little to one side.
func recoil(deg: float) -> void:
	_throw += Vector2(randf_range(-0.3, 0.3), 1.0) * deg_to_rad(deg)
	_throw.y = minf(_throw.y, deg_to_rad(9.0) - _recoil.y)


func zooming() -> bool:
	return zoom > 0.0 and aiming and not in_car


func scoped() -> bool:
	return zooming() and zoom < WeaponDefs.SCOPED


func _profile() -> Dictionary:
	if aiming and not in_car:
		var a := (SCOPE if scoped() else (AIM if zooming() else ARMED)).duplicate()
		a.side *= shoulder
		return a
	if mode == "raised":
		return RAISED
	if in_car:
		if on_bike or vehicle_cam == "bike":
			return BIKE
		match vehicle_cam:
			"auto": return AUTO
			"tall": return TALL
			"bus": return BUS
			"cake": return CAKE
		return CAR
	if sport:
		return SPORT
	return FOOT


func snap() -> void:
	if target:
		var p := _profile()
		_len = p.length
		_height = p.height
		_side = p.side
		global_position = target.global_position + Vector3(0, _height, 0)
