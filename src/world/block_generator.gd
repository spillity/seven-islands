class_name BlockGenerator
extends RefCounted
## Builds one 200 m block from a seed, following MapLayout: street buildings
## on built lots, water and the sea wall on sea lots, sand, maidans, Island
## Rail track and halts, and landmark props. Deterministic: the same block and
## seed always give the same geometry.
##
## Output node layout (all positions local to the block origin):
##   Ground      roads, footpaths, kerbs, lot floors, sea wall   1 draw call
##   Shell0..3   building shells per built lot     1 draw call each, cast shadows
##   Detail0..3  windows, balconies, signs, laundry  hidden past DETAIL_RANGE
##   Props0..3   lamps, trees, stalls, wires, signals  hidden past PROPS_RANGE
##   Cutout0..3  alpha-tested railings and leaves    hidden past CUT_RANGE
##   Collision   StaticBody3D: lot ground, buildings, walls and stalls
##   Occluder    OccluderInstance3D from building boxes (built blocks only)
## Up to 17 meshes per block, but the ranges hide most lots' details, so a
## 3x3 ring draws about 60-90.

const B := CityLayout.BLOCK
const FLOOR_H := 3.2
## Ranges are from each per-lot mesh's centre; a lot's far corner is 71 m out.
const DETAIL_RANGE := 115.0
## Ranges run from the middle of a 100 m quarter block, so what stands at its
## near edge shows up some 60 m closer than the number.
const PROPS_RANGE := 160.0
const CUT_RANGE := 160.0          ## tree crowns
const WATER_Y := -1.1         ## sea surface, below the promenade
const LOTS := [Vector2(0, 0), Vector2(100, 0), Vector2(0, 100), Vector2(100, 100)]
const LOT_IDX := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
## Lot kinds that get street buildings. Others are open ground or water.
const BUILT_KINDS := ["chawl", "seafront", "market", "fort", "colaba", "mill"]


class Building:
	var xf: Transform3D        ## local building frame -> block space (front faces +Z local)
	var width: float
	var depth: float
	var floors: int
	var style: String
	var seed_v := 0            ## colours and variants on the real-street map
	var lane := Vector2i.ZERO  ## which 70 m patch of the city, for shop trades
	var yard := 0.0            ## front yard depth behind a compound wall, metres
	var open_left := false     ## no neighbour against the -X / +X side wall
	var open_right := false
	var walls: Array = []      ## garden walls: [centre, size] boxes that stop people and cars
	var shades: Array = []     ## awnings: [Transform3D, size] boxes only the camera keeps out of


