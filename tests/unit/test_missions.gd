extends GutTest
## Mission flow without a scene: the runner, the June mission data, the
## rhythm chart, the ZipZap generator and the save file.


func _talk_through(r: MissionRunner, choice := 0) -> void:
	while r.is_running() and r.step_type() == "talk":
		r.talk_done(choice)


func test_every_mission_is_well_formed():
	var ids := {}
	for m in MissionDefs.all():
		assert_false(ids.has(m.id), "unique id %s" % m.id)
		ids[m.id] = true
		assert_gt(m.steps.size(), 0, "%s has steps" % m.id)
		assert_true(MapData.get_map().is_land_at(m.start), "%s starts on land" % m.id)
		var mo: int = m.get("month", 6)
		assert_true(MapData.get_map().district_open(m.start, mo), "%s starts in an open district" % m.id)
		for s in m.steps:
			assert_true(s.type in ["talk", "goto", "run", "chase", "snap", "rhythm", "cutscene", "escape", "pay", "give", "shoot", "fight", "reel", "tail", "stall", "sneak", "serve", "haul"], "%s step type %s" % [m.id, s.type])
			if s.has("pos"):
				assert_true(MapData.get_map().district_open(s.pos, mo) and MapData.get_map().is_land_at(s.pos), "%s target %s is reachable in month %d" % [m.id, s.pos, mo])
	var types := {}
	for m in MissionDefs.all():
		types[m.type] = true
	assert_gte(types.size(), 5, "June has at least five mission types")


func test_only_home_1_is_available_on_a_new_game():
	var st := StoryState.new()
	var av := MissionDefs.available(st)
	assert_eq(av.size(), 1)
	assert_eq(av[0].id, "home_1")
	st.complete("home_1", 0)
	var ids: Array = MissionDefs.available(st).map(func(m): return m.id)
	assert_eq(ids.size(), 5, "home_1 opens the four strands and the story")
	assert_has(ids, "a1_juhi")


func test_goto_needs_the_right_vehicle():
	var r := MissionRunner.new()
	r.start(MissionDefs.home_1())
	_talk_through(r)
	assert_eq(r.step_type(), "goto")
	var pos: Vector3 = r.step().pos
	r.tick(0.1, pos, "")
	assert_eq(r.step_index, 1, "on foot doesn't count for 'get on your scooter'")
	r.tick(0.1, pos, "taxi")
	assert_eq(r.step_index, 1, "wrong vehicle doesn't count")
	r.tick(0.1, pos, "scooter")
	assert_eq(r.step_index, 2, "scooter counts")


func test_home_1_completes_and_records_the_choice():
	var r := MissionRunner.new()
	var done := []
	r.completed.connect(func(m): done.append(m.id))
	r.start(MissionDefs.home_1())
	_talk_through(r, 0)
	while r.is_running():
		if r.step_type() == "talk":
			r.talk_done()
		else:
			r.tick(0.1, r.step().pos, "scooter")
	assert_eq(done, ["home_1"])
	assert_true(r.flags.has("promise_aai"))
	assert_eq(r.reps, ["Home"])


func test_run_fails_when_time_runs_out():
	var r := MissionRunner.new()
	var why := []
	r.failed.connect(func(_m, reason): why.append(reason))
	r.start(MissionDefs.rider_1())
	_talk_through(r)
	assert_eq(r.step_type(), "run")
	var far := Vector3(1200, 0, 1900)
	for i in 30 * 125:
		r.tick(1.0 / 30.0, far, "scooter")
		if not r.is_running():
			break
	assert_eq(why.size(), 1, "failed once")
	assert_eq(r.state, MissionRunner.State.FAILED)


func test_chase_on_foot_catch_and_lose():
	var m := _mission([{"type": "chase", "text": "c", "path": [Vector3(700, 0, 1409)], "speed": 5.0, "catch": 2.2, "lose": 60.0}, {"type": "talk", "lines": []}])
	var r := MissionRunner.new()
	r.start(m)
	r.tick(0.1, Vector3(690, 0, 1409), "")
	assert_eq(r.step_type(), "chase", "10 m behind: still chasing")
	r.tick(0.1, Vector3(699, 0, 1409), "")
	assert_eq(r.step_type(), "talk", "caught him")
	var r2 := MissionRunner.new()
	r2.start(m)
	r2.tick(0.1, Vector3(550, 0, 1409), "")
	assert_eq(r2.state, MissionRunner.State.FAILED, "150 m behind: lost him")


func test_car_chase_needs_time_on_his_tail():
	var r := MissionRunner.new()
	r.start(MissionDefs.tapri_1())
	_talk_through(r)
	assert_true(r.step().has("car"))
	var at := r.chase_pos
	r.tick(1.0, at + Vector3(5, 0, 0), "motorbike")
	assert_eq(r.step_type(), "chase", "touching him once is not enough")
	var before := r.rattle
	r.honked_at(5.0)
	assert_gt(r.rattle, before, "the horn rattles him")
	r.tick(1.0, at + Vector3(100, 0, 0), "motorbike")
	assert_eq(r.state, MissionRunner.State.RUNNING, "dropping back is not a fail")
	for i in 80:
		r.tick(0.1, at + Vector3(5, 0, 0), "motorbike")
	assert_eq(r.step_type(), "talk", "he gives up")


