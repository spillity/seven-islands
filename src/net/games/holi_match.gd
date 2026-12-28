class_name HoliMatch
extends GroundMatch
## Holi on the beach: water balloons of colour, four a side, two minutes.
##
## Hold the button to draw your arm back, let go to throw where you look. A
## balloon that bursts beside somebody colours them: a point, two for a direct
## hit. Six balloons to the hand; the drums fill it again. Now and then a gold
## matka stands in the middle, and whoever grabs it has one throw that drenches
## everybody for metres round. Nobody gets hurt.
##
## The umpire flies every balloon and says who got wet; my own throw is shown
## at once.

enum { THROW = 10 }
enum { COUNT = 1, PLAY, RESULT }

const R := 19.0
const LENGTH := 120.0
const COUNT_IN := 3.6
const HAND := 6                       ## balloons one can hold
const CHARGE_T := 0.7
const SPLASH := 1.6
const MATKA_SPLASH := 4.2
const MATKA_EVERY := 25.0
const TUBS := [Vector3(-7, 0, -10), Vector3(7, 0, 10), Vector3(-7, 0, 10), Vector3(7, 0, -10)]
const SCREENS := [Vector3(-4.5, 0, 0), Vector3(4.5, 0, 0), Vector3(0, 0, -5.5), Vector3(0, 0, 5.5)]
const SCREEN_HALF := Vector2(1.3, 1.9)     ## half the width, the height
const SCREEN_COL := [Color(0.93, 0.20, 0.52), Color(0.98, 0.74, 0.08), Color(0.12, 0.66, 0.40), Color(0.16, 0.45, 0.86)]
const HOLI := [Color(0.98, 0.10, 0.45), Color(1.0, 0.78, 0.02), Color(0.08, 0.72, 0.30), Color(0.10, 0.42, 0.95)]
const SHOWN := 10                     ## bursts a packet repeats

var scores := []                      ## by place
var ammo := []
var paint_of := []                    ## by place: Vector4, how much of each colour
var matka_full := []                  ## by place: the gold matka is in their hand
var matka_there := false
var balloons: Array = []              ## {id, by, t0, from, to, big}
var bursts: Array = []                ## {n, at, by, big, mask}
var winner := -1                      ## team, 2 for a draw
var _burst_n := 0
var _next_id := 0
var _matka_t := 0.0
var _think := {}
var _goal := {}
var _strafe := {}
## on my screen
var _seen_burst := -1
var _charge := -1.0
var _mine: Array = []                 ## my throws the umpire has not answered yet
var _last_throw := -9.0
var _splats: Array = []               ## [{at, r, col, t}] across my view
var _toast := ""
var _toast_t := 0.0
var _props: Node3D
var _fx: PartyFx
var _flying: Array[MeshInstance3D] = []
var _mark: MeshInstance3D
var _matka: Node3D
var _coats := {}                      ## Humanoid -> ShaderMaterial
var _tune: AudioStreamPlayer
var _count_seen := -1


func _ready() -> void:
	title = "Holi"


static func colour_of(i: int) -> int:
	return i % 4


func _begin() -> void:
	scores = []
	ammo = []
	paint_of = []
	matka_full = []
	for i in PLACES:
		scores.append(0)
		ammo.append(HAND)
		paint_of.append(Vector4.ZERO)
		matka_full.append(false)
	balloons = []
	bursts = []
	matka_there = false
	winner = -1
	_matka_t = 0.0
	_think = {}
	_goal = {}
	_strafe = {}
	_mine = []
	_charge = -1.0
	_seen_burst = -1
	_splats = []
	_count_seen = -1
	if _fx != null:
		_fx.wash()


func _home(i: int) -> Vector3:
	return Vector3(-13.0 if team(i) == 0 else 13.0, 0, (i / 2 - 1.5) * 3.2)


func _line_up() -> void:
	for i in PLACES:
		places[i].pos = _home(i)
		places[i].yaw = yaw_to(-_home(i))


func spot(i: int) -> Vector3:
	return _home(i)


