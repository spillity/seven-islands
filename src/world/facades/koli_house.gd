extends RefCounted
## A small tight-packed house of Worli's old fishing village: ground and one or
## two floors in bright hand-painted two-tone, a flat parapet or a tin or tile
## pitched roof, often an outside stair, a blue tarp on bamboo, nets and fish
## hung out to dry, crates, baskets and floats by the door.

## wall, dark bottom band, window and door frames, shutters
const PAINTS := [
	[Color(0.16, 0.55, 0.82), Color(0.07, 0.22, 0.45), Color(0.98, 0.84, 0.25), Color(0.96, 0.95, 0.90)],  # sea blue
	[Color(0.97, 0.78, 0.16), Color(0.72, 0.36, 0.08), Color(0.12, 0.42, 0.72), Color(0.25, 0.68, 0.55)],  # sun yellow
	[Color(0.56, 0.86, 0.66), Color(0.16, 0.47, 0.36), Color(0.80, 0.25, 0.22), Color(0.95, 0.93, 0.82)],  # mint
	[Color(0.95, 0.45, 0.36), Color(0.56, 0.15, 0.15), Color(0.96, 0.95, 0.88), Color(0.20, 0.68, 0.70)],  # coral
	[Color(0.14, 0.72, 0.70), Color(0.04, 0.34, 0.40), Color(0.97, 0.95, 0.88), Color(0.95, 0.42, 0.30)],  # turquoise
]
const TINS := [Color(0.30, 0.52, 0.80), Color(0.62, 0.32, 0.18), Color(0.62, 0.66, 0.70)]
const TILE_RED := Color(0.80, 0.32, 0.20)
const CONCRETE := Color(0.70, 0.67, 0.62)
const STEEL := Color(0.22, 0.24, 0.26)
const DARK := Color(0.13, 0.09, 0.08)
const TARP := Color(0.14, 0.38, 0.85)
const BAMBOO := Color(0.66, 0.52, 0.28)
const NETS := [Color(0.30, 0.85, 0.55), Color(0.28, 0.62, 0.98)]
const FLOATS := [Color(0.98, 0.45, 0.08), Color(0.92, 0.14, 0.12), Color(0.98, 0.86, 0.12), Color(0.95, 0.95, 0.92)]
const PLASTIC := [Color(0.12, 0.40, 0.85), Color(0.88, 0.18, 0.14), Color(0.10, 0.62, 0.38), Color(0.96, 0.68, 0.08)]
const FISH := Color(0.86, 0.90, 0.95)
const BAND_H := 1.0
const PARAPET := 0.8


static func _mix(seed_v: int, n: int, count: int) -> int:
	return posmod(hash(Vector2i(seed_v, n)), count)


static func _pick(f: Facade, n: int, count: int) -> int:
	return _mix(f.bd.seed_v, n, count)


static func _has_stair(seed_v: int, floors: int) -> bool:
	return floors > 1 and _mix(seed_v, 3, 100) < 55


## Side of the stair (and of the main window); the door is on the other.
static func _side(seed_v: int) -> float:
	return 1.0 if _mix(seed_v, 4, 2) == 0 else -1.0


## 0 flat, 1 tin, 2 tile
static func _roof_kind(f: Facade) -> int:
	return _pick(f, 5, 3)


static func build(f: Facade) -> void:
	_shape(f)
	var p: Array = PAINTS[_pick(f, 1, PAINTS.size())]
	var s := _side(f.bd.seed_v)
	var stair := _has_stair(f.bd.seed_v, f.floors)
	_ground(f, p, s, stair)
	var bal := _upper(f, p, s, stair)
	_drying(f, p, s, bal)
	_things(f, s, stair)


static func far(f: Facade) -> void:
	_shape(f)


static func solids(bd: BlockGenerator.Building) -> Array:
	var h := bd.floors * BlockGenerator.FLOOR_H
	var out := [[Vector3(0, h * 0.5, -bd.depth * 0.5), Vector3(bd.width, h, bd.depth)]]
	if _has_stair(bd.seed_v, bd.floors):
		out.append([Vector3(_side(bd.seed_v) * (bd.width * 0.5 - 1.6), 1.5, 0.44), Vector3(3.2, 3.0, 0.88)])
	return out


# ------------------------------------------------------------------ outline

