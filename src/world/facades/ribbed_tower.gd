extends RefCounted
## A 1970s round concrete tower, a one-off: white-grey ribs all round with dark
## window strips between them, a wider ring on top and a mast. Beside it a low
## round hall of dark glass, a ring of thin columns and a smooth white half
## dome, joined by a flat canopy, in a walled garden with palms.

const Props := preload("res://src/world/area_props.gd")

const CONCRETE := Color(0.82, 0.82, 0.79)   ## own colours
const RIB := Color(0.93, 0.93, 0.89)
const DOME := Color(0.97, 0.97, 0.95)
const GLASS := Color(0.27, 0.34, 0.42)
const DARK := Color(0.16, 0.18, 0.21)
const STONE := Color(0.66, 0.62, 0.55)
const IRON := Color(0.20, 0.21, 0.23)

const SIDES := 22
const R := 11.0            ## to the face of the ribs
const R_WIN := 10.3        ## the window strips
const CROWN_R := 12.1
const LOBBY := 4.2
const HALL_R := 7.3        ## the dome
const HALL_Y := 4.6        ## its foot
const HALL_MIN_W := 36.0      ## a narrower plot has the tower alone
const GATE_X := 3.0        ## middle of the gate
const GATE_HW := 2.2


static func build(f: Facade) -> void:
	_shape(f, true)
	_lobby(f)
	if f.w >= HALL_MIN_W:
		_hall(f)
		_canopy(f)
	_garden(f)


static func far(f: Facade) -> void:
	_shape(f, false)


static func solids(bd: BlockGenerator.Building) -> Array:
	var t := _tower_at(bd.width, bd.depth)
	var c := _hall_at(bd.width, bd.depth)
	var h := bd.floors * BlockGenerator.FLOOR_H
	var out := []
	for size: Vector2 in [Vector2(2.0, 0.9), Vector2(0.9, 2.0), Vector2(1.55, 1.55)]:
		out.append([t + Vector3(0, h * 0.5, 0), Vector3(R * size.x, h, R * size.y)])
	for size: Vector2 in ([Vector2(2.0, 0.9), Vector2(0.9, 2.0), Vector2(1.55, 1.55)] if bd.width >= HALL_MIN_W else []):
		out.append([c + Vector3(0, 3.0, 0), Vector3(HALL_R * size.x, 6.0, HALL_R * size.y)])
	if bd.yard >= 1.2:
		var hw := bd.width * 0.5
		for seg: Vector2 in [Vector2(-hw, GATE_X - GATE_HW), Vector2(GATE_X + GATE_HW, hw)]:
			out.append([Vector3((seg.x + seg.y) * 0.5, 0.9, bd.yard - 0.15), Vector3(seg.y - seg.x, 1.8, 0.3)])
	return out


static func _tower_at(w: float, d: float) -> Vector3:
	return Vector3(-w * 0.5 + CROWN_R + 0.4, 0, -minf(d * 0.5, d - CROWN_R))


static func _hall_at(w: float, d: float) -> Vector3:
	return Vector3(w * 0.5 - HALL_R - 1.2, 0, -minf(d * 0.4, d - HALL_R - 1.0))


static func _at(c: Vector3, r: float, a: float, y: float) -> Vector3:
	return c + Vector3(cos(a) * r, y, sin(a) * r)


## A band of `n` faces from radius r0 at y0 to r1 at y1, seen from outside.
static func _band(m: MeshBuilder, c: Vector3, n: int, r0: float, y0: float, r1: float, y1: float, col: Color, tile := "", tile_h := 1.0) -> void:
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		if tile != "":
			m.tile(tile, Vector2(r0 * TAU / n, tile_h))
		var k := 0.9 + 0.1 * maxf(0.0, sin((a + b) * 0.5))
		m.face(_at(c, r0, b, y0), _at(c, r0, a, y0), _at(c, r1, a, y1), _at(c, r1, b, y1), Areas.shade(col, k))
	m.tile()


