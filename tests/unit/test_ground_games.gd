extends GutTest
## Cricket and football for friends (src/net/games/): the ball, the shot, the
## score, and a match going on when the umpire leaves.

class Cam:
	extends Node
	var yaw := 0.0
	var pitch := 0.0
	var sport := false
	var camera: Camera3D
	func snap() -> void: pass


class World:
	extends Node3D
	var player: Player
	var cam := Cam.new()
	var combat := {"arsenal": Arsenal.new()}
	var hud := GameHud.new()
	var input := PlayerInput.new()
	func _focus() -> Vector3: return player.global_position + Vector3(0, 0, 5000)   # nobody to draw
	func _teleport(p: Vector3, _wait := true) -> void: player.global_position = p


## One computer in a room of its own, with the clock in my hand.
class Desk:
	extends Node
	var online := Online.new()
	var link := NetLink.new()
	var world := World.new()
	var games: GroundGames
	var t := 100.0

	func _init(id: int) -> void:
		link.id = id
		online.link = link
		online.world = world
		world.player = Player.new()
		world.add_child(world.player)
		world.add_child(world.cam)
		world.add_child(world.hud)
		world.cam.camera = Camera3D.new()
		world.cam.add_child(world.cam.camera)
		add_child(world)
		games = GroundGames.new()
		games.online = online
		games.world = world

	func start(kind: int) -> GroundMatch:
		var m: GroundMatch = CricketMatch.new() if kind == GroundGames.CRICKET else FootballMatch.new()
		m.set_physics_process(false)
		world.add_child(m)
		m.set_up(games, kind, Transform3D.IDENTITY, 0.1, null)
		m._begin()
		m._grounded = true
		m._rng.seed = 5
		games.matches[kind] = m
		return m

	func step(m: GroundMatch, secs: float) -> void:
		for i in ceili(secs * 30.0):
			t += 1.0 / 30.0
			link.room_age = t
			world.player.input.clear()
			m.tick(1.0 / 30.0)

	func done() -> void:
		games.free()
		online.free()
		link.free()


var desks: Array = []


func desk(id := 1) -> Desk:
	var d := Desk.new(id)
	add_child_autofree(d)
	desks.append(d)
	d.link.room_age = d.t
	return d


func after_each() -> void:
	for d: Desk in desks:
		d.done()
	desks.clear()


## Runs a match until `m.phase` is `until`, or gives up.
func _play_out(d: Desk, m: GroundMatch, until: int, secs := 900.0) -> void:
	var end := d.t + secs
	while m.on() and m.phase != until and d.t < end:
		d.step(m, 0.5)


func _alone(d: Desk, kind: int, at := 7) -> GroundMatch:
	var m := d.start(kind)
	m.start_or_join()
	m._let_go(d.link.id)
	m.places[at].who = d.link.id
	return m


func test_a_ball_goes_the_same_way_on_every_computer() -> void:
	var rules := {"radius": 0.115, "walls": Vector2(15, 24), "goal": Vector2(2.1, 2.2)}
	var a := BallFlight.make(812.3456, Vector3(1, 0.5, 3), Vector3(6, 7, 14), rules.merged({"curve": 1.5, "turn": 0.4}))
	var w := NetPack.Writer.new()
	a.write(w)
	var b := BallFlight.read(NetPack.Reader.new(w.bytes()), rules)
	for k in 60:
		assert_lt(a.at(812.0 + k * 0.1).distance_to(b.at(812.0 + k * 0.1)), 0.01)
	assert_lte(absf(a.at(900.0).x), 15.01)
	assert_null(BallFlight.read(NetPack.Reader.new(PackedByteArray([1, 2, 3])), rules))


func test_a_ball_kicked_at_the_goal_goes_in_and_a_wide_one_comes_back() -> void:
	var rules := {"radius": 0.115, "walls": Vector2(15, 24), "goal": Vector2(2.1, 2.2)}
	var into := BallFlight.make(1.0, Vector3(0, 0.12, 14), Vector3(1, 1, 18), rules)
	assert_lt(into.goal_at, 1.0)
	assert_eq(into.goal_end, 1)
	var wide := BallFlight.make(1.0, Vector3(0, 0.12, 14), Vector3(10, 1, 18), rules)
	assert_eq(wide.goal_at, INF)
	assert_lt(wide.at(99.0).z, 24.0)


