class_name HandiMatch
extends GroundMatch
## Dahi handi on the maidan among the chawls: two mandals, two pyramids, two pots of curd.
##
## Everybody keeps their team's beat (the dhol game of the story, J and K).
## Good beats send govindas up, tier by tier; missed ones make the pyramid sway
## until it comes down. A long run of beats earns a pot of water to throw at the
## others. When the pyramid stands four high, one of the team goes to the top
## and swings at the handi. First pot broken wins.
##
## Each computer judges its own beats and tells the umpire the count, so a slow
## line costs nobody their timing.

enum { TAPS = 10, WATER, SWING }
enum { COUNT = 1, PLAY, RESULT }

const BPM := 100.0
const BARS := 40
const LENGTH := 99.0
const COUNT_IN := 3.6
const NEED := 20.0                  ## good beats of the whole team for one tier
const TIERS := 3                    ## climbed on top of the base
const TIER_H := 1.42
const FALL_FOR := 2.4
const SWAY_MISS := 0.10
const SWAY_HIT := 0.025
const STREAK := 12                  ## beats in a row for a pot of water
const HUMAN_WEIGHT := 3.0           ## against a computer player's 1
const SWING_EVERY := 1.4            ## s, the marker there and back
const SWING_ZONE := 0.22
const PYRAMID := [Vector3(-3.4, 0, 0), Vector3(3.4, 0, 0)]
const POT := Vector3(0, TIERS * TIER_H + 1.85, 0.6)
const WATER_COL := Color(0.45, 0.75, 1.0)

var level := [0, 0]                 ## tiers climbed
var fill := [0.0, 0.0]              ## of the tier being climbed
var sway := [0.0, 0.0]
var fell_n := [0, 0]
var soaked_n := [0, 0]
var swung_n := [0, 0]
var pots := []                      ## by place: pots of water in hand
var winner := -1
## the umpire's
var _fell_at := [-99.0, -99.0]
var _top_at := [-1.0, -1.0]
var _swing_ok := [0.0, 0.0]         ## not before
var _had := []                      ## by place: [hits, misses, pots earned] counted so far
var _skill := [0.7, 0.7]
var _note := 0
var _chart: RhythmChart
var _bot_water := [0.0, 0.0]
var _fell_from := [0, 0]
## on my screen
var _beat: RhythmOverlay
var _streak := 0
var _earned := 0
var _seen_hits := 0
var _tell_t := 0.0
var _props: Node3D
var _fx: PartyFx
var _extras := [[], []]             ## Humanoid, bottom tier first
var _pot_nodes: Array[Node3D] = []
var _shards: Array = []             ## {node, v}
var _seen := {"fell": [-1, -1], "soaked": [-1, -1], "swung": [-1, -1]}
var _fall_seen := [-99.0, -99.0]
var _broke := -1
var _struck_at := [-99.0, -99.0]
var _tune: AudioStreamPlayer
var _toast := ""
var _toast_t := 0.0
var _count_seen := -1


func _ready() -> void:
	title = "Dahi handi"


func _begin() -> void:
	level = [0, 0]
	fill = [0.0, 0.0]
	sway = [0.0, 0.0]
	_fell_at = [-99.0, -99.0]
	_top_at = [-1.0, -1.0]
	_swing_ok = [0.0, 0.0]
	_fell_from = [0, 0]
	_fall_seen = [-99.0, -99.0]
	pots = []
	_had = []
	for i in PLACES:
		pots.append(0)
		_had.append([0, 0, 0])
	winner = -1
	_note = 0
	_streak = 0
	_earned = 0
	_seen_hits = 0
	_broke = -1
	_count_seen = -1
	for s: Dictionary in _shards:
		s.node.queue_free()
	_shards = []
	for n in _pot_nodes:
		n.visible = true
	if _beat != null:
		_beat.visible = false
		_beat.chart = null


func _line(i: int) -> Vector3:
	return PYRAMID[team(i)] + Vector3((i / 2 - 1.5) * 1.05, 0, 4.2)


func _line_up() -> void:
	for i in PLACES:
		places[i].pos = _line(i)
		places[i].yaw = 0.0


func spot(i: int) -> Vector3:
	return _line(i)


