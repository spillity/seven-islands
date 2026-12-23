extends RefCounted
## A small ruined stone sea fort at the tip of the fishing village, a one-off:
## thick dark basalt walls that spread at the foot, broken battlements, a round
## bastion and a square one, an arched gate with steps and an empty bell turret
## beside it, weeds everywhere. Inside: a grass court with a well, an old
## banyan and a stair up to the wall walk.

const Props := preload("res://src/world/area_props.gd")

const BASALT := Color(0.38, 0.32, 0.29)    ## own colours: dark weathered stone
const DRESSED := Color(0.54, 0.45, 0.37)
const LIME := Color(0.63, 0.57, 0.48)
const WALK := Color(0.45, 0.38, 0.31)
const EARTH := Color(0.62, 0.60, 0.42)
const DARK := Color(0.07, 0.07, 0.08)
const WOOD := Color(0.36, 0.25, 0.16)

const WALL_T := 1.8        ## wall thickness
const WALK_Y := 5.0        ## the wall walk
const TOP := 5.9           ## parapet
const TALUS := 0.6         ## how far the foot spreads
const TALUS_Y := 2.1
const ZF := -2.6           ## outer face of the front wall
const GATE_HW := 1.5       ## half the gate opening
const HOUSE_HW := 3.2      ## half the gatehouse
const HOUSE_Z := -1.8
const HOUSE_TOP := 6.6
const SPRING := 2.4
const BAST_R := 3.7        ## round bastion
const BAST_H := 3.3        ## half side of the square one
const BAST_TOP := 6.4


static func build(f: Facade) -> void:
	_shape(f, true)
	_battlements(f)
	_gate(f)
	_turret(f)
	_court(f)
	_weathering(f)
	_weeds(f)


static func far(f: Facade) -> void:
	_shape(f, false)


static func solids(bd: BlockGenerator.Building) -> Array:
	var hx := bd.width * 0.5 - 2.0
	var zb := -bd.depth + 1.0
	var out := []
	var side_len := ZF - zb
	var mid := (ZF + zb) * 0.5
	for s: float in [-1.0, 1.0]:
		# front wall and gatehouse, either side of the open gate
		out.append([Vector3(s * (HOUSE_HW + hx) * 0.5, 3.0, ZF - WALL_T * 0.5 + 0.15), Vector3(hx - HOUSE_HW, 6.0, WALL_T + 0.3)])
		out.append([Vector3(s * (GATE_HW + HOUSE_HW) * 0.5, 3.0, HOUSE_Z - 1.4), Vector3(HOUSE_HW - GATE_HW, 6.0, 2.8)])
		out.append([Vector3(s * (hx - WALL_T * 0.5 + 0.15), 3.0, mid), Vector3(WALL_T + 0.3, 6.0, side_len)])
	out.append([Vector3(0, 3.0, zb + WALL_T * 0.5 - 0.15), Vector3(hx * 2.0, 6.0, WALL_T + 0.3)])
	out.append([Vector3(-hx + 1.8, 3.0, ZF - 1.9), Vector3(6.4, 6.0, 6.4)])
	out.append([Vector3(hx - 1.8, 3.0, ZF - 1.9), Vector3(BAST_H * 2.0 + 0.3, 6.0, BAST_H * 2.0 + 0.3)])
	out.append([Vector3(-hx + WALL_T + 0.7, 1.5, _stair_z(bd.depth) - 4.5), Vector3(1.4, 3.0, 9.0)])
	out.append([_well(bd) + Vector3(0, 0.6, 0), Vector3(2.4, 1.2, 2.4)])
	out.append([_tree(bd) + Vector3(0, 1.5, 0), Vector3(1.4, 3.0, 1.4)])
	return out


static func _well(bd: BlockGenerator.Building) -> Vector3:
	return Vector3(-bd.width * 0.12, 0, -bd.depth * 0.42)


static func _tree(bd: BlockGenerator.Building) -> Vector3:
	return Vector3(bd.width * 0.16, 0, -bd.depth * 0.6)


## z of the stair's top end; it falls away towards the back.
static func _stair_z(depth: float) -> float:
	return minf(-9.0, -depth * 0.32)