static func _shape(f: Facade) -> void:
	var m := f.shell
	var p: Array = PAINTS[_pick(f, 1, PAINTS.size())]
	var col: Color = p[0]
	var hw := f.w * 0.5
	var h := f.h
	m.tile("plaster", Vector2(2, 2))
	m.box(Vector3(0, h * 0.5, -f.d * 0.5), Vector3(f.w - 0.04, h, f.d), col, Basis.IDENTITY, true)
	# the darker painted band
	m.box(Vector3(0, BAND_H * 0.5, -f.d * 0.5 + 0.015), Vector3(f.w, BAND_H, f.d + 0.03), p[1])
	var kind := _roof_kind(f)
	if kind == 0:
		var y := h + PARAPET * 0.5
		m.box(Vector3(0, y, -0.1), Vector3(f.w, PARAPET, 0.2), col)
		m.box(Vector3(0, y, -f.d + 0.1), Vector3(f.w, PARAPET, 0.2), col)
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(s * (hw - 0.1), y, -f.d * 0.5), Vector3(0.2, PARAPET, f.d - 0.4), col)
		m.box(Vector3(0, h + PARAPET + 0.05, -0.1), Vector3(f.w, 0.1, 0.26), p[2])
		m.tile()
		return
	var tile := "metal" if kind == 1 else "roof_tile"
	var size := Vector2(1.1, 2.0) if kind == 1 else Vector2(2.0, 2.0)
	var roof: Color = TINS[_pick(f, 6, TINS.size())] if kind == 1 else TILE_RED
	var edge: Color = Areas.shade(roof, 0.65)
	if _pick(f, 7, 2) == 0:
		# gable to the street
		var ry := h + hw * 0.5
		var zf := 0.4
		var zb := -f.d - 0.15
		m.tile(tile, size)
		m.face(Vector3(hw, h, zf), Vector3(hw, h, zb), Vector3(0, ry, zb), Vector3(0, ry, zf), roof, true)
		m.face(Vector3(-hw, h, zb), Vector3(-hw, h, zf), Vector3(0, ry, zf), Vector3(0, ry, zb), Areas.shade(roof, 0.9), true)
		m.tile("plaster", Vector2(2, 2))
		m.face(Vector3(-hw + 0.02, h, 0), Vector3(hw - 0.02, h, 0), Vector3(0, ry - 0.04, 0), Vector3(0, ry - 0.04, 0), col)
		m.face(Vector3(hw - 0.02, h, -f.d), Vector3(-hw + 0.02, h, -f.d), Vector3(0, ry - 0.04, -f.d), Vector3(0, ry - 0.04, -f.d), col)
		m.tile()
		for s: float in [-1.0, 1.0]:
			m.beam(Vector3(s * (hw - 0.07), h, zf), Vector3(0, ry, zf), 0.12, p[2])
		m.beam(Vector3(0, ry, zf), Vector3(0, ry, zb), 0.16, edge)
	else:
		# ridge along the street
		var zf := 0.45
		var zb := -f.d - 0.15
		var zm := (zf + zb) * 0.5
		var low := h - 0.12
		var ry := low + (zf - zm) * 0.4
		m.tile(tile, size)
		m.face(Vector3(-hw, low, zf), Vector3(hw, low, zf), Vector3(hw, ry, zm), Vector3(-hw, ry, zm), roof, true)
		m.face(Vector3(hw, low, zb), Vector3(-hw, low, zb), Vector3(-hw, ry, zm), Vector3(hw, ry, zm), Areas.shade(roof, 0.9), true)
		m.tile("plaster", Vector2(2, 2))
		for s: float in [-1.0, 1.0]:
			var x := s * (hw - 0.02)
			m.face(Vector3(x, h, zm + s * (zm * -1.0)), Vector3(x, h, zm - s * (zm * -1.0)), Vector3(x, ry - 0.06, zm), Vector3(x, ry - 0.06, zm), col)
		m.tile()
		m.beam(Vector3(-hw, ry, zm), Vector3(hw, ry, zm), 0.16, edge)
		m.beam(Vector3(-hw, low, zf), Vector3(hw, low, zf), 0.09, p[2])


# ------------------------------------------------------------------- front

## A flat painted patch facing the street (2 triangles).
static func _flat(f: Facade, x: float, y: float, width: float, height: float, z: float, col: Color) -> void:
	var hw := width * 0.5
	f.detail.face(Vector3(x - hw, y, z), Vector3(x + hw, y, z), Vector3(x + hw, y + height, z), Vector3(x - hw, y + height, z), col)


