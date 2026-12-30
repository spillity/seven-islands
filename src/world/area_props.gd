class_name AreaProps
extends RefCounted
## Street trees and footpath stalls that give each area of the city its look.
## Trees go into `m` (wood, stone, solid) and `cut` (leaf cards, two-sided in
## the cutout shader, so one face each). Stalls use the frame of
## StreetLife._stall: origin on the ground at the middle, customers on -Z,
## the seller on +Z.

const TREES := ["rain", "palm", "peepal", "gulmohar"]
const STALLS := ["bazaar", "bazaar_bags", "books", "electronics", "flowers", "utensils", "cloth", "sandwich", "vegetables", "bhel", "vada_pav", "chai"]

const BARK := Color(0.50, 0.48, 0.47)
const PALM_BARK := Color(0.56, 0.54, 0.50)
const BAMBOO := Color(0.74, 0.60, 0.34)
const STEEL := Color(0.45, 0.48, 0.50)
const PLANK := Color(0.52, 0.37, 0.23)
const BRIGHT := [Color(0.86, 0.12, 0.16), Color(0.96, 0.52, 0.08), Color(0.95, 0.80, 0.12), Color(0.12, 0.58, 0.30),
	Color(0.08, 0.55, 0.70), Color(0.18, 0.24, 0.70), Color(0.62, 0.14, 0.58), Color(0.92, 0.28, 0.52), Color(0.94, 0.92, 0.84)]
const MARIGOLD := [Color(1.0, 0.55, 0.02), Color(1.0, 0.82, 0.05)]


## One street tree standing at p. `size` scales it, `kind` is one of TREES.
static func tree(m: MeshBuilder, cut: MeshBuilder, p: Vector3, size: float, kind: String, rng: RandomNumberGenerator) -> void:
	var lm := MeshBuilder.new()
	var lc := MeshBuilder.new()
	match kind:
		"rain":
			_rain(lm, lc, rng)
		"palm":
			_palm(lm, lc, rng)
		"peepal":
			_peepal(lm, lc, rng)
		"gulmohar":
			_gulmohar(lm, lc, rng)
	var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), p)
	m.append_transformed(lm, xf)
	cut.append_transformed(lc, xf)


## One footpath stall, `kind` one of STALLS.
@warning_ignore("unused_parameter")
static func stall(m: MeshBuilder, boards: MeshBuilder, cut: MeshBuilder, xf: Transform3D, kind: String, rng: RandomNumberGenerator) -> void:
	var l := MeshBuilder.new()
	match kind:
		"bazaar":
			_bazaar(l, rng)
		"bazaar_bags":
			_bazaar_bags(l, rng)
		"books":
			_books(l, rng)
		"electronics":
			_electronics(l, rng)
		"flowers":
			_flowers(l, rng)
		"utensils":
			_utensils(l, rng)
		"cloth":
			_cloth(l, rng)
		"sandwich":
			_sandwich(l, rng)
		"vegetables":
			_vegetables(l, rng)
		"bhel":
			_bhel(l, rng)
		"vada_pav":
			_vada_pav(l, rng)
		"chai":
			_chai(l, rng)
	m.append_transformed(l, xf)


# ------------------------------------------------------------------ trees

## Rain tree: a short leaning trunk, low fork, and a wide flat umbrella.
static func _rain(m: MeshBuilder, cut: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var lean := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.3, 0.3))
	var fork := Vector3(0, 2.3, 0) + lean
	m.tile("bark", Vector2(0.7, 1.2))
	_limb(m, Vector3.ZERO, fork, 0.42, 0.3, BARK, 7)
	var turn := rng.randf() * TAU
	for k in 4:
		var a := turn + k * TAU / 4.0 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0, sin(a))
		var mid := fork + dir * 1.5 + Vector3(0, 2.0 + rng.randf_range(-0.2, 0.4), 0)
		_limb(m, fork - Vector3(0, 0.15, 0), mid, 0.22, 0.14, BARK, 5)
		_limb(m, mid, fork + dir * 3.6 + Vector3(0, 3.6, 0), 0.14, 0.06, BARK, 4)
	m.tile()
	var c := Vector3(lean.x, 5.6, lean.z)
	var r := Vector3(rng.randf_range(4.3, 4.9), 2.0, rng.randf_range(4.1, 4.6))
	_dome(cut, c, r, 34, 3.1, rng)
	_heart(cut, c, r, turn)
	# a skirt of lower clumps under the rim
	for k in 8:
		var a := turn + k * TAU / 8.0 + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0, sin(a))
		var q := c + dir * r.x * rng.randf_range(0.62, 0.86) + Vector3(0, rng.randf_range(-0.35, 0.2), 0)
		_card(cut, q, (dir + Vector3(0, 0.25, 0)).normalized(), rng.randf_range(2.3, 2.9), _leaf_tint(rng) * 0.80, rng)


## Coconut palm: a slender curved trunk and a head of drooping fronds.
static func _palm(m: MeshBuilder, cut: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var h := rng.randf_range(8.2, 9.6)
	var a := rng.randf() * TAU
	var bend := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.8, 1.7)
	var pts: Array[Vector3] = []
	for k in 7:
		var t := k / 6.0
		pts.append(bend * t * t + Vector3(0, h * t, 0))
	m.tile("bark", Vector2(0.9, 0.3))
	for k in 6:
		# each piece flares a little at its foot: the ringed look
		var r := lerpf(0.25, 0.13, k / 6.0)
		_limb(m, pts[k], pts[k + 1], r * (1.18 if k == 0 else 1.06), r * 0.86, PALM_BARK * (1.0 if k % 2 == 0 else 0.9), 6)
	m.tile()
	var top: Vector3 = pts[6]
	_limb(m, top - Vector3(0, 0.1, 0), top + Vector3(0, 0.55, 0), 0.2, 0.05, Color(0.42, 0.55, 0.20), 5)
	for k in 4:
		var ca := k * TAU / 4.0 + 0.4
		var col := Color(0.52, 0.56, 0.16) if k % 2 == 0 else Color(0.66, 0.46, 0.18)
		m.box(top + Vector3(cos(ca) * 0.24, -0.16 - 0.06 * (k % 2), sin(ca) * 0.24), Vector3(0.27, 0.32, 0.27), col, Basis(Vector3.UP, ca + 0.7), false, false)
	var n := rng.randi_range(11, 12)
	for k in n:
		var fa := k * TAU / n + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(fa), 0, sin(fa))
		# young fronds stand up, old ones hang
		var lift: float = [1.3, 0.35, 0.8][k % 3] + rng.randf_range(-0.15, 0.15)
		var base := top + Vector3(0, 0.15, 0)
		var mid := base + dir * 1.9 + Vector3(0, lift, 0)
		var tip := mid + dir * 1.6 + Vector3(0, lift - 2.3, 0)
		var roll := rng.randf_range(0.5, 0.9) * (1.0 if k % 2 == 0 else -1.0)
		var tint := Color(1, 1, 1) * rng.randf_range(0.82, 1.0)
		if k % 3 == 1:
			tint = Color(1.0, 0.92, 0.6)
		_frond(cut, base, mid, tip, roll, 1.6, tint * Color(0.80, 0.74, 0.72))
	cut.tile()


## Peepal: thick buttressed trunk and a tall rounded dense crown, often with a
## stone platform round its foot.
static func _peepal(m: MeshBuilder, cut: MeshBuilder, rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.6:
		m.tile("stone", Vector2(0.9, 0.5))
		StreetLife._cyl(m, Vector3.ZERO, 1.35, 0.5, Color(0.80, 0.75, 0.66), 10)
		StreetLife._cyl(m, Vector3(0, 0.5, 0), 1.45, 0.09, Color(0.90, 0.85, 0.74), 10)
	var col := BARK * 0.95
	m.tile("bark", Vector2(0.5, 1.4))
	_limb(m, Vector3.ZERO, Vector3(0, 3.3, 0), 0.38, 0.28, col, 8)
	var turn := rng.randf() * TAU
	for k in 4:
		var a := turn + k * TAU / 4.0
		var dir := Vector3(cos(a), 0, sin(a))
		_limb(m, dir * 0.46, Vector3(0, 1.5, 0) + dir * 0.18, 0.18, 0.10, col * 0.92, 4)
		_limb(m, Vector3(0, 2.9, 0), dir * 2.0 + Vector3(0, 5.6 + (k % 2) * 0.8, 0), 0.2, 0.06, col, 4)
	m.tile()
	var c := Vector3(0, 6.6, 0)
	_dome(cut, c, Vector3(3.5, 3.5, 3.5), 34, 2.8, rng)
	_heart(cut, c, Vector3(3.5, 3.5, 3.5), turn)
	# underside and heart of the crown, so it reads solid
	for k in 10:
		var a := turn + k * TAU / 10.0
		var dir := Vector3(cos(a), 0, sin(a))
		var q := c + dir * rng.randf_range(1.0, 2.6) + Vector3(0, rng.randf_range(-2.3, -0.6), 0)
		_card(cut, q, (dir + Vector3(0, 0.1, 0)).normalized(), rng.randf_range(2.0, 2.6), _leaf_tint(rng) * 0.8, rng)


## Gulmohar: low fork, a broad low canopy heavy with orange-red blossom.
static func _gulmohar(m: MeshBuilder, cut: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var fork := Vector3(rng.randf_range(-0.3, 0.3), 1.8, rng.randf_range(-0.2, 0.2))
	m.tile("bark", Vector2(0.6, 1.0))
	_limb(m, Vector3.ZERO, fork, 0.3, 0.2, BARK * 0.9, 6)
	var turn := rng.randf() * TAU
	for k in 3:
		var a := turn + k * TAU / 3.0 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0, sin(a))
		var mid := fork + dir * 1.3 + Vector3(0, 1.7, 0)
		_limb(m, fork - Vector3(0, 0.1, 0), mid, 0.16, 0.1, BARK * 0.9, 5)
		_limb(m, mid, fork + dir * 3.0 + Vector3(0, 2.9, 0), 0.1, 0.04, BARK * 0.9, 4)
	m.tile()
	var c := Vector3(fork.x, 4.5, fork.z)
	var r := Vector3(4.0, 1.7, 3.8)
	_dome(cut, c, r, 32, 2.5, rng, Color(0.86, 0.22, 0.09), 0.45)
	_heart(cut, c, r, turn)
	# blossom clusters: small bright flecks over the top and rim
	cut.tile()
	for k in 56:
		var rf := sqrt((k + 0.5) / 56.0)
		var a := k * 2.39996 + turn
		var u := Vector3(cos(a) * rf, sqrt(1.0 - rf * rf * 0.92), sin(a) * rf)
		var q := c + u * r * rng.randf_range(0.98, 1.15) + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.2, 0.3), rng.randf_range(-0.3, 0.3))
		var out := (u + Vector3(rng.randf_range(-0.5, 0.5), 0.3, rng.randf_range(-0.5, 0.5))).normalized()
		var x := out.cross(Vector3.UP).normalized() * rng.randf_range(0.14, 0.3)
		var y := x.cross(out).normalized() * rng.randf_range(0.09, 0.17)
		var fc := Color(0.95, 0.22, 0.04) if rng.randf() < 0.7 else Color(1.0, 0.48, 0.04)
		cut.face(q - x, q - y, q + x, q + y, fc)


