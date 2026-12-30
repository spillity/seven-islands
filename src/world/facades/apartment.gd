extends RefCounted
## Concrete flats of the 1960s to the 1990s: balconies stacked in strips with
## coloured parapets or rails, some glassed in, sliding windows under concrete
## sunshades, a recessed stair strip, air conditioners and washing, and a flat
## roof with stair room, lift room and tanks. With a yard it stands on stilts
## over its parking, behind a compound wall.

const DETAILED := 7         ## floors above this carry only the tile and slabs
const RECESS := 0.7         ## how far the stair strip sits back
const PARK := 2.6           ## depth of the open parking under the stilts
const ENDS := 0             ## balcony strips at both ends
const MIDDLE := 1           ## balcony strips in the middle
const BANDS := 2            ## balconies running the whole front


static func build(f: Facade) -> void:
	var s := _shape(f)
	f.dress_sides(f.h)
	var fh := Facade.FLOOR_H
	var det := f.detail
	var out: float = s.out
	var col: Color = s.col
	var railed: bool = s.railed
	var cols: Array[Dictionary] = s.cols
	var segs: Array[Vector2] = s.segs
	var hs := hash(f.bd.seed_v + 31)
	var shade_col := Areas.shade(f.wall, 0.9)
	for fl in range(1, mini(f.floors, DETAILED)):
		var y := fl * fh
		var glass := 0
		for i in cols.size():
			var c := cols[i]
			var cx: float = c.x
			var cw: float = c.w
			if c.balcony:
				# the door to it, or the whole balcony glassed in
				if f.rng.randf() < 0.18:
					_pane(det, "win_slide", cx, y + 0.95, cw - 0.24, 1.9, out - 0.08, Facade.WHITE)
					glass += 1
				else:
					_pane(det, "win_slide", cx, y + 0.14, minf(2.1, cw - 0.7), 2.3, 0.04, Facade.WHITE)
					if f.chance("laundry"):
						f.laundry(cx - cw * 0.4, y + 2.2, out - 0.2, cw * 0.75)
					f.spots.append({"k": "balcony", "x": cx, "y": y + 0.14, "w": cw - 0.2, "z": out * 0.5, "f": fl})
				if f.chance("ac"):
					f.ac(cx + cw * 0.5 - 0.55, y + 2.55)
			else:
				var ww := minf(2.7, cw * 0.78)
				_pane(det, "win_slide", cx, y + 0.9, ww, 1.45, 0.04, Facade.WHITE)
				# chajja
				_chajja(det, cx, y + 2.45, minf(ww + 0.45, cw - 0.04), shade_col)
				if f.chance("ac"):
					f.ac(cx + (ww * 0.5 - 0.4) * (1.0 if i % 2 == 0 else -1.0), y + 0.5)
				elif f.chance("laundry"):
					f.laundry(cx - ww * 0.5, y + 0.85, 0.3, ww)
		if railed:
			for seg in segs:
				var mid := (seg.x + seg.y) * 0.5
				f.cut.tile("rail_deco" if hs % 2 == 0 else "railing", Vector2(1.0, 0.9), Vector2(0, -0.12))
				f.cut.box(Vector3(mid, y + 0.6, out - 0.03), Vector3(seg.y - seg.x, 0.92, 0.02), Facade.WHITE, Basis.IDENTITY, false, false)
				f.cut.tile()
				det.box(Vector3(mid, y + 1.08, out - 0.04), Vector3(seg.y - seg.x, 0.09, 0.1), col)
	# the stair strip: a small opening at every half landing
	if s.stair_w > 0.0:
		var sx: float = s.stair_x
		for fl in range(1, mini(f.floors, DETAILED)):
			_pane(det, "win_slide", sx, fl * fh + 1.55, s.stair_w * 0.55, 0.85, 0.04 - RECESS, Color(0.7, 0.72, 0.74))
			det.box(Vector3(sx, fl * fh + 0.08, -RECESS * 0.5), Vector3(s.stair_w, 0.16, RECESS), shade_col)
	if f.yard > 0.0:
		_stilts(f, s)
		f.compound(1.3, Areas.shade(f.wall, 0.88))
	else:
		_street(f, s)
	# water tanks
	if f.chance("tank"):
		for k in 1 + hs % 2:
			StreetLife._tank(det, Vector3((-0.3 + k * 0.22) * f.w, f.h + 0.1, -f.d * 0.75), 0.65)
	_stain(f, cols)
	f.spots.append({"k": "roof", "h": f.h, "w": f.w, "d": f.d, "wall": f.wall})


