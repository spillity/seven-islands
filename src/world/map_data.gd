class_name MapData
extends RefCounted
## The real-street map of South Bombay, compressed to half scale, built by
## tools/osm/build_map.py from OpenStreetMap (ODbL, see data/osm/LICENSE.txt).
##
## Holds the road graph (nodes, edges as polylines), the ground class raster,
## the rail lines, station and place anchors, the street-front building list
## and the story district bands. One shared instance: MapData.get_map().
## World space: x east, z south, y up, metres; origin at the map's NW corner.

const MAP_JSON := "res://data/map/map.json"
const GROUND_BIN := "res://data/map/ground.bin"

enum G { SEA, LAND, SAND, GRASS, RAIL, WATER, PITCH, ROAD, WALK, PROM }

const HASH := 32.0               ## spatial hash cell for road queries
const CELL := 200.0              ## streaming cell size (CityLayout.BLOCK)
const KERB_H := 0.15
const FOOT := 2.6                ## footpath width each side

static var _shared: MapData

var size := Vector2.ZERO
var res := 2.0
var gw := 0
var gh := 0
var ground := PackedByteArray()

var node_pos := PackedVector2Array()
var node_out: Array = []          ## node -> Array[Vector2i(edge, dir)]: dir 1 a->b, -1 b->a
var node_edges: Array = []        ## node -> Array[int] every edge touching it
var e_a := PackedInt32Array()
var e_b := PackedInt32Array()
var e_w := PackedFloat32Array()
var e_lanes := PackedInt32Array()
var e_way := PackedInt32Array()   ## lanes in one travel direction (see lanes_way)
var e_street := PackedInt32Array()  ## number shared by all edges of one street, -1 unnamed
var e_oneway: Array[bool] = []
var e_rank := PackedInt32Array()
var e_cls: Array[String] = []
var e_pts: Array[PackedVector2Array] = []
var e_cum: Array[PackedFloat32Array] = []
var e_len := PackedFloat32Array()
var _hash := {}                   ## Vector2i -> Array[Vector2i(edge, seg)]

var _rail_hash := {}              ## Vector2i -> {Vector2i(line, seg): true}
var _side_ok := {}                ## walk_side_ok answers, edge * 2 + side

var rail: Array[PackedVector2Array] = []
var stations: Array = []          ## [{real, pos: Vector2}]
var anchors := {}                 ## id -> Vector2
var districts: Array = []         ## [{id, month, z0, z1}] north to south
var buildings: Array = []         ## raw rows from map.json
var _cell_buildings := {}         ## Vector2i -> PackedInt32Array
var areas := {}                   ## {res, w, h, ids, rows}: which area each square is in


const RANK := {"trunk": 0, "primary": 0, "secondary": 1, "tertiary": 2, "trunk_link": 1,
	"primary_link": 1, "secondary_link": 2, "tertiary_link": 3, "unclassified": 3,
	"residential": 3, "living_street": 4}


static func get_map() -> MapData:
	if _shared == null:
		_shared = MapData.new()
		_shared._load()
	return _shared


func _load() -> void:
	var txt := FileAccess.get_file_as_string(MAP_JSON)
	var d: Dictionary = JSON.parse_string(txt)
	var meta: Dictionary = d.meta
	size = Vector2(meta.size[0], meta.size[1])
	res = meta.ground_res
	districts = meta.districts
	_load_ground()
	for n in d.nodes:
		node_pos.append(Vector2(n[0], n[1]))
		node_out.append([])
		node_edges.append([])
	for i in d.edges.size():
		var e: Dictionary = d.edges[i]
		e_a.append(int(e.a))
		e_b.append(int(e.b))
		e_w.append(float(e.w))
		e_lanes.append(int(e.lanes))
		e_oneway.append(bool(e.oneway))
		e_way.append(int(e.get("lanes_way", int(e.lanes) * (2 if e.oneway else 1))))
		e_street.append(int(e.get("st", -1)))
		e_cls.append(e.cls)
		e_rank.append(RANK.get(e.cls, 3))
		var pts := PackedVector2Array()
		for p in e.pts:
			pts.append(Vector2(p[0], p[1]))
		var cum := PackedFloat32Array([0.0])
		for k in range(1, pts.size()):
			cum.append(cum[k - 1] + pts[k - 1].distance_to(pts[k]))
		e_pts.append(pts)
		e_cum.append(cum)
		e_len.append(cum[cum.size() - 1])
		node_out[e_a[i]].append(Vector2i(i, 1))
		if not e_oneway[i]:
			node_out[e_b[i]].append(Vector2i(i, -1))
		node_edges[e_a[i]].append(i)
		node_edges[e_b[i]].append(i)
		for k in pts.size() - 1:
			_hash_segment(i, k, pts[k], pts[k + 1], e_w[i] * 0.5 + FOOT)
	for r in d.rail:
		var pts := PackedVector2Array()
		for p in r:
			pts.append(Vector2(p[0], p[1]))
		rail.append(pts)
	for s in d.stations:
		stations.append({"real": s.real, "pos": Vector2(s.pos[0], s.pos[1])})
	for k in d.anchors:
		anchors[k] = Vector2(d.anchors[k][0], d.anchors[k][1])
	areas = d.areas
	buildings = d.buildings
	for i in buildings.size():
		var c := Vector2i(int(buildings[i][0] / CELL), int(buildings[i][1] / CELL))
		if not _cell_buildings.has(c):
			_cell_buildings[c] = PackedInt32Array()
		_cell_buildings[c].append(i)


