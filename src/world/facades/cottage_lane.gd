extends RefCounted
## A pocket of an old Girgaon wadi: a stone lane running in from the street,
## three small wooden cottages in bright paint on each side of it, carved
## balconies, outside stairs, tiled roofs with white eave boards, paper
## lanterns across the lane, a little tree and a creeper on the end wall.
## One size only: 26 m wide, 30 m deep, two floors.

const WALL_IN := 2.75     ## |x| of the walls on the lane
const WALL_OUT := 12.6    ## |x| of the walls at the plot edge
const SOLID_IN := 2.02    ## porches and stairs stop here: the lane is 4 m
const DECK := 0.7         ## how far balconies and porches stand out
const END_Z := -29.75     ## the end wall

const BLUE := Color(0.10, 0.27, 0.72)
const GREEN := Color(0.28, 0.74, 0.30)
const TERRACOTTA := Color(0.80, 0.33, 0.17)
const MUSTARD := Color(0.93, 0.68, 0.08)
const PINK := Color(0.93, 0.42, 0.58)
const CREAM := Color(0.97, 0.90, 0.68)
const TRIM := Color(0.97, 0.96, 0.92)
const TIMBER := Color(0.46, 0.27, 0.15)
const ROOF := Color(0.76, 0.24, 0.15)
const STONE := Color(0.72, 0.70, 0.66)
const EDGE := Color(0.78, 0.45, 0.33)
const LIME := Color(0.86, 0.82, 0.72)
const INSIDE := Color(0.24, 0.13, 0.09)
const GLOW := Color(1.0, 0.78, 0.36)
const IRON := Color(0.10, 0.10, 0.11)
const LANTERNS := [Color(1.0, 0.30, 0.20), Color(1.0, 0.82, 0.20), Color(0.25, 0.80, 0.75), Color(1.0, 0.50, 0.70), Color(1.0, 0.96, 0.82)]

## side of the lane, front z, back z, paint, shutters, gable to the lane
## (else to the street), outside stair, wall height over two floors.
const HOUSES := [
	[-1.0, -1.0, -9.6, BLUE, MUSTARD, false, false, 0.15],
	[-1.0, -10.0, -18.6, MUSTARD, GREEN, true, true, -0.15],
	[-1.0, -19.0, -27.4, PINK, BLUE, false, false, 0.25],
	[1.0, -1.0, -9.6, TERRACOTTA, GREEN, false, true, 0.2],
	[1.0, -10.0, -18.6, GREEN, CREAM, false, false, -0.1],
	[1.0, -19.0, -27.4, CREAM, TERRACOTTA, true, false, 0.0],
]


static func build(f: Facade) -> void:
	_shape(f)
	for i in HOUSES.size():
		_house(f, i)
	_lane(f)
	_back(f)
	_things(f)


static func far(f: Facade) -> void:
	_shape(f)


static func solids(_bd: BlockGenerator.Building) -> Array:
	var out := []
	for c: Array in HOUSES:
		var s: float = c[0]
		var z0: float = -0.2 if c[1] > -2.0 else c[1]
		var z1: float = c[2]
		out.append([Vector3(s * (SOLID_IN + WALL_OUT) * 0.5, 3.2, (z0 + z1) * 0.5), Vector3(WALL_OUT - SOLID_IN, 6.4, z0 - z1)])
	out.append([Vector3(0, 1.6, END_Z), Vector3(26.0, 3.2, 0.35)])
	return out


# ------------------------------------------------------------------ outline

