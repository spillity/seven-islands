class_name CityLayout
extends RefCounted
## The street grid shared by blocks, traffic, NPCs and bots. Pure functions.
##
## Roads run every ROAD_SPACING metres along both axes, from 0 to the world
## edge. India drives on the left, so lanes sit left of the centre line.

const BLOCK := 200.0
const BLOCKS_X := 8              ## west to east, 1.6 km
const BLOCKS_Z := 20             ## north to south, 4 km
const WORLD_X := BLOCK * BLOCKS_X
const WORLD_Z := BLOCK * BLOCKS_Z
const LOTS_X := 16
const LOTS_Z := 40
const ROAD_SPACING := 100.0
const ROAD_HALF := 7.0           ## carriageway half width (2 lanes each way)
const WALK_WIDTH := 4.0          ## footpath width
const KERB_H := 0.15
const LANE_OFFSETS := [1.75, 5.25]   ## inner, outer lane centre from the centre line
const WALK_OFFSET := ROAD_HALF + WALK_WIDTH * 0.5  ## footpath centre from road centre
const STOP_BACK := ROAD_HALF + WALK_WIDTH + 1.0     ## stop line distance before a junction centre
const SIGNAL_CYCLE := 20.0


## Number of road lines crossing axis: axis 0 roads run along x, so their
## fixed coordinate is z.
static func road_count(axis: int) -> int:
	return int(world_extent(1 - axis) / ROAD_SPACING) + 1


## World length along x (axis 0) or z (axis 1).
static func world_extent(axis: int) -> float:
	return WORLD_X if axis == 0 else WORLD_Z


## Coordinate of road line i (0..road_count-1).
static func road_coord(i: int) -> float:
	return i * ROAD_SPACING


static func nearest_road(c: float, extent := WORLD_Z) -> float:
	return clampf(roundf(c / ROAD_SPACING) * ROAD_SPACING, 0.0, extent)


static func block_of(pos: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(pos.x / BLOCK), 0, BLOCKS_X - 1), clampi(floori(pos.z / BLOCK), 0, BLOCKS_Z - 1))


static func block_origin(b: Vector2i) -> Vector3:
	return Vector3(b.x * BLOCK, 0.0, b.y * BLOCK)


static func in_world(p: Vector3, margin := 0.0) -> bool:
	return p.x >= -margin and p.z >= -margin and p.x <= WORLD_X + margin and p.z <= WORLD_Z + margin


## Left-of-travel unit normal for direction d on the ground plane.
static func left_of(d: Vector3) -> Vector3:
	return Vector3.UP.cross(d).normalized()


## World position of a lane point. axis 0 = road runs along x (fixed z = line),
## axis 1 = road runs along z (fixed x = line). dir = +1/-1. along = travel coordinate.
static func lane_point(axis: int, line: float, dir: int, lane: int, along: float) -> Vector3:
	var off: float = LANE_OFFSETS[lane]
	if axis == 0:
		return Vector3(along, 0.0, line - dir * off)
	return Vector3(line + dir * off, 0.0, along)


static func axis_dir(axis: int, dir: int) -> Vector3:
	return Vector3(dir, 0, 0) if axis == 0 else Vector3(0, 0, dir)


## Signal state at a junction: true if traffic along `axis` may go.
## Junctions are offset so the city does not all switch at once.
static func is_green(axis: int, jx: float, jz: float, t: float) -> bool:
	var offset := fmod((jx * 0.037 + jz * 0.053), 1.0) * SIGNAL_CYCLE
	var ph := fposmod(t + offset, SIGNAL_CYCLE)
	if axis == 0:
		return ph < SIGNAL_CYCLE * 0.45
	return ph >= SIGNAL_CYCLE * 0.5 and ph < SIGNAL_CYCLE * 0.95


## Point on the footpath loop around the lot whose min corner is (lx, lz).
## The loop is a rectangle WALK_OFFSET inside the lot's surrounding road lines.
## u runs 0..1 around the loop (clockwise seen from above).
static func lot_loop_point(lot_min: Vector2, u: float) -> Vector3:
	var a := lot_min + Vector2(WALK_OFFSET, WALK_OFFSET)
	var side := ROAD_SPACING - 2.0 * WALK_OFFSET
	var d := fposmod(u, 1.0) * side * 4.0
	if d < side:
		return Vector3(a.x + d, KERB_H, a.y)
	d -= side
	if d < side:
		return Vector3(a.x + side, KERB_H, a.y + d)
	d -= side
	if d < side:
		return Vector3(a.x + side - d, KERB_H, a.y + side)
	d -= side
	return Vector3(a.x, KERB_H, a.y + side - d)


static func lot_loop_length() -> float:
	return (ROAD_SPACING - 2.0 * WALK_OFFSET) * 4.0


static func lot_min_of(pos: Vector3) -> Vector2:
	return Vector2(clampf(floorf(pos.x / ROAD_SPACING), 0, LOTS_X - 1) * ROAD_SPACING,
		clampf(floorf(pos.z / ROAD_SPACING), 0, LOTS_Z - 1) * ROAD_SPACING)


## Nearest loop parameter u on a lot loop to point p.
static func lot_loop_u(lot_min: Vector2, p: Vector3) -> float:
	var best := 0.0
	var best_d := INF
	for i in 400:
		var u := i / 400.0
		var d := lot_loop_point(lot_min, u).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = u
	return best
