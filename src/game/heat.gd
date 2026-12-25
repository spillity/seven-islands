class_name Heat
extends RefCounted
## The wanted level, 0 (nobody cares) to 5, and what the police know.
##
## They only know what somebody saw. While a cop has Adi in sight they CHASE.
## The moment they lose him they SEARCH a circle round the last place he was
## seen, for whatever he was riding then. A clock runs while he is out of
## sight: full speed outside the circle or hidden, slowly inside it, and
## quicker once he has changed his ride. When it runs out they give up, all
## levels at once. A crime no cop saw is phoned in some seconds later, and
## then they only know where it happened.
##
## Chai-paani clears levels 1-3, dearest when he is caught, half that at a
## police booth. Levels 4 and 5 only come from guns (research/weapons): at 4
## the cops shoot back, 5 is the Encounter Squad. A havaldar can't take
## chai-paani for a shooting; only Pinto can make that go away, at a price.

const MAX := 5
const STREET_MAX := 3                      ## the most a crime without a gun can reach
const BRIBE := [0, 100, 400, 1500, -1, -1]        ## rupees when caught, by level; -1 = no bribe
const PINTO_FIX := [0, 0, 0, 0, 25000, 60000]     ## Pinto's price to clear a shooting
const COOL := [0.0, 8.0, 12.0, 18.0, 26.0, 36.0]  ## seconds out of sight before they give up
const RADIUS := [0.0, 55.0, 75.0, 95.0, 120.0, 150.0]  ## search circle, m
const INSIDE := 0.4                        ## how fast the clock runs in the open inside the circle
const DISGUISED := 1.7                     ## and how much faster once they look for the wrong ride
const SPOTTED := 3.0                       ## how fast it winds back while they see him
const TIP := [0.0, 9.0, 14.0, 19.0, 22.0, 26.0]  ## seconds control talks them to him, until one has him in sight
const GRACE := 8.0                         ## no second level inside this many seconds of the last

enum Mode { CLEAR, CHASE, SEARCH }

signal changed(level: int)
signal mode_changed(mode: Mode)

var level := 0
var mode := Mode.CLEAR
var cool_t := 0.0                         ## seconds towards their giving up
var center := Vector3.ZERO                ## last place he was seen
var known := true                         ## he is still on what they are looking for
var tip := 0.0
var call_t := 0.0                         ## seconds until a witness gets through; 0 = no call
var ride := 0                             ## what he is on now (an instance id, 0 on foot)
var ride_name := "on foot"
var wanted_ride := 0                      ## and what they are looking for
var wanted_name := "on foot"
var gave_up := false                      ## the last clear was a getaway, not a bribe
var _call := {}
var _since := 99.0                        ## since the level last went up


## A crime the police know of at once: at least `to_level`, or one more if
## already wanted, but no higher than `cap` (street crimes stop at 3; gun
## crimes pass MAX). One bad moment counts once: a further level needs GRACE.
func crime(to_level := 1, cap := STREET_MAX) -> void:
	var want := to_level
	if level > 0 and _since >= GRACE:
		want = maxi(to_level, level + 1)
	want = clampi(maxi(mini(want, maxi(cap, to_level)), level), 0, MAX)
	call_t = 0.0
	cool_t = 0.0
	_describe(ride, ride_name)
	_set_mode(Mode.CHASE)            # first: the jeeps ask what is known as they set out
	_raise(want)
	tip = TIP[level]


## A crime only passers-by saw at `pos`: the police hear of it in `delay`
## seconds. They learn the place, not where he has gone since.
func report(to_level: int, pos: Vector3, delay: float) -> void:
	if call_t > 0.0 and int(_call.level) >= to_level:
		return
	_call = {"level": clampi(to_level, 1, MAX), "pos": pos, "ride": ride, "name": ride_name}
	call_t = maxf(delay, 0.01) if call_t <= 0.0 else minf(call_t, delay)


## The witness tells them which vehicle went missing.
func stolen(r: int, r_name: String) -> void:
	ride = r
	ride_name = r_name
	if call_t > 0.0:
		_call.ride = r
		_call.name = r_name


## True when the on-the-spot bribe is off the table (a shooting).
func no_bribe() -> bool:
	return BRIBE[level] < 0


## What Pinto charges to clear the current level (0 when a bribe will do).
func pinto_price() -> int:
	return PINTO_FIX[level]


func clear(got_away := false) -> void:
	gave_up = got_away
	cool_t = 0.0
	tip = 0.0
	call_t = 0.0
	known = true
	_since = 99.0
	_set_mode(Mode.CLEAR)
	_set_level(0)


func bribe() -> int:
	return BRIBE[level]


## The same favour asked for politely, at a police booth.
func booth_price() -> int:
	return BRIBE[level] / 2 if BRIBE[level] > 0 else PINTO_FIX[level]


func radius() -> float:
	return RADIUS[level] if mode == Mode.SEARCH else 0.0


## Fraction of the way to their giving up (for the HUD).
func cooling() -> float:
	return 0.0 if level == 0 else clampf(cool_t / COOL[level], 0.0, 1.0)


func in_circle(pos: Vector3) -> bool:
	return Vector2(pos.x - center.x, pos.z - center.z).length() < RADIUS[level]


## How fast the clock runs for him at `pos`, out of sight.
func rate(pos: Vector3, hidden := false) -> float:
	return (1.0 if hidden or not in_circle(pos) else INSIDE) * (1.0 if known else DISGUISED)


## Seconds left at that rate.
func seconds_left(pos: Vector3, hidden := false) -> float:
	return maxf(0.0, COOL[level] - cool_t) / rate(pos, hidden)


func tick(delta: float, seen: bool, pos := Vector3.ZERO, hidden := false) -> void:
	_since += delta
	if call_t > 0.0:
		call_t -= delta
		if call_t <= 0.0:
			_answer_call(seen)
	if level == 0:
		return
	tip = 0.0 if seen else maxf(0.0, tip - delta)
	if seen or tip > 0.0:
		center = pos
		_describe(ride, ride_name)
		cool_t = maxf(0.0, cool_t - delta * SPOTTED)
		_set_mode(Mode.CHASE)
		return
	known = ride == wanted_ride
	_set_mode(Mode.SEARCH)
	cool_t += delta * rate(pos, hidden)
	if cool_t >= COOL[level]:
		clear(true)


func _answer_call(seen: bool) -> void:
	call_t = 0.0
	if not seen and tip <= 0.0:
		center = _call.pos
		cool_t = 0.0
		_describe(int(_call.ride), str(_call.name))
		known = ride == wanted_ride
		_set_mode(Mode.SEARCH)
		_raise(maxi(level, int(_call.level)))
	else:
		_raise(maxi(level, int(_call.level)))


## What they now know he rides.
func _describe(r: int, r_name: String) -> void:
	wanted_ride = r
	wanted_name = r_name
	known = true


func _raise(l: int) -> void:
	if l > level:
		_since = 0.0
	_set_level(l)


func _set_mode(m: Mode) -> void:
	if m != mode:
		mode = m
		mode_changed.emit(mode)


func _set_level(l: int) -> void:
	if l != level:
		level = l
		changed.emit(level)
