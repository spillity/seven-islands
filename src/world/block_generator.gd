class_name BlockGenerator
extends RefCounted
## Builds one 200m greybox block from a seed. Deterministic: the same block
## and seed always give the same geometry.
##
## Output node layout (all positions local to the block origin):
##   Ground      roads, footpaths, lot floors        1 draw call
##   Shell0..3   building shells per lot             1 draw call each, cast shadows
##   Detail0..3  windows, balconies, signs, laundry  1 draw call each, hidden past DETAIL_RANGE
##   Props       lamps, trees, signals, wires        1 draw call, hidden past PROPS_RANGE
##   Collision   StaticBody3D: ground + one box per building
##   Occluder    OccluderInstance3D from building boxes
## About 11 draw calls per block, so a full 3x3 ring stays near 100.

const B := CityLayout.BLOCK
const FLOOR_H := 3.2
const DETAIL_RANGE := 75.0
const PROPS_RANGE := 110.0


class Building:
	var xf: Transform3D        ## local building frame -> block space (front faces +Z local)
	var width: float
	var depth: float
	var floors: int
	var style: String


static func generate(b: Vector2i, world_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = BlockCoords.block_seed(b, world_seed)
	var root := Node3D.new()
	root.name = "Block_%s" % BlockCoords.block_id(b)
	root.set_meta("block", b)

	var mat := WorldMaterials.world()
	var ground := MeshBuilder.new()
	var props := MeshBuilder.new()
	var cut := MeshBuilder.new()   ## alpha-tested railings and leaves, one draw call
	_build_ground(ground, props, b)
	_add_mesh(root, "Ground", ground, mat, false, 0.0)

	var buildings: Array[Building] = []
	var lots := [Vector2(0, 0), Vector2(100, 0), Vector2(0, 100), Vector2(100, 100)]
	var total_tris := ground.triangle_count()
	for li in lots.size():
		var lot_buildings := _plan_lot(lots[li], rng)
		var shell := MeshBuilder.new()
		var detail := MeshBuilder.new()
		for bd in lot_buildings:
			var s := MeshBuilder.new()
			var d := MeshBuilder.new()
			var c := MeshBuilder.new()
			_build_building(bd, s, d, rng, c)
			shell.append_transformed(s, bd.xf)
			detail.append_transformed(d, bd.xf)
			cut.append_transformed(c, bd.xf)
		buildings.append_array(lot_buildings)
		_add_mesh(root, "Shell%d" % li, shell, mat, true, 0.0)
		_add_mesh(root, "Detail%d" % li, detail, mat, false, DETAIL_RANGE)
		total_tris += shell.triangle_count() + detail.triangle_count()
		_build_lot_props(props, lots[li], rng, cut)
	_build_junction_props(props, b)
	_add_mesh(root, "Props", props, mat, false, PROPS_RANGE)
	_add_mesh(root, "Cutout", cut, WorldMaterials.cutout(), false, DETAIL_RANGE)
	total_tris += props.triangle_count() + cut.triangle_count()

	_add_collision(root, buildings)
	_add_occluder(root, buildings)
	root.set_meta("buildings", buildings.size())
	root.set_meta("triangles", total_tris)
	return root


## One merged mesh for the far ring: building boxes and road colours only.
static func generate_far_mesh(b: Vector2i, world_seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = BlockCoords.block_seed(b, world_seed)
	var m := MeshBuilder.new()
	m.tile("dust", Vector2(3, 3))
	m.quad(0, 0, B, B, 0.0, Palette.DUST)
	m.tile("asphalt", Vector2(4, 4))
	for line: float in [0.0, 100.0, 200.0]:
		m.quad(maxf(line - CityLayout.ROAD_HALF, 0), 0, minf(line + CityLayout.ROAD_HALF, B), B, 0.02, Palette.ASPHALT)
		m.quad(0, maxf(line - CityLayout.ROAD_HALF, 0), B, minf(line + CityLayout.ROAD_HALF, B), 0.02, Palette.ASPHALT)
	for lot: Vector2 in [Vector2(0, 0), Vector2(100, 0), Vector2(0, 100), Vector2(100, 100)]:
		for bd in _plan_lot(lot, rng):
			var h := bd.floors * FLOOR_H
			var c := bd.xf * Vector3(0, h * 0.5, -bd.depth * 0.5)
			var col: Color = Palette.WALLS[rng.randi() % Palette.WALLS.size()]
			m.tile("wall_%d" % (rng.randi() % 6), Vector2(3.6, FLOOR_H))
			m.box(c, Vector3(bd.width, h, bd.depth), col, bd.xf.basis)
	return m.build(WorldMaterials.world())


static func _add_mesh(root: Node3D, name: String, mb: MeshBuilder, mat: Material, shadows: bool, range_end: float) -> void:
	if mb.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mb.build(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		mi.visibility_range_end = range_end
		mi.visibility_range_end_margin = 5.0
	root.add_child(mi)


# ---------------------------------------------------------------- ground

static func _build_ground(m: MeshBuilder, kerbs: MeshBuilder, _b: Vector2i) -> void:
	var rh := CityLayout.ROAD_HALF
	var ww := CityLayout.WALK_WIDTH
	var kh := CityLayout.KERB_H
	m.tile("dust", Vector2(3, 3))
	m.quad(0, 0, B, B, -0.01, Palette.DUST)
	var lines := [0.0, 100.0, 200.0]
	m.tile("asphalt", Vector2(4, 4))
	# carriageways (clipped to this block so neighbours meet without overlap)
	for L: float in lines:
		m.quad(maxf(L - rh, 0), 0, minf(L + rh, B), B, 0.0, Palette.ASPHALT)
		m.quad(0, maxf(L - rh, 0), B, minf(L + rh, B), 0.001, Palette.ASPHALT)
	m.tile()
	# centre and lane markings, dashed, skipping junctions
	for L: float in lines:
		for s in range(0, int(B), 6):
			var a := float(s)
			if _near_junction(a, rh + ww) or _near_junction(a + 3.0, rh + ww):
				continue
			if L > 0.0 and L < B:
				m.quad(L - 0.08, a, L + 0.08, a + 3.0, 0.01, Palette.MARKING)
				m.quad(a, L - 0.08, a + 3.0, L + 0.08, 0.01, Palette.MARKING)
	m.tile("paving", Vector2(2, 2))
	# footpaths: raised strips beside every road, cut at junctions
	for L: float in lines:
		for side: float in [-1.0, 1.0]:
			var inner := L + side * rh
			var outer := L + side * (rh + ww)
			var lo := minf(inner, outer)
			var hi := maxf(inner, outer)
			if hi <= 0.0 or lo >= B:
				continue
			lo = maxf(lo, 0.0)
			hi = minf(hi, B)
			for seg: Array in [[0.0 + rh + ww, 100.0 - rh - ww], [100.0 + rh + ww, 200.0 - rh - ww]]:
				var s0: float = seg[0] - ww
				var s1: float = seg[1] + ww
				# path along z (road line on x)
				m.box(Vector3((lo + hi) * 0.5, kh * 0.5, (s0 + s1) * 0.5), Vector3(hi - lo, kh, s1 - s0), Palette.FOOTPATH)
				m.box(Vector3((s0 + s1) * 0.5, kh * 0.5, (lo + hi) * 0.5), Vector3(s1 - s0, kh, hi - lo), Palette.FOOTPATH)
			# painted kerb stripe (black and yellow blocks) on the road edge
			var ke := inner
			if ke <= 0.0 or ke >= B:
				continue
			for s in range(0, int(B), 3):
				var a := float(s)
				if _near_junction(a + 1.5, rh + ww) or (s / 3) % 2 == 1:
					continue
				kerbs.box(Vector3(ke, kh * 0.5 + 0.01, a + 1.5), Vector3(0.22, kh + 0.02, 3.0), Palette.KERB)
				kerbs.box(Vector3(a + 1.5, kh * 0.5 + 0.01, ke), Vector3(3.0, kh + 0.02, 0.22), Palette.KERB)
	m.tile()
	# zebra crossings at each junction arm
	for jx: float in lines:
		for jz: float in lines:
			for arm in 4:
				var dir: Vector2 = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)][arm]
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
static func _build_building(bd: Building, shell: MeshBuilder, detail: MeshBuilder, rng: RandomNumberGenerator, cut: MeshBuilder) -> void:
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
	shell.tile()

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
			if open:
				detail.tile("shop_%d" % (rng.randi() % 4), Vector2(1.6, 1.3), Vector2(0, 0.05), false, true)
			else:
				detail.tile("shutter", Vector2.ONE, Vector2.ZERO, true, true)
			detail.box(Vector3(cx, 1.3, 0.03), Vector3(bay_w - 0.5, 2.6, 0.08), white if open else Color(0.9, 0.88, 0.85))
			if bd.style == "shop_house" or rng.randf() < 0.6:
				detail.tile("sign_%d" % (rng.randi() % 8), Vector2.ONE, Vector2.ZERO, true, true)
				detail.box(Vector3(cx, 2.95, 0.12), Vector3(bay_w - 0.3, 0.62, 0.12), white)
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
				var lx := rng.randf_range(-w * 0.4, w * 0.3)
				for k in rng.randi_range(2, 6):
					detail.tile("laundry_%d" % (rng.randi() % 6), Vector2.ONE, Vector2.ZERO, true)
					detail.box(Vector3(lx + k * 0.65, y + 1.75, 1.05), Vector3(0.55, 0.75 + rng.randf() * 0.3, 0.03), white)
				detail.tile()
				detail.beam(Vector3(lx - 0.4, y + 2.15, 1.05), Vector3(lx + 4.0, y + 2.15, 1.05), 0.02, Palette.WIRE)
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
				elif r < 0.6:
					# small balcony
					detail.tile("plaster", Vector2(2, 2))
					detail.box(Vector3(cx, y + 0.08, 0.5), Vector3(bay_w - 0.3, 0.14, 1.0), wall * 0.85)
					cut.tile("railing", Vector2(1.0, 0.85), Vector2(0, -0.1))
					cut.box(Vector3(cx, y + 0.55, 0.98), Vector3(bay_w - 0.3, 0.85, 0.03), Color(0.9, 0.9, 0.9), Basis.IDENTITY, false, false)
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


static func _build_junction_props(m: MeshBuilder, _b: Vector2i) -> void:
	# signal poles at the corner of each junction this block owns (4 per block)
	var rh := CityLayout.ROAD_HALF
	for jx: float in [0.0, 100.0]:
		for jz: float in [0.0, 100.0]:
			for corner: Vector2 in [Vector2(1, 1), Vector2(-1, -1)]:
				var px: float = jx + corner.x * (rh + 1.0)
				var pz: float = jz + corner.y * (rh + 1.0)
				if px < 0.0 or pz < 0.0:
					continue
				var base := Vector3(px, CityLayout.KERB_H, pz)
				m.box(base + Vector3(0, 2.0, 0), Vector3(0.16, 4.0, 0.16), Palette.POLE)
				m.box(base + Vector3(0, 3.6, 0), Vector3(0.45, 1.2, 0.45), Color(0.1, 0.1, 0.1))


static func _add_collision(root: Node3D, buildings: Array[Building]) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	var g := CollisionShape3D.new()
	var gs := BoxShape3D.new()
	gs.size = Vector3(B, 1.0, B)
	g.shape = gs
	g.position = Vector3(B * 0.5, -0.5, B * 0.5)
	body.add_child(g)
	for bd in buildings:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var h := bd.floors * FLOOR_H
		bs.size = Vector3(bd.width, h, bd.depth)
		cs.shape = bs
		cs.transform = Transform3D(bd.xf.basis, bd.xf * Vector3(0, h * 0.5, -bd.depth * 0.5))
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