static func far(f: Facade) -> void:
	_shape(f)


## Open parking between square columns, a dark car or two, and the entrance
## lobby with its porch, facing the gate.
static func _stilts(f: Facade, s: Dictionary) -> void:
	var fh := Facade.FLOOR_H
	var det := f.detail
	# the gate is where compound() will put it: read its first number ahead
	var state := f.rng.state
	var gx := f.rng.randf_range(-0.25, 0.25) * f.w
	f.rng.state = state
	var lw := minf(3.2, f.w * 0.45)
	gx = clampf(gx, -f.w * 0.5 + lw * 0.5, f.w * 0.5 - lw * 0.5)
	det.tile("plaster", Vector2(2, 2))
	det.box(Vector3(gx, fh * 0.5, -PARK * 0.5), Vector3(lw, fh, PARK), Areas.shade(f.wall, 1.02), Basis.IDENTITY, true)
	det.tile()
	f.window("win_slide", gx, 0.05, lw * 0.6, 2.45, Color(0.6, 0.6, 0.62))
	# porch
	det.box(Vector3(gx, 2.85, 0.75), Vector3(lw, 0.22, 1.5), f.trim)
	for sx: float in [-1.0, 1.0]:
		det.box(Vector3(gx + sx * (lw * 0.5 - 0.12), 1.37, 1.35), Vector3(0.18, 2.74, 0.18), f.trim)
	# cars in the shade
	var n := maxi(1, roundi(f.w / 3.6))
	for i in n:
		var cx := -f.w * 0.5 + (i + 0.5) * f.w / n
		if absf(cx - gx) < lw * 0.5 + 0.8 or f.rng.randf() < 0.35:
			continue
		var car := Areas.shade(f.ar.walls[f.rng.randi() % f.ar.walls.size()], 0.3)
		det.box(Vector3(cx, 0.65, -1.3), Vector3(1.7, 0.7, 1.9), car)
		det.box(Vector3(cx, 1.22, -1.45), Vector3(1.5, 0.5, 1.2), Areas.shade(car, 0.6))


## A monsoon streak from the roof, on solid wall only: Facade.stains() could
## hang one across the stair recess.
static func _stain(f: Facade, cols: Array[Dictionary]) -> void:
	if not f.chance("stain") or cols.is_empty():
		return
	var c := cols[f.rng.randi() % cols.size()]
	var l := f.rng.randf_range(1.5, minf(f.h * 0.4, 5.0))
	f.detail.tile("plaster", Vector2(1, 2))
	f.detail.box(Vector3(c.x - c.w * 0.5 + 0.3, f.h - l * 0.5, 0.006), Vector3(0.4, l, 0.012), Areas.shade(f.wall, 0.74))
	f.detail.tile()


## A concrete sunshade: only its front and underside are ever seen.
static func _chajja(m: MeshBuilder, x: float, y: float, width: float, col: Color) -> void:
	var hw := width * 0.5
	m.face(Vector3(x - hw, y, 0.55), Vector3(x + hw, y, 0.55), Vector3(x + hw, y + 0.11, 0.55), Vector3(x - hw, y + 0.11, 0.55), col)
	m.face(Vector3(x + hw, y, 0), Vector3(x + hw, y, 0.55), Vector3(x - hw, y, 0.55), Vector3(x - hw, y, 0), Areas.shade(col, 0.6))


## An upright fin or column from z0 to z1: its front and two sides.
static func _post(m: MeshBuilder, x: float, y0: float, y1: float, z0: float, z1: float, width: float, col: Color) -> void:
	var a := x - width * 0.5
	var b := x + width * 0.5
	m.face(Vector3(a, y0, z1), Vector3(b, y0, z1), Vector3(b, y1, z1), Vector3(a, y1, z1), col)
	m.face(Vector3(b, y0, z1), Vector3(b, y0, z0), Vector3(b, y1, z0), Vector3(b, y1, z1), Areas.shade(col, 0.9))
	m.face(Vector3(a, y0, z0), Vector3(a, y0, z1), Vector3(a, y1, z1), Vector3(a, y1, z0), Areas.shade(col, 0.9))


