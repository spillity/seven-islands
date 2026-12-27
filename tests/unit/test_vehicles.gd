extends GutTest
## Physics checks for the taxi and traffic on a flat test floor.

var floor_body: StaticBody3D


func before_each():
	floor_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000, 1, 2000)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	add_child_autofree(floor_body)


func _make_taxi() -> Taxi:
	var t := Taxi.new()
	add_child_autofree(t)
	t.place(Vector3(0, 0.3, 0), Vector3(0, 0, -1))
	t.set_occupied(true)
	return t


func test_taxi_settles_on_its_wheels():
	var t := _make_taxi()
	await wait_physics_frames(60)
	assert_true(t.is_grounded(), "at least 3 wheels on the ground")
	assert_lt(absf(t.linear_velocity.y), 0.2, "suspension settled")
	assert_gt(t.global_transform.basis.y.y, 0.98, "upright")


func test_taxi_reaches_city_speed_and_respects_top_speed():
	var t := _make_taxi()
	await wait_physics_frames(20)
	t.input.throttle = 1.0
	await wait_physics_frames(30 * 20)
	var kmh := t.speed() * 3.6
	var top := Taxi.TOP_SPEED * 3.6
	assert_gt(kmh, top * 0.88, "reaches city speed in 20 s (got %.1f of %.0f)" % [kmh, top])
	assert_lt(kmh, top * 1.06, "respects top speed (got %.1f)" % kmh)


func test_taxi_brakes_to_a_stop():
	var t := _make_taxi()
	await wait_physics_frames(20)
	t.input.throttle = 1.0
	await wait_physics_frames(30 * 6)
	t.input.throttle = 0.0
	t.input.brake = 1.0
	var stopped_at := -1
	for i in 30 * 4:
		await wait_physics_frames(1)
		if t.speed() < 0.5:
			stopped_at = i
			break
	assert_between(stopped_at, 0, 30 * 3, "stops within 3 s of full braking")
	# holding brake at a standstill reverses, capped at REVERSE_SPEED
	await wait_physics_frames(30 * 4)
	assert_between(t.speed(), -Taxi.REVERSE_SPEED - 0.5, 0.0)


func test_taxi_turns_right_when_steering_right():
	var t := _make_taxi()
	await wait_physics_frames(20)
	t.input.throttle = 0.6
	t.input.steer = 1.0
	await wait_physics_frames(30 * 3)
	# facing -Z at start; turning right moves it toward +X
	assert_gt(t.global_position.x, 1.0)


func test_traffic_keeps_left_and_spaced():
	var tm := TrafficManager.new()
	add_child_autofree(tm)
	tm.setup(10, 1, 4, 3, Vector3(500, 0, 500))
	await wait_physics_frames(30 * 10)
	for c in tm.cars:
		if c.turning:
			continue
		var p := c.body.global_position
		var lane_p := CityLayout.lane_point(c.axis, c.line, c.dir, c.lane, c.along)
		assert_almost_eq(p.distance_to(lane_p), 0.0, 0.05, "on its lane")
		var left := CityLayout.left_of(c.fwd())
		var line_pt := Vector3(p.x, 0, c.line) if c.axis == 0 else Vector3(c.line, 0, p.z)
		assert_gt((p - line_pt).dot(left), 0.0, "left of the centre line")
	for a in tm.cars:
		for b in tm.cars:
			if a != b:
				assert_gt(a.body.global_position.distance_to(b.body.global_position), 1.5, "no overlap")


func _make(kind: String) -> Vehicle:
	var v := Vehicle.create(kind)
	add_child_autofree(v)
	v.place(Vector3(0, 0.3, 0), Vector3(0, 0, -1))
	v.set_occupied(true)
	return v


func test_every_vehicle_settles_and_drives():
	# all of them side by side, so this takes ten seconds and not seven minutes
	var row: Array[Vehicle] = []
	for kind in VehicleProfile.kinds():
		var v := _make(kind)
		v.place(Vector3((row.size() - 22) * 15.0, 0.3, 0), Vector3(0, 0, -1))
		row.append(v)
	await wait_physics_frames(45)
	for v in row:
		assert_true(v.is_grounded(), "%s on its wheels" % v.kind)
		v.input.throttle = 1.0
	await wait_physics_frames(30 * 8)
	for v in row:
		var kmh := v.speed() * 3.6
		var top: float = v.spec.top_speed * 3.6
		var share := 0.25 if v.mass > 2500.0 else 0.5      # a loaded truck is still pulling after 8 s
		assert_gt(kmh, top * share, "%s gets going (%.0f of %.0f km/h)" % [v.kind, kmh, top])
		assert_lt(kmh, top * 1.1, "%s respects top speed" % v.kind)
		assert_gt(v.global_transform.basis.y.y, 0.97, "%s upright" % v.kind)


