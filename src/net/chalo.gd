class_name Chalo
extends Control
## "Chalo!": friends drive to a game together, instead of being put down there.
## G opens a list of the games; picking one calls everybody, G comes along.
## All get the same place on their GPS and a list of who is how far. The first
## ones there win, and once everybody is in (or PATIENCE after the first) the
## game begins for all of them, also for whoever was still on the road.
##
## Nobody runs a trip: everyone says with their packets which one they are on,
## how far they still have to go and when they got there (`say`, `hear`), and
## every computer comes to the same end by itself. A trip is known by the
## moment it was called and who called it.

const PATIENCE := 45.0             ## s the others get after the first one is there
const INVITE_FOR := 60.0
const THERE := 20.0                ## m from the end of the route
const POINTS := [3, 2, 1]          ## the rest get 1 too
const CARD_FOR := 9.0
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_MINUS, KEY_EQUAL]
const KEY_NAMES := "123456789-="
const GOLD := Color(0.98, 0.85, 0.45)

class Rider:                       ## how somebody on the trip is getting on
	var left := 0.0                ## m to go
	var in_t := 0.0                ## the room's clock when they got there, 0 = on the road
	var drift := 0                 ## points for sliding
	var knocks := 0
	var car := Vector2i.ZERO       ## what they sat in: who gets there in one car shares the place
	var off := false               ## turned back

var online: Online
var trip := Vector2i.ZERO          ## x: room's clock in ms when it was called, y: by whom. Zero = none
var kind := 0
var points := 0                    ## won tonight
var riders := {}                   ## friend's number (mine too) -> Rider
var offered := Vector2i.ZERO       ## one I could come along on
var offered_kind := 0
var offered_t := 0.0
var open := false                  ## the list
var goal := Vector3.ZERO
var card := {}                     ## how the last one ended: {t, rows, notes}
var _theirs := {}                  ## friend -> trip they are on
var _drift0 := 0.0
var _knocks0 := 0
var _wait_open := 0.0              ## s I wait for somebody else to open the game
var _wait_kind := 0
var _over_t := 0.0
var _big := ["", 0.0]
var _font: Font


func setup(o: Online, ui: CanvasLayer) -> void:
	online = o
	name = "Chalo"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()
	ui.add_child(self)


func going() -> bool:
	return trip != Vector2i.ZERO


func now() -> float:
	return online.link.room_age


# ------------------------------------------------------------------ setting off

## Where a vehicle can get to for this game: the street in front of it.
func place_of(what: int) -> Vector3:
	return Places.lane_near(online.games.at(what))[0]


## The games one can drive to, the nearest first.
func choices() -> Array:
	var out: Array = online.games.matches.keys().filter(func(k: int) -> bool: return online.games.at(k).is_finite())
	var me: Vector3 = online.world._focus()
	out.sort_custom(func(a: int, b: int) -> bool: return online.games.at(a).distance_to(me) < online.games.at(b).distance_to(me))
	return out.slice(0, KEYS.size())


func title_of(what: int) -> String:
	return (online.games.matches[what] as GroundMatch).title


## I call everybody.
func call_all(what: int) -> void:
	_set_off(Vector2i(maxi(int(now() * 1000.0), 1), online.link.id), what)
	shout("CHALO!  %s" % title_of(what).to_upper())


func _set_off(t: Vector2i, what: int) -> void:
	open = false
	if online.games.mine() != null:
		online.games.leave()
	trip = t
	kind = what
	riders = {online.link.id: Rider.new()}
	card = {}
	offered = Vector2i.ZERO
	_wait_kind = 0
	_drift0 = online.world.chaos.drift_total
	_knocks0 = online.world.chaos.knocks
	goal = place_of(what)
	online.world._on_waypoint(goal)
	riders[online.link.id].left = _way_left()
	if online.world.player.in_vehicle == null and online.dead <= 0.0:
		online.bring_scooter()


func come_along() -> void:
	if offered == Vector2i.ZERO:
		return
	_set_off(offered, offered_kind)
	shout("CHALO!  %s" % title_of(kind).to_upper())


func turn_back() -> void:
	trip = Vector2i.ZERO
	riders = {}
	_drop_pin()


