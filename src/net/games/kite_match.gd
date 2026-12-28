class_name KiteMatch
extends GroundMatch
## Kite fighting on Chowpatty beach, everybody for themselves. The strings are
## glass-coated: where two cross they saw at each other, and whoever's gives
## first watches their kite float away. Two points for a cut, one for catching
## a loose kite with your own. Two and a half minutes.
##
## All kites fly on one sheet of sky DEPTH metres out over the sea, so a kite is
## a Vector2 on it (x along the beach, y up). Everybody flies their own kite on
## their own computer and tells all the others (FLY); the umpire flies the
## computer players' and decides what is cut.

enum { FLY = 10 }
enum { COUNT = 1, PLAY, RESULT }
enum { DHEEL = 0, FREE, PULL }         ## string let out, held, hauled in
enum Ev { NONE, CUT, LOOT }

const LENGTH := 150.0
const COUNT_IN := 3.6
const DEPTH := 34.0
const GAP := 2.6                       ## m between two fliers
const SKY := Rect2(-25.0, 5.5, 50.0, 27.0)
const TOUCH := 1.3                     ## m between two strings that still saw at each other
const WEAR := 0.36                     ## of a string a second, at full saw
const BLUNT := 0.42                    ## a computer player's glass is not as sharp
const HEAL := 0.07
const BACK := 3.2                      ## s until a new kite is up
const FRESH := 1.6                     ## s a new kite cannot be cut
const LOOSE_FOR := 9.0
const CATCH := 2.6
const GUST_EVERY := 16.0
const GUST_FOR := 3.0
const COLOURS := [Color(0.93, 0.22, 0.20), Color(0.15, 0.62, 0.90), Color(0.98, 0.78, 0.16), Color(0.30, 0.72, 0.32),
	Color(0.93, 0.36, 0.72), Color(0.98, 0.52, 0.14), Color(0.52, 0.36, 0.86), Color(0.94, 0.93, 0.88)]


class Kite:
	var p := Vector2(0, 14)
	var v := Vector2.ZERO
	var hold := FREE
	var wear := 0.0
	var cuts := 0
	var loots := 0
	var gone := -99.0                  ## when it was cut; up again BACK later
	var said := -99.0                  ## when its flier last told me where it is
	var seen := Vector2(0, 14)         ## where it is drawn
	var node: Node3D

	func points() -> int:
		return cuts * 2 + loots


var kites: Array[Kite] = []
var loose: Array = []                  ## [x, y, when, whose]: cut kites floating off
var ev := [Ev.NONE, 0, 0, 0.0]         ## what, who, whose, when
## the umpire's
var _touched := {}                     ## place -> [when, by whom]
## mine
var _breath := 1.0                     ## how much longer I can haul
var _spent := false
var _tick := 0
var _pull_t := -9.0
var _ev_seen := 0.0
var _phase_seen := -1
var _loose_nodes: Array[Node3D] = []
var _saw_t := 0.0


func _ready() -> void:
	title = "Kite fighting"


func colour_of(i: int) -> Color:
	return COLOURS[i]


func _begin() -> void:
	for k in kites:
		if k.node != null:
			k.node.queue_free()
	kites = []
	for i in PLACES:
		var k := Kite.new()
		k.p = home(i)
		k.seen = k.p
		kites.append(k)
	loose = []
	ev = [Ev.NONE, 0, 0, 0.0]
	_touched = {}
	_breath = 1.0
	_ev_seen = 0.0
	_phase_seen = -1
	for n in _loose_nodes:
		n.queue_free()
	_loose_nodes = []


static func hand_x(i: int) -> float:
	return (i - 3.5) * GAP


static func home(i: int) -> Vector2:
	return Vector2((i - 3.5) * 5.6, 13.0 + (i * 5 % 8) * 1.4)


func spot(i: int) -> Vector3:
	return Vector3(hand_x(i), 0, 0)


func stand(i: int) -> Dictionary:
	return {"pos": spot(i), "yaw": 0.0}


func _line_up() -> void:
	for i in PLACES:
		places[i].pos = spot(i)
		places[i].yaw = 0.0