func test_scooter_stays_upright_through_a_hard_turn():
	var v := _make("scooter")
	await wait_physics_frames(30)
	v.input.throttle = 1.0
	await wait_physics_frames(30 * 3)
	v.input.steer = 1.0
	await wait_physics_frames(30 * 3)
	assert_gt(v.global_transform.basis.y.y, 0.99, "physics body never rolls")
	assert_gt(absf(v.lean), 0.05, "body leans into the turn")
	assert_gt(absf(v.angular_velocity.y), 0.2, "it actually turns")


func test_scooter_does_not_skid_in_a_full_lock_turn_at_speed():
	var v := _make("scooter")
	await wait_physics_frames(30)
	v.input.throttle = 1.0
	await wait_physics_frames(30 * 5)
	v.input.steer = 1.0
	var worst := 0.0
	for i in 30 * 3:
		await wait_physics_frames(1)
		var slide := absf(v.linear_velocity.dot(v.global_transform.basis.x))
		worst = maxf(worst, slide / maxf(v.linear_velocity.length(), 1.0))
	assert_lt(worst, 0.12, "sideways slide stays under 12%% of speed (got %.2f)" % worst)
	assert_gt(absf(v.angular_velocity.y), 0.3, "still turns hard")


func test_empty_vehicle_parks_and_cannot_roll_away():
	var v := _make("motorbike")
	await wait_physics_frames(30)
	v.input.throttle = 1.0
	await wait_physics_frames(30)
	v.input.throttle = 0.0
	v.input.brake = 1.0
	await wait_physics_frames(30 * 2)
	v.set_occupied(false)
	assert_eq(v.input.throttle, 0.0, "getting off clears the controls")
	await wait_physics_frames(30 * 2)
	assert_true(v.freeze, "parked")
	var p := v.global_position
	v.apply_central_impulse(Vector3(0, 0, -800))
	await wait_physics_frames(30)
	assert_lt(v.global_position.distance_to(p), 0.05, "a parked bike stays put")
	v.set_occupied(true)
	assert_false(v.freeze, "getting on wakes it")


func test_hitting_a_wall_reports_a_crash():
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 3, 1)
	cs.shape = box
	wall.add_child(cs)
	wall.position = Vector3(0, 1.5, -40)
	add_child_autofree(wall)
	var v := _make("hatch")
	var hits := []
	v.crashed.connect(func(s, o): hits.append(s))
	await wait_physics_frames(20)
	v.input.throttle = 1.0
	await wait_physics_frames(30 * 6)
	assert_gt(hits.size(), 0, "crash reported")
	if hits.size() > 0:
		assert_gt(hits[0], 4.0)


func test_profiles_load_with_the_plan_names():
	var names := {}
	for k in VehicleProfile.kinds():
		names[k] = VehicleProfile.for_kind(k).label
	assert_eq(names.get("auto"), "Rikku auto")
	assert_eq(names.get("taxi"), "Pankhudi Deluxe taxi")
	assert_true(VehicleProfile.for_kind("auto").is_three_wheeler(), "the auto has three wheels")
	assert_false(VehicleProfile.for_kind("taxi").is_three_wheeler())


func test_auto_cruises_a_gentle_bend_on_all_three_wheels():
	var v := _make("auto")
	await wait_physics_frames(30)
	assert_true(v.is_grounded(), "three wheels down")
	v.input.throttle = 1.0
	await wait_physics_frames(30 * 6)
	v.input.steer = 0.25
	var lifted := false
	for i in 30 * 3:
		await wait_physics_frames(1)
		lifted = lifted or v.wheel_lifted
	assert_false(lifted, "a gentle bend keeps every wheel down")
	assert_false(v.tipped_over)


