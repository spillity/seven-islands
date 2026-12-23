extends RefCounted
## A 1920s public-housing chawl block of Worli, one of many identical ones in
## strict rows: a long plain ground + 3 slab in dull yellow plaster with heavy
## monsoon stains, a grey concrete band at each floor, small paired windows
## under little sunshades, an open stair bay with lattice screens over a plain
## arched door, and a low tiled roof. Every block has the same shape and
## colour; only the washing, shutters and clutter differ.

const STAIR := 3.6        ## width of the stair bay
const REC := 0.9          ## how deep the stair bay is set back
const WIN_W := 1.7        ## a pair of narrow windows
const WIN_H := 1.35
const SILL := 0.95        ## above the floor

const WALL := Color(0.70, 0.70, 0.56)
const CONCRETE := Color(0.64, 0.63, 0.60)
const ROOF := Color(0.47, 0.25, 0.19)
const TIMBER := Color(0.34, 0.26, 0.19)
const SHUTTER := Color(0.42, 0.40, 0.31)
const DARK := Color(0.13, 0.11, 0.10)
const IRON := Color(0.16, 0.16, 0.17)
const DRUM := Color(0.14, 0.30, 0.58)


static func build(f: Facade) -> void:
	_shape(f)
	for x: float in _columns(f):
		for fl in f.floors:
			_window(f, x, fl)
	_stair(f)
	_stains(f)
	_clutter(f)
	_yard(f)


static func far(f: Facade) -> void:
	_shape(f)


# ------------------------------------------------------------------ outline

## Centres of the window pairs, the same on both sides of the stair.
static func _columns(f: Facade) -> Array:
	var wing := (f.w - STAIR) * 0.5
	var n := maxi(1, roundi(wing / 3.6))
	var out := []
	for s: float in [-1.0, 1.0]:
		for i in n:
			out.append(s * (STAIR * 0.5 + wing * (i + 0.5) / n))
	return out


static func _shape(f: Facade) -> void:
	var m := f.shell
	var fh := Facade.FLOOR_H
	var shade := 0.98 + 0.02 * (hash(f.bd.seed_v + 1) % 3)
	f.wall = Areas.shade(WALL, shade)
	f.roof = ROOF
	f.wood = TIMBER
	var hw := f.w * 0.5
	var sw := STAIR * 0.5
	var wing := hw - sw
	# two wings and the core behind the stair; windows painted on sides and back
	m.tile("plaster", Vector2(3.6, fh), Vector2(hw, 0), false, true, "side_1")
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * (sw + hw) * 0.5, f.h * 0.5, -f.d * 0.5), Vector3(wing, f.h, f.d), f.wall, Basis.IDENTITY, true)
	m.box(Vector3(0, f.h * 0.5, -(f.d + REC) * 0.5), Vector3(STAIR, f.h, f.d - REC), f.wall, Basis.IDENTITY, true)
	m.tile("plaster", Vector2(2, 2))
	var inner := Areas.shade(f.wall, 0.72)
	_flat(m, -sw, sw, 0.0, f.h, -REC + 0.01, Areas.shade(f.wall, 0.42))
	var l := -sw + 0.01
	m.face(Vector3(l, 0, 0), Vector3(l, 0, -REC), Vector3(l, f.h, -REC), Vector3(l, f.h, 0), inner)
	m.face(Vector3(-l, 0, -REC), Vector3(-l, 0, 0), Vector3(-l, f.h, 0), Vector3(-l, f.h, -REC), inner)
	# concrete band at each floor: its face and top
	for fl in range(1, f.floors):
		var y := fl * fh + 0.1
		_flat(m, -hw, hw, y - 0.2, y, 0.1, CONCRETE)
		m.face(Vector3(-hw, y, 0.1), Vector3(hw, y, 0.1), Vector3(hw, y, 0), Vector3(-hw, y, 0), CONCRETE)
	m.tile()
	# the window openings, so the rhythm still shows far away
	for x: float in _columns(f):
		for fl in f.floors:
			var y := fl * fh + SILL
			_flat(m, x - WIN_W * 0.5, x + WIN_W * 0.5, y, y + WIN_H, 0.02, DARK)
	# low tiled roof, and a small gable over the stair
	f.tiled_roof(f.h, 0.5, 0.36)
	var gx := sw + 0.25
	var low := f.h - 0.06
	var apex := f.h + 1.25
	var zf := 0.65
	var zb := -3.2
	m.tile("roof_tile", Vector2(2.0, 2.0))
	m.face(Vector3(-gx, low, zb), Vector3(-gx, low, zf), Vector3(0, apex, zf), Vector3(0, apex, zb), ROOF, true)
	m.face(Vector3(gx, low, zf), Vector3(gx, low, zb), Vector3(0, apex, zb), Vector3(0, apex, zf), Areas.shade(ROOF, 0.9), true)
	m.tile("plaster", Vector2(2, 2))
	m.face(Vector3(-gx + 0.25, f.h, 0.52), Vector3(gx - 0.25, f.h, 0.52), Vector3(0, apex - 0.1, 0.52), Vector3(0, apex - 0.1, 0.52), f.wall)
	m.tile()


