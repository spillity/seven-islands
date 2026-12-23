class_name Footways
extends RefCounted
## The footpaths as people use them, shared by Crowd and Npc: which paths are
## fit to walk, how to get round a corner or over a side street, what stands in
## the way, and the errands along each path (shop doors, windows, stalls, the
## sea wall). Pure data over MapData plus what the loaded cells report in their
## "errands" meta; nothing here knows who is walking.

const CLEAR_M := 0.85          ## how far to keep from the middle of a cart or stall
const POST := 0.21             ## half length of a pole, lamp or trunk: thin, passed closer
const ROOM_STEP := 2.5
const POSTS_PER_FRAME := 40
const SPOT_REACH := 7.0        ## a shop further than this from the path is not on it
const ROWS_PER_FRAME := 10     ## buildings looked at per call of prepare()

## One place to do something. `s` is where along the path one turns off to it.
class Spot:
	var kind := ""             ## door, window, wall, chai, stall, sea
	var pos := Vector3.ZERO    ## where to stand
	var yaw := 0.0             ## which way to face there
	var s := 0.0
	var users := 0


static var _span := {}         ## path key -> Vector2(from, to)
static var _ok := {}           ## path key -> bool
static var _spots := {}        ## path key -> Array[Spot]
static var _blocks := {}       ## path key -> PackedVector3Array(s, lat, half length)
static var _cells := {}        ## cells already read
static var _posts: Array = []  ## the same for posts, which are quick
static var _room := {}         ## key -> how far towards the houses there is room, every ROOM_STEP
static var _queue: Array = []  ## [entry, ...] still to be tied to a path


static func reset() -> void:
	_span.clear()
	_ok.clear()
	_spots.clear()
	_blocks.clear()
	_cells.clear()
	_queue.clear()
	_posts.clear()
	_room.clear()


static func key(e: int, side: float) -> int:
	return e * 2 + (1 if side > 0.0 else 0)


## Where one can walk along a side of edge e: clear of both junctions, and of
## any road that cuts across near an end.
static func span(e: int, side: float) -> Vector2:
	var k := key(e, side)
	if _span.has(k):
		return _span[k]
	var map := MapData.get_map()
	var L: float = map.e_len[e]
	var a := map.node_radius(map.e_a[e]) + MapData.FOOT + 0.6 if map.node_degree(map.e_a[e]) > 1 else 0.6
	var b := map.node_radius(map.e_b[e]) + MapData.FOOT + 0.6 if map.node_degree(map.e_b[e]) > 1 else 0.6
	if a + b > L:
		a = L * a / (a + b)
		b = L - a
	b = L - b
	while b - a > 6.0 and _bad(map, e, side, a):
		a += 1.0
	while b - a > 6.0 and _bad(map, e, side, b):
		b -= 1.0
	_span[k] = Vector2(a, b)
	return _span[k]


## MapData.walk_pos for someone inside span(): the same place, cheaper, and
## [position, unit direction a->b] in one go.
static func point(e: int, side: float, s: float, lat: float) -> Array:
	var map := MapData.get_map()
	var fr := map.edge_frame(e, s)
	var f: Vector2 = fr[1]
	var q: Vector2 = fr[0] + Vector2(f.y, -f.x) * side * (map.e_w[e] * 0.5 + MapData.FOOT * 0.5 + lat)
	return [Vector3(q.x, MapData.KERB_H, q.y), Vector3(f.x, 0, f.y)]


static func _bad(map: MapData, e: int, side: float, s: float) -> bool:
	var p := map.walk_pos(e, side, s, 0.0)
	return not map.off_road(p, 0.7) or map.near_rail(p, 2.2) or map.in_building(p, 0.1)


## Fit to walk: on land, not along a railway, a carriageway or through houses.
static func ok(e: int, side: float) -> bool:
	var k := key(e, side)
	if not _ok.has(k):
		var map := MapData.get_map()
		var good := map.e_rank[e] <= 4 and map.walk_side_ok(e, side)
		if good:
			var sp := span(e, side)
			var n := maxi(1, int((sp.y - sp.x) / 3.0))
			var bad := 0
			for j in n:
				if _bad(map, e, side, lerpf(sp.x, sp.y, (j + 0.5) / n)):
					bad += 1
			good = bad * 25 <= n
			if good:
				_room[k] = _measure_room(map, e, side)
		_ok[k] = good
	return _ok[k]


