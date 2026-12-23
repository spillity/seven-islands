class_name Arsenal
extends RefCounted
## The guns Adi carries: which he owns, rounds in each clip and in his bag,
## which one is out, and the trigger/reload timing. No nodes, so the rules
## are unit-tested; Combat turns a shot into rays, sound and heat.

signal changed

var owned: Array[String] = []
var clip := {}                     ## gun -> rounds loaded
var spare := {}                    ## gun -> rounds in the bag
var current := ""                  ## "" = hands empty (holstered)
var _cool := 0.0                   ## seconds until the trigger is ready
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


## Lose every gun (busted with one, or waking up in hospital).
func take_all() -> void:
	owned.clear()
	clip.clear()
	spare.clear()
	current = ""
	_reload_t = 0.0
	changed.emit()


func draw(id: String) -> bool:
	if not owned.has(id):
		return false
	if current != id:
		current = id
		_reload_t = 0.0
		_cool = 0.35               # bringing it up
		changed.emit()
	return true


func holster() -> void:
	if current != "":
		current = ""
		_reload_t = 0.0
		changed.emit()


## Next owned gun after the current one; past the last one, holster.
func cycle() -> String:
	if owned.is_empty():
		return ""
	var order: Array[String] = []
	for id in WeaponDefs.ORDER:
		if owned.has(id):
			order.append(id)
	var i := order.find(current)
	if i + 1 >= order.size():
		holster()
	else:
		draw(order[i + 1])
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


func can_reload() -> bool:
	if current == "" or _reload_t > 0.0:
		return false
	return rounds() < int(WeaponDefs.get_def(current).mag) and reserve() > 0


func reload() -> bool:
	if not can_reload():
		return false
	_reload_t = float(WeaponDefs.get_def(current).reload)
	changed.emit()
	return true


func tick(delta: float) -> void:
	_cool = maxf(0.0, _cool - delta)
	if _reload_t > 0.0:
		_reload_t -= delta
		if _reload_t <= 0.0:
			_reload_t = 0.0
			var g := WeaponDefs.get_def(current)
			var need := int(g.mag) - rounds()
			var got := mini(need, reserve())
			clip[current] = rounds() + got
			spare[current] = reserve() - got
			changed.emit()


## Pull the trigger. Returns "" (nothing: holstered, cooling, reloading),
## "empty" (click, starts a reload if there are rounds), "misfire" (the
## katta's dud: the round is spent, no shot) or "fired".
func pull(rng: RandomNumberGenerator) -> String:
	if current == "" or _cool > 0.0 or _reload_t > 0.0:
		return ""
	var g := WeaponDefs.get_def(current)
	_cool = 60.0 / float(g.rpm)
	if rounds() <= 0:
		reload()
		return "empty"
	clip[current] = rounds() - 1
	changed.emit()
	if float(g.misfire) > 0.0 and rng.randf() < float(g.misfire):
		return "misfire"
	return "fired"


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
