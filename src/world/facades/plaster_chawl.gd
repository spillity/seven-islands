extends RefCounted
## The painted chawl of the reel lane, for ordinary streets: a yellow lime
## plaster block with a deep dirty parapet, a column per bay of either sunk
## balconies (iron, washing, a dark doorway) or charcoal-framed windows, two
## drain pipes, shops under a sooty fascia, and on one in three a rounded
## front corner with curved balconies. After chawl() in
## tools/art/reel/build_lane.py.
##
## The outline is one closed loop on the ground, running left to right as
## seen from outside, so walls, parapet and ledges all follow the corner.

const PAR := 1.4            ## parapet above the roof
const REC := 0.95           ## balcony recess
const OUT := 0.65           ## balcony slab in front of the wall
const SHOP_H := 2.3
const R := 2.4              ## corner radius
const SEG := 6              ## pieces of the corner
const CHAR := Color(0.20, 0.18, 0.17)
const IRON := Color(0.11, 0.10, 0.10)
const CONC := Color(0.56, 0.50, 0.42)
const GRIME := Color(0.27, 0.22, 0.17)
const DARK := Color(0.10, 0.10, 0.11)

enum { BALCONY, WINDOWS, SHADED, SHUTTERED }


static func build(f: Facade) -> void:
	var s := _plan(f)
	var fh := Facade.FLOOR_H
	var cols := _columns(f, s.n)
	_front(f, s, cols)
	_corner(f, s)
	_rear(f, s)
	_parapet(f, s)
	_ledges(f, s)
	_ground(f, s)
	_pipes(f, s)
	_roof(f, s)


## At most 60 triangles: the same outline, a window tile on the straight
## front, the dark lines under the parapet and over the shops.
static func far(f: Facade) -> void:
	var s := _plan(f, 2)
	var fh := Facade.FLOOR_H
	var m := f.shell
	var pts: PackedVector2Array = s.pts
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		if i == s.front:
			m.tile("bay_plain", Vector2(s.bw, fh))
		else:
			m.tile("plaster", Vector2(2, 2))
		_q(m, _v(a, 0.0), _v(b, 0.0), _v(b, f.h), _v(a, f.h), _shade(s.wall, 0.82), s.wall)
		m.tile()
		_q(m, _v(a, f.h), _v(b, f.h), _v(b, f.h + PAR), _v(a, f.h + PAR), _dirt(s.wall, 0.5), _dirt(s.wall, 0.25))
	for i in range(s.lo, s.hi):
		for band: Array in [[f.h - 0.14, f.h + 0.14, 0.3, _dirt(s.wall, 0.75)], [SHOP_H, fh + 0.1, 0.12, CHAR]]:
			var a := _off(s, i, band[2], band[0])
			var b := _off(s, i + 1, band[2], band[0])
			var up := Vector3(0, band[1] - band[0], 0)
			m.face(a, b, b + up, a + up, band[3])
	_cap(m, s, f.h + PAR - 0.02, _shade(CONC, 0.7))


# ------------------------------------------------------------------- shape

static func _plan(f: Facade, seg := SEG) -> Dictionary:
	var hs := hash(f.bd.seed_v + 41)
	var hw := f.w * 0.5
	var corner := 0      # -1 left, 1 right
	if hs % 3 == 0 and f.w >= 8.0 and f.d >= 5.0:
		corner = 1 if (hs >> 5) & 1 else -1
	var r := minf(R, minf(f.d * 0.45, f.w * 0.25))
	var x0 := -hw + (r if corner < 0 else 0.0)
	var x1 := hw - (r if corner > 0 else 0.0)
	var pts := PackedVector2Array()
	var lo := 0          # the run of points along the street: corner and front
	var front := 0
	var arc_at := -1
	if corner < 0:
		arc_at = 0
		for i in seg + 1:
			var a := PI - PI * 0.5 * i / seg
			pts.append(Vector2(x0 + cos(a) * r, -r + sin(a) * r))
		front = pts.size() - 1
		pts.append(Vector2(x1, 0))
	else:
		pts.append(Vector2(x0, 0))
		pts.append(Vector2(x1, 0))
		if corner > 0:
			arc_at = 1
			for i in range(1, seg + 1):
				var a := PI * 0.5 - PI * 0.5 * i / seg
				pts.append(Vector2(x1 + cos(a) * r, -r + sin(a) * r))
	var hi := pts.size() - 1
	pts.append(Vector2(hw, -f.d))
	pts.append(Vector2(-hw, -f.d))
	# outward mitre at every point
	var ns := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var e0 := (pts[i] - pts[(i + n - 1) % n]).normalized()
		var e1 := (pts[(i + 1) % n] - pts[i]).normalized()
		var n0 := Vector2(-e0.y, e0.x)
		var n1 := Vector2(-e1.y, e1.x)
		ns.append((n0 + n1) / maxf(1.0 + n0.dot(n1), 0.2))
	var bays := maxi(1, roundi((x1 - x0) / 3.0))
	return {"wall": _wall_colour(f), "corner": corner, "r": r, "seg": seg, "x0": x0, "x1": x1, "pts": pts, "ns": ns,
		"lo": lo, "hi": hi, "front": front, "arc_at": arc_at, "n": bays, "bw": (x1 - x0) / bays}


