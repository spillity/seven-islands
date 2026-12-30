extends RefCounted
## The narrow old house of the bazaar: a plinth step, shops wide open to the
## street, and painted timber balconies on carved brackets above, with louvred
## shutters and scalloped eave boards. No two alike: a full-width gallery, a
## boxed-out louvred bay, or one balcony in the middle. A tiled roof or a flat
## one with a tin or tarp shed.

const GALLERY := 0      ## balcony across the whole front on every floor
const BAY := 1          ## enclosed louvred bays, boxed out
const CENTRE := 2       ## one balcony in the middle, windows either side


static func build(f: Facade) -> void:
	var s := _shape(f)
	var fh := Facade.FLOOR_H
	var det := f.detail
	var out: float = s.out
	var paint: Color = s.paint
	var frame := f.wood
	var hs := hash(f.bd.seed_v + 21)
	# the plinth step and the shops
	det.tile("stone", Vector2(1.2, 1.2))
	det.box(Vector3(0, 0.14, 0.27), Vector3(f.w, 0.28, 0.54), Areas.shade(f.trim, 0.72))
	det.tile()
	f.set_bays(4.0 if f.w > 11.0 else 3.0)
	f.shops(0.9)
	for fl in range(1, f.floors):
		var y := fl * fh
		var top: bool = fl == f.floors - 1
		for deck: Dictionary in s.decks:
			if deck.fl != fl:
				continue
			# every so often a floor of the gallery is shuttered in
			var closed: bool = s.style == GALLERY and fl > 1 and (hs >> fl) & 3 == 0
			_balcony(f, deck.x, y, deck.w, out, paint, fl, closed, top and s.tiled)
		for bay: Dictionary in s.boxes:
			if bay.fl != fl:
				continue
			_shutters(f, bay.x, y, bay.w, out - 0.1, paint)
			if fl == s.first_box:
				_brackets(f, bay.x, y + 0.05, bay.w, out - 0.1)
				_eave(f, bay.x, y + 0.05, bay.w, out - 0.08, 0.3)
		# louvred doors and windows on the wall behind and beside
		for run: Vector2 in _wall_runs(f, s, fl):
			var len := run.y - run.x
			if len < 0.85:
				continue
			var n := maxi(1, roundi(len / (2.6 if f.w > 11.0 else 1.7)))
			var step := len / n
			var behind: bool = s.style == GALLERY or (s.style == CENTRE and absf(run.x + run.y) < 0.1) or (s.style == BAY and fl < s.first_box)
			for i in n:
				var cx := run.x + (i + 0.5) * step
				var ww := minf(1.15, step - 0.3)
				var sill := 0.16 if behind else 0.85
				var wh := 2.35 if behind else 1.6
				_pane(det, "white", cx, y + sill - 0.07, ww + 0.16, wh + 0.14, 0.025, frame)
				_pane(det, "win_louvre", cx, y + sill, ww, wh, 0.04, paint)
				if not behind:
					# a little hood over the window
					_hood(f, det, cx, y + 2.75, ww + 0.45, 0.55, 0.3)
		if f.chance("ac") and s.style != GALLERY:
			f.ac(f.w * 0.5 - 0.55, y + 0.5)
	# washing strung from the open balconies
	for deck: Dictionary in s.decks:
		if deck.fl < f.floors - 1 and f.chance("laundry"):
			f.laundry(deck.x - deck.w * 0.4, deck.fl * fh + 2.25, out - 0.22, deck.w * 0.7)
	# corner boards, the joints between one house and the next
	for sx: float in [-1.0, 1.0]:
		det.box(Vector3(sx * (f.w * 0.5 - 0.09), (fh + f.h) * 0.5, 0.06), Vector3(0.18, f.h - fh, 0.12), Areas.shade(f.wall, 0.78))
	f.stains()
	f.spots.append({"k": "roof", "h": f.h, "w": f.w, "d": f.d, "wall": f.wall})


static func far(f: Facade) -> void:
	_shape(f)


