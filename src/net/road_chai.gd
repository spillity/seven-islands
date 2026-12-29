class_name RoadChai
extends RefCounted
## Chai on the open road, Online: driving with style fills it, Shift drinks it
## for a burst of speed. Sliding, slipping past traffic, sitting in a friend's
## wind and simply staying close to one all count, so that the way to a game is
## as much of a game. The city race has its own (CityRace._meter), with items.

const BURN := 0.36                 ## of the cup a second
const FASTER := 1.26               ## top speed on chai
const HARDER := 3.0                ## m/s² more
const TOW_FASTER := 0.07           ## in somebody's wind
const TOW_AHEAD := 20.0            ## m
const TOGETHER := 28.0             ## m from a friend who drives the same way
const LEAST := 0.08                ## to begin a sip
const SPILT := 0.12                ## by a crash

var online: Online
var level := 0.3
var burning := false
var tow := 0.0
var why := ""                      ## what fills it now, for the screen
var _v: Vehicle
var _top := 0.0
var _accel := 0.0
var _closes := 0
var _knocks := 0


func on() -> bool:
	return is_instance_valid(_v)


func _take(v: Vehicle) -> void:
	drop()
	_v = v
	_top = v.spec.top_speed
	_accel = v.spec.accel
	_closes = online.world.chaos.closes
	_knocks = online.world.chaos.knocks


## Its own engine back.
func drop() -> void:
	if is_instance_valid(_v):
		_v.spec.top_speed = _top
		_v.spec.accel = _accel
	_v = null
	burning = false
	tow = 0.0
	why = ""


func tick(delta: float, sip: bool, behind := false) -> void:
	var world: Node = online.world
	var v: Vehicle = world.player.in_vehicle
	if v == null or world.player.passenger or online.games.mine() != null:
		if _v != null:
			drop()
		world.cam.rush = move_toward(world.cam.rush, 0.0, delta * 2.0) if online.games.mine() == null else world.cam.rush
		return
	if v != _v:
		_take(v)
	var sp := v.linear_velocity.length()
	var gain := 0.012
	why = ""
	var wind := _wind_of(v, sp)
	tow = move_toward(tow, 1.0 if wind != null else 0.0, delta * 3.0)
	if wind != null:
		gain += 0.17
		why = "In %s's wind" % wind.who
	elif sp > 6.0 and _beside(v):
		gain += 0.07
		why = "Riding together"
	if world.chaos.drift.sliding or v.is_two_wheeler() and v.tyres.skid > 0.4 and sp > 6.0:
		gain += 0.22
		why = "Sliding"
	if sp > 6.0 and online.riders_in(v) > 0:
		gain += 0.03 * online.riders_in(v)
	if world.chaos.closes > _closes:
		level += 0.15
	if world.chaos.knocks > _knocks:
		level = maxf(level - SPILT, 0.0)
	_closes = world.chaos.closes
	_knocks = world.chaos.knocks
	level = minf(level + gain * (1.5 if behind else 1.0) * delta, 1.0)
	var was := burning
	burning = sip and level > (0.0 if burning else LEAST) and v.input.throttle > 0.1
	if burning:
		level = maxf(level - BURN * delta, 0.0)
		if not was:
			online.ui("whoosh")
	v.spec.top_speed = _top * (FASTER if burning else 1.0 + TOW_FASTER * tow)
	v.spec.accel = _accel + (HARDER if burning else 0.8 * tow)
	world.cam.rush = move_toward(world.cam.rush, 1.0 if burning else 0.0, delta * 2.5)


## Whoever drives close ahead of me, or null.
func _wind_of(v: Vehicle, sp: float) -> NetPlayer:
	if sp < 8.0:
		return null
	var fwd := -v.global_basis.z
	for f: NetPlayer in online.friends.values():
		if f.ride == null or f.ride == v or f.flags & NetPlayer.DRIVING == 0:
			continue
		var d := f.ride.global_position - v.global_position
		var ahead := d.dot(fwd)
		if ahead > 3.0 and ahead < TOW_AHEAD and (d - fwd * ahead).length() < 2.2 and f.ride.net_v.dot(fwd) > 5.0:
			return f
	return null


func _beside(v: Vehicle) -> bool:
	for f: NetPlayer in online.friends.values():
		if f.ride != null and f.ride != v and f.ride.net_v.length() > 5.0 and f.ride.net_v.dot(v.linear_velocity) > 0.0 \
				and f.ride.global_position.distance_to(v.global_position) < TOGETHER:
			return true
	return false
