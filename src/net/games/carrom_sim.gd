class_name CarromSim
extends RefCounted
## Nineteen coins and a striker on a board, seen from above: x to the right, y
## towards the first player, in metres from the middle. Steps are always the
## same length and use nothing but + - * / and roots, so every computer that
## starts from the same board and the same strike ends with the same board.

const HALF := 0.65                     ## the playing surface; the board is 1.75 times life size
const COIN_R := 0.028
const STRIKER_R := 0.036
const POCKET_R := 0.047
const POCKET := HALF - 0.034           ## its middle, along both sides
const STRIKER := 19                    ## the last disc
const DISCS := 20
const DT := 1.0 / 240.0
const SLOWS := 1.25                    ## m/s lost a second to the board
const CUSHION := 0.78
const KNOCK := 0.93
const HEAVY := 2.6                     ## a striker to a coin
const TOP_SPEED := 5.2

var x := PackedFloat64Array()
var y := PackedFloat64Array()
var vx := PackedFloat64Array()
var vy := PackedFloat64Array()
var alive := PackedByteArray()
var potted: Array[int] = []            ## in the order they fell
var knocks: Array = []                 ## [loudness, x, y] since somebody last listened
var steps := 0
var moving := false


func _init() -> void:
	x.resize(DISCS)
	y.resize(DISCS)
	vx.resize(DISCS)
	vy.resize(DISCS)
	alive.resize(DISCS)


## The board before the break: the queen (coin 0) in the middle, black and
## white by turns round her. Odd coins are white, the others black.
static func opening() -> PackedVector2Array:
	var out := PackedVector2Array([Vector2.ZERO])
	var d := COIN_R * 2.0 + 0.0006
	for i in 6:
		out.append(Vector2.from_angle(i * TAU / 6.0) * d)
	for i in 12:
		out.append(Vector2.from_angle(i * TAU / 12.0) * d * (2.0 if i % 2 == 0 else sqrt(3.0)))
	return out


static func radius(i: int) -> float:
	return STRIKER_R if i == STRIKER else COIN_R


static func pocket(k: int) -> Vector2:
	return Vector2(POCKET if k % 2 == 0 else -POCKET, POCKET if k < 2 else -POCKET)


## Coins at `at` (INF: off the board) and a strike.
func start(at: PackedVector2Array, from: Vector2, v: Vector2) -> void:
	for i in STRIKER:
		alive[i] = 1 if at[i] != Vector2.INF else 0
		x[i] = at[i].x if alive[i] else 9.0 + i
		y[i] = at[i].y if alive[i] else 9.0
		vx[i] = 0.0
		vy[i] = 0.0
	alive[STRIKER] = 1
	x[STRIKER] = from.x
	y[STRIKER] = from.y
	vx[STRIKER] = v.x
	vy[STRIKER] = v.y
	potted = []
	knocks = []
	steps = 0
	moving = true


func pos(i: int) -> Vector2:
	return Vector2(x[i], y[i]) if alive[i] else Vector2.INF


func step() -> void:
	steps += 1
	moving = false
	var rolls: Array[int] = []
	for i in DISCS:
		if alive[i] == 0:
			continue
		var s := sqrt(vx[i] * vx[i] + vy[i] * vy[i])
		if s <= SLOWS * DT:
			vx[i] = 0.0
			vy[i] = 0.0
			continue
		var k := (s - SLOWS * DT) / s
		vx[i] *= k
		vy[i] *= k
		x[i] += vx[i] * DT
		y[i] += vy[i] * DT
		rolls.append(i)
		moving = true
	for i: int in rolls:
		_edges(i)
		if alive[i] == 0:
			continue
		var ri := radius(i)
		for j in DISCS:
			if j == i or alive[j] == 0:
				continue
			var dx := x[j] - x[i]
			var dy := y[j] - y[i]
			var reach := ri + radius(j)
			var d2 := dx * dx + dy * dy
			if d2 < reach * reach and d2 > 1e-12:
				_knock(i, j, dx, dy, sqrt(d2), reach)


func _knock(i: int, j: int, dx: float, dy: float, d: float, reach: float) -> void:
	var nx := dx / d
	var ny := dy / d
	var mi := HEAVY if i == STRIKER else 1.0
	var mj := HEAVY if j == STRIKER else 1.0
	var over := reach - d
	x[i] -= nx * over * mj / (mi + mj)
	y[i] -= ny * over * mj / (mi + mj)
	x[j] += nx * over * mi / (mi + mj)
	y[j] += ny * over * mi / (mi + mj)
	var closing := (vx[i] - vx[j]) * nx + (vy[i] - vy[j]) * ny
	if closing <= 0.0:
		return
	var push := (1.0 + KNOCK) * closing / (1.0 / mi + 1.0 / mj)
	vx[i] -= nx * push / mi
	vy[i] -= ny * push / mi
	vx[j] += nx * push / mj
	vy[j] += ny * push / mj
	if closing > 0.12 and knocks.size() < 12:
		knocks.append([closing, x[i], y[i]])


func _edges(i: int) -> void:
	for k in 4:
		var p := pocket(k)
		var dx := x[i] - p.x
		var dy := y[i] - p.y
		if dx * dx + dy * dy < POCKET_R * POCKET_R:
			alive[i] = 0
			vx[i] = 0.0
			vy[i] = 0.0
			potted.append(i)
			return
	var lim := HALF - radius(i)
	if x[i] > lim or x[i] < -lim:
		x[i] = lim if x[i] > 0.0 else -lim
		_bounce(i, absf(vx[i]))
		vx[i] *= -CUSHION
	if y[i] > lim or y[i] < -lim:
		y[i] = lim if y[i] > 0.0 else -lim
		_bounce(i, absf(vy[i]))
		vy[i] *= -CUSHION


func _bounce(i: int, speed: float) -> void:
	if speed > 0.2 and knocks.size() < 12:
		knocks.append([speed * 0.6, x[i], y[i]])


## On to `secs` after the strike, at most `most` steps at once. True when there.
func run_to(secs: float, most: int) -> bool:
	var want := int(secs / DT)
	while steps < want and moving and most > 0:
		step()
		most -= 1
	return steps >= want or not moving


func board() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in STRIKER:
		out.append(pos(i))
	return out
