extends RefCounted
## Art Deco flats of the sea front and the maidan: one even height, rounded
## corners, deep "eyebrow" sunshades that run round them, curved balconies, a
## stair tower with a stepped top, thin trim lines. Shops on the ground floor
## only where the area has shop signs.

const R := 2.8          ## corner radius
const OUT := 1.0        ## how far the curved balconies stand out


static func build(f: Facade) -> void:
	var s := _shape(f)
	var fh := Facade.FLOOR_H
	var det := f.detail
	var band := f.trim if f.trim.get_luminance() > 0.6 else Areas.shade(f.wall, 1.06)
	var accent := f.trim if f.trim.get_luminance() <= 0.6 else Areas.shade(f.wall, 0.8)
	var shoppy: bool = f.yard < 1.0 and float(f.ar.sign) > 0.45
	# tower in the middle or beside the corner
	var tx: float = s.tower_x
	var tw: float = s.tower_w
	var flats: Array[Vector2] = []          # straight wall runs between tower and corners
	flats.append(Vector2(s.x0, tx - tw * 0.5))
	flats.append(Vector2(tx + tw * 0.5, s.x1))
	var style := hash(f.bd.seed_v + 5) % 3  # 0 full balconies, 1 paired balconies, 2 plain with eyebrows
	for fl in f.floors:
		var y := fl * fh
		if fl == 0:
			continue
		# eyebrow over this floor's windows, round the corners
		_ring(f, s, y + 2.62, 0.12, 0.62, band)
		for k in 2:
			var run := flats[k]
			var len := run.y - run.x
			if len < 1.6:
				continue
			var n := maxi(1, roundi(len / 3.4))
			var bw := len / n
			for i in n:
				var cx := run.x + (i + 0.5) * bw
				f.window("win_deco", cx, y + 0.95, minf(2.3, bw - 0.7), 1.55)
				if f.chance("ac") and style != 0:
					f.ac(cx + minf(2.3, bw - 0.7) * 0.5 + 0.1, y + 0.55)
			if style == 0:
				f.balcony((run.x + run.y) * 0.5, y, len - 0.2, OUT, "" if (hash(f.bd.seed_v) & 1) else "rail_deco", band, fl)
			elif style == 1 and f.chance("balcony"):
				f.balcony(run.x + bw * 0.5 if k == 1 else run.y - bw * 0.5, y, bw - 0.3, OUT, "rail_deco", band, fl)
		# the curved corners: wide corner windows, curved balcony wall
		for c: Dictionary in s.corners:
			f.curve(c.x, -R, R + 0.03, c.a0, c.a1, y + 0.95, y + 2.5, Facade.WHITE, "win_deco", R * PI * 0.25, 4, det)
			if style != 2:
				f.curve(c.x, -R, R + OUT, c.a0, c.a1, y, y + 0.95, band, "plaster", 2.0, 5, det)
				f.curve_cap(c.x, -R, R + OUT, c.a0, c.a1, y + 0.12, Areas.shade(band, 0.9), 5, false, det)
				f.curve_cap(c.x, -R, R + OUT, c.a0, c.a1, y, Areas.shade(band, 0.7), 5, true, det)
	# stair tower: glazed slot and portholes
	var zt := 0.55
	for fl in range(1, f.floors):
		f.window("win_deco", tx, fl * fh + 0.5, tw * 0.42, 2.2, Facade.WHITE, zt)
	for sx: float in [-1.0, 1.0]:
		f.detail.box(Vector3(tx + sx * tw * 0.36, f.h * 0.5 + 1.6, zt + 0.12), Vector3(0.22, f.h - 2.4, 0.24), accent)
	StreetLife._cyl(det, Vector3(tx, f.h + 0.95, zt - 0.06), 0.55, 0.16, Color(0.16, 0.19, 0.22), 10, Basis(Vector3.RIGHT, PI * 0.5), true)
	# thin accent lines under the parapet
	_ring(f, s, f.h + 0.2, 0.1, 0.1, accent)
	_ring(f, s, f.h + 0.45, 0.1, 0.1, accent)
	# ground floor
	if shoppy:
		f.shops(0.7)
	else:
		_ring(f, s, 3.05, 0.2, 0.3, band)
		for k in 2:
			var run := flats[k]
			var n := maxi(1, roundi((run.y - run.x) / 3.6))
			for i in n:
				var bw := (run.y - run.x) / n
				if bw > 1.8:
					f.window("win_deco", run.x + (i + 0.5) * bw, 0.9, minf(2.2, bw - 0.8), 1.6)
		f.entrance(tx, minf(2.0, tw - 0.8), zt)
		det.tile("plaster", Vector2(2, 2))
		det.box(Vector3(tx, 3.0, zt + 0.8), Vector3(tw + 0.8, 0.2, 1.8), band)
		det.tile()
	f.stains()
	_roof_things(f, s)
	f.compound(1.3, Areas.shade(f.wall, 0.96), "plaster", 0.15)


