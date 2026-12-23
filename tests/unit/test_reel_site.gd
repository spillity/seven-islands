extends GutTest
## The painted lane stands in the real map: on its cleared block, off the
## roads, loading by distance, with light that fades in and back out.


func _site() -> ReelSite:
	var s := ReelSite.new()
	add_child_autofree(s)
	return s


func test_the_ground_is_cleared_of_generated_things():
	var t := ReelSite.site_transform()
	for x in range(-14, 23, 4):
		for z in range(-50, 5, 4):
			var p := t * Vector3(x, 0, z)
			assert_true(Areas.is_clear(p.x, p.z), "lane point %d, %d is clear" % [x, z])


func test_no_road_crosses_the_ground():
	var t := ReelSite.site_transform()
	var map := MapData.get_map()
	for x in range(-14, 23, 3):
		for z in range(-50, 5, 3):
			assert_true(map.off_road(t * Vector3(x, 0, z), 0.0), "lane point %d, %d is off the road" % [x, z])


func test_the_lane_loads_near_and_frees_far():
	var s := _site()
	s.update_focus(ReelSite.ORIGIN + Vector3(400, 0, 0))
	assert_null(s.lane)
	s.update_focus(ReelSite.ORIGIN)
	assert_not_null(s.lane)
	assert_not_null(s.lane.get_node_or_null("Street Site"))
	assert_null(s.lane.get_node_or_null("Beyond"), "the city is its own far scenery")
	assert_eq(s.lane.get_node("Solids").get_child_count(), ReelSite.SOLIDS.size())
	s.update_focus(ReelSite.ORIGIN + Vector3(400, 0, 0))
	assert_null(s.lane)


func test_the_light_fades_in_and_comes_back_exactly():
	var root := Node3D.new()
	add_child_autofree(root)
	var sun := Lighting.golden_hour(root, get_node("/root/Config"))
	var env := (root.get_node("WorldEnvironment") as WorldEnvironment).environment
	var grade := (root.get_node("Grade/GradeRect") as ColorRect).material as ShaderMaterial
	var was := [sun.light_energy, sun.basis, env.ambient_light_color, env.tonemap_mode, env.sky, env.fog_depth_end]
	var s := _site()
	s.use_light(sun, env, grade)
	s.update_focus(ReelSite.ORIGIN)
	assert_almost_eq(sun.light_energy, 0.74, 0.001)
	assert_almost_eq(float(grade.get_shader_parameter("strength")), 0.0, 0.001)
	assert_ne(env.sky, was[4])
	s.update_focus(ReelSite.ORIGIN + Vector3(400, 0, 0))
	assert_almost_eq(sun.light_energy, was[0], 0.0001)
	assert_true(sun.basis.is_equal_approx(was[1]), "sun direction restored")
	assert_eq(env.ambient_light_color, was[2])
	assert_eq(env.tonemap_mode, was[3])
	assert_eq(env.sky, was[4])
	assert_almost_eq(env.fog_depth_end, was[5], 0.001)
	assert_false(env.adjustment_enabled)


func test_lane_files_load_ahead_while_walking_up():
	var s := ReelSite.new()
	add_child_autofree(s)
	var out := s.transform * Vector3(4, 0, 4 + 200)
	s.update_focus(out)
	assert_null(s.lane)
	assert_gt(s._warming.size(), 10, "files are being read on a thread")
	var until := Time.get_ticks_msec() + 20000
	while not s._warming.is_empty() and Time.get_ticks_msec() < until:
		s.update_focus(out)
		await wait_process_frames(1)
	assert_true(s._warming.is_empty())
	s.update_focus(s.transform * Vector3(4, 0, 4 + 140))
	assert_not_null(s.lane)
	assert_true(s._held.is_empty())
