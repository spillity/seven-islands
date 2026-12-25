extends RefCounted
## The old opera-style theatre, a one-off: rusticated ground floor with three
## arched doors up a few steps, a projecting centre with paired columns and a
## curved pediment, lower wings, balustrades, and a low ribbed cream dome with
## a lantern behind. A railed forecourt with lamps and potted palms.

const Props := preload("res://src/world/area_props.gd")

const IVORY := Color(0.93, 0.91, 0.84)
const CREAM := Color(0.93, 0.87, 0.71)
const STONE := Color(0.80, 0.72, 0.58)
const TERRA := Color(0.88, 0.70, 0.56)
const GOLD := Color(0.70, 0.54, 0.24)
const GLASS := Color(0.20, 0.19, 0.20)
const LIT := Color(0.98, 0.74, 0.38)
const DOOR := Color(0.32, 0.18, 0.11)
const IRON := Color(0.17, 0.16, 0.15)

const CW := 6.6            ## half width of the projecting centre
const SIDE := 0.35         ## side walls stand this far inside the plot, for their trim
const CZ := 0.8            ## how far it projects
const GROUND := 4.6        ## top of the rusticated storey
const WING_H := 10.7
const MID_H := 11.9
const DOME_Z := -11.0
const DOME_R := 8.2
const DRUM_Y := 13.4
const DOME_Y := 16.8
const SIDES := 16
## dome outline: radius and height above DOME_Y
const PROFILE: Array[Vector2] = [Vector2(8.2, 0.0), Vector2(7.85, 1.9), Vector2(6.8, 3.7),
	Vector2(5.0, 5.2), Vector2(1.5, 6.45)]
const PED_W := 4.9         ## half width of the pediment
const PED_Y := 11.9
const PED_RISE := 3.0


static func build(f: Facade) -> void:
	_shape(f, true)
	_centre(f)
	for s: float in [-1.0, 1.0]:
		_wing(f, s)
	_pediment_detail(f)
	_dome_detail(f)
	_forecourt(f)


static func far(f: Facade) -> void:
	_shape(f, false)


# ----------------------------------------------------------------- outline

