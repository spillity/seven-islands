class_name CityCell
extends RefCounted
## Builds one 200 m streaming cell of the real-street map (MapData): ground
## by class (dust, sand, grass, ballast, sea-front promenade), the coast edge
## with sea walls, roads as ribbons along the real street polylines, raised
## footpaths, centre dashes, street-front buildings (BlockGenerator's
## building kit), trees, lamps and rail track. Deterministic per cell.
##
## Same output layout as BlockGenerator so BlockStreamer and the bake tool
## treat both alike: Ground, Shell0..3, Detail0..3, Props0..3, Cutout0..3,
## Collision, plus Life0..3: the baked people of StreetLife (balconies,
## galleries, bus stops, stalls). Props carry a second surface with the
## street boards (bus stop ads, stall boards). The sea itself is one ocean plane in the game world, so cells
## never draw water and nothing z-fights at the coast.

const C := MapData.CELL
const PIECE := 20.0             ## road and footpath pieces, assigned by midpoint
const ROAD_Y := 0.02
const DASH_Y := 0.048
const DISC_Y := 0.035           ## junction discs, over every road surface
const SKIRT := 2.6              ## coast face depth below ground
const FLOOR_H := BlockGenerator.FLOOR_H
const QUADS := [Vector2(0, 0), Vector2(100, 0), Vector2(0, 100), Vector2(100, 100)]
const STYLE_NAMES := ["chawl", "art_deco", "colonial", "shop_house", "mill", "tower", "timber", "office", "apartment", "cottage",
	"theatre", "twin_towers", "cottage_lane", "chawl_block", "koli_house", "sea_fort", "ribbed_tower", "plaster_chawl"]
const SKYLINE_STYLES := ["twin_towers", "ribbed_tower"]   ## seen from across the city, see LandmarkLayer
const LIFE_PER_BUILDING := 5    ## most baked people one building gets
const LIFE_PER_CELL := 124     ## most baked people on the buildings of one cell
const ROAD_DUST := Color(0.70, 0.58, 0.43)   ## what gathers along the kerbs
const WALL_SHADE := 0.55        ## how dark a kerb or sea wall gets at its foot
const COAST_ROWS := 8          ## pixel rows of coast between two pauses of a sliced build
const SHELF := 20              ## ground class: promenade pixel on the sea, drawn low
const SHELF_Y := -0.7
const SHORE_LAYER := 32        ## the layer of invisible walls: bodies only, not the camera

static var _ground_style := {
	MapData.G.LAND: ["dust", 3.0, Color(0.74, 0.68, 0.62)], MapData.G.ROAD: ["dust", 3.0, Color(0.74, 0.68, 0.62)],
	MapData.G.WALK: ["dust", 3.0, Color(0.74, 0.68, 0.62)], MapData.G.SAND: ["sand", 3.0, Color(1, 1, 1)],
	MapData.G.GRASS: ["grass", 4.0, Color(1, 1, 1)], MapData.G.PITCH: ["grass", 4.0, Color(1.05, 1.0, 0.85)],
	MapData.G.RAIL: ["ballast", 2.0, Color(1, 1, 1)], MapData.G.PROM: ["dust", 3.0, Color(0.74, 0.68, 0.62)],
	SHELF: ["stone", 2.0, Color(0.66, 0.62, 0.56)],
}


## Slow tone changes along roads and footpaths, so no street is one flat colour.
static var _tone := _make_tone()


static func _make_tone() -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = 2611
	n.frequency = 0.045
	return n


## Awnings: nothing bumps into them, only the player's camera stays out.
const SHADE_LAYER := 512


static func origin(c: Vector2i) -> Vector3:
	return Vector3(c.x * C, 0, c.y * C)


static func _quad_of(p: Vector3) -> int:
	return (1 if p.x >= 100.0 else 0) + (2 if p.z >= 100.0 else 0)


## One cell being built. With a budget the work pauses between pieces and goes
## on at the next step(), so a browser build with no baked cells never stops the
## game for the whole cell.
class Job extends RefCounted:
	signal resumed
	var budget_usec := 0          ## 0 builds it all at once
	var result: Object            ## set when the cell (Node3D) or far mesh is done
	var _t0 := Time.get_ticks_usec()

	func due() -> bool:
		return budget_usec > 0 and Time.get_ticks_usec() - _t0 >= budget_usec

	func step() -> void:
		_t0 = Time.get_ticks_usec()
		resumed.emit()

	func finish() -> Object:
		budget_usec = 0
		while result == null:
			step()
		return result


static func generate(c: Vector2i, world_seed: int) -> Node3D:
	return start(c, world_seed, 0).result as Node3D


## Builds until the budget runs out; call step() until result is set.
static func start(c: Vector2i, world_seed: int, budget_usec: int) -> Job:
	var job := Job.new()
	job.budget_usec = budget_usec
	_build(c, world_seed, job)
	return job