static func generate(b: Vector2i, world_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = BlockCoords.block_seed(b, world_seed)
	var root := Node3D.new()
	root.name = "Block_%s" % BlockCoords.block_id(b)
	root.set_meta("block", b)

	var mat := WorldMaterials.world()
	var ground := MeshBuilder.new()
	# props and alpha-tested cutouts (railings, leaves) are split per lot:
	# visibility ranges are measured from a mesh's centre, so a block-wide
	# mesh would only show when the camera is near the block's middle
	var props: Array[MeshBuilder] = []
	var cuts: Array[MeshBuilder] = []
	var prop_signs: Array[MeshBuilder] = []
	for li in LOTS.size():
		props.append(MeshBuilder.new())
		cuts.append(MeshBuilder.new())
		prop_signs.append(MeshBuilder.new())
	var solids: Array[AABB] = []   ## extra collision boxes (sea wall, platforms, stalls)
	_build_ground(ground, ground, b)
	_build_lot_grounds(ground, props, cuts, b, rng, solids)
	_add_mesh(root, "Ground", ground, mat, false, 0.0)

	var buildings: Array[Building] = []
	var total_tris := ground.triangle_count()
	for li in LOTS.size():
		var kind := lot_kind_local(b, li)
		if not BUILT_KINDS.has(kind):
			continue
		var lot_buildings := _plan_lot(LOTS[li], rng)
		var shell := MeshBuilder.new()
		var detail := MeshBuilder.new()
		var boards := MeshBuilder.new()
		for bd in lot_buildings:
			var s := MeshBuilder.new()
			var d := MeshBuilder.new()
			var c := MeshBuilder.new()
			var sg := MeshBuilder.new()
			_build_building(bd, s, d, rng, c, sg)
			shell.append_transformed(s, bd.xf)
			detail.append_transformed(d, bd.xf)
			boards.append_transformed(sg, bd.xf)
			cuts[li].append_transformed(c, bd.xf)
		buildings.append_array(lot_buildings)
		_add_mesh(root, "Shell%d" % li, shell, mat, true, 0.0)
		_add_mesh(root, "Detail%d" % li, detail, mat, false, DETAIL_RANGE, boards, WorldMaterials.signs())
		total_tris += shell.triangle_count() + detail.triangle_count() + boards.triangle_count()
		_build_lot_props(props[li], LOTS[li], rng, cuts[li])
	_build_junction_props(props, b)
	_build_landmarks(props, cuts, prop_signs, b, solids)
	var cut_mat := WorldMaterials.cutout()
	for li in LOTS.size():
		_add_mesh(root, "Props%d" % li, props[li], mat, false, PROPS_RANGE, prop_signs[li], WorldMaterials.signs())
		_add_mesh(root, "Cutout%d" % li, cuts[li], cut_mat, false, CUT_RANGE)
		total_tris += props[li].triangle_count() + cuts[li].triangle_count()

	_add_collision(root, buildings, b, solids)
	if not buildings.is_empty():
		_add_occluder(root, buildings)
	root.set_meta("buildings", buildings.size())
	root.set_meta("triangles", total_tris)
	return root


## Lot index (LOTS order) of a block-local point.
static func _li_at(x: float, z: float) -> int:
	return (1 if x >= 100.0 else 0) + (2 if z >= 100.0 else 0)


## Lot kind for lot index li (LOTS order) of block b, from MapLayout.
static func lot_kind_local(b: Vector2i, li: int) -> String:
	return MapLayout.lot_kind(Vector2i(b.x * 2, b.y * 2) + LOT_IDX[li])


## Lot kind at a block-local point (may fall in a neighbouring block).
static func _kind_at(b: Vector2i, x: float, z: float) -> String:
	var o := CityLayout.block_origin(b)
	return MapLayout.lot_kind(Vector2i(floori((o.x + x) / MapLayout.LOT), floori((o.z + z) / MapLayout.LOT)))


## Whether the road segment on block-local line L (0/100/200) starting at
## local s (-100..200, 100 m long) exists. axis 0 runs along x, axis 1 along z.
static func _seg(b: Vector2i, axis: int, L: float, s: float) -> bool:
	var o := CityLayout.block_origin(b)
	if axis == 0:
		return MapLayout.road_exists(0, o.z + L, o.x + s + 50.0)
	return MapLayout.road_exists(1, o.x + L, o.z + s + 50.0)


static func _junction(b: Vector2i, jx: float, jz: float) -> bool:
	return _seg(b, 0, jz, jx - 100.0) or _seg(b, 0, jz, jx) or _seg(b, 1, jx, jz - 100.0) or _seg(b, 1, jx, jz)


## One merged mesh for the far ring: building boxes, water and road colours.
static func generate_far_mesh(b: Vector2i, world_seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = BlockCoords.block_seed(b, world_seed)
	var m := MeshBuilder.new()
	for li in LOTS.size():
		var kind := lot_kind_local(b, li)
		var lm: Vector2 = LOTS[li]
		var g := _ground_tile(kind)
		m.tile(g[0], Vector2(g[1], g[1]))
		m.quad(lm.x, lm.y, lm.x + 100.0, lm.y + 100.0, WATER_Y if kind == "sea" else 0.0, Color.WHITE)
	m.tile("asphalt", Vector2(4, 4))
	for L: float in [0.0, 100.0, 200.0]:
		for s: float in [0.0, 100.0]:
			if _seg(b, 1, L, s):
				m.quad(maxf(L - CityLayout.ROAD_HALF, 0), s, minf(L + CityLayout.ROAD_HALF, B), s + 100.0, 0.02, Palette.ASPHALT)
			if _seg(b, 0, L, s):
				m.quad(s, maxf(L - CityLayout.ROAD_HALF, 0), s + 100.0, minf(L + CityLayout.ROAD_HALF, B), 0.02, Palette.ASPHALT)
	for li in LOTS.size():
		if not BUILT_KINDS.has(lot_kind_local(b, li)):
			continue
		for bd in _plan_lot(LOTS[li], rng):
			var h := bd.floors * FLOOR_H
			var c := bd.xf * Vector3(0, h * 0.5, -bd.depth * 0.5)
			var col: Color = Palette.WALLS[rng.randi() % Palette.WALLS.size()]
			m.tile("wall_%d" % (rng.randi() % 6), Vector2(3.6, FLOOR_H))
			m.box(c, Vector3(bd.width, h, bd.depth), col, bd.xf.basis)
	return m.build(WorldMaterials.world())


static func _add_mesh(root: Node3D, name: String, mb: MeshBuilder, mat: Material, shadows: bool, range_end: float, extra: MeshBuilder = null, extra_mat: Material = null) -> void:
	if mb.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mb.build(mat)
	if extra != null and not extra.is_empty():
		extra.build(extra_mat, mi.mesh)   # second surface, same node and range
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		mi.visibility_range_end = range_end
		mi.visibility_range_end_margin = 5.0
	root.add_child(mi)


# ---------------------------------------------------------------- ground

static func _build_ground(m: MeshBuilder, kerbs: MeshBuilder, b: Vector2i) -> void:
	var rh := CityLayout.ROAD_HALF
	var ww := CityLayout.WALK_WIDTH
	var kh := CityLayout.KERB_H
	var lines := [0.0, 100.0, 200.0]
	var segs := [0.0, 100.0]
	m.tile("asphalt", Vector2(4, 4))
	# carriageways per 100 m segment, run through the junction squares and
	# clipped to this block so neighbours meet without overlap
	for L: float in lines:
		for s: float in segs:
			if _seg(b, 1, L, s):
				m.quad(maxf(L - rh, 0), maxf(s - rh, 0), minf(L + rh, B), minf(s + 100.0 + rh, B), 0.0, Palette.ASPHALT)
			if _seg(b, 0, L, s):
				m.quad(maxf(s - rh, 0), maxf(L - rh, 0), minf(s + 100.0 + rh, B), minf(L + rh, B), 0.001, Palette.ASPHALT)
	m.tile()
	# centre markings, dashed, skipping junctions
	for L: float in lines:
		if L <= 0.0 or L >= B:
			continue
		for s: float in segs:
			var on_z := _seg(b, 1, L, s)
			var on_x := _seg(b, 0, L, s)
			for k in range(0, 100, 6):
				var a := s + k
				if _near_junction(a, rh + ww) or _near_junction(a + 3.0, rh + ww):
					continue
				if on_z:
					m.quad(L - 0.08, a, L + 0.08, a + 3.0, 0.01, Palette.MARKING)
				if on_x:
					m.quad(a, L - 0.08, a + 3.0, L + 0.08, 0.01, Palette.MARKING)
	m.tile("paving", Vector2(2, 2))
	# footpaths: raised strips beside every existing road segment
	for L: float in lines:
		for side: float in [-1.0, 1.0]:
			var inner := L + side * rh
			var outer := L + side * (rh + ww)
			var lo := maxf(minf(inner, outer), 0.0)
			var hi := minf(maxf(inner, outer), B)
			if hi <= lo:
				continue
			for s: float in segs:
				var s0 := s + rh
				var s1 := s + 100.0 - rh
				if _seg(b, 1, L, s):
					m.box(Vector3((lo + hi) * 0.5, kh * 0.5, (s0 + s1) * 0.5), Vector3(hi - lo, kh, s1 - s0), Palette.FOOTPATH)
				if _seg(b, 0, L, s):
					m.box(Vector3((s0 + s1) * 0.5, kh * 0.5, (lo + hi) * 0.5), Vector3(s1 - s0, kh, hi - lo), Palette.FOOTPATH)
			# painted kerb stripe (black and yellow blocks) on the road edge
			var ke := inner
			if ke <= 0.0 or ke >= B:
				continue
			for k in range(0, int(B), 3):
				var a := float(k)
				if _near_junction(a + 1.5, rh + ww) or (k / 3) % 2 == 1:
					continue
				var sg := 0.0 if a < 100.0 else 100.0
				if _seg(b, 1, L, sg):
					kerbs.box(Vector3(ke, kh * 0.5 + 0.01, a + 1.5), Vector3(0.22, kh + 0.02, 3.0), Palette.KERB)
				if _seg(b, 0, L, sg):
					kerbs.box(Vector3(a + 1.5, kh * 0.5 + 0.01, ke), Vector3(3.0, kh + 0.02, 0.22), Palette.KERB)
	m.tile()
	# zebra crossings on each existing junction arm
	for jx: float in lines:
		for jz: float in lines:
			for arm in 4:
				var dir: Vector2 = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)][arm]
				var exists := _seg(b, 0, jz, jx if dir.x > 0 else jx - 100.0) if dir.y == 0 else _seg(b, 1, jx, jz if dir.y > 0 else jz - 100.0)
				if not exists:
					continue
				var cx: float = jx + dir.x * (rh + 2.0)
				var cz: float = jz + dir.y * (rh + 2.0)
				for k in range(-3, 4):
					var off := k * 1.8
					var px := cx + (off if dir.x == 0 else 0.0)
					var pz := cz + (off if dir.y == 0 else 0.0)
					if px < 0.5 or pz < 0.5 or px > B - 0.5 or pz > B - 0.5:
						continue
					var sx := 0.9 if dir.x == 0 else 3.0
					var sz := 0.9 if dir.y == 0 else 3.0
					m.quad(px - sx * 0.5, pz - sz * 0.5, px + sx * 0.5, pz + sz * 0.5, 0.012, Palette.MARKING)


## Ground tile and metres-per-repeat for a lot kind.
static func _ground_tile(kind: String) -> Array:
	match kind:
		"sea": return ["water", 6.0]
		"beach": return ["sand", 3.0]
		"maidan": return ["grass", 4.0]
		"rail", "station": return ["ballast", 2.0]
	return ["dust", 3.0]