func _load_ground() -> void:
	var f := FileAccess.open(GROUND_BIN, FileAccess.READ)
	gw = f.get_32()
	gh = f.get_32()
	var packed := f.get_buffer(f.get_length() - 8)
	ground = packed.decompress(gw * gh, FileAccess.COMPRESSION_GZIP)


func _hash_segment(e: int, k: int, a: Vector2, b: Vector2, pad: float) -> void:
	var lo := Vector2i(floori((minf(a.x, b.x) - pad) / HASH), floori((minf(a.y, b.y) - pad) / HASH))
	var hi := Vector2i(floori((maxf(a.x, b.x) + pad) / HASH), floori((maxf(a.y, b.y) + pad) / HASH))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var c := Vector2i(x, z)
			if not _hash.has(c):
				_hash[c] = []
			_hash[c].append(Vector2i(e, k))


# ------------------------------------------------------------------ ground

func ground_at(x: float, z: float) -> int:
	var gx := int(x / res)
	var gz := int(z / res)
	if gx < 0 or gz < 0 or gx >= gw or gz >= gh:
		return G.SEA
	return ground[gz * gw + gx]


func is_land_at(p: Vector3) -> bool:
	var g := ground_at(p.x, p.z)
	return g != G.SEA and g != G.WATER


func in_map(p: Vector3, margin := 0.0) -> bool:
	return p.x >= margin and p.z >= margin and p.x <= size.x - margin and p.z <= size.y - margin


# ------------------------------------------------------------------ roads

func edge_count() -> int:
	return e_a.size()


func edge_length(e: int) -> float:
	return e_len[e]


## Point and unit direction (a->b) at distance s along edge e.
func edge_frame(e: int, s: float) -> Array:
	var pts := e_pts[e]
	var cum := e_cum[e]
	s = clampf(s, 0.0, e_len[e])
	var k := cum.bsearch(s) - 1
	k = clampi(k, 0, pts.size() - 2)
	var seg := pts[k + 1] - pts[k]
	var L := maxf(seg.length(), 0.0001)
	var t := (s - cum[k]) / L
	return [pts[k].lerp(pts[k + 1], clampf(t, 0.0, 1.0)), seg / L]


func edge_point(e: int, s: float) -> Vector3:
	var p: Vector2 = edge_frame(e, s)[0]
	return Vector3(p.x, 0.0, p.y)


## Lane centre at distance s along e travelling in dir (+1 a->b, -1 b->a).
## India keeps left: lanes sit left of the travel direction. Lane 0 is the
## kerb-side lane, the last lane is next to the centre line.
func lane_point(e: int, dir: int, lane: int, s: float) -> Vector3:
	var fr := edge_frame(e, s)
	var p: Vector2 = fr[0]
	var f: Vector2 = fr[1] * float(dir)
	var left := Vector2(f.y, -f.x)
	var half := e_w[e] * 0.5
	var lanes := e_way[e]
	var lw := (e_w[e] if e_oneway[e] else half) / float(lanes)
	var off := half - lw * (mini(lane, lanes - 1) + 0.5)
	var q := p + left * off
	return Vector3(q.x, 0.0, q.y)


