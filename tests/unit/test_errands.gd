extends GutTest
## People on the street are out for something (Footways, Crowd, Npc): shops,
## stalls, walls to lean on; and they keep off the road, out of walls, out of
## each other and out of thin air.

const DT := 1.0 / 30.0
var map: MapData


func before_all():
	map = MapData.get_map()


func before_each():
	Footways.reset()


## The middle of a long shopping street.
func _street(district := "girgaon") -> Vector3:
	for e in map.edge_count():
		if map.edge_length(e) > 100.0 and map.e_rank[e] == 2 and StreetKit.for_edge(map, e).district == district and Footways.ok(e, 1.0):
			return map.edge_point(e, map.edge_length(e) * 0.5)
	return Vector3.ZERO


func _crowd(at: Vector3) -> Crowd:
	var c := Crowd.new()
	add_child_autofree(c)
	c.setup(150, 4, at, true, 12)
	return c


func test_paths_keep_off_roads_tracks_and_houses():
	var bad := 0
	var n := 0
	for e in range(0, map.edge_count(), 3):
		for side: float in [-1.0, 1.0]:
			if not Footways.ok(e, side):
				continue
			var sp := Footways.span(e, side)
			for t: float in [0.05, 0.3, 0.5, 0.7, 0.95]:
				var p: Vector3 = Footways.point(e, side, lerpf(sp.x, sp.y, t), 0.0)[0]
				n += 1
				if map.near_rail(p, 2.0) or map.in_building(p, 0.0) or not map.off_road(p, 0.0):
					bad += 1
	assert_gt(n, 1000)
	assert_lt(bad / float(n), 0.01, "%d of %d points" % [bad, n])


func test_round_a_corner_people_stay_on_their_side():
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var turns := 0
	for e in range(0, map.edge_count(), 5):
		if not Footways.ok(e, 1.0):
			continue
		var on := Footways.onward(e, 1.0, 1.0, rng)
		assert_true(Footways.ok(int(on.x), on.z) or int(on.x) == e)
		if int(on.x) != e:
			turns += 1
			assert_eq(on.y * on.z, 1.0, "road still on the same hand after edge %d" % e)
	assert_gt(turns, 50)


func test_the_street_goes_shopping():
	var at := _street()
	var c := _crowd(at)
	var been_in := {}
	var out_again := 0
	var busy := {}
	var road := 0
	var seen := 0
	for t in 2700:
		c.update_crowd(DT, at)
		if t % 15:
			continue
		for i in c.count:
			if c._job[i] == Crowd.Job.IN:
				been_in[i] = true
			elif been_in.has(i):
				been_in.erase(i)
				out_again += 1
			if c._job[i] == Crowd.Job.DO:
				busy[c._goal[i].kind] = int(busy.get(c._goal[i].kind, 0)) + 1
			var p := c.walker_xf(i).origin
			var who := i if c._lead[i] < 0 else c._lead[i]
			if p.y > -10.0:
				seen += 1
				if c._hop[who] <= 0.0 and not map.off_road(p, 0.0):
					road += 1
	assert_gt(out_again, 1, "the few who are out walking came back out of shops")
	assert_true(busy.has("window") and busy.has("wall"), str(busy))
	assert_lt(road / float(seen), 0.01, "on the carriageway without crossing it")
	# nobody holds a place they have left
	var held := 0
	for k in Footways._spots:
		for s: Footways.Spot in Footways._spots[k]:
			held += s.users
	var want := 0
	for i in c.count:
		want += int(c._goal[i] != null)
	assert_eq(held, want, "places taken and people at them")


func test_nobody_appears_in_front_of_adi():
	var at := _street()
	var cam := Camera3D.new()
	add_child_autofree(cam)
	cam.current = true
	cam.global_position = at + Vector3(0, 1.7, 0)
	var c := _crowd(at)
	var was: Array = []
	var popped := 0
	for t in 60:                   # the street fills up when he has just been put there
		c.update_crowd(DT, at)
	for t in 1500:
		# walking pace down the road, so people keep being replaced
		at += Vector3(0, 0, -0.05)
		c.update_crowd(DT, at)
		for i in c.count:
			var p := c.walker_xf(i).origin
			if was.size() > i and p.y > -10.0 and p.distance_to(was[i]) > 3.0:
				var d := p - at
				var who := i if c._lead[i] < 0 else c._lead[i]
				# coming out of a door is fine
				if d.length() < 60.0 and d.z < 0.0 and absf(d.x) < -d.z and c._hop[who] <= 0.0:
					popped += 1
		was = range(c.count).map(func(i: int) -> Vector3: return c.walker_xf(i).origin)
	assert_eq(popped, 0)