## Corner i of the wall's rectangle, `k` metres inside its outer face:
## front left, front right, back right, back left.
static func _corner(f: Facade, i: int, k: float) -> Vector3:
	var hx := f.w * 0.5 - 2.0 - k
	var zf := ZF - k
	var zb := -f.d + 1.0 + k
	match i % 4:
		0:
			return Vector3(-hx, 0, zf)
		1:
			return Vector3(hx, 0, zf)
		2:
			return Vector3(hx, 0, zb)
	return Vector3(-hx, 0, zb)


## The stretches of wall: [corner or gate end at offset 0, ... and how to
## find each end at any offset]. The front is in two halves at the gatehouse.
static func _runs() -> Array:
	return [[0, -1], [-1, 1], [1, 2], [2, 3], [3, 0]]


static func _end(f: Facade, run: Array, which: int, k: float) -> Vector3:
	var i: int = run[which]
	if i >= 0:
		return _corner(f, i, k)
	return Vector3(-HOUSE_HW if which == 1 else HOUSE_HW, 0, ZF - k)


static func _up(y: float) -> Vector3:
	return Vector3(0, y, 0)


# ------------------------------------------------------------------ outline

## `near` adds what only shows close up: the back of the gate arch and the
## inside of the bastion parapets.
static func _shape(f: Facade, near: bool) -> void:
	var m := f.shell
	var runs := _runs()
	for r in runs.size():
		var run: Array = runs[r]
		var col := Areas.shade(BASALT, 0.9 + 0.2 * float(hash(f.bd.seed_v + r) & 0xFF) / 255.0)
		var a0 := _end(f, run, 0, -TALUS)
		var b0 := _end(f, run, 1, -TALUS)
		var a := _end(f, run, 0, 0.0)
		var b := _end(f, run, 1, 0.0)
		var ap := _end(f, run, 0, 0.55)
		var bp := _end(f, run, 1, 0.55)
		var ai := _end(f, run, 0, WALL_T)
		var bi := _end(f, run, 1, WALL_T)
		m.tile("stone", Vector2(1.8, 1.4))
		m.face(a0, b0, b + _up(TALUS_Y), a + _up(TALUS_Y), Areas.shade(col, 0.88))
		m.face(a + _up(TALUS_Y), b + _up(TALUS_Y), b + _up(TOP), a + _up(TOP), col)
		m.face(bp + _up(WALK_Y), ap + _up(WALK_Y), ap + _up(TOP), bp + _up(TOP), col)
		m.face(a + _up(TOP), b + _up(TOP), bp + _up(TOP), ap + _up(TOP), DRESSED)
		m.face(bi, ai, ai + _up(WALK_Y), bi + _up(WALK_Y), Areas.shade(col, 1.08))
		m.tile("paving", Vector2(2, 2))
		m.face(ap + _up(WALK_Y), bp + _up(WALK_Y), bi + _up(WALK_Y), ai + _up(WALK_Y), WALK)
	m.tile()
	# gatehouse: two piers and the wall over the arch
	m.tile("stone", Vector2(1.8, 1.4))
	var depth := 2.8
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * (GATE_HW + HOUSE_HW) * 0.5, HOUSE_TOP * 0.5, HOUSE_Z - depth * 0.5), Vector3(HOUSE_HW - GATE_HW, HOUSE_TOP, depth), BASALT)
	var zi := HOUSE_Z - depth
	for i in 6:
		var p := _arc(i, 6, GATE_HW)
		var q := _arc(i + 1, 6, GATE_HW)
		m.face(Vector3(p.x, p.y, HOUSE_Z), Vector3(q.x, q.y, HOUSE_Z), Vector3(q.x, HOUSE_TOP, HOUSE_Z), Vector3(p.x, HOUSE_TOP, HOUSE_Z), BASALT)
		if near:
			m.face(Vector3(q.x, q.y, zi), Vector3(p.x, p.y, zi), Vector3(p.x, HOUSE_TOP, zi), Vector3(q.x, HOUSE_TOP, zi), BASALT)
		m.face(Vector3(q.x, q.y, HOUSE_Z), Vector3(p.x, p.y, HOUSE_Z), Vector3(p.x, p.y, zi), Vector3(q.x, q.y, zi), Areas.shade(BASALT, 0.7))
	m.face(Vector3(-GATE_HW, HOUSE_TOP, HOUSE_Z), Vector3(GATE_HW, HOUSE_TOP, HOUSE_Z), Vector3(GATE_HW, HOUSE_TOP, zi), Vector3(-GATE_HW, HOUSE_TOP, zi), WALK)
	m.tile()
	_bastion(f, _round_at(f), BAST_R, 12, PI / 12.0, near)
	_bastion(f, _square_at(f), BAST_H * sqrt(2.0), 4, PI * 0.25, near)