## Who of team `t` goes to the top: the first friend in it, else a computer player.
func smasher(t: int) -> int:
	for i in PLACES:
		if team(i) == t and places[i].who > 0:
			return i
	return t


func at_top(t: int) -> bool:
	return level[t] >= TIERS and phase == PLAY


func _busy_place(i: int) -> bool:
	return at_top(team(i)) and smasher(team(i)) == i


func stand(i: int) -> Dictionary:
	if phase == RESULT or phase == OVER:
		return {}
	if at_top(team(i)) and smasher(team(i)) == i and places[i].who > 0:
		return {"pos": PYRAMID[team(i)], "yaw": PI, "exact": true, "up": TIERS * TIER_H}
	return {"pos": _line(i), "yaw": 0.0}


## The one at the top stands on shoulders, not on the ground.
func _put_me(i: int, delta: float) -> void:
	super(i, delta)
	var s := stand(i)
	var player: Player = world.player
	if s.has("up"):
		player.global_position = global_transform * (s.pos + Vector3(0, s.up, 0))
		player.velocity = Vector3.ZERO
		player.settle()
		player.body.basis = Basis(Vector3.UP, global_rotation.y + PI)
	elif player.global_position.y > global_position.y + 0.8:       # down again
		player.global_position.y = global_position.y
		player.settle()


static func swing_at(since: float) -> float:
	return sin(since * TAU / SWING_EVERY)


func time_left() -> float:
	return LENGTH - (age() - phase_t) if phase == PLAY else (LENGTH if phase < PLAY else 0.0)


# ------------------------------------------------------------------ the umpire

func _to(what: int) -> void:
	phase = what
	phase_t = age()


func _share(i: int) -> float:
	var all := 0.0
	for j in PLACES:
		if team(j) == team(i):
			all += HUMAN_WEIGHT if places[j].who > 0 else 1.0
	return (HUMAN_WEIGHT if places[i].who > 0 else 1.0) / all


## `hits` good beats and `misses` bad ones from place `i`.
func count_beats(i: int, hits: int, misses: int) -> void:
	var t := team(i)
	if phase != PLAY or age() - _fell_at[t] < FALL_FOR:
		return
	var s := _share(i)
	sway[t] = clampf(sway[t] + s * (misses * SWAY_MISS - hits * SWAY_HIT), 0.0, 1.0)
	if level[t] < TIERS:
		fill[t] += s * hits / NEED
		if fill[t] >= 1.0:
			level[t] += 1
			fill[t] = 0.0
			if level[t] >= TIERS:
				_top_at[t] = age()
	_check_fall(t)


func _check_fall(t: int) -> void:
	if sway[t] < 1.0:
		return
	level[t] = maxi(level[t] - 1, 0)
	fill[t] = 0.0
	sway[t] = 0.25
	_fell_at[t] = age()
	_top_at[t] = -1.0
	fell_n[t] = (fell_n[t] + 1) % 250


## Water on team `t`.
func _soak(t: int, much: float) -> void:
	if phase != PLAY or age() - _fell_at[t] < FALL_FOR:
		return
	sway[t] += much
	soaked_n[t] = (soaked_n[t] + 1) % 250
	_check_fall(t)


func _swing(t: int, good: bool) -> void:
	if not at_top(t) or age() < _swing_ok[t]:
		return
	_swing_ok[t] = age() + 1.2
	swung_n[t] = (swung_n[t] + 1) % 250
	if good:
		winner = t
		_finish()
	else:
		sway[t] += 0.3
		_check_fall(t)


func _finish() -> void:
	for i in PLACES:
		do_act(i, SportPose.CHEER if winner == 2 or team(i) == winner else SportPose.SAD)
	_to(RESULT)