## Lot floors by kind, plus the coast: water, the sea wall promenade with its
## lamps and tetrapods, Chowpatty's sand, maidans, Island Rail track and halts.
static func _build_lot_grounds(m: MeshBuilder, props_l: Array[MeshBuilder], cuts: Array[MeshBuilder], b: Vector2i, rng: RandomNumberGenerator, solids: Array[AABB]) -> void:
	var rh := CityLayout.ROAD_HALF
	var edge := rh + CityLayout.WALK_WIDTH
	for li in LOTS.size():
		var kind := lot_kind_local(b, li)
		var lm: Vector2 = LOTS[li]
		var g := _ground_tile(kind)
		var props := props_l[li]
		var cut := cuts[li]
		m.tile(g[0], Vector2(g[1], g[1]))
		match kind:
			"sea":
				m.quad(lm.x, lm.y, lm.x + 100.0, lm.y + 100.0, WATER_Y, Color.WHITE)
				_sea_edges(m, props, b, lm, rng, solids)
			"beach":
				_beach(m, props, cut, b, lm, rng)
			"maidan":
				m.quad(lm.x, lm.y, lm.x + 100.0, lm.y + 100.0, -0.01, Color.WHITE)
				_maidan(m, props, cut, lm, rng)
			"rail", "station":
				m.quad(lm.x, lm.y, lm.x + 100.0, lm.y + 100.0, -0.01, Color.WHITE)
				_rail(m, props, cut, lm, kind == "station", rng, solids)
			_:
				m.quad(lm.x, lm.y, lm.x + 100.0, lm.y + 100.0, -0.01, Color.WHITE)
	m.tile()


## Sea wall wherever an existing road runs along a sea lot's edge: a stone
## face down into the water, a low parapet, the promenade's lamp string and
## a scatter of concrete tetrapods at the foot.
static func _sea_edges(m: MeshBuilder, props: MeshBuilder, b: Vector2i, lm: Vector2, rng: RandomNumberGenerator, solids: Array[AABB]) -> void:
	var edge := CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH
	var kh := CityLayout.KERB_H
	# side: 0 west (x = lm.x), 1 east, 2 north (z = lm.y), 3 south
	for side in 4:
		var axis := 1 if side < 2 else 0
		var L: float = (lm.x if side == 0 else lm.x + 100.0) if side < 2 else (lm.y if side == 2 else lm.y + 100.0)
		var s: float = lm.y if side < 2 else lm.x
		if not _seg(b, axis, L, s):
			continue
		var sgn := 1.0 if side == 0 or side == 2 else -1.0   # toward the water
		var w := L + sgn * edge
		# wall runs the segment plus the junction squares at its ends, so corners close
		var a0 := maxf(s - edge, 0.0)
		var a1 := minf(s + 100.0 + edge, B)
		var depth := kh - WATER_Y + 0.6
		var cy := (kh + WATER_Y - 0.6) * 0.5
		m.tile("stone", Vector2(2.0, depth))
		var c := Vector3(w + sgn * 0.4, cy, (a0 + a1) * 0.5) if axis == 1 else Vector3((a0 + a1) * 0.5, cy, w + sgn * 0.4)
		var sz := Vector3(0.8, depth, a1 - a0) if axis == 1 else Vector3(a1 - a0, depth, 0.8)
		m.box(c, sz, Color(0.92, 0.88, 0.82))
		# parapet: low, wide, people sit on it at golden hour
		var pc := Vector3(w + sgn * 0.3, kh + 0.3, (a0 + a1) * 0.5) if axis == 1 else Vector3((a0 + a1) * 0.5, kh + 0.3, w + sgn * 0.3)
		var ps := Vector3(0.6, 0.6, a1 - a0) if axis == 1 else Vector3(a1 - a0, 0.6, 0.6)
		m.tile("plaster", Vector2(1.0, 1.0))
		m.box(pc, ps, Color(0.86, 0.82, 0.76))
		solids.append(AABB(pc - ps * 0.5 - Vector3(0, 0.6, 0), ps + Vector3(0, 1.4, 0)))
		# promenade paving from the road edge to the wall, through the junction
		# squares (the footpath strips stop short of them where no cross street is)
		var rh := CityLayout.ROAD_HALF
		var p0 := minf(L + sgn * rh, w)
		var p1 := maxf(L + sgn * rh, w)
		p0 = maxf(p0, 0.0)
		p1 = minf(p1, B)
		m.tile("paving", Vector2(2, 2))
		if p1 > p0:
			if axis == 1:
				m.box(Vector3((p0 + p1) * 0.5, kh * 0.5, (a0 + a1) * 0.5), Vector3(p1 - p0, kh, a1 - a0), Palette.FOOTPATH)
			else:
				m.box(Vector3((a0 + a1) * 0.5, kh * 0.5, (p0 + p1) * 0.5), Vector3(a1 - a0, kh, p1 - p0), Palette.FOOTPATH)
		# walkable ground over the strip between the road line and the wall
		var f0 := maxf(minf(L, w), 0.0)
		var f1 := minf(maxf(L, w), B)
		if axis == 1:
			solids.append(AABB(Vector3(f0, -1.0, a0), Vector3(f1 - f0, 1.0, a1 - a0)))
		else:
			solids.append(AABB(Vector3(a0, -1.0, f0), Vector3(a1 - a0, 1.0, f1 - f0)))
		# lamp string along the wall (the necklace at night)
		for k in range(4):
			var t := s + 12.5 + k * 25.0
			var base := Vector3(w - sgn * 0.6, kh, t) if axis == 1 else Vector3(t, kh, w - sgn * 0.6)
			props.tile("metal", Vector2(0.5, 1.0))
			props.box(base + Vector3(0, 3.5, 0), Vector3(0.14, 7.0, 0.14), Palette.POLE * 1.5)
			props.tile()
			props.box(base + Vector3(0, 7.1, 0), Vector3(0.5, 0.25, 0.5), Palette.LAMP)
		# tetrapods: three crossed concrete legs, half sunk
		m.tile("plaster", Vector2(1.0, 1.0))
		for k in 14:
			var t := rng.randf_range(a0 + 1.0, a1 - 1.0)
			var off := w + sgn * rng.randf_range(1.6, 4.5)
			var tp := Vector3(off, WATER_Y + 0.3, t) if axis == 1 else Vector3(t, WATER_Y + 0.3, off)
			var bs := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.6, 0.6))
			var tint := Color(0.78, 0.76, 0.72) * rng.randf_range(0.85, 1.05)
			for leg: Basis in [Basis.IDENTITY, Basis(Vector3.FORWARD, 1.9), Basis(Vector3.RIGHT, 1.9)]:
				m.box(tp, Vector3(0.55, 1.8, 0.55), tint, bs * leg)
	m.tile()