static func _leaf_tint(rng: RandomNumberGenerator) -> Color:
	var v := rng.randf_range(0.82, 1.0)
	return Color(v, v, v * rng.randf_range(0.85, 1.0))


## n leaf cards spread over the upper shell of an ellipsoid (centre c, radii
## r), each facing outwards. `accent` tints a share of them.
static func _dome(cut: MeshBuilder, c: Vector3, r: Vector3, n: int, s: float, rng: RandomNumberGenerator, accent := Color.WHITE, share := 0.0) -> void:
	var turn := rng.randf() * TAU
	for k in n:
		var up := 1.0 - (k + 0.5) / n * 1.1            # 1 at the top, a bit below the middle at the end
		var rad := sqrt(1.0 - up * up)
		var a := k * 2.39996 + turn
		var u := Vector3(cos(a) * rad, up, sin(a) * rad)
		var q := c + u * r * rng.randf_range(0.82, 0.98)
		var out := (u / r).normalized()
		out = (out + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.2, 0.4), rng.randf_range(-0.4, 0.4))).normalized()
		var tint := _leaf_tint(rng) * lerpf(0.86, 1.0, clampf(up + 0.3, 0.0, 1.0))
		var flower := rng.randf() < share
		if flower:
			tint = accent
		_card(cut, q, out, s * rng.randf_range(0.85, 1.2), tint, rng, "blossom" if flower else "")


## The dark inside of a crown, so no sky shows through its middle.
static func _heart(cut: MeshBuilder, c: Vector3, r: Vector3, turn: float) -> void:
	var dark := Color(0.46, 0.50, 0.46)
	for k in 5:
		var a := turn + k * TAU / 5.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var x := Vector3(-out.z, 0, out.x) * r.x * 0.62
		var y := Vector3(0, r.y * 0.72, 0)
		var q := c + out * r.x * 0.34 - Vector3(0, r.y * 0.12, 0)
		cut.tile("leaves_%d" % (k % 2), Vector2(1.0, 1.0), Vector2.ZERO, true)
		cut.face(q - x - y, q + x - y, q + x + y, q - x + y, dark)
	cut.tile()


## One square leaf card centred at q, its front to `out`.
static func _card(cut: MeshBuilder, q: Vector3, out: Vector3, s: float, tint: Color, rng: RandomNumberGenerator, tile := "") -> void:
	var leaves := "leaves_%d" % (rng.randi() % 2)      # drawn either way, so trees keep their shape
	cut.tile(leaves if tile == "" else tile, Vector2(s, s))
	var side := Vector3.UP.cross(out)
	side = side.normalized() if side.length_squared() > 0.001 else Vector3.RIGHT
	var up := out.cross(side)
	var spin := Basis(out, rng.randf_range(-0.6, 0.6))
	var x := spin * side * s * 0.5
	var y := spin * up * s * 0.5
	cut.face(q - x - y, q + x - y, q + x + y, q - x + y, tint)
	cut.tile()


## A palm frond: two joined cards, base -> mid -> tip, rolled about its rib.
static func _frond(cut: MeshBuilder, base: Vector3, mid: Vector3, tip: Vector3, roll: float, w: float, tint: Color) -> void:
	var flat := (tip - base).cross(Vector3.UP).normalized()
	var la := base.distance_to(mid)
	var lb := mid.distance_to(tip)
	# the tile's point is at u 0: run each card from the tip end inwards
	for seg: Array in [[tip, mid, lb, 0.0], [mid, base, la, 0.5]]:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var len: float = seg[2]
		var axis := (b - a).normalized()
		var side := Basis(axis, roll) * flat * w * 0.5
		cut.tile("frond", Vector2(len * 2.0, w), Vector2(len * 2.0 * float(seg[3]), 0))
		cut.face(a - side, b - side, b + side, a + side, tint)


## Tapering n-sided limb from a (radius r0) to b (radius r1), open ended.
static func _limb(m: MeshBuilder, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, n: int) -> void:
	var z := (b - a).normalized()
	var x := z.cross(Vector3.RIGHT if absf(z.x) < 0.9 else Vector3.FORWARD).normalized()
	var y := z.cross(x)
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var d0 := x * cos(a0) + y * sin(a0)
		var d1 := x * cos(a1) + y * sin(a1)
		var shade := col * (0.88 + 0.12 * cos((a0 + a1) * 0.5))
		m.face(a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1, shade)


# ------------------------------------------------------------------ stall parts

## Flat upright panel facing the customer (-Z), centred at p.
static func _flat(m: MeshBuilder, p: Vector3, w: float, h: float, col: Color) -> void:
	var x := Vector3(w * 0.5, 0, 0)
	var y := Vector3(0, h * 0.5, 0)
	m.face(p + x - y, p - x - y, p - x + y, p + x + y, col)


## Thin straight strip from a to b facing the customer: straps, cords, chains.
static func _strip(m: MeshBuilder, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var x := (b - a).cross(Vector3.FORWARD).normalized() * w * 0.5
	m.face(a - x, b - x, b + x, a + x, col, true)


static func _pick(rng: RandomNumberGenerator) -> Color:
	return BRIGHT[rng.randi() % BRIGHT.size()]


## Bumpy conical heap of goods, base centre p.
static func _heap(m: MeshBuilder, p: Vector3, r: float, h: float, col: Color, rng: RandomNumberGenerator, n := 7) -> void:
	var top := p + Vector3(0, h, 0)
	var rim: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for k in n:
		var a := TAU * k / n
		var d := Vector3(cos(a), 0, sin(a))
		rim.append(p + d * r)
		mid.append(p + d * r * rng.randf_range(0.6, 0.78) + Vector3(0, h * rng.randf_range(0.6, 0.82), 0))
	m.tile("produce", Vector2(0.3, 0.3))     # round fruit all over, at no triangles
	for k in n:
		var j := (k + 1) % n
		m.face(rim[j], rim[k], mid[k], mid[j], col * rng.randf_range(0.82, 1.05))
		m.face(mid[j], mid[k], top, top, col * rng.randf_range(0.92, 1.12))
	m.tile()


## Round basket with a heap in it, base centre p.
static func _basket(m: MeshBuilder, p: Vector3, r: float, col: Color, rng: RandomNumberGenerator) -> void:
	m.tile("bark", Vector2(0.15, 0.3))
	_limb(m, p, p + Vector3(0, 0.22, 0), r * 0.78, r, BAMBOO, 6)
	m.tile()
	_heap(m, p + Vector3(0, 0.2, 0), r * 0.96, r * 0.75, col, rng, 6)


## A scalloped cloth edge hanging from y between x0 and x1: `n` round tongues,
## seen from both sides.
static func scallops(m: MeshBuilder, x0: float, x1: float, y: float, z: float, col: Color, n: int) -> void:
	m.face(Vector3(x1, y - 0.09, z), Vector3(x0, y - 0.09, z), Vector3(x0, y, z), Vector3(x1, y, z), col, true)
	var w := (x1 - x0) / n
	for i in n:
		var a := x0 + i * w
		m.face(Vector3(a + w * 0.74, y - 0.17, z), Vector3(a + w * 0.26, y - 0.17, z), Vector3(a + 0.005, y - 0.09, z), Vector3(a + w - 0.005, y - 0.09, z), col, true)


## Four posts and a sheet roof, low at the front, sagging between the posts.
## Stripes of `cols` run from back to front; a scalloped valance hangs at the
## front edge.
static func _canopy(m: MeshBuilder, w: float, cols: Array, stripes: int, post: Color, valance := true) -> void:
	for x: float in [-w * 0.5 + 0.04, w * 0.5 - 0.04]:
		m.box(Vector3(x, 1.12, 0.52), Vector3(0.06, 2.24, 0.06), post)
		m.box(Vector3(x, 1.02, -0.52), Vector3(0.05, 2.04, 0.05), post)
	var sw := (w + 0.2) / stripes
	var cuts := maxi(stripes, 6)       # a plain sheet is cut up too, to sag
	var cw := (w + 0.2) / cuts
	m.tile("tarp", Vector2(0.8, 0.8))
	for k in cuts:
		var x0 := -(w + 0.2) * 0.5 + k * cw
		var x1 := x0 + cw
		var col: Color = cols[int((x0 + cw * 0.5 + (w + 0.2) * 0.5) / sw) % cols.size()]
		var s0 := sin(PI * k / cuts) * 0.07
		var s1 := sin(PI * (k + 1) / cuts) * 0.07
		m.face(Vector3(x1, 2.02 - s1, -0.76), Vector3(x0, 2.02 - s0, -0.76), Vector3(x0, 2.3 - s0 * 0.4, 0.62), Vector3(x1, 2.3 - s1 * 0.4, 0.62), col, true)
		if valance:
			scallops(m, x0, x1, 2.02 - (s0 + s1) * 0.5, -0.772, col * 0.88, 1)
	m.tile()


## A low counter with a cloth skirt to the ground.
static func _table(m: MeshBuilder, p: Vector3, w: float, h: float, d: float, skirt: Color, top: Color) -> void:
	m.tile("cloth", Vector2(0.5, 0.5))
	m.box(p + Vector3(0, (h - 0.04) * 0.5, 0), Vector3(w, h - 0.04, d), skirt)
	m.tile()
	m.box(p + Vector3(0, h - 0.02, 0), Vector3(w + 0.06, 0.04, d + 0.06), top)


# ------------------------------------------------------------------ stalls

## Colaba footpath stall: everything bright, hung solid on three sides.
static func _bazaar(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var sheet := [Color(0.10, 0.34, 0.80), Color(0.95, 0.93, 0.86)] if rng.randf() < 0.6 else [Color(0.85, 0.14, 0.14), Color(0.96, 0.80, 0.14)]
	_canopy(m, 1.9, sheet, 8, STEEL)
	# back wall and the two sides
	m.face(Vector3(0.9, 0.0, 0.54), Vector3(-0.9, 0.0, 0.54), Vector3(-0.9, 2.2, 0.54), Vector3(0.9, 2.2, 0.54), Color(0.20, 0.14, 0.16), true)
	# scarves in the top row
	m.tile("cloth", Vector2(0.3, 0.3))
	for k in 11:
		var x := -0.82 + k * 0.164
		var len := rng.randf_range(0.55, 0.8)
		_flat(m, Vector3(x, 2.14 - len * 0.5, 0.50 - 0.02 * (k % 2)), 0.155, len, BRIGHT[(k * 2 + rng.randi() % 2) % BRIGHT.size()])
	for side: float in [-0.93, 0.93]:
		for k in 4:
			var z := -0.3 + k * 0.24
			var y0 := rng.randf_range(0.7, 1.15)
			m.face(Vector3(side, y0, z - 0.1), Vector3(side, y0, z + 0.1), Vector3(side, 2.08, z + 0.1), Vector3(side, 2.08, z - 0.1), _pick(rng), true)
	m.tile()
	# bangles: rails of little bright rings
	for row in 3:
		var y := 1.32 - row * 0.14
		_flat(m, Vector3(0.42, y, 0.50), 0.86, 0.025, Color(0.75, 0.70, 0.55))
		for k in 9:
			_flat(m, Vector3(0.03 + k * 0.097, y, 0.49), 0.075, 0.1, BRIGHT[(k + row * 3) % BRIGHT.size()])
	# slippers: pairs of soles
	for row in 3:
		for k in 4:
			var x := -0.74 + k * 0.2
			var col := _pick(rng)
			for s: float in [-0.04, 0.04]:
				_flat(m, Vector3(x + s, 1.3 - row * 0.27, 0.49), 0.065, 0.2, col)
			_flat(m, Vector3(x, 1.34 - row * 0.27, 0.48), 0.14, 0.03, col.darkened(0.55))
	# the table of trinkets
	_table(m, Vector3(0, 0, -0.3), 1.75, 0.82, 0.48, Color(0.62, 0.10, 0.20), Color(0.92, 0.88, 0.78))
	for k in 12:
		var p := Vector3(-0.72 + (k % 6) * 0.29, 0.85 + 0.02 * (k % 3), -0.42 + (k / 6) * 0.22)
		m.box(p, Vector3(0.19, rng.randf_range(0.05, 0.12), 0.13), _pick(rng), Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)))