func test_car_route_is_long_and_stays_in_june():
	var path: Array = MissionDefs.tapri_1().steps[1].path
	var car := CarChase.new()
	car.setup(path, null)
	assert_gt(car.length(), 1300.0)
	for p: Vector3 in path:
		assert_true(MapData.get_map().district_open(p, 6) and MapData.get_map().is_land_at(p), "route point %s" % p)
	car.free()


func test_reel_takes_and_retakes():
	var r := MissionRunner.new()
	r.start(MissionDefs.creator_1())
	_talk_through(r)
	assert_eq(r.step_type(), "goto")
	r.tick(0.1, r.step().pos, "")
	assert_eq(r.step_type(), "goto", "she has to be driven there")
	r.tick(0.1, r.step().pos, "scooter")
	_talk_through(r)
	assert_eq(r.step_type(), "reel")
	var again := []
	r.step_started.connect(func(s): again.append(s.type))
	r.reel_done(0.2)
	assert_eq(again, ["reel"], "a bad take is shot again")
	assert_true(r.is_running())
	r.reel_done(0.8)
	assert_eq(r.step_type(), "goto")


func test_reworked_missions_come_back_once_on_old_saves():
	var st := StoryState.new()
	for id in ["home_1", "tapri_1", "creator_1"]:
		st.complete(id, 0)
	var ids: Array = MissionDefs.available(st).map(func(m): return m.id)
	assert_has(ids, "tapri_1")
	assert_has(ids, "creator_1")
	st.flags["tapri_car"] = true
	st.flags["reels_ride"] = true
	ids = MissionDefs.available(st).map(func(m): return m.id)
	assert_does_not_have(ids, "tapri_1")
	assert_does_not_have(ids, "creator_1")


func test_snap_needs_aim_range_and_sight():
	var targets := []
	for i in 3:
		targets.append({"id": "t%d" % i, "name": "T%d" % i, "pos": Vector3(i * 500, 2, 0), "range": 40.0})
	var r := MissionRunner.new()
	r.start(_mission([{"type": "snap", "text": "s", "targets": targets}, {"type": "talk", "lines": []}]))
	var first: Vector3 = targets[0].pos
	var cam := first + Vector3(-20, 1, 0)
	assert_eq(r.snap_taken(cam, Vector3(0, 0, 1)).size(), 0, "looking the wrong way")
	assert_eq(r.snap_taken(cam, first - cam, func(_p): return false).size(), 0, "blocked view")
	assert_eq(r.snap_taken(first + Vector3(-80, 1, 0), Vector3(1, 0, 0)).size(), 0, "too far")
	assert_eq(r.snap_taken(cam, first - cam), ["t0"])
	for t in targets.slice(1):
		r.snap_taken(t.pos + Vector3(-10, 1, 0), Vector3(1, -0.1, 0))
	assert_eq(r.step_type(), "talk", "all three shots move the mission on")


func test_rhythm_pass_and_fail():
	var r := MissionRunner.new()
	r.start(MissionDefs.dhol_1())
	_talk_through(r)
	assert_eq(r.step_type(), "rhythm")
	r.rhythm_done(0.3)
	assert_eq(r.state, MissionRunner.State.FAILED)
	var r2 := MissionRunner.new()
	r2.start(MissionDefs.dhol_1())
	_talk_through(r2)
	r2.rhythm_done(0.8)
	assert_eq(r2.step_type(), "talk")


func test_rhythm_chart_judging():
	var c := RhythmChart.make(100.0, 8)
	assert_gt(c.notes.size(), 30)
	# perfect play
	while not c.finished():
		c.advance(1.0 / 60.0)
		for lane in 2:
			if c.due(lane):
				c.tap(lane)
	assert_gt(c.score(), 0.95, "perfect play scores ~100%")
	var idle := RhythmChart.make(100.0, 4)
	while not idle.finished():
		idle.advance(1.0 / 30.0)
	assert_eq(idle.score(), 0.0)
	assert_eq(idle.misses, idle.notes.size())
	var spam := RhythmChart.make(100.0, 4)
	spam.t = 0.5
	assert_false(spam.tap(0), "tap with no note near is not a hit")


func test_zipzap_jobs_are_reachable_and_paid():
	for seed_value in 25:
		var m := MissionDefs.zipzap_delivery(seed_value)
		var s: Dictionary = m.steps[0]
		assert_true(MapData.get_map().district_open(s.pos, 6) and MapData.get_map().is_land_at(s.pos), "drop %d inside June district: %s" % [seed_value, s.pos])
		assert_gt(s.time, 20.0)
		assert_gt(m.reward, 40)
	assert_eq(MissionDefs.zipzap_delivery(3).steps[0].pos, MissionDefs.zipzap_delivery(3).steps[0].pos, "seeded")