## A flat upright rectangle facing the street.
static func _flat(m: MeshBuilder, x0: float, x1: float, y0: float, y1: float, z: float, col: Color) -> void:
	m.face(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), col)


# ----------------------------------------------------------------- windows

## Shutters or sliding glass, sunshade, sill, grille and maybe washing.
static func _window(f: Facade, x: float, fl: int) -> void:
	var det := f.detail
	var y := fl * Facade.FLOOR_H + SILL
	var x0 := x - WIN_W * 0.5
	var x1 := x + WIN_W * 0.5
	var kind := f.rng.randf()
	if kind < 0.25:
		# later aluminium sliding windows
		det.tile("win_slide", Vector2(WIN_W * 0.5, WIN_H))
		_flat(det, x0, x1, y, y + WIN_H, 0.035, Color(0.86, 0.88, 0.90))
		det.tile()
	else:
		var pw := WIN_W * 0.5 - 0.1
		var open := f.rng.randi() % 2 if kind > 0.6 else -1
		det.tile("shutter", Vector2(pw, WIN_H))
		for i in 2:
			var a := x0 + 0.05 if i == 0 else x + 0.05
			if i != open:
				_flat(det, a, a + pw, y + 0.04, y + WIN_H - 0.04, 0.035, SHUTTER)
				continue
			# one leaf swung out
			var s := -1.0 if i == 0 else 1.0
			var hinge := a if i == 0 else a + pw
			var tip := hinge + s * pw * 0.45
			var p := Vector3(hinge, y, 0.05)
			var q := Vector3(tip, y, 0.38)
			if s < 0.0:
				p = Vector3(tip, y, 0.38)
				q = Vector3(hinge, y, 0.05)
			det.face(p, q, q + Vector3(0, WIN_H, 0), p + Vector3(0, WIN_H, 0), SHUTTER, true)
		det.tile()
	# sill and sloping sunshade
	_flat(det, x0 - 0.08, x1 + 0.08, y - 0.1, y, 0.06, CONCRETE)
	var top := y + WIN_H + 0.2
	det.face(Vector3(x0 - 0.15, top - 0.17, 0.45), Vector3(x1 + 0.15, top - 0.17, 0.45),
		Vector3(x1 + 0.15, top, 0.02), Vector3(x0 - 0.15, top, 0.02), CONCRETE, true)
	f.cut.tile("railing", Vector2(0.42, 0.66))
	_flat(f.cut, x0, x1, y, y + 0.66, 0.1, Color(0.30, 0.29, 0.28))
	f.cut.tile()
	if f.rng.randf() < 0.36:
		_washing(f, x0 - 0.1, x1 + 0.1, y - 0.06, 0.44)


## A pole with a few clothes hanging from it.
static func _washing(f: Facade, x0: float, x1: float, y: float, z: float) -> void:
	var det := f.detail
	det.face(Vector3(x0, y - 0.04, z), Vector3(x1, y - 0.04, z), Vector3(x1, y, z), Vector3(x0, y, z), IRON, true)
	var px := x0 + f.rng.randf_range(0.0, 0.25)
	while px < x1 - 0.4:
		var cw := minf(f.rng.randf_range(0.38, 0.7), x1 - px)
		var ch := f.rng.randf_range(0.5, 0.95)
		det.tile("laundry_%d" % (f.rng.randi() % 6), Vector2(cw, ch))
		det.face(Vector3(px, y - ch, z), Vector3(px + cw, y - ch, z), Vector3(px + cw, y, z), Vector3(px, y, z), Facade.WHITE, true)
		px += cw + f.rng.randf_range(0.05, 0.3)
	det.tile()


# ------------------------------------------------------------------- stair