func _drop_pin() -> void:
	var hud: GameHud = online.world.hud
	if hud.has_waypoint and hud.waypoint_pos.distance_to(goal) < 1.0:
		online.world._on_waypoint(null)


## Metres I still have to go.
func _way_left() -> float:
	var world: Node = online.world
	var d: float = world._focus().distance_to(goal)
	if world.hud.has_waypoint and world.hud.waypoint_pos.distance_to(goal) < 1.0 and world.waypoint_nav.path.size() > 1:
		return maxf(world.waypoint_nav.remaining(), d)
	return d * 1.25


func _am_there() -> bool:
	var p: Vector3 = online.world._focus()
	if p.distance_to(goal) < THERE:
		return true
	return p.distance_to(online.games.at(kind)) < GroundGames.NEAR.get(kind, 7.0) + 5.0


# ------------------------------------------------------------------ every tick

func tick(delta: float) -> void:
	_big[1] = maxf(_big[1] - delta, 0.0)
	if not card.is_empty():
		card.t -= delta
		if card.t <= 0.0:
			card = {}
	if offered != Vector2i.ZERO:
		offered_t -= delta
		if offered_t <= 0.0 or not _theirs.values().has(offered):
			offered = Vector2i.ZERO
	if _wait_kind != 0:
		_open_or_join(delta)
	if open and (not _can_open()):
		open = false
	if not going():
		return
	if online.games.mine() != null:       # they went into a game some other way
		turn_back()
		return
	var me: Rider = riders[online.link.id]
	if me.in_t == 0.0:
		me.left = _way_left()
		me.drift = int(online.world.chaos.drift_total - _drift0)
		me.knocks = online.world.chaos.knocks - _knocks0
		me.car = _car()
		if online.dead <= 0.0 and _am_there():
			me.in_t = now()
			me.left = 0.0
			_drop_pin()
			shout("%s there!" % RoamMatch.nth(place(online.link.id)))
			online.ui("sting_mission_pass" if place(online.link.id) == 1 else "checkpoint")
	_over_t = _over_t + delta if _over() else 0.0
	if _over_t > 1.0:                      # long enough for all to have heard who came in when
		_over_t = 0.0
		_finish()


func _car() -> Vector2i:
	var v: Vehicle = online.world.player.in_vehicle
	if v == null:
		return Vector2i.ZERO
	var r := online._ride_of(v)
	return Vector2i(online.link.id, online.number_of(v)) if r == null else Vector2i(r.owner_id, r.id)


func on_the_road() -> Array:
	return riders.keys().filter(func(id: int) -> bool: return riders[id].in_t == 0.0 and not riders[id].off)


func _first_in() -> float:
	var t := INF
	for r: Rider in riders.values():
		if r.in_t > 0.0:
			t = minf(t, r.in_t)
	return t


func _over() -> bool:
	return on_the_road().is_empty() or now() > _first_in() + PATIENCE


## Everybody, first to last. Friends in one car come in together: a car's
## earliest arrival counts for all who sat in it.
func order() -> Array:
	var ids := riders.keys().filter(func(id: int) -> bool: return not riders[id].off)
	ids.sort_custom(func(a: int, b: int) -> bool:
		var ta := _in_at(a)
		var tb := _in_at(b)
		if ta != tb:
			return ta < tb
		if ta == INF and riders[a].left != riders[b].left:
			return riders[a].left < riders[b].left
		return a < b)
	return ids


func _in_at(id: int) -> float:
	var r: Rider = riders[id]
	if r.in_t == 0.0:
		return INF
	var t := r.in_t
	for o: Rider in riders.values():
		if o != r and o.in_t > 0.0 and o.car == r.car and r.car != Vector2i.ZERO and absf(o.in_t - r.in_t) < 4.0:
			t = minf(t, o.in_t)
	return t


## 1 for the first car in, 2 for the next, ...
func place(id: int) -> int:
	var mine := _in_at(id)
	var ahead := {}
	for o: int in riders:
		var t := _in_at(o)
		if not riders[o].off and t < mine:
			ahead[t] = true
	return ahead.size() + 1


static func worth(pl: int) -> int:
	return POINTS[clampi(pl - 1, 0, POINTS.size() - 1)]


