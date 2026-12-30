class_name Vehicle
extends RigidBody3D
## One arcade driving controller for every drivable vehicle. Each vehicle's
## numbers come from its VehicleProfile (data/vehicles/<kind>.tres): mass,
## speeds, torque curve, gears, steering, wheel layout (axles), lean, body
## roll and three-wheeler tip-over. A RigidBody3D on raycast springs, so walls
## and other cars push it about; along the road TyreModel (cars, autos) or the
## lean (two-wheelers, _ride) decides how it moves. Two and three wheelers lock
## roll and pitch and show lean and roll visually. Front faces -Z.

const SPRING_PER_KG := 27.8
const DAMPER_PER_KG := 2.78
const STEER_HANDS := 7.0      ## rad/s the front wheels can be turned
const ROLLING := 0.028        ## 1/s of speed lost to rolling
const PARK_AFTER := 0.6       ## seconds still before an empty vehicle parks
const TIP_HOLD := 1.1         ## seconds past tip_over before a three-wheeler goes over
const RIGHT_AFTER := 2.5      ## seconds on its side before it is set upright again
const G := 9.8
const REVERSE_PULL := 2.6     ## m/s² backing up
const TAIL_OUT := 0.42         ## how far a skidding back wheel steps out, tan of the angle
const REAR_DRUM := 3.6        ## m/s² from a two-wheeler's rear brake alone

const CRASH_MIN := 3.0        ## m/s of sudden change that counts as a crash
const GROUND_BRAKE := 14.0       ## m/s², gentle enough not to read as a crash
const TOPPLE := 6.0           ## m/s of sideways knock that puts a three-wheeler over

signal crashed(strength: float, other: Node)
## Every blow with its place: at and normal (pointing at this vehicle) in
## world space, speed = how hard for this vehicle's bodywork.
signal struck(at: Vector3, normal: Vector3, speed: float, other: Node)
signal scraped(at: Vector3, normal: Vector3, speed: float)
signal tipped

## The player's Steering setting: how hard whatever he drives turns.
static var steer_strength := 1.0

var kind := "taxi"
var variant := 0                 ## colour variant of the body mesh (from traffic)
var borrowed := false            ## taken from traffic (paid for or stolen); freed when left far behind
var stolen := false
## Settled height of the origin above the road per kind (measured headless).
const RIDE_HEIGHT := {"scooter": 0.14, "motorbike": 0.21, "taxi": 0.23, "hatch": 0.21, "tempo": 0.27,
	"auto": 0.13, "police_jeep": 0.24}

var profile: VehicleProfile
var spec: Dictionary             ## the profile's numbers, plus half_base
var gear := 1
var wheel_lifted := false        ## three-wheelers: an inner wheel is off the road
var tipped_over := false
var lights: PoliceLights         ## siren vehicles only
var audio: VehicleAudio
var siren := false               ## siren and lights on (siren vehicles)
var input := PlayerInput.new()
var occupied := false
var ground_cap := INF
var steer_angle := 0.0
var lean := 0.0
var body_node: Node3D
var handbrake := 0.0             ## 0..1, how far the rear wheels are locked
var tyres := TyreModel.new()
var drift := DriftHold.new()      ## Space and steering together (cars and autos)
var _lean_v := 0.0
var _shares: Array[float] = []   ## of the weight, per wheel
var _roll_v := 0.0
var _marks: SkidMarks            ## made on the first skid
var _dive_v := 0.0
var _pull := 0.0                 ## throttle and brake as the engine and drums feel them
var _bite := 0.0
var _wheels: Array = []          ## [mount: Vector3, front: bool]
var _wheel_nodes: Array[MeshInstance3D] = []
var _wheel_spin := 0.0
var _wheel_scale := Vector3.ONE
var _wheel_axis := Basis.IDENTITY   ## modelled wheels spin about x already
var _compress := [0.0, 0.0, 0.0, 0.0]
var _grounded := 0
var _still_t := 0.0
var _prev_v := Vector3.ZERO
var _hit_v := Vector3.ZERO        ## velocity just before the last tick's contacts
var _crash_cool := 0.0
var _shell: Node3D               ## the body mesh; rolls and dives on its springs
var _shift_t := 0.0
var _tip_t := 0.0
var _down_t := 0.0
var _roll := 0.0
var _dive := 0.0
var _prev_fwd := 0.0
var _tip_axis := Vector3.ZERO
var body_mesh: MeshInstance3D
var skin: Mesh                   ## set before adding: wear this mesh, wheels and all (a traffic car's own)
## Asked for a loose Vehicle when this one hits something on rails:
## func(me: Vehicle, other: Node, closing: float) -> Vehicle or null.
var stand_in := Callable()
var rail_speed := Vector3.ZERO   ## stand-ins: how fast it was going on its rails
var puppet := false              ## Online: somebody else's computer moves this one (src/net/)
var net_v := Vector3.ZERO        ## and this is how fast it is going there
var fallen := false              ## a bike lying on its side until someone picks it up
var _hit_w := Vector3.ZERO
var _prev_w := Vector3.ZERO
var _loose := 0.0                ## seconds the tyres are still skipping after a blow
var _scrape_t := 0.0
var _bent := 0.0                 ## a front wheel knocked out of true, + = right


