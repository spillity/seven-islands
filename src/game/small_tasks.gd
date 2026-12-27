class_name SmallTasks
extends RefCounted
## Three little things to do while getting about: finish one, get paid, and
## another takes its place, a bit harder each time the same kind comes round.

signal done(text: String, pay: int, next: String)

const PAY := [40, 80, 150]
## kind -> [words, targets by level]. "in_" kinds count metres in one vehicle.
const KINDS := {
	"slide": ["Hold one slide for %s seconds", [25, 40, 60]],
	"close": ["Squeeze past %d vehicles", [3, 6, 10]],
	"speed": ["Reach %d km/h", [55, 65, 80]],
	"combo": ["Make a combo of %d points", [400, 1500, 4000]],
	"clean": ["Drive %s km without a crash", [600, 1200, 2500]],
	"escape": ["Lose the police %d times", [1, 2, 3]],
	"take": ["Take %d vehicles off the street", [1, 3, 5]],
	"in_auto": ["Drive an auto for %s km", [400, 800, 1500]],
	"in_taxi": ["Drive a taxi for %s km", [400, 800, 1500]],
	"in_bus": ["Drive a bus for %s km", [300, 600, 1000]],
	"in_bike": ["Ride a motorbike for %s km", [500, 1000, 2000]],
}
const FIRST := ["slide", "close", "in_auto"]

var enabled := true
var slots: Array[Dictionary] = []  ## [{kind, level, now}]
var levels := {}                   ## kind -> how often it has been done
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	for k in FIRST:
		slots.append({"kind": k, "level": 0, "now": 0.0})


static func target(s: Dictionary) -> int:
	return KINDS[s.kind][1][int(s.level)]


static func text(s: Dictionary) -> String:
	var n := target(s)
	var words: String = KINDS[s.kind][0]
	if s.kind == "slide":
		return words % _short(n / 10.0)
	if s.kind == "clean" or String(s.kind).begins_with("in_"):
		return words % _short(n / 1000.0)
	if n == 1:
		return {"escape": "Lose the police", "take": "Take a vehicle off the street"}.get(s.kind, words % n)
	return words % n


static func _short(x: float) -> String:
	return ("%.1f" % x).trim_suffix(".0")


static func share(s: Dictionary) -> float:
	return clampf(float(s.now) / target(s), 0.0, 1.0)


## So much more of it was done.
func count(kind: String, n := 1.0) -> void:
	_change(kind, func(now: float) -> float: return now + n)


## It has to happen in one go: only the best try counts.
func best(kind: String, n: float) -> void:
	_change(kind, func(now: float) -> float: return maxf(now, n))


func reset(kind: String) -> void:
	_change(kind, func(_now: float) -> float: return 0.0)


func _change(kind: String, change: Callable) -> void:
	if not enabled:
		return
	for i in slots.size():
		var s := slots[i]
		if s.kind != kind:
			continue
		s.now = change.call(float(s.now))
		if s.now >= target(s):
			levels[kind] = int(levels.get(kind, 0)) + 1
			slots[i] = _next(kind)
			done.emit(text(s), PAY[int(s.level)], text(slots[i]))


func _next(after: String) -> Dictionary:
	var open := KINDS.keys().filter(func(k: String) -> bool:
		return k != after and not slots.any(func(s: Dictionary) -> bool: return s.kind == k))
	var kind: String = open[_rng.randi() % open.size()]
	return {"kind": kind, "level": mini(int(levels.get(kind, 0)), PAY.size() - 1), "now": 0.0}


func to_dict() -> Dictionary:
	return {"slots": slots.duplicate(true), "levels": levels.duplicate()}


func from_dict(d: Dictionary) -> void:
	var kept: Array = d.get("slots", []).filter(func(s: Dictionary) -> bool: return KINDS.has(s.get("kind", "")))
	if kept.size() != slots.size():
		return
	levels = d.get("levels", {})
	for i in kept.size():
		slots[i] = {"kind": kept[i].kind, "level": clampi(int(kept[i].level), 0, PAY.size() - 1), "now": float(kept[i].now)}