static func _build(c: Vector2i, world_seed: int, job: Job) -> void:
	var map := MapData.get_map()
	var rng := RandomNumberGenerator.new()
	rng.seed = BlockCoords.block_seed(c, world_seed)
	var root := Node3D.new()
	root.name = "Block_%s" % BlockCoords.block_id(c)
	root.set_meta("block", c)
	var o := origin(c)
	var mat := WorldMaterials.world()

	var ground := MeshBuilder.new()
	var props: Array[MeshBuilder] = []
	var cuts: Array[MeshBuilder] = []
	for i in 4:
		props.append(MeshBuilder.new())
		cuts.append(MeshBuilder.new())
	var faces := PackedVector3Array()      ## collision triangles: ground, footpaths
	var solids: Array = []                 ## [Transform3D, size] collision boxes
	var walls: Array = []                  ## sea wall [point, toward sea], for StreetLife
	var shore: Array = []                  ## invisible walls along the water's edge
	var busy: Array[Vector3] = []          ## lamps and trees, kept clear of clutter
	var life: Array[MeshBuilder] = []      ## baked people per quadrant
	var street: Array[MeshBuilder] = []    ## street boards per quadrant (StreetTiles)
	for i in 4:
		life.append(MeshBuilder.new())
		street.append(MeshBuilder.new())

	var cls := _ground_flats(map, o, ground, faces)
	var rows := int(C / map.res)
	for j0 in range(0, rows, COAST_ROWS):
		if job.due():
			await job.resumed
		_coast(map, o, cls, j0, mini(j0 + COAST_ROWS, rows), ground, props, solids, rng, walls, shore)
	ground.tile()
	if job.due():
		await job.resumed
	for stp: Dictionary in bus_stops_in_cell(c):
		busy.append(stp.pos - o)
	var prom: Array = []                   ## promenade edge segments, for SeaFront
	var n_stops := busy.size()     ## busy starts with this cell's bus stops
	for e in map.edges_in_rect(Rect2(o.x - 30.0, o.z - 30.0, C + 60.0, C + 60.0)):
		_build_road(map, e, o, ground, faces, props, cuts, rng, solids, busy, n_stops, prom)
		if job.due():
			await job.resumed
	_build_junctions(map, o, ground)
	if job.due():
		await job.resumed
	_build_greens(map, c, o, props, cuts, solids)
	_build_rail(map, c, o, ground, props)
	var t_props := _tri_sum(props) + _tri_sum(cuts) + ground.triangle_count()
	for sg: Array in prom:
		walls.append([(sg[0] + sg[1]) * 0.5, sg[2]])
	for gap: Array in _sea_curve_gaps(map, c, o):
		prom.append(gap)
		# level ground up to the wall, over the steps of the shelf behind it
		var back: Vector3 = gap[2] * -4.5
		var lift := Vector3(0, 0.02, 0)
		var st: Array = _ground_style[MapData.G.LAND]
		ground.tile(st[0], Vector2(st[1], st[1]))
		_flat(ground, [gap[0] + lift, gap[1] + lift, gap[1] + back + lift, gap[0] + back + lift], st[2])
		ground.tile()
	var on_wall := SeaFront.build(prom, o, props, life, solids)
	if job.due():
		await job.resumed
	StreetLife.build_bus_stops(c, o, props, street, life, solids)
	var st := StreetLife.streets_begin(c, o, busy)
	for e in map.edges_in_rect(Rect2(o.x, o.z, C, C).grow(30.0)):
		StreetLife.street_edge(st, e, c, o, props, cuts, street, life, solids)
		if job.due():
			await job.resumed
	StreetLife.streets_end(st, c, o, props, ground, solids)
	if job.due():
		await job.resumed
	var pigeons := StreetLife.build_pigeons(c, walls, props)
	var street_tris := _tri_sum(props) + _tri_sum(cuts) + ground.triangle_count() - t_props
	var t_dress := _tri_sum(props) + _tri_sum(cuts)
	_add_mesh(root, "Ground", ground, mat, false, 0.0)

	var shells: Array[MeshBuilder] = []
	var details: Array[MeshBuilder] = []
	var boards: Array[MeshBuilder] = []    ## painted shop signs, own atlas
	var fronts: Array[MeshBuilder] = []    ## open shop fronts, own atlas
	for i in 4:
		shells.append(MeshBuilder.new())
		details.append(MeshBuilder.new())
		boards.append(MeshBuilder.new())
		fronts.append(MeshBuilder.new())
	var shades: Array = []                 ## awnings, for the camera
	var count := 0
	var people := 0
	# spread the cell's people over all its buildings: a fair share each, in
	# a hashed order so the cap does not empty one end of the cell
	var in_cell: Array = Array(map.buildings_in_cell(c))
	in_cell.sort_custom(func(a: int, b: int) -> bool: return hash(a * 7919) < hash(b * 7919))
	var per_bd := clampi(ceili(LIFE_PER_CELL * 1.6 / maxf(1.0, in_cell.size())), 2, LIFE_PER_BUILDING)
	for bi: int in in_cell:
		var row: Array = map.buildings[bi]
		# a landmark stands here: no generated street-front building under it
		if Landmarks.clears_point(float(row[0]), float(row[1])) or Areas.is_clear(float(row[0]), float(row[1]), 4.0):
			continue
		var bd := _building_of(row, o)
		if bd.yard >= 0.0:
			bd.open_left = _side_open(map, c, bi, -1.0)
			bd.open_right = _side_open(map, c, bi, 1.0)
		var brng := RandomNumberGenerator.new()
		brng.seed = int(row[7])
		var q := _quad_of(bd.xf.origin)
		var s := MeshBuilder.new()
		var d := MeshBuilder.new()
		var cu := MeshBuilder.new()
		var bo := MeshBuilder.new()
		var fr := MeshBuilder.new()
		var spots := []
		var area := Areas.at(float(row[0]), float(row[1]))
		if bd.yard < 0.0:
			Facades.far(bd, area, s)      # behind the front row: outline and painted windows
		else:
			Facades.build(bd, area, brng, s, d, cu, bo, fr, spots)
			for m: MeshBuilder in [d, bo, fr]:
				m.drop_hidden(s)
		people += StreetLife.dress_building(bd, spots, int(row[7]), props[q], cuts[q], life[q], mini(ceili(per_bd * float(area.people)), LIFE_PER_CELL - people), o)
		for sp: Dictionary in spots:
			if sp.k == "shop" and sp.open:
				st.errands.append(["shop", bd.xf * Vector3(sp.x, 0, 0) + o, bd.xf.basis.z, float(sp.w)])
		boards[q].append_transformed(bo, bd.xf)
		fronts[q].append_transformed(fr, bd.xf)
		shells[q].append_transformed(s, bd.xf)
		details[q].append_transformed(d, bd.xf)
		cuts[q].append_transformed(cu, bd.xf)
		for box: Array in Facades.solids(bd):
			solids.append([Transform3D(bd.xf.basis, bd.xf * (box[0] as Vector3)), box[1]])
		for box: Array in bd.shades:
			shades.append([bd.xf * (box[0] as Transform3D), box[1]])
		count += 1
		if job.due():
			await job.resumed
	var dress_tris := _tri_sum(props) + _tri_sum(cuts) - t_dress
	var tris := ground.triangle_count()
	var cut_mat := WorldMaterials.cutout()
	for i in 4:
		if job.due():
			await job.resumed
		_add_mesh(root, "Shell%d" % i, shells[i], mat, true, 0.0)
		if job.due():
			await job.resumed
		BlockGenerator._add_mesh(root, "Detail%d" % i, details[i], mat, false, BlockGenerator.DETAIL_RANGE, boards[i], WorldMaterials.signs())
		if not fronts[i].is_empty():
			fronts[i].build(WorldMaterials.shops(), (root.get_node("Detail%d" % i) as MeshInstance3D).mesh)
		if job.due():
			await job.resumed
		_add_mesh(root, "Props%d" % i, props[i], mat, false, BlockGenerator.PROPS_RANGE, street[i], StreetLife.street_material())
		_add_mesh(root, "Cutout%d" % i, cuts[i], cut_mat, false, BlockGenerator.CUT_RANGE)
		var lm := StreetPeople.make_node(life[i], "Life%d" % i, StreetLife.PEOPLE_RANGE)
		if lm != null:
			root.add_child(lm)
		tris += shells[i].triangle_count() + details[i].triangle_count() + boards[i].triangle_count() + fronts[i].triangle_count() + props[i].triangle_count() + cuts[i].triangle_count()
		tris += street[i].triangle_count() + life[i].triangle_count()
	if job.due():
		await job.resumed
	_add_collision(root, faces, solids)
	if not shore.is_empty():
		_add_collision(root, PackedVector3Array(), shore, "Shore", SHORE_LAYER)
	if not shades.is_empty():
		_add_collision(root, PackedVector3Array(), shades, "Shades", SHADE_LAYER)
	root.set_meta("buildings", count)
	root.set_meta("triangles", tris)
	# every pole and trunk people can bump into, whoever planted it, as the
	# stretch of footpath it stands on
	if job.due():
		await job.resumed
	var errands := []
	var posts := {}
	for it: Array in st.errands:
		if it[0] == "post":
			posts[Vector2i(roundi(it[1].x * 2.0), roundi(it[1].z * 2.0))] = it[1]
		else:
			errands.append(it)
	for so: Array in solids:
		if maxf(so[1].x, so[1].z) < 0.9 and so[1].y > 1.0:
			var at: Vector3 = (so[0] as Transform3D).origin + o
			posts[Vector2i(roundi(at.x * 2.0), roundi(at.z * 2.0))] = at
	for at: Vector3 in posts.values():
		errands.append_array(Footways.post_blocks(at))
	root.set_meta("errands", errands)
	root.set_meta("life", {"people": people + st.people + on_wall, "stops": bus_stops_in_cell(c).size(), "poles": st.poles,
		"stalls": st.stalls, "signals": st.signals, "dogs": st.dogs, "pigeons": pigeons,
		"street_triangles": street_tris + _tri_sum(street), "dress_triangles": dress_tris, "people_triangles": life[0].triangle_count() + life[1].triangle_count() + life[2].triangle_count() + life[3].triangle_count()})
	job.result = root


## Bus stops whose shelter is in cell c: world positions and headings, see
## StreetLife.bus_stops_in_cell for the fields. Buses hook on to these.
static func bus_stops_in_cell(c: Vector2i) -> Array:
	return StreetLife.bus_stops_in_cell(c)


static func _tri_sum(mbs: Array[MeshBuilder]) -> int:
	var n := 0
	for m in mbs:
		n += m.triangle_count()
	return n


## True when no building of this cell stands close to a side wall near the
## street, so the wall can be seen and is worth dressing.
static func _side_open(map: MapData, c: Vector2i, bi: int, side: float) -> bool:
	var row: Array = map.buildings[bi]
	var back := minf(4.0, float(row[4]) * 0.5)
	var at := Vector2(row[0], row[1]) + Vector2(side * (float(row[3]) * 0.5 + 1.2), -back).rotated(-float(row[2]))
	for i in map.buildings_in_cell(c):
		if i == bi:
			continue
		var b: Array = map.buildings[i]
		var q := (at - Vector2(b[0], b[1])).rotated(b[2])
		if absf(q.x) < float(b[3]) * 0.5 + 0.4 and q.y < 0.4 and q.y > -float(b[4]) - 0.4:
			return false
	return true


static func _building_of(row: Array, o: Vector3) -> BlockGenerator.Building:
	var bd := BlockGenerator.Building.new()
	bd.width = row[3]
	bd.depth = row[4]
	bd.floors = int(row[5])
	bd.style = STYLE_NAMES[int(row[6])]
	bd.seed_v = int(row[7])
	bd.yard = float(row[8])
	bd.lane = Vector2i(int(row[0] / 70.0), int(row[1] / 70.0))
	bd.xf = Transform3D(Basis(Vector3.UP, float(row[2])), Vector3(row[0], 0, row[1]) - o)
	return bd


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
		mi.visibility_range_end_margin = 10.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	root.add_child(mi)


