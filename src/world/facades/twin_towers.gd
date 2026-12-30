extends RefCounted
## The twin towers: two equal, very tall sand-coloured flats on one low podium.
## Each shaft is a square with cut corners, ribbed with fins, a dark glazed
## strip up the middle of every face, stepping in near the top to a pointed
## crown and a spire. Invented, the pair that marks the skyline.

const SLAB := Color("d9c49c")       ## own colours: the area's would hide it
const FIN := Color("efe0bd")
const STONE := Color("b09a7a")
const GLASS := Color(0.30, 0.39, 0.50)
const CROWN := Color("80705c")

const PFL := 3                      ## podium floors
const TX := 15.0                    ## tower centres, x = +-TX
const TZ := -14.5
## Per tier: half width of the plan, corner cut. Then the levels between them.
const PLAN: Array[Vector2] = [Vector2(9.5, 3.2), Vector2(8.2, 2.8), Vector2(6.7, 2.3), Vector2(5.1, 1.8)]
const LEVEL: Array[float] = [9.6, 144.0, 156.8, 166.4, 172.8]
const APEX := 186.0
const SPIRE := 191.6                ## under 60 floors (192 m)
const GATE := 8.0


static func build(f: Facade) -> void:
	_shape(f)
	for s: float in [-1.0, 1.0]:
		_ribs(f, s * TX)
	_podium(f)
	_entrance(f)
	_grounds(f)


static func far(f: Facade) -> void:
	_shape(f)


static func solids(bd: BlockGenerator.Building) -> Array:
	var w := bd.width
	var ph := PFL * BlockGenerator.FLOOR_H
	var zw := bd.yard - 0.12
	var run := (w - GATE) * 0.5
	var out := [[Vector3(0, ph * 0.5, -bd.depth * 0.5), Vector3(w, ph, bd.depth)]]
	for s: float in [-1.0, 1.0]:
		out.append([Vector3(s * TX, (ph + LEVEL[4]) * 0.5, TZ), Vector3(19, LEVEL[4] - ph, 19)])
		out.append([Vector3(s * (GATE + run) * 0.5, 1.0, zw), Vector3(run, 2.0, 0.3)])
		out.append([Vector3(s * 5.6, 3.4, 2.7), Vector3(0.6, 6.8, 0.6)])
	out.append([Vector3(7.6, 1.5, bd.yard - 1.3), Vector3(1.8, 3.0, 1.8)])
	return out


# ------------------------------------------------------------------- outline

static func _shape(f: Facade) -> void:
	var m := f.shell
	var ph := PFL * Facade.FLOOR_H
	# podium: stone ground floor, two open floors above it
	m.tile("ashlar", Vector2(1.6, 1.6))
	m.box(Vector3(0, 1.6, -f.d * 0.5), Vector3(f.w, 3.2, f.d), Areas.shade(STONE, 0.85), Basis.IDENTITY, true)
	m.tile("podium", Vector2(4.0, Facade.FLOOR_H), Vector2(f.w * 0.5, 0))
	m.box(Vector3(0, (3.2 + ph) * 0.5, -f.d * 0.5), Vector3(f.w, ph - 3.2, f.d), SLAB)
	m.tile()
	for s: float in [-1.0, 1.0]:
		_tower(f, s * TX)


