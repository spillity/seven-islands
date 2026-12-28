class_name RoamMatch
extends GroundMatch
## A game that goes through the city instead of standing on a ground: races and
## the train dash. The same eight places, umpire and take-over as GroundMatch;
## no ball and no teams. Computer players only fill up to `CREW`, and nobody
## gets in once it has set off.

const HIT := 1.1                   ## s a knock lasts
const AGAIN := 14.0                ## s the result stays up

## How one of them is getting on.
class Run:
	var s := 0.0                    ## m along whatever the game goes along
	var lat := 0.0                  ## and to the left of it
	var v := 0.0
	var fin := 0.0                  ## when they were done, 0 while they are not
	var out := false
	var hit := 0.0                  ## when somebody last got them
	var by := 0                     ## place + 1 of who it was
	var track := NetTrack.new()     ## of a computer player, as the umpire tells it
	var mind := {}

var home := Vector3.INF            ## where E gets one up
var runs: Array[Run] = []
var field := 0                     ## a bit for every place that takes part
var go_t := 0.0                    ## when it begins
var _word_t := 0.0                 ## the umpire's clock at the last word
var _phase_was := -1
var _hit_seen := 0.0
var _lines: Array = []             ## [text, since, colour]: big words on my screen


func grounds() -> Array:
	return [[home, title]]


func is_near(p: Vector3, r: float) -> bool:
	return p.distance_to(home) < r


func crew() -> int:                ## friends and computer players in all
	return 5


func at_most() -> float:           ## s before it is stopped
	return 420.0


func _begin() -> void:
	runs.clear()
	for i in PLACES:
		runs.append(Run.new())
	field = 0
	go_t = 0.0
	_phase_was = -1
	_hit_seen = 0.0


func in_it(i: int) -> bool:
	return i >= 0 and field & (1 << i) != 0


func players() -> Array:
	return range(PLACES).filter(in_it)


func started() -> bool:
	return phase != GATHER and age() >= go_t


func now_playing(i: int) -> bool:
	return in_it(i) and runs[i].fin == 0.0 and not runs[i].out


## Everybody in it, first to last: those who are done by their time, then the
## rest by how far they are, then whoever is out.
func order() -> Array:
	var all := players()
	all.sort_custom(_before)
	return all


func _before(a: int, b: int) -> bool:
	var x := runs[a]
	var y := runs[b]
	if x.out != y.out:
		return y.out
	if (x.fin > 0.0) != (y.fin > 0.0):
		return x.fin > 0.0
	if x.fin > 0.0 and x.fin != y.fin:
		return x.fin < y.fin
	var fa := _far(a)
	var fb := _far(b)
	return fa > fb if fa != fb else a < b


func _far(i: int) -> float:        ## m, for who is ahead of whom
	return runs[i].s


func rank(i: int) -> int:
	return order().find(i) + 1


func _to(p: int) -> void:
	phase = p
	phase_t = age()


# ------------------------------------------------------------------ the umpire

## Friends in it, and computer players until there are enough.
func _pick_field() -> void:
	field = 0
	var n := 0
	for i in PLACES:
		if places[i].who > 0:
			field |= 1 << i
			n += 1
	for i in PLACES:
		if n < crew() and places[i].who == 0:
			field |= 1 << i
			n += 1


func _op(from: int, op: int, a: Vector3, b: Vector3, t: float, n: int) -> void:
	if op == JOIN and phase != GATHER:
		return                          # it has set off without them
	if op == START and phase == result_phase() and place_of(from) >= 0:
		_again()
		return
	super(from, op, a, b, t, n)


func result_phase() -> int:
	return 90


func _again() -> void:
	var keep := places.map(func(p: Place) -> int: return p.who)
	_begin()
	for i in PLACES:
		places[i].who = keep[i]
	_to(GATHER)
	phase_t = age()


func _let_go(id: int) -> void:
	var i := place_of(id)
	if i >= 0 and phase != GATHER:
		field &= ~(1 << i)
	super(id)