## `near` adds the mouldings; the far ring gets the same outline, plainer.
static func _shape(f: Facade, near: bool) -> void:
	var m := f.shell
	var hw := f.w * 0.5
	var ww := hw - SIDE - CW
	var side := "plaster"
	for s: float in [-1.0, 1.0]:
		var x := s * (CW + ww * 0.5)
		m.tile("ashlar", Vector2(1.6, 1.6), Vector2.ZERO, false, true, side)
		m.box(Vector3(x, GROUND * 0.5, -f.d * 0.5), Vector3(ww, GROUND, f.d), STONE, Basis.IDENTITY, true)
		m.tile("plaster", Vector2(2, 2), Vector2.ZERO, false, true, side)
		m.box(Vector3(x, (GROUND + WING_H) * 0.5, -f.d * 0.5), Vector3(ww, WING_H - GROUND, f.d), CREAM)
	m.tile("plaster", Vector2(2, 2), Vector2.ZERO, false, true, side)
	m.box(Vector3(0, GROUND * 0.5, (CZ - f.d) * 0.5), Vector3(CW * 2.0, GROUND, f.d + CZ), STONE, Basis.IDENTITY, true)
	m.box(Vector3(0, (GROUND + MID_H) * 0.5, (CZ - f.d) * 0.5), Vector3(CW * 2.0, MID_H - GROUND, f.d + CZ), TERRA)
	m.tile("plaster", Vector2(2, 2))
	# entablature over the columns, cornices of the wings
	m.box(Vector3(0, 11.45, CZ + 0.35), Vector3(CW * 2.0 + 0.3, 0.9, 0.9), IVORY, Basis.IDENTITY, false, false)
	for s: float in [-1.0, 1.0]:
		var x := s * (CW + ww * 0.5)
		var sx := s * (hw - SIDE - 0.17)
		if not near:
			m.box(Vector3(x, WING_H + 0.55, -0.15), Vector3(ww, 1.1, 0.3), IVORY)
			m.box(Vector3(sx, WING_H + 0.55, -f.d * 0.5), Vector3(0.3, 1.1, f.d - 0.7), IVORY)
			continue
		m.box(Vector3(x, WING_H - 0.2, 0.15), Vector3(ww, 0.4, 0.5), IVORY, Basis.IDENTITY, false, false)
		# balustrade rails, front and outer side
		m.box(Vector3(x, WING_H + 1.05, -0.15), Vector3(ww, 0.16, 0.34), IVORY, Basis.IDENTITY, false, false)
		m.box(Vector3(sx, WING_H + 1.05, -f.d * 0.5), Vector3(0.34, 0.16, f.d - 0.7), IVORY)
		for px: float in [CW + 0.3, hw - SIDE - 0.3]:
			m.box(Vector3(s * px, WING_H + 0.65, -0.15), Vector3(0.6, 1.3, 0.5), IVORY)
		# pedestals and urns beside the pediment
		m.box(Vector3(s * (CW - 0.6), MID_H + 0.6, CZ), Vector3(1.0, 1.2, 0.9), IVORY)
		m.box(Vector3(s * (CW - 0.6), MID_H + 1.6, CZ), Vector3(0.55, 0.8, 0.55), GOLD)
	m.tile()
	_pediment(f, near)
	# the square base of the drum
	m.tile("plaster", Vector2(2, 2))
	m.box(Vector3(0, (WING_H + DRUM_Y) * 0.5, DOME_Z), Vector3(17.6, DRUM_Y - WING_H, 17.6), IVORY)
	m.tile()
	_dome(f, near)


## A curved pediment: tympanum and a heavy moulded arc over it.
static func _pediment(f: Facade, near: bool) -> void:
	var m := f.shell
	var zf := CZ + 0.45
	var n := 6 if near else 4
	m.tile("plaster", Vector2(2, 2))
	for i in n:
		var a := _arc(i, n)
		var b := _arc(i + 1, n)
		m.face(Vector3(a.x, PED_Y, zf), Vector3(b.x, PED_Y, zf), Vector3(b.x, b.y, zf), Vector3(a.x, a.y, zf), CREAM)
		m.face(Vector3(b.x, PED_Y, CZ - 0.3), Vector3(a.x, PED_Y, CZ - 0.3), Vector3(a.x, a.y, CZ - 0.3), Vector3(b.x, b.y, CZ - 0.3), IVORY)
		var p := Vector3(a.x, a.y, CZ + 0.2)
		var q := Vector3(b.x, b.y, CZ + 0.2)
		var dir := (q - p).normalized()
		if near:
			m.box((p + q) * 0.5, Vector3(p.distance_to(q) + 0.12, 0.45, 1.25), IVORY, Basis(dir, Vector3(-dir.y, dir.x, 0), Vector3.BACK), false, false)
		else:
			m.face(p + Vector3(0, 0, 0.6), q + Vector3(0, 0, 0.6), q + Vector3(0, 0, -0.6), p + Vector3(0, 0, -0.6), IVORY)
	m.tile()


## Point i of n along the pediment's arc, left to right.
static func _arc(i: int, n: int) -> Vector2:
	var t := -1.0 + 2.0 * i / n
	return Vector2(t * PED_W, PED_Y + 0.25 + PED_RISE * (1.0 - t * t))


## Point on the circle of the drum or dome, side i.
static func _ring(i: float, r: float, y: float) -> Vector3:
	var a := TAU * i / SIDES
	return Vector3(cos(a) * r, y, DOME_Z + sin(a) * r)


