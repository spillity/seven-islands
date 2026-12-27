extends GutTest
## Stars, races, drift trials, the street score and the small tasks.

func _runner(m: Dictionary) -> MissionRunner:
	var r := MissionRunner.new()
	r.start(m)
	return r


func _goto(time := 0.0) -> Dictionary:
	var s := {"type": "run" if time > 0.0 else "goto", "text": "Go", "pos": Vector3(100, 0, 0), "radius": 5.0}
	if time > 0.0:
		s["time"] = time
	return {"id": "t", "title": "T", "steps": [s]}


func test_a_quick_clean_mission_gets_three_stars() -> void:
	var r := _runner(_goto())
	for i in 10:
		r.tick(1.0, Vector3.ZERO, "scooter")
	r.tick(1.0, Vector3(99, 0, 0), "scooter")
	assert_eq(r.state, MissionRunner.State.DONE)
	assert_eq(r.score.stars(), 3)


func test_dawdling_and_failing_cost_a_star_each() -> void:
	var r := _runner(_goto())
	for i in 60:
		r.tick(1.0, Vector3.ZERO, "scooter")
	r.tick(1.0, Vector3(99, 0, 0), "scooter")
	assert_eq(r.score.stars(), 2)
	r = _runner(_goto(10.0))
	for i in 11:
		r.tick(1.0, Vector3.ZERO, "scooter")
	assert_eq(r.state, MissionRunner.State.FAILED)
	r.retry()
	r.tick(1.0, Vector3(99, 0, 0), "scooter")
	assert_eq(r.score.stars(), 1)


func test_every_failed_try_gives_more_time_up_to_a_limit() -> void:
	var r := _runner(_goto(20.0))
	assert_almost_eq(r.time_left, 20.0, 0.01)
	for tries in 6:
		r.tick(99.0, Vector3.ZERO, "scooter")
		r.retry()
	assert_almost_eq(r.time_left, 20.0 * (1.0 + MissionRunner.TRY_SPARE_MAX), 0.01)


func test_records_keep_the_best_of_each() -> void:
	var rec := {}
	assert_false(MissionScore.keep(rec, "a", 2, 60.0), "the first time is not a new best")
	assert_true(MissionScore.keep(rec, "a", 1, 50.0))
	assert_false(MissionScore.keep(rec, "a", 1, 70.0))
	assert_eq(rec.a.stars, 2)
	assert_almost_eq(float(rec.a.time), 50.0, 0.01)


func test_records_and_small_jobs_are_saved() -> void:
	var s := StoryState.new()
	MissionScore.keep(s.records, "home_1", 3, 42.0)
	s.small_jobs = SmallTasks.new().to_dict()
	var back := StoryState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	assert_eq(int(back.records.home_1.stars), 3)
	var t := SmallTasks.new()
	t.from_dict(back.small_jobs)
	assert_eq(t.slots.size(), 3)


func test_every_job_builds_and_its_streets_are_open() -> void:
	for j: Dictionary in StreetJobs.JOBS:
		var m := StreetJobs.mission(j.id, 22.0, 12)
		assert_false(m.is_empty(), j.id)
		if j.kind == "race":
			var s: Dictionary = m.steps[0]
			assert_gt(s.gates.size(), 5, j.id)
			assert_lt(float(s.times[0]), float(s.times[1]))
			assert_almost_eq(s.length, float(j.length), 60.0, j.id + " runs its whole length")
	var state := StoryState.new()
	assert_eq(StreetJobs.open_now(state).size(), 0, "not before Adi has wheels")
	state.completed.append(StreetJobs.AFTER)
	assert_gt(StreetJobs.open_now(state).size(), 1, "some are open in June")


func test_a_race_is_driven_gate_by_gate() -> void:
	var m := StreetJobs.mission("job_race_sea", 22.0, 12)
	var r := _runner(m)
	for i in 4:
		r.tick(1.0, m.steps[0].path[0], "hatch")
	assert_lt(r.time_left, 1.5, "the clock waits for GO")
	r.ahead = false
	for g: Vector3 in m.steps[0].gates:
		assert_eq(r.state, MissionRunner.State.RUNNING)
		r.tick(1.0, g, "hatch")
	assert_eq(r.state, MissionRunner.State.DONE)
	assert_eq(r.score.stars(), 3, "well under the three-star time")


