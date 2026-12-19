class_name Heat
extends RefCounted
## The wanted level: 0 (nobody cares) to 3. Crimes raise it; staying out of
## every cop's sight long enough drops it a level at a time. Getting caught
## means paying chai-paani (the bribe for that level) or a night in the
## thana. No game over, no gore.

const MAX := 3
const BRIBE := [0, 200, 1000, 5000]       ## rupees to make it go away, by level
const COOL := [0.0, 25.0, 40.0, 60.0]     ## seconds unseen before a level drops

signal changed(level: int)

var level := 0
var cool_t := 0.0                         ## seconds unseen at this level


## A crime: at least `to_level`, or one more if already wanted.
func crime(to_level := 1) -> void:
	_set_level(clampi(maxi(to_level, level + 1) if level > 0 else to_level, 0, MAX))
	cool_t = 0.0


func clear() -> void:
	cool_t = 0.0
	_set_level(0)


func bribe() -> int:
	return BRIBE[level]


## Fraction of the way to dropping a level (for the HUD).
func cooling() -> float:
	return 0.0 if level == 0 else clampf(cool_t / COOL[level], 0.0, 1.0)


func tick(delta: float, seen: bool) -> void:
	if level == 0:
		return
	if seen:
		cool_t = 0.0
		return
	cool_t += delta
	if cool_t >= COOL[level]:
		cool_t = 0.0
		_set_level(level - 1)


func _set_level(l: int) -> void:
	if l != level:
		level = l
		changed.emit(level)
