extends RefCounted
## The new high-rise: a parking podium with a planted edge and a glazed lobby,
## and a slimmer shaft set back above it. Three kinds: blue-green glass with
## corner fins and a slanted or stepped crown; cream flats with balcony stacks
## and a pointed or tank-room crown; and now and then one still being built,
## bare slabs, green netting and a yellow crane on top (mill districts only).

const GLASS := 0
const FLATS := 1
const UNFINISHED := 2


static func build(f: Facade) -> void:
	var s := _shape(f)
	var fh := Facade.FLOOR_H
	var det := f.detail
	var ph: float = s.ph
	var hw := f.w * 0.5
	var z: float = s.z0
	var sw: float = s.sw
	var stone: Color = s.stone

	# ground floor: a stone plinth wall, the glazed lobby and its canopy
	det.tile("ashlar", Vector2(1.6, 1.6))
	det.box(Vector3(0, 1.6, 0.03), Vector3(f.w - 0.1, 3.2, 0.06), Areas.shade(stone, 0.8))
	det.tile()
	var lw := clampf(f.w * 0.45, 3.0, 9.0)
	var lx := 0.0 if f.w < 12.0 else (float(hash(f.bd.seed_v + 21) % 3) - 1.0) * f.w * 0.18
	det.tile("curtain", Vector2(1.5, 5.4), Vector2(lw * 0.5 - lx, 0), false, true)
	det.box(Vector3(lx, 2.7, 0.08), Vector3(lw, 5.4, 0.08), _glass(f, 1))
	det.tile()
	for i in 4:
		det.box(Vector3(lx - lw * 0.5 + lw * i / 3.0, 2.7, 0.14), Vector3(0.14, 5.4, 0.08), f.trim)
	det.box(Vector3(lx, 3.45, 0.8), Vector3(lw + 0.8, 0.28, 1.6), f.trim)
	det.box(Vector3(lx, 3.65, 0.8), Vector3(lw + 0.3, 0.14, 1.3), Areas.shade(f.wood, 1.3))
	for sx: float in [-1.0, 1.0]:
		det.box(Vector3(lx + sx * (lw * 0.5 + 0.2), 1.65, 1.42), Vector3(0.16, 3.3, 0.16), f.trim)
	f.spots.append({"k": "roof", "h": ph + 0.05, "w": f.w - 1.0, "d": 1.4, "wall": f.wall})

	# the planted edge on top of the podium
	det.tile("plaster", Vector2(2, 2))
	det.box(Vector3(0, ph + 0.3, -0.3), Vector3(f.w, 0.6, 0.6), stone)
	det.box(Vector3(0, ph - 0.15, 0.12), Vector3(f.w, 0.3, 0.24), f.trim)
	det.tile()
	var x := -hw + 0.8
	while x < hw - 0.6:
		f.bush(Vector3(x, ph + 0.6, -0.35), f.rng.randf_range(0.9, 1.5))
		x += 2.0
	# thin floor lines across the open parking floors
	for fl in range(2, s.pfl):
		f.ledge(0.0, fl * fh, f.w, 0.16, 0.14, f.trim)

	if s.kind == FLATS:
		# balcony slabs on the stacks, as far up as anyone can make them out
		var top := mini(f.floors, s.pfl + 12)
		for fl in range(s.pfl + 1, top):
			for st: Vector2 in s.stacks:
				det.box(Vector3(st.x, fl * fh + 0.08, z + s.out + 0.1), Vector3(st.y + 0.24, 0.16, 0.2), f.trim)
				det.box(Vector3(st.x, fl * fh + 0.95, z + s.out + 0.13), Vector3(st.y + 0.1, 0.08, 0.06), Areas.shade(f.wood, 1.4))
	elif s.kind == GLASS:
		# a white frame round the foot of the glass
		det.box(Vector3(0, ph + 3.3, z + 0.2), Vector3(sw + 0.3, 0.3, 0.4), f.trim)
	else:
		# guard rails on the open floors and braces on the crane
		for fl in range(s.cut_fl + 1, f.floors + 1):
			det.box(Vector3(0, fl * fh + 1.0, z + 0.04), Vector3(sw, 0.07, 0.07), Palette.SIGNS[4])
		var cx: float = s.crane_x
		var yellow: Color = Palette.SIGNS[1]
		for i in 6:
			var y: float = f.h + i * 2.0
			det.beam(Vector3(cx - 0.45, y, z - 1.55), Vector3(cx + 0.45, y + 2.0, z - 1.55), 0.14, yellow)
		det.beam(Vector3(s.jib_end, f.h + 10.0, z - 2.0), Vector3(s.jib_end, f.h + 5.0, z - 2.0), 0.05, Palette.WIRE)
		det.box(Vector3(s.jib_end, f.h + 4.7, z - 2.0), Vector3(1.4, 0.5, 0.9), Areas.shade(f.wood, 1.2))
	f.compound(1.6, Areas.shade(stone, 0.92), "ashlar", 0.8)