## The outline: walls, balcony floors, boxed bays and the roof. Returns where
## the balconies and bays are, for build().
static func _shape(f: Facade) -> Dictionary:
	var fh := Facade.FLOOR_H
	var hs := hash(f.bd.seed_v + 1)
	var style := hs % 3
	var tiled := hash(f.bd.seed_v + 2) % 2 == 0
	var out := 0.9 + 0.15 * (hash(f.bd.seed_v + 3) % 3)
	var lift := 0.16 + 0.07 * (hash(f.bd.seed_v + 4) % 3)
	var paint := f.wood.lerp(f.trim, lift * 0.4).lightened(lift * 0.8)
	f.set_bays(2.3)
	f.body("bay_louvre")
	var decks: Array[Dictionary] = []
	var boxes: Array[Dictionary] = []
	var first_box := 1
	var low_gallery := style == BAY and f.floors > 3 and (hs >> 8) % 2 == 0
	if low_gallery:
		first_box = 2
		decks.append({"fl": 1, "x": 0.0, "w": f.w})
	for fl in range(1, f.floors):
		if style == GALLERY:
			decks.append({"fl": fl, "x": 0.0, "w": f.w})
		elif style == CENTRE:
			var cw := clampf(f.w * 0.55, 2.8, f.w - 1.6)
			# the first floor often runs the whole width
			decks.append({"fl": fl, "x": 0.0, "w": f.w if fl == 1 and (hs >> 9) % 2 == 0 else cw})
		elif fl >= first_box:
			if f.w > 11.0:
				for sx: float in [-1.0, 1.0]:
					boxes.append({"fl": fl, "x": sx * f.w * 0.25, "w": f.w * 0.32})
			else:
				var bw := clampf(f.w * 0.62, 3.0, f.w - 1.2)
				var shift := ((hs >> 10) % 3 - 1) * (f.w - bw) * 0.5 * 0.6
				boxes.append({"fl": fl, "x": shift, "w": bw})
	var m := f.shell
	for deck in decks:
		var y: float = deck.fl * fh
		m.tile("plaster", Vector2(2, 2))
		m.box(Vector3(deck.x, y + 0.07, out * 0.5), Vector3(deck.w, 0.14, out), Areas.shade(f.wood, 1.15))
		m.tile()
		_under(m, deck.x, y, deck.w, out, Areas.shade(f.wood, 0.85))
	for bay in boxes:
		var y: float = bay.fl * fh
		m.tile("plaster", Vector2(2, 2))
		m.box(Vector3(bay.x, y + 1.52, (out - 0.1) * 0.5), Vector3(bay.w, 2.94, out - 0.1), Areas.shade(paint, 0.82))
		m.tile()
		_under(m, bay.x, y + 0.05, bay.w, out - 0.1, Areas.shade(f.wood, 0.85))
		if bay.fl == f.floors - 1 and not tiled:
			_hood(f, m, bay.x, f.h + 0.3, bay.w + 0.3, out + 0.2, 0.45)
	# a flat-roofed house roofs its top balcony in tile
	if not tiled:
		for deck in decks:
			if deck.fl == f.floors - 1:
				_hood(f, m, deck.x, f.h + 0.25, deck.w, out + 0.25, 0.45)
	if tiled:
		f.tiled_roof(f.h, out + 0.3, 0.45)
	else:
		_flat_top(f, hs)
	return {"style": style, "tiled": tiled, "out": out, "paint": paint, "decks": decks, "boxes": boxes, "first_box": first_box}