## Point i of n on the gate arch, left to right.
static func _arc(i: int, n: int, r: float) -> Vector2:
	var a := PI - PI * i / n
	return Vector2(cos(a) * r, SPRING + sin(a) * r)


static func _round_at(f: Facade) -> Vector3:
	return Vector3(-f.w * 0.5 + 2.0 + 1.8, 0, ZF - 1.9)


static func _square_at(f: Facade) -> Vector3:
	return Vector3(f.w * 0.5 - 2.0 - 1.8, 0, ZF - 1.9)


static func _at(c: Vector3, r: float, a: float, y: float) -> Vector3:
	return c + Vector3(cos(a) * r, y, sin(a) * r)


## An n-sided bastion with the same spreading foot, a parapet and a floor.
static func _bastion(f: Facade, c: Vector3, r: float, n: int, phase: float, near: bool) -> void:
	var m := f.shell
	# the foot spreads TALUS out from each face
	var rf := r + TALUS / cos(PI / n)
	var ri := r - 0.55 / cos(PI / n)
	var fy := WALK_Y + 0.02
	for i in n:
		var a := phase + TAU * i / n
		var b := phase + TAU * (i + 1) / n
		var col := Areas.shade(BASALT, 0.9 + 0.2 * float(hash(f.bd.seed_v + 20 + i) & 0xFF) / 255.0)
		m.tile("stone", Vector2(1.8, 1.4))
		m.face(_at(c, rf, b, 0), _at(c, rf, a, 0), _at(c, r, a, TALUS_Y), _at(c, r, b, TALUS_Y), Areas.shade(col, 0.88))
		m.face(_at(c, r, b, TALUS_Y), _at(c, r, a, TALUS_Y), _at(c, r, a, BAST_TOP), _at(c, r, b, BAST_TOP), col)
		if near:
			m.face(_at(c, ri, a, fy), _at(c, ri, b, fy), _at(c, ri, b, BAST_TOP), _at(c, ri, a, BAST_TOP), col)
		m.face(_at(c, r, b, BAST_TOP), _at(c, r, a, BAST_TOP), _at(c, ri, a, BAST_TOP), _at(c, ri, b, BAST_TOP), DRESSED)
		m.tile("paving", Vector2(2, 2))
		m.face(c + _up(fy), _at(c, ri, b, fy), _at(c, ri, a, fy), _at(c, ri, a, fy), WALK)
	m.tile()


# ------------------------------------------------------------- battlements

## One merlon on a parapet from a to b (both at its top, outer edge), `t`
## along it. Some have fallen, the rest are broken to different heights.
static func _merlon(f: Facade, a: Vector3, b: Vector3, t: float, n: int) -> void:
	var h := hash(f.bd.seed_v + 100 + n)
	if h % 5 == 0:
		return
	var along := (b - a).normalized()
	var out := along.cross(Vector3.UP)
	var tall := 0.3 + 0.5 * float((h >> 4) & 0xFF) / 255.0
	var wide := 0.75 + 0.45 * float((h >> 12) & 0xFF) / 255.0
	var p := a.lerp(b, t) - out * 0.28 + Vector3(0, tall * 0.5, 0)
	var bas := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	f.shell.box(p, Vector3(wide, tall, 0.52), Areas.shade(BASALT, 0.95 + 0.1 * float((h >> 20) & 3)), bas)