func stand(i: int) -> Dictionary:
	if phase == GATHER or phase == COUNT:
		return {"pos": _home(i), "yaw": yaw_to(Vector3(-_home(i).x, 0, 0))}
	return {}


func time_left() -> float:
	return LENGTH - (age() - phase_t) if phase == PLAY else (LENGTH if phase < PLAY else 0.0)


func team_score(t: int) -> int:
	var n := 0
	for i in PLACES:
		if team(i) == t:
			n += scores[i]
	return n


# ------------------------------------------------------------------ the flight

static func flight_time(from: Vector3, to: Vector3) -> float:
	return 0.22 + Vector2(to.x - from.x, to.z - from.z).length() * 0.042


## Where a balloon is `u` of the way (0..1).
static func arc(from: Vector3, to: Vector3, u: float) -> Vector3:
	var h := 0.3 + Vector2(to.x - from.x, to.z - from.z).length() * 0.075
	return from.lerp(to, u) + Vector3(0, h * 4.0 * u * (1.0 - u), 0)


## Does the step from a to b go through one of the hung cloths?
static func screened(a: Vector3, b: Vector3) -> bool:
	for k in SCREENS.size():
		var c: Vector3 = SCREENS[k]
		var across := k < 2                        # these two hang along z
		var da := a.x - c.x if across else a.z - c.z
		var db := b.x - c.x if across else b.z - c.z
		if da * db >= 0.0:
			continue
		var p := a.lerp(b, da / (da - db))
		if absf(p.z - c.z if across else p.x - c.x) < SCREEN_HALF.x and p.y < SCREEN_HALF.y:
			return true
	return false


# ------------------------------------------------------------------ the umpire

func _to(what: int) -> void:
	phase = what
	phase_t = age()


func _rule(delta: float) -> void:
	var t := age()
	match phase:
		GATHER:
			if t - phase_t > (12.0 if not online.friends.is_empty() else 5.0):
				_begin()
				_to(COUNT)
		COUNT:
			if t - phase_t > COUNT_IN:
				_to(PLAY)
				_matka_t = t + 12.0
		PLAY:
			_rule_play(t, delta)
			if t - phase_t > LENGTH:
				var a := team_score(0)
				var b := team_score(1)
				winner = 2 if a == b else (0 if a > b else 1)
				balloons = []
				for i in PLACES:
					do_act(i, SportPose.CHEER if winner == 2 or team(i) == winner else SportPose.SAD)
				_to(RESULT)
		RESULT:
			if t - phase_t > 10.0:
				_to(OVER)
		OVER:
			if t - phase_t > 1.0:
				close()


func _rule_play(t: float, delta: float) -> void:
	if not matka_there and t > _matka_t and not matka_full.has(true):
		matka_there = true
	for i in PLACES:
		var w := where(i)
		if ammo[i] < HAND and TUBS.any(func(p: Vector3) -> bool: return Vector2(w.x - p.x, w.z - p.z).length() < 1.7):
			ammo[i] = HAND
		if matka_there and Vector2(w.x, w.z).length() < 1.4:
			matka_there = false
			matka_full[i] = true
			_matka_t = t + MATKA_EVERY
		if places[i].who == 0:
			_computer(i, t, delta)
	for b: Dictionary in balloons.duplicate():
		var dur := flight_time(b.from, b.to)
		var u1 := clampf((t - float(b.t0)) / dur, 0.0, 1.0)
		var u0 := clampf((t - delta - float(b.t0)) / dur, 0.0, 1.0)
		var struck := -1
		var at := arc(b.from, b.to, u1)
		var blocked := false
		for s in 4:                                  # in small steps: it flies fast
			var p := arc(b.from, b.to, lerpf(u0, u1, (s + 1) / 4.0))
			if screened(arc(b.from, b.to, lerpf(u0, u1, s / 4.0)), p):
				blocked = true
				at = p
				break
			for i in PLACES:
				var w := where(i)
				if team(i) != team(b.by) and p.y < 1.9 and Vector2(p.x - w.x, p.z - w.z).length() < 0.6:
					struck = i
					at = p
					break
			if struck >= 0:
				break
		if struck >= 0 or blocked or u1 >= 1.0:
			balloons.erase(b)
			_burst(b, at, struck, blocked)