## True once nobody is left to wait for.
func _all_done(patience: float) -> bool:
	var people := players().filter(func(i: int) -> bool: return places[i].who > 0)
	if people.is_empty() or age() > go_t + at_most():
		return true
	if people.all(func(i: int) -> bool: return not now_playing(i)):
		return true
	var first := INF
	for i: int in people:
		if runs[i].fin > 0.0:
			first = minf(first, runs[i].fin)
	return age() > first + patience


func _rule(delta: float) -> void:
	if phase == OVER:
		if age() > phase_t + 1.0:
			close()
	elif phase == result_phase():
		if age() > phase_t + AGAIN:
			_to(OVER)
	else:
		_run_it(delta)


func _run_it(_delta: float) -> void: pass


func _knock(i: int, by: int) -> void:
	if now_playing(i) and age() > runs[i].hit + HIT + 1.5:
		runs[i].hit = age()
		runs[i].by = by + 1


# ------------------------------------------------------------------ everybody

func tick(delta: float) -> void:
	super(delta)
	if not on():
		if _phase_was >= 0:
			_phase_was = -1
			_put_away()
		return
	if phase != _phase_was:
		var was := _phase_was
		_phase_was = phase
		_new_phase(was)
	var me := my_place()
	if me >= 0 and runs[me].hit > _hit_seen:
		_hit_seen = runs[me].hit
		if age() - _hit_seen < 3.0:
			_i_am_hit(runs[me].by - 1)


func _new_phase(_was: int) -> void: pass
func _i_am_hit(_by: int) -> void: pass
func add_obstacles(_out: Array) -> void: pass
func _put_away() -> void: pass                       ## everything that was built for it
func _gather(_inp: PlayerInput) -> void: pass        ## my keys while it gathers


func _came_in(_i: int) -> void:
	world.combat.arsenal.holster()
	world.hud.clear_toasts()


func _left() -> void:
	if _was_in < 0 and not world.player.held:
		return
	_was_in = -1
	world.player.held = false
	games.drop_camera()


func _keep_me_up() -> void: pass
func _put_me(_i: int, _delta: float) -> void: pass
func _bodies() -> void: pass


func frame(delta: float) -> void:
	for l: Array in _lines:
		l[1] += delta
	_lines = _lines.filter(func(l: Array) -> bool: return l[1] < 1.6)
	if on():
		_show(delta)


func shout(t: String, col := Color(0.98, 0.85, 0.45)) -> void:
	_lines = [[t, 0.0, col]]


func ui(id: String) -> void:
	if has_node("/root/Audio"):
		get_node("/root/Audio").ui(id)


func hear(r: NetPack.Reader, f: NetPlayer, t: float) -> void:
	_word_t = t
	super(r, f, t)


func _say(w: NetPack.Writer) -> void:
	w.u8(field)
	w.u32(BallFlight.ms(go_t))
	for i in PLACES:
		if not in_it(i):
			continue
		var r := runs[i]
		w.u32(BallFlight.ms(r.fin))
		w.u8(1 if r.out else 0)
		w.u32(BallFlight.ms(r.hit))
		w.u8(r.by)
		if places[i].who == 0:
			w.f32(r.s)
			w.small(r.lat)
			w.small(r.v)
	_say_more(w)


func _hear(r: NetPack.Reader) -> void:
	var fld := r.u8()
	var go := r.u32() / 1000.0
	var rows := {}
	for i in PLACES:
		if fld & (1 << i) == 0:
			continue
		var a := [r.u32() / 1000.0, r.u8(), r.u32() / 1000.0, r.u8()]
		if places[i].who == 0:
			a.append_array([r.f32(), r.small(), r.small()])
		rows[i] = a
	if r.bad:
		return
	if phase == GATHER and field != 0:
		_begin()                        # another round
	field = fld
	go_t = go
	for i: int in rows:
		var a: Array = rows[i]
		if a[0] > 0.0 or places[i].who != link.id or age() > runs[i].fin + 4.0:
			runs[i].fin = a[0]          # else it has not heard yet that I am in
		runs[i].out = a[1] != 0
		runs[i].hit = a[2]
		runs[i].by = mini(a[3], PLACES)
		if a.size() > 4:
			runs[i].track.add({"t": _word_t, "pos": Vector3(a[4], a[5], 0), "rot": Quaternion.IDENTITY, "vel": Vector3(a[6], 0, 0)})
	_hear_more(r)