## Nearest road centre-line point within max_r: {e, s, pos: Vector3, dir: Vector3, dist}.
## Empty when nothing is that close.
func nearest_road(p: Vector3, max_r := 60.0) -> Dictionary:
	var q := Vector2(p.x, p.z)
	var best := {}
	var best_d := max_r
	var r := int(ceilf(max_r / HASH))
	var c0 := Vector2i(floori(q.x / HASH), floori(q.y / HASH))
	var seen := {}
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var list: Array = _hash.get(c0 + Vector2i(dx, dz), [])
			for es: Vector2i in list:
				if seen.has(es):
					continue
				seen[es] = true
				var pts := e_pts[es.x]
				var a := pts[es.y]
				var b := pts[es.y + 1]
				var ab := b - a
				var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var c := a + ab * t
				var d := q.distance_to(c)
				if d < best_d:
					best_d = d
					var dir := ab.normalized()
					best = {"e": es.x, "s": e_cum[es.x][es.y] + ab.length() * t, "pos": Vector3(c.x, 0, c.y),
						"dir": Vector3(dir.x, 0, dir.y), "dist": d}
	return best


## Road edges with a segment touching the rect (for the cell builder).
func edges_in_rect(r: Rect2) -> Array[int]:
	var out: Array[int] = []
	var seen := {}
	var lo := Vector2i(floori(r.position.x / HASH), floori(r.position.y / HASH))
	var hi := Vector2i(floori(r.end.x / HASH), floori(r.end.y / HASH))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for es: Vector2i in _hash.get(Vector2i(x, z), []):
				if not seen.has(es.x):
					seen[es.x] = true
					out.append(es.x)
	return out


## Half-width a junction needs at node n: the widest road meeting there.
func node_radius(n: int) -> float:
	var r := 0.0
	for e: int in node_edges[n]:
		r = maxf(r, e_w[e] * 0.5)
	return r


func node_degree(n: int) -> int:
	return node_edges[n].size()


# ------------------------------------------------------------------ places

func anchor(id: String) -> Vector3:
	var a: Vector2 = anchors.get(id, size * 0.5)
	return Vector3(a.x, 0.0, a.y)


## Anchor moved onto the nearest footpath (off the carriageway).
func anchor_on_street(id: String) -> Vector3:
	var p := anchor(id)
	var r := nearest_road(p, 120.0)
	if r.is_empty():
		return p
	var side: Vector3 = (p - r.pos)
	side.y = 0.0
	if side.length() < 0.5:
		side = Vector3(-r.dir.z, 0, r.dir.x)
	var off: float = e_w[r.e] * 0.5 + FOOT * 0.5
	return r.pos + side.normalized() * off + Vector3(0, KERB_H, 0)


func buildings_in_cell(c: Vector2i) -> PackedInt32Array:
	return _cell_buildings.get(c, PackedInt32Array())


const PLOT := 12.5                ## m, squares of the lookup below
const PLOT_PAD := 1.7
var _plots := {}                  ## square -> buildings standing within PLOT_PAD of it


func _buildings_at(p: Vector3) -> PackedInt32Array:
	var k := Vector2i(floori(p.x / PLOT), floori(p.z / PLOT))
	if not _plots.has(k):
		var out := PackedInt32Array()
		var mid := (Vector2(k) + Vector2(0.5, 0.5)) * PLOT
		var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		var reach := PLOT * 0.7072 + PLOT_PAD
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for i in buildings_in_cell(c + Vector2i(dx, dz)):
					var b: Array = buildings[i]
					var q := Vector2(mid.x - b[0], mid.y - b[1]).rotated(b[2])
					if absf(q.x) < b[3] * 0.5 + reach and q.y < reach and q.y > -b[4] - reach:
						out.append(i)
		_plots[k] = out
	return _plots[k]


## Is a generated building (grown by `pad`, up to PLOT_PAD) standing at p?
func in_building(p: Vector3, pad := 0.4) -> bool:
	for i in _buildings_at(p):
		var b: Array = buildings[i]
		# front centre, yaw (+Z faces the street), width, depth
		var q := Vector2(p.x - b[0], p.z - b[1]).rotated(b[2])
		if absf(q.x) < b[3] * 0.5 + pad and q.y < pad and q.y > -b[4] - pad:
			return true
	return false


## Garden walls that reach within `r` of p, for in_yard: [building row, ..].
func yards_near(p: Vector3, r := YARD_R) -> Array:
	var out := []
	for b: Array in _yards_at(p, r):
		var q := Vector2(p.x - b[0], p.z - b[1]).rotated(b[2])
		if absf(q.x) < b[3] * 0.5 + r and q.y > -r and q.y < b[8] + r:
			out.append(b)
	return out