func test_save_round_trip():
	var st := StoryState.new()
	st.complete("home_1", 0)
	st.complete("rider_1", 120)
	st.flags["promise_aai"] = true
	st.add_rep("Home", 1)
	st.player_pos = Vector3(509, 0.2, 1346)
	st.vehicle_pos = Vector3(505, 0.3, 1330)
	st.vehicle_yaw = 1.2
	var path := "user://test_save.json"
	assert_true(st.save(path))
	var back := StoryState.load_from(path)
	assert_not_null(back)
	assert_eq(back.completed, st.completed)
	assert_eq(back.money, st.money)
	assert_eq(back.day, 3)
	assert_true(back.flags.get("promise_aai", false))
	assert_almost_eq(back.player_pos, st.player_pos, Vector3(0.01, 0.01, 0.01))
	assert_almost_eq(back.vehicle_yaw, 1.2, 0.001)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_null(StoryState.load_from("user://nope.json"))


func _mission(steps: Array) -> Dictionary:
	return {"id": "t", "title": "T", "start": Vector3.ZERO, "steps": steps}


func test_cutscene_waits_for_the_player():
	var r := MissionRunner.new()
	r.start(_mission([{"type": "cutscene", "shots": [], "lines": []}, {"type": "talk", "lines": []}]))
	assert_eq(r.step_type(), "cutscene")
	r.talk_done()
	assert_eq(r.step_type(), "cutscene", "talk_done does not skip a cutscene")
	r.cutscene_done()
	assert_eq(r.step_type(), "talk")


func test_escape_needs_heat_to_clear():
	var r := MissionRunner.new()
	r.start(_mission([{"type": "escape", "level": 2, "text": "Lose the cops"}, {"type": "talk", "lines": []}]))
	r.heat_level = 2
	r.tick(2.0, Vector3.ZERO, "")
	assert_eq(r.step_type(), "escape")
	r.heat_level = 0
	r.tick(0.5, Vector3.ZERO, "")
	assert_eq(r.step_type(), "talk")


func test_pay_asks_the_world_and_moves_on():
	var r := MissionRunner.new()
	var got := []
	r.pay_requested.connect(func(a): got.append(a))
	r.start(_mission([{"type": "pay", "amount": 1500}, {"type": "talk", "lines": []}]))
	assert_eq(got, [1500])
	assert_eq(r.step_type(), "talk")


func test_flags_gate_steps():
	var r := MissionRunner.new()
	r.global_flags = {"kept_cut": true}
	var m := _mission([
		{"type": "talk", "lines": [], "choices": [{"text": "a", "flag": "picked_a"}, {"text": "b"}]},
		{"type": "talk", "lines": [], "id": "a_only", "if_flag": "picked_a"},
		{"type": "talk", "lines": [], "id": "no_cut", "unless_flag": "kept_cut"},
		{"type": "talk", "lines": [], "id": "cut", "if_flag": "kept_cut"},
	])
	r.start(m)
	r.talk_done(1)
	assert_eq(r.step().get("id"), "cut", "skips a_only (not picked) and no_cut (has kept_cut)")
	r.talk_done()
	assert_false(r.is_running())


func test_story_has_a_final_mission_and_three_endings():
	var finals := MissionDefs.all().filter(func(m): return m.get("final", false))
	assert_eq(finals.size(), 1)
	var flags := {}
	for s in finals[0].steps:
		for c in s.get("choices", []):
			if c.has("flag"):
				flags[c.flag] = true
	for f in ["ending_family", "ending_pinto", "ending_own"]:
		assert_true(flags.has(f), "ending %s is reachable" % f)


func test_every_mission_starts_somewhere_adi_can_stand():
	var cells := {}
	for m in MissionDefs.all():
		var c := Vector2i(int(m.start.x / MapData.CELL), int(m.start.z / MapData.CELL))
		if not cells.has(c):
			cells[c] = CityCell.generate(c, 71995)
			cells[c].position = CityCell.origin(c)
			add_child_autofree(cells[c])
	await wait_physics_frames(3)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.2
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1
	for m in MissionDefs.all():
		q.transform = Transform3D(Basis.IDENTITY, Vector3(m.start.x, 1.1, m.start.z))
		var hits := get_tree().root.world_3d.direct_space_state.intersect_shape(q, 1)
		assert_true(hits.is_empty(), "%s starts inside a wall" % m.id)


func test_a_reel_needs_the_player_to_do_something():
	var pass_mark := 0.0
	for s in MissionDefs.creator_1().steps:
		if s.type == "reel":
			pass_mark = s.pass
	var reel := ReelOverlay.new()
	reel.seconds = 10.0
	reel.framed = 10.0 * 0.57      # phone held still: she drifts out about this much
	reel.zooms = 2
	assert_lt(reel.score(), pass_mark, "zooming alone is not enough")
	reel.framed = 9.0
	reel.zooms = 0
	assert_gte(reel.score(), pass_mark, "following her well passes without the zooms")
	reel.free()
