class_name Facade
extends RefCounted
## One building being drawn, and the parts every building type shares: walls,
## windows, shops, galleries, cages, roofs, compound walls. Each building type
## is a file in this folder with `static func build(f: Facade)` and
## `static func far(f: Facade)` (its shape past DETAIL_RANGE, shell only).
##
## Building frame: the front wall is the plane z = 0 and faces +Z, the street
## is at +Z, the building runs back to z = -d, x runs from -w/2 to w/2, y = 0
## is the ground. Where things go:
##   shell   walls, roofs, anything that makes the outline; always drawn
##   detail  windows, balconies, shops, gates; hidden past 115 m
##   cut     see-through tiles only (railings, leaves); hidden past 105 m
##   boards  painted shop signs (SignTiles)
##   fronts  open shop fronts (ShopTiles), see shop_front()
## Budget: about 900 triangles for a normal building, 1500 for a big one.

## Sun and rain on the shop boards.
## Painted bands the boards hang on.
## Window frames are drawn white; soot and shade take them down.
const SASH := Color(0.70, 0.66, 0.62)
const BAND_WEAR := [Color(0.52, 0.16, 0.13), Color(0.66, 0.43, 0.14), Color(0.34, 0.20, 0.32), Color(0.20, 0.30, 0.34)]
const SIGN_WEAR := [Color(0.95, 0.90, 0.84), Color(0.84, 0.76, 0.70), Color(0.90, 0.78, 0.66), Color(0.78, 0.72, 0.74)]
const FLOOR_H := BlockGenerator.FLOOR_H
const WHITE := Color(0.96, 0.96, 0.96)

var bd: BlockGenerator.Building
var w: float
var d: float
var floors: int
var h: float                 ## floors * FLOOR_H, the top of the walls
var yard: float              ## metres of front yard, 0 when the front is on the footpath
var ar: Dictionary           ## the area's rules (Areas)
var rng: RandomNumberGenerator
var wall: Color
var trim: Color
var wood: Color
var roof: Color
var bays: int
var bay_w: float
var shell: MeshBuilder
var detail: MeshBuilder
var cut: MeshBuilder
var boards: MeshBuilder
var fronts: MeshBuilder
var spots: Array             ## places for people and pots, see StreetLife.dress_building


static func make(b: BlockGenerator.Building, area: Dictionary, r: RandomNumberGenerator, s: MeshBuilder, de: MeshBuilder, cu: MeshBuilder, bo: MeshBuilder, fr: MeshBuilder, sp: Array) -> Facade:
	var f := Facade.new()
	f.bd = b
	f.w = b.width
	f.d = b.depth
	f.floors = b.floors
	f.h = b.floors * FLOOR_H
	f.yard = b.yard
	f.ar = area
	f.rng = r
	f.shell = s
	f.detail = de
	f.cut = cu
	f.boards = bo
	f.fronts = fr
	f.spots = sp
	# limewash pulls pale paint to ochre; two in five houses were repainted
	# since and still show the area's own greens, blues and pinks
	f.wall = Areas.wall(area, b.seed_v)
	if hash(b.seed_v + 61) % 5 < 2:
		f.wall = f.wall.lerp(Areas._wall(area, b.seed_v), 0.85)
	var hs := hash(b.seed_v + 17)
	f.trim = Areas.sooty(area.trim[hs % area.trim.size()])
	f.wood = Areas.sooty(area.wood[(hs >> 6) % area.wood.size()])
	f.roof = Areas.shade(area.roof, 0.88 + 0.24 * float((hs >> 12) & 0xFF) / 255.0)
	f.set_bays(3.6)
	return f


## Splits the front into equal bays of about `about` metres.
func set_bays(about: float) -> void:
	bays = maxi(1, roundi(w / about))
	bay_w = w / bays


func bay_x(i: int) -> float:
	return -w * 0.5 + (i + 0.5) * bay_w


func chance_at(key: String, pick: int) -> bool:
	return float(pick % 97) / 97.0 < float(ar.get(key, 0.0))


func chance(key: String) -> bool:
	return rng.randf() < float(ar[key])


# ------------------------------------------------------------------- walls