# ------------------------------------------------------------------ ground

## Ground classes as merged rectangles (row runs joined downward), a stone
## face down to the water along every coast edge, and a sea wall with
## parapet and tetrapods where the coast is a promenade.
static func _build_ground(map: MapData, c: Vector2i, o: Vector3, m: MeshBuilder, faces: PackedVector3Array, props: Array[MeshBuilder], solids: Array, rng: RandomNumberGenerator, walls: Variant = null) -> void:
	var cls := _ground_flats(map, o, m, faces)
	_coast(map, o, cls, 0, int(C / map.res), m, props, solids, rng, walls)
	m.tile()


## The flat ground, and each pixel's class (with a one-pixel rim) for _coast.
static func _ground_flats(map: MapData, o: Vector3, m: MeshBuilder, faces: PackedVector3Array) -> PackedByteArray:
	var r := map.res
	var n := int(C / r)
	var gx0 := int(o.x / r)
	var gz0 := int(o.z / r)
	var cls := PackedByteArray()
	cls.resize((n + 2) * (n + 2))
	for j in n + 2:
		for i in n + 2:
			var gx := gx0 + i - 1
			var gz := gz0 + j - 1
			var v := MapData.G.SEA
			if gx >= 0 and gz >= 0 and gx < map.gw and gz < map.gh:
				v = map.ground[gz * map.gw + gx]
			cls[j * (n + 2) + i] = SHELF if _is_shelf(map, gx, gz, _group(v)) else _group(v)
	# rectangles: merge runs of one class row by row
	var open := {}     ## key "x0,x1,class" -> [z0]
	for j in n + 1:
		var runs := {}
		if j < n:
			var i := 0
			while i < n:
				var v := cls[(j + 1) * (n + 2) + i + 1]
				var i0 := i
				while i < n and cls[(j + 1) * (n + 2) + i + 1] == v:
					i += 1
				if v != MapData.G.SEA:
					runs["%d,%d,%d" % [i0, i, v]] = true
		for k in open.keys():
			if not runs.has(k):
				var parts: PackedStringArray = k.split(",")
				_ground_rect(m, faces, int(parts[0]) * r, open[k] * r, int(parts[1]) * r, j * r, int(parts[2]))
				open.erase(k)
		for k in runs:
			if not open.has(k):
				open[k] = j
	return cls


## A promenade (or Sea Curve) pixel touching the sea where there is a sea wall. The wall
## follows the road's curve, so these 2 m squares stuck out past it as a row
## of teeth over the water. Drawn low they read as the rock shelf under it.
static func _is_shelf(map: MapData, gx: int, gz: int, v: int) -> bool:
	if v != MapData.G.PROM and v != MapData.G.LAND:
		return false
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var x := gx + dx
			var z := gz + dz
			if x < 0 or z < 0 or x >= map.gw or z >= map.gh:
				continue
			var beside := map.ground[z * map.gw + x]
			if beside == MapData.G.SEA or beside == MapData.G.WATER:
				var p := Vector2(gx + 0.5, gz + 0.5) * map.res
				if _near_sea_curve(p):
					return true
				return v == MapData.G.PROM and bool(Areas.at(p.x, p.y).sea_wall)
	return false


static func _near_sea_curve(p: Vector2) -> bool:
	var path: Array = Landmarks.site("sea_curve").get("path", [])
	for i in path.size() - 1:
		var a := Vector2(path[i][0], path[i][1])
		var b := Vector2(path[i + 1][0], path[i + 1][1])
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_squared_to(p) < 49.0:
			return true
	return false


## Coast faces for pixel rows j0 to j1: wherever land meets sea between two pixels.
## `shore`, if given, gets an invisible wall along the same edges.
static func _coast(map: MapData, o: Vector3, cls: PackedByteArray, j0: int, j1: int, m: MeshBuilder, props: Array[MeshBuilder], solids: Array, rng: RandomNumberGenerator, walls: Variant, shore: Variant = null) -> void:
	var r := map.res
	var n := int(C / r)
	var gx0 := int(o.x / r)
	var gz0 := int(o.z / r)
	var runs := {}     ## [side, line] -> pixels along it with water beyond
	m.tile("stone", Vector2(2, 2))
	for j in range(j0, j1):
		for i in n:
			var v := cls[(j + 1) * (n + 2) + i + 1]
			if v == MapData.G.SEA:
				continue
			var x0 := i * r
			var z0 := j * r
			for side in 4:
				var ni: int = i + [1, -1, 0, 0][side]
				var nj: int = j + [0, 0, 1, -1][side]
				var beyond := cls[(nj + 1) * (n + 2) + ni + 1]
				var riser := beyond == SHELF and v != SHELF
				if beyond != MapData.G.SEA and not riser:
					continue
				var a: Vector3
				var b: Vector3
				match side:
					0: a = Vector3(x0 + r, 0, z0); b = Vector3(x0 + r, 0, z0 + r)
					1: a = Vector3(x0, 0, z0 + r); b = Vector3(x0, 0, z0)
					2: a = Vector3(x0 + r, 0, z0 + r); b = Vector3(x0, 0, z0 + r)
					3: a = Vector3(x0, 0, z0); b = Vector3(x0 + r, 0, z0)
				if riser:
					_wall(m, a, b, SHELF_Y, 0.0, Color(0.62, 0.58, 0.52), WALL_SHADE)
					continue
				_wall(m, a, b, -SKIRT, SHELF_Y if v == SHELF else 0.0, Color(0.62, 0.58, 0.52), WALL_SHADE)
				var line := Vector2i(side, i if side < 2 else j)
				if not runs.has(line):
					runs[line] = []
				runs[line].append(j if side < 2 else i)
				var mid := (a + b) * 0.5
				if v == MapData.G.PROM or v == MapData.G.LAND or v == SHELF:
					# parapet on the promenade, rocks and tetrapods below it
					var dir := (b - a).normalized()
					var out := Vector3(dir.z, 0, -dir.x)     # toward the sea
					var bas := Basis.looking_at(dir, Vector3.UP)
					var q := _quad_of(mid)
					if v == SHELF or (v == MapData.G.PROM and bool(Areas.at(mid.x + o.x, mid.z + o.z).sea_wall)):
						continue      # SeaFront builds the parapet along the road's curve
					props[q].tile("stone", Vector2(1.5, 1.5))
					props[q].box(mid + Vector3(0, 0.45, 0) - out * 0.3, Vector3(0.5, 0.9, r + 0.02), Color(0.78, 0.74, 0.66), bas)
					props[q].tile()
					solids.append([Transform3D(bas, mid + Vector3(0, 0.75, 0) - out * 0.3), Vector3(0.6, 1.5, r)])
					if walls != null and v == MapData.G.PROM:
						walls.append([mid, out])
					# rocks only in the open sea, not along a drain or a dock
					var bw := Vector2i(gx0 + ni, gz0 + nj)
					var dock := bw.x >= 0 and bw.y >= 0 and bw.x < map.gw and bw.y < map.gh and map.ground[bw.y * map.gw + bw.x] == MapData.G.WATER
					if rng.randf() < 0.35 and not dock:
						var tp := mid + out * rng.randf_range(1.0, 3.5) + Vector3(0, -1.2, 0)
						props[q].tile("stone", Vector2(1, 1))
						props[q].box(tp, Vector3(1.3, 1.1, 1.3), Color(0.70, 0.68, 0.63), Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf() * 0.6))
						props[q].tile()
	if shore != null:
		_shore_walls(runs, r, shore)


## One invisible box per unbroken run of water's edge, 4 m high: the sea is
## not somewhere Adi or anything he drives can go, on a beach as at a wall.
static func _shore_walls(runs: Dictionary, r: float, shore: Array) -> void:
	for line: Vector2i in runs:
		var at: Array = runs[line]
		at.sort()
		var from: int = at[0]
		for k in at.size():
			if k + 1 < at.size() and int(at[k + 1]) == int(at[k]) + 1:
				continue
			var mid := (from + int(at[k]) + 1) * 0.5 * r
			var len := (int(at[k]) - from + 1) * r + 0.3
			# sides 0..3: the edge at +x, -x, +z, -z of its pixel
			var edge := (line.y + (1 if line.x == 0 or line.x == 2 else 0)) * r
			if line.x < 2:
				shore.append([Transform3D(Basis.IDENTITY, Vector3(edge, 1.0, mid)), Vector3(0.3, 6.0, len)])
			else:
				shore.append([Transform3D(Basis.IDENTITY, Vector3(mid, 1.0, edge)), Vector3(len, 6.0, 0.3)])
			if k + 1 < at.size():
				from = at[k + 1]