## The area's colour when it is already a yellow or a cream or was repainted,
## else an ochre.
static func _wall_colour(f: Facade) -> Color:
	var c := f.wall
	var g := c.g / maxf(c.r, 0.01)
	# (and keeps a repaint of any other light colour, see Facade.make)
	if (c.r > 0.72 and g > 0.73 and g < 0.99 and c.g - c.b > 0.09) or (hash(f.bd.seed_v + 61) % 5 < 2 and c.v > 0.7):
		return c
	var t := float(hash(f.bd.seed_v + 43) & 0xFF) / 255.0
	return Color(0.86, 0.66, 0.38).lerp(Color(0.93, 0.79, 0.54), t)


static func _columns(f: Facade, n: int) -> Array[int]:
	var cols: Array[int] = []
	for i in n:
		var k := hash(f.bd.seed_v * 31 + i * 7 + 5) % 100
		cols.append(BALCONY if k < 46 else (WINDOWS if k < 62 else (SHADED if k < 84 else SHUTTERED)))
	if n >= 2 and not cols.has(BALCONY):
		cols[hash(f.bd.seed_v + 47) % n] = BALCONY
	if n >= 3 and cols.count(BALCONY) == n:
		cols[hash(f.bd.seed_v + 49) % n] = SHADED
	return cols


# ------------------------------------------------------------------- walls

static func _front(f: Facade, s: Dictionary, cols: Array[int]) -> void:
	var fh := Facade.FLOOR_H
	var wall: Color = s.wall
	_wall(f, s, Vector2(s.x0, 0), Vector2(s.x1, 0), 0.0, minf(fh, f.h))
	for fl in range(1, f.floors):
		var y := fl * fh
		for i in int(s.n):
			var xa: float = s.x0 + i * s.bw
			var xb: float = xa + s.bw
			var cx := (xa + xb) * 0.5
			if cols[i] == BALCONY:
				var o0 := xa + 0.3
				var o1 := xb - 0.3
				var top := y + fh - 0.34
				_wall(f, s, Vector2(xa, 0), Vector2(o0, 0), y, y + fh)
				_wall(f, s, Vector2(o1, 0), Vector2(xb, 0), y, y + fh)
				_wall(f, s, Vector2(o0, 0), Vector2(o1, 0), y, y + 0.12)
				_wall(f, s, Vector2(o0, 0), Vector2(o1, 0), top, y + fh)
				_balcony(f, s, o0, o1, y, top, fl)
			else:
				_wall(f, s, Vector2(xa, 0), Vector2(xb, 0), y, y + fh)
				_window_cell(f, s, cols[i], cx, y, fl == f.floors - 1)
	# dirty runs from the parapet band
	for i in int(s.n):
		for k in 3:
			var x: float = s.x0 + (i + f.rng.randf_range(0.08, 0.92)) * s.bw
			var l := f.rng.randf_range(0.2, 0.34) if cols[i] == BALCONY else f.rng.randf_range(0.3, 1.3)
			_drip(f, s, x, f.h - 0.14, f.rng.randf_range(0.1, 0.42), l)


static func _window_cell(f: Facade, s: Dictionary, kind: int, cx: float, y: float, top_floor: bool) -> void:
	var det := f.detail
	var sill := y + 0.95
	if kind == SHUTTERED:
		var xf := Transform3D(Basis.IDENTITY, Vector3(cx, sill, 0))
		_window(f, xf, 1.15, 1.45, false)
		for side: float in [-1.0, 1.0]:
			# leaves folded back against the wall
			det.tile("shutter", Vector2(0.9, 0.7))
			det.box(Vector3(cx + side * 0.89, sill + 0.73, 0.05), Vector3(0.46, 1.5, 0.07), Color(0.34, 0.31, 0.29))
			det.tile()
		_drip(f, s, cx + f.rng.randf_range(-0.4, 0.4), sill - 0.12, 0.5, f.rng.randf_range(0.25, 0.7))
	else:
		for side: float in [-1.0, 1.0]:
			var x: float = cx + side * s.bw * 0.23
			_window(f, Transform3D(Basis.IDENTITY, Vector3(x, sill, 0)), 0.82, 1.4, kind == SHADED)
			if f.rng.randf() < 0.7:
				_drip(f, s, x + f.rng.randf_range(-0.3, 0.3), sill - 0.12, f.rng.randf_range(0.12, 0.35), f.rng.randf_range(0.25, 0.75))
	if f.rng.randf() < 0.2:
		var x: float = cx + (0.23 * s.bw if f.rng.randf() < 0.5 else -0.23 * s.bw)
		f.ac(x, y + 0.55)
		for side: float in [-1.0, 1.0]:
			det.beam(Vector3(x + side * 0.3, y + 0.28, 0.5), Vector3(x + side * 0.3, y + 0.02, 0.0), 0.05, IRON)
		_drip(f, s, x + 0.2, y + 0.28, 0.14, 0.6)


