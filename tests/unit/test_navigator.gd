extends GutTest
## The GPS route: follows real streets, keeps to open districts, re-plans
## when Adi leaves it, and the map's click sets and removes a waypoint.

var map: MapData


func before_all():
	map = MapData.get_map()


## A route's steps (bar the two off-road ends) lie on roads; the only others
## are the short joins across breaks in the street data.
func _assert_on_roads(pts: PackedVector2Array, what: String):
	var off := 0
	for i in range(2, pts.size() - 1):
		var m := (pts[i - 1] + pts[i]) * 0.5
		if pts[i - 1].distance_to(pts[i]) > Navigator.GAP_M and map.nearest_road(Vector3(m.x, 0, m.y), 6.0).is_empty():
			off += 1
	assert_eq(off, 0, what + ": segments off the road")


func test_routes_follow_streets_between_districts():
	var a := map.anchor("girgaon_chawls")
	for id in ["chowpatty", "sea_curve", "the_terminus", "colaba_causeway", "mills"]:
		var b := map.anchor(id)
		# the map has no road bridges yet, so these go a long way round the railway
		var over_rail: bool = id in ["chowpatty", "sea_curve", "mills"]
		for driving in [false, true]:
			var pts := Navigator.find(map, a, b, 12, driving)
			var straight := Vector2(a.x - b.x, a.z - b.z).length()
			var L := Navigator.length(pts)
			assert_gt(pts.size(), 3, id)
			assert_gt(L, straight - 1.0, id)
			if not over_rail:
				assert_lt(L, straight * 1.5 + 200.0, id + " length")
			assert_lt(pts[pts.size() - 2].distance_to(pts[pts.size() - 1]), 60.0, id + " reaches the target's street")
			_assert_on_roads(pts, id)


func test_gap_joins_are_short_and_cross_only_open_ground():
	var links := Navigator.gap_links(map)
	assert_gt(links.size(), 0)
	for n in links:
		for l in links[n]:
			assert_lt(float(l[1]), Navigator.GAP_M + 0.1)
			assert_true(Navigator._open_ground(map, map.node_pos[n], map.node_pos[l[0]]))


func test_closed_districts_are_not_routed_through():
	var a := map.anchor("girgaon_chawls")
	var pts := Navigator.find(map, a, map.anchor("colaba_causeway"), 6, false)
	for i in range(1, pts.size() - 1):
		assert_true(map.district_open(Vector3(pts[i].x, 0, pts[i].y), 6), "point %d open in June" % i)


func test_route_trims_as_adi_moves_and_replans_when_he_leaves_it():
	var nav := Navigator.new()
	var a := map.anchor("girgaon_chawls")
	var b := map.anchor("the_terminus")
	nav.update(a, b, false, 12, 0.0)
	var before := nav.remaining()
	var on := nav.ahead(40.0)
	nav.update(on, b, false, 12, 0.1)
	assert_lt(nav.remaining(), before - 25.0, "the travelled part is gone")
	assert_eq(nav.path[0], Vector2(on.x, on.z))
	var away := map.anchor("chowpatty")
	nav.update(away, b, false, 12, 1.0)
	var fresh := Navigator.length(Navigator.find(map, away, b, 12, false))
	assert_almost_eq(nav.remaining(), fresh, 1.0)


func test_minimap_clip():
	var c := Vector2(100, 100)
	assert_eq(GameHud.clip_segment(Vector2(0, 100), Vector2(200, 100), c, 50.0),
		PackedVector2Array([Vector2(50, 100), Vector2(150, 100)]))
	assert_eq(GameHud.clip_segment(Vector2(0, 0), Vector2(200, 0), c, 50.0).size(), 0)


func test_cutting_a_corner_drops_the_part_left_behind():
	var nav := Navigator.new()
	nav.follow(PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 100)]))
	# across the lot, never on the corner: 2 m at a time, as if every frame
	var p := Vector2.ZERO
	while p.distance_to(Vector2(95, 40)) > 2.0:
		p = p.move_toward(Vector2(95, 40), 2.0)
		nav._trim(p)
	assert_eq(nav.path.size(), 2, "the corner is behind him: %s" % nav.path)
	assert_eq(nav.path[1], Vector2(100, 100))


