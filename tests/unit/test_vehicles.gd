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
	t.occupied = true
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
	assert_gt(kmh, 70.0, "reaches 70 km/h in 20 s (got %.1f)" % kmh)
	assert_lt(kmh, 85.0, "top speed about 80 km/h (got %.1f)" % kmh)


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
	v.occupied = true
	return v


func test_every_vehicle_settles_and_drives():
	for kind in Vehicle.SPECS:
		var v := _make(kind)
		await wait_physics_frames(45)
		assert_true(v.is_grounded(), "%s on its wheels" % kind)
		v.input.throttle = 1.0
		await wait_physics_frames(30 * 8)
		var kmh := v.speed() * 3.6
		var top: float = v.spec.top_speed * 3.6
		assert_gt(kmh, top * 0.6, "%s gets going (%.0f of %.0f km/h)" % [kind, kmh, top])
		assert_lt(kmh, top * 1.1, "%s respects top speed" % kind)
		assert_gt(v.global_transform.basis.y.y, 0.97, "%s upright" % kind)
		v.queue_free()
		await wait_physics_frames(2)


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
