class_name StreetKit
extends RefCounted
## Street dressing rules: what one street looks like, from its district, its
## road class and a per-street seed, so every street is different but the
## same street always looks the same (research/realism/realism-plan.md 7b).
##
## Which kit an area uses is `kit` in data/map/areas.json.
##
## A kit picks the road surface, footpath surface, kerb paint, centre and
## edge markings, lamp style, how often trees, lamps and bollards come, open
## gutters, and the density of wear decals (patches, potholes, manholes, oil
## and paan stains, monsoon puddles). CityCell asks for one kit per edge.
##
## District character:
##   colaba   wide paver footpaths, black-yellow kerbs, cast-iron lamps, trees
##   fort     Shahabad stone and basalt-sett lanes, black-white kerbs, bollards
##   girgaon  patched tar, red-tile shop fronts, open gutters, tube lights on
##            poles, potholes and puddles, side lanes with no markings at all
##   mill     white-topped concrete mains, mud edges, broken kerbs, sodium lamps
##   bazaar   Kalbadevi and round it: worn grey slabs, no trees, open gutters
##   maidan   smooth tar, painted kerbs, wide pavers, tall lamps
##   hill     clean dark tar, narrow pavers, black and yellow kerbs, few lamps
##   seafront the coast road: smooth new tar, white edge lines, tall deco lamps

const DISTRICTS := ["mill", "girgaon", "fort", "colaba"]