## Open landings with a parapet and lattice screen on each floor, the flights
## seen behind them, and the arched door below.
static func _stair(f: Facade) -> void:
	var det := f.detail
	var fh := Facade.FLOOR_H
	var sw := STAIR * 0.5
	for fl in range(1, f.floors):
		var y := fl * fh
		det.tile("plaster", Vector2(2, 2))
		det.box(Vector3(0, y, (0.12 - REC) * 0.5), Vector3(STAIR, 0.2, REC + 0.12), CONCRETE, Basis.IDENTITY, false, false)
		det.box(Vector3(0, y + 0.5, -0.08), Vector3(STAIR, 0.8, 0.14), f.wall)
		det.tile()
		f.cut.tile("railing", Vector2(0.36, 0.42))
		_flat(f.cut, -sw, sw, y + 0.9, y + fh - 0.1, -0.06, Color(0.72, 0.71, 0.67))
		f.cut.tile()
		for x: float in [-0.6, 0.6]:
			_flat(det, x - 0.07, x + 0.07, y + 0.9, y + fh - 0.1, -0.04, CONCRETE)
		f.spots.append({"k": "balcony", "x": 0.0, "y": y + 0.1, "w": STAIR - 0.8, "z": -0.4, "f": fl})
	# flights, turning back at each floor
	for fl in f.floors:
		var s := 1.0 if fl % 2 == 0 else -1.0
		var y := fl * fh
		var a := Vector3(-s * (sw - 0.2), y, -0.55)
		var b := Vector3(s * (sw - 0.2), y + fh, -0.55)
		var up := Vector3(0, 0.3, 0)
		det.face(a, b, b + up, a + up, Areas.shade(CONCRETE, 0.75), true)
	# the plain arched entrance and its step
	f.arcade(-sw, sw, 0.0, fh - 0.08, 1, 1.5, 0.04, Areas.shade(f.wall, 0.94), "plaster")
	det.tile("shahabad", Vector2(1.2, 1.2))
	det.box(Vector3(0, 0.08, 0.2), Vector3(2.5, 0.16, 0.5), CONCRETE)
	det.tile()


# ----------------------------------------------------------------- weather

## Streaks from the eaves, the bands and the sills, and damp at the foot.
static func _stains(f: Facade) -> void:
	var fh := Facade.FLOOR_H
	var hw := f.w * 0.5
	var sw := STAIR * 0.5
	var m := f.detail
	m.tile("plaster", Vector2(1, 2))
	for s: float in [-1.0, 1.0]:
		var a := minf(s * sw, s * hw)
		var b := maxf(s * sw, s * hw)
		_flat(m, a, b, f.h - 0.4, f.h, 0.008, Areas.shade(f.wall, 0.6))
		_flat(m, a, b, 0.0, 0.6, 0.008, Areas.shade(f.wall, 0.55))
		# long ones in the gaps between the windows
		var cols := _columns(f)
		var step: float = (hw - sw) / (cols.size() * 0.5)
		for i in 4:
			var k := f.rng.randi() % (cols.size() / 2)
			var x := s * (sw + step * k + f.rng.randf_range(0.15, 0.5))
			var top := f.h if i < 2 else fh * f.rng.randi_range(1, f.floors - 1) if f.floors > 1 else f.h
			var long := minf(f.rng.randf_range(1.2, 4.5), top - 0.1)
			var wide := f.rng.randf_range(0.3, 0.8)
			var z := 0.01 + 0.001 * i
			m.face(Vector3(x - wide * 0.2, top - long, z), Vector3(x + wide * 0.2, top - long, z),
				Vector3(x + wide * 0.5, top, z), Vector3(x - wide * 0.5, top, z), Areas.shade(f.wall, f.rng.randf_range(0.56, 0.72)))
	m.tile()


# ----------------------------------------------------------------- clutter

