class_name Footways
extends RefCounted
## The footpaths as people use them, shared by Crowd and Npc: which paths are
## fit to walk, how to get round a corner or over a side street, what stands in
## the way, and the errands along each path (shop doors, windows, stalls, the
## sea wall). Pure data over MapData plus what the loaded cells report in their
## "errands" meta; nothing here knows who is walking.

const CLEAR_M := 0.85          ## how far to keep from the middle of a cart or stall
const POST := 0.21             ## half length of a pole, lamp or trunk: thin, passed closer
const LOOK_M := 3.8             ## start going round something this far before it
const BUCKET_M := 8.0
const ROOM_STEP := 2.5
const POSTS_PER_FRAME := 40
const SPOT_REACH := 7.0        ## a shop further than this from the path is not on it
const KNOT_M := 6.0            ## a place to stand and talk about this often
const ROWS_PER_FRAME := 10     ## buildings looked at per call of prepare()

## One place to do something. `s` is where along the path one turns off to it.
class Spot:
	var kind := ""             ## door, window, wall, chai, stall, sea, knot (people talking)
	var pos := Vector3.ZERO    ## where to stand
	var yaw := 0.0             ## which way to face there
	var s := 0.0
	var users := 0
	var looked := 0            ## ticks since somebody first stood here (Crowd: is it really free?)
	var near: Array[Spot] = [] ## the others at the same stall or in the same knot


static var _span := {}         ## path key -> Vector2(from, to)
static var _ok := {}           ## path key -> bool
static var _spots := {}        ## path key -> Array[Spot]
static var _blocks := {}       ## path key -> PackedVector3Array(s, lat, half length)
static var _near_blocks := {}  ## (path key, stretch of BUCKET_M) -> those that matter there
static var _cells := {}        ## cells already read
static var _posts: Array = []  ## the same for posts, which are quick
static var _room := {}         ## key -> how far towards the houses there is room, every ROOM_STEP
static var _fill: Array = []   ## [edge, side, Spot] beside someone who has just been put there
static var _queue: Array = []  ## [entry, ...] still to be tied to a path


const BAKED := "res://data/map/footpaths.bin"
const ROOMS := [1.15, 0.7, 0.3, -0.05, -0.4]     ## what _room_at can say, one byte each in the file


## Everything _measure finds out, worked out beforehand by tools/bake_footpaths.gd:
## in play it took most of a millisecond a frame while driving. Without the
## file (or with one from another map) paths are measured as Adi gets near.
static func load_baked(path := BAKED) -> bool:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD) if FileAccess.file_exists(path) else null
	if f == null:
		return false
	var got: Array = f.get_var()
	if got[0] != map_mark():
		push_warning("Footways: %s is from another map; run tools/bake_footpaths.gd" % path)
		return false
	var keys: PackedInt32Array = got[1]
	var oks: PackedByteArray = got[2]
	var spans: PackedVector2Array = got[3]
	var sizes: PackedInt32Array = got[4]
	var rooms: PackedByteArray = got[5]
	var at := 0
	for i in keys.size():
		var k := keys[i]
		_ok[k] = oks[i] == 1
		if spans[i] != Vector2.INF:
			_span[k] = spans[i]
		if sizes[i] > 0:
			var room := PackedFloat32Array()
			room.resize(sizes[i])
			for j in sizes[i]:
				room[j] = ROOMS[rooms[at + j]]
			at += sizes[i]
			_room[k] = room
	return true


## Changes whenever the streets or houses do.
static func map_mark() -> int:
	var map := MapData.get_map()
	var sum := Vector2.ZERO
	for p in map.node_pos:
		sum += p
	var long := 0.0
	for e in map.e_len.size():
		long += map.e_len[e] * map.e_w[e]
	return hash([map.e_len.size(), map.buildings.size(), roundi(long), Vector2i(sum)])


static func reset() -> void:
	_span.clear()
	_ok.clear()
	_spots.clear()
	_blocks.clear()
	_near_blocks.clear()
	_cells.clear()
	_queue.clear()
	_fill.clear()
	_posts.clear()
	_room.clear()
	_bits.clear()
	_later.clear()
	_nears.clear()
	_jobs.clear()
	_survey_at = Vector3(INF, 0, INF)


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
		_measure({"e": e, "side": side, "j": 0, "bad": 0, "wide": PackedFloat32Array()})
	return _ok[k]