const PIECE_M := 16.0
const FULL_M := 40.0                 ## people are thickest within this of the player
static var _bits := {}               ## edge * 2 + side > 0 -> [[edge, side, s, middle], ..]
static var _near := []               ## the bits round _near_at
static var _near_sum := PackedFloat32Array()
static var _near_at := Vector3(INF, 0, INF)
static var _near_key := Vector2.ZERO


static func _bits_of(e: int, side: float) -> Array:
	var key := e * 2 + int(side > 0.0)
	if not _bits.has(key):
		var map := MapData.get_map()
		var out := []
		var sp := span(e, side)
		var n := maxi(1, roundi((sp.y - sp.x) / PIECE_M))
		for k in n if sp.y > sp.x and ok(e, side) else 0:
			var s := lerpf(sp.x, sp.y, (k + 0.5) / n)
			out.append([e, side, s, map.walk_pos(e, side, s, 0.0), (sp.y - sp.x) / n])
		_bits[key] = out
	return _bits[key]


## A random place on the footpaths round `p`: [edge, side, s], or [] when there
## are none. Every metre counts the same, but near ones and the bigger streets
## fill up before far ones and back lanes.
static func pick_near(p: Vector3, r: float, rng: RandomNumberGenerator, month := 12) -> Array:
	if _near_at.distance_squared_to(p) > 400.0 or _near_key != Vector2(r, month):
		_near_at = p
		_near_key = Vector2(r, month)
		_near.clear()
		_near_sum.clear()
		var map := MapData.get_map()
		var sum := 0.0
		for e: int in map.edges_in_rect(Rect2(p.x - r, p.z - r, r * 2.0, r * 2.0)):
			if not map.district_open(map.edge_point(e, map.edge_length(e) * 0.5), month):
				continue
			for side: float in [1.0, -1.0]:
				for bit: Array in _bits_of(e, side):
					var d := Vector2(bit[3].x - p.x, bit[3].z - p.z).length()
					if d > r:
						continue
					sum += bit[4] * minf(1.0, pow(FULL_M / maxf(d, 1.0), 1.5)) * (2.0 if map.e_rank[e] <= 3 else 1.0)
					_near.append(bit)
					_near_sum.append(sum)
	if _near.is_empty():
		return []
	var bit: Array = _near[mini(_near_sum.bsearch(rng.randf() * _near_sum[-1]), _near.size() - 1)]
	return [bit[0], bit[1], bit[2] + rng.randf_range(-0.5, 0.5) * bit[4]]


## Where someone goes on reaching the end of a path: Vector3(edge, direction,
## side). They keep to their own side of the way they are walking, so most
## turns stay on the pavement and going straight on crosses one side street.
static func onward(e: int, dir: float, side: float, rng: RandomNumberGenerator, month := 12) -> Vector3:
	var map := MapData.get_map()
	var nd: int = map.e_b[e] if dir > 0.0 else map.e_a[e]
	var hand := side * dir                       # +1: road on their right
	var here := _bearing(map, e, nd)
	var arms := []
	for x: int in map.node_edges[nd]:
		if x != e and map.e_a[x] != map.e_b[x]:
			# angle round the junction, the way that does not cross the road
			arms.append([fposmod((_bearing(map, x, nd) - here) * -hand, TAU), x])
	arms.sort()
	var choices := []
	for j in arms.size():
		var x: int = arms[j][1]
		var d := 1.0 if map.e_a[x] == nd else -1.0
		var sd := hand * d
		if ok(x, sd) and map.district_open(map.edge_point(x, map.edge_length(x) * 0.5), month):
			choices.append(Vector3(x, d, sd))
			if choices.size() == 2 or j >= 1:
				break
	if choices.is_empty():
		return Vector3(e, -dir, side)            # nowhere to go: turn back
	return choices[0] if choices.size() == 1 or rng.randf() < 0.45 else choices[1]


