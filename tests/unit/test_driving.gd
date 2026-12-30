extends GutTest
## How vehicles feel: weight, lean, brakes, slides and what a hit does.

class SaddleEye extends Node:
	var v: Vehicle
	var p: Player
	var worst := 0.0
	var most := 0.0

	func _ready() -> void:
		process_physics_priority = 100

	func _physics_process(_d: float) -> void:
		most = maxf(most, absf(v.lean))
		# his hips against the saddle as it is drawn, leaned and all
		var saddle := v._shell.global_transform * (v.profile.seat as Vector3)
		worst = maxf(worst, (p.global_transform * Vector3(0, p.body.seat_height(), 0)).distance_to(saddle))


func before_each():
	var pad := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000, 2, 3000)
	cs.shape = box
	cs.position.y = -1.0
	pad.add_child(cs)
	add_child_autofree(pad)


func _on(kind: String, x := 0.0) -> Vehicle:
	var v := Vehicle.create(kind)
	add_child_autofree(v)
	v.place(Vector3(x, 0.3, 0), Vector3.FORWARD)
	v.set_occupied(true)
	return v


func _launch(v: Vehicle, speed: float) -> void:
	v.linear_velocity = Vector3(0, 0, -speed)


func test_adi_stays_on_the_saddle_when_the_scooter_leans():
	var v := _on("scooter")
	var p := Player.new()
	add_child_autofree(p)
	p.enter(v)
	await wait_physics_frames(30)
	_launch(v, 12.0)
	v.input.throttle = 0.6
	v.input.steer = 1.0
	var eye := SaddleEye.new()      # looks at the end of each tick, once everything has moved
	eye.v = v
	eye.p = p
	add_child_autofree(eye)
	await wait_physics_frames(60)
	assert_gt(eye.most, 0.35, "it really leans (%.2f rad)" % eye.most)
	assert_lt(eye.worst, 0.03, "hips stay on the saddle (worst %.3f m off)" % eye.worst)


func test_bikes_lean_first_and_turn_with_the_lean():
	var v := _on("motorbike")
	await wait_physics_frames(30)
	_launch(v, 14.0)
	v.input.steer = 1.0
	await wait_physics_frames(3)
	assert_gt(v.lean, 0.03, "tips to the right at once")
	assert_lt(absf(v.angular_velocity.y), 0.2, "but does not snap round")
	await wait_physics_frames(30)
	var lat := absf(v.angular_velocity.y) * v.speed()
	assert_almost_eq(rad_to_deg(atan(lat / 9.8)), rad_to_deg(absf(v.lean)), 6.0, "lean balances the turn")


func test_vehicles_have_weight():
	var kinds := ["scooter", "taxi", "hatch", "bada_sahab", "hathi"]
	var row := {}
	for i in kinds.size():
		row[kinds[i]] = _on(kinds[i], i * 30.0)
	await wait_physics_frames(30)
	for k in row:
		row[k].input.throttle = 1.0
	await wait_physics_frames(90)
	assert_gt(row.bada_sahab.speed(), row.hatch.speed())
	assert_gt(row.hatch.speed(), row.taxi.speed(), "the old taxi is slower off the line")
	assert_gt(row.taxi.speed(), row.hathi.speed() * 1.3, "a loaded truck lumbers")
	for k in row:
		row[k].input.throttle = 0.0
		_launch(row[k], 11.0)
	await wait_physics_frames(60)
	for k in row:
		assert_between(row[k].speed(), 7.0, 10.0, "%s slows by itself off the throttle" % k)
		_launch(row[k], 11.0)
		row[k].input.brake = 1.0
	var stop := {}
	var from := {}
	for k in row:
		from[k] = row[k].global_position
	for i in 150:
		await wait_physics_frames(1)
		for k in row:
			if not stop.has(k) and row[k].speed() < 0.5:
				stop[k] = row[k].global_position.distance_to(from[k])
				row[k].input.brake = 0.0
	assert_eq(stop.size(), kinds.size(), "all stop")
	assert_lt(stop.hatch, stop.taxi, "modern brakes beat drums")
	assert_lt(stop.taxi, stop.hathi * 1.1)


