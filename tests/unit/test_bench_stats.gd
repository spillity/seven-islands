extends GutTest

func test_median_and_percentile():
	var v := PackedFloat32Array([10, 20, 30, 40, 50])
	assert_eq(BenchStats.median(v), 30.0)
	assert_eq(BenchStats.percentile(v, 100.0), 50.0)
	assert_eq(BenchStats.percentile(v, 20.0), 10.0)


func test_summary_at_steady_30fps():
	var v := PackedFloat32Array()
	for i in 300:
		v.append(33.33)
	v.append(120.0)
	var s := BenchStats.summarize(v)
	assert_almost_eq(s.median_fps, 30.0, 0.1)
	assert_eq(s.hitches_over_100ms, 1)
	assert_almost_eq(s.share_over_50ms, 1.0 / 301.0, 0.0001)


func test_empty_input_is_safe():
	var s := BenchStats.summarize(PackedFloat32Array())
	assert_eq(s.frames, 0)
	assert_eq(s.median_fps, 0.0)
