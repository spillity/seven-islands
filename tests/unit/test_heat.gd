extends GutTest
## Wanted level, police chase on the road graph, and taking traffic vehicles.


func test_crimes_raise_the_level_but_one_bad_moment_counts_once():
	var h := Heat.new()
	h.crime(1)
	assert_eq(h.level, 1)
	h.crime(1)
	assert_eq(h.level, 1, "the same scuffle does not count twice")
	h.tick(Heat.GRACE, true)
	h.crime(1)
	assert_eq(h.level, 2, "another crime later on adds a level")
	h.crime(3)
	h.tick(Heat.GRACE, true)
	h.crime(1)
	assert_eq(h.level, 3, "capped at 3")
	assert_gt(h.bribe(), Heat.BRIBE[1])
	assert_lt(h.booth_price(), h.bribe(), "asking politely is cheaper than being caught")
	h.clear()
	assert_eq(h.level, 0)


func _lost_at(level: int, center: Vector3) -> Heat:
	var h := Heat.new()
	h.crime(level)
	h.tick(0.1, true, center)          # a cop has seen him, so control stops talking
	return h


func test_out_of_sight_they_give_up_all_at_once():
	var h := _lost_at(3, Vector3.ZERO)
	var out := Vector3(Heat.RADIUS[3] + 5.0, 0, 0)
	h.tick(30.0, true, Vector3.ZERO)
	assert_eq(h.mode, Heat.Mode.CHASE, "seen: they keep coming")
	h.tick(Heat.COOL[3] - 1.0, false, out)
	assert_eq(h.level, 3)
	assert_eq(h.mode, Heat.Mode.SEARCH)
	assert_eq(h.center, Vector3.ZERO, "they look where they last saw him")
	h.tick(1.5, false, out)
	assert_eq(h.level, 0, "from 3 straight to nothing")
	assert_true(h.gave_up)


func test_the_circle_hiding_and_a_new_ride():
	var h := _lost_at(2, Vector3.ZERO)
	h.tick(0.1, false, Vector3.ZERO)
	var inside := h.rate(Vector3(5, 0, 0))
	assert_lt(inside, 1.0, "slow while he hangs about in the circle")
	assert_eq(h.rate(Vector3(5, 0, 0), true), 1.0, "unless he is hidden")
	assert_eq(h.rate(Vector3(500, 0, 0)), 1.0)
	h.ride = 42
	h.tick(0.1, false, Vector3.ZERO)
	assert_false(h.known, "they look for the old ride")
	assert_gt(h.rate(Vector3(500, 0, 0)), 1.0, "so it goes quicker")
	h.ride = 0
	h.tick(0.1, false, Vector3.ZERO)
	assert_true(h.known, "back on it, he is what they look for again")
	h.ride = 42
	h.tick(0.1, true, Vector3.ZERO)
	assert_true(h.known, "seen on the new one")
	assert_eq(h.wanted_ride, 42)


func test_being_glimpsed_does_not_start_the_wait_over():
	var h := _lost_at(3, Vector3.ZERO)
	h.tick(12.0, false, Vector3(500, 0, 0))
	h.tick(1.0, true, Vector3(500, 0, 0))
	assert_between(h.cool_t, 5.0, 11.0)


func test_a_witness_phones_in_the_place_not_the_getaway():
	var h := Heat.new()
	h.ride = 7
	h.ride_name = "scooter"
	h.report(1, Vector3(10, 0, 0), 5.0)
	h.tick(4.0, false, Vector3(200, 0, 0))
	assert_eq(h.level, 0, "nobody has picked up yet")
	h.tick(1.5, false, Vector3(260, 0, 0))
	assert_eq(h.level, 1)
	assert_eq(h.mode, Heat.Mode.SEARCH)
	assert_eq(h.center, Vector3(10, 0, 0))
	assert_eq(h.wanted_name, "scooter")
	h.tick(Heat.COOL[1], false, Vector3(300, 0, 0))
	assert_eq(h.level, 0, "long gone")