## Parapet, and at the back half a shed of tin or tarpaulin on poles.
static func _flat_top(f: Facade, hs: int) -> void:
	var m := f.shell
	m.tile("plaster", Vector2(2, 2))
	m.box(Vector3(0, f.h + 0.35, -0.11), Vector3(f.w, 0.7, 0.22), Areas.shade(f.wall, 0.9))
	for sx: float in [-1.0, 1.0]:
		m.box(Vector3(sx * (f.w * 0.5 - 0.11), f.h + 0.35, -f.d * 0.5), Vector3(0.22, 0.7, f.d), Areas.shade(f.wall, 0.86))
	m.tile()
	var sw := f.w * (0.55 + 0.1 * ((hs >> 12) % 4))
	var x := ((hs >> 14) % 3 - 1) * (f.w - sw) * 0.5 * 0.9
	var z0 := -1.0 - ((hs >> 16) % 3) * 0.8
	var z1 := maxf(z0 - 3.4, -f.d + 0.3)
	var tin: bool = (hs >> 18) % 2 == 0
	var col := Areas.shade(f.trim, 0.62) if tin else Palette.TARP
	m.tile("metal" if tin else "tarp", Vector2(1.2, 1.2))
	m.face(Vector3(x - sw * 0.5, f.h + 2.6, z0), Vector3(x + sw * 0.5, f.h + 2.6, z0),
		Vector3(x + sw * 0.5, f.h + 1.9, z1), Vector3(x - sw * 0.5, f.h + 1.9, z1), col, true)
	m.tile()
	for sx: float in [-1.0, 1.0]:
		m.box(Vector3(x + sx * (sw * 0.5 - 0.08), f.h + 1.3, z0 - 0.08), Vector3(0.1, 2.6, 0.1), f.wood)
	if (hs >> 20) % 3 != 0:
		m.tile("plaster", Vector2(2, 2))
		m.box(Vector3(-x * 0.5, f.h + 1.0, z1 - 0.9), Vector3(minf(2.6, f.w - 0.8), 2.0, 1.8), Areas.shade(f.wall, 0.95))
		m.tile()


## The underside of something standing out from the wall.
static func _under(m: MeshBuilder, x: float, y: float, width: float, out: float, col: Color) -> void:
	var hw := width * 0.5
	m.face(Vector3(x + hw, y, 0), Vector3(x + hw, y, out), Vector3(x - hw, y, out), Vector3(x - hw, y, 0), col)


## A short tiled roof from the wall: its wall edge at y, the outer edge `drop`
## lower. Never past the sides of the house.
static func _hood(f: Facade, m: MeshBuilder, x: float, y: float, width: float, out: float, drop: float) -> void:
	var x0 := maxf(x - width * 0.5, -f.w * 0.5)
	var x1 := minf(x + width * 0.5, f.w * 0.5)
	m.tile("roof_tile", Vector2(1.6, 1.6))
	m.face(Vector3(x0, y - drop, out), Vector3(x1, y - drop, out), Vector3(x1, y, 0.04), Vector3(x0, y, 0.04), f.roof)
	m.tile()
	m.face(Vector3(x1, y - drop - 0.02, out), Vector3(x0, y - drop - 0.02, out), Vector3(x0, y - 0.02, 0.04), Vector3(x1, y - 0.02, 0.04), Areas.shade(f.wood, 0.9))


## The stretches of bare wall on a floor, as (from, to) in x.
static func _wall_runs(f: Facade, s: Dictionary, fl: int) -> Array[Vector2]:
	var hw := f.w * 0.5 - 0.15
	var runs: Array[Vector2] = []
	var x := -hw
	for bay: Dictionary in s.boxes:
		if bay.fl == fl:
			runs.append(Vector2(x, bay.x - bay.w * 0.5))
			x = bay.x + bay.w * 0.5
	if x > -hw:
		runs.append(Vector2(x, hw))
		return runs
	for deck: Dictionary in s.decks:
		if deck.fl == fl and deck.w < f.w - 0.1:
			return [Vector2(-hw, -deck.w * 0.5), Vector2(-deck.w * 0.5 + 0.1, deck.w * 0.5 - 0.1), Vector2(deck.w * 0.5, hw)]
	return [Vector2(-hw, hw)]


## Carved brackets: a slanting strut and a hanging knob at each end of it.
static func _brackets(f: Facade, x: float, y: float, width: float, out: float) -> void:
	var n := maxi(2, roundi(width / (3.6 if f.w > 11.0 else 2.2)) + 1)
	for i in n:
		var px := x - width * 0.5 + 0.12 + (width - 0.24) * i / (n - 1)
		f.detail.beam(Vector3(px, y - 0.7, 0.04), Vector3(px, y - 0.04, out - 0.18), 0.13, f.wood)
		f.detail.box(Vector3(px, y - 0.5, 0.08), Vector3(0.18, 0.55, 0.16), Areas.shade(f.wood, 1.25))