## A flat ring at y between two radii, facing up, or down.
static func _ring(m: MeshBuilder, c: Vector3, n: int, r_out: float, r_in: float, y: float, col: Color, down := false) -> void:
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var p := _at(c, r_out, a, y)
		var q := _at(c, r_out, b, y)
		var pi := _at(c, r_in, a, y) if r_in > 0.0 else c + Vector3(0, y, 0)
		var qi := _at(c, r_in, b, y) if r_in > 0.0 else pi
		if down:
			m.face(p, q, qi, pi, col)
		else:
			m.face(q, p, pi, qi, col)


# ------------------------------------------------------------------ outline

static func _shape(f: Facade, near: bool) -> void:
	_tower(f, near)
	if f.w >= HALL_MIN_W:
		_dome(f, near)


static func _tower(f: Facade, near: bool) -> void:
	var m := f.shell
	var c := _tower_at(f.w, f.d)
	var h := maxf(f.h, 24.0)
	# one tiled face of windows per side, floor lines and all
	_band(m, c, SIDES, R_WIN, LOBBY if near else 0.0, R_WIN, h, GLASS, "curtain", Facade.FLOOR_H)
	if near:
		_band(m, c, SIDES, R_WIN, 0.0, R_WIN, LOBBY, DARK)
	# the ribs, down to the ground
	m.tile("plaster", Vector2(2, 2))
	for i in SIDES:
		var a := TAU * i / SIDES
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.42
		var p := c + out * R - side
		var q := c + out * R + side
		var pi := c + out * (R_WIN - 0.15) - side
		var qi := c + out * (R_WIN - 0.15) + side
		var up := Vector3(0, h, 0)
		m.face(q, p, p + up, q + up, RIB)
		m.face(p, pi, pi + up, p + up, Areas.shade(RIB, 0.84))
		m.face(qi, q, q + up, qi + up, Areas.shade(RIB, 0.84))
	# crown: a wider ring with a dark slot round it
	m.tile("plaster", Vector2(2, 2))
	_ring(m, c, SIDES, CROWN_R, R_WIN, h, Areas.shade(CONCRETE, 0.7), true)
	if near:
		_band(m, c, SIDES, CROWN_R, h, CROWN_R, h + 1.0, CONCRETE)
		_band(m, c, SIDES, CROWN_R - 0.5, h + 1.0, CROWN_R - 0.5, h + 1.9, DARK)
		_band(m, c, SIDES, CROWN_R, h + 1.9, CROWN_R, h + 3.2, RIB)
		_ring(m, c, SIDES, CROWN_R, CROWN_R - 0.5, h + 1.0, CONCRETE)
		_ring(m, c, SIDES, CROWN_R, CROWN_R - 0.5, h + 1.9, CONCRETE, true)
	else:
		_band(m, c, SIDES, CROWN_R, h, CROWN_R, h + 3.2, CONCRETE)
	_ring(m, c, SIDES, CROWN_R, 0.0, h + 3.2, STONE)
	# lift room and mast
	var top := h + 3.2
	m.box(c + Vector3(0, top + 1.2, 0), Vector3(6.0, 2.4, 5.0), CONCRETE)
	m.box(c + Vector3(0, top + 8.4, 0), Vector3(0.45, 12.0, 0.45), IRON)
	m.box(c + Vector3(0, top + 10.5, 0), Vector3(2.4, 0.18, 0.18), IRON)
	m.tile()