static func _tower(f: Facade, x: float) -> void:
	var m := f.shell
	for t in PLAN.size():
		var p := _plan(x, PLAN[t].x, PLAN[t].y)
		var y0 := LEVEL[t]
		var y1 := LEVEL[t + 1]
		for i in 8:
			var a := p[i]
			var b := p[(i + 1) % 8]
			var len := a.distance_to(b)
			var bays := 3 if i % 2 == 0 else 1
			m.tile("flats", Vector2(len / bays, Facade.FLOOR_H))
			_wall(m, a, b, y0, y1, SLAB if i % 2 == 0 else Areas.shade(SLAB, 0.9))
		m.tile()
		_cap(m, p, y1, STONE)
		# the glazed strip up the middle of each face, a little proud of the ledge
		var sw := PLAN[t].x * 0.44
		for i in [0, 2, 4, 6]:
			var fr := _frame(p, i)
			var n: Vector3 = fr[1].z
			var c: Vector3 = fr[0] + n * 0.3
			var a2: Vector3 = c - fr[1].x * sw * 0.5
			var b2: Vector3 = c + fr[1].x * sw * 0.5
			m.tile("curtain", Vector2(sw * 0.5, Facade.FLOOR_H))
			_wall(m, a2, b2, y0, y1 + 1.6, GLASS)
			m.tile()
	# crown: a cornice, a steep eight-sided pyramid and the spire
	var y := LEVEL[4]
	var ring := _plan(x, 5.7, 2.0)
	for i in 8:
		_wall(m, ring[i], ring[(i + 1) % 8], y, y + 0.9, FIN)
	_cap(m, ring, y + 0.9, STONE)
	var base := _plan(x, 5.0, 1.8)
	var tip := Vector3(x, APEX, TZ)
	m.tile("metal", Vector2(1.6, 1.6))
	for i in 8:
		var a := base[i] + Vector3(0, y + 0.9, 0)
		var b := base[(i + 1) % 8] + Vector3(0, y + 0.9, 0)
		m.face(a, b, tip, tip, CROWN if i % 2 == 0 else Areas.shade(CROWN, 1.3))
	m.tile()
	m.box(Vector3(x, (APEX - 2.0 + SPIRE) * 0.5, TZ), Vector3(0.45, SPIRE - APEX + 2.0, 0.45), FIN)


## The eight corners of a cut square, going round so each edge faces outward.
static func _plan(x: float, h: float, c: float) -> PackedVector3Array:
	var k := h - c
	var out := PackedVector3Array()
	for q: Vector2 in [Vector2(-k, h), Vector2(k, h), Vector2(h, k), Vector2(h, -k), Vector2(k, -h), Vector2(-k, -h), Vector2(-h, -k), Vector2(-h, k)]:
		out.append(Vector3(x + q.x, 0, TZ + q.y))
	return out


## Middle of edge i and its frame: x along the wall, z out of it.
static func _frame(p: PackedVector3Array, i: int) -> Array:
	var a := p[i]
	var b := p[(i + 1) % 8]
	var t := (b - a).normalized()
	return [(a + b) * 0.5, Basis(t, Vector3.UP, t.cross(Vector3.UP))]


static func _wall(m: MeshBuilder, a: Vector3, b: Vector3, y0: float, y1: float, col: Color) -> void:
	var lo := Vector3(0, y0, 0)
	var hi := Vector3(0, y1, 0)
	m.face(a + lo, b + lo, b + hi, a + hi, col)


static func _cap(m: MeshBuilder, p: PackedVector3Array, y: float, col: Color) -> void:
	var up := Vector3(0, y, 0)
	for q: Array in [[0, 1, 2, 3], [0, 3, 4, 7], [7, 4, 5, 6]]:
		m.face(p[q[0]] + up, p[q[1]] + up, p[q[2]] + up, p[q[3]] + up, col)


# ---------------------------------------------------------------------- near

