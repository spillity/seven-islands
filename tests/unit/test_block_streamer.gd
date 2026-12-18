extends GutTest
## Streamer behaviour with stub blocks (fast) and one real generated block.

var bs: Node
var root: Node3D


func before_each():
	bs = get_node("/root/BlockStreamer")
	bs.reset()
	bs.source = "stub"
	bs.far_enabled = true
	root = Node3D.new()
	add_child_autofree(root)
	bs.attach(root)


func after_each():
	bs.reset()
	bs.source = "baked" if DirAccess.dir_exists_absolute(bs.BLOCK_DIR) else "generate"
	bs.attach(null)


func _center(b: Vector2i) -> Vector3:
	return CityLayout.block_origin(b) + Vector3(100, 0, 100)


func test_right_blocks_loaded_at_every_grid_position():
	var size := Vector2i(CityLayout.BLOCKS_X, CityLayout.BLOCKS_Z)
	for z in range(4, 11):
		for x in CityLayout.BLOCKS_X:
			var c := Vector2i(x, z)
			bs.update_focus(_center(c))
			bs.flush()
			var want := BlockCoords.near_set(c, size).filter(func(b): return MapLayout.block_loadable(b, bs.month))
			assert_eq(bs.loaded.size(), want.size(), "count at %s" % c)
			for b in want:
				assert_true(bs.loaded.has(b), "%s loaded at %s" % [b, c])
			var far := BlockCoords.far_set(c, size).filter(func(b): return MapLayout.block_loadable(b, bs.month))
			assert_eq(bs.far_nodes.size(), far.size(), "far count at %s" % c)
	assert_eq(bs.double_loads, 0, "no block loaded twice while resident")
	assert_lte(bs.max_resident, bs.MAX_IN_MEMORY)


func test_blocks_are_freed_when_left_behind():
	bs.update_focus(_center(Vector2i(1, 1)))
	bs.flush()
	var old: Node3D = bs.loaded[Vector2i(0, 0)]
	watch_signals(bs)
	bs.update_focus(_center(Vector2i(2, 1)))
	bs.flush()
	assert_false(bs.loaded.has(Vector2i(0, 0)))
	assert_signal_emitted(bs, "block_freed")
	await wait_physics_frames(2)
	assert_false(is_instance_valid(old), "old block node freed")


func test_walking_back_and_forth_loads_each_entry_once():
	var path := [Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 3), Vector2i(2, 3), Vector2i(2, 2)]
	for c in path:
		bs.update_focus(_center(c))
		bs.flush()
	assert_eq(bs.double_loads, 0)
	# (2,2) region blocks re-enter after leaving: allowed, but never two at once
	for b in bs.loaded:
		assert_eq(root.get_children().filter(func(n): return n.name == "Block_%s" % BlockCoords.block_id(b)).size(), 1)


func test_staying_in_a_block_does_not_reload():
	bs.update_focus(_center(Vector2i(3, 3)))
	bs.flush()
	var counts: Dictionary = bs.load_count.duplicate()
	for i in 20:
		bs.update_focus(_center(Vector2i(3, 3)) + Vector3(i * 4.0 - 40.0, 0, 0))
	bs.flush()
	assert_eq(bs.load_count, counts)


func test_children_arrive_over_several_frames():
	bs.source = "generate"
	bs.far_enabled = false
	bs.update_focus(_center(Vector2i(0, 0)))
	# first poll attaches at most PIECES_PER_FRAME children
	var node: Node3D = bs.loaded[Vector2i(0, 0)]
	assert_lte(node.get_child_count(), bs.PIECES_PER_FRAME)
	bs.flush()
	assert_gt(node.get_child_count(), bs.PIECES_PER_FRAME)
	assert_true(bs.is_ready_at(Vector2i(0, 0)))