## Per district: option lists the kit draws from. Surfaces are atlas tiles;
## colours tint the near-white ground tiles.
const RULES := {
	"colaba": {
		"road": [["asphalt_new", Color(0.50, 0.49, 0.50)], ["asphalt", Color(0.54, 0.53, 0.53)], ["asphalt_faded", Color(0.52, 0.51, 0.50)]],
		"foot": [["pavers", Color(0.86, 0.82, 0.78)], ["pavers", Color(0.80, 0.70, 0.64)], ["paving", Color(0.80, 0.74, 0.68)], ["shahabad", Color(0.90, 0.86, 0.80)]],
		"kerb": ["kerb", "kerb", "kerb_wb"],
		"centre": ["dash", "dash", "double_yellow"],
		"lamp": ["victorian", "victorian", "modern"],
		"lamp_chance": 0.6, "bollard": 0.2, "gutter": 0.0,
		"patch": 0.15, "pothole": 0.03, "manhole": 0.35, "stain": 0.25, "puddle": 0.05, "paan": 0.1,
	},
	"fort": {
		"road": [["asphalt", Color(0.53, 0.52, 0.52)], ["asphalt_faded", Color(0.55, 0.53, 0.52)], ["asphalt_patch", Color(0.52, 0.51, 0.50)]],
		"lane_road": [["cobble", Color(0.78, 0.76, 0.76)], ["cobble", Color(0.70, 0.68, 0.70)], ["asphalt_patch", Color(0.52, 0.51, 0.50)]],
		"foot": [["shahabad", Color(0.88, 0.84, 0.76)], ["shahabad", Color(0.80, 0.78, 0.74)], ["concrete_foot", Color(0.80, 0.78, 0.74)], ["pavers", Color(0.82, 0.78, 0.74)]],
		"kerb": ["kerb_wb", "kerb_wb", "kerb", "kerb_plain"],
		"centre": ["dash", "faded_dash", "solid"],
		"lamp": ["victorian", "victorian", "modern"],
		"lamp_chance": 0.55, "bollard": 0.45, "gutter": 0.1,
		"patch": 0.25, "pothole": 0.06, "manhole": 0.4, "stain": 0.3, "puddle": 0.08, "paan": 0.25,
	},
	"girgaon": {
		"road": [["asphalt_patch", Color(0.52, 0.51, 0.50)], ["asphalt_faded", Color(0.56, 0.54, 0.52)], ["asphalt", Color(0.52, 0.51, 0.51)], ["asphalt_patch", Color(0.48, 0.47, 0.46)]],
		"lane_road": [["asphalt_patch", Color(0.50, 0.49, 0.48)], ["concrete_road", Color(0.74, 0.72, 0.68)], ["asphalt_faded", Color(0.56, 0.54, 0.52)]],
		"foot": [["tiles_red", Color(0.70, 0.64, 0.62)], ["concrete_foot", Color(0.78, 0.72, 0.66)], ["paving", Color(0.74, 0.68, 0.62)], ["pavers", Color(0.78, 0.66, 0.58)]],
		"kerb": ["kerb", "kerb_plain", "kerb_rw", "kerb_plain"],
		"centre": ["faded_dash", "none", "dash"],
		"lamp": ["tube", "tube", "modern"],
		"lamp_chance": 0.45, "bollard": 0.05, "gutter": 0.55,
		"patch": 0.55, "pothole": 0.22, "manhole": 0.3, "stain": 0.5, "puddle": 0.3, "paan": 0.6,
	},
	"mill": {
		"road": [["concrete_road", Color(0.76, 0.74, 0.70)], ["asphalt_faded", Color(0.56, 0.54, 0.52)], ["asphalt_patch", Color(0.50, 0.49, 0.48)]],
		"lane_road": [["asphalt_patch", Color(0.50, 0.48, 0.46)], ["mud", Color(0.70, 0.62, 0.54)], ["concrete_road", Color(0.70, 0.68, 0.64)]],
		"foot": [["concrete_foot", Color(0.74, 0.70, 0.66)], ["mud", Color(0.80, 0.72, 0.64)], ["paving", Color(0.70, 0.64, 0.58)]],
		"kerb": ["kerb_plain", "kerb_plain", "kerb", "kerb_rw"],
		"centre": ["none", "faded_dash", "dash"],
		"lamp": ["sodium", "sodium", "tube"],
		"lamp_chance": 0.4, "bollard": 0.0, "gutter": 0.4,
		"patch": 0.45, "pothole": 0.3, "manhole": 0.2, "stain": 0.55, "puddle": 0.35, "paan": 0.3,
	},
	"bazaar": {
		"road": [["asphalt_patch", Color(0.50, 0.49, 0.48)], ["asphalt_faded", Color(0.55, 0.53, 0.51)], ["concrete_road", Color(0.70, 0.68, 0.65)]],
		"lane_road": [["shahabad", Color(0.66, 0.65, 0.63)], ["concrete_road", Color(0.66, 0.64, 0.61)], ["asphalt_patch", Color(0.48, 0.47, 0.46)], ["pavers", Color(0.66, 0.63, 0.60)]],
		"foot": [["shahabad", Color(0.74, 0.72, 0.68)], ["concrete_foot", Color(0.72, 0.68, 0.63)], ["paving", Color(0.70, 0.66, 0.61)]],
		"kerb": ["kerb_plain", "kerb_plain", "kerb_plain", "kerb"],
		"centre": ["none", "faded_dash"],
		"lamp": ["tube", "tube", "sodium"],
		"lamp_chance": 0.35, "bollard": 0.0, "gutter": 0.7,
		"patch": 0.5, "pothole": 0.25, "manhole": 0.45, "stain": 0.5, "puddle": 0.35, "paan": 0.8,
	},
	"maidan": {
		"road": [["asphalt_new", Color(0.48, 0.47, 0.48)], ["asphalt", Color(0.52, 0.51, 0.51)]],
		"foot": [["pavers", Color(0.84, 0.80, 0.76)], ["shahabad", Color(0.88, 0.84, 0.77)], ["pavers", Color(0.78, 0.68, 0.62)]],
		"kerb": ["kerb_wb", "kerb", "kerb"],
		"centre": ["dash", "solid", "double_yellow"],
		"lamp": ["deco", "modern", "victorian"],
		"lamp_chance": 0.7, "bollard": 0.1, "gutter": 0.0,
		"patch": 0.1, "pothole": 0.02, "manhole": 0.3, "stain": 0.2, "puddle": 0.05, "paan": 0.1,
	},
	"hill": {
		"road": [["asphalt_new", Color(0.44, 0.43, 0.44)], ["asphalt_new", Color(0.48, 0.47, 0.47)]],
		"foot": [["pavers", Color(0.76, 0.72, 0.66)], ["pavers", Color(0.70, 0.62, 0.56)], ["shahabad", Color(0.78, 0.76, 0.70)]],
		"kerb": ["kerb", "kerb", "kerb_wb"],
		"centre": ["dash", "double_yellow"],
		"lamp": ["modern", "victorian"],
		"lamp_chance": 0.3, "bollard": 0.0, "gutter": 0.0,
		"patch": 0.08, "pothole": 0.02, "manhole": 0.2, "stain": 0.1, "puddle": 0.1, "paan": 0.02,
	},
	"seafront": {
		"road": [["asphalt_new", Color(0.47, 0.46, 0.47)], ["asphalt_new", Color(0.50, 0.49, 0.50)]],
		"foot": [["shahabad", Color(0.90, 0.86, 0.80)], ["paving", Color(0.80, 0.74, 0.68)]],
		"kerb": ["kerb", "kerb_wb"],
		"centre": ["dash", "solid"],
		"lamp": ["deco", "deco"],
		"lamp_chance": 1.0, "bollard": 0.0, "gutter": 0.0,
		"patch": 0.05, "pothole": 0.0, "manhole": 0.25, "stain": 0.15, "puddle": 0.04, "paan": 0.05,
	},
}

