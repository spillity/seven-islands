extends GutTest
## Greybox block generator: deterministic and inside its budgets.

func test_same_seed_same_block():
	var a := BlockGenerator.generate(Vector2i(2, 3), 71995)
	var b := BlockGenerator.generate(Vector2i(2, 3), 71995)
	assert_eq(a.get_meta("buildings"), b.get_meta("buildings"))
	assert_eq(a.get_meta("triangles"), b.get_meta("triangles"))
	a.free()
	b.free()


func test_density_and_draw_call_budget():
	var n := BlockGenerator.generate(Vector2i(1, 1), 71995)
	var meshes := 0
	for c in n.get_children():
		if c is MeshInstance3D:
			meshes += c.mesh.get_surface_count()
	assert_gte(n.get_meta("buildings"), 30, "at least 30 buildings per block")
	assert_lte(meshes, 21, "at most 21 surfaces per block incl. sign boards (ranges hide most)")
	assert_lt(n.get_meta("triangles"), 70000, "block triangle budget")
	assert_not_null(n.get_node_or_null("Collision"))
	assert_not_null(n.get_node_or_null("Occluder"))
	n.free()


func test_buildings_stay_off_roads_and_footpaths():
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var inset := CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH
	for lot in [Vector2(0, 0), Vector2(100, 100)]:
		for bd in BlockGenerator._plan_lot(lot, rng):
			var front: Vector3 = bd.xf * Vector3(0, 0, 0)
			var back: Vector3 = bd.xf * Vector3(0, 0, -bd.depth)
			for p in [front, back]:
				assert_true(p.x >= lot.x + inset - 0.01 and p.x <= lot.x + 100.0 - inset + 0.01, "x inside lot")
				assert_true(p.z >= lot.y + inset - 0.01 and p.z <= lot.y + 100.0 - inset + 0.01, "z inside lot")


func test_far_mesh_is_one_surface():
	var m := BlockGenerator.generate_far_mesh(Vector2i(0, 0), 71995)
	assert_eq(m.get_surface_count(), 1)


func test_sea_lots_get_water_not_buildings():
	# block (1, 6): lots x 2..3, Girgaon coast at column 3, so the west lots are sea
	var n := BlockGenerator.generate(Vector2i(1, 6), 71995)
	assert_eq(BlockGenerator.lot_kind_local(Vector2i(1, 6), 0), "sea")
	assert_null(n.get_node_or_null("Shell0"), "no buildings on a sea lot")
	assert_null(n.get_node_or_null("Shell2"), "no buildings on a sea lot")
	assert_not_null(n.get_node_or_null("Shell1"), "seafront lot is built")
	n.free()


func test_maidan_and_rail_lots_are_open():
	for lot: Vector2i in [Vector2i(6, 16), Vector2i(14, 12)]:
		var b := Vector2i(lot.x / 2, lot.y / 2)
		var li := (lot.x % 2) + 2 * (lot.y % 2)
		var n := BlockGenerator.generate(b, 71995)
		assert_null(n.get_node_or_null("Shell%d" % li), "open lot %s has no buildings" % lot)
		n.free()


func test_roads_skip_open_sea():
	# the road on x = 200 between two sea lots in Girgaon does not exist
	assert_false(BlockGenerator._seg(Vector2i(1, 6), 1, 0.0, 0.0))
	assert_true(BlockGenerator._seg(Vector2i(1, 6), 1, 100.0, 0.0), "coast road exists")


func test_only_faces_against_a_wall_are_dropped():
	var wall := MeshBuilder.new()
	wall.box(Vector3(0, 5, -5), Vector3(10, 10, 10), Color.WHITE)
	var m := MeshBuilder.new()
	m.box(Vector3(0, 5, 0.03), Vector3(2, 2, 0.06), Color.WHITE)       # a window on the wall
	m.drop_hidden(wall)
	assert_eq(m.triangle_count(), 8, "the back of the frame goes")
	m = MeshBuilder.new()
	m.box(Vector3(0, 5, 1.0), Vector3(2, 2, 0.06), Color.WHITE)        # stands clear of it
	m.box(Vector3(5, 5, 0.03), Vector3(2, 2, 0.06), Color.WHITE)       # hangs over the corner
	m.box(Vector3(0, 5, 0.3), Vector3(2, 2, 0.6), Color.WHITE, Basis(Vector3.UP, 0.4))
	var before := m.triangle_count()
	m.drop_hidden(wall)
	assert_eq(m.triangle_count(), before, "nothing else does")