## Measures one side of an edge (is it fit, and how much room there is beside
## the houses), until `until` in microseconds if given. True when finished:
## call it again with the same job to go on.
static func _measure(w: Dictionary, until := 0) -> bool:
	var map := MapData.get_map()
	var e: int = w.e
	var side: float = w.side
	var k := key(e, side)
	if _ok.has(k):
		return true
	if w.j == 0 and not (map.e_rank[e] <= 4 and map.walk_side_ok(e, side)):
		_ok[k] = false
		return true
	var sp := span(e, side)
	var n := maxi(1, int((sp.y - sp.x) / 3.0))
	var rooms := int(map.edge_length(e) / ROOM_STEP) + 2
	while w.j < n + rooms:
		if w.j < n:
			w.bad += int(_bad(map, e, side, lerpf(sp.x, sp.y, (w.j + 0.5) / n)))
		else:
			if w.bad * 25 > n:
				break
			w.wide.append(_room_at(map, e, side, minf((w.j - n) * ROOM_STEP, map.edge_length(e))))
		w.j += 1
		if until > 0 and w.j % 4 == 0 and Time.get_ticks_usec() > until:
			return false
	if w.bad * 25 <= n:
		# keep in well before the wall begins
		var wide: PackedFloat32Array = w.wide
		var room := wide.duplicate()
		for j in room.size():
			room[j] = minf(wide[j], minf(wide[maxi(j - 1, 0)], wide[mini(j + 1, wide.size() - 1)]))
		_room[k] = room
	_ok[k] = w.bad * 25 <= n
	return true


static func _room_at(map: MapData, e: int, side: float, s: float) -> float:
	var yards := map.yards_near(map.walk_pos(e, side, s, 0.0))
	for lat: float in [1.15, 0.7, 0.3, -0.05]:
		var p := map.walk_pos(e, side, s, lat)
		if not map.in_building(p, 0.35) and not MapData.in_yard(yards, p, 0.35):
			return lat
	return -0.4


const PIECE_M := 16.0
const FULL_M := 40.0                 ## people are thickest within this of the player
static var _bits := {}               ## edge * 2 + side > 0 -> [[edge, side, s, middle], ..]
static var _nears := {}              ## radius -> [middle, bits, running weights, month, _measured then]
static var _measured := 0            ## goes up as paths are measured
static var _fresh_at := 0
const SURVEY_M := 210.0
const SURVEY_USEC := 700
const PREPARE_USEC := 600
static var _later := {}              ## path key -> shops waiting for it to be measured
static var _survey_at := Vector3(INF, 0, INF)
static var _jobs := []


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
## fill up before far ones and back lanes. Paths not measured yet (see _survey)
## are left out, except when `p` has only just got here.
static func pick_near(p: Vector3, r: float, rng: RandomNumberGenerator, month := 12) -> Array:
	var nears: Array = _nears.get(r, [Vector3(INF, 0, INF), [], PackedFloat32Array(), month, -1])
	var moved: float = nears[0].distance_squared_to(p)
	if moved > 400.0 or nears[3] != month or (nears[4] != _measured and Time.get_ticks_msec() > _fresh_at):
		var all := not moved < 3600.0
		if all:
			_measured += 1
		_fresh_at = Time.get_ticks_msec() + 400
		var bits := []
		var sums := PackedFloat32Array()
		var map := MapData.get_map()
		var sum := 0.0
		for e: int in map.edges_in_rect(Rect2(p.x - r, p.z - r, r * 2.0, r * 2.0)):
			if not map.district_open(map.edge_point(e, map.edge_length(e) * 0.5), month):
				continue
			for side: float in [1.0, -1.0]:
				if not all and not _bits.has(e * 2 + int(side > 0.0)):
					continue
				for bit: Array in _bits_of(e, side):
					var d := Vector2(bit[3].x - p.x, bit[3].z - p.z).length()
					if d > r:
						continue
					sum += bit[4] * minf(1.0, pow(FULL_M / maxf(d, 1.0), 1.5)) * (2.0 if map.e_rank[e] <= 3 else 1.0)
					bits.append(bit)
					sums.append(sum)
		nears = [p, bits, sums, month, _measured]
		_nears[r] = nears
	if nears[1].is_empty():
		return []
	var bit: Array = nears[1][mini(nears[2].bsearch(rng.randf() * nears[2][-1]), nears[1].size() - 1)]
	return [bit[0], bit[1], bit[2] + rng.randf_range(-0.5, 0.5) * bit[4]]