static func create(vehicle_kind: String, mesh_variant := 0) -> Vehicle:
	var v := Vehicle.new()
	v.kind = vehicle_kind
	v.variant = mesh_variant
	return v


func _ready() -> void:
	profile = VehicleProfile.for_kind(kind)
	spec = _spec_of(profile)
	if name == "" or name.begins_with("@"):
		name = kind.capitalize()
	mass = profile.mass
	collision_layer = 8
	# people (4) are not walls: GameWorld knocks them down as it goes through
	collision_mask = 1 | 2 | 8 | 32
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.35, 0.1)
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0            # the tyres stop the turning; pitch and roll are damped in the tick
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	# bodywork scrapes along walls and other cars instead of gripping them
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.15
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_lock_roll(profile.two_wheeler or profile.is_three_wheeler())
	var my := profile.rest
	_wheels = []
	for a in profile.axles:
		var steered := a.z > 0.5
		if a.x < 0.01:
			_wheels.append([Vector3(0, my, a.y), steered])
		else:
			_wheels.append([Vector3(-a.x, my, a.y), steered])
			_wheels.append([Vector3(a.x, my, a.y), steered])
	_balance()
	_compress.resize(_wheels.size())
	_compress.fill(0.0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bs := profile.box
	box.size = bs
	cs.shape = box
	RoadTraffic.join_rail(self, bs)     # traffic goes round it, not through
	cs.position = Vector3(0, bs.y * 0.5 + 0.4 * (profile.rest / 0.45), 0)
	add_child(cs)
	body_node = Node3D.new()
	body_node.name = "BodyPivot"
	add_child(body_node)
	_shell = Node3D.new()
	_shell.name = "Shell"
	body_node.add_child(_shell)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = skin if skin != null else _body_mesh()
	body_mesh = body
	# modelled bodies sit on y = 0; the rigid body rides ride_height() above them
	body.position.y = -ride_height()
	_shell.add_child(body)
	if profile.siren:
		# on the roof of the modelled body (its top), else above the collision box
		var roof := body.mesh.get_aabb().end.y if body.mesh != null else profile.box.y + 0.62
		lights = PoliceLights.make(roof - ride_height(), -0.2)
		_shell.add_child(lights)
	_build_wheels()
	audio = VehicleAudio.new()
	audio.setup(profile.horn, profile.siren)
	add_child(audio)
	if lights:
		lights.on = false
	if puppet:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true


## Online: put it where it is on its own computer, wheels, lean and all.
func follow(xf: Transform3D, vel: Vector3, steer: float, tilt: float, delta: float) -> void:
	net_v = vel
	_hit_v = vel
	global_transform = xf
	steer_angle = steer
	lean = tilt
	var going := speed()
	if spec.two_wheeler and not fallen:
		body_node.basis = Basis(Vector3.FORWARD, lean)
		_fork_dive(delta, going)
	else:
		_body_roll(delta, 0.0, going)
	_compress.fill(float(spec.rest) - profile.rest + G / (_wheels.size() * SPRING_PER_KG))
	_update_wheels(delta, going)


## Where the weight sits between the axles, and what the tyres make of it.
func _balance() -> void:
	var zf := 0.0
	var zr := 0.0
	var nf := 0
	for w in _wheels:
		if w[1]:
			zf += w[0].z
			nf += 1
		else:
			zr += w[0].z
	zf /= maxi(nf, 1)
	zr /= maxi(_wheels.size() - nf, 1)
	var base := maxf(zr - zf, 0.6)
	tyres.a = base * (1.0 - profile.nose_weight)
	tyres.b = base * profile.nose_weight
	tyres.tall = profile.mass_height
	tyres.inertia = tyres.a * tyres.b * profile.swing
	tyres.grip = profile.grip_cap / G
	tyres.front_pull = profile.front_drive
	drift.angle = profile.drift_angle
	center_of_mass = Vector3(0, 0.35, zf + tyres.a)
	_shares = []
	for w in _wheels:
		_shares.append(profile.nose_weight / nf if w[1] else (1.0 - profile.nose_weight) / (_wheels.size() - nf))


## How far the body mesh (origin on the ground) sits below the rigid body.
func ride_height() -> float:
	if profile.ride_height >= 0.0:
		return profile.ride_height
	var sag := G / (_wheels.size() * SPRING_PER_KG)
	return float(RIDE_HEIGHT.get(kind, profile.wheel_r - sag))


func honk() -> void:
	audio.honk()


## Siren vehicles: the horn button switches the siren and lights instead.
func toggle_siren() -> void:
	set_siren(not siren)


func set_siren(on: bool) -> void:
	siren = on and profile.siren
	audio.set_siren(siren)
	if lights:
		lights.on = siren


static func _spec_of(p: VehicleProfile) -> Dictionary:
	var zmin := INF
	var zmax := -INF
	for a in p.axles:
		zmin = minf(zmin, a.y)
		zmax = maxf(zmax, a.y)
	return {
		"label": p.label, "mass": p.mass, "top_speed": p.top_speed, "accel": p.accel, "brake": p.brake,
		"max_steer": p.max_steer, "min_steer": p.min_steer, "wheel_r": p.wheel_r, "rest": p.rest,
		"box": p.box, "two_wheeler": p.two_wheeler, "mesh": p.mesh, "seat": p.seat,
		"reverse": p.reverse, "drag": p.drag, "half_base": maxf((zmax - zmin) * 0.5, 0.3),
	}


func _lock_roll(on: bool) -> void:
	axis_lock_angular_x = on
	axis_lock_angular_z = on


func _body_mesh() -> Mesh:
	var m: ArrayMesh = VehicleMeshes.get_mesh(spec.mesh, profile.mesh_variant if profile.mesh_variant >= 0 else variant)
	if m != null and m.get_surface_count() > 0:
		return m
	return VehiclePlaceholders.mesh(kind)


func _build_wheels() -> void:
	var r: float = spec.wheel_r
	var wheel_mesh: Mesh = VehicleMeshes.get_mesh(VehicleMeshes.wheel_kind(kind))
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
		mi.visible = skin == null and not profile.mesh_has_wheels and (not spec.two_wheeler or i % 2 == 0)
		body_node.add_child(mi)
		_wheel_nodes.append(mi)


func label() -> String:
	return spec.label


func speed() -> float:
	return -(net_v if puppet else linear_velocity).dot(global_transform.basis.z)


func is_two_wheeler() -> bool:
	return spec.two_wheeler


func is_three_wheeler() -> bool:
	return profile.is_three_wheeler()


## Where the driver sits, in world space.
func seat_transform() -> Transform3D:
	# through the lean, roll and dive of the bodywork, or the rider slides
	# across the saddle whenever it tips
	return global_transform * body_node.transform * _shell.transform * Transform3D(Basis.IDENTITY, spec.seat)


## A key or thumb press turned into hands on a wheel: most of the way at once,
## so a tap nudges, then easing onto full lock; quicker back to centre. Slower
## hands at speed.
func ramp_steer(now: float, want: float, delta: float) -> float:
	var rate := profile.steer_ramp * 3.6
	if absf(want) < absf(now) or signf(want) != signf(now):
		rate *= 1.35
	rate *= lerpf(1.15, 0.8, clampf(absf(speed()) / 22.0, 0.0, 1.0))
	return move_toward(lerpf(now, want, 1.0 - exp(-rate * delta)), want, 0.3 * delta)


## Parks an empty vehicle: a frozen body cannot be shoved off down the road by
## traffic or roll away. Getting in wakes it.
func set_occupied(on: bool) -> void:
	if puppet:
		return
	occupied = on
	_still_t = 0.0
	if on:
		freeze = false
		if fallen:
			_set_upright()
	input.clear()
	_pull = 0.0
	_bite = 0.0


func _physics_process(delta: float) -> void:
	if freeze:
		return
	_keep_sane()
	_hold_for_ground(delta)
	_crash_check(delta)
	if occupied and _pull > 0.3:
		for b in get_colliding_bodies():
			var pv := b as Vehicle
			if pv != null and pv.freeze and not pv.occupied and not pv.puppet and pv.mass < mass * 1.4:
				pv.freeze = false          # leaning on a parked one pushes it, against its handbrake
				pv._still_t = 0.0
	if tipped_over:
		_while_tipped(delta)
		return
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
	_pull = _ease(_pull, input.throttle if occupied else 0.0, profile.throttle_rate * delta)
	_bite = _ease(_bite, input.brake if occupied else 0.0, profile.brake_rate * delta)
	_loose = maxf(0.0, _loose - delta)
	var skip := clampf(_loose * 2.0, 0.0, 1.0)       # tyres skipping sideways after a blow
	var throttle := _pull
	var brake := _bite
	var pulled := input.handbrake and occupied
	# the cable takes a moment; letting go, the wheels spin up again
	handbrake = move_toward(handbrake, 1.0 if pulled else 0.0, delta * (7.0 if pulled else 4.0))
	var steer_in := input.steer if occupied else 0.0
	var speed_t := clampf(absf(v_fwd) / top, 0.0, 1.0)
	if _marks == null and tyres.skid > SkidMarks.LOUD and DisplayServer.get_name() != "headless":
		_marks = SkidMarks.new()
		add_child(_marks)
	_suspension(xf, up)
	# what the pedals ask for, in m/s² of the whole vehicle
	var drive := 0.0
	var stop := brake * float(spec.brake)
	var coast := profile.coast if throttle < 0.05 else 0.0
	coast += absf(v_fwd) * ROLLING
	var gearbox := _gearbox(delta, speed_t, throttle)
	if not occupied:
		stop = float(spec.brake) * 0.25          # left in gear
	elif throttle > 0.0 and v_fwd < -0.4:
		stop = maxf(stop, throttle * float(spec.brake) * 0.8)     # the gas stops a car rolling back first
	elif throttle > 0.0 and (handbrake < 0.5 or drift.on or spec.two_wheeler):
		drive = throttle * float(spec.accel) * profile.torque_at(speed_t) * gearbox * smoothstep(0.0, 0.6, top - v_fwd)
		if body_mesh.get_child_count() > 0:
			drive *= power()
	elif input.brake > 0.0 and v_fwd < 0.4:
		stop = 0.0
		coast = 0.0
		drive = -brake * REVERSE_PULL * smoothstep(0.0, 0.8, v_fwd + float(spec.reverse))
	var strong := steer_strength if occupied else 1.0
	tyres.grip = profile.grip_cap / G * strong
	var hold := (1.0 - 0.75 * skip) * float(_grounded) / _wheels.size()
	if _grounded >= 2:
		var right := xf.basis.x
		var u := v_fwd
		var side := -linear_velocity.dot(right)
		var yaw := angular_velocity.dot(up)
		if spec.two_wheeler:
			_ride(delta, steer_in, u, side, yaw, drive, stop + coast, hold)
		else:
			if skip > 0.0 or hold < 0.6 or not occupied:
				drift.stop()
			elif drift.step(delta, pulled, -steer_in, u, side, yaw, drive, stop + coast, _slide_grip() * hold):
				_sliding(delta, u)
			if not drift.on:
				_steer_wheels(delta, steer_in, u, side, yaw)
				tyres.forward = u
				tyres.side = side
				tyres.yaw = yaw
				tyres.run(delta, steer_angle, drive, stop, coast, handbrake, hold)
		# the sums ride along with the car: turn them as far as it will have turned
		var swung := (yaw + tyres.yaw) * 0.5 * delta
		var flow := up * linear_velocity.dot(up) + (fwd * tyres.forward - right * tyres.side).rotated(up, swung)
		flow -= flow * minf(1.0, flow.length() * float(spec.drag) / float(spec.mass) * delta)
		linear_velocity = flow
		var rock := angular_velocity - up * yaw
		angular_velocity = rock * exp(-1.5 * delta) + up * tyres.yaw
	else:
		drift.stop()
		tyres.skid = 0.0
		angular_velocity *= exp(-0.8 * delta)
	var corner := drift.push if drift.on else v_fwd * angular_velocity.dot(up)     # sideways accel, + turning left
	if spec.two_wheeler:
		body_node.basis = Basis(Vector3.FORWARD, lean)
		_fork_dive(delta, v_fwd)
	else:
		_body_roll(delta, corner, v_fwd)
		if profile.is_three_wheeler():
			_tip_check(delta, corner, v_fwd)
	_update_wheels(delta, v_fwd)


## Springs and dampers: each wheel holds up its share of the weight.
func _suspension(xf: Transform3D, up: Vector3) -> void:
	var m: float = spec.mass
	var rest: float = spec.rest
	var wr: float = spec.wheel_r
	var space := get_world_3d().direct_space_state
	_grounded = 0
	for i in _wheels.size():
		var mount: Vector3 = xf * (_wheels[i][0] as Vector3)
		var q := PhysicsRayQueryParameters3D.create(mount, mount - up * (rest + wr), 1)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			_compress[i] = 0.0
			continue
		_grounded += 1
		if _marks != null and not _wheels[i][1] and (not spec.two_wheeler or i % 2 == 0):
			var at: Vector3 = hit.position
			if spec.two_wheeler:
				at -= xf.basis.x * _wheels[i][0].x
			_marks.lay(i, at, hit.normal, 0.09 if spec.two_wheeler else 0.17, tyres.skid)
		var compression := clampf(rest - ((mount - hit.position).length() - wr), 0.0, rest)
		var rise := (linear_velocity + angular_velocity.cross(mount - global_position)).dot(up)
		_compress[i] = compression
		var share: float = _shares[i] * _wheels.size()
		apply_force(up * maxf(0.0, compression * SPRING_PER_KG - rise * DAMPER_PER_KG) * m * share, mount - global_position)


## Turns the front wheels for the driver. Full lock is as much as the tyres
## can use at this speed, and in a slide the wheels are fed toward the way the
## car is really going, as hands would.
func _steer_wheels(delta: float, steer_in: float, u: float, side: float, yaw: float) -> void:
	# a three-wheeler's driver leans on two wheels but not over, unless it is
	# thrown about flat out
	var hardest := INF
	if profile.is_three_wheeler() and _tip_t <= 0.0:
		hardest = profile.tip_over * lerpf(0.93, 1.5, smoothstep(profile.tip_flat_out, profile.tip_flat_out + 1.5, u))
	var want := -steer_in * tyres.full_lock(u, deg_to_rad(spec.max_steer), hardest)
	if u > 3.0:
		var travel := atan2(side - tyres.b * yaw, u)
		var over := maxf(0.0, absf(travel) - TyreModel.PEAK_REAR) * signf(travel)
		want += over * lerpf(0.75, 0.25, handbrake)
	var most := deg_to_rad(spec.max_steer)
	steer_angle = move_toward(steer_angle, clampf(want, -most, most) + _bent * 0.02, STEER_HANDS * delta)


## Sideways pull of a drift, m/s². A three-wheeler stays on its wheels.
func _slide_grip() -> float:
	var g := tyres.grip * G
	return minf(g, profile.tip_over * 0.9 / DriftHold.EXTRA) if profile.is_three_wheeler() else g


## The held drift has the car: the tyres report it, and the front wheels point
## the way it is going, as a driver holding a slide would have them.
func _sliding(delta: float, u: float) -> void:
	tyres.pull = lerpf(tyres.pull, (drift.forward - u) / delta, 0.2)
	tyres.forward = drift.forward
	tyres.side = drift.side
	tyres.yaw = drift.yaw
	tyres.skid = clampf(absf(drift.nose) / drift.angle * 1.4, 0.0, 1.0)
	var most := deg_to_rad(spec.max_steer)
	steer_angle = move_toward(steer_angle, clampf(-drift.nose * 0.8, -most, most), STEER_HANDS * delta)


## A two-wheeler turns by leaning: the bars ask for a lean, the bike falls into
## it and settles at the pace its weight allows, and the turn follows from the
## lean. Below walking pace it steers with the bars alone. The rear brake on
## its own (Space) skids the back wheel: the tail steps out and hangs there.
func _ride(delta: float, steer_in: float, u: float, side: float, yaw: float, drive: float, stop: float, hold: float) -> void:
	var base := 2.0 * float(spec.half_base)
	var strong := steer_strength if occupied else 1.0
	var lock := minf(deg_to_rad(spec.max_steer), atan(base * profile.grip_cap * strong / maxf(u * u, 1.0)))
	var most := minf(deg_to_rad(profile.lean_max) * strong, atan(u * u * tan(lock) / base / G))
	var pace := profile.lean_rate * 0.14                 # how briskly it tips in, rad/s
	_lean_v += ((steer_in * most - lean) * pace * pace - 2.0 * 0.85 * pace * _lean_v) * delta
	lean = clampf(lean + _lean_v * delta, -0.9, 0.9)
	var k := smoothstep(2.0, 5.0, absf(u))
	var bars := -steer_in * lock
	steer_angle = move_toward(steer_angle, lerpf(bars, -atan(base * G * tan(lean) / maxf(u * u, 1.0)), k), STEER_HANDS * delta)
	var want := lerpf(u * tan(steer_angle) / base, -G * tan(lean) / maxf(absf(u), 2.0) * signf(u), k)
	var skids := handbrake * clampf(absf(u) / 4.0, 0.0, 1.0)
	want *= 1.0 + 0.45 * skids
	tyres.yaw = lerpf(yaw, want, 1.0 - exp(-lerpf(14.0, 6.0, skids) * hold * delta))
	var out := lerpf(tyres.yaw * float(spec.half_base), -clampf(tyres.yaw * 0.35, -TAIL_OUT, TAIL_OUT) * u, skids)
	tyres.side = lerpf(side, out, 1.0 - exp(-lerpf(14.0, 5.0, skids) * hold * delta))
	var brakes := minf(stop + handbrake * REAR_DRUM, G * TyreModel.LONG) * hold
	tyres.forward = move_toward(u + drive * hold * delta, 0.0, brakes * delta)
	tyres.pull = (tyres.forward - u) / delta
	tyres.skid = skids * clampf(absf(u) / 5.0 - 0.3, 0.0, 1.0)


## The fork dips under braking and the tail squats pulling away.
func _fork_dive(delta: float, v_fwd: float) -> void:
	var a_long := (v_fwd - _prev_fwd) / maxf(delta, 0.001)
	_prev_fwd = v_fwd
	_dive = lerpf(_dive, deg_to_rad(profile.dive_per_g * clampf(a_long / G, -1.0, 1.0)), 1.0 - exp(-7.0 * delta))
	_shell.basis = Basis(Vector3.RIGHT, _dive)


## Presses build up at `step` per tick; letting go is instant.
static func _ease(now: float, want: float, step: float) -> float:
	return want if want <= now else minf(want, now + step)


## Thrust multiplier from the gearbox: a short dip on each upshift.
func _gearbox(delta: float, speed_t: float, throttle: float) -> float:
	if profile.gears <= 0:
		return 1.0
	var g := gear_for(speed_t, gear, profile.gears)
	if g > gear and throttle > 0.0:
		_shift_t = profile.shift_dip
	gear = g
	_shift_t = maxf(0.0, _shift_t - delta)
	return 0.35 if _shift_t > 0.0 else 1.0


func changing_gear() -> bool:
	return _shift_t > 0.0


## Gear for a fraction of top speed. It drops back only well below the change
## point, or a loaded truck would hunt between two gears for ever.
static func gear_for(speed_t: float, now: int, gears: int) -> int:
	var up := clampi(int(speed_t * gears) + 1, 1, gears)
	if up < now and speed_t * gears > now - 1 - 0.4:
		return now
	return up


## Body roll out of turns and dive under braking, on the shell only so the
## wheels stay on the road.
func _body_roll(delta: float, corner: float, v_fwd: float) -> void:
	var a_long := (v_fwd - _prev_fwd) / maxf(delta, 0.001)
	_prev_fwd = v_fwd
	var lift := 0.0
	if wheel_lifted:
		lift = deg_to_rad(6.0 + 9.0 * _tip_t / TIP_HOLD) * signf(corner)
	# the body rocks on its springs: a little past, then back
	var w := profile.sway
	var roll_to := deg_to_rad(profile.roll_per_g * clampf(corner / G, -1.0, 1.0)) + lift
	var dive_to := deg_to_rad(profile.dive_per_g * clampf(a_long / G, -1.0, 1.0))
	_roll_v += ((roll_to - _roll) * w * w - 2.0 * 0.5 * w * _roll_v) * delta
	_dive_v += ((dive_to - _dive) * w * w - 2.0 * 0.5 * w * _dive_v) * delta
	_roll += _roll_v * delta
	_dive += _dive_v * delta
	_shell.basis = Basis(Vector3.FORWARD, _roll) * Basis(Vector3.RIGHT, _dive)


## Three-wheelers: corner too hard above tip_speed and the inner rear wheel
## lifts; keep it past tip_over and the vehicle goes over on its side.
func _tip_check(delta: float, corner: float, v_fwd: float) -> void:
	var a := absf(corner)
	var fast := absf(v_fwd) > profile.tip_speed
	wheel_lifted = fast and a > profile.tip_lift
	_tip_t = _tip_t + delta if fast and a > profile.tip_over else 0.0
	if _tip_t < TIP_HOLD:
		return
	tipped_over = true
	wheel_lifted = false
	_down_t = 0.0
	_lock_roll(false)
	# it falls to the outside of the turn
	_tip_axis = -global_transform.basis.z * signf(corner)
	tipped.emit()


## On its side: roll over to ~75 degrees, scrape to a stop, then after a
## moment it is set back on its wheels (the driver rocks it upright). A bike
## stays down until somebody picks it up.
func _while_tipped(delta: float) -> void:
	_down_t += delta
	var roll := global_transform.basis.y.angle_to(Vector3.UP)
	var spin := angular_velocity.y * exp(-2.0 * delta) if fallen else 0.0
	angular_velocity = (_tip_axis * 3.5 if roll < (1.3 if not fallen else 1.4) else Vector3.ZERO) + Vector3.UP * spin
	if fallen:
		_tip_axis = _tip_axis.rotated(Vector3.UP, spin * delta)
	var flat := Vector3(linear_velocity.x, 0, linear_velocity.z)
	linear_velocity -= flat * minf(1.0, 2.5 * delta)
	if fallen:
		linear_velocity -= flat.limit_length(3.0 * delta)
		if _down_t > 1.0 and flat.length() < 0.3 and absf(spin) < 0.2 and absf(linear_velocity.y) < 0.3:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			freeze = true
		return
	if _down_t > RIGHT_AFTER and flat.length() < 2.0:
		_set_upright()


## Knocked over toward `side` (world): a bike lies there, a three-wheeler is
## rocked back up after a moment.
func topple(side: Vector3) -> void:
	if tipped_over:
		return
	tipped_over = true
	fallen = is_two_wheeler()
	wheel_lifted = false
	_down_t = 0.0
	_lock_roll(false)
	var f := -global_transform.basis.z
	var right := global_transform.basis.x
	_tip_axis = f * (1.0 if side.dot(right) >= 0.0 else -1.0)
	tipped.emit()


func _set_upright() -> void:
	var f := -global_transform.basis.z
	f.y = 0.0
	if f.length() < 0.1:
		f = global_transform.basis.y
		f.y = 0.0
	place(global_position + Vector3(0, 0.3, 0), f.normalized())
	tipped_over = false
	fallen = false
	_tip_t = 0.0
	_lock_roll(true)


## Engine power left after damage, 1 = all of it.
func power() -> float:
	var d := VehicleDamage.existing(body_mesh)
	return d.power() if d != null else 1.0


## The first solid thing touching the bodywork (never the road under it):
## {at, normal, other, vel, spread}, or empty.
func _touch() -> Dictionary:
	var st := PhysicsServer3D.body_get_direct_state(get_rid())
	if st == null:
		return {}
	var out := {}
	var n := 0
	var lo := Vector3.ZERO
	for i in st.get_contact_count():
		var nor := st.get_contact_local_normal(i)
		if absf(nor.y) > 0.7:
			continue
		var at := st.get_contact_local_position(i)
		var other := st.get_contact_collider_object(i) as Node
		if other == null or (n > 0 and other != out.other):
			continue
		if n == 0:
			nor.y = 0.0
			nor = nor.normalized()
			if nor.dot(global_position - at) < 0.0:
				nor = -nor
			var vel := st.get_contact_collider_velocity_at_position(i)
			out = {"at": at, "normal": nor, "other": other, "vel": Vector3(vel.x, 0, vel.z).limit_length(30.0), "spread": Vector3.ZERO,
				"depth": clampf(absf((st.get_contact_collider_position(i) - at).dot(nor)), 0.0, 0.7)}
			lo = at
		else:
			out.at += at
			var half := (at - lo) * 0.5
			half.y = 0.0
			if half.length() > (out.spread as Vector3).length():
				out.spread = half
		n += 1
	if n > 1:
		out.at /= float(n)
	return out


## A sudden change of speed against something solid is a crash. Emits once
## per hit with the speed lost in m/s. What it hit moves too: another loose
## vehicle through the physics engine, a parked one or a car on rails through
## CrashMath, since the engine treats those as walls.
func _crash_check(delta: float) -> void:
	_crash_cool = maxf(0.0, _crash_cool - delta)
	_scrape_t = maxf(0.0, _scrape_t - delta)
	_hit_v = _prev_v
	_hit_w = _prev_w
	_prev_v = linear_velocity
	_prev_w = angular_velocity
	var change := _hit_v - linear_velocity
	change.y = 0.0
	if change.length() < CRASH_MIN or _crash_cool > 0.0:
		if _scrape_t <= 0.0 and linear_velocity.length() > 4.0 and get_contact_count() > 0:
			var rub := _touch()
			if not rub.is_empty():
				var along := (linear_velocity - (rub.vel as Vector3)).slide(rub.normal).length()
				if along > 4.0:
					_scrape_t = 0.25
					scraped.emit(rub.at, rub.normal, along)
		return
	var hit := _touch()
	if hit.is_empty():
		return
	_crash_cool = 0.35
	var other: Node = hit.other
	var o := other as Vehicle
	var their_v: Vector3 = hit.vel if o == null else o._hit_v
	var closing := maxf(0.0, -(_hit_v - their_v).dot(hit.normal))
	var speed := change.length()
	if o != null and o.puppet:
		o = null                       # it has a Vehicle of its own here, or it is a wall
	if o == null and stand_in.is_valid():
		# (something on rails can report a speed it does not have: what the blow
		# did to this one says how hard it was)
		o = stand_in.call(self, other, maxf(closing, speed * 0.7))
		if o != null:
			_exchange(o, o.rail_speed, 0.0, hit)
			o.rail_speed = Vector3.ZERO
	elif o != null and o.freeze and not o.occupied:
		o.freeze = false
		o._still_t = 0.0
		_exchange(o, Vector3.ZERO, 0.0, hit)
	# a car meets things nose first and low: it dips and rocks, it does not flip
	var rock := global_transform.basis.inverse() * angular_velocity
	angular_velocity = global_transform.basis * Vector3(clampf(rock.x * 0.2, -1.0, 1.0), rock.y, clampf(rock.z * 0.35, -1.6, 1.6))
	linear_velocity.y = minf(linear_velocity.y, 1.2)
	_prev_w = angular_velocity
	_prev_v = linear_velocity
	change = _hit_v - linear_velocity
	change.y = 0.0
	# the bodywork feels the meeting speed, not only this one's share of it
	speed = maxf(change.length(), closing * 0.45)
	_shaken(change)
	struck.emit(hit.at, hit.normal, speed, other)
	mark(hit.at, -change if change.length() > 0.5 else hit.normal, speed, hit.spread)
	crashed.emit(speed, other)


## The street ahead is still being built: ease off so as not to drive onto
## nothing. `ground_cap` is set by the game, m/s.
func _hold_for_ground(delta: float) -> void:
	var v := linear_velocity
	var flat := Vector2(v.x, v.z)
	var s := flat.length()
	if not occupied or s <= ground_cap:
		return
	flat *= maxf(ground_cap, s - GROUND_BRAKE * delta) / s
	linear_velocity = Vector3(flat.x, v.y, flat.y)


## Squeezed between a wall and something on rails, the engine can spit a car
## out like a pip. Nothing on these streets is thrown higher than a hop.
func _keep_sane() -> void:
	var v := linear_velocity
	if v.y > 4.0:
		v.y = 4.0
	var flat := Vector3(v.x, 0, v.z).limit_length(maxf(profile.top_speed * 1.2, 28.0))
	linear_velocity = Vector3(flat.x, v.y, flat.z)
	angular_velocity = angular_velocity.limit_length(9.0)


## Shares out the momentum of a hit on `o`, which was moving at `v`.
func _exchange(o: Vehicle, v: Vector3, w: float, hit: Dictionary) -> void:
	var at: Vector3 = hit.at
	var res := CrashMath.exchange(mass, CrashMath.yaw_inertia(mass, profile.box), _hit_v, _hit_w.y, at - global_position,
		o.mass, CrashMath.yaw_inertia(o.mass, o.profile.box), v, w, at - o.global_position, hit.normal)
	linear_velocity = Vector3(res[0].x, linear_velocity.y, res[0].z)
	angular_velocity.y = clampf(res[1], -5.0, 5.0)
	# at speed this one is already half a metre inside it: make room, or the
	# engine shoots them apart
	o.global_position -= (hit.normal as Vector3) * (float(hit.depth) + 0.03)
	o.linear_velocity = Vector3(res[2].x, 0.4, res[2].z)
	o.angular_velocity.y = clampf(res[3], -5.0, 5.0)
	_prev_v = linear_velocity
	_prev_w = angular_velocity
	o._prev_v = o.linear_velocity       # it has had its hit
	o._prev_w = o.angular_velocity
	o._crash_cool = 0.35
	var gain: Vector3 = v - o.linear_velocity
	gain.y = 0.0
	var closing := maxf(0.0, -(_hit_v - v).dot(hit.normal))
	var speed := maxf(gain.length(), closing * 0.45)
	o._shaken(gain)
	o.mark(at, -hit.normal, speed, hit.spread)
	o.struck.emit(at, -hit.normal, speed, self)


## Online: a friend ran into this one, on their computer.
func shoved(gain: Vector3, spin: float, at: Vector3) -> void:
	freeze = false
	_still_t = 0.0
	linear_velocity += gain
	angular_velocity.y = clampf(angular_velocity.y + spin, -4.0, 4.0)
	_prev_v = linear_velocity
	_prev_w = angular_velocity
	_crash_cool = 0.35
	_shaken(gain)
	var dir := gain.normalized()
	mark(at, dir, gain.length(), Vector3.ZERO)
	struck.emit(at, dir, gain.length(), null)


## The tyres let go for a moment and light things go over.
func _shaken(change: Vector3) -> void:
	var hard := change.length()
	if hard < CRASH_MIN:
		return
	_loose = maxf(_loose, clampf(hard * 0.09, 0.2, 1.3))
	var right := global_transform.basis.x
	if is_two_wheeler():
		if not occupied and hard > 3.5:
			topple(-change)
	elif is_three_wheeler() and absf(change.dot(right)) > TOPPLE:
		topple(-change)


## Dents the bodywork: a blow of `speed` at `at` that pushed along `dir`.
func mark(at: Vector3, dir: Vector3, speed: float, spread := Vector3.ZERO) -> void:
	if speed < 2.5:
		return
	var fresh := VehicleDamage.existing(body_mesh) == null
	var d := VehicleDamage.of(body_mesh)
	if fresh:
		d.small = is_two_wheeler()
	d.hit(at, dir, speed, spread)
	if speed > 9.0 and not is_two_wheeler():
		var p := global_transform.affine_inverse() * at
		if p.z < -0.6 and absf(p.x) > profile.box.x * 0.22:
			_bent = signf(p.x)


## Good as new.
func repair() -> void:
	VehicleDamage.clean(body_mesh)
	_bent = 0.0


## A traffic car's own mesh has its wheels painted on; to be driven it needs
## the body with wheels that turn.
func wear_own_body() -> void:
	if skin == null:
		return
	skin = null
	body_mesh.mesh = _body_mesh()
	var d := VehicleDamage.existing(body_mesh)
	if d != null:
		d.mesh_changed()
	for i in _wheel_nodes.size():
		_wheel_nodes[i].visible = not profile.mesh_has_wheels and (not spec.two_wheeler or i % 2 == 0)


func _update_wheels(delta: float, v_fwd: float) -> void:
	var wr: float = spec.wheel_r
	_wheel_spin += v_fwd / wr * delta
	for i in _wheel_nodes.size():
		var mount: Vector3 = _wheels[i][0]
		var is_front: bool = _wheels[i][1]
		var y: float = mount.y - (spec.rest - _compress[i])
		var x := mount.x if not spec.two_wheeler else 0.0
		var b := Basis(Vector3.UP, steer_angle if is_front else 0.0) * Basis(Vector3.RIGHT, -_wheel_spin) * _wheel_axis
		if _bent != 0.0 and is_front and signf(x) == _bent:
			b = Basis(Vector3.UP, 0.1 * _bent) * Basis(Vector3.FORWARD, 0.2 * _bent) * b
		b = b.scaled_local(_wheel_scale) if _wheel_axis == Basis.IDENTITY else b.scaled_local(Vector3(_wheel_scale.y, _wheel_scale.x, _wheel_scale.z))
		_wheel_nodes[i].transform = Transform3D(b, Vector3(x, y, mount.z))


## Is a point (someone's feet) inside the bodywork, `margin` metres fatter?
func covers(p: Vector3, margin := 0.3) -> bool:
	var q := global_transform.affine_inverse() * p
	var half := profile.box * 0.5
	return absf(q.x) < half.x + margin and absf(q.z) < half.z + margin and q.y > -1.2 and q.y < profile.box.y + 0.4


## Hitting `kg` of something loose costs its share of the momentum.
func lose_momentum(kg: float) -> void:
	var keep := mass / (mass + kg)
	linear_velocity *= keep
	_prev_w = angular_velocity
	_prev_v = linear_velocity       # not a crash against a wall


func is_grounded() -> bool:
	return _grounded >= 3


## Puts the vehicle upright at `pos` facing `forward`, at rest.
func place(pos: Vector3, forward: Vector3) -> void:
	global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), pos + Vector3(0, 0.1, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	lean = 0.0
	_lean_v = 0.0
	tyres.pull = 0.0
	drift.stop()
	_prev_v = Vector3.ZERO
	_prev_w = Vector3.ZERO
	reset_physics_interpolation()