## Chowpatty: sand that slopes into the sea on its open sides, with food
## stalls under striped umbrellas near the road.
static func _beach(m: MeshBuilder, props: MeshBuilder, cut: MeshBuilder, b: Vector2i, lm: Vector2, rng: RandomNumberGenerator) -> void:
	m.quad(lm.x, lm.y, lm.x + 100.0, lm.y + 100.0, 0.0, Color.WHITE)
	# wet shoreline toward the sea (west), stepping down to the water
	for k in 4:
		var x := lm.x - 3.0 * k
		m.quad(x - 3.0, lm.y, x, lm.y + 100.0, -0.28 * (k + 1), Color(0.86, 0.82, 0.76) * (1.0 - 0.06 * k))
	m.tile("water", Vector2(6, 6))
	# the sea lot next door already has water; foam band at the shore
	m.quad(lm.x - 14.0, lm.y, lm.x - 12.0, lm.y + 100.0, WATER_Y + 0.02, Color(1.25, 1.25, 1.2))
	m.tile()
	for k in 16:
		var p := Vector3(rng.randf_range(lm.x + 25.0, lm.x + 82.0), 0.0, rng.randf_range(lm.y + 16.0, lm.y + 84.0))
		var col: Color = Palette.SIGNS[rng.randi() % Palette.SIGNS.size()]
		props.box(p + Vector3(0, 1.3, 0), Vector3(0.08, 2.6, 0.08), Palette.POLE)
		props.tile("tarp", Vector2(1.2, 1.2))
		for q in 4:
			props.box(p + Vector3(0, 2.55, 0), Vector3(3.2, 0.06, 0.7), col if q % 2 == 0 else Color(0.95, 0.92, 0.85), Basis(Vector3.UP, q * PI * 0.25))
		props.tile()
		if k % 2 == 0:
			props.tile("metal", Vector2(1, 1))
			props.box(p + Vector3(1.6, 0.5, 0), Vector3(1.6, 1.0, 0.9), Color(0.8, 0.78, 0.74))
			props.tile("shop_%d" % (rng.randi() % 4), Vector2.ONE, Vector2.ZERO, true, true)
			props.box(p + Vector3(1.6, 1.15, 0), Vector3(1.5, 0.3, 0.8), Color.WHITE)
			props.tile()


## Maidan: open grass with a worn cricket pitch, a dust track and trees on the edge.
static func _maidan(m: MeshBuilder, props: MeshBuilder, cut: MeshBuilder, lm: Vector2, rng: RandomNumberGenerator) -> void:
	var c := Vector2(lm.x + 50.0, lm.y + 50.0)
	m.tile("dust", Vector2(3, 3))
	m.quad(c.x - 1.5, c.y - 11.0, c.x + 1.5, c.y + 11.0, 0.01, Color(1.05, 1.0, 0.95))
	for k in 6:
		var r := rng.randf_range(16.0, 30.0)
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * r
		m.quad(p.x - rng.randf_range(2, 5), p.y - rng.randf_range(2, 5), p.x + rng.randf_range(2, 5), p.y + rng.randf_range(2, 5), 0.005, Color(1, 1, 1))
	m.tile()
	# stumps at both ends of the pitch
	for e: float in [-10.0, 10.0]:
		for k in 3:
			props.box(Vector3(c.x - 0.25 + k * 0.25, 0.35, c.y + e), Vector3(0.05, 0.7, 0.05), Color(0.9, 0.85, 0.7))
	var inset := CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH + 2.0
	for k in 12:
		var u := float(k) / 12.0
		var p := CityLayout.lot_loop_point(lm, u)
		var toward := (Vector3(c.x, 0, c.y) - p).normalized()
		_tree(props, cut, p + toward * (inset - CityLayout.WALK_OFFSET) + Vector3(0, 0, 0), rng.randf_range(1.0, 1.4), rng)


## Island Rail: two tracks on ballast down the lot's x centre, a boundary
## wall each side; station lots add a platform with a tin canopy.
static func _rail(m: MeshBuilder, props: MeshBuilder, cut: MeshBuilder, lm: Vector2, station: bool, rng: RandomNumberGenerator, solids: Array[AABB]) -> void:
	var cx := lm.x + 50.0
	var z0 := lm.y + CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH
	var z1 := lm.y + 100.0 - CityLayout.ROAD_HALF - CityLayout.WALK_WIDTH
	# tracks continue under the cross streets as level crossings
	var t0 := lm.y
	var t1 := lm.y + 100.0
	for tx: float in [cx - 2.6, cx + 2.6]:
		m.tile("sleeper", Vector2(2.6, 0.7))
		m.box(Vector3(tx, 0.05, (t0 + t1) * 0.5), Vector3(2.6, 0.1, t1 - t0), Color(1, 1, 1))
		m.tile("metal", Vector2(0.2, 1.0))
		for r: float in [-0.72, 0.72]:
			m.box(Vector3(tx + r, 0.18, (t0 + t1) * 0.5), Vector3(0.08, 0.16, t1 - t0), Color(0.75, 0.72, 0.68))
	m.tile("wall_%d" % rng.randi_range(0, 5), Vector2(3.0, 2.2))
	for wx: float in [lm.x + 20.0, lm.x + 80.0]:
		var c := Vector3(wx, 1.1, (z0 + z1) * 0.5)
		var sz := Vector3(0.3, 2.2, z1 - z0)
		m.box(c, sz, Palette.WALLS[rng.randi() % Palette.WALLS.size()])
		solids.append(AABB(c - sz * 0.5, sz))
	m.tile()
	# overhead wire masts
	for z in range(int(z0) + 6, int(z1), 24):
		for mx: float in [cx - 6.0, cx + 6.0]:
			props.tile("metal", Vector2(0.5, 1.0))
			props.box(Vector3(mx, 3.6, z), Vector3(0.22, 7.2, 0.22), Palette.POLE)
		props.box(Vector3(cx, 7.0, z), Vector3(12.4, 0.2, 0.2), Palette.POLE)
		props.tile()
	for tx: float in [cx - 2.6, cx + 2.6]:
		props.beam(Vector3(tx, 6.3, z0), Vector3(tx, 6.3, z1), 0.03, Palette.WIRE)
	if not station:
		return
	for side: float in [-1.0, 1.0]:
		var px := cx + side * 7.2
		var c := Vector3(px, 0.5, (z0 + z1) * 0.5)
		var sz := Vector3(5.6, 1.0, z1 - z0 - 6.0)
		m.tile("paving", Vector2(2, 2))
		m.box(c, sz, Palette.FOOTPATH)
		m.tile("kerb", Vector2(1.0, 1.0))
		m.box(Vector3(px - side * 2.75, 0.97, c.z), Vector3(0.3, 0.08, sz.z), Palette.KERB)
		m.tile()
		solids.append(AABB(c - sz * 0.5, sz))
		# canopy on posts
		props.tile("metal", Vector2(1.0, 1.0))
		for z in range(int(c.z - sz.z * 0.5) + 4, int(c.z + sz.z * 0.5), 8):
			props.box(Vector3(px + side * 1.6, 2.6, z), Vector3(0.16, 3.2, 0.16), Palette.POLE * 1.3)
		props.tile("tarp", Vector2(2.0, 2.0))
		props.box(Vector3(px, 4.25, c.z), Vector3(5.4, 0.08, sz.z), Color(0.72, 0.30, 0.22), Basis(Vector3.FORWARD, side * 0.08))
		props.tile()