## Measure the paths Adi is getting near before anyone is put on them, a little
## each frame: a long street takes several milliseconds in one go.
static func _survey(p: Vector3, usec: int) -> void:
	if _survey_at.distance_squared_to(p) > 400.0:
		_survey_at = p
		_jobs.clear()
		var r := SURVEY_M
		var map := MapData.get_map()
		for e: int in map.edges_in_rect(Rect2(p.x - r, p.z - r, r * 2.0, r * 2.0)):
			for side: float in [1.0, -1.0]:
				if not _bits.has(e * 2 + int(side > 0.0)):
					_jobs.append({"e": e, "side": side, "j": 0, "bad": 0, "wide": PackedFloat32Array(),
						"far": map.edge_point(e, map.edge_length(e) * 0.5).distance_squared_to(p)})
		_jobs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.far > b.far)      # nearest last, done first
	var until := Time.get_ticks_usec() + usec
	while not _jobs.is_empty() and Time.get_ticks_usec() < until:
		if not _measure(_jobs[-1], until):
			return
		var done: Dictionary = _jobs.pop_back()
		_bits_of(done.e, done.side)
		_queue.append_array(_later.get(key(done.e, done.side), []))
		_later.erase(key(done.e, done.side))
		_measured += 1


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
	var list: Variant = _near_blocks.get(Vector2i(k, floori(s / BUCKET_M)))
	if list == null:
		return lat
	# mind whichever stands closest: carts, poles and trees crowd together
	var at_b := Vector3.INF
	var least := LOOK_M
	for b: Vector3 in list:
		var near := absf(s - b.x) - b.z
		if near < least and absf(lat - b.y) < _clear(b):
			least = near
			at_b = b
	if at_b == Vector3.INF:
		return lat
	var clear := _clear(at_b)
	var over := at_b.y + clear
	var under := at_b.y - clear
	# past a pole on the nearer side, round a cart on the wider one
	var go_over := lat > at_b.y if at_b.z <= POST else at_b.y <= -0.05
	if over > hi:
		go_over = false
	elif under < -1.15:
		go_over = true
	return lerpf(clampf(over if go_over else under, -1.15, hi), lat, smoothstep(1.1, LOOK_M, least))


## Where someone at `p` near s on this path really stands once whatever they are
## walking into has pushed them aside; `want` is how far across they like to
## walk: `p` itself when nothing is in the way.
static func beside(e: int, side: float, s: float, want: float, p: Vector3) -> Vector3:
	var list: Variant = _near_blocks.get(Vector2i(key(e, side), floori(s / BUCKET_M)))
	if list == null:
		return p
	var close := false
	for b: Vector3 in list:
		if absf(s - b.x) < b.z + 1.6:
			close = true
			break
	if not close:
		return p
	var at := point(e, side, s, 0.0)
	var along: Vector3 = at[1]
	var out := Vector3(along.z, 0, -along.x) * side
	var d: Vector3 = p - at[0]
	var here := s + d.x * along.x + d.z * along.z
	var lat := d.x * out.x + d.z * out.z
	for b: Vector3 in list:
		var thin := b.z <= POST
		var ds := here - b.x
		var dl := lat - b.y
		var room_s := b.z + (0.26 if thin else 0.24)
		var room_l := 0.47 if thin else 0.76
		if absf(ds) < room_s and absf(dl) < room_l:
			# sideways if that is the side they mean to pass on, else round the end
			if (lane(e, side, here, want) - b.y) * dl > 0.0:
				p += out * signf(dl) * (room_l - absf(dl))
			else:
				p += along * (1.0 if ds > 0.0 else -1.0) * (room_s - absf(ds))
			break
	return p


## Does a cart or stall stand between this spot and the path?
static func hidden(e: int, side: float, sp: Spot) -> bool:
	if sp.kind in ["stall", "chai", "knot"]:
		return false
	for b: Vector3 in _near_blocks.get(Vector2i(key(e, side), floori(sp.s / BUCKET_M)), PackedVector3Array()):
		if b.z > POST and absf(sp.s - b.x) < b.z + 0.45:
			return true
	return false


## Is there still something to read round Adi? The cells may not be loaded yet.
static func reading(p: Vector3) -> bool:
	if not _posts.is_empty() or (not _queue.is_empty() and _far(_queue[-1], p) < 3600.0) or (not _jobs.is_empty() and _jobs[-1].far < 6400.0):
		return true
	return not _cells.has(Vector2i(floori(p.x / MapData.CELL), floori(p.z / MapData.CELL)))


