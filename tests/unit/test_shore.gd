extends GutTest
## The sea cannot be got into: invisible walls along every water's edge, a
## closed district still drawn as land, and boats with fishers out in the bay.


## Every place in the cell where a land pixel meets the sea has a wall on it.
func _unwalled(c: Vector2i) -> Array:
	var map := MapData.get_map()
	var cell: Node3D = CityCell.generate(c, 71995)
	var body := cell.get_node_or_null("Shore") as StaticBody3D
	var o := CityCell.origin(c)
	var boxes: Array = []
	if body:
		assert_eq(body.collision_layer, CityCell.SHORE_LAYER)
		for cs: CollisionShape3D in body.get_children():
			var s: Vector3 = (cs.shape as BoxShape3D).size
			boxes.append(AABB(cs.position - s * 0.5, s))
	var edges := 0
	var bad: Array = []
	var n := int(MapData.CELL / map.res)
	for j in n:
		for i in n:
			var p := o + Vector3((i + 0.5) * map.res, 0, (j + 0.5) * map.res)
			if not map.is_land_at(p):
				continue
			for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				if map.is_land_at(p + d * map.res):
					continue
				edges += 1
				var e := p - o + d * map.res * 0.5 + Vector3(0, 0.5, 0)
				if not boxes.any(func(b: AABB) -> bool: return b.has_point(e)):
					bad.append(e)
	cell.free()
	assert_gt(edges, 0, "a coast cell")
	return bad


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(p.x / MapData.CELL), int(p.y / MapData.CELL))


func test_sea_front_and_beach_are_walled() -> void:
	for p: Vector2 in [Vector2(1162, 4470), Vector2(903, 4144)]:
		assert_eq(_unwalled(_cell_of(p)).size(), 0, str(p))


func test_a_closed_district_is_drawn_as_land() -> void:
	var s := BlockStreamer
	var was := [s.real_map, s.month, s.blocks]
	var map := MapData.get_map()
	s.real_map = true
	s.blocks = Vector2i(ceili(map.size.x / MapData.CELL), ceili(map.size.y / MapData.CELL))
	s.month = 6
	s._land_cache.clear()
	var here := _cell_of(Vector2(1700, 4735))
	var south := here + Vector2i(0, 2)   # wholly in Fort, shut until July
	assert_false(s._cell_loadable(south), "not walkable yet")
	assert_true(s._far(here).has(south), "but drawn")
	s.real_map = was[0]
	s.month = was[1]
	s.blocks = was[2]
	s._land_cache.clear()


func test_fishing_boats_sit_on_open_water() -> void:
	var f := FishingBoats.new()
	add_child_autofree(f)
	assert_gt(f.boats.size(), 3)
	for b in f.boats:
		assert_false(MapData.get_map().is_land_at(b.position), b.name)
		assert_not_null(b.get_node_or_null("Crew"), "someone aboard")


## Where grass lies between the road and the water the road's promenade never
## reaches the edge, so the Sea Curve's own line carries the wall there.
func test_sea_curve_wall_has_no_gap_at_the_beach_end() -> void:
	var map := MapData.get_map()
	var n := 0
	for c: Vector2i in [_cell_of(Vector2(985, 4300)), _cell_of(Vector2(1020, 4340))]:
		n += CityCell._sea_curve_gaps(map, c, CityCell.origin(c)).size()
	assert_gt(n, 2, "stretches filled in")