## The main block: a `front` bay tile (bay_plain, bay_arch, bay_band,
## bay_louvre, curtain, ribbon, flats) repeated once per bay and floor, so
## the windows still show far away; the sides and back get plain windows.
func body(front := "bay_plain", y0 := 0.0, y1 := -1.0, inset := 0.0, side := "") -> void:
	var top := h if y1 < 0.0 else y1
	shell.tile(front, Vector2(bay_w, FLOOR_H), Vector2(w * 0.5, 0), false, true, side if side != "" else "side_%d" % (hash(bd.seed_v) % 3))
	shell.box(Vector3(0, (y0 + top) * 0.5, -d * 0.5), Vector3(w - inset * 2.0, top - y0, d - inset * 2.0), wall, Basis.IDENTITY, y0 < 1.0)
	shell.tile()
	if y0 < 1.0 and inset == 0.0:
		dress_sides(top)


## Slab lines, a pipe and air conditioners on the side walls that stand free.
func dress_sides(top: float) -> void:
	if bd.open_left:
		_side_wall(-1.0, top)
	if bd.open_right:
		_side_wall(1.0, top)


## Washing on a rod out of a side window: cloths hang from it along the wall.
func _side_washing(x: float, side: float, z: float, y: float, pick: int) -> void:
	var xo := x + side * 0.42
	detail.face(Vector3(xo, y - 0.03, z), Vector3(xo, y - 0.03, z - side * 2.3), Vector3(xo, y + 0.01, z - side * 2.3), Vector3(xo, y + 0.01, z), Color(0.16, 0.15, 0.14), true)
	for k in 4:
		var long := 0.55 + 0.13 * ((pick >> (k * 2)) % 5)
		var a := z - side * (0.08 + k * 0.56)
		detail.tile("laundry_%d" % ((pick >> (k + 4)) % 6), Vector2.ONE, Vector2.ZERO, true)
		detail.face(Vector3(xo, y - long, a), Vector3(xo, y - long, a - side * 0.48), Vector3(xo, y, a - side * 0.48), Vector3(xo, y, a), Color(0.86, 0.82, 0.78), true)
	detail.tile()


## What gives a bare side wall some depth: slab lines, a drain pipe and a few
## air conditioners with their rust. Picks by seed, so `rng` stays in step.
func _side_wall(side: float, top: float) -> void:
	var x := side * w * 0.5
	var pick := hash(bd.seed_v * 7 + int(side))
	detail.tile("plaster", Vector2(2, 2))
	for fl in range(1, ceili(top / FLOOR_H - 0.1)):
		# only the edge and the top show from the street and the roofs
		var ya := fl * FLOOR_H - 0.07
		var a := Vector3(x + side * 0.2, ya, 0.0 if side > 0.0 else -d)
		var b := Vector3(x + side * 0.2, ya, -d if side > 0.0 else 0.0)
		var up := Vector3(0, 0.14, 0)
		var back := Vector3(-side * 0.2, 0, 0)
		detail.face(a, b, b + up, a + up, Areas.shade(wall, 0.80))
		detail.face(a + back, b + back, b, a, Areas.shade(wall, 0.42))
	detail.tile()
	var pz := -d * (0.12 if pick % 2 == 0 else 0.86)
	detail.box(Vector3(x + side * 0.14, top * 0.5, pz), Vector3(0.13, top, 0.13), Color(0.20, 0.18, 0.17))
	if chance_at("laundry", pick):
		var lf := 1 + (pick >> 9) % maxi(1, floors - 1)
		if lf * FLOOR_H + 2.0 < top:
			_side_washing(x, side, -d * 0.5 + side * 1.1, lf * FLOOR_H + 0.62, pick >> 4)
	for k in 1 + (pick >> 3) % 2:
		var fl := 1 + (pick >> (5 + k * 3)) % maxi(1, floors - 1)
		var z := -d * (0.28 + 0.22 * k)
		if fl * FLOOR_H + 1.0 > top:
			continue
		var y := fl * FLOOR_H + 0.62
		detail.tile("ac", Vector2.ONE, Vector2.ZERO, true, false)
		detail.box(Vector3(x + side * 0.24, y, z), Vector3(0.48, 0.55, 0.8), Color(0.86, 0.82, 0.76))
		detail.tile()
		var rz := Vector3(0, 0, -0.15 * side)
		var rust := Vector3(x + side * 0.02, y - 1.7, z + 0.1)
		detail.face(rust - rz * 0.4, rust + rz * 0.4, rust + rz + Vector3(0, 1.45, 0), rust - rz + Vector3(0, 1.45, 0), Areas.shade(wall, 0.55))


## A flat box on the front: a ledge, a slab, a pilaster. x, y are its centre,
## `out` how far it stands out from the wall.
func ledge(x: float, y: float, width: float, height: float, out: float, col: Color, m: MeshBuilder = null) -> void:
	var b := detail if m == null else m
	b.tile("plaster", Vector2(2, 2))
	b.box(Vector3(x, y, out * 0.5), Vector3(width, height, out), col)
	b.tile()


