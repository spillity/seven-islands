extends GutTest
## Kite fighting, carrom and fishing for friends (src/net/games/): the strings,
## the coins, the line, and whole games played by computer players in seconds.

const Ground := preload("res://tests/unit/test_ground_games.gd")

var desks: Array = []


func desk(id := 1) -> Ground.Desk:
	var d := Ground.Desk.new(id)
	add_child_autofree(d)
	desks.append(d)
	d.link.room_age = d.t
	return d


func after_each() -> void:
	for d: Ground.Desk in desks:
		d.done()
	desks.clear()


func start(d: Ground.Desk, m: GroundMatch, kind: int) -> GroundMatch:
	d.world.add_child(m)
	m.set_up(d.games, kind, Transform3D(Basis(Vector3.UP, GroundGames.AT[kind][1]), GroundGames.AT[kind][0]), 0.1, null)
	m._begin()
	m._grounded = true
	m._rng.seed = 5
	d.games.matches[kind] = m
	return m


## The umpire's word, as it goes over the line, to another computer.
func tell(from: GroundMatch, to: GroundMatch) -> void:
	var f := NetPlayer.new()
	f.id = from.link.id
	var w := NetPack.Writer.new()
	from.write(w)
	var r := NetPack.Reader.new(w.bytes())
	to.hear(r, f, from.age())
	assert_false(r.bad, "all of it could be read")
	assert_eq(r.left(), 0, "and nothing was left")
	f.free()


func play_out(d: Ground.Desk, m: GroundMatch, until: int, secs: float) -> void:
	var end := d.t + secs
	while m.on() and m.phase != until and d.t < end:
		d.step(m, 0.5)
	assert_eq(m.phase, until)


# ------------------------------------------------------------------ kites

func test_strings_cross_only_when_a_kite_is_on_the_other_side() -> void:
	assert_eq(KiteMatch.crossing(0, Vector2(0, 20), 3, Vector2(5, 20)), -1.0, "side by side")
	assert_gt(KiteMatch.crossing(0, Vector2(6, 20), 3, Vector2(1, 20)), 0.0, "crossed over")
	assert_eq(KiteMatch.crossing(0, Vector2(6, 30), 3, Vector2(1, 8)), -1.0, "far above it")


func test_hauling_across_an_idle_string_cuts_it() -> void:
	var idle := KiteMatch.Kite.new()
	var fast := KiteMatch.Kite.new()
	fast.v = Vector2(16, 0)
	fast.hold = KiteMatch.PULL
	assert_gt(KiteMatch.saw(fast) * KiteMatch.suffers(idle), KiteMatch.saw(idle) * KiteMatch.suffers(fast) * 3.0)
	var easy := KiteMatch.Kite.new()
	easy.hold = KiteMatch.DHEEL
	assert_lt(KiteMatch.suffers(easy), KiteMatch.suffers(idle), "letting out saves it")


func test_a_kite_stays_in_the_sky() -> void:
	var k := KiteMatch.Kite.new()
	for i in 600:
		KiteMatch.fly(k, Vector2(1, 1) if i < 300 else Vector2(-1, -1), KiteMatch.PULL, i / 30.0, 1.0 / 30.0)
		assert_true(KiteMatch.SKY.grow(0.01).has_point(k.p))


func test_a_whole_kite_fight() -> void:
	var d := desk()
	var m: KiteMatch = start(d, KiteMatch.new(), GroundGames.KITES)
	m.start_or_join()
	play_out(d, m, KiteMatch.RESULT, 200.0)
	var cuts := 0
	for k in m.kites:
		cuts += k.cuts
	gut.p("cuts %d, points %s" % [cuts, m.kites.map(func(k: KiteMatch.Kite) -> int: return k.points())])
	assert_between(cuts, 8, 60)
	d.step(m, 12.0)
	assert_false(m.on())


func test_kites_over_the_line() -> void:
	var a := desk(1)
	var b := desk(2)
	var ma: KiteMatch = start(a, KiteMatch.new(), GroundGames.KITES)
	var mb: KiteMatch = start(b, KiteMatch.new(), GroundGames.KITES)
	ma.start_or_join()
	play_out(a, ma, KiteMatch.PLAY, 20.0)
	a.step(ma, 40.0)
	b.t = a.t
	b.link.room_age = a.t
	tell(ma, mb)
	for i in 8:
		assert_eq(mb.kites[i].points(), ma.kites[i].points())
		if i != ma.my_place():
			assert_lt(mb.kites[i].p.distance_to(ma.kites[i].p), 0.02)
	assert_eq(mb.loose.size(), ma.loose.size())


# ------------------------------------------------------------------ carrom