static func _shape(f: Facade) -> void:
	var m := f.shell
	for i in HOUSES.size():
		var c: Array = HOUSES[i]
		var s: float = c[0]
		var z0: float = c[1]
		var z1: float = c[2]
		var col: Color = c[3]
		var h: float = f.h + c[7]
		var x := s * (WALL_IN + WALL_OUT) * 0.5
		var wid := WALL_OUT - WALL_IN
		m.tile("plaster", Vector2(2, 2))
		var hb := h - 0.2      # under the roof at every edge
		m.box(Vector3(x, hb * 0.5, (z0 + z1) * 0.5), Vector3(wid, hb, z0 - z1), col, Basis.IDENTITY, true)
		var roof := Areas.shade(ROOF, 0.9 + 0.08 * (i % 3))
		var low := h - 0.3
		if c[5]:
			# ridge across, gable to the lane
			var zf := z0 + 0.2
			var zb := z1 - 0.2
			var zm := (z0 + z1) * 0.5
			var ry := h + 2.5
			var xi := s * (WALL_IN - 0.55)
			var xo := s * (WALL_OUT + 0.3)
			var a := minf(xi, xo)
			var b := maxf(xi, xo)
			m.tile("roof_tile", Vector2(2.0, 2.0))
			m.face(Vector3(a, low, zf), Vector3(b, low, zf), Vector3(b, ry, zm), Vector3(a, ry, zm), roof, true)
			m.face(Vector3(b, low, zb), Vector3(a, low, zb), Vector3(a, ry, zm), Vector3(b, ry, zm), Areas.shade(roof, 0.9), true)
			m.tile("plaster", Vector2(2, 2))
			var lift := low + (ry - low) * 0.2 / (zf - zm) - 0.04
			# gables: the lane end, then the outer end
			for e: Array in [[s * WALL_IN, s], [s * WALL_OUT, -s]]:
				var gx: float = e[0]
				var way: float = e[1] * (z0 - zm)
				_gable(m, Vector3(gx, hb, zm + way), Vector3(gx, hb, zm - way), lift, Vector3(gx, ry - 0.04, zm), col)
			m.tile()
			m.beam(Vector3(a, ry, zm), Vector3(b, ry, zm), 0.2, Areas.shade(roof, 0.7))
		else:
			# ridge running back, gable to the street
			var zf := z0 + 0.5
			var zb := z1 - 0.15
			var xi := s * (WALL_IN - 0.75)
			var xo := s * (WALL_OUT + 0.3)
			var a := minf(xi, xo)
			var b := maxf(xi, xo)
			var xm := (a + b) * 0.5
			var ry := h + 2.7
			m.tile("roof_tile", Vector2(2.0, 2.0))
			m.face(Vector3(b, low, zf), Vector3(b, low, zb), Vector3(xm, ry, zb), Vector3(xm, ry, zf), roof, true)
			m.face(Vector3(a, low, zb), Vector3(a, low, zf), Vector3(xm, ry, zf), Vector3(xm, ry, zb), Areas.shade(roof, 0.9), true)
			m.tile("plaster", Vector2(2, 2))
			var wa := minf(s * WALL_IN, s * WALL_OUT)
			var wb := maxf(s * WALL_IN, s * WALL_OUT)
			var ya := low + (ry - low) * (wa - a) / (xm - a) - 0.04
			var yb := low + (ry - low) * (b - wb) / (b - xm) - 0.04
			# gables: the street end, then the back
			_gable2(m, Vector3(wa, hb, z0), Vector3(wb, hb, z0), ya, yb, Vector3(xm, ry - 0.04, z0), col)
			_gable2(m, Vector3(wb, hb, z1), Vector3(wa, hb, z1), yb, ya, Vector3(xm, ry - 0.04, z1), col)
			m.tile()
			m.beam(Vector3(xm, ry, zf), Vector3(xm, ry, zb), 0.2, Areas.shade(roof, 0.7))
	m.tile("plaster", Vector2(2, 2))
	m.box(Vector3(0, 1.6, END_Z), Vector3(26.0, 3.2, 0.3), LIME, Basis.IDENTITY, true)
	m.tile("roof_tile", Vector2(1, 1))
	m.box(Vector3(0, 3.28, END_Z), Vector3(26.0, 0.18, 0.5), ROOF)
	m.tile()


## A gable over the wall top p->q (left to right seen from outside).
static func _gable(m: MeshBuilder, p: Vector3, q: Vector3, y: float, apex: Vector3, col: Color) -> void:
	_gable2(m, p, q, y, y, apex, col)


## The same, the roof meeting the two corners at heights yp and yq.
static func _gable2(m: MeshBuilder, p: Vector3, q: Vector3, yp: float, yq: float, apex: Vector3, col: Color) -> void:
	var p1 := Vector3(p.x, yp, p.z)
	var q1 := Vector3(q.x, yq, q.z)
	m.face(p, q, q1, p1, col)
	m.face(p1, q1, apex, apex, col)


