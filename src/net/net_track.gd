class_name NetTrack
extends RefCounted
## Where something on another computer is, smoothly. States come in at 5 to 15
## a second, some late: they are kept with the time they were true, and read a
## moment in the past so that there is nearly always one on either side. If the
## next is overdue it goes on at its last speed for a little while, then waits.

const KEEP := 12
const COAST := 0.3                 ## s it keeps going on its last known speed
const JUMP := 12.0                 ## m between two states: it was put there, don't slide

## One state: t (sender's seconds), pos, rot, vel, and whatever else goes along.
var states: Array[Dictionary] = []


func add(s: Dictionary) -> void:
	if not states.is_empty() and s.t <= states[-1].t:
		return                      # the same moment again
	states.append(s)
	if states.size() > KEEP:
		states.pop_front()


func is_empty() -> bool:
	return states.is_empty()


func newest() -> Dictionary:
	return states[-1] if not states.is_empty() else {}


## {pos, rot, vel, s}: s is the latest state that was already true at `t`.
func at(t: float) -> Dictionary:
	if states.is_empty():
		return {}
	var a := states[0]
	if t <= a.t:
		return {"pos": a.pos, "rot": a.rot, "vel": a.vel, "s": a}
	for i in range(1, states.size()):
		var b := states[i]
		if t < b.t:
			a = states[i - 1]
			if (a.pos as Vector3).distance_to(b.pos) > JUMP + (a.vel as Vector3).length() * (b.t - a.t) * 1.5:
				return {"pos": a.pos, "rot": a.rot, "vel": a.vel, "s": a}
			var k: float = (t - a.t) / (b.t - a.t)
			return {"pos": _curve(a, b, k), "rot": (a.rot as Quaternion).slerp(b.rot, k),
				"vel": (a.vel as Vector3).lerp(b.vel, k), "s": a}
	var z := states[-1]
	var over := minf(t - z.t, COAST)
	# running out: ease to a stop instead of halting dead
	var on := over - over * over / (2.0 * COAST)
	return {"pos": (z.pos as Vector3) + (z.vel as Vector3) * on, "rot": z.rot,
		"vel": (z.vel as Vector3) * (1.0 - over / COAST), "s": z}


## Along the speeds at both ends, so a car keeps its arc through a corner.
static func _curve(a: Dictionary, b: Dictionary, k: float) -> Vector3:
	var h: float = b.t - a.t
	if h > 0.4:
		return (a.pos as Vector3).lerp(b.pos, k)
	return (a.pos as Vector3).cubic_interpolate(b.pos, (b.pos as Vector3) - (a.vel as Vector3 + b.vel) * h,
		(a.pos as Vector3) + (a.vel as Vector3 + b.vel) * h, k)


## Works out what another computer's clock says now, from when its packets
## arrive: the quickest one lately is the truest, and how much the others lag
## behind it is how far in the past to look.
class Clock:
	const WINDOW := 4.0
	var _seen: Array = []             ## [arrived, arrived - sent]
	var _offset := INF
	var delay := 0.13
	var least := 0.12                 ## never look less far back than this

	func got(now: float, sent: float) -> void:
		_seen.append([now, now - sent])
		while _seen[0][0] < now - WINDOW:
			_seen.pop_front()
		var best := INF
		var worst := -INF
		for s: Array in _seen:
			best = minf(best, s[1])
			worst = maxf(worst, s[1])
		if _offset == INF or absf(best - _offset) > 1.0:
			_offset = best
		else:
			# no visible jumps, but a line that was slow at first is caught up with
			_offset = move_toward(_offset, best, maxf(0.004, absf(best - _offset) * 0.05))
		delay = move_toward(delay, clampf(least + (worst - best), least, 0.6), 0.01)

	func there(now: float) -> float:
		return now - (_offset if _offset != INF else 0.0) - delay
