extends GutTest
## A browser with no baked cells builds them in slices (BlockStreamer.sliced).

const BlockStreamerScript := preload("res://src/world/block_streamer.gd")

func test_sliced_cell_matches_a_whole_one() -> void:
	var c := Vector2i(7, 21)
	var whole := CityCell.generate(c, 71995)
	var job := CityCell.start(c, 71995, 1)
	assert_null(job.result, "it paused")
	var steps := 0
	while job.result == null and steps < 100000:
		job.step()
		steps += 1
	assert_gt(steps, 10)
	assert_eq(job.result.get_child_count(), whole.get_child_count())
	assert_eq(job.result.get_meta("buildings"), whole.get_meta("buildings"))
	whole.free()
	job.result.free()


func test_streamer_loads_in_slices_and_flush_finishes() -> void:
	var s := BlockStreamerScript.new()
	add_child_autofree(s)
	var root := Node3D.new()
	add_child_autofree(root)
	s.attach(root)
	s.use_real_map()
	s.source = "generate"
	s.sliced = true
	var at := Vector3(7.5 * MapData.CELL, 0, 21.5 * MapData.CELL)
	s.update_focus(at)
	assert_false(s.is_ready_at(s.current_cell), "not all in the first frame")
	s.flush()
	assert_true(s.is_ready_at(s.current_cell))
	s.reset()
