extends GutTest
## Auto football and the Baraat Express (src/net/games/auto_football.gd,
## baraat.gd): the ball off an auto, the cake, the road blocks, whole games run
## by the umpire alone, and what goes on the line.

const Roam := preload("res://tests/unit/test_roam_games.gd")

var _own: Array = []


func after_each() -> void:
	for n: Object in _own:
		n.free()
	_own.clear()


func _game(m: GroundMatch, kind: int, id := 1) -> GroundMatch:
	var online := Online.new()
	var link := NetLink.new()
	link.id = id
	link.room_age = 100.0
	online.link = link
	var w := Roam.City.new()
	online.world = w
	w.player = Player.new()
	w.add_child(w.player)
	w.add_child(w.cam)
	w.add_child(w.hud)
	w.cam.camera = Camera3D.new()
	w.cam.add_child(w.cam.camera)
	add_child_autofree(w)
	var g := GroundGames.new()
	g.online = online
	g.world = w
	_own.append_array([g, online, link])
	w.add_child(m)
	m.set_up(g, kind, Transform3D.IDENTITY, 1.0 if m is AutoFootball else 0.1, null)
	m._begin()
	m._rng.seed = 7
	return m


func _run(m: GroundMatch, secs: float, until := -1) -> void:
	for i in ceili(secs * 30.0):
		m.link.room_age += 1.0 / 30.0
		m._rule(1.0 / 30.0)
		if m.phase == until or not m.on():
			return


func _heard(a: GroundMatch, b: GroundMatch) -> void:
	b.link.room_age = a.age()
	var f := NetPlayer.new()
	f.id = 1
	f.process_mode = Node.PROCESS_MODE_DISABLED
	b.world.add_child(f)
	b.online.friends[1] = f
	var w := NetPack.Writer.new()
	a.write(w)
	var r := NetPack.Reader.new(w.bytes())
	b.hear(r, f, b.age())
	assert_false(r.bad)
	assert_eq(r.left(), 0, "read to the end")


# ------------------------------------------------------------------ auto football

func test_an_auto_sends_the_ball_the_way_it_goes() -> void:
	var ball := Vector3(0, AutoFootball.BALL_R, -2.3)
	var v := AutoFootball.strike(Vector3.ZERO, 0.0, Vector3(0, 0, -10), ball, Vector3.ZERO)
	assert_lt(v.z, -12.0, "faster than the auto")
	assert_lt(absf(v.x), 0.5)
	assert_between(v.y, 0.5, 6.0, "and a little up")
	assert_eq(AutoFootball.strike(Vector3.ZERO, 0.0, Vector3(0, 0, -10), Vector3(0, 1, -6), Vector3.ZERO), Vector3.INF, "not there yet")
	assert_eq(AutoFootball.strike(Vector3.ZERO, 0.0, Vector3(0, 0, 5), ball, Vector3.ZERO), Vector3.INF, "driving away from it")
	var side := AutoFootball.strike(Vector3.ZERO, 0.0, Vector3(6, 0, 0), Vector3(1.5, 1.05, 0), Vector3.ZERO)
	assert_gt(side.x, 5.0)


func test_a_match_of_computer_autos_has_goals_and_an_end() -> void:
	var sum := 0
	for s in 4:
		var m: AutoFootball = _game(AutoFootball.new(), GroundGames.AUTO_FOOTBALL)
		m._rng.seed = s
		m.open()
		m._let_go(1)
		m.places[7].who = 1                  # I stand still in the corner
		var out := 0
		while m.on() and m.phase != AutoFootball.RESULT and m.age() < 800.0:
			_run(m, 1.0, AutoFootball.RESULT)
			for i in 6:
				out += int(absf(m.places[i].pos.x) > AutoFootball.HALF.x or absf(m.places[i].pos.z) > AutoFootball.HALF.y)
		assert_eq(m.phase, AutoFootball.RESULT)
		assert_eq(out, 0, "inside the boards")
		assert_between(m.played, 179.0, 245.0)
		gut.p("%d-%d after %.0f s" % [m.goals[0], m.goals[1], m.played])
		sum += m.goals[0] + m.goals[1]
		_run(m, 20.0)
		assert_false(m.on(), "over by itself")
	assert_between(sum, 4, 60)


