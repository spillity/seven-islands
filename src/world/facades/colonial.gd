extends RefCounted
## Victorian and Edwardian stone blocks of the Fort and south of it: a
## round-arched arcade over the footpath, tall arched windows between
## pilasters, a cornice at every floor, little stone balconies on brackets and
## a balustraded parapet with a pediment, a corner turret or a stepped gable.
## Where there is a front yard it is an old bungalow with verandas under a
## tiled hip roof; some in Colaba have a tiled roof too.

const ARC_Z := 0.9      ## front of the arcade
const EAVE := 1.4       ## bungalow roof overhang


static func build(f: Facade) -> void:
	var s := _shape(f)
	var fh := Facade.FLOOR_H
	var hw := f.w * 0.5
	var stone := Areas.shade(f.wall, 0.9)
	var dress: Color = f.trim
	var glass := f.wall.lerp(Color.WHITE, 0.45)
	var pier := clampf(f.bay_w * 0.24, 0.5, 0.75)
	f.arcade(-hw, hw, 0.0, fh - 0.1, f.bays, pier, ARC_Z, stone)
	_ground(f, pier, stone)
	if s.house:
		_verandas(f, dress, glass)
		f.compound(1.6, Areas.shade(f.wall, 0.96), "ashlar", 0.2)
		return
	# string courses and the heavy top cornice
	for fl in range(1, f.floors):
		f.ledge(0, fl * fh + 0.06, f.w, 0.2, 0.24 if fl > 1 else 1.04, dress)
	f.ledge(0, f.h - 0.42, f.w, 0.14, 0.26, dress)
	if not s.tiled:
		f.ledge(0, f.h - 0.04, f.w, 0.24, 0.55, dress)
	# pilasters: every bay, every second bay, or the corners only
	var style := hash(f.bd.seed_v + 21) % 3
	for i in f.bays + 1:
		var end := i == 0 or i == f.bays
		if not end and (style == 2 or (style == 1 and i % 2 == 1)):
			continue
		var pw := 0.5 if end else 0.34
		var x := clampf(-hw + i * f.bay_w, -hw + pw * 0.5, hw - pw * 0.5)
		f.ledge(x, (fh + f.h) * 0.5, pw, f.h - fh, 0.16, dress if style == 2 else stone.lerp(dress, 0.5))
	# tall arched windows with keystones
	var ww := f.bay_w * 0.56
	for fl in range(1, f.floors):
		var y := fl * fh
		for i in f.bays:
			var x := f.bay_x(i)
			_pane(f, "win_arch", x, y + 0.42, ww, 2.3, glass)
			if fl < f.floors - 1:
				f.detail.box(Vector3(x, y + 2.68, 0.11), Vector3(0.24, 0.36, 0.1), dress)
			if fl < f.floors - 1 and f.chance("ac") and f.rng.randf() < 0.3:
				f.ac(x, y + 0.6)
	# stone balconies on one or two floors
	var solid := hash(f.bd.seed_v + 22) % 2 == 0
	var first := 2 if f.floors > 3 else 1
	var mid := f.bays / 2
	for i in f.bays:
		# the middle three bays, or three spread out
		var here := absi(2 * i + 1 - f.bays) <= 2 if style != 1 else absi(i - mid) % 2 == 0 and absi(i - mid) <= 2
		if here and first < f.floors:
			_balcony(f, f.bay_x(i), first * fh + 0.16, minf(f.bay_w - 0.45, 2.4), solid, first, dress, stone)
	f.stains()
	if not s.tiled:
		_balustrade(f, dress)
	_feature_trim(f, s, dress, glass)


static func far(f: Facade) -> void:
	_shape(f)