## Lamp looks: pole colour, pole height, arm length, head size, head colour.
const LAMPS := {
	"modern": [Color(0.35, 0.36, 0.36), 7.0, 1.8, Vector3(0.5, 0.18, 0.5), Color(1.0, 0.85, 0.55)],
	"victorian": [Color(0.12, 0.16, 0.14), 4.2, 0.0, Vector3(0.36, 0.5, 0.36), Color(1.0, 0.90, 0.66)],
	"deco": [Color(0.78, 0.78, 0.74), 9.0, 2.6, Vector3(0.7, 0.16, 0.36), Color(1.0, 0.92, 0.78)],
	"tube": [Color(0.42, 0.40, 0.36), 6.0, 1.1, Vector3(0.9, 0.06, 0.1), Color(0.92, 0.98, 1.0)],
	"sodium": [Color(0.40, 0.40, 0.38), 8.0, 2.2, Vector3(0.6, 0.16, 0.3), Color(1.0, 0.66, 0.30)],
}

## Metres one atlas tile covers, per surface (real paver, tile and slab sizes).
const TILE_M := {"pavers": 1.0, "tiles_red": 1.0, "shahabad": 2.4, "cobble": 1.4, "concrete_foot": 2.0,
	"paving": 2.0, "mud": 3.0, "concrete_road": 4.5, "asphalt": 4.0, "asphalt_new": 4.0, "asphalt_faded": 4.0, "asphalt_patch": 5.0}

static var _cache := {}


static func tile_m(tile: String) -> Vector2:
	var m: float = TILE_M.get(tile, 2.0)
	return Vector2(m, m)


static func clear_cache() -> void:
	_cache.clear()


## City dust on a road or footpath colour: anything paler than `most` comes
## down to it, a little towards violet grey, as on the painted lane.
static func _worn(c: Color, most: float) -> Color:
	var k := minf(1.0, most / maxf(c.get_luminance(), 0.01))
	return Color(c.r * k, c.g * k, c.b * k).lerp(Color(most * 0.96, most * 0.9, most * 0.95), 0.35 * (1.0 - k) * 2.0)