static func far(f: Facade) -> void:
	_shape(f)


## Blue, green or teal glass, taken from the wall colour.
static func _glass(f: Facade, k := 0) -> Color:
	var tints: Array[Vector3] = [Vector3(0.62, 0.76, 0.95), Vector3(0.66, 0.82, 0.86), Vector3(0.52, 0.68, 0.96)]
	var t: Vector3 = tints[(hash(f.bd.seed_v + 31) + k) % 3]
	var l := f.wall.get_luminance()
	return Color(l * t.x, l * t.y, l * t.z)


## A box with a floor-high window tile on every face, `bays` of it across.
static func _tiled(f: Facade, tile: String, c: Vector3, size: Vector3, col: Color) -> void:
	var bw := size.x / maxi(1, roundi(size.x / 3.6))
	f.shell.tile(tile, Vector2(bw, Facade.FLOOR_H), Vector2(size.x * 0.5 - c.x, 0))
	f.shell.box(c, size, col)
	f.shell.tile()


static func _shape(f: Facade) -> Dictionary:
	var hs := hash(f.bd.seed_v + 41)
	var fh := Facade.FLOOR_H
	var m := f.shell
	var id: String = f.ar.id
	# leafy areas (few shop signs) hide their parking: a floor or two only
	var most := 2 if float(f.ar.tree) > 0.7 else 6
	var pfl := clampi(3 + hash(f.bd.seed_v + 1) % 4, 1, maxi(1, mini(most, f.floors / 4)))
	var ph := pfl * fh

	var glass_share := 15
	if id == "lower_parel" or id == "mahalaxmi" or id == "worli_edge":
		glass_share = 70
	elif id == "byculla" or id == "nariman_point":
		glass_share = 50
	var kind := GLASS if hash(f.bd.seed_v + 2) % 100 < glass_share else FLATS
	if (id == "lower_parel" or id == "byculla") and hash(f.bd.seed_v + 3) % 8 == 0:
		kind = UNFINISHED

	var back := 1.5 + float(hash(f.bd.seed_v + 4) % 4) * 0.5
	var sx := minf(back, f.w * 0.12)
	var sz := minf(back, f.d * 0.14)
	var sw := f.w - sx * 2.0
	var sd := f.d - sz * 2.0
	var z0 := -sz
	var zc := -f.d * 0.5
	var stone := Areas.shade(f.wall, 0.88)
	var out := minf(0.9, sz - 0.1)

	# the podium: open parking floors filling the plot
	var pbw := f.w / maxi(1, roundi(f.w / 3.6))
	m.tile("podium", Vector2(pbw, fh), Vector2(f.w * 0.5, 0))
	m.box(Vector3(0, ph * 0.5, -f.d * 0.5), Vector3(f.w, ph, f.d), stone, Basis.IDENTITY, true)
	m.tile()

	var s := {"kind": kind, "pfl": pfl, "ph": ph, "sw": sw, "z0": z0, "out": out, "stone": stone, "stacks": []}
	var rise := f.h - ph

	if kind == GLASS:
		var col := _glass(f)
		var frame := Areas.shade(f.trim, 1.05) if f.trim.get_luminance() > 0.6 else Areas.shade(f.wall, 1.05)
		_tiled(f, "curtain", Vector3(0, ph + rise * 0.5, zc), Vector3(sw, rise, sd), col)
		var crown := hs % 3       # 0 slanted, 1 stepped, 2 slanted the other way
		# corner fins, running up past the roof
		for side: float in [-1.0, 1.0]:
			var high := (crown == 0 and side > 0.0) or (crown == 2 and side < 0.0)
			var up := 8.5 if high else (2.5 if crown == 1 else 1.8)
			m.box(Vector3(side * (sw * 0.5 - 0.1), ph + (rise + up) * 0.5, z0), Vector3(0.6, rise + up, 0.6), frame)
		# plant floors show as pale bands
		var bands := mini(5, f.floors / 9)
		for i in bands:
			var y := ph + roundf((i + 1.0) * rise / (bands + 1) / fh) * fh
			m.box(Vector3(0, y, zc), Vector3(sw + 0.2, 0.5, sd + 0.2), frame)
		if crown == 1:
			var y := f.h
			var k := 0.76
			for i in 2:
				m.box(Vector3(0, y + 0.2, zc), Vector3(sw * k + 0.5, 0.4, sd * k + 0.5), frame)
				_tiled(f, "curtain", Vector3(0, y + 2.0, zc), Vector3(sw * k, 3.2, sd * k), col)
				y += 3.2
				k -= 0.28
			m.box(Vector3(0, y + 0.2, zc), Vector3(sw * (k + 0.28) + 0.5, 0.4, sd * (k + 0.28) + 0.5), frame)
			m.beam(Vector3(0, y, zc), Vector3(0, y + 7.0, zc), 0.25, frame)
			# a proud strip up the middle of the front
			m.box(Vector3(0, ph + (rise + 3.0) * 0.5, z0 + 0.15), Vector3(sw * 0.22, rise + 3.0, 0.3), Areas.shade(col, 0.7))
		else:
			var yl := f.h + (1.0 if crown == 0 else 7.5)
			var yr := f.h + (7.5 if crown == 0 else 1.0)
			_wedge(f, sw * 0.5, z0, z0 - sd, f.h, yl, yr, col, frame)
		return s

	if kind == FLATS:
		var cream := Areas.shade(f.wall, 1.04)
		var band := f.trim if f.trim.get_luminance() > 0.6 else Areas.shade(f.wall, 0.8)
		_tiled(f, "flats", Vector3(0, ph + rise * 0.5, zc), Vector3(sw, rise, sd), cream)
		# balcony stacks: two near the ends, or one wide one in the middle
		var layout := hs % 3
		var stacks: Array[Vector2] = []
		if sw < 8.0 or layout == 2:
			stacks.append(Vector2(0, sw * 0.38))
		else:
			var bw := minf(3.4, sw * 0.26)
			var at := sw * 0.5 - bw * 0.5 - (0.0 if layout == 0 else sw * 0.12)
			stacks.append(Vector2(-at, bw))
			stacks.append(Vector2(at, bw))
		s.stacks = stacks
		var tint := Areas.shade(band, 0.95) if hs & 8 else Areas.shade(f.wall, 0.86)
		for st in stacks:
			# the dark gaps of the podium tile read as one balcony per floor
			m.tile("podium", Vector2(st.y, fh * 2.0), Vector2(st.y * 0.5 - st.x, 0), false, true)
			m.box(Vector3(st.x, ph + (rise + 1.0) * 0.5, z0 + out * 0.5), Vector3(st.y, rise + 1.0, out), tint)
			m.tile()
		# solid strips up the corners, and on the sides
		for side: float in [-1.0, 1.0]:
			m.box(Vector3(side * (sw * 0.5 - 0.15), ph + rise * 0.5, z0), Vector3(0.5, rise, 0.5), band)
			m.box(Vector3(side * (sw * 0.5), ph + rise * 0.5, zc), Vector3(minf(1.0, sx), rise, sd * 0.28), tint)
		# crown
		m.box(Vector3(0, f.h + 0.3, zc), Vector3(sw + 0.6, 0.6, sd + 0.6), band)
		if (hs >> 4) % 2 == 0:
			var rw := sw * 0.68
			var rd := sd * 0.75
			_tiled(f, "flats", Vector3(0, f.h + 2.2, zc), Vector3(rw, 3.2, rd), cream)
			m.box(Vector3(0, f.h + 3.95, zc), Vector3(rw + 0.8, 0.3, rd + 0.8), band)
			_pyramid(f, f.h + 4.1, rw * 0.5 + 0.2, rd * 0.5 + 0.2, zc, clampf(sw * 0.4, 2.5, 7.0))
		else:
			m.box(Vector3(-sw * 0.12, f.h + 2.4, zc - sd * 0.1), Vector3(sw * 0.45, 3.6, sd * 0.5), cream)
			m.box(Vector3(-sw * 0.12, f.h + 4.4, zc - sd * 0.1), Vector3(sw * 0.55, 0.4, sd * 0.62), band)
			StreetLife._cyl(m, Vector3(sw * 0.28, f.h + 0.6, zc), minf(1.4, sw * 0.14), 2.2, Areas.shade(f.wall, 0.7), 8)
			# an open pergola frame along the front edge
			m.box(Vector3(0, f.h + 3.0, z0), Vector3(sw, 0.35, 0.35), band)
			for i in 3:
				m.box(Vector3((i - 1) * (sw * 0.5 - 0.2), f.h + 1.8, z0), Vector3(0.3, 2.4, 0.3), band)
		return s

	# still going up: finished below, bare floors above
	var open := clampi(f.floors / 3, 2, 9)
	var cut_fl := f.floors - open
	var low := cut_fl * fh - ph
	var bare := Areas.shade(f.wall.lerp(Palette.STAIN, 0.6), 1.15)
	_tiled(f, "flats", Vector3(0, ph + low * 0.5, zc), Vector3(sw, low, sd), Areas.shade(f.wall, 0.82))
	for i in open:
		m.box(Vector3(0, (cut_fl + 1 + i) * fh, zc), Vector3(sw + 0.2, 0.32, sd + 0.2), bare, Basis.IDENTITY, false, false)
	for i in 4:
		var cx := -sw * 0.5 + 0.3 + (sw - 0.6) * i / 3.0
		m.box(Vector3(cx, cut_fl * fh + (open * fh + 1.2) * 0.5, z0 - 0.3), Vector3(0.45, open * fh + 1.2, 0.45), bare)
	m.box(Vector3(0, cut_fl * fh + (open * fh + 2.5) * 0.5, zc - sd * 0.1), Vector3(sw * 0.4, open * fh + 2.5, sd * 0.4), Areas.shade(bare, 0.7))
	# green safety netting round one side, over the last finished floors
	var green := Areas.shade(Palette.LEAF[1], 1.3)
	var flip := -1.0 if hs & 1 else 1.0
	var n0 := (cut_fl - 2) * fh
	var n1 := (cut_fl + open * 0.6) * fh
	var a := Vector3(flip * sw * 0.5 + flip * 0.25, n0, z0 + 0.25)
	var b := Vector3(-flip * sw * 0.08, n0, z0 + 0.25)
	var up := Vector3(0, n1 - n0, 0)
	m.tile("tarp", Vector2(2.4, 2.4))
	if flip > 0.0:
		m.face(b, a, a + up, b + up, green)
		m.face(a, Vector3(a.x, n0, z0 - sd), Vector3(a.x, n1, z0 - sd), a + up, Areas.shade(green, 0.85))
	else:
		m.face(a, b, b + up, a + up, green)
		m.face(Vector3(a.x, n0, z0 - sd), a, a + up, Vector3(a.x, n1, z0 - sd), Areas.shade(green, 0.85))
	m.tile()
	# the tower crane
	var yellow: Color = Palette.SIGNS[1]
	var cx := flip * sw * 0.22
	var tip := -flip * (f.w * 0.5 - 0.8)
	var cz := z0 - 2.0
	m.box(Vector3(cx, f.h + 7.0, cz), Vector3(0.9, 14.0, 0.9), yellow)
	m.beam(Vector3(tip, f.h + 12.0, cz), Vector3(flip * (f.w * 0.5 - 0.5), f.h + 12.0, cz), 0.55, yellow)
	m.beam(Vector3(cx, f.h + 15.5, cz), Vector3(tip * 0.7, f.h + 12.2, cz), 0.16, yellow)
	m.beam(Vector3(cx, f.h + 15.5, cz), Vector3(flip * (f.w * 0.5 - 0.8), f.h + 12.2, cz), 0.16, yellow)
	m.box(Vector3(cx, f.h + 14.8, cz), Vector3(0.4, 1.8, 0.4), yellow)
	m.box(Vector3(flip * (f.w * 0.5 - 1.2), f.h + 11.3, cz), Vector3(1.4, 1.2, 1.0), Areas.shade(bare, 0.6))
	s.cut_fl = cut_fl
	s.crane_x = cx
	s.jib_end = tip * 0.8
	return s