const YARD_R := 6.0
var _yard_plots := {}             ## PLOT square -> building rows whose yard comes within YARD_R of it


## The rows worth a closer look for yards_near: going through every house of
## nine cells each time cost a tenth of a millisecond.
func _yards_at(p: Vector3, r: float) -> Array:
	var k := Vector2i(floori(p.x / PLOT), floori(p.z / PLOT))
	if r <= YARD_R and _yard_plots.has(k):
		return _yard_plots[k]
	var out := []
	var mid := (Vector2(k) + Vector2(0.5, 0.5)) * PLOT
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var reach := PLOT * 0.7072 + maxf(r, YARD_R)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i in buildings_in_cell(c + Vector2i(dx, dz)):
				var b: Array = buildings[i]
				if float(b[8]) < 1.2:
					continue
				var q := Vector2(mid.x - b[0], mid.y - b[1]).rotated(b[2])
				if absf(q.x) < b[3] * 0.5 + reach and q.y > -reach and q.y < b[8] + reach:
					out.append(b)
	if r <= YARD_R:
		_yard_plots[k] = out
	return out


## Is p in one of these front yards, or within `pad` of its wall?
static func in_yard(yards: Array, p: Vector3, pad := 0.3) -> bool:
	for b: Array in yards:
		var q := Vector2(p.x - b[0], p.z - b[1]).rotated(b[2])
		if absf(q.x) < b[3] * 0.5 + pad and q.y > 0.0 and q.y < b[8] + pad:
			return true
	return false


## p, or the footpath in front of the garden wall when p is in a front yard.
func out_of_yard(p: Vector3) -> Vector3:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i in buildings_in_cell(c + Vector2i(dx, dz)):
				var b: Array = buildings[i]
				var q := Vector2(p.x - b[0], p.z - b[1]).rotated(b[2])
				if float(b[8]) >= 1.2 and absf(q.x) < b[3] * 0.5 + 0.3 and q.y > 0.0 and q.y < b[8] + 1.2:
					var to := Vector2(q.x, b[8] + 1.2).rotated(-b[2])
					return Vector3(b[0] + to.x, p.y, b[1] + to.y)
	return p


func cells() -> Vector2i:
	return Vector2i(ceili(size.x / CELL), ceili(size.y / CELL))


## Story district at a position, from the latitude bands.
func district_at(p: Vector3) -> Dictionary:
	for d in districts:
		if p.z >= d.z0 and p.z < d.z1:
			return d
	return districts[0] if p.z < districts[0].z0 else districts[districts.size() - 1]


## Id of the area (areas.json) at a world point.
func area_id(x: float, z: float) -> String:
	var gx := clampi(int(x / areas.res), 0, int(areas.w) - 1)
	var gz := clampi(int(z / areas.res), 0, int(areas.h) - 1)
	return areas.ids[areas.rows[gz].unicode_at(gx) - 65]


func district_open(p: Vector3, month: int) -> bool:
	return int(district_at(p).month) <= month or month >= 12


## How much of a cell is land, 0..1, sampled every 10 m.
func cell_land(c: Vector2i) -> float:
	var n := 0
	var land := 0
	for i in 20:
		for j in 20:
			n += 1
			if is_land_at(Vector3(c.x * CELL + 5 + i * 10, 0, c.y * CELL + 5 + j * 10)):
				land += 1
	return float(land) / n


# ------------------------------------------------------------------ footpaths

## Walker point on the footpath of edge e: side +1 is left of a->b, lat is
## extra offset across the path (-1..1 m). Height follows the kerb: walkers
## step down where the footpath stops short of a junction.
func walk_pos(e: int, side: float, s: float, lat: float) -> Vector3:
	var fr := edge_frame(e, s)
	var p: Vector2 = fr[0]
	var f: Vector2 = fr[1]
	var left := Vector2(f.y, -f.x)
	var q := p + left * side * (e_w[e] * 0.5 + FOOT * 0.5 + lat)
	var L := e_len[e]
	var ta := node_radius(e_a[e]) + FOOT + 0.6 if node_degree(e_a[e]) > 1 else 0.0
	var tb := node_radius(e_b[e]) + FOOT + 0.6 if node_degree(e_b[e]) > 1 else 0.0
	var y := KERB_H if s >= ta and s <= L - tb else ROAD_Y_WALK
	return Vector3(q.x, y, q.y)