static func _bearing(map: MapData, e: int, nd: int) -> float:
	var from_a: bool = map.e_a[e] == nd
	var f: Vector2 = map.edge_frame(e, 2.0 if from_a else map.e_len[e] - 2.0)[1]
	if not from_a:
		f = -f
	return atan2(f.y, f.x)


# ------------------------------------------------------------------ along a path

static func spots(e: int, side: float) -> Array:
	return _spots.get(key(e, side), [])


## How far across the path to walk at s so as to pass whatever stands there,
## and not brush along a house that reaches on to the path.
static func lane(e: int, side: float, s: float, lat: float) -> float:
	var k := key(e, side)
	var hi := 1.15
	if _room.has(k):
		var room: PackedFloat32Array = _room[k]
		var at := clampf(s / ROOM_STEP, 0.0, room.size() - 1.0)
		var j := mini(int(at), room.size() - 1)
		hi = lerpf(room[j], room[mini(j + 1, room.size() - 1)], at - j)
	lat = minf(lat, hi)
	var list: Variant = _blocks.get(k)
	if list == null:
		return lat
	for b: Vector3 in list:
		var near := absf(s - b.x) - b.z
		var thin := b.z <= POST
		var clear := CLEAR_M * 0.65 if thin else CLEAR_M
		if near < 2.6 and absf(lat - b.y) < clear:
			var over := b.y + clear
			var under := b.y - clear
			# past a pole on the nearer side, round a cart on the wider one
			var go_over := lat > b.y if thin else b.y <= -0.05
			if over > hi:
				go_over = false
			elif under < -1.15:
				go_over = true
			return lerpf(clampf(over if go_over else under, -1.15, hi), lat, smoothstep(0.7, 2.6, near))
	return lat