static func _group(v: int) -> int:
	match v:
		MapData.G.ROAD, MapData.G.WALK:
			return MapData.G.LAND
		MapData.G.WATER:
			return MapData.G.SEA
		MapData.G.PITCH:
			return MapData.G.GRASS
	return v


static func _ground_rect(m: MeshBuilder, faces: PackedVector3Array, x0: float, z0: float, x1: float, z1: float, v: int) -> void:
	var st: Array = _ground_style.get(v, _ground_style[MapData.G.LAND])
	m.tile(st[0], Vector2(st[1], st[1]))
	var col: Color = st[2]
	m.quad(x0, z0, x1, z1, SHELF_Y if v == SHELF else 0.0, col)   # the collision below stays flat
	m.tile()
	faces.append_array([Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1),
		Vector3(x0, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)])


## Vertical quad from a to b (ground points), y0..y1, facing left of a->b.
## `foot` darkens its lower edge, the shade where it meets what is below.
static func _wall(m: MeshBuilder, a: Vector3, b: Vector3, y0: float, y1: float, col: Color, foot := 1.0) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.001:
		return
	var nrm := Vector3(d.z, 0, -d.x) / L
	var along := a.x * d.x / L + a.z * d.z / L
	var base := m.verts.size()
	var pts := [a + Vector3(0, y0, 0), b + Vector3(0, y0, 0), b + Vector3(0, y1, 0), a + Vector3(0, y1, 0)]
	var uvs := [Vector2(along, -y0), Vector2(along + L, -y0), Vector2(along + L, -y1), Vector2(along, -y1)]
	for k in 4:
		m.verts.append(pts[k])
		m.normals.append(nrm)
		m.colors.append(col if k >= 2 else Color(col.r * foot, col.g * foot, col.b * foot))
		m.uvs.append(uvs[k] / m._tile_m)
		m.uv2s.append(m._tile)
	m.indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])


## Flat quad with world-planar UVs (corners in order around the quad).
static func _flat(m: MeshBuilder, p: Array, col: Color) -> void:
	_flat4(m, p, [col, col, col, col])


## _flat with a colour for each corner: a soft shade across the quad.
static func _flat4(m: MeshBuilder, p: Array, cols: Array) -> void:
	var base := m.verts.size()
	for k in p.size():
		var q: Vector3 = p[k]
		m.verts.append(q)
		m.normals.append(Vector3.UP)
		m.colors.append(cols[k])
		m.uvs.append((Vector2(q.x, q.z) + m._uv_off) / m._tile_m)
		m.uv2s.append(m._tile)
	# keep the face pointing up whichever way the corners run
	var up: float = (p[1] - p[0]).cross(p[2] - p[0]).y
	if up < 0.0:
		m.indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	else:
		m.indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])


static func _disc(m: MeshBuilder, ctr: Vector3, rad: float, col: Color, sides := 12, shade := 1.0) -> void:
	var base := m.verts.size()
	m.verts.append(ctr)
	m.normals.append(Vector3.UP)
	m.colors.append(Color(col.r * shade, col.g * shade, col.b * shade))
	m.uvs.append((Vector2(ctr.x, ctr.z) + m._uv_off) / m._tile_m)
	m.uv2s.append(m._tile)
	for k in sides:
		var a := TAU * k / sides
		var q := ctr + Vector3(cos(a), 0, sin(a)) * rad
		m.verts.append(q)
		m.normals.append(Vector3.UP)
		m.colors.append(col)
		m.uvs.append((Vector2(q.x, q.z) + m._uv_off) / m._tile_m)
		m.uv2s.append(m._tile)
	for k in sides:
		m.indices.append_array([base, base + 1 + (k + 1) % sides, base + 1 + k])


# ------------------------------------------------------------------ roads

## The painted cross-section of a carriageway `half` wide each side: offsets
## from the centre line, how much tyre rubber and how much kerb dirt each gets,
## and its own shade. Dust and shade along the kerbs, a soft worn band in every
## lane, the paler crown between lanes.
static func _road_profile(half: float) -> Array:
	var us := PackedFloat32Array([-half, -half + 0.6])
	var rubber := PackedFloat32Array([0.0, 0.0])
	var dirt := PackedFloat32Array([0.6, 0.45])
	var lift := PackedFloat32Array([0.62, 1.08])
	var lanes := maxi(1, roundi(half * 2.0 / 3.6))
	var lw := half * 2.0 / lanes
	for i in lanes:
		var c := -half + lw * (i + 0.5)
		# one soft worn band down each lane, a paler crown between lanes
		for mk: Array in [[0.0, 1.0, 1.0], [0.5, 0.0, 1.1]]:
			var u: float = c + lw * float(mk[0])
			if u <= us[us.size() - 1] + 0.05 or u >= half - 0.65:
				continue
			us.append(u)
			rubber.append(mk[1])
			dirt.append(0.0)
			lift.append(mk[2])
	us.append_array([half - 0.6, half])
	rubber.append_array([0.0, 0.0])
	dirt.append_array([0.45, 0.6])
	lift.append_array([1.08, 0.62])
	return [us, rubber, dirt, lift]


## The carriageway through stations `ss`, one strip of vertices per station
## shared by the quads either side. Within `trim` of a junction it goes plain,
## to meet the junction disc and the crossing road.
static func _road_ribbon(m: MeshBuilder, profile: Array, ss: PackedFloat32Array, cps: Array[Vector3], sides: Array[Vector3], o: Vector3, up: Vector3, col: Color, wear: float, live0: float, live1: float) -> void:
	var us: PackedFloat32Array = profile[0]
	var rubber: PackedFloat32Array = profile[1]
	var dirt: PackedFloat32Array = profile[2]
	var lift: PackedFloat32Array = profile[3]
	var n := us.size()
	var base := m.verts.size()
	for t in ss.size():
		var w := cps[t] + o
		var live := ss[t] >= live0 - 0.01 and ss[t] <= live1 + 0.01
		var tone := 1.0 + 0.3 * _tone.get_noise_2d(w.x, w.z)
		var track := (0.22 + 0.12 * _tone.get_noise_2d(w.z + 300.0, w.x)) if live else 0.0
		var left := wear * (1.0 + 0.8 * _tone.get_noise_2d(w.x * 3.0, w.z * 3.0)) if live else 0.0
		var right := wear * (1.0 + 0.8 * _tone.get_noise_2d(w.z * 3.0, w.x * 3.0 + 900.0)) if live else 0.0
		var plain := Color(col.r * tone, col.g * tone, col.b * tone)
		var dusty := plain.lerp(ROAD_DUST, clampf(left, 0.0, 0.85))
		var dusty_r := plain.lerp(ROAD_DUST, clampf(right, 0.0, 0.85))
		for k in n:
			var v := cps[t] + sides[t] * us[k] + up
			var c := plain
			if live:
				if dirt[k] > 0.0:
					c = plain.lerp(dusty if us[k] < 0.0 else dusty_r, dirt[k])
				var f := lift[k] * (1.0 - track * rubber[k])
				c = Color(c.r * f, c.g * f, c.b * f)
			m.verts.append(v)
			m.normals.append(Vector3.UP)
			m.colors.append(c)
			m.uvs.append((Vector2(v.x, v.z) + m._uv_off) / m._tile_m)
			m.uv2s.append(m._tile)
	for t in ss.size() - 1:
		var i := base + t * n
		for k in n - 1:
			# the same winding as _flat gives a road: face up
			m.indices.append_array([i + k, i + n + k, i + n + k + 1, i + k, i + n + k + 1, i + k + 1])