## Outline in shell. Returns what build() needs.
static func _shape(f: Facade) -> Dictionary:
	f.set_bays(3.5 if f.w > 17.0 else 3.1)
	var hs := hash(f.bd.seed_v + 20)
	var fh := Facade.FLOOR_H
	var hw := f.w * 0.5
	var house := f.yard > 0.0
	var id: String = f.ar.get("id", "")
	var tiled := house or ((id == "colaba" or id == "causeway") and (hs >> 3) % 5 < 2)
	var dress: Color = f.trim
	var stone := Areas.shade(f.wall, 0.9)
	f.body("bay_arch")
	# roof of the arcade, and the hearts of its piers so it never floats
	var m := f.shell
	m.tile("ashlar", Vector2(1.6, 1.6))
	m.box(Vector3(0, fh + 0.02, 0.5), Vector3(f.w, 0.24, 1.0), stone, Basis.IDENTITY, false, false)
	var pier := clampf(f.bay_w * 0.24, 0.5, 0.75)
	for i: int in [0, f.bays / 2, f.bays]:
		var x := clampf(-hw + i * f.bay_w, -hw + pier * 0.25, hw - pier * 0.25)
		m.box(Vector3(x, fh * 0.3, ARC_Z - 0.25), Vector3(pier * 0.35, fh * 0.6, 0.3), stone)
	m.tile()
	var s := {"house": house, "tiled": tiled, "feature": -1 if house else (hs >> 6) % 3}
	if tiled:
		if house:
			f.tiled_roof(f.h, EAVE, 0.42, minf(f.w * 0.25, 4.0))
		else:
			f.tiled_roof(f.h, 0.75, 0.4, minf(f.w * 0.2, 3.0))
	else:
		# parapet: plain at the sides and back, a rail on piers to the street
		m.tile("plaster", Vector2(2, 2))
		var c := Areas.shade(f.wall, 0.92)
		m.box(Vector3(0, f.h + 0.45, -f.d + 0.12), Vector3(f.w, 0.9, 0.24), c)
		for side: float in [-1.0, 1.0]:
			m.box(Vector3(side * (hw - 0.12), f.h + 0.45, -f.d * 0.5 - 0.1), Vector3(0.24, 0.9, f.d - 0.2), c)
		m.box(Vector3(0, f.h + 0.17, -0.02), Vector3(f.w, 0.18, 0.36), dress)
		m.box(Vector3(0, f.h + 0.98, -0.02), Vector3(f.w, 0.18, 0.36), dress, Basis.IDENTITY, false, false)
		var n := maxi(1, roundi(f.w / 7.0))
		for i in n + 1:
			var x := clampf(-hw + i * f.w / n, -hw + 0.22, hw - 0.22)
			m.box(Vector3(x, f.h + 0.66, -0.02), Vector3(0.44, 1.14, 0.42), dress)
		m.tile()
	_feature(f, s, dress)
	return s


## The piece that breaks the roof line.
static func _feature(f: Facade, s: Dictionary, dress: Color) -> void:
	var m := f.shell
	var hw := f.w * 0.5
	var wallc := Areas.shade(f.wall, 0.96)
	match int(s.feature):
		0:  # pediment over the middle
			var pw := clampf(f.w * 0.45, 3.6, 8.0)
			var top := f.h + 1.4
			m.tile("ashlar", Vector2(1.6, 1.6))
			m.box(Vector3(0, f.h + 0.7, -0.1), Vector3(pw, 1.4, 0.4), wallc)
			var apex := Vector3(0, top + pw * 0.22, 0.1)
			var l := Vector3(-pw * 0.5, top, 0.1)
			var r := Vector3(pw * 0.5, top, 0.1)
			m.face(l, r, apex, apex, wallc, true)
			m.tile()
			m.beam(l, apex, 0.24, dress)
			m.beam(apex, r, 0.24, dress)
			m.beam(l, r, 0.26, dress)
		1:  # turret on a corner or in the middle
			var r := clampf(f.w * 0.12, 1.1, 1.8)
			var side := [-1.0, 0.0, 1.0][hash(f.bd.seed_v + 23) % 3] as float
			var x := side * (hw - r - 0.15)
			var z := -r + 0.35
			var top := f.h + 2.9
			f.curve(x, z, r, 0.0, TAU, f.h - 0.1, top, wallc, "ashlar", 1.6, 6)
			f.curve(x, z, r + 0.15, 0.0, TAU, top, top + 0.25, dress, "plaster", 2.0, 6)
			f.curve_cap(x, z, r + 0.15, 0.0, TAU, top + 0.25, dress, 6)
			var cap: Color = f.roof if hash(f.bd.seed_v + 24) % 2 == 0 else Color(0.42, 0.56, 0.52)
			var base := top + 0.26
			if hash(f.bd.seed_v + 25) % 2 == 0:  # pointed
				_ring_roof(m, x, z, r, 0.0, base, base + r * 1.9, cap)
			else:  # domed
				_ring_roof(m, x, z, r, r * 0.82, base, base + r * 0.6, cap)
				_ring_roof(m, x, z, r * 0.82, r * 0.45, base + r * 0.6, base + r * 1.02, cap)
				_ring_roof(m, x, z, r * 0.45, 0.0, base + r * 1.02, base + r * 1.2, cap)
			m.beam(Vector3(x, base + r * 1.1, z), Vector3(x, base + r * 2.4, z), 0.12, dress)
			s.turret = Vector4(x, z, r, top)
		2:  # stepped gable
			var gw := clampf(f.w * 0.5, 3.8, 9.0)
			m.tile("ashlar", Vector2(1.6, 1.6))
			for k in 3:
				var cw := gw * (1.0 - k * 0.32)
				var y := f.h + k * 0.85
				m.box(Vector3(0, y + 0.55, -0.1 - k * 0.01), Vector3(cw, 1.1, 0.4 - k * 0.02), wallc)
				m.box(Vector3(0, y + 1.17, -0.1), Vector3(cw + 0.3, 0.16, 0.56 - k * 0.02), dress)
			m.tile()
			m.beam(Vector3(0, f.h + 2.9, -0.1), Vector3(0, f.h + 3.7, -0.1), 0.2, dress)


