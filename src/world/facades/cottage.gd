extends RefCounted
## Old wooden village houses of the Girgaon lanes: two storeys in bright,
## faded paint, a steep tiled roof with deep eaves and a carved eave board, a
## porch on timber posts behind a low wall, an outside wooden stair up to a
## railed veranda, and louvred shutters in another colour. A wide lot holds
## two of them side by side.

## Wall paint and the shutter colour that goes against it.
const COLOURS := [
	[Color(0.92, 0.72, 0.26), Color(0.20, 0.50, 0.42)],   # yellow, green shutters
	[Color(0.33, 0.58, 0.76), Color(0.93, 0.87, 0.70)],   # blue, cream
	[Color(0.64, 0.24, 0.27), Color(0.38, 0.64, 0.62)],   # wine, sea blue
	[Color(0.42, 0.62, 0.42), Color(0.62, 0.22, 0.22)],   # green, wine
]
const UNIT_W := 9.0     ## about how wide one house is
const DECK := 0.95      ## how far the veranda stands out
const POST_Z := 0.9
const EAVE := 1.45


static func build(f: Facade) -> void:
	for u: Dictionary in _shape(f):
		_house(f, u)
	f.compound(1.1, Areas.shade(f.wall, 0.95), "brick", 0.0)


static func far(f: Facade) -> void:
	_shape(f)


## The houses of the lot: walls, roofs and veranda floors in shell.
static func _shape(f: Facade) -> Array[Dictionary]:
	var units: Array[Dictionary] = []
	var n := clampi(roundi(f.w / UNIT_W), 1, 2)
	var uw := f.w / n
	var h := f.h
	var first := hash(f.bd.seed_v + 31) % COLOURS.size()
	var m := f.shell
	for k in n:
		var hs := hash(f.bd.seed_v + 40 + k)
		var c: Array = COLOURS[(first + k) % COLOURS.size()]
		var u := {
			"x0": -f.w * 0.5 + k * uw, "x1": -f.w * 0.5 + (k + 1) * uw, "w": uw,
			"wall": (c[0] as Color).lerp(f.wall, 0.16), "paint": (c[1] as Color).lerp(f.wood, 0.08),
			"gable": hs % 3 == 0, "side": -1.0 if (hs >> 4) % 2 == 0 else 1.0,
			"roof": Areas.shade(f.roof, 0.82 + 0.1 * ((hs >> 8) % 3)),
		}
		units.append(u)
		var x: float = (u.x0 + u.x1) * 0.5
		m.tile("plaster", Vector2(2, 2))
		m.box(Vector3(x, h * 0.5, -f.d * 0.5), Vector3(uw, h, f.d), u.wall, Basis.IDENTITY, true)
		if f.floors > 1:
			m.box(Vector3(x, Facade.FLOOR_H, DECK * 0.5), Vector3(uw - 0.02, 0.16, DECK), Areas.shade(f.wood, 1.1), Basis.IDENTITY, false, false)
		m.tile()
		# flat shutters, so the far look has windows; the near ones cover them
		var bays := maxi(2, roundi(uw / 3.3))
		var ww := minf(uw / bays * 0.46, 1.3) - 0.04
		for fl in f.floors:
			var y := fl * Facade.FLOOR_H + (0.9 if fl == 0 else 0.6)
			for i in bays:
				var wx: float = u.x0 + (i + 0.5) * uw / bays
				m.face(Vector3(wx - ww * 0.5, y, 0.008), Vector3(wx + ww * 0.5, y, 0.008),
					Vector3(wx + ww * 0.5, y + 1.25, 0.008), Vector3(wx - ww * 0.5, y + 1.25, 0.008), u.paint)
		if u.gable:
			_gable_roof(f, u)
		else:
			_side_roof(f, u)
	return units


