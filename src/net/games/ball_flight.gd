class_name BallFlight
extends RefCounted
## Where a ball goes after somebody bowls, hits, throws or kicks it, worked out
## once as a row of legs (through the air, along the ground, off a board). The
## same start gives the same path on every computer, so a match only ever tells
## the others how the ball set off, never where it is.

const G := 11.0
const MOST := 24

var t0 := 0.0                      ## room time it set off, to the millisecond
var p0 := Vector3.ZERO
var v0 := Vector3.ZERO
var curve := 0.0                   ## m/s2 sideways until the first bounce (swing)
var turn := 0.0                    ## m/s sideways at the first bounce (spin)
var radius := 0.1
var bounce := 0.6                  ## of the speed down, kept
var grip := 0.88                   ## of the speed along, kept at a bounce
var drag := 4.5                    ## m/s2 lost rolling
var walls := Vector2.ZERO          ## half the pitch, x and z: it comes back off the boards
var goal := Vector2.ZERO           ## half the goal's width, and its height, in the z boards
var legs: Array = []               ## [t, p, v, rolling, ax]
var stops := 0.0                   ## seconds after t0
var first_bounce := INF            ## seconds after t0
var goal_at := INF                 ## seconds after t0
var goal_end := 0                  ## which end: -1 or 1


static func make(t: float, p: Vector3, v: Vector3, set_up := {}) -> BallFlight:
	var f := BallFlight.new()
	f.t0 = ms(t) / 1000.0
	f.p0 = p
	f.v0 = v
	for k: String in set_up:
		f.set(k, set_up[k])
	f._work_out()
	return f


static func ms(t: float) -> int:
	return maxi(roundi(t * 1000.0), 0)


## The throw or lob from `p` that comes down at `to` after going at `speed` along.
static func lob(p: Vector3, to: Vector3, speed: float) -> Vector3:
	var flat := Vector3(to.x - p.x, 0, to.z - p.z)
	var T := maxf(flat.length() / maxf(speed, 0.1), 0.08)
	var v := flat / T
	v.y = (to.y - p.y) / T + G * T * 0.5
	return v


func _work_out() -> void:
	legs.clear()
	var t := 0.0
	var p := p0
	var v := v0
	var ax := curve
	var rolling := p.y <= radius + 0.02 and v.y <= 0.3
	for i in MOST:
		if rolling:
			p.y = radius
			v.y = 0.0
			var sp := v.length()
			if sp < 0.05:
				break
			var dir := v / sp
			var far := sp * sp / (2.0 * drag)
			var hit := _wall(p, dir)
			legs.append([t, p, v, true, 0.0])
			if hit.x >= far:
				t += sp / drag
				p += dir * far
				v = Vector3.ZERO
				break
			var left := sqrt(sp * sp - 2.0 * drag * hit.x)
			t += (sp - left) / drag
			p += dir * hit.x
			v = dir * left
			if _off_board(p, v, hit.y, t):
				v = _in_net(v)
			else:
				v = _back(v, hit.y)
		else:
			var down := (v.y + sqrt(maxf(v.y * v.y + 2.0 * G * maxf(p.y - radius, 0.0), 0.0))) / G
			var hit := _wall(p, v)
			legs.append([t, p, v, false, ax])
			if hit.x < down:
				t += hit.x
				p += v * hit.x - Vector3(0, G * hit.x * hit.x * 0.5, 0)
				v.y -= G * hit.x
				v = _in_net(v) if _off_board(p, v, hit.y, t) else _back(v, hit.y)
				continue
			t += down
			p += v * down + Vector3(ax * down * down * 0.5, 0, 0)
			p.y = radius
			v.x += ax * down
			v.y = -(v.y - G * down) * bounce
			v.x *= grip
			v.z *= grip
			if first_bounce == INF:
				first_bounce = t
				v.x += turn
			ax = 0.0
			if v.y < 1.1:
				rolling = true
	legs.append([t, p, Vector3.ZERO, true, 0.0])
	stops = t