static func _near_junction(a: float, r: float) -> bool:
	for j: float in [0.0, 100.0, 200.0]:
		if absf(a - j) < r:
			return true
	return false


# ---------------------------------------------------------------- lots

static func _plan_lot(lot_min: Vector2, rng: RandomNumberGenerator) -> Array[Building]:
	var out: Array[Building] = []
	var inset := CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH
	var x0 := lot_min.x + inset
	var z0 := lot_min.y + inset
	var size := CityLayout.ROAD_SPACING - 2.0 * inset   # 78m
	var max_depth := 14.0
	# sides: 0 = south (street at z0, front faces -Z), 1 = north (front +Z),
	# 2 = west (front -X), 3 = east (front +X)
	for side in 4:
		var start := 0.0
		var length := size
		if side >= 2:
			start = max_depth
			length = size - 2.0 * max_depth
		var t := start
		var end_t := start + length
		while end_t - t > 6.0:
			var w := rng.randf_range(9.0, 22.0)
			if end_t - t - w < 8.0:
				w = end_t - t
			var bd := Building.new()
			bd.width = w - 0.4
			bd.depth = rng.randf_range(10.0, max_depth) if side < 2 else rng.randf_range(10.0, 13.0)
			var roll := rng.randf()
			bd.style = "chawl" if roll < 0.35 else ("art_deco" if roll < 0.55 else ("colonial" if roll < 0.7 else "shop_house"))
			bd.floors = rng.randi_range(2, 4) if bd.style == "shop_house" else rng.randi_range(3, 7)
			if bd.style == "art_deco":
				bd.floors = rng.randi_range(4, 6)
			var mid := t + w * 0.5
			var basis: Basis
			var pos: Vector3
			match side:
				0:
					basis = Basis(Vector3.UP, PI)            # front faces -Z
					pos = Vector3(x0 + mid, 0, z0)
				1:
					basis = Basis.IDENTITY                  # front faces +Z
					pos = Vector3(x0 + mid, 0, z0 + size)
				2:
					basis = Basis(Vector3.UP, -PI * 0.5)     # front faces -X
					pos = Vector3(x0, 0, z0 + mid)
				3:
					basis = Basis(Vector3.UP, PI * 0.5)      # front faces +X
					pos = Vector3(x0 + size, 0, z0 + mid)
			bd.xf = Transform3D(basis, pos)
			out.append(bd)
			t += w
	return out