## Ridge along the street, the front slope running out over the veranda.
static func _side_roof(f: Facade, u: Dictionary) -> void:
	var m := f.shell
	var x0: float = u.x0
	var x1: float = u.x1
	var low := f.h - 0.3
	var zb := -f.d - 0.1
	var zm := (EAVE + zb) * 0.5
	var ry := low + minf((EAVE - zm) * 0.62, 4.2)
	var roof: Color = u.roof
	m.tile("roof_tile", Vector2(2.0, 2.0))
	m.face(Vector3(x0, low, EAVE), Vector3(x1, low, EAVE), Vector3(x1, ry, zm), Vector3(x0, ry, zm), roof)
	m.face(Vector3(x1, low, zb), Vector3(x0, low, zb), Vector3(x0, ry, zm), Vector3(x1, ry, zm), Areas.shade(roof, 0.9))
	m.tile("plaster", Vector2(2, 2))
	var side: Color = Areas.shade(u.wall, 0.9)
	m.face(Vector3(x1, low, EAVE), Vector3(x1, low, zb), Vector3(x1, ry, zm), Vector3(x1, ry, zm), side)
	m.face(Vector3(x0, low, zb), Vector3(x0, low, EAVE), Vector3(x0, ry, zm), Vector3(x0, ry, zm), side)
	m.tile()
	m.beam(Vector3(x0, ry, zm), Vector3(x1, ry, zm), 0.2, Areas.shade(roof, 0.75))


## Gable to the street with a small tiled skirt over the veranda.
static func _gable_roof(f: Facade, u: Dictionary) -> void:
	var m := f.shell
	var x0: float = u.x0
	var x1: float = u.x1
	var x := (x0 + x1) * 0.5
	var h := f.h
	var ry := h + minf(u.w * 0.36, 3.2)
	var zf := 0.5
	var zb := -f.d - 0.1
	var roof: Color = u.roof
	m.tile("roof_tile", Vector2(2.0, 2.0))
	m.face(Vector3(x1, h, zf), Vector3(x1, h, zb), Vector3(x, ry, zb), Vector3(x, ry, zf), roof, true)
	m.face(Vector3(x0, h, zb), Vector3(x0, h, zf), Vector3(x, ry, zf), Vector3(x, ry, zb), Areas.shade(roof, 0.9), true)
	# the skirt, clear of the gable's foot
	m.face(Vector3(x0, h - 0.42, EAVE), Vector3(x1, h - 0.42, EAVE), Vector3(x1, h + 0.08, 0.02), Vector3(x0, h + 0.08, 0.02), Areas.shade(roof, 0.95))
	m.tile("shutter", Vector2(1.2, 1.2))
	var board: Color = Areas.shade(u.wall, 1.08)
	m.face(Vector3(x0, h, 0.01), Vector3(x1, h, 0.01), Vector3(x, ry, 0.01), Vector3(x, ry, 0.01), board)
	m.face(Vector3(x1, h, zb + 0.1), Vector3(x0, h, zb + 0.1), Vector3(x, ry, zb + 0.1), Vector3(x, ry, zb + 0.1), board)
	m.tile()


## The carved board: scallops and drilled holes, hanging from a->b.
static func _fretwork(f: Facade, a: Vector3, b: Vector3, drop: float, col: Color) -> void:
	var down := Vector3(0, drop, 0)
	f.cut.tile("eave", Vector2(0.8, drop))
	f.cut.face(a - down, b - down, b, a, col, true)
	f.cut.tile()


## Louvred shutters in a cream frame, sill at y.
static func _shutters(f: Facade, x: float, y: float, width: float, height: float, paint: Color) -> void:
	var frame := f.trim.lerp(Color.WHITE, 0.4) if f.trim.get_luminance() > 0.6 else Color(0.9, 0.85, 0.72)
	_pane(f, "", x, y - 0.1, width + 0.2, height + 0.2, frame, 0.02)
	_pane(f, "win_louvre", x, y, width, height, paint.lerp(Color.WHITE, 0.15))
	f.detail.box(Vector3(x, y + height + 0.18, 0.14), Vector3(width + 0.36, 0.08, 0.28), paint)


