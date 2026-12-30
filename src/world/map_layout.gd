class_name MapLayout
extends RefCounted
## What is where on the Seven Islands map. Pure functions, read by the block
## generator, the streamer, traffic, crowds, missions and the minimap.
##
## The map is 8 x 20 blocks (1.6 km west to east, 4 km north to south), split
## into 100 m lots (16 x 40). x grows east, z grows south. The sea is west.
## Districts open by story month:
##   blocks z 0..4   mill district        September (9)
##   blocks z 5..9   Girgaon + Marine Dr  June (6), open from the start
##   blocks z 10..14 market + Fort        July (7)
##   blocks z 15..19 Colaba + waterfront  August (8)
##
## Lot kinds: sea, beach, seafront, chawl, maidan, rail, station, market,
## fort, colaba, mill. Real places use the rename list's invented names.

const LOT := 100.0
const START_MONTH := 6
const LAND_KINDS_EXCLUDED := ["sea", "beach"]

const DISTRICTS := {
	"mill": {"name": "Mill District", "month": 9, "rows": Vector2i(0, 4)},
	"girgaon": {"name": "Girgaon & Marine Drive", "month": 6, "rows": Vector2i(5, 9)},
	"fort": {"name": "Market & Fort", "month": 7, "rows": Vector2i(10, 14)},
	"colaba": {"name": "Colaba", "month": 8, "rows": Vector2i(15, 19)},
}

## Island Rail: one invented line along lot column 14 (x = 1400..1500).
const RAIL_X := 1450.0
const STATIONS := [
	{"id": "mill_gate", "name": "Mill Gate", "z": 350.0},
	{"id": "lalwadi", "name": "Lalwadi", "z": 850.0},
	{"id": "girgaon_halt", "name": "Girgaon Halt", "z": 1250.0},
	{"id": "kandewadi", "name": "Bhuleshwar Road", "z": 1750.0},
	{"id": "market", "name": "Market Lane", "z": 2350.0},
	{"id": "terminus", "name": "The Terminus", "z": 2850.0},
]


static func district_of_row(block_z: int) -> String:
	for k in DISTRICTS:
		var r: Vector2i = DISTRICTS[k].rows
		if block_z >= r.x and block_z <= r.y:
			return k
	return "girgaon"


static func district_of(b: Vector2i) -> String:
	return district_of_row(b.y)


static func district_at(p: Vector3) -> String:
	return district_of(CityLayout.block_of(p))


static func district_month(d: String) -> int:
	return DISTRICTS[d].month


static func block_unlocked(b: Vector2i, month: int) -> bool:
	if b.x < 0 or b.y < 0 or b.x >= CityLayout.BLOCKS_X or b.y >= CityLayout.BLOCKS_Z:
		return false
	return district_month(district_of(b)) <= month


## A block worth streaming: unlocked and with at least one land lot.
static func block_loadable(b: Vector2i, month: int) -> bool:
	if not block_unlocked(b, month):
		return false
	for dz in 2:
		for dx in 2:
			if is_land(lot_kind(Vector2i(b.x * 2 + dx, b.y * 2 + dz))):
				return true
	return false


static func is_land(kind: String) -> bool:
	return not LAND_KINDS_EXCLUDED.has(kind)


static func lot_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / LOT), floori(p.z / LOT))


## Kind of the 100 m lot at lot coordinates (0..15, 0..39). Out of range = sea.
static func lot_kind(lot: Vector2i) -> String:
	if lot.x < 0 or lot.y < 0 or lot.x >= CityLayout.LOTS_X or lot.y >= CityLayout.LOTS_Z:
		return "sea"
	var row := lot.y
	var col := lot.x
	var d := district_of_row(row / 2)
	# coastline: first land column per district (the sea is west)
	var coast := 3
	match d:
		"mill": coast = 2
		"girgaon": coast = 3
		"fort": coast = 4
		"colaba": coast = 5
	if col < coast:
		if d == "girgaon" and col == coast - 1 and row == 10:
			return "beach"       # Chowpatty, north end of the sea curve
		return "sea"
	if d == "colaba" and col >= 13:
		return "sea"             # harbour side of the peninsula
	if col == 14 and row < 30:
		for s in STATIONS:
			if floori(s.z / LOT) == row:
				return "station"
		return "rail"
	match d:
		"girgaon":
			if col == coast:
				return "seafront"
			if lot == Vector2i(6, 16) or lot == Vector2i(10, 12):
				return "maidan"
			return "chawl"
		"fort":
			if col == coast:
				return "seafront"
			if col == 5 and row >= 22 and row <= 25:
				return "maidan"
			return "market" if row < 24 else "fort"
		"colaba":
			return "seafront" if col == coast else "colaba"
		"mill":
			return "chawl" if col == coast else "mill"
	return "chawl"