static func _battlements(f: Facade) -> void:
	f.shell.tile("stone", Vector2(1.8, 1.4))
	var n := 0
	for run: Array in _runs():
		var a := _end(f, run, 0, 0.0) + _up(TOP)
		var b := _end(f, run, 1, 0.0) + _up(TOP)
		var count := int(a.distance_to(b) / 2.4)
		for i in count:
			var t := (i + 0.5) / count
			var p := a.lerp(b, t)
			# none where a bastion swallows the wall or the turret stands
			if Vector2(p.x - _round_at(f).x, p.z - _round_at(f).z).length() < BAST_R + 0.6:
				continue
			if absf(p.x - _square_at(f).x) < BAST_H + 0.6 and absf(p.z - _square_at(f).z) < BAST_H + 0.6:
				continue
			if p.z > ZF - 1.0 and p.x > HOUSE_HW and p.x < HOUSE_HW + 2.6:
				continue
			n += 1
			_merlon(f, a, b, t, n)
	for i in 12:
		var a := PI / 12.0 + TAU * i / 12.0
		var c := _round_at(f)
		_merlon(f, _at(c, BAST_R, a + TAU / 12.0, BAST_TOP), _at(c, BAST_R, a, BAST_TOP), 0.5, 200 + i)
	for i in 4:
		var a := PI * 0.25 + TAU * i / 4.0
		var c := _square_at(f)
		var r := BAST_H * sqrt(2.0)
		for t: float in [0.18, 0.5, 0.82]:
			n += 1
			_merlon(f, _at(c, r, a + TAU / 4.0, BAST_TOP), _at(c, r, a, BAST_TOP), t, 300 + n)
	for i in 4:
		_merlon(f, Vector3(-HOUSE_HW, HOUSE_TOP, HOUSE_Z), Vector3(HOUSE_HW, HOUSE_TOP, HOUSE_Z), (i + 0.5) / 4.0, 400 + i)
	f.shell.tile()


# --------------------------------------------------------------------- gate

static func _gate(f: Facade) -> void:
	var m := f.detail
	var z := HOUSE_Z + 0.03
	# dressed stone ring round the arch and down the jambs
	m.tile("ashlar", Vector2(1.0, 1.0))
	for i in 6:
		var p := _arc(i, 6, GATE_HW)
		var q := _arc(i + 1, 6, GATE_HW)
		var po := _arc(i, 6, GATE_HW + 0.45)
		var qo := _arc(i + 1, 6, GATE_HW + 0.45)
		m.face(Vector3(p.x, p.y, z), Vector3(q.x, q.y, z), Vector3(qo.x, qo.y, z), Vector3(po.x, po.y, z), Areas.shade(DRESSED, 0.92 + 0.14 * (i % 2)))
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * (GATE_HW + 0.22), SPRING * 0.5, HOUSE_Z + 0.04), Vector3(0.45, SPRING, 0.08), DRESSED)
		# one old leaf of the door, swung open inside
		m.tile("shutter", Vector2.ONE, Vector2.ZERO, true)
		m.box(Vector3(s * (GATE_HW - 0.08), 1.55, HOUSE_Z - 3.45), Vector3(0.12, 3.0, 1.3), WOOD)
		m.tile("ashlar", Vector2(1.0, 1.0))
	m.box(Vector3(0, SPRING + GATE_HW + 0.95, HOUSE_Z + 0.09), Vector3(HOUSE_HW * 2.0 + 0.1, 0.24, 0.18), DRESSED, Basis.IDENTITY, false, false)
	# shallow steps, low enough to walk through
	m.tile("paving", Vector2(1.5, 1.5))
	for i in 3:
		var out := 1.5 - i * 0.55
		m.box(Vector3(0, 0.035 + i * 0.07, (HOUSE_Z - 0.3 + out) * 0.5), Vector3(5.4 - i * 0.6, 0.07, out - HOUSE_Z + 0.3), Areas.shade(DRESSED, 0.9 + i * 0.1))
	m.tile()


## A small stone arch for a bell on the wall beside the gate. The bell is gone.
static func _turret(f: Facade) -> void:
	var m := f.shell
	var x := HOUSE_HW + 1.3
	var z := ZF - 0.35
	m.tile("ashlar", Vector2(1.0, 1.0))
	m.box(Vector3(x, TOP + 0.12, z), Vector3(2.2, 0.24, 0.9), DRESSED)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(x + s * 0.75, TOP + 0.95, z), Vector3(0.42, 1.45, 0.6), LIME)
	var y := TOP + 1.65
	for i in 4:
		var a := PI - PI * i / 4.0
		var b := PI - PI * (i + 1) / 4.0
		var p := Vector3(x + cos(a) * 0.54, y + sin(a) * 0.54, z)
		var q := Vector3(x + cos(b) * 0.54, y + sin(b) * 0.54, z)
		var po := Vector3(x + cos(a) * 1.0, y + sin(a) * 0.95, z)
		var qo := Vector3(x + cos(b) * 1.0, y + sin(b) * 0.95, z)
		var h := Vector3(0, 0, 0.3)
		m.face(p + h, q + h, qo + h, po + h, LIME)
		m.face(q - h, p - h, po - h, qo - h, LIME)
		m.face(po + h, qo + h, qo - h, po - h, DRESSED)
		m.face(q + h, p + h, p - h, q - h, Areas.shade(LIME, 0.6))
	m.box(Vector3(x, y + 1.12, z), Vector3(0.3, 0.4, 0.3), DRESSED)
	# the empty hanger
	m.tile()
	m.box(Vector3(x, y + 0.22, z), Vector3(1.1, 0.1, 0.12), DARK, Basis.IDENTITY, false, false)


