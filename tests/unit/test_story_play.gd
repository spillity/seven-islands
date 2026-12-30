extends GutTest
## The things to do in the story besides driving and talking: following a man,
## wasting a team's time, carrying what spills, answering in time, the
## hands-on games, and the short moments in the street.

var _said := []


func _run(step: Dictionary, extra := {}) -> MissionRunner:
	var r := MissionRunner.new()
	var m := {"id": "t", "steps": [step, {"type": "goto", "text": "", "pos": Vector3(9999, 0, 0), "radius": 1.0}]}
	m.merge(extra, true)
	_said = []
	r.failed.connect(func(_m, why): _said.append(why))
	r.start(m)
	return r


func _tail() -> Dictionary:
	return {"type": "tail", "text": "Follow", "path": [Vector3.ZERO, Vector3(0, 0, 50)], "near": 7.0, "far": 50.0, "spotted": "seen"}


func test_a_tail_is_done_when_the_man_arrives():
	var r := _run(_tail())
	r.velocity = Vector3(0, 0, 1.6)
	for i in 100:
		r.chase_pos = Vector3(0, 0, 14.0 + i * 0.1)
		r.tick(0.1, Vector3(0, 0, i * 0.1), "")
	assert_eq(r.suspicion, 0.0, "a decent distance behind is not suspicious")
	r.chase_at_end = true
	r.tick(0.1, Vector3(0, 0, 10), "")
	assert_eq(r.step_index, 1)


func test_moving_while_he_looks_back_gives_him_away():
	var r := _run(_tail())
	r.chase_pos = Vector3(0, 0, 15)
	r.watched = true
	r.velocity = Vector3.ZERO
	for i in 30:
		r.tick(0.1, Vector3.ZERO, "")
	assert_eq(r.suspicion, 0.0, "standing still is fine")
	r.velocity = Vector3(0, 0, 3)
	for i in 30:
		r.tick(0.1, Vector3.ZERO, "")
	assert_eq(_said, ["seen"])


func test_a_tail_can_be_lost():
	var r := _run(_tail())
	r.chase_pos = Vector3(0, 0, 60)
	r.tick(0.1, Vector3.ZERO, "")
	assert_eq(r.state, MissionRunner.State.FAILED)


func _load_step() -> Dictionary:
	return {"type": "goto", "text": "Carry", "pos": Vector3(0, 0, -900), "radius": 5.0, "load": {"name": "chai", "lost": "gone"}}


func test_a_careful_ride_keeps_the_load_and_a_wild_one_loses_it():
	var r := _run(_load_step())
	for i in 200:
		r.velocity = Vector3(0, 0, -minf(i * 0.1, 10.0))
		r.tick(1.0 / 30.0, Vector3.ZERO, "scooter")
	assert_lt(r.spill, 0.05, "pulling away gently")
	for i in 1500:
		r.velocity = Vector3(12.0 if int(i / 12.0) % 2 else -12.0, 0, 0)
		r.tick(1.0 / 30.0, Vector3.ZERO, "scooter")
	assert_eq(_said, ["gone"])


func test_a_crash_costs_some_of_the_load():
	var r := _run(_load_step())
	r.jolt(6.0)
	assert_between(r.spill, 0.1, 0.5)


func _stall() -> Dictionary:
	return {"type": "stall", "text": "Waste time", "minutes": 20.0, "spotted": "taxi!",
		"spots": [{"name": "A", "pos": Vector3(0, 0, 100), "minutes": 6.0, "lines": [["Adi", "Look."]]}]}


func test_a_sight_eats_time_and_buys_goodwill():
	var r := _run(_stall())
	var heard := []
	r.said.connect(func(l): heard.append(l[1]))
	r.suspicion = 0.5
	r.velocity = Vector3(0, 0, 10)
	r.tick(0.1, Vector3(0, 0, 95), "team_bus")
	assert_gt(r.clock, 5.9)
	assert_lt(r.suspicion, 0.2)
	assert_eq(heard, ["Look."])
	assert_true(r.next_spot(Vector3.ZERO).is_empty(), "no sight twice")