func _rule(_delta: float) -> void:
	var t := age()
	match phase:
		GATHER:
			if t - phase_t > (12.0 if not online.friends.is_empty() else 5.0):
				_begin()
				_skill = [_rng.randf_range(0.62, 0.78), _rng.randf_range(0.62, 0.78)]
				_to(COUNT)
		COUNT:
			if t - phase_t > COUNT_IN:
				_to(PLAY)
				_chart = RhythmChart.make(BPM, BARS)
				_bot_water = [t + _rng.randf_range(16, 24), t + _rng.randf_range(16, 24)]
		PLAY:
			if _chart == null:                    # I have just taken over as umpire
				_chart = RhythmChart.make(BPM, BARS)
				while _note < _chart.notes.size() and _chart.notes[_note].t < t - phase_t:
					_note += 1
				_bot_water = [t + 20.0, t + 20.0]
			while _note < _chart.notes.size() and t - phase_t >= float(_chart.notes[_note].t):
				_note += 1
				for i in PLACES:
					if places[i].who == 0 and not _busy_place(i):
						var good: bool = _rng.randf() < float(_skill[team(i)])
						count_beats(i, 1 if good else 0, 0 if good else 1)
						if phase != PLAY:
							return
			for k in 2:
				if t > _bot_water[k]:
					_bot_water[k] = t + _rng.randf_range(16, 24)
					if range(k, PLACES, 2).any(func(i: int) -> bool: return places[i].who == 0):
						_soak(1 - k, 0.12)
				var s := smasher(k)
				if at_top(k) and places[s].who == 0 and t - _top_at[k] > 3.0 and t >= _swing_ok[k]:
					_swing(k, _rng.randf() < 0.55)
					if phase != PLAY:
						return
			if t - phase_t > LENGTH:
				var a: float = level[0] + fill[0]
				var b: float = level[1] + fill[1]
				winner = 2 if absf(a - b) < 0.05 else (0 if a > b else 1)
				_finish()
		RESULT:
			if t - phase_t > 9.0:
				_to(OVER)
		OVER:
			if t - phase_t > 1.0:
				close()


func _told(i: int, op: int, a: Vector3, _b: Vector3, _t: float, _n: int) -> void:
	if phase != PLAY:
		return
	match op:
		TAPS:
			var had: Array = _had[i]
			var hits := clampi(int(a.x) - had[0], 0, 8)
			var misses := clampi(int(a.y) - had[1], 0, 8)
			pots[i] = mini(pots[i] + clampi(int(a.z) - had[2], 0, 1), 3)
			_had[i] = [int(a.x), int(a.y), int(a.z)]
			count_beats(i, hits, misses)
		WATER:
			if pots[i] > 0:
				pots[i] -= 1
				_soak(1 - team(i), 0.24)
		SWING:
			if i == smasher(team(i)):
				_swing(team(i), a.x > 0.5)


# ------------------------------------------------------------------ my hands

func _play(delta: float, inp: PlayerInput) -> void:
	var me := my_place()
	if phase != PLAY or me < 0:
		return
	var t := team(me)
	if at_top(t) and smasher(t) == me:
		if (inp.jump or inp.fire_pressed) and age() - _struck_at[t] > 1.2:
			_struck_at[t] = age()
			_i_do(SportPose.STRIKE)
			sfx("whoosh", PYRAMID[t] + POT)
			ask(SWING, Vector3(1.0 if absf(swing_at(age() - phase_t)) < SWING_ZONE else 0.0, 0, 0))
		return
	if inp.interact and pots[me] > 0:
		if not ruling():
			pots[me] -= 1
		ask(WATER)
	if _beat == null or _beat.chart == null:
		return
	# count runs of good beats, and tell the umpire how I am doing
	var chart := _beat.chart
	var bad := chart.misses + _beat.wrong
	if chart.hits > _seen_hits:
		_streak += chart.hits - _seen_hits
		_seen_hits = chart.hits
	if bad > int(get_meta("bad", 0)):
		_streak = 0
	set_meta("bad", bad)
	if _streak >= STREAK:
		_streak = 0
		_earned += 1
		_toast = "A pot of water! E throws it at them"
		_toast_t = 2.5
	_tell_t -= delta
	if _tell_t <= 0.0:
		_tell_t = 0.35
		ask(TAPS, Vector3(chart.hits, bad, _earned))


# ------------------------------------------------------------------ on the line

func _say(w: NetPack.Writer) -> void:
	w.u8(winner + 1)
	for k in 2:
		w.u8(level[k])
		w.u8(roundi(fill[k] * 250.0))
		w.u8(roundi(sway[k] * 250.0))
		w.u8(fell_n[k])
		w.u8(soaked_n[k])
		w.u8(swung_n[k])
	for i in PLACES:
		w.u8(pots[i])