func up(i: int, t: float) -> bool:
	return t > kites[i].gone + BACK


func time_left() -> float:
	return LENGTH - (age() - phase_t)


# ------------------------------------------------------------------ how a kite flies

## The wind for everybody alike: 0, or a push along the beach. By the clock.
static func gust(t: float) -> float:
	var n := floori(t / GUST_EVERY)
	var into := t - n * GUST_EVERY - (GUST_EVERY - GUST_FOR)
	if into < 0.0:
		return 0.0
	return sin(into / GUST_FOR * PI) * (15.0 if hash(n) % 2 == 0 else -15.0)


## Seconds until the next gust, and its side, for the warning.
static func next_gust(t: float) -> Vector2:
	var n := floori(t / GUST_EVERY)
	return Vector2(GUST_EVERY - GUST_FOR - (t - n * GUST_EVERY), 1.0 if hash(n) % 2 == 0 else -1.0)


static func fly(k: Kite, stick: Vector2, hold: int, t: float, dt: float) -> void:
	k.hold = hold
	var push: float = [9.0, 24.0, 47.0][hold]
	var a := stick.limit_length(1.0) * push
	a.x += gust(t)
	a.y += [-5.0, 0.6, 1.5][hold]                      # let out, it sinks on the wind
	a += Vector2(sin(t * 1.7 + k.p.x), cos(t * 2.3 + k.p.x)) * 1.2
	k.v = (k.v + a * dt) * exp(-2.3 * dt)
	k.p += k.v * dt
	var in_sky := k.p.clamp(SKY.position, SKY.end)
	if in_sky.x != k.p.x:
		k.v.x *= -0.3
	if in_sky.y != k.p.y:
		k.v.y *= -0.3
	k.p = in_sky


## Where the strings of two kites meet: how far along (0 the hand, 1 the kite),
## or -1. Both run from a hand on the beach to a kite on the sheet.
static func crossing(ha: float, a: Vector2, hb: float, b: Vector2) -> float:
	var from := Vector2(ha - hb, 0.0)
	var way := (a - b) - from
	var l := way.length_squared()
	if l < 0.01:
		return -1.0
	var s := -from.dot(way) / l
	if s < 0.12 or s > 0.985:
		return -1.0
	return s if (from + way * s).length() < TOUCH else -1.0


## How hard a string saws at another, and how badly it suffers itself.
static func saw(k: Kite) -> float:
	return (0.18 + minf(k.v.length() / 17.0, 1.15)) * [0.5, 1.0, 1.5][k.hold]


static func suffers(k: Kite) -> float:
	return [0.4, 1.0, 1.3][k.hold]


# ------------------------------------------------------------------ the umpire

func _to(what: int) -> void:
	phase = what
	phase_t = age()


func _rule(delta: float) -> void:
	var t := age()
	for i in PLACES:
		places[i].pos = spot(i)
		places[i].yaw = 0.0
	match phase:
		GATHER:
			if t - phase_t > (12.0 if not online.friends.is_empty() else 5.0):
				_to(COUNT)
		COUNT:
			if t - phase_t > COUNT_IN:
				_to(PLAY)
		PLAY:
			_cutting(t, delta)
			_catching(t)
			if time_left() <= 0.0:
				for i in PLACES:
					do_act(i, SportPose.CHEER if i in best() else SportPose.SAD)
				_to(RESULT)
		RESULT:
			if t - phase_t > 9.0:
				_to(OVER)
		OVER:
			if t - phase_t > 1.0:
				close()
				return
	if phase != GATHER:
		for i in PLACES:
			if places[i].who == 0 and up(i, t):
				_computer(i, t, delta)
	loose = loose.filter(func(l: Array) -> bool: return t - l[2] < LOOSE_FOR)


## The places with the most points.
func best() -> Array:
	var top: int = kites.map(func(k: Kite) -> int: return k.points()).max()
	return range(PLACES).filter(func(i: int) -> bool: return kites[i].points() == top)