func test_the_clock_only_runs_while_the_bus_moves():
	var r := _run(_stall())
	r.velocity = Vector3.ZERO
	for i in 30:
		r.tick(0.1, Vector3(500, 0, 0), "team_bus")
	assert_eq(r.clock, 0.0)
	r.velocity = Vector3(0, 0, 10)
	for i in 700:
		r.tick(0.1, Vector3(500 + i, 0, 0), "team_bus")
	assert_eq(r.step_index, 1, "twenty minutes wasted")


func test_standing_about_makes_the_team_leave():
	var r := _run(_stall())
	for i in 300:
		r.tick(0.1, Vector3(500, 0, 0), "team_bus")
	assert_eq(_said, ["taxi!"])


func _bluff() -> Dictionary:
	var q := {"type": "talk", "timer": 6.0, "speaker": "Pinto", "spotted": "he knows", "lines": [["Pinto", "Well?"]], "choices": [
		{"text": "calm", "sus": 0.0, "then": [["Pinto", "Hm."]]}, {"text": "odd", "sus": 0.6}]}
	return q


func test_a_bluff_falls_apart_after_two_bad_answers_and_starts_again():
	var r := MissionRunner.new()
	var why := []
	r.failed.connect(func(_m, s): why.append(s))
	r.start({"id": "t", "steps": [_bluff(), _bluff(), _bluff()]})
	r.talk_done(1)
	assert_eq(r.step_index, 1)
	r.talk_done(1)
	assert_eq(why, ["he knows"])
	r.retry()
	assert_eq(r.step_index, 0, "back to the first question")
	assert_eq(r.suspicion, 0.0)


func test_the_answer_to_a_choice_is_heard_before_the_story_goes_on():
	var r := MissionRunner.new()
	r.start({"id": "t", "steps": [_bluff(), _bluff()]})
	r.talk_done(0)
	assert_eq(r.step().lines[0][1], "Hm.")
	assert_eq(r.step_index, 0)
	r.talk_done()
	assert_eq(r.step_index, 1)


func test_every_bluff_in_the_story_can_be_won_and_lost():
	var found := 0
	for m in MissionDefs.all():
		var total := 0.0
		for s in m.steps:
			if s.has("timer"):
				found += 1
				var sus: Array = s.choices.map(func(c): return float(c.get("sus", 0.0)))
				total += sus.max()
				assert_lte(sus.min(), 0.1, "%s has a calm answer" % m.id)
		if total > 0.0:
			assert_gte(total, 1.0, "%s can go wrong" % m.id)
	assert_gt(found, 5)


func _game(type: String, step: Dictionary) -> float:
	var g: MiniGame = {"sneak": SneakGame, "serve": ServeGame, "haul": HaulGame}[type].new()
	add_child_autofree(g)
	var world := Node3D.new()
	add_child_autofree(world)
	g.autoplay = true
	g.set_process(false)
	var got := [-1.0]
	g.finished.connect(func(v): got[0] = v)
	g.open(step, world, Transform3D.IDENTITY)
	for i in 30 * 150:
		g._process(1.0 / 30.0)
		if got[0] >= 0.0:
			break
	g.close()
	return got[0]


func test_every_hands_on_step_in_the_game_can_be_won():
	var steps := []
	for m in MissionDefs.all():
		steps.append_array(m.steps)
	for k in StoryMoments.KINDS:
		steps.append_array(StoryMoments.make(k, Places.pos("tapri"), 9, 3).steps)
	var seen := {}
	for s in steps:
		if s.type in StoryPlay.GAMES:
			var key: String = "%s %s" % [s.type, s.get("what", s.get("item", s.get("orders", "")))]
			if not seen.has(key):
				seen[key] = true
				assert_gte(_game(s.type, s), float(s.get("pass", 0.6)), key)
	assert_gte(seen.size(), 7, "that many different ones: %s" % [seen.keys()])


