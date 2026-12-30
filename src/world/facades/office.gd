extends RefCounted
## Nariman Point office slab: ribbon windows under deep concrete sunshades,
## blank end walls with a slot down them, the ground floor set back behind
## columns under a wide entrance canopy, a low planted forecourt, and a plant
## room and mast on the roof. Sunshades are level fins, upright blades, or
## both as an egg crate.

const FIN := 0.6        ## how far the sunshades stand out
const BACK := 1.5       ## depth of the recess at the ground


static func build(f: Facade) -> void:
	var s := _shape(f)
	var fh := Facade.FLOOR_H
	var det := f.detail
	var hw := f.w * 0.5
	var conc: Color = s.conc
	var x0: float = s.x0
	var inner: float = -x0 * 2.0

	# the glass entrance wall at the back of the recess
	det.tile("curtain", Vector2(1.8, 3.0), Vector2(hw, -0.2), false, true)
	det.box(Vector3(0, 1.5, -BACK + 0.04), Vector3(inner, 3.0, 0.06), Areas.shade(conc, 0.55))
	det.tile()
	# columns in front of it
	var n: int = maxi(1, roundi(inner / 4.0))
	for i in n + 1:
		var x := clampf(x0 + inner * i / n, x0 + 0.25, -x0 - 0.25)
		det.box(Vector3(x, fh * 0.5, -0.25), Vector3(0.5, fh, 0.5), conc)
	f.entrance(0.0, minf(3.0, inner * 0.4), -BACK + 0.08)
	# wide canopy over the door
	var cw := clampf(f.w * 0.55, 3.5, 14.0)
	det.tile("plaster", Vector2(2, 2))
	det.box(Vector3(0, fh - 0.15, 0.55), Vector3(cw, 0.34, 2.1), Areas.shade(conc, 1.1))
	det.box(Vector3(0, fh - 0.36, 1.5), Vector3(cw, 0.1, 0.18), f.wood)
	det.tile()
	# steps
	det.box(Vector3(0, 0.08, -0.6), Vector3(cw, 0.16, 1.6), Areas.shade(conc, 0.8))
	var mast: Vector3 = s.mast
	det.beam(mast, mast + Vector3(0, 7.0, 0), 0.18, Palette.POLE)
	for k in 2:
		det.beam(mast + Vector3(-0.8 + k * 0.3, 4.6 + k * 1.4, 0), mast + Vector3(0.8 - k * 0.3, 4.6 + k * 1.4, 0), 0.1, Palette.POLE)
	# a dark slot down each end wall, and the joints across it
	for side: float in [-1.0, 1.0]:
		det.box(Vector3(side * (hw - s.end * 0.5), (f.h + fh) * 0.5, s.proud + 0.02), Vector3(s.end * 0.24, f.h - fh - 0.6, 0.04), Areas.shade(f.wall, 0.42))
		for fl in range(3, f.floors, 3):
			det.box(Vector3(side * (hw - s.end * 0.5), fl * fh, s.proud + 0.05), Vector3(s.end - 0.04, 0.06, 0.02), Areas.shade(conc, 0.75))
	# a few air conditioners added under the windows
	var bw: float = inner / s.bays
	for i in mini(6, f.floors / 2):
		if f.chance("ac"):
			f.ac(x0 + (f.rng.randi() % int(s.bays) + 0.3) * bw, f.rng.randi_range(1, f.floors - 1) * fh + 0.45)
	f.spots.append({"k": "roof", "h": f.h, "w": f.w, "d": f.d, "wall": f.wall})
	f.compound(0.7, Areas.shade(conc, 0.9), "ashlar", 0.5)


static func far(f: Facade) -> void:
	_shape(f)