func _hear(r: NetPack.Reader) -> void:
	winner = r.u8() - 1
	for k in 2:
		level[k] = mini(r.u8(), TIERS)
		fill[k] = r.u8() / 250.0
		sway[k] = r.u8() / 250.0
		var f := r.u8()
		if f != fell_n[k]:
			_fell_from[k] = level[k] + 1
		fell_n[k] = f
		soaked_n[k] = r.u8()
		swung_n[k] = r.u8()
	for i in PLACES:
		pots[i] = r.u8()


# ------------------------------------------------------------------ on the screen

func dress_ground() -> void:
	if _props != null:
		return
	_props = Node3D.new()
	add_child(_props)
	_fx = PartyFx.new()
	add_child(_fx)
	var wood := Color(0.55, 0.38, 0.2)
	for k in 2:
		var at: Vector3 = PYRAMID[k]
		var rope_y := POT.y + 0.55
		for s: float in [-1.0, 1.0]:
			var x := at.x + s * 2.7
			PartyFx.part(_props, PartyFx.cylinder(0.09, rope_y + 0.3), wood, Vector3(x, (rope_y + 0.3) * 0.5, POT.z))
			PartyFx.part(_props, PartyFx.ball(0.14), TEAM_COLOURS[k], Vector3(x, rope_y + 0.36, POT.z))
		var rope := Vector3(at.x, rope_y, POT.z)
		PartyFx.bunting(_props, rope - Vector3(2.7, 0, 0), rope, 0.1)
		PartyFx.bunting(_props, rope, rope + Vector3(2.7, 0, 0), 0.1)
		var pot := Node3D.new()
		pot.position = at + POT
		_props.add_child(pot)
		PartyFx.part(pot, PartyFx.cylinder(0.012, 0.6), Color(0.9, 0.85, 0.7), Vector3(0, 0.38, 0))
		PartyFx.part(pot, PartyFx.ball(0.34, 0.85), Color(0.66, 0.28, 0.14), Vector3.ZERO)
		PartyFx.part(pot, PartyFx.cylinder(0.17, 0.1, 0.21), Color(0.66, 0.28, 0.14), Vector3(0, 0.3, 0))
		PartyFx.part(pot, PartyFx.ball(0.15, 0.7), Color(0.98, 0.96, 0.9), Vector3(0, 0.36, 0))      # curd
		PartyFx.part(pot, PartyFx.cylinder(0.35, 0.07), Color(0.95, 0.92, 0.85), Vector3(0, 0.02, 0))
		for i in 10:
			var a := i * TAU / 10.0
			PartyFx.part(pot, PartyFx.ball(0.07), Color(1.0, 0.62, 0.05) if i % 2 else Color(1.0, 0.85, 0.1), Vector3(cos(a) * 0.3, 0.2 - 0.05 * (i % 2), sin(a) * 0.3))
		_pot_nodes.append(pot)
		# rings of colour drawn on the ground where each pyramid stands
		var ring := flat_disc(2.1, Color(TEAM_COLOURS[k], 0.8), 0.9)
		ring.position = at + Vector3(0, paint_y, 0)
		ring.visible = true
		_props.add_child(ring)
	PartyFx.bunting(_props, Vector3(-9, 7.4, -2.5), Vector3(9, 7.8, -3.0), 0.8)
	PartyFx.bunting(_props, Vector3(-9, 6.9, 0.2), Vector3(-9, 6.9, 9.0), 0.8)
	_tune = AudioStreamPlayer.new()
	add_child(_tune)


## One govinda a frame, until both pyramids have their ten.
func _dress_extras() -> void:
	for k in 2:
		if _extras[k].size() >= 10:
			continue
		if _dressed_f == Engine.get_process_frames():
			return
		_dressed_f = Engine.get_process_frames()
		var n: int = _extras[k].size()
		var o := outfit((n * 2 + k) % PLACES)
		var h := Humanoid.create(0, o)
		h.set_shadows(n < 4)
		add_child(h)
		h.visible = false
		h.process_mode = Node.PROCESS_MODE_DISABLED
		_extras[k].append(h)
		return


func dressed() -> bool:
	return super() and _extras[0].size() >= 10 and _extras[1].size() >= 10


## [tier, place in the tier, how many in it] of govinda `n`.
static func seat(n: int) -> Array:
	var k := 0
	var wide := TIERS + 1
	while n >= wide:
		n -= wide
		wide -= 1
		k += 1
	return [k, n, wide]