static func _measure_room(map: MapData, e: int, side: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for j in int(map.edge_length(e) / ROOM_STEP) + 2:
		var s := minf(j * ROOM_STEP, map.edge_length(e))
		var r := -0.4
		for lat: float in [1.15, 0.7, 0.3, -0.05]:
			if not map.in_building(map.walk_pos(e, side, s, lat), 0.35):
				r = lat
				break
		out.append(r)
	# keep in well before the wall begins
	var wide := out.duplicate()
	for j in out.size():
		out[j] = minf(wide[j], minf(wide[maxi(j - 1, 0)], wide[mini(j + 1, wide.size() - 1)]))
	return out


## Read the errands of the cells round `p`, a few at a time.
static func prepare(p: Vector3, budget := ROWS_PER_FRAME) -> void:
	var c := Vector2i(floori(p.x / MapData.CELL), floori(p.z / MapData.CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var q := c + Vector2i(dx, dz)
			if _cells.has(q):
				continue
			var list: Variant = _cell_errands(q)
			if list != null:
				_cells[q] = true
				for it: Array in list:
					if it[0] == "block" or it[0] == "stall":
						_tie(it)                # says where it is; the rest must be looked up
					elif it[0] == "post":
						_posts.append(it)
					else:
						_queue.append(it)
	for n in mini(POSTS_PER_FRAME, _posts.size()):
		_tie(_posts.pop_back())
	for n in mini(budget, _queue.size()):
		_tie(_queue.pop_back())


## A cell's own list once it is loaded; without the world running (tests, the
## bench) or from an older bake, the shop fronts are worked out from the map.
static func _cell_errands(c: Vector2i) -> Variant:
	var tree := Engine.get_main_loop() as SceneTree
	var st: Node = tree.root.get_node_or_null("BlockStreamer") if tree else null
	if st and st.root != null:
		if not st.loaded.has(c):
			return null
		var node: Node = st.loaded[c]
		if node.has_meta("errands"):
			return node.get_meta("errands")
	var map := MapData.get_map()
	var out := []
	for i in map.buildings_in_cell(c):
		var b: Array = map.buildings[i]
		var w: float = b[3]
		var bays := maxi(1, int(w / 3.6))
		var bs := Basis(Vector3.UP, float(b[2]))
		for k in bays:
			if hash([i, k]) % 2 == 0:
				var x := -w * 0.5 + (k + 0.5) * w / bays
				out.append(["shop", Vector3(b[0], 0, b[1]) + bs * Vector3(x, 0, 0), bs.z, w / bays])
	return out


## Something else on the footpath that is not part of a cell (see _tie).
static func note(entry: Array) -> void:
	_queue.append(entry)


## Entries: ["shop", middle of the opening, unit out, bay width],
## ["stall", kind, where a customer stands, unit to face, edge, side, s] ["block",
## edge, side, s, lateral, half length] and ["post", where].
static func _tie(it: Array) -> void:
	match it[0]:
		"block":
			var k := key(it[1], it[2])
			if not _blocks.has(k):
				_blocks[k] = PackedVector3Array()
			var b := Vector3(it[3], it[4], it[5])
			if not _blocks[k].has(b):
				_blocks[k].append(b)
		"post":
			var map := MapData.get_map()
			var q := Vector2(it[1].x, it[1].z)
			# near a corner or between two roads it stands on more than one path
			for e in map.edges_in_rect(Rect2(q, Vector2.ZERO).grow(12.0)):
				var pts := map.e_pts[e]
				for j in pts.size() - 1:
					var ab := pts[j + 1] - pts[j]
					var t := (q - pts[j]).dot(ab) / maxf(ab.length_squared(), 0.0001)
					if t < -0.05 or t > 1.05:
						continue
					var d := q - (pts[j] + ab * t)
					var lat := d.length() - map.e_w[e] * 0.5 - MapData.FOOT * 0.5
					if absf(lat) < 1.7:
						_tie(["block", e, 1.0 if d.dot(Vector2(ab.y, -ab.x)) > 0.0 else -1.0,
							map.e_cum[e][j] + ab.length() * t, lat, POST])
		"stall":
			_spot(it[1], it[2], atan2(-it[3].x, -it[3].z), it[4], it[5], it[6])
		"shop":
			var map := MapData.get_map()
			var at: Vector3 = it[1]
			var out: Vector3 = it[2]
			var r := map.nearest_road(at + out * 3.0, 14.0)
			if r.is_empty():
				return
			var e: int = r.e
			var d := Vector2(at.x - r.pos.x, at.z - r.pos.z)
			var side := 1.0 if d.dot(Vector2(r.dir.z, -r.dir.x)) > 0.0 else -1.0
			var gap: float = d.length() - map.e_w[e] * 0.5 - MapData.FOOT * 0.5
			var sp := span(e, side)
			if gap > SPOT_REACH or gap < 0.2 or r.s < sp.x or r.s > sp.y or not ok(e, side):
				return
			if out.dot(Vector3(r.pos.x - at.x, 0, r.pos.z - at.z)) < 0.7 * d.length():
				return                                # its front looks at another street
			at.y = MapData.KERB_H
			var along := Vector3(out.z, 0, -out.x)
			_spot("door", at - out * 0.15, atan2(out.x, out.z), e, side, r.s)
			var off := float(it[3]) * 0.22
			_spot("window", at + out * 0.95 + along * off, atan2(out.x, out.z), e, side, r.s)
			# the pier between two shops is where people lean and sit
			_spot("wall", at + out * 0.42 + along * float(it[3]) * 0.5, atan2(-out.x, -out.z), e, side, r.s)


static func _spot(kind: String, pos: Vector3, yaw: float, e: int, side: float, s: float) -> void:
	var k := key(e, side)
	if kind != "door":
		for other: Spot in _spots.get(k, []):
			if other.kind != "door" and other.pos.distance_squared_to(pos) < 0.9:
				return                     # somebody would stand in somebody
	var sp := Spot.new()
	sp.kind = kind
	sp.pos = pos
	sp.yaw = yaw
	sp.s = s
	if not _spots.has(k):
		_spots[k] = []
	_spots[k].append(sp)