# ------------------------------------------------------------- wall pieces
# A wall is a frame: x along it (to the right seen from outside), y up,
# z out from it. `t` is that frame.

static func _p(t: Transform3D, a: float, y: float, out: float) -> Vector3:
	return t * Vector3(a, y, out)


static func _box(m: MeshBuilder, t: Transform3D, a: float, y: float, out: float, size: Vector3, col: Color) -> void:
	m.box(t * Vector3(a, y, out), size, col, t.basis)


static func _flat(m: MeshBuilder, t: Transform3D, a0: float, a1: float, y0: float, y1: float, out: float, col: Color, both := false) -> void:
	m.face(_p(t, a0, y0, out), _p(t, a1, y0, out), _p(t, a1, y1, out), _p(t, a0, y1, out), col, both)


## Window or door with a white frame, sill at y: shutters closed, or swung
## open with a warm room behind.
static func _window(f: Facade, t: Transform3D, a: float, y: float, w: float, h: float, paint: Color, open: bool) -> void:
	var det := f.detail
	_flat(det, t, a - w * 0.5 - 0.1, a + w * 0.5 + 0.1, y - 0.08, y + h + 0.1, 0.02, TRIM)
	if open:
		_flat(det, t, a - w * 0.5, a + w * 0.5, y, y + h, 0.035, INSIDE)
		_flat(det, t, a - w * 0.32, a + w * 0.32, y + h * 0.45, y + h * 0.88, 0.045, GLOW)
		det.tile("shutter", Vector2(0.6, 0.7))
		for s: float in [-1.0, 1.0]:
			var near := a + s * (w * 0.5 + 0.02)
			var tip := a + s * (w * 0.93 + 0.02)
			var l := minf(near, tip)
			var r := maxf(near, tip)
			var ol := 0.06 if l == near else 0.2
			var or_ := 0.2 if l == near else 0.06
			det.face(_p(t, l, y, ol), _p(t, r, y, or_), _p(t, r, y + h, or_), _p(t, l, y + h, ol), paint)
		det.tile()
	else:
		det.tile("shutter", Vector2(w * 0.5, 0.7))
		_flat(det, t, a - w * 0.5, a - 0.025, y, y + h, 0.04, paint)
		_flat(det, t, a + 0.025, a + w * 0.5, y, y + h, 0.04, paint)
		det.tile()
	_box(det, t, a, y + h + 0.16, 0.12, Vector3(w + 0.36, 0.07, 0.24), TRIM)


static func _door(f: Facade, t: Transform3D, a: float, paint: Color) -> void:
	_flat(f.detail, t, a - 0.66, a + 0.66, 0.2, 2.62, 0.02, TRIM)
	f.detail.tile("win_louvre", Vector2(0.55, 2.2))
	_flat(f.detail, t, a - 0.54, a + 0.54, 0.24, 2.48, 0.04, paint.lerp(Color.WHITE, 0.1))
	f.detail.tile()


## The carved white board hanging under a->b.
static func _fret(f: Facade, a: Vector3, b: Vector3, drop: float) -> void:
	var down := Vector3(0, drop, 0)
	f.cut.tile("eave", Vector2(0.7, drop))
	f.cut.face(a - down, b - down, b, a, TRIM, true)
	f.cut.tile()