## A band of SIDES faces from radius r0 at y0 to r1 at y1.
static func _band(m: MeshBuilder, r0: float, y0: float, r1: float, y1: float, col: Color) -> void:
	for i in SIDES:
		var k := 0.92 + 0.08 * maxf(0.0, sin(TAU * (i + 0.5) / SIDES))
		m.face(_ring(i + 1, r0, y0), _ring(i, r0, y0), _ring(i, r1, y1), _ring(i + 1, r1, y1), Areas.shade(col, k))


static func _dome(f: Facade, near: bool) -> void:
	var m := f.shell
	m.tile("plaster", Vector2(2, 2))
	_band(m, DOME_R + 0.1, DRUM_Y, DOME_R + 0.1, DOME_Y - 0.5, IVORY)
	# drum cornice
	if near:
		_band(m, DOME_R + 0.1, DOME_Y - 0.5, DOME_R + 0.65, DOME_Y - 0.4, STONE)
	_band(m, DOME_R + 0.65, DOME_Y - 0.4, DOME_R + 0.65, DOME_Y, IVORY)
	_band(m, DOME_R + 0.65, DOME_Y, DOME_R, DOME_Y + 0.02, IVORY)
	for j in PROFILE.size() - 1:
		_band(m, PROFILE[j].x, DOME_Y + PROFILE[j].y, PROFILE[j + 1].x, DOME_Y + PROFILE[j + 1].y, CREAM)
	# lantern
	var top: float = DOME_Y + PROFILE[PROFILE.size() - 1].y
	var at := Vector3(0, top - 0.15, DOME_Z)
	m.tile("plaster", Vector2(2, 2))
	if not near:
		m.box(at + Vector3(0, 1.6, 0), Vector3(2.2, 3.2, 2.2), IVORY)
		m.box(at + Vector3(0, 4.0, 0), Vector3(0.9, 1.8, 0.9), GOLD)
		m.tile()
		return
	StreetLife._cyl(m, at, 1.75, 0.5, IVORY, 8)
	StreetLife._cyl(m, at + Vector3(0, 0.5, 0), 1.15, 1.9, IVORY, 8)
	StreetLife._cyl(m, at + Vector3(0, 2.4, 0), 1.55, 0.3, GOLD, 8, Basis.IDENTITY, true)
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		var apex := at + Vector3(0, 4.1, 0)
		var p := at + Vector3(cos(a) * 1.35, 2.7, sin(a) * 1.35)
		var q := at + Vector3(cos(b) * 1.35, 2.7, sin(b) * 1.35)
		m.face(q, p, apex, apex, CREAM)
	m.box(at + Vector3(0, 4.7, 0), Vector3(0.14, 1.4, 0.14), GOLD)
	m.box(at + Vector3(0, 4.45, 0), Vector3(0.5, 0.5, 0.5), GOLD, Basis(Vector3.UP, PI * 0.25), false, false)
	m.tile()


# ----------------------------------------------------------------- windows

## A flat panel facing the street, centre x, y, on the plane z: two triangles.
static func _panel(m: MeshBuilder, x: float, y: float, width: float, height: float, z: float, col: Color) -> void:
	var hx := width * 0.5
	var hy := height * 0.5
	m.face(Vector3(x - hx, y - hy, z), Vector3(x + hx, y - hy, z), Vector3(x + hx, y + hy, z), Vector3(x - hx, y + hy, z), col)