## Painted shade on the front wall under a slab whose underside is at `y`:
## darkest against the slab, gone `drop` metres down. Two triangles.
func shade_under(x: float, y: float, width: float, drop := 0.55) -> void:
	# match the darkening `body` paints towards the ground
	var foot := func(at: float) -> Color:
		return Areas.shade(wall, lerpf(0.72, lerpf(0.72, 1.0, minf(h / 5.0, 1.0)), clampf(at / h, 0.0, 1.0)))
	var x0 := x - width * 0.5
	var x1 := x + width * 0.5
	detail.tile("plaster", Vector2(2, 2))
	detail.face(Vector3(x0, y - drop, 0.012), Vector3(x1, y - drop, 0.012), Vector3(x1, y, 0.012), Vector3(x0, y, 0.012), wall)
	var n := detail.colors.size()
	var low: Color = foot.call(y - drop)
	var high := Areas.shade(foot.call(y), 0.55)
	detail.colors[n - 4] = low
	detail.colors[n - 3] = low
	detail.colors[n - 2] = high
	detail.colors[n - 1] = high
	detail.tile()


## Dark monsoon streaks down the wall under the roof line.
func stains() -> void:
	if not chance("stain"):
		return
	for i in rng.randi_range(1, 3):
		var x := rng.randf_range(-w * 0.45, w * 0.45)
		var l := rng.randf_range(1.2, minf(h * 0.5, 5.0))
		detail.tile("plaster", Vector2(1, 2))
		detail.box(Vector3(x, h - l * 0.5, 0.006), Vector3(rng.randf_range(0.25, 0.7), l, 0.012), Areas.shade(wall, 0.74))
	detail.tile()


# ----------------------------------------------------------------- windows

## A window or door tile (win_deco, win_arch, win_louvre, win_slide, win_0..9)
## on the wall, centre x, sill at y.
func window(tile: String, x: float, y: float, width: float, height: float, col := SASH, z := 0.0) -> void:
	detail.tile(tile, Vector2.ONE, Vector2.ZERO, true, true)
	detail.box(Vector3(x, y + height * 0.5, z + 0.03), Vector3(width, height, 0.06), col)
	detail.tile()


## Box grille with things kept in it, in front of a window.
func cage(x: float, y: float, width: float, floor_i: int) -> void:
	cut.tile("railing", Vector2(0.5, 0.6))
	cut.box(Vector3(x, y + 0.85, 0.36), Vector3(width, 1.7, 0.7), Color(0.85, 0.85, 0.85), Basis.IDENTITY, false, false)
	cut.tile()
	detail.box(Vector3(x, y - 0.02, 0.36), Vector3(width, 0.06, 0.72), Palette.GRILLE)
	spots.append({"k": "grille", "x": x, "y": y + 0.01, "w": width, "f": floor_i})


func ac(x: float, y: float) -> void:
	detail.tile("ac", Vector2.ONE, Vector2.ZERO, true, true)
	detail.box(Vector3(x, y, 0.3), Vector3(0.8, 0.55, 0.6), WHITE)
	detail.tile()


# --------------------------------------------------------------- balconies

## Slab with a railing. `rail`: a cutout tile (railing, rail_deco), or "" for
## a solid parapet in `col`.
func balcony(x: float, y: float, width: float, out: float, rail: String, col: Color, floor_i: int) -> void:
	detail.tile("plaster", Vector2(2, 2))
	detail.box(Vector3(x, y + 0.07, out * 0.5), Vector3(width, 0.14, out), Areas.shade(col, 0.92))
	if rail == "":
		detail.box(Vector3(x, y + 0.55, out - 0.06), Vector3(width, 0.85, 0.1), col)
	else:
		cut.tile(rail, Vector2(1.0, 0.9), Vector2(0, -0.12))
		cut.box(Vector3(x, y + 0.58, out - 0.03), Vector3(width, 0.9, 0.03), Color(0.9, 0.9, 0.9), Basis.IDENTITY, false, false)
		cut.tile()
	detail.tile()
	spots.append({"k": "balcony", "x": x, "y": y + 0.14, "w": width, "z": out * 0.5, "f": floor_i})


