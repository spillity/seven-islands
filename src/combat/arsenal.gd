class_name Arsenal
extends RefCounted
## The guns Adi carries: which he owns, rounds in each clip and in his bag,
## which one is out, and the trigger/reload timing. No nodes, so the rules
## are unit-tested; Combat turns a shot into rays, sound and heat.
##
## Each gun cools down by itself, also in the bag: changing to another gun is
## quicker than waiting for this one, and leaves a reload unfinished.

signal changed

const RAISE := 0.16                ## s from picking a gun to its first shot

var owned: Array[String] = []
var clip := {}                     ## gun -> rounds loaded
var spare := {}                    ## gun -> rounds in the bag
var current := ""                  ## "" = hands empty (holstered)
var last := ""                     ## what was out before it went in the bag
var endless := false               ## the bag never runs out (Online)
var _cool := {}                    ## gun -> seconds until its trigger is ready
var _raise := 0.0                  ## until the gun just picked is up
var _spin := 0.0                   ## how far a gun that has to spin up has got
var _reload_t := 0.0               ## seconds of reload left; 0 = not reloading


func has_any() -> bool:
	return not owned.is_empty()


func give(id: String, rounds := -1) -> void:
	var g := WeaponDefs.get_def(id)
	if g.is_empty():
		return
	if not owned.has(id):
		owned.append(id)
		clip[id] = int(g.mag)
		spare[id] = 0
	add_ammo(id, rounds if rounds >= 0 else int(g.ammo_pack))
	changed.emit()


func add_ammo(id: String, rounds: int) -> void:
	if owned.has(id):
		spare[id] = int(spare.get(id, 0)) + maxi(rounds, 0)
		changed.emit()


## Every clip full, as after getting back up.
func fill() -> void:
	for id in owned:
		clip[id] = int(WeaponDefs.get_def(id).mag)
	_reload_t = 0.0
	changed.emit()


## Lose every gun (busted with one, or waking up in hospital).
func take_all() -> void:
	owned.clear()
	clip.clear()
	spare.clear()
	current = ""
	last = ""
	_reload_t = 0.0
	changed.emit()


func draw(id: String) -> bool:
	if not owned.has(id):
		return false
	if current != id:
		if current != "":
			last = current
		current = id
		_reload_t = 0.0
		_raise = RAISE
		_spin = 0.0
		changed.emit()
	return true


func holster() -> void:
	if current != "":
		last = current
		current = ""
		_reload_t = 0.0
		changed.emit()


## Q: the gun away, or the last one out again.
func toggle() -> String:
	if current != "":
		holster()
	elif owned.has(last):
		draw(last)
	elif has_any():
		draw(carried()[0])
	return current


## What he owns, in the order of the number keys.
func carried() -> Array[String]:
	var out: Array[String] = []
	for id: String in WeaponDefs.ORDER:
		if owned.has(id):
			out.append(id)
	return out


## Next (1) or previous (-1) gun, round and round.
func step(by: int) -> String:
	var all := carried()
	if all.is_empty():
		return ""
	var i := all.find(current)
	if i < 0:
		draw(last if owned.has(last) else all[0])
	else:
		draw(all[posmod(i + by, all.size())])
	return current


## A number key: that slot's gun; pressed again, the next one in it.
func pick_slot(slot: int) -> String:
	var all := carried().filter(func(id: String) -> bool: return int(WeaponDefs.get_def(id).slot) == slot)
	if all.is_empty():
		return ""
	draw(all[(all.find(current) + 1) % all.size()])
	return current


func reloading() -> bool:
	return _reload_t > 0.0


func reload_frac() -> float:
	if current == "" or _reload_t <= 0.0:
		return 0.0
	return 1.0 - _reload_t / float(WeaponDefs.get_def(current).reload)


func rounds() -> int:
	return int(clip.get(current, 0))


func reserve() -> int:
	return int(spare.get(current, 0))


func has_more() -> bool:
	return endless or reserve() > 0


func can_reload() -> bool:
	if current == "" or _reload_t > 0.0:
		return false
	return rounds() < int(WeaponDefs.get_def(current).mag) and has_more()


func reload() -> bool:
	if not can_reload():
		return false
	_reload_t = float(WeaponDefs.get_def(current).reload)
	changed.emit()
	return true


## `held`: the trigger is down (a gun that spins up does so while it is).
func tick(delta: float, held := false) -> void:
	# up to one frame of a trigger's wait carries over, so that a gun is as
	# quick at 30 frames a second as at 60
	for id: String in _cool:
		_cool[id] = maxf(-delta, float(_cool[id]) - delta)
	_raise = maxf(0.0, _raise - delta)
	var need := float(WeaponDefs.get_def(current).get("spin", 0.0)) if current != "" else 0.0
	if need > 0.0:
		_spin = clampf(_spin + (delta if held and _reload_t <= 0.0 else -delta * 1.5), 0.0, need)
	if _reload_t > 0.0:
		_reload_t -= delta
		if _reload_t <= 0.0:
			_reload_t = 0.0
			var want := int(WeaponDefs.get_def(current).mag) - rounds()
			var got := want if endless else mini(want, reserve())
			clip[current] = rounds() + got
			if not endless:
				spare[current] = reserve() - got
			changed.emit()


func spinning() -> float:
	var need := float(WeaponDefs.get_def(current).get("spin", 0.0)) if current != "" else 0.0
	return _spin / need if need > 0.0 else 0.0


## Seconds until the gun in hand can fire, not counting a reload.
func wait() -> float:
	return maxf(_raise, float(_cool.get(current, 0.0)))


## Pull the trigger. Returns "" (nothing: holstered, cooling, reloading),
## "empty" (click, starts a reload if there are rounds), "misfire" (the
## katta's dud: the round is spent, no shot) or "fired".
func pull(rng: RandomNumberGenerator) -> String:
	if current == "" or wait() > 0.0 or _reload_t > 0.0:
		return ""
	var g := WeaponDefs.get_def(current)
	if _spin < float(g.get("spin", 0.0)):
		return ""
	_cool[current] = minf(float(_cool.get(current, 0.0)), 0.0) + 60.0 / float(g.rpm)
	if rounds() <= 0:
		reload()
		return "empty"
	clip[current] = rounds() - 1
	changed.emit()
	if float(g.misfire) > 0.0 and rng.randf() < float(g.misfire):
		return "misfire"
	return "fired"


## One more round out of the same pull (a burst). False when the clip is dry.
func spend() -> bool:
	if current == "" or rounds() <= 0 or _reload_t > 0.0:
		return false
	clip[current] = rounds() - 1
	changed.emit()
	return true


func to_dict() -> Dictionary:
	return {"owned": owned.duplicate(), "clip": clip.duplicate(), "spare": spare.duplicate()}


func load_dict(d: Dictionary) -> void:
	owned.clear()
	for id in d.get("owned", []):
		if WeaponDefs.GUNS.has(str(id)):
			owned.append(str(id))
	clip = {}
	spare = {}
	for id in owned:
		clip[id] = int(d.get("clip", {}).get(id, 0))
		spare[id] = int(d.get("spare", {}).get(id, 0))
	current = ""
	last = ""