## A framed window with painted louvred shutters, sill at y.
static func _window(f: Facade, x: float, y: float, width: float, height: float, p: Array, shade: bool) -> void:
	var m := f.detail
	_flat(f, x, y - 0.09, width + 0.18, height + 0.18, 0.04, p[2])
	f.window("win_louvre", x, y, width, height, p[3], 0.03)
	if shade:
		m.box(Vector3(x, y + height + 0.17, 0.2), Vector3(width + 0.4, 0.07, 0.4), p[1])


## An open door with a curtain half drawn across it, bottom at y.
static func _door(f: Facade, x: float, y: float, width: float, p: Array, way: float) -> void:
	var m := f.detail
	var top := y + 2.05
	_flat(f, x, y, width + 0.2, 2.12, 0.04, p[2])
	_flat(f, x, y, width, 2.05, 0.05, DARK)
	m.box(Vector3(x, top + 0.07, 0.06), Vector3(width + 0.3, 0.12, 0.12), p[2])
	# the curtain hangs from one side, its hem lifted
	var cloth: Color = PLASTIC[f.rng.randi() % PLASTIC.size()].lerp(p[3], 0.35)
	var a := x - way * width * 0.5
	var b := a + way * width * f.rng.randf_range(0.6, 0.75)
	var q := [Vector3(a, y + 0.2, 0.07), Vector3(b, y + f.rng.randf_range(0.5, 0.75), 0.07), Vector3(b, top - 0.05, 0.07), Vector3(a, top - 0.05, 0.07)]
	m.tile("plaid", Vector2(0.45, 0.45))
	if way > 0.0:
		m.face(q[0], q[1], q[2], q[3], cloth)
	else:
		m.face(q[1], q[0], q[3], q[2], cloth)
	m.tile()


static func _ground(f: Facade, p: Array, s: float, stair: bool) -> void:
	var m := f.detail
	var dx := -s * (f.w * 0.5 - 1.05)
	m.tile("plaster", Vector2(2, 2))
	m.box(Vector3(dx, 0.11, 0.25), Vector3(1.4, 0.22, 0.45), CONCRETE)
	m.tile()
	_door(f, dx, 0.22, 0.95, p, -s)
	if not stair:
		_window(f, s * (f.w * 0.5 - 1.25), 1.15, minf(f.w * 0.2, 1.3), 1.15, p, _pick(f, 8, 2) == 0)
	elif f.w >= 6.8:
		_window(f, dx + s * 1.65, 1.15, 0.85, 1.1, p, false)
	# blue plastic sheet on bamboo poles over the door
	if _pick(f, 9, 100) < 60:
		var tw := minf(f.w - 3.3, 3.0)
		var x0 := -s * (f.w * 0.5 - 0.05)
		var x1 := x0 + s * tw
		var a := minf(x0, x1)
		var b := maxf(x0, x1)
		m.tile("tarp", Vector2(0.9, 1.4))
		m.face(Vector3(a, 2.3, 1.45), Vector3(b, 2.36, 1.45), Vector3(b, 2.72, 0.06), Vector3(a, 2.72, 0.06), TARP, true)
		m.tile()
		m.beam(Vector3(a + 0.08, 0, 1.42), Vector3(a + 0.1, 2.32, 1.42), 0.07, BAMBOO)
		m.beam(Vector3(b - 0.08, 0, 1.42), Vector3(b - 0.1, 2.34, 1.42), 0.07, BAMBOO)
	if stair:
		_stair(f, p, s)


