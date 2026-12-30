class_name Navigator
extends RefCounted
## The GPS line: a path along the streets from Adi to a target, drawn on the
## minimap and the full map and followed by the compass arrow. Points are
## world (x, z). It re-plans when the target moves, when Adi leaves the line
## or gets in or out of a vehicle, and trims the part already travelled.

const OFF_M := 22.0              ## this far from the line and it re-plans
const RETARGET_M := 12.0         ## target moved this far: re-plan (a chase)
const COOLDOWN := 0.5
const SNAP_M := 150.0            ## how far to look for the nearest road
const NEAR_M := 30.0             ## other roads this much further off count too
const HOP_COST := 3.0            ## a metre across open ground, in road metres
const GAP_M := 40.0              ## breaks in the street data this short are joined
const GAP_DETOUR_M := 160.0      ## ...when going round them is longer than this
const GAP_COST := 1.3
const CAR_HALF := 1.2            ## m: a way across open ground has to fit a car
const WALL_COST := 400.0         ## road metres: a hop that would go through a building

static var _gap_links := {}      ## node -> [[other node, metres]]
static var _gap_map: MapData
static var _shut := {}          ## edges that run into a landmark's walls or the sea
static var _shut_map: MapData
var path := PackedVector2Array() ## from Adi to the target; empty = no route
var _plan := PackedVector2Array() ## the route as planned; path is what is left of it
var _leg := 0                    ## the piece of the plan he is on
var _target := Vector2.INF
var _driving := false
var _month := 0
var _wait := 0.0


func clear() -> void:
	path = PackedVector2Array()
	_plan = PackedVector2Array()
	_target = Vector2.INF


## Call every frame with where Adi is and where he wants to go.
func update(pos: Vector3, target: Vector3, driving: bool, month: int, delta: float) -> void:
	_wait -= delta
	var p := Vector2(pos.x, pos.z)
	var t := Vector2(target.x, target.z)
	var off := _trim(p)
	var moved := _target.distance_to(t)
	var stale := path.is_empty() or driving != _driving or month != _month or moved > RETARGET_M or off > OFF_M
	var new_goal := _target == Vector2.INF or moved > 60.0 or month != _month
	if new_goal or (stale and _wait <= 0.0):
		_target = t
		_driving = driving
		_month = month
		_wait = COOLDOWN
		follow(find(MapData.get_map(), pos, target, month, driving))


## Take up a freshly planned route.
func follow(route: PackedVector2Array) -> void:
	path = route
	_plan = route.duplicate()
	_leg = 0


## Metres left along the line.
func remaining() -> float:
	return length(path)


## The point `dist` metres down the line: where the compass arrow points.
func ahead(dist: float) -> Vector3:
	if path.is_empty():
		return Vector3.ZERO
	var left := dist
	for i in range(1, path.size()):
		var d := path[i - 1].distance_to(path[i])
		if d >= left and d > 0.0:
			var q := path[i - 1].lerp(path[i], left / d)
			return Vector3(q.x, 0, q.y)
		left -= d
	var last := path[path.size() - 1]
	return Vector3(last.x, 0, last.y)


## Drop what is behind p and start the line at p. Returns how far p is from the
## planned route. It measures against the plan, not the line: the line starts
## wherever Adi last was, so it would follow him off the road and never notice.
func _trim(p: Vector2) -> float:
	if _plan.size() < 2:
		return 0.0
	# only look a little way down the route, so one that doubles back is not
	# cut short
	var best := INF
	var walked := 0.0
	var i := _leg
	var next := _leg + 1         # always looked at, however long this piece is
	while i < _plan.size() - 1 and (walked <= 80.0 or i <= next):
		var c := Geometry2D.get_closest_point_to_segment(p, _plan[i], _plan[i + 1])
		var d := p.distance_to(c)
		if d <= best:            # at a corner, the piece after it
			best = d
			_leg = i
		walked += _plan[i].distance_to(_plan[i + 1])
		i += 1
	var rest := PackedVector2Array([p])
	rest.append_array(_plan.slice(_leg + 1))
	path = rest
	return best