## How far from `p` a queued entry is, squared.
static func _far(it: Array, p: Vector3) -> float:
	match it[0]:
		"shop", "post":
			return it[1].distance_squared_to(p)
		"knot":
			return MapData.get_map().edge_point(it[1], it[3]).distance_squared_to(p)
	return 0.0


## What people stand about at, and how much each draws them.
const DRAW := {"stall": 4.0, "chai": 4.0, "window": 2.0, "wall": 1.6, "sea": 2.0, "knot": 1.0}


## A free place to stand within `r` of `p`: [edge, side, Spot], or []. `fits`
## says whether a position will do. Company first: whoever was put at a stall
## or in a knot last gets joined.
static func stand_near(p: Vector3, r: float, rng: RandomNumberGenerator, month: int, fits: Callable, tries := 6) -> Array:
	while not _fill.is_empty():
		var next: Array = _fill.pop_back()
		var sp: Spot = next[2]
		if sp.users == 0 and sp.pos.distance_squared_to(p) < r * r and fits.call(sp.pos):
			return next
	for attempt in tries:
		var pick := pick_near(p, r, rng, month)
		if pick.is_empty():
			return []
		var list := spots(pick[0], pick[1])
		var best: Spot = null
		var most := 0.0
		var from := rng.randi() % maxi(1, list.size())
		for k in mini(list.size(), 40):
			var sp: Spot = list[(from + k) % list.size()]
			if sp.users > 0 or absf(sp.s - pick[2]) > PIECE_M or not DRAW.has(sp.kind):
				continue
			var score: float = DRAW[sp.kind] * rng.randf()
			if score > most and fits.call(sp.pos) and not hidden(pick[0], pick[1], sp):
				most = score
				best = sp
		if best:
			for other in best.near:
				if other.users == 0 and _fill.size() < 8 and rng.randf() < 0.75:
					_fill.append([pick[0], pick[1], other])
			return [pick[0], pick[1], best]
	return []


static func _clear(b: Vector3) -> float:
	return CLEAR_M * 0.76 if b.z <= POST else CLEAR_M


## Read the errands of the cells round `p`, a few at a time.
static func prepare(p: Vector3, budget := ROWS_PER_FRAME, usec := PREPARE_USEC) -> void:
	_survey(p, maxi(SURVEY_USEC, usec))
	var c := Vector2i(floori(p.x / MapData.CELL), floori(p.z / MapData.CELL))
	var known := _cells.size()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var q := c + Vector2i(dx, dz)
			if _cells.has(q):
				continue
			var list: Variant = _cell_errands(q)
			if list != null:
				_cells[q] = true
				_queue.push_front(["knots", q])  # last: once it is known what stands there
				for it: Array in list:
					if it[0] == "block" or it[0] == "stall":
						_tie(it)                # says where it is; the rest must be looked up
					elif it[0] == "post":
						_posts.append(it)
					else:
						_queue.append(it)
	var rush := budget > 2 * ROWS_PER_FRAME          # nobody is watching yet
	if usec > PREPARE_USEC and _cells.size() > known:
		_nearest_last(p)
	var until := Time.get_ticks_usec() + (1 << 40 if rush else usec)
	for n in mini(POSTS_PER_FRAME, _posts.size()):
		_tie(_posts.pop_back())
		if Time.get_ticks_usec() > until:
			return
	for n in mini(budget, _queue.size()):
		_tie(_queue.pop_back(), not rush)
		if Time.get_ticks_usec() > until:
			return


