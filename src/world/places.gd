class_name Places
extends RefCounted
## Story places on the real-street map. Each one is a MapData anchor (a real
## spot in South Bombay) moved onto the nearest footpath, so missions,
## givers and markers always stand on a street. Game names follow the rename
## list; the anchors only fix where things are.

const KERB_H := MapData.KERB_H

## id -> [anchor, offset metres east, offset metres south]
const SPOTS := {
	"adi_chawl": ["girgaon_chawls", 0.0, 0.0],
	"tanvi": ["girgaon_chawls", 8.0, 14.0],
	"tapri": ["girgaon_maidan", 0.0, -30.0],
	"dhol_maidan": ["girgaon_maidan", 25.0, 25.0],
	"zipzap_hub": ["kalbadevi_market", 0.0, 0.0],
	"sea_flat": ["marine_drive_mid", 0.0, 0.0],
	"sea_curve": ["sea_curve", 0.0, 0.0],
	"chowpatty": ["chowpatty", 0.0, 0.0],
	"grant_road": ["grant_road", 0.0, 0.0],
	"market_hall": ["market_hall", 0.0, 0.0],
	"the_terminus": ["the_terminus", 0.0, 0.0],
	"fort_fountain": ["fort_fountain", 0.0, 0.0],
	"waterfront_palace": ["waterfront_palace", 0.0, 0.0],
	"colaba_causeway": ["colaba_causeway", 0.0, 0.0],
	"mills": ["mills", 0.0, 0.0],
	"thana": ["grant_road", 40.0, 30.0],
	"kalbadevi": ["kalbadevi_market", 20.0, 25.0],
	"malabar_hill": ["malabar_hill", 0.0, 0.0],
	"nariman_point": ["nariman_point", 0.0, 0.0],
	"oval_maidan": ["oval_maidan", 0.0, 0.0],
	"azad_maidan": ["azad_maidan", 0.0, 0.0],
	"colaba_tip": ["colaba_tip", 0.0, 0.0],
	"tardeo": ["tardeo", 0.0, 0.0],
	"racecourse": ["racecourse", 0.0, 0.0],
	"haji_ali": ["haji_ali", 0.0, 0.0],
	"byculla": ["byculla", 0.0, 0.0],
	"stadium": ["azad_maidan", -409.0, 20.0],      # the road outside Sagar Stadium
	"kapda_ghat": ["racecourse", 202.0, -51.0],    # the open-air laundry
}

static var _cache := {}


static func has(id: String) -> bool:
	return SPOTS.has(id)


## Footpath point for a place, at kerb height.
static func pos(id: String) -> Vector3:
	if _cache.has(id):
		return _cache[id]
	var map := MapData.get_map()
	var s: Array = SPOTS.get(id, ["girgaon_chawls", 0.0, 0.0])
	var a := map.anchor(s[0]) + Vector3(s[1], 0, s[2])
	var p := _street_point(map, a)
	_cache[id] = p
	return p


## Raw anchor (may be off the street: beach, sea, maidan middle).
static func anchor(id: String) -> Vector3:
	var s: Array = SPOTS.get(id, [id, 0.0, 0.0])
	return MapData.get_map().anchor(s[0]) + Vector3(s[1], 0, s[2])


static func _street_point(map: MapData, a: Vector3) -> Vector3:
	var r := map.nearest_road(a, 150.0)
	if r.is_empty():
		return a + Vector3(0, KERB_H, 0)
	var side: Vector3 = a - r.pos
	side.y = 0.0
	var left := Vector3(r.dir.z, 0, -r.dir.x)
	if side.length() < 0.5 or not map.is_land_at(r.pos + side.normalized() * (map.e_w[r.e] * 0.5 + 1.3)):
		side = left
		if not map.is_land_at(r.pos + side * (map.e_w[r.e] * 0.5 + 1.3)):
			side = -left
	var off: float = map.e_w[r.e] * 0.5 + MapData.FOOT * 0.5
	# not on the other side of a dual road
	if not map.off_road(r.pos + side.normalized() * off, 0.3) and map.off_road(r.pos - side.normalized() * off, 0.3):
		side = -side
	return r.pos + side.normalized() * off + Vector3(0, KERB_H, 0)