func _show_pyramid(k: int, t: float) -> void:
	var falling: float = t - _fall_seen[k]
	var waiting := phase == GATHER
	for n in _extras[k].size():
		var h: Humanoid = _extras[k][n]
		var s := seat(n)
		var tier: int = s[0]
		var x: float = (s[1] - (s[2] - 1) * 0.5) * 0.74
		var seat_at: Vector3 = PYRAMID[k] + Vector3(x, tier * TIER_H, -0.05 * tier)
		var climb := 1.0
		if tier > level[k]:
			climb = clampf((fill[k] - float(s[1]) / s[2]) * s[2], 0.0, 1.0) if tier == level[k] + 1 and not waiting else 0.0
		var at := seat_at
		var turn := Basis(Vector3.UP, PI)
		var pose := SportPose.HOLD_UP
		var show := true
		if falling < FALL_FOR and tier > 0 and tier >= level[k] + 1 and tier <= _fell_from[k]:
			# down they come: out and over, flat for a moment, then up again
			var u := clampf(falling / 0.7, 0.0, 1.0)
			var out := Vector3(x * 1.9 + (0.5 if s[1] % 2 else -0.5), 0.15, 0.9 + 0.45 * ((n * 7) % 3))
			at = seat_at.lerp(PYRAMID[k] + out, u)
			at.y = lerpf(seat_at.y, 0.15, u * u) + sin(u * PI) * 0.5
			turn = turn * Basis(Vector3.RIGHT, -1.45 * clampf(falling * 2.5, 0.0, 1.0) * (1.0 - clampf((falling - 1.8) / 0.5, 0.0, 1.0)))
			pose = SportPose.NONE
		elif climb < 1.0:
			show = climb > 0.0
			at = (seat_at + Vector3(0, -seat_at.y, -1.5)).lerp(seat_at, climb)
			at.y = seat_at.y * smoothstep(0.0, 0.85, climb)
		elif tier > 0:
			at.x += sin(t * 5.3 + tier) * sway[k] * 0.07 * tier
			turn = turn * Basis(Vector3.FORWARD, sin(t * 5.3 + tier) * sway[k] * 0.05 * tier)
		if tier == TIERS and level[k] >= TIERS and places[smasher(k)].who > 0:
			show = false                        # a friend stands there
		if winner >= 0 and (winner == k or winner == 2) and tier == 0:
			pose = SportPose.CHEER
		h.visible = show
		h.process_mode = Node.PROCESS_MODE_INHERIT if show else Node.PROCESS_MODE_DISABLED
		if not show:
			continue
		h.transform = Transform3D(turn, at)
		var act := pose
		var since := 0.0
		if pose == SportPose.CHEER:
			since = fposmod(t - phase_t + n * 0.13, SportPose.length(SportPose.CHEER))
		if tier == TIERS and level[k] >= TIERS and t - _struck_at[k] < 0.6:
			act = SportPose.STRIKE
			since = t - _struck_at[k]
		SportPose.on(h).show_act(act, since)


func _show(delta: float) -> void:
	dress_ground()
	_dress_extras()
	var t := age()
	var me := my_place()
	for k in 2:
		if _seen.fell[k] >= 0 and _seen.fell[k] != fell_n[k]:
			_fall_seen[k] = t
			if ruling():
				_fell_from[k] = level[k] + 1
			_fx.splash(PYRAMID[k] + Vector3(0, 0.2, 0.8), Color(0.75, 0.62, 0.45), 1.3)
			sfx("crash_light", PYRAMID[k])
			if me >= 0:
				_toast = "GIR GAYA! Yours came down" if team(me) == k else "Theirs came down!"
				_toast_t = 2.0
		if _seen.soaked[k] >= 0 and _seen.soaked[k] != soaked_n[k]:
			for j in 3:
				_fx.splash(PYRAMID[k] + Vector3(j - 1.0, TIER_H * maxi(level[k], 1) + 1.5, 0.3), WATER_COL, 0.8)
			_fx.stain(PYRAMID[k] + Vector3(0, paint_y + 0.01, 0.6), 1.5, Color(0.25, 0.3, 0.4))
			sfx("splash_big", PYRAMID[k])
			if me >= 0 and team(me) == k:
				_toast = "Water! Hold the beat"
				_toast_t = 1.6
		if _seen.swung[k] >= 0 and _seen.swung[k] != swung_n[k]:
			_struck_at[k] = t
			if winner != k:
				sfx("stumps", PYRAMID[k] + POT, -6.0)
				if me >= 0 and team(me) == k:
					_toast = "Missed it!"
					_toast_t = 1.2
		_seen.fell[k] = fell_n[k]
		_seen.soaked[k] = soaked_n[k]
		_seen.swung[k] = swung_n[k]
		_show_pyramid(k, t)
		var pot := _pot_nodes[k]
		pot.rotation.z = sin(t * 1.7 + k * 2.0) * 0.06
	if winner >= 0 and winner < 2 and _broke < 0:
		_break(winner)
	for s: Dictionary in _shards:
		s.v += Vector3(0, -9.0 * delta, 0)
		var n: Node3D = s.node
		n.position += s.v * delta
		n.rotate_x(delta * 7.0)
		n.visible = n.position.y > 0.05
	_toast_t -= delta
	if phase == COUNT:
		var c := ceili(COUNT_IN - (t - phase_t))
		if c != _count_seen:
			_count_seen = c
			sfx("dhol_dha", Vector3.ZERO)
	_keep_beat(me, t)