## No yard: shops or plain windows along the footpath, and a way in.
static func _street(f: Facade, s: Dictionary) -> void:
	f.set_bays(3.6)
	var door := hash(f.bd.seed_v + 3) % f.bays
	if f.bays > 1 and float(f.ar.sign) > 0.45:
		f.shops(0.6, 0.0, 0, door)
		f.shops(0.6, 0.0, door + 1)
	else:
		for i in f.bays:
			if i != door:
				_pane(f.detail, "win_slide", f.bay_x(i), 0.95, f.bay_w * 0.62, 1.5, 0.04, Facade.WHITE)
	f.entrance(f.bay_x(door), minf(1.8, f.bay_w - 0.6))
	f.ledge(0, 3.14, f.w, 0.14, 0.5, Areas.shade(f.wall, 0.85))


## The outline: the block with its stair recess, the balcony parapets and the
## walls that close their ends, and everything on the roof.
static func _shape(f: Facade) -> Dictionary:
	var fh := Facade.FLOOR_H
	var hs := hash(f.bd.seed_v + 1)
	var style := hs % 3
	var out := 0.9 + 0.15 * (hash(f.bd.seed_v + 2) % 3)
	var railed := hash(f.bd.seed_v + 3) % 4 == 0
	var hw := f.w * 0.5
	var pick := hash(f.bd.seed_v + 4) % 4
	var other: Color = f.ar.walls[hash(f.bd.seed_v + 6) % f.ar.walls.size()]
	var col: Color = [Areas.shade(f.wall, 1.07), f.trim, Areas.shade(f.wall, 0.7), Areas.shade(other, 0.84)][pick]
	# the stair strip
	var sw := 2.3 if f.w > 8.0 else 0.0
	var sx := 0.0
	if style == MIDDLE:
		sx = (hw - sw * 0.5 - 0.5) * (1.0 if (hs >> 4) % 2 == 0 else -1.0)
	elif style == BANDS and (hs >> 5) % 2 == 0:
		sx = (f.w / 6.0) * (1.0 if (hs >> 4) % 2 == 0 else -1.0)
	var runs: Array[Vector2] = []
	if sw > 0.0:
		for run: Vector2 in [Vector2(-hw, sx - sw * 0.5), Vector2(sx + sw * 0.5, hw)]:
			if run.y - run.x > 0.05:
				runs.append(run)
	else:
		runs.append(Vector2(-hw, hw))
	# columns of the front, and which of them are balconies
	var cols: Array[Dictionary] = []
	for r in runs.size():
		var run := runs[r]
		if run.y - run.x < 1.8:
			continue
		var n := maxi(1, roundi((run.y - run.x) / 3.6))
		var cw := (run.y - run.x) / n
		for i in n:
			cols.append({"x": run.x + (i + 0.5) * cw, "w": cw, "run": r, "balcony": false})
	var count := cols.size()
	for i in count:
		var end: bool = i == 0 or i == count - 1
		cols[i].balcony = style == BANDS or (style == ENDS and end) or (style == MIDDLE and (not end if count > 2 else i == 0))
	# neighbouring balconies join into one segment
	var segs: Array[Vector2] = []
	var last := -1
	for c in cols:
		if not c.balcony:
			last = -1
			continue
		var a: float = c.x - c.w * 0.5
		var b: float = c.x + c.w * 0.5
		if last == c.run:
			segs[segs.size() - 1].y = b
		else:
			segs.append(Vector2(a, b))
		last = c.run
	var m := f.shell
	var base := fh if f.yard > 0.0 else 0.0
	var side := "side_%d" % (hash(f.bd.seed_v) % 3)
	m.tile("flats", Vector2(3.6, fh), Vector2.ZERO, false, true, side)
	for run in runs:
		# one repeat of the tile to each column of the run
		var n := maxi(1, roundi((run.y - run.x) / 3.6))
		var cw := (run.y - run.x) / n
		m.tile("flats", Vector2(cw, fh), Vector2(-run.x, 0), false, true, side)
		if run.y - run.x < 1.8:
			m.tile("plaster", Vector2(2, 2))
		m.box(Vector3((run.x + run.y) * 0.5, (base + f.h) * 0.5, -f.d * 0.5), Vector3(run.y - run.x, f.h - base, f.d), f.wall, Basis.IDENTITY, base < 1.0)
	m.tile("plaster", Vector2(2, 2))
	if sw > 0.0:
		m.box(Vector3(sx, f.h * 0.5, -(f.d + RECESS) * 0.5), Vector3(sw, f.h, f.d - RECESS), Areas.shade(f.wall, 0.66), Basis.IDENTITY, true)
	if f.yard > 0.0:
		# the stilts: a dark wall at the back of the parking and columns in front
		m.box(Vector3(0, fh * 0.5, -(f.d + PARK) * 0.5), Vector3(f.w - 0.04, fh, f.d - PARK), Areas.shade(f.wall, 0.3))
		m.face(Vector3(hw, fh, -PARK), Vector3(hw, fh, 0), Vector3(-hw, fh, 0), Vector3(-hw, fh, -PARK), Areas.shade(f.wall, 0.5))
		var n := maxi(1, roundi(f.w / 3.6))
		for i in n + 1:
			var px := clampf(-hw + i * f.w / n, -hw + 0.21, hw - 0.21)
			_post(m, px, 0.0, fh, -0.42, 0.0, 0.42, Areas.shade(f.wall, 0.92))
		m.box(Vector3(0, fh + 0.02, 0.04), Vector3(f.w, 0.3, 0.08), Areas.shade(f.wall, 0.82))
	# balcony floors: front of the parapet and underside of the slab
	for seg in segs:
		var height := 0.14 if railed else 0.98
		for fl in range(1, f.floors):
			var y := fl * fh
			m.face(Vector3(seg.x, y, out), Vector3(seg.y, y, out), Vector3(seg.y, y + height, out), Vector3(seg.x, y + height, out), col)
			m.face(Vector3(seg.y, y, 0), Vector3(seg.y, y, out), Vector3(seg.x, y, out), Vector3(seg.x, y, 0), Areas.shade(col, 0.62))
		# end walls
		var y0 := fh
		var top := f.h + 0.15
		for ex: float in [seg.x + 0.09, seg.y - 0.09]:
			_post(m, ex, y0, top, 0.0, out + 0.01, 0.18, Areas.shade(f.wall, 0.96))
		# a lid over the top balcony
		m.face(Vector3(seg.x, f.h, out), Vector3(seg.y, f.h, out), Vector3(seg.y, f.h + 0.15, out), Vector3(seg.x, f.h + 0.15, out), Areas.shade(f.wall, 0.86))
		m.face(Vector3(seg.y, f.h, 0), Vector3(seg.y, f.h, out), Vector3(seg.x, f.h, out), Vector3(seg.x, f.h, 0), Areas.shade(f.wall, 0.6))
	# roof: parapet, stair room over the stairs, lift room
	var cap := Areas.shade(f.wall, 0.88)
	m.box(Vector3(0, f.h + 0.45, -0.12), Vector3(f.w, 0.9, 0.24), cap)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * (hw - 0.12), f.h + 0.45, -f.d * 0.5), Vector3(0.24, 0.9, f.d), cap)
	var rx := clampf(sx, -hw + 1.5, hw - 1.5)
	var tall := 2.6 + 0.4 * ((hs >> 8) % 3)
	m.box(Vector3(rx, f.h + tall * 0.5, -2.2), Vector3(minf(3.0, f.w - 0.6), tall, 3.0), Areas.shade(f.wall, 1.02))
	var lx := -rx * 0.6 if absf(rx) > 1.0 else hw * 0.55
	m.box(Vector3(clampf(lx, -hw + 1.2, hw - 1.2), f.h + 0.9, -f.d * 0.55), Vector3(2.0, 1.8, 2.2), Areas.shade(f.wall, 0.94))
	m.tile()
	return {"style": style, "out": out, "col": col, "railed": railed, "cols": cols, "segs": segs, "stair_x": sx, "stair_w": sw}


## A flat textured panel standing at z: two triangles where a box takes ten.
static func _pane(m: MeshBuilder, tile: String, x: float, y: float, width: float, height: float, z: float, col: Color) -> void:
	# one repeat over the panel, its top row at the top
	m.tile(tile, Vector2(width, height), Vector2(0, height))
	m.face(Vector3(x - width * 0.5, y, z), Vector3(x + width * 0.5, y, z), Vector3(x + width * 0.5, y + height, z), Vector3(x - width * 0.5, y + height, z), col)
	m.tile()