## Steep outside stair along the front, up to a landing at the first floor.
static func _stair(f: Facade, p: Array, s: float) -> void:
	var m := f.detail
	var steel := _pick(f, 10, 2) == 0
	var rail: Color = STEEL if steel else p[1]
	var fh := Facade.FLOOR_H
	var foot := s * (f.w * 0.5 - 3.2)
	var top := s * (f.w * 0.5 - 0.95)
	var run := (top - foot) / 8.0
	for i in 8:
		var y := fh * (i + 1) / 9.0
		var th := 0.06 if steel else 0.42
		m.box(Vector3(foot + run * (i + 0.5), y - th * 0.5, 0.43), Vector3(absf(run) + 0.02, th, 0.76), STEEL if steel else CONCRETE, Basis.IDENTITY, false, true)
	if steel:
		for z: float in [0.08, 0.78]:
			m.beam(Vector3(foot, 0.05, z), Vector3(top, fh - 0.2, z), 0.09, STEEL)
	# landing and its post
	var lx := s * (f.w * 0.5 - 0.5)
	m.box(Vector3(lx, fh - 0.08, 0.44), Vector3(0.94, 0.16, 0.86), CONCRETE)
	var end := s * (f.w * 0.5 - 0.08)
	m.beam(Vector3(end, 0, 0.82), Vector3(end, fh + 0.95, 0.82), 0.08, rail)
	m.beam(Vector3(foot, 0.95, 0.82), Vector3(top, fh + 0.95, 0.82), 0.06, rail)
	m.beam(Vector3(top, fh + 0.95, 0.82), Vector3(end, fh + 0.95, 0.82), 0.06, rail)
	m.beam(Vector3(top, fh - 0.1, 0.82), Vector3(top, fh + 0.95, 0.82), 0.06, rail)
	_door(f, lx, fh, 0.66, p, s)


## Upper floors. Returns the balcony as (x, width, front z), or zero.
static func _upper(f: Facade, p: Array, s: float, stair: bool) -> Vector3:
	if f.floors < 2:
		return Vector3.ZERO
	var fh := Facade.FLOOR_H
	var bw := minf(f.w - 3.5 if stair else f.w * 0.55, 3.4)
	var bx := -s * (f.w * 0.5 - bw * 0.5 - 0.08)
	var solid := _pick(f, 11, 2) == 0
	f.balcony(bx, fh - 0.07, bw, 0.62, "" if solid else "railing", p[2] if solid else p[1], 1)
	_door(f, bx - s * (bw * 0.5 - 0.6), fh + 0.07, 0.75, p, -s)
	if bw > 2.4:
		_window(f, bx + s * (bw * 0.5 - 0.6), fh + 1.0, 0.8, 1.1, p, false)
	if not stair:
		_window(f, s * (f.w * 0.5 - 1.15), fh + 1.0, minf(f.w * 0.19, 1.2), 1.2, p, true)
	elif f.w > 7.5:
		_window(f, s * (f.w * 0.5 - 2.2), fh + 1.0, 1.0, 1.15, p, true)
	for i in range(2, f.floors):
		for k: float in [-1.0, 1.0]:
			_window(f, k * f.w * 0.24, i * fh + 0.9, minf(f.w * 0.17, 1.2), 1.2, p, k == s)
	# painted line at the first floor
	_flat(f, bx + s * (f.w - 0.16) * 0.5, fh - 0.06, f.w - 0.16 - bw, 0.12, 0.04, p[2])
	return Vector3(bx, bw, 0.62)


# ----------------------------------------------------------------- the catch

