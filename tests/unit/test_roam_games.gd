extends GutTest
## City races and the local train dash (src/net/games/city_race.gd, train_dash.gd):
## courses that can be raced, trains that can be caught, whole games run by the
## umpire alone, and what goes on the line.


class Streets:                     ## no traffic, no friends' vehicles
	var cars: Array = []
	var limit := 10


class Rails:
	var trains := TrainService.new()


class City:
	extends "res://tests/unit/test_ground_games.gd".World
	var traffic := Streets.new()
	var transit: Rails
	func _focus() -> Vector3: return Vector3(-9000, 0, -9000)      # nobody to draw


var _own: Array = []


func after_each() -> void:
	for n: Object in _own:
		n.free()
	_own.clear()


func _game(m: RoamMatch, kind: int, id := 1) -> RoamMatch:
	var online := Online.new()
	var link := NetLink.new()
	link.id = id
	link.room_age = 100.0
	online.link = link
	var w := City.new()
	online.world = w
	w.player = Player.new()
	w.add_child(w.player)
	w.add_child(w.cam)
	w.add_child(w.hud)
	w.cam.camera = Camera3D.new()
	w.cam.add_child(w.cam.camera)
	w.transit = Rails.new()
	for l in TransitNet.get_net().lines:
		w.transit.trains.profiles.append(w.transit.trains._build_profile(l))
	add_child_autofree(w)
	var g := GroundGames.new()
	g.online = online
	g.world = w
	_own.append_array([g, online, link, w.transit.trains])
	w.add_child(m)
	m.set_up(g, kind, Transform3D.IDENTITY, 0.1, null)
	m._begin()
	m._rng.seed = 7
	return m


## The umpire's part only: nobody to draw and no me to move.
func _run(m: RoamMatch, secs: float, until := -1) -> void:
	for i in ceili(secs * 30.0):
		m.link.room_age += 1.0 / 30.0
		m._rule(1.0 / 30.0)
		if m.phase == until:
			return


func test_every_course_can_be_driven() -> void:
	for k in RaceCourse.ALL.size():
		var c := RaceCourse.get_course(k)
		assert_between(c.length, 1200.0, 3000.0, c.title)
		assert_eq(c.gates[-1], c.finish)
		assert_gt(c.crates.size(), 4)
		var gap := 0.0
		var bend := 0.0
		var off := 0
		for i in c.pts.size() - 1:
			gap = maxf(gap, c.pts[i].distance_to(c.pts[i + 1]))
			bend = maxf(bend, absf(c.bend[i]))
			if not MapData.get_map().is_land_at(Vector3(c.pts[i].x, 0, c.pts[i].y)):
				off += 1
		assert_lt(gap, 5.0, c.title + " has no hole in it")
		assert_lt(bend, 0.45, c.title + " has no corner nobody can take")
		assert_eq(off, 0, c.title + " stays on land")
		var was := 0.0
		for s in range(5, int(c.length) - 5, 40):
			var on := c.along(c.at(s, 1.0)[0], was)
			assert_almost_eq(on.x, float(s), 1.5)
			was = on.x


