class_name TyreModel
extends RefCounted
## How a car or three-wheeler moves on the flat: two axles whose tyres push
## sideways by how far they are dragged off the way they point, share one
## budget of grip between turning, braking and pulling, and carry more or less
## weight as the vehicle pitches. Everything a driver feels (a nose that runs
## wide when pushed, a tail that lightens on the brakes, a handbrake slide that
## can be caught) comes out of those sums, not out of special cases.
##
## Runs in small steps inside one physics tick, because tyres are far too
## stiff for 30 ticks a second. Forward and left are positive, so is a turn to
## the left. Speeds m/s, forces per kg (m/s²), angles in radians.

const G := 9.8
const STEPS := 6
const PEAK_FRONT := 0.15        ## slip angle where the front tyres hold hardest
const PEAK_REAR := 0.12
const SLIDE := 0.86             ## grip left once a tyre is well past its peak
const LOCKED := 0.62            ## friction of a locked wheel skidding along
const LONG := 1.08              ## grip for braking and pulling
const LOAD_LAG := 7.0           ## per second: weight shifts as the springs move
const SCRUB := 0.9              ## per second: locked tyres dragging at a spin
const CATCH := 3.5              ## per second: how firmly a driver catches the tail

var a := 1.2                    ## centre of mass to the front axle
var b := 1.4                    ## and to the rear one
var tall := 0.5                 ## height of the centre of mass
var inertia := 1.6              ## yaw inertia per kg
var grip := 0.7                 ## sideways grip, in g
var front_pull := 0.0           ## share of the engine at the front wheels
var brake_front := 0.6

var forward := 0.0              ## results of the last run
var side := 0.0
var yaw := 0.0
var pull := 0.0                 ## smoothed forward acceleration
var slip_front := 0.0
var slip_rear := 0.0
var skid := 0.0                 ## 0..1: how loudly the tyres complain


## Sideways push of a tyre, -1..1 of its grip, for a slip angle.
static func curve(slip: float, peak: float) -> float:
	var x := absf(slip) / peak
	var y := x * (1.5 - 0.5 * x * x) if x < 1.0 else lerpf(1.0, SLIDE, clampf((x - 1.0) / 2.0, 0.0, 1.0))
	return y * signf(slip)


## Front wheel angle that takes the front tyres to their peak at this speed:
## more lock than this only scrubs. `hardest`: corner no harder than this, m/s².
func full_lock(speed: float, most: float, hardest := INF) -> float:
	var v2 := maxf(speed * speed, 1.0)
	var scrub := PEAK_FRONT * 0.45 if hardest == INF else 0.0
	return minf(most, atan((a + b) * minf(grip * G, hardest) / v2) + scrub)


## One tick. drive and brake in m/s² of the whole vehicle, handbrake 0..1,
## hold = share of grip there is (wheels in the air, a blow that broke it).
func run(delta: float, steer: float, drive: float, brake: float, coast: float, handbrake: float, hold: float) -> void:
	var dt := delta / STEPS
	var base := a + b
	var was := forward
	skid = 0.0
	for i in STEPS:
		var u := forward
		var fast := maxf(absf(u), 0.5)
		var way := signf(u) if absf(u) > 0.05 else 0.0
		var load_f := clampf((G * b - pull * tall) / base, G * 0.12, G * 0.88)
		var load_r := G - load_f
		# along the road: engine, brakes, engine braking
		var stop := brake + coast
		var most := absf(u) / dt * 0.9       # never past a standstill in one step
		stop = minf(stop, most)
		var fx_f := drive * front_pull - way * stop * brake_front
		var fx_r := drive * (1.0 - front_pull) - way * stop * (1.0 - brake_front)
		var cap_f := load_f * LONG * hold
		var cap_r := load_r * LONG * hold
		fx_f = clampf(fx_f, -cap_f, cap_f)
		fx_r = clampf(fx_r, -cap_r, cap_r)
		# across it: what each axle is dragged sideways
		slip_front = steer * (1.0 if u >= 0.0 else -1.0) - atan2(side + a * yaw, fast)
		var drag_r := side - b * yaw
		slip_rear = -atan2(drag_r, fast)
		var left_f := sqrt(maxf(0.2, 1.0 - 0.8 * pow(fx_f / maxf(cap_f, 0.01), 2.0)))
		var left_r := sqrt(maxf(0.2, 1.0 - 0.8 * pow(fx_r / maxf(cap_r, 0.01), 2.0)))
		# (crawling, a slip angle means nothing: the wheels just roll, see below)
		var firm := smoothstep(0.3, 2.0, Vector2(u, side).length()) * hold
		var fy_f := curve(slip_front, PEAK_FRONT) * load_f * grip * firm * left_f
		var fy_r := curve(slip_rear, PEAK_REAR) * load_r * grip * firm * left_r
		if handbrake > 0.0:
			# locked wheels skid against the way they travel, whatever it is
			var over := Vector2(u, drag_r)
			var s := over.length()
			var f := over / maxf(s, 0.01) * minf(load_r * LOCKED * hold, s / dt * 0.5)
			fx_r = lerpf(fx_r, -f.x, handbrake)
			fy_r = lerpf(fy_r, -f.y, handbrake)
		var turn := cos(steer)
		var ax := fx_f * turn - fy_f * sin(steer) + fx_r + side * yaw
		var ay := fy_f * turn + fx_f * sin(steer) + fy_r - forward * yaw
		var spin := (a * (fy_f * turn + fx_f * sin(steer)) - b * fy_r) / inertia
		if handbrake < 0.5 and absf(slip_rear) > PEAK_REAR:
			spin -= yaw * CATCH * clampf(absf(slip_rear) / PEAK_REAR - 1.0, 0.0, 1.0) * hold
		spin -= yaw * handbrake * SCRUB
		forward += ax * dt
		side += ay * dt
		yaw += spin * dt
		# at walking pace tyres do not slip: the wheels roll where they point
		var rolls := (1.0 - smoothstep(1.5, 4.5, absf(u))) * (1.0 - handbrake) * hold
		if rolls > 0.0:
			var k := (1.0 - exp(-18.0 * dt)) * rolls
			var want := u * tan(steer) / base
			yaw = lerpf(yaw, want, k)
			side = lerpf(side, want * b, k)
		if handbrake > 0.0 and absf(u) < 0.4:
			yaw *= 1.0 - minf(1.0, 12.0 * dt) * handbrake
		var bite := maxf(absf(slip_front) / PEAK_FRONT, absf(slip_rear) / PEAK_REAR) - 1.15
		skid = maxf(skid, clampf(maxf(bite, handbrake) * clampf(Vector2(u, side).length() / 5.0 - 0.3, 0.0, 1.0), 0.0, 1.0))
	pull = lerpf(pull, clampf((forward - was) / delta, -12.0, 12.0), 1.0 - exp(-LOAD_LAG * delta))