## Adi has just been put here and the street is empty: what is round him goes
## first.
static func _nearest_last(p: Vector3) -> void:
	for kind in ["knots", "row"]:
		for it: Array in _queue.filter(func(x: Array) -> bool: return x[0] == kind):
			_queue.erase(it)
			_tie(it)
	var order := _queue.map(func(it: Array) -> Array: return [-_far(it, p), it])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_queue.assign(order.map(func(x: Array) -> Array: return x[1]))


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
## edge, side, s, lateral, half length], ["post", where], and ["knots", cell],
## ["row", edge, cell] or ["knot", edge, side, s] for places to stand and talk.
static func _tie(it: Array, patient := false) -> void:
	match it[0]:
		"block":
			var k := key(it[1], it[2])
			if not _blocks.has(k):
				_blocks[k] = PackedVector3Array()
			var b := Vector3(it[3], it[4], it[5])
			if not _blocks[k].has(b):
				_blocks[k].append(b)
				var reach := b.z + LOOK_M + 0.5
				for j in range(floori((b.x - reach) / BUCKET_M), floori((b.x + reach) / BUCKET_M) + 1):
					var q := Vector2i(k, j)
					if not _near_blocks.has(q):
						_near_blocks[q] = PackedVector3Array()
					_near_blocks[q].append(b)
		"post":
			for block: Array in post_blocks(it[1]):
				_tie(block)
		"stall":
			var turn := atan2(-it[3].x, -it[3].z)
			var stand: Vector3 = it[2] - it[3] * 0.15      # not with their knees in the counter
			var first := _spot(it[1], stand, turn, it[4], it[5], it[6])
			if first:
				# room for more round the counter, half turned to it and each other
				var along := Vector3(it[3].z, 0, -it[3].x)
				var group: Array[Spot] = [first]
				# the middle may be taken by a customer built into the street
				var out := signf(along.dot(stand - point(it[4], it[5], it[6], 0.0)[0]))
				for off: float in [0.8 * out, -1.6 * out, 1.6 * out]:
					var at: Vector3 = stand + along * off - it[3] * 0.12 * absf(off)
					if _open(it[4], it[5], at):
						var more := _spot(it[1], at, turn + 0.3 * off, it[4], it[5], it[6], 0.4)
						if more:
							group.append(more)
				_together(group)
		"knots":
			var map := MapData.get_map()
			var o := Vector2(it[1]) * MapData.CELL
			var cell := Rect2(o, Vector2.ONE * MapData.CELL)
			for e: int in map.edges_in_rect(cell):
				_queue.push_front(["row", e, cell])
		"row":
			var map := MapData.get_map()
			var e: int = it[1]
			for j in int(map.edge_length(e) / KNOT_M):
				var s := (j + 0.2 + 0.6 * fposmod(hash([e, j]) * 0.000618, 1.0)) * KNOT_M
				var at := map.edge_point(e, s)
				if it[2].has_point(Vector2(at.x, at.z)):
					_queue.push_front(["knot", e, 1.0, s])
					_queue.push_front(["knot", e, -1.0, s + KNOT_M * 0.4])
		"knot":
			_knot(it, patient)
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
			var k := key(e, side)
			if patient and not _ok.has(k):
				_later.get_or_add(k, []).append(it)   # once _survey has been there
				return
			var gap: float = d.length() - map.e_w[e] * 0.5 - MapData.FOOT * 0.5
			var sp := span(e, side)
			if gap > SPOT_REACH or gap < 0.2 or r.s < sp.x or r.s > sp.y or not ok(e, side):
				return
			if out.dot(Vector3(r.pos.x - at.x, 0, r.pos.z - at.z)) < 0.7 * d.length():
				return                                # its front looks at another street
			at.y = MapData.KERB_H
			var along := Vector3(out.z, 0, -out.x)
			_spot("door", at + out * 0.32, atan2(out.x, out.z), e, side, r.s)
			var off := float(it[3]) * 0.22
			var here := at + out * 0.95 + along * off
			if not _at_post(e, side, r.s, here):
				_spot("window", here, atan2(out.x, out.z), e, side, r.s)
			# the pier between two shops is where people lean and sit
			here = at + out * 0.42 + along * float(it[3]) * 0.5
			if not _at_post(e, side, r.s, here):
				_spot("wall", here, atan2(-out.x, -out.z), e, side, r.s)


## A pole or trunk as "block" entries, one for every path it stands on. Cells
## work this out when they are baked: too slow for hundreds at a time in play.
static func post_blocks(at: Vector3) -> Array:
	var map := MapData.get_map()
	var out := []
	var q := Vector2(at.x, at.z)
	# near a corner or between two roads it stands on more than one path
	for e in map.edges_in_rect(Rect2(q, Vector2.ZERO).grow(12.0)):
		# inside a bend it stands beside both pieces of road; outside one
		# beside neither, only the bend itself (past either end it is
		# another road's business)
		var pts := map.e_pts[e]
		var near := INF
		var bend := []
		var found := false
		for j in pts.size() - 1:
			var ab := pts[j + 1] - pts[j]
			var t := (q - pts[j]).dot(ab) / maxf(ab.length_squared(), 0.0001)
			var past := t < -0.05 or t > 1.05
			if (j == 0 and t < -0.05) or (j == pts.size() - 2 and t > 1.05):
				continue
			if past:
				t = clampf(t, 0.0, 1.0)
			var off := q - (pts[j] + ab * t)
			var lat := off.length() - map.e_w[e] * 0.5 - MapData.FOOT * 0.5
			var block := ["block", e, 1.0 if off.dot(Vector2(ab.y, -ab.x)) > 0.0 else -1.0,
				map.e_cum[e][j] + ab.length() * t, lat, POST]
			if absf(lat) >= 1.7:
				continue
			if not past:
				found = true
				out.append(block)
			elif off.length() < near:
				near = off.length()
				bend = block
		if not found and not bend.is_empty():
			out.append(bend)
	return out