## The half dome, smooth: its own vertices with rounded normals.
static func _dome(f: Facade, near: bool) -> void:
	var m := f.shell
	var c := _hall_at(f.w, f.d)
	var n := 20 if near else 10
	var rows := 6 if near else 3
	# the flat ring it sits on
	m.tile("plaster", Vector2(2, 2))
	_band(m, c, n, HALL_R + 0.45, HALL_Y - 0.6, HALL_R + 0.45, HALL_Y, CONCRETE)
	_ring(m, c, n, HALL_R + 0.45, HALL_R - 0.2, HALL_Y, RIB)
	if near:
		_ring(m, c, n, HALL_R + 0.45, HALL_R - 1.6, HALL_Y - 0.6, Areas.shade(CONCRETE, 0.7), true)
	else:
		_band(m, c, n, HALL_R - 1.2, 0.0, HALL_R - 1.2, HALL_Y - 0.6, DARK)
	var t := MeshBuilder.encode_tile("white")
	var base := m.verts.size()
	for j in rows + 1:
		var e := PI * 0.5 * j / rows
		for i in n + 1:
			var a := TAU * i / n
			var nrm := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
			m.verts.append(c + Vector3(0, HALL_Y, 0) + nrm * HALL_R)
			m.normals.append(nrm)
			m.colors.append(DOME)
			m.uvs.append(Vector2(float(i) / n, float(j) / rows))
			m.uv2s.append(t)
	for j in rows:
		for i in n:
			var k := base + j * (n + 1) + i
			var up := k + n + 1
			m.indices.append_array([k, k + 1, up + 1])
			if j < rows - 1:
				m.indices.append_array([k, up + 1, up])
	m.tile()


# ---------------------------------------------------------------------- near

## Entrance on the street side of the tower: doors, a canopy and two steps.
static func _lobby(f: Facade) -> void:
	var m := f.detail
	var c := _tower_at(f.w, f.d)
	var z := c.z + R + 0.02
	# a band over the lobby, standing out between the ribs
	_band(m, c, SIDES, R + 0.15, LOBBY - 0.2, R + 0.15, LOBBY + 0.45, CONCRETE)
	_ring(m, c, SIDES, R + 0.15, R_WIN, LOBBY + 0.45, RIB)
	m.tile("plaster", Vector2(2, 2))
	m.box(Vector3(c.x, 3.35, z + 1.2), Vector3(6.4, 0.3, 3.4), RIB, Basis.IDENTITY, false, false)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(c.x + s * 2.9, 1.6, z + 2.6), Vector3(0.22, 3.2, 0.22), CONCRETE)
		m.box(Vector3(c.x + s * 1.75, 1.5, z - 0.3), Vector3(0.3, 3.0, 0.9), CONCRETE)
	m.tile("curtain", Vector2(0.8, 3.0))
	m.box(Vector3(c.x, 1.45, z - 0.32), Vector3(3.2, 2.9, 0.1), Color(0.95, 0.80, 0.52))
	m.tile("paving", Vector2(1.5, 1.5))
	for i in 2:
		m.box(Vector3(c.x, 0.06 + i * 0.12, z + 1.0 - i * 0.3), Vector3(5.4 - i * 0.5, 0.12, 2.6 - i * 0.6), STONE)
	m.tile()


## Dark glass drum under the dome and the ring of thin columns round it.
static func _hall(f: Facade) -> void:
	var m := f.detail
	var c := _hall_at(f.w, f.d)
	_band(m, c, 16, HALL_R - 1.5, 0.0, HALL_R - 1.5, HALL_Y - 0.6, GLASS, "curtain", 4.0)
	for i in 18:
		var a := TAU * (i + 0.5) / 18.0
		m.box(_at(c, HALL_R + 0.1, a, (HALL_Y - 0.6) * 0.5), Vector3(0.22, HALL_Y - 0.6, 0.22), RIB, Basis(Vector3.UP, -a))
	m.tile("paving", Vector2(1.5, 1.5))
	_band(m, c, 18, HALL_R + 0.7, 0.0, HALL_R + 0.7, 0.2, STONE)
	m.tile("paving", Vector2(1.5, 1.5))
	_ring(m, c, 18, HALL_R + 0.7, HALL_R - 1.5, 0.2, STONE)
	m.tile()
	# a little knob on the crown of the dome
	m.box(c + Vector3(0, HALL_Y + HALL_R + 0.1, 0), Vector3(0.9, 0.35, 0.9), CONCRETE)