## Timber balcony from a0 to a1 with its floor at y: white railing, carved
## board below, posts from the ground to the eave at `top`.
static func _balcony(f: Facade, t: Transform3D, a0: float, a1: float, y: float, top: float, posts: int) -> void:
	var det := f.detail
	_box(det, t, (a0 + a1) * 0.5, y - 0.07, DECK * 0.5, Vector3(a1 - a0, 0.14, DECK), TIMBER)
	_fret(f, _p(t, a0, y - 0.14, DECK + 0.005), _p(t, a1, y - 0.14, DECK + 0.005), 0.3)
	f.cut.tile("railing", Vector2(0.55, 0.9), Vector2(0, -0.1))
	_flat(f.cut, t, a0, a1, y, y + 0.88, DECK - 0.04, TRIM, true)
	f.cut.tile()
	_box(det, t, (a0 + a1) * 0.5, y + 0.92, DECK - 0.05, Vector3(a1 - a0, 0.09, 0.11), TRIM)
	for i in posts:
		var a := lerpf(a0 + 0.08, a1 - 0.08, float(i) / (posts - 1))
		_box(det, t, a, top * 0.5, DECK - 0.07, Vector3(0.12, top, 0.12), TIMBER)
		# carved brackets at the head of each post
		for s: float in [-1.0, 1.0]:
			if (i == 0 and s < 0.0) or (i == posts - 1 and s > 0.0):
				continue
			var z := DECK - 0.01
			var c := _p(t, a, top - 0.5, z)
			var u := _p(t, a + s * 0.42, top, z)
			var v := _p(t, a, top, z)
			det.face(c, u if s > 0.0 else v, v if s > 0.0 else u, c, TRIM)


# ------------------------------------------------------------------ houses

static func _house(f: Facade, i: int) -> void:
	var c: Array = HOUSES[i]
	var s: float = c[0]
	var z0: float = c[1]
	var z1: float = c[2]
	var col: Color = c[3]
	var paint: Color = c[4]
	var h: float = f.h + c[7]
	var fl := Facade.FLOOR_H
	var span := z0 - z1
	var half := span * 0.5
	var zm := (z0 + z1) * 0.5
	var n := Vector3(-s, 0, 0)
	var t := Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), Vector3(s * WALL_IN, 0, zm))
	var det := f.detail
	# corner boards and the stone step along the front
	for e: float in [-1.0, 1.0]:
		_box(det, t, e * (half - 0.08), h * 0.5 - 0.1, 0.03, Vector3(0.16, h - 0.2, 0.06), TRIM)
	det.tile("shahabad", Vector2(1.2, 1.2))
	_box(det, t, 0, 0.11, DECK * 0.5, Vector3(span, 0.22, DECK), STONE)
	det.tile()
	if c[6]:
		# outside stair to the landing, the balcony over the rest
		var top_a := -0.8
		_balcony(f, t, top_a, half - 0.05, fl, h - 0.3, 3)
		_stair(f, t, -half + 0.35, top_a, paint)
		_door(f, t, 1.1, paint)
		_window(f, t, 3.0, 1.0, 1.0, 1.3, paint, false)
		_window(f, t, -2.9, fl + 0.6, 0.9, 1.4, paint, false)
		_window(f, t, 0.5, fl + 0.1, 0.95, 2.0, paint, true)
		_window(f, t, 2.8, fl + 0.6, 0.95, 1.4, paint, false)
	else:
		_balcony(f, t, -half + 0.05, half - 0.05, fl, h - 0.3, 4)
		var door := -1.0 if i % 2 == 0 else 1.0
		_door(f, t, door * 2.7, paint)
		_window(f, t, 0.0, 1.0, 1.1, 1.35, paint, i % 3 == 0)
		_window(f, t, -door * 2.7, 1.0, 1.1, 1.35, paint, false)
		_window(f, t, -2.7, fl + 0.6, 0.95, 1.45, paint, false)
		_window(f, t, 0.0, fl + 0.1, 0.95, 2.0, paint, i != 0)
		_window(f, t, 2.7, fl + 0.6, 0.95, 1.45, paint, false)
	# eaves
	var low := h - 0.3
	if c[5]:
		var xg := s * (WALL_IN - 0.54)
		var apex := Vector3(xg, h + 2.45, zm)
		var l := _p(t, -half - 0.15, low, 0.54)
		var r := _p(t, half + 0.15, low, 0.54)
		_fret(f, l, apex, 0.34)
		_fret(f, apex, r, 0.34)
		det.beam(l, apex, 0.11, TRIM)
		det.beam(apex, r, 0.11, TRIM)
		det.beam(apex + Vector3(0, -0.2, 0), apex + Vector3(0, 0.5, 0), 0.09, TRIM)
		_window(f, t, 0.0, h + 0.3, 0.7, 0.8, paint, true)
	else:
		var a := _p(t, -half - 0.14, low, 0.74)
		var b := _p(t, half + 0.48, low, 0.74) if s > 0.0 else _p(t, half + 0.14, low, 0.74)
		if s < 0.0:
			a = _p(t, -half - 0.48, low, 0.74)
		_fret(f, a, b, 0.38)
		det.beam(a, b, 0.09, TRIM)
	if z0 > -2.0:
		_street_side(f, c)
	# pots on the step and the balcony
	var at := 0.9 if c[6] else -1.4
	_pot(f, _p(t, at, 0.22, 0.45), 0.55)
	_pot(f, _p(t, half - 0.55, 0.22, 0.45), 0.45)
	_pot(f, _p(t, half - 1.2 - (i % 3), fl, 0.45), 0.5)


