extends GutTest
## Holi and dahi handi (src/net/games/): the throw, the splash, the pyramid,
## the pot, and another computer hearing it all.

const Ground := preload("res://tests/unit/test_ground_games.gd")

var desks: Array = []


func desk(id := 1) -> Object:
	var d: Object = Ground.Desk.new(id)
	add_child_autofree(d)
	desks.append(d)
	d.link.room_age = d.t
	return d


func after_each() -> void:
	for d: Object in desks:
		d.done()
	desks.clear()


func _start(d: Object, kind: int) -> GroundMatch:
	var m: GroundMatch = HoliMatch.new() if kind == GroundGames.HOLI else HandiMatch.new()
	m.set_physics_process(false)
	d.world.add_child(m)
	m.set_up(d.games, kind, Transform3D.IDENTITY, 0.1, null)
	m._begin()
	m._grounded = true
	m._rng.seed = 5
	d.games.matches[kind] = m
	return m


func _play_out(d: Object, m: GroundMatch, until: int, secs := 400.0) -> void:
	var end: float = d.t + secs
	while m.on() and m.phase != until and d.t < end:
		d.step(m, 0.2)


func _sum(a: Array) -> int:
	return a.reduce(func(x: int, y: int) -> int: return x + y, 0)


func test_a_balloon_colours_whoever_it_bursts_beside_and_only_the_other_team() -> void:
	var d := desk()
	var m: HoliMatch = _start(d, GroundGames.HOLI)
	m.start_or_join()
	m._to(HoliMatch.PLAY)
	var me := m.my_place()
	var foe := (me + 1) % 8
	var mate := (me + 2) % 8
	for i in 8:
		m.places[i].pos = Vector3(0, 0, -30)
	m.places[foe].pos = Vector3(2, 0, -12)
	m.places[mate].pos = Vector3(2.5, 0, -12)
	m._burst({"by": me, "big": false}, Vector3(2, 0.3, -12), -1, false)
	assert_eq(m.scores[me], 1)
	assert_gt(m.paint_of[foe][HoliMatch.colour_of(me)], 0.0)
	assert_eq(m.paint_of[mate], Vector4.ZERO)
	m._burst({"by": me, "big": false}, Vector3(2, 1.0, -12), foe, false)
	assert_eq(m.scores[me], 3, "a direct hit is worth two")
	m.ammo[me] = 1
	m._throw(me, Vector3(0, 1.5, -15), Vector3(0, 0, -8), m.age())
	m._throw(me, Vector3(0, 1.5, -15), Vector3(0, 0, -8), m.age())
	assert_eq(m.balloons.size(), 1, "an empty hand throws nothing")
	assert_true(HoliMatch.screened(Vector3(-5.5, 1.0, 0), Vector3(-3.5, 1.0, 0)), "a hung cloth stops it")
	assert_false(HoliMatch.screened(Vector3(-5.5, 2.5, 0), Vector3(-3.5, 2.5, 0)), "a high one clears it")


func test_a_whole_holi_with_computer_players() -> void:
	var d := desk()
	var m: HoliMatch = _start(d, GroundGames.HOLI)
	m.start_or_join()
	_play_out(d, m, HoliMatch.RESULT)
	assert_eq(m.phase, HoliMatch.RESULT)
	assert_between(m.winner, 0, 2)
	gut.p("Holi by computers: %s" % [[m.team_score(0), m.team_score(1)]])
	assert_gt(m.team_score(0) + m.team_score(1), 30, "plenty of colour")
	_play_out(d, m, -1, 30.0)
	assert_false(m.on(), "and it packs up by itself")


func test_good_beats_build_the_pyramid_and_bad_ones_bring_it_down() -> void:
	var d := desk()
	var m: HandiMatch = _start(d, GroundGames.HANDI)
	m.start_or_join()
	m._to(HandiMatch.PLAY)
	var me := m.my_place()
	var t := GroundMatch.team(me)
	while m.level[t] < HandiMatch.TIERS:
		m.count_beats(me, 4, 0)
	assert_true(m.at_top(t))
	assert_eq(m.smasher(t), me, "a friend goes to the top")
	var falls: int = m.fell_n[t]
	while m.fell_n[t] == falls:
		m.count_beats(me, 0, 4)
	assert_eq(m.level[t], HandiMatch.TIERS - 1)
	d.step(m, HandiMatch.FALL_FOR + 0.2)
	while not m.at_top(t):
		m.count_beats(me, 2, 0)
	m._swing(t, true)
	assert_eq(m.winner, t)
	assert_eq(m.phase, HandiMatch.RESULT)


func test_water_needs_a_pot() -> void:
	var d := desk()
	var m: HandiMatch = _start(d, GroundGames.HANDI)
	m.start_or_join()
	m._to(HandiMatch.PLAY)
	var me := m.my_place()
	var them := 1 - GroundMatch.team(me)
	var before: float = m.sway[them]
	m.ask(HandiMatch.WATER)
	assert_eq(m.sway[them], before)
	m.ask(HandiMatch.TAPS, Vector3(8, 0, 1))
	assert_eq(m.pots[me], 1)
	m.ask(HandiMatch.WATER)
	assert_gt(m.sway[them], before + 0.2)
	assert_eq(m.pots[me], 0)


func test_a_whole_dahi_handi_with_computer_players() -> void:
	var broke := 0
	var long := 0.0
	for seed_no in 6:
		var d := desk()
		var m: HandiMatch = _start(d, GroundGames.HANDI)
		m._rng.seed = seed_no
		m.start_or_join()
		m._let_go(d.link.id)
		m.places[7].who = d.link.id
		_play_out(d, m, HandiMatch.RESULT)
		assert_eq(m.phase, HandiMatch.RESULT)
		assert_between(m.winner, 0, 2)
		broke += 1 if m.winner < 2 and m.level[maxi(m.winner, 0)] == HandiMatch.TIERS else 0
		long += d.t - 100.0
		gut.p("handi %d: winner %d levels %s after %d s, falls %s" % [seed_no, m.winner, m.level, d.t - 100.0, m.fell_n])
	assert_gt(broke, 3, "a pot gets broken as a rule")
	assert_between(long / 6.0, 25.0, 110.0)


func test_another_computer_hears_holi_and_handi() -> void:
	for kind: int in [GroundGames.HOLI, GroundGames.HANDI]:
		var a := desk(1)
		var m := _start(a, kind)
		m.start_or_join()
		m._op(2, GroundMatch.JOIN, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
		a.step(m, 40.0)
		var w := NetPack.Writer.new()
		m.write(w)
		gut.p("kind %d state: %d bytes" % [kind, w.size()])
		assert_lt(w.size(), 700, "small enough to send with every packet")
		var b := desk(2)
		b.link.room_age = a.t
		b.t = a.t
		var n := _start(b, kind)
		var f := NetPlayer.new()
		f.id = 1
		n.hear(NetPack.Reader.new(w.bytes()), f, a.t)
		autofree(f)
		assert_eq(n.umpire, 1)
		assert_eq(n.phase, m.phase)
		assert_eq(n.place_of(2), m.place_of(2))
		if kind == GroundGames.HOLI:
			assert_eq(n.scores, m.scores)
			assert_eq(n.bursts.size(), m.bursts.size())
		else:
			assert_eq(n.level, m.level)