## A charcoal window in the frame `xf` (x along the wall, y up from the sill,
## z out). The glass is in shell so it still reads past detail range.
static func _window(f: Facade, xf: Transform3D, ww: float, hh: float, shade: bool, plain := false) -> void:
	var det := f.detail
	var b := xf.basis
	_local(det, xf, -ww * 0.5 - 0.09, ww * 0.5 + 0.09, -0.07, hh + 0.07, 0.05, CHAR)
	var glass := DARK.lerp(Color(0.20, 0.24, 0.28), f.rng.randf() * 0.7)
	_local(f.shell, xf, -ww * 0.5, ww * 0.5, 0.02, hh - 0.02, 0.078, glass)
	if f.rng.randf() < 0.3:
		var cloth: Color = [Color(0.45, 0.20, 0.17), Color(0.62, 0.55, 0.42), Color(0.24, 0.30, 0.33)][f.rng.randi() % 3]
		_local(det, xf, -ww * 0.5, 0.0, hh * f.rng.randf_range(0.1, 0.55), hh - 0.02, 0.082, cloth)
	# mullion, transom and a bar; `plain` is for the walls few people see
	_local(det, xf, -0.035, 0.035, 0.02, hh - 0.02, 0.09, CHAR)
	if plain:
		_local(det, xf, -ww * 0.5 - 0.14, ww * 0.5 + 0.14, -0.15, -0.04, 0.06, _shade(CONC, 0.8))
		return
	_local(det, xf, -ww * 0.5, ww * 0.5, hh * 0.68, hh * 0.68 + 0.06, 0.092, CHAR)
	for k: float in [0.34]:
		_local(det, xf, -ww * 0.5, ww * 0.5, hh * k, hh * k + 0.025, 0.094, IRON)
	det.box(xf * Vector3(0, -0.08, 0.11), Vector3(ww + 0.32, 0.11, 0.22), _shade(CONC, 0.8), b)
	if shade:
		_sunshade(f, xf, ww + 0.45, hh + 0.14)


## Sloping concrete chajja over a window.
static func _sunshade(f: Facade, xf: Transform3D, width: float, y: float) -> void:
	var m := f.detail
	var x := width * 0.5
	var o := 0.66
	var a := xf * Vector3(-x, y, o)
	var b := xf * Vector3(x, y, o)
	var c := xf * Vector3(x, y + 0.46, 0.0)
	var d := xf * Vector3(-x, y + 0.46, 0.0)
	var a0 := xf * Vector3(-x, y - 0.14, o)
	var b0 := xf * Vector3(x, y - 0.14, o)
	var c0 := xf * Vector3(x, y + 0.14, 0.0)
	var d0 := xf * Vector3(-x, y + 0.14, 0.0)
	m.tile("plaster", Vector2(1.2, 1.2))
	_q(m, a, b, c, d, _shade(CONC, 0.8), _shade(GRIME, 1.1))
	_q(m, a0, b0, b, a, _shade(CONC, 1.18), _shade(CONC, 1.18))
	_q(m, d0, c0, b0, a0, _shade(GRIME, 0.9), _shade(GRIME, 0.9))
	_q(m, b0, c0, c, b, _shade(CONC, 0.7), _shade(CONC, 0.7))
	_q(m, d0, a0, a, d, _shade(CONC, 0.7), _shade(CONC, 0.7))
	m.tile()


