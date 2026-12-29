extends GutTest
## Driving to a game together (Chalo), chai on the road, full cars and bumps.



func _rider(left: float, in_t := 0.0, car := Vector2i.ZERO) -> Chalo.Rider:
	var r := Chalo.Rider.new()
	r.left = left
	r.in_t = in_t
	r.car = car
	return r


func test_first_there_is_first_and_a_full_car_shares_its_place() -> void:
	var c: Chalo = autofree(Chalo.new())
	c.riders = {1: _rider(0, 60.0, Vector2i(1, 4)), 2: _rider(0, 60.2, Vector2i(1, 4)), 3: _rider(0, 70.0, Vector2i(3, 1)), 4: _rider(300)}
	assert_eq(c.order(), [1, 2, 3, 4])
	assert_eq(c.place(1), 1)
	assert_eq(c.place(2), 1, "the passenger came in with the driver")
	assert_eq(c.place(3), 2)
	assert_eq(c.place(4), 3)
	assert_eq([1, 2, 3, 7].map(Chalo.worth), [3, 2, 1, 1])


func test_whoever_is_nearer_leads_and_whoever_turned_back_is_out() -> void:
	var c: Chalo = autofree(Chalo.new())
	c.riders = {1: _rider(500), 2: _rider(200), 3: _rider(10)}
	c.riders[3].off = true
	assert_eq(c.order(), [2, 1])
	assert_eq(c.on_the_road(), [1, 2])


func test_awards_name_the_one_who_earned_them() -> void:
	var all := {1: _rider(0, 5.0), 2: _rider(0, 6.0), 3: _rider(0, 7.0)}
	all[1].knocks = 5
	all[2].drift = 900
	all[2].knocks = 1
	var said := Chalo.awards(all, func(id: int) -> String: return ["", "Me", "Dana", "Rohan"][id])
	assert_eq(said, ["Most sideways: Dana", "Dent king: Me, 5 knocks", "Not a scratch: Rohan"])
	assert_eq(Chalo.awards({1: all[1]}, func(_id: int) -> String: return ""), [], "nobody to compare with")


func test_seats_hold_different_people() -> void:
	for kind: String in ["scooter", "auto", "taxi", "hatch", "police_jeep"]:
		var v: Vehicle = add_child_autofree(Vehicle.create(kind))
		var at := [Vector3.ZERO]
		for i in Companion.seats(v):
			at.append(Companion.friend_seat(v, i))
		assert_gt(at.size(), 2, kind)
		for i in at.size():
			for k in i:
				assert_gt(at[i].distance_to(at[k]), 0.3, "%s seats %d and %d" % [kind, i, k])


func test_a_bump_moves_the_car_and_does_not_count_as_a_second_crash() -> void:
	var floor_ := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_.add_child(cs)
	add_child_autofree(floor_)
	var v: Vehicle = add_child_autofree(Vehicle.create("hatch"))
	v.place(Vector3(0, 0.3, 0), Vector3.FORWARD)
	v.set_occupied(true)
	for i in 20:
		await get_tree().physics_frame
	var crashes := []
	v.crashed.connect(func(s: float, _o: Node) -> void: crashes.append(s))
	v.shoved(Vector3(0, 0, -6), 0.5, v.global_position + Vector3(0.4, 0.4, 1.8))
	for i in 6:
		await get_tree().physics_frame
	assert_lt(v.global_position.z, -0.5, "it sets off")
	assert_eq(crashes, [])


func test_a_nudged_picture_goes_back_to_the_truth() -> void:
	var g := Vector3(4, 0, 0)
	assert_almost_eq(Online.nudged(g, 0.0).x, 0.0, 0.01)
	assert_almost_eq(Online.nudged(g, 0.25).x, 1.0, 0.01)
	assert_almost_eq(Online.nudged(g, 0.7).x, 0.0, 0.01)
	assert_almost_eq(Online.nudged(g, 9.0).x, 0.0, 0.01)