func test_handbrake_throws_the_tail_out():
	var grip := _on("hatch")
	var slide := _on("hatch", 80.0)
	await wait_physics_frames(30)
	var most := [0.0, 0.0]
	for v in [grip, slide]:
		_launch(v, 15.0)
		v.input.steer = 1.0
	slide.input.handbrake = true
	for i in 40:
		await wait_physics_frames(1)
		for k in 2:
			var v: Vehicle = [grip, slide][k]
			most[k] = maxf(most[k], absf(v.linear_velocity.dot(v.global_basis.x)))
	assert_gt(most[1], most[0] + 2.0, "slides %.1f m/s sideways against %.1f" % [most[1], most[0]])
	assert_gt(slide.global_basis.y.y, 0.97)
	slide.input.steer = 0.0
	await wait_physics_frames(120)
	assert_lt(slide.linear_velocity.length(), 1.0, "and holds it at a standstill, no reversing")


func test_the_handbrake_alone_is_weaker_than_the_brakes_and_runs_straight():
	var foot := _on("hatch")
	var cable := _on("hatch", 80.0)
	await wait_physics_frames(30)
	_launch(foot, 13.0)
	_launch(cable, 13.0)
	foot.input.brake = 1.0
	cable.input.handbrake = true
	await wait_physics_frames(36)
	assert_lt(foot.speed(), 5.0, "the pedal stops it")
	assert_between(cable.speed(), 7.5, 11.0, "locked back wheels only drag")
	assert_lt(absf(cable.global_position.x - 80.0), 0.3, "no swerve without steering")


func test_a_handbrake_tap_swings_the_tail_and_the_car_catches_it():
	for kind in ["hatch", "taxi", "shehzada"]:
		var v := _on(kind)
		await wait_physics_frames(30)
		_launch(v, 13.0)
		v.input.steer = 1.0
		v.input.handbrake = true
		await wait_physics_frames(15)
		var slide := absf(v.linear_velocity.dot(v.global_basis.x))
		v.input.steer = 0.0
		v.input.handbrake = false
		v.input.throttle = 1.0
		await wait_physics_frames(60)
		var turned := absf(rad_to_deg(v.global_rotation.y))
		assert_gt(slide, 1.0, "%s slides" % kind)
		assert_between(turned, 15.0, 100.0, "%s comes round without spinning" % kind)
		assert_lt(absf(v.linear_velocity.dot(v.global_basis.x)), 0.5, "%s has straightened out" % kind)
		assert_gt(v.speed(), 6.0, "%s drives on" % kind)
		v.free()


func test_a_car_turns_about_its_back_wheels_when_parking():
	var v := _on("taxi")
	await wait_physics_frames(30)
	v.input.throttle = 0.25
	v.input.steer = 1.0
	await wait_physics_frames(75)
	var rear := v.global_basis * Vector3(0, 0, 1.3 - v.center_of_mass.z)
	var at := v.linear_velocity + v.angular_velocity.cross(rear)
	assert_gt(v.speed(), 0.8)
	assert_lt(absf(at.dot(v.global_basis.x)), v.speed() * 0.12, "the back axle follows, it does not swing out")


func test_a_quick_tap_of_the_key_nudges_the_car():
	for kind in ["taxi", "hatch", "scooter"]:
		var v := _on(kind)
		await wait_physics_frames(30)
		_launch(v, 11.0)
		v.input.throttle = 0.5
		var hands := 0.0
		for i in 45:
			hands = v.ramp_steer(hands, 1.0 if i < 4 else 0.0, 1.0 / 30.0)
			v.input.steer = hands
			await get_tree().physics_frame      # GUT's own wait can take two
		assert_between(absf(rad_to_deg(v.global_rotation.y)), 1.5, 9.0, "%s changes its line" % kind)
		assert_lt(absf(v.angular_velocity.y), 0.05, "%s then runs straight" % kind)
		v.free()


func test_a_parked_scooter_is_knocked_along_not_a_wall():
	var car := _on("hatch")
	var parked := _on("scooter")
	parked.place(Vector3(0, 0.3, -12), Vector3.RIGHT)
	parked.set_occupied(false)
	await wait_physics_frames(45)
	assert_true(parked.freeze, "parked")
	var was := parked.global_position
	_launch(car, 11.0)
	await wait_physics_frames(45)
	assert_gt(parked.global_position.distance_to(was), 1.0, "shoved down the road")
	assert_true(parked.global_position.is_finite())


func test_people_go_down_and_light_knocks_get_up():
	var slow := Victim.new()
	slow.setup(0)
	add_child_autofree(slow)
	slow.spawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	var fast := Victim.new()
	fast.setup(1)
	add_child_autofree(fast)
	fast.spawn(Transform3D(Basis.IDENTITY, Vector3(5, 0.05, 0)))
	await wait_physics_frames(5)
	assert_eq(slow.knock_down(13.0, Vector3(0, 20, -60), Vector3(0, 0, 5)), "downed")
	assert_eq(fast.knock_down(130.0, Vector3(0, 40, -200), Vector3(5, 0, 5)), "dead")
	for i in 180:
		await wait_physics_frames(1)
		slow.tick(1.0 / 30.0)
	assert_true(slow.is_alive(), "back on their feet")
	assert_false(fast.is_alive())