# ---------------------------------------------------------------- courtyard

static func _court(f: Facade) -> void:
	var m := f.detail
	var hx := f.w * 0.5 - 2.0 - WALL_T
	# grass, and a worn path in from the gate
	m.tile("grass", Vector2(3, 3))
	m.quad(-hx, -f.d + 1.0 + WALL_T, hx, ZF - WALL_T, 0.03, EARTH)
	m.tile("dust", Vector2(2, 2))
	m.quad(-1.3, -f.d * 0.5, 1.3, HOUSE_Z, 0.045, Color(0.74, 0.62, 0.46))
	# stair up the left wall
	m.tile("stone", Vector2(1.2, 1.0))
	var zt := _stair_z(f.d)
	var steps := 14
	var run := 9.0 / steps
	for i in steps:
		var sh := WALK_Y * (steps - i) / steps
		m.box(Vector3(-hx + 0.7, sh * 0.5, zt - (i + 0.5) * run), Vector3(1.4, sh, run), Areas.shade(DRESSED, 0.82 + 0.16 * (i % 2)))
	# the well: a stone ring, dark water, two posts and a beam
	var c := _well(f.bd)
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		m.tile("stone", Vector2(1.0, 0.8))
		m.face(_at(c, 1.2, b, 0), _at(c, 1.2, a, 0), _at(c, 1.2, a, 0.85), _at(c, 1.2, b, 0.85), DRESSED)
		m.face(_at(c, 1.2, b, 0.85), _at(c, 1.2, a, 0.85), _at(c, 0.85, a, 0.85), _at(c, 0.85, b, 0.85), LIME)
		m.face(_at(c, 0.85, a, 0.1), _at(c, 0.85, b, 0.1), _at(c, 0.85, b, 0.85), _at(c, 0.85, a, 0.85), Areas.shade(BASALT, 0.7))
		m.tile()
		m.face(c + _up(0.3), _at(c, 0.85, b, 0.3), _at(c, 0.85, a, 0.3), _at(c, 0.85, a, 0.3), DARK)
	for s: float in [-1.0, 1.0]:
		m.box(c + Vector3(s * 1.05, 1.55, 0), Vector3(0.16, 1.5, 0.16), WOOD)
	m.box(c + Vector3(0, 2.33, 0), Vector3(2.5, 0.14, 0.14), WOOD, Basis.IDENTITY, false, false)
	_banyan(f)


## A wide low old fig with roots hanging from its boughs.
static func _banyan(f: Facade) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = f.bd.seed_v + 5
	var p := _tree(f.bd)
	var lm := MeshBuilder.new()
	var lc := MeshBuilder.new()
	Props.tree(lm, lc, Vector3.ZERO, 1.0, "peepal", rng)
	var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(1.5, 1.0, 1.4)), p)
	f.detail.append_transformed(lm, xf)
	f.cut.append_transformed(lc, xf)
	f.detail.tile("bark", Vector2(0.4, 1.2))
	for i in 11:
		var a := TAU * i / 11.0 + rng.randf() * 0.4
		var r := rng.randf_range(0.5, 3.0)
		var foot := 0.0 if i % 3 == 0 else rng.randf_range(1.2, 3.0)
		var top := p + Vector3(cos(a) * r, rng.randf_range(4.6, 5.8), sin(a) * r)
		f.detail.beam(Vector3(top.x, foot, top.z), top, 0.14 if i % 3 == 0 else 0.05, Color(0.62, 0.52, 0.42))
	f.detail.tile()


# -------------------------------------------------------------------- weeds