static func far(f: Facade) -> void:
	_shape(f)


## The outline, all in shell: straight front, quarter-round corners, stair
## tower with two steps, parapet. Returns the numbers build() needs.
static func _shape(f: Facade) -> Dictionary:
	var hs := hash(f.bd.seed_v + 5)
	var left := f.w > 13.0 and (hs >> 4) % 3 != 0
	var right := f.w > 10.0 and ((hs >> 4) % 3 != 1 or not left)
	var hw := f.w * 0.5
	var x0 := -hw + (R if left else 0.0)
	var x1 := hw - (R if right else 0.0)
	var top := f.h + 0.75
	var m := f.shell
	m.tile("bay_band", Vector2(3.4, Facade.FLOOR_H), Vector2.ZERO, false, true, "bay_plain")
	m.box(Vector3((x0 + x1) * 0.5, top * 0.5, -R * 0.5), Vector3(x1 - x0, top, R), f.wall, Basis.IDENTITY, true)
	m.box(Vector3(0, top * 0.5, -(R + f.d) * 0.5), Vector3(f.w, top, f.d - R), f.wall, Basis.IDENTITY, true)
	var corners: Array[Dictionary] = []
	if right:
		corners.append({"x": x1, "a0": 0.0, "a1": PI * 0.5})
	if left:
		corners.append({"x": x0, "a0": PI * 0.5, "a1": PI})
	for c in corners:
		f.curve(c.x, -R, R, c.a0, c.a1, 0.0, top, f.wall, "bay_band", R * PI * 0.5, 5)
		f.curve_cap(c.x, -R, R, c.a0, c.a1, top, Areas.shade(f.wall, 0.9), 5)
	# stair tower
	var tw := clampf(f.w * 0.17, 2.6, 3.6)
	var tx := (x0 + x1) * 0.5 if left == right else ((x1 - tw * 0.5 - 0.2) if left else (x0 + tw * 0.5 + 0.2))
	m.tile("plaster", Vector2(2, 2))
	m.box(Vector3(tx, (f.h + 2.4) * 0.5, -0.7), Vector3(tw, f.h + 2.4, 2.5), Areas.shade(f.wall, 1.03), Basis.IDENTITY, true)
	m.box(Vector3(tx, f.h + 1.6, -0.8), Vector3(tw + 2.0, 1.7, 1.6), Areas.shade(f.wall, 0.98))
	m.box(Vector3(tx, f.h + 2.9, -0.7), Vector3(tw * 0.55, 1.2, 1.9), Areas.shade(f.wall, 1.03))
	m.tile()
	return {"x0": x0, "x1": x1, "corners": corners, "tower_x": tx, "tower_w": tw, "top": top}


## A thin shelf along the whole front and round the corners.
static func _ring(f: Facade, s: Dictionary, y: float, height: float, out: float, col: Color) -> void:
	f.ledge((s.x0 + s.x1) * 0.5, y, s.x1 - s.x0, height, out, col)
	for c: Dictionary in s.corners:
		f.curve(c.x, -R, R + out, c.a0, c.a1, y - height * 0.5, y + height * 0.5, col, "plaster", 2.0, 5, f.detail)
		f.curve_cap(c.x, -R, R + out, c.a0, c.a1, y + height * 0.5, col, 5, false, f.detail)
		f.curve_cap(c.x, -R, R + out, c.a0, c.a1, y - height * 0.5, Areas.shade(col, 0.72), 5, true, f.detail)


static func _roof_things(f: Facade, s: Dictionary) -> void:
	if f.chance("tank"):
		StreetLife._tank(f.shell, Vector3(-s.tower_x * 0.5 + 1.0, s.top, -f.d * 0.65), 0.7)
	f.spots.append({"k": "roof", "h": s.top, "w": f.w * 0.8, "d": f.d, "wall": f.wall})