## The dhol game, on the clock everybody shares.
func _keep_beat(me: int, t: float) -> void:
	var playing := me >= 0 and phase == PLAY and not (at_top(team(me)) and smasher(team(me)) == me)
	if _beat == null:
		if not playing or online.hud == null:
			return
		_beat = RhythmOverlay.new()
		online.hud.get_parent().add_child(_beat)
		_beat.touch = world.cfg.is_touch()
	if me < 0 or phase != PLAY:
		_beat.visible = false
		_beat.chart = null
		return
	if _beat.chart == null:
		_beat.open({"bpm": BPM, "bars": BARS, "parade": {}, "title": ""})
		_beat.centre = 0.76                              # clear of the little map
		_seen_hits = 0
		set_meta("bad", 0)
		_beat.chart.t = t - phase_t
		for n: Dictionary in _beat.chart.notes:          # joined late: what is past is past
			n.judged = n.t < _beat.chart.t
	_beat.visible = playing and not world.pause_menu.visible and not world.map_screen.visible
	_beat.chart.t = t - phase_t


func _break(k: int) -> void:
	_broke = k
	var pot := _pot_nodes[k]
	pot.visible = false
	var at: Vector3 = PYRAMID[k] + POT
	for i in 3:
		_fx.splash(at, Color(0.98, 0.96, 0.9), 1.2)
		_fx.splash(at, [Color(1.0, 0.7, 0.1), Color(0.98, 0.3, 0.5), Color(0.3, 0.85, 0.5)][i], 1.6)
	_fx.stain(PYRAMID[k] + Vector3(0, paint_y + 0.01, 0.8), 1.7, Color(0.98, 0.96, 0.9))
	for i in 14:
		var b := BoxMesh.new()
		b.size = Vector3(0.14, 0.05, 0.11)
		var mi := PartyFx.part(self, b, Color(0.66, 0.28, 0.14), at)
		_shards.append({"node": mi, "v": Vector3(_rng.randf_range(-3, 3), _rng.randf_range(0, 4), _rng.randf_range(-2, 3))})
	sfx("glass_break", at, 4.0)
	sfx("gang_cheer", Vector3(0, 1.5, 3.0), 2.0)
	sfx("tasha_roll", Vector3(0, 1.5, 3.0))


func _left() -> void:
	super()
	if _beat != null:
		_beat.visible = false
		_beat.chart = null


func close() -> void:
	super()
	for side: Array in _extras:
		for h: Humanoid in side:
			h.visible = false
			h.process_mode = Node.PROCESS_MODE_DISABLED
	for n in _pot_nodes:
		n.visible = true
	if _fx != null:
		_fx.wash()


func _in_hand(i: int, pose: SportPose) -> void:
	# the team on the ground beats its dhols while the others climb
	if phase == PLAY and places[i].act == SportPose.NONE and pose.act == SportPose.NONE and not (at_top(team(i)) and smasher(team(i)) == i):
		pose.show_act(SportPose.DRUM, fposmod(age() * BPM / 100.0 + i * 0.07, 0.6))


