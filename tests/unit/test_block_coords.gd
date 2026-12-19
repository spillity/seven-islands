extends GutTest
## The streamer's ring maths: right blocks at every grid position.

func test_near_set_is_3x3_in_the_middle():
	var s := BlockCoords.near_set(Vector2i(3, 3), Vector2i(7, 7))
	assert_eq(s.size(), 9)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			assert_has(s, Vector2i(3 + dx, 3 + dz))


func test_near_set_clips_at_corner():
	var s := BlockCoords.near_set(Vector2i(0, 0), Vector2i(7, 7))
	assert_eq(s.size(), 4)
	assert_does_not_have(s, Vector2i(-1, 0))


func test_far_set_is_16_ring_in_the_middle():
	var f := BlockCoords.far_set(Vector2i(3, 3), Vector2i(7, 7))
	assert_eq(f.size(), 16)
	for b in BlockCoords.near_set(Vector2i(3, 3), Vector2i(7, 7)):
		assert_does_not_have(f, b)


func test_rings_never_overlap_and_stay_in_world_everywhere():
	for z in 7:
		for x in 7:
			var c := Vector2i(x, z)
			var near := BlockCoords.near_set(c, Vector2i(7, 7))
			var far := BlockCoords.far_set(c, Vector2i(7, 7))
			assert_has(near, c)
			for b in near + far:
				assert_true(b.x >= 0 and b.y >= 0 and b.x < 7 and b.y < 7, "in world %s" % b)
			for b in far:
				assert_does_not_have(near, b)


func test_block_seed_is_stable_and_distinct():
	assert_eq(BlockCoords.block_seed(Vector2i(1, 2), 5), BlockCoords.block_seed(Vector2i(1, 2), 5))
	assert_ne(BlockCoords.block_seed(Vector2i(1, 2), 5), BlockCoords.block_seed(Vector2i(2, 1), 5))