## Building in its own frame: front-centre at origin, front faces +Z, body toward -Z.
## Walls carry a painted bay tile (mould streaks under each sill) tinted by the
## wall colour; windows, shops, signs and laundry are atlas tiles in their own
## colours; railings and grille cages go to `cut` (alpha-tested).
## `spots`, when given, collects where life can go (building frame): balconies,
## gallery floors, windows, shop bays and the roof, for StreetLife to dress.
## It takes no random numbers, so passing it does not change the building.
static func _build_building(bd: Building, shell: MeshBuilder, detail: MeshBuilder, rng: RandomNumberGenerator, cut: MeshBuilder, boards: MeshBuilder, spots: Variant = null) -> void:
	var w := bd.width
	var d := bd.depth
	var h := bd.floors * FLOOR_H
	var wall: Color = Palette.WALLS[rng.randi() % Palette.WALLS.size()]
	if bd.style == "art_deco":
		wall = Palette.DECO[rng.randi() % Palette.DECO.size()]
	wall = wall * rng.randf_range(0.9, 1.05)
	var bays := maxi(1, int(w / 3.6))
	var bay_w := w / bays
	var wall_tile := "wall_%d" % (rng.randi() % 6)
	var win_set := rng.randi() % 4          # each building favours one shutter colour
	var white := Color(0.96, 0.96, 0.96)

	shell.tile(wall_tile, Vector2(bay_w, FLOOR_H), Vector2(w * 0.5, 0), false, true, "side_%d" % (rng.randi() % 3))
	shell.box(Vector3(0, h * 0.5, -d * 0.5), Vector3(w, h, d), wall, Basis.IDENTITY, true)
	# parapet and roof clutter
	shell.tile("plaster", Vector2(2, 2))
	shell.box(Vector3(0, h + 0.45, -0.15), Vector3(w, 0.9, 0.3), wall * 0.82)
	if rng.randf() < 0.8:
		var tx := rng.randf_range(-w * 0.3, w * 0.3)
		var tank := rng.randf() < 0.6
		shell.tile("metal" if tank else "tarp", Vector2(1, 1))
		shell.box(Vector3(tx, h + 1.0, -d * 0.6), Vector3(1.6, 2.0, 1.6), Palette.TANK * 2.0 if tank else Palette.TARP)
	if rng.randf() < 0.5:
		shell.tile("plaster", Vector2(2, 2))
		shell.box(Vector3(-w * 0.3, h + 1.3, -d * 0.4), Vector3(2.5, 2.6, 3.0), wall * 0.85)
		if spots != null:
			spots.append({"k": "roof_room", "x": -w * 0.3, "z": -d * 0.4})
	shell.tile()
	if spots != null:
		spots.append({"k": "roof", "h": h, "w": w, "d": d, "wall": wall})

	# ground floor
	if bd.style == "colonial":
		detail.tile("plaster", Vector2(2, 2))
		for i in bays + 1:
			var x := -w * 0.5 + i * bay_w
			detail.box(Vector3(clampf(x, -w * 0.5 + 0.3, w * 0.5 - 0.3), 1.6, 0.3), Vector3(0.6, 3.2, 0.6), wall * 1.05)
		detail.box(Vector3(0, 3.1, 0.3), Vector3(w, 0.35, 0.7), wall * 1.05)
		detail.tile("shop_%d" % (rng.randi() % 4), Vector2(3.0, 2.8), Vector2(0, -0.1))
		detail.box(Vector3(0, 1.4, -0.02), Vector3(w - 0.6, 2.8, 0.06), white, Basis.IDENTITY, false)
	else:
		for i in bays:
			var cx := -w * 0.5 + (i + 0.5) * bay_w
			var open := rng.randf() < 0.55
			# closed shutters sit at mixed heights: some pulled half up over a
			# dark shop, picked from the bay so no random number is used
			var lift: float = 0.0 if open else [0.0, 0.0, 0.0, 1.1, 1.6, 0.0, 0.7][(i * 3 + bd.floors * 5 + int(w * 7.0)) % 7]
			if open:
				detail.tile("shop_%d" % (rng.randi() % 4), Vector2(1.6, 1.3), Vector2(0, 0.05), false, true)
			else:
				detail.tile("shutter", Vector2.ONE, Vector2.ZERO, true, true)
			if lift > 0.0:
				var sh_h := 2.6 - lift
				detail.box(Vector3(cx, lift + sh_h * 0.5, 0.05), Vector3(bay_w - 0.5, sh_h, 0.1), Color(0.9, 0.88, 0.85))
				detail.tile("shop_%d" % ((i + bd.floors) % 4), Vector2(1.6, 1.3), Vector2(0, 0.05), false, true)
				detail.box(Vector3(cx, lift * 0.5, 0.0), Vector3(bay_w - 0.5, lift, 0.04), Color(0.55, 0.52, 0.5))
			else:
				detail.box(Vector3(cx, 1.3, 0.03), Vector3(bay_w - 0.5, 2.6, 0.08), white if open else Color(0.9, 0.88, 0.85))
			if spots != null:
				spots.append({"k": "shop", "x": cx, "w": bay_w, "open": open or lift > 1.0})
			if bd.style == "shop_house" or rng.randf() < 0.6:
				# one board per bay from 64 painted signs, at the sign's own 4:1 shape
				var sw := bay_w - 0.3
				var sh := clampf(sw / 4.0, 0.55, 0.95)
				boards.tile_rect(SignTiles.RECTS[rng.randi() % SignTiles.COUNT], Vector2.ONE, Vector2.ZERO, true, true)
				boards.box(Vector3(cx, 2.65 + sh * 0.5, 0.12), Vector3(sw, sh, 0.12), white)
			if open and rng.randf() < 0.45:
				# tarp awning sloping out over the footpath
				var tc: Color = Palette.TARP if rng.randf() < 0.6 else Palette.SIGNS[rng.randi() % Palette.SIGNS.size()]
				detail.tile("tarp", Vector2(1.2, 1.2))
				detail.box(Vector3(cx, 2.55, 0.9), Vector3(bay_w - 0.2, 0.05, 1.8), tc * 1.15, Basis(Vector3.RIGHT, deg_to_rad(18)))
		detail.tile("plaster", Vector2(2, 2))
		detail.box(Vector3(0, 3.25, 0.05), Vector3(w, 0.15, 0.15), wall * 0.8)

	# upper floors
	for f in range(1, bd.floors):
		var y := f * FLOOR_H
		var gallery := bd.style == "chawl"
		if gallery:
			# continuous gallery: slab, railing, laundry
			detail.tile("plaster", Vector2(2, 2))
			detail.box(Vector3(0, y + 0.08, 0.6), Vector3(w, 0.16, 1.2), wall * 0.85)
			cut.tile("railing", Vector2(1.0, 0.95), Vector2(0, -0.12))
			cut.box(Vector3(0, y + 0.6, 1.17), Vector3(w, 0.95, 0.03), Color(0.9, 0.9, 0.9), Basis.IDENTITY, false, false)
			if rng.randf() < 0.75:
				# the line stays on the gallery: clamped to the facade (same
				# random numbers, so the building is otherwise unchanged)
				var lx := maxf(-w * 0.5 + 0.5, minf(rng.randf_range(-w * 0.4, w * 0.3), w * 0.5 - 4.2))
				var lx1 := minf(lx + 4.0, w * 0.5 - 0.1)
				for k in rng.randi_range(2, 6):
					var tl := "laundry_%d" % (rng.randi() % 6)
					var hh := 0.75 + rng.randf() * 0.3
					if lx + k * 0.65 + 0.3 > lx1:
						continue
					detail.tile(tl, Vector2.ONE, Vector2.ZERO, true)
					detail.box(Vector3(lx + k * 0.65, y + 1.75, 1.05), Vector3(0.55, hh, 0.03), white)
				detail.tile()
				detail.beam(Vector3(lx - 0.4, y + 2.15, 1.05), Vector3(lx1, y + 2.15, 1.05), 0.02, Palette.WIRE)
			if spots != null:
				spots.append({"k": "gallery", "y": y + 0.16, "w": w, "z": 0.62, "f": f})
		if bd.style == "art_deco":
			detail.tile("plaster", Vector2(2, 2))
			detail.box(Vector3(0, y + 0.1, 0.25), Vector3(w + 0.2, 0.2, 0.5), wall * 1.06)
		for i in bays:
			var cx := -w * 0.5 + (i + 0.5) * bay_w
			var ww := bay_w * 0.55
			var wk := (win_set + (4 if rng.randf() < 0.25 else 0) + (6 if rng.randf() < 0.2 else 0)) % 10
			if rng.randf() < 0.15:
				wk = 8 + rng.randi() % 2
			detail.tile("win_%d" % wk, Vector2.ONE, Vector2.ZERO, true, true)
			detail.box(Vector3(cx, y + 1.5, 0.02), Vector3(ww, 1.5, 0.05), white)
			if not gallery:
				var r := rng.randf()
				if r < 0.35:
					# box grille cage, the most Mumbai window there is
					cut.tile("railing", Vector2(0.5, 0.6))
					cut.box(Vector3(cx, y + 1.5, 0.36), Vector3(ww + 0.3, 1.7, 0.7), Color(0.85, 0.85, 0.85), Basis.IDENTITY, false, false)
					detail.tile("plaster", Vector2(1, 1))
					detail.box(Vector3(cx, y + 0.63, 0.36), Vector3(ww + 0.32, 0.06, 0.72), Palette.GRILLE)
					if spots != null:
						spots.append({"k": "grille", "x": cx, "y": y + 0.66, "w": ww + 0.3, "f": f})
				elif r < 0.6:
					# small balcony
					detail.tile("plaster", Vector2(2, 2))
					detail.box(Vector3(cx, y + 0.08, 0.5), Vector3(bay_w - 0.3, 0.14, 1.0), wall * 0.85)
					cut.tile("railing", Vector2(1.0, 0.85), Vector2(0, -0.1))
					cut.box(Vector3(cx, y + 0.55, 0.98), Vector3(bay_w - 0.3, 0.85, 0.03), Color(0.9, 0.9, 0.9), Basis.IDENTITY, false, false)
					if spots != null:
						spots.append({"k": "balcony", "x": cx, "y": y + 0.15, "w": bay_w - 0.3, "z": 0.5, "f": f})
					if rng.randf() < 0.35:
						detail.tile()
						detail.box(Vector3(cx + 0.3, y + 0.4, 0.6), Vector3(0.35, 0.5, 0.35), Color(0.6, 0.3, 0.2))
						cut.tile("leaves_%d" % (rng.randi() % 2), Vector2.ONE, Vector2.ZERO, true)
						cut.box(Vector3(cx + 0.3, y + 0.95, 0.6), Vector3(0.7, 0.7, 0.02), Color(1, 1, 1), Basis(Vector3.UP, 0.6), false, false)
					if rng.randf() < 0.4:
						detail.tile("laundry_%d" % (rng.randi() % 6), Vector2.ONE, Vector2.ZERO, true)
						detail.box(Vector3(cx - 0.5, y + 1.0, 0.95), Vector3(0.6, 0.7, 0.03), white)
				if bd.style == "art_deco" and i == 0:
					detail.tile("plaster", Vector2(1, 1))
					detail.box(Vector3(cx, y + 2.6, 0.12), Vector3(ww + 0.4, 0.15, 0.25), wall * 1.1)
			if rng.randf() < 0.22:
				detail.tile("ac", Vector2.ONE, Vector2.ZERO, true, true)
				detail.box(Vector3(cx + ww * 0.5 + 0.45, y + 0.9, 0.3), Vector3(0.8, 0.55, 0.6), white)
	# drain pipe and a tangle of cable down the front
	detail.tile()
	detail.box(Vector3(w * 0.5 - 0.2, h * 0.5, 0.08), Vector3(0.12, h, 0.12), Palette.GRILLE * 0.8)
	if rng.randf() < 0.5:
		var cx2 := rng.randf_range(-w * 0.4, w * 0.4)
		detail.beam(Vector3(cx2, h, 0.1), Vector3(cx2 + 0.3, 3.4, 0.1), 0.04, Palette.WIRE)
	if bd.style == "art_deco":
		shell.tile("plaster", Vector2(2, 2))
		shell.box(Vector3(0, h + 1.2, -0.5), Vector3(w * 0.4, 2.4, 1.0), wall * 1.04)
		shell.tile()