## Open corridor along a whole floor: slab, posts, railing and brackets.
## `col` paints the posts and railing. Washing hangs by the area's `laundry`.
func gallery(y: float, out: float, col: Color, floor_i: int, x := 0.0, width := -1.0, timber := true) -> void:
	var gw := w if width < 0.0 else width
	detail.tile("plaster", Vector2(2, 2))
	detail.box(Vector3(x, y + 0.08, out * 0.5), Vector3(gw, 0.16, out), Areas.shade(wall, 0.84))
	detail.tile()
	shade_under(x, y, gw, 0.6)
	cut.tile("railing", Vector2(0.8, 0.95), Vector2(0, -0.14))
	cut.box(Vector3(x, y + 0.62, out - 0.05), Vector3(gw, 0.95, 0.03), Areas.shade(col, 2.4) if timber else WHITE, Basis.IDENTITY, false, false)
	cut.tile()
	detail.box(Vector3(x, y + 1.1, out - 0.05), Vector3(gw, 0.08, 0.1), col)
	var n := maxi(2, roundi(gw / 2.8) + 1)
	for i in n:
		var px := x - gw * 0.5 + 0.08 + (gw - 0.16) * i / (n - 1)
		detail.box(Vector3(px, y + FLOOR_H * 0.5 + 0.05, out - 0.06), Vector3(0.13, FLOOR_H - 0.1, 0.13), col)
	if chance("laundry"):
		laundry(x + rng.randf_range(-0.3, 0.1) * gw, y + 2.15, out - 0.22, minf(gw * 0.45, 5.0))
	spots.append({"k": "gallery", "y": y + 0.16, "w": gw, "z": out * 0.5, "f": floor_i})


## A line of washing, from x to x + length.
func laundry(x: float, y: float, z: float, length: float) -> void:
	var x1 := minf(x + length, w * 0.5 - 0.1)
	var px := maxf(x, -w * 0.5 + 0.4)
	if x1 - px < 1.0:
		return
	detail.beam(Vector3(px - 0.2, y, z), Vector3(x1, y, z), 0.02, Palette.WIRE)
	while px < x1 - 0.5:
		var cw := rng.randf_range(0.4, 0.8)
		var ch := rng.randf_range(0.6, 1.1)
		detail.tile("laundry_%d" % (rng.randi() % 6), Vector2.ONE, Vector2.ZERO, true)
		detail.box(Vector3(px + cw * 0.5, y - ch * 0.5, z), Vector3(cw, ch, 0.03), WHITE)
		px += cw + rng.randf_range(0.05, 0.5)
	detail.tile()


# ------------------------------------------------------------ ground floor

## A row of shops, one per bay: open or shuttered fronts, a painted board
## over each, awnings by the area's `awning`. `z` stands the fronts out.
func shops(open_share := 0.6, z := 0.0, from_bay := 0, to_bay := -1) -> void:
	var last := bays if to_bay < 0 else to_bay
	# the board band: bare worn paint wherever no shop has hung its sign
	if last > from_bay and float(ar.get("sign", 0.0)) > 0.3:
		var x0 := bay_x(from_bay) - bay_w * 0.5
		var x1 := bay_x(last - 1) + bay_w * 0.5
		detail.tile("plaster", Vector2(1.5, 1.0))
		var zf := z + 0.13
		detail.face(Vector3(x0, 2.64, zf), Vector3(x1, 2.64, zf), Vector3(x1, 3.6, zf), Vector3(x0, 3.6, zf), BAND_WEAR[absi(hash(bd.seed_v + 5)) % BAND_WEAR.size()])
		detail.tile()
	for i in range(from_bay, last):
		var cx := bay_x(i)
		var open := rng.randf() < open_share
		var trade := trade_at(cx)
		if open:
			trade = shop_front(cx, 0.0, bay_w - 0.4, 2.6, z + 0.03)
		else:
			shutter(cx, 0.0, bay_w - 0.4, 2.6, z + 0.03)
		detail.tile("plaster", Vector2(1, 2))
		detail.box(Vector3(cx - bay_w * 0.5 + 0.1, 1.3, z + 0.08), Vector3(0.2, 2.6, 0.16), wood)
		detail.tile()
		var spot := {"k": "shop", "x": cx, "w": bay_w, "open": open, "z": z, "t": trade}
		spots.append(spot)
		if chance("sign"):
			spot.sign = sign_board(trade, cx, 2.65, bay_w - 0.06, z + 0.12)
			if ar.get("sign_stack", 0) and rng.randf() < 0.6:
				sign_board(trade, cx + rng.randf_range(-0.2, 0.2), 3.65, bay_w * 0.75, z + 0.2)
		if open and chance("awning"):
			awning(cx, 2.6, bay_w - 0.15, rng.randf_range(1.3, 1.9), z)


