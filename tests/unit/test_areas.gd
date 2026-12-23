extends GutTest
## The areas of the city: rules, joined walls that stay off the footpath,
## and the budget of the busiest streets.

const BUSIEST := Vector2i(8, 12)      ## old bazaar cell with the most detail


func test_every_area_is_on_the_map_with_full_rules():
	var map := MapData.get_map()
	var seen := {}
	for b: Array in map.buildings:
		seen[map.area_id(b[0], b[1])] = seen.get(map.area_id(b[0], b[1]), 0) + 1
	assert_gt(Areas.ids().size(), 12)
	for id: String in Areas.ids():
		var r := Areas.rules(id)
		for k in ["walls", "trim", "wood", "mix", "floors", "kit", "stall_mix", "tree_kind"]:
			assert_true(r.has(k), "%s has %s" % [id, k])
		assert_true(r.walls[0] is Color, "%s colours are parsed" % id)
		assert_gt(int(seen.get(id, 0)), 20, "%s has buildings" % id)


func test_areas_look_different_from_their_neighbours():
	# same wall colours and same building mix would make two areas one place
	var ids := Areas.ids()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a := Areas.rules(ids[i])
			var b := Areas.rules(ids[j])
			assert_false(a.walls == b.walls and a.mix == b.mix, "%s and %s differ" % [ids[i], ids[j]])


func test_building_types_all_exist():
	for t: String in CityCell.STYLE_NAMES:
		assert_true(ResourceLoader.exists(Facades.DIR + t + ".gd"), "%s has a file" % t)


func test_footpaths_are_not_inside_buildings():
	var map := MapData.get_map()
	var bad := 0
	var total := 0
	for e in range(0, map.edge_count(), 3):
		for side: float in [1.0, -1.0]:
			if not map.walk_side_ok(e, side):
				continue
			var s := 8.0
			while s < map.edge_length(e) - 8.0:
				total += 1
				if map.in_building(map.walk_pos(e, side, s, 1.0), 0.0):
					bad += 1
				s += 12.0
	assert_gt(total, 2000)
	assert_lt(bad * 200, total, "%d of %d footpath points are inside a wall" % [bad, total])
	for id: String in Places.SPOTS:
		assert_false(map.in_building(Places.pos(id), 0.3), "%s is inside a wall" % id)


func test_one_off_buildings_stand_once():
	var map := MapData.get_map()
	for style in ["theatre", "twin_towers", "cottage_lane"]:
		var n := 0
		for b: Array in map.buildings:
			if CityCell.STYLE_NAMES[int(b[6])] == style:
				n += 1
				assert_false(Landmarks.clears_point(b[0], b[1]), "%s is not under a landmark" % style)
		assert_eq(n, 1, style)


## The PC gate is 1M triangles in a frame. Only Ground and Shell are drawn at
## every distance; the rest has a range of 95 to 125 m, so a street view of
## the busiest cells comes to about 400k.
func test_busiest_cell_keeps_its_budget():
	var n := CityCell.generate(BUSIEST, 71995)
	autofree(n)
	assert_lt(int(n.get_meta("triangles")), 450000, "everything, close up")
	var far := 0
	for ch in n.get_children():
		var mi := ch as MeshInstance3D
		if mi != null and mi.visibility_range_end == 0.0:
			for i in mi.mesh.get_surface_count():
				var a := mi.mesh.surface_get_arrays(i)
				far += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] else a[Mesh.ARRAY_VERTEX].size()) / 3
	assert_lt(far, 32000, "drawn at every distance")
