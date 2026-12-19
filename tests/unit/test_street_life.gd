extends GutTest
## City life on the real-map cells (StreetLife): bus stops along the big
## roads, deterministic dressing, people baked into their own meshes.

var map: MapData


func before_all():
	map = MapData.get_map()


func _all_stops() -> Array:
	var out := []
	var cells := map.cells()
	for z in cells.y:
		for x in cells.x:
			out.append_array(CityCell.bus_stops_in_cell(Vector2i(x, z)))
	return out


func test_bus_stops_cover_the_big_roads():
	var stops := _all_stops()
	assert_gt(stops.size(), 80, "bus stops across the island")
	var ids := {}
	for st: Dictionary in stops:
		assert_false(ids.has(st.id), "stop ids unique")
		ids[st.id] = true
		assert_lte(int(map.e_rank[st.e]), 1, "stops only on trunk to secondary roads")


func test_bus_stop_fields_are_consistent():
	for st: Dictionary in _all_stops():
		var pos: Vector3 = st.pos
		var dir: Vector3 = st.dir
		var cell := Vector2i(floori(pos.x / MapData.CELL), floori(pos.z / MapData.CELL))
		assert_true(CityCell.bus_stops_in_cell(cell).has(st), "%s listed in its own cell" % st.id)
		assert_true(map.is_land_at(pos), "%s shelter on land" % st.id)
		assert_almost_eq(pos.y, MapData.KERB_H, 0.01, "%s shelter on the footpath" % st.id)
		var fwd := Vector3(-sin(st.heading), 0, -cos(st.heading))
		assert_almost_eq(fwd.dot(dir), 1.0, 0.001, "%s heading matches dir" % st.id)
		# the bus halts in the kerb lane on the shelter's side, left of travel
		var stop: Vector3 = st.stop
		var centre := map.edge_point(st.e, st.s)
		assert_lt(Vector2(stop.x - centre.x, stop.z - centre.z).length(), float(map.e_w[st.e]) * 0.5, "%s halt point on the carriageway" % st.id)
		var left := Vector3(dir.z, 0, -dir.x)
		assert_gt((pos - centre).dot(left), 0.0, "%s shelter on the left kerb" % st.id)
		assert_gt((stop - centre).dot(left), 0.0, "%s halt in a left lane" % st.id)


func test_bus_stops_keep_their_spacing():
	var stops := _all_stops()
	for i in stops.size():
		for j in range(i + 1, stops.size()):
			var a: Dictionary = stops[i]
			var b: Dictionary = stops[j]
			if (a.dir as Vector3).dot(b.dir) > 0.3:
				assert_gt((a.pos as Vector3).distance_to(b.pos), StreetLife.STOP_GAP - 0.01, "%s and %s apart" % [a.id, b.id])


func test_cell_with_a_stop_builds_shelter_and_people_deterministically():
	var stops := _all_stops()
	assert_false(stops.is_empty())
	var p: Vector3 = stops[0].pos
	var c := Vector2i(floori(p.x / MapData.CELL), floori(p.z / MapData.CELL))
	var a := CityCell.generate(c, 71995)
	var b := CityCell.generate(c, 71995)
	assert_eq(a.get_meta("triangles"), b.get_meta("triangles"), "same cell, same build")
	var life: Dictionary = a.get_meta("life")
	assert_eq(int(life.stops), CityCell.bus_stops_in_cell(c).size())
	assert_gt(int(life.people), 0, "people in the cell")
	var found := false
	for i in 4:
		var n := a.get_node_or_null("Life%d" % i)
		if n != null:
			found = true
			assert_true(n is MeshInstance3D)
			assert_eq((n as MeshInstance3D).mesh.surface_get_material(0), StreetPeople.material())
	assert_true(found, "a Life mesh")
	a.free()
	b.free()


func test_people_code_round_trips():
	var code := StreetPeople.encode(Color(1, 0.4, 0), Color(0.2, 0.2, 0.8), 1.08, 0.5)
	var tone_i := floori(code.x / 4096.0)
	var top := int(code.x) - tone_i * 4096
	assert_eq(tone_i, 3)
	assert_eq(top, 15 * 256 + 6 * 16 + 0)
	assert_eq(int(code.y) % 4096, 3 * 256 + 3 * 16 + 12)
	assert_eq(int(code.y) / 4096, 31)