func _say_more(_w: NetPack.Writer) -> void: pass
func _hear_more(_r: NetPack.Reader) -> void: pass


## Where a computer player is now, on a computer that is not running them.
func _follow_word(i: int) -> void:
	var f: NetPlayer = online.friends.get(umpire)
	var a := runs[i].track.at(f.then()) if f != null else {}
	if not a.is_empty():
		runs[i].s = a.pos.x
		runs[i].lat = a.pos.y
		runs[i].v = a.vel.x


# ------------------------------------------------------------------ on the screen

func _paint_lines(h: MatchHud, u: float) -> void:
	for l: Array in _lines:
		h.big(l[0], u, Color(l[2], clampf((1.6 - l[1]) * 2.5, 0.0, 1.0)))


static func clock(t: float) -> String:
	return "%d:%04.1f" % [int(t) / 60, fmod(maxf(t, 0.0), 60.0)]


static func nth(n: int) -> String:
	return str(n) + (["th", "st", "nd", "rd"][n] if n <= 3 else "th")


## Everybody in order, down the right-hand side.
func _paint_order(h: MatchHud, u: float, top: float) -> void:
	var vs := h.get_viewport_rect().size
	var all := order()
	var x := vs.x - 246 * u
	for k in all.size():
		var i: int = all[k]
		var y := (top + k * 28) * u
		var mine := i == my_place()
		h.draw_rect(Rect2(x, y, 230 * u, 25 * u), Color(GameHud.INK, 0.95 if mine else 0.78))
		h.draw_rect(Rect2(x, y, 4 * u, 25 * u), colour(i))
		h._text(Vector2(x + 12 * u, y + 18 * u), "%d" % (k + 1), int(16 * u), Color(GameHud.CREAM, 0.7))
		h._text(Vector2(x + 34 * u, y + 18 * u), called(i), int(16 * u), GameHud.CREAM if mine else GameHud.CREAM.darkened(0.1))
		var r := runs[i]
		var t := "out" if r.out else clock(r.fin - go_t) if r.fin > 0.0 else ""
		h._text(Vector2(x + 160 * u, y + 18 * u), t, int(15 * u), Color(0.98, 0.85, 0.45))


func colour(i: int) -> Color:
	return Online.colour(places[i].who) if places[i].who > 0 else Color(0.72, 0.68, 0.6)


## The result, in the middle.
func _paint_result(h: MatchHud, u: float) -> void:
	var vs := h.get_viewport_rect().size
	var all := order()
	if all.is_empty():
		return
	var won: int = all[0]
	h.centred(Vector2(vs.x * 0.5, vs.y * 0.24), "YOU WON!" if won == my_place() else "%s WINS" % called(won).to_upper(), int(56 * u), Color(0.98, 0.85, 0.45))
	var r := Rect2(vs.x * 0.5 - 220 * u, vs.y * 0.29, 440 * u, (18 + all.size() * 34) * u)
	h.draw_rect(r, GameHud.INK)
	for k in all.size():
		var i: int = all[k]
		var y := r.position.y + (32 + k * 34) * u
		var run := runs[i]
		h._text(Vector2(r.position.x + 18 * u, y), nth(k + 1), int(21 * u), Color(0.98, 0.85, 0.45) if k == 0 else Color(GameHud.CREAM, 0.7))
		h._text(Vector2(r.position.x + 82 * u, y), called(i), int(21 * u), colour(i).lightened(0.2))
		h._text(Vector2(r.end.x - 122 * u, y), "out" if run.out else clock(run.fin - go_t) if run.fin > 0.0 else "still going", int(19 * u), GameHud.CREAM)
	if my_place() >= 0:
		h.keys([["E", "Go again"], ["Esc", "Menu, leave"]], u)