func test_the_board_is_laid_out_without_coins_in_each_other() -> void:
	var at := CarromSim.opening()
	assert_eq(at.size(), 19)
	for i in 19:
		for j in range(i + 1, 19):
			assert_gt(at[i].distance_to(at[j]), CarromSim.COIN_R * 2.0)


func test_the_same_strike_ends_the_same_and_stays_on_the_board() -> void:
	for n in 12:
		var a := CarromSim.new()
		var b := CarromSim.new()
		var v := Vector2.UP.rotated((n - 6) * 0.11) * (2.0 + n * 0.27)
		a.start(CarromSim.opening(), Vector2(0.1, CarromMatch.LINE), v)
		b.start(CarromSim.opening(), Vector2(0.1, CarromMatch.LINE), v)
		a.run_to(20.0, 99999)
		while b.moving:                    # in dribs and drabs, as on a slow computer
			b.run_to(b.steps * CarromSim.DT + 0.071, 40)
		assert_eq(a.board(), b.board())
		assert_lt(a.steps * CarromSim.DT, 6.0, "it does not roll for ever")
		for p in a.board():
			if p != Vector2.INF:
				assert_true(absf(p.x) < CarromSim.HALF and absf(p.y) < CarromSim.HALF)


func test_a_straight_shot_goes_in_the_pocket() -> void:
	var at := PackedVector2Array()
	at.resize(19)
	at.fill(Vector2.INF)
	at[3] = CarromSim.pocket(2) * 0.7
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var p := CarromMatch.plan(at, 0, rng, 0.0)
	var s := CarromSim.new()
	s.start(at, Vector2(p.x, CarromMatch.LINE), p.v)
	s.run_to(20.0, 99999)
	assert_has(s.potted, 3)
	var met := CarromMatch.first_met(at, Vector2(p.x, CarromMatch.LINE), (p.v as Vector2).normalized())
	assert_eq(met[1], 3, "and the line on the screen says so")


func test_the_queen_must_be_covered() -> void:
	var d := desk()
	var m: CarromMatch = start(d, CarromMatch.new(), GroundGames.CARROM)
	m.start_or_join()
	play_out(d, m, CarromMatch.TURN, 20.0)
	var seat := m.turn
	m.sim.start(m.coins, Vector2(0, 0.4), Vector2.ZERO)
	m.sim.alive[0] = 0
	m.sim.potted = [0]
	m._settle()
	assert_true(m.owing)
	assert_eq(m.turn, seat, "and goes again")
	assert_eq(m.points[seat], 0)
	m.sim.potted = []
	m._settle()
	assert_ne(m.coins[0], Vector2.INF, "not covered: she is back")
	assert_ne(m.turn, seat)
	seat = m.turn
	m.sim.start(m.coins, Vector2(0, 0.4), Vector2.ZERO)
	m.sim.alive[0] = 0
	m.sim.alive[1] = 0
	m.sim.potted = [0, 1]
	m._settle()
	assert_eq(m.points[seat], 70)
	m.sim.potted = [CarromSim.STRIKER]
	m._settle()
	assert_eq(m.points[seat], 60)
	assert_ne(m.turn, seat)


func test_a_whole_game_of_carrom() -> void:
	var d := desk()
	var m: CarromMatch = start(d, CarromMatch.new(), GroundGames.CARROM)
	m.start_or_join()
	assert_eq(m.my_place(), 0)
	m._let_go(1)
	m.places[5].who = 1                    # a place nobody has, so that all four are computers
	var from := d.t
	play_out(d, m, CarromMatch.RESULT, 700.0)
	gut.p("%.0f s, points %s, left %d" % [d.t - from, m.points, 19 - m.coins.count(Vector2.INF)])
	assert_lt(d.t - from, 560.0, "computers finish a board")
	var sum := 0
	for n: int in m.points:
		sum += n
	assert_between(sum, 200, 320)


func test_carrom_seats_four_and_the_fifth_waits() -> void:
	var d := desk()
	var m: CarromMatch = start(d, CarromMatch.new(), GroundGames.CARROM)
	m.start_or_join()
	for id in range(2, 7):
		m._let_in(id)
	assert_eq(m.humans().size(), 4)
	for i in 4:
		assert_almost_eq(CarromMatch.from_seat(CarromMatch.turned(Vector2(0.2, 0.4), i), i), Vector2(0.2, 0.4), Vector2(1e-5, 1e-5))


func test_carrom_over_the_line() -> void:
	var a := desk(1)
	var b := desk(2)
	var ma: CarromMatch = start(a, CarromMatch.new(), GroundGames.CARROM)
	var mb: CarromMatch = start(b, CarromMatch.new(), GroundGames.CARROM)
	ma.start_or_join()
	play_out(a, ma, CarromMatch.SHOT, 60.0)
	b.t = a.t
	b.link.room_age = a.t
	tell(ma, mb)
	mb.umpire = 1
	mb._silent = -99.0
	mb._roll()
	mb.sim.run_to(20.0, 99999)
	ma.sim.run_to(20.0, 99999)
	assert_eq(mb.sim.board(), ma.sim.board(), "both see the coins stop in the same places")


