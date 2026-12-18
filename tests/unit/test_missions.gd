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
		assert_true(MapData.get_map().district_open(m.start, 6), "%s starts in the June district" % m.id)
		for s in m.steps:
			assert_true(s.type in ["talk", "goto", "run", "chase", "snap", "rhythm"], "%s step type %s" % [m.id, s.type])
			if s.has("pos"):
				assert_true(MapData.get_map().district_open(s.pos, 6) and MapData.get_map().is_land_at(s.pos), "%s target %s is reachable in June" % [m.id, s.pos])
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
	assert_eq(MissionDefs.available(st).size(), 4, "home_1 opens the four strands")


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


func test_chase_catch_and_lose():
	var r := MissionRunner.new()
	r.start(MissionDefs.tapri_1())
	_talk_through(r)
	assert_eq(r.step_type(), "chase")
	r.chase_pos = Vector3(700, 0, 1409)
	r.tick(0.1, Vector3(690, 0, 1409), "")
	assert_eq(r.step_type(), "chase", "10 m behind: still chasing")
	r.tick(0.1, Vector3(699, 0, 1409), "")
	assert_eq(r.step_type(), "talk", "caught him")
	var r2 := MissionRunner.new()
	r2.start(MissionDefs.tapri_1())
	_talk_through(r2)
	r2.chase_pos = Vector3(800, 0, 1409)
	r2.tick(0.1, Vector3(650, 0, 1409), "")
	assert_eq(r2.state, MissionRunner.State.FAILED, "150 m behind: lost him")


func test_snap_needs_aim_range_and_sight():
	var r := MissionRunner.new()
	r.start(MissionDefs.creator_1())
	_talk_through(r)
	assert_eq(r.step_type(), "snap")
	var tapri: Vector3 = r.step().targets[2].pos
	var cam := tapri + Vector3(-20, 1, 0)
	assert_eq(r.snap_taken(cam, Vector3(0, 0, 1)).size(), 0, "looking the wrong way")
	assert_eq(r.snap_taken(cam, tapri - cam, func(_p): return false).size(), 0, "blocked view")
	assert_eq(r.snap_taken(tapri + Vector3(-80, 1, 0), Vector3(1, 0, 0)).size(), 0, "too far")
	assert_eq(r.snap_taken(cam, tapri - cam), ["tapri"])
	assert_eq(r.snapped.size(), 1)
	for t in r.step().targets:
		if not r.snapped.has(t.id):
			r.snap_taken(t.pos + Vector3(-10, 1, 0), Vector3(1, -0.1, 0))
	assert_eq(r.step_type(), "goto", "all three shots move the mission on")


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