func test_timing_is_what_makes_a_shot() -> void:
	var rules := CricketMatch.new()
	var r := rules._ball_rules()
	rules.free()
	var b := CricketMatch.delivery(50.0, 0.1, -3.5, 0.5, 0.0, r)
	var best := b.passes_z(CricketMatch.MEETS) - CricketMatch.SWING_T
	assert_eq(CricketMatch.strike(b, best, 0, 0.3, 0.0, r).q, 1.0)
	assert_eq(CricketMatch.strike(b, best - 0.4, 0, 0.3, 0.0, r).q, 0.0)
	var ground: BallFlight = CricketMatch.strike(b, best, 0, 0.4, 0.0, r).flight
	var high: BallFlight = CricketMatch.strike(b, best, 0, 1.0, 0.0, r).flight
	assert_gt(high.first_bounce, 1.5, "all the power goes up")
	assert_lt(ground.first_bounce, 0.7, "a little of it does not")
	assert_gt(high.v0.z, ground.v0.z + 5.0, "a longer hold hits harder")
	assert_lt(CricketMatch.hits_stumps(CricketMatch.delivery(50.0, 0.15, -5.4, 0.5, 0.0, r)), INF)


func test_the_key_has_to_match_where_the_ball_lands() -> void:
	var rules := CricketMatch.new()
	var r := rules._ball_rules()
	rules.free()
	for k in 3:
		var b := CricketMatch.delivery(50.0, CricketMatch.LANE_X[k], -3.5, 0.5, 0.0, r)
		assert_eq(CricketMatch.lane_of(b), k - 1)
		var best := b.passes_z(CricketMatch.MEETS) - CricketMatch.SWING_T
		for side in [-1, 0, 1]:
			var s := CricketMatch.strike(b, best, side, 0.5, 0.0, r)
			assert_eq(s.q, [1.0, 0.2, 0.0][absi(side - k + 1)], "ball %d, key %d" % [k - 1, side])
			if side == k - 1 and side != 0:
				assert_eq(signf(s.flight.v0.x), -float(side), "and goes that way: right on the screen is -x")


func test_only_a_full_well_timed_swing_clears_the_rope() -> void:
	var rules := CricketMatch.new()
	var r := rules._ball_rules()
	rules.free()
	for k in 3:
		var b := CricketMatch.delivery(50.0, CricketMatch.LANE_X[k], -3.5, 0.5, 0.0, r)
		var best := b.passes_z(CricketMatch.MEETS) - CricketMatch.SWING_T
		var carry := func(power: float, late: float) -> float:
			var f: BallFlight = CricketMatch.strike(b, best + late, k - 1, power, 0.0, r).flight
			var p := f.at(f.t0 + f.first_bounce)
			return (Vector2(p.x, p.z) / CricketMatch.ROPE).length()
		assert_gt(carry.call(1.0, 0.0), 1.0, "six")
		assert_lt(carry.call(0.8, 0.0), 1.0)
		assert_lt(carry.call(1.0, 0.07), 1.0)


func test_a_whole_cricket_match_with_computer_players() -> void:
	var d := desk()
	var m: CricketMatch = _alone(d, GroundGames.CRICKET)
	_play_out(d, m, CricketMatch.RESULT)
	assert_eq(m.phase, CricketMatch.RESULT)
	assert_between(m.winner, 0, 2)
	for k in 2:
		assert_lte(m.balls[k], CricketMatch.OVERS * 6)
		assert_lte(m.wkts[k], 3)
	var made: int = m.made.reduce(func(a: int, b: int) -> int: return a + b)
	assert_gt(made, 4, "somebody scored")
	assert_lte(made, m.score[0] + m.score[1])
	assert_eq(CricketMatch.PLACES, 8)
	_play_out(d, m, -1, 20.0)
	assert_false(m.on(), "and it packs up by itself")


