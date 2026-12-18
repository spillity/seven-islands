extends SceneTree
## Writes data/vehicles/<kind>.tres, one VehicleProfile per drivable vehicle.
## Numbers for the first five match the old Vehicle.SPECS so they drive the
## same; the Rikku auto and Pankhudi taxi follow the vehicles plan doc.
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


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/vehicles"))
	var old := _linear(1.0, 0.4)     # the old 1 - 0.6 * speed fraction
	var all := [
		{"steer_ramp": 4.0, "kind": "scooter", "label": "Hawa scooter", "mesh": "scooter_body", "mass": 190.0, "top_speed": 16.7, "accel": 5.2, "brake": 9.0,
			"max_steer": 34.0, "min_steer": 9.0, "wheel_r": 0.23, "rest": 0.32, "box": Vector3(0.7, 1.0, 1.8), "two_wheeler": true,
			"seat": Vector3(0, 0.69, 0.15), "reverse": 2.5, "drag": 0.08, "grip_cap": 6.0, "steer_rate": 2.4,
			"axles": [Vector3(0.22, -0.62, 1), Vector3(0.22, 0.62, 0)], "torque": old, "lean_max": 28.65, "lean_rate": 8.0,
			"horn": "horn_scooter", "camera": "bike", "passengers": 1},
		{"steer_ramp": 3.5, "kind": "motorbike", "label": "Daudh 100", "mesh": "motorbike_body", "mass": 230.0, "top_speed": 25.0, "accel": 6.0, "brake": 9.5,
			"max_steer": 30.0, "min_steer": 6.0, "wheel_r": 0.3, "rest": 0.34, "box": Vector3(0.7, 1.1, 2.0), "two_wheeler": true,
			"seat": Vector3(0, 0.66, 0.2), "reverse": 2.5, "drag": 0.06, "grip_cap": 6.0, "steer_rate": 2.4,
			"axles": [Vector3(0.22, -0.7, 1), Vector3(0.22, 0.7, 0)], "torque": old, "gears": 4, "shift_dip": 0.15,
			"lean_max": 28.65, "lean_rate": 8.0, "horn": "horn_bike", "camera": "bike", "passengers": 1},
		{"steer_ramp": 2.2, "kind": "taxi", "label": "Pankhudi Deluxe taxi", "mesh": "taxi_body", "mass": 1050.0, "top_speed": 20.0, "accel": 3.0, "brake": 7.0,
			"max_steer": 34.0, "min_steer": 7.0, "wheel_r": 0.32, "rest": 0.45, "box": Vector3(1.6, 0.9, 4.1),
			"seat": Vector3(0.36, 0.36, 0.0), "reverse": 5.0, "drag": 0.45, "grip_cap": 6.5, "steer_rate": 1.9,
			"axles": [Vector3(0.72, -1.3, 1), Vector3(0.72, 1.3, 0)], "torque": _curve([Vector2(0, 0.9), Vector2(0.4, 1.0), Vector2(1, 0.35)]),
			"gears": 4, "shift_dip": 0.2, "roll_per_g": 4.0, "dive_per_g": 3.0, "horn": "horn_taxi", "passengers": 3},
		{"steer_ramp": 2.6, "kind": "hatch", "label": "Gilli GX", "mesh": "hatch_body", "mass": 950.0, "top_speed": 25.0, "accel": 5.0, "brake": 8.5,
			"max_steer": 33.0, "min_steer": 7.0, "wheel_r": 0.3, "rest": 0.42, "box": Vector3(1.6, 0.9, 3.7),
			"seat": Vector3(0.36, 0.34, -0.08), "reverse": 5.0, "drag": 0.4, "grip_cap": 7.0, "steer_rate": 2.4,
			"axles": [Vector3(0.68, -1.15, 1), Vector3(0.68, 1.15, 0)], "torque": old, "roll_per_g": 3.0, "dive_per_g": 2.0,
			"horn": "horn_car", "passengers": 3},
		{"steer_ramp": 1.8, "lane_assist": true, "kind": "tempo", "label": "Bail delivery tempo", "mesh": "tempo_body", "mass": 1700.0, "top_speed": 16.7, "accel": 3.0, "brake": 6.5,
			"max_steer": 30.0, "min_steer": 9.0, "wheel_r": 0.36, "rest": 0.5, "box": Vector3(1.8, 1.35, 4.6),
			"seat": Vector3(0.42, 0.68, -1.3), "reverse": 4.0, "drag": 0.6, "grip_cap": 7.0, "steer_rate": 2.4,
			"axles": [Vector3(0.8, -1.5, 1), Vector3(0.8, 1.5, 0)], "torque": old, "roll_per_g": 5.0, "dive_per_g": 2.5,
			"horn": "horn_truck", "camera": "tall", "passengers": 1},
		{"steer_ramp": 3.0, "camera": "auto", "kind": "auto", "label": "Rikku auto", "mesh": "auto", "mesh_has_wheels": true, "mass": 400.0, "top_speed": 13.9, "accel": 2.2, "brake": 6.0,
			"max_steer": 45.0, "min_steer": 12.0, "wheel_r": 0.25, "rest": 0.3, "box": Vector3(1.3, 1.0, 2.6),
			"seat": Vector3(0, 0.67, -0.22), "reverse": 2.5, "drag": 0.35, "grip_cap": 6.2, "steer_rate": 3.0,
			"axles": [Vector3(0.0, -1.2, 1), Vector3(0.62, 0.75, 0)], "torque": _curve([Vector2(0, 1.0), Vector2(0.5, 0.8), Vector2(1, 0.3)]),
			"gears": 4, "shift_dip": 0.18, "roll_per_g": 6.0, "dive_per_g": 3.0,
			"tip_lift": 4.5, "tip_over": 5.4, "tip_speed": 7.0, "horn": "horn_auto", "passengers": 3},
		# patrol jeep (art thread model), white with a blue band; PoliceLights on the roof
		{"steer_ramp": 2.6, "kind": "police_jeep", "label": "Police jeep", "mesh": "police_jeep", "mesh_has_wheels": true, "mesh_variant": 0,
			"mass": 1500.0, "top_speed": 26.4, "accel": 4.8, "brake": 8.0, "max_steer": 32.0, "min_steer": 7.0,
			"wheel_r": 0.33, "rest": 0.45, "box": Vector3(1.7, 1.0, 4.0), "seat": Vector3(0.38, 0.51, 0.02),
			"reverse": 5.0, "drag": 0.42, "grip_cap": 7.0, "steer_rate": 2.4,
			"axles": [Vector3(0.72, -1.3, 1), Vector3(0.72, 1.3, 0)], "torque": _curve([Vector2(0, 1.0), Vector2(0.5, 0.85), Vector2(1, 0.4)]),
			"gears": 5, "shift_dip": 0.15, "roll_per_g": 3.5, "dive_per_g": 2.0, "horn": "horn_air", "siren": true, "passengers": 3},
	]
	for d in all:
		var p := _make(d)
		var path := "res://data/vehicles/%s.tres" % d.kind
		var err := ResourceSaver.save(p, path)
		print("%s -> %s (%d)" % [d.kind, path, err])
	quit(0)