## The front on the road: porch, balcony, three windows and a tiled gable.
static func _street_side(f: Facade, c: Array) -> void:
	var s: float = c[0]
	var z0: float = c[1]
	var col: Color = c[3]
	var paint: Color = c[4]
	var h: float = f.h + c[7]
	var fl := Facade.FLOOR_H
	var det := f.detail
	var half := (WALL_OUT - WALL_IN) * 0.5
	var t := Transform3D(Basis.IDENTITY, Vector3(s * (WALL_IN + half), 0, z0))
	for e: float in [-1.0, 1.0]:
		_box(det, t, e * (half - 0.09), h * 0.5 - 0.1, 0.03, Vector3(0.18, h - 0.2, 0.06), TRIM)
	_balcony(f, t, -half + 0.05, half - 0.05, fl, h - 0.05, 4)
	_door(f, t, 0.0, paint)
	for a: float in [-3.1, 3.1]:
		_window(f, t, a, 1.0, 1.25, 1.4, paint, false)
		_window(f, t, a, fl + 0.6, 1.1, 1.5, paint, false)
	_window(f, t, 0.0, fl + 0.1, 1.15, 2.05, paint, true)
	# tiled hood over the balcony, clear of the gable foot
	det.tile("roof_tile", Vector2(1.4, 1.4))
	det.face(_p(t, -half, h - 0.35, 0.82), _p(t, half, h - 0.35, 0.82), _p(t, half, h + 0.12, 0.02), _p(t, -half, h + 0.12, 0.02), ROOF, true)
	det.tile()
	_fret(f, _p(t, -half, h - 0.35, 0.825), _p(t, half, h - 0.35, 0.825), 0.34)
	_window(f, t, 0.0, h + 0.55, 0.9, 0.9, paint, true)
	# carved rakes on the gable
	var xa := s * (WALL_IN - 0.75)
	var xb := s * (WALL_OUT + 0.3)
	var l := Vector3(minf(xa, xb), h - 0.3, z0 + 0.5)
	var r := Vector3(maxf(xa, xb), h - 0.3, z0 + 0.5)
	var apex := Vector3((xa + xb) * 0.5, h + 2.68, z0 + 0.5)
	_fret(f, l, apex, 0.36)
	_fret(f, apex, r, 0.36)
	det.beam(l, apex, 0.13, TRIM)
	det.beam(apex, r, 0.13, TRIM)
	det.beam(apex + Vector3(0, -0.3, 0), apex + Vector3(0, 0.6, 0), 0.11, TRIM)


static func _stair(f: Facade, t: Transform3D, foot: float, top: float, paint: Color) -> void:
	var det := f.detail
	var fl := Facade.FLOOR_H
	var steps := 10
	var da := (top - foot) / steps
	for i in steps:
		var y := fl * (i + 1.0) / (steps + 1.0)
		_flat(det, t, minf(foot + i * da, foot + (i + 1) * da), maxf(foot + i * da, foot + (i + 1) * da), y - 0.09, y, DECK - 0.03, Areas.shade(TIMBER, 1.2))
		det.face(_p(t, foot + i * da, y, DECK - 0.03), _p(t, foot + (i + 1) * da, y, DECK - 0.03),
			_p(t, foot + (i + 1) * da, y, 0.05), _p(t, foot + i * da, y, 0.05), Areas.shade(TIMBER, 1.5))
	det.beam(_p(t, foot, 0.1, DECK - 0.05), _p(t, top, fl - 0.14, DECK - 0.05), 0.13, TIMBER)
	det.beam(_p(t, foot, 1.15, DECK - 0.03), _p(t, top, fl + 0.92, DECK - 0.03), 0.09, TRIM)
	for i in 4:
		var k := i / 3.0
		_box(det, t, lerpf(foot + 0.05, top, k), fl * k + 0.55, DECK - 0.03, Vector3(0.07, 1.1, 0.07), paint)