## Fins, refuge-floor bands and the crown's ribs. In the shell so they never
## vanish from the near tower, left out of the far one.
static func _ribs(f: Facade, x: float) -> void:
	var m := f.shell
	for t in PLAN.size():
		var p := _plan(x, PLAN[t].x, PLAN[t].y)
		var y0 := LEVEL[t]
		var y1 := LEVEL[t + 1]
		var sw := PLAN[t].x * 0.44
		for i in [0, 2, 4, 6]:
			var fr := _frame(p, i)
			var mid: Vector3 = fr[0]
			var bs: Basis = fr[1]
			var half := p[i].distance_to(p[i + 1]) * 0.5
			for s: float in [-1.0, 1.0]:
				# strip edges stand furthest, the corner ones rise into spikes
				var up := y1 + 2.6
				m.box(mid + bs.x * s * (sw * 0.5 + 0.2) + bs.z * 0.3 + Vector3(0, (y0 + up) * 0.5, 0), Vector3(0.45, up - y0, 0.8), FIN, bs)
				up = y1 + (2.2 if t < 3 else 3.6)
				m.box(mid + bs.x * s * (half - 0.2) + bs.z * 0.15 + Vector3(0, (y0 + up) * 0.5, 0), Vector3(0.5, up - y0, 0.6), FIN, bs)
	# pale bands mark the refuge floors
	for fl in [15, 27, 39]:
		var ring := _plan(x, PLAN[0].x + 0.2, PLAN[0].y + 0.08)
		for i in 8:
			_wall(m, ring[i], ring[(i + 1) % 8], fl * Facade.FLOOR_H, fl * Facade.FLOOR_H + 0.7, FIN)
	var base := _plan(x, 5.05, 1.82)
	for i in 8:
		m.beam(base[i] + Vector3(0, LEVEL[4] + 0.9, 0), Vector3(x, APEX, TZ), 0.3, FIN)
	m.box(Vector3(x, APEX + 0.6, TZ), Vector3(1.0, 0.7, 1.0), CROWN)


static func _podium(f: Facade) -> void:
	var det := f.detail
	var hw := f.w * 0.5
	var ph := PFL * Facade.FLOOR_H
	# piers up the front, a sill line and the cornice
	det.tile("plaster", Vector2(2, 2))
	for i in 15:
		var x := -hw + 0.3 + (f.w - 0.6) * i / 14.0
		if absf(x) > 7.0:
			det.box(Vector3(x, ph * 0.5, 0.2), Vector3(0.6, ph, 0.4), FIN)
	det.tile()
	f.ledge(0.0, 3.25, f.w, 0.35, 0.5, STONE)
	f.ledge(0.0, ph, f.w, 0.6, 0.7, FIN, f.shell)
	# ground floor windows
	for s: float in [-1.0, 1.0]:
		for i in 5:
			f.window("win_slide", s * (10.0 + i * 3.95), 0.8, 2.4, 1.8)
	# planted terrace: parapet, hedge and small palms
	det.tile("plaster", Vector2(2, 2))
	det.box(Vector3(0, ph + 0.65, -0.2), Vector3(f.w, 0.7, 0.4), STONE)
	for s: float in [-1.0, 1.0]:
		det.box(Vector3(s * (hw - 0.2), ph + 0.65, -f.d * 0.5), Vector3(0.4, 0.7, f.d - 0.8), STONE)
	det.tile()
	var x := -hw + 1.2
	while x < hw - 1.0:
		f.bush(Vector3(x, ph + 0.75, -0.9), f.rng.randf_range(1.1, 1.7))
		x += 4.6
	for px: float in [-24.0, -3.0, 3.0, 24.0]:
		_palm(f, Vector3(px, ph, -2.8), 3.8)
	f.spots.append({"k": "roof", "h": ph + 0.05, "w": f.w - 2.0, "d": 4.5, "wall": SLAB})


## The tall glazed lobby between the towers, under a high canopy.
static func _entrance(f: Facade) -> void:
	var det := f.detail
	det.tile("curtain", Vector2(2.0, Facade.FLOOR_H), Vector2(6.0, 0), false, true)
	det.box(Vector3(0, 3.2, 0.08), Vector3(12.0, 6.4, 0.16), Color(0.45, 0.52, 0.60))
	det.tile()
	for i in 5:
		det.box(Vector3(-6.0 + i * 3.0, 3.2, 0.26), Vector3(0.2, 6.4, 0.2), FIN)
	det.box(Vector3(0, 1.4, 0.2), Vector3(3.0, 2.8, 0.08), Color(0.14, 0.11, 0.09))
	for s: float in [-1.0, 1.0]:
		det.tile("ashlar", Vector2(1.6, 1.6))
		det.box(Vector3(s * 6.6, 4.8, 0.35), Vector3(1.2, 9.6, 0.7), STONE)
		det.box(Vector3(s * 5.6, 3.4, 2.7), Vector3(0.6, 6.8, 0.6), STONE)
		det.tile()
	# the canopy
	f.shell.box(Vector3(0, 7.1, 1.65), Vector3(12.4, 0.6, 3.3), FIN)
	det.box(Vector3(0, 7.55, 1.5), Vector3(11.0, 0.3, 2.7), CROWN)
	det.box(Vector3(0, 6.72, 1.65), Vector3(11.4, 0.16, 2.8), Areas.shade(STONE, 0.7), Basis.IDENTITY, false, false)


