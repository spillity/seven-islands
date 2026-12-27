extends GutTest
## The real-street map: data loads, the coast is where it should be, the
## road graph is connected, places sit on land footpaths, routes follow
## streets, traffic stays on lanes and crowds stay off the sea.

var map: MapData


func before_all():
	map = MapData.get_map()


func test_map_loads_with_streets_and_buildings():
	assert_gt(map.edge_count(), 2000, "road edges")
	assert_gt(map.buildings.size(), 10000, "street-front buildings")
	assert_eq(map.ground.size(), map.gw * map.gh, "ground raster complete")
	assert_eq(map.districts.size(), 4)


func test_coast_back_bay_is_sea_and_girgaon_is_land():
	assert_false(map.is_land_at(map.anchor("chowpatty") + Vector3(-120, 0, 60)), "Back Bay west of the beach is sea")
	assert_true(map.is_land_at(map.anchor("girgaon_chawls")), "Girgaon is land")
	assert_true(map.is_land_at(map.anchor("the_terminus")), "the Terminus is land")


func test_districts_run_north_to_south_in_story_order():
	var months := []
	for d in map.districts:
		months.append(int(d.month))
	assert_eq(months, [9, 6, 7, 8], "mill, Girgaon, Fort, Colaba")
	assert_eq(int(map.district_at(map.anchor("chowpatty")).month), 6, "Chowpatty opens in June")
	assert_eq(int(map.district_at(map.anchor("colaba_causeway")).month), 8)


func test_june_places_are_on_land_footpaths_in_june():
	for id in ["adi_chawl", "tanvi", "tapri", "dhol_maidan", "zipzap_hub", "sea_flat", "sea_curve", "chowpatty"]:
		var p := Places.pos(id)
		assert_true(map.is_land_at(p), "%s on land" % id)
		assert_true(map.district_open(p, 6), "%s open in June" % id)
		var r := map.nearest_road(p, 30.0)
		assert_false(r.is_empty(), "%s next to a road" % id)


func test_street_route_follows_roads():
	var route := Places.street_route(Places.pos("tapri"), 400.0, 11)
	assert_gt(route.size(), 20)
	var length := 0.0
	for i in route.size() - 1:
		length += route[i].distance_to(route[i + 1])
		assert_lt(map.nearest_road(route[i], 20.0).get("dist", 99.0), 12.0, "route point on a street")
	assert_gt(length, 250.0)


func test_lane_points_keep_left():
	for e in range(0, map.edge_count(), 97):
		if map.e_oneway[e]:
			continue
		var s := map.edge_length(e) * 0.5
		var fr := map.edge_frame(e, s)
		var f: Vector2 = fr[1]
		var c: Vector2 = fr[0]
		var p := map.lane_point(e, 1, 0, s)
		var left := Vector2(f.y, -f.x)
		assert_gt((Vector2(p.x, p.z) - c).dot(left), 0.1, "lane left of the centre line on edge %d" % e)


func test_traffic_drives_on_lanes_and_spawns_out_of_sight():
	var tm := RoadTraffic.new()
	tm.month = 6
	add_child_autofree(tm)
	var start := Places.pos("zipzap_hub")
	tm.setup(14, 1, 6, 5, start)
	await wait_physics_frames(30 * 8)
	var autos := 0
	for c in tm.cars:
		if c.kind == "auto":
			autos += 1
		if c.turning or not c.body.visible or c.shove != Vector3.ZERO:
			continue
		var centre := map.edge_point(c.e, c.s)
		assert_lt(c.at.distance_to(centre), map.e_w[c.e] * 0.5 + 0.5, "on its own road (bends are rounded off)")
		assert_true(map.is_land_at(c.body.global_position), "on land")
	assert_eq(autos, 0, "real rule: no autos south of Bandra and Sion")
	# a recycled car comes back beyond the fog
	var car: RoadTraffic.Car = tm.cars[0]
	tm._spawn(car, RoadTraffic.SPAWN_MIN)
	assert_gt(car.body.global_position.distance_to(start), RoadTraffic.SPAWN_MIN - 1.0)