static func _balcony(f: Facade, s: Dictionary, o0: float, o1: float, y: float, top: float, fl: int) -> void:
	var m := f.shell
	var det := f.detail
	var wall: Color = s.wall
	var zb := -REC
	var cx := (o0 + o1) * 0.5
	var ow := o1 - o0
	m.tile("plaster", Vector2(2, 2))
	_q(m, Vector3(o0, y, zb), Vector3(o1, y, zb), Vector3(o1, top, zb), Vector3(o0, top, zb), _shade(wall, 0.58), _shade(wall, 0.32))
	_q(m, Vector3(o0, y, 0), Vector3(o0, y, zb), Vector3(o0, top, zb), Vector3(o0, top, 0), _shade(wall, 0.66), _shade(wall, 0.45))
	_q(m, Vector3(o1, y, zb), Vector3(o1, y, 0), Vector3(o1, top, 0), Vector3(o1, top, zb), _shade(wall, 0.66), _shade(wall, 0.45))
	_q(m, Vector3(o0, top, zb), Vector3(o1, top, zb), Vector3(o1, top, 0), Vector3(o0, top, 0), _shade(GRIME, 0.8), _shade(GRIME, 0.8))
	m.tile()
	# doorway and a window at the back
	var side := 1.0 if f.rng.randf() < 0.5 else -1.0
	var dx := cx + side * ow * 0.2
	_local(m, Transform3D(Basis.IDENTITY, Vector3(dx, y, zb)), -0.55, 0.55, 0.12, 2.3, 0.02, CHAR)
	_local(m, Transform3D(Basis.IDENTITY, Vector3(dx, y, zb)), -0.45, 0.45, 0.12, 2.2, 0.035, Color(0.055, 0.05, 0.055))
	_window(f, Transform3D(Basis.IDENTITY, Vector3(cx - side * ow * 0.23, y + 1.0, zb)), 0.7, 1.15, false)
	# slab, dirty edge below it, and a thin canopy
	det.tile("plaster", Vector2(1.5, 1.5))
	det.box(Vector3(cx, y + 0.03, (OUT + zb) * 0.5), Vector3(ow + 0.3, 0.18, OUT - zb), CONC)
	det.box(Vector3(cx, y - 0.13, (OUT - 0.04) * 0.5), Vector3(ow + 0.22, 0.14, OUT - 0.04), _shade(GRIME, 1.15), Basis.IDENTITY, false, false)
	det.box(Vector3(cx, top + 0.06, 0.27), Vector3(ow + 0.3, 0.11, 0.62), _shade(CONC, 0.72), Basis.IDENTITY, false, false)
	det.tile()
	for k in 2:
		_drip(f, s, cx + f.rng.randf_range(-0.45, 0.45) * ow, y - 0.2, f.rng.randf_range(0.15, 0.45), f.rng.randf_range(0.14, 0.34))
	var xa := o0 - 0.08
	var xb := o1 + 0.08
	var z := OUT - 0.05
	var path := PackedVector3Array([Vector3(xa, y + 0.12, 0), Vector3(xa, y + 0.12, z), Vector3(xb, y + 0.12, z), Vector3(xb, y + 0.12, 0)])
	_railing(f.cut, path)
	if f.rng.randf() < 0.65:
		_washing(f, o0, o1, y + 2.3, -0.12)
	f.spots.append({"k": "balcony", "x": cx, "y": y + 0.12, "w": ow, "z": 0.25, "f": fl, "rail": OUT})


## A line tied to the jambs with a few limp cloths in faded house colours.
static func _washing(f: Facade, o0: float, o1: float, y: float, z: float) -> void:
	var det := f.detail
	det.beam(Vector3(o0, y, z), Vector3(o1, y, z), 0.02, IRON)
	var x := o0 + f.rng.randf_range(0.08, 0.35)
	var cols := [Color(0.82, 0.76, 0.68), Color(0.82, 0.76, 0.68), Color(0.78, 0.66, 0.50), Color(0.66, 0.30, 0.24), Color(0.72, 0.50, 0.24), Color(0.46, 0.48, 0.56)]
	det.tile("cloth", Vector2(0.8, 0.8))
	while x < o1 - 0.45:
		var cw := minf(f.rng.randf_range(0.3, 0.6), o1 - 0.08 - x)
		var ch := f.rng.randf_range(0.5, 1.0)
		var c: Color = cols[f.rng.randi() % cols.size()]
		var sway := f.rng.randf_range(-0.05, 0.05)
		_q(det, Vector3(x + sway, y - ch, z + 0.05), Vector3(x + cw + sway, y - ch * 0.93, z + 0.03), Vector3(x + cw, y, z), Vector3(x, y, z), _shade(c, 0.8), c)
		x += cw + f.rng.randf_range(0.02, 0.22)
	det.tile()


## Wrought iron along a path: top, middle and foot rails, uprights, and
## crosses in the middle band. `m` is the cutout builder, seen from both sides.
static func _railing(m: MeshBuilder, path: PackedVector3Array) -> void:
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var len := a.distance_to(b)
		var dir := (b - a) / len
		for r: Vector2 in [Vector2(0.98, 0.075), Vector2(0.68, 0.035), Vector2(0.05, 0.04)]:
			var y0 := Vector3(0, r.x, 0)
			var y1 := Vector3(0, r.x + r.y, 0)
			m.face(a + y0, b + y0, b + y1, a + y1, IRON)
		var k := maxi(1, roundi(len / 0.19))
		for j in k + 1:
			var p := a + dir * (len * j / k)
			var e := dir * 0.016
			m.face(p - e, p + e, p + e + Vector3(0, 1.0, 0), p - e + Vector3(0, 1.0, 0), IRON)
		var c := maxi(1, roundi(len / 0.5))
		for j in c:
			var p := a + dir * (len * j / c)
			var q := a + dir * (len * (j + 1) / c)
			for d: Vector2 in [Vector2(0.3, 0.68), Vector2(0.68, 0.3)]:
				var u := Vector3(0, 0.025, 0)
				var p0 := p + Vector3(0, d.x, 0)
				var q0 := q + Vector3(0, d.y, 0)
				m.face(p0, q0, q0 + u, p0 + u, IRON)