## An open shop seen from the street, bottom at y. Its trade is one of the
## area's `trades`; most shops near each other share one, as trade lanes do.
func shop_front(x: float, y: float, width: float, height: float, z := 0.03) -> String:
	var list: Array = ar.trades
	var t: String = list[hash(bd.lane) % list.size()] if rng.randf() < 0.45 else list[rng.randi() % list.size()]
	fronts.tile_rect(ShopTiles.RECTS[t], Vector2.ONE, Vector2.ZERO, true, true)
	fronts.box(Vector3(x, y + height * 0.5, z), Vector3(width, height, 0.08), WHITE)
	return t


## A pulled-down steel shutter, bottom at y.
func shutter(x: float, y: float, width: float, height: float, z := 0.03) -> void:
	detail.tile("shutter", Vector2.ONE, Vector2.ZERO, true, true, "black")
	detail.box(Vector3(x, y + height * 0.5, z), Vector3(width, height, 0.08), Color(0.9, 0.88, 0.85))
	detail.tile()


## The trade behind a pulled-down shutter, without using up `rng`.
func trade_at(x: float) -> String:
	var list: Array = ar.trades
	return list[absi(hash(bd.seed_v * 13 + roundi(x * 7.0))) % list.size()]


## A painted board for a shop of this trade, at its own 4:1 shape, bottom at y.
## Returns the board's number in SignTiles.
func sign_board(trade: String, x: float, y: float, width: float, z := 0.12) -> int:
	var sh := clampf(width / 3.3, 0.55, 1.05)
	var own: Array = SignTiles.BY_TRADE[trade]
	# neighbours of one trade take different boards
	var idx: int = own[absi(hash(bd.seed_v) + floori((x + w * 0.5) / bay_w) + roundi(y)) % own.size()]
	boards.tile_rect(SignTiles.RECTS[idx], Vector2.ONE, Vector2.ZERO, true, true)
	var worn: Color = SIGN_WEAR[absi(hash(bd.seed_v + roundi(x * 7.0) + roundi(y * 3.0))) % SIGN_WEAR.size()]
	boards.box(Vector3(x, y + sh * 0.5, z), Vector3(width, sh, 0.12), worn)
	return idx


## Cloth or tarp awning sloping out over the footpath. It goes into `cut`
## (two-sided, so one face each), where the shader bellies the cloth, cuts the
## scallops and rolls the thing back to the wall as the camera comes under it:
## the vertex alpha says which part is which and the UVs say where on the
## awning (city_cutout.gdshader).
func awning(x: float, y: float, width: float, out: float, z := 0.0, col := Color(0, 0, 0, 0)) -> void:
	var c := col
	if c.a == 0.0:
		c = Palette.TARP if rng.randf() < 0.5 else Areas.shade(Palette.SIGNS[rng.randi() % Palette.SIGNS.size()], 0.9)
	var slope := Vector3(0, -0.6, out)
	bd.shades.append([Transform3D(Basis(Vector3.RIGHT, atan2(0.6, out)), Vector3(x, y - 0.2, z + out * 0.5)), Vector3(width, 0.12, slope.length())])
	# the cloth sags between its ribs and the hem hangs uneven
	var n := 3
	var lo := z + out
	var wall_a := 0.1 + minf(out - 0.05, 1.9) * 0.25    # metres in from the hem
	for k in n:
		var a := x + width * (float(k) / n - 0.5)
		var b := a + width / n
		var da := 0.0 if k == 0 else 0.13
		var db := 0.0 if k == n - 1 else 0.13
		var code := _awning_code(width / n, out)
		cut.tile("tarp", Vector2(1.0, 1.2), Vector2(0, code * 4.0 * 1.2))
		cut.face(Vector3(a, y - 0.42 - da, lo), Vector3(b, y - 0.42 - db, lo), Vector3(b, y + 0.1, z + 0.05), Vector3(a, y + 0.1, z + 0.05), c)
		_mark(x, [0.1, 0.1, wall_a, wall_a])
		cut.face(Vector3(a, y - 0.66 - da * 1.5, lo + 0.02), Vector3(b, y - 0.66 - db * 1.5, lo + 0.02),
			Vector3(b, y - 0.42 - db, lo), Vector3(a, y - 0.42 - da, lo), Areas.shade(c, 0.8))
		_mark(x, [0.65, 0.65, 0.65, 0.65])
	cut.tile()
	for s: float in [-0.48, 0.48]:
		var from := cut.verts.size()
		cut.beam(Vector3(x + width * s, y - 0.44, lo), Vector3(x + width * s, y - 0.95, z + 0.1), 0.05, wood)
		# a strut goes with its cloth, so it is marked as cloth is
		for i in range(from, cut.verts.size()):
			cut.normals[i] = Vector3.BACK
			cut.colors[i].a = 0.1 + clampf(lo - cut.verts[i].z, 0.0, 1.9) * 0.25
			cut.uvs[i] = Vector2(cut.verts[i].x - x, _awning_code(width / n, out) * 4.0)