## A soft round shade on a footpath under a pole or trunk at p: dark in the
## middle, the footpath's own colour at the rim. `out` points away from the
## road, `d` is how far p is from the kerb of a footpath `width` wide. The
## shade is kept on the slab, never hanging over the road.
static func _ground_shade(m: MeshBuilder, kit: Dictionary, p: Vector3, o: Vector3, rad: float, out: Vector3, d: float, width: float) -> void:
	var ctr := p + Vector3(0, 0.005, 0)
	m.tile(kit.foot_tile, StreetKit.tile_m(kit.foot_tile))
	var col := _foot_col(kit, p + o)
	var base := m.verts.size()
	const SIDES := 8
	for k in SIDES + 1:
		var q := ctr
		if k > 0:
			var a := TAU * k / SIDES
			q += Vector3(cos(a), 0, sin(a)) * rad
			# pull the rim in to the slab's two edges: nothing over the road
			var x := (q - ctr).dot(out)
			q += out * (clampf(x, 0.02 - d, maxf(0.0, width - d)) - x)
		# the slab fades from its kerb to the buildings: the rim must match it
		var f := 1.0
		if width <= MapData.FOOT + 0.01:
			f = lerpf(1.1, 0.67, clampf((d + (q - ctr).dot(out)) / width, 0.0, 1.0))
		if k == 0:
			f *= 0.3
		m.verts.append(q)
		m.normals.append(Vector3.UP)
		m.colors.append(Color(col.r * f, col.g * f, col.b * f))
		m.uvs.append((Vector2(q.x, q.z) + m._uv_off) / m._tile_m)
		m.uv2s.append(m._tile)
	for k in SIDES:
		# face up (the other way round from _disc)
		m.indices.append_array([base, base + 1 + k, base + 1 + (k + 1) % SIDES])
	m.tile()


static func _foot_col(kit: Dictionary, w: Vector3) -> Color:
	var c: Color = kit.foot_col
	var tone := 1.0 + 0.16 * _tone.get_noise_2d(w.x * 0.35 + 50.0, w.z * 0.35)
	return Color(c.r * tone, c.g * tone, c.b * tone)


## Every road edge piece whose midpoint is in this cell: carriageway, centre
## dashes, footpath slab with its painted kerb each side, lamps and trees on
## the big roads. Junction discs at nodes in the cell fill the corners.
static func _build_road(map: MapData, e: int, o: Vector3, m: MeshBuilder, faces: PackedVector3Array, props: Array[MeshBuilder], cuts: Array[MeshBuilder], rng: RandomNumberGenerator, solids: Array, busy: Array[Vector3], n_stops: int, prom: Array) -> void:
	var cell_rect := Rect2(o.x, o.z, C, C)
	var kh := MapData.KERB_H
	var L := map.edge_length(e)
	var half: float = map.e_w[e] * 0.5
	var rank: int = map.e_rank[e]
	var kit := StreetKit.for_edge(map, e)
	var trim_a := map.node_radius(map.e_a[e]) + MapData.FOOT + 0.6 if map.node_degree(map.e_a[e]) > 1 else 0.0
	var trim_b := map.node_radius(map.e_b[e]) + MapData.FOOT + 0.6 if map.node_degree(map.e_b[e]) > 1 else 0.0
	var pieces := maxi(1, ceili(L / PIECE))
	var step := L / pieces
	var profile := _road_profile(half)
	var wear := clampf(0.45 + float(kit.stain) * 0.8, 0.45, 0.9)
	for k in pieces:
		var s0 := k * step
		var s1 := s0 + step
		var mid := map.edge_point(e, (s0 + s1) * 0.5)
		if not cell_rect.has_point(Vector2(mid.x, mid.z)):
			continue
		# one continuous strip through the piece, mitred at the polyline's
		# own vertices
		var ss := _stations(map, e, s0, s1)
		var cps: Array[Vector3] = []
		var sides: Array[Vector3] = []
		for st in ss:
			var mt := map.edge_miter(e, st)
			cps.append(Vector3(mt[0].x, 0, mt[0].y) - o)
			sides.append(Vector3(mt[1].x, 0, mt[1].y))
		var up := Vector3(0, road_y(map, e), 0)
		m.tile(kit.road_tile, StreetKit.tile_m(kit.road_tile))
		_road_ribbon(m, profile, ss, cps, sides, o, up, kit.road_col, wear, trim_a, L - trim_b)
		m.tile()
		var prng := RandomNumberGenerator.new()
		prng.seed = hash(int(kit.seed) + k * 131)
		_dress_road(map, e, s0, s1, trim_a, L - trim_b, half, kit, o, m, cuts, props, prng)
		# footpaths, trimmed back from junctions, same mitred stations
		var fss := PackedFloat32Array()
		for st in ss:
			if st >= trim_a and st <= L - trim_b:
				fss.append(st)
		if ss[0] < trim_a and ss[ss.size() - 1] > trim_a:
			fss.insert(0, trim_a)
		if ss[ss.size() - 1] > L - trim_b and ss[0] < L - trim_b:
			fss.append(L - trim_b)
		fss.sort()
		fss = _refine(fss, 2.5)
		if fss.size() >= 2 and fss[fss.size() - 1] - fss[0] > 0.5:
			var fp: Array[Vector3] = []
			var fsd: Array[Vector3] = []
			for st in fss:
				var mt := map.edge_miter(e, st)
				fp.append(Vector3(mt[0].x, 0, mt[0].y) - o)
				fsd.append(Vector3(mt[1].x, 0, mt[1].y))
			var hk := Vector3(0, kh, 0)
			for side: float in [-1.0, 1.0]:
				var probe := (fp[0] + fp[fp.size() - 1]) * 0.5 + o + fsd[0] * side * (half + MapData.FOOT * 0.5)
				if not map.is_land_at(probe):
					continue
				# on the sea front the footpath widens into the promenade and
				# runs right up to the sea wall, following the road's curve
				var widths := PackedFloat32Array()
				for t in fp.size():
					widths.append(_free_width(map, e, fp[t] + o, fsd[t] * side, half,
						_prom_width(map, e, fss[t], side, half) if rank <= 1 and kit.sea_wall else _walk_width(map, fp[t] + o, fsd[t].normalized() * side, half, rank)))
				var t := 0
				while t < fp.size() - 1:
					if fss[t + 1] - fss[t] < 0.05 or widths[t] < 0.4 or widths[t + 1] < 0.4:
						t += 1
						continue      # nothing there, or another carriageway is right there
					# a straight, even stretch is one slab, however many stations
					# it has; the promenade keeps its pieces for SeaFront
					var u := t + 1
					if widths[t] <= MapData.FOOT + 0.01 and is_equal_approx(widths[u], widths[t]) and fsd[u].is_equal_approx(fsd[t]):
						while u + 1 < fp.size() and is_equal_approx(widths[u + 1], widths[t]) and fsd[u + 1].is_equal_approx(fsd[t]):
							u += 1
					var ia := fp[t] + fsd[t] * side * half
					var ib := fp[u] + fsd[u] * side * half
					var oa := fp[t] + fsd[t] * side * (half + widths[t])
					var ob := fp[u] + fsd[u] * side * (half + widths[u])
					m.tile(kit.foot_tile, StreetKit.tile_m(kit.foot_tile))
					var top := [ia + hk, ib + hk, ob + hk, oa + hk]
					var ca := _foot_col(kit, ia + o)
					var cb := _foot_col(kit, ib + o)
					if maxf(widths[t], widths[u]) <= MapData.FOOT + 0.01:
						# pale and worn at the kerb, shaded where it meets the buildings
						_flat4(m, top, [Color(ca.r * 1.1, ca.g * 1.1, ca.b * 1.1), Color(cb.r * 1.1, cb.g * 1.1, cb.b * 1.1),
							Color(cb.r * 0.68, cb.g * 0.66, cb.b * 0.68), Color(ca.r * 0.68, ca.g * 0.66, ca.b * 0.68)])
					else:
						_flat4(m, top, [ca, cb, cb, ca])
					faces.append_array([top[0], top[1], top[2], top[0], top[2], top[3]])
					if kit.sea_wall and minf(widths[t], widths[u]) > MapData.FOOT + 0.6:
						prom.append([oa + hk, ob + hk, (fsd[t] + fsd[u]).normalized() * side])
					m.tile(kit.kerb_tile, Vector2(3, 0.3))
					var kcol: Color = Palette.KERB if kit.kerb_tile == "kerb" else Color(0.92, 0.9, 0.88)
					if side > 0.0:
						_wall(m, ib, ia, 0.0, kh, kcol, WALL_SHADE)
					else:
						_wall(m, ia, ib, 0.0, kh, kcol, WALL_SHADE)
					faces.append_array([ia, ib, ib + hk, ia, ib + hk, ia + hk])
					m.tile()
					t = u
				# lamps and trees along the big roads, one chance per piece side
				var mid_i := fp.size() / 2
				var mp := (fp[0] + fp[fp.size() - 1]) * 0.5 if fp.size() == 2 else fp[mid_i]
				var ms := fsd[0] if fp.size() == 2 else fsd[mid_i]
				ms = ms.normalized()
				var clear := _clear_of_stops(mp, busy, n_stops)
				var wmid := widths[mid_i] if fp.size() > 2 else minf(widths[0], widths[1])
				if wmid < 0.9:
					clear = false
				if rank <= 2 and rng.randf() < float(kit.lamp_chance) and clear:
					var lp := mp + ms * side * (half + 0.35) + hk
					busy.append(lp)
					var q := _quad_of(lp)
					solids.append([Transform3D(Basis.IDENTITY, lp + Vector3(0, 1.5, 0)), Vector3(0.25, 3.0, 0.25)])
					_lamp(props[q], lp, -ms * side, kit.lamp)
					_ground_shade(m, kit, lp, o, 0.75, ms * side, 0.35, wmid)
				# trees between the lamps
				var ti := fp.size() / 4
				var tw := widths[ti]
				var tp := fp[ti] + fsd[ti].normalized() * side * (half + minf(MapData.FOOT, tw) - 0.7) + hk
				if rng.randf() < float(kit.tree) and tw >= 0.9 and _clear_of_stops(tp, busy, n_stops) and not Areas.is_clear(tp.x + o.x, tp.z + o.z, 1.0) \
						and map.off_road(tp + o, 0.6) and not map.near_rail(tp + o, 4.0):
					busy.append(tp)
					_plant(props, cuts, solids, tp, kit.tree_kind, rng.randf_range(0.62, 0.9) if rank >= 2 else rng.randf_range(0.8, 1.1), rng)
					_ground_shade(m, kit, tp, o, 1.3, fsd[ti].normalized() * side, minf(MapData.FOOT, tw) - 0.7, tw)
		# centre dashes on two-way roads, away from junctions (the kit
		# decides: dashes, faded dashes, solid, double yellow or nothing)
		if not map.e_oneway[e] and rank <= 2 and kit.centre == "dash":
			var sd := ceilf(s0 / 6.0) * 6.0
			while sd + 3.0 <= s1:
				if sd > trim_a + 2.0 and sd + 3.0 < L - trim_b - 2.0:
					var ma := map.edge_miter(e, sd)
					var mb := map.edge_miter(e, sd + 3.0)
					var da := Vector3(ma[0].x, DASH_Y, ma[0].y) - o
					var db := Vector3(mb[0].x, DASH_Y, mb[0].y) - o
					var wa := Vector3(ma[1].x, 0, ma[1].y).normalized() * 0.08
					var wb := Vector3(mb[1].x, 0, mb[1].y).normalized() * 0.08
					var dm := (da + db) * 0.5 + o
					if not map.on_other_road(dm.x, dm.z, e, 0.2):
						_flat(m, [da - wa, db - wb, db + wb, da + wa], Palette.MARKING.darkened(clampf(0.1 + 0.5 * _tone.get_noise_2d(dm.x * 4.0, dm.z * 4.0), 0.0, 0.3)))
				sd += 6.0