static func length(pts: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	return total


## The whole route from `from` to `to`. Vehicles keep to one-way streets
## unless that means a long way round; on foot any direction goes.
static func find(map: MapData, from: Vector3, to: Vector3, month := 12, driving := false) -> PackedVector2Array:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var free := _search(map, from, to, month, false)
	if driving:
		var legal := _search(map, from, to, month, true)
		if legal.reached and (not free.reached or length(legal.pts) <= length(free.pts) * 1.5 + 100.0):
			free = legal
	var out := PackedVector2Array([a])
	# close by and nothing gained by the streets: go straight
	if a.distance_to(b) > 25.0:
		for q: Vector2 in free.pts:
			if q.distance_to(out[out.size() - 1]) > 0.5:
				out.append(q)
	out.append(b)
	return out


## Some streets stop just short of each other (bridges left out of the map,
## thinned lanes, the two sides of a divided road). Join junctions that are a
## few metres apart but a long way round by road, where the ground between is
## open: no building, water or rail. Worked out once per map.
static func gap_links(map: MapData) -> Dictionary:
	if _gap_map == map:
		return _gap_links
	_gap_map = map
	_gap_links = {}
	var grid := {}
	for n in map.node_pos.size():
		var c := Vector2i(map.node_pos[n] / GAP_M)
		if not grid.has(c):
			grid[c] = []
		grid[c].append(n)
	for n in map.node_pos.size():
		var a := map.node_pos[n]
		var close: Array = []
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for m: int in grid.get(Vector2i(a / GAP_M) + Vector2i(dx, dz), []):
					if m > n and a.distance_to(map.node_pos[m]) <= GAP_M:
						close.append(m)
		if close.is_empty():
			continue
		close.sort_custom(func(x, y): return a.distance_squared_to(map.node_pos[x]) < a.distance_squared_to(map.node_pos[y]))
		var by_road := _within(map, n, GAP_DETOUR_M)
		for m: int in close:
			var b := map.node_pos[m]
			# one link per break: not if an earlier link already lands nearby
			var linked: bool = _gap_links.get(n, []).any(func(l): return map.node_pos[l[0]].distance_to(b) < GAP_M)
			if by_road.has(m) or linked or not _open_ground(map, a, b):
				continue
			for pair in [[n, m], [m, n]]:
				if not _gap_links.has(pair[0]):
					_gap_links[pair[0]] = []
				_gap_links[pair[0]].append([pair[1], a.distance_to(b)])
	return _gap_links


## Junctions no more than `limit` road metres from node n.
static func _within(map: MapData, from: int, limit: float) -> Dictionary:
	var g := {from: 0.0}
	var heap: Array = [[0.0, from]]
	while not heap.is_empty():
		var top: Array = MapData._heap_pop(heap)
		var n: int = top[1]
		if top[0] > g[n]:
			continue
		for e: int in map.node_edges[n]:
			var m := map.e_b[e] if map.e_a[e] == n else map.e_a[e]
			var gm: float = g[n] + map.e_len[e]
			if gm <= limit and (not g.has(m) or gm < g[m]):
				g[m] = gm
				MapData._heap_push(heap, [gm, m])
	return g


## Is the straight way from a to b clear of the sea, rails, landmarks,
## buildings and their garden walls, `half` metres to each side of it?
static func _open_ground(map: MapData, a: Vector2, b: Vector2, half := CAR_HALF) -> bool:
	var steps := int(a.distance_to(b) / 1.5) + 1
	var side := (b - a).normalized().orthogonal() * half
	for i in steps + 1:
		var q := a.lerp(b, float(i) / steps)
		var g := map.ground_at(q.x, q.y)
		if g == MapData.G.SEA or g == MapData.G.WATER or g == MapData.G.RAIL:
			return false
		if g != MapData.G.ROAD and Landmarks.clears_point(q.x, q.y):
			return false
	# then the buildings near enough to stand in the way
	var mid := (a + b) * 0.5
	var reach := a.distance_to(b) * 0.5 + 30.0
	var lo := Vector2i(floori((mid.x - reach) / MapData.CELL), floori((mid.y - reach) / MapData.CELL))
	var hi := Vector2i(floori((mid.x + reach) / MapData.CELL), floori((mid.y + reach) / MapData.CELL))
	var lines: Array = [0.0] if half <= 0.0 else [0.0, -1.0, 1.0]
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for bi: int in map._cell_buildings.get(Vector2i(cx, cz), []):
				var row: Array = map.buildings[bi]
				var at := Vector2(row[0], row[1])
				if at.distance_squared_to(mid) > reach * reach:
					continue
				# front centre, yaw, width, depth; [8] is how far the yard wall stands out
				var yaw: float = row[2]
				var along := Vector2(cos(yaw), -sin(yaw))
				var out := Vector2(sin(yaw), cos(yaw))
				var wide: float = row[3] * 0.5
				var back: float = -row[4]
				var front: float = row[8] if float(row[8]) >= 1.2 else 0.0
				for k: float in lines:
					var from := a + side * k - at
					var go := b - a
					for i in steps + 1:
						var d := from + go * (float(i) / steps)
						var lz := d.dot(out)
						if lz < front and lz > back and absf(d.dot(along)) < wide:
							return false
	return true


## What every route needs worked out once: while the game loads, so that the
## first route does not hold up a frame.
static func prepare() -> void:
	var map := MapData.get_map()
	gap_links(map)
	shut_edges(map)


## A few streets in the real data run on into a landmark (the forecourt road
## of the Terminus). The building stands there, so no route goes that way.
static func shut_edges(map: MapData) -> Dictionary:
	if _shut_map == map:
		return _shut
	_shut_map = map
	_shut = {}
	for site in Landmarks.placed():
		if site.placement == "skyline":
			continue
		var stands := Transform3D(Basis(Vector3.UP, float(site.yaw)), Vector3(site.x, 0, site.z))
		for b: Array in Landmarks.info(site.id).get("solids", []):
			# kerbs and floors are driven over, arches and roofs under
			if float(b[1][1]) < 0.5 or float(b[0][1]) - float(b[1][1]) * 0.5 > 2.5:
				continue
			var box := stands * Transform3D(Basis(Vector3.UP, float(b[2])), Vector3(b[0][0], 0, b[0][2]))
			var half := Vector2(b[1][0], b[1][2]) * 0.5
			var r := half.length()
			var into := box.affine_inverse()
			for e in map.edges_in_rect(Rect2(box.origin.x - r, box.origin.z - r, r * 2.0, r * 2.0)):
				for i in int(map.e_len[e] / 2.0) + 1:
					var q: Vector3 = into * map.edge_point(e, i * 2.0)
					if absf(q.x) < half.x - 1.0 and absf(q.z) < half.y - 1.0:
						_shut[e] = true
						break
	# and where the map is cut off some run out over the sea, which is walled
	# off (CityCell._shore_walls)
	for e in map.e_len.size():
		for i in int(map.e_len[e] / 6.0) + 2:
			var p := map.edge_point(e, minf(i * 6.0, map.e_len[e]))
			if map.ground_at(p.x, p.z) == MapData.G.SEA:
				_shut[e] = true
				break
	return _shut


## The roads someone at `p` could mean: the nearest one and any other close
## by, such as the far carriageway of a divided road. Each is
## {e, s, pos: Vector2, hop: metres from p}.
static func _roads_near(map: MapData, p: Vector2) -> Array:
	var near := map.nearest_road(Vector3(p.x, 0, p.y), SNAP_M)
	if near.is_empty():
		return []
	var r: float = near.dist + NEAR_M
	var out: Array = []
	for e in map.edges_in_rect(Rect2(p.x - r, p.y - r, r * 2.0, r * 2.0)):
		if shut_edges(map).has(e):
			continue
		var pts := map.e_pts[e]
		var best := {}
		var best_d := r
		for k in pts.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])
			var d := p.distance_to(c)
			if d < best_d:
				best_d = d
				best = {"e": e, "s": map.e_cum[e][k] + pts[k].distance_to(c), "pos": c, "hop": d}
		if not best.is_empty():
			# getting to it through a building is no way to get there
			var wall: bool = best.hop > 4.0 and not _open_ground(map, p, best.pos, 0.0)
			best["toll"] = best.hop * HOP_COST + (WALL_COST if wall else 0.0)
			out.append(best)
	return out