## The rounded corner: a window or two on the curve and a balcony round it on
## every floor.
static func _corner(f: Facade, s: Dictionary) -> void:
	var at: int = s.arc_at
	if at < 0:
		return
	var fh := Facade.FLOOR_H
	var pts: PackedVector2Array = s.pts
	for i in range(at, at + SEG):
		_wall(f, s, pts[i], pts[i + 1], 0.0, f.h)
	var r: float = s.r
	var c := Vector2(s.x0 if s.corner < 0 else s.x1, -r)
	var mid := PI * 0.75 if s.corner < 0 else PI * 0.25
	for fl in range(1, f.floors):
		var y := fl * fh
		for k: float in [-1.0, 1.0]:
			var a := mid + k * 0.36
			var p := c + Vector2(cos(a), sin(a)) * (r + 0.01)
			var xf := Transform3D(Basis(Vector3.UP, PI * 0.5 - a), Vector3(p.x, y + 0.12, p.y))
			_window(f, xf, 0.72, 2.05, false)
		_ring(f.detail, s, at, at + SEG, y - 0.06, y + 0.12, OUT, CONC, true)
		_ring(f.detail, s, at, at + SEG, y - 0.2, y - 0.06, OUT - 0.05, _shade(GRIME, 1.15), true)
		var path := PackedVector3Array()
		path.append(_off(s, at, -0.02, y + 0.12))
		for i in range(at, at + SEG + 1):
			path.append(_off(s, i, OUT - 0.07, y + 0.12))
		path.append(_off(s, at + SEG, -0.02, y + 0.12))
		_railing(f.cut, path)
	for i in range(at, at + SEG, 2):
		_streak(f.detail, pts[i].lerp(pts[i + 1], 0.5), pts[i + 1] - pts[i], f.h - 0.14, f.rng.randf_range(0.15, 0.3), f.rng.randf_range(0.25, 0.9), s.wall)


## Sides and back: plain plaster with a few small windows.
static func _rear(f: Facade, s: Dictionary) -> void:
	var fh := Facade.FLOOR_H
	var pts: PackedVector2Array = s.pts
	for i in range(s.hi, pts.size()):
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		_wall(f, s, a, b, 0.0, f.h)
		var len := a.distance_to(b)
		var dir := (b - a) / len
		var basis := Basis(Vector3(dir.x, 0, dir.y), Vector3.UP, Vector3(-dir.y, 0, dir.x))
		var n := maxi(1, int(len / 3.8))
		for k in n:
			var p := a + dir * (len * (k + 0.5) / n)
			var ledge := hash(f.bd.seed_v + i * 13 + k) % 3 == 0
			for fl in range(1, f.floors):
				_window(f, Transform3D(basis, Vector3(p.x, fl * fh + 1.2, p.y)), 0.7, 0.95, false, not ledge)
		# a side wall with no neighbour stands in full view of the street
		if (i == s.hi and f.bd.open_right) or (i == pts.size() - 1 and f.bd.open_left):
			_dress_blank(f, s, a, dir, len, basis, n)
		for k in maxi(2, int(len / 4.0)):
			var p := a + dir * f.rng.randf_range(0.4, maxf(0.5, len - 0.4))
			_streak(f.detail, p, dir, f.h - 0.14, f.rng.randf_range(0.2, 0.6), f.rng.randf_range(0.5, 2.6), s.wall)


## What breaks up a bare side wall at street level: a floor ledge, barred
## windows and a back door, a drain pipe and a hand-painted advert. Picks by
## hash, so the building's `rng` stays in step.
static func _dress_blank(f: Facade, s: Dictionary, a: Vector2, dir: Vector2, len: float, basis: Basis, n: int) -> void:
	if len < 3.0:
		return
	var det := f.detail
	var fh := Facade.FLOOR_H
	var out := Vector2(-dir.y, dir.x)
	var pick := hash(f.bd.seed_v * 11 + int(out.x * 3.0))
	var mid := a + dir * len * 0.5
	det.tile("plaster", Vector2(2, 2))
	det.box(_v(mid + out * 0.06, fh), Vector3(len - 0.1, 0.14, 0.12), _dirt(s.wall, 0.45), basis)
	for k in n:
		var p := a + dir * (len * (k + 0.5) / n)
		var what := (pick >> (k * 2)) % 4
		if what == 0:
			det.tile("win_louvre", Vector2.ONE, Vector2.ZERO, true, true)
			det.box(_v(p + out * 0.03, 1.2), Vector3(1.0, 2.1, 0.06), Areas.shade(f.wood, 1.7), basis)
		else:
			det.tile("win_%d" % (6 + what % 2), Vector2.ONE, Vector2.ZERO, true, true)
			det.box(_v(p + out * 0.03, 1.65), Vector3(1.05, 1.1, 0.06), Facade.SASH, basis)
	det.tile()
	det.box(_v(a + dir * (0.45 if pick & 1 else len - 0.45) + out * 0.08, f.h * 0.5), Vector3(0.12, f.h, 0.12), IRON, basis)
	# painted straight on the lime and faded by the sun
	var aw := minf(len - 1.4, 3.2)          # any wider and it hangs down over the windows
	var board: int = (pick >> 7) % SignTiles.COUNT
	f.boards.tile_rect(SignTiles.RECTS[board], Vector2.ONE, Vector2.ZERO, true, true)
	f.boards.box(_v(mid + out * 0.012, fh - 0.12 - aw * 0.125), Vector3(aw, aw * 0.25, 0.024), Color(0.86, 0.78, 0.70), basis)
	f.boards.tile()