static func _build_junctions(map: MapData, o: Vector3, m: MeshBuilder) -> void:
	var cell_rect := Rect2(o.x, o.z, C, C)
	# junction discs at nodes in the cell
	for e in map.edges_in_rect(cell_rect):
		for nd: int in [map.e_a[e], map.e_b[e]]:
			var np: Vector2 = map.node_pos[nd]
			if not cell_rect.has_point(np):
				continue
			if map.node_degree(nd) < 2 and e != map.node_edges[nd][0]:
				continue
			if e != map.node_edges[nd][0]:
				continue   # draw each node once, from its first edge
			var jk := StreetKit.for_edge(map, e)
			m.tile(jk.road_tile if jk.road_tile != "cobble" else "asphalt_patch", Vector2(4, 4))
			var tone := 1.0 + 0.2 * _tone.get_noise_2d(np.x, np.y)
			var jc: Color = jk.road_col
			_disc(m, Vector3(np.x, DISC_Y, np.y) - o, map.node_radius(nd) + 0.4, Color(jc.r * tone, jc.g * tone, jc.b * tone), 12, 0.88)
			m.tile()


const DECAL_Y := 0.041
const PATCH_Y := 0.038


## Surface height of road e. Where two roads still meet at a narrow angle one
## lies cleanly over the other, bigger road on top, instead of flickering.
static func road_y(map: MapData, e: int) -> float:
	return ROAD_Y + (4 - clampi(map.e_rank[e], 0, 4)) * 0.003 + (e % 2) * 0.0015


## Street lamp in one of StreetKit.LAMPS' looks, foot at p (cell space),
## arm reaching over the road along `arm`.
static func _lamp(pm: MeshBuilder, p: Vector3, arm: Vector3, style: String) -> void:
	var sp := StreetKit.lamp_spec(style)
	var col: Color = sp[0]
	var h: float = sp[1]
	var reach: float = sp[2]
	var head: Vector3 = sp[3]
	var lit: Color = sp[4]
	match style:
		"victorian":
			# cast-iron post: fluted base, slim shaft, lantern with a cap
			pm.box(p + Vector3(0, 0.45, 0), Vector3(0.3, 0.9, 0.3), col)
			pm.box(p + Vector3(0, h * 0.5 + 0.4, 0), Vector3(0.12, h - 0.8, 0.12), col)
			pm.box(p + Vector3(0, h + 0.05, 0), Vector3(0.24, 0.08, 0.24), col)
			pm.box(p + Vector3(0, h + 0.35, 0), head, lit)
			pm.box(p + Vector3(0, h + 0.64, 0), Vector3(0.44, 0.1, 0.44), col)
		"deco":
			# tall sea-front mast with a curved arm and a long flat head
			pm.box(p + Vector3(0, h * 0.5, 0), Vector3(0.18, h, 0.18), col)
			pm.beam(p + Vector3(0, h - 0.1, 0), p + Vector3(0, h + 0.35, 0) + arm * reach * 0.5, 0.1, col)
			pm.beam(p + Vector3(0, h + 0.35, 0) + arm * reach * 0.5, p + Vector3(0, h + 0.3, 0) + arm * reach, 0.1, col)
			pm.box(p + Vector3(0, h + 0.2, 0) + arm * reach, head, lit, Basis.looking_at(arm.normalized() if arm.length() > 0.01 else Vector3.FORWARD))
		_:
			pm.box(p + Vector3(0, h * 0.5, 0), Vector3(0.14, h, 0.14), col)
			pm.beam(p + Vector3(0, h - 0.1, 0), p + Vector3(0, h - 0.1, 0) + arm * reach, 0.08, col)
			pm.box(p + Vector3(0, h - 0.2, 0) + arm * reach * 0.95, head, lit, Basis.looking_at(arm.normalized() if arm.length() > 0.01 else Vector3.FORWARD))


