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
	var far := CityCell.start_far(c, 71995, 1)
	assert_null(far.result, "the plain shape pauses too")
	assert_eq((far.finish() as ArrayMesh).surface_get_array_len(0), CityCell.generate_far_mesh(c, 71995).surface_get_array_len(0))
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


func test_settle_gives_ground_underfoot_and_shapes_for_the_rest() -> void:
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
	s.settle()
	assert_true(s.has_ground(at), "the street he stands in")
	assert_false(s.is_ready_at(s.current_cell), "the rest comes later")
	for b: Vector2i in s.wanted_near():
		assert_true(s.loaded.has(b) or s.far_nodes.has(b) or s._far_wait.has(b), "something to see at %s" % b)
	var near: Array = s.wanted_near()
	assert_eq(near[0], s.current_cell, "nearest first")
	for i in 3000:
		s.update_focus(at)
		if s.is_ready_at(s.current_cell):
			break
	assert_true(s.is_ready_at(s.current_cell))
	for b: Vector2i in s.wanted_near():
		assert_false(s.far_nodes.has(b) and s.far_nodes[b].visible, "no shape left over a built street")
	s.reset()


func test_a_browser_builds_only_the_streets_near_the_focus() -> void:
	var s := BlockStreamerScript.new()
	add_child_autofree(s)
	var root := Node3D.new()
	add_child_autofree(root)
	s.attach(root)
	s.use_real_map()
	s.source = "generate"
	s.sliced = true
	var corner := Vector3(7.0 * MapData.CELL + 20.0, 0, 21.0 * MapData.CELL + 20.0)
	s.update_focus(corner)
	assert_lte(s.wanted_near().size(), 4)
	s.flush()
	var had: Array = s.loaded.keys()
	s.update_focus(corner + Vector3(90.0, 0, 0))     # same block, other side of the reach
	s.flush()
	for b: Vector2i in s.wanted_near():
		assert_true(s.loaded.has(b), "%s built once it is near" % b)
	for b: Vector2i in had:
		assert_true(s.loaded.has(b), "%s kept until well behind" % b)
	s.reset()


func test_driving_asks_for_the_streets_ahead_early() -> void:
	var s := BlockStreamerScript.new()
	add_child_autofree(s)
	var root := Node3D.new()
	add_child_autofree(root)
	s.attach(root)
	s.use_real_map()
	s.source = "generate"
	s.sliced = true
	var at := Vector3(7.5 * MapData.CELL, 0, 21.0 * MapData.CELL + 10.0)
	s.update_focus(at)
	var ahead := Vector2i(7, 22)     # its edge is 190 m south
	assert_does_not_have(s.wanted_near(), ahead)
	for i in 200:
		at.z += 0.25                 # 15 m/s at 60 frames
		s.update_focus(at)
	assert_has(s.wanted_near(), ahead, "asked for while still 140 m off")
	s.update_focus(at + Vector3(600, 0, 0))
	assert_eq(s._lead, Vector3.ZERO, "a teleport is not driving")
	s.reset()


func test_an_unbuilt_street_ahead_is_seen_and_built_first() -> void:
	var s := BlockStreamerScript.new()
	add_child_autofree(s)
	var root := Node3D.new()
	add_child_autofree(root)
	s.attach(root)
	s.use_real_map()
	s.source = "generate"
	s.sliced = true
	var at := Vector3(7.5 * MapData.CELL, 0, 21.0 * MapData.CELL + 90.0)
	s.update_focus(at)
	s.flush()
	var south := Vector3(0, 0, 1)
	assert_eq(s.clear_ahead(at, south, 60.0), INF, "built all the way")
	s.loaded.erase(Vector2i(7, 22))
	var edge := Vector3(at.x, 0, 22.0 * MapData.CELL - 20.0)
	assert_between(s.clear_ahead(edge, south, 60.0), 19.0, 23.0)
	s.reset()
