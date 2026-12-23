extends GutTest
## Wanted level, police chase on the road graph, and taking traffic vehicles.


func test_heat_rises_with_crimes_and_cools_off_unseen():
	var h := Heat.new()
	h.crime(1)
	assert_eq(h.level, 1)
	assert_eq(h.bribe(), 200)
	h.crime(1)
	assert_eq(h.level, 2, "a second crime adds a level")
	assert_eq(h.bribe(), 1000)
	h.crime(3)
	h.crime(1)
	assert_eq(h.level, 3, "capped at 3")
	assert_eq(h.bribe(), 5000)
	h.tick(30.0, true)
	assert_eq(h.level, 3, "seen: no cooling")
	h.tick(59.0, false)
	assert_eq(h.level, 3)
	h.tick(1.5, false)
	assert_eq(h.level, 2, "60 s unseen drops a level")
	h.clear()
	assert_eq(h.level, 0)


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
	assert_gt(start, 100.0, "spawns out of sight")
	for i in 30 * 40:
		await wait_physics_frames(1)
		if hits.size() > 0:
			break
	assert_eq(hits.size(), 1, "caught (started %.0f m away)" % start)
	pc.set_level(0)
	assert_eq(pc.chasing(), 0, "stand down")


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