## Drainpipes, a few AC boxes and dish antennas.
static func _clutter(f: Facade) -> void:
	var det := f.detail
	var hw := f.w * 0.5
	for x: float in [-hw + 0.18, -STAIR * 0.5 - 0.2]:
		det.box(Vector3(x, f.h * 0.5, 0.17), Vector3(0.12, f.h, 0.12), IRON)
	var cols := _columns(f)
	for i in f.rng.randi_range(1, 3):
		var x: float = cols[f.rng.randi() % cols.size()]
		f.ac(x + 0.45, f.rng.randi_range(1, maxi(1, f.floors - 1)) * Facade.FLOOR_H + 0.55)
	for i in f.rng.randi_range(1, 2):
		var x: float = cols[f.rng.randi() % cols.size()] + 1.25
		x = clampf(x, -hw + 0.5, hw - 0.5)
		var p := Vector3(x, f.rng.randi_range(1, maxi(1, f.floors - 1)) * Facade.FLOOR_H + 1.6, 0.4)
		det.beam(Vector3(p.x, p.y - 0.25, 0.02), p, 0.04, IRON)
		var c := Color(0.82, 0.82, 0.80)
		det.face(p + Vector3(-0.3, -0.12, 0.03), p + Vector3(0, -0.33, 0.06), p + Vector3(0.3, 0.02, 0.03), p + Vector3(0, 0.3, 0), c, true)


## Paved strip with a tree in its pit, water drums, a washing line on poles,
## and a parked scooter or a bench.
static func _yard(f: Facade) -> void:
	if f.yard < 1.2:
		return
	var det := f.detail
	var hw := f.w * 0.5
	det.tile("paving", Vector2(2, 2))
	det.quad(-hw, 0.0, hw, f.yard, 0.03, Color(0.70, 0.67, 0.61))
	det.tile()
	for i in 2:
		_drum(f, Vector3(STAIR * 0.5 + 0.7 + i * 0.75, 0, 0.55))
	if f.yard < 2.0:
		return
	# the tree pit
	var p := Vector3(-hw * f.rng.randf_range(0.45, 0.75), 0, f.yard - 0.9)
	det.tile("shahabad", Vector2(1, 1))
	det.box(p + Vector3(0, 0.14, 0), Vector3(1.2, 0.28, 1.2), CONCRETE)
	det.tile("bark", Vector2(0.5, 1.2))
	det.box(p + Vector3(0, 1.35, 0), Vector3(0.22, 2.3, 0.22), Color(0.55, 0.42, 0.30))
	det.tile()
	f.bush(p + Vector3(0, 2.0, 0), 2.1)
	# washing on poles
	var x0 := STAIR * 0.5 + 1.0
	var x1 := minf(x0 + 4.0, hw - 0.4)
	var z := f.yard - 0.5
	for x: float in [x0, x1]:
		det.box(Vector3(x, 0.85, z), Vector3(0.07, 1.7, 0.07), TIMBER)
	_washing(f, x0, x1, 1.68, z)
	var q := Vector3(-STAIR * 0.5 - 1.4, 0, 1.2)
	if f.rng.randf() < 0.6:
		_scooter(f, q)
	else:
		det.box(q + Vector3(0, 0.45, 0), Vector3(1.6, 0.08, 0.45), TIMBER)
		det.box(q + Vector3(0, 0.8, -0.22), Vector3(1.6, 0.3, 0.06), TIMBER)
		for s: float in [-1.0, 1.0]:
			det.box(q + Vector3(s * 0.68, 0.22, 0), Vector3(0.1, 0.44, 0.4), CONCRETE)


static func _drum(f: Facade, p: Vector3) -> void:
	f.curve(p.x, p.z, 0.29, 0.0, TAU, 0.03, 0.95, DRUM, "plaster", 1.0, 6, f.detail)
	f.curve_cap(p.x, p.z, 0.29, 0.0, TAU, 0.95, Areas.shade(DRUM, 1.3), 6, false, f.detail)


static func _scooter(f: Facade, p: Vector3) -> void:
	var det := f.detail
	var paint: Color = [Color(0.55, 0.10, 0.09), Color(0.20, 0.30, 0.36), Color(0.75, 0.73, 0.68)][f.rng.randi() % 3]
	for s: float in [-1.0, 1.0]:
		det.box(p + Vector3(s * 0.55, 0.23, 0), Vector3(0.42, 0.42, 0.12), IRON)
	det.box(p + Vector3(0, 0.3, 0), Vector3(0.8, 0.12, 0.3), IRON)
	det.box(p + Vector3(-0.38, 0.55, 0), Vector3(0.68, 0.42, 0.34), paint)
	det.box(p + Vector3(-0.3, 0.81, 0), Vector3(0.6, 0.1, 0.26), IRON)
	det.beam(p + Vector3(0.55, 0.4, 0), p + Vector3(0.4, 1.05, 0), 0.14, paint)
	det.box(p + Vector3(0.4, 1.08, 0), Vector3(0.08, 0.07, 0.6), IRON)