## The kit for edge e of the map. Pure function of the map data and e.
static func for_edge(map: MapData, e: int) -> Dictionary:
	if _cache.has(e):
		return _cache[e]
	var mid := map.edge_point(e, map.edge_length(e) * 0.5)
	var rank: int = map.e_rank[e]
	var area := Areas.at(mid.x, mid.z)
	var district: String = area.kit
	if rank <= 1 and _on_sea(map, e):
		district = "seafront"
	var rules: Dictionary = RULES.get(district, RULES["girgaon"])
	# one look per real street, so it runs on past each junction
	var h := _hash(100000 + map.e_street[e]) if map.e_street[e] >= 0 else _hash(e)
	var lane := rank >= 3
	var roads: Array = rules.get("lane_road", rules.road) if lane else rules.road
	var road: Array = roads[_pick(h, 0, roads.size())]
	var foot: Array = rules.foot[_pick(h, 1, rules.foot.size())]
	var centre: String = rules.centre[_pick(h, 2, rules.centre.size())]
	if lane:
		centre = "none"             # Mumbai side lanes mostly have no paint at all
	var k := {
		"district": district,
		"road_tile": road[0], "road_col": _worn(road[1], 0.47) * _jitter(h, 3, 0.05),
		"foot_tile": foot[0], "foot_col": _worn(foot[1], 0.70) * _jitter(h, 4, 0.05),
		"kerb_tile": rules.kerb[_pick(h, 5, rules.kerb.size())],
		"centre": centre,
		"edge_lines": district == "seafront" or (district == "colaba" and rank <= 1),
		"lamp": rules.lamp[_pick(h, 6, rules.lamp.size())],
		"lamp_chance": float(rules.lamp_chance) * (1.0 if rank <= 1 else 0.6),
		"tree": float(area.tree) * (0.7 + 0.6 * _unit(h, 7)),
		"tree_kind": area.tree_kind,
		"sea_wall": bool(area.sea_wall),
		"bollard": float(rules.bollard),
		"gutter": _unit(h, 8) < float(rules.gutter) and rank >= 1,
		"seed": _hash(e),
	}
	# wear densities per 20 m piece, scaled by a per-street "upkeep" roll so
	# one street of a district is freshly resurfaced and the next is a mess
	var upkeep := 0.4 + 1.2 * _unit(h, 9)
	for key in ["patch", "pothole", "manhole", "stain", "puddle", "paan"]:
		k[key] = float(rules[key]) * (upkeep if key != "manhole" else 1.0)
	_cache[e] = k
	return k


## Short signature of the look, for tests: adjacent streets should differ.
static func signature(k: Dictionary) -> String:
	return "%s|%s|%s|%s|%s" % [k.road_tile, k.foot_tile, k.kerb_tile, k.centre, k.lamp]


static func lamp_spec(style: String) -> Array:
	return LAMPS.get(style, LAMPS["modern"])


static func _on_sea(map: MapData, e: int) -> bool:
	var L := map.edge_length(e)
	var hits := 0
	for t in [0.25, 0.5, 0.75]:
		var fr := map.edge_frame(e, L * t)
		var p: Vector2 = fr[0]
		var side := Vector2(-fr[1].y, fr[1].x)
		for sgn: float in [-1.0, 1.0]:
			for d in [14.0, 24.0, 34.0]:
				var q: Vector2 = p + side * sgn * d
				var g := map.ground_at(q.x, q.y)
				if g == MapData.G.SEA or g == MapData.G.WATER:
					hits += 1
					break
	return hits >= 2


static func _hash(e: int) -> int:
	return hash(e * 2654435761 + 97)


static func _unit(h: int, salt: int) -> float:
	return float(hash(h + salt * 7919) & 0xFFFF) / 65535.0


static func _pick(h: int, salt: int, n: int) -> int:
	return int(_unit(h, salt) * n) % n


static func _jitter(h: int, salt: int, amt: float) -> float:
	return 1.0 - amt + 2.0 * amt * _unit(h, salt)