func test_most_people_just_stand_and_a_few_walk():
	var at := _street()
	var c := _crowd(at)
	for t in 60:
		c.update_crowd(DT, at)
	var stood := {}
	for i in c.count:
		if c._still[i] == 1 and c.walker_xf(i).origin.y > -10.0:
			stood[i] = c.walker_xf(i).origin
	var kinds := {}
	for i: int in stood:
		kinds[c._goal[i].kind] = true
	assert_gt(stood.size(), 60)
	assert_true(kinds.has("window") and kinds.has("knot"), str(kinds))
	for t in 600:
		c.update_crowd(DT, at)
	var moved := 0
	var walking := 0
	for i in c.count:
		walking += int(c._vel[i].length() > 0.3 and c.walker_xf(i).origin.y > -10.0)
	for i: int in stood:
		moved += int(c.walker_xf(i).origin.distance_to(stood[i]) > 0.3)
	assert_eq(moved, 0, "they stay where they are")
	assert_between(walking, 2, 30, "a few on their way")
	# nobody stands in somebody else
	var close := 0
	for i: int in stood:
		for j: int in stood:
			close += int(i < j and stood[i].distance_to(stood[j]) < 0.45)
	assert_eq(close, 0, "room between them")
	# frightened off, they run
	assert_gt(c.panic_from(at, 60.0), 5)
	for t in 60:
		c.update_crowd(DT, at)
	moved = 0
	for i: int in stood:
		moved += int(c.walker_xf(i).origin.distance_to(stood[i]) > 1.0)
	assert_gt(moved, 5, "but not when there is shooting")


func test_walked_into_people_mind():
	var at := _street()
	var c := _crowd(at)
	for t in 60:
		c.update_crowd(DT, at)
	watch_signals(c)
	var i := 0
	while c._lead[i] >= 0 or c._mate[i] >= 0 or c.walker_xf(i).origin.y < -10.0 or c._job[i] != Crowd.Job.WALK or c._hop[i] > 0.0:
		i += 1
	var p := c.walker_xf(i).origin
	c.update_crowd(DT, p + Vector3(1.0, 0, 0))
	c.update_crowd(DT, p + Vector3(1.0, 0, 0))
	for t in 12:
		c.update_crowd(DT, c.walker_xf(i).origin + Vector3(maxf(0.4, 0.9 - t * 0.08), 0, 0))
	assert_signal_emitted(c, "jostled")
	assert_gt(c._react_t[i], 0.0)
	for t in 40:
		c.update_crowd(DT, c.focus)
	var d := c.focus - c.walker_xf(i).origin
	assert_lt(absf(angle_difference(c._yaw[i], atan2(-d.x, -d.z))), 0.5, "turns to face him")


func test_a_raised_gun_clears_the_street_ahead():
	var at := _street()
	var c := _crowd(at)
	for t in 300:
		c.update_crowd(DT, at)
	var i := 0
	while c.walker_xf(i).origin.y < -10.0 or c._lead[i] >= 0:
		i += 1
	var p := c.walker_xf(i).origin
	assert_gt(c.scare(p + Vector3(0, 0, 5), Vector3(0, 0, -1)), 0)
	assert_gt(c._panic[i], 0.0)
	assert_ne(c._job[i], Crowd.Job.DO, "drops what they were doing")


func test_smart_people_go_indoors_and_come_out():
	var at := _street()
	for n in 200:
		Footways.prepare(at)
	var pick := []
	for k: int in Footways._spots:
		for s: Footways.Spot in Footways._spots[k]:
			if s.kind == "door" and s.pos.distance_to(at) < 60.0:
				pick = [k / 2, 1.0 if k % 2 else -1.0, s]
	assert_false(pick.is_empty())
	var n := Npc.new()
	n.setup(3, 9)
	add_child_autofree(n)
	n.place_in_shop(pick[0], pick[1], pick[2])
	assert_false(n.visible)
	assert_eq(n.collision_layer, 0)
	for t in 400:
		n.tick(DT)
		if n.visible:
			break
	assert_true(n.visible, "came out")
	assert_eq(pick[2].users, 0)
	assert_lt(n.global_position.distance_to(pick[2].pos), 0.5, "at the door")


func test_cells_say_where_the_shops_and_carts_are():
	var at := _street()
	var node := CityCell.generate(Vector2i(int(at.x / MapData.CELL), int(at.z / MapData.CELL)), 71995)
	var kinds := {}
	for it: Array in node.get_meta("errands"):
		kinds[it[0]] = true
	assert_true(kinds.has("shop") and kinds.has("block"), str(kinds))
	node.free()


func test_crowd_styles_fit_the_shader():
	for b: String in Crowd.BODIES:
		assert_lt(Crowd.styles_of(b).size(), 32, "the shader packs two rows as a + 32 b")
	assert_lt(Gait.PROPS.size(), 16)


func test_the_footpaths_file_matches_the_map() -> void:
	Footways.reset()
	assert_true(Footways.load_baked(), "run tools/bake_footpaths.gd")
	var ok := Footways._ok.duplicate()
	var room := Footways._room.duplicate()
	var span := Footways._span.duplicate()
	Footways.reset()
	var edges := MapData.get_map().e_len.size()
	assert_eq(ok.size(), edges * 2)
	for e in range(3, edges, 97):
		for side: float in [1.0, -1.0]:
			var k := Footways.key(e, side)
			assert_eq(Footways.ok(e, side), ok[k], "path %d fit to walk" % k)
			assert_eq(Footways._room.get(k), room.get(k), "room along path %d" % k)
			assert_eq(Footways._span.get(k), span.get(k), "ends of path %d" % k)