## A fishing net draped from (x0..x1, y1) down to y0, with floats on its head rope.
static func _net(f: Facade, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	var col: Color = NETS[_pick(f, 12, NETS.size())]
	f.cut.tile("rail_deco", Vector2(0.42, 0.3))
	f.cut.face(Vector3(x0 + 0.3, y0 + 0.25, z + 0.05), Vector3(x1 - 0.1, y0, z + 0.05), Vector3(x1, y1, z), Vector3(x0, y1, z), col, true)
	f.cut.tile()
	f.detail.beam(Vector3(x0, y1, z + 0.02), Vector3(x1, y1, z + 0.02), 0.04, Areas.shade(col, 0.6))
	var n := 3
	for i in n:
		var x := lerpf(x0 + 0.15, x1 - 0.15, float(i) / (n - 1))
		var c: Color = FLOATS[(i + _pick(f, 13, FLOATS.size())) % FLOATS.size()]
		f.detail.box(Vector3(x, y1 - 0.1 - 0.12 * (i % 2), z + 0.1), Vector3(0.18, 0.2, 0.14), c, Basis(Vector3.BACK, PI * 0.25))


## Small silver fish strung on a line.
static func _fish(f: Facade, x0: float, x1: float, y: float, z: float) -> void:
	var m := f.detail
	m.beam(Vector3(x0, y, z), Vector3(x1, y, z), 0.025, Palette.WIRE)
	var n := mini(int((x1 - x0) / 0.24), 7)
	for i in n:
		var x := x0 + (i + 0.5) * (x1 - x0) / n
		var l := f.rng.randf_range(0.28, 0.42)
		m.face(Vector3(x, y - l, z), Vector3(x + 0.08, y - l * 0.6, z), Vector3(x, y, z), Vector3(x - 0.08, y - l * 0.6, z), FISH, true)


static func _drying(f: Facade, p: Array, s: float, bal: Vector3) -> void:
	var h := f.h
	var hw := f.w * 0.5
	var kind := _roof_kind(f)
	var span := f.w * 0.42
	var x0 := s * (hw - 0.2)
	var x1 := x0 - s * span
	var a := minf(x0, x1)
	var b := maxf(x0, x1)
	if kind == 0:
		_net(f, a, b, h - 0.55, h + PARAPET + 0.11, 0.06)
		# drying rack on the roof
		var r0 := -x0
		var r1 := r0 + s * span
		for x: float in [r0, r1]:
			f.detail.beam(Vector3(x, h, -0.45), Vector3(x, h + 1.75, -0.45), 0.07, BAMBOO)
		_fish(f, minf(r0, r1), maxf(r0, r1), h + 1.72, -0.45)
		f.spots.append({"k": "roof", "h": h, "w": f.w, "d": f.d, "wall": p[0]})
		return
	if bal != Vector3.ZERO:
		# net over the balcony rail, fish under the eave
		var nw := bal.y * 0.6
		var nx := bal.x - bal.y * 0.5 + 0.1 if s > 0.0 else bal.x + bal.y * 0.5 - 0.1 - nw
		_net(f, nx, nx + nw, Facade.FLOOR_H - 0.45, Facade.FLOOR_H + 0.98, bal.z + 0.03)
	else:
		_net(f, a, b, h - 1.5, h - 0.3, 0.12)
	var c0 := -s * (hw - 0.25) if bal == Vector3.ZERO else s * (hw - 0.25)
	var c1 := c0 + (s if bal == Vector3.ZERO else -s) * minf(span, 2.4)
	_fish(f, minf(c0, c1), maxf(c0, c1), h - 0.2, 0.3)


## Crates, baskets, floats, a water drum and plants by the walls.
static func _things(f: Facade, s: float, stair: bool) -> void:
	var m := f.detail
	var hw := f.w * 0.5
	var x := s * (hw - 0.45)
	var first := _pick(f, 14, 3)
	for k in 2:
		match (first + k) % 3:
			0:  # stacked plastic crates
				var n := f.rng.randi_range(2, 3)
				for i in n:
					var c: Color = PLASTIC[(i + _pick(f, 15, 4)) % PLASTIC.size()]
					var at := Vector3(x + f.rng.randf_range(-0.04, 0.04), 0.15 + i * 0.31, 0.36)
					m.box(at, Vector3(0.62, 0.3, 0.46), c)
					m.box(at + Vector3(0, 0.02, 0.235), Vector3(0.46, 0.1, 0.01), Areas.shade(c, 0.45))
			1:  # round baskets
				StreetLife._cyl(m, Vector3(x, 0, 0.42), 0.33, 0.36, BAMBOO, 6, Basis.IDENTITY, true)
				StreetLife._cyl(m, Vector3(x + 0.05, 0.36, 0.42), 0.27, 0.24, Areas.shade(BAMBOO, 0.8), 6, Basis.IDENTITY, true)
			2:  # water drum
				StreetLife._cyl(m, Vector3(x, 0, 0.4), 0.3, 0.85, PLASTIC[0], 6, Basis.IDENTITY, true)
				StreetLife._cyl(m, Vector3(x, 0.85, 0.4), 0.2, 0.07, DARK, 6, Basis.IDENTITY, true)
		x -= s * 0.72
	# a bunch of buoys hung by the door
	var bx := -s * (hw - 0.3)
	for i in 3:
		var c: Color = FLOATS[(i + _pick(f, 16, 3)) % FLOATS.size()]
		m.box(Vector3(bx + (i % 2) * 0.1, 1.95 - i * 0.24, 0.15), Vector3(0.22, 0.24, 0.2), c, Basis(Vector3.BACK, PI * 0.25))
	if not stair or f.w > 6.5:
		StreetLife._pot(m, f.cut, Vector3(-s * (hw - 2.0), 0, 0.3), f.rng, f.rng.randf_range(0.9, 1.2))