func _cutting(t: float, dt: float) -> void:
	var hurt := []
	hurt.resize(PLACES)
	hurt.fill(0.0)
	var most := hurt.duplicate()
	for i in PLACES:
		for j in range(i + 1, PLACES):
			if not _can_be_cut(i, t) or not _can_be_cut(j, t):
				continue
			if crossing(hand_x(i), kites[i].p, hand_x(j), kites[j].p) < 0.0:
				continue
			for pair: Array in [[i, j], [j, i]]:
				var bite: float = saw(kites[pair[1]]) * suffers(kites[pair[0]]) * (1.0 if places[pair[1]].who > 0 else BLUNT)
				hurt[pair[0]] += bite
				if bite > most[pair[0]]:           # whoever hurts it most gets the credit
					most[pair[0]] = bite
					_touched[pair[0]] = [t, pair[1]]
	var worst := -1
	for i in PLACES:
		var k := kites[i]
		if hurt[i] > 0.0:
			k.wear += hurt[i] * WEAR * dt
			if k.wear >= 1.0 and (worst < 0 or k.wear > kites[worst].wear):
				worst = i
		elif t - float(_touched.get(i, [-9.0])[0]) > 1.5:
			k.wear = maxf(0.0, k.wear - HEAL * dt)
	if worst >= 0:                         # one at a time: the other one has won
		_cut(worst, _touched[worst][1], t)


func _can_be_cut(i: int, t: float) -> bool:
	return t > kites[i].gone + BACK + FRESH


func _cut(i: int, by: int, t: float) -> void:
	var k := kites[i]
	kites[by].cuts += 1
	kites[by].wear = maxf(0.0, kites[by].wear - 0.35)     # winding in the fresh end
	loose.append([k.p.x, k.p.y, t, i])
	if loose.size() > 5:
		loose.pop_front()
	k.gone = t
	k.wear = 0.0
	k.p = Vector2(hand_x(i) * 1.5, SKY.position.y + 2.0)
	k.v = Vector2.ZERO
	ev = [Ev.CUT, by, i, t]
	do_act(by, SportPose.CHEER)


## Where a loose kite has got to: everybody works it out alike.
static func adrift(l: Array, t: float) -> Vector2:
	var u: float = t - l[2]
	return Vector2(l[0] + sin(u * 1.3 + l[3]) * 2.6 + u * (0.9 if l[3] % 2 == 0 else -0.9), l[1] + sin(u * 2.1) * 0.8 - u * 1.9)


func _catching(t: float) -> void:
	for l: Array in loose:
		if t - l[2] < 0.7:
			continue
		var at := adrift(l, t)
		for i in PLACES:
			if i != l[3] and up(i, t) and kites[i].p.distance_to(at) < CATCH:
				kites[i].loots += 1
				ev = [Ev.LOOT, i, l[3], t]
				loose.erase(l)
				return


## A computer player gets across somebody's string and saws at it.
func _computer(i: int, t: float, dt: float) -> void:
	var k := kites[i]
	var m: Dictionary = places[i].mind
	if t > float(m.get("until", 0.0)):
		m.until = t + _rng.randf_range(1.4, 3.2)
		m.hold = FREE
		m.after = -1
		if phase == PLAY and _rng.randf() < 0.5:
			var near := 99.0
			for j in PLACES:
				var d := absf(kites[j].p.x - k.p.x) + absi(i - j) * 2.0 + _rng.randf() * 14.0
				if j != i and absi(i - j) < 4 and _can_be_cut(j, t) and d < near:
					near = d
					m.after = j
		m.rest = Vector2(_rng.randf_range(-18.0, 18.0), _rng.randf_range(11.0, 27.0))
		m.cool = _rng.randf_range(0.0, 1.0)
	var to: Vector2 = m.rest
	var j: int = m.after
	if j >= 0 and up(j, t):
		# on the far side of the other's string at the same height: back and forth
		var side := hand_x(i) - hand_x(j)
		to = kites[j].p - Vector2(side, 0.0).limit_length(6.0) * (0.75 + 0.75 * sin(t * 2.4 + i)) + Vector2(0, 0.8 * sin(t * 1.1 + i * 2.0))
	var hold := FREE
	var stuck: bool = t - float(_touched.get(i, [-9.0])[0]) < 0.3
	if stuck and k.wear > 0.55 and m.cool < 0.55:
		hold = DHEEL
	elif stuck and m.cool > 0.35 and fmod(t + i, 1.6) < 0.7:
		hold = PULL
	for l: Array in loose:
		if m.cool > 0.6 and l[3] != i and adrift(l, t).distance_to(k.p) < 13.0:
			to = adrift(l, t)
	fly(k, (to - k.p) * 0.35 * (0.62 if hold == FREE else 0.8), hold, t, dt)