func _burst(b: Dictionary, at: Vector3, direct: int, blocked: bool) -> void:
	var r: float = MATKA_SPLASH if b.big else SPLASH
	var mask := 0
	for i in PLACES:
		if team(i) == team(b.by):
			continue
		var w := where(i)
		var d := Vector2(at.x - w.x, at.z - w.z).length()
		if i != direct and (d > r or blocked and not b.big):
			continue
		mask |= 1 << i
		scores[b.by] += 2 if i == direct else 1
		var v: Vector4 = paint_of[i]
		var k := colour_of(b.by)
		v[k] = minf(v[k] + (0.4 if b.big else (0.22 if i == direct else 0.13)), 1.0)
		paint_of[i] = v
		if places[i].who == 0:
			_think[i] = maxf(float(_think.get(i, 0.0)), age() + 0.5)     # wipes their eyes
	_burst_n = (_burst_n + 1) % 60000
	bursts.append({"n": _burst_n, "at": at, "by": int(b.by), "big": bool(b.big), "mask": mask})
	if bursts.size() > SHOWN:
		bursts.pop_front()


func _throw(i: int, from: Vector3, to: Vector3, t: float) -> void:
	var big: bool = matka_full[i]
	if not big:
		if ammo[i] <= 0:
			return
		ammo[i] -= 1
	matka_full[i] = false
	_next_id = (_next_id + 1) % 250
	balloons.append({"id": _next_id, "by": i, "t0": t, "from": from, "to": to, "big": big})
	do_act(i, SportPose.THROW, t)


func _told(i: int, op: int, a: Vector3, b: Vector3, t: float, _n: int) -> void:
	if op != THROW or phase != PLAY or balloons.size() > 30:
		return
	var from := a.clamp(Vector3(-40, 0.5, -40), Vector3(40, 3, 40))
	var to := b.clamp(Vector3(-40, 0, -40), Vector3(40, 2, 40))
	if from.distance_to(where(i)) > 5.0 or from.distance_to(to) > 26.0:
		return
	_throw(i, from, to, clampf(t, age() - 0.4, age() + 0.1))


## Fill up, go for the matka, else close in on somebody and pelt them.
func _computer(i: int, t: float, delta: float) -> void:
	var p := places[i]
	var foe := -1
	var fd := INF
	for j in PLACES:
		var d := p.pos.distance_to(where(j))
		if team(j) != team(i) and d < fd:
			fd = d
			foe = j
	var at := where(foe)
	var to := at
	var pace := 4.2
	if ammo[i] <= 0 and not matka_full[i]:
		var best: Vector3 = TUBS[0]
		for tub: Vector3 in TUBS:
			if p.pos.distance_to(tub) < p.pos.distance_to(best):
				best = tub
		to = best
		pace = 5.0
	elif matka_there and i % 4 == 1 or matka_there and p.pos.length() < 7.0:
		to = Vector3.ZERO
		pace = 5.0
	else:
		if t > float(_strafe.get(i, [0.0])[0]):
			_strafe[i] = [t + _rng.randf_range(1.0, 2.2), Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3))]
		to = at + (p.pos - at).limit_length(7.5).normalized() * 7.5 + _strafe[i][1]
	steer(p, to.limit_length(R - 1.0), pace, delta, at)
	if t < float(_think.get(i, t + 1.0)):
		if not _think.has(i):
			_think[i] = t + _rng.randf_range(0.5, 2.0)
		return
	if fd < 15.0 and (ammo[i] > 0 or matka_full[i]) and not screened(p.pos + Vector3(0, 1.0, 0), at + Vector3(0, 1.0, 0)):
		var miss := 0.35 + fd * 0.11
		var aim := at + Vector3(_rng.randf_range(-miss, miss), 0.4, _rng.randf_range(-miss, miss))
		p.yaw = yaw_to(aim - p.pos)
		_throw(i, p.pos + Vector3(0, 1.55, 0), aim, t)
		_think[i] = t + _rng.randf_range(2.6, 4.4)
	else:
		_think[i] = t + 0.25


