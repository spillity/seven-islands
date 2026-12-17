extends GutTest
## Bench routes meet the plan: walk crosses 6 edges in ~180s, drive 12 in 180s.

func test_walk_route_crosses_six_edges_and_fits_180s():
	var r := BotRoutes.walk_route()
	assert_eq(BotRoutes.edges_crossed(r), 6)
	var secs := BotRoutes.length(r) / Player.SPRINT
	assert_between(secs, 150.0, 185.0)


func test_drive_loop_crosses_twelve_edges_in_180s_at_city_speed():
	var loop := BotRoutes.drive_loop()
	var per_lap := BotRoutes.edges_crossed(loop, true)
	assert_eq(per_lap, 8)
	var lap := BotRoutes.length(loop, true)
	# 12 edges = 1.5 laps; must be doable at <= 80 km/h average 50 km/h
	assert_lt(lap * 1.5 / 13.9, 180.0)


func test_walk_route_is_on_footpaths():
	for p in BotRoutes.walk_route():
		var dx := absf(p.x - CityLayout.nearest_road(p.x))
		var dz := absf(p.z - CityLayout.nearest_road(p.z))
		assert_true(minf(dx, dz) >= CityLayout.ROAD_HALF and minf(dx, dz) <= CityLayout.ROAD_HALF + CityLayout.WALK_WIDTH, "%s on footpath" % p)