func test_a_whole_football_match_with_computer_players() -> void:
	var d := desk()
	var m: FootballMatch = _alone(d, GroundGames.FOOTBALL, 5)
	_play_out(d, m, FootballMatch.RESULT)
	assert_eq(m.phase, FootballMatch.RESULT)
	assert_lt(d.t - 100.0, 420.0)
	for p in m.places:
		assert_lte(absf(p.pos.x), 16.0)
		assert_lte(absf(p.pos.z), 25.0)


## A friend stands about with the ball or without it: nobody hangs on his arm.
func test_computer_players_give_people_room() -> void:
	var d := desk()
	var m: FootballMatch = _alone(d, GroundGames.FOOTBALL, 0)
	_play_out(d, m, FootballMatch.PLAY)
	var near := [0, 0]
	var ticks := [0, 0]
	var crowd := 0
	for k in 900:
		if m.phase != FootballMatch.PLAY:
			d.step(m, 0.1)
			continue
		var mine := k % 300 < 150
		if mine and m.holder != 0 and k % 30 == 0:
			m.give_ball(0)
		d.step(m, 0.1)
		var with_it := 0 if m.holder == 0 else 1
		ticks[with_it] += 1
		var n := 0
		for i in range(1, 6):
			if i != m.holder and m.where(i).distance_to(m.where(0)) < 2.0:
				n += 1
		near[with_it] += 1 if n > 0 else 0
		crowd = maxi(crowd, n)
	gut.p("ROOM near %s of %s, most at once %d" % [near, ticks, crowd])
	assert_lt(float(near[0]) / ticks[0], 0.35, "with the ball: one goes in now and then")
	assert_lt(float(near[1]) / ticks[1], 0.25, "without it")


func test_a_slide_takes_the_ball_and_the_man_goes_down() -> void:
	var d := desk()
	var m: FootballMatch = _alone(d, GroundGames.FOOTBALL, 0)
	_play_out(d, m, FootballMatch.PLAY)
	m.give_ball(1)
	m.places[1].pos = m.where(0) + Vector3(0, 0, 2.0)
	m._told(0, FootballMatch.SLIDE, Vector3.ZERO, Vector3.ZERO, d.t, 1)
	assert_eq(m.holder, 0)
	assert_gt(float(m._down.get(1, 0.0)), m.age())