## Markings and wear on one road piece [s0, s1] of edge e, from its kit:
## faded / solid / double-yellow centre lines, edge lines, open gutters with
## grates, tar patches, manholes, potholes, oil and paan stains, puddles.
## Opaque bits go in the ground mesh, alpha-cut decals in the cutout mesh.
static func _dress_road(map: MapData, e: int, s0: float, s1: float, live0: float, live1: float, half: float, kit: Dictionary,
		o: Vector3, g: MeshBuilder, cuts: Array[MeshBuilder], props: Array[MeshBuilder], rng: RandomNumberGenerator) -> void:
	var a := maxf(s0, live0 + 1.0)
	var b := minf(s1, live1 - 1.0)
	if b - a < 1.0:
		return
	var two_way: bool = not map.e_oneway[e]
	# centre lines other than plain dashes
	match kit.centre:
		"solid":
			if two_way:
				_strip(map, e, a, b, -0.07, 0.07, DECAL_Y + 0.004, Palette.MARKING, o, g)
		"double_yellow":
			if two_way:
				var yel := Color(0.95, 0.76, 0.18)
				_strip(map, e, a, b, -0.22, -0.1, DECAL_Y + 0.004, yel, o, g)
				_strip(map, e, a, b, 0.1, 0.22, DECAL_Y + 0.004, yel, o, g)
		"faded_dash":
			if two_way:
				var sd := ceilf(a / 7.0) * 7.0
				while sd + 3.0 <= b:
					if rng.randf() < 0.75:   # some dashes worn away completely
						_strip(map, e, sd, sd + 3.0, -0.07, 0.07, DECAL_Y + 0.004, Palette.MARKING.darkened(0.25 + rng.randf() * 0.2), o, g)
					sd += 7.0
	# one side of a dual road: broken lines between its lanes
	if not two_way and map.e_way[e] >= 2 and map.e_rank[e] <= 1:
		for ln in range(1, map.e_way[e]):
			var u := -half + half * 2.0 * ln / map.e_way[e]
			var ld := ceilf(a / 6.0) * 6.0
			while ld + 2.0 <= b:
				_strip(map, e, ld, ld + 2.0, u - 0.06, u + 0.06, DECAL_Y + 0.004, Palette.MARKING, o, g)
				ld += 6.0
	if kit.edge_lines:
		for sg: float in [-1.0, 1.0]:
			_strip(map, e, a, b, sg * (half - 0.45), sg * (half - 0.33), DECAL_Y + 0.004, Palette.MARKING, o, g)
	# open gutter along both kerbs, grates every few metres
	if kit.gutter:
		g.tile("gutter", Vector2(1.0, 1.0))
		for sg: float in [-1.0, 1.0]:
			_strip(map, e, a, b, sg * (half - 0.38), sg * (half - 0.02), PATCH_Y, Color(1, 1, 1), o, g)
		g.tile()
	var piece := b - a
	# wear decals: counts per 20 m piece from the kit's densities
	var spots := [["patch", float(kit.patch)], ["manhole", float(kit.manhole)], ["pothole", float(kit.pothole)],
		["oil_stain", float(kit.stain)], ["paan_stain", float(kit.paan)], ["puddle", float(kit.puddle)]]
	for sp in spots:
		var expected: float = sp[1] * piece / 20.0
		var n := int(expected) + (1 if rng.randf() < expected - int(expected) else 0)
		for _i in n:
			var s := rng.randf_range(a, b)
			var fr := map.edge_miter(e, s)
			var c2: Vector2 = fr[0]
			var sd2: Vector2 = fr[1].normalized()
			var lat: float
			match sp[0]:
				"manhole": lat = rng.randf_range(-0.4, 0.4) * half
				"paan_stain", "puddle": lat = (half - rng.randf_range(0.5, 1.4)) * (1.0 if rng.randf() < 0.5 else -1.0)
				_: lat = rng.randf_range(-0.85, 0.85) * half
			var cc := Vector3(c2.x + sd2.x * lat, 0, c2.y + sd2.y * lat) - o
			if map.on_other_road(cc.x + o.x, cc.z + o.z, e, 0.4):
				continue
			var q := _quad_of(cc)
			match sp[0]:
				"patch":
					var w := rng.randf_range(1.2, 3.5)
					var l := rng.randf_range(1.0, 4.0)
					g.tile("asphalt_new", Vector2(4, 4))
					# cut by hand along the road: no two corners square
					var ax := sd2 * w * 0.5
					var al := Vector2(-sd2.y, sd2.x) * l * 0.5
					var pts := []
					for q4: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
						var v := ax * q4.x * rng.randf_range(0.78, 1.1) + al * q4.y * rng.randf_range(0.78, 1.1)
						pts.append(Vector3(cc.x + v.x, PATCH_Y, cc.z + v.y))
					_flat(g, pts, Color(kit.road_col).lightened(rng.randf_range(0.02, 0.10)))
					g.tile()
				"manhole":
					_decal(g, cc, 0.9, "manhole", Color(1, 1, 1), DECAL_Y)
				_:
					var sz: float = {"pothole": rng.randf_range(0.6, 1.3), "oil_stain": rng.randf_range(0.8, 2.0),
						"paan_stain": rng.randf_range(0.4, 0.8), "puddle": rng.randf_range(1.2, 2.8)}[sp[0]]
					var col := Color(1, 1, 1) if sp[0] != "puddle" else Color(0.48, 0.58, 0.66)
					_decal(cuts[q], cc, sz, sp[0], col, DECAL_Y)
	# bollards along the kerb (Fort, Colaba)
	if float(kit.bollard) > 0.0 and rng.randf() < float(kit.bollard):
		var side_s := 1.0 if rng.randf() < 0.5 else -1.0
		var sb := a + 1.0
		while sb < b - 1.0:
			var fr2 := map.edge_miter(e, sb)
			var p2: Vector2 = fr2[0] + fr2[1] * side_s * (half + 0.25)
			if map.on_other_road(p2.x, p2.y, e, 0.3):
				sb += 2.2
				continue
			var bp := Vector3(p2.x, MapData.KERB_H, p2.y) - o
			props[_quad_of(bp)].box(bp + Vector3(0, 0.45, 0), Vector3(0.14, 0.9, 0.14), Color(0.10, 0.10, 0.11))
			props[_quad_of(bp)].box(bp + Vector3(0, 0.82, 0), Vector3(0.16, 0.08, 0.16), Color(0.92, 0.78, 0.2))
			sb += 2.2


## Ribbon along e between lateral offsets u0..u1, from s0 to s1, at height y.
static func _strip(map: MapData, e: int, s0: float, s1: float, u0: float, u1: float, y: float, col: Color, o: Vector3, m: MeshBuilder) -> void:
	var ss := _refine(_stations(map, e, s0, s1), 5.0)
	for t in ss.size() - 1:
		var ma := map.edge_miter(e, ss[t])
		var mb := map.edge_miter(e, ss[t + 1])
		var pa: Vector2 = ma[0]
		var pb: Vector2 = mb[0]
		var na: Vector2 = ma[1]
		var nb: Vector2 = mb[1]
		# paint and gutters stop where another road joins or runs across
		var mid := (pa + pb + (na + nb) * (u0 + u1) * 0.5) * 0.5
		if map.on_other_road(mid.x, mid.y, e, 0.1):
			continue
		_flat(m, [Vector3(pa.x + na.x * u0, y, pa.y + na.y * u0) - o, Vector3(pb.x + nb.x * u0, y, pb.y + nb.y * u0) - o,
			Vector3(pb.x + nb.x * u1, y, pb.y + nb.y * u1) - o, Vector3(pa.x + na.x * u1, y, pa.y + na.y * u1) - o], col)


## Square decal of side sz centred on c (cell space), one whole atlas tile.
static func _decal(m: MeshBuilder, c: Vector3, sz: float, tile: String, col: Color, y: float) -> void:
	var h := sz * 0.5
	m.tile(tile, Vector2(sz, sz), -Vector2(c.x - h, c.z - h))
	_flat(m, [Vector3(c.x - h, y, c.z - h), Vector3(c.x + h, y, c.z - h), Vector3(c.x + h, y, c.z + h), Vector3(c.x - h, y, c.z + h)], col)
	m.tile()


## True when p (cell space) is at least 7 m from the first n points of pts
## (the bus stops), so no lamp or tree stands in front of a shelter.
static func _clear_of_stops(p: Vector3, pts: Array[Vector3], n: int) -> bool:
	for i in n:
		if Vector2(pts[i].x - p.x, pts[i].z - p.z).length() < 7.0:
			return false
	return true


