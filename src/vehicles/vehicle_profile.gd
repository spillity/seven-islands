class_name VehicleProfile
extends Resource
## One drivable vehicle's tuning, stored as data/vehicles/<kind>.tres
## (written by tools/make_vehicle_profiles.gd). The shared Vehicle controller
## reads every number from here, so each vehicle drives differently with one
## codebase. Speeds in m/s, accelerations in m/s², angles in degrees.

@export var kind := "taxi"
@export var label := "Taxi"
@export var mesh := "taxi_body"
@export var mesh_has_wheels := false   ## the body mesh draws its own wheels
@export var mesh_variant := -1         ## fixed colour variant; -1 = whatever the vehicle was given
@export var mass := 1150.0
@export var top_speed := 22.2
@export var accel := 4.5
@export var brake := 7.8
@export var reverse := 5.0
@export var drag := 0.45
@export var max_steer := 32.0
@export var min_steer := 7.0
@export var grip_cap := 7.0            ## sideways grip of the tyres, m/s²
@export var wheel_r := 0.32
@export var rest := 0.45               ## suspension rest length
@export var box := Vector3(1.6, 0.9, 4.1)
@export var seat := Vector3(0.35, 0.5, 0.0)
@export var two_wheeler := false
## Wheels: x = half-track (0 = one wheel on the centre line), y = z of the
## axle (front is -z), z = 1 for a steered axle.
@export var axles: Array[Vector3] = [Vector3(0.72, -1.3, 1), Vector3(0.72, 1.3, 0)]
## Thrust multiplier over speed (x = speed / top_speed, 0..1).
@export var torque: Curve
@export var gears := 0                 ## 0 = gearless
@export var shift_dip := 0.15          ## seconds of reduced thrust per gear change
@export var lean_max := 30.0           ## two-wheelers: visual lean limit
@export var lean_rate := 90.0          ## two-wheelers: degrees per second the rider can tip it in
@export var coast := 0.8               ## m/s² lost off the throttle (engine braking)
@export var throttle_rate := 4.0       ## how fast the engine answers, per second
@export var brake_rate := 5.0          ## how fast the brakes bite, per second
@export var nose_weight := 0.5         ## share of the weight on the front wheels
@export var front_drive := 0.0         ## share of the engine at the front wheels: 1 pulls, 0 pushes
@export var mass_height := 0.5         ## of the centre of mass: how much braking tips weight forward
@export var swing := 1.0               ## reluctance to start and stop turning; more = lazier
@export var sway := 9.0                ## how quickly the body rocks on its springs, rad/s
@export var drift_angle := 0.66         ## how far Space and steering swing the tail out, radians
@export var roll_per_g := 0.0          ## visual body roll, degrees per g of cornering
@export var dive_per_g := 0.0          ## visual pitch under braking / launch, degrees per g
## Three-wheelers: an inner wheel lifts past tip_lift m/s² cornering above
## tip_speed, and the vehicle goes over past tip_over.
@export var tip_lift := 0.0
@export var tip_over := 0.0
@export var tip_speed := 7.0
@export var tip_flat_out := 11.5       ## m/s: slower than this the steering alone cannot tip it
@export var horn := "horn_small"
@export var camera := "car"            ## "car", "auto", "bike", "tall" or "bus"
@export var steer_ramp := 2.6          ## how quickly a key or thumb turns the wheel
@export var lane_assist := false       ## near-centre steering eases toward the road's heading
@export var siren := false
@export var passengers := 0            ## seats besides the driver
@export var role := ""                 ## roster role (car, taxi, cab, bike ...); "" = by kind
@export var pose := ""                 ## driver pose: drive, ride or ride_bike; "" = by kind
@export var ride_height := -1.0        ## body mesh this far below the rigid body; < 0 = the old table


## What sort of vehicle it is, also for the oldest ones that never got a role.
func role_name() -> String:
	return role if role != "" else String({"motorbike": "bike", "hatch": "car", "team_bus": "bus"}.get(kind, kind))


static var _cache := {}


static func for_kind(k: String) -> VehicleProfile:
	if not _cache.has(k):
		var path := "res://data/vehicles/%s.tres" % k
		var p: VehicleProfile = load(path) if ResourceLoader.exists(path) else null
		if p == null:
			push_error("VehicleProfile: missing %s" % path)
			p = VehicleProfile.new()
		_cache[k] = p
	return _cache[k]


## Every drivable kind with a profile on disk.
static func kinds() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at("res://data/vehicles"):
		var name := f.trim_suffix(".remap")
		if name.ends_with(".tres"):
			out.append(name.trim_suffix(".tres"))
	out.sort()
	return out


func torque_at(speed_t: float) -> float:
	if torque == null:
		return 1.0 - 0.6 * speed_t
	return torque.sample_baked(clampf(speed_t, 0.0, 1.0))


func is_three_wheeler() -> bool:
	var n := 0
	for a in axles:
		n += 1 if a.x < 0.01 else 2
	return n == 3