## A clay pot with a plant.
static func _pot(f: Facade, p: Vector3, size: float) -> void:
	f.detail.box(p + Vector3(0, 0.14, 0), Vector3(0.26, 0.28, 0.26), Color(0.78, 0.36, 0.20))
	_leaves(f, p + Vector3(0, 0.26 + size * 0.45, 0), size, Color.WHITE)


## Two crossed leaf cards centred at p.
static func _leaves(f: Facade, p: Vector3, size: float, tint: Color) -> void:
	f.cut.tile("leaves_%d" % (int(absf(p.x + p.z) * 3.0) % 2), Vector2.ONE, Vector2.ZERO, true)
	var h := size * 0.5
	var yaw := p.x * 1.7 + p.z
	for k in 2:
		var u := Vector3(cos(yaw + k * PI * 0.5), 0, sin(yaw + k * PI * 0.5)) * h
		var up := Vector3(0, h, 0)
		f.cut.face(p - u - up, p + u - up, p + u + up, p - u + up, tint, true)
	f.cut.tile()


# -------------------------------------------------------------------- lane

static func _lane(f: Facade) -> void:
	var det := f.detail
	det.tile("shahabad", Vector2(1.6, 1.6))
	det.quad(-1.55, -27.4, 1.55, 0.0, 0.03, STONE)
	det.tile("tiles_red", Vector2(1.0, 1.0))
	det.quad(-WALL_IN, -27.4, -1.55, 0.0, 0.03, EDGE)
	det.quad(1.55, -27.4, WALL_IN, 0.0, 0.03, EDGE)
	det.tile("paving", Vector2(2, 2))
	# strips before the two street porches, and the little yard at the back
	for s: float in [-1.0, 1.0]:
		var a := minf(s * WALL_IN, s * 13.0)
		var b := maxf(s * WALL_IN, s * 13.0)
		det.quad(a, -1.0, b, 0.0, 0.03, STONE)
	det.quad(-13.0, END_Z + 0.15, 13.0, -27.4, 0.03, Color(0.74, 0.62, 0.50))
	det.tile()
	# strings of paper lanterns, sagging across the lane
	var k := 0
	for z: float in [-0.45, -5.6, -12.4, -18.8, -24.6]:
		var y := 5.45 if z < -1.0 else 5.25
		var xe := 2.05
		var mid := Vector3(0, y - 0.45, z)
		for s: float in [-1.0, 1.0]:
			det.face(Vector3(s * xe, y, z), mid, mid + Vector3(0, 0.025, 0), Vector3(s * xe, y + 0.025, z), IRON, true)
		for j in 5:
			var x := -1.4 + 0.7 * j
			var ly := y - 0.45 * (1.0 - absf(x) / xe) - 0.24
			var col: Color = LANTERNS[k % LANTERNS.size()]
			det.box(Vector3(x, ly, z), Vector3(0.26, 0.32, 0.26), col, Basis(Vector3.UP, PI * 0.25), false, false)
			k += 1