func test_vehicle_covers_whoever_it_hits():
	var v := _on("scooter")
	await wait_physics_frames(20)
	assert_true(v.covers(Vector3(0, 0, -1.0)), "someone at the front wheel")
	assert_false(v.covers(Vector3(2.0, 0, 0)), "someone two metres to the side")
	v.linear_velocity = Vector3(0, 0, -10)
	v.lose_momentum(60.0)
	assert_between(v.speed(), 7.0, 8.5, "a scooter loses speed, it doesn't stop dead")


func test_a_knocked_traffic_car_moves_and_eases_back():
	var t := RoadTraffic.new()
	add_child_autofree(t)
	t.setup(4, 0, 0, 5, Places.pos("tapri"))
	await wait_physics_frames(5)
	var c := t.cars[0]
	var was := c.body.global_position
	t.on_hit(c.body, Vector3(1, 0, 0), 9.0)
	await wait_physics_frames(20)
	assert_between(c.shove.length(), 0.3, 1.6)
	assert_gt(c.body.global_position.distance_to(was), 0.2, "pushed as it is hit, not later")


func test_traffic_loops_round_at_a_dead_end():
	var t := RoadTraffic.new()
	add_child_autofree(t)
	t.setup(1, 0, 0, 5, Places.pos("tapri"))
	await wait_physics_frames(2)
	var c := t.cars[0]
	while c.turning or t._map.e_oneway[c.e]:
		t._spawn(c, 20.0)
	t.focus = c.body.global_position
	var e := c.e
	var dir := c.dir
	t._start_u_turn(c)
	var yaw := c.body.global_rotation.y
	var worst := 0.0
	for i in 300:
		await wait_physics_frames(1)
		worst = maxf(worst, absf(angle_difference(yaw, c.body.global_rotation.y)))
		yaw = c.body.global_rotation.y
		if not c.turning:
			break
	assert_false(c.turning, "gets round")
	assert_eq([c.e, c.dir], [e, -dir], "heads back up the same road")
	assert_lt(worst, 0.9, "turns, does not flip")


func test_a_held_drift_keeps_its_angle_and_never_spins():
	for kind in ["hatch", "taxi", "auto", "tempo"]:
		var v := _on(kind)
		await wait_physics_frames(30)
		_launch(v, minf(13.0, v.profile.top_speed * 0.95))
		v.input.steer = 1.0
		v.input.throttle = 1.0
		v.input.handbrake = true
		var most := 0.0
		for i in 90:
			await get_tree().physics_frame
			var u := v.speed()
			if u > 3.0:
				most = maxf(most, absf(atan2(v.linear_velocity.dot(v.global_basis.x), u)))
		assert_between(most, v.profile.drift_angle * 0.6, v.profile.drift_angle * 1.25, "%s holds its angle" % kind)
		assert_false(v.tipped_over, "%s stays on its wheels" % kind)
		assert_gt(v.speed(), 0.0, "%s still goes forwards" % kind)
		v.input.handbrake = false
		v.input.steer = 0.0
		await wait_physics_frames(15)
		assert_lt(absf(v.linear_velocity.dot(v.global_basis.x)), 1.0, "%s is back in line half a second later" % kind)
		v.free()


func test_steering_the_other_way_links_one_drift_into_the_next():
	var v := _on("hatch")
	await wait_physics_frames(30)
	_launch(v, 15.0)
	v.input.throttle = 1.0
	v.input.handbrake = true
	v.input.steer = 1.0
	await wait_physics_frames(24)
	assert_true(v.drift.on)
	assert_eq(v.drift.way, -1.0)
	v.input.steer = -1.0
	await wait_physics_frames(30)
	assert_true(v.drift.on, "without straightening up in between")
	assert_eq(v.drift.way, 1.0)
	assert_gt(v.drift.nose, 0.4)


func test_strong_steering_turns_tighter_than_soft():
	var turned := []
	for s in [0.8, 1.25]:
		var v := _on("hatch")
		await wait_physics_frames(30)
		Vehicle.steer_strength = s
		_launch(v, 14.0)
		v.input.throttle = 0.5
		v.input.steer = 1.0
		await wait_physics_frames(30)
		turned.append(absf(v.global_rotation.y))
		v.free()
	Vehicle.steer_strength = 1.0
	assert_gt(turned[1], turned[0] * 1.2)