## A round-headed window with a pale stucco surround on the wall plane z,
## sill at y, `height` to the top of the arch.
static func _arched(f: Facade, x: float, y: float, width: float, height: float, z: float, glass: Color) -> void:
	var m := f.detail
	var r := width * 0.5
	var spring := y + height - r
	var zg := z + 0.03
	var zs := z + 0.12
	_panel(m, x, (y + spring) * 0.5, width, spring - y, z + 0.03, glass)
	var c := Vector3(x, spring, zg)
	for i in 5:
		var a := PI - PI * i / 5.0
		var b := PI - PI * (i + 1) / 5.0
		var da := Vector3(cos(a), sin(a), 0)
		var db := Vector3(cos(b), sin(b), 0)
		m.face(c, c + db * r, c + da * r, c + da * r, glass)
		var up := Vector3(0, 0, zs - zg)
		m.face(c + da * r + up, c + db * r + up, c + db * (r + 0.28) + up, c + da * (r + 0.28) + up, IVORY)
	for s: float in [-1.0, 1.0]:
		_panel(m, x + s * (r + 0.14), (y + spring) * 0.5, 0.28, spring - y, zs, IVORY)
	m.box(Vector3(x, y - 0.1, z + 0.14), Vector3(width + 0.75, 0.2, 0.28), IVORY, Basis.IDENTITY, false, false)
	_panel(m, x, y + height + 0.14, 0.3, 0.5, z + 0.18, GOLD)
	# glazing bars
	_panel(m, x, (y + spring) * 0.5, 0.08, spring - y, z + 0.05, STONE)
	_panel(m, x, spring, width, 0.09, z + 0.055, STONE)


# ------------------------------------------------------------------ centre

static func _centre(f: Facade) -> void:
	var m := f.detail
	# steps
	m.tile("paving", Vector2(1.5, 1.5))
	for i in 3:
		var out := 2.35 - i * 0.32
		m.box(Vector3(0, 0.1 + i * 0.2, (CZ - 0.05 + out) * 0.5), Vector3(12.0 - i * 0.5, 0.2, out - CZ + 0.05), Areas.shade(STONE, 0.92 + i * 0.05))
	m.tile()
	# arcade screen and the doors in it
	var za := CZ + 0.45
	f.arcade(-CW, CW, 0.6, GROUND, 3, 1.9, za, IVORY)
	var step := CW * 2.0 / 3.0
	for i in 3:
		var x := (i - 1) * step
		_panel(m, x, 1.85, 2.5, 2.5, CZ + 0.02, DOOR)
		_panel(m, x, 3.65, 2.5, 1.1, CZ + 0.02, LIT)
		_panel(m, x, 3.12, 2.5, 0.14, CZ + 0.06, GOLD)
		_panel(m, x, 1.82, 0.07, 2.45, CZ + 0.06, GOLD)
		for s: float in [-1.0, 1.0]:
			_panel(m, x + s * 0.6, 2.25, 0.7, 1.2, CZ + 0.05, Color(0.90, 0.66, 0.36))
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * (CW - 0.05), (0.6 + GROUND) * 0.5, CZ + 0.22), Vector3(0.1, GROUND - 0.6, 0.44), IVORY)
		# rustication on the arcade's end piers and between the doors
		for k in 4:
			for px: float in [step * 0.5, CW - 0.42]:
				_panel(m, s * px, 1.15 + k * 0.55, 1.6 if px < 3.0 else 0.82, 0.05, za + 0.012, Areas.shade(STONE, 0.7))
	# door lamps
	for x: float in [-CW + 0.5, -step * 0.5, step * 0.5, CW - 0.5]:
		m.box(Vector3(x, 2.55, za + 0.18), Vector3(0.08, 0.08, 0.36), IRON)
		m.box(Vector3(x, 2.85, za + 0.38), Vector3(0.3, 0.46, 0.3), Color(1.0, 0.82, 0.45))
		m.box(Vector3(x, 3.14, za + 0.38), Vector3(0.42, 0.1, 0.42), GOLD, Basis.IDENTITY, false, false)
	# cornice over the doors
	f.ledge(0, GROUND + 0.16, CW * 2.0 + 0.3, 0.34, CZ + 0.75, IVORY)
	# windows: tall below, small above
	var k := 0
	for x: float in [-4.15, 0.0, 4.15]:
		var wide := 2.0 if x == 0.0 else 1.6
		_arched(f, x, 5.35, wide, 3.1, CZ, LIT if x == 0.0 else GLASS)
		_arched(f, x, 9.15, wide * 0.75, 1.4, CZ, GLASS if k != 2 else LIT)
		k += 1
	# paired columns
	var zc := CZ + 0.5
	for c: float in [-6.05, -2.2, 2.2, 6.05]:
		for s: float in [-1.0, 1.0]:
			var x := c + s * 0.34
			m.tile("plaster", Vector2(1, 2))
			StreetLife._cyl(m, Vector3(x, 5.75, zc), 0.24, 4.7, IVORY, 8)
			m.box(Vector3(x, 10.55, zc), Vector3(0.6, 0.24, 0.6), GOLD, Basis.IDENTITY, false, false)
			m.tile()
		m.box(Vector3(c, 5.3, zc - 0.05), Vector3(1.4, 0.65, 0.75), IVORY)
		m.box(Vector3(c, 10.84, zc), Vector3(1.4, 0.34, 0.75), IVORY, Basis.IDENTITY, false, false)
	# gold lines on the entablature, small blocks under its cornice
	f.ledge(0, 11.25, CW * 2.0 + 0.3, 0.08, CZ + 0.83, GOLD)
	f.ledge(0, 11.95, CW * 2.0 + 0.6, 0.2, CZ + 1.0, IVORY)
	for i in 17:
		_panel(m, -6.4 + i * 0.8, 11.72, 0.28, 0.22, CZ + 0.82, STONE)