static func _house(f: Facade, u: Dictionary) -> void:
	var det := f.detail
	var fh := Facade.FLOOR_H
	var h := f.h
	var x0: float = u.x0
	var x1: float = u.x1
	var uw: float = u.w
	var x := (x0 + x1) * 0.5
	var side: float = u.side
	var paint: Color = u.paint
	var timber := Areas.shade(f.wood, 1.25)
	var cream := Color(0.94, 0.90, 0.78)
	var upper := f.floors > 1
	var bays := maxi(2, roundi(uw / 3.3))
	var bw := uw / bays
	var ww := minf(bw * 0.46, 1.3)
	# painted corner boards
	for s: float in [-1.0, 1.0]:
		det.box(Vector3(x + s * (uw * 0.5 - 0.09), h * 0.5 - 0.15, 0.03), Vector3(0.16, h - 0.3, 0.06), paint)
	# stair: climbs to the landing at the `side` end
	var top_x := x + side * (uw * 0.5 - 0.95)
	var run := minf(3.3, uw - 1.8)
	var foot_x := top_x - side * run
	# ground floor: door away from the stair, shuttered windows
	var door := 0 if side > 0.0 else bays - 1
	for i in bays:
		var bx := x0 + (i + 0.5) * bw
		if i == door:
			det.box(Vector3(bx, 1.15, 0.015), Vector3(1.3, 2.5, 0.03), cream)
			f.window("win_louvre", bx, 0.02, 1.1, 2.3, paint)
		else:
			_shutters(f, bx, 0.85, ww, 1.35, paint)
	# upper floors
	for fl in range(1, f.floors):
		for i in bays:
			_shutters(f, x0 + (i + 0.5) * bw, fl * fh + 0.55, ww, 1.7, paint)
	# porch wall, open at the door
	var door_x := x0 + (door + 0.5) * bw
	var low: Color = Areas.shade(u.wall, 0.8)
	for seg: Vector2 in [Vector2(x0 + 0.04, door_x - 0.75), Vector2(door_x + 0.75, x1 - 0.04)]:
		if seg.y - seg.x > 0.3:
			det.tile("plaster", Vector2(1, 1))
			det.box(Vector3((seg.x + seg.y) * 0.5, 0.33, POST_Z), Vector3(seg.y - seg.x, 0.66, 0.18), low)
			det.tile()
			det.box(Vector3((seg.x + seg.y) * 0.5, 0.69, POST_Z), Vector3(seg.y - seg.x, 0.07, 0.24), cream)
	# posts: porch below, veranda above, up to the eave
	var posts := maxi(3, roundi(uw / 3.0) + 1)
	for i in posts:
		var px := clampf(x0 + i * uw / (posts - 1), x0 + 0.09, x1 - 0.09)
		var top := h - 0.3 if upper else h - 0.45
		det.box(Vector3(px, top * 0.5, POST_Z), Vector3(0.13, top, 0.13), timber)
	if upper:
		var y := fh + 0.08
		# veranda rail: flat painted balusters between two beams
		var n := roundi(uw / 0.48)
		for i in n:
			var px := x0 + (i + 0.5) * uw / n
			if absf(px - top_x - side * 0.42) < 0.45:
				continue        # the way up from the stair
			det.face(Vector3(px - 0.06, y, POST_Z + 0.03), Vector3(px + 0.06, y, POST_Z + 0.03),
				Vector3(px + 0.06, y + 0.9, POST_Z + 0.03), Vector3(px - 0.06, y + 0.9, POST_Z + 0.03), paint)
		var gap := top_x + side * 0.42
		for seg: Vector2 in [Vector2(x0, gap - 0.45), Vector2(gap + 0.45, x1)]:
			if seg.y - seg.x > 0.15:
				det.box(Vector3((seg.x + seg.y) * 0.5, y + 0.93, POST_Z + 0.03), Vector3(seg.y - seg.x, 0.1, 0.11), cream)
		f.spots.append({"k": "balcony", "x": x, "y": y, "w": uw - 0.4, "z": DECK * 0.5, "f": 1})
		_stair(f, foot_x, top_x, side, timber, paint)
		# carved board under the veranda floor, behind the stair
		_fretwork(f, Vector3(x0, fh - 0.08, DECK + 0.005), Vector3(x1, fh - 0.08, DECK + 0.005), 0.34, cream)
	# eaves
	var ey := h - (0.42 if u.gable else 0.3)
	_fretwork(f, Vector3(x0, ey + 0.02, EAVE), Vector3(x1, ey + 0.02, EAVE), 0.46, cream)
	det.box(Vector3(x, ey, EAVE - 0.02), Vector3(uw, 0.09, 0.07), paint)
	# underside of the eave
	var inner := h + 0.06 if u.gable else h + 0.4
	det.face(Vector3(x1, inner, 0.02), Vector3(x1, ey - 0.03, EAVE), Vector3(x0, ey - 0.03, EAVE), Vector3(x0, inner, 0.02), Areas.shade(f.wood, 0.9), true)
	if u.gable:
		var ry := h + minf(uw * 0.36, 3.2)
		var apex := Vector3(x, ry, 0.52)
		_fretwork(f, Vector3(x0, h, 0.52), apex, 0.34, cream)
		_fretwork(f, apex, Vector3(x1, h, 0.52), 0.34, cream)
		det.beam(Vector3(x0 + 0.06, h + 0.02, 0.5), apex + Vector3(0, -0.02, -0.02), 0.12, paint)
		det.beam(apex + Vector3(0, -0.02, -0.02), Vector3(x1 - 0.06, h + 0.02, 0.5), 0.12, paint)
		det.beam(apex + Vector3(0, -0.1, 0), apex + Vector3(0, 0.55, 0), 0.1, paint)
		_shutters(f, x, h + 0.35, 0.7, 0.75, paint)
	# pots on the porch wall and the veranda
	for i in 2:
		var px := x0 + uw * (0.3 + 0.4 * i) + f.rng.randf_range(-0.3, 0.3)
		var on_top := upper and i == 1
		if absf(px - door_x) < 0.9 and not on_top:
			continue
		var y := fh + 0.08 if on_top else 0.72
		var z := 0.7 if on_top else POST_Z
		det.box(Vector3(px, y + 0.13, z), Vector3(0.26, 0.26, 0.24), Areas.shade(Color(0.75, 0.36, 0.22), f.rng.randf_range(0.8, 1.1)))
		f.bush(Vector3(px, y + 0.22, z), f.rng.randf_range(0.4, 0.6))