static func lot_kind_at(p: Vector3) -> String:
	return lot_kind(lot_of(p))


## Whether a road segment exists. axis 0 roads run along x at z = line;
## axis 1 roads run along z at x = line. `along` is the travel coordinate.
## A segment exists if at least one of the two lots beside it is land.
static func road_exists(axis: int, line: float, along: float) -> bool:
	var a := floori(along / LOT)
	var l := roundi(line / LOT)
	var k1: String
	var k2: String
	if axis == 0:
		k1 = lot_kind(Vector2i(a, l - 1))
		k2 = lot_kind(Vector2i(a, l))
	else:
		k1 = lot_kind(Vector2i(l - 1, a))
		k2 = lot_kind(Vector2i(l, a))
	return is_land(k1) or is_land(k2)


## Road segment exists and the land beside it is open this month.
static func road_open(axis: int, line: float, along: float, month: int) -> bool:
	if along < 0.0 or along > CityLayout.world_extent(axis):
		return false
	if line <= 0.0 or line >= CityLayout.world_extent(1 - axis):
		return false                     # the map's edge roads are half outside
	if not road_exists(axis, line, along):
		return false
	var p := Vector3(along, 0, line) if axis == 0 else Vector3(line, 0, along)
	var b1 := CityLayout.block_of(p + Vector3(-1, 0, -1))
	var b2 := CityLayout.block_of(p + Vector3(1, 0, 1))
	# both sides open, so roads on a district border stay closed
	return block_unlocked(b1, month) and block_unlocked(b2, month)


## True if a walking or driving position is inside the open map.
static func position_open(p: Vector3, month: int) -> bool:
	if not CityLayout.in_world(p):
		return false
	return block_unlocked(CityLayout.block_of(p), month) and lot_kind_at(p) != "sea" or _on_open_road(p, month)


static func _on_open_road(p: Vector3, month: int) -> bool:
	var lx := roundf(p.x / LOT) * LOT
	var lz := roundf(p.z / LOT) * LOT
	if absf(p.x - lx) < CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH:
		return road_open(1, lx, p.z, month)
	if absf(p.z - lz) < CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH:
		return road_open(0, lz, p.x, month)
	return false


## Open area (min and max x/z) for a month, used for the district walls.
static func open_rect(month: int) -> Rect2:
	var r := Rect2()
	var first := true
	for k in DISTRICTS:
		if DISTRICTS[k].month > month:
			continue
		var rows: Vector2i = DISTRICTS[k].rows
		var rr := Rect2(0, rows.x * CityLayout.BLOCK, CityLayout.WORLD_X, (rows.y - rows.x + 1) * CityLayout.BLOCK)
		r = rr if first else r.merge(rr)
		first = false
	return r


## Named places. Generator places hero props here; missions and the map use them.
static func landmarks() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"id": "adi_chawl", "name": "Shanti Niwas chawl", "kind": "home", "pos": Vector3(509, 0, 1340)},
		{"id": "chowpatty", "name": "Chowpatty beach", "kind": "beach", "pos": Vector3(250, 0, 1050)},
		{"id": "sea_curve", "name": "The sea curve (Marine Drive)", "kind": "promenade", "pos": Vector3(291, 0, 1500)},
		{"id": "tapri", "name": "Pandu-kaka's tapri", "kind": "stall", "pos": Vector3(650, 0, 1409)},
		{"id": "dhol_maidan", "name": "Khadilkar maidan", "kind": "maidan", "pos": Vector3(650, 0, 1609)},
		{"id": "zipzap_hub", "name": "ZipZap dark store", "kind": "shop", "pos": Vector3(891, 0, 1250)},
		{"id": "gully_maidan", "name": "Lane cricket ground", "kind": "maidan", "pos": Vector3(1050, 0, 1209)},
	]
	for s in STATIONS:
		out.append({"id": s.id, "name": s.name, "kind": "station", "pos": Vector3(RAIL_X, 0, s.z)})
	return out


static func landmark(id: String) -> Dictionary:
	for l in landmarks():
		if l.id == id:
			return l
	return {}


static func landmark_pos(id: String) -> Vector3:
	var l := landmark(id)
	return l.pos if not l.is_empty() else Vector3.ZERO