## The same kind of frame hung with handbags and shawls.
static func _bazaar_bags(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	_canopy(m, 1.9, [Color(0.16, 0.42, 0.34)], 1, STEEL * 0.8)
	m.face(Vector3(0.9, 0.0, 0.54), Vector3(-0.9, 0.0, 0.54), Vector3(-0.9, 2.2, 0.54), Vector3(0.9, 2.2, 0.54), Color(0.66, 0.58, 0.46), true)
	var leathers := [Color(0.44, 0.22, 0.10), Color(0.14, 0.10, 0.10), Color(0.70, 0.45, 0.20), Color(0.60, 0.08, 0.12), Color(0.86, 0.74, 0.55), Color(0.10, 0.30, 0.40)]
	for row in 2:
		for k in 4:
			var p := Vector3(-0.62 + k * 0.41 + row * 0.05, 1.66 - row * 0.52, 0.44)
			var col: Color = leathers[(k + row * 2 + rng.randi() % 2) % leathers.size()]
			var w := rng.randf_range(0.26, 0.35)
			var h := rng.randf_range(0.22, 0.3)
			m.box(p, Vector3(w, h, 0.12), col)
			_flat(m, p + Vector3(0, h * 0.22, -0.065), w, h * 0.45, col.lightened(0.14))
			# strap loop up to the hook
			for s: float in [-0.3, 0.3]:
				_strip(m, p + Vector3(w * s, h * 0.5, -0.05), p + Vector3(0, h * 0.5 + 0.18, -0.05), 0.022, col.darkened(0.3))
	# shawls down both sides and over the front corners, with fringes
	m.tile("plaid", Vector2(0.35, 0.35))
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var z := -0.34 + k * 0.32
			var col := _pick(rng)
			m.face(Vector3(side * 0.95, 0.75, z - 0.14), Vector3(side * 0.95, 0.75, z + 0.14), Vector3(side * 0.93, 2.06, z + 0.14), Vector3(side * 0.93, 2.06, z - 0.14), col, true)
		var fc := _pick(rng)
		_flat(m, Vector3(side * 0.82, 1.5, -0.53), 0.2, 1.0, fc)
		for k in 4:
			_flat(m, Vector3(side * 0.82 - 0.075 + k * 0.05, 0.93, -0.53), 0.022, 0.14, fc.darkened(0.25))
	m.tile()
	_table(m, Vector3(0, 0, -0.28), 1.5, 0.7, 0.46, Color(0.16, 0.14, 0.18), Color(0.80, 0.72, 0.58))
	for k in 4:
		var col: Color = leathers[(k * 2 + 1) % leathers.size()]
		var p := Vector3(-0.54 + k * 0.36, 0.83, -0.32)
		m.box(p, Vector3(0.28, 0.24, 0.16), col)
		_strip(m, p + Vector3(-0.08, 0.12, -0.04), p + Vector3(-0.05, 0.23, -0.04), 0.022, col.darkened(0.3))
		_strip(m, p + Vector3(0.08, 0.12, -0.04), p + Vector3(0.05, 0.23, -0.04), 0.022, col.darkened(0.3))
		_strip(m, p + Vector3(-0.06, 0.23, -0.04), p + Vector3(0.06, 0.23, -0.04), 0.022, col.darkened(0.3))


## Second-hand books: tall stacks, rows of spines, a blue plastic sheet.
static func _books(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var blue := Color(0.08, 0.36, 0.88)
	var covers := [Color(0.62, 0.12, 0.10), Color(0.10, 0.28, 0.45), Color(0.90, 0.84, 0.64), Color(0.16, 0.40, 0.24), Color(0.80, 0.55, 0.14), Color(0.22, 0.16, 0.18), Color(0.88, 0.88, 0.84)]
	# the sheet hung behind on two sticks, flopping forward over the top
	for x: float in [-0.95, 0.95]:
		m.box(Vector3(x, 0.95, 0.52), Vector3(0.05, 1.9, 0.05), BAMBOO)
	m.tile("tarp", Vector2(0.7, 0.7))
	m.face(Vector3(0.95, 0.5, 0.5), Vector3(-0.95, 0.5, 0.5), Vector3(-0.95, 1.9, 0.54), Vector3(0.95, 1.9, 0.54), blue, true)
	m.face(Vector3(0.98, 1.78, 0.16), Vector3(-0.98, 1.8, 0.16), Vector3(-0.95, 1.92, 0.56), Vector3(0.95, 1.9, 0.56), blue * 0.9, true)
	m.tile("bark", Vector2(0.4, 0.4))
	# two planks on stacked bricks, the back one higher
	m.box(Vector3(0, 0.34, -0.34), Vector3(1.9, 0.06, 0.42), PLANK)
	m.box(Vector3(0, 0.74, 0.18), Vector3(1.9, 0.06, 0.36), PLANK)
	m.tile()
	for x: float in [-0.82, 0.82]:
		m.box(Vector3(x, 0.16, -0.34), Vector3(0.18, 0.31, 0.3), Color(0.60, 0.28, 0.20))
		m.box(Vector3(x, 0.36, 0.2), Vector3(0.18, 0.72, 0.26), Color(0.60, 0.28, 0.20))
	# front plank: a slanted row of covers, then leaning spines
	for k in 6:
		var x := -0.86 + k * 0.19
		var col: Color = covers[rng.randi() % covers.size()]
		var y := Vector3(0, 0.13, 0.07)
		m.face(Vector3(x + 0.085, 0.38, -0.44), Vector3(x - 0.085, 0.38, -0.44), Vector3(x - 0.085, 0.38, -0.44) + y * 2.0, Vector3(x + 0.085, 0.38, -0.44) + y * 2.0, col, true)
		_flat(m, Vector3(x, 0.53, -0.375), 0.11, 0.045, covers[(k + 2) % covers.size()].lightened(0.2))
	var x := 0.28
	while x < 0.88:
		var t := rng.randf_range(0.07, 0.1)
		var h := rng.randf_range(0.24, 0.33)
		m.box(Vector3(x + t * 0.5, 0.37 + h * 0.5, -0.34), Vector3(t * 0.9, h, 0.22), covers[rng.randi() % covers.size()], Basis(Vector3.BACK, 0.1))
		x += t + 0.015
	# tall uneven stacks on the back plank
	for k in 5:
		var sx: float = -0.76 + k * 0.38
		var y := 0.77
		var top: float = 0.77 + [0.62, 0.36, 0.76, 0.44, 0.56][(k + rng.randi() % 2) % 5]
		while y < top:
			var t := rng.randf_range(0.1, 0.13)
			var w := rng.randf_range(0.24, 0.33)
			var px := sx + rng.randf_range(-0.035, 0.035)
			_book(m, Vector3(px, y + t * 0.5, 0.18), w, t, 0.26, covers[rng.randi() % covers.size()], y + t >= top)
			y += t


## A book lying in a stack: spine and ends, a cover on the top one.
static func _book(m: MeshBuilder, c: Vector3, w: float, t: float, d: float, col: Color, lid: bool) -> void:
	var a := c + Vector3(w, -t, -d) * 0.5
	var b := c + Vector3(-w, -t, -d) * 0.5
	var up := Vector3(0, t, 0)
	var back := Vector3(0, 0, d)
	m.face(a, b, b + up, a + up, col)
	m.face(b, b + back, b + back + up, b + up, col * 0.8)
	m.face(a + back, a, a + up, a + back + up, col * 0.85)
	if lid:
		m.face(a + up, b + up, b + back + up, a + back + up, col.lightened(0.1))
	_flat(m, c + Vector3(0, 0, -d * 0.5 - 0.006), w * 0.55, t * 0.3, Color(0.92, 0.86, 0.66))


## Phone covers on a pegboard, cables, a case of gadgets, a tube light.
static func _electronics(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var dark := Color(0.13, 0.13, 0.16)
	for x: float in [-0.9, 0.9]:
		m.box(Vector3(x, 1.1, 0.46), Vector3(0.06, 2.2, 0.06), STEEL)
	m.box(Vector3(0, 1.55, 0.48), Vector3(1.8, 1.2, 0.05), Color(0.86, 0.87, 0.84))
	for row in 4:
		for k in 9:
			var p := Vector3(-0.78 + k * 0.13, 1.98 - row * 0.25, 0.44)
			var col := _pick(rng) if rng.randf() < 0.7 else dark
			_flat(m, p, 0.095, 0.19, col)
			_flat(m, p + Vector3(-0.015, 0.055, -0.006), 0.035, 0.035, Color(0.05, 0.05, 0.06))
	# coiled cables on the right of the board
	for k in 7:
		var x := 0.46 + k * 0.064
		var len := rng.randf_range(0.5, 0.85)
		var col := dark if k % 3 != 1 else Color(0.95, 0.95, 0.95)
		_flat(m, Vector3(x, 2.08 - len * 0.5, 0.43), 0.018, len, col)
		_flat(m, Vector3(x, 2.08 - len, 0.425), 0.05, 0.07, col)
	# narrow flat sheet and the tube under it
	m.box(Vector3(0, 2.24, 0.14), Vector3(2.0, 0.05, 0.86), Color(0.20, 0.30, 0.50), Basis(Vector3.RIGHT, 0.06))
	m.box(Vector3(0, 2.12, -0.24), Vector3(1.5, 0.07, 0.07), Color(1, 1, 1))
	for x: float in [-0.76, 0.76]:
		m.box(Vector3(x, 2.12, -0.24), Vector3(0.05, 0.1, 0.1), dark)
	# counter and the glass case (open edges, so the goods show)
	_table(m, Vector3(0, 0, -0.26), 1.8, 0.78, 0.56, Color(0.16, 0.18, 0.28), Color(0.62, 0.64, 0.66))
	for k in 7:
		var p := Vector3(-0.64 + k * 0.14, 0.84, -0.38 + 0.1 * (k % 2))
		m.box(p, Vector3(0.1, 0.09, 0.09), _pick(rng) if k % 2 == 0 else dark)
	var frame := Color(0.82, 0.86, 0.90)
	for y: float in [0.79, 1.06]:
		for z: float in [-0.52, -0.08]:
			m.beam(Vector3(-0.74, y, z), Vector3(0.34, y, z), 0.022, frame)
	for x: float in [-0.74, -0.2, 0.34]:
		m.beam(Vector3(x, 0.79, -0.52), Vector3(x, 1.06, -0.52), 0.022, frame)
	# speakers and a small radio
	for x: float in [0.52, 0.77]:
		var h := 0.4 if x > 0.6 else 0.3
		m.box(Vector3(x, 0.78 + h * 0.5, -0.24), Vector3(0.21, h, 0.2), dark)
		for y: float in [0.3, 0.72]:
			var c := Vector3(x, 0.78 + h * y, -0.345)
			var r := 0.075 if y < 0.5 else 0.04
			m.face(c + Vector3(r, 0, 0), c + Vector3(0, -r, 0), c + Vector3(-r, 0, 0), c + Vector3(0, r, 0), STEEL * 1.4)


## Marigold heaps in baskets and strings of garlands on a bamboo frame.
static func _flowers(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	for x: float in [-0.92, 0.92]:
		m.box(Vector3(x, 1.2, 0.3), Vector3(0.08, 2.4, 0.08), BAMBOO)
	m.box(Vector3(0, 2.3, 0.3), Vector3(2.1, 0.08, 0.08), BAMBOO)
	m.box(Vector3(0, 2.0, 0.34), Vector3(1.96, 0.05, 0.05), BAMBOO * 0.85)
	# garlands: strings of round blooms
	for k in 9:
		var x := -0.8 + k * 0.2
		var n := 4 + (rng.randi() % 2) + (2 if k % 4 == 0 else 0)
		var col: Color = MARIGOLD[(k / 2) % 2] if k % 5 != 4 else Color(0.96, 0.95, 0.86)
		for j in n:
			var p := Vector3(x, 2.22 - j * 0.15, 0.27 - 0.015 * (j % 2))
			var c := col * (1.0 if j % 2 == 0 else 0.85)
			if j == n - 1:
				c = Color(0.20, 0.50, 0.16)
			m.face(p + Vector3(0.085, 0, 0), p + Vector3(0, -0.082, 0), p + Vector3(-0.085, 0, 0), p + Vector3(0, 0.082, 0), c, true)
	# baskets: back pair raised on a crate, front three on the ground
	_table(m, Vector3(0, 0, 0.02), 1.5, 0.42, 0.34, Color(0.18, 0.42, 0.24), PLANK)
	_basket(m, Vector3(-0.4, 0.42, 0.02), 0.27, MARIGOLD[1], rng)
	_basket(m, Vector3(0.36, 0.42, 0.02), 0.27, MARIGOLD[0], rng)
	_basket(m, Vector3(-0.62, 0.0, -0.36), 0.3, MARIGOLD[0], rng)
	_basket(m, Vector3(0.02, 0.0, -0.4), 0.3, MARIGOLD[1], rng)
	_basket(m, Vector3(0.66, 0.0, -0.36), 0.3, Color(0.85, 0.10, 0.22), rng)


## Steel and brass pots in towers and hung from a frame.
static func _utensils(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var steel := Color(0.80, 0.85, 0.90)
	var brass := Color(0.92, 0.68, 0.20)
	for x: float in [-0.92, 0.92]:
		m.box(Vector3(x, 1.1, 0.46), Vector3(0.06, 2.2, 0.06), STEEL * 0.8)
	m.box(Vector3(0, 2.18, 0.46), Vector3(1.96, 0.06, 0.06), STEEL * 0.8)
	# hung: ladles and pans, round ends facing the street
	for k in 7:
		var x := -0.76 + k * 0.253
		var drop := 0.2 + 0.22 * (k % 2) + rng.randf_range(0.0, 0.08)
		var col := steel if k % 3 != 0 else brass
		var r := 0.11 if k % 2 == 0 else 0.085
		_strip(m, Vector3(x, 2.16, 0.42), Vector3(x, 2.16 - drop, 0.42), 0.022, STEEL * 0.7)
		var c := Vector3(x, 2.16 - drop - r * 0.8, 0.41)
		for s: float in [-1.0, 1.0]:
			m.face(c + Vector3(r * s, 0, 0), c + Vector3(r * 0.5 * s, -r * 0.87 * s, 0), c + Vector3(-r * 0.5 * s, -r * 0.87 * s, 0), c + Vector3(-r * s, 0, 0), col * (1.0 if s > 0.0 else 0.85), true)
	_table(m, Vector3(0, 0, 0.14), 1.7, 0.55, 0.42, Color(0.30, 0.20, 0.34), PLANK)
	# towers: each pot wider at the mouth, so the stack is ribbed
	var spots := [[Vector3(-0.66, 0.55, 0.14), 3, 0.21], [Vector3(-0.12, 0.55, 0.16), 3, 0.18], [Vector3(0.66, 0.55, 0.14), 5, 0.19],
		[Vector3(-0.42, 0.0, -0.34), 3, 0.22], [Vector3(0.28, 0.0, -0.36), 2, 0.25]]
	for k in spots.size():
		var p: Vector3 = spots[k][0]
		var r: float = spots[k][2]
		var col := brass if k == 1 or k == 4 else steel
		var count: int = spots[k][1]
		for j in count:
			var h := r * 0.95
			var up := Vector3(0, h, 0)
			_limb(m, p, p + up, r * 0.7, r, col * (0.9 if j % 2 == 0 else 1.0), 6)
			p += up
			if j == count - 1:
				StreetLife._cyl(m, p - Vector3(0, 0.01, 0), r * 0.9, 0.01, col * 0.75, 6)
			r *= 0.9
	# a big water pot on the ground at the end
	_limb(m, Vector3(0.74, 0.0, -0.36), Vector3(0.74, 0.18, -0.36), 0.13, 0.22, brass * 0.9, 7)
	_limb(m, Vector3(0.74, 0.18, -0.36), Vector3(0.74, 0.34, -0.36), 0.22, 0.09, brass, 7)
	_limb(m, Vector3(0.74, 0.34, -0.36), Vector3(0.74, 0.41, -0.36), 0.09, 0.13, brass * 0.8, 7)


## Bolts of cloth standing at the back and folded in bright stacks in front.
static func _cloth(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	m.tile("cloth", Vector2(0.3, 0.3))
	var x := -0.82
	var k := 0
	while x < 0.86:
		var h := rng.randf_range(1.3, 1.9)
		var col: Color = BRIGHT[(k * 4 + 1) % BRIGHT.size()]
		var lean := Vector3(rng.randf_range(-0.05, 0.05), 0, 0.06)
		var p := Vector3(x, 0.0, 0.36 - 0.05 * (k % 2))
		_limb(m, p, p + lean + Vector3(0, h, 0), 0.095, 0.095, col, 6)
		# the card core showing at the top
		m.box(p + lean + Vector3(0, h + 0.02, 0), Vector3(0.07, 0.05, 0.07), Color(0.60, 0.46, 0.28))
		x += 0.205
		k += 1
	_table(m, Vector3(0, 0, -0.24), 1.75, 0.6, 0.55, Color(0.92, 0.88, 0.76), Color(0.80, 0.74, 0.62))
	m.tile("cloth", Vector2(0.3, 0.3))
	for s in 5:
		var y := 0.6
		for j in [5, 3, 6, 4, 3][s]:
			m.box(Vector3(-0.68 + s * 0.34 + rng.randf_range(-0.02, 0.02), y + 0.036, -0.24), Vector3(0.3, 0.07, 0.4), BRIGHT[(s * 2 + j) % BRIGHT.size()])
			y += 0.074
	# lengths spilling over the front
	for j in 3:
		var cx := -0.55 + j * 0.55
		var col: Color = BRIGHT[(j * 3 + rng.randi() % 2) % BRIGHT.size()]
		m.face(Vector3(cx + 0.14, 0.08, -0.56), Vector3(cx - 0.14, 0.08, -0.56), Vector3(cx - 0.14, 0.62, -0.53), Vector3(cx + 0.14, 0.62, -0.53), col, true)
		_flat(m, Vector3(cx, 0.14, -0.565), 0.28, 0.05, Color(0.95, 0.78, 0.25))
	m.tile()


## Sandwich cart: glass box, griddle and a striped umbrella.
static func _sandwich(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var body := Color(0.10, 0.45, 0.62) if rng.randf() < 0.5 else Color(0.80, 0.16, 0.12)
	m.box(Vector3(0, 0.66, -0.05), Vector3(1.5, 0.56, 0.8), body)
	_flat(m, Vector3(0, 0.72, -0.46), 1.4, 0.14, Color(0.96, 0.90, 0.70))
	m.box(Vector3(0, 0.96, -0.05), Vector3(1.62, 0.05, 0.92), Color(0.75, 0.78, 0.80))
	for x: float in [-0.56, 0.56]:
		for z: float in [-0.44, 0.34]:
			# the prism's top is the wheel's face: turn it outwards
			var wb := Basis(Vector3.RIGHT, PI * 0.5 * signf(z))
			StreetLife._cyl(m, Vector3(x, 0.25, z), 0.25, 0.05, Color(0.08, 0.08, 0.08), 8, wb)
			if z < 0.0:
				StreetLife._cyl(m, Vector3(x, 0.25, z - 0.012), 0.1, 0.05, STEEL * 1.3, 5, wb)
	# glass box on the left: a frame with bread and vegetables in it
	var frame := Color(0.86, 0.90, 0.92)
	for x: float in [-0.74, -0.06]:
		for z: float in [-0.42, 0.02]:
			m.box(Vector3(x, 1.18, z), Vector3(0.03, 0.42, 0.03), frame)
	m.box(Vector3(-0.4, 1.4, -0.2), Vector3(0.74, 0.04, 0.5), frame)
	for k in 4:
		m.box(Vector3(-0.62 + k * 0.15, 1.05, -0.3), Vector3(0.12, 0.13, 0.11), Color(0.93, 0.76, 0.45))
	for k in 6:
		var col: Color = [Color(0.85, 0.14, 0.1), Color(0.30, 0.62, 0.18), Color(0.60, 0.18, 0.40)][k % 3]
		m.box(Vector3(-0.63 + k * 0.1, 1.17, -0.18), Vector3(0.08, 0.08, 0.08), col)
	# griddle, sauce bottles
	StreetLife._cyl(m, Vector3(0.36, 0.98, -0.14), 0.27, 0.07, Color(0.09, 0.09, 0.09), 10)
	for k in 2:
		m.box(Vector3(0.3 + k * 0.14, 1.07, -0.16 + k * 0.06), Vector3(0.13, 0.03, 0.13), Color(0.88, 0.62, 0.24))
	for k in 2:
		var col: Color = [Color(0.82, 0.10, 0.08), Color(0.30, 0.55, 0.12)][k]
		m.box(Vector3(0.7, 1.1, -0.32 + k * 0.2), Vector3(0.08, 0.24, 0.08), col)
	# umbrella
	var hub := Vector3(0.1, 2.42, 0.1)
	m.beam(Vector3(0.1, 0.9, 0.25), hub, 0.04, STEEL)
	var other := Color(0.96, 0.94, 0.88)
	var main := Color(0.86, 0.14, 0.14) if body.b > body.r else Color(0.10, 0.45, 0.30)
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		var p0 := Vector3(hub.x + cos(a0) * 1.05, 2.05, hub.z + sin(a0) * 0.95)
		var p1 := Vector3(hub.x + cos(a1) * 1.05, 2.05, hub.z + sin(a1) * 0.95)
		var col := main if k % 2 == 0 else other
		m.face(p1, p0, hub, hub, col, true)
		m.face(p1 - Vector3(0, 0.11, 0), p0 - Vector3(0, 0.11, 0), p0, p1, col * 0.9, true)


## Vegetable seller: sloping crates, round baskets, sacks and a hanging scale.
static func _vegetables(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var green := Color(0.24, 0.58, 0.14)
	var tomato := Color(0.86, 0.12, 0.08)
	var onion := Color(0.66, 0.24, 0.42)
	# three sloping crates on a stand at the back
	_table(m, Vector3(0, 0, 0.16), 1.75, 0.5, 0.5, Color(0.55, 0.45, 0.28), PLANK)
	var tilt := Basis(Vector3.RIGHT, -0.38)
	var crops := [green, tomato, Color(0.55, 0.20, 0.55)]
	for k in 3:
		var c := Vector3(-0.58 + k * 0.58, 0.66, 0.14)
		m.tile("bark", Vector2(0.3, 0.3))
		m.box(c, Vector3(0.54, 0.14, 0.55), PLANK * 1.2, tilt)
		m.tile()
		for i in 5:
			var lp := Vector3(-0.17 + (i % 3) * 0.17 + 0.085 * float(i / 3), 0.11, -0.13 + (i / 3) * 0.24)
			m.box(c + tilt * lp, Vector3(0.15, 0.12, 0.22), crops[k] * rng.randf_range(0.8, 1.15), tilt * Basis(Vector3.UP, rng.randf()))
	_basket(m, Vector3(-0.64, 0.0, -0.34), 0.29, green * 1.15, rng)
	_basket(m, Vector3(0.0, 0.0, -0.4), 0.29, tomato, rng)
	# onions heaped on a sack, and a full sack with its mouth rolled down
	m.tile("cloth", Vector2(0.3, 0.3))
	m.box(Vector3(0.62, 0.03, -0.36), Vector3(0.66, 0.05, 0.5), Color(0.76, 0.64, 0.42))
	_limb(m, Vector3(1.0, 0.0, 0.12), Vector3(1.0, 0.56, 0.12), 0.18, 0.2, Color(0.78, 0.66, 0.44), 6)
	m.tile()
	_heap(m, Vector3(0.62, 0.05, -0.36), 0.26, 0.24, onion, rng, 6)
	_heap(m, Vector3(1.0, 0.52, 0.12), 0.19, 0.15, Color(0.74, 0.56, 0.32), rng, 6)
	# hanging scale on a pole at the side
	var iron := Color(0.20, 0.20, 0.22)
	m.box(Vector3(-0.95, 1.05, 0.3), Vector3(0.06, 2.1, 0.06), BAMBOO)
	m.beam(Vector3(-0.95, 2.05, 0.3), Vector3(-0.55, 2.05, -0.1), 0.045, BAMBOO)
	var hub := Vector3(-0.55, 1.76, -0.1)
	m.beam(Vector3(-0.55, 2.05, -0.1), hub, 0.02, iron)
	m.beam(hub + Vector3(-0.28, 0, 0), hub + Vector3(0.28, 0, 0), 0.035, iron)
	for s: float in [-0.28, 0.28]:
		var pan := hub + Vector3(s, -0.42, 0)
		for dx: float in [-0.11, 0.11]:
			_strip(m, hub + Vector3(s, 0, 0), pan + Vector3(dx, 0, 0), 0.014, iron)
		StreetLife._cyl(m, pan - Vector3(0, 0.03, 0), 0.13, 0.03, Color(0.80, 0.66, 0.28), 6)


## Beach snack stall: high red counter, heaps of puri and sev, rows of bulbs.
static func _bhel(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var red := Color(0.82, 0.08, 0.08)
	_table(m, Vector3(0, 0, -0.08), 1.8, 1.05, 0.8, red, Color(0.92, 0.90, 0.84))
	# pleats and a yellow hem on the cloth
	for k in 8:
		_flat(m, Vector3(-0.77 + k * 0.22, 0.5, -0.485), 0.07, 0.96, red * 0.7)
	_flat(m, Vector3(0, 0.93, -0.49), 1.82, 0.09, Color(0.98, 0.76, 0.12))
	# the great heap in the middle, ringed with smaller ones
	_heap(m, Vector3(0, 1.05, 0.05), 0.3, 0.52, Color(0.96, 0.72, 0.22), rng, 8)
	_heap(m, Vector3(-0.55, 1.05, -0.12), 0.27, 0.34, Color(0.93, 0.80, 0.52), rng, 8)
	_heap(m, Vector3(0.55, 1.05, -0.12), 0.27, 0.3, Color(0.90, 0.60, 0.26), rng, 8)
	# puris stuck over the pale heap
	for k in 5:
		var a := k * 2.39996
		var rf := 0.07 + 0.035 * k
		m.box(Vector3(-0.55 + cos(a) * rf, 1.36 - rf * 0.9, -0.12 + sin(a) * rf), Vector3(0.09, 0.06, 0.09), Color(0.95, 0.70, 0.34) * rng.randf_range(0.85, 1.1), Basis(Vector3.UP, a))
	# lemons and green chillies at the front
	for k in 6:
		m.box(Vector3(-0.22 + k * 0.085 - 0.04 * float(k > 2), 1.09 + 0.05 * float(k % 3 == 1), -0.38), Vector3(0.08, 0.08, 0.08), Color(0.92, 0.88, 0.12), Basis(Vector3.UP, 0.7))
	for k in 3:
		m.box(Vector3(0.36 + k * 0.05, 1.07, -0.4), Vector3(0.035, 0.035, 0.14), Color(0.18, 0.52, 0.12), Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)))
	# lamp frame: two posts, two bars, bulbs along them and the counter edge
	for x: float in [-0.9, 0.9]:
		m.box(Vector3(x, 1.55, -0.4), Vector3(0.045, 1.0, 0.045), STEEL)
	for y: float in [2.05, 1.82]:
		m.beam(Vector3(-0.9, y, -0.4), Vector3(0.9, y, -0.4), 0.025, Color(0.12, 0.12, 0.12))
		for k in 9:
			var x := -0.76 + k * 0.19 + (0.0 if y > 2.0 else 0.06)
			if x < 0.86:
				var p := Vector3(x, y - 0.07, -0.41)
				m.face(p + Vector3(0.045, 0, 0), p + Vector3(0, -0.065, 0), p + Vector3(-0.045, 0, 0), p + Vector3(0, 0.065, 0), Color(1.0, 0.95, 0.60), true)
	for k in 11:
		_flat(m, Vector3(-0.85 + k * 0.17, 1.02, -0.52), 0.055, 0.055, Color(1.0, 0.96, 0.66))
	m.box(Vector3(0, 2.2, -0.4), Vector3(1.9, 0.22, 0.05), Color(0.98, 0.74, 0.10))
	for k in 7:
		_flat(m, Vector3(-0.78 + k * 0.26, 2.2, -0.43), 0.13, 0.13, red)


# ------------------------------------------------------------------ painted-lane food stalls
# Modelled on the stall of the hand-painted reel lane (tools/art/reel/
# build_lane.py): dark steel, a worn blue tarpaulin, the food in the open.
# The seller stands at z 0.5 and buyers from z -0.75 outwards: both stay free.

const CHARCOAL := Color(0.15, 0.16, 0.18)
const DARK_STEEL := Color(0.27, 0.30, 0.35)
const BRIGHT_STEEL := Color(0.78, 0.80, 0.83)
const IRON := Color(0.09, 0.09, 0.11)
const WEATHERED := Color(0.45, 0.48, 0.38)    ## greyed wood: a true brown turns red at dusk


## Four corners anticlockwise as seen, a colour and a normal for each.
static func _quad4(m: MeshBuilder, p: Array, c: Array, n: Array) -> void:
	var base := m.verts.size()
	for k in 4:
		var v: Vector3 = p[k]
		var col: Color = c[k]
		m.verts.append(v)
		m.normals.append(n[k])
		m.colors.append(Color(col.r, col.g, col.b))
		var flat: bool = absf((n[k] as Vector3).y) > 0.7
		m.uvs.append(Vector2(v.x, v.z) / m._tile_m if flat else Vector2(v.x + v.z, -v.y) / m._tile_m)
		m.uv2s.append(m._tile)
	# a corner doubled up (the tip of a cone) needs one triangle only
	if (p[2] as Vector3).distance_squared_to(p[3]) > 1e-10:
		m.indices.append_array([base, base + 3, base + 2])
	if (p[0] as Vector3).distance_squared_to(p[1]) > 1e-10:
		m.indices.append_array([base, base + 2, base + 1])


## Smooth cloth or sheet metal through a grid of points, rows[j][i], with a
## colour at each point. Seen from the side where i runs right and j runs down.
## `under` > 0 adds the back, that much darker.
static func _sheet(m: MeshBuilder, rows: Array, cols: Array, under := 0.0) -> void:
	var nj := rows.size()
	var ni: int = rows[0].size()
	var nrm: Array = []
	for j in nj:
		var r: Array = []
		for i in ni:
			var dx: Vector3 = rows[j][mini(i + 1, ni - 1)] - rows[j][maxi(i - 1, 0)]
			var dz: Vector3 = rows[mini(j + 1, nj - 1)][i] - rows[maxi(j - 1, 0)][i]
			r.append(dz.cross(dx).normalized())
		nrm.append(r)
	for j in nj - 1:
		for i in ni - 1:
			var at := [[j + 1, i], [j + 1, i + 1], [j, i + 1], [j, i]]
			var p: Array = []
			var c: Array = []
			var n: Array = []
			for q: Array in at:
				p.append(rows[q[0]][q[1]])
				c.append(cols[q[0]][q[1]])
				n.append(nrm[q[0]][q[1]])
			_quad4(m, p, c, n)
			if under > 0.0:
				var drop := Vector3(0, -0.006, 0)
				_quad4(m, [p[1] + drop, p[0] + drop, p[3] + drop, p[2] + drop],
					[c[1] * under, c[0] * under, c[3] * under, c[2] * under], [-n[1], -n[0], -n[3], -n[2]])


## Turned shape about the upright axis through p: `prof` is (radius, height)
## going up the outside, `cols` one colour for each step of it. `dent` pushes
## one side in.
static func _turned(m: MeshBuilder, p: Vector3, prof: Array, cols: Array, n: int, dent := 0.0) -> void:
	for s in prof.size() - 1:
		var a: Vector2 = prof[s]
		var b: Vector2 = prof[s + 1]
		var col: Color = cols[mini(s, cols.size() - 1)]
		var slope := Vector2(b.y - a.y, a.x - b.x).normalized()
		for k in n:
			var pts: Array = []
			var nrm: Array = []
			var shade: Array = []
			for q: Array in [[k + 1, a], [k, a], [k, b], [k + 1, b]]:
				var ang: float = TAU * (int(q[0]) % n) / n
				var dir := Vector3(cos(ang), 0, sin(ang))
				var rad: Vector2 = q[1]
				var r := rad.x * (1.0 - (dent if int(q[0]) % n == n * 3 / 4 and s > 0 and s < 3 else 0.0))
				pts.append(p + dir * r + Vector3(0, rad.y, 0))
				nrm.append((dir * slope.x + Vector3(0, slope.y, 0)).normalized())
				shade.append(col)
			_quad4(m, pts, shade, nrm)


## Soft spots of another colour: (u, v, radius, strength) in the sheet's 0..1.
static func _blotches(rng: RandomNumberGenerator, n: int, r0: float, r1: float) -> Array:
	var out := []
	for k in n:
		out.append([rng.randf(), rng.randf(), rng.randf_range(r0, r1), rng.randf_range(0.5, 1.0)])
	return out


static func _blotch(list: Array, u: float, v: float) -> float:
	var t := 0.0
	for b: Array in list:
		var d := Vector2(u - float(b[0]), v - float(b[1])).length() / float(b[2])
		t = maxf(t, float(b[3]) * clampf(1.0 - d * d, 0.0, 1.0))
	return t


## Dark steel counter `w` wide and `h` high from z0 to z1: a thin bright rim
## and a front sheet mottled with soft warm patches.
static func _counter(m: MeshBuilder, w: float, h: float, z0: float, z1: float, nx: int, rng: RandomNumberGenerator) -> void:
	var zc := (z0 + z1) * 0.5
	var d := z1 - z0
	m.box(Vector3(0, 0.035, zc + 0.02), Vector3(w - 0.14, 0.07, d - 0.1), IRON)
	m.box(Vector3(0, (h - 0.04 + 0.07) * 0.5, zc), Vector3(w - 0.04, h - 0.11, d - 0.04), DARK_STEEL * 0.85)
	var spots := _blotches(rng, 6, 0.14, 0.3)
	var rows := []
	var cols := []
	for j in 5:
		var v := j / 4.0
		var r := []
		var c := []
		for i in nx + 1:
			var u := float(i) / nx
			r.append(Vector3((0.5 - u) * (w - 0.04), lerpf(h - 0.05, 0.07, v), z0 + 0.012))
			var base := DARK_STEEL * (rng.randf_range(0.8, 1.22) * (1.18 - 0.35 * v))
			c.append(base.lerp(Color(0.50, 0.49, 0.46), _blotch(spots, u, v) * 0.7))
		rows.append(r)
		cols.append(c)
	_sheet(m, rows, cols)
	# corner angles and the middle seam
	for x: float in [-w * 0.5 + 0.035, w * 0.08, w * 0.5 - 0.035]:
		_flat(m, Vector3(x, (h + 0.02) * 0.5, z0 + 0.006), 0.022, h - 0.12, DARK_STEEL * 1.45)
	m.box(Vector3(0, h - 0.025, zc), Vector3(w, 0.05, d), DARK_STEEL * 1.25)
	m.box(Vector3(0, h - 0.012, z0 - 0.004), Vector3(w + 0.01, 0.018, 0.014), BRIGHT_STEEL)
	_flat(m, Vector3(0, h - 0.052, z0 - 0.002), w, 0.014, CHARCOAL)
	_flat(m, Vector3(0, 0.09, z0 + 0.004), w - 0.04, 0.02, BRIGHT_STEEL * 0.6)


## Height of a tarpaulin at x (side to side) and z: `ridge` along z = zr,
## falling to `front` at z0 and `back` at z1, `lift` higher at +x.
static func _tarp_y(x: float, z: float, half: float, z0: float, z1: float, front: float, ridge: float, back: float, lift: float) -> float:
	var zr := lerpf(z0, z1, 0.55)
	var y := lerpf(front, ridge, pow((z - z0) / (zr - z0), 0.8)) if z < zr else lerpf(ridge, back, (z - zr) / (z1 - zr))
	var u := clampf((x + half) / (half * 2.0), 0.0, 1.0)
	# slack between the poles, most along the loose front
	var slack := sin(PI * u) * (0.02 + 0.09 * clampf((zr - z) / (zr - z0), 0.0, 1.0))
	return y + lift * u - slack


## A slack, patched tarpaulin with a drooping front edge.
static func _tarp(m: MeshBuilder, half: float, z0: float, z1: float, front: float, ridge: float, back: float, lift: float, col: Color, nx: int, rng: RandomNumberGenerator) -> void:
	var pale := _blotches(rng, 9, 0.07, 0.2)
	for k in 4:
		# wear along the front, where the sheet is handled and sunned
		pale.append([(k + rng.randf()) / 4.0, rng.randf_range(0.1, 0.55), rng.randf_range(0.1, 0.17), 1.0])
	var dim := _blotches(rng, 5, 0.15, 0.3)
	const T := [0.0, 0.0, 0.28, 0.55, 1.0]
	var rows := []
	var cols := []
	for j in T.size():
		var t: float = T[j]
		var r := []
		var c := []
		for i in nx + 1:
			var u := float(i) / nx
			var x := lerpf(-half, half, u)
			var z := lerpf(z0, z1, t)
			# creases: every other point stands proud
			var y := _tarp_y(x, z, half, z0, z1, front, ridge, back, lift) + (0.022 if (i + j / 2) % 2 == 0 else -0.012) * (1.0 - 0.5 * t)
			if i == 0 or i == nx:
				y -= 0.07
			if j == 0:
				# the hanging edge: ragged, deeper in places
				y -= 0.09 + 0.07 * absf(sin(u * 9.3 + 1.0)) + rng.randf_range(0.0, 0.04)
				z -= 0.015
				x += rng.randf_range(-0.02, 0.02)
			r.append(Vector3(x, y, z))
			var k := col * (rng.randf_range(0.88, 1.08) * (0.86 if j == 0 else 1.0))
			k = k.lerp(col * 0.62, _blotch(dim, u, t))
			c.append(k.lerp(Color(0.64, 0.68, 0.68), _blotch(pale, u, t) * rng.randf_range(0.6, 1.0)))
		rows.append(r)
		cols.append(c)
	m.tile("cloth", Vector2(0.9, 0.9))
	_sheet(m, rows, cols, 0.55)
	m.tile()


## A soft square pav sitting at p: brown top, cream sides.
static func _bun(m: MeshBuilder, p: Vector3, s: float, yaw: float, rng: RandomNumberGenerator) -> void:
	var crust := Color(0.66, 0.42, 0.14) * rng.randf_range(0.9, 1.12)
	var crumb := Color(0.97, 0.88, 0.66)
	var bs := Basis(Vector3.UP, yaw)
	var rings := []
	for lv: Vector2 in [Vector2(0.92, 0.0), Vector2(1.0, 0.38), Vector2(0.8, 0.63)]:
		var ring := []
		for k in 8:
			var a := TAU * k / 8.0
			var d := Vector3(cos(a), 0, sin(a)) * (0.6 if k % 2 == 1 else 0.52)
			ring.append(p + bs * (d * s * lv.x + Vector3(0, s * lv.y, 0)))
		rings.append(ring)
	var cols := [crumb * 0.82, crumb.lerp(crust, 0.12), crust]
	var out := [-0.1, 0.35, 1.2]
	for l in 2:
		for k in 8:
			var q: Array = []
			var c: Array = []
			var n: Array = []
			for at: Array in [[l, (k + 1) % 8], [l, k], [l + 1, k], [l + 1, (k + 1) % 8]]:
				var v: Vector3 = rings[at[0]][at[1]]
				q.append(v)
				c.append(cols[at[0]])
				var side := Vector3(v.x - p.x, 0, v.z - p.z).normalized()
				n.append((side + Vector3(0, out[at[0]], 0)).normalized())
			_quad4(m, q, c, n)
	var top := p + Vector3(0, s * 0.71, 0)
	for k in 4:
		var a: Vector3 = rings[2][k * 2]
		var b: Vector3 = rings[2][k * 2 + 1]
		var c: Vector3 = rings[2][(k * 2 + 2) % 8]
		var up := Vector3.UP
		_quad4(m, [c, b, a, top], [crust, crust, crust, crust * 1.12], [up, up, up, up])


## A small fried ball, centre p.
static func _ball(m: MeshBuilder, p: Vector3, r: float, col: Color, n := 6) -> void:
	_turned(m, p, [Vector2(0, -r * 0.6), Vector2(r * 0.95, -r * 0.3), Vector2(r, r * 0.2), Vector2(r * 0.6, r * 0.62), Vector2(0, r * 0.75)],
		[col * 0.75, col * 0.9, col, col * 1.1], n)


## Tiffin boxes waiting on a board: two rows of steel dabbas with dark bands.
static func _tiffin_rack(m: MeshBuilder, p: Vector3, rng: RandomNumberGenerator) -> void:
	for z: float in [-0.26, 0.26]:
		for x: float in [-0.13, 0.13]:
			m.box(p + Vector3(x, 0.14, z), Vector3(0.04, 0.28, 0.04), CHARCOAL)
	m.tile("bark", Vector2(0.4, 0.4))
	m.box(p + Vector3(0, 0.3, 0), Vector3(0.36, 0.04, 0.66), WEATHERED)
	m.tile()
	for i in 6:
		var q := p + Vector3(-0.085 + 0.17 * (i / 3), 0.32, -0.205 + 0.205 * (i % 3))
		var r := 0.078
		var h := 0.085 * rng.randf_range(0.92, 1.08)
		var steel := BRIGHT_STEEL * rng.randf_range(0.8, 0.95)
		var prof := [Vector2(r, 0)]
		var cols := []
		for t in 3:
			prof.append(Vector2(r, h * (t + 1) - 0.018))
			prof.append(Vector2(r, h * (t + 1)))
			cols.append_array([steel, CHARCOAL])
		prof.append(Vector2(0, h * 3 + 0.024))
		cols.append(steel * 1.1)
		_turned(m, q, prof, cols, 6)
		# the carrying loop
		var top := h * 3 + 0.065
		for s: float in [-1.0, 1.0]:
			_strip(m, q + Vector3(s * r * 0.9, h * 2.6, 0), q + Vector3(s * r * 0.7, top, 0), 0.012, DARK_STEEL)
		_strip(m, q + Vector3(-r * 0.7, top, 0), q + Vector3(r * 0.7, top, 0), 0.012, DARK_STEEL)


## Vada pav stall of the reel: karahi, a pile of pav, chillies and chutney
## under a sagging blue tarpaulin.
static func _vada_pav(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	var rack := rng.randf() < 1.0 / 3.0
	_counter(m, 2.2, 0.95, -0.47, 0.33, 9, rng)
	# four wooden posts and the rails the sheet lies over, higher at +x
	var wood := WEATHERED
	var tops := {}
	m.tile("bark", Vector2(0.25, 0.8))
	for x: float in [-1.16, 1.16]:
		for z: float in [-0.52, 0.56]:
			var y := _tarp_y(x, z, 1.36, -0.76, 0.68, 2.08, 2.46, 2.3, 0.24) - 0.06
			tops[Vector2(x, z)] = Vector3(x, y - 0.03, z)
			m.box(Vector3(x, y * 0.5, z), Vector3(0.065, y, 0.065), wood * (1.15 if z < 0.0 else 0.85))
	for x: float in [-1.16, 1.16]:
		m.beam(tops[Vector2(x, -0.52)], tops[Vector2(x, 0.56)], 0.045, wood * 0.6)
	m.beam(tops[Vector2(-1.16, 0.56)], tops[Vector2(1.16, 0.56)], 0.05, wood * 0.6)
	m.tile()
	_tarp(m, 1.36, -0.76, 0.68, 2.08, 2.46, 2.3, 0.24, Color(0.12, 0.35, 0.74), 10, rng)

	# karahi on its burner: golden oil and vadas
	var k := Vector3(0.34, 0.95, 0.05)
	m.box(k + Vector3(0, 0.035, 0), Vector3(0.3, 0.07, 0.3), IRON * 1.6)
	_turned(m, k + Vector3(0, 0.07, 0), [Vector2(0.13, 0), Vector2(0.11, 0.035)], [Color(1.0, 0.62, 0.12)], 6)
	var b := k + Vector3(0, 0.085, 0)
	_turned(m, b, [Vector2(0.07, 0), Vector2(0.21, 0.035), Vector2(0.29, 0.11), Vector2(0.32, 0.19), Vector2(0.292, 0.19), Vector2(0.27, 0.14)],
		[IRON, IRON * 1.2, IRON * 1.4, Color(0.40, 0.40, 0.43), IRON * 1.1], 11)
	_turned(m, b, [Vector2(0.272, 0.142), Vector2(0, 0.146)], [Color(0.93, 0.62, 0.10)], 11)
	for i in 6:
		var a := i * 2.39996
		var r := 0.05 + 0.032 * i
		_ball(m, b + Vector3(cos(a) * r, 0.158, sin(a) * r * 0.9), 0.052, Color(0.90, 0.60, 0.14) * rng.randf_range(0.85, 1.1), 4)
	for i in 6:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.06, 0.24)
		var q := b + Vector3(cos(a) * r, 0.149, sin(a) * r)
		var s := rng.randf_range(0.014, 0.028)
		m.face(q + Vector3(s, 0, 0), q + Vector3(0, 0, -s), q + Vector3(-s, 0, 0), q + Vector3(0, 0, s), Color(1.0, 0.86, 0.45))
	for s: float in [-1.0, 1.0]:
		var e := b + Vector3(s * 0.31, 0.175, 0)
		var out := e + Vector3(s * 0.07, 0.05, 0)
		m.beam(e + Vector3(0, 0, -0.06), out + Vector3(0, 0, -0.045), 0.02, IRON * 1.5)
		m.beam(out + Vector3(0, 0, -0.045), out + Vector3(0, 0, 0.045), 0.02, IRON * 1.5)
		m.beam(out + Vector3(0, 0, 0.045), e + Vector3(0, 0, 0.06), 0.02, IRON * 1.5)

	# pav piled on a steel tray, front left as the buyer sees it
	var t := Vector3(0.86, 0.95, -0.24)
	m.box(t + Vector3(0, 0.008, 0), Vector3(0.45, 0.016, 0.34), BRIGHT_STEEL * 0.75)
	for spot: Vector3 in [Vector3(-1, 0, -0.5), Vector3(0, 0, -0.5), Vector3(1, 0, -0.5), Vector3(-1, 0, 0.5), Vector3(0, 0, 0.5), Vector3(1, 0, 0.5),
			Vector3(-0.5, 1, 0), Vector3(0.5, 1, 0), Vector3(0, 2, 0)]:
		_bun(m, t + Vector3(spot.x * 0.14, 0.016 + spot.y * 0.086, spot.z * 0.148), 0.134, rng.randf_range(-0.12, 0.12), rng)

	# a tray of green chillies
	var c := Vector3(-0.04, 0.95, -0.27)
	m.box(c + Vector3(0, 0.02, 0), Vector3(0.36, 0.04, 0.26), DARK_STEEL * 1.3)
	for i in 9:
		var q := c + Vector3(rng.randf_range(-0.11, 0.11), 0.048 + 0.05 * (1.0 - i / 14.0) * rng.randf(), rng.randf_range(-0.08, 0.08))
		var a := rng.randf_range(-0.8, 0.8)
		var d := Vector3(cos(a), 0, sin(a)) * 0.065
		var g := Color(0.22, 0.52, 0.09) * rng.randf_range(0.75, 1.3)
		var mid := q + Vector3(0, 0.018, 0)
		_limb(m, q - d, mid, 0.008, 0.017, g, 3)
		_limb(m, mid, q + d, 0.017, 0.003, g * 1.1, 3)
	# green chutney in a steel bowl
	var g := Vector3(0.3, 0.95, -0.34)
	_turned(m, g, [Vector2(0.055, 0), Vector2(0.1, 0.075), Vector2(0.088, 0.078), Vector2(0.08, 0.055), Vector2(0, 0.058)],
		[BRIGHT_STEEL * 0.8, BRIGHT_STEEL, BRIGHT_STEEL * 0.6, Color(0.36, 0.55, 0.10)], 6)
	# newspaper to wrap them in
	for i in 4:
		m.box(Vector3(-0.53 + rng.randf_range(-0.01, 0.01), 0.963 + i * 0.026, -0.24 + rng.randf_range(-0.01, 0.01)), Vector3(0.28, 0.024, 0.24),
			Color(0.88, 0.87, 0.82) * (1.0 if i % 2 == 0 else 0.76), Basis(Vector3.UP, rng.randf_range(-0.07, 0.07)))
	for i in 4:
		var ln := Vector3(-0.54, 1.056, -0.3 + i * 0.04)
		m.face(ln + Vector3(-0.1, 0, 0.006), ln + Vector3(0.1, 0, 0.006), ln + Vector3(0.1, 0, -0.006), ln + Vector3(-0.1, 0, -0.006), Color(0.35, 0.36, 0.38))
	# two tall steel canisters
	for spec: Vector3 in [Vector3(-0.66, 0.095, 0.36), Vector3(-0.88, 0.08, 0.27)]:
		var r := spec.y
		var h := spec.z
		var at := Vector3(spec.x, 0.95, 0.1)
		_turned(m, at, [Vector2(r, 0), Vector2(r, h * 0.3), Vector2(r * 1.06, h * 0.34), Vector2(r, h * 0.38), Vector2(r, h * 0.92), Vector2(r * 1.06, h), Vector2(0, h * 1.05)],
			[BRIGHT_STEEL * 0.82, BRIGHT_STEEL, BRIGHT_STEEL * 0.7, BRIGHT_STEEL * 0.9, BRIGHT_STEEL * 0.55, BRIGHT_STEEL], 6)
	if rack:
		_tiffin_rack(m, Vector3(-1.44, 0.0, -0.06), rng)


## Tea stall: a small counter, kettle and pot on the flame, glasses of tea,
## biscuit jars, a bench and an old tarp roped back on two posts.
static func _chai(m: MeshBuilder, rng: RandomNumberGenerator) -> void:
	_counter(m, 1.4, 0.9, -0.38, 0.3, 6, rng)
	# two poles at the back; the sheet reaches forward, held up by ropes
	var wood := WEATHERED * 0.92
	m.tile("bark", Vector2(0.25, 0.8))
	for x: float in [-0.74, 0.74]:
		m.box(Vector3(x, 1.24, 0.44), Vector3(0.06, 2.48, 0.06), wood)
	m.beam(Vector3(-0.78, 2.1, 0.41), Vector3(0.78, 2.17, 0.41), 0.045, wood * 0.7)
	m.tile()
	var old := Color(0.34, 0.45, 0.58)
	_tarp(m, 0.88, -0.58, 0.62, 1.99, 2.25, 2.14, 0.08, old, 7, rng)
	var rope := Color(0.72, 0.64, 0.45)
	for x: float in [-1.0, 1.0]:
		var y := _tarp_y(0.86 * x, -0.58, 0.88, -0.58, 0.62, 1.99, 2.25, 2.14, 0.08) - 0.07
		m.beam(Vector3(0.86 * x, y, -0.57), Vector3(0.74 * x, 2.46, 0.43), 0.012, rope)
	# the spare end rolled up and tied to one pole
	m.tile("tarp", Vector2(0.5, 0.5))
	_limb(m, Vector3(0.8, 1.35, 0.43), Vector3(0.79, 1.75, 0.43), 0.03, 0.085, old * 0.8, 6)
	_limb(m, Vector3(0.79, 1.75, 0.43), Vector3(0.79, 2.16, 0.43), 0.085, 0.05, old * 0.95, 6)
	m.tile()
	_limb(m, Vector3(0.794, 1.72, 0.43), Vector3(0.793, 1.76, 0.43), 0.092, 0.092, rope, 6)

	# stove with two rings, the pot and the kettle
	m.box(Vector3(0.36, 0.93, 0.03), Vector3(0.56, 0.06, 0.3), IRON * 1.5)
	for x: float in [0.23, 0.5]:
		_turned(m, Vector3(x, 0.96, 0.03), [Vector2(0.095, 0), Vector2(0.075, 0.035)], [Color(1.0, 0.60, 0.10)], 6)
		m.box(Vector3(x, 0.93, -0.125), Vector3(0.03, 0.03, 0.015), BRIGHT_STEEL)
	_flat(m, Vector3(0.36, 0.93, -0.124), 0.09, 0.02, Color(1.0, 0.5, 0.08))
	var p := Vector3(0.5, 0.99, 0.03)
	_turned(m, p, [Vector2(0.09, 0), Vector2(0.13, 0.04), Vector2(0.122, 0.17), Vector2(0.135, 0.19), Vector2(0.11, 0.188), Vector2(0, 0.17)],
		[BRIGHT_STEEL * 0.6, BRIGHT_STEEL * 0.85, BRIGHT_STEEL, BRIGHT_STEEL * 0.5, Color(0.62, 0.36, 0.16)], 10, 0.2)
	var q := Vector3(0.21, 0.99, 0.03)
	var al := Color(0.70, 0.72, 0.76)
	_turned(m, q, [Vector2(0.08, 0), Vector2(0.11, 0.05), Vector2(0.095, 0.12), Vector2(0.05, 0.15), Vector2(0.025, 0.155), Vector2(0, 0.18)],
		[al * 0.7, al, al * 1.1, al * 0.8, IRON], 6)
	_limb(m, q + Vector3(-0.08, 0.05, 0), q + Vector3(-0.17, 0.155, -0.02), 0.026, 0.012, al * 0.9, 5)
	for s: Array in [[Vector3(-0.065, 0.12, 0), Vector3(-0.04, 0.23, 0)], [Vector3(-0.04, 0.23, 0), Vector3(0.05, 0.23, 0)], [Vector3(0.05, 0.23, 0), Vector3(0.08, 0.11, 0)]]:
		m.beam(q + s[0], q + s[1], 0.018, IRON)

	# six small glasses of tea
	m.box(Vector3(-0.22, 0.906, -0.25), Vector3(0.54, 0.012, 0.13), BRIGHT_STEEL * 0.75)
	for i in 6:
		var at := Vector3(-0.44 + i * 0.088, 0.912, -0.25 + 0.012 * (i % 2))
		var tea := Color(0.66, 0.36, 0.13) * rng.randf_range(0.92, 1.1)
		_turned(m, at, [Vector2(0.023, 0), Vector2(0.031, 0.075), Vector2(0.034, 0.096), Vector2(0, 0.084)],
			[tea, Color(0.80, 0.84, 0.82), tea * 1.15], 5)
	# two jars of biscuits
	for i in 2:
		var at := Vector3(-0.5 + i * 0.22, 0.9, 0.08 - 0.03 * i)
		var bis := Color(0.83, 0.60, 0.28) if i == 0 else Color(0.72, 0.45, 0.20)
		var glass := Color(0.70, 0.80, 0.80)
		_turned(m, at, [Vector2(0.088, 0), Vector2(0.092, 0.07), Vector2(0.092, 0.2), Vector2(0.062, 0.235), Vector2(0.068, 0.265), Vector2(0, 0.272)],
			[bis * 0.8, bis, glass, Color(0.82, 0.14, 0.10), Color(0.90, 0.20, 0.12)], 6)
		# the shine of the glass
		_flat(m, at + Vector3(0.045, 0.12, -0.091), 0.01, 0.17, Color(0.96, 0.98, 0.96))

	# a low bench for the drinkers
	m.tile("bark", Vector2(0.4, 0.4))
	var bench := WEATHERED
	m.box(Vector3(-1.04, 0.43, -0.08), Vector3(0.28, 0.05, 0.92), bench)
	for z: float in [-0.46, 0.30]:
		for x: float in [-1.14, -0.94]:
			m.box(Vector3(x, 0.2, z), Vector3(0.045, 0.41, 0.045), bench * 0.7)
	m.beam(Vector3(-1.04, 0.18, -0.46), Vector3(-1.04, 0.18, 0.30), 0.035, bench * 0.6)
	m.tile()