func _finish() -> void:
	var rows: Array = []
	for id: int in order():
		var there: bool = riders[id].in_t > 0.0
		rows.append([online.link.name_of(id) if id != online.link.id else online.link.my_name, place(id) if there else 0, worth(place(id)) if there else 0, id])
	card = {"t": CARD_FOR, "rows": rows, "notes": awards(riders, func(id: int) -> String: return online.link.my_name if id == online.link.id else online.link.name_of(id))}
	if riders[online.link.id].in_t > 0.0 and riders.size() > 1:
		points += worth(place(online.link.id))
	var opener: int = riders.keys().filter(func(id: int) -> bool: return not riders[id].off).min()
	_wait_kind = kind
	_wait_open = 0.0 if opener == online.link.id else 3.0
	trip = Vector2i.ZERO
	riders = {}
	_drop_pin()


## What else is worth telling: who slid most, who hit most.
static func awards(all: Dictionary, name_of: Callable) -> Array:
	var out: Array = []
	if all.size() < 2:
		return out
	var ids := all.keys()
	var most := func(what: String) -> int:
		return ids.reduce(func(a: int, b: int) -> int: return b if all[b].get(what) > all[a].get(what) else a)
	var s: int = most.call("drift")
	if all[s].drift >= 300:
		out.append("Most sideways: %s" % name_of.call(s))
	var k: int = most.call("knocks")
	if all[k].knocks >= 3:
		out.append("Dent king: %s, %d knocks" % [name_of.call(k), all[k].knocks])
	var clean := ids.filter(func(id: int) -> bool: return all[id].knocks == 0 and all[id].in_t > 0.0)
	if clean.size() == 1:
		out.append("Not a scratch: %s" % name_of.call(clean[0]))
	return out


## One of us opens the game, the others go in as soon as they see it open.
func _open_or_join(delta: float) -> void:
	_wait_open -= delta
	var m: GroundMatch = online.games.matches[_wait_kind]
	if online.games.mine() != null:
		_wait_kind = 0
	elif m.on() and m.phase != GroundMatch.GATHER and m is RoamMatch:
		_wait_kind = 0                    # set off without me: J or E for the next one
	elif m.on() or _wait_open <= 0.0:
		if online.dead > 0.0 or online.world.crashes.is_adi_down():
			return
		online.games.join(_wait_kind)
		_wait_kind = 0


# ------------------------------------------------------------------ on the line

func say(w: NetPack.Writer) -> void:
	w.u8(mini(points, 255))
	w.u8(1 if going() else 0)
	if not going():
		return
	var me: Rider = riders[online.link.id]
	w.u32(trip.x)
	w.u8(trip.y)
	w.u8(kind)
	w.u16(mini(int(me.left), 65535))
	w.u32(BallFlight.ms(me.in_t))
	w.u16(mini(me.drift, 65535))
	w.u8(mini(me.knocks, 255))
	w.u8(me.car.x)
	w.u16(me.car.y)


func hear(r: NetPack.Reader, f: NetPlayer) -> void:
	f.trips = r.u8()
	var t := Vector2i.ZERO
	var x := Rider.new()
	var what := 0
	if r.u8() == 1:
		t = Vector2i(r.u32(), r.u8())
		what = r.u8()
		x.left = float(r.u16())
		x.in_t = r.u32() / 1000.0
		x.drift = r.u16()
		x.knocks = r.u8()
		x.car = Vector2i(r.u8(), r.u16())
	if r.bad or t != Vector2i.ZERO and not online.games.matches.has(what):
		return
	var was: Vector2i = _theirs.get(f.id, Vector2i.ZERO)
	_theirs[f.id] = t
	if going() and t == trip:
		if not riders.has(f.id):
			online.hud.say("%s is coming along." % f.who, Online.colour(f.id))
		elif riders[f.id].in_t == 0.0 and x.in_t > 0.0:
			riders[f.id] = x
			online.hud.say("%s is there, %s." % [f.who, RoamMatch.nth(place(f.id))], Online.colour(f.id))
		riders[f.id] = x
	elif going() and riders.has(f.id) and riders[f.id].in_t == 0.0:
		riders[f.id].off = true            # turned back, or found it over before I did
	elif not going() and t != Vector2i.ZERO and t != was and x.in_t == 0.0 and offered == Vector2i.ZERO and _wait_kind == 0:
		offered = t
		offered_kind = what
		offered_t = INVITE_FOR
		online.ui("checkpoint")


