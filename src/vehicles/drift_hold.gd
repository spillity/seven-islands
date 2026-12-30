class_name DriftHold
extends RefCounted
## A held drift. Space with the wheel turned swings the tail to a set angle
## and keeps it there while the car slides round the bend; letting go brings
## the nose back in line. The slide is steered, not left to the tyres: a tail
## that is only let loose goes all the way round, and no key press is quick
## enough to catch it.
##
## Works in the car's own frame like TyreModel: forward and left are positive,
## so is a turn to the left. Speeds m/s, angles radians.

const FROM := 5.5               ## m/s: slower than this Space is only a brake
const UNTIL := 2.5
const PRESS := 0.25             ## steering that counts as asking for a drift
const EXTRA := 1.3              ## a drift comes round tighter than the grip alone would take it
const FASTEST := 1.9            ## rad/s the path itself can turn
const SWING := 2.6              ## rad/s the tail comes round at
const CATCH := 9.0              ## per second: how firmly it is brought back in line
const SCRUB := 5.0              ## m/s² lost to the sliding tyres, at the full angle

var on := false
var angle := 0.66               ## how far the tail goes, for this vehicle
var nose := 0.0                 ## how far the nose points inside the way it is going, + = left
var way := 0.0                  ## the side it is turning to
var push := 0.0                 ## sideways acceleration, for the lean of the body
var forward := 0.0              ## results of the last step
var side := 0.0
var yaw := 0.0
var time := 0.0


func stop() -> void:
	on = false
	push = 0.0
	time = 0.0


## True while the slide has the car. `held`: Space is down; `steer`: + = left.
func step(delta: float, held: bool, steer: float, u: float, v: float, spin: float, drive: float, brake: float, grip: float) -> bool:
	if not on:
		if not held or absf(steer) < PRESS or u < FROM:
			return false
		on = true
		way = signf(steer)
		time = 0.0
	var speed := Vector2(u, v).length()
	nose = -atan2(v, u)
	if speed < UNTIL or absf(nose) > 1.4 or (not held and absf(nose) < 0.06):
		stop()
		return false
	time += delta
	var into := clampf(steer * way, -1.0, 1.0)
	if held and into < -PRESS and nose * way < angle * 0.45:
		way = -way                       # thrown over the other way: one drift into the next
		into = -into
	var turn := 0.0                      # of the path, rad/s
	var swing := 0.0                     # of the nose against the path
	if held:
		var to := way * angle * clampf(0.68 + 0.32 * into, 0.36, 1.0)
		turn = way * minf(FASTEST, grip * EXTRA / speed) * clampf(0.6 + 0.4 * into, 0.2, 1.0) * clampf(nose * way / (angle * 0.5), 0.0, 1.0)
		swing = clampf((to - nose) * 7.0, -SWING, SWING)
	else:
		turn = minf(FASTEST, grip / speed) * clampf(nose / 0.3, -1.0, 1.0)
		swing = -nose * CATCH
	yaw = lerpf(spin, turn + swing, 1.0 - exp(-14.0 * delta))
	push = turn * speed
	speed = maxf(0.0, speed + (drive - brake - SCRUB * minf(1.0, absf(nose) / angle)) * delta)
	nose += (yaw - turn) * delta
	forward = speed * cos(nose)
	side = -speed * sin(nose)
	return true