func test_auto_football_goes_on_when_the_umpire_leaves() -> void:
	var a: AutoFootball = _game(AutoFootball.new(), GroundGames.AUTO_FOOTBALL)
	a.open()
	a.places[1].who = 2
	_run(a, 40.0)
	a.goals = [2, 1]
	var b: AutoFootball = _game(AutoFootball.new(), GroundGames.AUTO_FOOTBALL, 2)
	_heard(a, b)
	assert_eq(b.goals, [2, 1])
	assert_eq(b.phase, a.phase)
	assert_almost_eq(b.time_left(), a.time_left(), 0.1)
	b.gone(1)
	assert_true(b.ruling())
	_run(b, 320.0, AutoFootball.RESULT)
	assert_eq(b.phase, AutoFootball.RESULT)
	b.online.friends.clear()


# ------------------------------------------------------------------ baraat

func test_the_way_to_the_wedding() -> void:
	for k in RaceCourse.BARAAT.size():
		var c := RaceCourse.get_course(k, RaceCourse.BARAAT)
		assert_gt(c.ahead(c.finish - 50.0, 420.0).size(), 1, "the mini map shows the last stretch")
		assert_eq(c.ahead(c.finish + 5.0, 420.0).size(), 0, "and nothing for an escort past the door")
		gut.p("%s %.0f m" % [c.title, c.length])
		assert_between(c.length, 900.0, 2600.0, c.title)
		assert_eq(c.gates, [c.finish] as Array[float])
		for i in c.pts.size():
			assert_lt(absf(c.bend[i]), 0.45, c.title)
			assert_true(MapData.get_map().is_land_at(Vector3(c.pts[i].x, 0, c.pts[i].y)))
		var b := Baraat.blocks_of(c)
		assert_between(b.size(), 4, 20)
		for q in b.size():
			assert_between(b[q][0], RaceCourse.START + 40.0, c.finish - 40.0)
			if q > 0:
				assert_gt(b[q][0] - b[q - 1][0], 100.0)
	assert_eq(RaceCourse.get_course(0).title, RaceCourse.ALL[0].title, "the races keep their own")


## Drives the cake with one push after another: [the worst lean].
func _worst(pushes: Array) -> float:
	var at := Vector2.ZERO
	var v := Vector2.ZERO
	var most := 0.0
	for p: Array in pushes:
		for i in int(p[1] * 30.0):
			var n := Baraat.swing(at, v, p[0], 1.0 / 30.0)
			at = n[0]
			v = n[1]
			most = maxf(most, at.length())
	return most


func test_the_cake_stands_a_careful_driver_and_no_other() -> void:
	assert_lt(_worst([[Vector2(0, -4), 3.0], [Vector2(4, 0), 2.0], [Vector2.ZERO, 3.0]]), Baraat.FALLS, "pulling away and a bend")
	assert_lt(_worst([[Vector2(0, 6), 1.5], [Vector2.ZERO, 3.0]]), Baraat.FALLS, "firm brakes")
	assert_gt(_worst([[Vector2(9, 0), 0.5], [Vector2(-9, 0), 0.8]]), Baraat.FALLS, "swinging about")
	assert_gt(_worst([[Vector2(0, 240), 0.034], [Vector2.ZERO, 2.0]]), Baraat.FALLS, "into something at 8 m/s")
	assert_eq([Baraat.stars(false, true, 5), Baraat.stars(true, false, 2), Baraat.stars(true, true, 3), Baraat.stars(true, true, 4)], [0, 1, 2, 3])