func test_traffic_never_starts_or_drives_on_top_of_itself():
	var tm := RoadTraffic.new()
	add_child_autofree(tm)
	tm.setup(15, 0, 10, 99, Places.pos("tapri"))
	assert_eq(_piled(tm), 0, "nobody spawned inside anybody")
	var worst := 0
	for i in 40:
		await wait_physics_frames(15)
		worst = maxi(worst, _piled(tm))
	assert_eq(worst, 0, "nobody drove into anybody")
	for c in tm.cars:
		tm._spawn(c, 20.0, false)
	assert_eq(_piled(tm), 0, "nor when a whole street respawns at once")


func test_traffic_and_other_vehicles_are_solid_to_each_other():
	var tm := RoadTraffic.new()
	add_child_autofree(tm)
	tm.setup(10, 0, 6, 7, Places.pos("tapri"))
	await wait_physics_frames(2)
	var c: RoadTraffic.Car = null
	for x in tm.cars:
		if not x.parked and c == null:
			c = x
	assert_not_null(c)
	# something the size of a bus standing across its path
	var bus := Node3D.new()
	add_child_autofree(bus)
	bus.global_position = c.at + c.fwd * 14.0
	bus.global_rotation.y = atan2(c.fwd.x, c.fwd.z) + PI * 0.5
	RoadTraffic.join_rail(bus, Vector3(2.5, 3.0, 10.0))
	assert_false(RoadTraffic.may_move(_mover(c.at + Vector3(0, 0, 30)), Transform3D(Basis.IDENTITY, c.at)), "not into a car")
	for i in 120:
		await wait_physics_frames(1)
		var was := tm._stand_in(bus)
		for o in tm.cars:
			if not o.parked:
				assert_false(RoadTraffic.boxes_meet(Vector2(o.at.x, o.at.z), Vector2(o.fwd.x, o.fwd.z), o.shape.size, was, -0.1),
						"nobody drives into the bus")