# ------------------------------------------------------------------- wings

static func _wing(f: Facade, s: float) -> void:
	var m := f.detail
	var hw := f.w * 0.5
	var ww := hw - SIDE - CW
	var x := s * (CW + ww * 0.5)
	_side(f, s)
	# rustication
	for k in 6:
		_panel(m, x, 0.55 + k * 0.66, ww, 0.06, 0.012, Areas.shade(STONE, 0.68))
	f.ledge(x, 0.3, ww, 0.6, 0.14, Areas.shade(STONE, 0.82))
	_arched(f, x, 1.1, 1.8, 2.9, 0.02, LIT)
	f.ledge(x, GROUND + 0.16, ww, 0.34, 0.4, IVORY)
	_arched(f, x, 5.35, 1.8, 2.7, 0.0, GLASS)
	_arched(f, x, 8.75, 1.3, 1.35, 0.0, GLASS)
	# corner pilasters
	for px: float in [CW + 0.3, hw - SIDE - 0.3]:
		f.ledge(s * px, (GROUND + WING_H) * 0.5, 0.55, WING_H - GROUND - 0.7, 0.18, IVORY)
		f.ledge(s * px, WING_H - 0.58, 0.72, 0.3, 0.24, GOLD)
	f.ledge(x, 8.45, ww - 1.2, 0.14, 0.1, TERRA)
	# balusters, front and outer side
	var n := 9
	for i in n:
		var bx := s * (CW + 0.75 + (ww - 1.5) * i / (n - 1))
		_panel(m, bx, WING_H + 0.55, 0.22, 0.9, -0.08, IVORY)
	var z := -1.0
	var bx := s * (hw - SIDE - 0.07)
	while z > -f.d + 0.6:
		var a := Vector3(bx, WING_H + 0.1, z + s * 0.11)
		var b := Vector3(bx, WING_H + 0.1, z - s * 0.11)
		m.face(a, b, b + Vector3(0, 0.9, 0), a + Vector3(0, 0.9, 0), IVORY)
		z -= 1.2