# ------------------------------------------------------------------ my hands

## Where my throw would land, drawn back by `k`: toward where I look, and onto
## somebody who is nearly there.
func aim_at(me: int, k: float) -> Vector3:
	var from := where(me)
	var way := facing(world.cam.yaw - global_rotation.y)
	var dist := lerpf(5.0, 19.0, clampf(k, 0.0, 1.0))
	var best := from + way * dist + Vector3(0, 0.15, 0)
	var score := 0.2                     # radians off, at most
	for j in PLACES:
		if team(j) == team(me):
			continue
		var d := where(j) - from
		d.y = 0.0
		var off := absf(way.signed_angle_to(d, Vector3.UP))
		if off < score and d.length() < dist + 3.5 and d.length() > 1.0:
			score = off
			best = where(j) + Vector3(0, 0.5, 0)
	return best


func _play(delta: float, inp: PlayerInput) -> void:
	var me := my_place()
	if phase != PLAY or me < 0:
		_charge = -1.0
		return
	var armed: bool = ammo[me] > 0 or matka_full[me]
	if inp.fire and armed and age() - _last_throw > 0.35:
		_charge = 0.0 if _charge < 0.0 else minf(_charge + delta / CHARGE_T, 1.0)
		var body := (world.player as Player).body
		if body != null:
			body.basis = body.basis.slerp(Basis(Vector3.UP, world.cam.yaw), 1.0 - exp(-14.0 * delta)).orthonormalized()
	elif _charge >= 0.0:
		var from := where(me) + Vector3(0, 1.55, 0)
		var to := aim_at(me, _charge)
		_charge = -1.0
		_last_throw = age()
		var t := BallFlight.ms(age()) / 1000.0
		if not ruling():
			_mine.append({"id": -1, "by": me, "t0": t, "from": from, "to": to, "big": matka_full[me]})
		_i_do(SportPose.THROW, t)
		sfx("whoosh", from, -4.0)
		ask(THROW, from, to, t)
	elif inp.fire_pressed and not armed:
		_toast = "Empty! Run to a drum"
		_toast_t = 1.5


# ------------------------------------------------------------------ on the line

func _say(w: NetPack.Writer) -> void:
	w.u8(winner + 1)
	w.u8(1 if matka_there else 0)
	for i in PLACES:
		w.u16(scores[i])
		w.u8(ammo[i])
		w.u8(1 if matka_full[i] else 0)
		for k in 4:
			w.u8(roundi(paint_of[i][k] * 200.0))
	w.u8(balloons.size())
	for b: Dictionary in balloons:
		w.u8(b.id)
		w.u8(b.by)
		w.u8(1 if b.big else 0)
		w.u32(BallFlight.ms(b.t0))
		for x: float in [b.from.x, b.from.y, b.from.z, b.to.x, b.to.y, b.to.z]:
			w.small(x)
	w.u8(bursts.size())
	for b: Dictionary in bursts:
		w.u16(b.n)
		w.vec(b.at)
		w.u8(b.by)
		w.u8(1 if b.big else 0)
		w.u8(b.mask)


func _hear(r: NetPack.Reader) -> void:
	winner = r.u8() - 1
	matka_there = r.u8() == 1
	for i in PLACES:
		scores[i] = r.u16()
		ammo[i] = r.u8()
		matka_full[i] = r.u8() == 1
		paint_of[i] = Vector4(r.u8(), r.u8(), r.u8(), r.u8()) / 200.0
	var seen: Array = []
	for i in r.u8():
		var b := {"id": r.u8(), "by": mini(r.u8(), PLACES - 1), "big": r.u8() == 1, "t0": r.u32() / 1000.0}
		b.from = Vector3(r.small(), r.small(), r.small())
		b.to = Vector3(r.small(), r.small(), r.small())
		seen.append(b)
		if r.bad:
			return
	balloons = seen
	_mine = _mine.filter(func(m: Dictionary) -> bool:
		return age() - float(m.t0) < 1.5 and not balloons.any(func(b: Dictionary) -> bool: return b.by == m.by and absf(float(b.t0) - float(m.t0)) < 0.45))
	var got: Array = []
	for i in r.u8():
		got.append({"n": r.u16(), "at": r.vec(), "by": mini(r.u8(), PLACES - 1), "big": r.u8() == 1, "mask": r.u8()})
		if r.bad:
			return
	bursts = got