static func _build_lot_props(m: MeshBuilder, lot_min: Vector2, rng: RandomNumberGenerator, cut: MeshBuilder) -> void:
	# street lamps along the footpath loop, wires sagging between them and
	# across the street, pixel-leaf trees, stalls and handcarts
	var n := 12
	var prev_top := Vector3.ZERO
	for i in n:
		var u := (i + 0.5) / n
		var p := CityLayout.lot_loop_point(lot_min, u)
		var q := CityLayout.lot_loop_point(lot_min, u + 0.002)
		var along := (q - p).normalized()
		var from_c := p - Vector3(lot_min.x + 50.0, 0, lot_min.y + 50.0)
		var out := Vector3(signf(from_c.x), 0, 0) if absf(from_c.x) > absf(from_c.z) else Vector3(0, 0, signf(from_c.z))
		var base := p + out * 1.6
		base.y = CityLayout.KERB_H
		var top := base + Vector3(0, 6.5, 0)
		m.tile("metal", Vector2(0.5, 1.0))
		m.box(base + Vector3(0, 3.25, 0), Vector3(0.18, 6.5, 0.18), Palette.POLE * 1.4)
		m.box(top + out * 0.8, Vector3(0.3, 0.12, 0.3) + out.abs() * 1.4, Palette.POLE * 1.4)
		m.tile()
		m.box(top + out * 1.4 - Vector3(0, 0.12, 0), Vector3(0.4, 0.12, 0.4), Palette.LAMP)
		if i > 0 and (prev_top - top).length() < 40.0:
			for k in 4:
				var off := Vector3(0, -0.3 * k - 0.2, 0)
				var mid := (prev_top + top) * 0.5 + Vector3(0, -0.9 - 0.25 * k, 0)
				m.beam(prev_top + off, mid, 0.035, Palette.WIRE)
				m.beam(mid, top + off, 0.035, Palette.WIRE)
		# wires across the street to the far side (the reference's tangle)
		if rng.randf() < 0.45:
			var span := CityLayout.ROAD_HALF * 2.0 + 3.2
			for k in rng.randi_range(2, 4):
				var a := top + Vector3(0, -0.25 * k, 0)
				var bpt := a + out * span + along * rng.randf_range(-5.0, 5.0) + Vector3(0, rng.randf_range(-0.8, 0.8), 0)
				var mid := (a + bpt) * 0.5 + Vector3(0, -1.0 - rng.randf() * 0.8, 0)
				m.beam(a, mid, 0.03, Palette.WIRE)
				m.beam(mid, bpt, 0.03, Palette.WIRE)
		prev_top = top
		if rng.randf() < 0.35:
			var tp := p + out * 1.3 + along * 6.0
			tp.y = CityLayout.KERB_H
			_tree(m, cut, tp, rng.randf_range(0.8, 1.2), rng)
	# street stalls and handcarts on the footpath
	for k in 3:
		var u := rng.randf()
		var p := CityLayout.lot_loop_point(lot_min, u)
		p.y = CityLayout.KERB_H
		var c: Color = Palette.TARP if rng.randf() < 0.6 else Palette.SIGNS[rng.randi() % Palette.SIGNS.size()]
		m.tile("metal", Vector2(1, 1))
		m.box(p + Vector3(0, 0.5, 0), Vector3(1.6, 1.0, 1.0), Color(0.75, 0.74, 0.72))
		m.tile("tarp", Vector2(1.2, 1.2))
		m.box(p + Vector3(0, 2.15, 0), Vector3(2.2, 0.06, 1.8), c * 1.15, Basis(Vector3.RIGHT, 0.12))
		m.tile("shop_%d" % (rng.randi() % 4), Vector2.ONE, Vector2.ZERO, true, true)
		m.box(p + Vector3(0, 1.2, 0), Vector3(1.5, 0.4, 0.8), Color(1, 1, 1))
		m.tile()
		for cx: float in [-0.9, 0.9]:
			m.box(p + Vector3(cx, 1.55, 0.7), Vector3(0.06, 1.1, 0.06), Palette.POLE)
	m.tile()