## One band of a turret cap, from radius r0 at y0 to r1 at y1.
static func _ring_roof(m: MeshBuilder, x: float, z: float, r0: float, r1: float, y0: float, y1: float, col: Color) -> void:
	for i in 6:
		var a := TAU * i / 6.0
		var b := TAU * (i + 1) / 6.0
		var u := Vector3(cos(a), 0, sin(a))
		var v := Vector3(cos(b), 0, sin(b))
		var c := Vector3(x, 0, z)
		var p3 := c + u * r1 + Vector3(0, y1, 0)
		var p2 := c + v * r1 + Vector3(0, y1, 0)
		m.face(c + v * r0 + Vector3(0, y0, 0), c + u * r0 + Vector3(0, y0, 0), p3, p2, Areas.shade(col, 0.85 + 0.15 * maxf(0.0, sin(a))))


## Windows and medallions on whatever stands on the roof.
static func _feature_trim(f: Facade, s: Dictionary, dress: Color, glass: Color) -> void:
	match int(s.feature):
		0:
			f.window("win_arch", 0.0, f.h + 0.1, 1.1, 1.2, glass, 0.1)
		1:
			var t: Vector4 = s.turret
			# one on each of the three street faces of the six-sided drum
			for k in 3:
				var side := PI / 6.0 + k * PI / 3.0
				var apothem := t.z * cos(PI / 6.0)
				var p := Vector3(t.x + cos(side) * (apothem + 0.03), f.h + 1.8, t.y + sin(side) * (apothem + 0.03))
				var bas := Basis(Vector3.UP, PI * 0.5 - side)
				f.detail.tile("win_arch", Vector2.ONE, Vector2.ZERO, true, true)
				f.detail.box(p, Vector3(t.z * 0.7, 1.5, 0.05), glass, bas)
				f.detail.tile()
		2:
			f.window("win_arch", 0.0, f.h + 0.7, 1.0, 1.25, glass, 0.11)
			f.ledge(0, f.h + 0.55, 1.5, 0.14, 0.26, dress)


## Balusters between the parapet piers.
static func _balustrade(f: Facade, col: Color) -> void:
	var n := roundi(f.w / 0.7)
	for i in n:
		var x := -f.w * 0.5 + (i + 0.5) * f.w / n
		f.detail.face(Vector3(x - 0.13, f.h + 0.26, 0.08), Vector3(x + 0.13, f.h + 0.26, 0.08),
			Vector3(x + 0.13, f.h + 0.9, 0.08), Vector3(x - 0.13, f.h + 0.9, 0.08), col)


## Little stone balcony on two brackets, solid or with balusters.
static func _balcony(f: Facade, x: float, y: float, width: float, solid: bool, fl: int, dress: Color, stone: Color) -> void:
	var out := 0.75
	var det := f.detail
	det.box(Vector3(x, y + 0.07, out * 0.5), Vector3(width, 0.16, out), dress, Basis.IDENTITY, false, false)
	for side: float in [-1.0, 1.0]:
		det.beam(Vector3(x + side * width * 0.36, y - 0.5, 0.03), Vector3(x + side * width * 0.36, y - 0.04, out - 0.2), 0.16, stone)
	if solid:
		det.tile("ashlar", Vector2(1.0, 1.0))
		det.box(Vector3(x, y + 0.53, out - 0.07), Vector3(width - 0.04, 0.76, 0.12), stone)
		det.tile()
	else:
		for k in 5:
			var px := x + (k - 2) * (width - 0.16) / 4.0
			det.face(Vector3(px - 0.08, y + 0.15, out - 0.05), Vector3(px + 0.08, y + 0.15, out - 0.05),
				Vector3(px + 0.08, y + 0.9, out - 0.05), Vector3(px - 0.08, y + 0.9, out - 0.05), dress, true)
	det.box(Vector3(x, y + 0.95, out - 0.07), Vector3(width, 0.1, 0.18), dress)
	f.spots.append({"k": "balcony", "x": x, "y": y + 0.15, "w": width, "z": out * 0.5, "f": fl})