## The closed parapet: dirtiest just over the band and along the coping.
static func _parapet(f: Facade, s: Dictionary) -> void:
	var m := f.shell
	var pts: PackedVector2Array = s.pts
	var ns: PackedVector2Array = s.ns
	var wall: Color = s.wall
	var y0 := f.h
	var y1 := f.h + PAR
	m.tile("plaster", Vector2(2, 2))
	for i in pts.size():
		var j := (i + 1) % pts.size()
		var a := pts[i]
		var b := pts[j]
		_q(m, _v(a, y0), _v(b, y0), _v(b, y0 + 0.75), _v(a, y0 + 0.75), _dirt(wall, 0.82), _dirt(wall, 0.15))
		_q(m, _v(a, y0 + 0.75), _v(b, y0 + 0.75), _v(b, y1), _v(a, y1), _dirt(wall, 0.15), _dirt(wall, 0.65))
		var ia := a - ns[i] * 0.24
		var ib := b - ns[j] * 0.24
		_q(m, _v(ib, y0), _v(ia, y0), _v(ia, y1), _v(ib, y1), _dirt(wall, 0.4), _dirt(wall, 0.3))
		_q(m, _v(a, y1), _v(b, y1), _v(ib, y1), _v(ia, y1), _shade(CONC, 0.8), _shade(CONC, 0.8))
	m.tile()
	_ring(m, s, 0, pts.size(), y1 - 0.02, y1 + 0.09, 0.07, _shade(CONC, 0.75), false)
	_cap(m, s, y0 + 0.02, _shade(CONC, 0.7))
	# runs down from the coping
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var len := a.distance_to(b)
		var k := int(len / 1.3) + (1 if f.rng.randf() < len / 1.3 - int(len / 1.3) else 0)
		for j in k:
			var p := a.lerp(b, f.rng.randf_range(0.1, 0.9))
			_streak(f.detail, p, b - a, y1 - 0.02, minf(len * 0.18, f.rng.randf_range(0.1, 0.5)), f.rng.randf_range(0.35, 1.2), _dirt(wall, 0.2))


## The deep band under the parapet and the thin ones at the floor lines.
static func _ledges(f: Facade, s: Dictionary) -> void:
	var n: int = s.pts.size()
	_ring(f.shell, s, 0, n, f.h - 0.14, f.h + 0.14, 0.32, _dirt(s.wall, 0.72), false)
	for fl in range(2, f.floors):
		var y := fl * Facade.FLOOR_H
		_ring(f.detail, s, s.lo, s.hi, y - 0.09, y + 0.01, 0.08, _dirt(s.wall, 0.35), true)


# ------------------------------------------------------------ ground floor