func _told(i: int, op: int, a: Vector3, b: Vector3, t: float, n: int) -> void:
	_overheard(i, op, a, b, t, n)


## A friend's kite, straight from them.
func _overheard(i: int, op: int, a: Vector3, b: Vector3, _t: float, n: int) -> void:
	if op != FLY:
		return
	var k := kites[i]
	if not up(i, age()):
		return
	k.p = Vector2(a.x, a.y).clamp(SKY.position, SKY.end)
	k.v = Vector2(b.x, b.y).limit_length(30.0)
	k.hold = clampi(n, 0, 2)
	k.said = age()


# ------------------------------------------------------------------ me

func _play(delta: float, inp: PlayerInput) -> void:
	var me := my_place()
	var t := age()
	if phase == RESULT or phase == OVER or not up(me, t):
		_breath = 1.0
		return
	var hold := FREE
	if inp.aim:
		hold = DHEEL
	elif inp.fire and not _spent:
		hold = PULL
	_breath = clampf(_breath + (-delta / 1.7 if hold == PULL else delta / 2.2), 0.0, 1.0)
	if _breath <= 0.0:
		_spent = true
	elif _breath > 0.3 and not inp.fire:
		_spent = false
	var k := kites[me]
	# a slow browser draws rarely: small steps all the same
	var left := minf(delta, 0.25)
	while left > 0.0:
		var dt := minf(left, 1.0 / 30.0)
		fly(k, Vector2(inp.move.x, inp.move.y), hold, t, dt)
		left -= dt
	if hold == PULL and t - _pull_t > 0.34:
		_pull_t = t
		_i_do(SportPose.KITE_PULL)
		sfx("whoosh", spot(me) + Vector3(0, 2, 0), -14.0)


func tick(delta: float) -> void:
	super(delta)
	if on() and my_place() >= 0 and phase in [COUNT, PLAY] and up(my_place(), age()):
		_tick += 1
		if _tick % 2 == 0 and not ruling():
			var k := kites[my_place()]
			ask(FLY, Vector3(k.p.x, k.p.y, 0), Vector3(k.v.x, k.v.y, 0), age(), k.hold)


func eye(_delta: float) -> Dictionary:
	var me := my_place()
	var k := kites[me].seen
	return {"at": Vector3(hand_x(me) * 0.8, 1.75, 6.4), "to": Vector3(k.x * 0.22, 14.5 + (k.y - 18.0) * 0.12, -DEPTH), "fov": 54.0}


func _in_hand(i: int, pose: SportPose) -> void:
	if pose.act == SportPose.NONE and phase != RESULT and phase != OVER:
		pose.show_act(SportPose.KITE, 0.0)


# ------------------------------------------------------------------ on everybody's screen

static func sky(p: Vector2) -> Vector3:
	return Vector3(p.x, p.y, -DEPTH)


static var _papers := {}


