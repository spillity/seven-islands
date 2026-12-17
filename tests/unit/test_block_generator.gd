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
	assert_lte(meshes, 12, "one block costs at most 12 draw calls")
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