func _mover(from: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child_autofree(n)
	n.global_position = from
	RoadTraffic.join_rail(n, Vector3(1.7, 1.9, 4.2))
	return n


func _piled(tm: RoadTraffic) -> int:
	var n := 0
	for i in tm.cars.size():
		var a := tm.cars[i]
		for j in i:
			var b := tm.cars[j]
			if a.parked or b.parked:
				continue
			if RoadTraffic.boxes_meet(Vector2(a.at.x, a.at.z), Vector2(a.fwd.x, a.fwd.z), a.shape.size, b, -0.05):
				n += 1
	return n


func test_crowd_walks_only_on_land():
	var crowd := Crowd.new()
	add_child_autofree(crowd)
	var focus := Places.pos("sea_curve")
	crowd.setup(80, 3, focus, true, 6)
	for i in 120:
		crowd.update_crowd(0.1, focus)
	# (headless has no multimesh storage, so check the walkers' own state)
	for i in crowd.count:
		if crowd._e[i] < 0:
			continue
		var p := map.walk_pos(crowd._e[i], crowd._ws[i], crowd._s[i], crowd._side[i])
		assert_true(map.is_land_at(p), "walker %d on land at %s" % [i, p])


func test_cell_builds_roads_buildings_and_collision():
	var c := Vector2i(int(Places.pos("adi_chawl").x / MapData.CELL), int(Places.pos("adi_chawl").z / MapData.CELL))
	var n := CityCell.generate(c, 71995)
	assert_gt(int(n.get_meta("buildings")), 10)
	# PC budget for a normal cell of joined old streets, close up; the busiest
	# cells and what is drawn far away are checked in test_areas.gd
	assert_lt(int(n.get_meta("triangles")), 260000, "cell triangle budget")
	assert_not_null(n.get_node_or_null("Ground"))
	assert_not_null(n.get_node_or_null("Collision"))
	n.free()


func test_old_grid_save_keeps_progress_but_not_positions():
	var d := {"version": 1, "money": 270, "day": 3, "completed": ["home_1", "rider_1"],
		"player_pos": [514.6, 0.2, 1294.6], "vehicle": {"kind": "scooter", "pos": [500, -7507.3, 1330], "yaw": 0.0}}
	var s := StoryState.from_dict(d)
	assert_eq(s.money, 270)
	assert_true(s.is_done("rider_1"))
	assert_eq(s.player_pos, Vector3.ZERO, "grid position dropped")
	assert_eq(s.vehicle_pos, Vector3.ZERO, "fallen scooter dropped")
	var again := StoryState.from_dict(s.to_dict())
	assert_eq(again.money, 270, "new saves round-trip")


func test_ui_font_draws_devanagari():
	var f := UiFonts.main()
	assert_true(f.has_char("अ".unicode_at(0)), "Devanagari glyphs available")


func test_footpaths_never_cover_another_road():
	# the pair of roads that had a slab across a lane, and every other close pair
	var checked := 0
	for e in map.edge_count():
		var half: float = map.e_w[e] * 0.5
		var mid := map.edge_length(e) * 0.5
		var mt := map.edge_miter(e, mid)
		var p := Vector3(mt[0].x, 0, mt[0].y)
		for side: float in [-1.0, 1.0]:
			var out := Vector3(mt[1].x, 0, mt[1].y) * side
			var w := CityCell._free_width(map, e, p, out, half, MapData.FOOT)
			if w >= MapData.FOOT or w < 0.4:
				continue
			checked += 1
			var q := p + out * (half + w)
			assert_false(map.on_other_road(q.x, q.z, e), "footpath of road %d on another road" % e)
	assert_gt(checked, 20, "close road pairs exist")


func test_side_by_side_roads_do_not_overlap():
	# sampled mid-edge, away from the junctions where roads really do meet
	var over := 0
	var n := 0
	for e in map.edge_count():
		var L := map.edge_length(e)
		if L < 70.0:
			continue
		for t: float in [0.45, 0.5, 0.55]:
			var fr := map.edge_frame(e, L * t)
			for side: float in [-1.0, 1.0]:
				n += 1
				var q: Vector2 = fr[0] + Vector2(-fr[1].y, fr[1].x) * side * (map.e_w[e] * 0.5 - 0.3)
				if map.on_other_road(q.x, q.y, e):
					over += 1
	assert_gt(n, 1000)
	assert_lt(float(over) / n, 0.02, "%d of %d kerb points lie on another road" % [over, n])


func test_carts_stalls_and_crates_stay_off_the_road():
	var seen := 0
	for id in ["sea_curve", "marine_drive_mid", "kalbadevi", "colaba_causeway", "mills", "grant_road"]:
		var p := Places.pos(id) if Places.has(id) else map.anchor_on_street(id)
		var c := Vector2i(int(p.x / MapData.CELL), int(p.z / MapData.CELL))
		var o := CityCell.origin(c)
		var mb := func() -> Array[MeshBuilder]:
			return [MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()] as Array[MeshBuilder]
		var st := StreetLife.build_streets(c, o, mb.call(), mb.call(), mb.call(), mb.call(), MeshBuilder.new(), [], [] as Array[Vector3])
		for q: Vector3 in st.spots:
			seen += 1
			assert_true(map.off_road(q, 0.4), "%s: something stands in the road at %s" % [id, q])
			assert_false(map.near_rail(q, 4.5), "%s: something stands on the track at %s" % [id, q])
	assert_gt(seen, 40)


func test_railway_can_be_crossed_at_girgaon():
	var a := map.node_near(map.anchor("girgaon_chawls"))
	var best := INF
	for b in map.nodes_near(map.anchor("chowpatty"), 150.0, 8):
		var r := map.route(a, b)
		if not r.is_empty():
			best = minf(best, map.route_length(r))
	assert_lt(best, 1200.0, "Girgaon to the beach over the Charni Road bridges")


func test_yard_lookup_finds_the_same_yards_as_going_through_every_house():
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var wrong := 0
	var found := 0
	for n in 400:
		var row: Array = map.buildings[rng.randi() % map.buildings.size()]
		var p := Vector3(row[0] + rng.randf_range(-15, 15), 0, row[1] + rng.randf_range(-15, 15))
		var c := Vector2i(floori(p.x / MapData.CELL), floori(p.z / MapData.CELL))
		var slow := []
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for i in map.buildings_in_cell(c + Vector2i(dx, dz)):
					var b: Array = map.buildings[i]
					var q := Vector2(p.x - b[0], p.z - b[1]).rotated(b[2])
					if float(b[8]) >= 1.2 and absf(q.x) < b[3] * 0.5 + 6.0 and q.y > -6.0 and q.y < b[8] + 6.0:
						slow.append(b)
		found += slow.size()
		wrong += int(slow != map.yards_near(p))
	assert_eq(wrong, 0)
	assert_gt(found, 20, "there were yards to find")
