extends SceneTree
## Writes data/vehicles/<kind>.tres, one VehicleProfile per drivable vehicle.
## Numbers for the first five match the old Vehicle.SPECS so they drive the
## same; the Rikku auto and Pankhudi taxi follow the vehicles plan doc. The
## rest of the 50 (data/vehicles/roster.json) are built from their size and
## class plus the FEEL table: each gets its own top speed, pull, weight,
## grip, body roll, gearbox, steering weight, horn and camera.
##   godot --headless --path . -s res://tools/make_vehicle_profiles.gd

func _linear(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, a), 0, 0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	c.add_point(Vector2(1, b), 0, 0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	return c


func _curve(pts: Array) -> Curve:
	var c := Curve.new()
	for p in pts:
		c.add_point(p)
	return c


func _make(d: Dictionary) -> VehicleProfile:
	var p := VehicleProfile.new()
	for k in d:
		if k == "axles":
			p.axles.assign(d[k])
		else:
			p.set(k, d[k])
	return p


## Per vehicle character: [top km/h, unused, mass kg, unused, unused,
## gears, horn, camera, steer_ramp, torque shape]. Torque shapes: "peaky"
## (pulls hard up high), "flat" (diesel or electric, strong from rest),
## "lazy" (old or loaded, fades early), "even".
const FEEL := {
	"hawa_plus": [62, 5.0, 200, 6.0, 0, 0, "horn_scooter", "bike", 4.0, "even"],
	"chaska": [66, 5.4, 205, 6.1, 0, 0, "horn_scooter", "bike", 3.9, "even"],
	"phurti": [74, 6.2, 200, 6.4, 0, 0, "horn_scooter", "bike", 4.4, "peaky"],
	"chingari": [72, 6.6, 210, 6.2, 0, 0, "horn_scooter", "bike", 4.0, "flat"],
	"daudh_lite": [80, 5.4, 215, 5.8, 0, 4, "horn_bike", "bike", 3.5, "even"],
	"toofan": [112, 7.0, 240, 6.4, 0, 5, "horn_bike", "bike", 3.6, "peaky"],
	"bijli": [115, 7.4, 235, 6.6, 0, 5, "horn_bike", "bike", 4.2, "peaky"],
	"garjana": [110, 5.8, 290, 6.0, 0, 5, "horn_bike", "bike", 2.8, "flat"],
	"naag": [135, 8.6, 250, 6.8, 0, 6, "horn_bike", "bike", 4.0, "peaky"],
	"kaka_moped": [52, 3.2, 170, 5.4, 0, 0, "horn_scooter", "bike", 3.2, "lazy"],
	"cycle": [24, 1.6, 95, 5.0, 0, 0, "bell", "bike", 3.4, "pedal"],
	"cargo_trike": [16, 0.9, 260, 4.6, 7, 0, "bell", "auto", 2.4, "pedal"],
	"bail_3w": [45, 1.8, 650, 5.8, 7, 4, "horn_auto", "auto", 2.8, "lazy"],
	"peeli_gilli": [115, 3.4, 900, 6.5, 5.0, 5, "horn_taxi", "car", 2.6, "lazy"],
	"thanda_cab": [140, 3.6, 1280, 6.8, 5.0, 5, "horn_taxi", "car", 2.3, "even"],
	"bulao_sedan": [135, 4.1, 1000, 7.0, 3.5, 5, "horn_car", "car", 2.6, "even"],
	"bulao_xl": [140, 3.7, 1250, 6.8, 5.0, 5, "horn_car", "car", 2.3, "even"],
	"chhotu": [110, 3.8, 700, 6.6, 4.5, 4, "horn_small", "car", 3.0, "peaky"],
	"dabba": [125, 4.0, 850, 6.6, 5.0, 5, "horn_car", "car", 2.8, "even"],
	"shaan": [145, 4.6, 960, 7.0, 3.5, 5, "horn_car", "car", 2.6, "even"],
	"shaan_royale": [165, 5.0, 1150, 7.4, 3.0, 6, "horn_car", "car", 2.4, "even"],
	"lamba": [150, 4.0, 1200, 6.8, 5.0, 5, "horn_car", "car", 2.3, "even"],
	"raja": [160, 4.2, 1700, 6.6, 5.5, 6, "horn_car", "tall", 2.0, "flat"],
	"pahadi": [150, 4.4, 1900, 6.2, 7.0, 6, "horn_air", "tall", 1.9, "flat"],
	"chabi": [160, 5.0, 1250, 7.2, 4.0, 6, "horn_car", "car", 2.6, "even"],
	"shehzada": [175, 5.4, 1350, 7.4, 3.8, 6, "horn_car", "car", 2.5, "even"],
	"patthar": [150, 4.8, 1600, 6.0, 7.5, 6, "horn_air", "tall", 2.8, "flat"],
	"bada_sahab": [220, 7.0, 1750, 8.0, 2.2, 8, "horn_car", "car", 2.4, "flat"],
	"nawab": [190, 5.6, 2200, 7.0, 4.5, 6, "horn_air", "tall", 2.0, "flat"],
	"dibba_van": [105, 3.0, 950, 5.8, 6.5, 5, "horn_small", "tall", 2.6, "lazy"],
	"purana_sahab": [115, 2.8, 1150, 6.0, 5.5, 4, "horn_taxi", "car", 1.8, "lazy"],
	"yatri": [110, 2.8, 2600, 6.0, 6.0, 5, "horn_truck", "tall", 1.8, "flat"],
	"bail_pickup": [120, 3.2, 1800, 6.2, 6.0, 5, "horn_truck", "tall", 2.0, "flat"],
	"bail_bada": [90, 2.2, 3800, 5.8, 6.5, 5, "horn_truck", "tall", 1.6, "flat"],
	"paani_tanker": [80, 2.1, 7000, 5.4, 7.0, 5, "horn_air", "tall", 1.5, "flat"],
	"hathi": [80, 2.2, 9000, 5.0, 6.0, 5, "horn_air", "tall", 1.4, "flat"],
	"safai_truck": [70, 1.9, 8500, 5.0, 6.0, 5, "horn_air", "tall", 1.4, "flat"],
}


## How each one goes, stops and corners, after road tests and spec sheets
## (sources in ARCHITECTURE.md, "How vehicles should drive"), a little quicker
## than life off the line because the map is half scale:
## [seconds to 50 km/h (or to 80% of top speed if it can't), braking m/s²,
## cornering m/s², body roll °/g].
const DRIVE := {
	"scooter": [5.6, 6.0, 6.2, 0], "hawa_plus": [5.4, 6.0, 6.2, 0], "chaska": [5.0, 6.3, 6.4, 0],
	"phurti": [4.3, 6.6, 6.8, 0], "chingari": [3.8, 6.4, 6.4, 0], "kaka_moped": [9.0, 4.6, 5.2, 0],
	"motorbike": [4.6, 6.4, 6.6, 0], "daudh_lite": [5.0, 6.2, 6.4, 0], "toofan": [3.3, 7.4, 7.4, 0],
	"bijli": [3.0, 7.6, 7.8, 0], "garjana": [3.9, 6.6, 6.2, 0], "naag": [2.5, 8.2, 8.4, 0],
	"cycle": [5.0, 3.8, 4.4, 0], "cargo_trike": [6.0, 2.6, 4.6, 7],
	"auto": [11.0, 4.6, 6.2, 9], "bail_3w": [9.0, 4.2, 5.8, 9],
	"taxi": [8.0, 5.0, 5.4, 8.5], "peeli_gilli": [6.6, 6.0, 6.2, 7], "purana_sahab": [9.0, 4.8, 5.0, 9.5],
	"thanda_cab": [5.6, 7.4, 6.8, 6], "hatch": [4.4, 7.8, 7.6, 4.5], "chhotu": [5.4, 7.0, 6.8, 6.5],
	"dabba": [4.9, 7.4, 6.6, 6.5], "bulao_sedan": [4.7, 7.8, 7.2, 5], "bulao_xl": [5.4, 7.4, 6.6, 6.5],
	"shaan": [4.1, 8.0, 7.6, 4.5], "shaan_royale": [3.7, 8.4, 8.0, 4], "lamba": [5.0, 7.6, 6.8, 6],
	"chabi": [3.9, 8.0, 7.8, 5], "shehzada": [3.5, 8.4, 8.0, 5], "raja": [4.8, 7.4, 6.2, 7],
	"pahadi": [4.9, 7.0, 5.8, 8.5], "patthar": [4.3, 7.0, 5.6, 9], "bada_sahab": [2.7, 9.0, 9.0, 3],
	"nawab": [3.4, 8.2, 6.8, 6], "police_jeep": [4.3, 7.0, 6.2, 7.5],
	"dibba_van": [7.6, 5.8, 5.2, 8], "yatri": [8.6, 5.4, 4.8, 8], "bail_pickup": [6.8, 6.0, 5.4, 7.5],
	"tempo": [8.6, 5.2, 4.8, 8.5], "bail_bada": [12.5, 4.8, 4.2, 7.5], "paani_tanker": [16.0, 4.2, 3.4, 8],
	"team_bus": [9.0, 5.6, 5.0, 6], "hathi": [17.0, 4.2, 3.4, 7], "safai_truck": [18.0, 4.2, 3.4, 7],
}


## The sprint times below feel slow through a chase camera; every vehicle does
## them in this share of the time, which keeps their order.
const QUICKER := 0.8

## The road-test brakes and grip below ask for more road than these half-scale
## streets have: everything stops and turns this much harder, order kept.
const BRAKES := 1.5
const GRIP := 1.3

## Small modern cars pull with the front wheels, so they run wide when pushed;
## the old taxis, vans, trucks and big cars push with the back ones.
const FRONT_DRIVE := ["hatch", "chhotu", "dabba", "bulao_sedan", "bulao_xl", "shaan", "shaan_royale", "lamba",
	"thanda_cab", "peeli_gilli", "chabi", "raja"]
const ALL_DRIVE := ["pahadi", "patthar", "nawab", "police_jeep"]


## Fills in what DRIVE and the vehicle's size decide: thrust to match the
## sprint time, brakes, grip, roll, engine braking and how fast the controls
## and the body answer.
func _drive_feel(p: VehicleProfile) -> void:
	var d: Array = DRIVE[p.kind]
	p.brake = float(d[1]) * BRAKES
	p.grip_cap = float(d[2]) * (GRIP if not p.two_wheeler else 1.15)
	p.tip_lift *= 1.15                  # or the stronger grip would put every auto on its side
	p.tip_over *= 1.15
	p.roll_per_g = float(d[3]) / 1.15
	p.dive_per_g = float(d[3]) * 0.45 if not p.two_wheeler else 3.0
	var heavy := p.mass > 2500.0
	var pedals := p.kind in ["cycle", "cargo_trike"]
	p.drift_angle = 0.42 if heavy else 0.5 if p.is_three_wheeler() else 0.66
	p.coast = 0.35 if pedals else (0.9 if p.two_wheeler else (1.0 if heavy else 0.8))
	p.throttle_rate = 7.0 if p.two_wheeler else (1.6 if heavy else 4.0)
	p.brake_rate = 6.0 if p.two_wheeler else (2.2 if heavy else 5.0)
	p.front_drive = 1.0 if p.kind in FRONT_DRIVE else (0.4 if p.kind in ALL_DRIVE else 0.0)
	p.nose_weight = 0.57 if p.kind in FRONT_DRIVE else (0.36 if p.is_three_wheeler() else (0.45 if heavy else 0.51))
	p.mass_height = 1.0 if heavy else clampf(0.28 + p.box.y * 0.24, 0.45, 0.8)
	p.swing = 1.5 if p.is_three_wheeler() else 1.35 if heavy else lerpf(0.85, 1.15, clampf((p.mass - 700.0) / 1500.0, 0.0, 1.0))
	p.sway = 5.5 if heavy else lerpf(10.0, 7.0, clampf((p.mass - 700.0) / 1500.0, 0.0, 1.0))
	if p.two_wheeler:
		p.reverse = 1.2                 # paddled back with the feet
		p.lean_max = rad_to_deg(atan(p.grip_cap / 9.8)) + 2.0
		p.lean_rate = clampf(17000.0 / p.mass, 55.0, 110.0)
	p.accel = _thrust_for(p, float(d[0]) * QUICKER)


## The pull (m/s² at a full curve) that reaches 50 km/h in `seconds`, by
## running the controller's own thrust, drag and gear-change sums.
func _thrust_for(p: VehicleProfile, seconds: float) -> float:
	var goal := minf(50.0 / 3.6, p.top_speed * 0.8)
	var lo := 0.3
	var hi := 20.0
	for i in 24:
		var a := (lo + hi) * 0.5
		var v := 0.0
		var t := 0.0
		var g := 1
		var dip := 0.0
		while v < goal and t < 60.0:
			var st := v / p.top_speed
			if p.gears > 0:
				var ng := Vehicle.gear_for(st, g, p.gears)
				if ng > g:
					dip = p.shift_dip
				g = ng
			dip = maxf(0.0, dip - 1.0 / 30.0)
			var pull := minf(a * p.torque_at(st) * (0.35 if dip > 0.0 else 1.0), 7.0) * minf(1.0, t * p.throttle_rate)
			v += (pull - v * v * p.drag / p.mass - v * 0.028) / 30.0
			t += 1.0 / 30.0
		if t > seconds:
			lo = a
		else:
			hi = a
	return snappedf((lo + hi) * 0.5, 0.01)


## Spec-sheet top speed (km/h) -> game top speed: the map is half scale and
## the streets are city streets, so fast cars are compressed toward the
## city's pace (the hand-tuned seven top out at 50 to 95 km/h). Order is kept:
## a Bada Sahab is still the fastest car on Marine Drive.
static func game_top(kmh: float) -> float:
	return kmh if kmh <= 60.0 else 60.0 + (kmh - 60.0) * 0.45


func _torque(shape: String) -> Curve:
	match shape:
		"peaky": return _curve([Vector2(0, 0.75), Vector2(0.55, 1.0), Vector2(1, 0.45)])
		"flat": return _curve([Vector2(0, 1.0), Vector2(0.6, 0.9), Vector2(1, 0.35)])
		"lazy": return _curve([Vector2(0, 0.95), Vector2(0.45, 0.75), Vector2(1, 0.25)])
		"pedal": return _curve([Vector2(0, 1.0), Vector2(0.5, 0.6), Vector2(1, 0.1)])
	return _linear(1.0, 0.4)


## Profiles for every drivable roster vehicle not hand-tuned above.
func _roster_profiles(legacy: Dictionary) -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles/roster.json"))
	var out := []
	for e in d.vehicles:
		var id: String = e.id
		if legacy.has(id) or not e.get("drivable", true):
			continue
		if not FEEL.has(id):
			push_error("make_vehicle_profiles: no FEEL row for %s" % id)
			continue
		var f: Array = FEEL[id]
		var dm: Dictionary = e.dims
		var r := float(dm.r)
		var wb := float(dm.wb)
		var tr := float(dm.track)
		var cls: String = e["class"]
		var two := cls in ["scooter", "bike", "moped", "cycle"]
		var three := cls in ["trike", "goods3w"]
		var axles: Array[Vector3] = []
		if two:
			axles = [Vector3(0.22, -wb * 0.5, 1), Vector3(0.22, wb * 0.5, 0)]
		elif three:
			var zf := -wb * 0.6 if cls == "trike" else -1.35
			var zr := wb * 0.4 if cls == "trike" else 0.85
			axles = [Vector3(0.0, zf, 1), Vector3(tr, zr, 0)]
		elif cls == "truck":
			var wf := -float(dm.L) * 0.5 + (0.85 if id == "bail_pickup" else 0.75)
			axles = [Vector3(tr, wf, 1), Vector3(tr, wf + wb, 0)]
		else:
			var shift := (float(dm.L) - wb) * (0.06 if id in ["shaan", "bulao_sedan", "shaan_royale", "bada_sahab", "purana_sahab"] else 0.03)
			axles = [Vector3(tr, -wb * 0.5 + shift, 1), Vector3(tr, wb * 0.5 + shift, 0)]
		var n_wheels := 2 if two else (3 if three else 4)
		var ride := (r - 9.81 / (n_wheels * 27.8)) if not two else 0.14 + (r - 0.23) * 0.6
		var st: Array = e.get("seat", [0.36, 0.6, 0.0])
		var top := game_top(float(f[0])) / 3.6
		var heavy := float(f[2]) > 2500.0
		var p := {
			"kind": id, "label": e.name, "mesh": id + "_body", "mass": float(f[2]), "top_speed": top,
			"accel": float(f[1]), "brake": 9.0 if two else (5.5 if heavy else 7.8), "reverse": 2.0 if two else 4.5,
			"drag": 0.08 if two else clampf(0.3 + float(dm.H) * 0.12, 0.35, 0.75),
			"max_steer": 34.0 if two else (36.0 if float(dm.L) < 4.0 else (30.0 if not heavy else 28.0)),
			"min_steer": 8.0 if two else 7.0, "grip_cap": float(f[3]),
			"wheel_r": r, "rest": clampf(r * 1.45, 0.3, 0.6),
			"box": Vector3(float(dm.W) * 0.95, minf(float(dm.H) * 0.55, 1.6), float(dm.L) * 0.95),
			"seat": Vector3(st[0], float(st[1]) - ride, st[2]), "two_wheeler": two, "axles": axles,
			"torque": _torque(str(f[9])), "gears": int(f[5]), "shift_dip": 0.25 if heavy else 0.15,
			"roll_per_g": float(f[4]), "dive_per_g": 0.0 if two else float(f[4]) * 0.6,
			"lean_max": 22.0 if cls == "cycle" else 30.0, "lean_rate": 6.0 if id == "garjana" else 8.0,
			"horn": f[6], "camera": f[7], "steer_ramp": float(f[8]), "lane_assist": heavy,
			"passengers": 1 if two else (0 if cls == "trike" else (1 if cls in ["truck", "goods3w"] else 3)),
			"role": e.role, "pose": _pose(cls), "ride_height": ride,
		}
		if three:
			p.tip_lift = 4.0 if cls == "trike" else 4.6
			p.tip_over = 4.8 if cls == "trike" else 5.6
			p.tip_speed = 3.0 if cls == "trike" else 7.0
		out.append(p)
	return out


func _pose(cls: String) -> String:
	match cls:
		"scooter", "moped", "goods3w": return "ride"
		"bike", "cycle", "trike": return "ride_bike"
	return "drive"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/vehicles"))
	var old := _linear(1.0, 0.4)     # the old 1 - 0.6 * speed fraction
	var all := [
		{"steer_ramp": 4.0, "kind": "scooter", "label": "Hawa scooter", "mesh": "scooter_body", "mass": 190.0, "top_speed": 16.7, "accel": 5.2, "brake": 9.0,
			"max_steer": 34.0, "min_steer": 9.0, "wheel_r": 0.23, "rest": 0.32, "box": Vector3(0.7, 1.0, 1.8), "two_wheeler": true,
			"seat": Vector3(0, 0.69, 0.15), "reverse": 2.5, "drag": 0.08, "grip_cap": 6.0,
			"axles": [Vector3(0.22, -0.62, 1), Vector3(0.22, 0.62, 0)], "torque": old, "lean_max": 28.65, "lean_rate": 8.0,
			"horn": "horn_scooter", "camera": "bike", "passengers": 1},
		{"steer_ramp": 3.5, "kind": "motorbike", "label": "Daudh 100", "mesh": "motorbike_body", "mass": 230.0, "top_speed": 25.0, "accel": 6.0, "brake": 9.5,
			"max_steer": 30.0, "min_steer": 6.0, "wheel_r": 0.3, "rest": 0.34, "box": Vector3(0.7, 1.1, 2.0), "two_wheeler": true,
			"seat": Vector3(0, 0.66, 0.2), "reverse": 2.5, "drag": 0.06, "grip_cap": 6.0,
			"axles": [Vector3(0.22, -0.7, 1), Vector3(0.22, 0.7, 0)], "torque": old, "gears": 4, "shift_dip": 0.15,
			"lean_max": 28.65, "lean_rate": 8.0, "horn": "horn_bike", "camera": "bike", "passengers": 1},
		{"steer_ramp": 2.2, "kind": "taxi", "label": "Pankhudi Deluxe taxi", "mesh": "taxi_body", "mass": 1050.0, "top_speed": 20.0, "accel": 3.0, "brake": 7.0,
			"max_steer": 34.0, "min_steer": 7.0, "wheel_r": 0.32, "rest": 0.45, "box": Vector3(1.6, 0.9, 4.1),
			"seat": Vector3(0.36, 0.36, 0.0), "reverse": 5.0, "drag": 0.45, "grip_cap": 6.5,
			"axles": [Vector3(0.72, -1.3, 1), Vector3(0.72, 1.3, 0)], "torque": _curve([Vector2(0, 0.9), Vector2(0.4, 1.0), Vector2(1, 0.35)]),
			"gears": 4, "shift_dip": 0.2, "roll_per_g": 4.0, "dive_per_g": 3.0, "horn": "horn_taxi", "passengers": 3},
		{"steer_ramp": 2.6, "kind": "hatch", "label": "Gilli GX", "mesh": "hatch_body", "mass": 950.0, "top_speed": 25.0, "accel": 5.0, "brake": 8.5,
			"max_steer": 33.0, "min_steer": 7.0, "wheel_r": 0.3, "rest": 0.42, "box": Vector3(1.6, 0.9, 3.7),
			"seat": Vector3(0.36, 0.34, -0.08), "reverse": 5.0, "drag": 0.4, "grip_cap": 7.0,
			"axles": [Vector3(0.68, -1.15, 1), Vector3(0.68, 1.15, 0)], "torque": old, "roll_per_g": 3.0, "dive_per_g": 2.0,
			"horn": "horn_car", "passengers": 3},
		{"steer_ramp": 1.8, "lane_assist": true, "kind": "tempo", "label": "Bail delivery tempo", "mesh": "tempo_body", "mass": 1700.0, "top_speed": 16.7, "accel": 3.0, "brake": 6.5,
			"max_steer": 30.0, "min_steer": 9.0, "wheel_r": 0.36, "rest": 0.5, "box": Vector3(1.8, 1.35, 4.6),
			"seat": Vector3(0.42, 0.68, -1.3), "reverse": 4.0, "drag": 0.6, "grip_cap": 7.0,
			"axles": [Vector3(0.8, -1.5, 1), Vector3(0.8, 1.5, 0)], "torque": old, "roll_per_g": 5.0, "dive_per_g": 2.5,
			"horn": "horn_truck", "camera": "tall", "passengers": 1},
		{"steer_ramp": 3.0, "camera": "auto", "kind": "auto", "label": "Rikku auto", "mesh": "auto", "mesh_has_wheels": true, "mass": 400.0, "top_speed": 13.9, "accel": 2.2, "brake": 6.0,
			"max_steer": 45.0, "min_steer": 12.0, "wheel_r": 0.25, "rest": 0.3, "box": Vector3(1.3, 1.0, 2.6),
			"seat": Vector3(0, 0.67, -0.22), "reverse": 2.5, "drag": 0.35, "grip_cap": 6.2,
			"axles": [Vector3(0.0, -1.2, 1), Vector3(0.62, 0.75, 0)], "torque": _curve([Vector2(0, 1.0), Vector2(0.5, 0.8), Vector2(1, 0.3)]),
			"gears": 4, "shift_dip": 0.18, "roll_per_g": 6.0, "dive_per_g": 3.0,
			"tip_lift": 4.5, "tip_over": 5.4, "tip_speed": 7.0, "horn": "horn_auto", "passengers": 3},
		# patrol jeep (art thread model), white with a blue band; PoliceLights on the roof
		{"steer_ramp": 2.6, "kind": "police_jeep", "label": "Police jeep", "mesh": "police_jeep", "mesh_has_wheels": true, "mesh_variant": 0,
			"mass": 1500.0, "top_speed": 26.4, "accel": 4.8, "brake": 8.0, "max_steer": 32.0, "min_steer": 7.0,
			"wheel_r": 0.33, "rest": 0.45, "box": Vector3(1.7, 1.0, 4.0), "seat": Vector3(0.38, 0.51, 0.02),
			"reverse": 5.0, "drag": 0.42, "grip_cap": 7.0,
			"axles": [Vector3(0.72, -1.3, 1), Vector3(0.72, 1.3, 0)], "torque": _curve([Vector2(0, 1.0), Vector2(0.5, 0.85), Vector2(1, 0.4)]),
			"gears": 5, "shift_dip": 0.15, "roll_per_g": 3.5, "dive_per_g": 2.0, "horn": "horn_air", "siren": true, "passengers": 3},
		# the visitors' team bus (story, "The Wrong Bus"): heavy, but quick for its size
		{"steer_ramp": 2.0, "lane_assist": true, "kind": "team_bus", "label": "Team bus", "mesh": "team_bus", "mesh_has_wheels": true,
			"mass": 5200.0, "top_speed": 19.0, "accel": 3.4, "brake": 6.0, "max_steer": 42.0, "min_steer": 8.0,
			"wheel_r": 0.5, "rest": 0.62, "box": Vector3(2.4, 1.6, 7.8), "seat": Vector3(0.62, 0.75, -2.9),
			"reverse": 4.5, "drag": 0.7, "grip_cap": 6.0,
			"axles": [Vector3(1.0, -1.7, 1), Vector3(1.0, 1.3, 0)], "torque": _torque("flat"), "gears": 5, "shift_dip": 0.2,
			"roll_per_g": 5.0, "dive_per_g": 2.0, "horn": "horn_air", "camera": "bus", "passengers": 1},
	]
	var legacy := {}
	for d in all:
		legacy[d.kind] = true
	for d in _roster_profiles(legacy):
		all.append(d)
	for d in all:
		var p := _make(d)
		_drive_feel(p)
		var path := "res://data/vehicles/%s.tres" % d.kind
		var err := ResourceSaver.save(p, path)
		print("%s -> %s (%d)" % [d.kind, path, err])
	quit(0)
