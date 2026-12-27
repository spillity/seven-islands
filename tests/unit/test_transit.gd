extends GutTest
## Public transport: network data, train timetable, buses at stops, fares.

const RENAMED := ["Churchgate", "Marine Lines", "Charni Road", "Grant Road", "Mumbai Central", "Mahalaxmi",
	"Lower Parel", "CSMT", "Masjid", "Sandhurst", "Byculla", "Chinchpokli", "Currey", "Dockyard", "Reay Road",
	"Cotton Green", "BEST"]


func test_network_has_three_lines_and_bus_routes():
	var net := TransitNet.get_net()
	assert_eq(net.lines.size(), 3)
	assert_gte(net.routes.size(), 8)
	assert_gte(net.stops.size(), 100)
	for l in net.lines:
		assert_gte(l.stations.size(), 6, l.name)
		var last := -1.0
		for st in l.stations:
			assert_gt(float(st.s), last, "%s stations run south to north" % l.name)
			last = float(st.s)


func test_no_real_station_or_operator_names_shown():
	var net := TransitNet.get_net()
	var shown: Array[String] = []
	for l in net.lines:
		shown.append(l.name)
		for st in l.stations:
			shown.append(st.name)
	for r in net.routes:
		shown.append(r.from_name)
		shown.append(r.to_name)
	for st in net.stops:
		shown.append(st.name)
	for name in shown:
		for real in RENAMED:
			assert_false(name.contains(real), "%s shows a real name (%s)" % [name, real])


func test_stops_sit_on_land_beside_their_routes():
	var net := TransitNet.get_net()
	var map := MapData.get_map()
	for r in net.routes:
		for st in r.stops:
			var stop: Dictionary = net.stops[int(st[0])]
			assert_true(map.is_land_at(stop.pos), "%s is on land" % stop.name)
			var p := r.point(float(st[1]))
			assert_lt(Vector2(p.x - stop.pos.x, p.z - stop.pos.z).length(), 40.0, "%s: bus halts by the shelter" % stop.name)


func test_bus_routes_are_closed_loops_on_roads():
	var net := TransitNet.get_net()
	var map := MapData.get_map()
	for r in net.routes:
		assert_lt(r.pts[0].distance_to(r.pts[r.pts.size() - 1]), 5.0, "route %s loops" % r.number)
		var off := 0
		var s := 0.0
		while s < r.length:
			var p := r.point(s)
			if map.nearest_road(p, 12.0).is_empty():
				off += 1
			s += 25.0
		assert_lt(off, 3, "route %s stays on roads" % r.number)


func test_train_timetable_calls_at_every_station_both_ways():
	var tw := TransitWorld.new()
	add_child_autofree(tw)
	tw.setup(12)
	var ts := TrainService.new()
	add_child_autofree(ts)
	ts.setup(tw, 0.0)
	for li in ts.profiles.size():
		var l := ts.profiles[li].line
		for st in l.stations:
			for dir: int in [1, -1]:
				var nc := ts.next_call(li, st.id, dir)
				assert_lt(nc[0], TrainService.HEADWAY + 1.0, "%s %s dir %d has trains" % [l.name, st.name, dir])
		# a running train is somewhere on the line and moves forward
		ts.clock = 2000.0
		var ks := ts.active_k(li)
		assert_gt(ks.size(), 0)
		for k in ks:
			var a := ts.state(li, k, 2000.0)
			var b := ts.state(li, k, 2005.0)
			if a.active and b.active and a.dir == b.dir:
				assert_true((float(b.front) - float(a.front)) * float(a.dir) >= -0.01, "train %d does not run backwards" % k)


func test_train_stops_centred_on_the_platform():
	var tw := TransitWorld.new()
	add_child_autofree(tw)
	tw.setup(12)
	var ts := TrainService.new()
	add_child_autofree(ts)
	ts.setup(tw, 0.0)
	var li := 0
	var l := ts.profiles[li].line
	var st: Dictionary = l.stations[2]
	var nc := ts.next_call(li, st.id, 1)
	ts.clock += float(nc[0]) + 2.0
	var k := ts.dwelling(li, st.id, 1)
	assert_ne(k, -999999, "a train is standing at %s" % st.name)
	var s := ts.state(li, k)
	var mid := float(s.front) - TrainService.TRAIN_LEN * 0.5
	assert_almost_eq(mid, float(st.s), 0.5)
	assert_eq(s.speed, 0.0)