## A patang: a diamond of tissue on two sticks, a patch of another colour and
## a small fan of a tail. Bigger than life, or it would be a dot up there.
static func paper(col: Color) -> ArrayMesh:
	if _papers.has(col):
		return _papers[col]
	var m := MeshBuilder.new()
	var other := col.darkened(0.55) if col.get_luminance() > 0.45 else Color(0.97, 0.93, 0.80)
	var n := Vector3(0, 1.25, 0)
	var s := Vector3(0, -1.05, 0)
	var e := Vector3(1.25, 0.12, 0)
	var w := Vector3(-1.25, 0.12, 0)
	var c := Vector3(0, 0.12, 0.05)
	m.face(w, c, n, n, col, true)
	m.face(c, e, n, n, other, true)
	m.face(w, s, c, c, other, true)
	m.face(s, e, c, c, col, true)
	m.face(s, Vector3(-0.38, -1.62, 0), Vector3(0.38, -1.62, 0), s, col, true)
	m.beam(s, n, 0.05, Color(0.45, 0.32, 0.18))
	m.beam(w, Vector3(0, 0.42, 0), 0.045, Color(0.45, 0.32, 0.18))
	m.beam(Vector3(0, 0.42, 0), e, 0.045, Color(0.45, 0.32, 0.18))
	var mat := GroundSet.paint(true)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED      # tissue with the sun behind it
	_papers[col] = m.build(mat)
	return _papers[col]