## Two or three people talking, in by the houses where there is room to pass.
static func _knot(it: Array, patient: bool) -> void:
	var e: int = it[1]
	var side: float = it[2]
	var k := key(e, side)
	if patient and not _ok.has(k):
		_later.get_or_add(k, []).append(it)
		return
	var sp := span(e, side)
	if not ok(e, side):
		return
	for off: float in [0.0, 1.4, -1.4, 2.8]:
		if _knot_at(e, side, float(it[3]) + off, sp):
			return


static func _knot_at(e: int, side: float, s: float, sp: Vector2) -> bool:
	if s < sp.x + 1.0 or s > sp.y - 1.0 or lane(e, side, s, 0.9) < 0.75:
		return false
	for other: Spot in spots(e, side):
		if other.kind == "door" and absf(other.s - s) < 1.1:
			return false                   # not across somebody's step
	var n := 2 + hash([s, e]) % 2
	var at := point(e, side, s, 0.72)
	var along: Vector3 = at[1]
	var out := Vector3(along.z, 0, -along.x) * side
	var group: Array[Spot] = []
	for j in n:
		var a := TAU * j / n + (0.0 if n == 2 else PI * 0.5)
		var off := (along * cos(a) + out * sin(a) * 0.8) * (0.42 if n == 2 else 0.55)
		var p: Vector3 = at[0] + off
		if not _open(e, side, p) or MapData.get_map().in_building(p, 0.3):
			return false
		var one := _spot("knot", p, atan2(off.x, off.z), e, side, s, 0.4)
		if one:
			group.append(one)
	_together(group)
	_tie(["block", e, side, s, 0.72, 0.5])      # others go round them
	return true


static func _together(group: Array[Spot]) -> void:
	for one in group:
		for other in group:
			if other != one:
				one.near.append(other)


## Is `p`, level with s or nearly, up against a pole or a trunk?
static func _at_post(e: int, side: float, s: float, p: Vector3) -> bool:
	var at := point(e, side, s, 0.0)
	var along: Vector3 = at[1]
	var d: Vector3 = p - at[0]
	var here := s + d.x * along.x + d.z * along.z
	var lat := (d.x * along.z - d.z * along.x) * side
	for b: Vector3 in _near_blocks.get(Vector2i(key(e, side), floori(here / BUCKET_M)), PackedVector3Array()):
		if b.z <= POST and absf(here - b.x) < 0.55 and absf(lat - b.y) < 0.55:
			return true
	return false


## Nothing standing at `p` on this path.
static func _open(e: int, side: float, p: Vector3) -> bool:
	var map := MapData.get_map()
	var r := map.nearest_road(p, 14.0)
	if r.is_empty() or int(r.e) != e:
		return false
	var lat := Vector2(p.x - r.pos.x, p.z - r.pos.z).length() - map.e_w[e] * 0.5 - MapData.FOOT * 0.5
	if lat < -1.1 or not map.off_road(p, 0.1):
		return false
	for b: Vector3 in _near_blocks.get(Vector2i(key(e, side), floori(r.s / BUCKET_M)), PackedVector3Array()):
		if absf(r.s - b.x) < b.z + 0.25 and absf(lat - b.y) < (0.45 if b.z <= POST else 0.95):
			return false
	return not MapData.in_yard(map.yards_near(p), p, 0.3)


## Adds a place unless somebody would stand in somebody (closer than `gap2`,
## squared) there.
static func _spot(kind: String, pos: Vector3, yaw: float, e: int, side: float, s: float, gap2 := 0.9) -> Spot:
	var k := key(e, side)
	if kind != "door":
		for other: Spot in _spots.get(k, []):
			if other.kind != "door" and other.pos.distance_squared_to(pos) < gap2:
				return null
	var sp := Spot.new()
	sp.kind = kind
	sp.pos = pos
	sp.yaw = yaw
	sp.s = s
	if not _spots.has(k):
		_spots[k] = []
	_spots[k].append(sp)
	return sp