## A wing's outer wall, seen on a corner: string courses, pilasters and
## tiled arched windows in pale surrounds.
static func _side(f: Facade, s: float) -> void:
	var m := f.detail
	var x := s * (f.w * 0.5 - SIDE)
	var mid := -f.d * 0.5
	for band: Array in [[0.3, 0.6, 0.14, Areas.shade(STONE, 0.82)], [GROUND + 0.16, 0.34, 0.3, IVORY], [WING_H - 0.2, 0.4, 0.32, IVORY]]:
		m.box(Vector3(x + s * band[2] * 0.5, band[0], mid), Vector3(band[2], band[1], f.d), band[3], Basis.IDENTITY, false, false)
	var n := 4
	var bw := (f.d - 1.0) / n
	for i in n + 1:
		_flank(m, x + s * 0.09, (GROUND + WING_H) * 0.5, -0.5 - i * bw, s, 0.55, WING_H - GROUND - 0.7, IVORY)
	for i in n:
		var z := -0.5 - (i + 0.5) * bw
		# sill, width, height
		for win: Vector3 in [Vector3(1.1, 1.7, 2.8), Vector3(5.35, 1.7, 2.6), Vector3(8.7, 1.2, 1.4)]:
			var y := win.x + win.z * 0.5
			_flank(m, x + s * 0.02, y + 0.08, z, s, win.y + 0.45, win.z + 0.35, IVORY)
			m.tile("win_arch", Vector2(win.y, win.z), Vector2(win.y * 0.5, 0))
			_flank(m, x + s * 0.06, y, z, s, win.y, win.z, Color(0.96, 0.92, 0.86))
			m.tile()


## A flat panel on a side wall, facing out along s on the x axis.
static func _flank(m: MeshBuilder, x: float, y: float, z: float, s: float, width: float, height: float, col: Color) -> void:
	var a := Vector3(x, y - height * 0.5, z + s * width * 0.5)
	var b := Vector3(x, y - height * 0.5, z - s * width * 0.5)
	var up := Vector3(0, height, 0)
	m.face(a, b, b + up, a + up, col)


static func _pediment_detail(f: Facade) -> void:
	var m := f.detail
	var zf := CZ + 0.45
	# plain relief: a gilt medallion and two swags
	StreetLife._cyl(m, Vector3(0, 13.35, zf), 0.85, 0.12, GOLD, 12, Basis(Vector3.RIGHT, PI * 0.5), true)
	StreetLife._cyl(m, Vector3(0, 13.35, zf), 0.55, 0.2, IVORY, 12, Basis(Vector3.RIGHT, PI * 0.5), true)
	for s: float in [-1.0, 1.0]:
		var z := zf + 0.08
		var pts: Array[Vector3] = [Vector3(s * 0.8, 13.35, z), Vector3(s * 1.55, 12.65, z), Vector3(s * 2.4, 13.0, z), Vector3(s * 3.5, 12.35, z)]
		for i in 3:
			m.beam(pts[i], pts[i + 1], 0.22, IVORY)
		m.box(Vector3(s * 2.4, 13.0, z), Vector3(0.4, 0.4, 0.14), GOLD)
	# crowning finial
	m.box(Vector3(0, PED_Y + PED_RISE + 0.75, CZ + 0.2), Vector3(0.7, 0.6, 0.6), IVORY)
	m.box(Vector3(0, PED_Y + PED_RISE + 1.35, CZ + 0.2), Vector3(0.4, 0.7, 0.4), GOLD, Basis(Vector3.UP, PI * 0.25))


## An upright panel facing out from the drum at side i, `r` from its axis.
static func _drum_panel(m: MeshBuilder, i: float, r: float, y0: float, y1: float, width: float, col: Color) -> void:
	var a := TAU * i / SIDES
	var out := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-out.z, 0, out.x) * width * 0.5
	var c := Vector3(0, y0, DOME_Z) + out * r
	var up := Vector3(0, y1 - y0, 0)
	m.face(c + side, c - side, c - side + up, c + side + up, col)


