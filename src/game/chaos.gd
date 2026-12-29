class_name Chaos
extends Node
## The street score: sliding, close passes, flying over a hump and shaking off
## the police all go into one combo. Every new trick multiplies it and buys a
## few more seconds; a crash ends it. Nothing depends on it but bragging, the
## best one is kept, and it feeds the three small tasks (SmallTasks).

signal banked(points: int)

const HOLD := 4.0                  ## seconds to do the next thing
const MULT_MAX := 8
const LEAST := 60                  ## a slide worth less than this is just driving
const CLOSE := 0.9                 ## m of air between two vehicles
const CLOSE_SPEED := 9.0           ## m/s past each other
const AIR_LEAST := 0.45
const CRASH := 4.0                 ## Vehicle.crashed strength that ends it
## Points it takes, what gets shouted, and does the street cheer?
const SHOUTS := [[500, "झकास!", false], [1500, "एक नंबर!", true], [3500, "भाई, क्या बात!", true], [7000, "पैसा वसूल!", true]]

var world: Node3D
var enabled := true
var drift := DriftMeter.new()
var drift_total := 0.0             ## all slides banked, for the drift trials
var points := 0                    ## of the combo, before multiplying
var mult := 0
var left := 0.0
var last := ""                     ## what was just done, for the HUD
var tasks := SmallTasks.new()
var closes := 0                    ## all close passes and knocks so far (RoadChai, Chalo)
var knocks := 0
var _close := {}                   ## Car -> seconds until it counts again
var _due: Array = []               ## [seconds, words]: close passes that must stay clean
var _air := 0.0
var _heat := 0


func _ready() -> void:
	name = "Chaos"


func total() -> int:
	return points * mult


func active() -> bool:
	return mult > 0


func add(what: String, n: int) -> void:
	points += n
	mult = mini(mult + 1, MULT_MAX)
	left = HOLD
	last = "%s +%d" % [what, n]


## The combo is over: kept as the best one if it is.
func bank() -> int:
	var n := total()
	points = 0
	mult = 0
	left = 0.0
	last = ""
	if n > 0:
		tasks.best("combo", n)
		banked.emit(n)
	return n


func crashed(strength: float) -> void:
	if strength < CRASH:
		return
	knocks += 1
	drift.lose()
	_due.clear()
	tasks.reset("clean")
	bank()


func _physics_process(delta: float) -> void:
	if world == null or not enabled:
		return
	var v: Vehicle = world.player.in_vehicle
	if v == null:
		drift.lose()
		_air = 0.0
	else:
		_drive(v, delta)
	# the trial counts its own slides; two scores at once would only confuse
	if world.runner.step_type() == "drift":
		points = 0
		mult = 0
		return
	if _heat > 0 and world.heat.level == 0 and world.heat.gave_up:
		add("Lost the police", 150 * _heat)
		tasks.count("escape")
	_heat = world.heat.level
	if mult > 0 and not drift.sliding:
		left -= delta
		if left <= 0.0:
			bank()


func _drive(v: Vehicle, delta: float) -> void:
	var speed := v.linear_velocity.length()
	tasks.best("speed", int(speed * 3.6))
	tasks.count("clean", speed * delta)
	tasks.count("in_" + v.profile.role_name(), speed * delta)
	var secs := drift.seconds
	var got := drift.tick(delta, v)
	tasks.best("slide", int(maxf(secs, drift.seconds) * 10.0))
	if got > 0.0:
		drift_total += got
		if got >= LEAST:
			add("Drift", int(got))
	if v.is_grounded():
		if _air > AIR_LEAST:
			add("Airborne", int(_air * 200.0))
			tasks.count("air")
		_air = 0.0
	elif speed > 6.0:
		_air += delta
	_close_passes(v, delta)


func _close_passes(v: Vehicle, delta: float) -> void:
	for d: Array in _due.duplicate():
		d[0] -= delta
		if d[0] <= 0.0:
			_due.erase(d)
			add("Close one", 50)
			closes += 1
			tasks.count("close")
	for c in _close.keys():
		_close[c] -= delta
		if _close[c] <= 0.0:
			_close.erase(c)
	if world.traffic == null or v.linear_velocity.length() < 6.0:
		return
	var inv := v.global_transform.affine_inverse()
	var half := v.profile.box * 0.5
	for c: RoadTraffic.Car in world.traffic.cars:
		if c.parked or _close.has(c) or c.at.distance_squared_to(v.global_position) > 64.0:
			continue
		var at := inv * c.at
		var apart := absf(at.x) - half.x - c.shape.size.x * 0.5
		if absf(at.z) < half.z + c.length * 0.5 and apart > 0.0 and apart < CLOSE \
				and (v.linear_velocity - c.fwd * c.speed).length() > CLOSE_SPEED:
			_close[c] = 5.0
			_due.append([0.5])


static func shout_for(n: int) -> Array:
	var out := []
	for s: Array in SHOUTS:
		if n >= int(s[0]):
			out = s
	return out
