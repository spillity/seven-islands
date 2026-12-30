extends GutTest
## How people walk: planted feet, varied styles, the crowd's pose textures and
## Adi's weight (starting, stopping, turning).

const SHOE := 0.06


## Lowest point and contact point of one foot in a pose, model space.
func _foot(p: Dictionary, heads: Array[Vector3], bone: int) -> Array:
	var m := Gait.matrices(p, heads)[bone]
	var a := heads[bone]
	var heel := m * Vector3(a.x, 0, a.z + 0.05 * Gait.leg_scale(heads))
	var ball := m * Vector3(a.x, 0, a.z - 0.115 * Gait.leg_scale(heads))
	return [heel, ball]


func test_planted_feet_do_not_slide_or_sink():
	for pair in [["male", "easy"], ["male", "adi_brisk"], ["male_heavy", "heavy"], ["female", "w_easy"], ["male_old", "old_shuffle"]]:
		var heads := Humanoid.rest_heads(pair[0])
		var s := Gait.style(pair[1])
		var span := Gait.stride(pair[1], heads)
		var worst := 0.0
		for n in 40:
			var ph := n / 40.0
			var now := _foot(Gait.walk_pose(ph, pair[1], heads), heads, 16)
			for q: Vector3 in now:
				assert_gt(q.y, -0.02, "%s foot under the ground at %.2f" % [pair[1], ph])
			# flat on the ground in mid-stance: must travel back at ground speed
			if ph > float(s.duty) * 0.25 and ph < float(s.duty) * 0.4:
				var then := _foot(Gait.walk_pose(ph + 0.01, pair[1], heads), heads, 16)
				worst = maxf(worst, absf((then[1].z - now[1].z) - span * 0.01))
		assert_lt(worst, 0.002, "%s planted foot slides" % pair[1])


func test_knees_and_elbows_bend_in_every_style():
	var heads := Humanoid.rest_heads("male")
	for st: String in Gait.STYLES:
		var most := 0.0
		for n in 16:
			var p := Gait.walk_pose(n / 16.0, st, heads)
			var shin: Quaternion = p["L_LowerLeg"]
			most = maxf(most, shin.get_angle())
			for b in p:
				if b != "_pos":
					assert_true((p[b] as Quaternion).is_finite() and (p[b] as Quaternion).is_normalized(), "%s %s" % [st, b])
		assert_gt(most, deg_to_rad(25), "%s knee" % st)


## Nobody creeps along on bent knees: the leg one stands on is nearly straight
## as the body passes over it, as it is in real walking.
func test_the_standing_leg_is_nearly_straight():
	for body: String in Gait.WALKS_FOR:
		var heads := Humanoid.rest_heads(body)
		for st: String in Gait.WALKS_FOR[body]:
			var least := PI
			for n in range(5, 16):
				var p := Gait.walk_pose(n / 32.0, st, heads)
				least = minf(least, (p["L_LowerLeg"] as Quaternion).get_angle())
			assert_lt(rad_to_deg(least), 25.0, "%s %s" % [body, st])


func test_a_street_of_people_walks_many_ways():
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var walks := {}
	for v in Humanoid.VARIANTS:
		walks[Humanoid.street_outfit(v, rng)["walk"]] = true
	assert_gt(walks.size(), 11, "walking styles among the street NPCs")


func test_crowd_pose_texture_matches_the_skeleton():
	var heads := Humanoid.rest_heads("female")
	var pt := Crowd._pose_texture("female")
	var img: Image = (pt[0] as ImageTexture).get_image()
	assert_eq(img.get_width(), 60)
	assert_eq(img.get_height(), Crowd.styles_of("female").size() * (Gait.KEYS + 1))
	var row := 2 * (Gait.KEYS + 1) + 8
	var want := Gait.matrices(Gait.pose(8.0 / Gait.KEYS, Crowd.styles_of("female")[2], heads), heads)[15]
	var px := img.get_pixel(15 * 3 + 1, row)
	assert_almost_eq(px.a, want.origin.y, 0.01)
	assert_almost_eq(px.g, want.basis.y.y, 0.01)


func _crowd_on_map() -> Crowd:
	var c := Crowd.new()
	add_child_autofree(c)
	# a street open in June, whatever number the map gives it
	var map := MapData.get_map()
	var e := 0
	while map.edge_length(e) < 60.0 or not map.walk_side_ok(e, 1.0) or not map.district_open(map.edge_point(e, 30.0), 6):
		e += 1
	c.setup(285, 3, map.edge_point(e, 30.0), true, 6)
	return c