func test_a_race_is_run_and_won_by_the_computer_players() -> void:
	var m: CityRace = _game(CityRace.new(), GroundGames.RACE)
	m.open()
	m._told(m.my_place(), CityRace.VOTE, Vector3.ZERO, Vector3.ZERO, 0.0, 2)
	_run(m, 30.0, CityRace.GRID)
	assert_eq(m.course_no, 1, "the only vote")
	assert_eq(m.players().size(), m.crew())
	m.course = RaceCourse.get_course(m.course_no)
	_run(m, 470.0, m.result_phase())
	assert_eq(m.phase, m.result_phase())
	var me := m.my_place()
	assert_true(m.runs[me].out, "I never set off")
	assert_eq(m.order()[-1], me)
	for i: int in m.players():
		if i != me:
			assert_between(m.runs[i].fin - m.go_t, 60.0, 260.0)
	m._op(m.link.id, GroundMatch.START, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
	assert_eq(m.phase, GroundMatch.GATHER, "go again")
	assert_eq(m.my_place(), me)


func test_peels_and_horns_find_somebody() -> void:
	var m: CityRace = _game(CityRace.new(), GroundGames.RACE)
	m.open()
	m._pick_field()
	m._to(CityRace.RACE)
	m.go_t = 50.0
	m.course = RaceCourse.get_course(0)
	var other: int = m.players().filter(func(i: int) -> bool: return i != m.my_place())[0]
	m.runs[other].s = 20.0
	m._told(m.my_place(), CityRace.HORN, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
	assert_almost_eq(m.runs[other].hit, m.age(), 0.1)
	assert_eq(m.runs[other].by - 1, m.my_place())
	m._told(m.my_place(), CityRace.DROP, Vector3(5, 0, 5), Vector3.ZERO, 0.0, 0)
	assert_eq(m.peels.size(), 1)
	m._told(m.my_place(), CityRace.SLIPPED, Vector3.ZERO, Vector3.ZERO, 0.0, m.peels[0][0])
	assert_eq(m.peels.size(), 0)
	assert_gt(m.runs[m.my_place()].hit, 0.0)
	var n := [0, 0]
	for k in 100:
		n[0] += 1 if CityRace.pull(1, 5, k / 100.0) == CityRace.KELA else 0
		n[1] += 1 if CityRace.pull(5, 5, k / 100.0) == CityRace.KELA else 0
	assert_gt(n[0], n[1] * 2, "the leader is given little to catch up with")


func test_there_is_always_a_train_soon() -> void:
	var m: TrainDash = _game(TrainDash.new(), GroundGames.DASH)
	var worst := 0.0
	for t in range(0, 2400, 37):
		m.link.room_age = float(t)
		assert_true(m._pick_train(9.0))
		worst = maxf(worst, m.go_t - t)
		assert_gte(m.go_t - t, 8.9)
		assert_almost_eq(m.train_speed(m.arr(0) + 0.5), 0.0, 0.01, "it stands when they are off")
		assert_almost_eq(m.x_of(m.door_dist(TrainDash.Q_MOST, m.arr(0) + 1.0), 0), 44.9, 8.0)
		assert_gt(m.arr(1), m.dep(0) + 25.0)
		assert_gt(m.arr(2), m.dep(1) + 25.0)
		assert_gt(m.score(0).size() + m.score(1).size(), 14)
	assert_lt(worst, 75.0, "nobody waits long")


func test_metres_of_a_dash_are_the_same_both_ways() -> void:
	var m: TrainDash = _game(TrainDash.new(), GroundGames.DASH)
	for t: float in [10.0, 300.0, 700.0, 1100.0]:
		m.link.room_age = t
		m._pick_train(9.0)
		for j in 3:
			var s := m.dist(j, 20.0)
			var at := m.measure(m.spot_at(s, 6.5))
			assert_almost_eq(at.x, s, 0.5)
			assert_almost_eq(at.y, 6.5, 0.2)
			assert_eq(m.platform_of(s), j)
		# a door really is where the run says it is
		var q := 7
		var dr := m.door(q)
		var car := m._trains().car_xform(m.li, m._train(m.arr(0) + 1.0), dr[0])
		var d := m.measure(car * Vector3(-m.dir * 1.8, 1.0, dr[1]))
		assert_almost_eq(d.x, m.door_dist(q, m.arr(0) + 1.0), 0.8)
		assert_between(d.y, 3.0, 4.6, "on the platform's side")


func test_a_dash_is_run_and_won_by_the_computer_players() -> void:
	var m: TrainDash = _game(TrainDash.new(), GroundGames.DASH)
	m.open()
	_run(m, 30.0, TrainDash.RUN_P)
	var me := m.my_place()
	_run(m, m.dep(0) - m.age() + 5.0)
	var aboard := m.players().filter(func(i: int) -> bool: return m.doors[i] > 0)
	assert_gt(aboard.size(), 2, "most of them caught it")
	var taken := aboard.map(func(i: int) -> int: return m.doors[i])
	for d: int in taken:
		assert_eq(taken.count(d), 1, "one to a door")
	_run(m, 400.0, m.result_phase())
	assert_eq(m.phase, m.result_phase())
	assert_true(m.runs[me].out)
	for i: int in m.players():
		if i != me:
			assert_between(m.runs[i].fin, m.arr(2) - 8.0, m.arr(2) + 45.0)


func test_a_seat_is_given_to_one_and_a_streak_moves_you_up() -> void:
	var m: TrainDash = _game(TrainDash.new(), GroundGames.DASH)
	m.open()
	m._pick_field()
	m._pick_train(9.0)
	m._to(TrainDash.RUN_P)
	var p := m.players()
	m._told(p[0], TrainDash.BOARD, Vector3.ZERO, Vector3.ZERO, 0.0, 6)
	m._told(p[1], TrainDash.BOARD, Vector3.ZERO, Vector3.ZERO, 0.0, 6)
	assert_eq(m.doors[p[0]], 7)
	assert_eq(m.doors[p[1]], 6, "the next one back")
	m._told(p[1], TrainDash.LEAP, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
	assert_eq(m.doors[p[1]], 8, "past whoever hangs there")
	m._told(p[0], TrainDash.BOARD, Vector3.ZERO, Vector3.ZERO, 0.0, 250)
	assert_eq(m.doors[p[0]], 7)
	m._told(p[0], TrainDash.OFF, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
	assert_eq(m.doors[p[0]], 0)


func test_everybody_hears_the_same_and_somebody_else_can_go_on() -> void:
	for kind: int in [GroundGames.RACE, GroundGames.DASH]:
		var a := _game(CityRace.new() if kind == GroundGames.RACE else TrainDash.new(), kind)
		a.open()
		a.places[3].who = 2
		_run(a, 200.0, 1)
		if a is CityRace:
			(a as CityRace).course = RaceCourse.get_course((a as CityRace).course_no)
			(a as CityRace)._drop_peel(Vector3(3, 0, 4))
			a._to(CityRace.RACE)
			a.go_t = a.age()
		_run(a, 25.0)
		a.runs[3].fin = 77.5
		var b := _game(CityRace.new() if kind == GroundGames.RACE else TrainDash.new(), kind, 2)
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
		assert_eq(b.field, a.field)
		assert_eq(b.phase, a.phase)
		assert_almost_eq(b.go_t, a.go_t, 0.01)
		assert_almost_eq(b.runs[3].fin, 77.5, 0.01)
		if a is TrainDash:
			assert_eq((b as TrainDash).doors, (a as TrainDash).doors)
			assert_eq([(b as TrainDash).li, (b as TrainDash).k, (b as TrainDash).dir], [(a as TrainDash).li, (a as TrainDash).k, (a as TrainDash).dir])
		else:
			assert_eq((b as CityRace).peels.size(), (a as CityRace).peels.size())
			(b as CityRace).course = RaceCourse.get_course((b as CityRace).course_no)
		for i: int in b.players():
			b.runs[i].s = a.runs[i].s
		b.gone(1)
		assert_true(b.ruling(), "the friend who is left runs it now")
		_run(b, 440.0, b.result_phase())
		assert_eq(b.phase, b.result_phase())
		b.online.friends.clear()


func test_rubbish_on_the_line_is_not_believed() -> void:
	var m: TrainDash = _game(TrainDash.new(), GroundGames.DASH, 2)
	var f := NetPlayer.new()
	f.id = 1
	_own.append(f)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for k in 60:
		var bytes := PackedByteArray()
		for i in rng.randi_range(0, 260):
			bytes.append(rng.randi() % 256)
		m.hear(NetPack.Reader.new(bytes), f, m.age())
		assert_lt(m.li, 3)
		assert_between(m.st0 + m.dir * 2, 0, m._line().stations.size() - 1)


func test_every_platform_of_a_dash_can_be_run_along() -> void:
	var m: TrainDash = _game(TrainDash.new(), GroundGames.DASH)
	var seen := {}
	for t in range(0, 480, 9):
		m.link.room_age = float(t)
		m._pick_train(9.0)
		for j in 3:
			var key := "%s %s %d" % [m._line().id, m._station(j).id, m.dir]
			assert_false(TrainDash.SHUT.has(key), key)
			assert_ne(key, "dock nal_bazaar -1", "its platform is on the other line")
			seen[key] = true
		assert_eq(m.start_x(2), TrainDash.LINE_X, "everybody has to get off at the last one")
	assert_gt(seen.size(), 9, "not the same few every time")


func test_the_view_turns_with_a_platform_that_bends() -> void:
	var m: TrainDash = _game(TrainDash.new(), GroundGames.DASH)
	var player: Player = m.world.player
	m.li = 1                                   # Nal Bazaar bends by 26 degrees
	m.dir = 1
	m.st0 = 2
	var g := m.grid(0)
	var p := m.spot_at(g.x, g.y)
	var f := m.way(g.x)
	m.world.cam.yaw = atan2(-f.x, -f.z)
	m.world.input.move = Vector2(0, 1)
	player.velocity = f * 5.0
	for k in 700:                              # straight ahead, whichever way that is now
		p += Basis(Vector3.UP, m.world.cam.yaw) * Vector3.FORWARD * 0.25
		player.global_position = p
		var at := m.measure(p)
		m._keep_on(at, m.x_of(at.x, 0), player, 1.0 / 30.0)
		p = player.global_position
		assert_between(at.y, TrainDash.EDGE + 0.3, m.wide(0, m.x_of(at.x, 0)))
	assert_gt(m.x_of(m.measure(p).x, 0), 80.0)