static func _shape(f: Facade) -> Dictionary:
	var hs := hash(f.bd.seed_v + 51)
	var fh := Facade.FLOOR_H
	var m := f.shell
	var hw := f.w * 0.5
	var style := hs % 3      # 0 level fins, 1 upright blades, 2 egg crate
	var end := clampf(f.w * 0.11, 0.6, 2.8)
	var x0 := -hw + end
	var inner := f.w - end * 2.0
	var bays := maxi(1, roundi(inner / 3.6))
	var bw := inner / bays
	var conc := Areas.shade(f.wall, 1.02)
	var fin := Areas.shade(f.trim, 1.0) if f.trim.get_luminance() > 0.6 else Areas.shade(f.wall, 1.1)
	var proud := 0.7
	var high := f.h - fh

	# the body: ribbon windows on the front, the other sides plain
	m.tile("ribbon", Vector2(bw, fh), Vector2(-x0, 0), false, true, "side_%d" % ((hs >> 3) % 3))
	m.box(Vector3(0, fh + high * 0.5, -f.d * 0.5), Vector3(f.w, high, f.d), f.wall)
	m.tile()
	# ground floor, set back
	m.box(Vector3(0, fh * 0.5, -(f.d + BACK) * 0.5), Vector3(f.w, fh, f.d - BACK), Areas.shade(conc, 0.85), Basis.IDENTITY, true)
	# underside of the floor above it
	m.face(Vector3(-hw, fh, -BACK), Vector3(hw, fh, -BACK), Vector3(hw, fh, 0), Vector3(-hw, fh, 0), Areas.shade(conc, 0.6))
	# blank end walls standing proud, down to the ground, a dark slot on each
	for side: float in [-1.0, 1.0]:
		var x := side * (hw - end * 0.5)
		m.tile("plaster", Vector2(2, 2))
		m.box(Vector3(x, (f.h + 0.9) * 0.5, (proud - BACK) * 0.5), Vector3(end, f.h + 0.9, proud + BACK), conc, Basis.IDENTITY, true)
		m.tile()

	# level sunshades: every floor for the lowest eight, then every second
	if style != 1:
		for fl in range(1, f.floors):
			if fl <= 8 or fl % 2 == 0:
				_shade(f, x0, -x0, fl * fh + 2.45, fin)
	# upright blades
	if style != 0:
		var every := 1 if style == 2 or bays > 6 else 2
		for i in range(0, bays * every + 1):
			var x := clampf(x0 + inner * i / (bays * every), x0 + 0.1, -x0 - 0.1)
			_blade(f, x, f.h, fin if style == 1 else Areas.shade(conc, 0.95))
	if style == 1:
		for fl in [1, f.floors / 2]:
			_shade(f, x0, -x0, fl * fh + 0.2, fin)

	# roof: a deep cornice, the parapet, plant room and mast
	m.box(Vector3(0, f.h + 0.45, -0.12), Vector3(inner, 0.9, 0.24 + FIN * 2.0), fin, Basis.IDENTITY, false, false)
	m.box(Vector3(0, f.h + 0.45, -f.d + 0.12), Vector3(inner, 0.9, 0.24), conc)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(side * (hw - 0.12), f.h + 0.45, -(f.d + BACK) * 0.5), Vector3(0.24, 0.9, f.d - BACK), conc)
	var rx := (float((hs >> 6) % 3) - 1.0) * f.w * 0.18
	var rw := clampf(f.w * 0.4, 2.8, 10.0)
	m.box(Vector3(rx, f.h + 1.9, -f.d * 0.55), Vector3(rw, 3.8, f.d * 0.4), Areas.shade(f.wall, 0.88))
	m.box(Vector3(rx, f.h + 3.95, -f.d * 0.55), Vector3(rw + 0.5, 0.3, f.d * 0.4 + 0.5), conc)
	var mast := Vector3(rx + rw * 0.25, f.h + 4.0, -f.d * 0.55)
	return {"x0": x0, "end": end, "bays": bays, "conc": conc, "proud": proud, "mast": mast}


## One level sunshade: its edge, top and underside (the ends die into the end
## walls).
static func _shade(f: Facade, x0: float, x1: float, y: float, col: Color) -> void:
	var m := f.shell
	var t := 0.18
	m.face(Vector3(x0, y - t, FIN), Vector3(x1, y - t, FIN), Vector3(x1, y, FIN), Vector3(x0, y, FIN), col)
	m.face(Vector3(x0, y, FIN), Vector3(x1, y, FIN), Vector3(x1, y, 0), Vector3(x0, y, 0), col)
	m.face(Vector3(x0, y - t, 0), Vector3(x1, y - t, 0), Vector3(x1, y - t, FIN), Vector3(x0, y - t, FIN), Areas.shade(col, 0.62))


## One upright blade from the first floor to the roof: front and two sides.
static func _blade(f: Facade, x: float, top: float, col: Color) -> void:
	var m := f.shell
	var y := Facade.FLOOR_H
	var a := x - 0.1
	var b := x + 0.1
	m.face(Vector3(a, y, FIN), Vector3(b, y, FIN), Vector3(b, top, FIN), Vector3(a, top, FIN), col)
	m.face(Vector3(b, y, FIN), Vector3(b, y, 0), Vector3(b, top, 0), Vector3(b, top, FIN), Areas.shade(col, 0.85))
	m.face(Vector3(a, y, 0), Vector3(a, y, FIN), Vector3(a, top, FIN), Vector3(a, top, 0), Areas.shade(col, 0.85))