static func _ground(f: Facade, s: Dictionary) -> void:
	var fh := Facade.FLOOR_H
	var det := f.detail
	var list: Array = f.ar.trades
	_ring(f.shell, s, s.lo, s.hi, SHOP_H, fh + 0.1, 0.12, Color(0.16, 0.135, 0.12), true)
	var pick := f.rng.randi() % SignTiles.COUNT
	for i in int(s.n):
		var cx: float = s.x0 + (i + 0.5) * s.bw
		var open := f.rng.randf() < 0.6
		var t := f.trade_at(cx)
		if open:
			t = list[hash(f.bd.lane) % list.size()] if f.rng.randf() < 0.45 else list[f.rng.randi() % list.size()]
			f.fronts.tile_rect(ShopTiles.RECTS[t], Vector2.ONE, Vector2.ZERO, true, true)
			f.fronts.box(Vector3(cx, SHOP_H * 0.5, 0.03), Vector3(s.bw - 0.3, SHOP_H, 0.08), Color(0.82, 0.78, 0.74))
		else:
			det.tile("shutter", Vector2.ONE, Vector2.ZERO, true, true, "black")
			det.box(Vector3(cx, SHOP_H * 0.5, 0.03), Vector3(s.bw - 0.3, SHOP_H, 0.08), Color(0.46, 0.40, 0.37))
			det.tile()
		var own: Array = SignTiles.BY_TRADE[t]
		var idx: int = own[(pick + i) % own.size()]
		f.spots.append({"k": "shop", "x": cx, "w": s.bw, "open": open, "t": t, "sign": idx})
		# worn board on the fascia, at its own 4:1 shape
		var width: float = s.bw - 0.2
		var sh := clampf(width / 4.0, 0.5, 0.64)
		f.boards.tile_rect(SignTiles.RECTS[idx], Vector2.ONE, Vector2.ZERO, true, true)
		f.boards.box(Vector3(cx, SHOP_H + 0.05 + sh * 0.5, 0.15), Vector3(width, sh, 0.08), Color(0.78, 0.70, 0.66))
		f.boards.tile()
	det.tile("plaster", Vector2(1, 2))
	for i in int(s.n) + 1:
		var x := clampf(s.x0 + i * s.bw, s.x0 + 0.13, s.x1 - 0.13)
		det.box(Vector3(x, SHOP_H * 0.5, 0.08), Vector3(0.26, SHOP_H, 0.16), _dirt(s.wall, 0.55), Basis.IDENTITY, true)
	det.tile()
	# shutters round the corner
	var at: int = s.arc_at
	if at >= 0:
		var pts: PackedVector2Array = s.pts
		var ns: PackedVector2Array = s.ns
		det.tile("shutter", Vector2(1.3, SHOP_H))
		for i in range(at, at + SEG):
			var a := pts[i] + ns[i] * 0.03
			var b := pts[i + 1] + ns[i + 1] * 0.03
			_q(det, _v(a, 0.0), _v(b, 0.0), _v(b, SHOP_H), _v(a, SHOP_H), Color(0.40, 0.35, 0.33), Color(0.60, 0.52, 0.48))
		det.tile()


## Two charcoal drain pipes from the footpath into the parapet band.
static func _pipes(f: Facade, s: Dictionary) -> void:
	var det := f.detail
	var n: int = s.n
	var a := 1 if n >= 3 else 0
	var b := n - 1 if n >= 3 else n
	for i: int in [a, b]:
		var x := clampf(s.x0 + i * s.bw, s.x0 + 0.16, s.x1 - 0.16)
		var turn := Basis(Vector3.UP, PI * 0.25)
		det.box(Vector3(x, (f.h - 0.1) * 0.5, 0.27), Vector3(0.11, f.h - 0.1, 0.11), IRON, turn)
		var y := 0.9
		while y < f.h - 0.5:
			det.box(Vector3(x, y, 0.17), Vector3(0.19, 0.11, 0.34), _shade(IRON, 0.85), Basis.IDENTITY, false, false)
			y += 2.6
		_drip(f, s, x + 0.12, f.h - 0.14, 0.2, f.rng.randf_range(0.7, 1.5))


static func _roof(f: Facade, s: Dictionary) -> void:
	var m := f.shell
	var x := f.rng.randf_range(-f.w * 0.2, f.w * 0.2)
	if f.rng.randf() < 0.6:
		m.tile("plaster", Vector2(2, 2))
		m.box(Vector3(x, f.h + 1.3, -f.d * 0.65), Vector3(2.4, 2.6, 2.6), _dirt(s.wall, 0.2))
		m.box(Vector3(x, f.h + 2.66, -f.d * 0.65), Vector3(2.7, 0.12, 2.9), _shade(CONC, 0.7))
		m.tile()
		f.spots.append({"k": "roof_room", "x": x, "z": -f.d * 0.65})
	if f.chance("tank"):
		StreetLife._tank(m, Vector3(clampf(-x + (2.2 if x <= 0.0 else -2.2), 1.0 - f.w * 0.5, f.w * 0.5 - 1.0), f.h, -f.d * 0.4), f.rng.randf_range(0.5, 0.75))
	# aerial
	var mx := f.rng.randf_range(-f.w * 0.3, f.w * 0.3)
	f.detail.box(Vector3(mx, f.h + 2.1, -0.9), Vector3(0.07, 4.2, 0.07), IRON)
	f.detail.box(Vector3(mx, f.h + 4.15, -0.9), Vector3(0.16, 0.2, 0.16), IRON)
	f.spots.append({"k": "roof", "h": f.h, "w": f.w * 0.8, "d": f.d, "wall": s.wall})


# ----------------------------------------------------------------- helpers

static func _shade(c: Color, k: float) -> Color:
	return Areas.shade(c, k)


static func _dirt(wall: Color, amount: float) -> Color:
	return wall.lerp(GRIME, amount)


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _off(s: Dictionary, i: int, out: float, y: float) -> Vector3:
	var p: Vector2 = s.pts[i % s.pts.size()] + s.ns[i % s.pts.size()] * out
	return Vector3(p.x, y, p.y)