func test_buses_reach_stops_and_open_doors():
	var traffic := RoadTraffic.new()
	add_child_autofree(traffic)
	traffic.setup(0, 0, 0, 1, Vector3(1200, 0, 4200))
	var bs := BusService.new()
	add_child_autofree(bs)
	bs.setup(traffic)
	var seen := []
	bs.arrived.connect(func(b, i): seen.append(i))
	var b: BusService.Bus = bs.buses[0]
	for i in 30 * 120:
		bs.update(1.0 / 30.0, b.route.point(b.s))
		if not seen.is_empty():
			break
	assert_false(seen.is_empty(), "bus %s arrived at a stop" % b.route.number)
	assert_not_null(bs.bus_at(seen[0]))


func test_fares():
	assert_eq(Transit.bus_fare(1000.0), 10)      # 2 km real
	assert_eq(Transit.bus_fare(4000.0), 15)      # 8 km
	assert_eq(Transit.bus_fare(20000.0), 25)
	assert_eq(Transit.train_fare(3000.0), 5)
	assert_eq(Transit.train_fare(6000.0), 10)


func test_platform_lookup():
	var net := TransitNet.get_net()
	var l: TransitNet.Line = net.lines[0]
	var st: Dictionary = l.stations[2]
	var fr := TransitWorld.line_frame(l, float(st.s) + 20.0)
	var on: Vector3 = fr[0] + fr[2] * (TransitNet.PLATFORM_EDGE + 2.0)
	var pl := net.nearest_platform(on)
	assert_false(pl.is_empty())
	assert_eq(pl.station.id, st.id)
	assert_eq(pl.side, 1)
	var track: Vector3 = fr[0] + fr[2] * TransitNet.TRACK_OFF
	assert_true(net.nearest_platform(track).is_empty(), "the track is not a platform")


func test_station_stairs_climb_from_the_street_to_the_platform():
	var tw := TransitWorld.new()
	add_child_autofree(tw)
	tw.setup(12)
	var street := StaticBody3D.new()
	var flights := []
	for l in tw.net.lines:
		for st in l.stations:
			if l.id == "dock" and st.id in ["the_terminus", "nal_bazaar"]:
				continue                      # the same platforms and stairs as the mill line's
			for side: float in [-1.0, 1.0]:
				var steps := TransitWorld.stairs(l, st, side)
				if steps.y > 0.0:
					flights.append([l, st, side, steps])
	assert_gt(flights.size(), 30, "nearly every platform has stairs")
	var climbers := []
	for f: Array in flights:
		var fr := TransitWorld.line_frame(f[0], f[3].x)
		var out: Vector3 = fr[2] * f[2]
		var edge := TransitWorld.platform_edge(f[0], f[1], f[3].x, f[2])
		var ground := CollisionShape3D.new()
		ground.shape = BoxShape3D.new()
		ground.shape.size = Vector3(4, 0.2, 4)
		ground.position = fr[0] + out * (edge + f[3].y + 1.0) - Vector3(0, 0.1, 0)
		street.add_child(ground)
		var p := Player.new()
		add_child_autofree(p)
		p.global_position = ground.position + Vector3(0, 0.15, 0)
		p.camera_yaw = atan2(out.x, out.z)       # facing the platform
		p.input.move = Vector2(0, 1)
		climbers.append(p)
	add_child_autofree(street)
	for n in 200:
		await wait_physics_frames(1)
		for p: Player in climbers:
			if p.global_position.y > TransitWorld.PLAT_Y - 0.05:
				p.input.move = Vector2.ZERO
	for i in climbers.size():
		var f: Array = flights[i]
		assert_almost_eq(climbers[i].global_position.y, TransitWorld.PLAT_Y, 0.1, "%s %s side %d: up on the platform" % [f[0].id, f[1].id, f[2]])


func test_buses_out_of_sight_keep_to_their_timetable():
	# far buses are moved on in bigger steps: they must get as far as before
	var bs := BusService.new()
	add_child_autofree(bs)
	bs.setup(null)
	var far := Vector3(-90000, 0, -90000)
	var was := bs.buses.map(func(b: BusService.Bus) -> float: return b.s)
	for n in 1800:
		bs.update(1.0 / 60.0, far)
	var mean := 0.0
	for i in bs.buses.size():
		mean += fposmod(bs.buses[i].s - was[i], bs.buses[i].route.length) / bs.buses.size()
	assert_between(mean, 100.0, BusService.VMAX * 30.0, "metres in half a minute, stops included")
