class_name Areas
extends RefCounted
## What each area of the city looks like, from data/map/areas.json: wall,
## trim and roof colours, how much laundry, wire, awning and tree a street
## has, and what stands on its footpaths. tools/osm/build_map.py uses the same
## file to choose and place the buildings, and stores which area each 20 m
## square is in (MapData.areas), so the two always agree.
##
## An area is a Dictionary of the JSON's keys with defaults and the parent's
## rules filled in, and colours turned into Color.

const PATH := "res://data/map/areas.json"
const COLOUR_LISTS := ["walls", "trim", "wood"]

static var _areas := {}          ## id -> rules
static var _clear: Array = []    ## [{x, z, w, d, yaw}] kept free of generated things


static func _load() -> void:
	if not _areas.is_empty():
		return
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	for raw: Dictionary in spec.areas:
		var r: Dictionary = spec.defaults.duplicate(true)
		if raw.has("parent"):
			r.merge(_areas[raw.parent], true)
		var own := raw.duplicate(true)
		for k: String in COLOUR_LISTS:
			if own.has(k):
				own[k] = own[k].map(func(h: String) -> Color: return Color(h))
		r.merge(own, true)
		for k: String in COLOUR_LISTS:
			if r[k][0] is String:
				r[k] = r[k].map(func(h: String) -> Color: return Color(h))
		for k: String in ["roof", "brick"]:
			r[k] = Color(r.get(k, "#8a4a38"))
		_areas[raw.id] = r
	_clear = spec.get("clear", [])


static func ids() -> Array:
	_load()
	return _areas.keys()


static func rules(id: String) -> Dictionary:
	_load()
	return _areas[id]


## Rules at a world point.
static func at(x: float, z: float) -> Dictionary:
	_load()
	return _areas[MapData.get_map().area_id(x, z)]


## True inside a "clear" rectangle of areas.json: a hand-built place stands
## there, so generated buildings, trees, poles and stalls stay out.
static func is_clear(x: float, z: float, pad := 0.0) -> bool:
	_load()
	for c: Dictionary in _clear:
		var q := Vector2(x - c.x, z - c.z).rotated(float(c.get("yaw", 0.0)))
		if absf(q.x) < c.w * 0.5 + pad and absf(q.y) < c.d * 0.5 + pad:
			return true
	return false


## A building's wall colour: from its area's list and its own seed, so the
## far shell and the near building always match.
static func wall(ar: Dictionary, seed_v: int) -> Color:
	return limewash(_wall(ar, seed_v))


## Old lime plaster in the evening: greys and pale creams lean to ochre, as on
## the painted lane; walls with a colour of their own keep it.
static func limewash(c: Color) -> Color:
	var v := c.v
	var k := 0.5 * clampf(1.0 - c.s / 0.34, 0.0, 1.0)
	return c.lerp(Color(v * 1.08, v * 0.86, v * 0.54), k)


## Woodwork and trim after years of soot: pale trim goes the colour of old
## putty and brown goes to charcoal (a true brown turns red at dusk). Painted
## greens and blues stay.
static func sooty(c: Color) -> Color:
	if c.s < 0.25:
		return c.lerp(Color(0.40, 0.37, 0.34), 0.5)
	var brown := c.h < 0.12 or c.h > 0.95
	return c.lerp(Color(0.17, 0.165, 0.17), 0.72 if brown else 0.25)


static func _wall(ar: Dictionary, seed_v: int) -> Color:
	var h := hash(seed_v)
	var c: Color = ar.walls[h % ar.walls.size()]
	return shade(c, 0.93 + 0.12 * float((h >> 8) & 0xFF) / 255.0)


static func shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)