## A glass crown cut on the slant: walls from y up to yl on the left and yr on
## the right, under a sloping cap.
static func _wedge(f: Facade, hx: float, z0: float, z1: float, y: float, yl: float, yr: float, col: Color, cap: Color) -> void:
	var m := f.shell
	var bw := hx * 2.0 / maxi(1, roundi(hx * 2.0 / 3.6))
	m.tile("curtain", Vector2(bw, Facade.FLOOR_H))
	m.face(Vector3(-hx, y, z0), Vector3(hx, y, z0), Vector3(hx, yr, z0), Vector3(-hx, yl, z0), col)
	m.face(Vector3(hx, y, z1), Vector3(-hx, y, z1), Vector3(-hx, yl, z1), Vector3(hx, yr, z1), col)
	m.face(Vector3(hx, y, z0), Vector3(hx, y, z1), Vector3(hx, yr, z1), Vector3(hx, yr, z0), col)
	m.face(Vector3(-hx, y, z1), Vector3(-hx, y, z0), Vector3(-hx, yl, z0), Vector3(-hx, yl, z1), col)
	m.tile()
	m.face(Vector3(-hx, yl, z0), Vector3(hx, yr, z0), Vector3(hx, yr, z1), Vector3(-hx, yl, z1), cap)
	m.beam(Vector3(-hx, yl, z0), Vector3(hx, yr, z0), 0.45, cap)


## A pointed tile roof with a finial mast.
static func _pyramid(f: Facade, y: float, hx: float, hz: float, zc: float, height: float) -> void:
	var m := f.shell
	var tip := Vector3(0, y + height, zc)
	var c: Array[Vector3] = [Vector3(-hx, y, zc + hz), Vector3(hx, y, zc + hz), Vector3(hx, y, zc - hz), Vector3(-hx, y, zc - hz)]
	m.tile("roof_tile", Vector2(2.4, 2.4))
	for i in 4:
		m.face(c[i], c[(i + 1) % 4], tip, tip, Areas.shade(f.roof, 1.0 if i % 2 == 0 else 0.86))
	m.tile()
	m.beam(tip - Vector3(0, 0.3, 0), tip + Vector3(0, 3.0, 0), 0.2, f.trim)