## Rib spacing (cm) and reach (dm over 1 m) in one number, for the shader.
func _awning_code(seg: float, out: float) -> float:
	return roundf(seg * 100.0) + 200.0 * clampf(roundf(out * 10.0) - 10.0, 0.0, 30.0)


## Marks the four corners of the face just added to `cut`: `alpha` on each, and
## u as metres from the awning's middle at x (exact, however the edge tilts).
## The normal loses the lean the sag gives it: the shader reads which way the
## awning faces from it.
func _mark(x: float, alpha: Array) -> void:
	var from := cut.verts.size() - 4
	for i in 4:
		cut.colors[from + i].a = alpha[i]
		cut.uvs[from + i].x = cut.verts[from + i].x - x
		cut.normals[from + i] = Vector3(0.0, cut.normals[from + i].y, cut.normals[from + i].z).normalized()


## Building entrance: dark passage, frame and a small name board.
func entrance(x: float, width := 1.6, z := 0.0) -> void:
	detail.box(Vector3(x, 1.3, z + 0.03), Vector3(width, 2.6, 0.08), Color(0.13, 0.11, 0.10))
	for s: float in [-1.0, 1.0]:
		detail.box(Vector3(x + s * width * 0.5, 1.35, z + 0.1), Vector3(0.2, 2.7, 0.2), trim)
	detail.box(Vector3(x, 2.75, z + 0.12), Vector3(width + 0.4, 0.22, 0.26), trim)


## Round-headed arches in a screen standing at z: `n` openings between x0 and
## x1, from the ground (y0) to y1, with piers `pier` wide. Dark behind.
func arcade(x0: float, x1: float, y0: float, y1: float, n: int, pier: float, z: float, col: Color, tile := "ashlar", m: MeshBuilder = null) -> void:
	var b := detail if m == null else m
	var step := (x1 - x0) / n
	var r := (step - pier) * 0.5
	var spring := y1 - 0.35 - r
	b.tile(tile, Vector2(1.6, 1.6))
	for i in n + 1:
		var px := clampf(x0 + i * step, x0 + pier * 0.25, x1 - pier * 0.25)
		var shaft := Vector3(pier if i > 0 and i < n else pier * 0.5, spring - y0, 0.5)
		b.box(Vector3(px, (y0 + spring) * 0.5, z - 0.25), shaft, col)
		# only the camera minds them, so that it never films from behind one
		bd.shades.append([Transform3D(Basis.IDENTITY, Vector3(px, (y0 + spring) * 0.5, z - 0.25)), shaft])
	for i in n:
		var cx := x0 + (i + 0.5) * step
		var prev := Vector3(cx - r, spring, z)
		for k in range(1, 9):
			var a := PI - PI * k / 8.0
			var p := Vector3(cx + cos(a) * r, spring + sin(a) * r, z)
			b.face(prev, p, Vector3(p.x, y1, z), Vector3(prev.x, y1, z), col)
			b.face(p, prev, prev - Vector3(0, 0, 0.45), p - Vector3(0, 0, 0.45), Areas.shade(col, 0.7))
			prev = p
		for s: float in [-1.0, 1.0]:
			var ex := cx + s * r
			var ox := cx + s * step * 0.5
			b.face(Vector3(minf(ex, ox), spring, z), Vector3(maxf(ex, ox), spring, z), Vector3(maxf(ex, ox), y1, z), Vector3(minf(ex, ox), y1, z), col)
	b.tile()


# ------------------------------------------------------------------- roofs

