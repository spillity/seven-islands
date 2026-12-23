class_name Heat
extends RefCounted
## The wanted level: 0 (nobody cares) to 5. Crimes raise it; staying out of
## every cop's sight long enough drops it a level at a time. Getting caught
## at 1-3 means paying chai-paani (the bribe for that level) or a night in
## the thana. Levels 4 and 5 only come from guns (research/weapons): at 4
## the cops shoot back, 5 is the Encounter Squad. A havaldar can't take
## chai-paani for a shooting; only Pinto can make that go away, at a price.

const MAX := 5
const STREET_MAX := 3                      ## the most a crime without a gun can reach
const BRIBE := [0, 200, 1000, 5000, -1, -1]       ## rupees to make it go away, by level; -1 = no bribe
const PINTO_FIX := [0, 0, 0, 0, 25000, 60000]     ## Pinto's price to clear a shooting
const COOL := [0.0, 25.0, 40.0, 60.0, 90.0, 120.0]  ## seconds unseen before a level drops

signal changed(level: int)

var level := 0
var cool_t := 0.0                         ## seconds unseen at this level


## A crime: at least `to_level`, or one more if already wanted, but no
## higher than `cap` (street crimes stop at 3; gun crimes pass MAX).
func crime(to_level := 1, cap := STREET_MAX) -> void:
	var want := maxi(to_level, level + 1) if level > 0 else to_level
	want = mini(want, maxi(cap, to_level))
	_set_level(clampi(maxi(want, level), 0, MAX))
	cool_t = 0.0


## True when the on-the-spot bribe is off the table (a shooting).
func no_bribe() -> bool:
	return BRIBE[level] < 0


## What Pinto charges to clear the current level (0 when a bribe will do).
func pinto_price() -> int:
	return PINTO_FIX[level]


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