func test_route_follows_connected_roads():
	var map := MapData.get_map()
	var a := map.node_near(Places.pos("adi_chawl"))
	var b := map.node_near(Places.pos("zipzap_hub"))
	var steps := map.route(a, b, 6)
	assert_gt(steps.size(), 2, "a route exists")
	var n := a
	for st: Vector2i in steps:
		var from := map.e_a[st.x] if st.y > 0 else map.e_b[st.x]
		assert_eq(from, n, "each step starts where the last ended")
		n = map.e_b[st.x] if st.y > 0 else map.e_a[st.x]
	assert_eq(n, b, "ends at the goal")


func test_police_drive_to_a_stopped_player_and_catch_him():
	var p := Places.lane_near(Places.pos("tapri"))[0] as Vector3
	var pc := PoliceChase.new()
	pc.month = 6
	pc.target = p
	add_child_autofree(pc)
	var hits := []
	pc.caught.connect(func(): hits.append(1))
	await wait_physics_frames(1)
	pc.set_level(1)
	assert_eq(pc.chasing(), 1, "one jeep per level")
	var start: float = pc.units[0].body.global_position.distance_to(p)
	assert_gt(start, 69.0, "never pops up next to him")
	for i in 30 * 40:
		await wait_physics_frames(1)
		if hits.size() > 0:
			break
	assert_eq(hits.size(), 1, "caught (started %.0f m away)" % start)
	pc.set_level(0)
	assert_eq(pc.chasing(), 0, "stand down")


func _chase_at(p: Vector3) -> PoliceChase:
	var pc := PoliceChase.new()
	pc.month = 6
	pc.target = p
	pc.heat = Heat.new()
	add_child_autofree(pc)
	return pc


func test_what_a_cop_can_make_out():
	var pc := _chase_at(Vector3(0, 0, -30))
	await wait_physics_frames(1)
	var fwd := Vector3.FORWARD
	assert_true(pc.can_see(Vector3.ZERO, fwd, 42.0, 0.45), "in front, 30 m off")
	assert_false(pc.can_see(Vector3.ZERO, -fwd, 42.0, 0.45), "behind his back")
	assert_false(pc.can_see(Vector3.ZERO, fwd, 20.0, 0.45), "too far")
	pc.heat.known = false
	assert_false(pc.can_see(Vector3.ZERO, fwd, 42.0, 0.45), "on something they are not looking for")
	assert_true(pc.can_see(Vector3(0, 0, -20), fwd, 42.0, 0.45), "but they know his face close up")
	pc.heat.known = true
	pc.hidden = true
	assert_false(pc.can_see(Vector3(0, 0, -20), fwd, 42.0, 0.45), "lost in the crowd")
	assert_true(pc.can_see(Vector3(0, 0, -27), fwd, 42.0, 0.45), "until they walk into him")
	pc.blind = true
	assert_false(pc.can_see(Vector3(0, 0, -27), fwd, 42.0, 0.45), "on a train")


func test_police_search_where_they_lost_him_not_where_he_is():
	var spot := Places.lane_near(Places.pos("tapri"))[0] as Vector3
	var pc := _chase_at(spot)
	pc.heat.changed.connect(pc.set_level)
	pc.heat.crime(2)
	assert_eq(pc.chasing(), 2)
	pc.heat.tick(0.1, true, spot)
	pc.heat.tick(0.1, false, spot)
	pc.target = spot + Vector3(0, 0, 900)       # long gone
	for i in 30 * 25:
		pc.heat.cool_t = 0.0
		await wait_physics_frames(1)
	var near := pc.units.filter(func(u: PoliceChase.Unit) -> bool:
		return PoliceChase._flat(u.body.global_position, spot) < Heat.RADIUS[2] + 40.0)
	assert_eq(near.size(), 2, "both nose about round the last place")
	assert_false(pc.seen)