func gone(id: int) -> void:
	_theirs.erase(id)
	if riders.has(id) and riders[id].in_t == 0.0:
		riders[id].off = true


# ------------------------------------------------------------------ keys

func _can_open() -> bool:
	return not online.cheats.typing() and not online.world.map_screen.visible and not online.world.pause_menu.visible


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or online == null or not _can_open():
		return
	var code := key.physical_keycode
	if open:
		if code == KEY_ESCAPE or code == KEY_G:
			open = false
		elif code == KEY_0 and going():
			open = false
			turn_back()
		elif KEYS.has(code) and KEYS.find(code) < choices().size():
			call_all(choices()[KEYS.find(code)])
		else:
			return
		get_viewport().set_input_as_handled()
	elif code == KEY_G and online.games.mine() == null:
		press()
		get_viewport().set_input_as_handled()


func press() -> void:
	if offered != Vector2i.ZERO and not going():
		come_along()
	else:
		open = true


# ------------------------------------------------------------------ on the screen

func shout(t: String) -> void:
	_big = [t, 2.2]


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if online == null or online.world.map_screen.visible or online.world.pause_menu.visible:
		return
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	if not card.is_empty():
		_draw_card(vs, u)
	if online.games.mine() != null:
		return
	if _big[1] > 0.0:
		_mid(Vector2(vs.x * 0.5, vs.y * 0.27), _big[0], int(46 * u), Color(GOLD, clampf(_big[1] * 2.0, 0.0, 1.0)))
	if open:
		_draw_list(vs, u)
	elif going():
		_draw_riders(vs, u)
	elif offered != Vector2i.ZERO:
		var r := Rect2(vs.x * 0.5 - 270 * u, 96 * u, 540 * u, 66 * u)
		draw_rect(r, GameHud.INK)
		draw_rect(Rect2(r.position, Vector2(5 * u, r.size.y)), Online.colour(offered.y))
		var by := online.link.name_of(offered.y)
		_mid(Vector2(vs.x * 0.5, r.position.y + 28 * u), "%s: Chalo, %s!  %.1f km" % [by, title_of(offered_kind).to_lower(), online.world._focus().distance_to(place_of(offered_kind)) * 1.25 / 1000.0], int(21 * u), GameHud.CREAM)
		_mid(Vector2(vs.x * 0.5, r.position.y + 54 * u), "G  ·  Drive there with them", int(18 * u), GOLD)
	else:
		_text(Vector2(18 * u, vs.y - 58 * u), "G  ·  Chalo, drive to a game", int(15 * u), Color(GameHud.CREAM, 0.7))
	_draw_chai(vs, u)


func _draw_list(vs: Vector2, u: float) -> void:
	var all := choices()
	var n := all.size() + (1 if going() else 0)
	var r := Rect2(vs.x * 0.5 - 250 * u, vs.y * 0.2, 500 * u, (92 + n * 32) * u)
	draw_rect(r, Color(GameHud.INK, 0.92))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), GameHud.TEAL)
	_text(r.position + Vector2(22, 40) * u, "Chalo, kidhar?", int(27 * u), GOLD)
	for i in all.size():
		var y := r.position.y + (74 + i * 32) * u
		var k: int = all[i]
		_text(Vector2(r.position.x + 22 * u, y), KEY_NAMES[i], int(20 * u), GameHud.TEAL.lightened(0.35))
		_text(Vector2(r.position.x + 56 * u, y), title_of(k) + ("  ·  on now" if online.games.matches[k].on() else ""), int(20 * u), GameHud.CREAM)
		_text(Vector2(r.end.x - 84 * u, y), "%.1f km" % (online.world._focus().distance_to(online.games.at(k)) * 1.25 / 1000.0), int(17 * u), Color(GameHud.CREAM, 0.7))
	if going():
		_text(Vector2(r.position.x + 22 * u, r.position.y + (74 + all.size() * 32) * u), "0    Turn back", int(20 * u), Color(GameHud.CREAM, 0.8))
	_text(Vector2(r.position.x + 22 * u, r.end.y - 12 * u), "Your friends get the call and the same route  ·  G closes", int(14 * u), Color(GameHud.CREAM, 0.6))