func test_falling_off_does_not_end_a_race_at_once() -> void:
	var m := StreetJobs.mission("job_race_sea", 22.0, 12)
	var r := _runner(m)
	for i in 10:
		r.tick(1.0, m.steps[0].path[0], "")
	assert_eq(r.state, MissionRunner.State.RUNNING)
	for i in 10:
		r.tick(1.0, m.steps[0].path[0], "")
	assert_eq(r.state, MissionRunner.State.FAILED)


func test_drift_trial_stars_follow_the_points() -> void:
	for want in 4:
		var m := StreetJobs.mission("job_drift_sea")
		var s: Dictionary = m.steps[0]
		var r := _runner(m)
		r.points = float(s.points[want - 1]) if want > 0 else 10.0
		for i in int(s.time) + 5:
			r.tick(1.0, s.pos, "hatch")
		assert_eq(r.state, MissionRunner.State.DONE if want > 0 else MissionRunner.State.FAILED)
		if want > 0:
			assert_eq(r.score.stars(), want)


func test_a_long_slide_is_worth_more_than_short_ones() -> void:
	var long := DriftMeter.new()
	for i in 180:
		long.feed(1.0 / 30.0, 1.0, 12.0)
	var short := DriftMeter.new()
	var sum := 0.0
	for n in 6:
		for i in 30:
			short.feed(1.0 / 30.0, 1.0, 12.0)
		for i in 60:
			sum += short.feed(1.0 / 30.0, 0.0, 12.0)
	assert_gt(long.points, sum * 1.4)
	assert_true(long.lose(), "and hitting something loses it")
	assert_eq(long.points, 0.0)


func test_combo_multiplies_and_banks() -> void:
	var c := Chaos.new()
	watch_signals(c)
	c.add("Drift", 100)
	c.add("Close one", 50)
	assert_eq(c.total(), 300)
	c.crashed(8.0)
	assert_signal_emitted_with_parameters(c, "banked", [300])
	assert_false(c.active())
	assert_eq(Chaos.shout_for(100), [])
	assert_eq(Chaos.shout_for(1600)[0], 1500)
	c.free()


func test_a_finished_small_task_pays_and_is_replaced() -> void:
	var t := SmallTasks.new()
	watch_signals(t)
	t.best("slide", 10)
	assert_signal_not_emitted(t, "done")
	t.best("slide", 30)
	assert_signal_emitted(t, "done")
	assert_eq(t.slots.size(), 3)
	assert_false(t.slots.any(func(s: Dictionary) -> bool: return s.kind == "slide"), "a different one next")
	for s in t.slots:
		assert_ne(SmallTasks.text(s), "")
	for k: String in SmallTasks.KINDS:
		for level in 3:
			assert_false(SmallTasks.text({"kind": k, "level": level, "now": 0.0}).contains("%"), k)


func test_the_police_find_the_street_ahead_and_leave_a_gap() -> void:
	var p := PoliceChase.new()
	add_child_autofree(p)
	var map := MapData.get_map()
	var closed := 0
	for id in ["sea_curve", "grant_road", "kalbadevi", "fort_fountain", "tapri"]:
		var lane := Places.lane_near(Places.pos(id))
		p.target = lane[0]
		p._last_dir = lane[1]
		p.view_dir = -(lane[1] as Vector3)
		var on := p.ahead(100.0)
		if on.is_empty():
			continue
		assert_between(PoliceChase._flat(on.pos, p.target), 20.0, 101.0, id)
		if not p._close_street():
			continue
		closed += 1
		assert_gt(p.block.bodies.size(), 0)
		for b in p.block.bodies:
			var to := (p.block.gap - b.global_position) * Vector3(1, 0, 1)
			var right := p.block.dir.cross(Vector3.UP).normalized()
			assert_gt(absf(to.dot(right)), 2.6, id + ": a car fits through")
		var r := map.nearest_road(p.block.gap, 10.0)
		assert_lt(float(r.dist), map.e_w[r.e] * 0.5, id + ": and the gap is on the road")
		p.open_street()
	assert_gt(closed, 0)
