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
static var _near_blocks := {}  ## (path key, stretch of BUCKET_M) -> those that matter there
static var _cells := {}        ## cells already read
static var _posts: Array = []  ## the same for posts, which are quick
static var _room := {}         ## key -> how far towards the houses there is room, every ROOM_STEP
static var _queue: Array = []  ## [entry, ...] still to be tied to a path


static func reset() -> void:
	_span.clear()
	_ok.clear()
	_spots.clear()
	_blocks.clear()
	_near_blocks.clear()
	_cells.clear()
	_queue.clear()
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
				if not all and not _ok.has(key(e, side)):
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
static func _survey(p: Vector3) -> void:
	if _survey_at.distance_squared_to(p) > 400.0:
		_survey_at = p
		_jobs.clear()
		var r := SURVEY_M
		var map := MapData.get_map()
		for e: int in map.edges_in_rect(Rect2(p.x - r, p.z - r, r * 2.0, r * 2.0)):
			for side: float in [1.0, -1.0]:
				if not _ok.has(key(e, side)):
					_jobs.append({"e": e, "side": side, "j": 0, "bad": 0, "wide": PackedFloat32Array()})
	var until := Time.get_ticks_usec() + SURVEY_USEC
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
	if sp.kind == "stall" or sp.kind == "chai":
		return false
	for b: Vector3 in _near_blocks.get(Vector2i(key(e, side), floori(sp.s / BUCKET_M)), PackedVector3Array()):
		if b.z > POST and absf(sp.s - b.x) < b.z + 0.45:
			return true
	return false


static func _clear(b: Vector3) -> float:
	return CLEAR_M * 0.76 if b.z <= POST else CLEAR_M


## Read the errands of the cells round `p`, a few at a time.
static func prepare(p: Vector3, budget := ROWS_PER_FRAME) -> void:
	_survey(p)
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
	var rush := budget > ROWS_PER_FRAME          # nobody is watching yet
	var until := Time.get_ticks_usec() + (1 << 40 if rush else PREPARE_USEC)
	for n in mini(POSTS_PER_FRAME, _posts.size()):
		_tie(_posts.pop_back())
		if Time.get_ticks_usec() > until:
			return
	for n in mini(budget, _queue.size()):
		_tie(_queue.pop_back(), not rush)
		if Time.get_ticks_usec() > until:
			return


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
			_spot("window", at + out * 0.95 + along * off, atan2(out.x, out.z), e, side, r.s)
			# the pier between two shops is where people lean and sit
			_spot("wall", at + out * 0.42 + along * float(it[3]) * 0.5, atan2(-out.x, -out.z), e, side, r.s)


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