## Stations with extra ones added so none are more than `gap` metres apart.
static func _refine(ss: PackedFloat32Array, gap: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in ss.size():
		out.append(ss[i])
		if i + 1 < ss.size():
			var n := ceili((ss[i + 1] - ss[i]) / gap)
			for k in range(1, n):
				out.append(lerpf(ss[i], ss[i + 1], float(k) / n))
	return out


## The part of a footpath `want` wide (from the kerb of road e outward) that
## is clear of every other carriageway: dual roads and slip roads run closer
## together than two footpaths, and a slab must never cover a lane.
static func _free_width(map: MapData, e: int, p: Vector3, out: Vector3, half: float, want: float) -> float:
	var d := 0.1
	while d <= want:
		if map.on_other_road(p.x + out.x * (half + d), p.z + out.z * (half + d), e, 0.1):
			return maxf(0.0, d - 0.35)
		d += 0.35
	return want


static func _plant(props: Array[MeshBuilder], cuts: Array[MeshBuilder], solids: Array, p: Vector3, kind: String, size: float, rng: RandomNumberGenerator) -> void:
	var q := _quad_of(p)
	solids.append([Transform3D(Basis.IDENTITY, p + Vector3(0, 1.5, 0)), Vector3(0.5, 3.0, 0.5)])
	if kind == "gulmohar" and rng.randf() < 0.6:
		kind = "rain"      # a few in flower, not a red street
	AreaProps.tree(props[q], cuts[q], p, size, kind, rng)


## Trees off the street: parks, and the open plots an area leaves between its
## buildings (`open`), so a hill is green and not bare ground.
static func _build_greens(map: MapData, c: Vector2i, o: Vector3, props: Array[MeshBuilder], cuts: Array[MeshBuilder], solids: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(c.x, c.y, 4141))
	const STEP := 12.5
	for j in int(C / STEP):
		for i in int(C / STEP):
			var p := Vector3((i + rng.randf_range(0.2, 0.8)) * STEP, 0, (j + rng.randf_range(0.2, 0.8)) * STEP)
			var roll := rng.randf()
			var size := rng.randf_range(0.75, 1.15)
			var w := p + o
			var ar := Areas.at(w.x, w.z)
			var want := 0.0
			match map.ground_at(w.x, w.z):
				MapData.G.GRASS:
					want = 0.12 + 0.5 * float(ar.tree)
				MapData.G.LAND:
					want = 1.6 * float(ar.open)
			if roll >= want or Areas.is_clear(w.x, w.z, 2.0) or Landmarks.clears_point(w.x, w.z, 3.0):
				continue
			if not map.off_road(w, 4.0) or map.near_rail(w, 6.0) or map.in_building(w, 1.6):
				continue
			_plant(props, cuts, solids, p, ar.tree_kind if roll < want * 0.75 else "rain", size, rng)


## Promenade width at arc length s: the way to the sea averaged over 16 m, so
## the parapet is a smooth curve and not the ground raster's steps.
static func _prom_width(map: MapData, e: int, s: float, side: float, half: float) -> float:
	var sum := 0.0
	var least := 99.0
	var L := map.edge_length(e)
	for k in range(-4, 5):
		var fr := map.edge_miter(e, clampf(s + k * 2.0, 0.0, L))
		var out := Vector3(fr[1].x, 0, fr[1].y).normalized() * side
		var w := _walk_width(map, Vector3(fr[0].x, 0, fr[0].y), out, half, 0)
		sum += w
		least = minf(least, w)
	# the end of the promenade: do not average a wide and a narrow stretch
	return least if least <= MapData.FOOT + 0.3 else minf(sum / 9.0, least + 1.2)


## Stretches of the Sea Curve where grass or a plot lies between the road and
## the water, so the road's promenade never reaches the edge to carry the sea
## wall: take the wall there from the sea front's own smooth line instead.
static func _sea_curve_gaps(map: MapData, c: Vector2i, o: Vector3) -> Array:
	var out: Array = []
	var path: Array = Landmarks.site("sea_curve").get("path", [])
	for i in path.size() - 1:
		var a := Vector2(path[i][0], path[i][1])
		var b := Vector2(path[i + 1][0], path[i + 1][1])
		var mid := (a + b) * 0.5
		if Vector2i(floori(mid.x / C), floori(mid.y / C)) != c or _on_promenade(map, mid):
			continue
		var ends: Array[Vector3] = []
		var sea := Vector3.ZERO
		for k in 2:
			var row: Array = path[i + k]
			var to_sea := Basis(Vector3.UP, float(row[2])).z
			var p := Vector3(row[0], 0, row[1])
			var d := 0.0
			while d < 12.0 and map.is_land_at(p + to_sea * d):
				d += 0.5
			ends.append(p + to_sea * (d - 1.2) - o)
			sea += to_sea
		out.append([ends[0], ends[1], sea.normalized()])
	return out


## Does the nearest road's footpath run out to the water at this point?
static func _on_promenade(map: MapData, p: Vector2) -> bool:
	var r := map.nearest_road(Vector3(p.x, 0, p.y), 60.0)
	if r.is_empty():
		return false
	var side := Vector3(p.x - r.pos.x, 0, p.y - r.pos.z).normalized()
	return _walk_width(map, r.pos, side, map.e_w[r.e] * 0.5, 0) > MapData.FOOT + 0.6


## Footpath width at a point: FOOT, or out to just short of the sea where a
## big road runs along the coast (the promenade).
static func _walk_width(map: MapData, p: Vector3, out: Vector3, half: float, rank: int) -> float:
	if rank > 1:
		return MapData.FOOT
	var d := half + MapData.FOOT
	while d < half + 34.0:
		var g := map.ground_at(p.x + out.x * d, p.z + out.z * d)
		if g == MapData.G.SEA or g == MapData.G.WATER:
			return clampf(d - half - 0.6, MapData.FOOT, 34.0)
		if g != MapData.G.PROM and g != MapData.G.WALK and g != MapData.G.ROAD and d > half + MapData.FOOT + 3.0:
			return MapData.FOOT
		d += 1.0
	return MapData.FOOT


## Distances along e from s0 to s1 including the polyline vertices between.
static func _stations(map: MapData, e: int, s0: float, s1: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([s0])
	for v in map.e_cum[e]:
		if v > s0 + 0.05 and v < s1 - 0.05:
			out.append(v)
	out.append(s1)
	return out


# ------------------------------------------------------------------ rail

static func _build_rail(map: MapData, c: Vector2i, o: Vector3, m: MeshBuilder, props: Array[MeshBuilder]) -> void:
	var cell_rect := Rect2(o.x, o.z, C, C)
	for line in map.rail:
		for k in line.size() - 1:
			var a: Vector2 = line[k]
			var b: Vector2 = line[k + 1]
			var L := a.distance_to(b)
			var n := maxi(1, ceili(L / PIECE))
			for i in n:
				var pa := a.lerp(b, float(i) / n)
				var pb := a.lerp(b, float(i + 1) / n)
				var mid := (pa + pb) * 0.5
				if not cell_rect.has_point(mid):
					continue
				var d := (pb - pa).normalized()
				var nrm := Vector3(-d.y, 0, d.x)
				var A := Vector3(pa.x, 0, pa.y) - o
				var B := Vector3(pb.x, 0, pb.y) - o
				m.tile("ballast", Vector2(2, 2))
				_flat(m, [A - nrm * 1.8 + Vector3(0, 0.05, 0), B - nrm * 1.8 + Vector3(0, 0.05, 0), B + nrm * 1.8 + Vector3(0, 0.05, 0), A + nrm * 1.8 + Vector3(0, 0.05, 0)], Color(1, 1, 1))
				m.tile()
				var q := _quad_of((A + B) * 0.5)
				var bas := Basis.looking_at(Vector3(d.x, 0, d.y), Vector3.UP)
				for side: float in [-0.75, 0.75]:
					props[q].box((A + B) * 0.5 + nrm * side + Vector3(0, 0.14, 0), Vector3(0.08, 0.1, pa.distance_to(pb)), Color(0.35, 0.33, 0.32), bas)


# ------------------------------------------------------------------ collision

static func _add_collision(root: Node3D, faces: PackedVector3Array, solids: Array, name := "Collision", layer := 1) -> void:
	var body := StaticBody3D.new()
	body.name = name
	body.collision_layer = layer
	body.collision_mask = 0
	if not faces.is_empty():
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(faces)
		cs.shape = sh
		body.add_child(cs)
	for sd in solids:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sd[1]
		cs.shape = bs
		cs.transform = sd[0]
		body.add_child(cs)
	root.add_child(body)


## Merged mesh for the far ring: ground and plain building shells.
static func generate_far_mesh(c: Vector2i, world_seed: int) -> ArrayMesh:
	return start_far(c, world_seed, 0).result as ArrayMesh


## The far mesh in slices, like start(); result is the ArrayMesh.
static func start_far(c: Vector2i, world_seed: int, budget_usec: int) -> Job:
	var job := Job.new()
	job.budget_usec = budget_usec
	_build_far(c, world_seed, job)
	return job


static func _build_far(c: Vector2i, world_seed: int, job: Job) -> void:
	var map := MapData.get_map()
	var o := origin(c)
	var m := MeshBuilder.new()
	var faces := PackedVector3Array()
	var props: Array[MeshBuilder] = [MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()]
	var rng := RandomNumberGenerator.new()
	rng.seed = BlockCoords.block_seed(c, world_seed)
	var cls := _ground_flats(map, o, m, faces)
	var rows := int(C / map.res)
	for j0 in range(0, rows, COAST_ROWS):
		if job.due():
			await job.resumed
		_coast(map, o, cls, j0, mini(j0 + COAST_ROWS, rows), m, props, [], rng, null)
	m.tile()
	for bi in map.buildings_in_cell(c):
		if job.due():
			await job.resumed
		var row: Array = map.buildings[bi]
		if Landmarks.clears_point(float(row[0]), float(row[1])) or Areas.is_clear(float(row[0]), float(row[1]), 4.0):
			continue
		var bd := _building_of(row, o)
		var b := MeshBuilder.new()
		Facades.far(bd, Areas.at(float(row[0]), float(row[1])), b)
		m.append_transformed(b, bd.xf)
	m.tile()
	if job.due():
		await job.resumed
	job.result = m.build(WorldMaterials.world())