func test_leaving_the_route_is_noticed():
	var nav := Navigator.new()
	nav.follow(PackedVector2Array([Vector2(0, 0), Vector2(200, 0)]))
	var off := 0.0
	for i in 40:
		off = nav._trim(Vector2(20 + i, i))
	assert_gt(off, Navigator.OFF_M, "he is far from it, however slowly he got there")


func test_the_way_across_a_lot_never_goes_through_a_building():
	var links := Navigator.gap_links(map)
	var through := 0
	for n: int in links:
		for l: Array in links[n]:
			var a := map.node_pos[n]
			var b := map.node_pos[l[0]]
			for i in 40:
				var q := a.lerp(b, i / 39.0)
				if map.in_building(Vector3(q.x, 0, q.y), 0.0):
					through += 1
	assert_eq(through, 0)


func test_no_route_runs_into_a_landmark_or_the_sea():
	var shut := Navigator.shut_edges(map)
	assert_between(shut.size(), 1, 50, "only the odd street: %s" % [shut.keys()])
	for e: int in shut:
		for t: Dictionary in Navigator._roads_near(map, map.e_pts[e][0]):
			assert_false(shut.has(t.e))


func _mouse(screen: MapScreen, button: int, down: bool, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = down
	ev.position = at
	screen._gui_input(ev)


## With no size the mouse never reaches the map at all.
func test_the_map_covers_the_screen():
	var screen := MapScreen.new()
	add_child_autofree(screen)
	assert_eq(screen.size, screen.get_viewport_rect().size)


func test_drag_and_wheel_move_the_map():
	var screen := MapScreen.new()
	add_child_autofree(screen)
	screen.player_pos = map.anchor("girgaon_chawls")
	screen.open()
	var was := screen.center
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.relative = Vector2(60, 0)
	screen._gui_input(move)
	assert_lt(screen.center.x, was.x)
	var at := screen.get_viewport_rect().size * 0.5 + Vector2(-80, 40)
	var under := screen.center + (at - screen.get_viewport_rect().size * 0.5) / (screen.zoom * screen._u())
	_mouse(screen, MOUSE_BUTTON_WHEEL_UP, true, at)
	assert_gt(screen.zoom, 0.3)
	assert_almost_eq(screen._to_screen(under), at, Vector2(1, 1), "zoom keeps the spot under the mouse")


func test_story_and_online_have_their_own_legends():
	var screen := MapScreen.new()
	add_child_autofree(screen)
	screen.player_pos = map.anchor("girgaon_chawls")
	var pin := screen.player_pos + Vector3(200, 0, 100)
	screen.givers = [{"pos": pin, "title": "Mum's Deadline", "kind": "mission"}]
	screen.open()
	var titles := func(): return screen.legend().map(func(r): return r.get("title", r.get("head", "")))
	assert_has(titles.call(), "MISSIONS")
	assert_has(titles.call(), "Mum's Deadline")
	var got: Array = []
	screen.waypoint_changed.connect(func(p): got.append(p))
	for row in screen._layout():
		if row.get("title", "") == "Mum's Deadline":
			_mouse(screen, MOUSE_BUTTON_LEFT, true, row.rect.get_center())
			_mouse(screen, MOUSE_BUTTON_LEFT, false, row.rect.get_center())
	assert_eq(got.size(), 1)
	assert_almost_eq(screen.waypoint_pos, Vector3(pin.x, 0, pin.z), Vector3(0.1, 0.1, 0.1))
	screen.online = true
	screen.givers = [{"pos": pin, "title": "Juhi", "colour": Color.RED}]
	assert_has(titles.call(), "FRIENDS")
	assert_has(titles.call(), "Juhi")
	assert_does_not_have(titles.call(), "MISSIONS")


func test_click_on_the_map_sets_and_removes_a_waypoint():
	var screen := MapScreen.new()
	add_child_autofree(screen)
	screen.player_pos = map.anchor("girgaon_chawls")
	screen.open()
	var got: Array = []
	screen.waypoint_changed.connect(func(p): got.append(p))
	var at := screen.get_viewport_rect().size * 0.5 + Vector2(40, 30)
	var click := func(from: Vector2, to: Vector2):
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.position = from if down else to
			screen._gui_input(ev)
	click.call(at, at)
	assert_eq(got.size(), 1)
	assert_true(screen.has_waypoint)
	click.call(at, at + Vector2(90, 0))
	assert_eq(got.size(), 1, "a drag is not a click")
	click.call(at, at)
	assert_false(screen.has_waypoint, "clicking the pin removes it")
	assert_null(got[1])