# ------------------------------------------------------------------ fishing

func test_every_spot_has_dry_feet_and_water_to_cast_into() -> void:
	var d := desk()
	var m: FishingMatch = start(d, FishingMatch.new(), GroundGames.FISHING)
	var map := MapData.get_map()
	for n in FishingMatch.SPOTS.size():
		m.go_to_spot(n)
		assert_true(map.district_open(m.global_position, 12), FishingMatch.SPOTS[n][0])
		for i in 8:
			assert_true(map.is_land_at(m.global_transform * m.spot(i)), "%s %d stands on land" % [FishingMatch.SPOTS[n][0], i])
			assert_lt(absf(m.spot(i).z), 9.0, "%s %d is near the others" % [FishingMatch.SPOTS[n][0], i])
			for far: float in [8.0, 14.0, 20.0]:
				assert_true(m.is_water(m.spot(i) + Vector3(0, 0, -far)), "%s %d casts %d m" % [FishingMatch.SPOTS[n][0], i, far])
		for t: float in [10.0, 40.0, 200.0]:
			assert_true(m.is_water(m.shoal(0, t)) and m.is_water(m.shoal(1, t)))
	assert_eq(FishingMatch.near_spot(Vector3(1975, 0, 5938), 9.0), 0)


func test_the_good_fish_are_in_the_shoal() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var kg := [0.0, 0.0]
	for i in 3000:
		kg[0] += FishingMatch.bites(rng, false)[1]
		kg[1] += FishingMatch.bites(rng, true)[1]
	assert_gt(kg[1], kg[0] * 1.4)


## Somebody who reels while the line can take it lands most fish; somebody who
## only holds the button loses the big ones.
func test_a_fight_can_be_won_and_lost() -> void:
	var won := {"careful": 0, "greedy": 0, "asleep": 0}
	var longest := 0.0
	for how: String in won:
		for n in 24:
			var d := desk()
			var m: FishingMatch = start(d, FishingMatch.new(), GroundGames.FISHING)
			m._rng.seed = n
			m.start_or_join()
			m.phase = FishingMatch.PLAY
			m.phase_t = d.t
			var me := m.my_place()
			var r := m.rods[me]
			r.fish = 5
			r.kg = 6.0
			r.at = m.spot(me) + Vector3(0, 0, -16)
			m._i_am(FishingMatch.BITE)
			var inp := PlayerInput.new()
			inp.fire_pressed = true
			m._play(1.0 / 30.0, inp)
			inp.fire_pressed = false
			var from := d.t
			while r.does == FishingMatch.FIGHT and d.t - from < 60.0:
				d.t += 1.0 / 30.0
				d.link.room_age = d.t
				inp.fire = how == "greedy" or how == "careful" and r.pull < 0.78
				m._play(1.0 / 30.0, inp)
			if r.does == FishingMatch.SHOW:
				won[how] += 1
				longest = maxf(longest, d.t - from)
				assert_almost_eq(r.total, 6.0, 0.01)
			d.done()
			desks.erase(d)
	gut.p("landed of 24: %s, longest %.0f s" % [won, longest])
	assert_gt(won.careful, 18)
	assert_lt(won.greedy, 8)
	assert_eq(won.asleep, 0)
	assert_lt(longest, 40.0)


func test_a_whole_contest() -> void:
	var a := desk(1)
	var b := desk(2)
	var m: FishingMatch = start(a, FishingMatch.new(), GroundGames.FISHING)
	var mb: FishingMatch = start(b, FishingMatch.new(), GroundGames.FISHING)
	a.world.player.global_position = FishingMatch.SPOTS[1][1]
	m.start_or_join()
	assert_eq(m.spot_no, 1, "where I stood")
	play_out(a, m, FishingMatch.RESULT, 230.0)
	gut.p("baskets %s" % [m.rods.map(func(r: FishingMatch.Rod) -> float: return snappedf(r.total, 0.1))])
	assert_gt(m.rods.filter(func(r: FishingMatch.Rod) -> bool: return r.count > 1).size(), 4)
	b.t = a.t
	b.link.room_age = a.t
	tell(m, mb)
	assert_eq(mb.spot_no, 1)
	assert_almost_eq(mb.global_position, m.global_position, Vector3.ONE * 0.01)
	for i in 8:
		assert_almost_eq(mb.rods[i].total, m.rods[i].total, 0.06)