## A face with its own colour for the a-b edge and the c-d edge.
static func _q(m: MeshBuilder, a: Vector3, b: Vector3, c: Vector3, d: Vector3, low: Color, high: Color) -> void:
	m.face(a, b, c, d, low)
	var n := m.colors.size()
	m.colors[n - 2] = Color(high.r, high.g, high.b)
	m.colors[n - 1] = Color(high.r, high.g, high.b)


## A flat rectangle in a window's frame, facing out.
static func _local(m: MeshBuilder, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color) -> void:
	m.face(xf * Vector3(x0, y0, z), xf * Vector3(x1, y0, z), xf * Vector3(x1, y1, z), xf * Vector3(x0, y1, z), col)


## Plaster from a to b, y0 to y1, in shell: rain-splashed at the foot, dirt
## gathering under the parapet band.
static func _wall(f: Facade, s: Dictionary, a: Vector2, b: Vector2, y0: float, y1: float) -> void:
	var m := f.shell
	var cuts := PackedFloat32Array([y0])
	for c: float in [1.6, f.h - 1.0]:
		if c > y0 + 0.05 and c < y1 - 0.05:
			cuts.append(c)
	cuts.append(y1)
	m.tile("plaster", Vector2(2, 2))
	for i in cuts.size() - 1:
		_q(m, _v(a, cuts[i]), _v(b, cuts[i]), _v(b, cuts[i + 1]), _v(a, cuts[i + 1]), _tone(f, s, cuts[i]), _tone(f, s, cuts[i + 1]))
	m.tile()


static func _tone(f: Facade, s: Dictionary, y: float) -> Color:
	var k := clampf((y - (f.h - 1.0)) / 1.0, 0.0, 1.0) * 0.45
	k = maxf(k, clampf(1.0 - y / 1.6, 0.0, 1.0) * 0.35)
	return _dirt(s.wall, k)


## A run of dirt down the front wall from y.
static func _drip(f: Facade, s: Dictionary, x: float, y: float, width: float, length: float) -> void:
	var hw := width * 0.5
	x = clampf(x, s.x0 + hw, s.x1 - hw)
	_streak(f.detail, Vector2(x, 0), Vector2.RIGHT, y, width, length, s.wall)


## Dirt just off a wall running along `dir`: dark at the top, narrowing to
## nothing much `length` below.
static func _streak(m: MeshBuilder, p: Vector2, dir: Vector2, y: float, width: float, length: float, wall: Color) -> void:
	var d := dir.normalized()
	var o := Vector2(-d.y, d.x) * 0.008
	var a := p + o - d * width * 0.5
	var b := p + o + d * width * 0.5
	var t := p + o + d * width * 0.08
	m.tile("plaster", Vector2(1, 2))
	_q(m, _v(t - d * width * 0.07, y - length), _v(t + d * width * 0.07, y - length), _v(b, y), _v(a, y), wall.lerp(GRIME, 0.2), wall.lerp(GRIME, 0.6))
	m.tile()


## A ledge standing `out` from the wall along points i0..i1 of the outline:
## front, top and underside, and both ends when `caps`.
static func _ring(m: MeshBuilder, s: Dictionary, i0: int, i1: int, y0: float, y1: float, out: float, col: Color, caps: bool) -> void:
	m.tile("plaster", Vector2(2, 2))
	for i in range(i0, i1):
		var a := _off(s, i, out, y0)
		var b := _off(s, i + 1, out, y0)
		var up := Vector3(0, y1 - y0, 0)
		m.face(a, b, b + up, a + up, col)
		var ia := _off(s, i, -0.01, y0)
		var ib := _off(s, i + 1, -0.01, y0)
		m.face(a + up, b + up, ib + up, ia + up, _shade(col, 1.05))
		m.face(ia, ib, b, a, _shade(col, 0.65))
	if caps:
		var up := Vector3(0, y1 - y0, 0)
		var a := _off(s, i0, -0.01, y0)
		var b := _off(s, i0, out, y0)
		m.face(a, b, b + up, a + up, _shade(col, 0.85))
		a = _off(s, i1, out, y0)
		b = _off(s, i1, -0.01, y0)
		m.face(a, b, b + up, a + up, _shade(col, 0.85))
	m.tile()


## The flat roof inside the outline.
static func _cap(m: MeshBuilder, s: Dictionary, y: float, col: Color) -> void:
	var pts: PackedVector2Array = s.pts
	m.tile("plaster", Vector2(2, 2))
	for i in range(1, pts.size() - 1, 2):
		var a := _v(pts[0], y)
		var b := _v(pts[i], y)
		var c := _v(pts[i + 1], y)
		var d := _v(pts[mini(i + 2, pts.size() - 1)], y)
		m.face(a, b, c, d, col)
	m.tile()