func test_every_moment_can_start_all_over_the_city():
	var map := MapData.get_map()
	for k in StoryMoments.KINDS:
		for place in ["tapri", "adi_chawl", "sea_curve"]:
			var m := StoryMoments.make(k, Places.pos(place), 9, 5)
			assert_false(m.is_empty(), k)
			assert_true(m.has("who") and m.title != "", k)
			assert_false(MissionDefs.all().any(func(o): return o.id == m.id), "not a story mission")
			for s in m.steps:
				if s.has("pos"):
					assert_true(map.is_land_at(s.pos), "%s from %s is on land" % [k, place])


func test_a_mission_can_close_behind_another():
	for m in MissionDefs.all().filter(func(x): return x.has("until")):
		var st := StoryState.new()
		st.day = (int(m.month) - MapLayout.START_MONTH) * StoryState.DAYS_PER_MONTH + 1
		for r in m.requires:
			st.complete(r, 0, 0)
		var open := func() -> Array: return MissionDefs.available(st).map(func(x): return x.id)
		assert_has(open.call(), m.id)
		st.complete(m.until, 0, 0)
		assert_does_not_have(open.call(), m.id)


func test_the_city_celebrates_before_the_last_day():
	var fin := MissionDefs.by_id("a4_visarjan")
	assert_has(fin.requires, "a4_parade")
	assert_has(MissionDefs.by_id("a4_parade").requires, "a4_bus")
	assert_true(MissionDefs.by_id("a4_parade").steps.any(func(s): return s.has("parade")))
	assert_true(fin.steps.any(func(s): return s.has("parade")))


# ------------------------------------------------------------------ the sky and the set

func _sky() -> Weather:
	var root := Node3D.new()
	add_child_autofree(root)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.sky = Sky.new()
	we.environment.sky.sky_material = ShaderMaterial.new()
	(we.environment.sky.sky_material as ShaderMaterial).shader = load("res://src/art/painted_sky.gdshader")
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.74
	root.add_child(we)
	root.add_child(sun)
	var w := Weather.new()
	root.add_child(w)
	w.setup(we.environment, sun, 6)
	w.set_process(false)
	return w


func test_rain_a_mission_asks_for_falls_and_then_clears_up():
	var w := _sky()
	assert_false(w._drops.visible, "June is dry")
	w.ask({"rain": 1.0, "flood": 0.4, "dark": 0.8}, true)
	w._process(0.1)
	assert_true(w._drops.visible and w._water.visible, "rain and water are on screen at once")
	assert_lt(w._sun.light_energy, 0.2, "the sun is behind it")
	w.release()
	for i in 200:
		w._process(0.5)
	assert_false(w._drops.visible or w._water.visible, "and it all goes away")
	assert_almost_eq(w._sun.light_energy, float(Daylight.SUN.light_energy), 0.01, "with the afternoon light back as it was")


func test_every_wet_line_in_the_story_has_rain():
	for id in ["a2_monsoon", "a2_extra", "a2_tarp", "a3_dock", "a3_paniraat"]:
		var m := MissionDefs.by_id(id)
		var most: float = m.get("weather", {}).get("rain", 0.0)
		for s in m.steps:
			most = maxf(most, s.get("weather", {}).get("rain", 0.0))
		assert_gt(most, 0.4, id)


func test_every_beat_has_people_playing_it():
	for m: Dictionary in MissionDefs.all():
		for s: Dictionary in m.steps:
			if s.type == "rhythm":
				assert_true(s.has("parade") and s.parade.who.size() >= 4, "%s: %s" % [m.id, s.text])


func test_a_mission_puts_the_crates_away_without_a_word():
	var d := TempoDeliveries.new()
	add_child_autofree(d)
	var said := []
	d.toast_fn = func(t: String, _s: float) -> void: said.append(t)
	d.active = true
	d.put_away()
	assert_false(d.active)
	d.update(0.1, null, true)
	assert_eq(said, [], "no telling off")
