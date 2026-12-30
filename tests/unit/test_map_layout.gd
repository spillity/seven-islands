extends GutTest
## Map layout: districts, coast, roads and landmarks agree with each other.


func test_june_district_open_from_the_start():
	for z in range(5, 10):
		assert_true(MapLayout.block_unlocked(Vector2i(3, z), 6), "girgaon row %d open in June" % z)
	assert_false(MapLayout.block_unlocked(Vector2i(3, 4), 6), "mill district locked in June")
	assert_false(MapLayout.block_unlocked(Vector2i(3, 10), 6), "fort locked in June")
	assert_true(MapLayout.block_unlocked(Vector2i(3, 10), 7), "fort opens in July")
	assert_true(MapLayout.block_unlocked(Vector2i(3, 19), 8), "colaba opens in August")
	assert_true(MapLayout.block_unlocked(Vector2i(3, 0), 9), "mills open in September")


func test_sea_is_west_and_marine_drive_is_on_land():
	assert_eq(MapLayout.lot_kind(Vector2i(0, 14)), "sea")
	assert_eq(MapLayout.lot_kind(Vector2i(2, 14)), "sea")
	assert_eq(MapLayout.lot_kind(Vector2i(3, 14)), "seafront")
	assert_eq(MapLayout.lot_kind(Vector2i(2, 10)), "beach", "Chowpatty")
	assert_eq(MapLayout.lot_kind(Vector2i(5, 13)), "chawl")
	assert_true(MapLayout.road_exists(1, 300.0, 1500.0), "Marine Drive exists")
	assert_false(MapLayout.road_exists(1, 200.0, 1500.0), "no road in the sea")
	assert_false(MapLayout.road_exists(0, 1500.0, 150.0), "no cross street in the sea")


func test_border_and_edge_roads_are_closed():
	assert_false(MapLayout.road_open(0, 1000.0, 600.0, 6), "north border road closed in June")
	assert_false(MapLayout.road_open(0, 2000.0, 600.0, 6), "south border road closed in June")
	assert_true(MapLayout.road_open(0, 1200.0, 600.0, 6))
	assert_false(MapLayout.road_open(1, 1600.0, 1500.0, 12), "east edge road is half outside the map")


func test_loadable_blocks_skip_open_sea():
	assert_false(MapLayout.block_loadable(Vector2i(0, 7), 12), "all-sea block not streamed")
	assert_true(MapLayout.block_loadable(Vector2i(1, 7), 6), "coast block streamed")
	assert_false(MapLayout.block_loadable(Vector2i(4, 12), 6), "locked block not streamed")


func test_landmarks_sit_on_land_or_beach_in_the_open_district():
	for l in MapLayout.landmarks():
		var p: Vector3 = l.pos
		assert_true(CityLayout.in_world(p), "%s in the world" % l.id)
		assert_true(MapLayout.position_open(p, 12), "%s on land, beach or an open road" % l.id)


func test_open_rect_grows_by_month():
	var june := MapLayout.open_rect(6)
	assert_eq(june.position.y, 1000.0)
	assert_eq(june.end.y, 2000.0)
	var july := MapLayout.open_rect(7)
	assert_eq(july.end.y, 3000.0)