func test_a_baraat_with_computer_escorts_gets_there() -> void:
	var m: Baraat = _game(Baraat.new(), GroundGames.BARAAT)
	m.open()
	_run(m, 30.0, Baraat.GRID)
	assert_eq(m.driver, m.my_place())
	assert_eq(m.players().size(), 4)
	m.course = m.course_of(m.course_no)
	assert_gt(m.course.grid(m.grid_no(2))[0].distance_to(m.course.grid(m.grid_no(m.driver))[0]), 3.0)
	_run(m, 60.0, Baraat.RACE)
	var me := m.driver
	var waited := 0.0
	while m.phase == Baraat.RACE and m.age() < 900.0:       # I drive up to whatever is in the way
		var k := m.next_block(m.runs[me].s)
		if m.started():
			if k >= 0 and m.blocks()[k][0] - m.runs[me].s < 6.0:
				waited += 1.0 / 30.0
				if m.blocks()[k][1] == Baraat.COWS and fmod(waited, 1.0) < 0.04:
					m._told(me, Baraat.CLEAR, Vector3.ZERO, Vector3.ZERO, 0.0, k)
			else:
				m.runs[me].s += 10.0 / 30.0
		if m.runs[me].s >= m.course.finish and m.runs[me].fin == 0.0:
			m._told(me, CityRace.DONE, Vector3.ZERO, Vector3.ZERO, m.age(), 0)
		_run(m, 0.03)
	gut.p("%s: %.0f s of %.0f, waited %.0f s, %d tiers, cleared %s" % [m.course.title, m.runs[me].fin - m.go_t, m.limit(), waited, m.tiers, m.cleared])
	assert_eq(m.phase, m.result_phase())
	assert_true(m.arrived())
	assert_true(m.in_time())
	assert_lt(waited, 40.0, "the escorts were there in time")
	assert_eq(m.cleared.count(0), 0)
	assert_eq(m.cleared.count(100), 0, "nobody had to get bored")
	m._op(1, GroundMatch.START, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
	assert_eq(m.phase, GroundMatch.GATHER)
	assert_eq(m.tiers, Baraat.TIERS)


func test_the_wheel_goes_round_and_to_whoever_is_left() -> void:
	var a: Baraat = _game(Baraat.new(), GroundGames.BARAAT)
	a.open()
	a.places[3].who = 2
	_run(a, 30.0, Baraat.GRID)
	var first := a.driver
	a.course = a.course_of(a.course_no)
	a._to(Baraat.RACE)
	a.go_t = a.age()
	a.runs[first].s = 400.0
	a._told(first, Baraat.CLEAR, Vector3.ZERO, Vector3.ZERO, 0.0, 1)
	assert_eq(a.helped(first), 1)
	a._told(3, Baraat.LOST_TIER, Vector3.ZERO, Vector3.ZERO, 0.0, 2)
	assert_eq(a.tiers, 5 if first != 3 else 2, "only the driver drops cake")
	a._told(first, Baraat.LOST_TIER, Vector3.ZERO, Vector3.ZERO, 0.0, 4)
	a.crow_t = a.age()
	var b: Baraat = _game(Baraat.new(), GroundGames.BARAAT, 2)
	_heard(a, b)
	assert_eq([b.driver, b.tiers, b.cleared], [a.driver, 4, a.cleared])
	assert_almost_eq(b.crow_t, a.crow_t, 0.01)
	b.course = b.course_of(b.course_no)
	b.runs[first].s = 400.0
	b.gone(1)
	assert_true(b.ruling())
	assert_eq(b.driver, 3, "the friend who is left drives")
	assert_almost_eq(b.runs[3].s, 400.0, 0.1, "from where it stood")
	b._again()
	_run(b, 30.0, Baraat.GRID)
	assert_eq(b.driver, 3)
	a._again()
	a.places[3].who = 2
	a._pick_field()
	assert_ne(a.driver, first, "somebody else's turn")
	b.online.friends.clear()


func test_crows_cost_a_tier_unless_they_are_shooed() -> void:
	var m: Baraat = _game(Baraat.new(), GroundGames.BARAAT)
	m.open()
	m.places[3].who = 2
	_run(m, 30.0, Baraat.GRID)
	m.course = m.course_of(m.course_no)
	m._to(Baraat.RACE)
	m.go_t = m.age()
	m._run_it(0.0)
	m.crow_t = m.age()
	m._save_at = 0.0
	_run(m, Baraat.RAID + 0.2)
	assert_eq(m.tiers, 4)
	m.crow_t = m.age()
	var other := 3 if m.driver != 3 else m.my_place()
	m._told(other, Baraat.SHOO, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
	assert_eq(m.crow_t, 0.0)
	assert_eq(m.tiers, 4)


func test_every_game_has_a_key_to_drive_to_it() -> void:
	assert_eq(Chalo.KEYS.size(), Chalo.KEY_NAMES.length())
	assert_gte(Chalo.KEYS.size(), GroundGames.AT.size() + 3, "the grounds, and the three that go through the city")