## How far along `v` (in units of v) the next board is, and which: x 0, z 1.
func _wall(p: Vector3, v: Vector3) -> Vector2:
	var out := Vector2(INF, 0)
	if walls == Vector2.ZERO or goal_at < INF:
		return out
	for k in 2:
		var along := v.x if k == 0 else v.z
		if absf(along) < 0.001:
			continue
		var at := p.x if k == 0 else p.z
		var d := (signf(along) * walls[k] - at) / along
		if d >= 0.0 and d < out.x:
			out = Vector2(d, k)
	return out


## True if that board is the goal's mouth.
func _off_board(p: Vector3, v: Vector3, which: float, t: float) -> bool:
	if which < 0.5 or goal == Vector2.ZERO or absf(p.x) > goal.x or p.y > goal.y:
		return false
	goal_at = t
	goal_end = 1 if v.z > 0.0 else -1
	return true


func _in_net(v: Vector3) -> Vector3:
	return Vector3(v.x * 0.1, minf(v.y, 0.0), signf(v.z) * minf(absf(v.z), 2.4))


func _back(v: Vector3, which: float) -> Vector3:
	return Vector3(-v.x * 0.55, v.y, v.z * 0.8) if which < 0.5 else Vector3(v.x * 0.8, v.y, -v.z * 0.55)


func _leg(t: float) -> Array:
	var out: Array = legs[0]
	for l: Array in legs:
		if l[0] > t:
			break
		out = l
	return out


## Where it is at room time `now`; before it sets off, where it starts.
func at(now: float) -> Vector3:
	return _pos(clampf(now - t0, 0.0, stops))


func _pos(t: float) -> Vector3:
	var l := _leg(t)
	var d: float = t - l[0]
	var v: Vector3 = l[2]
	if l[3]:
		var sp := v.length()
		if sp < 0.001:
			return l[1]
		d = minf(d, sp / drag)
		return (l[1] as Vector3) + v / sp * (sp * d - drag * d * d * 0.5)
	return (l[1] as Vector3) + v * d + Vector3(l[4] * d * d * 0.5, -G * d * d * 0.5, 0)


func vel(now: float) -> Vector3:
	var t := now - t0
	if t < 0.0 or t >= stops:
		return Vector3.ZERO
	var l := _leg(t)
	var d: float = t - l[0]
	var v: Vector3 = l[2]
	if l[3]:
		return v.normalized() * maxf(v.length() - drag * d, 0.0)
	return v + Vector3(l[4] * d, -G * d, 0)


## Room time at which `test` (a Callable on the position) first holds, or INF.
func when(test: Callable, from := 0.0) -> float:
	var t := maxf(from - t0, 0.0)
	while t <= stops + 0.02:
		if test.call(_pos(minf(t, stops))):
			return t0 + t
		t += 0.02
	return INF


## Room time it passes the line z = `z`, or INF. Exact, for the batter's sake.
func passes_z(z: float) -> float:
	for i in legs.size() - 1:
		var a: float = (legs[i][1] as Vector3).z - z
		var b: float = (legs[i + 1][1] as Vector3).z - z
		if a * b > 0.0 or a == b:
			continue
		var lo: float = legs[i][0]
		var hi: float = legs[i + 1][0]
		for k in 24:
			var mid := (lo + hi) * 0.5
			if (_pos(mid).z - z) * a > 0.0:
				lo = mid
			else:
				hi = mid
		return t0 + hi
	return INF


func write(w: NetPack.Writer) -> void:
	w.u32(ms(t0))
	for x: float in [p0.x, p0.y, p0.z, v0.x, v0.y, v0.z, curve, turn]:
		w.f32(x)


## `set_up` is what every ball of this game has in common. Null if it is silly.
static func read(r: NetPack.Reader, set_up: Dictionary) -> BallFlight:
	var t := r.u32() / 1000.0
	var p := Vector3(r.f32(), r.f32(), r.f32())
	var v := Vector3(r.f32(), r.f32(), r.f32())
	var c := r.f32()
	var s := r.f32()
	if r.bad:
		return null
	var own := set_up.duplicate()
	own.curve = clampf(c, -8.0, 8.0)
	own.turn = clampf(s, -6.0, 6.0)
	return make(t, p.clamp(Vector3(-90, 0, -90), Vector3(90, 40, 90)), v.limit_length(60.0), own)