const ROAD_Y_WALK := 0.03


## True when the footpath on that side of e is on land (not over the sea).
## Nor on another carriageway: dual roads run close together, and the kerb
## between them has no room for people.
func walk_side_ok(e: int, side: float) -> bool:
	var key := e * 2 + (1 if side > 0.0 else 0)
	if not _side_ok.has(key):
		# look along the whole path between the junctions, not only its middle
		var ta := node_radius(e_a[e]) + FOOT + 0.6
		var tb := e_len[e] - node_radius(e_b[e]) - FOOT - 0.6
		var n := maxi(1, int((tb - ta) / 6.0))
		var bad := 0
		for k in n:
			var p := walk_pos(e, side, lerpf(ta, tb, (k + 0.5) / n) if tb > ta else e_len[e] * 0.5, 0.0)
			if not is_land_at(p) or on_other_road(p.x, p.z, e):
				bad += 1
		_side_ok[key] = bad * 8 <= n
	return _side_ok[key]


## Is this point on the carriageway of any road but `e`?
func on_other_road(x: float, z: float, e: int, margin := 0.0) -> bool:
	var q := Vector2(x, z)
	for es: Vector2i in _hash.get(Vector2i(floori(x / HASH), floori(z / HASH)), []):
		if es.x == e:
			continue
		var pts: PackedVector2Array = e_pts[es.x]
		var c := Geometry2D.get_closest_point_to_segment(q, pts[es.y], pts[es.y + 1])
		if c.distance_to(q) < e_w[es.x] * 0.5 + margin:
			return true
	return false


## Is there room for something `r` metres across at this point: on land and
## clear of every carriageway?
func off_road(p: Vector3, r := 0.5) -> bool:
	return is_land_at(p) and not on_other_road(p.x, p.z, -1, r)


## Within r metres of a railway track's centre line?
func near_rail(p: Vector3, r := 5.0) -> bool:
	var q := Vector2(p.x, p.z)
	if _rail_hash.is_empty():
		for i in rail.size():
			for k in rail[i].size() - 1:
				var a := rail[i][k]
				var b := rail[i][k + 1]
				var n := maxi(1, ceili(a.distance_to(b) / HASH))
				for j in n + 1:
					var m := a.lerp(b, float(j) / n)
					var c := Vector2i(floori(m.x / HASH), floori(m.y / HASH))
					for dx in range(-1, 2):
						for dz in range(-1, 2):
							var h := c + Vector2i(dx, dz)
							if not _rail_hash.has(h):
								_rail_hash[h] = {}
							_rail_hash[h][Vector2i(i, k)] = true
	for ik: Vector2i in _rail_hash.get(Vector2i(floori(q.x / HASH), floori(q.y / HASH)), {}):
		var c := Geometry2D.get_closest_point_to_segment(q, rail[ik.x][ik.y], rail[ik.x][ik.y + 1])
		if c.distance_to(q) < r:
			return true
	return false


## Next edge for a walker reaching `node` from edge `from_e`: any other edge
## there, picked at random; a dead end turns back. Returns Vector2i(edge, dir)
## where dir +1 walks a->b.
func next_walk(node: int, from_e: int, rng: RandomNumberGenerator) -> Vector2i:
	var opts: Array = node_edges[node].filter(func(x): return x != from_e and e_rank[x] <= 4)
	var e: int = from_e if opts.is_empty() else opts[rng.randi() % opts.size()]
	var dir := 1 if e_a[e] == node else -1
	return Vector2i(e, dir)


## Random walkable edge with a land footpath near p, within r: [e, side] or [].
func random_walk_edge(p: Vector3, r: float, rng: RandomNumberGenerator, month := 12) -> Array:
	var edges := edges_in_rect(Rect2(p.x - r, p.z - r, r * 2.0, r * 2.0))
	if edges.is_empty():
		return []
	for attempt in 16:
		var e: int = edges[rng.randi() % edges.size()]
		if e_rank[e] > 4:
			continue
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		if not walk_side_ok(e, side):
			side = -side
			if not walk_side_ok(e, side):
				continue
		var mid := edge_point(e, e_len[e] * 0.5)
		if not district_open(mid, month):
			continue
		return [e, side]
	return []