## A road lane point near a place and its travel direction, for parking.
static func lane_near(p: Vector3) -> Array:
	var map := MapData.get_map()
	var r := map.nearest_road(p, 150.0)
	if r.is_empty():
		return [p, Vector3.FORWARD]
	var lp := map.lane_point(r.e, 1, 0, r.s)
	return [lp, r.dir]


## A route along the streets from a start point: follows the road graph for
## about `length` metres, preferring to go straight. Points sit on the
## footpath-side lane edge so a runner can use it. Deterministic per seed.
static func street_route(start: Vector3, length: float, seed_value: int, month := 12) -> Array[Vector3]:
	var map := MapData.get_map()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array[Vector3] = []
	var r := map.nearest_road(start, 150.0)
	if r.is_empty():
		out.append(start)
		return out
	var e: int = r.e
	var dir := 1
	var s: float = r.s
	var walked := 0.0
	var guard := 0
	while walked < length and guard < 40:
		guard += 1
		var end := map.edge_length(e) if dir > 0 else 0.0
		var k := s
		while (end - k) * dir > 0.0:
			k = move_toward(k, end, 12.0)
			var p := map.lane_point(e, dir, 0, k)
			if not out.is_empty():
				walked += out[out.size() - 1].distance_to(p)
			out.append(p + Vector3(0, KERB_H, 0))
			if walked >= length:
				return out
		var node := map.e_b[e] if dir > 0 else map.e_a[e]
		var here: Vector2 = map.edge_frame(e, end)[1] * float(dir)
		var best := Vector2i(-1, 0)
		var best_score := -INF
		for ne: Vector2i in map.node_out[node]:
			if ne.x == e or not map.district_open(map.edge_point(ne.x, map.edge_length(ne.x) * 0.5), month):
				continue
			var nd: Vector2 = map.edge_frame(ne.x, 0.0 if ne.y > 0 else map.edge_length(ne.x))[1] * float(ne.y)
			var score := here.dot(nd) + rng.randf() * 0.6
			if score > best_score:
				best_score = score
				best = ne
		if best.x < 0:
			# dead end: turn round and run back up the same street
			dir = -dir
			s = end
			continue
		e = best.x
		dir = best.y
		s = 0.0 if dir > 0 else map.edge_length(e)
	return out


## A street_route moved onto the footpath, for somebody on foot.
static func walk_route(start: Vector3, length: float, seed_value: int, month := 12) -> Array[Vector3]:
	var map := MapData.get_map()
	var out: Array[Vector3] = []
	for p in street_route(start, length, seed_value, month):
		var q := _street_point(map, p)
		if map.in_building(q, 0.2):
			q = p
		if out.is_empty() or out[-1].distance_to(q) > 1.0:
			out.append(q)
	return out


## Random footpath point in the open districts, at least min_d from `from`.
static func random_drop(from: Vector3, min_d: float, max_d: float, month: int, seed_value: int) -> Vector3:
	var map := MapData.get_map()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# only streets within reach, so a bigger map does not make a find rarer
	var near := map.edges_in_rect(Rect2(from.x - max_d, from.z - max_d, max_d * 2.0, max_d * 2.0))
	if near.is_empty():
		return from
	for i in 200:
		var e := near[rng.randi() % near.size()]
		if map.e_rank[e] > 3:
			continue
		var s := rng.randf() * map.edge_length(e)
		var c := map.edge_point(e, s)
		var d := c.distance_to(from)
		if d < min_d or d > max_d or not map.district_open(c, month):
			continue
		var p := _street_point(map, c + Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-5, 5)))
		if map.is_land_at(p) and map.district_open(p, month):
			return p
	return from
