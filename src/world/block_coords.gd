class_name BlockCoords
extends RefCounted
## Which blocks must be loaded for a player cell. Pure logic, unit tested.

## Near ring: up to 3x3 full blocks around the cell, clipped to the world.
static func near_set(cell: Vector2i, blocks: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var b := cell + Vector2i(dx, dz)
			if b.x >= 0 and b.y >= 0 and b.x < blocks.x and b.y < blocks.y:
				out.append(b)
	return out


## Far ring: the 5x5 around the cell minus the near 3x3, clipped to the world.
static func far_set(cell: Vector2i, blocks: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			if absi(dx) <= 1 and absi(dz) <= 1:
				continue
			var b := cell + Vector2i(dx, dz)
			if b.x >= 0 and b.y >= 0 and b.x < blocks.x and b.y < blocks.y:
				out.append(b)
	return out


static func block_id(b: Vector2i) -> String:
	return "%d_%d" % [b.x, b.y]


static func block_seed(b: Vector2i, world_seed: int) -> int:
	return hash(Vector3i(b.x, b.y, world_seed))