func test_crowd_walkers_are_out_of_step_and_keep_their_feet():
	var c := _crowd_on_map()
	for i in 30:
		c.update_crowd(1.0 / 30.0, c.focus)
	var speeds := {}
	var phases := {}
	for i in c.count:
		phases[int(c._phase[i] * 10.0)] = true
		speeds[int(c._vel[i].length() * 10.0)] = true
	assert_eq(phases.size(), 10, "steps spread over the whole cycle")
	assert_gt(speeds.size(), 7, "many different paces")
	# nobody jumps: position moves only as fast as the velocity says
	var before := c._pos.duplicate()
	var fresh := c._lead.duplicate()
	c.update_crowd(1.0 / 30.0, c.focus)
	var jumped := 0
	for i in c.count:
		if before[i] != Vector3.ZERO and before[i].distance_to(c._pos[i]) > 0.3:   # zero: only now given a place
			jumped += 1
	assert_lt(jumped, 3)
	assert_gt(Array(fresh).filter(func(x): return x >= 0).size(), 4, "some walk in pairs")


func test_a_standing_pair_stays_put_and_faces_each_other():
	var c := _crowd_on_map()
	c.update_crowd(0.03, c.focus)
	var who := -1
	for i in c.count:
		if c._mate[i] >= 0 and c._hop[i] <= 0.0:
			who = i
			break
	assert_gt(who, -1)
	var pal := c._mate[who]
	c._speed[who] = 0.0
	c._next[who] = 999.0        # and not tempted by a shop
	for i in 120:
		c.update_crowd(1.0 / 30.0, c.focus)
	var at := c._pos[pal]
	var way := c._yaw[pal]
	for i in 120:
		c.update_crowd(1.0 / 30.0, c.focus)
	assert_lt(at.distance_to(c._pos[pal]), 0.1, "no circling")
	assert_almost_eq(angle_difference(way, c._yaw[pal]), 0.0, 0.2)


func test_shooting_one_of_a_pair_leaves_the_other_walking():
	var c := _crowd_on_map()
	c.update_crowd(0.03, c.focus)
	var who := -1
	for i in c.count:
		# one of the pairs on the street: some still wait for a place
		if c._mate[i] >= 0 and c._pos[c._mate[i]].distance_to(c.focus) < 500.0:
			who = i
			break
	assert_gt(who, -1)
	var pal := c._mate[who]
	c.remove_walker(who)
	assert_eq(c._lead[pal], -1)
	var at := c._pos[pal]
	c.update_crowd(0.03, c.focus)
	assert_lt(at.distance_to(c._pos[pal]), 0.5)


func _adi() -> Player:
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	add_child_autofree(floor_body)
	var p := Player.new()
	add_child_autofree(p)
	return p


func test_adi_gets_up_to_speed_stops_and_turns_with_weight():
	var p := _adi()
	await wait_physics_frames(3)
	p.input.move = Vector2(0, 1)
	p.input.sprint = true
	await wait_physics_frames(3)
	var early := p.velocity.length()
	assert_between(early, 0.2, 3.5, "not at full sprint at once")
	await wait_physics_frames(40)
	assert_almost_eq(Vector2(p.velocity.x, p.velocity.z).length(), Player.SPRINT, 0.3)
	# sharp left at a run: always moves the way he faces
	p.input.move = Vector2(-1, 0)
	await wait_physics_frames(5)
	var v := Vector3(p.velocity.x, 0, p.velocity.z)
	assert_gt(v.normalized().dot(-p.body.global_basis.z), 0.97, "no sideways slide")
	var at := p.global_position
	p.input.move = Vector2.ZERO
	await wait_physics_frames(30)
	assert_lt(p.velocity.length(), 0.6)
	assert_lt(p.global_position.distance_to(at), 1.9, "stops within two steps")


func test_adi_jumps_from_standing_and_running():
	var p := _adi()
	await wait_physics_frames(5)
	watch_signals(p)
	for run in [false, true]:
		p.input.move = Vector2(0, 1) if run else Vector2.ZERO
		p.input.sprint = run
		await wait_physics_frames(40)
		var from := p.global_position
		p.input.jump = true
		var top := 0.0
		var ticks := 0
		for i in 60:
			await wait_physics_frames(1)
			top = maxf(top, p.global_position.y - from.y)
			ticks += 1
			if i > 5 and p.is_on_floor():
				break
		assert_between(top, 0.7, 1.0, "clears a low wall")
		assert_lt(ticks, 50, "comes down again")
		assert_true(p.body.jumper().active, "knees give on landing")
		if run:
			assert_gt(from.distance_to(p.global_position), 2.8, "carries his speed over a gap")
	assert_signal_emit_count(p, "landed", 2)
	await wait_physics_frames(60)
	assert_false(p.body.jumper().active)
	# held in the air: one press is one jump
	p.input.jump = true
	await wait_physics_frames(12)
	p.jump()
	await wait_physics_frames(3)
	assert_lt(p.global_position.y, 1.0, "no second jump in the air")