## Outside timber stair in front of the porch, with its landing and handrail.
static func _stair(f: Facade, foot_x: float, top_x: float, side: float, timber: Color, paint: Color) -> void:
	var det := f.detail
	var top := Facade.FLOOR_H + 0.08
	var z := 1.27
	var steps := 9
	var dx := (top_x - foot_x) / steps
	for i in steps:
		det.box(Vector3(foot_x + (i + 0.5) * dx, top * (i + 1.0) / (steps + 1.0), z), Vector3(absf(dx) + 0.06, 0.08, 0.6), timber)
	for sz: float in [-0.29, 0.29]:
		det.beam(Vector3(foot_x, 0.05, z + sz), Vector3(top_x, top - 0.15, z + sz), 0.11, Areas.shade(timber, 0.75))
	var lx := top_x + side * 0.42
	det.box(Vector3(lx, top - 0.06, 1.25), Vector3(0.84, 0.12, 0.66), timber)
	det.box(Vector3(top_x + side * 0.8, top * 0.5, 1.5), Vector3(0.11, top, 0.11), timber)
	# handrail
	var zr := 1.54
	det.beam(Vector3(foot_x, 1.0, zr), Vector3(top_x, top + 0.9, zr), 0.09, paint)
	det.beam(Vector3(top_x, top + 0.9, zr), Vector3(top_x + side * 0.84, top + 0.9, zr), 0.09, paint)
	for i in 4:
		var t := i / 3.0
		var px := lerpf(foot_x, top_x, t)
		var py := top * t
		det.box(Vector3(px, py + 0.5, zr), Vector3(0.08, 1.0, 0.07), paint)
	det.box(Vector3(top_x + side * 0.8, top + 0.45, zr), Vector3(0.08, 0.9, 0.07), paint)


## A window tile as one flat pane, sill at y: a fifth of a box's triangles.
static func _pane(f: Facade, tile: String, x: float, y: float, width: float, height: float, col: Color, z := 0.04) -> void:
	f.detail.tile(tile, Vector2(width, height))
	f.detail.face(Vector3(x - width * 0.5, y, z), Vector3(x + width * 0.5, y, z),
		Vector3(x + width * 0.5, y + height, z), Vector3(x - width * 0.5, y + height, z), col)
	f.detail.tile()