static func _canopy(f: Facade) -> void:
	var m := f.detail
	var t := _tower_at(f.w, f.d)
	var c := _hall_at(f.w, f.d)
	var x0 := t.x + R_WIN - 0.6
	var x1 := c.x - HALL_R + 1.0
	if x1 - x0 < 1.0:
		return
	var z := c.z + 1.0
	m.tile("plaster", Vector2(2, 2))
	m.box(Vector3((x0 + x1) * 0.5, 3.3, z), Vector3(x1 - x0, 0.28, 4.2), RIB, Basis.IDENTITY, false, false)
	for i in 2:
		var x := lerpf(x0, x1, 0.4 + 0.3 * i)
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(x, 1.6, z + s * 1.85), Vector3(0.18, 3.2, 0.18), CONCRETE)
	m.tile()


## Compound wall and gate, a drive, lawns, hedges and palms.
static func _garden(f: Facade) -> void:
	var m := f.detail
	if f.yard < 1.2:
		return
	var hw := f.w * 0.5
	var zw := f.yard - 0.15
	m.tile("grass", Vector2(3, 3))
	m.quad(-hw, 0.0, hw, f.yard - 0.2, 0.03, Color(0.62, 0.72, 0.46))
	m.tile("paving", Vector2(2, 2))
	m.quad(GATE_X - GATE_HW, -3.0, GATE_X + GATE_HW, f.yard, 0.045, Color(0.76, 0.72, 0.66))
	var tx := _tower_at(f.w, f.d).x
	m.quad(tx - 2.5, -3.0, GATE_X - GATE_HW, 0.6, 0.045, Color(0.76, 0.72, 0.66))
	for seg: Vector2 in [Vector2(-hw, GATE_X - GATE_HW), Vector2(GATE_X + GATE_HW, hw)]:
		var mid := (seg.x + seg.y) * 0.5
		var len := seg.y - seg.x
		m.tile("ashlar", Vector2(1.6, 1.6))
		m.box(Vector3(mid, 0.55, zw), Vector3(len, 1.1, 0.26), STONE, Basis.IDENTITY, true)
		m.box(Vector3(mid, 1.14, zw), Vector3(len, 0.1, 0.36), RIB)
		f.cut.tile("railing", Vector2(0.7, 0.7))
		f.cut.box(Vector3(mid, 1.54, zw), Vector3(len, 0.7, 0.03), Color(0.5, 0.52, 0.55), Basis.IDENTITY, false, false)
		f.cut.tile()
		# clipped hedge inside the wall
		m.tile("leaves_0", Vector2(1.0, 1.0))
		m.box(Vector3(mid, 0.5, zw - 0.65), Vector3(len - 1.0, 1.0, 0.7), Color(0.55, 0.75, 0.40))
	m.tile("plaster", Vector2(2, 2))
	for s: float in [-1.0, 1.0]:
		var x := GATE_X + s * GATE_HW
		m.box(Vector3(x, 1.2, zw), Vector3(0.55, 2.4, 0.5), CONCRETE)
		m.box(Vector3(x, 2.48, zw), Vector3(0.75, 0.16, 0.7), RIB)
		# gate leaves swung back into the drive
		f.cut.tile("railing", Vector2(0.6, 1.5))
		f.cut.box(Vector3(x - s * 0.3, 0.95, zw - 1.3), Vector3(0.05, 1.6, 2.1), Color(0.35, 0.36, 0.4), Basis.IDENTITY, false, false)
		f.cut.tile()
	m.tile()
	var rng := RandomNumberGenerator.new()
	rng.seed = f.bd.seed_v + 3
	for p: Vector2 in [Vector2(-hw + 4.6, f.yard - 2.7), Vector2(GATE_X - GATE_HW - 2.0, f.yard - 2.9), Vector2(GATE_X + GATE_HW + 2.0, f.yard - 2.9), Vector2(hw - 4.6, f.yard - 2.6)]:
		Props.tree(m, f.cut, Vector3(p.x, 0, p.y), rng.randf_range(0.75, 0.95), "palm", rng)