static func _dome_detail(f: Facade) -> void:
	var m := f.detail
	# ribs on every corner of the dome
	for i in SIDES:
		for j in PROFILE.size() - 1:
			var a := PROFILE[j]
			var b := PROFILE[j + 1]
			var wa := 0.17 / a.x * SIDES / TAU
			var wb := 0.17 / b.x * SIDES / TAU
			var ya := DOME_Y + a.y + 0.07
			var yb := DOME_Y + b.y + 0.07
			m.face(_ring(i + wa, a.x + 0.09, ya), _ring(i - wa, a.x + 0.09, ya), _ring(i - wb, b.x + 0.09, yb), _ring(i + wb, b.x + 0.09, yb), GOLD)
	# a window on each face of the drum, a pilaster at each corner
	for i in SIDES:
		var apo := DOME_R + 0.14
		_drum_panel(m, i + 0.5, apo * cos(PI / SIDES), 14.0, 16.0, 1.25, STONE)
		_drum_panel(m, i + 0.5, apo * cos(PI / SIDES) + 0.05, 14.15, 15.75, 0.85, GLASS)
		_drum_panel(m, i, DOME_R + 0.18, DRUM_Y, DOME_Y - 0.5, 0.45, IVORY)
	# lantern openings
	var top: float = DOME_Y + PROFILE[PROFILE.size() - 1].y
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var out := Vector3(cos(a), 0, sin(a))
		m.box(Vector3(0, top + 1.3, DOME_Z) + out * 1.08, Vector3(0.5, 1.2, 0.06), LIT, Basis(Vector3.UP, PI * 0.5 - a))


# --------------------------------------------------------------- forecourt

static func _forecourt(f: Facade) -> void:
	var m := f.detail
	var hw := f.w * 0.5
	var zr := f.yard - 0.12
	if f.yard < 1.2:
		return
	m.tile("paving", Vector2(1.5, 1.5))
	m.quad(-hw, 0.0, hw, f.yard - 0.02, 0.03, Color(0.80, 0.70, 0.62))
	m.tile()
	# low railing, open before the steps
	for s: float in [-1.0, 1.0]:
		var x0 := 5.4
		var x1 := hw - 0.15
		var mid := s * (x0 + x1) * 0.5
		m.box(Vector3(mid, 0.14, zr), Vector3(x1 - x0, 0.28, 0.22), STONE)
		f.cut.tile("railing", Vector2(0.6, 0.75), Vector2(0, -0.28))
		f.cut.box(Vector3(mid, 0.65, zr), Vector3(x1 - x0, 0.75, 0.03), Color(0.45, 0.42, 0.38), Basis.IDENTITY, false, false)
		f.cut.tile()
		m.box(Vector3(mid, 1.05, zr), Vector3(x1 - x0, 0.07, 0.09), IRON)
		for i in 4:
			var px := s * lerpf(x0, x1, i / 3.0)
			m.box(Vector3(px, 0.6, zr), Vector3(0.3, 1.2, 0.3), IVORY)
			m.box(Vector3(px, 1.28, zr), Vector3(0.22, 0.18, 0.22), GOLD)
	# potted palms beside the steps
	var rng := RandomNumberGenerator.new()
	rng.seed = f.bd.seed_v + 3
	for s: float in [-1.0, 1.0]:
		var p := Vector3(s * 6.85, 0, 1.75)
		StreetLife._cyl(m, p, 0.32, 0.25, TERRA, 8)
		StreetLife._cyl(m, p + Vector3(0, 0.25, 0), 0.48, 0.55, Areas.shade(TERRA, 0.9), 8)
		m.box(p + Vector3(0, 1.45, 0), Vector3(0.14, 1.4, 0.14), Color(0.38, 0.28, 0.18))
		var base := p + Vector3(0, 2.1, 0)
		for k in 7:
			var a := TAU * k / 7.0 + rng.randf() * 0.4
			var out := Vector3(cos(a), 0, sin(a) * 0.7)
			var mid := base + out * 0.7 + Vector3(0, 0.7, 0)
			var tip := base + out * 1.35 + Vector3(0, 0.1, 0)
			Props._frond(f.cut, base, mid, tip, rng.randf_range(-0.4, 0.4), 0.95, Color(0.85, 0.95, 0.8))
