class_name TransitWorld
extends Node3D
## The fixed parts of the public transport network, built once from
## TransitNet: raised ballast beds with sleepers and rails for each line's
## double track, overhead-wire masts, compound walls along the corridor,
## stations (side platforms, canopies, name boards, benches, ramps, booking
## office), level-crossing barriers, and SBT bus stop shelters with their
## name and route boards.
##
## Geometry is batched per 200 m cell (a few draw calls each) and hidden in
## districts that are not open yet. Collision: platforms, ramps, walls,
## fences and the raised bed (so nobody sinks into it).

const CELL := 200.0
const BED_H := 0.3
const BED_TOP := 5.4          ## half width of the bed top
const BED_FOOT := 6.6         ## half width at the ground
const RAIL_Y := BED_H + 0.18  ## rail top: train origin height
const PLAT_Y := RAIL_Y + 0.84 ## platform top (Indian high-level platform)
const WALL_OFF := 8.6
const WALL_H := 2.3
const MAST_EVERY := 36.0
const STEP := 4.0
const LABEL_RANGE := 70.0

const BALLAST := Color(0.62, 0.58, 0.54)
const WALL := Color(0.80, 0.74, 0.64)
const STONE := Color(0.62, 0.60, 0.56)
const STATION_GREEN := Color(0.20, 0.42, 0.32)
const STATION_CREAM := Color(0.90, 0.86, 0.74)
const BOARD_YELLOW := Color(0.97, 0.82, 0.12)

var net: TransitNet
var month := 12
var gates: Array = []          ## [{line, s, arms: [Node3D], pos: Vector3, half}]
var boards: Array = []         ## [{line, station, side, label: Label3D}] next-train indicators
var _cells := {}               ## Vector2i -> {mb: MeshBuilder, node: Node3D}
var _map: MapData
var _body: StaticBody3D
var _line_hash := {}           ## Vector2i(8 m) -> Array[line id]
var _font: Font
var _feet: Array[Vector3] = []   ## where station stairs meet the street


func setup(open_month: int) -> void:
	name = "TransitWorld"
	month = open_month
	net = TransitNet.get_net()
	_map = MapData.get_map()
	_font = UiFonts.main()
	_body = StaticBody3D.new()
	_body.name = "TransitCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	_hash_lines()
	for l in net.lines:
		_build_line(l)
	for i in net.stops.size():
		_build_stop(i)
	for c in _cells:
		var cell: Dictionary = _cells[c]
		var mi := MeshInstance3D.new()
		mi.name = "Track_%d_%d" % [c.x, c.y]
		mi.mesh = (cell.mb as MeshBuilder).build(WorldMaterials.world())
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		cell.node.add_child(mi)
	# last: a body already in the world is rebuilt for every shape it is given,
	# which took a minute for the thousands of walls along the lines
	add_child(_body)
	set_month(open_month)


## Shows the parts in districts open this month.
func set_month(m: int) -> void:
	month = m
	for c in _cells:
		var ctr := Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL)
		(_cells[c].node as Node3D).visible = _map.district_open(ctr, month)


func _cell(p: Vector3) -> Dictionary:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	if not _cells.has(c):
		var n := Node3D.new()
		n.name = "Cell_%d_%d" % [c.x, c.y]
		add_child(n)
		_cells[c] = {"mb": MeshBuilder.new(), "node": n}
	return _cells[c]


func _mb(p: Vector3) -> MeshBuilder:
	return _cell(p).mb


func _hash_lines() -> void:
	for l in net.lines:
		var s := 0.0
		while s < l.length:
			var p := l.point(s)
			var k := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
			if not _line_hash.has(k):
				_line_hash[k] = []
			if not _line_hash[k].has(l.id):
				_line_hash[k].append(l.id)
			s += 4.0


## True when another line's track runs within r of p.
func _other_line_near(p: Vector3, me: String, r: float) -> bool:
	var k := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
	var n := ceili(r / 8.0)
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			for id in _line_hash.get(k + Vector2i(dx, dz), []):
				if id == me:
					continue
				var l := net.line(id)
				var pr := TransitNet.poly_project(l.pts, l.cum, Vector2(p.x, p.z))
				if pr.y < r:
					return true
	return false


# ------------------------------------------------------------------ primitives

## Quad with explicit corners, facing `n`, tiled `tile` with uvs given.
static func quad(m: MeshBuilder, p: Array, n: Vector3, col: Color, tile: String, uv: Array) -> void:
	var base := m.verts.size()
	var t2 := MeshBuilder.encode_tile(tile)
	for i in 4:
		m.verts.append(p[i])
		m.normals.append(n)
		m.colors.append(col)
		m.uvs.append(uv[i])
		m.uv2s.append(t2)
	var geo: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
	if geo.dot(n) < 0.0:
		m.indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	else:
		m.indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])