## Pitched roof in Mangalore tile, ridge along the street, with deep eaves.
## Returns the ridge height.
func tiled_roof(y: float, eave := 0.9, pitch := 0.55, hip := 0.0) -> float:
	var hw := w * 0.5
	var zf := eave
	var zb := -d - 0.3
	var zm := (zf + zb) * 0.5
	var ry := y + (zf - zm) * pitch
	var low := y - 0.12
	var hx := hw - hip
	shell.tile("roof_tile", Vector2(2.4, 2.4))
	shell.face(Vector3(-hw, low, zf), Vector3(hw, low, zf), Vector3(hx, ry, zm), Vector3(-hx, ry, zm), roof)
	shell.face(Vector3(hw, low, zb), Vector3(-hw, low, zb), Vector3(-hx, ry, zm), Vector3(hx, ry, zm), Areas.shade(roof, 0.9))
	if hip > 0.0:
		shell.face(Vector3(hw, low, zf), Vector3(hw, low, zb), Vector3(hx, ry, zm), Vector3(hx, ry, zm), Areas.shade(roof, 0.94))
		shell.face(Vector3(-hw, low, zb), Vector3(-hw, low, zf), Vector3(-hx, ry, zm), Vector3(-hx, ry, zm), Areas.shade(roof, 0.94))
	else:
		shell.tile("plaster", Vector2(2, 2))
		shell.face(Vector3(hw, y, 0), Vector3(hw, y, -d), Vector3(hw, ry - 0.1, zm), Vector3(hw, ry - 0.1, zm), wall)
		shell.face(Vector3(-hw, y, -d), Vector3(-hw, y, 0), Vector3(-hw, ry - 0.1, zm), Vector3(-hw, ry - 0.1, zm), wall)
	shell.tile()
	shell.beam(Vector3(-hx, ry, zm), Vector3(hx, ry, zm), 0.22, Areas.shade(roof, 0.8))
	# underside and eave board
	detail.face(Vector3(hw, low - 0.02, 0), Vector3(hw, low - 0.02, zf), Vector3(-hw, low - 0.02, zf), Vector3(-hw, low - 0.02, 0), Areas.shade(wood, 0.8), true)
	detail.box(Vector3(0, low - 0.02, zf - 0.02), Vector3(w, 0.16, 0.06), wood)
	return ry


## Flat roof: parapet all round, a stair room, a water tank and a dish. Gives
## StreetLife its "roof" spot.
func flat_roof(y: float, parapet := 0.9, col := Color(0, 0, 0, 0)) -> void:
	var c := Areas.shade(wall, 0.9) if col.a == 0.0 else col
	shell.tile("plaster", Vector2(2, 2))
	shell.box(Vector3(0, y + parapet * 0.5, -0.12), Vector3(w, parapet, 0.24), c)
	shell.box(Vector3(0, y + parapet * 0.5, -d + 0.12), Vector3(w, parapet, 0.24), c)
	for s: float in [-1.0, 1.0]:
		shell.box(Vector3(s * (w * 0.5 - 0.12), y + parapet * 0.5, -d * 0.5), Vector3(0.24, parapet, d), c)
	if rng.randf() < 0.55:
		var x := rng.randf_range(-w * 0.3, w * 0.3)
		shell.box(Vector3(x, y + 1.3, -d * 0.6), Vector3(2.5, 2.6, 3.0), Areas.shade(wall, 0.92))
		spots.append({"k": "roof_room", "x": x, "z": -d * 0.6})
	shell.tile()
	if chance("tank"):
		StreetLife._tank(shell, Vector3(rng.randf_range(-w * 0.35, w * 0.35), y, -d * rng.randf_range(0.4, 0.8)), rng.randf_range(0.5, 0.8))
	spots.append({"k": "roof", "h": y, "w": w, "d": d, "wall": wall})


# ---------------------------------------------------------------- compound