func test_jeeps_plan_along_the_streets():
	var map := MapData.get_map()
	var pc := _chase_at(Places.lane_near(Places.pos("tapri"))[0])
	pc.heat.changed.connect(pc.set_level)
	pc.heat.crime(3)
	pc.heat.tick(1.0 / 30.0, true, pc.target)
	await wait_physics_frames(2)
	assert_eq(pc.units.size(), PoliceChase.JEEPS[3])
	for u in pc.units:
		pc._plan(u, pc.target)
		var last := u.body.global_position
		var off := 0
		for q in u.path:
			# the whole leg, not only its ends: no short cuts through a house
			for k in 5:
				off += int(map.in_building(last.lerp(q, k / 5.0), 0.0))
			last = q
		assert_gt(u.path.size(), 2, "a way there")
		assert_eq(off, 0, "all of it on the tarmac")


func test_jeeps_keep_apart():
	var p := Places.lane_near(Places.pos("tapri"))[0] as Vector3
	var pc := _chase_at(p)
	pc.heat.changed.connect(pc.set_level)
	pc.heat.crime(3)
	var least := INF
	for i in 30 * 25:
		pc.heat.tick(1.0 / 30.0, true, p)
		await wait_physics_frames(1)
		for a in pc.units:
			for b in pc.units:
				if a != b:
					least = minf(least, PoliceChase._flat(a.body.global_position, b.body.global_position))
	assert_gt(least, 3.0, "never inside one another")


func test_booths_stand_clear_of_road_and_walls():
	var map := MapData.get_map()
	var spots := PoliceBooths.spots()
	assert_gt(spots.size(), 9)
	for xf: Transform3D in spots:
		assert_true(map.off_road(xf.origin, 0.9), "%s off the road" % xf.origin)
		assert_false(map.in_building(xf.origin, 0.7), "%s clear of walls" % xf.origin)
	for month in [6, 7, 8]:
		var open := spots.filter(func(x: Transform3D) -> bool: return map.district_open(x.origin, month))
		assert_gt(open.size(), 2, "enough of them in month %d" % month)


func test_traffic_car_can_be_taken():
	var rt := RoadTraffic.new()
	add_child_autofree(rt)
	var p := Places.pos("tapri")
	rt.setup(8, 0, 4, 5, p)
	await wait_physics_frames(2)
	var c: RoadTraffic.Car = null
	for x in rt.cars:
		if x.kind != "bus" and x.body.visible:
			c = x
			break
	assert_not_null(c)
	var at := c.body.global_position
	assert_eq(rt.nearest_car(at + Vector3(1, 0, 0), 4.0), c)
	rt.hold(c, 5.0)
	await wait_physics_frames(10)
	assert_lt(c.body.global_position.distance_to(at), 0.2, "held in place")
	var was := c.kind             # the slot may respawn as something else
	var info := rt.take(c)
	await wait_physics_frames(2)
	assert_eq(info.kind, was, "the stand-in is the vehicle that was there")
	assert_gt(c.body.global_position.distance_to(at), 50.0, "its slot respawns elsewhere")
	var v := Vehicle.create(VehicleRoster.drive_kind(info.kind), info.variant)
	add_child_autofree(v)
	v.place(info.xform.origin, -info.xform.basis.z)
	assert_almost_eq(v.global_position.distance_to(at), 0.1, 0.2, "stand-in where the car was")


func test_traffic_pulls_over_for_a_siren_behind():
	var rt := RoadTraffic.new()
	add_child_autofree(rt)
	rt.setup(6, 0, 0, 9, Places.pos("tapri"))
	await wait_physics_frames(3)
	var c: RoadTraffic.Car = rt.cars[0]
	for i in 30 * 2:
		var f := -c.body.global_transform.basis.z
		rt.sirens = [{"pos": c.body.global_position - f * 15.0, "fwd": f}]
		await wait_physics_frames(1)
	assert_gt(c.pull, 0.5, "edged over to the kerb")
	assert_lte(c.speed, 2.6, "crawling")
	rt.sirens = []
	await wait_physics_frames(30 * 2)
	assert_lt(c.pull, 0.1, "back in lane once it has passed")
