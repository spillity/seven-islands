class_name DriftMeter
extends RefCounted
## Points for going sideways: faster and wider pays more, and a slide that
## goes on (or flows into the next one) multiplies. Shared by the drift
## trials and the street score.

const SLOWEST := 5.0               ## m/s
const LEAST := 0.35                ## share of the vehicle's own drift angle that counts
const LINK := 1.2                  ## seconds straight before the slide is over
const MULT_EVERY := 2.0            ## seconds of sliding per step of the multiplier
const MULT_MAX := 4

var points := 0.0                  ## of the slide going on now
var seconds := 0.0
var sliding := false
var _gap := 0.0


func mult() -> int:
	return clampi(1 + int(seconds / MULT_EVERY), 1, MULT_MAX)


## One tick. Returns the points of a slide that has just ended, or 0.
func tick(delta: float, v: Vehicle) -> float:
	var flat := v.linear_velocity * Vector3(1, 0, 1)
	var share := 0.0
	if flat.length() > SLOWEST and v.is_grounded():
		var nose := -v.global_basis.z * Vector3(1, 0, 1)
		var slip := absf(nose.signed_angle_to(flat, Vector3.UP))
		if slip < 1.9:             # past that it is rolling backwards
			share = slip / v.profile.drift_angle
	return feed(delta, share, flat.length())


## `share` = slide angle over the angle this vehicle holds.
func feed(delta: float, share: float, speed: float) -> float:
	sliding = share > LEAST
	if sliding:
		_gap = 0.0
		seconds += delta
		points += minf(share, 1.3) * speed * 8.0 * mult() * delta
		return 0.0
	_gap += delta
	if points > 0.0 and _gap > LINK:
		return bank()
	return 0.0


func bank() -> float:
	var out := points
	points = 0.0
	seconds = 0.0
	return out


## Hit something: the slide is worth nothing.
func lose() -> bool:
	var had := points > 30.0
	bank()
	return had