func _slab(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = size
	b.add_child(cs)
	b.position = at
	add_child_autofree(b)


func test_adi_walks_up_kerbs_and_stairs_without_jumping():
	# the footpath starts at z = -2 and is as high as the city's kerbs
	_slab(Vector3(0, MapData.KERB_H * 0.5, -52), Vector3(100, MapData.KERB_H, 100))
	var p := _adi()
	for run in [false, true]:
		for deg in [0, 30, 60, 75]:
			p.global_position = Vector3(0, 0.0, -1.0)
			p.velocity = Vector3.ZERO
			p.input.move = Vector2.ZERO
			await wait_physics_frames(6)
			var a := deg_to_rad(deg)
			p.input.move = Vector2(sin(a), cos(a))
			p.input.sprint = run
			var flew := false
			var drawn := p.body.global_position.y
			var hop := 0.0
			var still := 0
			var tick := Engine.get_physics_frames()
			for i in 90:
				await wait_physics_frames(1)
				var ticks := maxi(1, Engine.get_physics_frames() - tick)
				tick += ticks
				flew = flew or not p.on_ground()
				hop = maxf(hop, absf(p.body.global_position.y - drawn) / ticks)
				drawn = p.body.global_position.y
				still += int(i > 15 and p.velocity.length() < 1.0)
			var what := "%s, %d degrees off square" % ["running" if run else "walking", deg]
			assert_almost_eq(p.global_position.y, MapData.KERB_H, 0.03, "on the footpath, " + what)
			assert_almost_eq(p.body.position.y, 0.0, 0.001, "the body caught up, " + what)
			assert_false(flew, "feet never leave the ground, " + what)
			assert_eq(still, 0, "never held up, " + what)
			assert_lt(hop, 0.1, "drawn as a step, not a jump of the picture, " + what)


func test_adi_climbs_stairs_but_not_walls():
	for i in 4:
		_slab(Vector3(0, 0.1 * (i + 1), -12.0 - 0.35 * i), Vector3(4, 0.2 * (i + 1), 20))
	_slab(Vector3(20, 0.25, -12), Vector3(4, 0.5, 20))              # knee-high wall
	_slab(Vector3(30, 0.075, -12), Vector3(4, 0.15, 20))            # a wall right on the kerb
	_slab(Vector3(30, 1.0, -12.05), Vector3(4, 2.0, 20))
	var p := _adi()
	for want in [[0.0, 0.8], [20.0, 0.0], [30.0, 0.0]]:
		p.global_position = Vector3(want[0], 0, -1.0)
		p.input.move = Vector2.ZERO
		await wait_physics_frames(6)
		p.input.move = Vector2(0, 1)
		var top := 0.0
		for i in 90:
			await wait_physics_frames(1)
			top = maxf(top, p.global_position.y)
		assert_almost_eq(top, want[1], 0.03, "at x %d" % want[0])


func test_adi_can_stop_turn_back_or_jump_at_a_kerb():
	_slab(Vector3(0, MapData.KERB_H * 0.5, -52), Vector3(100, MapData.KERB_H, 100))
	var p := _adi()
	for what in ["stop", "back", "jump"]:
		p.global_position = Vector3(0, 0, -1.0)
		p.input.move = Vector2.ZERO
		await wait_physics_frames(6)
		p.input.move = Vector2(0, 1)
		for i in 60:
			await wait_physics_frames(1)
			if p.global_position.y > 0.1:
				break
		p.input.move = Vector2(0, -1) if what == "back" else Vector2.ZERO
		p.input.jump = what == "jump"
		var top := 0.0
		for i in 45:
			await wait_physics_frames(1)
			top = maxf(top, p.global_position.y)
		assert_almost_eq(p.global_position.y, 0.0 if what == "back" else MapData.KERB_H, 0.03, what)
		assert_true(p.is_on_floor(), what + ": stands on something")
		if what == "jump":
			assert_gt(top, 0.8, "the jump still works half way up")