## The scalloped board hanging under an edge.
static func _eave(f: Facade, x: float, y: float, width: float, z: float, height: float) -> void:
	var hw := width * 0.5
	f.cut.tile("eave", Vector2(0.7, height), Vector2(0, height))
	# the tile's rows are measured from the bottom of the board
	f.cut.face(Vector3(x - hw, y - height, z), Vector3(x + hw, y - height, z), Vector3(x + hw, y, z), Vector3(x - hw, y, z), Areas.shade(f.trim, 1.0), true)
	f.cut.tile()


## An open balcony on its floor slab: brackets, eave board, railing and posts.
## `closed` fills it with shutters.
static func _balcony(f: Facade, x: float, y: float, width: float, out: float, paint: Color, floor_i: int, closed: bool, under_eave: bool) -> void:
	var fh := Facade.FLOOR_H
	var det := f.detail
	_brackets(f, x, y, width, out)
	_eave(f, x, y, width, out + 0.01, 0.22 if floor_i == 1 else 0.34)
	var n := maxi(2, roundi(width / (3.0 if f.w > 11.0 else 1.9)) + 1)
	var post_h := fh - (0.2 if under_eave else 0.1)
	for i in n:
		var px := x - width * 0.5 + 0.07 + (width - 0.14) * i / (n - 1)
		det.box(Vector3(px, y + 0.14 + (post_h - 0.14) * 0.5, out - 0.07), Vector3(0.12, post_h - 0.14, 0.12), f.wood)
	det.box(Vector3(x, y + 2.7, out - 0.07), Vector3(width, 0.14, 0.1), f.wood)
	if closed:
		det.box(Vector3(x, y + 0.57, out - 0.09), Vector3(width, 0.86, 0.06), Areas.shade(paint, 0.85))
		_shutters(f, x, y, width, out - 0.12, paint)
	else:
		f.cut.tile("railing", Vector2(0.45, 0.92), Vector2(0, -0.14))
		f.cut.box(Vector3(x, y + 0.6, out - 0.05), Vector3(width, 0.92, 0.02), paint.lightened(0.35), Basis.IDENTITY, false, false)
		f.cut.tile()
		det.box(Vector3(x, y + 1.08, out - 0.06), Vector3(width, 0.09, 0.11), paint)
		f.spots.append({"k": "balcony", "x": x, "y": y + 0.14, "w": width, "z": out * 0.5, "f": floor_i})


## A row of tall louvred panels across an enclosed front, standing at z.
static func _shutters(f: Facade, x: float, y: float, width: float, z: float, paint: Color) -> void:
	var n := clampi(roundi(width / (1.2 if f.w > 11.0 else 0.85)), 2, 12)
	var step := (width - 0.12) / n
	for i in n:
		var cx := x - width * 0.5 + 0.06 + (i + 0.5) * step
		_pane(f.detail, "win_louvre", cx, y + 1.02, step - 0.08, 1.55, z + 0.05, paint.lightened(0.3 if i % 3 == 1 else 0.15))
	f.detail.box(Vector3(x, y + 0.96, z + 0.07), Vector3(width, 0.1, 0.12), f.wood)
	f.detail.box(Vector3(x, y + 2.66, z + 0.07), Vector3(width, 0.1, 0.12), f.wood)


## A flat textured panel standing at z: two triangles where a box takes ten.
static func _pane(m: MeshBuilder, tile: String, x: float, y: float, width: float, height: float, z: float, col: Color) -> void:
	# one repeat over the panel, its top row at the top
	m.tile(tile, Vector2(width, height), Vector2(0, height))
	m.face(Vector3(x - width * 0.5, y, z), Vector3(x + width * 0.5, y, z), Vector3(x + width * 0.5, y + height, z), Vector3(x - width * 0.5, y + height, z), col)
	m.tile()