func test_friends_take_places_in_turn_and_the_ninth_waits() -> void:
	var d := desk()
	var m := d.start(GroundGames.CRICKET)
	m.start_or_join()
	for id in range(2, 10):
		m._op(id, GroundMatch.JOIN, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
	assert_eq(m.humans().size(), 8)
	assert_eq(m.place_of(9), -1)
	assert_ne(GroundMatch.team(m.place_of(1)), GroundMatch.team(m.place_of(2)), "one for each side")


func test_another_computer_hears_the_match_and_carries_it_on() -> void:
	for kind: int in [GroundGames.CRICKET, GroundGames.FOOTBALL]:
		var a := desk(1)
		var m := a.start(kind)
		m.start_or_join()
		m._op(2, GroundMatch.JOIN, Vector3.ZERO, Vector3.ZERO, 0.0, 0)
		a.step(m, 30.0)
		m.places[m.place_of(2)].pos = Vector3(250, 0, 250)       # still across the city
		var w := NetPack.Writer.new()
		m.write(w)
		assert_lt(w.size(), 420, "small enough to send with every packet")
		var b := desk(2)
		b.link.room_age = a.t
		b.t = a.t
		var n := b.start(kind)
		b.world.player.global_position = Vector3(900, 0, 900)
		var f := NetPlayer.new()
		f.id = 1
		b.online.friends[1] = f
		var r := NetPack.Reader.new(w.bytes())
		n.hear(r, f, 1.0)
		assert_false(r.bad)
		assert_eq(r.left(), 0)
		assert_eq(n.umpire, 1)
		assert_eq(n.place_of(2), m.place_of(2))
		assert_eq(n.phase, m.phase)
		b.step(n, 0.1)
		assert_lt(b.world.player.global_position.length(), 40.0, "and is put on the ground, not left where they were")
		b.online.friends.clear()
		n.gone(1)
		assert_true(n.ruling(), "the friend who is left takes over")
		_play_out(b, n, GroundMatch.OVER, 5.0)
		b.step(n, 60.0)
		assert_true(n.on())
		assert_gt(n.seq, m.seq, "and the ball is in play")
		f.free()


func test_the_room_clock_does_not_fall_behind_a_frozen_copy() -> void:
	var l := NetLink.new()
	l.room_age = 50.0
	OS.delay_msec(300)                 # no frames at all
	assert_almost_eq(l.room_age, 50.3, 0.1)
	l.free()


func test_the_crowd_sits_on_the_stands_and_not_in_the_gates() -> void:
	var s := StadiumStand.new()
	add_child_autofree(s)
	assert_eq(s.feet.size(), StadiumStand.PEOPLE)
	for i in range(0, s.feet.size(), 20):
		var p := s.feet[i]
		var out := Vector2(p.x / StadiumStand.A, p.z / StadiumStand.B).length()
		assert_between(out, 0.76, 1.0, "between the field and the wall")
		assert_between(p.y, StadiumStand.LOW, StadiumStand.HIGH + 0.1, "on a step")


func test_the_card_goes_even_if_the_ground_never_comes() -> void:
	var d := Desk.new(1)
	add_child_autofree(d)
	d.games.arriving = 0.001
	d.start(GroundGames.CRICKET)
	for i in 400:
		d.games._arrive(1.0 / 30.0)
	assert_eq(d.games.arriving, 0.0)
	d.done()


func test_the_pause_menu_lists_every_game() -> void:
	var d := desk()
	var m := d.start(GroundGames.FOOTBALL)
	d.online.games = d.games
	var menu := PauseMenu.new()
	menu.cfg = get_node("/root/Config")
	add_child_autofree(menu)
	menu.online = d.online
	menu.choose(menu.ids().find("games"))
	assert_eq(menu.items(), ["Back", "Football"] as Array[String])
	m.open()
	assert_string_contains(menu.items()[1], "on now")
	menu.choose(0)
	assert_eq(menu.ids()[0], "resume")
	d.online.games = null


## He used to stop every ball his body was near, whatever he had decided.
func test_a_good_shot_beats_the_keeper_about_as_often_as_not() -> void:
	var d := desk()
	var m: FootballMatch = _alone(d, GroundGames.FOOTBALL, 0)
	var into := 0
	for n in 60:
		m._kick_off()
		m._line_up()
		m._to(FootballMatch.PLAY)
		for i in range(1, 6):                 # everybody but the keepers out of the way
			m.places[i].pos = Vector3(-13, 0, -10.0 - i)
		var from := Vector3(0, 0.12, 12)
		m._kick(0, from, BallFlight.lob(from, Vector3(-1.7 if n % 2 == 0 else 1.7, 0.9, 24), 21.0), d.t)
		d.step(m, 1.0)
		into += 1 if m.phase == FootballMatch.GOAL else 0
	gut.p("KEEPER let in %d of 60" % into)
	assert_between(into, 15, 48)


## His own slide and kick were not to be seen: a skeleton that updates with no
## time gone by switched a fresh move off again, unless there was a bat in hand.
func test_a_move_just_begun_is_not_switched_off() -> void:
	var h := Humanoid.create(0)
	add_child_autofree(h)
	var pose := SportPose.on(h)
	pose.show_act(SportPose.TACKLE, 0.01)
	pose._process_modification_with_delta(0.0)
	assert_true(pose.active)
	pose._process_modification_with_delta(0.2)
	pose.show_act(SportPose.NONE, 0.0)
	pose._process_modification_with_delta(0.2)
	assert_false(pose.active, "and it stops when the move is over")
