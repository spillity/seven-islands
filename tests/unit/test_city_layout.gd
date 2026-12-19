extends GutTest
## Street grid: left-hand lanes, signals, footpath loops.

func test_lanes_keep_left():
	# heading +x, left is -z
	var p := CityLayout.lane_point(0, 400.0, 1, 0, 100.0)
	assert_lt(p.z, 400.0)
	# heading -z, left is -x
	var q := CityLayout.lane_point(1, 600.0, -1, 1, 100.0)
	assert_lt(q.x, 600.0)
	assert_eq(CityLayout.left_of(Vector3(1, 0, 0)), Vector3(0, 0, -1))


func test_signals_never_green_both_ways():
	for i in 400:
		var t := i * 0.1
		assert_false(CityLayout.is_green(0, 300, 500, t) and CityLayout.is_green(1, 300, 500, t))


func test_signals_give_each_axis_a_turn():
	var g0 := false
	var g1 := false
	for i in 200:
		g0 = g0 or CityLayout.is_green(0, 100, 100, i * 0.1)
		g1 = g1 or CityLayout.is_green(1, 100, 100, i * 0.1)
	assert_true(g0 and g1)


func test_lot_loop_stays_on_footpath():
	for i in 40:
		var p := CityLayout.lot_loop_point(Vector2(200, 300), i / 40.0)
		var dx := absf(p.x - CityLayout.nearest_road(p.x))
		var dz := absf(p.z - CityLayout.nearest_road(p.z))
		var d := minf(dx, dz)
		assert_almost_eq(d, CityLayout.WALK_OFFSET, 0.01)


func test_block_of():
	assert_eq(CityLayout.block_of(Vector3(399, 0, 1)), Vector2i(1, 0))
	assert_eq(CityLayout.block_of(Vector3(-5, 0, 5000)), Vector2i(0, 19))