## What shows through the arches: shops, banking-hall windows, a doorway.
static func _ground(f: Facade, pier: float, stone: Color) -> void:
	var det := f.detail
	det.box(Vector3(0, 1.55, 0.008), Vector3(f.w, 3.1, 0.016), Areas.shade(stone, 0.55))
	var shoppy: bool = f.yard <= 0.0 and float(f.ar.sign) > 0.4
	var door := hash(f.bd.seed_v + 26) % f.bays
	var open_w := f.bay_w - pier
	for i in f.bays:
		var x := f.bay_x(i)
		if i == door:
			f.entrance(x, minf(open_w - 0.4, 1.7))
		elif shoppy and f.rng.randf() < 0.6:
			var open := f.rng.randf() < 0.7
			if open:
				det.tile("shop_%d" % (f.rng.randi() % 4), Vector2(1.6, 1.3), Vector2(0, 0.05), false, true)
			else:
				det.tile("shutter", Vector2.ONE, Vector2.ZERO, true, true)
			det.box(Vector3(x, 1.1, 0.04), Vector3(open_w, 2.2, 0.06), Facade.WHITE)
			det.tile()
			f.spots.append({"k": "shop", "x": x, "w": f.bay_w, "open": open})
			if f.chance("sign"):
				f.sign_board(x, 2.1, open_w - 0.15, 0.14)
		else:
			f.window("win_arch", x, 0.5, open_w - 0.2, 2.3, f.wall.lerp(Color.WHITE, 0.3), 0.02)


## Bungalow upper floors: timber verandas behind posts, up to the eaves.
static func _verandas(f: Facade, dress: Color, glass: Color) -> void:
	var fh := Facade.FLOOR_H
	var hw := f.w * 0.5
	var det := f.detail
	var post := Areas.shade(dress, 0.98)
	for fl in range(1, f.floors):
		var y := fl * fh
		if fl > 1:
			det.box(Vector3(0, y + 0.02, 0.5), Vector3(f.w, 0.22, 1.0), dress, Basis.IDENTITY, false, false)
		for i in f.bays:
			var x := f.bay_x(i)
			_pane(f, "win_arch", x, y + 0.16, f.bay_w * 0.52, 2.4, glass)
		for i in f.bays + 1:
			var x := clampf(-hw + i * f.bay_w, -hw + 0.1, hw - 0.1)
			det.box(Vector3(x, y + fh * 0.5, ARC_Z - 0.02), Vector3(0.18, fh - 0.1, 0.18), post)
		var n := roundi(f.w / 0.55)
		for i in n:
			var x := -hw + (i + 0.5) * f.w / n
			det.face(Vector3(x - 0.06, y + 0.14, ARC_Z), Vector3(x + 0.06, y + 0.14, ARC_Z),
				Vector3(x + 0.06, y + 0.95, ARC_Z), Vector3(x - 0.06, y + 0.95, ARC_Z), post)
		det.box(Vector3(0, y + 1.0, ARC_Z), Vector3(f.w, 0.1, 0.14), f.wood)
		det.box(Vector3(0, y + fh - 0.32, ARC_Z), Vector3(f.w, 0.16, 0.1), f.wood)
		f.spots.append({"k": "gallery", "y": y + 0.13, "w": f.w, "z": 0.45, "f": fl})
	# pots along the front steps
	for i in f.bays + 1:
		if f.rng.randf() < 0.5:
			var x := clampf(-hw + i * f.bay_w, -hw + 0.4, hw - 0.4)
			det.box(Vector3(x, 0.18, ARC_Z + 0.3), Vector3(0.34, 0.36, 0.34), f.roof)
			f.bush(Vector3(x, 0.32, ARC_Z + 0.3), 0.55)


## A window tile as one flat pane, sill at y: a fifth of a box's triangles.
static func _pane(f: Facade, tile: String, x: float, y: float, width: float, height: float, col: Color, z := 0.04) -> void:
	f.detail.tile(tile, Vector2(width, height))
	f.detail.face(Vector3(x - width * 0.5, y, z), Vector3(x + width * 0.5, y, z),
		Vector3(x + width * 0.5, y + height, z), Vector3(x - width * 0.5, y + height, z), col)
	f.detail.tile()