## The end wall's creeper, the tree on its stone seat, and a bench.
static func _back(f: Facade) -> void:
	var det := f.detail
	var zw := END_Z + 0.17
	f.cut.tile("leaves_0", Vector2.ONE, Vector2.ZERO, true)
	# x, y, size, bougainvillea
	var clumps := [[0.2, 0.6, 1.1, 0], [0.5, 1.5, 1.3, 0], [0.1, 2.3, 1.5, 0], [0.9, 2.9, 1.8, 0], [2.0, 3.1, 1.6, 0], [-0.7, 3.1, 1.4, 0], [3.0, 2.8, 1.2, 0], [1.5, 3.25, 1.2, 1], [-0.2, 3.3, 0.9, 1], [2.7, 3.15, 0.9, 1], [0.7, 2.3, 0.8, 1]]
	for i in clumps.size():
		var c: Array = clumps[i]
		var x: float = c[0]
		var y: float = c[1]
		var r: float = c[2] * 0.5
		var z := zw + 0.012 * i + (0.16 if c[3] == 1 else 0.0)
		var tint := Color(2.2, 0.35, 1.1) if c[3] == 1 else Color(0.9, 1.0, 0.85)
		f.cut.face(Vector3(x - r, y - r, z), Vector3(x + r, y - r, z), Vector3(x + r, y + r, z), Vector3(x - r, y + r, z), tint)
	f.cut.tile()
	# the tree
	var p := Vector3(-1.45, 0, -28.55)
	det.tile("shahabad", Vector2(1, 1))
	det.box(p + Vector3(0, 0.22, 0), Vector3(1.3, 0.44, 1.3), LIME)
	det.tile("bark", Vector2(0.6, 1.2))
	det.box(p + Vector3(0, 1.8, 0), Vector3(0.26, 2.8, 0.26), Color(0.62, 0.46, 0.32))
	det.tile()
	for l: Array in [[0.0, 3.9, 0.0, 2.4], [-0.9, 3.4, 0.3, 1.6], [0.9, 3.5, -0.2, 1.7], [0.2, 4.8, 0.1, 1.6]]:
		_leaves(f, p + Vector3(l[0], l[1], l[2]), l[3], Color.WHITE)
	# bench against the end wall
	var t := Transform3D(Basis.IDENTITY, Vector3(1.6, 0, END_Z + 0.5))
	_box(det, t, 0, 0.45, 0.15, Vector3(1.5, 0.08, 0.45), Color(0.18, 0.55, 0.55))
	_box(det, t, 0, 0.82, -0.08, Vector3(1.5, 0.3, 0.06), Color(0.18, 0.55, 0.55))
	for s: float in [-1.0, 1.0]:
		_box(det, t, s * 0.65, 0.3, 0.15, Vector3(0.09, 0.56, 0.4), TIMBER)
	_pot(f, Vector3(2.55, 0.0, -28.9), 0.8)


## A bicycle leaning by a porch, and lamps hanging from the balconies.
static func _things(f: Facade) -> void:
	var det := f.detail
	var x := -1.9
	var z := -6.6
	var red := Color(0.80, 0.12, 0.10)
	for dz: float in [-0.55, 0.55]:
		var hub := Vector3(x, 0.37, z + dz)
		for i in 8:
			var a := TAU * i / 8.0
			var b := TAU * (i + 1) / 8.0
			var u := Vector3(0, sin(a), cos(a))
			var v := Vector3(0, sin(b), cos(b))
			det.face(hub + u * 0.28, hub + u * 0.35, hub + v * 0.35, hub + v * 0.28, IRON, true)
	var back := Vector3(x, 0.37, z - 0.55)
	var front := Vector3(x, 0.37, z + 0.55)
	var crank := Vector3(x, 0.33, z - 0.05)
	var seat := Vector3(x, 0.85, z - 0.22)
	var head := Vector3(x, 0.85, z + 0.38)
	for seg: Array in [[back, crank], [back, seat], [crank, seat], [seat, head], [crank, head], [front, head + Vector3(0, 0.18, -0.05)]]:
		det.beam(seg[0], seg[1], 0.045, red)
	det.box(seat + Vector3(0, 0.05, 0), Vector3(0.1, 0.06, 0.26), IRON)
	det.box(head + Vector3(0, 0.19, -0.05), Vector3(0.45, 0.04, 0.04), IRON)
	for p: Vector3 in [Vector3(1.75, 2.55, -3.6), Vector3(-1.75, 2.55, -15.5), Vector3(1.75, 2.55, -22.0)]:
		det.box(p + Vector3(0, 0.27, 0), Vector3(0.025, 0.3, 0.025), IRON)
		det.box(p, Vector3(0.22, 0.26, 0.22), GLOW * 1.2, Basis.IDENTITY, false, false)
		det.box(p + Vector3(0, 0.16, 0), Vector3(0.32, 0.07, 0.32), IRON)