func frame(delta: float) -> void:
	super(delta)
	ball.visible = false
	_shadow.visible = false
	if _tune != null:
		PartyFx.music(_tune, on() and my_place() >= 0 and phase == PLAY, "dhol_practice_100", -10.0)


func eye(_delta: float) -> Dictionary:
	var me := my_place()
	if me < 0:
		return {}
	var t := team(me)
	if phase == PLAY and at_top(t) and smasher(t) == me:
		return {"at": PYRAMID[t] + Vector3(3.0, 6.4, 5.6), "to": PYRAMID[t] + Vector3(0, 5.4, 0.3), "fov": 52.0}
	if phase == RESULT and winner >= 0 and winner < 2:
		return {"at": Vector3(PYRAMID[winner].x * 0.5, 4.2, 11.0), "to": PYRAMID[winner] + Vector3(0, 3.6, 0), "fov": 55.0}
	return {"at": Vector3(2.6, 4.3, 12.8), "to": Vector3(2.6, 3.2, 0), "fov": 58.0}


func paint(hud: Control, u: float) -> void:
	var me := my_place()
	var vs := hud.get_viewport_rect().size
	if phase != GATHER:
		var left := int(ceilf(time_left()))
		hud.score_line(u, TEAMS[0], level[0] + 1, TEAM_COLOURS[0], TEAMS[1], level[1] + 1, TEAM_COLOURS[1],
			"GOVINDA AALA RE" if phase != PLAY else "%d:%02d  ·  tiers" % [left / 60, left % 60])
		for k in 2:                                  # how near the next tier, and how shaky
			var x := vs.x * 0.5 + (-230.0 if k == 0 else 30.0) * u
			var sway_col := Color(0.4, 0.8, 0.45).lerp(Color(0.95, 0.3, 0.2), sway[k])
			for row in [[78.0, fill[k] if level[k] < TIERS else 1.0, Color(0.98, 0.85, 0.45), "climb"], [94.0, sway[k], sway_col, "sway"]]:
				var r := Rect2(x, row[0] * u, 200 * u, 10 * u)
				hud.draw_rect(r.grow(2 * u), GameHud.INK)
				hud.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(row[1], 0.0, 1.0), r.size.y)), row[2])
				hud.centred(Vector2(x + (-30.0 if k == 0 else 232.0) * u, (row[0] + 10.0) * u), row[3], int(14 * u), GameHud.CREAM)
	if phase == COUNT:
		hud.big(str(maxi(ceili(COUNT_IN - (age() - phase_t) - 0.6), 0)) if age() - phase_t < COUNT_IN - 0.6 else "GOVINDA!", u, Color(0.98, 0.85, 0.45))
	elif phase == RESULT:
		hud.big("A DRAW!" if winner == 2 else "%s BROKE IT!" % TEAMS[winner] if level[maxi(winner, 0)] >= TIERS else "%s WINS!" % TEAMS[maxi(winner, 0)], u, Color(0.98, 0.85, 0.45))
	if me < 0:
		return
	if _toast_t > 0.0:
		hud.mid(_toast, u, Color(0.98, 0.92, 0.75))
	if phase == PLAY:
		if at_top(team(me)) and smasher(team(me)) == me:
			hud.mid("BREAK THE HANDI!", u, Color(1.0, 0.8, 0.3))
			var v := swing_at(age() - phase_t)
			var r := Rect2(vs.x * 0.5 - 180 * u, vs.y - 110 * u, 360 * u, 22 * u)
			hud.draw_rect(r.grow(3 * u), GameHud.INK)
			hud.draw_rect(Rect2(vs.x * 0.5 - 180 * u * SWING_ZONE, r.position.y, 360 * u * SWING_ZONE, r.size.y), Color(0.35, 0.75, 0.4))
			hud.draw_rect(Rect2(vs.x * 0.5 + v * 176 * u - 4 * u, r.position.y - 6 * u, 8 * u, r.size.y + 12 * u), GameHud.CREAM)
			hud.keys([["Space", "swing when the mark is in the green"]], u)
		else:
			var rows := [["J  K", "on the beat"]]
			if pots[me] > 0:
				rows.append(["E", "throw water (%d)" % pots[me]])
			if hud.touch:
				rows = [["", "Tap left or right on the beat"]]
			hud.keys(rows, u)