## A* from the roads by `from` to the roads by `to`; going across the ground
## to or from a road costs extra, so the nearest one wins unless it is a long
## way round. Returns {pts, reached}; when the target's street cannot be
## reached, pts runs to the reachable junction closest to it.
static func _search(map: MapData, from: Vector3, to: Vector3, month: int, one_way: bool) -> Dictionary:
	var tp := Vector2(to.x, to.z)
	var starts := _roads_near(map, Vector2(from.x, from.z))
	var goals := _roads_near(map, tp)
	if starts.is_empty() or goals.is_empty():
		return {"pts": PackedVector2Array(), "reached": false}
	const GOAL := -2
	var goal_g := INF
	var goal_from := -1               # node the target's road is entered from
	var goal := {}
	var direct := {}                  # start and target on one street
	var into := {}                    # node -> [metres to the target, goal road]
	for t: Dictionary in goals:
		var e: int = t.e
		var ends := [[map.e_a[e], t.s]]
		if not one_way or not map.e_oneway[e]:
			ends.append([map.e_b[e], map.e_len[e] - t.s])
		for end in ends:
			var cost: float = end[1] + t.toll
			if not into.has(end[0]) or cost < into[end[0]][0]:
				into[end[0]] = [cost, t]
		for s: Dictionary in starts:
			if s.e == e and (not one_way or not map.e_oneway[e] or t.s >= s.s):
				var cost: float = absf(t.s - s.s) + s.toll + t.toll
				if cost < goal_g:
					goal_g = cost
					direct = {"e": e, "s0": s.s, "s1": t.s}
	var g := {}                       # node -> metres
	var came := {}                    # node -> [previous node (-1 = start), edge or start road]
	var heap: Array = []
	if not direct.is_empty():
		MapData._heap_push(heap, [goal_g, GOAL])
	for s: Dictionary in starts:
		var e: int = s.e
		var ends := [[map.e_b[e], map.e_len[e] - s.s]]
		if not one_way or not map.e_oneway[e]:
			ends.append([map.e_a[e], s.s])
		for end in ends:
			var n: int = end[0]
			var cost: float = end[1] + s.toll
			if g.has(n) and g[n] <= cost:
				continue
			g[n] = cost
			came[n] = [-1, s]
			MapData._heap_push(heap, [cost + map.node_pos[n].distance_to(tp), n])
	var links := gap_links(map)
	var shut := shut_edges(map)
	var near := -1
	var near_d := INF
	var done := {}
	while not heap.is_empty():
		var n: int = MapData._heap_pop(heap)[1]
		if n == GOAL:
			break
		if done.has(n):
			continue
		done[n] = true
		var gn: float = g[n]
		var nd := map.node_pos[n].distance_to(tp)
		if nd < near_d:
			near_d = nd
			near = n
		if into.has(n) and gn + into[n][0] < goal_g:
			goal_g = gn + into[n][0]
			goal_from = n
			goal = into[n][1]
			direct = {}
			MapData._heap_push(heap, [goal_g, GOAL])
		for e: int in map.node_edges[n]:
			var forward := map.e_a[e] == n
			if shut.has(e) or (one_way and map.e_oneway[e] and not forward):
				continue
			var m := map.e_b[e] if forward else map.e_a[e]
			var gm := gn + map.e_len[e]
			if done.has(m) or (g.has(m) and g[m] <= gm):
				continue
			if month < 12 and not map.district_open(Vector3(map.node_pos[m].x, 0, map.node_pos[m].y), month):
				continue
			g[m] = gm
			came[m] = [n, e]
			MapData._heap_push(heap, [gm + map.node_pos[m].distance_to(tp), m])
		for link: Array in links.get(n, []):
			var m: int = link[0]
			var gm: float = gn + link[1] * GAP_COST
			if done.has(m) or (g.has(m) and g[m] <= gm):
				continue
			if month < 12 and not map.district_open(Vector3(map.node_pos[m].x, 0, map.node_pos[m].y), month):
				continue
			g[m] = gm
			came[m] = [n, -1]
			MapData._heap_push(heap, [gm + map.node_pos[m].distance_to(tp), m])
	if not direct.is_empty():
		return {"pts": _slice(map, direct.e, direct.s0, direct.s1), "reached": true}
	var end := goal_from if goal_from >= 0 else near
	if end < 0:
		return {"pts": PackedVector2Array(), "reached": false}
	# walk back to the start, then lay the edges out in order
	var chain: Array = []             # [edge, from node]
	var n := end
	while came[n][0] >= 0:
		chain.push_front([came[n][1], came[n][0]])
		n = came[n][0]
	var s: Dictionary = came[n][1]
	var pts := _slice(map, s.e, s.s, map.e_len[s.e] if n == map.e_b[s.e] else 0.0)
	for c in chain:
		var e: int = c[0]
		if e < 0:
			continue                  # across a gap: the next street starts there
		var L := map.e_len[e]
		pts.append_array(_slice(map, e, 0.0, L) if map.e_a[e] == c[1] else _slice(map, e, L, 0.0))
	if goal_from >= 0:
		var e: int = goal.e
		pts.append_array(_slice(map, e, 0.0 if goal_from == map.e_a[e] else map.e_len[e], goal.s))
	return {"pts": pts, "reached": goal_from >= 0}


## The centre line of edge e from distance s0 to s1 (either order).
static func _slice(map: MapData, e: int, s0: float, s1: float) -> PackedVector2Array:
	var pts := map.e_pts[e]
	var cum := map.e_cum[e]
	var out := PackedVector2Array()
	out.append(_at(pts, cum, s0))
	if s1 >= s0:
		for k in pts.size():
			if cum[k] > s0 and cum[k] < s1:
				out.append(pts[k])
	else:
		for k in range(pts.size() - 1, -1, -1):
			if cum[k] < s0 and cum[k] > s1:
				out.append(pts[k])
	out.append(_at(pts, cum, s1))
	return out


static func _at(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Vector2:
	for k in range(1, pts.size()):
		if cum[k] >= s:
			var d := cum[k] - cum[k - 1]
			return pts[k - 1].lerp(pts[k], clampf((s - cum[k - 1]) / maxf(d, 0.0001), 0.0, 1.0))
	return pts[pts.size() - 1]