## Trunk prisms plus clusters of crossed pixel-leaf cards.
static func _tree(m: MeshBuilder, cut: MeshBuilder, tp: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	m.tile("bark", Vector2(0.6, 1.0))
	m.box(tp + Vector3(0, 1.8 * size, 0), Vector3(0.32, 3.6 * size, 0.32) * Vector3(size, 1, size), Color(0.9, 0.85, 0.8))
	for k in 3:
		var ang := k * TAU / 3.0 + rng.randf()
		var dir := Vector3(cos(ang), 0, sin(ang))
		m.beam(tp + Vector3(0, 3.2 * size, 0), tp + dir * 1.6 * size + Vector3(0, 4.6 * size, 0), 0.14 * size, Color(0.9, 0.85, 0.8))
	m.tile()
	var leaves := "leaves_%d" % (rng.randi() % 2)
	cut.tile(leaves, Vector2.ONE, Vector2.ZERO, true)
	for c in 14:
		var pc := tp + Vector3(rng.randf_range(-2.4, 2.4), rng.randf_range(3.8, 6.4), rng.randf_range(-2.4, 2.4)) * size
		var s := rng.randf_range(1.3, 2.0) * size
		var yaw := rng.randf() * PI
		var tint := Color(1, 1, 1) * rng.randf_range(0.85, 1.1)
		cut.box(pc, Vector3(s, s, 0.02), tint, Basis(Vector3.UP, yaw), false, false)
		cut.box(pc, Vector3(s, s, 0.02), tint, Basis(Vector3.UP, yaw + PI * 0.5), false, false)
		cut.box(pc, Vector3(s, 0.02, s), tint, Basis(Vector3.UP, yaw), false, false)
	cut.tile()


static func _build_junction_props(props: Array[MeshBuilder], b: Vector2i) -> void:
	# signal poles at the corner of each junction this block owns (4 per block)
	var rh := CityLayout.ROAD_HALF
	for jx: float in [0.0, 100.0]:
		for jz: float in [0.0, 100.0]:
			for corner: Vector2 in [Vector2(1, 1), Vector2(-1, -1)]:
				var px: float = jx + corner.x * (rh + 1.0)
				var pz: float = jz + corner.y * (rh + 1.0)
				if px < 0.0 or pz < 0.0 or not _junction(b, jx, jz):
					continue
				if not BUILT_KINDS.has(_kind_at(b, px, pz)) and _kind_at(b, px, pz) != "maidan":
					continue
				var base := Vector3(px, CityLayout.KERB_H, pz)
				var m := props[_li_at(px, pz)]
				m.box(base + Vector3(0, 2.0, 0), Vector3(0.16, 4.0, 0.16), Palette.POLE)
				m.box(base + Vector3(0, 3.6, 0), Vector3(0.45, 1.2, 0.45), Color(0.1, 0.1, 0.1))


## Hero props at MapLayout landmarks that fall inside this block.
static func _build_landmarks(props: Array[MeshBuilder], cuts: Array[MeshBuilder], signs: Array[MeshBuilder], b: Vector2i, solids: Array[AABB]) -> void:
	var o := CityLayout.block_origin(b)
	for l in MapLayout.landmarks():
		var lp: Vector3 = l.pos - o
		if lp.x < 0.0 or lp.z < 0.0 or lp.x >= B or lp.z >= B:
			continue
		if l.id == "tapri":
			var li := _li_at(lp.x, lp.z)
			_tapri(props[li], cuts[li], signs[li], lp, solids)


## Pandu-kaka's tapri: a tin-roofed chai stall on the footpath with a glass
## counter, kettle on the stove, a hand-painted board, and a bench at the kerb.
## Front faces the nearest road.
static func _tapri(m: MeshBuilder, cut: MeshBuilder, signs: MeshBuilder, lp: Vector3, solids: Array[AABB]) -> void:
	var zr := roundf(lp.z / 100.0) * 100.0
	var face := signf(zr - lp.z) if absf(zr - lp.z) > 0.01 else -1.0  # toward the road
	var bs := Basis.IDENTITY if face > 0.0 else Basis(Vector3.UP, PI)
	var base := Vector3(lp.x, CityLayout.KERB_H, lp.z + face * -0.6)
	var xf := Transform3D(bs, base)
	var s := MeshBuilder.new()
	# body: blue-painted plywood box with a counter
	s.tile("panel", Vector2(1.2, 1.0))
	s.box(Vector3(0, 0.5, -0.4), Vector3(2.4, 1.0, 1.2), Color(0.22, 0.42, 0.62))
	s.tile("glass", Vector2(0.6, 0.4))
	s.box(Vector3(0.5, 1.15, 0.0), Vector3(1.0, 0.3, 0.4), Color(0.9, 0.95, 0.95))
	s.tile("metal", Vector2(0.5, 0.5))
	s.box(Vector3(-0.6, 1.05, -0.1), Vector3(0.6, 0.1, 0.5), Color(0.3, 0.3, 0.3))      # stove
	s.box(Vector3(-0.6, 1.25, -0.1), Vector3(0.28, 0.3, 0.28), Color(0.82, 0.80, 0.74))  # kettle
	for px: float in [-1.15, 1.15]:
		s.box(Vector3(px, 1.35, 0.25), Vector3(0.08, 2.7, 0.08), Palette.POLE * 1.3)
		s.box(Vector3(px, 1.35, -0.95), Vector3(0.08, 2.7, 0.08), Palette.POLE * 1.3)
	s.tile("tarp", Vector2(1.2, 1.2))
	s.box(Vector3(0, 2.7, -0.3), Vector3(2.9, 0.06, 1.9), Color(0.62, 0.62, 0.6), Basis(Vector3.RIGHT, -0.1))
	var board := MeshBuilder.new()
	board.tile_rect(SignTiles.RECTS[maxi(SignTiles.NAMES.find("KAKA CHAI"), 0)], Vector2.ONE, Vector2.ZERO, true, true)
	board.box(Vector3(0, 2.35, 0.32), Vector3(2.2, 0.55, 0.05), Color.WHITE)
	signs.append_transformed(board, xf)
	# glasses on the counter
	s.tile()
	for k in 5:
		s.box(Vector3(0.15 + k * 0.17, 1.38, 0.05), Vector3(0.07, 0.12, 0.07), Color(0.95, 0.78, 0.55))
	# bench at the kerb and a crate stool
	s.tile("metal", Vector2(1, 1))
	s.box(Vector3(0, 0.42, 2.2), Vector3(2.0, 0.08, 0.4), Color(0.4, 0.34, 0.28))
	for bx: float in [-0.85, 0.85]:
		s.box(Vector3(bx, 0.2, 2.2), Vector3(0.08, 0.4, 0.36), Palette.POLE)
	s.tile("shop_2", Vector2.ONE, Vector2.ZERO, true, true)
	s.box(Vector3(1.6, 0.22, 1.0), Vector3(0.45, 0.44, 0.35), Color.WHITE)
	s.tile()
	m.append_transformed(s, xf)
	var c := xf * Vector3(0, 0.6, -0.4)
	solids.append(AABB(c - Vector3(1.25, 0.6, 1.25), Vector3(2.5, 1.2, 2.5)))


static func _add_collision(root: Node3D, buildings: Array[Building], b: Vector2i, solids: Array[AABB]) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	# ground: one box per land lot (beach included), none over open water
	for li in LOTS.size():
		if lot_kind_local(b, li) == "sea":
			continue
		var g := CollisionShape3D.new()
		var gs := BoxShape3D.new()
		gs.size = Vector3(100.0, 1.0, 100.0)
		g.shape = gs
		g.position = Vector3(LOTS[li].x + 50.0, -0.5, LOTS[li].y + 50.0)
		body.add_child(g)
	for bd in buildings:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var h := bd.floors * FLOOR_H
		bs.size = Vector3(bd.width, h, bd.depth)
		cs.shape = bs
		cs.transform = Transform3D(bd.xf.basis, bd.xf * Vector3(0, h * 0.5, -bd.depth * 0.5))
		body.add_child(cs)
	for a in solids:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = a.size
		cs.shape = bs
		cs.position = a.get_center()
		body.add_child(cs)
	root.add_child(body)


static func _add_occluder(root: Node3D, buildings: Array[Building]) -> void:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for bd in buildings:
		var h := bd.floors * FLOOR_H - 0.3
		var hw := bd.width * 0.5 - 0.2
		var d := bd.depth - 0.2
		var base := verts.size()
		for y: float in [0.0, h]:
			for c: Vector3 in [Vector3(-hw, y, -0.1), Vector3(hw, y, -0.1), Vector3(hw, y, -d), Vector3(-hw, y, -d)]:
				verts.append(bd.xf * c)
		# four walls (both windings so they occlude from either side) and a roof
		for s in 4:
			var a := base + s
			var bb := base + (s + 1) % 4
			var c2 := base + 4 + (s + 1) % 4
			var d2 := base + 4 + s
			idx.append_array([a, bb, c2, a, c2, d2, a, c2, bb, a, d2, c2])
		idx.append_array([base + 4, base + 5, base + 6, base + 4, base + 6, base + 7])
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, idx)
	var oi := OccluderInstance3D.new()
	oi.name = "Occluder"
	oi.occluder = occ
	root.add_child(oi)