## Point at s on edge e and the side vector (-dir.y, dir.x) there, mitred at
## polyline vertices so strips built from consecutive stations share their
## edges: no wedge gaps on the outside of a bend, no overlap inside.
## Returns [Vector2 point, Vector2 side (length >= 1 at bends)].
func edge_miter(e: int, s: float) -> Array:
	var pts := e_pts[e]
	var cum := e_cum[e]
	var n := pts.size()
	for k in range(1, n - 1):
		if absf(cum[k] - s) < 0.06:
			var d0 := (pts[k] - pts[k - 1]).normalized()
			var d1 := (pts[k + 1] - pts[k]).normalized()
			var n0 := Vector2(-d0.y, d0.x)
			var n1 := Vector2(-d1.y, d1.x)
			var m := (n0 + n1)
			if m.length() < 0.01:
				return [pts[k], n1]
			m = m.normalized()
			var scale := 1.0 / maxf(m.dot(n1), 0.5)
			return [pts[k], m * scale]
	var fr := edge_frame(e, s)
	var d: Vector2 = fr[1]
	return [fr[0], Vector2(-d.y, d.x)]


## The road node closest to `p` (an end of the nearest edge), or -1.
func node_near(p: Vector3, max_r := 80.0) -> int:
	var r := nearest_road(p, max_r)
	if r.is_empty():
		return -1
	var a := e_a[r.e]
	var b := e_b[r.e]
	var q := Vector2(p.x, p.z)
	return a if q.distance_squared_to(node_pos[a]) < q.distance_squared_to(node_pos[b]) else b


## Shortest drive from node `from` to node `to` over roads of rank <= 3 in
## open districts, keeping to one-way rules. A* on the road graph. Returns
## the steps as Vector2i(edge, dir); empty if there is no way. `any_way`
## ignores one-way rules (police on a chase).
func route(from: int, to: int, month := 12, max_visits := 6000, any_way := false) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if from < 0 or to < 0 or from == to:
		return out
	var goal := node_pos[to]
	var g := {from: 0.0}
	var came := {}                    # node -> Vector2i(edge, dir) used to reach it
	var heap: Array = [[node_pos[from].distance_to(goal), from]]
	var visits := 0
	while not heap.is_empty() and visits < max_visits:
		var top: Array = _heap_pop(heap)
		var n: int = top[1]
		if n == to:
			break
		visits += 1
		var gn: float = g[n]
		var outs: Array = node_out[n]
		if any_way:
			outs = node_edges[n].map(func(x: int) -> Vector2i: return Vector2i(x, 1 if e_a[x] == n else -1))
		for o: Vector2i in outs:
			var e := o.x
			if e_rank[e] > 3:
				continue
			var m := e_b[e] if o.y > 0 else e_a[e]
			var gm := gn + e_len[e]
			if g.has(m) and g[m] <= gm:
				continue
			if month < 12 and not district_open(Vector3(node_pos[m].x, 0, node_pos[m].y), month):
				continue
			g[m] = gm
			came[m] = o
			_heap_push(heap, [gm + node_pos[m].distance_to(goal), m])
	if not came.has(to):
		return out
	var n := to
	while n != from:
		var step: Vector2i = came[n]
		out.push_front(step)
		n = e_a[step.x] if step.y > 0 else e_b[step.x]
	return out


static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if h[p][0] <= h[i][0]:
			break
		var t = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h.is_empty():
		return top
	h[0] = last
	var i := 0
	var n := h.size()
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var s := i
		if l < n and h[l][0] < h[s][0]:
			s = l
		if r < n and h[r][0] < h[s][0]:
			s = r
		if s == i:
			break
		var t = h[s]
		h[s] = h[i]
		h[i] = t
		i = s
	return top


## Road nodes (on rank <= 3 roads) within `r` of `p`, nearest first.
func nodes_near(p: Vector3, r: float, limit := 4) -> Array[int]:
	var q := Vector2(p.x, p.z)
	var found := {}
	for e in edges_in_rect(Rect2(q.x - r, q.y - r, r * 2.0, r * 2.0)):
		if e_rank[e] > 3:
			continue
		for n in [e_a[e], e_b[e]]:
			var d := q.distance_to(node_pos[n])
			if d < r:
				found[n] = d
	var out: Array[int] = []
	out.assign(found.keys())
	out.sort_custom(func(a, b): return found[a] < found[b])
	return out.slice(0, limit)


func route_length(steps: Array[Vector2i]) -> float:
	var L := 0.0
	for st in steps:
		L += e_len[st.x]
	return L