## Old lime patches and dark damp streaks on the outer faces.
static func _weathering(f: Facade) -> void:
	var m := f.detail
	var rng := RandomNumberGenerator.new()
	rng.seed = f.bd.seed_v + 9
	var runs := _runs()
	m.tile("stone", Vector2(1.8, 1.4))
	for r in runs.size():
		var a := _end(f, runs[r], 0, -0.015)
		var b := _end(f, runs[r], 1, -0.015)
		var len := a.distance_to(b)
		var along := (b - a) / len
		for i in int(len / 4.5):
			var wid := rng.randf_range(0.5, 1.6)
			var p := a + along * rng.randf_range(1.0, maxf(1.1, len - 3.0))
			var damp := i % 2 == 0
			var y1 := TOP - 0.05 if damp else rng.randf_range(3.4, 5.0)
			var y0 := y1 - rng.randf_range(0.6, 2.4 if damp else 1.0)
			y0 = maxf(y0, TALUS_Y + 0.05)
			var col := Areas.shade(BASALT, 0.62) if damp else LIME.lerp(BASALT, 0.45)
			m.face(p + _up(y0), p + along * wid * 0.7 + _up(y0 + 0.15), p + along * wid + _up(y1), p + _up(y1 - 0.1), col)
	# narrow gun slits
	m.tile()
	for r: int in [0, 1, 2, 4]:
		var a := _end(f, runs[r], 0, -0.03)
		var b := _end(f, runs[r], 1, -0.03)
		var along := (b - a).normalized()
		var count := int(a.distance_to(b) / 5.0)
		for i in count:
			var p := a.lerp(b, (i + 0.5) / count)
			m.face(p - along * 0.15 + _up(3.3), p + along * 0.15 + _up(3.3), p + along * 0.15 + _up(4.1), p - along * 0.15 + _up(4.1), DARK)


## One upright card of leaves standing on p.
static func _tuft(f: Facade, p: Vector3, s: float, yaw: float, shade: float) -> void:
	var side := Vector3(cos(yaw), 0, sin(yaw)) * s * 0.5
	var up := Vector3(0, s * 0.8, 0)
	var base := p - Vector3(0, s * 0.12, 0)
	f.cut.tile("leaves_%d" % (int(absf(yaw) * 10.0) % 2), Vector2(s, s * 0.8))
	f.cut.face(base - side, base + side, base + side + up, base - side + up, Color(shade, shade, shade * 0.9))


static func _weeds(f: Facade) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = f.bd.seed_v + 13
	var runs := _runs()
	for r in runs.size():
		var len := _end(f, runs[r], 0, 0.0).distance_to(_end(f, runs[r], 1, 0.0))
		# grass and bushes on the walk and parapet, and at the foot
		for i in int(len / 3.5) + 1:
			var t := rng.randf_range(0.05, 0.95)
			var high := rng.randf() < 0.3
			var k := 0.2 if high else rng.randf_range(0.8, WALL_T - 0.3)
			var p := _end(f, runs[r], 0, k).lerp(_end(f, runs[r], 1, k), t) + _up(TOP if high else WALK_Y)
			_cross(f, p, rng.randf_range(0.5, 1.4), rng)
			var q := _end(f, runs[r], 0, -0.55).lerp(_end(f, runs[r], 1, -0.55), rng.randf_range(0.05, 0.95))
			_cross(f, q, rng.randf_range(0.6, 1.5), rng)
			var inner := _end(f, runs[r], 0, WALL_T + 0.35).lerp(_end(f, runs[r], 1, WALL_T + 0.35), rng.randf_range(0.1, 0.9))
			_tuft(f, inner, rng.randf_range(0.5, 1.0), rng.randf() * PI, rng.randf_range(0.75, 1.0))
	# one young fig rooted in the square bastion
	var c := _square_at(f) + Vector3(1.0, WALK_Y, -0.8)
	f.detail.beam(c, c + Vector3(0.3, 2.0, 0), 0.18, WOOD)
	_cross(f, c + Vector3(0.3, 1.7, 0), 2.2, rng)
	f.cut.tile()


static func _cross(f: Facade, p: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var yaw := rng.randf() * PI
	var shade := rng.randf_range(0.75, 1.0)
	_tuft(f, p, s, yaw, shade)
	_tuft(f, p, s * 0.85, yaw + PI * 0.5, shade * 0.9)