## Compound wall, open gate, guard cabin, hedges and palms.
static func _grounds(f: Facade) -> void:
	if f.yard < 1.2:
		return
	var det := f.detail
	var hw := f.w * 0.5
	var zw := f.yard - 0.12
	var run := hw - GATE * 0.5
	det.tile("paving", Vector2(2, 2))
	det.quad(-hw, 0.0, hw, f.yard, 0.03, Color(0.78, 0.74, 0.68))
	det.tile()
	for s: float in [-1.0, 1.0]:
		f.shell.tile("ashlar", Vector2(1.6, 1.6))
		f.shell.box(Vector3(s * (GATE * 0.5 + run * 0.5), 0.9, zw), Vector3(run, 1.8, 0.24), STONE, Basis.IDENTITY, true)
		f.shell.box(Vector3(s * (GATE * 0.5 + 0.3), 1.5, zw - 0.08), Vector3(0.6, 3.0, 0.4), FIN)
		f.shell.tile()
		det.box(Vector3(s * (GATE * 0.5 + run * 0.5), 1.86, zw), Vector3(run, 0.12, 0.24), FIN)
		# gate leaf swung open into the yard
		f.cut.tile("railing", Vector2(0.7, 1.8), Vector2(0, -0.05))
		f.cut.box(Vector3(s * (GATE * 0.5 - 0.05), 1.05, zw - 1.6), Vector3(0.04, 1.9, 2.9), Color(0.4, 0.38, 0.36), Basis.IDENTITY, false, false)
		f.cut.tile()
		# clipped hedge behind the wall, clear of the cabin on the right
		var x0 := GATE * 0.5 + (0.6 if s < 0.0 else 5.0)
		det.tile("plaster", Vector2(1, 1))
		det.box(Vector3(s * (x0 + hw - 0.3) * 0.5, 1.1, zw - 0.55), Vector3(hw - 0.3 - x0, 2.2, 0.6), Color(0.27, 0.40, 0.20))
		det.tile()
		for px: float in [10.5, 17.5, 25.0]:
			_palm(f, Vector3(s * px, 0.0, 1.6), f.rng.randf_range(6.0, 7.5))
	# guard cabin inside the gate
	var c := Vector3(7.6, 0, f.yard - 1.3)
	det.box(c + Vector3(0, 1.5, 0), Vector3(1.8, 3.0, 1.8), FIN)
	det.box(c + Vector3(0, 3.1, 0), Vector3(2.2, 0.2, 2.2), CROWN)
	det.box(c + Vector3(0, 2.1, 0.92), Vector3(1.2, 0.8, 0.04), GLASS)
	det.box(c + Vector3(-0.92, 2.1, 0), Vector3(0.04, 0.8, 1.2), GLASS)


static func _palm(f: Facade, p: Vector3, height: float) -> void:
	var top := p + Vector3(0, height, 0)
	f.detail.beam(p, top, 0.26, Color(0.50, 0.40, 0.30))
	var yaw := f.rng.randf() * TAU
	f.cut.tile("frond", Vector2(4.4, 1.3))
	for k in 7:
		var a := yaw + TAU * k / 7.0
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP) * 0.65
		var tip := top + out * 2.2 + Vector3(0, -0.7 if k % 2 == 0 else 0.3, 0)
		f.cut.face(top - side, tip - side, tip + side, top + side, Color(0.92, 0.96, 0.88), true)
	f.cut.tile()
