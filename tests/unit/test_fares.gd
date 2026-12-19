extends GutTest
## Meter fares, Meter Down passengers and hailed rides.


func test_meter_follows_the_2026_tariff():
	assert_eq(Fares.meter("auto", 1.0), 27, "auto minimum fare")
	assert_eq(Fares.meter("auto", 1.5), 27)
	assert_eq(Fares.meter("auto", 3.5), 63, "27 + 2 km x 18.22")
	assert_eq(Fares.meter("taxi", 1.2), 33, "taxi minimum fare")
	assert_eq(Fares.meter("taxi", 5.5), 121, "33 + 4 km x 21.90")
	assert_eq(Fares.meter("auto", 3.5, 2), 79, "+25% after midnight")
	assert_eq(Fares.meter("auto", 3.5, 14), 63)
	assert_almost_eq(Fares.real_km(500.0), 1.0, 0.001, "half-scale map: 500 game m is 1 real km")


func _parked(kind: String, at: Vector3) -> Vehicle:
	var v := Vehicle.create(kind)
	add_child_autofree(v)
	v.place(at, Vector3.FORWARD)
	v.freeze = true
	return v


func test_meter_down_picks_up_drives_and_pays():
	var md := MeterDown.new()
	md.month = 6
	add_child_autofree(md)
	var pays := []
	md.paid.connect(func(f, t): pays.append([f, t]))
	var v := _parked("auto", Places.pos("tapri"))
	for i in 90:
		md.update(1.0 / 30.0, v, true)
	assert_eq(md.state, MeterDown.State.PICKUP, "someone waves")
	v.global_position = md.target
	md.update(1.0 / 30.0, v, true)
	assert_eq(md.state, MeterDown.State.RIDE, "stopping beside them picks them up")
	var trip := md.target.distance_to(md.dest)
	assert_gt(trip, 300.0, "a real trip")
	md.meter_m = trip
	md.on_bump()
	v.global_position = md.dest
	md.update(1.0 / 30.0, v, true)
	assert_eq(pays.size(), 1, "paid at the drop")
	assert_eq(pays[0][0], Fares.for_game_m("auto", trip))
	assert_eq(pays[0][1], maxi(0, int(roundf(pays[0][0] * 0.15)) - 5), "one bump costs ₹5 of the tip")


func test_meter_down_passenger_leaves_if_you_get_out():
	var md := MeterDown.new()
	add_child_autofree(md)
	var angry := []
	md.left_angry.connect(func(): angry.append(1))
	var v := _parked("taxi", Places.pos("tapri"))
	for i in 90:
		md.update(1.0 / 30.0, v, true)
	v.global_position = md.target
	md.update(1.0 / 30.0, v, true)
	assert_true(md.carrying())
	md.update(1.0 / 30.0, null, true)
	assert_eq(angry.size(), 1, "walks off without paying")
	assert_false(md.carrying())


func test_hailed_ride_drives_to_the_marker():
	var from := Places.lane_near(Places.pos("tapri"))
	var to := Places.pos("adi_chawl")
	var r := HailedRide.new()
	add_child_autofree(r)
	r.setup("auto", 0, Transform3D(Basis.looking_at(from[1], Vector3.UP), from[0]), to, 6)
	var fares := []
	r.arrived.connect(func(f): fares.append(f))
	assert_gt(r.path.size(), 2, "has a route")
	for i in 30 * 120:
		await wait_physics_frames(1)
		if fares.size() > 0:
			break
	assert_eq(fares.size(), 1, "arrives")
	assert_lt(r.position_now().distance_to(to), 30.0, "near the marker")
	assert_gte(fares[0], 27, "at least the minimum fare")


func test_skipping_a_ride_charges_the_whole_route():
	var from := Places.lane_near(Places.pos("tapri"))
	var r := HailedRide.new()
	add_child_autofree(r)
	r.setup("taxi", 0, Transform3D(Basis.looking_at(from[1], Vector3.UP), from[0]), Places.pos("zipzap_hub"), 6)
	var est := r.fare(r.remaining())
	var fares := []
	r.arrived.connect(func(f): fares.append(f))
	r.skip()
	assert_eq(fares, [est])