func _draw_riders(vs: Vector2, u: float) -> void:
	var all := order()
	var x := vs.x - 246 * u
	var top := 268.0
	_text(Vector2(x, (top - 8) * u), "Chalo: %s" % title_of(kind).to_lower(), int(17 * u), GOLD)
	for i in all.size():
		var id: int = all[i]
		var r: Rider = riders[id]
		var y := (top + i * 28) * u
		draw_rect(Rect2(x, y, 230 * u, 25 * u), Color(GameHud.INK, 0.95 if id == online.link.id else 0.75))
		draw_rect(Rect2(x, y, 4 * u, 25 * u), Online.colour(id))
		_text(Vector2(x + 12 * u, y + 18 * u), "%d" % (i + 1), int(16 * u), Color(GameHud.CREAM, 0.7))
		_text(Vector2(x + 34 * u, y + 18 * u), online.link.my_name if id == online.link.id else online.link.name_of(id), int(16 * u), GameHud.CREAM)
		_text(Vector2(x + 166 * u, y + 18 * u), "there" if r.in_t > 0.0 else "%d m" % (int(r.left / 10.0) * 10), int(15 * u), GOLD if r.in_t > 0.0 else GameHud.CREAM)
	var first := _first_in()
	if first < INF:
		var s := ceili(maxf(first + PATIENCE - now(), 0.0))
		_text(Vector2(x, (top + all.size() * 28 + 20) * u), "Starts in %d s, or when all are in" % s, int(14 * u), GameHud.CREAM)


func _draw_card(vs: Vector2, u: float) -> void:
	var rows: Array = card.rows
	if rows.size() < 2:
		return
	var a := clampf(card.t, 0.0, 1.0)
	var r := Rect2(vs.x - 306 * u, 262 * u, 290 * u, (50 + rows.size() * 27 + card.notes.size() * 22) * u)
	draw_rect(r, Color(GameHud.INK, 0.9 * a))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), Color(GOLD, a))
	_text(r.position + Vector2(14, 28) * u, "First there", int(19 * u), Color(GOLD, a))
	for i in rows.size():
		var y := r.position.y + (54 + i * 27) * u
		_text(Vector2(r.position.x + 14 * u, y), RoamMatch.nth(rows[i][1]) if rows[i][1] > 0 else "late", int(17 * u), Color(GameHud.CREAM, 0.7 * a))
		_text(Vector2(r.position.x + 62 * u, y), rows[i][0], int(17 * u), Color(Online.colour(rows[i][3]).lightened(0.2), a))
		if rows[i][2] > 0:
			_text(Vector2(r.end.x - 44 * u, y), "+%d" % rows[i][2], int(17 * u), Color(GOLD, a))
	for i in card.notes.size():
		_text(Vector2(r.position.x + 14 * u, r.position.y + (56 + rows.size() * 27 + i * 22) * u), card.notes[i], int(15 * u), Color(GameHud.CREAM, 0.85 * a))


func _draw_chai(vs: Vector2, u: float) -> void:
	var c := online.chai
	if not c.on():
		return
	var r := Rect2(vs.x * 0.5 - 130 * u, vs.y - 40 * u, 260 * u, 12 * u)
	draw_rect(r.grow(3 * u), GameHud.INK)
	draw_rect(Rect2(r.position, Vector2(r.size.x * c.level, r.size.y)), Color(1.0, 0.55, 0.2) if c.burning else Color(0.80, 0.52, 0.28))
	var tell := "Shift  ·  Chai"
	if c.burning:
		tell = "Full speed!"
	elif c.why != "":
		tell = c.why
	var w := _font.get_string_size(tell, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x
	draw_rect(Rect2(vs.x * 0.5 - w * 0.5 - 8 * u, r.position.y - 25 * u, w + 16 * u, 22 * u), GameHud.INK)
	_mid(Vector2(vs.x * 0.5, r.position.y - 9 * u), tell, int(15 * u), GameHud.CREAM)


func _mid(p: Vector2, t: String, fs: int, col: Color) -> void:
	_text(p - Vector2(_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, 0), t, fs, col)


func _text(p: Vector2, t: String, fs: int, col: Color) -> void:
	draw_string_outline(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 6), Color(0.05, 0.03, 0.02, 0.85 * col.a))
	draw_string(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