func _solid(xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	_body.add_child(cs)


## Frame along a line: [point Vector3, forward Vector3, left Vector3].
static func line_frame(l: TransitNet.Line, s: float) -> Array:
	var fr := l.frame(s)
	var p: Vector2 = fr[0]
	var f: Vector2 = fr[1]
	return [Vector3(p.x, 0, p.y), Vector3(f.x, 0, f.y), Vector3(f.y, 0, -f.x)]


const PIECE := 5.0             ## platforms are laid in pieces this long
const STAIR_LEN := 5.0
static var _widths := {}        ## [line, station, side] -> width of every piece
static var _stairs := {}        ## the same key -> Vector2(s, length); length 0: no room for any


## Outer edge of a platform `s` along the line, metres from the line centre:
## the usual width, less where a road runs so close that it would stand in it.
static func platform_edge(l: TransitNet.Line, st: Dictionary, s: float, side: float) -> float:
	var w := _plan(l, st, side)
	var j := floori((s - float(st.s) + TransitNet.PLATFORM_LEN * 0.5) / PIECE)
	return TransitNet.PLATFORM_EDGE + w[clampi(j, 0, w.size() - 1)]


## Stairs from the street up to a platform: Vector2(where along the line, how
## far out they reach). Length 0 when a road leaves no room for them.
static func stairs(l: TransitNet.Line, st: Dictionary, side: float) -> Vector2:
	_plan(l, st, side)
	return _stairs[[l.id, st.id, side]]


static func _plan(l: TransitNet.Line, st: Dictionary, side: float) -> PackedFloat32Array:
	var key := [l.id, st.id, side]
	if _widths.has(key):
		return _widths[key]
	var map := MapData.get_map()
	var e0 := TransitNet.PLATFORM_EDGE
	var n := roundi(TransitNet.PLATFORM_LEN / PIECE)
	var s0 := float(st.s) - TransitNet.PLATFORM_LEN * 0.5
	var widths := PackedFloat32Array()
	for j in n:
		var w := TransitNet.PLATFORM_W
		for d: float in [0.0, 0.5, 1.0]:
			var fr := line_frame(l, s0 + (j + d) * PIECE)
			while w > 2.0:
				var p: Vector3 = fr[0] + fr[2] * side * (e0 + w)
				if not map.on_other_road(p.x, p.z, -1, 0.3):
					break
				w -= 0.5
		widths.append(w)
	_widths[key] = widths
	# as near the middle as they come down clear of every road and house
	var order := range(4, n - 4)
	order.sort_custom(func(a: int, b: int) -> bool: return absf(a - n * 0.5 + 0.4) < absf(b - n * 0.5 + 0.4))
	var widest := -1
	for j: int in order:
		var s := s0 + (j + 0.5) * PIECE
		var fr := line_frame(l, s)
		var clear := true
		for a: float in [-3.0, 0.0, 3.0]:
			for o: float in [0.5, 2.5, 5.0, 5.8]:
				var p: Vector3 = fr[0] + fr[1] * a + fr[2] * side * (e0 + widths[j] + o)
				clear = clear and not map.on_other_road(p.x, p.z, -1) and not map.in_building(p, 0.0)
		if clear:
			_stairs[key] = Vector2(s, STAIR_LEN)
			return widths
		if widest < 0 or widths[j] > widths[widest]:
			widest = j
	# a road all along it: cut the stairs into the platform where it is widest
	var len := widths[widest] - 2.4
	if len < 2.0:
		len = 0.0
	else:
		widths[widest] = 2.4
		_widths[key] = widths
	_stairs[key] = Vector2(s0 + (widest + 0.5) * PIECE, len)
	return widths


func _in_crossing(l: TransitNet.Line, s: float, pad := 0.0) -> bool:
	for c in l.crossings:
		if absf(float(c.s) - s) < float(c.half) + pad:
			return true
	return false


func _near_station(l: TransitNet.Line, s: float, pad: float) -> Dictionary:
	for st in l.stations:
		if absf(float(st.s) - s) < TransitNet.PLATFORM_LEN * 0.5 + pad:
			return st
	return {}


# ------------------------------------------------------------------ track

func _build_line(l: TransitNet.Line) -> void:
	var s := maxf(0.0, l.shared_until - 30.0) if l.shared_until > 0.0 else 0.0
	var bed_from := s
	var mast_next := s + MAST_EVERY * 0.5
	while s < l.length - 0.5:
		var s1 := minf(s + STEP, l.length)
		var a := line_frame(l, s)
		var b := line_frame(l, s1)
		var mid: Vector3 = (a[0] + b[0]) * 0.5
		if not _map.in_map(mid, 2.0):
			s = s1
			continue
		var m := _mb(mid)
		var crossing := _in_crossing(l, (s + s1) * 0.5)
		_bed_piece(m, a, b, s, s1, crossing)
		for dir: int in [1, -1]:
			_track_piece(m, a, b, s, s1, float(dir), crossing)
		if not crossing:
			_solid(Transform3D(Basis.looking_at(b[0] - a[0], Vector3.UP), mid + Vector3(0, BED_H * 0.5, 0)),
				Vector3(BED_TOP * 2.0, BED_H, (s1 - s) + 0.05))
		# compound walls along the corridor
		for side: float in [-1.0, 1.0]:
			var pa: Vector3 = a[0] + a[2] * WALL_OFF * side
			var pb: Vector3 = b[0] + b[2] * WALL_OFF * side
			var pm := (pa + pb) * 0.5
			if _in_crossing(l, (s + s1) * 0.5, 2.0) or not _near_station(l, (s + s1) * 0.5, 16.0).is_empty():
				continue
			var g := _map.ground_at(pm.x, pm.z)
			if g == MapData.G.ROAD or g == MapData.G.WALK or g == MapData.G.SEA or g == MapData.G.WATER or g == MapData.G.PROM:
				continue
			if _other_line_near(pm, l.id, WALL_OFF - 0.5):
				continue
			if _stair_foot_near(pm):
				continue
			_wall_piece(m, pa, pb)
		if s >= mast_next:
			mast_next += MAST_EVERY
			if not crossing:
				_mast(m, a, l, s)
		s = s1
	for c in l.crossings:
		_build_crossing(l, c)
	for st in l.stations:
		if st.has("shared") and st.shared != l.id:
			continue
		_build_station(l, st)


## Does a flight of station stairs, of whichever line, come down here?
func _stair_foot_near(p: Vector3, r := 9.0) -> bool:
	if _feet.is_empty():
		for l in net.lines:
			for st in l.stations:
				for side: float in [-1.0, 1.0]:
					var steps := stairs(l, st, side)
					if steps.y > 0.0:
						var fr := line_frame(l, steps.x)
						_feet.append(fr[0] + fr[2] * side * (platform_edge(l, st, steps.x, side) + steps.y))
	for f: Vector3 in _feet:
		if f.distance_to(p) < r:
			return true
	return false


func _bed_piece(m: MeshBuilder, a: Array, b: Array, s0: float, s1: float, crossing: bool) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var la: Vector3 = a[2]
	var lb: Vector3 = b[2]
	if crossing:
		# concrete crossing deck flush with the road
		quad(m, [pa - la * BED_TOP + Vector3(0, 0.035, 0), pb - lb * BED_TOP + Vector3(0, 0.035, 0),
			pb + lb * BED_TOP + Vector3(0, 0.035, 0), pa + la * BED_TOP + Vector3(0, 0.035, 0)], Vector3.UP,
			Color(0.55, 0.54, 0.52), "asphalt", [Vector2(0, s0 / 3.0), Vector2(0, s1 / 3.0), Vector2(3, s1 / 3.0), Vector2(3, s0 / 3.0)])
		return
	var top := Vector3(0, BED_H, 0)
	quad(m, [pa - la * BED_TOP + top, pb - lb * BED_TOP + top, pb + lb * BED_TOP + top, pa + la * BED_TOP + top], Vector3.UP,
		BALLAST, "ballast", [Vector2(0, s0 / 2.0), Vector2(0, s1 / 2.0), Vector2(BED_TOP, s1 / 2.0), Vector2(BED_TOP, s0 / 2.0)])
	for side: float in [-1.0, 1.0]:
		var n := (la * side + Vector3(0, 0.9, 0)).normalized()
		quad(m, [pa + la * side * BED_TOP + top, pb + lb * side * BED_TOP + top, pb + lb * side * BED_FOOT + Vector3(0, 0.02, 0),
			pa + la * side * BED_FOOT + Vector3(0, 0.02, 0)], n, BALLAST * 0.9, "ballast",
			[Vector2(0, s0 / 2.0), Vector2(0, s1 / 2.0), Vector2(0.6, s1 / 2.0), Vector2(0.6, s0 / 2.0)])


func _track_piece(m: MeshBuilder, a: Array, b: Array, s0: float, s1: float, dir: float, crossing: bool) -> void:
	var off := TransitNet.TRACK_OFF * dir
	var pa: Vector3 = a[0] + a[2] * off
	var pb: Vector3 = b[0] + b[2] * off
	var y := 0.04 if crossing else BED_H + 0.02
	var hw := 1.35
	if not crossing:
		quad(m, [pa - a[2] * hw + Vector3(0, y, 0), pb - b[2] * hw + Vector3(0, y, 0), pb + b[2] * hw + Vector3(0, y, 0),
			pa + a[2] * hw + Vector3(0, y, 0)], Vector3.UP, Color(0.78, 0.72, 0.66), "sleeper",
			[Vector2(0, s0 / 0.65), Vector2(0, s1 / 0.65), Vector2(1, s1 / 0.65), Vector2(1, s0 / 0.65)])
	var ry := (0.1 if crossing else RAIL_Y) - 0.06
	var g := TransitNet.TRACK_GAUGE * 0.5
	m.tile("metal", Vector2(1, 1))
	for r: float in [-g, g]:
		var ra: Vector3 = pa + a[2] * r + Vector3(0, ry, 0)
		var rb: Vector3 = pb + b[2] * r + Vector3(0, ry, 0)
		m.box((ra + rb) * 0.5, Vector3(0.09, 0.13, ra.distance_to(rb) + 0.02), Color(0.50, 0.46, 0.42),
			Basis.looking_at(rb - ra, Vector3.UP), false, true)
	m.tile()


func _wall_piece(m: MeshBuilder, pa: Vector3, pb: Vector3) -> void:
	var L := pa.distance_to(pb) + 0.05
	var bas := Basis.looking_at(pb - pa, Vector3.UP)
	var c := (pa + pb) * 0.5 + Vector3(0, WALL_H * 0.5, 0)
	m.tile("plaster", Vector2(3, 3))
	m.box(c, Vector3(0.25, WALL_H, L), WALL, bas, true, true)
	m.tile()
	m.box(c + Vector3(0, WALL_H * 0.5 + 0.05, 0), Vector3(0.32, 0.1, L), WALL * 0.85, bas, false, true)
	_solid(Transform3D(bas, c), Vector3(0.3, WALL_H, L))


## Overhead line mast with a cantilever over each track and the contact wire.
func _mast(m: MeshBuilder, a: Array, l: TransitNet.Line, s: float) -> void:
	var p: Vector3 = a[0]
	var left: Vector3 = a[2]
	var fwd: Vector3 = a[1]
	var bas := Basis.looking_at(fwd, Vector3.UP)
	var nxt := line_frame(l, minf(s + MAST_EVERY, l.length))
	m.tile("metal", Vector2(1, 1))
	for side: float in [-1.0, 1.0]:
		var base := p + left * side * 5.2
		m.box(base + Vector3(0, 3.6, 0), Vector3(0.28, 7.2, 0.28), Color(0.42, 0.44, 0.40), bas, false, true)
		var arm_end := p + left * side * TransitNet.TRACK_OFF + Vector3(0, 6.4, 0)
		m.beam(base + Vector3(0, 6.6, 0), arm_end, 0.08, Color(0.40, 0.42, 0.40))
		m.beam(base + Vector3(0, 5.9, 0), arm_end + Vector3(0, -0.6, 0), 0.06, Color(0.40, 0.42, 0.40))
		# contact and catenary wires to the next mast
		var w0 := p + left * side * TransitNet.TRACK_OFF + Vector3(0, 5.6, 0)
		var w1: Vector3 = nxt[0] + nxt[2] * side * TransitNet.TRACK_OFF + Vector3(0, 5.6, 0)
		m.beam(w0, w1, 0.03, Color(0.16, 0.14, 0.12))
		m.beam(w0 + Vector3(0, 0.8, 0), w1 + Vector3(0, 0.8, 0), 0.025, Color(0.16, 0.14, 0.12))
	m.tile()


# ------------------------------------------------------------------ level crossings

func _build_crossing(l: TransitNet.Line, c: Dictionary) -> void:
	var s := float(c.s)
	var fr := line_frame(l, s)
	var p: Vector3 = fr[0]
	if not _map.in_map(p, 2.0):
		return
	var fwd: Vector3 = fr[1]
	var left: Vector3 = fr[2]
	var road := _map.nearest_road(p, 20.0)
	var rdir: Vector3 = road.dir if not road.is_empty() else left
	var half := (float(c.w) * 0.5) if c.has("w") else 4.0
	var arms: Array = []
	var m := _mb(p)
	for side: float in [-1.0, 1.0]:
		# barrier across the road, beside the tracks on this side
		var at := p + rdir * side * 7.6
		var across := Vector3(-rdir.z, 0, rdir.x)
		var post := at + across * (half + 0.6)
		m.tile("metal", Vector2(1, 1))
		m.box(post + Vector3(0, 0.6, 0), Vector3(0.35, 1.2, 0.35), Color(0.92, 0.85, 0.2), Basis.IDENTITY, false, true)
		m.box(post + Vector3(0, 1.9, 0), Vector3(0.08, 1.6, 0.08), Color(0.3, 0.3, 0.3), Basis.IDENTITY, false, true)
		m.box(post + Vector3(0, 2.7, 0), Vector3(0.7, 0.7, 0.04), Color(0.95, 0.95, 0.92), Basis.looking_at(rdir * side, Vector3.UP), false, true)
		m.tile()
		var hinge := Node3D.new()
		hinge.name = "Barrier"
		_cell(p).node.add_child(hinge)
		var ax := -across
		hinge.global_transform = Transform3D(Basis(ax, Vector3.UP, ax.cross(Vector3.UP)), post + Vector3(0, 1.05, 0))
		var lift := Node3D.new()
		lift.name = "Lift"
		hinge.add_child(lift)
		var arm := MeshInstance3D.new()
		arm.mesh = TransitMeshes.barrier_arm(half * 2.0 + 0.4)
		lift.add_child(arm)
		lift.rotation.z = 1.4      # up
		arms.append(lift)
	gates.append({"line": l.id, "s": s, "arms": arms, "pos": p, "half": half, "rdir": rdir, "fwd": fwd})


# ------------------------------------------------------------------ stations

func _build_station(l: TransitNet.Line, st: Dictionary) -> void:
	var s0 := float(st.s) - TransitNet.PLATFORM_LEN * 0.5
	var s1 := float(st.s) + TransitNet.PLATFORM_LEN * 0.5
	var c := line_frame(l, float(st.s))
	var cp: Vector3 = c[0]
	var m := _mb(cp)
	var e0 := TransitNet.PLATFORM_EDGE
	for side: float in [-1.0, 1.0]:
		var s := s0
		while s < s1 - 0.01:
			var sb := minf(s + 5.0, s1)
			var a := line_frame(l, s)
			var b := line_frame(l, sb)
			var pa: Vector3 = a[0]
			var pb: Vector3 = b[0]
			var la: Vector3 = a[2] * side
			var lb: Vector3 = b[2] * side
			var top := Vector3(0, PLAT_Y, 0)
			var e1 := platform_edge(l, st, (s + sb) * 0.5, side)
			# deck, edge stripe and the face down to the track
			quad(m, [pa + la * (e0 + 0.45) + top, pb + lb * (e0 + 0.45) + top, pb + lb * e1 + top, pa + la * e1 + top], Vector3.UP,
				Color(0.78, 0.74, 0.68), "paving", [Vector2(0, s / 2.0), Vector2(0, sb / 2.0), Vector2(3, sb / 2.0), Vector2(3, s / 2.0)])
			quad(m, [pa + la * e0 + top, pb + lb * e0 + top, pb + lb * (e0 + 0.45) + top, pa + la * (e0 + 0.45) + top], Vector3.UP,
				BOARD_YELLOW * 0.95, "white", [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
			quad(m, [pa + la * e0 + top, pb + lb * e0 + top, pb + lb * e0, pa + la * e0], -la,
				STONE, "stone", [Vector2(s / 2.0, 0), Vector2(sb / 2.0, 0), Vector2(sb / 2.0, PLAT_Y / 2.0), Vector2(s / 2.0, PLAT_Y / 2.0)])
			quad(m, [pa + la * e1 + top, pb + lb * e1 + top, pb + lb * e1, pa + la * e1], la,
				STONE, "stone", [Vector2(s / 2.0, 0), Vector2(sb / 2.0, 0), Vector2(sb / 2.0, PLAT_Y / 2.0), Vector2(s / 2.0, PLAT_Y / 2.0)])
			var pm := (pa + pb) * 0.5 + (la + lb) * 0.5 * (e0 + e1) * 0.5
			_solid(Transform3D(Basis.looking_at(pb - pa, Vector3.UP), pm + Vector3(0, PLAT_Y * 0.5, 0)),
				# as long as its outer edge, or there is a hole at every bend
				Vector3(e1 - e0, PLAT_Y, maxf(sb - s, (pb + lb * e1).distance_to(pa + la * e1)) + 0.3))
			if absf(platform_edge(l, st, sb + 0.1, side) - e1) > 0.1 or absf(platform_edge(l, st, s - 0.1, side) - e1) > 0.1:
				m.tile("stone", Vector2(2, 2))       # the end faces of a step in the edge
				m.box(pm + Vector3(0, PLAT_Y * 0.5 - 0.02, 0), Vector3(e1 - e0 - 0.04, PLAT_Y - 0.04, sb - s), STONE, Basis.looking_at(pb - pa, Vector3.UP), false, false)
				m.tile()
			s = sb
		_station_side(l, st, side, s0, s1)
	_station_name(l, st, cp)


func _station_side(l: TransitNet.Line, st: Dictionary, side: float, s0: float, s1: float) -> void:
	var e0 := TransitNet.PLATFORM_EDGE
	var cs := float(st.s)
	var m := _mb(l.point(cs))
	# canopy: green columns down the middle of the platform, sloped sheet roof
	var s := cs - 70.0
	while s <= cs + 70.0:
		var fr := line_frame(l, s)
		var ea := platform_edge(l, st, s, side)
		var eb := platform_edge(l, st, minf(s + 9.0, cs + 75.0), side)
		var p: Vector3 = fr[0] + fr[2] * side * ((e0 + ea) * 0.5 + 0.13 * (ea - e0))
		var bas := Basis.looking_at(fr[1], Vector3.UP)
		m.tile("metal", Vector2(1, 1))
		m.box(p + Vector3(0, PLAT_Y + 1.9, 0), Vector3(0.22, 3.8, 0.22), STATION_GREEN, bas, false, true)
		m.box(p + Vector3(0, PLAT_Y + 0.05, 0), Vector3(0.4, 0.1, 0.4), STATION_GREEN * 0.8, bas, false, true)
		m.tile()
		_solid(Transform3D(bas, p + Vector3(0, PLAT_Y + 1.9, 0)), Vector3(0.24, 3.8, 0.24))
		var nfr := line_frame(l, minf(s + 9.0, cs + 75.0))
		var q0: Vector3 = fr[0]
		var q1: Vector3 = nfr[0]
		var l0: Vector3 = fr[2] * side
		var l1: Vector3 = nfr[2] * side
		var y_in := PLAT_Y + 4.1
		var y_out := PLAT_Y + 3.7
		var roof := [q0 + l0 * (e0 - 0.3) + Vector3(0, y_in, 0), q1 + l1 * (e0 - 0.3) + Vector3(0, y_in, 0),
			q1 + l1 * (eb + 0.4) + Vector3(0, y_out, 0), q0 + l0 * (ea + 0.4) + Vector3(0, y_out, 0)]
		quad(m, roof, Vector3.UP, Color(0.62, 0.62, 0.60), "metal", [Vector2(0, s / 1.0), Vector2(0, (s + 9.0) / 1.0), Vector2(6, (s + 9.0) / 1.0), Vector2(6, s / 1.0)])
		quad(m, [roof[0] - Vector3(0, 0.02, 0), roof[1] - Vector3(0, 0.02, 0), roof[2] - Vector3(0, 0.02, 0), roof[3] - Vector3(0, 0.02, 0)],
			Vector3.DOWN, Color(0.40, 0.40, 0.38), "metal", [Vector2(0, 0), Vector2(0, 9), Vector2(6, 9), Vector2(6, 0)])
		m.box((roof[0] + roof[1]) * 0.5 - Vector3(0, 0.15, 0), Vector3(0.1, 0.3, 9.0), STATION_GREEN, bas, false, false)  # fascia
		s += 9.0
	# benches, water cooler, dustbins, tea stall
	var k := 0
	s = cs - 60.0
	while s <= cs + 60.0:
		var fr := line_frame(l, s)
		var bas := Basis.looking_at(fr[1], Vector3.UP)
		var p: Vector3 = fr[0] + fr[2] * side * (platform_edge(l, st, s, side) - 1.0) + Vector3(0, PLAT_Y, 0)
		if platform_edge(l, st, s, side) - e0 < 3.5:
			k += 1                       # too narrow to sit: keep it clear
			s += 15.0
			continue
		if k % 3 == 1:
			m.tile("metal", Vector2(1, 1))
			m.box(p + Vector3(0, 0.6, 0), Vector3(0.7, 1.2, 0.6), Color(0.55, 0.6, 0.62), bas, false, true)
			m.tile()
		else:
			m.box(p + Vector3(0, 0.45, 0), Vector3(0.45, 0.06, 2.4), Color(0.30, 0.34, 0.40), bas, false, true)
			m.box(p + Vector3(0, 0.75, 0) + fr[2] * side * 0.2, Vector3(0.06, 0.5, 2.4), Color(0.30, 0.34, 0.40), bas, false, true)
			for dz: float in [-1.0, 1.0]:
				m.box(p + Vector3(0, 0.22, 0) + fr[1] * dz, Vector3(0.4, 0.44, 0.06), Color(0.2, 0.2, 0.22), bas, false, true)
		k += 1
		s += 15.0
	for ds: float in [35.0, 50.0, 25.0, -30.0, -50.0]:
		var e1 := platform_edge(l, st, cs + ds * side, side)
		if e1 - e0 > 5.0:
			_tea_stall(m, l, cs + ds * side, side, e1)
			break
	# back fence with the entrance gap and its stairs, in the middle if they fit
	var steps := stairs(l, st, side)
	var ss := steps.x
	s = s0
	while s < s1 - 0.01:
		var sb := minf(s + PIECE, s1)
		var e1 := platform_edge(l, st, (s + sb) * 0.5, side)
		if absf((s + sb) * 0.5 - ss) > 2.0 or steps.y == 0.0:
			var a := line_frame(l, s)
			var b := line_frame(l, sb)
			var pa: Vector3 = a[0] + a[2] * side * (e1 - 0.1) + Vector3(0, PLAT_Y, 0)
			var pb: Vector3 = b[0] + b[2] * side * (e1 - 0.1) + Vector3(0, PLAT_Y, 0)
			var bas := Basis.looking_at(pb - pa, Vector3.UP)
			m.box((pa + pb) * 0.5 + Vector3(0, 1.0, 0), Vector3(0.06, 0.06, pa.distance_to(pb)), STATION_GREEN, bas, false, false)
			m.box((pa + pb) * 0.5 + Vector3(0, 0.5, 0), Vector3(0.05, 0.05, pa.distance_to(pb)), STATION_GREEN, bas, false, false)
			m.box(pa + Vector3(0, 0.5, 0), Vector3(0.08, 1.0, 0.08), STATION_GREEN, bas, false, true)
			_solid(Transform3D(bas, (pa + pb) * 0.5 + Vector3(0, 0.6, 0)), Vector3(0.12, 1.2, pa.distance_to(pb)))
		s = sb
	# entrance stairs from the street up to the platform, and the booking office
	var fr0 := line_frame(l, ss)
	var e1 := platform_edge(l, st, ss, side)
	var out: Vector3 = fr0[2] * side
	var top_p: Vector3 = fr0[0] + out * e1
	var stair_len := steps.y
	if stair_len > 0.0:
		var bas_s := Basis.looking_at(out, Vector3.UP)
		var n_steps := 8
		for i in n_steps:
			var t := (i + 0.5) / n_steps
			var y := PLAT_Y * (1.0 - t)
			var p := top_p + out * stair_len * t
			m.tile("stone", Vector2(1, 1))
			m.box(p + Vector3(0, y * 0.5, 0), Vector3(6.0, y, stair_len / n_steps + 0.02), STONE * (1.0 - 0.03 * (i % 2)), bas_s, false, true)
		m.tile()
		var ramp_c := top_p + out * stair_len * 0.5 + Vector3(0, PLAT_Y * 0.5 - 0.25, 0)
		var ang := atan2(PLAT_Y, stair_len)
		_solid(Transform3D(bas_s * Basis(Vector3.RIGHT, -ang), ramp_c), Vector3(6.0, 0.3, sqrt(stair_len * stair_len + PLAT_Y * PLAT_Y)))
	for ds: float in [9.0, -9.0, 16.0, -16.0, 24.0, -24.0]:
		var fr1 := line_frame(l, ss + ds)
		var eo := minf(platform_edge(l, st, ss + ds - 2.5, side), platform_edge(l, st, ss + ds + 2.5, side))
		if eo - e0 > 5.0 and absf(ss + ds - cs) < 80.0:
			_booking_office(m, fr1, fr1[2] * side, eo)
			break
	# ramps down at both platform ends (staff and the brave)
	for end: float in [-1.0, 1.0]:
		var se := cs + end * TransitNet.PLATFORM_LEN * 0.5
		var a := line_frame(l, se)
		var bdir: Vector3 = a[1] * end
		var w := platform_edge(l, st, se - end, side) - e0
		var foot := line_frame(l, se + end * 9.0)
		while w > 0.0:
			var far: Vector3 = foot[0] + foot[2] * side * (e0 + w)
			if not _map.on_other_road(far.x, far.z, -1):
				break
			w -= 0.5
		if w < 2.0:
			continue                  # it would come down in a road
		var rp: Vector3 = a[0] + a[2] * side * (e0 + w * 0.5)
		var bas_r := Basis.looking_at(bdir, Vector3.UP)
		var rl := 9.0
		var ra := atan2(PLAT_Y, rl)
		var c := rp + bdir * rl * 0.5 + Vector3(0, PLAT_Y * 0.5 - 0.12, 0)
		m.tile("stone", Vector2(1, 1))
		m.box(c, Vector3(w - 0.4, 0.24, sqrt(rl * rl + PLAT_Y * PLAT_Y)), STONE, bas_r * Basis(Vector3.RIGHT, -ra), false, true)
		m.tile()
		_solid(Transform3D(bas_r * Basis(Vector3.RIGHT, -ra), c), Vector3(w - 0.4, 0.24, sqrt(rl * rl + PLAT_Y * PLAT_Y)))
	# name boards (Marathi / Hindi script on top, English below), one per 50 m
	for ds: float in [-60.0, -10.0, 40.0]:
		var fr := line_frame(l, cs + ds * side)
		var p: Vector3 = fr[0] + fr[2] * side * (platform_edge(l, st, cs + ds * side, side) - 0.6) + Vector3(0, PLAT_Y, 0)
		var bas := Basis.looking_at(-fr[2] * side, Vector3.UP)
		m.box(p + Vector3(0, 1.3, 0) + fr[1] * 1.3, Vector3(0.1, 2.6, 0.1), Color(0.2, 0.2, 0.2), bas, false, true)
		m.box(p + Vector3(0, 1.3, 0) - fr[1] * 1.3, Vector3(0.1, 2.6, 0.1), Color(0.2, 0.2, 0.2), bas, false, true)
		m.box(p + Vector3(0, 2.6, 0), Vector3(3.2, 1.0, 0.08), BOARD_YELLOW, bas, false, false)
		var lab := _label("%s\n%s" % [st.name_hi, String(st.name).to_upper()], 26, Color(0.05, 0.05, 0.05))
		_cell(p).node.add_child(lab)
		lab.global_transform = Transform3D(bas, p + Vector3(0, 2.6, 0) - fr[2] * side * 0.05)
	# next-train indicator hanging from the canopy
	var ifr := line_frame(l, cs + 18.0 * side)
	var ip: Vector3 = ifr[0] + ifr[2] * side * (e0 + 1.6) + Vector3(0, PLAT_Y + 3.0, 0)
	var ibas := Basis.looking_at(ifr[1], Vector3.UP)
	m.box(ip, Vector3(0.12, 0.6, 2.6), Color(0.08, 0.08, 0.08), ibas, false, false)
	m.box(ip + Vector3(0, 0.55, 0), Vector3(0.04, 0.5, 0.04), Color(0.2, 0.2, 0.2), ibas, false, false)
	for face: float in [-1.0, 1.0]:
		var ilab := _label("", 18, Color(1.0, 0.55, 0.12))
		ilab.modulate = Color(1.0, 0.6, 0.15)
		_cell(ip).node.add_child(ilab)
		ilab.global_transform = Transform3D(Basis.looking_at(ifr[1] * face, Vector3.UP), ip + ifr[1] * face * 0.07)
		boards.append({"line": l.id, "station": st.id, "side": int(side), "label": ilab})


func _booking_office(m: MeshBuilder, fr: Array, out: Vector3, e1: float) -> void:
	var office: Vector3 = fr[0] + out * (e1 - 2.2) + Vector3(0, PLAT_Y, 0)
	var bas_o := Basis.looking_at(fr[1], Vector3.UP)
	m.tile("plaster", Vector2(3, 3))
	m.box(office + Vector3(0, 1.4, 0), Vector3(3.6, 2.8, 5.0), STATION_CREAM, bas_o, true, true)
	m.tile()
	m.box(office + Vector3(0, 2.95, 0), Vector3(3.9, 0.3, 5.3), STATION_GREEN, bas_o, false, true)
	m.box(office + Vector3(0, 1.3, 0) - out * 1.81, Vector3(0.04, 0.6, 1.2), Color(0.15, 0.14, 0.13), bas_o, false, false)  # ticket window
	_solid(Transform3D(bas_o, office + Vector3(0, 1.4, 0)), Vector3(3.6, 2.8, 5.0))


func _tea_stall(m: MeshBuilder, l: TransitNet.Line, s: float, side: float, e1: float) -> void:
	var fr := line_frame(l, s)
	var p: Vector3 = fr[0] + fr[2] * side * (e1 - 1.4) + Vector3(0, PLAT_Y, 0)
	var bas := Basis.looking_at(fr[1], Vector3.UP)
	m.tile("plaster", Vector2(2, 2))
	m.box(p + Vector3(0, 0.55, 0), Vector3(1.8, 1.1, 2.6), Color(0.85, 0.55, 0.25), bas, true, true)
	m.tile("tarp", Vector2(2, 2))
	m.box(p + Vector3(0, 2.3, 0), Vector3(2.2, 0.08, 3.0), Color(0.25, 0.45, 0.70), bas, false, false)
	m.tile()
	for dz: float in [-1.3, 1.3]:
		m.box(p + Vector3(0, 1.7, 0) + fr[1] * dz, Vector3(0.06, 1.2, 0.06), Color(0.3, 0.3, 0.3), bas, false, true)
	for i in 5:
		m.box(p + Vector3(0, 1.16, 0) + fr[1] * (-0.9 + i * 0.45), Vector3(0.22, 0.12, 0.22),
			[Color(0.95, 0.75, 0.2), Color(0.85, 0.2, 0.2), Color(0.3, 0.6, 0.3)][i % 3], bas, false, true)
	_solid(Transform3D(bas, p + Vector3(0, 0.55, 0)), Vector3(1.8, 1.1, 2.6))


func _station_name(_l: TransitNet.Line, _st: Dictionary, _p: Vector3) -> void:
	pass


func _label(text: String, size: int, col: Color) -> Label3D:
	var lab := Label3D.new()
	lab.text = text
	lab.font = _font
	lab.font_size = size
	lab.pixel_size = 0.01
	lab.modulate = col
	lab.outline_size = 0
	lab.double_sided = false
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.visibility_range_end = LABEL_RANGE
	lab.shaded = true
	return lab


# ------------------------------------------------------------------ bus stops

func _build_stop(i: int) -> void:
	var st: Dictionary = net.stops[i]
	var p: Vector3 = st.pos
	var face: Vector3 = st.face
	var bas := Basis(Vector3.UP.cross(face).normalized(), Vector3.UP, face)
	var node := Node3D.new()
	node.name = "Stop_%d" % i
	_cell(p).node.add_child(node)
	node.global_transform = Transform3D(bas, p - face * 0.3)
	var mi := MeshInstance3D.new()
	mi.mesh = TransitMeshes.shelter(i)
	mi.visibility_range_end = 260.0
	node.add_child(mi)
	var lab := _label("%s  ·  %s" % [st.name, st.name_hi], 18, Color(0.98, 0.95, 0.88))
	lab.position = Vector3(0, 2.55, 0.80)
	node.add_child(lab)
	var nums := _label("SBT\n" + "  ".join(PackedStringArray(st.routes)), 20, Color(0.1, 0.1, 0.1))
	nums.position = Vector3(2.7, 2.2, 0.75)
	nums.rotation = Vector3(0, PI * 0.5, 0)
	nums.double_sided = true
	node.add_child(nums)
	for x: float in [-2.0, 2.0]:
		_solid(Transform3D(bas, p - face * 0.3 + bas * Vector3(x, 1.3, -0.55)), Vector3(0.1, 2.6, 0.1))
		Footways.note(["post", p - face * 0.3 + bas * Vector3(x, 0, -0.55)])