func test_auto_lifts_a_wheel_then_tips_over_at_full_lock():
	var v := _make("auto")
	var tips := []
	v.tipped.connect(func(): tips.append(1))
	await wait_physics_frames(30)
	v.input.throttle = 1.0
	await wait_physics_frames(30 * 15)
	assert_gt(v.speed(), v.profile.tip_flat_out, "fast enough to tip")
	v.input.steer = -1.0
	var lifted := false
	for i in 30 * 3:
		await wait_physics_frames(1)
		lifted = lifted or v.wheel_lifted
		if v.tipped_over:
			break
	assert_true(lifted, "the inner wheel lifts first")
	assert_eq(tips.size(), 1, "then it goes over")
	v.input.throttle = 0.0
	v.input.steer = 0.0
	await wait_physics_frames(30 * 1)
	assert_lt(v.global_transform.basis.y.y, 0.8, "on its side")
	await wait_physics_frames(30 * 4)
	assert_false(v.tipped_over, "set back on its wheels")
	assert_gt(v.global_transform.basis.y.y, 0.97, "upright again")


func test_taxi_body_rolls_out_of_a_turn():
	var t := _make_taxi()
	await wait_physics_frames(20)
	t.input.throttle = 1.0
	await wait_physics_frames(30 * 5)
	t.input.steer = -1.0
	await wait_physics_frames(30 * 2)
	assert_gt(t._roll, 0.01, "shell rolls to the outside of a left turn")
	assert_gt(t.global_transform.basis.y.y, 0.97, "chassis stays flat")


func test_every_vehicle_has_its_own_horn_and_the_jeep_a_siren():
	var seen := {}
	for k in VehicleProfile.kinds():
		var p := VehicleProfile.for_kind(k)
		assert_not_null(VehicleAudio.stream(p.horn), "%s horn %s exists" % [k, p.horn])
		seen[p.horn] = true
	assert_gte(seen.size(), 5, "horns differ between vehicles")
	var s := VehicleAudio.stream("siren")
	assert_not_null(s)
	assert_eq(s.loop_mode, AudioStreamWAV.LOOP_FORWARD, "siren loops")
	var v := _make("police_jeep")
	await wait_physics_frames(2)
	v.toggle_siren()
	assert_true(v.siren and v.lights.on, "horn button switches siren and lights")
	var car := _make("hatch")
	car.toggle_siren()
	assert_false(car.siren, "no siren on a hatchback")


func _tempo_run(brake_hard: bool) -> int:
	var td := TempoDeliveries.new()
	add_child_autofree(td)
	var v := _make("tempo")
	await wait_physics_frames(30)
	td.month = 12
	v.global_position = Places.pos("tapri") + Vector3(0, 0.3, 0)   # the drop is picked on the real map
	td._load(v)
	v.place(Vector3(0, 0.3, 0), Vector3(0, 0, -1))
	for c in td.crates:
		c.queue_free()
	td.crates.clear()
	td._load_at(v, Vector3(5000, 0, 5000))
	assert_true(td.active, "crates loaded")
	for i in 30:
		td.update(1.0 / 30.0, v, true)
		await wait_physics_frames(1)
	assert_eq(td.kept(), TempoDeliveries.CRATES, "crates sit on the roof at rest")
	v.input.throttle = 0.7
	for i in 30 * 5:
		td.update(1.0 / 30.0, v, true)
		await wait_physics_frames(1)
	v.input.throttle = 0.0
	v.input.brake = 1.0 if brake_hard else 0.25
	for i in 30 * 5:
		td.update(1.0 / 30.0, v, true)
		await wait_physics_frames(1)
	var k := td.kept()
	v.queue_free()
	return k


func test_tempo_crates_survive_gentle_driving():
	var k := await _tempo_run(false)
	assert_eq(k, TempoDeliveries.CRATES, "gentle stop keeps every crate")


func test_tempo_crates_slide_off_under_hard_braking():
	var k := await _tempo_run(true)
	assert_lt(k, TempoDeliveries.CRATES, "slamming the brakes loses cargo (kept %d)" % k)


func test_rider_faces_the_way_the_scooter_points():
	var p := Player.new()
	add_child_autofree(p)
	p.body.basis = Basis(Vector3.UP, 1.2)     # walked up to it from the side
	var v := _make("scooter")
	p.enter(v)
	await wait_physics_frames(2)
	var rider := -p.body.global_basis.z
	assert_gt(rider.dot(-v.global_basis.z), 0.98, "seated straight")
	p.exit_vehicle()
	assert_true(p.in_vehicle == null)