## Garden wall along the footpath with a gate, `yard` metres in front of the
## building, plants behind it and a guard's hut by the gate. Does nothing
## when the building has no yard.
func compound(height := 1.7, col := Color(0, 0, 0, 0), tile := "plaster", hut := 0.3) -> void:
	if yard < 1.2:
		return
	var c := Areas.shade(wall, 0.95) if col.a == 0.0 else col
	var gx := rng.randf_range(-0.25, 0.25) * w
	var gw := 3.4 if w > 11.0 else 2.0
	var hw := w * 0.5
	shell.tile(tile, Vector2(1.6, 1.6))
	for seg: Vector2 in [Vector2(-hw, gx - gw * 0.5), Vector2(gx + gw * 0.5, hw)]:
		if seg.y - seg.x > 0.3:
			shell.box(Vector3((seg.x + seg.y) * 0.5, height * 0.5, yard - 0.12), Vector3(seg.y - seg.x, height, 0.24), c, Basis.IDENTITY, true)
			bd.walls.append([Vector3((seg.x + seg.y) * 0.5, height * 0.5, yard - 0.12), Vector3(seg.y - seg.x, height, 0.24)])
	for s: float in [-1.0, 1.0]:
		shell.box(Vector3(gx + s * gw * 0.5, height * 0.5 + 0.2, yard - 0.12), Vector3(0.45, height + 0.4, 0.45), trim)
	shell.tile()
	cut.tile("railing", Vector2(0.7, 1.6), Vector2(0, -0.05))
	cut.box(Vector3(gx, 0.95, yard - 0.12), Vector3(gw - 0.4, 1.7, 0.04), Color(0.55, 0.55, 0.55), Basis.IDENTITY, false, false)
	cut.tile()
	# paved yard, hedge behind the wall
	detail.tile("paving", Vector2(2, 2))
	detail.quad(-hw, 0.0, hw, yard - 0.1, 0.03, Color(0.78, 0.75, 0.70))
	detail.tile()
	for seg: Vector2 in [Vector2(-hw + 0.3, gx - gw * 0.5 - 0.5), Vector2(gx + gw * 0.5 + 0.5, hw - 0.3)]:
		var x := seg.x
		while x < seg.y - 1.0:
			if rng.randf() < 0.75:
				bush(Vector3(x + 0.6, height * 0.62, yard - 0.75), rng.randf_range(1.0, 1.7))
			x += 1.3
	if rng.randf() < hut and yard > 2.4 and w > 12.0:
		var bx := gx + gw * 0.5 + 1.1
		detail.box(Vector3(bx, 1.15, yard - 1.1), Vector3(1.3, 2.3, 1.3), trim)
		detail.box(Vector3(bx, 2.36, yard - 1.1), Vector3(1.7, 0.12, 1.7), Areas.shade(wall, 0.8))
		detail.box(Vector3(bx, 1.5, yard - 0.44), Vector3(0.7, 0.7, 0.04), Color(0.2, 0.24, 0.27))


## Crossed leaf cards about `size` metres wide.
func bush(p: Vector3, size: float) -> void:
	cut.tile("leaves_%d" % (rng.randi() % 2), Vector2.ONE, Vector2.ZERO, true)
	var tint := Areas.shade(Color.WHITE, rng.randf_range(0.8, 1.05))
	var yaw := rng.randf() * PI
	for k in 2:
		cut.box(p + Vector3(0, size * 0.3, 0), Vector3(size, size, 0.02), tint, Basis(Vector3.UP, yaw + k * PI * 0.5), false, false)
	cut.tile()


# ------------------------------------------------------------------ curves

## Part of an upright cylinder: centre (x, z), radius r, from angle a0 to a1
## (radians; 0 points along +X, PI/2 to the street), y0 to y1. For rounded
## corners and stair towers. The tile repeats every `tile_w` metres.
func curve(x: float, z: float, r: float, a0: float, a1: float, y0: float, y1: float, col: Color, tile := "plaster", tile_w := 2.0, n := 5, m: MeshBuilder = null) -> void:
	var b := shell if m == null else m
	var arc := r * absf(a1 - a0) / n
	for i in n:
		var t0 := lerpf(a0, a1, float(i) / n)
		var t1 := lerpf(a0, a1, float(i + 1) / n)
		b.tile(tile, Vector2(tile_w, FLOOR_H), Vector2(arc * i, 0))
		var p0 := Vector3(x + cos(t0) * r, y0, z + sin(t0) * r)
		var p1 := Vector3(x + cos(t1) * r, y0, z + sin(t1) * r)
		var up := Vector3(0, y1 - y0, 0)
		var c := Areas.shade(col, 0.92 + 0.08 * maxf(0.0, sin((t0 + t1) * 0.5)))
		# seen from outside, whichever way the angles run
		if t1 > t0:
			b.face(p1, p0, p0 + up, p1 + up, c)
		else:
			b.face(p0, p1, p1 + up, p0 + up, c)
	b.tile()


## Flat cap for a `curve`, facing up (or down for the underside of a slab).
func curve_cap(x: float, z: float, r: float, a0: float, a1: float, y: float, col: Color, n := 5, down := false, m: MeshBuilder = null) -> void:
	var b := shell if m == null else m
	b.tile("plaster", Vector2(2, 2))
	var c := Vector3(x, y, z)
	for i in n:
		var t0 := lerpf(a0, a1, float(i) / n)
		var t1 := lerpf(a0, a1, float(i + 1) / n)
		var p0 := c + Vector3(cos(t0) * r, 0, sin(t0) * r)
		var p1 := c + Vector3(cos(t1) * r, 0, sin(t1) * r)
		if (t1 > t0) != down:
			b.face(c, p1, p0, p0, col)
		else:
			b.face(c, p0, p1, p1, col)
	b.tile()