# ------------------------------------------------------------------ on the screen

func dress_ground() -> void:
	if _props != null:
		return
	_props = Node3D.new()
	add_child(_props)
	_fx = PartyFx.new()
	add_child(_fx)
	for p: Vector3 in TUBS:                       # drums of colour
		var k := TUBS.find(p)
		PartyFx.part(_props, PartyFx.cylinder(0.55, 0.95), Color(0.12, 0.28, 0.62), p + Vector3(0, 0.47, 0))
		PartyFx.part(_props, PartyFx.cylinder(0.50, 0.04), HOLI[k], p + Vector3(0, 0.96, 0), false)
		for j in 5:
			var a := j * TAU / 5.0
			PartyFx.part(_props, PartyFx.ball(0.14), HOLI[(k + j) % 4], p + Vector3(cos(a) * 0.3, 1.02, sin(a) * 0.3))
	for k in SCREENS.size():                      # saris hung to hide behind
		var c: Vector3 = SCREENS[k]
		var along := Vector3(0, 0, 1) if k < 2 else Vector3(1, 0, 0)
		var cloth := QuadMesh.new()
		cloth.size = Vector2(SCREEN_HALF.x * 2.0, SCREEN_HALF.y - 0.35)
		var q := PartyFx.part(_props, cloth, SCREEN_COL[k], c + Vector3(0, 0.35 + cloth.size.y * 0.5, 0))
		q.rotation.y = PI * 0.5 if k < 2 else 0.0
		(q.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		for s: float in [-1.0, 1.0]:
			PartyFx.part(_props, PartyFx.cylinder(0.05, SCREEN_HALF.y + 0.1), Color(0.45, 0.3, 0.18), c + along * s * SCREEN_HALF.x + Vector3(0, SCREEN_HALF.y * 0.5, 0))
	for i in 8:                                   # poles and flags round the ring
		var a := i * TAU / 8.0
		var b := (i + 1) * TAU / 8.0
		var at := Vector3(cos(a), 0, sin(a)) * R
		PartyFx.part(_props, PartyFx.cylinder(0.07, 4.8), Color(0.45, 0.3, 0.18), at + Vector3(0, 2.4, 0))
		PartyFx.bunting(_props, at + Vector3(0, 4.7, 0), Vector3(cos(b), 0, sin(b)) * R + Vector3(0, 4.7, 0), 0.5)
	for i in 30:                                  # colour already spilt
		_fx.stain(Vector3(_rng.randf_range(-14, 14), paint_y, _rng.randf_range(-14, 14)), _rng.randf_range(0.3, 0.9), HOLI[i % 4])
	_matka = Node3D.new()
	_props.add_child(_matka)
	PartyFx.part(_matka, PartyFx.ball(0.38, 0.85), Color(1.0, 0.72, 0.15), Vector3(0, 0.55, 0))
	PartyFx.part(_matka, PartyFx.cylinder(0.2, 0.18, 0.24), Color(0.9, 0.55, 0.1), Vector3(0, 0.92, 0))
	PartyFx.part(_matka, PartyFx.cylinder(1.3, 0.02), Color(1.0, 0.85, 0.3), Vector3(0, 0.05, 0), false)
	for i in 12:
		var mi := PartyFx.part(self, PartyFx.ball(0.14, 1.15), Color.WHITE, Vector3.ZERO)
		mi.visible = false
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_flying.append(mi)
	_mark = flat_disc(1.0, Color(1, 1, 1, 0.75), 0.82)
	add_child(_mark)
	_tune = AudioStreamPlayer.new()
	add_child(_tune)


func _show(delta: float) -> void:
	dress_ground()
	var t := age()
	_matka.visible = matka_there
	_matka.rotation.y = fposmod(t, TAU)
	var air := balloons + _mine
	for k in _flying.size():
		var mi := _flying[k]
		mi.visible = k < air.size()
		if not mi.visible:
			continue
		var b: Dictionary = air[k]
		var u := clampf((t - float(b.t0)) / flight_time(b.from, b.to), 0.0, 1.0)
		mi.position = arc(b.from, b.to, u)
		mi.scale = Vector3.ONE * (2.4 if b.big else 1.0)
		(mi.material_override as StandardMaterial3D).albedo_color = HOLI[colour_of(b.by)]
		mi.visible = not (int(b.id) < 0 and u >= 1.0)
	# what has burst since I last looked
	var newest := _seen_burst
	for b: Dictionary in bursts:
		var ahead := posmod(int(b.n) - _seen_burst, 60000)
		if _seen_burst >= 0 and ahead > 0 and ahead < 30000:
			_show_burst(b)
			newest = b.n
	if _seen_burst < 0:
		newest = int(bursts[-1].n) if not bursts.is_empty() else 0
	_seen_burst = newest
	var me := my_place()
	_mark.visible = _charge >= 0.0 and me >= 0
	if _mark.visible:
		var at := aim_at(me, _charge)
		_mark.position = Vector3(at.x, paint_y + 0.03, at.z)
		var r := MATKA_SPLASH if matka_full[me] else SPLASH
		_mark.scale = Vector3(r, 1, r) * 0.6
		(_mark.material_override as StandardMaterial3D).albedo_color = Color(HOLI[colour_of(me)], 0.85)
	for i in PLACES:
		var b := body_of(i)
		if b != null:
			_coat(b, paint_of[i])
	for s: Dictionary in _splats:
		s.t -= delta
	_splats = _splats.filter(func(s: Dictionary) -> bool: return s.t > 0.0)
	_toast_t -= delta
	if phase == COUNT:
		var n := ceili(COUNT_IN - (t - phase_t))
		if n != _count_seen:
			_count_seen = n
			sfx("dhol_dha", Vector3.ZERO)


func _show_burst(b: Dictionary) -> void:
	var col: Color = HOLI[colour_of(b.by)]
	var at: Vector3 = b.at
	_fx.splash(Vector3(at.x, maxf(at.y, 0.3), at.z), col, 2.2 if b.big else 1.0)
	_fx.stain(Vector3(at.x, paint_y, at.z), MATKA_SPLASH * 0.8 if b.big else _rng.randf_range(0.55, 0.9), col)
	sfx("splash_big" if b.big else "splash_small", at)
	var me := my_place()
	if me < 0:
		return
	if b.mask & (1 << me):
		for i in (14 if b.big else 7):
			_splats.append({"at": Vector2(_rng.randf(), _rng.randf()), "r": _rng.randf_range(0.03, 0.11), "col": col, "t": _rng.randf_range(0.9, 1.7)})
		_toast = "%s got you!" % called(b.by)
		_toast_t = 1.5
	elif b.by == me and b.mask != 0:
		var names: Array = []
		for i in PLACES:
			if b.mask & (1 << i):
				names.append(called(i))
		_toast = "SPLASH!  " + " + ".join(names)
		_toast_t = 1.5
		sfx("ui_hit_tick", where(me))


## Colour on a body: a second skin over every mesh of it.
func _coat(b: Humanoid, v: Vector4) -> void:
	var m: ShaderMaterial = _coats.get(b)
	if m == null:
		if v == Vector4.ZERO:
			return
		m = ShaderMaterial.new()
		m.shader = preload("res://src/net/games/holi_paint.gdshader")
		_coats[b] = m
		for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
			mi.material_overlay = m
	m.set_shader_parameter("amt", v)


func _wash_off() -> void:
	for b: Variant in _coats:
		if is_instance_valid(b):
			for mi: MeshInstance3D in (b as Humanoid).find_children("*", "MeshInstance3D", true, false):
				mi.material_overlay = null
	_coats = {}


func _left() -> void:
	super()
	_charge = -1.0
	_splats = []
	_mine = []


func close() -> void:
	_wash_off()
	super()
	if _mark != null:
		_mark.visible = false
		for mi in _flying:
			mi.visible = false


func _undress(p: Place) -> void:
	if p.body != null:
		_coats.erase(p.body)
	super(p)


func frame(delta: float) -> void:
	super(delta)
	ball.visible = false
	_shadow.visible = false
	if _tune != null:
		PartyFx.music(_tune, on() and my_place() >= 0 and phase != GATHER, "loop_festival", -9.0)


func paint(hud: Control, u: float) -> void:
	var me := my_place()
	var vs := hud.get_viewport_rect().size
	for s: Dictionary in _splats:
		var c := Color(s.col, minf(float(s.t), 0.8))
		var at: Vector2 = s.at * vs
		var r: float = s.r * vs.y
		hud.draw_circle(at, r, c)
		for k in 5:
			var a := k * 1.3 + r
			hud.draw_circle(at + Vector2(cos(a), sin(a)) * r * 1.25, r * 0.28, c)
	if phase != GATHER:
		var left := int(ceilf(time_left()))
		hud.score_line(u, TEAMS[0], team_score(0), TEAM_COLOURS[0], TEAMS[1], team_score(1), TEAM_COLOURS[1],
			"BURA NA MAANO, HOLI HAI" if phase != PLAY else "%d:%02d" % [left / 60, left % 60])
	if phase == COUNT:
		hud.big(str(maxi(ceili(COUNT_IN - (age() - phase_t) - 0.6), 0)) if age() - phase_t < COUNT_IN - 0.6 else "HOLI HAI!", u, Color(0.98, 0.45, 0.65))
	elif phase == RESULT:
		hud.big("A DRAW!" if winner == 2 else "%s WINS!" % TEAMS[maxi(winner, 0)], u, Color(0.98, 0.85, 0.45))
		var top := 0
		var soaked := 0
		for i in PLACES:
			if scores[i] > scores[top]:
				top = i
			var a: Vector4 = paint_of[i]
			var b: Vector4 = paint_of[soaked]
			if a.x + a.y + a.z + a.w > b.x + b.y + b.z + b.w:
				soaked = i
		hud.small(Vector2(vs.x * 0.5, vs.y * 0.44), "Best arm: %s, %d points.  Most colourful: %s" % [called(top), scores[top], called(soaked)], u)
	if me < 0:
		return
	if _toast_t > 0.0:
		hud.mid(_toast, u, Color(0.98, 0.92, 0.75))
	if phase == PLAY:
		var col: Color = HOLI[colour_of(me)]
		if matka_full[me]:
			hud.small(Vector2(vs.x * 0.5, vs.y - 112 * u), "GOLD MATKA! Your next throw drenches everybody", u)
		else:
			var x := vs.x * 0.5 - (HAND - 1) * 17 * u
			for k in HAND:
				var at := Vector2(x + k * 34 * u, vs.y - 112 * u)
				hud.draw_circle(at, 13 * u, Color(col, 1.0) if k < ammo[me] else Color(0.1, 0.08, 0.06, 0.55))
				hud.draw_arc(at, 13 * u, 0, TAU, 20, GameHud.CREAM, 2 * u)
		if _charge >= 0.0:
			hud.power(_charge, u, 0.0, 1.0)
		elif matka_there:
			hud.small(Vector2(vs.x * 0.5, vs.y - 80 * u), "The gold matka is in the middle!", u)
		elif ammo[me] <= 0 and not matka_full[me]:
			hud.small(Vector2(vs.x * 0.5, vs.y - 80 * u), "Out of balloons: run to a blue drum", u)
		var mark := Vector2(vs.x * 0.5, vs.y * 0.5)
		hud.draw_circle(mark, 3 * u, Color(1, 1, 1, 0.8))
		hud.keys([["Click", "hold, then let go to throw"], ["WASD", "move"]] if not hud.touch else [["", "Hold fire, then let go to throw"]], u)