func _kite_node(col: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = paper(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mi


func frame(delta: float) -> void:
	super(delta)
	var see: bool = on() and world._focus().distance_to(global_position) < SEEN
	for i in kites.size():
		if kites[i].node != null:
			kites[i].node.visible = see and up(i, age())
	for n in _loose_nodes:
		n.visible = false


func _show(delta: float) -> void:
	var t := age()
	for i in PLACES:
		var k := kites[i]
		if k.node == null:
			k.node = _kite_node(COLOURS[i])
		k.node.visible = up(i, t)
		if not k.node.visible:
			k.seen = Vector2(hand_x(i) * 1.5, SKY.position.y + 2.0)
			continue
		var at := k.p
		if places[i].who != link.id and not (ruling() and places[i].who == 0):
			at += k.v * clampf(t - k.said, 0.0, 0.35)     # it has gone on since they said so
			k.seen = k.seen.lerp(at, 1.0 - exp(-11.0 * delta))
		else:
			k.seen = k.seen.lerp(at, 1.0 - exp(-30.0 * delta))
		var nose := k.v + Vector2(0, 7.0)
		var tilt := atan2(-nose.x, nose.y) + sin(t * 3.1 + i) * 0.07
		k.node.transform = Transform3D(Basis(Vector3.BACK, tilt) * Basis(Vector3.RIGHT, 0.28), sky(k.seen))
	for n in loose.size():
		if n >= _loose_nodes.size():
			_loose_nodes.append(_kite_node(Color.WHITE))
		var l: Array = loose[n]
		var node := _loose_nodes[n] as MeshInstance3D
		node.mesh = paper(COLOURS[l[3]])
		node.visible = true
		node.transform = Transform3D(Basis(Vector3.BACK, sin((t - l[2]) * 2.6) * 1.1) * Basis(Vector3.UP, (t - l[2]) * 1.6), sky(adrift(l, t)))
	_hear_things(t)


func _hear_things(t: float) -> void:
	if phase != _phase_seen:
		_phase_seen = phase
		if phase == PLAY:
			sfx("whistle_police", Vector3(0, 1.5, 0), -6.0)
		elif phase == RESULT:
			sfx("gang_cheer", Vector3(0, 2, 0), 3.0)
	if ev[0] != Ev.NONE and ev[3] != _ev_seen:
		_ev_seen = ev[3]
		if t - ev[3] < 2.0:
			var me := my_place()
			sfx("whoosh", spot(ev[1]) + Vector3(0, 2, 0), 0.0)
			if ev[1] == me or ev[2] == me or me < 0:
				sfx("gang_cheer", Vector3(0, 2, 0), 1.0 if ev[1] == me else -8.0)
	var me := my_place()
	if me >= 0 and t > _saw_t and _contact(me) >= 0:
		_saw_t = t + 0.22
		sfx("ui_hit_tick", spot(me) + Vector3(0, 2, 0), -4.0)


## Whose string mine is across at this moment, or -1.
func _contact(i: int) -> int:
	var t := age()
	if not _can_be_cut(i, t) or phase != PLAY:
		return -1
	for j in PLACES:
		if j != i and _can_be_cut(j, t) and crossing(hand_x(i), kites[i].seen, hand_x(j), kites[j].seen) >= 0.0:
			return j
	return -1


## A point of kite `i`'s string, `s` along it: it hangs a little when let out.
func _along(i: int, s: float) -> Vector3:
	var from := Vector3(hand_x(i), 1.45, -0.4)
	var sag: float = [3.4, 1.2, 0.2][kites[i].hold]
	return from.lerp(sky(kites[i].seen), s) - Vector3(0, sin(s * PI) * sag * 0.6, 0)


func paint(h: Control, u: float) -> void:
	if phase == GATHER:
		return
	var me := my_place()
	var t := age()
	var vs: Vector2 = h.get_viewport_rect().size
	_strings(h, u, me, t)
	var rows := range(PLACES)
	rows.sort_custom(func(a: int, b: int) -> bool: return kites[a].points() > kites[b].points() if kites[a].points() != kites[b].points() else a < b)
	h.table(u, "Kites  ·  2 a cut, 1 a catch", rows.map(func(i: int) -> Array: return [called(i), str(kites[i].points()), COLOURS[i], i == me]))
	var left := maxf(time_left(), 0.0) if phase == PLAY else (LENGTH if phase == COUNT else 0.0)
	h.centred(Vector2(vs.x * 0.5, 44 * u), "%d:%02d" % [int(left) / 60, int(left) % 60], int(34 * u), GameHud.CREAM if left > 15.0 else Color(0.98, 0.45, 0.25))
	match phase:
		COUNT:
			h.big(str(clampi(ceili(COUNT_IN - (t - phase_t)), 1, 3)), u, GameHud.CREAM)
			if me >= 0:
				h.small(Vector2(vs.x * 0.5, vs.y * 0.44), "Get your string across theirs and keep it moving. Yours is the thick one.", u)
		RESULT:
			var top := best()
			var names := " AND ".join(top.map(func(i: int) -> String: return called(i).to_upper()))
			h.big("YOU RULE THE SKY!" if top == [me] else (names + " WIN" + ("S!" if top.size() == 1 else "!")), u, Color(0.98, 0.85, 0.45))
	if me < 0 or phase != PLAY:
		return
	var ago: float = t - ev[3]
	if ev[0] != Ev.NONE and ago < 1.7:
		if ev[0] == Ev.CUT and ev[1] == me:
			h.big("KAAT DIYA!  +2", u, Color(0.98, 0.85, 0.45))
		elif ev[0] == Ev.CUT and ev[2] == me:
			h.big("%s CUT YOU" % called(ev[1]).to_upper(), u, Color(0.98, 0.42, 0.28))
		elif ev[0] == Ev.LOOT and ev[1] == me:
			h.big("LAPET!  +1", u, Color(0.62, 0.90, 0.45))
		else:
			h.mid("%s cut %s" % [called(ev[1]), called(ev[2])] if ev[0] == Ev.CUT else "%s caught a loose kite" % called(ev[1]), u, Color(GameHud.CREAM, 0.85))
	elif not up(me, t):
		h.mid("Tying on a new kite...", u, GameHud.CREAM)
	else:
		var g := next_gust(t)
		if absf(gust(t)) > 1.0 or g.x > 0.0 and g.x < 1.6:
			h.mid("HAWA!  >>>" if g.y > 0.0 else "<<<  HAWA!", u, Color(0.65, 0.88, 1.0))
	var touch: bool = h.touch
	h.keys([["FIRE", "Hold: haul in, cuts best"], ["AIM", "Hold: let out, saves your string"]] if touch else
		[["W A S D", "Fly"], ["Left mouse", "Haul in, cuts best"], ["Right mouse", "Let out, saves your string"]], u)
	if up(me, t):
		h.power(_breath, u, 0.0, 1.0 if not _spent else 0.0)


## The strings, worn ones red, and sparks where two of them saw.
func _strings(h: Control, u: float, me: int, t: float) -> void:
	for i in PLACES:
		if not up(i, t) or phase == RESULT and i != me and not i in best():
			continue
		var pts := PackedVector2Array()
		for n in 11:
			var p: Vector2 = h.see(global_transform * _along(i, n / 10.0))
			if p != Vector2.INF:
				pts.append(p)
		if pts.size() < 2:
			continue
		var worn := kites[i].wear
		var col := Color(0.97, 0.96, 0.92).lerp(Color(1.0, 0.18, 0.08), smoothstep(0.05, 0.85, worn))
		h.draw_polyline(pts, Color(col, 1.0 if i == me else 0.62), (2.6 if i == me else 1.3) * u, true)
		var top := pts[-1]
		if i == me:
			_ring(h, top, u, worn)
		h.centred(top + Vector2(0, 40 * u), called(i) if i != me else "You", int(14 * u), Color(COLOURS[i].lerp(Color.WHITE, 0.35), 0.95))
	for i in PLACES:
		for j in range(i + 1, PLACES):
			if not _can_be_cut(i, t) or not _can_be_cut(j, t) or phase != PLAY:
				continue
			var s := crossing(hand_x(i), kites[i].seen, hand_x(j), kites[j].seen)
			if s < 0.0:
				continue
			var p: Vector2 = h.see(global_transform * ((_along(i, s) + _along(j, s)) * 0.5))
			if p == Vector2.INF:
				continue
			var mine := i == me or j == me
			for n in (7 if mine else 4):
				var a := hash(n * 31 + int(t * 24.0)) % 628 / 100.0
				var far := (10.0 + hash(n + int(t * 24.0) * 7) % 16) * u * (1.0 if mine else 0.6)
				h.draw_line(p + Vector2.from_angle(a) * 3.0 * u, p + Vector2.from_angle(a) * far, Color(1.0, 0.85, 0.35), 2.0 * u, true)


## Round my kite: how much of the string is left.
func _ring(h: Control, p: Vector2, u: float, worn: float) -> void:
	h.draw_arc(p, 31 * u, 0, TAU, 40, Color(0.05, 0.03, 0.02, 0.45), 5.0 * u, true)
	h.draw_arc(p, 31 * u, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - worn), 40, Color(0.45, 0.9, 0.5).lerp(Color(1.0, 0.25, 0.1), worn), 3.4 * u, true)


# ------------------------------------------------------------------ on the line

func _say(w: NetPack.Writer) -> void:
	for k in kites:
		w.small(k.p.x)
		w.small(k.p.y)
		w.small(k.v.x)
		w.small(k.v.y)
		w.u8(k.hold)
		w.u8(roundi(clampf(k.wear, 0.0, 1.0) * 255.0))
		w.u8(k.cuts)
		w.u8(k.loots)
		w.u32(BallFlight.ms(k.gone + 100.0))
	w.u8(loose.size())
	for l: Array in loose:
		w.small(l[0])
		w.small(l[1])
		w.u32(BallFlight.ms(l[2]))
		w.u8(l[3])
	w.u8(ev[0])
	w.u8(ev[1])
	w.u8(ev[2])
	w.u32(BallFlight.ms(ev[3]))


func _hear(r: NetPack.Reader) -> void:
	var t := age()
	for i in PLACES:
		var p := Vector2(r.small(), r.small())
		var v := Vector2(r.small(), r.small())
		var hold := mini(r.u8(), 2)
		var k := kites[i]
		k.wear = r.u8() / 255.0
		k.cuts = r.u8()
		k.loots = r.u8()
		var gone := r.u32() / 1000.0 - 100.0
		var cut := absf(gone - k.gone) > 0.01 and gone > 0.0
		k.gone = gone
		if cut:
			k.p = p
			k.v = Vector2.ZERO
		elif places[i].who != link.id and (places[i].who == 0 or places[i].who == umpire or t - k.said > 1.0):
			k.p = p                            # other friends tell me themselves
			k.v = v
			k.hold = hold
			if places[i].who == 0 or places[i].who == umpire:
				k.said = t
	loose = []
	for n in mini(r.u8(), 5):
		loose.append([r.small(), r.small(), r.u32() / 1000.0, mini(r.u8(), PLACES - 1)])
	var e := [mini(r.u8(), 2), mini(r.u8(), PLACES - 1), mini(r.u8(), PLACES - 1), r.u32() / 1000.0]
	if not r.bad:
		ev = e
